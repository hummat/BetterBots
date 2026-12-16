-- luacheck: globals ScriptUnit Managers POSITION_LOOKUP Vector3 Quaternion
-- Team-aware placement for area abilities (#119) and revive cover (#86).
--
-- item_fallback asks plan_cast for a placement plan when an item rule fires, steers the
-- bot's aim to the plan's point every frame until the charge is spent (steer), and ends the
-- plan when the sequence ends (finish). Points are plain {x, y, z} tables, because engine
-- Vector3 values only live for one frame.
--
-- Where each ability lands:
--   * Telekine Dome / Shield: ActionAimForceField casts a stepped ballistic ray from the
--     first-person rotation tilted up by pi/16 (action_aim_force_field.lua:23-40,
--     ballistic_raycast.lua:9-38); the place action reads that aim data
--     (force_field_weapon_template_generator.lua:197-211 use_aim_data,
--     action_place_base.lua:102-110). The shield faces the flat look direction
--     (action_aim_force_field.lua:29-30).
--   * Nuncio-Aquila drone: action_aim_drone runs the same kind of cast, 5 steps
--     (drone_position_finder_action_module.lua:13-20, :41-68). The instant profile casts at
--     2.5 m/s (:45) and the adamant instant release follows its owner
--     (adamant_area_buff_drone.lua:15), so only the regular profile can be steered.
--   * Auto-Broadcaster (Sisters buff drone): launched along the first-person forward at
--     exit_speed 4 (dauntless_area_buff_drone.lua:193, action_place_predicted_unit.lua:120-127);
--     its pulses hit enemies around it (proximity_dauntless_area_buff_drone.lua:318-347), so
--     the bot faces the threat.
--   * Icon of Purity banner: placed at the first-person item's own position
--     (action_place_predicted_unit.lua:22-25) with no launch (dauntless_banner.lua:186-205),
--     so no aim moves it; it is logged at the caster.
--   * Stimm Supply crate: the release action sets `use_aim_date` (sic), so use_aim_data is nil
--     (broker_stimm_field.lua:118) and the crate lands at most 2 m along the look direction
--     (aim_placement.lua:58-79, place_configuration.distance = 2). It is logged at the
--     caster; the Stimm rule times the cast instead.
local M = {}

local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _is_feature_enabled

-- Stepped casts, mirrored from the engine. gravity is the magnitude of the engine's
-- negative z gravity.
local FORCE_FIELD_CAST = { steps = 10, time = 2, speed = 12.5, angle = math.pi / 16, gravity = 19.64 }
local DRONE_CAST = { steps = 5, time = 2, speed = 12.5, angle = math.pi / 16, gravity = 19.64 }
-- Launch-angle search window; within it the landing distance rises with the angle, because
-- 0.7 rad stays below the 45 degree maximum-range angle.
local SOLVE_MIN_ANGLE = -1.2
local SOLVE_MAX_ANGLE = 0.7
local SOLVE_ITERATIONS = 24
-- Fraction of an ability's radius used to group allies, so allies at the edge are still
-- inside after a step.
local CLUSTER_FRACTION = 0.8
-- Distance from the team centre to the shield, toward the threat.
local WALL_STANDOFF_M = 3
local MIN_STEER_FLAT_M = 0.25
-- A revive cover cast holds the interaction this long at most. The slowest steered
-- sequence, drone_regular, spawns 0.4 s into the release that follows a 0.3 s wield and a
-- 0.35 s followup (drone_weapon_template_generator.lua:131-136, :190-202;
-- item_profiles.lua drone_regular).
local REVIVE_COVER_HOLD_S = 2.5
local REVIVE_COVER_RULE_SUFFIX = "_revive_cover"

local GEOMETRY = {
	-- Sphere radius 6 (psyker_force_field_unit_extension.lua:26, :297-302); the dome talent
	-- sets the psyker_sphere_shield rule (psyker_talents.lua:1929-1954).
	psyker_force_field_dome = { kind = "zone", radius = 6, cast = FORCE_FIELD_CAST },
	-- Shield wall 13 m wide (psyker_force_field_unit_extension.lua:66).
	psyker_force_field = { kind = "wall", radius = 6.5, cast = FORCE_FIELD_CAST },
	psyker_force_field_improved = { kind = "wall", radius = 6.5, cast = FORCE_FIELD_CAST },
	-- proximity_radius = blitz_ability.drone.range 7.5 (area_buff_drone.lua:9,
	-- talent_settings_adamant.lua:76).
	adamant_area_buff_drone = {
		kind = "zone",
		radius = 7.5,
		cast = DRONE_CAST,
		unsteerable_profiles = { drone_instant = true },
	},
	dauntless_buff_drone = { kind = "launch" },
	dauntless_banner = { kind = "caster" },
	-- proximity_radius = 3 (broker_stimm_field_crate.lua:8, talent_settings_broker.lua:183).
	broker_ability_stimm_field = { kind = "caster", radius = 3 },
}

-- Revive cover plans by bot unit while their interaction is held.
local _hold_by_unit = setmetatable({}, { __mode = "k" })

local function _flat_distance(a, b)
	local dx = b.x - a.x
	local dy = b.y - a.y

	return math.sqrt(dx * dx + dy * dy)
end

local function _copy_position(position)
	return { x = position.x, y = position.y, z = position.z }
end

local function _format_point(point)
	return string.format("(%.1f, %.1f, %.1f)", point.x, point.y, point.z)
end

function M.geometry(ability_name)
	return GEOMETRY[ability_name]
end

function M.is_revive_cover_rule(rule)
	return type(rule) == "string"
		and #rule > #REVIVE_COVER_RULE_SUFFIX
		and string.sub(rule, -#REVIVE_COVER_RULE_SUFFIX) == REVIVE_COVER_RULE_SUFFIX
end

-- Flat distance at which the stepped cast crosses `height_delta` (relative to the eye) on
-- its way down for launch angle `alpha`; replays ballistic_raycast.lua:19-35 without
-- geometry. nil when the cast never comes down to that height.
function M.landing_distance(cast, alpha, height_delta)
	local time_step = cast.time / cast.steps
	local velocity_flat = cast.speed * math.cos(alpha)
	local velocity_z = cast.speed * math.sin(alpha)
	local x, z = 0, 0

	for _ = 1, cast.steps do
		local next_x = x + velocity_flat * time_step
		local next_z = z + velocity_z * time_step
		if z > height_delta and next_z <= height_delta then
			return x + (next_x - x) * (z - height_delta) / (z - next_z)
		end
		velocity_z = velocity_z - cast.gravity * time_step
		x, z = next_x, next_z
	end

	return nil
end

-- Farthest flat landing distance at `height_delta`, or 0 when the cast never gets there.
function M.max_reach(cast, height_delta)
	return M.landing_distance(cast, SOLVE_MAX_ANGLE, height_delta) or 0
end

-- Launch angle that lands `flat_distance` away at `height_delta`, or nil plus a reason.
function M.solve_launch_angle(cast, flat_distance, height_delta)
	local far = M.landing_distance(cast, SOLVE_MAX_ANGLE, height_delta)
	if not far or far < flat_distance then
		return nil, "out_of_reach"
	end

	local near = M.landing_distance(cast, SOLVE_MIN_ANGLE, height_delta) or 0
	if near > flat_distance then
		return nil, "too_close"
	end

	local low, high = SOLVE_MIN_ANGLE, SOLVE_MAX_ANGLE
	for _ = 1, SOLVE_ITERATIONS do
		local mid = (low + high) * 0.5
		if (M.landing_distance(cast, mid, height_delta) or 0) < flat_distance then
			low = mid
		else
			high = mid
		end
	end

	return (low + high) * 0.5
end

local function _centroid(members, center, radius)
	local sx, sy, sz, n = 0, 0, 0, 0
	for i = 1, #members do
		local member = members[i]
		if _flat_distance(center, member) <= radius then
			sx, sy, sz, n = sx + member.x, sy + member.y, sz + member.z, n + 1
		end
	end

	if n == 0 then
		return _copy_position(center)
	end

	return { x = sx / n, y = sy / n, z = sz / n }
end

local function _nearest_human(members, from, max_distance)
	local best, best_distance
	for i = 1, #members do
		local member = members[i]
		if member.human then
			local distance = _flat_distance(from, member)
			if distance <= max_distance and (not best_distance or distance < best_distance) then
				best, best_distance = member, distance
			end
		end
	end

	return best
end

local function _clamp_to_reach(bot_position, point, reach)
	local distance = _flat_distance(bot_position, point)
	if not reach or distance <= reach or distance <= 0 then
		return point
	end

	local scale = reach / distance

	return {
		x = bot_position.x + (point.x - bot_position.x) * scale,
		y = bot_position.y + (point.y - bot_position.y) * scale,
		z = point.z,
	}
end

local function _offset_toward(from, to, distance)
	local length = _flat_distance(from, to)
	if length <= 0 then
		return _copy_position(from)
	end

	local scale = distance / length

	return { x = from.x + (to.x - from.x) * scale, y = from.y + (to.y - from.y) * scale, z = from.z }
end

-- Picks the point for one cast. Pure: every position is a plain {x, y, z} table.
--   geometry: GEOMETRY entry
--   bot: the caster's position
--   members: team positions including the caster ({x, y, z, human = bool})
--   threat: main threat position or nil
--   cover: downed ally position for revive cover, or nil
--   reach: farthest flat placement distance from the caster, or nil for no limit
-- Returns point (nil when the ability keeps the engine aim) and the placement mode.
function M.choose_point(geometry, bot, members, threat, cover, reach)
	local kind = geometry.kind

	if kind == "caster" then
		return _copy_position(bot), "caster"
	end

	if kind == "launch" then
		if not threat then
			return nil, "no_threat"
		end
		return _copy_position(threat), "threat"
	end

	local cluster_radius = geometry.radius * CLUSTER_FRACTION

	if kind == "zone" then
		if cover then
			return _clamp_to_reach(bot, _copy_position(cover), reach), "revive_cover"
		end

		local human = _nearest_human(members, bot, (reach or math.huge) + geometry.radius)
		local anchor = human or bot
		local point = _clamp_to_reach(bot, _centroid(members, anchor, cluster_radius), reach)

		return point, human and "human_team" or "bot_team"
	end

	-- kind == "wall": between the team (or the downed ally) and the threat.
	if not threat then
		return nil, "no_threat"
	end

	local center, mode
	if cover then
		center, mode = cover, "revive_cover"
	else
		local human = _nearest_human(members, bot, (reach or math.huge) + geometry.radius)
		center, mode = _centroid(members, human or bot, cluster_radius), "wall"
	end

	local standoff = math.min(WALL_STANDOFF_M, 0.5 * _flat_distance(center, threat))

	return _clamp_to_reach(bot, _offset_toward(center, threat, standoff), reach), mode
end

-- Counts members inside `radius` of the point and the flat distance to the nearest human.
function M.coverage(point, members, radius)
	local covered = 0
	local human_distance
	for i = 1, #members do
		local member = members[i]
		local distance = _flat_distance(point, member)
		if radius and distance <= radius then
			covered = covered + 1
		end
		if member.human and (not human_distance or distance < human_distance) then
			human_distance = distance
		end
	end

	return covered, human_distance
end

local function _team_members(unit)
	local members = {}
	local extension_manager = Managers and Managers.state and Managers.state.extension
	local side_system = extension_manager and extension_manager:system("side_system")
	local side = side_system and side_system.side_by_unit[unit]
	local player_units = side and side.valid_player_units
	if not player_units then
		return members
	end

	local player_unit_spawn = Managers.state.player_unit_spawn
	for i = 1, #player_units do
		local member_unit = player_units[i]
		local position = POSITION_LOOKUP[member_unit]
		if position then
			local player = player_unit_spawn and player_unit_spawn:owner(member_unit)
			local member = _copy_position(position)
			member.unit = member_unit
			member.human = player ~= nil and player:is_human_controlled()
			members[#members + 1] = member
		end
	end

	return members
end

local function _threat_position(context)
	local threat_unit = context.priority_target_enemy or context.target_enemy
	local position = threat_unit and POSITION_LOOKUP[threat_unit]

	return position and _copy_position(position) or nil
end

local function _eye_position(unit)
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local first_person = unit_data_extension and unit_data_extension:read_component("first_person")

	return first_person and first_person.position or nil
end

local function _bot_unit_input(unit)
	local input_extension = ScriptUnit.has_extension(unit, "input_system")

	return input_extension and input_extension:bot_unit_input() or nil
end

local function _placement_enabled(cover_target)
	if cover_target then
		return _is_feature_enabled("revive_cover")
	end

	return _is_feature_enabled("team_area_placement")
end

-- Builds the plan for a cast the item rule just approved, or nil when this ability has no
-- placement and the rule is not a revive cover. Logs the chosen point once per cast.
function M.plan_cast(unit, ability_name, context, rule, fixed_t)
	local geometry = GEOMETRY[ability_name]
	local cover_target = M.is_revive_cover_rule(rule) and context and context.revive_cover_target or nil
	if not (geometry or cover_target) then
		return nil
	end
	if not _placement_enabled(cover_target) then
		return nil
	end

	local plan = {
		unit = unit,
		ability_name = ability_name,
		rule = rule,
		started_t = fixed_t,
		revive_cover_target = cover_target,
	}

	local bot_position = POSITION_LOOKUP[unit]
	if geometry and bot_position then
		local bot = _copy_position(bot_position)
		local members = _team_members(unit)
		local cover_position = cover_target and POSITION_LOOKUP[cover_target]
		local cover = cover_position and _copy_position(cover_position) or nil
		local threat = _threat_position(context)
		local reach
		if geometry.cast then
			local eye = _eye_position(unit)
			-- Floor height relative to the eye: the cast lands on the ground near the caster's feet.
			local height_delta = eye and (bot.z - eye.z) or 0
			reach = M.max_reach(geometry.cast, height_delta)
		end

		local point, mode = M.choose_point(geometry, bot, members, threat, cover, reach)
		plan.point = point
		plan.mode = mode
		plan.cast = geometry.cast
		plan.kind = geometry.kind
		plan.unsteerable_profiles = geometry.unsteerable_profiles

		if _debug_enabled() then
			local covered, human_distance
			if point then
				covered, human_distance = M.coverage(point, members, geometry.radius)
			end
			_debug_log(
				"area_place:" .. ability_name .. ":" .. _unit_label(unit),
				fixed_t,
				"area placement "
					.. ability_name
					.. " mode="
					.. tostring(mode)
					.. " point="
					.. (point and _format_point(point) or "engine_aim")
					.. " covered="
					.. (covered and (tostring(covered) .. "/" .. tostring(#members)) or "n/a")
					.. " human_dist="
					.. (human_distance and string.format("%.1f", human_distance) or "none")
					.. " rule="
					.. tostring(rule)
			)
		end
	end

	if cover_target then
		plan.hold_until_t = fixed_t + REVIVE_COVER_HOLD_S
		_hold_by_unit[unit] = plan
		if _debug_enabled() then
			_debug_log(
				"revive_cover_cast:" .. ability_name .. ":" .. _unit_label(unit),
				fixed_t,
				"revive cover: "
					.. ability_name
					.. " cast for "
					.. _unit_label(cover_target)
					.. " (need="
					.. tostring(context.target_ally_need_type)
					.. ", dist="
					.. string.format("%.1f", context.revive_cover_distance or -1)
					.. ", rule="
					.. tostring(rule)
					.. ")"
			)
		end
	end

	return plan
end

-- Aims the bot at the plan's point. Called every frame from the wield until the charge is
-- spent, after the behavior tree wrote its own aim (update_dispatcher runs after
-- BotBehaviorExtension.update), so this aim is the one BotUnitInput.update applies
-- (bot_unit_input.lua:186-187). Returns true when it set an aim.
function M.steer(plan, profile_name, fixed_t)
	local point = plan.point
	if not point or plan.kind == "caster" then
		return false
	end

	local unit = plan.unit
	if profile_name and plan.unsteerable_profiles and plan.unsteerable_profiles[profile_name] then
		if plan.aiming then
			-- Set before the profile was known (the wield frame); hand the aim back.
			plan.aiming = nil
			local bot_unit_input = _bot_unit_input(unit)
			if bot_unit_input then
				bot_unit_input:set_aiming(false, false, false)
			end
		end
		if not plan.unsteerable_logged and _debug_enabled() then
			plan.unsteerable_logged = true
			_debug_log(
				"area_place_unsteerable:" .. plan.ability_name .. ":" .. _unit_label(unit),
				fixed_t,
				"area placement " .. plan.ability_name .. " keeps engine aim (profile=" .. profile_name .. ")"
			)
		end
		return false
	end

	local eye = _eye_position(unit)
	local bot_unit_input = _bot_unit_input(unit)
	if not (eye and bot_unit_input) then
		return false
	end

	local dx = point.x - eye.x
	local dy = point.y - eye.y
	local flat_distance = math.sqrt(dx * dx + dy * dy)
	if flat_distance < MIN_STEER_FLAT_M then
		return false
	end

	local look = Quaternion.look(Vector3(dx, dy, 0), Vector3.up())
	local rotation, alpha, reason
	if plan.cast then
		alpha, reason = M.solve_launch_angle(plan.cast, flat_distance, point.z - eye.z)
		if not alpha then
			alpha = reason == "out_of_reach" and SOLVE_MAX_ANGLE or SOLVE_MIN_ANGLE
		end
		-- BallisticRaycast tilts the first-person rotation up by cast.angle
		-- (ballistic_raycast.lua:17), so the pitch to hold is alpha - cast.angle.
		rotation = Quaternion.multiply(look, Quaternion(Vector3.right(), alpha - plan.cast.angle))
	else
		rotation = look
	end

	bot_unit_input:set_aiming(true, false, true)
	bot_unit_input:set_aim_rotation(rotation)
	plan.aiming = true

	if not plan.steer_logged and _debug_enabled() then
		plan.steer_logged = true
		_debug_log(
			"area_place_steer:" .. plan.ability_name .. ":" .. _unit_label(unit),
			fixed_t,
			"area placement steering "
				.. plan.ability_name
				.. " aim to "
				.. _format_point(point)
				.. " (flat="
				.. string.format("%.1f", flat_distance)
				.. (alpha and string.format(", launch=%.2f", alpha) or "")
				.. (reason and (", clamp=" .. reason) or "")
				.. ", profile="
				.. tostring(profile_name)
				.. ")"
		)
	end

	return true
end

-- Ends a plan: hands the aim back to the behavior tree and releases a held revive.
-- outcome: "placed" when the charge was spent, otherwise why the sequence ended.
function M.finish(plan, outcome, fixed_t)
	local unit = plan.unit
	if plan.aiming then
		plan.aiming = nil
		local bot_unit_input = _bot_unit_input(unit)
		if bot_unit_input then
			bot_unit_input:set_aiming(false, false, false)
		end
	end

	if plan.revive_cover_target and _hold_by_unit[unit] == plan then
		_hold_by_unit[unit] = nil
		if _debug_enabled() then
			_debug_log(
				"revive_cover_release:" .. plan.ability_name .. ":" .. _unit_label(unit),
				fixed_t,
				"revive cover: released interaction with "
					.. _unit_label(plan.revive_cover_target)
					.. " after "
					.. plan.ability_name
					.. " (outcome="
					.. tostring(outcome)
					.. ", held="
					.. string.format("%.2f", fixed_t - plan.started_t)
					.. "s)"
			)
		end
	end
end

-- Entering the interacting state runs Interrupt.ability_and_action
-- (player_character_state_interacting.lua:39, interrupt.lua:52-55), which stops the item's
-- weapon action before it places. The bot's revive node needs can_interact on its target
-- (bt_bot_selector_node.lua:60, :109), so while a revive cover cast is in flight the bot
-- reports it cannot interact with that ally yet.
function M.should_hold_interaction(unit, target_unit)
	local plan = _hold_by_unit[unit]
	if not plan or target_unit ~= plan.revive_cover_target then
		return false
	end

	local fixed_t = _fixed_time()
	if fixed_t >= plan.hold_until_t then
		M.finish(plan, "hold_timeout", fixed_t)
		return false
	end

	if not plan.hold_logged and _debug_enabled() then
		plan.hold_logged = true
		_debug_log(
			"revive_cover_hold:" .. _unit_label(unit),
			fixed_t,
			"revive cover: holding interaction with "
				.. _unit_label(target_unit)
				.. " until "
				.. plan.ability_name
				.. " lands"
		)
	end

	return true
end

-- mod:hook handler for InteractorExtension.can_interact (interactor_extension.lua:753-767).
function M.on_can_interact(func, self, target_unit, interaction_type)
	if M.should_hold_interaction(self._unit, target_unit) then
		return false
	end

	return func(self, target_unit, interaction_type)
end

function M.init(deps)
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_is_feature_enabled = deps.is_feature_enabled
	for unit in pairs(_hold_by_unit) do
		_hold_by_unit[unit] = nil
	end
end

return M

local M = {}

local _fixed_time
local _debug_log
local _unit_label
local _debug_enabled
local _is_enabled
local _NavQueries
local _resolve_bot_target_unit_fn
local _is_position_near_daemonhost

local NAV_CHECK_ABOVE = 0.75
local NAV_CHECK_BELOW = 0.5
-- Negative results are cheap to repeat but still cost a GwNav ray query. A
-- short cooldown collapses repeated same-endpoint failures inside one burst
-- without leaving the bot blind for a meaningful amount of time.
local NEGATIVE_CACHE_COOLDOWN_S = 0.5
local MIN_DESTINATION_DIST_SQ = 0.0625

-- Keys are ability *template* names (the combat_ability_action component's
-- template_name). Talent variants such as zealot_targeted_dash_improved or
-- ogryn_charge_increased_distance are ability names that all map onto these
-- templates (settings/ability/player_abilities/abilities/*_abilities.lua).
local CHARGE_DASH_TEMPLATES = {
	zealot_dash = true,
	ogryn_charge = true,
	adamant_charge = true,
}

local TARGETED_DASH_TEMPLATES = {
	zealot_dash = true,
}

-- ogryn_charge and adamant_charge are non-directional lunges
-- (settings/lunge/ogryn_lunge_templates.lua:19, adamant_lunge_templates.lua:18):
-- player_character_state_lunging.lua:110-121 sends them along the flat
-- first-person forward for Lunge.distance. Base template distances come from
-- talent_settings_ogryn.lua:288 (ogryn_2.combat_ability.distance) and
-- talent_settings_adamant.lua:29 (combat_ability.charge.range). The
-- ogryn_charge_increased_distance lunge template (24 m) and the lunge_distance
-- stat buff (utilities/player_state/lunge.lua:59-69) are not resolved here, so
-- the check covers the base lunge path only.
local FORWARD_LUNGE_DISTANCE_BY_TEMPLATE = {
	ogryn_charge = 12,
	adamant_charge = 3.75,
}
local MIN_FLAT_FORWARD_LENGTH = 0.001
-- A non-directional lunge does not stop at the navmesh edge. The mover collides
-- with static geometry (player_unit_locomotion_extension.lua:581) and
-- _update_lunge ends once the actual flat speed drops below 10% of the wanted
-- speed (player_character_state_lunging.lua:634-636), so a wall ends it
-- harmlessly. Gravity stays on during the lunge (lunging :84, locomotion
-- :418-437) and nothing checks for ground ahead, so an edge with open space
-- behind it carries the bot over the drop. The wall ray runs at chest height so
-- low steps and curbs the mover climbs do not count as walls, and it may sit up
-- to WALL_BEHIND_NAV_EDGE_TOLERANCE past the nav edge because the navmesh stops
-- short of walls by the agent radius.
local LUNGE_WALL_CHECK_HEIGHT = 1
local WALL_BEHIND_NAV_EDGE_TOLERANCE = 1
local LUNGE_WALL_COLLISION_FILTER = "filter_player_mover"

-- Cache shape: unit -> { template_name, destination_key, reason, until_t }.
-- The destination key stays in the cache key so a bot immediately re-checks
-- when the launch endpoint changes, even inside the cooldown window.
local _blocked_state_by_unit = setmetatable({}, { __mode = "k" })

local function _distance_squared(a, b)
	local dx = (a.x or 0) - (b.x or 0)
	local dy = (a.y or 0) - (b.y or 0)
	local dz = (a.z or 0) - (b.z or 0)
	return dx * dx + dy * dy + dz * dz
end

local function _destination_key(position)
	if not position then
		return "nil"
	end

	return string.format("%.3f:%.3f:%.3f", position.x or 0, position.y or 0, position.z or 0)
end

local function _resolve_bot_target_unit(perception_component)
	if _resolve_bot_target_unit_fn then
		return _resolve_bot_target_unit_fn(perception_component)
	end

	if not perception_component then
		return nil
	end

	return perception_component.target_enemy
		or perception_component.priority_target_enemy
		or perception_component.opportunity_target_enemy
		or perception_component.urgent_target_enemy
end

local function _resolve_forward_lunge_position(unit, position, lunge_distance)
	if not (Quaternion and Quaternion.forward and Vector3) then
		return nil
	end

	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local first_person_component = unit_data_extension and unit_data_extension:read_component("first_person")
	local rotation = first_person_component and first_person_component.rotation
	if not rotation then
		return nil
	end

	local forward = Quaternion.forward(rotation)
	if not forward then
		return nil
	end

	local forward_x, forward_y = forward.x, forward.y
	local flat_length = math.sqrt(forward_x * forward_x + forward_y * forward_y)
	if flat_length < MIN_FLAT_FORWARD_LENGTH then
		return nil
	end

	local scale = lunge_distance / flat_length
	return Vector3(position.x + forward_x * scale, position.y + forward_y * scale, position.z)
end

-- Returns target_position, cache key, is_navigation_destination, is_forward_lunge.
local function _resolve_target_position(unit, position, template_name, options, navigation_extension)
	options = options or {}

	if options.target_position then
		return options.target_position, _destination_key(options.target_position), false, false
	end

	local forward_lunge_distance = FORWARD_LUNGE_DISTANCE_BY_TEMPLATE[template_name]
	if forward_lunge_distance then
		local lunge_end_position = _resolve_forward_lunge_position(unit, position, forward_lunge_distance)
		if lunge_end_position then
			return lunge_end_position, _destination_key(lunge_end_position), false, true
		end

		return nil, "missing_lunge_direction", false, true
	end

	if TARGETED_DASH_TEMPLATES[template_name] then
		local blackboard = options.blackboard
		local perception = blackboard and blackboard.perception
		local target_unit = _resolve_bot_target_unit(perception)
		local target_position = target_unit and POSITION_LOOKUP and POSITION_LOOKUP[target_unit] or nil
		if target_position then
			return target_position, _destination_key(target_position), false, false
		end
	end

	local destination = navigation_extension.destination and navigation_extension:destination() or nil
	if destination then
		return destination, _destination_key(destination), true, false
	end

	return nil, "missing_destination", true, false
end

local function _log_block(unit, source, template_name, fixed_t, reason)
	if not (_debug_log and _debug_enabled and _debug_enabled()) then
		return
	end

	_debug_log(
		"charge_nav:"
			.. tostring(source)
			.. ":"
			.. tostring(template_name)
			.. ":"
			.. tostring(reason)
			.. ":"
			.. _unit_label(unit),
		fixed_t,
		tostring(source) .. " blocked " .. tostring(template_name) .. " (charge_nav=" .. tostring(reason) .. ")"
	)
end

local function _log_validated(unit, source, template_name, fixed_t, endpoint_kind)
	if not (_debug_log and _debug_enabled and _debug_enabled()) then
		return
	end

	_debug_log(
		"charge_nav:validated:" .. tostring(template_name) .. ":" .. _unit_label(unit),
		fixed_t,
		tostring(source)
			.. " validated "
			.. tostring(template_name)
			.. (endpoint_kind and (" (charge_nav=clear, endpoint=" .. endpoint_kind .. ")") or " (charge_nav=clear)")
	)
end

-- Called only after the forward nav ray failed. True when static geometry ahead
-- ends the lunge before (or right behind) the point where the navmesh ends.
local function _forward_lunge_stops_at_wall(unit, position, lunge_end_position, nav_world, nav_start, traverse_logic)
	-- Engine globals outside .luacheckrc read_globals, read like mule_pickup.lua.
	local gw_nav_queries = rawget(_G, "GwNavQueries")
	local physics_world_api = rawget(_G, "PhysicsWorld")
	local world_api = rawget(_G, "World")
	if
		not (
			gw_nav_queries
			and gw_nav_queries.raycast
			and physics_world_api
			and physics_world_api.raycast
			and world_api
			and world_api.physics_world
			and Unit
			and Unit.world
		)
	then
		return false
	end

	local delta_x = lunge_end_position.x - position.x
	local delta_y = lunge_end_position.y - position.y
	local lunge_distance = math.sqrt(delta_x * delta_x + delta_y * delta_y)
	if lunge_distance < MIN_FLAT_FORWARD_LENGTH then
		return false
	end

	-- GwNavQueries.raycast returns the navmesh boundary hit (bot_group.lua:814,
	-- netted.lua:69).
	local nav_to = Vector3(lunge_end_position.x, lunge_end_position.y, nav_start.z)
	local nav_clear, nav_hit_position = gw_nav_queries.raycast(nav_world, nav_start, nav_to, traverse_logic)
	local nav_edge_distance = lunge_distance
	if not nav_clear then
		if not nav_hit_position then
			return false
		end
		local edge_x = nav_hit_position.x - position.x
		local edge_y = nav_hit_position.y - position.y
		nav_edge_distance = math.sqrt(edge_x * edge_x + edge_y * edge_y)
	end

	-- Same physics-world lookup as hang_ledge.lua:126-127.
	local physics_world = world_api.physics_world(Unit.world(unit))
	if not physics_world then
		return false
	end

	local ray_from = Vector3(position.x, position.y, position.z + LUNGE_WALL_CHECK_HEIGHT)
	local ray_direction = Vector3(delta_x / lunge_distance, delta_y / lunge_distance, 0)
	local hit, _, hit_distance = physics_world_api.raycast(
		physics_world,
		ray_from,
		ray_direction,
		lunge_distance,
		"closest",
		"types",
		"statics",
		"collision_filter",
		LUNGE_WALL_COLLISION_FILTER
	)

	return hit and hit_distance ~= nil and hit_distance <= nav_edge_distance + WALL_BEHIND_NAV_EDGE_TOLERANCE or false
end

local function _remember_block(unit, template_name, source, fixed_t, reason, destination_key)
	_blocked_state_by_unit[unit] = {
		template_name = template_name,
		reason = reason,
		destination_key = destination_key,
		until_t = fixed_t + NEGATIVE_CACHE_COOLDOWN_S,
	}
	_log_block(unit, source, template_name, fixed_t, reason)
	return false, reason
end

function M.should_emit_block_event(reason)
	return type(reason) ~= "string" or string.sub(reason, 1, 7) ~= "cached_"
end

function M.should_validate(template_name)
	if _is_enabled and not _is_enabled() then
		return false
	end

	return CHARGE_DASH_TEMPLATES[template_name] == true
end

function M.validate(unit, template_name, source, options)
	if not M.should_validate(template_name) then
		return true
	end
	if not _fixed_time or not _NavQueries or not ScriptUnit or not ScriptUnit.has_extension then
		return true
	end

	local fixed_t = _fixed_time()
	local position = POSITION_LOOKUP and POSITION_LOOKUP[unit] or nil
	local navigation_extension = ScriptUnit.has_extension(unit, "navigation_system")

	if not navigation_extension then
		return _remember_block(
			unit,
			template_name,
			source,
			fixed_t,
			"missing_navigation_extension",
			"missing_navigation"
		)
	end

	if not position then
		return _remember_block(unit, template_name, source, fixed_t, "missing_position", "missing_position")
	end

	local target_position, target_key, is_navigation_destination, is_forward_lunge =
		_resolve_target_position(unit, position, template_name, options, navigation_extension)
	if not target_position then
		local missing_reason = is_forward_lunge and "missing_lunge_direction" or "missing_destination"
		return _remember_block(unit, template_name, source, fixed_t, missing_reason, target_key)
	end

	local blocked_state = _blocked_state_by_unit[unit]
	if
		blocked_state
		and blocked_state.template_name == template_name
		and blocked_state.destination_key == target_key
		and fixed_t < blocked_state.until_t
	then
		local cached_reason = "cached_" .. tostring(blocked_state.reason)
		_log_block(unit, source, template_name, fixed_t, cached_reason)
		return false, cached_reason
	end

	if
		is_navigation_destination
		and navigation_extension.destination_reached
		and navigation_extension:destination_reached()
	then
		return _remember_block(unit, template_name, source, fixed_t, "destination_reached", target_key)
	end

	if _distance_squared(position, target_position) <= MIN_DESTINATION_DIST_SQ then
		local too_close_reason = is_navigation_destination and "destination_too_close" or "target_too_close"
		return _remember_block(unit, template_name, source, fixed_t, too_close_reason, target_key)
	end

	if _is_position_near_daemonhost and _is_position_near_daemonhost(unit, target_position) then
		return _remember_block(unit, template_name, source, fixed_t, "daemonhost_target_near", target_key)
	end

	local nav_world = navigation_extension._nav_world
	if not nav_world then
		return _remember_block(unit, template_name, source, fixed_t, "missing_nav_world", target_key)
	end

	local traverse_logic = navigation_extension._traverse_logic
	if not traverse_logic then
		return _remember_block(unit, template_name, source, fixed_t, "missing_traverse_logic", target_key)
	end
	local ray_can_go, projected_start_position, projected_end_position =
		_NavQueries.ray_can_go(nav_world, position, target_position, traverse_logic, NAV_CHECK_ABOVE, NAV_CHECK_BELOW)

	local endpoint_kind = is_forward_lunge and "lunge_forward" or nil
	if not (ray_can_go and projected_start_position and projected_end_position) then
		local nav_reason = (projected_start_position and projected_end_position) and "ray_blocked"
			or "projection_failed"
		-- A forward lunge into a wall usually ends behind it, off the navmesh or on
		-- an unconnected patch; only a nav edge with no wall at it is a drop.
		if
			not (
				is_forward_lunge
				and projected_start_position
				and _forward_lunge_stops_at_wall(
					unit,
					position,
					target_position,
					nav_world,
					projected_start_position,
					traverse_logic
				)
			)
		then
			return _remember_block(unit, template_name, source, fixed_t, nav_reason, target_key)
		end
		endpoint_kind = "lunge_forward_wall"
	end

	_blocked_state_by_unit[unit] = nil
	_log_validated(unit, source, template_name, fixed_t, endpoint_kind)
	return true
end

function M.init(deps)
	_fixed_time = deps.fixed_time
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_is_enabled = deps.is_enabled
	_NavQueries = deps.nav_queries or require("scripts/utilities/nav_queries")
	local bot_targeting = deps.bot_targeting
	_resolve_bot_target_unit_fn = bot_targeting and bot_targeting.resolve_bot_target_unit or nil
	_is_position_near_daemonhost = deps.is_position_near_daemonhost
end

return M

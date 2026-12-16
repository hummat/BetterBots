-- Friendly zones (#120) and the bot follow-position override API.
--
-- BotGroup._update_move_targets (bot_group.lua:422-525) writes each bot's
-- follow_position every frame through _assign_destination_points
-- (bot_group.lua:953-998). BotBehaviorExtension._refresh_destination uses that
-- point only when nothing outranks it: revive, priority and urgent enemies,
-- ally aid, mule, health station, health deployable and ammo pickups all come
-- first (bot_behavior_extension.lua:654-766). A hook after _update_move_targets
-- can therefore move the idle point without touching the higher priorities.
--
-- Move override API (one client is the zone seeker below):
--   M.set_move_override(bot_unit, position, reason, priority, expires_t)
--   M.clear_move_override(bot_unit, reason)
--   M.active_move_override(bot_unit, t) -> position, reason, priority
-- Each reason holds one entry per bot. The highest priority unexpired entry
-- replaces follow_position after vanilla assignment; expires_t nil means until
-- cleared. A player hold order (BotBehaviorExtension.hold_position,
-- bot_behavior_extension.lua:1108) always wins. Clients gate themselves.
--
-- Zone seeking: when a bot is idle (no close or priority enemy, no ally to aid,
-- no pickup, no hold order), its follow point moves to the nearest edge of an
-- active friendly zone. The target must stay within LEADER_MAX_DISTANCE of the
-- followed player, below the 8 m coherency radius
-- (player_character_constants.lua:908-909). The engagement leash measures
-- chases from follow_position (engagement_leash.lua _allow_engage), so the
-- same bound keeps its anchor near the player. A close enemy releases the
-- override at once, which hands the leash back its vanilla anchor.

local M = {}

local _mod
local _debug_log
local _debug_enabled
local _unit_label
local _fixed_time
local _is_enabled
local _NavQueries
local _extension_system
local _unit_position
local _unit_forward
local _unit_get_data

local BOT_GROUP_SENTINEL = "__bb_friendly_zones_installed"

M.ZONE_REASON = "zone"
M.ZONE_PRIORITY = 10

local ZONE_SCAN_INTERVAL_S = 0.5
local BOT_EVAL_INTERVAL_S = 0.5
local REENTER_DELAY_S = 3
-- Below the 8 m base coherency radius (player_character_constants.lua:908-909).
local LEADER_MAX_DISTANCE = 7
-- Melee reach for bots; enemies further away are a ranged fight, which the
-- dome and wall exist for.
local COMBAT_RELEASE_DISTANCE = 6
local ZONE_MAX_HEIGHT_DIFF = 3
-- The Arbites drone hovers 2 m above its anchor (player_projectile_templates.lua:1187).
local NAV_ABOVE, NAV_BELOW = 2, 3
local NAV_RAY_ABOVE, NAV_RAY_BELOW = 1, 1

-- Telekine Dome: sphere radius 6 (psyker_force_field_unit_extension.lua:15).
local DOME_RADIUS = 6
-- Telekine Shield: 13 m arc in front of the placement point along its forward
-- axis (psyker_force_field_unit_extension.lua:66-84); the caster faces the
-- enemies when placing, so cover is behind the arc.
local WALL_BEHIND_OFFSET = 2
local WALL_SEEK_RADIUS = 1.5
-- Sisters banner buffs allies by line of sight with no radius
-- (dauntless_banner_unit_template.lua:120-140, talent_settings_dauntless.lua:174-186);
-- standing close keeps the line of sight.
local BANNER_SEEK_RADIUS = 4
local ZONE_EDGE_MARGIN = 1.5
local MIN_SEEK_RADIUS = 1

-- Job class names (proximity_system has_job, side_relation_proximity_extension.lua:169-173).
local PROXIMITY_KINDS = {
	ProximityAreaBuffDrone = "arbites_drone",
	ProximityBrokerStimmField = "stimm_field",
}

local _overrides = setmetatable({}, { __mode = "k" })
local _zone_state = setmetatable({}, { __mode = "k" })
local _scan_by_group = setmetatable({}, { __mode = "k" })
local _zone_entries = setmetatable({}, { __mode = "k" })
local _logged_zone_units = setmetatable({}, { __mode = "k" })

local function _flat_distance(a, b)
	local dx, dy = a.x - b.x, a.y - b.y

	return math.sqrt(dx * dx + dy * dy)
end

local function _distance(a, b)
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z

	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Engine Vector3 values are frame temporaries; stored positions keep their
-- components and rebuild a Vector3 when read.
local function _store(holder, position)
	holder.x, holder.y, holder.z = position.x, position.y, position.z
end

local function _load(holder)
	return Vector3(holder.x, holder.y, holder.z)
end

-- Move override API ---------------------------------------------------------

function M.set_move_override(bot_unit, position, reason, priority, expires_t)
	local by_reason = _overrides[bot_unit]
	if not by_reason then
		by_reason = {}
		_overrides[bot_unit] = by_reason
	end

	local entry = by_reason[reason]
	if not entry then
		entry = {}
		by_reason[reason] = entry
	end

	_store(entry, position)
	entry.priority = priority or 0
	entry.expires_t = expires_t
end

function M.clear_move_override(bot_unit, reason)
	local by_reason = _overrides[bot_unit]
	if by_reason then
		by_reason[reason] = nil
	end
end

local function _best_override(bot_unit, t)
	local by_reason = _overrides[bot_unit]
	if not by_reason then
		return nil
	end

	local best_entry, best_reason
	for reason, entry in pairs(by_reason) do
		if entry.expires_t and t >= entry.expires_t then
			by_reason[reason] = nil
		elseif not best_entry or entry.priority > best_entry.priority then
			best_entry, best_reason = entry, reason
		end
	end

	return best_entry, best_reason
end

function M.active_move_override(bot_unit, t)
	local entry, reason = _best_override(bot_unit, t or _fixed_time())
	if not entry then
		return nil
	end

	return _load(entry), reason, entry.priority
end

-- Zone detection ------------------------------------------------------------

local function _zone_entry(unit, kind, center, seek_radius)
	local entry = _zone_entries[unit]
	if not entry then
		entry = { unit = unit, center = {} }
		_zone_entries[unit] = entry
	end

	entry.kind = kind
	entry.seek_radius = seek_radius
	_store(entry.center, center)

	if not _logged_zone_units[unit] and _debug_enabled() then
		_logged_zone_units[unit] = true
		_debug_log(
			"zone_detect:" .. kind .. ":" .. _unit_label(unit),
			_fixed_time(),
			string.format("friendly zone detected: %s seek_radius=%.1fm", kind, seek_radius),
			0,
			"info"
		)
	end

	return entry
end

-- ForceFieldSystem keeps every live field in _unit_to_extension_map
-- (extension_system_base.lua:47) and flags expiry on the extension
-- (force_field_system.lua:33-41). The Skitarii personal field shares the
-- system but its is_unit_colliding is a no-op
-- (cryptic_personal_force_field_unit_extension.lua:231), so it shields nobody
-- else and is skipped by class.
local function _scan_force_fields(zones, side)
	local system = _extension_system("force_field_system")
	local map = system and system._unit_to_extension_map
	if not map then
		return
	end

	for field_unit, field_extension in pairs(map) do
		if
			field_extension.__class_name == "PsykerForceFieldUnitExtension"
			and not field_extension.is_expired
			and field_extension.side == side
			and not field_extension:is_dead()
			and field_extension:remaining_duration() > 0
		then
			local position = _unit_position(field_unit)
			if field_extension:is_sphere_shield() then
				zones[#zones + 1] =
					_zone_entry(field_unit, "dome", position, math.max(MIN_SEEK_RADIUS, DOME_RADIUS - ZONE_EDGE_MARGIN))
			else
				local forward = _unit_forward(field_unit)
				local behind = Vector3(
					position.x - forward.x * WALL_BEHIND_OFFSET,
					position.y - forward.y * WALL_BEHIND_OFFSET,
					position.z
				)
				zones[#zones + 1] = _zone_entry(field_unit, "wall", behind, WALL_SEEK_RADIUS)
			end
		end
	end
end

local function _proximity_kind(unit, job)
	local class_name = job.__class_name
	local kind = PROXIMITY_KINDS[class_name]
	if kind then
		return kind
	end

	-- ProximityBuff is generic; the banner template marks its unit
	-- (dauntless_banner_unit_template.lua:157).
	if class_name == "ProximityBuff" and _unit_get_data(unit, "is_dauntless_banner") == true then
		return "banner"
	end

	return nil
end

local function _proximity_seek_radius(proximity_extension, kind)
	if kind == "banner" then
		return BANNER_SEEK_RADIUS
	end

	-- Arbites drone and Stimm Field buff the "allied" relation
	-- (player_projectile_templates.lua:1195-1199, broker_stimm_field_crate_deployable_unit_template.lua:40-44).
	local relation = proximity_extension._relation_data and proximity_extension._relation_data.allied
	local params = relation and relation.proximity_check_params
	local radius = params and params.proximity_radius
	if type(radius) ~= "number" then
		return nil
	end

	return math.max(MIN_SEEK_RADIUS, radius - ZONE_EDGE_MARGIN)
end

-- Buff deployables run as unit jobs: _started flips in start_job and the
-- lifetime check lives in is_job_completed (proximity_area_buff_drone.lua:199-214,
-- proximity_broker_stimm_field.lua:169-213, proximity_buff.lua:100-108).
-- Unstarted jobs (a drone still in flight) are skipped.
local function _scan_proximity_units(zones, side)
	local system = _extension_system("proximity_system")
	local map = system and system._unit_to_extension_map
	if not map then
		return
	end

	-- SideSystem.side_by_unit (side_system.lua:21) maps every side-extension unit to its side.
	local side_system = _extension_system("side_system")
	local side_by_unit = side_system and side_system.side_by_unit
	if not side_by_unit then
		return
	end

	for proximity_unit, proximity_extension in pairs(map) do
		local has_job, job = proximity_extension:has_job()
		if
			has_job
			and job._started
			and not proximity_extension:is_job_completed()
			and not proximity_extension:is_job_canceled()
		then
			local kind = _proximity_kind(proximity_unit, job)
			if kind and side_by_unit[proximity_unit] == side then
				local seek_radius = _proximity_seek_radius(proximity_extension, kind)
				if seek_radius then
					zones[#zones + 1] = _zone_entry(proximity_unit, kind, _unit_position(proximity_unit), seek_radius)
				end
			end
		end
	end
end

local function _refresh_zones(bot_group, side, t)
	local scan = _scan_by_group[bot_group]
	if not scan then
		scan = { next_t = -math.huge, zones = {}, live = {} }
		_scan_by_group[bot_group] = scan
	end

	if t < scan.next_t then
		return scan
	end

	scan.next_t = t + ZONE_SCAN_INTERVAL_S

	local zones, live = scan.zones, scan.live
	for i = #zones, 1, -1 do
		zones[i] = nil
	end
	for unit in pairs(live) do
		live[unit] = nil
	end

	_scan_force_fields(zones, side)
	_scan_proximity_units(zones, side)

	for i = 1, #zones do
		live[zones[i].unit] = zones[i]
	end

	return scan
end

M.refresh_zones = _refresh_zones

-- Zone seeking --------------------------------------------------------------

-- Returns why vanilla or another BetterBots path needs the bot, or nil when idle.
-- Fields per bot_settings.lua:30-82 and the bot_data entry (bot_group.lua:96-119).
local function _busy_reason(bot_group, unit, data)
	local behavior_extension = data.behavior_extension
	if behavior_extension and behavior_extension:hold_position() then
		return "hold_position"
	end

	local perception = data.perception_component
	if perception then
		-- bot_behavior_extension.lua:684,701 skip only "in_need_of_attention_look".
		if perception.target_ally_needs_aid and perception.target_ally_need_type ~= "in_need_of_attention_look" then
			return "revive"
		end

		if perception.priority_target_enemy or perception.urgent_target_enemy then
			return "combat"
		end

		local target_enemy_distance = perception.target_enemy_distance
		if perception.target_enemy and target_enemy_distance and target_enemy_distance <= COMBAT_RELEASE_DISTANCE then
			return "combat"
		end
	end

	local pickup = data.pickup_component
	if
		pickup
		and (
			pickup.mule_pickup
			or (pickup.needs_ammo and pickup.ammo_pickup)
			or (pickup.needs_non_permanent_health and pickup.health_deployable)
		)
	then
		return "pickup"
	end

	if bot_group:has_pending_pickup_order(unit) then
		return "pickup"
	end

	return nil
end

M.busy_reason = _busy_reason

local function _state_for(unit)
	local state = _zone_state[unit]
	if not state then
		state = { blocked_until = -math.huge, next_eval_t = -math.huge }
		_zone_state[unit] = state
	end

	return state
end

local function _release(unit, state, reason, t)
	M.clear_move_override(unit, M.ZONE_REASON)

	if _debug_enabled() then
		_debug_log(
			"zone_follow:" .. state.kind .. ":" .. _unit_label(unit),
			t,
			string.format("zone follow released %s (reason=%s)", state.kind, reason),
			0,
			"info"
		)
	end

	state.active = false
	state.zone_unit = nil
	state.kind = nil
end

-- Nearest point of the zone to the vanilla follow point, on the nav mesh,
-- reachable from it and inside the leader bound. Returns nil, true when the
-- vanilla point already lies inside.
local function _zone_target(zone, follow_position, leader_position, nav_world, traverse_logic)
	local center = zone.center
	local dx, dy = follow_position.x - center.x, follow_position.y - center.y
	local dist = math.sqrt(dx * dx + dy * dy)
	local seek_radius = zone.seek_radius
	if dist <= seek_radius then
		-- A follow point on another floor is not in the zone, and the projection
		-- below needs dist > 0.
		if math.abs(follow_position.z - center.z) <= ZONE_MAX_HEIGHT_DIFF then
			return nil, true
		end
		return nil
	end

	_NavQueries = _NavQueries or require("scripts/utilities/nav_queries")

	local scale = seek_radius / dist
	local wanted = Vector3(center.x + dx * scale, center.y + dy * scale, follow_position.z)
	local target = _NavQueries.position_on_mesh(nav_world, wanted, NAV_ABOVE, NAV_BELOW, traverse_logic)
	if not target then
		return nil
	end

	if math.abs(target.z - center.z) > ZONE_MAX_HEIGHT_DIFF then
		return nil
	end

	if _distance(target, leader_position) > LEADER_MAX_DISTANCE then
		return nil
	end

	if not _NavQueries.ray_can_go(nav_world, follow_position, target, traverse_logic, NAV_RAY_ABOVE, NAV_RAY_BELOW) then
		return nil
	end

	return target, false, dist
end

local function _evaluate(unit, data, state, scan, nav_world, traverse_logic, t)
	local follow_position = data.follow_position
	local leader = data.follow_unit
	local leader_position = leader and POSITION_LOOKUP[leader]
	if not (follow_position and leader_position) then
		if state.active then
			_release(unit, state, "no_leader", t)
		end
		return
	end

	local zones = scan.zones
	local best_zone, best_target, best_shift, best_zone_dist
	for i = 1, #zones do
		local zone = zones[i]
		local target, inside, zone_dist =
			_zone_target(zone, follow_position, leader_position, nav_world, traverse_logic)
		if inside then
			if state.active then
				_release(unit, state, "follow_inside", t)
			end
			return
		end

		if target then
			local shift = _flat_distance(target, follow_position)
			-- Stickiness: keep the current zone while it stays valid.
			if zone.unit == state.zone_unit then
				shift = -1
			end
			if not best_shift or shift < best_shift then
				best_zone, best_target, best_shift, best_zone_dist = zone, target, shift, zone_dist
			end
		end
	end

	if not best_zone then
		if state.active then
			_release(unit, state, "unreachable", t)
		end
		return
	end

	local changed = not state.active or state.zone_unit ~= best_zone.unit
	if changed and state.active then
		_release(unit, state, "switch", t)
	end

	M.set_move_override(unit, best_target, M.ZONE_REASON, M.ZONE_PRIORITY, nil)
	state.active = true
	state.zone_unit = best_zone.unit
	state.kind = best_zone.kind

	if changed and _debug_enabled() then
		_debug_log(
			"zone_follow:" .. best_zone.kind .. ":" .. _unit_label(unit),
			t,
			string.format(
				"zone follow entered %s (zone_dist=%.1fm, from_follow=%.1fm)",
				best_zone.kind,
				best_zone_dist,
				_flat_distance(best_target, follow_position)
			),
			0,
			"info"
		)
	end
end

local function _update_zone_client(bot_group, unit, data, scan, nav_world, t)
	local state = _state_for(unit)
	if not scan then
		if state.active then
			_release(unit, state, "disabled", t)
		end
		return
	end

	local busy = _busy_reason(bot_group, unit, data)
	if busy then
		if state.active then
			_release(unit, state, busy, t)
		end
		state.blocked_until = t + REENTER_DELAY_S
		return
	end

	if t < state.blocked_until then
		return
	end

	if state.active and not scan.live[state.zone_unit] then
		_release(unit, state, "zone_ended", t)
	end

	if t < state.next_eval_t then
		return
	end

	state.next_eval_t = t + BOT_EVAL_INTERVAL_S
	_evaluate(unit, data, state, scan, nav_world, bot_group._traverse_logic, t)
end

local function _apply_override(unit, data, t)
	local entry = _best_override(unit, t)
	if not entry then
		return
	end

	local behavior_extension = data.behavior_extension
	if behavior_extension and behavior_extension:hold_position() then
		return
	end

	data.follow_position = _load(entry)
end

-- Runs after vanilla _update_move_targets, so data.follow_position is this
-- frame's vanilla point when the clients read it.
function M.post_update_move_targets(bot_group, bot_data, nav_world, side)
	local t = _fixed_time()
	local scan = _is_enabled() and _refresh_zones(bot_group, side, t) or nil

	for unit, data in pairs(bot_data) do
		_update_zone_client(bot_group, unit, data, scan, nav_world, t)
		_apply_override(unit, data, t)
	end
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_unit_label = deps.unit_label
	_fixed_time = deps.fixed_time
	_is_enabled = deps.is_enabled
	_NavQueries = deps.nav_queries
	_extension_system = deps.extension_system
		or function(system_name)
			local extension_manager = Managers.state and Managers.state.extension
			return extension_manager and extension_manager:system(system_name)
		end
	_unit_position = deps.unit_position or function(unit)
		return Unit.world_position(unit, 1)
	end
	_unit_forward = deps.unit_forward or function(unit)
		return Quaternion.forward(Unit.local_rotation(unit, 1))
	end
	_unit_get_data = deps.unit_get_data or function(unit, key)
		return Unit.get_data(unit, key)
	end
end

-- Called from the consolidated bot_group hook_require in BetterBots.lua.
function M.install_bot_group_hooks(BotGroup)
	if not BotGroup or rawget(BotGroup, BOT_GROUP_SENTINEL) == M then
		return
	end

	BotGroup[BOT_GROUP_SENTINEL] = M

	_mod:hook_safe(BotGroup, "_update_move_targets", function(self, bot_data, _, nav_world, side)
		M.post_update_move_targets(self, bot_data, nav_world, side)
	end)
end

M._CONSTANTS = {
	COMBAT_RELEASE_DISTANCE = COMBAT_RELEASE_DISTANCE,
	LEADER_MAX_DISTANCE = LEADER_MAX_DISTANCE,
	REENTER_DELAY_S = REENTER_DELAY_S,
	ZONE_SCAN_INTERVAL_S = ZONE_SCAN_INTERVAL_S,
	DOME_RADIUS = DOME_RADIUS,
	ZONE_EDGE_MARGIN = ZONE_EDGE_MARGIN,
	ZONE_MAX_HEIGHT_DIFF = ZONE_MAX_HEIGHT_DIFF,
}

return M

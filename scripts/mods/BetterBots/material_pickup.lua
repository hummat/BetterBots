-- Bots collect plasteel/diamantine pickups between fights (#121).
--
-- Vanilla bots never walk to crafting materials: bt_bot_conditions.can_loot
-- (bt_bot_conditions.lua:279-299, inlined at bt_bot_selector_node.lua:469-503)
-- only loots health deployables, ammo and `pickup_component.mule_pickup`.
-- This module hands a material pickup to an idle bot through the mule slot:
--   * BotBehaviorExtension._refresh_destination paths to any ALIVE mule_pickup
--     and sets behavior.interaction_unit (bot_behavior_extension.lua:708-719);
--   * BotGroup._update_mule_pickups keeps an unordered mule_pickup while it is
--     alive and within 20 m of the bot's follow position
--     (bot_group.lua:1370, 1411-1433);
--   * the "loot" BtBotInteractAction (bot_behavior_tree.lua:41-45) has no
--     action_data, so it interacts with the interactee's own type
--     (bt_bot_interact_action.lua:16-26), here "forge_material".
-- forge_material uses the plain PickupInteraction class
-- (interaction_templates.lua:470-477) whose interactor check is only "not
-- disabled" (base_interaction.lua:19-21, pickup_interaction.lua:122-144), so
-- InteractorExtension.can_interact (interactor_extension.lua:753-787) accepts
-- a bot. No interaction patch is needed. On success PickupInteraction.stop runs
-- the template's on_pickup_func (pickup_interaction.lua:8-14), which calls
-- PickupSystem.register_material_collected for any interactor
-- (small_metal_pickup.lua:12-16, pickup_system.lua:1084-1096).
local M = {}

local _mod

local function _hook_require_now(path, callback)
	local hook_require_now = _mod and _mod.hook_require_now
	if hook_require_now then
		return hook_require_now(_mod, path, callback, 4)
	end

	if _mod and _mod.warning and _mod._raw_hook_require then
		_mod:warning("BetterBots: hook_require_now_missing for " .. tostring(path))
	end
	return _mod["hook_require"](_mod, path, callback)
end

local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _bot_slot_for_unit
local _is_enabled
local _is_host_singleplay
local _pickup_radius
local _pickups_require_tag
local _pickup_recently_tagged
local _unit_get_data
local _unit_is_alive
local _broadphase_query
local _travel_distance
local _write_blackboard_component
local _blackboard_module

local BOT_GROUP_PATCH_SENTINEL = "__bb_material_pickup_bot_group_installed"
local PICKUP_SYSTEM_PATCH_SENTINEL = "__bb_material_pickup_pickup_system_installed"
local PICKUP_SYSTEM_PATH = "scripts/extension_systems/pickups/pickup_system"

-- Pickup template names (scripts/settings/pickup/pickups/consumable/{small,large}_{metal,platinum}_pickup.lua).
local MATERIAL_PICKUPS = {
	small_metal = true,
	large_metal = true,
	small_platinum = true,
	large_platinum = true,
}
-- Every material template has group = "forge_material" (small_metal_pickup.lua:5); the pickup unit
-- template registers its group as a broadphase category (pickup_unit_template.lua:9-17, 51-57) and
-- BroadphaseSystem creates one category per Pickups.by_group entry (broadphase_system.lua:18-22).
local MATERIAL_GROUP = "forge_material"
local MATERIAL_BROADPHASE_CATEGORY = { MATERIAL_GROUP }

local SCAN_INTERVAL_S = 1.5
-- Materials must lie within this distance of a living human so the bot never
-- leaves the team for one. 15 m matches vanilla's ammo follow distance
-- (AMMO_MAX_FOLLOW_DISTANCE, bot_group.lua:1233) and stays inside the 20 m window
-- in which vanilla keeps a mule_pickup (bot_group.lua:1370, 1424).
local HUMAN_LEASH_DISTANCE = 15
-- Vanilla drops a mule_pickup farther than 20 m from the bot's follow position
-- (MULE_PICKUP_MAX_DISTANCE_SQ, bot_group.lua:1370, 1424); never assign one it would clear.
local FOLLOW_MAX_DISTANCE_SQ = 400
-- The scan only takes materials within half that window, so the team can walk on 10 m
-- before vanilla drops the pickup and turns the bot around mid-walk. Human tags keep the full window.
local FOLLOW_SCAN_DISTANCE_SQ = 100
-- A material lying this far behind the leading human on the main path has been walked past.
-- Linear main-path travel distance resolves through spawn-point groups 10 m apart
-- (path_type_linear.lua:110-122, main_path_settings.lua:10), so half a group covers
-- materials beside the path.
local BEHIND_LEADER_MARGIN = 5
-- A target enemy closer than this counts as combat. bot_target_selection_template.lua:108
-- stores target_enemy_distance in metres.
local COMBAT_TARGET_DISTANCE = 10
-- A bot that has not collected its material by then likely has no path
-- (bot_behavior_extension.lua:708 skips blacklisted mule pickups).
local ASSIGNMENT_TIMEOUT_S = 20
local FAILED_PICKUP_COOLDOWN_S = 30
-- Character states in which a bot can walk to a pickup
-- (player_character_state_{walking,sprinting,jumping,falling}.lua).
local IDLE_STATES = {
	walking = true,
	sprinting = true,
	jumping = true,
	falling = true,
}

-- bot unit -> { pickup_unit, pickup_name, assigned_t, data }
local _assignment_by_bot = {}
-- pickup unit -> bot unit
local _bot_by_pickup = {}
-- pickup unit -> t until which the pickup is skipped after a timed-out assignment
local _failed_until = {}
local _next_scan_t = -math.huge
local _last_t = 0
local _bot_group_ref = setmetatable({}, { __mode = "v" })
local _query_results = {}
local _candidate_pickups = {}
local _candidate_order = {}
local _eligible_bots = {}
local _pairs_buffer = {}

local function _debug_on()
	return _debug_enabled ~= nil and _debug_enabled()
end

local function _log(key, message)
	if not _debug_on() then
		return
	end

	_debug_log(key, _fixed_time and _fixed_time() or 0, message)
end

local function _enabled()
	return _is_enabled ~= nil and _is_enabled() == true
end

local function _host_ok()
	if not _is_host_singleplay then
		return false
	end

	local ok, result = pcall(_is_host_singleplay)

	return ok and result == true
end

local function _radius()
	local radius = _pickup_radius and _pickup_radius() or nil

	return type(radius) == "number" and radius or 20
end

local function _distance_squared(a, b)
	if not (a and b) then
		return math.huge
	end

	return Vector3.distance_squared(a, b)
end

local function _pickup_alive(pickup_unit)
	return pickup_unit ~= nil and _unit_is_alive ~= nil and _unit_is_alive(pickup_unit) == true
end

local function _material_name(pickup_unit)
	if not _pickup_alive(pickup_unit) then
		return nil
	end

	local pickup_name = _unit_get_data(pickup_unit, "pickup_type")

	return MATERIAL_PICKUPS[pickup_name] and pickup_name or nil
end

local function _default_write_blackboard_component(blackboard, component_name)
	if _blackboard_module == nil then
		local ok, blackboard_module = pcall(require, "scripts/extension_systems/blackboard/utilities/blackboard")
		_blackboard_module = ok and blackboard_module or false
	end

	if _blackboard_module then
		return _blackboard_module.write_component(blackboard, component_name)
	end

	return nil
end

-- Same refresh signal mule_pickup.lua uses: _refresh_destination re-runs when
-- follow.needs_destination_refresh is set (bot_settings.lua:25-32).
local function _mark_destination_refresh(unit)
	local blackboard = BLACKBOARDS and BLACKBOARDS[unit]
	if not blackboard then
		return
	end

	local follow_component = _write_blackboard_component(blackboard, "follow")
	if follow_component then
		follow_component.needs_destination_refresh = true
	end
end

-- Cheapest combat signals already on hand: the blackboard perception component
-- (bot_settings.lua:43-64) and the aggroed enemies within 5 m that
-- BotPerceptionExtension.enemies_in_proximity returns (bot_perception_extension.lua:8, 99-101).
local function _in_combat(unit, perception_component)
	if perception_component then
		if perception_component.urgent_target_enemy or perception_component.priority_target_enemy then
			return true
		end

		local target_enemy_distance = perception_component.target_enemy_distance
		if
			perception_component.target_enemy
			and target_enemy_distance
			and target_enemy_distance < COMBAT_TARGET_DISTANCE
		then
			return true
		end
	end

	local perception_extension = ScriptUnit.has_extension(unit, "perception_system")
	if perception_extension then
		local _, num_enemies = perception_extension:enemies_in_proximity()
		if (num_enemies or 0) > 0 then
			return true
		end
	end

	return false
end

-- data is the BotGroup per-bot entry (bot_group.lua:96-119).
local function _bot_eligible(unit, data, own_pickup_unit)
	local character_state_component = data.character_state_component
	if not (character_state_component and IDLE_STATES[character_state_component.state_name]) then
		return false, "busy_state"
	end

	local pickup_component = data.pickup_component
	if not pickup_component then
		return false, "no_pickup_component"
	end

	local current_mule_pickup = pickup_component.mule_pickup
	if current_mule_pickup and current_mule_pickup ~= own_pickup_unit then
		return false, "has_mule_pickup"
	end

	if pickup_component.needs_ammo and pickup_component.ammo_pickup then
		return false, "ammo_pickup"
	end

	if pickup_component.needs_non_permanent_health and pickup_component.health_deployable then
		return false, "health_pickup"
	end

	if data.ammo_pickup_order_unit or (data.pickup_orders and next(data.pickup_orders) ~= nil) then
		return false, "pickup_order"
	end

	local perception_component = data.perception_component
	if perception_component and perception_component.target_ally_needs_aid then
		return false, "ally_needs_aid"
	end

	if _in_combat(unit, perception_component) then
		return false, "in_combat"
	end

	return true, nil
end

local function _follow_position_ok(data, pickup_position, max_distance_sq)
	local follow_position = data.follow_position

	return not follow_position or _distance_squared(follow_position, pickup_position) <= max_distance_sq
end

-- Main-path progress of a position (main_path_manager.lua:274). nil on the "open" path type
-- of expedition and horde missions (expedition_mission_templates.lua:19), where progress is
-- distance from the team rather than along a route, and outside every spawn-point group
-- (return_on_no_index, path_type_linear.lua:110-115).
local function _default_travel_distance(position)
	local main_path_manager = Managers.state and Managers.state.main_path
	if
		not (
			main_path_manager
			and main_path_manager:is_main_path_available()
			and main_path_manager:path_type() == "linear"
		)
	then
		return nil
	end

	return main_path_manager:travel_distance_from_position(position, true)
end

local function _leader_travel_distance(side)
	local human_units = side and side.valid_human_units
	local leader
	for i = 1, human_units and #human_units or 0 do
		local human_position = POSITION_LOOKUP[human_units[i]]
		local travel = human_position and _travel_distance(human_position)
		if travel and (not leader or travel > leader) then
			leader = travel
		end
	end

	return leader
end

local function _behind_leader(pickup_unit, pickup_position, leader_travel)
	local travel = leader_travel and _travel_distance(pickup_position)
	if not (travel and travel < leader_travel - BEHIND_LEADER_MARGIN) then
		return false
	end

	if _debug_on() then
		_log(
			"material_pickup_behind:" .. _unit_label(pickup_unit),
			string.format(
				"material pickup skipped %s behind the team (%.1f m behind the lead human)",
				tostring(_candidate_pickups[pickup_unit]),
				leader_travel - travel
			)
		)
	end

	return true
end

local function _release(bot_unit)
	local record = _assignment_by_bot[bot_unit]
	if not record then
		return nil
	end

	_assignment_by_bot[bot_unit] = nil
	if _bot_by_pickup[record.pickup_unit] == bot_unit then
		_bot_by_pickup[record.pickup_unit] = nil
	end

	return record
end

-- Never touches a mule_pickup that is no longer ours (a tome or pocketable
-- assignment by mule_pickup.lua, a human order, or vanilla's own clear).
local function _clear_assignment(bot_unit, reason)
	local record = _release(bot_unit)
	if not record then
		return
	end

	local data = record.data
	local pickup_component = data and data.pickup_component
	if not (pickup_component and pickup_component.mule_pickup == record.pickup_unit) then
		return
	end

	pickup_component.mule_pickup = nil
	pickup_component.mule_pickup_distance = math.huge

	local behavior_component = data.behavior_component
	if behavior_component and behavior_component.interaction_unit == record.pickup_unit then
		behavior_component.interaction_unit = nil
	end

	_mark_destination_refresh(bot_unit)
	_log(
		"material_pickup_clear:" .. tostring(reason) .. ":" .. _unit_label(bot_unit),
		"material pickup cleared " .. tostring(record.pickup_name) .. " (reason=" .. tostring(reason) .. ")"
	)
end

local function _assign(bot_unit, data, pickup_unit, pickup_name, distance, t, source)
	local pickup_component = data.pickup_component

	pickup_component.mule_pickup = pickup_unit
	pickup_component.mule_pickup_distance = distance
	_assignment_by_bot[bot_unit] = {
		pickup_unit = pickup_unit,
		pickup_name = pickup_name,
		assigned_t = t,
		data = data,
	}
	_bot_by_pickup[pickup_unit] = bot_unit
	_mark_destination_refresh(bot_unit)

	if _debug_on() then
		local label = _unit_label(bot_unit)
		_log(
			"material_pickup_assign:" .. source .. ":" .. pickup_name .. ":" .. label,
			string.format("material pickup assigned %s to %s (dist=%.1f)", pickup_name, label, distance)
		)
	end
end

local function _clear_all(reason)
	for bot_unit in pairs(_assignment_by_bot) do
		_clear_assignment(bot_unit, reason)
	end
end

local function _validate_assignments(bot_data, t)
	for bot_unit, record in pairs(_assignment_by_bot) do
		local data = bot_data and bot_data[bot_unit]
		local pickup_component = record.data and record.data.pickup_component

		if not data then
			_release(bot_unit)
		elseif not (pickup_component and pickup_component.mule_pickup == record.pickup_unit) then
			-- Someone else owns the mule slot now; forget ours without touching theirs.
			_release(bot_unit)
		elseif not _pickup_alive(record.pickup_unit) then
			_clear_assignment(bot_unit, "despawned")
		elseif _in_combat(bot_unit, data.perception_component) then
			_clear_assignment(bot_unit, "combat")
		elseif t - record.assigned_t > ASSIGNMENT_TIMEOUT_S then
			_failed_until[record.pickup_unit] = t + FAILED_PICKUP_COOLDOWN_S
			_clear_assignment(bot_unit, "timeout")
		end
	end
end

local function _pickup_taken_by_any_bot(bot_data, pickup_unit)
	if _bot_by_pickup[pickup_unit] then
		return true
	end

	for _, data in pairs(bot_data) do
		local pickup_component = data.pickup_component
		if pickup_component and pickup_component.mule_pickup == pickup_unit then
			return true
		end
	end

	return false
end

local function _pickup_permitted(pickup_unit, t)
	local failed_until = _failed_until[pickup_unit]
	if failed_until then
		if t < failed_until then
			return false
		end
		_failed_until[pickup_unit] = nil
	end

	-- pickup_require_tag gates every proactive pickup; mule_pickup.lua's sanitize would clear an untagged one.
	if _pickups_require_tag and _pickups_require_tag() then
		return _pickup_recently_tagged ~= nil and _pickup_recently_tagged(pickup_unit) == true
	end

	return true
end

-- Material pickups within HUMAN_LEASH_DISTANCE of any living human, found the way
-- vanilla finds pickups near players (Broadphase.query, bot_group.lua:1238-1244).
local function _collect_candidates(bot_group, side, bot_data, t)
	for pickup_unit in pairs(_candidate_pickups) do
		_candidate_pickups[pickup_unit] = nil
	end
	for i = #_candidate_order, 1, -1 do
		_candidate_order[i] = nil
	end

	local broadphase_system = bot_group._broadphase_system
	local broadphase = broadphase_system and broadphase_system.broadphase
	local human_units = side and side.valid_human_units
	if not (broadphase and human_units) then
		return 0
	end

	for i = 1, #human_units do
		local human_position = POSITION_LOOKUP[human_units[i]]
		if human_position then
			local num_units = _broadphase_query(
				broadphase,
				human_position,
				HUMAN_LEASH_DISTANCE,
				_query_results,
				MATERIAL_BROADPHASE_CATEGORY
			)

			for j = 1, num_units do
				local pickup_unit = _query_results[j]
				local pickup_name = not _candidate_pickups[pickup_unit] and _material_name(pickup_unit)
				if
					pickup_name
					and POSITION_LOOKUP[pickup_unit]
					and not _pickup_taken_by_any_bot(bot_data, pickup_unit)
					and _pickup_permitted(pickup_unit, t)
				then
					_candidate_pickups[pickup_unit] = pickup_name
					_candidate_order[#_candidate_order + 1] = pickup_unit
				end
			end
		end
	end

	return #_candidate_order
end

local function _sort_by_distance(a, b)
	return a.distance_sq < b.distance_sq
end

local function _scan(bot_group, bot_data, side, t)
	if _collect_candidates(bot_group, side, bot_data, t) == 0 then
		return
	end

	for i = #_eligible_bots, 1, -1 do
		_eligible_bots[i] = nil
	end
	for unit, data in pairs(bot_data) do
		if not _assignment_by_bot[unit] and POSITION_LOOKUP[unit] and _bot_eligible(unit, data, nil) then
			_eligible_bots[#_eligible_bots + 1] = unit
		end
	end

	if #_eligible_bots == 0 then
		return
	end

	local radius = _radius()
	local radius_sq = radius * radius
	local leader_travel = _leader_travel_distance(side)
	local num_pairs = 0
	for i = 1, #_candidate_order do
		local pickup_unit = _candidate_order[i]
		local pickup_position = POSITION_LOOKUP[pickup_unit]
		local passed = _behind_leader(pickup_unit, pickup_position, leader_travel)

		for k = 1, passed and 0 or #_eligible_bots do
			local bot_unit = _eligible_bots[k]
			local distance_sq = _distance_squared(POSITION_LOOKUP[bot_unit], pickup_position)
			if
				distance_sq <= radius_sq
				and _follow_position_ok(bot_data[bot_unit], pickup_position, FOLLOW_SCAN_DISTANCE_SQ)
			then
				num_pairs = num_pairs + 1
				local pair = _pairs_buffer[num_pairs]
				if not pair then
					pair = {}
					_pairs_buffer[num_pairs] = pair
				end
				pair.bot_unit = bot_unit
				pair.pickup_unit = pickup_unit
				pair.distance_sq = distance_sq
			end
		end
	end

	for i = #_pairs_buffer, num_pairs + 1, -1 do
		_pairs_buffer[i] = nil
	end
	table.sort(_pairs_buffer, _sort_by_distance)

	-- Greedy by distance: each pickup goes to its nearest still-free bot, one pickup per bot.
	for i = 1, num_pairs do
		local pair = _pairs_buffer[i]
		local bot_unit, pickup_unit = pair.bot_unit, pair.pickup_unit
		if not _assignment_by_bot[bot_unit] and not _bot_by_pickup[pickup_unit] then
			_assign(
				bot_unit,
				bot_data[bot_unit],
				pickup_unit,
				_candidate_pickups[pickup_unit],
				math.sqrt(pair.distance_sq),
				t,
				"scan"
			)
		end
	end
end

-- Driven by a hook_safe on BotGroup._update_pickups (bot_group.lua:1180-1221), which
-- runs after vanilla _update_mule_pickups and mule_pickup.lua's sync, so tomes and
-- pocketables claim their bots first.
function M.update_bot_group(bot_group, bot_data, side, t)
	_bot_group_ref.current = bot_group
	_last_t = t or _last_t

	if not (_enabled() and _host_ok()) then
		if next(_assignment_by_bot) ~= nil then
			_clear_all("disabled")
		end
		return
	end

	if not bot_data then
		return
	end

	if next(_assignment_by_bot) ~= nil then
		_validate_assignments(bot_data, _last_t)
	end

	if _last_t < _next_scan_t then
		return
	end
	_next_scan_t = _last_t + SCAN_INTERVAL_S

	_scan(bot_group, bot_data, side, _last_t)
end

local function _tag_context(bot_unit, pickup_unit)
	if not (_enabled() and _host_ok()) then
		return nil, "material_pickup_disabled"
	end

	local pickup_name = _material_name(pickup_unit)
	if not pickup_name then
		return nil, "not_material"
	end

	local bot_group = _bot_group_ref.current
	local bot_data = bot_group and bot_group:data()
	local data = bot_data and bot_data[bot_unit]
	if not data then
		return nil, "no_bot_data"
	end

	local holder = _bot_by_pickup[pickup_unit]
	if holder and holder ~= bot_unit then
		return nil, "pickup_assigned"
	end

	local own_record = _assignment_by_bot[bot_unit]
	local own_pickup_unit = own_record and own_record.pickup_unit or nil
	local eligible, reason = _bot_eligible(bot_unit, data, own_pickup_unit)
	if not eligible then
		return nil, reason
	end

	local pickup_position = POSITION_LOOKUP[pickup_unit]
	if not (pickup_position and POSITION_LOOKUP[bot_unit]) then
		return nil, "no_position"
	end

	if not _follow_position_ok(data, pickup_position, FOLLOW_MAX_DISTANCE_SQ) then
		return nil, "too_far_from_follow_position"
	end

	return data, pickup_name
end

-- Smart-tag route (#121): a human tag skips the radius slider and the human
-- leash but keeps every other eligibility rule.
function M.can_assign_tagged(bot_unit, pickup_unit)
	local data, reason = _tag_context(bot_unit, pickup_unit)

	return data ~= nil, data == nil and reason or nil
end

function M.assign_tagged(bot_unit, pickup_unit)
	local data, pickup_name = _tag_context(bot_unit, pickup_unit)
	if not data then
		return false, pickup_name
	end

	if _assignment_by_bot[bot_unit] then
		_clear_assignment(bot_unit, "retagged")
	end
	_failed_until[pickup_unit] = nil

	local distance = math.sqrt(_distance_squared(POSITION_LOOKUP[bot_unit], POSITION_LOOKUP[pickup_unit]))
	_assign(bot_unit, data, pickup_unit, pickup_name, distance, _last_t, "tag")

	return true, nil
end

function M.is_enabled()
	return _enabled()
end

function M.is_material_pickup_unit(pickup_unit)
	return _material_name(pickup_unit) ~= nil
end

-- hook_safe on PickupSystem.register_material_collected (pickup_system.lua:1084).
function M.on_material_collected(pickup_unit, interactor_unit, material_type, size)
	local holder = pickup_unit and _bot_by_pickup[pickup_unit]
	if holder then
		_release(holder)
	end

	if not _debug_on() then
		return
	end

	if not (_bot_slot_for_unit and _bot_slot_for_unit(interactor_unit)) then
		return
	end

	local material = tostring(material_type) .. "_" .. tostring(size)
	local label = _unit_label(interactor_unit)
	_log(
		"material_pickup_collected:" .. material .. ":" .. label .. ":" .. _unit_label(pickup_unit),
		"material pickup collected " .. material .. " by " .. label
	)
end

function M.install_bot_group_hooks(BotGroup)
	if not BotGroup or rawget(BotGroup, BOT_GROUP_PATCH_SENTINEL) == M then
		return
	end

	BotGroup[BOT_GROUP_PATCH_SENTINEL] = M

	-- BotGroup._update_pickups(self, bot_data, side, dt, t), called from BotGroup.update (bot_group.lua:359-375).
	_mod:hook_safe(BotGroup, "_update_pickups", function(self, bot_data, side, _dt, t)
		M.update_bot_group(self, bot_data, side, t)
	end)
end

function M.install_pickup_system_hooks(PickupSystem)
	if not PickupSystem or rawget(PickupSystem, PICKUP_SYSTEM_PATCH_SENTINEL) == M then
		return
	end

	PickupSystem[PICKUP_SYSTEM_PATCH_SENTINEL] = M

	_mod:hook_safe(
		PickupSystem,
		"register_material_collected",
		function(_self, pickup_unit, interactor_unit, material_type, size)
			M.on_material_collected(pickup_unit, interactor_unit, material_type, size)
		end
	)
end

function M.register_hooks()
	_hook_require_now(PICKUP_SYSTEM_PATH, function(PickupSystem)
		M.install_pickup_system_hooks(PickupSystem)
	end)
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_bot_slot_for_unit = deps.bot_slot_for_unit
	_is_enabled = deps.is_enabled
	_is_host_singleplay = deps.is_host_singleplay
	_pickup_radius = deps.pickup_radius
	_pickups_require_tag = deps.pickups_require_tag
	_pickup_recently_tagged = deps.pickup_recently_tagged
	_unit_get_data = deps.unit_get_data or (Unit and Unit.get_data)
	_unit_is_alive = deps.unit_is_alive or (Unit and Unit.alive)
	_broadphase_query = deps.broadphase_query
		or function(broadphase, position, radius, results, categories)
			return Broadphase.query(broadphase, position, radius, results, categories)
		end
	_travel_distance = deps.travel_distance or _default_travel_distance
	_write_blackboard_component = deps.blackboard_write_component or _default_write_blackboard_component
	_blackboard_module = nil

	_assignment_by_bot = {}
	_bot_by_pickup = {}
	_failed_until = {}
	_next_scan_t = -math.huge
	_last_t = 0
	_bot_group_ref = setmetatable({}, { __mode = "v" })
end

return M

-- scripts/mods/BetterBots/revive_priority.lua
-- Human revive priority: send the nearest bot to rescue a downed, netted, ledged or hogtied human
-- player first, with one owner per target. revive_ability.lua inits this module and forwards
-- apply_human_revive_priority (BotBehaviorExtension._verify_target_ally_aid_destination hook).
local M = {}

local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _is_feature_enabled
local _hogtied_rescue_distance
local _format_bot_id
local RESCUE_NEED_TYPES

local _human_revive_priority_by_bot = setmetatable({}, { __mode = "k" })
local _human_revive_need_type_by_bot = setmetatable({}, { __mode = "k" })
local _human_revive_owner_by_target = setmetatable({}, { __mode = "k" })
local _rescue_disabler_priority_by_bot = setmetatable({}, { __mode = "k" })

local RESCUE_INTERACTION_BY_NEED_TYPE = {
	knocked_down = "revive",
	netted = "remove_net",
	ledge = "pull_up",
	hogtied = "rescue",
}

local ATTACK_RESCUE_DISABLING_TYPES = {
	consumed = true,
	grabbed = true,
	mutant_charged = true,
	pounced = true,
	warp_grabbed = true,
}

local HUMAN_REVIVE_OWNER_LEASE = 3
local HUMAN_REVIVE_TAKEOVER_DISTANCE_MARGIN = 3
local DEFAULT_MAX_INTERACTION_DISTANCE = 2.5

-- Retry window after a failed ally path, copied from
-- BotPerceptionExtension._ally_path_allowed (bot_perception_extension.lua:615-630):
-- 3 s for allies within 5 m, rising linearly to 12 s at 15 m.
local ALLY_PATH_TIME_MIN_DISTANCE, ALLY_PATH_TIME_MAX_DISTANCE = 5, 15
local ALLY_PATH_MIN_DISTANCE_TIME, ALLY_PATH_MAX_DISTANCE_TIME = 3, 12

function M.init(deps)
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_is_feature_enabled = deps.is_feature_enabled
	_hogtied_rescue_distance = deps.hogtied_rescue_distance
	_format_bot_id = deps.format_bot_id
	RESCUE_NEED_TYPES = deps.rescue_need_types
end

local function _human_revive_priority_enabled()
	return not _is_feature_enabled or _is_feature_enabled("human_revive_priority")
end

local function _unit_alive(unit)
	if rawget(_G, "HEALTH_ALIVE") then
		return HEALTH_ALIVE[unit] == true
	end
	if rawget(_G, "ALIVE") then
		return ALIVE[unit] == true
	end

	return unit ~= nil
end

local function _unit_position(unit)
	local positions = rawget(_G, "POSITION_LOOKUP")
	return positions and positions[unit] or nil
end

local function _distance(a, b)
	if not a or not b then
		return math.huge
	end
	if rawget(_G, "Vector3") and Vector3.distance then
		return Vector3.distance(a, b)
	end

	local ax, ay, az = a.x or a[1] or 0, a.y or a[2] or 0, a.z or a[3] or 0
	local bx, by, bz = b.x or b[1] or 0, b.y or b[2] or 0, b.z or b[3] or 0
	local dx, dy, dz = ax - bx, ay - by, az - bz

	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function _distance_squared(a, b)
	if not a or not b then
		return math.huge
	end
	if rawget(_G, "Vector3") and Vector3.distance_squared then
		return Vector3.distance_squared(a, b)
	end

	local ax, ay, az = a.x or a[1] or 0, a.y or a[2] or 0, a.z or a[3] or 0
	local bx, by, bz = b.x or b[1] or 0, b.y or b[2] or 0, b.z or b[3] or 0
	local dx, dy, dz = ax - bx, ay - by, az - bz

	return dx * dx + dy * dy + dz * dz
end

local function _max_interaction_distance(interactor_extension)
	if not (interactor_extension and interactor_extension._max_interaction_distance) then
		return DEFAULT_MAX_INTERACTION_DISTANCE
	end

	local ok, distance = pcall(interactor_extension._max_interaction_distance, interactor_extension)
	if ok and type(distance) == "number" and distance > 0 then
		return distance
	end

	return DEFAULT_MAX_INTERACTION_DISTANCE
end

local function _now()
	return _fixed_time and _fixed_time() or 0
end

local function _character_state(unit)
	local unit_data_extension = ScriptUnit
		and ScriptUnit.has_extension
		and ScriptUnit.has_extension(unit, "unit_data_system")
	return unit_data_extension
		and unit_data_extension.read_component
		and unit_data_extension:read_component("character_state")
end

local function _disabled_character_state(unit)
	local unit_data_extension = ScriptUnit
		and ScriptUnit.has_extension
		and ScriptUnit.has_extension(unit, "unit_data_system")
	return unit_data_extension
		and unit_data_extension.read_component
		and unit_data_extension:read_component("disabled_character_state")
end

local function _rescue_need_type(unit)
	local character_state_component = _character_state(unit)
	local state_name = character_state_component and character_state_component.state_name
	if state_name == "knocked_down" then
		return "knocked_down", nil
	end

	if state_name == "ledge_hanging" then
		return "ledge", nil
	end

	local disabled_character_state_component = _disabled_character_state(unit)
	local disabling_type = disabled_character_state_component
		and disabled_character_state_component.is_disabled
		and disabled_character_state_component.disabling_type

	if state_name == "netted" or disabling_type == "netted" then
		return "netted", nil
	end

	if state_name == "hogtied" then
		return "hogtied", nil
	end

	local disabling_unit = disabled_character_state_component and disabled_character_state_component.disabling_unit
	if disabling_type and ATTACK_RESCUE_DISABLING_TYPES[disabling_type] and _unit_alive(disabling_unit) then
		return disabling_type, disabling_unit
	end

	return nil, nil
end

local function _nearest_bot_to(target_unit, bot_group, fallback_unit)
	local target_position = _unit_position(target_unit)
	local best_unit, best_distance = fallback_unit, math.huge
	local data = bot_group and bot_group.data and bot_group:data()

	if data then
		for bot_unit, _ in pairs(data) do
			if bot_unit ~= target_unit and _unit_alive(bot_unit) and not _rescue_need_type(bot_unit) then
				local distance = _distance(_unit_position(bot_unit), target_position)
				if distance < best_distance then
					best_unit, best_distance = bot_unit, distance
				end
			end
		end
	else
		best_distance = _distance(_unit_position(fallback_unit), target_position)
	end

	return best_unit, best_distance
end

local function _active_human_revive_owner(target_human)
	local lease = _human_revive_owner_by_target[target_human]
	if not lease then
		return nil
	end

	if not (_unit_alive(target_human) and _rescue_need_type(target_human)) then
		_human_revive_owner_by_target[target_human] = nil
		return nil
	end

	if not _unit_alive(lease.unit) then
		_human_revive_owner_by_target[target_human] = nil
		return nil
	end

	if _now() > lease.expires_at then
		_human_revive_owner_by_target[target_human] = nil
		return nil
	end

	return lease.unit
end

-- True when another bot owns this rescue or is the better rescuer for it. A
-- lease this bot holds is released when a much nearer bot should take over, so
-- that bot is not blocked by our lease while we pick a different target.
local function _rescue_covered_by_other(self_unit, target_unit, distance, bot_group)
	local owner = _active_human_revive_owner(target_unit)
	if owner and owner ~= self_unit then
		return true
	end

	local nearest_bot, nearest_distance = _nearest_bot_to(target_unit, bot_group, self_unit)
	if nearest_bot == self_unit then
		return false
	end

	if not owner then
		return true
	end

	if nearest_distance + HUMAN_REVIVE_TAKEOVER_DISTANCE_MARGIN < distance then
		_human_revive_owner_by_target[target_unit] = nil
		return true
	end

	return false
end

local function _select_rescue_from_units(units, self_unit, self_position, bot_group)
	if not units then
		return nil, nil, nil, math.huge, 0
	end

	local best_unit, best_need_type, best_disabler_unit, best_distance = nil, nil, nil, math.huge
	local unit_count = #units

	for i = 1, unit_count do
		local ally_unit = units[i]
		local need_type, disabler_unit
		if ally_unit ~= self_unit and _unit_alive(ally_unit) then
			need_type, disabler_unit = _rescue_need_type(ally_unit)
		end
		if need_type then
			local distance = _distance(self_position, _unit_position(ally_unit))
			if distance < best_distance then
				if _rescue_covered_by_other(self_unit, ally_unit, distance, bot_group) then
					if _debug_enabled and _debug_enabled() then
						_debug_log(
							"rescue_candidate_covered:" .. _unit_label(ally_unit) .. ":" .. _unit_label(self_unit),
							_fixed_time(),
							"["
								.. _format_bot_id(self_unit)
								.. "] rescue candidate left to another bot: target="
								.. _unit_label(ally_unit)
								.. " need_type="
								.. tostring(need_type)
						)
					end
				else
					best_unit, best_need_type, best_disabler_unit, best_distance =
						ally_unit, need_type, disabler_unit, distance
				end
			end
		end
	end

	return best_unit, best_need_type, best_disabler_unit, best_distance, unit_count
end

-- Same owner lookup vanilla perception uses to split humans from bots
-- (bot_perception_extension.lua:385-386).
local function _is_human_controlled_unit(unit)
	local player = Managers.state.player_unit_spawn:owner(unit)
	return player ~= nil and player:is_human_controlled()
end

-- True while vanilla would still ignore this ally after a failed path to it.
-- cb_ally_path_result stamps ignore_ally_from with gameplay time
-- (bot_behavior_extension.lua:981-1000); the wait mirrors _ally_path_allowed.
local function _ally_path_retry_pending(behavior_extension, ally_unit, distance)
	local path_status = behavior_extension:ally_path_status(ally_unit)
	if not (path_status and path_status.failed) then
		return false
	end

	local p = (distance - ALLY_PATH_TIME_MIN_DISTANCE) / (ALLY_PATH_TIME_MAX_DISTANCE - ALLY_PATH_TIME_MIN_DISTANCE)
	p = math.min(math.max(p, 0), 1)
	local wait_time = ALLY_PATH_MIN_DISTANCE_TIME + (ALLY_PATH_MAX_DISTANCE_TIME - ALLY_PATH_MIN_DISTANCE_TIME) * p

	return Managers.time:time("gameplay") <= path_status.ignore_ally_from + wait_time
end

-- Returns nil when this bot may go rescue the hogtied ally, otherwise the gate that blocks it.
local function _hogtied_rescue_block_reason(behavior_extension, self_unit, ally_unit, ally_position, distance)
	-- Vanilla only aids allies where liquid areas allow bot assistance (bot_perception_extension.lua:388-390).
	local liquid_area_system = Managers.state.extension:system("liquid_area_system")
	if liquid_area_system and not liquid_area_system:is_bots_allowed_to_assist_at_position(ally_position) then
		return "liquid"
	end

	if _ally_path_retry_pending(behavior_extension, ally_unit, distance) then
		return "path_failed"
	end

	-- InteractorExtension.can_interact fails while another unit is rescuing the ally
	-- (player_interactee_extension.lua:86) or the ally is no longer hogtied
	-- (rescue_interaction.lua:12-17); do_rescue_hogtied gates on the same call.
	local interactor_extension = ScriptUnit.extension(self_unit, "interactor_system")
	if not interactor_extension:can_interact(ally_unit, "rescue") then
		return "interaction_unavailable"
	end

	return nil
end

-- Hogtied allies (players respawned tied up at a respawn beacon,
-- respawn_beacon_extension.lua:120) stay in side.player_units but SideSystem drops
-- them from valid_player_units and valid_human_units (side_system.lua:404-427).
-- Vanilla perception scans only valid_player_units (bot_perception_extension.lua:377-381),
-- so its "hogtied" need type (bot_perception_extension.lua:517-518) and the
-- do_rescue_hogtied BT node (bt_bot_selector_node.lua:316-391) never fire without this scan.
-- Returns the nearest eligible hogtied human and the nearest eligible hogtied bot.
local function _select_hogtied_rescues(side, self_unit, self_position, bot_group, behavior_extension)
	local max_distance = _hogtied_rescue_distance and _hogtied_rescue_distance() or 0
	local units = side and side.player_units
	if not units or max_distance <= 0 then
		return nil, math.huge, nil, math.huge
	end

	local best_human, best_human_distance, best_bot, best_bot_distance = nil, math.huge, nil, math.huge

	for i = 1, #units do
		local ally_unit = units[i]
		if ally_unit ~= self_unit and _unit_alive(ally_unit) and _rescue_need_type(ally_unit) == "hogtied" then
			local ally_position = _unit_position(ally_unit)
			local distance = _distance(self_position, ally_position)
			local reason
			if distance > max_distance then
				reason = "distance"
			else
				reason = _hogtied_rescue_block_reason(behavior_extension, self_unit, ally_unit, ally_position, distance)
			end

			if reason then
				if _debug_enabled and _debug_enabled() then
					_debug_log(
						"hogtied_rescue_skip:"
							.. reason
							.. ":"
							.. _unit_label(ally_unit)
							.. ":"
							.. _unit_label(self_unit),
						_fixed_time(),
						"["
							.. _format_bot_id(self_unit)
							.. "] hogtied rescue skipped: target="
							.. _unit_label(ally_unit)
							.. " reason="
							.. reason
							.. " distance="
							.. string.format("%.1f", distance)
							.. " cap="
							.. tostring(max_distance),
						5
					)
				end
			elseif not _rescue_covered_by_other(self_unit, ally_unit, distance, bot_group) then
				if _is_human_controlled_unit(ally_unit) then
					if distance < best_human_distance then
						best_human, best_human_distance = ally_unit, distance
					end
				elseif distance < best_bot_distance then
					best_bot, best_bot_distance = ally_unit, distance
				end
			end
		end
	end

	return best_human, best_human_distance, best_bot, best_bot_distance
end

-- Humans come first, but one already covered by another bot is skipped so this
-- bot keeps (or picks) the best remaining rescue instead of dropping it. Order:
-- disabled humans, hogtied humans, disabled bots, hogtied bots.
local function _select_rescue_target(side, self_unit, self_position, bot_group, behavior_extension)
	local target_unit, need_type, disabler_unit, distance, unit_count =
		_select_rescue_from_units(side and side.valid_human_units, self_unit, self_position, bot_group)
	if target_unit then
		return target_unit, need_type, disabler_unit, distance, unit_count, "human"
	end

	local hogtied_human, hogtied_human_distance, hogtied_bot, hogtied_bot_distance =
		_select_hogtied_rescues(side, self_unit, self_position, bot_group, behavior_extension)
	if hogtied_human then
		return hogtied_human, "hogtied", nil, hogtied_human_distance, unit_count, "human"
	end

	target_unit, need_type, disabler_unit, distance, unit_count =
		_select_rescue_from_units(side and side.valid_player_units, self_unit, self_position, bot_group)
	if target_unit then
		return target_unit, need_type, disabler_unit, distance, unit_count
	end

	if hogtied_bot then
		return hogtied_bot, "hogtied", nil, hogtied_bot_distance, unit_count, "bot"
	end

	return nil
end

local function _clear_human_revive_priority(unit, behavior_component, perception_component, follow_component)
	local previous_target = _human_revive_priority_by_bot[unit]
	local previous_need_type = _human_revive_need_type_by_bot[unit]
	local previous_disabler = _rescue_disabler_priority_by_bot[unit]
	if not previous_target then
		return false
	end

	_human_revive_priority_by_bot[unit] = nil
	_human_revive_need_type_by_bot[unit] = nil
	_rescue_disabler_priority_by_bot[unit] = nil
	local lease = _human_revive_owner_by_target[previous_target]
	if lease and lease.unit == unit then
		_human_revive_owner_by_target[previous_target] = nil
	end
	if behavior_component then
		behavior_component.revive_with_urgent_target = false
		if behavior_component.interaction_unit == previous_target then
			behavior_component.interaction_unit = nil
		end
	end
	if perception_component and perception_component.target_ally == previous_target then
		perception_component.target_ally = nil
		perception_component.target_ally_distance = math.huge
		perception_component.target_ally_needs_aid = false
		perception_component.target_ally_need_type = "n/a"
		perception_component.force_aid = false
		if previous_disabler then
			if perception_component.target_enemy == previous_disabler then
				perception_component.target_enemy = nil
			end
			if perception_component.priority_target_enemy == previous_disabler then
				perception_component.priority_target_enemy = nil
			end
			if perception_component.urgent_target_enemy == previous_disabler then
				perception_component.urgent_target_enemy = nil
			end
			if perception_component.priority_target_disabled_ally == previous_target then
				perception_component.priority_target_disabled_ally = nil
			end
		end
	end
	if follow_component then
		follow_component.needs_destination_refresh = true
	end

	if previous_disabler and _debug_enabled and _debug_enabled() and not _rescue_need_type(previous_target) then
		_debug_log(
			"rescue_disabled_clear:" .. _unit_label(unit) .. ":" .. _unit_label(previous_target),
			_fixed_time(),
			"["
				.. _format_bot_id(unit)
				.. "] rescue disabled state cleared: target="
				.. _unit_label(previous_target)
				.. " need_type="
				.. tostring(previous_need_type)
		)
	end

	return true
end

local function _claim_human_revive_owner(unit, target_human)
	_human_revive_owner_by_target[target_human] = {
		unit = unit,
		expires_at = _now() + HUMAN_REVIVE_OWNER_LEASE,
	}
end

local function _suppress_combat_targets_for_rescue(perception_component)
	perception_component.target_enemy = nil
	perception_component.target_enemy_distance = math.huge
	perception_component.opportunity_target_enemy = nil
	perception_component.priority_target_enemy = nil
	perception_component.urgent_target_enemy = nil
end

local function _open_reachable_rescue_interaction(unit, behavior_component, target_ally, need_type)
	if not (unit and behavior_component and target_ally and RESCUE_NEED_TYPES[need_type]) then
		return false
	end

	local interaction_type = RESCUE_INTERACTION_BY_NEED_TYPE[need_type]
	local interactor_extension = ScriptUnit
		and ScriptUnit.has_extension
		and ScriptUnit.has_extension(unit, "interactor_system")
	if not (interaction_type and interactor_extension and interactor_extension.can_interact) then
		return false
	end

	local ok, can_interact =
		pcall(interactor_extension.can_interact, interactor_extension, target_ally, interaction_type)
	if not ok or not can_interact then
		return false
	end

	local distance_squared = _distance_squared(_unit_position(unit), _unit_position(target_ally))
	local max_interaction_distance = _max_interaction_distance(interactor_extension)
	if distance_squared > max_interaction_distance * max_interaction_distance then
		return false
	end

	local target_ally_aid_destination = behavior_component.target_ally_aid_destination
	local self_position = _unit_position(unit)
	if not (target_ally_aid_destination and target_ally_aid_destination.store and self_position) then
		return false
	end

	behavior_component.interaction_unit = target_ally
	target_ally_aid_destination:store(self_position)

	if _debug_enabled and _debug_enabled() then
		_debug_log(
			"human_revive_interact_ready:" .. _unit_label(unit) .. ":" .. _unit_label(target_ally),
			_fixed_time(),
			"["
				.. _format_bot_id(unit)
				.. "] rescue interaction opened: target="
				.. _unit_label(target_ally)
				.. " need_type="
				.. tostring(need_type)
				.. " interaction="
				.. tostring(interaction_type)
		)
	end

	return true
end

function M.apply_human_revive_priority(self, unit)
	local behavior_component = self and self._behavior_component
	local perception_component = self and self._perception_component
	local follow_component = self and self._follow_component
	if not unit or not behavior_component or not perception_component then
		return false
	end

	if not _human_revive_priority_enabled() then
		return _clear_human_revive_priority(unit, behavior_component, perception_component, follow_component)
	end

	if _rescue_need_type(unit) then
		return _clear_human_revive_priority(unit, behavior_component, perception_component, follow_component)
	end

	local self_position = _unit_position(unit)
	local target_ally, need_type, disabler_unit, distance, ally_count, target_kind =
		_select_rescue_target(self and self._side, unit, self_position, self and self._bot_group, self)
	if not target_ally then
		return _clear_human_revive_priority(unit, behavior_component, perception_component, follow_component)
	end

	perception_component.target_ally = target_ally
	perception_component.target_ally_distance = distance
	perception_component.target_ally_need_type = need_type
	if disabler_unit then
		perception_component.target_ally_needs_aid = false
		perception_component.target_enemy = disabler_unit
		perception_component.priority_target_enemy = disabler_unit
		perception_component.urgent_target_enemy = disabler_unit
		perception_component.priority_target_disabled_ally = target_ally
		behavior_component.revive_with_urgent_target = false
	elseif need_type == "hogtied" then
		-- Hogtied allies take no damage from non-instakill attacks (attack.lua:516-521) and
		-- vanilla leaves "hogtied" out of PRIORITY_AID_TYPES (bot_perception_extension.lua:306-310).
		-- Keep combat targets and skip the urgent flags: the bot clears the beacon guards first,
		-- then paths through the non-urgent ally-aid branch of _refresh_destination
		-- (bot_behavior_extension.lua:701-705), which also sets interaction_unit for the
		-- do_rescue_hogtied node.
		perception_component.target_ally_needs_aid = true
		perception_component.force_aid = false
		behavior_component.revive_with_urgent_target = false
		if follow_component and _human_revive_priority_by_bot[unit] ~= target_ally then
			follow_component.needs_destination_refresh = true
		end

		_open_reachable_rescue_interaction(unit, behavior_component, target_ally, need_type)
	else
		perception_component.target_ally_needs_aid = true
		perception_component.force_aid = true
		_suppress_combat_targets_for_rescue(perception_component)
		behavior_component.revive_with_urgent_target = true
		if follow_component then
			follow_component.needs_destination_refresh = true
		end

		local bot_group = self and self._bot_group
		if bot_group and bot_group.register_ally_needs_aid_priority then
			bot_group:register_ally_needs_aid_priority(unit, target_ally)
		end

		_open_reachable_rescue_interaction(unit, behavior_component, target_ally, need_type)
	end

	_human_revive_priority_by_bot[unit] = target_ally
	_human_revive_need_type_by_bot[unit] = need_type
	_rescue_disabler_priority_by_bot[unit] = disabler_unit
	_claim_human_revive_owner(unit, target_ally)

	if _debug_enabled and _debug_enabled() then
		local reason = target_kind == "human" and ally_count == 1 and "mission_critical" or "ally_rescue"
		local mode = disabler_unit and "disabler"
			or need_type == "hogtied" and "non_urgent_interaction"
			or "interaction"
		_debug_log(
			"human_revive_priority:" .. _unit_label(unit) .. ":" .. _unit_label(target_ally),
			_fixed_time(),
			"["
				.. _format_bot_id(unit)
				.. "] rescue priority assigned: target="
				.. _unit_label(target_ally)
				.. " reason="
				.. reason
				.. " need_type="
				.. tostring(need_type)
				.. " mode="
				.. mode
				.. " target_kind="
				.. tostring(target_kind)
				.. " distance="
				.. tostring(distance)
				.. (disabler_unit and " disabler=" .. _unit_label(disabler_unit) or "")
				.. (need_type == "hogtied" and " cap=" .. tostring(_hogtied_rescue_distance()) or "")
		)
	end

	return true
end

return M

-- Condition patch: wraps the bot BT conditions that non-generated selectors
-- still look up by name through bt_conditions (wrong_slot_for_target_type,
-- bot_in_melee_range, has_target_and_ammo_greater_than, should_vent_overheat).
-- can_activate_ability is not patched: the generated bot root selector
-- (bt_bot_selector_node.lua) inlines it, so a replacement never runs. Combat
-- abilities activate through ability_queue instead.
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
local _is_daemonhost_avoidance_enabled
local _logged_dh_avoidance_off = false

local _Debug

local _patched_bt_bot_conditions
local _patched_bt_conditions
local _wrap_engine_field
local _wrap_fallback_warned = false

-- Condition tables are patched by direct field replacement (DMF convention for
-- required condition tables), so DMF never restores them on reload and the live
-- field still holds the previous load's wrapper. The registry behind this dep
-- unwraps back to what we originally wrapped (#116).
local function _wrap(target, key, make_wrapper)
	if _wrap_engine_field then
		return _wrap_engine_field(target, key, make_wrapper)
	end

	if not _wrap_fallback_warned then
		_wrap_fallback_warned = true
		if _mod and _mod.warning then
			_mod:warning("BetterBots: condition_patch missing wrap_engine_field dep; reload safety disabled")
		end
	end

	local original = target[key]
	if original == nil then
		return nil
	end

	local wrapper = make_wrapper(original)
	if type(wrapper) == "function" then
		target[key] = wrapper
	end

	return original
end

local CONDITIONS_PATCH_VERSION
local NORMAL_RANGED_AMMO_THRESHOLD = 0.5
local _bot_ranged_ammo_threshold
local _is_non_aggroed_daemonhost
local _daemonhost_state
local _is_near_daemonhost
local _is_position_near_daemonhost
local _warp_vent_window

local DAEMONHOST_BREED_NAMES = {
	chaos_daemonhost = true,
	chaos_mutator_daemonhost = true,
}

-- Returns true when the bot's current target_enemy is a non-aggroed
-- daemonhost. O(1) — no proximity scan needed since we only check
-- the single target the bot is already committed to attacking.
local function _is_dormant_daemonhost_target(_unit, blackboard) -- luacheck: ignore 212/_unit
	local perception = blackboard and blackboard.perception
	local target_enemy = perception and perception.target_enemy
	if not target_enemy or not ALIVE[target_enemy] then
		return false
	end

	local target_data_ext = ScriptUnit.has_extension(target_enemy, "unit_data_system")
	local breed = target_data_ext and target_data_ext:breed()
	if not (breed and DAEMONHOST_BREED_NAMES[breed.name]) then
		return false
	end

	if _is_non_aggroed_daemonhost then
		return _is_non_aggroed_daemonhost(target_enemy)
	end

	local target_bb = BLACKBOARDS and BLACKBOARDS[target_enemy]
	local target_perception = target_bb and target_bb.perception
	return not (target_perception and target_perception.aggro_state == "aggroed")
end

local function _is_close_to_dormant_daemonhost(unit)
	local dh_avoidance = not _is_daemonhost_avoidance_enabled or _is_daemonhost_avoidance_enabled()
	return dh_avoidance and _is_near_daemonhost and _is_near_daemonhost(unit) or false
end

local function _is_target_near_dormant_daemonhost(unit, blackboard)
	local dh_avoidance = not _is_daemonhost_avoidance_enabled or _is_daemonhost_avoidance_enabled()
	if not (dh_avoidance and _is_position_near_daemonhost) then
		return false
	end

	local perception = blackboard and blackboard.perception
	local target_enemy = perception and perception.target_enemy
	local target_position = target_enemy and POSITION_LOOKUP and POSITION_LOOKUP[target_enemy] or nil
	if not (target_enemy and ALIVE[target_enemy] and target_position) then
		return false
	end

	return _is_position_near_daemonhost(unit, target_position)
end

local function _daemonhost_target_details(blackboard)
	local perception = blackboard and blackboard.perception
	local target_enemy = perception and perception.target_enemy or nil
	local breed_name

	if target_enemy then
		local target_data_ext = ScriptUnit.has_extension(target_enemy, "unit_data_system")
		local breed = target_data_ext and target_data_ext:breed()
		breed_name = breed and breed.name or nil
	end

	if not (breed_name and DAEMONHOST_BREED_NAMES[breed_name]) then
		return nil
	end

	local aggro_state, stage
	if _daemonhost_state then
		aggro_state, stage = _daemonhost_state(target_enemy)
	end

	local dormant
	if _is_non_aggroed_daemonhost then
		dormant = _is_non_aggroed_daemonhost(target_enemy)
	end

	return {
		breed_name = breed_name,
		aggro_state = aggro_state or "missing",
		stage = stage,
		dormant = dormant,
	}
end

local function _format_daemonhost_target_details(details)
	if not details then
		return nil
	end

	return "target="
		.. tostring(details.breed_name)
		.. " stage="
		.. tostring(details.stage ~= nil and details.stage or "missing")
		.. " aggro_state="
		.. tostring(details.aggro_state or "missing")
		.. " dormant="
		.. tostring(details.dormant)
end

local _last_target_type_switch_by_unit = setmetatable({}, { __mode = "k" })
-- The lowered ammo gate is static config; log it once per bot and threshold, not on a timer.
local _logged_ammo_threshold_by_unit = setmetatable({}, { __mode = "k" })
local TARGET_TYPE_SWITCH_DEBOUNCE_S = 1.0

local function _target_is_high_priority_switch_candidate(target_enemy)
	if not (target_enemy and ALIVE[target_enemy]) then
		return false
	end

	local unit_data_extension = ScriptUnit.has_extension(target_enemy, "unit_data_system")
	local breed = unit_data_extension and unit_data_extension:breed()
	local tags = breed and breed.tags

	return tags and (tags.elite or tags.special or tags.monster) or false
end

local function _should_debounce_target_type_switch(unit, blackboard, condition_args)
	local target_type = condition_args and condition_args.target_type
	if target_type ~= "melee" and target_type ~= "ranged" then
		return false
	end

	local previous = _last_target_type_switch_by_unit[unit]
	if not previous or previous.target_type == target_type then
		return false
	end

	local fixed_t = _fixed_time()
	local elapsed = fixed_t - previous.fixed_t
	if elapsed >= TARGET_TYPE_SWITCH_DEBOUNCE_S then
		return false
	end

	local perception = blackboard and blackboard.perception
	local target_enemy = perception and perception.target_enemy
	if _target_is_high_priority_switch_candidate(target_enemy) then
		return false
	end

	return true, previous, elapsed
end

local function _remember_target_type_switch(unit, blackboard, condition_args)
	local target_type = condition_args and condition_args.target_type
	if target_type ~= "melee" and target_type ~= "ranged" then
		return
	end

	local perception = blackboard and blackboard.perception
	_last_target_type_switch_by_unit[unit] = {
		fixed_t = _fixed_time(),
		target_type = target_type,
		target_enemy = perception and perception.target_enemy or nil,
	}
end

local function _override_ranged_ammo_condition_args(unit, condition_args)
	if not condition_args or condition_args.ammo_percentage ~= NORMAL_RANGED_AMMO_THRESHOLD then
		return condition_args
	end

	local threshold = _bot_ranged_ammo_threshold and _bot_ranged_ammo_threshold() or 0.20
	local adjusted_args = {}
	for key, value in pairs(condition_args) do
		adjusted_args[key] = value
	end
	adjusted_args.ammo_percentage = threshold

	if _debug_enabled() and _logged_ammo_threshold_by_unit[unit] ~= threshold then
		_logged_ammo_threshold_by_unit[unit] = threshold
		_debug_log(
			"ranged_ammo_threshold_override:" .. _unit_label(unit),
			_fixed_time(),
			"ranged ammo gate lowered from "
				.. string.format("%.0f%%", NORMAL_RANGED_AMMO_THRESHOLD * 100)
				.. " to "
				.. string.format("%.0f%%", threshold * 100)
		)
	end

	return adjusted_args
end

local function _install_condition_patch(conditions, patched_set, patch_label)
	if not conditions or patched_set[conditions] then
		return
	end

	-- #30: fix should_vent_overheat hysteresis. Vanilla checks
	-- scratchpad.reloading which is never set (BtBotReloadAction sets
	-- scratchpad.is_reloading — key mismatch). Use is_running instead.
	if conditions.should_vent_overheat then
		local Overheat = require("scripts/utilities/overheat")
		conditions.should_vent_overheat = function(
			unit,
			blackboard,
			_scratchpad, -- luacheck: ignore 212
			condition_args,
			_action_data, -- luacheck: ignore 212
			is_running
		)
			local perception_component = blackboard.perception
			if perception_component.target_enemy_type == "melee" then
				return false
			end
			local overheat_percentage =
				Overheat.slot_percentage(unit, "slot_secondary", condition_args.overheat_limit_type)
			local start_min = condition_args.start_min_percentage
			local stop = condition_args.stop_percentage
			-- #38: peril-scaling psyker talents vent later and keep more peril.
			if _warp_vent_window then
				start_min, stop = _warp_vent_window(unit, start_min, stop, overheat_percentage, is_running)
			end
			if is_running then
				return overheat_percentage >= stop
			else
				return overheat_percentage >= start_min and overheat_percentage <= condition_args.start_max_percentage
			end
		end
	end

	-- #17: suppress direct melee against a non-aggroed daemonhost target.
	-- Mixed-target melee stays available so bots can still defend themselves;
	-- ranged, blitzes, abilities, and charge endpoints carry the broader
	-- daemonhost safety gates.
	_wrap(conditions, "bot_in_melee_range", function(orig_bot_in_melee_range)
		return function(unit, blackboard, scratchpad, condition_args, action_data, is_running)
			local dh_avoidance = not _is_daemonhost_avoidance_enabled or _is_daemonhost_avoidance_enabled()
			if not dh_avoidance and not _logged_dh_avoidance_off and _debug_enabled() then
				_logged_dh_avoidance_off = true
				_debug_log(
					"dh_avoidance_off:combat",
					_fixed_time(),
					"DH combat avoidance disabled by setting",
					nil,
					"info"
				)
			end
			if dh_avoidance and _is_dormant_daemonhost_target(unit, blackboard) then
				if _debug_enabled() then
					local details = _format_daemonhost_target_details(_daemonhost_target_details(blackboard))
					_debug_log(
						"dh_suppress_melee:" .. _unit_label(unit),
						_fixed_time(),
						"melee suppressed (target is dormant daemonhost" .. (details and ", " .. details or "") .. ")"
					)
				end
				return false
			end
			return orig_bot_in_melee_range(unit, blackboard, scratchpad, condition_args, action_data, is_running)
		end
	end)

	_wrap(conditions, "has_target_and_ammo_greater_than", function(orig_has_target_and_ammo)
		return function(unit, blackboard, scratchpad, condition_args, action_data, is_running)
			local dh_avoidance = not _is_daemonhost_avoidance_enabled or _is_daemonhost_avoidance_enabled()
			if _is_close_to_dormant_daemonhost(unit) then
				if _debug_enabled() then
					_debug_log(
						"dh_suppress_ranged_nearby:" .. _unit_label(unit),
						_fixed_time(),
						"ranged suppressed (daemonhost nearby)"
					)
				end
				return false
			end
			if dh_avoidance and _is_dormant_daemonhost_target(unit, blackboard) then
				if _debug_enabled() then
					local details = _format_daemonhost_target_details(_daemonhost_target_details(blackboard))
					_debug_log(
						"dh_suppress_ranged:" .. _unit_label(unit),
						_fixed_time(),
						"ranged suppressed (target is dormant daemonhost" .. (details and ", " .. details or "") .. ")"
					)
				end
				return false
			end
			if _is_target_near_dormant_daemonhost(unit, blackboard) then
				if _debug_enabled() then
					_debug_log(
						"dh_suppress_ranged_target_near:" .. _unit_label(unit),
						_fixed_time(),
						"ranged suppressed (target near dormant daemonhost)"
					)
				end
				return false
			end
			local adjusted_args = _override_ranged_ammo_condition_args(unit, condition_args)
			local result =
				orig_has_target_and_ammo(unit, blackboard, scratchpad, adjusted_args, action_data, is_running)
			-- Log only permits the lowered gate decided, i.e. vanilla's 50% gate refuses the same check.
			if
				result
				and adjusted_args ~= condition_args
				and _debug_enabled()
				and not orig_has_target_and_ammo(unit, blackboard, scratchpad, condition_args, action_data, is_running)
			then
				_debug_log(
					"ranged_ammo_override_active:" .. _unit_label(unit),
					_fixed_time(),
					"ranged permitted with lowered ammo gate (threshold="
						.. string.format("%.0f%%", adjusted_args.ammo_percentage * 100)
						.. ")",
					10
				)
			end
			return result
		end
	end)

	_wrap(conditions, "wrong_slot_for_target_type", function(orig_wrong_slot_for_target_type)
		return function(unit, blackboard, scratchpad, condition_args, action_data, is_running)
			local result =
				orig_wrong_slot_for_target_type(unit, blackboard, scratchpad, condition_args, action_data, is_running)

			if result then
				local suppressed, previous, elapsed =
					_should_debounce_target_type_switch(unit, blackboard, condition_args)
				if suppressed then
					if _debug_enabled and _debug_enabled() then
						local target_type = condition_args and condition_args.target_type or "unknown"
						local previous_target_type = previous and previous.target_type or "unknown"
						local bot_slot = _Debug and _Debug.bot_slot_for_unit and _Debug.bot_slot_for_unit(unit)
							or "unknown"
						_debug_log(
							"target_type_switch_debounce:"
								.. _unit_label(unit)
								.. ":"
								.. tostring(previous_target_type)
								.. "->"
								.. tostring(target_type),
							_fixed_time(),
							"bot "
								.. tostring(bot_slot)
								.. " suppressed opposite-type switch "
								.. tostring(previous_target_type)
								.. " -> "
								.. tostring(target_type)
								.. " (elapsed="
								.. string.format("%.2fs", elapsed)
								.. ")",
							nil,
							"debug"
						)
					end

					return false
				end

				_remember_target_type_switch(unit, blackboard, condition_args)
			end

			if result and _debug_enabled and _debug_enabled() then
				local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
				local inventory_component = unit_data_extension and unit_data_extension:read_component("inventory")
					or nil
				local wielded_slot = inventory_component and inventory_component.wielded_slot or "unknown"
				local wanted_slot = action_data and action_data.wanted_slot or "unknown"
				local target_type = condition_args and condition_args.target_type or "unknown"
				local bot_slot = _Debug and _Debug.bot_slot_for_unit and _Debug.bot_slot_for_unit(unit) or "unknown"

				_debug_log(
					"wrong_slot_for_target_type:" .. _unit_label(unit),
					_fixed_time(),
					"bot "
						.. tostring(bot_slot)
						.. " wrong slot for "
						.. tostring(target_type)
						.. " target (wielded="
						.. tostring(wielded_slot)
						.. ", wanted="
						.. tostring(wanted_slot)
						.. ")",
					nil,
					"debug"
				)
			end

			return result
		end
	end)

	patched_set[conditions] = true

	if _debug_enabled() then
		_debug_log(
			"condition_patch:" .. patch_label .. ":" .. tostring(conditions),
			0,
			"patched " .. patch_label .. " (version=" .. CONDITIONS_PATCH_VERSION .. ")"
		)
	end
end

local M = {}

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_patched_bt_bot_conditions = deps.patched_bt_bot_conditions
	_patched_bt_conditions = deps.patched_bt_conditions
	_wrap_engine_field = deps.wrap_engine_field
	CONDITIONS_PATCH_VERSION = deps.CONDITIONS_PATCH_VERSION
	_is_daemonhost_avoidance_enabled = deps.is_daemonhost_avoidance_enabled
	_warp_vent_window = deps.warp_vent_window
	_is_near_daemonhost = deps.is_near_daemonhost
	_is_position_near_daemonhost = deps.is_position_near_daemonhost
	local shared_rules = deps.shared_rules or {}
	DAEMONHOST_BREED_NAMES = shared_rules.DAEMONHOST_BREED_NAMES or DAEMONHOST_BREED_NAMES
	_is_non_aggroed_daemonhost = shared_rules.is_non_aggroed_daemonhost
	_daemonhost_state = shared_rules.daemonhost_state
	_last_target_type_switch_by_unit = setmetatable({}, { __mode = "k" })
	_logged_ammo_threshold_by_unit = setmetatable({}, { __mode = "k" })
end

function M.wire(deps)
	_Debug = deps.Debug
	_bot_ranged_ammo_threshold = deps.bot_ranged_ammo_threshold
end

-- Exposed for testing; not part of the public API.
M._install_condition_patch = _install_condition_patch
M._is_dormant_daemonhost_target = _is_dormant_daemonhost_target

function M.register_hooks()
	_hook_require_now("scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions", function(conditions)
		_install_condition_patch(conditions, _patched_bt_bot_conditions, "bt_bot_conditions")
	end)

	_hook_require_now("scripts/extension_systems/behavior/utilities/bt_conditions", function(conditions)
		_install_condition_patch(conditions, _patched_bt_conditions, "bt_conditions")
	end)
end

return M

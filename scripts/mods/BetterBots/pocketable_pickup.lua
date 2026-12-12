local M = {}

local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _state_by_unit
local _build_context
local _pickups
local _is_enabled
local _human_units
local _allied_units
local _script_unit_has_extension
local _visual_loadout_api
local _health
local _ammo
local _unit_get_data
local _human_slot_scan_cache
local _com_wheel
local _is_broker_syringe_enabled

local WIELD_TIMEOUT_S = 2
local USE_TIMEOUT_S = 3
local RETRY_DELAY_S = 1
local MEDICAL_HEALTH_THRESHOLD = 0.60
local MEDICAL_CORRUPTION_THRESHOLD = 0.15
local AMMO_THRESHOLD = 0.30
-- Crates place where the camera looks: a 2 m ray along the view, then a 2 m ray
-- down from its end, and the hit needs an upward normal (place_configuration
-- distance 2, ammo_cache_pocketable.lua:28-30; aim_placement.lua:57-75). Bots
-- look level, and an Ogryn's camera sits about 2.2 m up (ogryn_breed.lua:14,48), so
-- the down ray stops short of flat floor and the place action cancels at once
-- (action_place_base.lua:34-54). Aiming at the floor 1.5 m ahead pitches the
-- camera down far enough for every class.
local PLACE_AIM_FLOOR_DISTANCE = 1.5
-- Lets the camera turn before the place input: the action reads it once at start
-- (action_place_base.lua:20-23, :124-128).
local PLACE_AIM_SETTLE_S = 0.2
local SUPPORTED_PICKUPS = {
	ammo_cache_pocketable = {
		kind = "ammo_crate",
		slot_name = "slot_pocketable",
		wield_input = "wield_3",
		use_input = "place",
	},
	medical_crate_pocketable = {
		kind = "medical_crate",
		slot_name = "slot_pocketable",
		wield_input = "wield_3",
		use_input = "place",
	},
	syringe_ability_boost_pocketable = {
		kind = "stim",
		slot_name = "slot_pocketable_small",
		wield_input = "wield_4",
		use_input = "use_self",
	},
	syringe_power_boost_pocketable = {
		kind = "stim",
		slot_name = "slot_pocketable_small",
		wield_input = "wield_4",
		use_input = "use_self",
	},
	syringe_speed_boost_pocketable = {
		kind = "stim",
		slot_name = "slot_pocketable_small",
		wield_input = "wield_4",
		use_input = "use_self",
	},
	syringe_corruption_pocketable = {
		kind = "corruption_stim",
		slot_name = "slot_pocketable_small",
		wield_input = "wield_4",
		use_input = "use_self",
	},
}
-- Class-ability pocketables. Kept out of SUPPORTED_PICKUPS: they are granted by
-- the loadout, never picked up, so the mule/pickup-order patches must not see them.
-- Hive Scum Cartel Special: `syringe_broker_pocketable` sits in slot_pocketable_small
-- (equipment/weapon_templates/pocketables/syringe_broker_pocketable.lua:24,27,29),
-- reached with `wield_4` (player_character/player_character_constants.lua:669-679,
-- :765). `use_self` spends one `pocketable_ability` charge and keeps the item
-- (weapon_template_generators/syringe_pocketable_weapon_template_generator.lua:153-198;
-- weapon/actions/action_use_syringe.lua:98-102), so completion is the charge drop.
local BROKER_SYRINGE_PICKUP = "syringe_broker_pocketable"
local POCKETABLE_ABILITY = "pocketable_ability"
local STIMM_FIELD_ABILITY = "broker_ability_stimm_field"
local ABILITY_POCKETABLES = {
	[BROKER_SYRINGE_PICKUP] = {
		kind = "broker_syringe",
		slot_name = "slot_pocketable_small",
		wield_input = "wield_4",
		use_input = "use_self",
	},
}
local CARRIED_SLOT_ORDER = {
	"slot_pocketable_small",
	"slot_pocketable",
}

local function _log(key, message)
	if not (_debug_enabled and _debug_enabled()) then
		return
	end

	_debug_log(key, _fixed_time and _fixed_time() or 0, message)
end

local function _pickups_registry()
	if _pickups then
		return _pickups
	end

	return require("scripts/settings/pickup/pickups")
end

local function _pickup_entry(pickup_name)
	return pickup_name and SUPPORTED_PICKUPS[pickup_name] or nil
end

local function _pocketables_enabled()
	return not _is_enabled or _is_enabled() ~= false
end

local function _broker_syringe_enabled()
	return not _is_broker_syringe_enabled or _is_broker_syringe_enabled() ~= false
end

local function _carried_entry(pickup_name)
	if not pickup_name then
		return nil
	end

	local entry = SUPPORTED_PICKUPS[pickup_name]
	if entry then
		return _pocketables_enabled() and entry or nil
	end

	entry = ABILITY_POCKETABLES[pickup_name]
	if entry and entry.kind == "broker_syringe" then
		return _broker_syringe_enabled() and entry or nil
	end

	return nil
end

local function _event_key(pickup_name, event, unit)
	if pickup_name == BROKER_SYRINGE_PICKUP then
		return "broker_syringe:" .. event .. ":" .. _unit_label(unit)
	end

	return "pocketable_pickup_" .. event .. ":" .. _unit_label(unit)
end

local function _pickup_name_from_unit(pickup_unit)
	return pickup_unit and _unit_get_data and _unit_get_data(pickup_unit, "pickup_type") or nil
end

local function _resolve_side(unit)
	local extension_manager = Managers and Managers.state and Managers.state.extension
	local side_system = extension_manager and extension_manager:system("side_system")

	return side_system and side_system.side_by_unit and side_system.side_by_unit[unit] or nil
end

local function _default_human_units(bot_group, unit)
	local side = bot_group and bot_group._side or _resolve_side(unit)
	return side and side.valid_human_units or {}
end

local function _default_allied_units(unit)
	local side = _resolve_side(unit)
	return side and side.valid_player_units or {}
end

local function _inventory_component(unit)
	local unit_data_extension = _script_unit_has_extension and _script_unit_has_extension(unit, "unit_data_system")
	if unit_data_extension and unit_data_extension.read_component then
		return unit_data_extension:read_component("inventory")
	end

	local ok, inventory = pcall(function()
		return unit and unit.inventory or nil
	end)
	if ok then
		return inventory
	end

	return nil
end

local function _slot_is_empty(inventory_component, slot_name)
	return inventory_component and inventory_component[slot_name] == "not_equipped"
end

local function _any_human_slot_open(human_units, slot_name)
	local fixed_t = _fixed_time and _fixed_time() or 0
	local cached = _human_slot_scan_cache[slot_name]
	if cached and cached.fixed_t == fixed_t and cached.human_units == human_units then
		return cached.result
	end

	local result = false
	for i = 1, #human_units do
		local inventory_component = _inventory_component(human_units[i])
		if _slot_is_empty(inventory_component, slot_name) then
			result = true
			break
		end
	end

	_human_slot_scan_cache[slot_name] = {
		fixed_t = fixed_t,
		human_units = human_units,
		result = result,
	}

	return result
end

local function _reset_state(state, next_try_t)
	if state.aim_input then
		state.aim_input:set_aiming(false, false, false)
		state.aim_input = nil
	end
	state.stage = nil
	state.pickup_name = nil
	state.slot_name = nil
	state.wield_input = nil
	state.use_input = nil
	state.reason = nil
	state.deadline_t = nil
	state.wait_t = nil
	state.use_snapshot = nil
	state.use_charges = nil
	state.next_try_t = next_try_t or nil
end

-- Hard aim (BotUnitInput._update_movement, bot_unit_input.lua:194-195) at the
-- floor ahead. The player root turns only in yaw
-- (player_unit_locomotion_extension.lua:1019-1028), so its forward is flat.
local function _aim_at_floor(unit)
	local input_extension = _script_unit_has_extension(unit, "input_system")
	if not input_extension then
		return nil
	end

	local bot_unit_input = input_extension:bot_unit_input()
	local position = POSITION_LOOKUP[unit]
	local forward = Quaternion.forward(Unit.local_rotation(unit, 1))
	bot_unit_input:set_aiming(true, false, false)
	bot_unit_input:set_aim_position(
		Vector3(
			position.x + forward.x * PLACE_AIM_FLOOR_DISTANCE,
			position.y + forward.y * PLACE_AIM_FLOOR_DISTANCE,
			position.z
		)
	)

	return bot_unit_input
end

local function _queue_weapon_action_input(action_input_extension, input_name)
	if not (action_input_extension and input_name) then
		return
	end

	if string.find(input_name, "wield_", 1, true) == 1 then
		action_input_extension:bot_queue_action_input("weapon_action", "wield", input_name)
		return
	end

	action_input_extension:bot_queue_action_input("weapon_action", input_name, nil)
end

local function _capture_use_snapshot(slot_name, inventory_component)
	return {
		slot_name = slot_name,
		slot_item = inventory_component and inventory_component[slot_name] or nil,
		wielded_slot = inventory_component and inventory_component.wielded_slot or nil,
	}
end

local function _use_success_confirmed(snapshot, inventory_component)
	if not (snapshot and inventory_component) then
		return false
	end

	if inventory_component[snapshot.slot_name] == snapshot.slot_item then
		return false
	end

	return inventory_component.wielded_slot ~= snapshot.slot_name
end

local function _carried_template_for_slot(unit, slot_name)
	local visual_loadout_extension = _script_unit_has_extension
		and _script_unit_has_extension(unit, "visual_loadout_system")
	if not visual_loadout_extension then
		return nil
	end

	if visual_loadout_extension.weapon_template_from_slot then
		return visual_loadout_extension:weapon_template_from_slot(slot_name)
	end

	if _visual_loadout_api and _visual_loadout_api.weapon_template_from_slot then
		return _visual_loadout_api.weapon_template_from_slot(visual_loadout_extension, slot_name)
	end

	return nil
end

local function _pickup_name_from_carried_template(weapon_template)
	if not weapon_template then
		return nil
	end

	return weapon_template.swap_pickup_name or weapon_template.give_pickup_name or weapon_template.pickup_name
end

local function _carried_pickup_in_slot(unit, inventory_component, slot_name)
	if _slot_is_empty(inventory_component, slot_name) then
		return nil, nil
	end

	local weapon_template = _carried_template_for_slot(unit, slot_name)
	local pickup_name = _pickup_name_from_carried_template(weapon_template)

	return _carried_entry(pickup_name), pickup_name
end

-- reason names the trigger in the queue logs.
local function _action(pickup_name, slot_name, entry, reason)
	return {
		pickup_name = pickup_name,
		slot_name = slot_name,
		wield_input = entry.wield_input,
		use_input = entry.use_input,
		reason = reason,
	}
end

local function _stim_threat_high(context)
	if not context then
		return false
	end

	if context.target_is_monster then
		return true
	end

	if context.target_is_elite_special and context.num_nearby >= 3 then
		return true
	end

	if context.challenge_rating_sum >= 8 and context.num_nearby >= 3 then
		return true
	end

	return false
end

local function _ability_extension(unit)
	return _script_unit_has_extension and _script_unit_has_extension(unit, "ability_system") or nil
end

-- Stimm Supply spends the owner's Cartel Special charge when it is placed and
-- only then carries the Stimm Lab buffs; without a charge the field skips them
-- (extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field.lua:88-101).
-- Hold the syringe while the field is ready, or will be ready before the
-- syringe charge would regenerate (resource is seconds of cooldown,
-- settings/ability/player_abilities/abilities/broker_abilities.lua:140-194).
local function _stimm_field_needs_syringe_charge(ability_extension)
	if ability_extension:ability_name("combat_ability") ~= STIMM_FIELD_ABILITY then
		return false
	end

	if ability_extension:can_use_ability("combat_ability") then
		return true
	end

	local field_missing_s = ability_extension:missing_ability_resource_until_next_charge("combat_ability") or 0
	local syringe_regen_s = ability_extension:max_regen_time_for_ability_charge(POCKETABLE_ABILITY) or 0

	return field_missing_s < syringe_regen_s
end

local function _broker_syringe_action(unit, context, pickup_name, slot_name, entry)
	local ability_extension = _ability_extension(unit)
	if not (ability_extension and ability_extension:can_use_ability(POCKETABLE_ABILITY)) then
		return nil
	end

	if not _stim_threat_high(context) then
		return nil
	end

	if _stimm_field_needs_syringe_charge(ability_extension) then
		_log(
			_event_key(pickup_name, "hold_for_field", unit),
			"holding Cartel Special: Stimm Supply will spend the charge for its Stimm Lab buffs"
		)
		return nil
	end

	return _action(pickup_name, slot_name, entry, "stim_threat")
end

-- One-shot proof per bot that a Hive Scum carries the Cartel Special. It is a
-- conditional base talent that only a Stimm Lab pick grants
-- (settings/archetype/archetypes/broker_archetype.lua:72-90), and it equips the
-- `pocketable_ability` (extension_systems/ability/player_unit_ability_extension.lua:684).
local function _log_broker_syringe_carried(unit, state, inventory_component)
	if state.broker_syringe_carried_logged or not (_debug_enabled and _debug_enabled()) then
		return
	end
	state.broker_syringe_carried_logged = true

	local unit_data_extension = _script_unit_has_extension(unit, "unit_data_system")
	if not (unit_data_extension and unit_data_extension:archetype_name() == "broker") then
		return
	end

	local ability_extension = _ability_extension(unit)
	local has_ability = ability_extension ~= nil and ability_extension:has_ability_type(POCKETABLE_ABILITY)
	local _, pickup_name = _carried_pickup_in_slot(unit, inventory_component, "slot_pocketable_small")
	_log(
		_event_key(BROKER_SYRINGE_PICKUP, "carried", unit),
		"Cartel Special carried="
			.. tostring(pickup_name == BROKER_SYRINGE_PICKUP)
			.. " (pocketable_ability="
			.. tostring(has_ability)
			.. ", slot_pocketable_small="
			.. tostring(pickup_name or inventory_component.slot_pocketable_small)
			.. ")"
	)
end

-- Corruption stims only restore HP locked by permanent corruption damage; burning
-- one on a bot with clean corruption is pure waste regardless of current HP.
local function _corruption_healing_needed(unit)
	if not (_health and _health.permanent_damage_taken_percent) then
		return false
	end

	local corruption_pct = _health.permanent_damage_taken_percent(unit) or 0

	return corruption_pct > MEDICAL_CORRUPTION_THRESHOLD
end

local function _scan_team_resource_need(unit)
	local units = _allied_units and _allied_units(unit) or nil
	if not units or #units == 0 then
		units = (_human_units and _human_units(nil, unit)) or {}
	end
	local any_medical_need = false
	local any_low_ammo = false

	local function scan_target(target_unit)
		local health_pct = _health and _health.current_health_percent and _health.current_health_percent(target_unit)
			or 1
		local corruption_pct = _health
				and _health.permanent_damage_taken_percent
				and _health.permanent_damage_taken_percent(target_unit)
			or 0

		if health_pct < MEDICAL_HEALTH_THRESHOLD or corruption_pct > MEDICAL_CORRUPTION_THRESHOLD then
			any_medical_need = true
		end

		if _ammo and _ammo.uses_ammo and _ammo.uses_ammo(target_unit) then
			local ammo_pct = _ammo.current_total_percentage and _ammo.current_total_percentage(target_unit) or 1
			if ammo_pct <= AMMO_THRESHOLD then
				any_low_ammo = true
			end
		end
	end

	scan_target(unit)

	for i = 1, #units do
		local target_unit = units[i]
		if target_unit ~= unit then
			scan_target(target_unit)
		end
	end

	return any_medical_need, any_low_ammo
end

local function _human_units_for_request(unit)
	return (_human_units and _human_units(nil, unit)) or {}
end

local function _has_recent_health_request(unit)
	return _com_wheel
			and _com_wheel.has_recent_health_request
			and _com_wheel.has_recent_health_request(_human_units_for_request(unit))
		or false
end

local function _has_recent_ammo_request(unit)
	return _com_wheel
			and _com_wheel.has_recent_ammo_request
			and _com_wheel.has_recent_ammo_request(_human_units_for_request(unit))
		or false
end

local function _desired_action_for_entry(unit, context, entry, pickup_name, slot_name)
	if entry.kind == "broker_syringe" then
		return _broker_syringe_action(unit, context, pickup_name, slot_name, entry)
	end

	if entry.kind == "stim" then
		if _stim_threat_high(context) then
			return _action(pickup_name, slot_name, entry, "stim_threat")
		end

		return nil
	end

	if entry.kind == "corruption_stim" then
		local safe_to_use = context and context.num_nearby == 0 and not context.target_enemy

		if safe_to_use and _corruption_healing_needed(unit) then
			return _action(pickup_name, slot_name, entry, "corruption")
		end

		return nil
	end

	local any_medical_need, any_low_ammo = _scan_team_resource_need(unit)
	local explicit_health_request = _has_recent_health_request(unit)
	local explicit_ammo_request = _has_recent_ammo_request(unit)
	local safe_to_deploy = context
		and context.allies_in_coherency >= 2
		and context.num_nearby == 0
		and not context.target_enemy

	-- Command-wheel resource requests are team-wide; if multiple bots carry the
	-- matching crate, all of them may respond during the request window. The
	-- explicit path skips the coherency minimum (the player asked for it) but
	-- still requires combat safety: the wield+place sequence leaves the bot
	-- defenseless for seconds, so never start it with enemies present.
	local safe_for_explicit_deploy = context and context.num_nearby == 0 and not context.target_enemy

	if entry.kind == "medical_crate" and explicit_health_request and safe_for_explicit_deploy then
		return _action(pickup_name, slot_name, entry, "health_request")
	end

	if entry.kind == "ammo_crate" and explicit_ammo_request and safe_for_explicit_deploy then
		return _action(pickup_name, slot_name, entry, "ammo_request")
	end

	if not safe_to_deploy then
		return nil
	end

	-- The team scan includes the bot itself.
	if entry.kind == "medical_crate" and any_medical_need then
		return _action(pickup_name, slot_name, entry, "team_health")
	end

	if entry.kind == "ammo_crate" and any_low_ammo then
		return _action(pickup_name, slot_name, entry, "team_ammo")
	end

	return nil
end

-- Each carried slot is decided on its own: a Hive Scum always carries the Cartel
-- Special in slot_pocketable_small, and holding it must not shadow a crate in
-- slot_pocketable.
local function _desired_action(unit, blackboard)
	local inventory_component = _inventory_component(unit)
	if not inventory_component then
		return nil
	end

	local context
	local context_built = false
	for i = 1, #CARRIED_SLOT_ORDER do
		local slot_name = CARRIED_SLOT_ORDER[i]
		local entry, pickup_name = _carried_pickup_in_slot(unit, inventory_component, slot_name)
		if entry then
			if not context_built then
				context = _build_context and _build_context(unit, blackboard) or nil
				context_built = true
			end

			local desired = _desired_action_for_entry(unit, context, entry, pickup_name, slot_name)
			if desired then
				return desired
			end
		end
	end

	return nil
end

function M.init(deps)
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_state_by_unit = deps.state_by_unit or setmetatable({}, { __mode = "k" })
	_build_context = deps.build_context
	_pickups = deps.pickups
	_is_enabled = deps.is_enabled
	_is_broker_syringe_enabled = deps.is_broker_syringe_enabled
	_human_units = deps.human_units or _default_human_units
	_allied_units = deps.allied_units or _default_allied_units
	_script_unit_has_extension = deps.script_unit_has_extension or (ScriptUnit and ScriptUnit.has_extension)
	_visual_loadout_api = deps.visual_loadout_api
		or require("scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout")
	_health = deps.health_module or require("scripts/utilities/health")
	_ammo = deps.ammo_module or require("scripts/utilities/ammo")
	_unit_get_data = deps.unit_get_data or (Unit and Unit.get_data)
	_human_slot_scan_cache = {}
	_com_wheel = deps.com_wheel

	M.patch_pickups()
end

function M.patch_pickups()
	local enabled = _is_enabled == nil or _is_enabled() ~= false
	local pickups = _pickups_registry()
	local pickups_by_name = pickups and pickups.by_name or nil

	if not pickups_by_name then
		return
	end

	for pickup_name in pairs(SUPPORTED_PICKUPS) do
		local pickup_data = pickups_by_name[pickup_name]
		if pickup_data then
			if pickup_data.inventory_slot_name and not pickup_data.slot_name then
				pickup_data.slot_name = pickup_data.inventory_slot_name
			end

			pickup_data.bots_mule_pickup = enabled
			_log(
				"pocketable_pickup_patch:" .. tostring(pickup_name),
				"patched pocketable pickup metadata for "
					.. tostring(pickup_name)
					.. " (enabled="
					.. tostring(enabled)
					.. ")"
			)
		end
	end
end

function M.should_allow_mule_pickup(unit, pickup_unit, bot_group, data)
	local pickup_name = _pickup_name_from_unit(pickup_unit)
	local entry = _pickup_entry(pickup_name)
	if not entry then
		return true, nil
	end

	if _is_enabled and not _is_enabled() then
		return false, "pocketable_disabled"
	end

	local inventory_component = _inventory_component(unit)
	if not _slot_is_empty(inventory_component, entry.slot_name) then
		return false, "bot_slot_full"
	end

	local pickup_orders = data and data.pickup_orders
	local order = pickup_orders and pickup_orders[entry.slot_name]
	if order and order.unit == pickup_unit then
		return true, nil
	end

	local human_units = (_human_units and _human_units(bot_group, unit)) or {}
	if _any_human_slot_open(human_units, entry.slot_name) then
		return false, "human_slot_open"
	end

	return true, nil
end

function M.should_block_pickup_order(pickup_unit)
	local pickup_name = _pickup_name_from_unit(pickup_unit)
	local entry = _pickup_entry(pickup_name)
	if entry then
		if _is_enabled and not _is_enabled() then
			return true, "pocketable_disabled"
		end

		return false, nil
	end

	if pickup_name and string.find(pickup_name, "_pocketable", 1, true) then
		return true, "unsupported_pocketable"
	end

	return false, nil
end

function M.try_queue(unit, blackboard)
	local state = _state_by_unit[unit]
	if not (_pocketables_enabled() or _broker_syringe_enabled()) then
		-- Turned off mid-sequence: release a crate aim.
		if state and state.aim_input then
			_reset_state(state)
		end
		return
	end

	if not state then
		state = {}
		_state_by_unit[unit] = state
	end

	local fixed_t = _fixed_time and _fixed_time() or 0
	if state.next_try_t and fixed_t < state.next_try_t then
		return
	end

	local action_input_extension = _script_unit_has_extension
		and _script_unit_has_extension(unit, "action_input_system")
	local inventory_component = _inventory_component(unit)
	local wielded_slot = inventory_component and inventory_component.wielded_slot or "none"

	if not (action_input_extension and inventory_component) then
		return
	end

	_log_broker_syringe_carried(unit, state, inventory_component)

	if state.stage == "waiting_consume" then
		if state.pickup_name == BROKER_SYRINGE_PICKUP then
			local ability_extension = _ability_extension(unit)
			local charges = ability_extension and ability_extension:remaining_ability_charges(POCKETABLE_ABILITY)
			if charges and state.use_charges and charges < state.use_charges then
				_log(
					_event_key(state.pickup_name, "used", unit),
					"Cartel Special charge consumed ("
						.. tostring(state.use_charges)
						.. " -> "
						.. tostring(charges)
						.. ")"
				)
				_reset_state(state, fixed_t + RETRY_DELAY_S)
				return
			end

			if fixed_t >= (state.deadline_t or 0) then
				_log(
					_event_key(state.pickup_name, "timeout", unit),
					"Cartel Special use timed out without a charge drop"
				)
				_reset_state(state, fixed_t + RETRY_DELAY_S)
			end

			return
		end

		if _slot_is_empty(inventory_component, state.slot_name) then
			if _use_success_confirmed(state.use_snapshot, inventory_component) then
				_log(
					"pocketable_pickup_success:" .. _unit_label(unit),
					"pocketable use completed for " .. tostring(state.pickup_name)
				)
			else
				_log(
					"pocketable_pickup_uncertain:" .. _unit_label(unit),
					"pocketable ended without confirmation for " .. tostring(state.pickup_name)
				)
			end
			_reset_state(state, fixed_t + RETRY_DELAY_S)
			return
		end

		if fixed_t >= (state.deadline_t or 0) then
			_log(
				"pocketable_pickup_timeout:" .. _unit_label(unit),
				"pocketable use timed out for " .. tostring(state.pickup_name)
			)
			_reset_state(state, fixed_t + RETRY_DELAY_S)
		end

		return
	end

	local desired
	local aimed = false
	if state.stage == "waiting_wield" or state.stage == "waiting_aim" then
		if state.stage == "waiting_aim" then
			if fixed_t < state.wait_t then
				return
			end
			aimed = true
		elseif wielded_slot ~= state.slot_name then
			if fixed_t >= (state.deadline_t or 0) then
				_log(
					_event_key(state.pickup_name, "wield_timeout", unit),
					"pocketable wield timed out for " .. tostring(state.pickup_name)
				)
				_reset_state(state, fixed_t + RETRY_DELAY_S)
			end

			return
		end

		state.stage = nil
		desired = _action(state.pickup_name, state.slot_name, state, state.reason)
	else
		desired = _desired_action(unit, blackboard)
		if not desired then
			if state.stage then
				_reset_state(state)
			end
			return
		end

		if state.pickup_name and state.pickup_name ~= desired.pickup_name then
			_reset_state(state, fixed_t + RETRY_DELAY_S)
			return
		end

		-- Fresh decision: any charge snapshot belongs to an abandoned attempt.
		state.use_charges = nil
	end

	local carried_template = _carried_template_for_slot(unit, desired.slot_name)
	if not carried_template then
		return
	end

	if _slot_is_empty(inventory_component, desired.slot_name) then
		_reset_state(state, fixed_t + RETRY_DELAY_S)
		return
	end

	state.pickup_name = desired.pickup_name
	state.slot_name = desired.slot_name
	state.wield_input = desired.wield_input
	state.use_input = desired.use_input
	state.reason = desired.reason

	-- Snapshot before the wield: the syringe's `use_self` fires on its own once
	-- wielded (auto_use, syringe_pocketable_weapon_template_generator.lua:15-23),
	-- so the charge can drop before BetterBots queues the input itself.
	if desired.pickup_name == BROKER_SYRINGE_PICKUP and not state.use_charges then
		local ability_extension = _ability_extension(unit)
		state.use_charges = ability_extension and ability_extension:remaining_ability_charges(POCKETABLE_ABILITY)
	end

	if wielded_slot ~= desired.slot_name then
		_queue_weapon_action_input(action_input_extension, desired.wield_input)
		state.stage = "waiting_wield"
		state.deadline_t = fixed_t + WIELD_TIMEOUT_S
		_log(
			_event_key(desired.pickup_name, "wield", unit),
			"queued pocketable wield "
				.. tostring(desired.wield_input)
				.. " for "
				.. tostring(desired.pickup_name)
				.. " (reason="
				.. tostring(desired.reason)
				.. ")"
		)
		return
	end

	if not (carried_template.action_inputs and carried_template.action_inputs[desired.use_input]) then
		_reset_state(state, fixed_t + RETRY_DELAY_S)
		return
	end

	if desired.use_input == "place" and not aimed then
		local bot_unit_input = _aim_at_floor(unit)
		if bot_unit_input then
			state.aim_input = bot_unit_input
			state.stage = "waiting_aim"
			state.wait_t = fixed_t + PLACE_AIM_SETTLE_S
			_log(
				_event_key(desired.pickup_name, "aim", unit),
				"aiming at the floor before placing " .. tostring(desired.pickup_name)
			)
			return
		end
	end

	_queue_weapon_action_input(action_input_extension, desired.use_input)
	state.stage = "waiting_consume"
	state.deadline_t = fixed_t + USE_TIMEOUT_S
	state.use_snapshot = _capture_use_snapshot(desired.slot_name, inventory_component)
	_log(
		_event_key(desired.pickup_name, "use", unit),
		"queued pocketable input "
			.. tostring(desired.use_input)
			.. " for "
			.. tostring(desired.pickup_name)
			.. " (reason="
			.. tostring(desired.reason)
			.. ")"
	)
end

return M

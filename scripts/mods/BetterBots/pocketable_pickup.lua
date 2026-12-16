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
local _is_talent_aware_enabled
local _is_ally_use_enabled
local _is_handover_enabled
local _is_spare_healing_enabled
local _ally_range
-- Extra ally-target seeds for bots (e.g. the Sisters syringe), asked after this module's own.
local _ally_seed_providers = {}
-- One-element list for per-human com-wheel request checks, reused to avoid allocation.
local _single_unit_list = {}
local _spare_healing_logged_by_unit = setmetatable({}, { __mode = "k" })

local TARGET_ALLY_PATCH_SENTINEL = "__bb_pocketable_target_ally_installed"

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
-- Ally use and hand-over both aim a `target_ally` action (kind target_ally:
-- syringe action_aim, syringe_pocketable_weapon_template_generator.lua:218-260;
-- crate and syringe action_aim_give, pocketables_template_settings.lua:140-166,
-- generator :327-352). ActionTargetAlly._find_target copies the smart-targeting
-- unit into action_module_target_finder.target_unit_1 every fixed update
-- (action_target_ally.lua:47-74), but smart targeting never runs for bots
-- (player_unit_smart_targeting_extension.lua:72-74), so this module seeds that
-- unit (install_target_ally_hooks). `use_ally` then buffs target_unit_1
-- (action_use_syringe.lua:91-146, :256-274); `aim_give_release` chains to
-- action_give, which equips the item on target_unit_1 if that human's slot is
-- empty (action_give_pocketable.lua:33-86; pockatables_utils.lua:6-21).
local ALLY_AIM_INPUT = "aim"
local ALLY_USE_INPUT = "use_ally"
local GIVE_AIM_INPUT = "aim_give"
local GIVE_RELEASE_INPUT = "aim_give_release"
-- Both aim actions chain to wield (generator :258, :350;
-- pocketables_template_settings.lua:160-165); wield_1 is slot_primary
-- (player_character_constants.lua:639-649). Cancels without releasing into action_give.
local CANCEL_TARGET_WIELD_INPUT = "wield_1"
-- The BT switch node queues the wield input of the slot its target type wants
-- (bt_bot_inventory_switch_action.lua:41-53): wield_1 or wield_2
-- (player_character_constants.lua:639-662). It fires as soon as a pocketable is wielded
-- and cancelled hand-overs and Cartel Special uses mid-way in run D.
local BT_WIELD_INPUTS = { wield_1 = true, wield_2 = true }
-- A few fixed updates for _find_target to write target_unit_1 before the use input.
local ALLY_AIM_SETTLE_S = 0.3
local ALLY_TARGET_TIMEOUT_S = 1.5
-- Aim at the torso, not the feet, so the bot visibly turns toward the ally.
local ALLY_AIM_HEIGHT = 1
local DEFAULT_ALLY_RANGE_M = 3
-- An ally this low gets the syringe even with enemies nearby.
local ALLY_CRITICAL_HEALTH = 0.30
-- Humans win a heal over a bot unless the bot is this much more wounded.
local HUMAN_HEAL_PRIORITY = 0.15
local HEALING_KINDS = {
	medical_crate = true,
	corruption_stim = true,
}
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
	state.start_input = nil
	state.target_unit = nil
	state.mode = nil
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

-- Same hard aim, at an ally's torso. Cosmetic only: the seeded target, not the
-- view ray, decides who the action hits.
local function _aim_at_unit(unit, target_unit)
	local input_extension = _script_unit_has_extension(unit, "input_system")
	local target_position = POSITION_LOOKUP[target_unit]
	if not (input_extension and target_position) then
		return nil
	end

	local bot_unit_input = input_extension:bot_unit_input()
	bot_unit_input:set_aiming(true, false, false)
	bot_unit_input:set_aim_position(Vector3(target_position.x, target_position.y, target_position.z + ALLY_AIM_HEIGHT))

	return bot_unit_input
end

local function _distance_sq(unit_a, unit_b)
	local position_a = POSITION_LOOKUP[unit_a]
	local position_b = POSITION_LOOKUP[unit_b]
	if not (position_a and position_b) then
		return nil
	end

	local dx = position_a.x - position_b.x
	local dy = position_a.y - position_b.y
	local dz = position_a.z - position_b.z

	return dx * dx + dy * dy + dz * dz
end

-- The engine has no range check once target_unit_1 is set, so the bot stays
-- within reach the way a human must (target_ally_close: 2 m,
-- smart_targeting_templates.lua:591-601), widened by the range setting.
local function _ally_in_range(unit, target_unit)
	local range = _ally_range and _ally_range() or DEFAULT_ALLY_RANGE_M
	local distance_sq = target_unit and _distance_sq(unit, target_unit)

	return distance_sq ~= nil and distance_sq <= range * range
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
		-- Set only on targeted actions (and on the state that resumes one).
		start_input = entry.start_input,
		target_unit = entry.target_unit,
		mode = entry.mode,
	}
end

-- mode "ally": aim + use_ally on target_unit; mode "give": aim_give + release.
local function _targeted_action(pickup_name, slot_name, entry, reason, target_unit, mode)
	local action = _action(pickup_name, slot_name, entry, reason)
	action.target_unit = target_unit
	action.mode = mode
	if mode == "ally" then
		action.start_input = ALLY_AIM_INPUT
		action.use_input = ALLY_USE_INPUT
	else
		action.start_input = GIVE_AIM_INPUT
		action.use_input = GIVE_RELEASE_INPUT
	end

	return action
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

-- #38 Chemical Dependency: every syringe use adds a stack (+10% combat ability regen each),
-- max 3 for 90 s or 4 for 60 s with sub_3; stacks drop one at a time
-- (broker_buff_templates.lua:3469-3489, :3515-3560; talent_settings_broker.lua:454-463).
-- Stacks expire only on that timer (no combat condition), and the syringe recharges on a
-- plain timer (broker_abilities.lua:132-142), so spend each recharge, in or out of combat,
-- to bank stacks.
local CHEMICAL_DEPENDENCY = "broker_keystone_chemical_dependency"
local CHEMICAL_DEPENDENCY_MAX_STACKS_NODE = "broker_keystone_chemical_dependency_sub_3"
local CHEMICAL_DEPENDENCY_STACK_BUFF = "broker_keystone_chemical_dependency_stack"

local function _chemical_dependency_refresh(context)
	if _is_talent_aware_enabled and not _is_talent_aware_enabled() then
		return false
	end

	local talents = context and context.talents
	if not (talents and talents[CHEMICAL_DEPENDENCY]) then
		return false
	end

	local max_stacks = talents[CHEMICAL_DEPENDENCY_MAX_STACKS_NODE] and 4 or 3
	local stacks = context.current_stacks and context.current_stacks(CHEMICAL_DEPENDENCY_STACK_BUFF) or 0

	return stacks < max_stacks, stacks, max_stacks
end

local function _broker_syringe_action(unit, context, pickup_name, slot_name, entry)
	local ability_extension = _ability_extension(unit)
	if not (ability_extension and ability_extension:can_use_ability(POCKETABLE_ABILITY)) then
		return nil
	end

	local reason = "stim_threat"
	if not _stim_threat_high(context) then
		local refresh, stacks, max_stacks = _chemical_dependency_refresh(context)
		if not refresh then
			return nil
		end
		reason = "chemical_dependency_refresh"
		_log(
			_event_key(pickup_name, "chemical_dependency", unit),
			"Cartel Special to refresh Chemical Dependency (stacks="
				.. tostring(stacks)
				.. "/"
				.. tostring(max_stacks)
				.. ")"
		)
	end

	if _stimm_field_needs_syringe_charge(ability_extension) then
		_log(
			_event_key(pickup_name, "hold_for_field", unit),
			"holding Cartel Special: Stimm Supply will spend the charge for its Stimm Lab buffs"
		)
		return nil
	end

	return _action(pickup_name, slot_name, entry, reason)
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

local function _ally_use_enabled()
	return _pocketables_enabled() and (not _is_ally_use_enabled or _is_ally_use_enabled() ~= false)
end

local function _handover_enabled()
	return _pocketables_enabled() and (not _is_handover_enabled or _is_handover_enabled() ~= false)
end

local function _is_human_unit(unit, human_units)
	for i = 1, #human_units do
		if human_units[i] == unit then
			return true
		end
	end

	return false
end

-- The carried template's own target check for its aim action: the syringe's
-- validate_target_func (player, not disabled, health below full for the
-- corruption syringe, syringe_corruption_pocketable.lua:8-25) or the give check
-- (human-controlled, matching slot empty, pockatables_utils.lua:6-29).
local function _template_accepts_target(carried_template, action_name, target_unit)
	local actions = carried_template and carried_template.actions
	local action = actions and actions[action_name]
	local validate_target_func = action and action.validate_target_func

	return validate_target_func ~= nil and validate_target_func(target_unit) and true or false
end

-- Health share for ranking: the syringe restores at least half of max health
-- (syringe_buff_templates.lua:49-60, :14-44), so the most wounded ally gains most.
local function _medical_need(target_unit)
	local health_pct = _health and _health.current_health_percent and _health.current_health_percent(target_unit) or 1
	local corruption_pct = _health
			and _health.permanent_damage_taken_percent
			and _health.permanent_damage_taken_percent(target_unit)
		or 0

	return health_pct < MEDICAL_HEALTH_THRESHOLD or corruption_pct > MEDICAL_CORRUPTION_THRESHOLD, health_pct
end

-- Picks the ally whose wound most outweighs the bot's own, humans first by
-- HUMAN_HEAL_PRIORITY. Nil holds the syringe: nobody qualifies.
local function _syringe_ally_target(unit, context, carried_template)
	local allies = _allied_units and _allied_units(unit) or nil
	if not allies then
		return nil
	end

	local human_units = _human_units_for_request(unit)
	local _, bot_health_pct = _medical_need(unit)
	local safe = context and context.num_nearby == 0 and not context.target_enemy
	local best_unit
	local best_score

	for i = 1, #allies do
		local ally = allies[i]
		if ally ~= unit then
			local needs_healing, health_pct = _medical_need(ally)
			if
				needs_healing
				and (safe or health_pct < ALLY_CRITICAL_HEALTH)
				and _ally_in_range(unit, ally)
				and _template_accepts_target(carried_template, "action_aim", ally)
			then
				local score = health_pct - (_is_human_unit(ally, human_units) and HUMAN_HEAL_PRIORITY or 0)
				if score < bot_health_pct and (not best_score or score < best_score) then
					best_unit = ally
					best_score = score
				end
			end
		end
	end

	return best_unit
end

-- A human's com-wheel request ("need health" / "need ammo",
-- com_wheel_response.lua) asks a nearby bot for its matching item. Players
-- cannot smart-tag an ally (smart_tag_extension.lua:205-219 returns no
-- template for a non-enemy breed), so the com wheel is the only request path.
-- The corruption syringe goes in by use_ally when the human is hurt, otherwise
-- any item is handed over with action_give.
local function _handover_action(unit, entry, pickup_name, slot_name, request_kind)
	local request_fn
	if _com_wheel then
		if request_kind == "health" then
			request_fn = _com_wheel.has_recent_health_request
		else
			request_fn = _com_wheel.has_recent_ammo_request
		end
	end
	if not request_fn then
		return nil
	end

	local carried_template = _carried_template_for_slot(unit, slot_name)
	local human_units = _human_units_for_request(unit)
	for i = 1, #human_units do
		local human_unit = human_units[i]
		_single_unit_list[1] = human_unit
		local requested = request_fn(_single_unit_list)
		_single_unit_list[1] = nil

		if requested and _ally_in_range(unit, human_unit) then
			if
				entry.kind == "corruption_stim"
				and _ally_use_enabled()
				and _template_accepts_target(carried_template, "action_aim", human_unit)
			then
				return _targeted_action(
					pickup_name,
					slot_name,
					entry,
					request_kind .. "_request_ally",
					human_unit,
					"ally"
				)
			end

			if _template_accepts_target(carried_template, "action_aim_give", human_unit) then
				return _targeted_action(
					pickup_name,
					slot_name,
					entry,
					request_kind .. "_request_give",
					human_unit,
					"give"
				)
			end
		end
	end

	return nil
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
		local handover = _handover_enabled() and _handover_action(unit, entry, pickup_name, slot_name, "health")
		if handover then
			return handover
		end

		local ally_unit = _ally_use_enabled()
			and _syringe_ally_target(unit, context, _carried_template_for_slot(unit, slot_name))
		if ally_unit then
			return _targeted_action(pickup_name, slot_name, entry, "ally_heal", ally_unit, "ally")
		end

		local safe_to_use = context and context.num_nearby == 0 and not context.target_enemy

		if safe_to_use and _corruption_healing_needed(unit) then
			return _action(pickup_name, slot_name, entry, "corruption")
		end

		return nil
	end

	-- A requesting human in reach gets the crate itself; otherwise the bot places
	-- it under the rules below.
	if _handover_enabled() then
		local request_kind = entry.kind == "medical_crate" and "health" or "ammo"
		local handover = _handover_action(unit, entry, pickup_name, slot_name, request_kind)
		if handover then
			return handover
		end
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

local function _target_finder_unit(unit)
	local unit_data_extension = _script_unit_has_extension(unit, "unit_data_system")
	local target_finder = unit_data_extension and unit_data_extension:read_component("action_module_target_finder")

	return target_finder and target_finder.target_unit_1 or nil
end

-- Wielding the primary leaves the aim without releasing aim_give into action_give.
local function _cancel_targeting(unit, state, action_input_extension, fixed_t, reason)
	_log(
		_event_key(state.pickup_name, "target_cancel", unit),
		"cancelled pocketable "
			.. tostring(state.mode)
			.. " of "
			.. tostring(state.pickup_name)
			.. " at "
			.. _unit_label(state.target_unit)
			.. " ("
			.. reason
			.. ")"
	)
	-- The wield guard holds wield_1 while a sequence runs, so end the stage first.
	state.stage = nil
	_queue_weapon_action_input(action_input_extension, CANCEL_TARGET_WIELD_INPUT)
	_reset_state(state, fixed_t + RETRY_DELAY_S)
	return
end

local function _log_use_success(unit, state)
	if not (_debug_enabled and _debug_enabled()) then
		return
	end

	if state.mode == "give" then
		local target_inventory = _inventory_component(state.target_unit)
		_log(
			"pocketable_handover_success:" .. _unit_label(unit),
			"pocketable handed over: "
				.. tostring(state.pickup_name)
				.. " -> "
				.. _unit_label(state.target_unit)
				.. " (reason="
				.. tostring(state.reason)
				.. ", target "
				.. tostring(state.slot_name)
				.. "="
				.. tostring(target_inventory and target_inventory[state.slot_name])
				.. ")"
		)
	elseif state.mode == "ally" then
		local _, health_pct = _medical_need(state.target_unit)
		_log(
			"pocketable_ally_success:" .. _unit_label(unit),
			"pocketable ally use completed: "
				.. tostring(state.pickup_name)
				.. " -> "
				.. _unit_label(state.target_unit)
				.. " (reason="
				.. tostring(state.reason)
				.. string.format(", target_health=%.0f%%)", health_pct * 100)
		)
	else
		_log(
			"pocketable_pickup_success:" .. _unit_label(unit),
			"pocketable use completed for " .. tostring(state.pickup_name)
		)
	end
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_state_by_unit = deps.state_by_unit or setmetatable({}, { __mode = "k" })
	_build_context = deps.build_context
	_pickups = deps.pickups
	_is_enabled = deps.is_enabled
	_is_broker_syringe_enabled = deps.is_broker_syringe_enabled
	_is_talent_aware_enabled = deps.is_talent_aware_enabled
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
	_is_ally_use_enabled = deps.is_ally_use_enabled
	_is_handover_enabled = deps.is_handover_enabled
	_is_spare_healing_enabled = deps.is_spare_healing_enabled
	_ally_range = deps.ally_range
	_ally_seed_providers = {}
	_spare_healing_logged_by_unit = setmetatable({}, { __mode = "k" })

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

local function _wounded_human_with_open_slot(human_units, slot_name)
	for i = 1, #human_units do
		local human_unit = human_units[i]
		if _slot_is_empty(_inventory_component(human_unit), slot_name) and _medical_need(human_unit) then
			return human_unit
		end
	end

	return nil
end

-- Registers fn(bot_unit) -> ally_unit|nil, asked when no pocketable aim of this
-- module claims the bot's ActionTargetAlly.
function M.register_ally_seed(fn)
	_ally_seed_providers[#_ally_seed_providers + 1] = fn
end

-- The ally this bot's pocketable aim (and the use that chains from it) targets.
function M.ally_seed_target(bot_unit)
	local state = _state_by_unit and _state_by_unit[bot_unit]
	if state and state.target_unit and (state.stage == "waiting_target" or state.stage == "waiting_consume") then
		return state.target_unit
	end

	return nil
end

local function _ally_seed_for(bot_unit)
	local seed_unit = M.ally_seed_target(bot_unit)
	if seed_unit then
		return seed_unit
	end

	for i = 1, #_ally_seed_providers do
		seed_unit = _ally_seed_providers[i](bot_unit)
		if seed_unit then
			return seed_unit
		end
	end

	return nil
end

-- Swaps the seed into targeting_data.unit for one _find_target call, then
-- restores it (same pattern as smart_targeting.lua call_with_seeded_target).
-- Bots only: human targeting stays vanilla.
function M.install_target_ally_hooks(ActionTargetAlly)
	if not ActionTargetAlly or rawget(ActionTargetAlly, TARGET_ALLY_PATCH_SENTINEL) == M then
		return
	end
	ActionTargetAlly[TARGET_ALLY_PATCH_SENTINEL] = M

	_mod:hook(ActionTargetAlly, "_find_target", function(func, self, time_in_action)
		local player = self._player
		if not player or player:is_human_controlled() then
			return func(self, time_in_action)
		end

		local seed_unit = _ally_seed_for(self._player_unit)
		local smart_targeting_extension = self._smart_targeting_extension
		local targeting_data = seed_unit and smart_targeting_extension and smart_targeting_extension:targeting_data()
		if not targeting_data then
			return func(self, time_in_action)
		end

		local original_target_unit = targeting_data.unit
		targeting_data.unit = seed_unit
		local ok, err = pcall(func, self, time_in_action)
		targeting_data.unit = original_target_unit
		if not ok then
			error(err)
		end
	end)
end

function M.register_hooks()
	_hook_require_now("scripts/extension_systems/weapon/actions/action_target_ally", function(ActionTargetAlly)
		M.install_target_ally_hooks(ActionTargetAlly)
	end)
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
		if not HEALING_KINDS[entry.kind] then
			return false, "human_slot_open"
		end

		if _wounded_human_with_open_slot(human_units, entry.slot_name) then
			return false, "human_needs_healing"
		end

		-- Opt-in: a spare healing item the healthy humans left behind is worth
		-- carrying now that bots heal allies and hand items over on request.
		if not (_is_spare_healing_enabled and _is_spare_healing_enabled() == true) then
			return false, "human_slot_open"
		end

		if _spare_healing_logged_by_unit[unit] ~= pickup_unit then
			_spare_healing_logged_by_unit[unit] = pickup_unit
			_log(
				"pocketable_pickup_spare:" .. _unit_label(unit),
				"allowing spare healing pickup "
					.. tostring(pickup_name)
					.. ": humans with an empty "
					.. tostring(entry.slot_name)
					.. " are healthy"
			)
		end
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

-- Holds the BT's melee and ranged wield inputs while a pocketable sequence runs, until the
-- sequence's own deadline. The sequence's wield and its cancel go through.
function M.should_block_wield_input(unit, raw_input)
	if not BT_WIELD_INPUTS[raw_input] then
		return false
	end

	local state = _state_by_unit and _state_by_unit[unit]
	if not (state and state.stage) then
		return false
	end

	local fixed_t = _fixed_time and _fixed_time() or 0
	if fixed_t >= (state.deadline_t or state.wait_t or 0) then
		return false
	end

	return true, state.pickup_name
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
				_log_use_success(unit, state)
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
	if state.stage == "waiting_wield" or state.stage == "waiting_aim" or state.stage == "waiting_target" then
		if state.stage == "waiting_aim" then
			if fixed_t < state.wait_t then
				return
			end
			aimed = true
		elseif state.stage == "waiting_target" then
			if wielded_slot ~= state.slot_name or not _ally_in_range(unit, state.target_unit) then
				_cancel_targeting(unit, state, action_input_extension, fixed_t, "target_lost")
				return
			end

			_aim_at_unit(unit, state.target_unit)
			if fixed_t < state.wait_t then
				return
			end

			if _target_finder_unit(unit) ~= state.target_unit then
				if fixed_t >= (state.deadline_t or 0) then
					_cancel_targeting(unit, state, action_input_extension, fixed_t, "target_timeout")
				end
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
	state.start_input = desired.start_input
	state.target_unit = desired.target_unit
	state.mode = desired.mode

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

	if desired.start_input and not aimed then
		if not carried_template.action_inputs[desired.start_input] then
			_reset_state(state, fixed_t + RETRY_DELAY_S)
			return
		end

		state.aim_input = _aim_at_unit(unit, desired.target_unit)
		_queue_weapon_action_input(action_input_extension, desired.start_input)
		state.stage = "waiting_target"
		state.wait_t = fixed_t + ALLY_AIM_SETTLE_S
		state.deadline_t = fixed_t + ALLY_TARGET_TIMEOUT_S
		_log(
			_event_key(desired.pickup_name, "target", unit),
			"queued pocketable input "
				.. tostring(desired.start_input)
				.. " at "
				.. _unit_label(desired.target_unit)
				.. " for "
				.. tostring(desired.pickup_name)
				.. " (reason="
				.. tostring(desired.reason)
				.. ")"
		)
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

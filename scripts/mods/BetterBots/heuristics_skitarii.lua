-- Skitarii (archetype `cryptic`) combat-ability heuristics. Rules and their rationale:
-- docs/classes/skitarii-tactics.md. Balanced carries the documented thresholds; testing
-- fires at the lowest bar so live runs exercise the abilities, then the testing profile
-- override in heuristics._apply_behavior_profile still applies.

local _debug_log
local _debug_enabled
local _is_talent_aware_enabled
local _missing_talents_context_logged = false

-- Discharge spends every available charge up to 3 in one press
-- (player_unit_ability_extension.lua:1574-1598), so outside emergencies it waits for
-- `full_charges`. `elite_distance` is the 1-charge radius (6 m,
-- player_explosion_templates.lua:255-269); `malfunction_*` gates the upgraded
-- version's 30 m weapon malfunction at >= 2 charges (action_cryptic_discharge.lua:121-123).
local DISCHARGE_THRESHOLDS = {
	testing = {
		emergency_toughness = 0.50,
		emergency_melee = 1,
		full_charges = 1,
		crowd_nearby = 2,
		elite_distance = 8,
		malfunction_charges = 2,
		malfunction_ranged = 2,
	},
	aggressive = {
		emergency_toughness = 0.40,
		emergency_melee = 2,
		full_charges = 3,
		crowd_nearby = 3,
		elite_distance = 7,
		malfunction_charges = 2,
		malfunction_ranged = 2,
	},
	balanced = {
		emergency_toughness = 0.30,
		emergency_melee = 2,
		full_charges = 3,
		crowd_nearby = 4,
		elite_distance = 6,
		malfunction_charges = 2,
		malfunction_ranged = 3,
	},
	conservative = {
		emergency_toughness = 0.20,
		emergency_melee = 3,
		full_charges = 3,
		crowd_nearby = 5,
		elite_distance = 5,
		malfunction_charges = 3,
		malfunction_ranged = 4,
	},
}

-- `melee_pressure` blocks: the bot would switch to melee and end the stance
-- (cryptic_buff_templates.lua:515-523), wasting the activation cost.
local PRECISION_STANCE_THRESHOLDS = {
	testing = { melee_pressure = 4, priority_ranged = 1, density_ranged = 2 },
	aggressive = { melee_pressure = 4, priority_ranged = 1, density_ranged = 3 },
	balanced = { melee_pressure = 3, priority_ranged = 2, density_ranged = 4 },
	conservative = { melee_pressure = 2, priority_ranged = 3, density_ranged = 5 },
}

-- `reach` is the claw's assumed strike distance: allow_dash is never granted, so the claw
-- does not lunge (weapon_action_handler_data.lua:713-722). [INFERENCE: reach unmeasured]
local CHORDCLAW_THRESHOLDS = {
	testing = { reach = 3, emergency_toughness = 0.60, emergency_melee = 2, chain_melee = 1 },
	aggressive = { reach = 3, emergency_toughness = 0.45, emergency_melee = 2, chain_melee = 1 },
	balanced = { reach = 3, emergency_toughness = 0.35, emergency_melee = 3, chain_melee = 2 },
	conservative = { reach = 3, emergency_toughness = 0.25, emergency_melee = 4, chain_melee = 3 },
}

local CHORDCLAW_CONSECUTIVE_BONUS_BUFF = "cryptic_chordclaw_consecutive_bonus"

-- #38: ranged_count only covers aggroed enemies within 5 m
-- (bot_perception_extension.lua:8,178), and gunners shoot from much further, so
-- Precision Stance also counts aggroed ranged minions within this radius through
-- context.count_ranged_enemies.
local PRECISION_STANCE_RANGED_SCAN_DISTANCE = 30

-- #38 Skitarii keystones (cryptic_talents.lua:1115-1530; talent_settings_cryptic.lua:251-345).
-- Overload: kills in coherency add stacks; at 30 the keystone fires its coherency
-- buff and explosion (cryptic_buff_templates.lua:1524-1607). With
-- cryptic_overload_keystone_abilities every combat charge spent adds 5 stacks
-- (:1614-1766, ability_cost = charges used, action_cryptic_discharge.lua:74-80,
-- action_cryptic_chordclaw_activation.lua:53-60).
local OVERLOAD_STACK_BUFF = "cryptic_overload_keystone_stack"
local OVERLOAD_MAX_STACKS = 30
local OVERLOAD_STACKS_PER_CHARGE = 5
-- Dissector: stacks (6, 8 with cryptic_dissector_max_stacks) drop on damage taken;
-- cryptic_dissector_ability_stacks refills them on any combat ability use
-- (cryptic_buff_templates.lua:1359-1480).
local DISSECTOR_STACK_BUFF = "cryptic_dissector_stack"
local DISSECTOR_BASE_MAX_STACKS = 6
local DISSECTOR_TALENT_MAX_STACKS = 8
-- Discharge spends at most 3 charges per press (player_unit_ability_extension.lua:1574-1598).
local DISCHARGE_MAX_SPEND = 3

local function _talent_rules_enabled()
	return not _is_talent_aware_enabled or _is_talent_aware_enabled() == true
end

-- Stepped keystone buffs carry stack_offset = -1, and the engine itself reads them
-- as current_stacks - 1 (cryptic_buff_templates.lua:1428, :1594).
local function _keystone_stacks(context, buff_name)
	local current_stacks = context.current_stacks
	if not current_stacks then
		return 0
	end
	return math.max((current_stacks(buff_name) or 0) - 1, 0)
end

local function _has_talent(context, talent_name)
	local talents = context and context.talents

	if talents == nil then
		if _debug_log and _debug_enabled and _debug_enabled() and not _missing_talents_context_logged then
			_missing_talents_context_logged = true
			_debug_log(
				"missing_talents_context:skitarii",
				0,
				"skitarii heuristic context missing talents table; talent-gated rules stay off",
				nil,
				"debug"
			)
		end

		return false
	end

	return talents[talent_name] ~= nil
end

-- True when spending `charges_spent` combat charges completes the Overload keystone.
local function _overload_triggers(context, charges_spent)
	if not _talent_rules_enabled() or not _has_talent(context, "cryptic_overload_keystone_abilities") then
		return false
	end
	if charges_spent < 1 or (context.allies_in_coherency or 0) < 1 then
		return false
	end
	local stacks = _keystone_stacks(context, OVERLOAD_STACK_BUFF)
	return stacks + charges_spent * OVERLOAD_STACKS_PER_CHARGE >= OVERLOAD_MAX_STACKS
end

-- True when Dissector is at half its stacks or lower and the ability would refill it.
local function _dissector_low(context)
	if not _talent_rules_enabled() or not _has_talent(context, "cryptic_dissector_ability_stacks") then
		return false
	end
	local max_stacks = _has_talent(context, "cryptic_dissector_max_stacks") and DISSECTOR_TALENT_MAX_STACKS
		or DISSECTOR_BASE_MAX_STACKS
	return _keystone_stacks(context, DISSECTOR_STACK_BUFF) <= max_stacks / 2
end

-- Redline adds a combat charge (cryptic_buff_templates.lua:1862-1868); at the cap
-- the ability stops regenerating, so the banked charge is wasted time.
local function _redline_charges_capped(context)
	if not _talent_rules_enabled() or not _has_talent(context, "cryptic_redline") then
		return false
	end
	local max_charges = context.combat_ability_max_charges
	return max_charges ~= nil and max_charges > 0 and (context.combat_ability_charges or 0) >= max_charges
end

local function _discharge(context, thresholds, upgraded)
	if context.num_nearby == 0 then
		return false, "cryptic_discharge_block_no_enemies"
	end
	if context.ally_interacting then
		return true, "cryptic_discharge_protect_interactor"
	end
	if context.toughness_pct < thresholds.emergency_toughness and context.melee_count >= thresholds.emergency_melee then
		return true, "cryptic_discharge_emergency"
	end

	local charges = context.combat_ability_charges or 0
	if charges >= thresholds.full_charges then
		if context.num_nearby >= thresholds.crowd_nearby then
			return true, "cryptic_discharge_full_crowd"
		end

		local target_distance = context.target_enemy_distance
		if
			context.elite_count + context.monster_count >= 1
			and target_distance ~= nil
			and target_distance <= thresholds.elite_distance
		then
			return true, "cryptic_discharge_full_elite"
		end
	end
	if
		upgraded
		and charges >= thresholds.malfunction_charges
		and context.ranged_count >= thresholds.malfunction_ranged
	then
		return true, "cryptic_discharge_malfunction_ranged"
	end
	if context.num_nearby >= 2 and _overload_triggers(context, math.min(charges, DISCHARGE_MAX_SPEND)) then
		return true, "cryptic_discharge_overload_trigger"
	end
	if charges >= 2 and context.num_nearby >= 2 and _dissector_low(context) then
		return true, "cryptic_discharge_dissector_restore"
	end
	if context.num_nearby >= 2 and _redline_charges_capped(context) then
		return true, "cryptic_discharge_redline_capped"
	end

	return false, "cryptic_discharge_hold"
end

local function _can_activate_cryptic_discharge_base(context, thresholds)
	return _discharge(context, thresholds, false)
end

local function _can_activate_cryptic_discharge(context, thresholds)
	return _discharge(context, thresholds, true)
end

local function _can_activate_cryptic_precision_stance(context, thresholds)
	-- A press while active toggles the stance off (action_cryptic_precision_stance_toggle.lua:34-44).
	if context.combat_ability_active then
		return false, "cryptic_precision_stance_block_active"
	end
	-- #38: gunners shoot from beyond the 5 m proximity radius, so a live ranged
	-- target counts as an enemy here; num_nearby alone blocked every ranged fight.
	if context.num_nearby == 0 and not context.target_enemy then
		return false, "cryptic_precision_stance_block_no_enemies"
	end
	if context.melee_count >= thresholds.melee_pressure then
		return false, "cryptic_precision_stance_block_melee_pressure"
	end
	local ranged_count = context.ranged_count
	if context.count_ranged_enemies then
		ranged_count = math.max(ranged_count, context.count_ranged_enemies(PRECISION_STANCE_RANGED_SCAN_DISTANCE))
	end
	if
		context.target_enemy_type == "ranged"
		and (context.target_is_elite_special or ranged_count >= thresholds.priority_ranged)
	then
		return true, "cryptic_precision_stance_ranged_priority"
	end
	if ranged_count >= thresholds.density_ranged then
		return true, "cryptic_precision_stance_ranged_density"
	end
	if context.target_enemy and context.target_enemy_type == "ranged" and _dissector_low(context) then
		return true, "cryptic_precision_stance_dissector_restore"
	end

	return false, "cryptic_precision_stance_hold"
end

local function _can_activate_cryptic_chordclaw(context, thresholds)
	local target_distance = context.target_enemy_distance
	if context.target_enemy == nil or target_distance == nil or target_distance > thresholds.reach then
		return false, "cryptic_chordclaw_block_out_of_reach"
	end
	if context.target_is_elite_special or context.target_is_monster then
		return true, "cryptic_chordclaw_priority_target"
	end
	if context.toughness_pct < thresholds.emergency_toughness and context.melee_count >= thresholds.emergency_melee then
		return true, "cryptic_chordclaw_emergency"
	end
	if
		_talent_rules_enabled()
		and _has_talent(context, "cryptic_chordclaw_consecutive_bonus")
		and context.current_stacks
		and context.current_stacks(CHORDCLAW_CONSECUTIVE_BONUS_BUFF) > 0
		and context.melee_count >= thresholds.chain_melee
	then
		return true, "cryptic_chordclaw_chain"
	end
	if _overload_triggers(context, 1) then
		return true, "cryptic_chordclaw_overload_trigger"
	end
	if context.melee_count >= 1 and _dissector_low(context) then
		return true, "cryptic_chordclaw_dissector_restore"
	end
	if context.melee_count >= 1 and _redline_charges_capped(context) then
		return true, "cryptic_chordclaw_redline_capped"
	end

	return false, "cryptic_chordclaw_hold"
end

return {
	init = function(deps)
		_debug_log = deps.debug_log
		_debug_enabled = deps.debug_enabled
		_is_talent_aware_enabled = deps.is_talent_aware_enabled
		_missing_talents_context_logged = false
	end,
	template_heuristics = {
		cryptic_discharge_base = _can_activate_cryptic_discharge_base,
		cryptic_discharge = _can_activate_cryptic_discharge,
		cryptic_precision_stance = _can_activate_cryptic_precision_stance,
	},
	heuristic_thresholds = {
		cryptic_discharge_base = DISCHARGE_THRESHOLDS,
		cryptic_discharge = DISCHARGE_THRESHOLDS,
		cryptic_precision_stance = PRECISION_STANCE_THRESHOLDS,
	},
	item_heuristics = {
		cryptic_chordclaw = _can_activate_cryptic_chordclaw,
	},
	item_thresholds = {
		cryptic_chordclaw = CHORDCLAW_THRESHOLDS,
	},
}

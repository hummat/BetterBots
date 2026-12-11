-- Skitarii (archetype `cryptic`) combat-ability heuristics. Rules and their rationale:
-- docs/classes/skitarii-tactics.md. Balanced carries the documented thresholds; testing
-- fires at the lowest bar so live runs exercise the abilities, then the testing profile
-- override in heuristics._apply_behavior_profile still applies.

local _debug_log
local _debug_enabled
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
	if context.num_nearby == 0 then
		return false, "cryptic_precision_stance_block_no_enemies"
	end
	if context.melee_count >= thresholds.melee_pressure then
		return false, "cryptic_precision_stance_block_melee_pressure"
	end
	if
		context.target_enemy_type == "ranged"
		and (context.target_is_elite_special or context.ranged_count >= thresholds.priority_ranged)
	then
		return true, "cryptic_precision_stance_ranged_priority"
	end
	if context.ranged_count >= thresholds.density_ranged then
		return true, "cryptic_precision_stance_ranged_density"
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
		_has_talent(context, "cryptic_chordclaw_consecutive_bonus")
		and context.current_stacks
		and context.current_stacks(CHORDCLAW_CONSECUTIVE_BONUS_BUFF) > 0
		and context.melee_count >= thresholds.chain_melee
	then
		return true, "cryptic_chordclaw_chain"
	end

	return false, "cryptic_chordclaw_hold"
end

return {
	init = function(deps)
		_debug_log = deps.debug_log
		_debug_enabled = deps.debug_enabled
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

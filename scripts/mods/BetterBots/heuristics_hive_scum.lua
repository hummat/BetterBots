-- Per-preset thresholds. Balanced keeps the original hardcoded values; testing
-- fires at the lowest bar so live runs exercise the abilities often, then the
-- testing profile override in heuristics._apply_behavior_profile still applies.
-- `low_toughness` fires when toughness_pct is below it; the `*_nearby` and
-- `*_count` values are minimum enemy counts.
local BROKER_FOCUS_THRESHOLDS = {
	testing = { low_toughness = 0.80, ranged_nearby = 1, density_nearby = 2 },
	aggressive = { low_toughness = 0.65, ranged_nearby = 1, density_nearby = 3 },
	balanced = { low_toughness = 0.50, ranged_nearby = 2, density_nearby = 4 },
	conservative = { low_toughness = 0.35, ranged_nearby = 3, density_nearby = 6 },
}

local BROKER_RAGE_THRESHOLDS = {
	testing = { low_toughness = 0.80, melee_nearby = 2, melee_count = 1, density_nearby = 3 },
	aggressive = { low_toughness = 0.65, melee_nearby = 2, melee_count = 1, density_nearby = 4 },
	balanced = { low_toughness = 0.50, melee_nearby = 3, melee_count = 2, density_nearby = 5 },
	conservative = { low_toughness = 0.35, melee_nearby = 4, melee_count = 3, density_nearby = 7 },
}

-- `corruption_pct` fires when the most corrupted coherent ally is above it.
local STIMM_FIELD_THRESHOLDS = {
	testing = { corruption_pct = 0.10, aid_nearby = 1 },
	aggressive = { corruption_pct = 0.20, aid_nearby = 1 },
	balanced = { corruption_pct = 0.30, aid_nearby = 2 },
	conservative = { corruption_pct = 0.45, aid_nearby = 3 },
}

local function _can_activate_broker_focus(context, thresholds)
	if context.num_nearby == 0 then
		return false, "broker_focus_block_no_enemies"
	end
	if context.toughness_pct < thresholds.low_toughness then
		return true, "broker_focus_low_toughness"
	end
	if context.target_enemy_type == "ranged" and context.num_nearby >= thresholds.ranged_nearby then
		return true, "broker_focus_ranged_pressure"
	end
	if context.num_nearby >= thresholds.density_nearby then
		return true, "broker_focus_density"
	end

	return false, "broker_focus_hold"
end

local function _can_activate_broker_rage(context, thresholds)
	if context.num_nearby == 0 then
		return false, "broker_rage_block_no_enemies"
	end
	if context.toughness_pct < thresholds.low_toughness then
		return true, "broker_rage_low_toughness"
	end
	if context.num_nearby >= thresholds.melee_nearby and context.melee_count >= thresholds.melee_count then
		return true, "broker_rage_melee_pressure"
	end
	if (context.elite_count + context.monster_count) >= 1 and context.num_nearby >= 1 then
		return true, "broker_rage_elite_pressure"
	end
	if context.num_nearby >= thresholds.density_nearby then
		return true, "broker_rage_density"
	end
	if context.target_enemy_type == "ranged" and context.num_nearby <= 2 then
		return false, "broker_rage_block_ranged_only"
	end

	return false, "broker_rage_hold"
end

local function _can_activate_stimm_field(context, thresholds)
	if context.allies_in_coherency == 0 then
		return false, "stimm_block_no_allies"
	end
	if context.ally_interacting and context.num_nearby >= 1 then
		return true, "stimm_protect_interactor"
	end
	if context.max_ally_corruption_pct > thresholds.corruption_pct then
		return true, "stimm_corruption_heal"
	end
	if context.target_ally_needs_aid and context.num_nearby >= thresholds.aid_nearby then
		return true, "stimm_ally_aid"
	end
	return false, "stimm_hold"
end

return {
	template_heuristics = {
		broker_focus = _can_activate_broker_focus,
		broker_punk_rage = _can_activate_broker_rage,
	},
	heuristic_thresholds = {
		broker_focus = BROKER_FOCUS_THRESHOLDS,
		broker_punk_rage = BROKER_RAGE_THRESHOLDS,
	},
	item_heuristics = {
		broker_ability_stimm_field = _can_activate_stimm_field,
	},
	item_thresholds = {
		broker_ability_stimm_field = STIMM_FIELD_THRESHOLDS,
	},
}

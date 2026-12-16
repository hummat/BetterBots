local _debug_log
local _debug_enabled
local _is_talent_aware_enabled
local _fixed_time
local _missing_talents_context_logged = false

-- #38 talent-aware rules. Tree nodes (scripts/ui/views/talent_builder_view/layouts/zealot_tree.lua).
-- Until Death modifier: any combat ability other than stealth or the relic channel grants
-- `zealot_resist_death_temp`, unkillable for 4 s (zealot_buff_templates.lua:5061-5083, :5142-5155;
-- talent_settings_zealot.lua:266).
local RESIST_DEATH_ABILITY = "zealot_resist_death_ability"
local RESIST_DEATH_HEALTH = 0.30
-- Fury of the Faithful second charge (zealot_talents.lua:426-447,
-- PlayerAbilities.zealot_targeted_dash_improved_double).
local DASH_EXTRA_CHARGE = "zealot_additional_charge_of_ability"
-- Leaving Shroudfield restores toughness over time and reduces damage taken
-- (zealot_talents.lua:597-627).
local STEALTH_LEAVE_TOUGHNESS = "zealot_leaving_stealth_restores_toughness"
-- Mortis Trials relic buff: the channel cleanses ally corruption
-- (action_zealot_channel.lua:66; hordes_legendary_zealot_buff_templates.lua:183-193, max_stacks 1).
local RELIC_CORRUPTION_BUFF = "hordes_buff_zealot_channel_heals_corruption"
local RELIC_CORRUPTION_PCT = 0.10
-- docs/classes/zealot-tactics.md: a monstrosity within 20 m is the dominant relic trigger.
local RELIC_MONSTER_DIST = 20

local function _talent_rule(context, talent_name)
	if _is_talent_aware_enabled and not _is_talent_aware_enabled() then
		return false
	end

	local talents = context and context.talents
	return talents ~= nil and talents[talent_name] ~= nil
end

-- One line per talent-driven decision; rate-limited per rule by debug_log.
local function _talent_decision(can_activate, rule, talent_name)
	if _debug_log and _debug_enabled and _debug_enabled() then
		_debug_log(
			"talent_rule:" .. rule,
			_fixed_time and _fixed_time() or 0,
			"talent rule " .. rule .. " (talent=" .. talent_name .. ", activate=" .. tostring(can_activate) .. ")",
			nil,
			"debug"
		)
	end

	return can_activate, rule
end

local ZEALOT_DASH_THRESHOLDS = {
	aggressive = {
		low_toughness = 0.45,
		elite_min_dist = 3,
		elite_max_dist = 28,
		combat_gap_nearby = 1,
		combat_gap_min_dist = 3,
		combat_gap_max_dist = 22,
	},
	balanced = {
		low_toughness = 0.30,
		elite_min_dist = 5,
		elite_max_dist = 20,
		combat_gap_nearby = 2,
		combat_gap_min_dist = 4,
		combat_gap_max_dist = 15,
	},
	conservative = {
		low_toughness = 0.20,
		elite_min_dist = 6,
		elite_max_dist = 15,
		combat_gap_nearby = 3,
		combat_gap_min_dist = 5,
		combat_gap_max_dist = 10,
	},
}

local HARD_ALLY_AID_TYPES = {
	knocked_down = true,
	ledge = true,
	netted = true,
	hogtied = true,
}

local function _has_talent(context, talent_name)
	local talents = context and context.talents

	if talents == nil then
		if _debug_log and _debug_enabled and _debug_enabled() and not _missing_talents_context_logged then
			_missing_talents_context_logged = true
			_debug_log(
				"missing_talents_context:zealot",
				0,
				"zealot heuristic context missing talents table; build-aware checks falling back to untuned defaults",
				nil,
				"debug"
			)
		end
		return false
	end

	return talents[talent_name] ~= nil
end

local function _target_ally_needs_hard_aid(context)
	return context.target_ally_needs_aid == true and HARD_ALLY_AID_TYPES[context.target_ally_need_type] == true
end

local function _can_activate_zealot_dash(context, thresholds)
	local target_distance = context.target_enemy_distance
	if not context.target_enemy then
		return false, "zealot_dash_block_no_target"
	end
	-- The dash itself is the trigger, so a point-blank target is fine here.
	if
		context.health_pct < RESIST_DEATH_HEALTH
		and context.num_nearby >= 1
		and _talent_rule(context, RESIST_DEATH_ABILITY)
	then
		return _talent_decision(true, "zealot_dash_resist_death_emergency", RESIST_DEATH_ABILITY)
	end
	if target_distance and target_distance < 3 then
		return false, "zealot_dash_block_target_too_close"
	end
	if context.ally_interacting and (context.ally_interacting_distance or math.huge) <= 12 then
		return false, "zealot_dash_block_protecting_interactor"
	end
	if context.target_is_super_armor then
		return false, "zealot_dash_block_super_armor"
	end
	if _target_ally_needs_hard_aid(context) and (context.target_ally_distance or math.huge) > 3 then
		return true, "zealot_dash_ally_aid"
	end
	if context.priority_target_enemy and target_distance and target_distance > 4 then
		return true, "zealot_dash_priority_target"
	end
	if
		context.toughness_pct < thresholds.low_toughness
		and context.num_nearby > 0
		and target_distance
		and target_distance > 3
		and target_distance < 20
	then
		return true, "zealot_dash_low_toughness"
	end
	if
		context.target_is_elite_special
		and target_distance
		and target_distance > thresholds.elite_min_dist
		and target_distance < thresholds.elite_max_dist
	then
		return true, "zealot_dash_elite_special_gap"
	end
	if
		context.target_is_elite_special
		and target_distance
		and target_distance > 3
		and target_distance < thresholds.elite_max_dist
		and (context.combat_ability_charges or 0) >= 2
		and _talent_rule(context, DASH_EXTRA_CHARGE)
	then
		return _talent_decision(true, "zealot_dash_spare_charge_elite", DASH_EXTRA_CHARGE)
	end
	if
		context.num_nearby >= thresholds.combat_gap_nearby
		and target_distance
		and target_distance > thresholds.combat_gap_min_dist
		and target_distance < thresholds.combat_gap_max_dist
	then
		return true, "zealot_dash_combat_gap_close"
	end

	return false, "zealot_dash_hold"
end

local ZEALOT_INVISIBILITY_THRESHOLDS = {
	aggressive = {
		emergency_toughness = 0.45,
		emergency_health = 0.45,
		overwhelmed_nearby = 3,
		overwhelmed_toughness = 0.75,
		ally_dist = 18,
		ally_nearby = 1,
	},
	balanced = {
		emergency_toughness = 0.30,
		emergency_health = 0.30,
		overwhelmed_nearby = 4,
		overwhelmed_toughness = 0.60,
		ally_dist = 12,
		ally_nearby = 2,
	},
	conservative = {
		emergency_toughness = 0.20,
		emergency_health = 0.20,
		overwhelmed_nearby = 5,
		overwhelmed_toughness = 0.45,
		ally_dist = 8,
		ally_nearby = 3,
	},
}

local function _can_activate_zealot_invisibility(context, thresholds)
	local martyrdom = _has_talent(context, "zealot_martyrdom")
	if context.num_nearby == 0 then
		return false, "zealot_stealth_block_no_enemies"
	end
	if
		(context.toughness_pct < thresholds.emergency_toughness and context.num_nearby >= 2)
		or (context.health_pct < thresholds.emergency_health and not martyrdom)
	then
		return true, "zealot_stealth_emergency"
	end
	if
		context.num_nearby >= thresholds.overwhelmed_nearby
		and context.toughness_pct < thresholds.overwhelmed_toughness
	then
		return true, "zealot_stealth_overwhelmed"
	end
	if context.toughness_pct < 0.50 and context.num_nearby >= 2 and _talent_rule(context, STEALTH_LEAVE_TOUGHNESS) then
		return _talent_decision(true, "zealot_stealth_leave_toughness_reset", STEALTH_LEAVE_TOUGHNESS)
	end
	if
		context.target_ally_needs_aid
		and (context.target_ally_distance or math.huge) <= thresholds.ally_dist
		and context.num_nearby >= thresholds.ally_nearby
	then
		return true, "zealot_stealth_ally_reposition"
	end
	if martyrdom and context.health_pct < thresholds.emergency_health then
		return false, "zealot_stealth_hold_martyrdom_low_health"
	end

	return false, "zealot_stealth_hold"
end

local ZEALOT_RELIC_THRESHOLDS = {
	aggressive = {
		team_toughness = 0.55,
		team_max_enemies = 3,
		self_critical_toughness = 0.35,
		self_max_enemies = 4,
	},
	balanced = {
		team_toughness = 0.40,
		team_max_enemies = 2,
		self_critical_toughness = 0.25,
		self_max_enemies = 3,
	},
	conservative = {
		team_toughness = 0.30,
		team_max_enemies = 1,
		self_critical_toughness = 0.15,
		self_max_enemies = 2,
	},
}

local function _can_activate_zealot_relic(context, thresholds)
	if context.in_hazard and context.num_nearby >= 1 then
		return true, "zealot_relic_hazard"
	end
	if context.num_nearby >= 5 and context.toughness_pct < 0.30 then
		return false, "zealot_relic_block_overwhelmed"
	end
	-- Any aggroed monster within 20 m, not only the current target; the 5 m
	-- enemies_in_proximity scan cannot see that far (bot_perception_extension.lua:8, :178).
	local monster_distance = context.target_is_monster
		and not context.target_is_dormant_daemonhost
		and context.target_enemy_distance
	if
		not (monster_distance and monster_distance < RELIC_MONSTER_DIST) and context.nearest_aggroed_monster_distance
	then
		monster_distance = context.nearest_aggroed_monster_distance(RELIC_MONSTER_DIST)
	end
	if monster_distance and monster_distance < RELIC_MONSTER_DIST then
		return true, "zealot_relic_monster"
	end
	if
		context.allies_in_coherency >= 2
		and context.max_ally_corruption_pct > RELIC_CORRUPTION_PCT
		and context.current_stacks
		and context.current_stacks(RELIC_CORRUPTION_BUFF) > 0
	then
		return true, "zealot_relic_corruption_heal"
	end
	if context.ally_interacting and context.allies_in_coherency >= 1 and context.num_nearby >= 1 then
		return true, "zealot_relic_protect_interactor"
	end
	if
		context.avg_ally_toughness_pct < thresholds.team_toughness
		and context.allies_in_coherency >= 2
		and context.num_nearby < thresholds.team_max_enemies
	then
		return true, "zealot_relic_team_low_toughness"
	end
	if
		context.toughness_pct < thresholds.self_critical_toughness
		and context.num_nearby < thresholds.self_max_enemies
	then
		return true, "zealot_relic_self_critical"
	end
	if context.allies_in_coherency == 0 then
		return false, "zealot_relic_block_no_allies"
	end
	return false, "zealot_relic_hold"
end

return {
	init = function(deps)
		_debug_log = deps and deps.debug_log or nil
		_debug_enabled = deps and deps.debug_enabled or nil
		_is_talent_aware_enabled = deps and deps.is_talent_aware_enabled or nil
		_fixed_time = deps and deps.fixed_time or nil
		_missing_talents_context_logged = false
	end,
	template_heuristics = {
		zealot_dash = _can_activate_zealot_dash,
		zealot_invisibility = _can_activate_zealot_invisibility,
	},
	heuristic_thresholds = {
		zealot_dash = ZEALOT_DASH_THRESHOLDS,
		zealot_invisibility = ZEALOT_INVISIBILITY_THRESHOLDS,
	},
	item_heuristics = {
		zealot_relic = _can_activate_zealot_relic,
	},
	item_thresholds = {
		zealot_relic = ZEALOT_RELIC_THRESHOLDS,
	},
}

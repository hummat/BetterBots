local ADAMANT_STANCE_THRESHOLDS = {
	aggressive = {
		low_toughness = 0.45,
		surrounded_nearby = 1,
		surrounded_toughness = 0.85,
		elite_count = 1,
		elite_toughness = 0.65,
		opener_melee = 2,
	},
	balanced = {
		low_toughness = 0.30,
		surrounded_nearby = 2,
		surrounded_toughness = 0.70,
		elite_count = 2,
		elite_toughness = 0.50,
		opener_melee = 2,
	},
	conservative = {
		low_toughness = 0.20,
		surrounded_nearby = 3,
		surrounded_toughness = 0.55,
		elite_count = 3,
		elite_toughness = 0.35,
		opener_melee = 3,
	},
}

-- Castigator's Stance carries the no_sprint keyword (adamant_buff_templates.lua:718),
-- so it must not start while the bot still has to run to a disabled ally.
local STANCE_SPRINT_TO_ALLY_DISTANCE = 6
local STANCE_IDLE_TOUGHNESS = 0.70
-- #38: adamant_stance_elite_kills_stack_damage (adamant_talents.lua:292-318) stacks
-- damage on elite kills during the stance; open it when an elite is in melee reach.
local STANCE_ELITE_KILL_DISTANCE = 5
-- #38: adamant_forceful_ability_damage (adamant_talents.lua:1584-1601) turns every
-- Forceful stack (max 10, talent_settings_adamant.lua:268-283) into a 12 s strength
-- stack when the combat ability fires (adamant_buff_templates.lua:1366-1372, :1486-1499).
local FORCEFUL_MAX_STACKS = 10

local _is_monster_signal_allowed
local _is_talent_aware_enabled

local function _talent_rules_enabled(context, talent_name)
	if _is_talent_aware_enabled and _is_talent_aware_enabled() ~= true then
		return false
	end
	local talents = context.talents
	return talents ~= nil and talents[talent_name] ~= nil
end

local function _forceful_stacks_full(context)
	if not _talent_rules_enabled(context, "adamant_forceful_ability_damage") then
		return false
	end
	local current_stacks = context.current_stacks
	return current_stacks ~= nil and (current_stacks("adamant_forceful_stacks") or 0) >= FORCEFUL_MAX_STACKS
end

local HARD_ALLY_AID_TYPES = {
	knocked_down = true,
	ledge = true,
	netted = true,
	hogtied = true,
}

local function _target_ally_needs_hard_aid(context)
	return context.target_ally_needs_aid == true and HARD_ALLY_AID_TYPES[context.target_ally_need_type] == true
end

local function _can_activate_adamant_stance(context, thresholds)
	local target_distance = context.target_enemy_distance
	if context.toughness_pct < thresholds.low_toughness then
		return true, "adamant_stance_low_toughness"
	end
	if
		_target_ally_needs_hard_aid(context)
		and (context.target_ally_distance or 0) > STANCE_SPRINT_TO_ALLY_DISTANCE
	then
		return false, "adamant_stance_block_sprint_to_ally"
	end
	if _is_monster_signal_allowed(context) and target_distance and target_distance < 8 then
		return true, "adamant_stance_monster_pressure"
	end
	if context.toughness_pct > STANCE_IDLE_TOUGHNESS and context.num_nearby == 0 then
		return false, "adamant_stance_block_idle"
	end
	if
		context.num_nearby >= thresholds.surrounded_nearby
		and context.toughness_pct < thresholds.surrounded_toughness
	then
		return true, "adamant_stance_surrounded"
	end
	-- Proactive opener (docs/classes/arbites-tactics.md): the 50 s cooldown keeps
	-- it from re-firing, so no separate recent-use check is needed.
	local opener_melee = thresholds.opener_melee
	if opener_melee and (context.melee_count or 0) >= opener_melee and context.target_enemy_type == "melee" then
		return true, "adamant_stance_melee_opener"
	end
	if context.elite_count >= thresholds.elite_count and context.toughness_pct < thresholds.elite_toughness then
		return true, "adamant_stance_elite_pressure"
	end
	if
		_talent_rules_enabled(context, "adamant_stance_elite_kills_stack_damage")
		and context.target_is_elite
		and target_distance
		and target_distance <= STANCE_ELITE_KILL_DISTANCE
	then
		return true, "adamant_stance_elite_kill_window"
	end
	if _forceful_stacks_full(context) and (context.melee_count or 0) >= 1 then
		return true, "adamant_stance_forceful_full_stacks"
	end

	return false, "adamant_stance_hold"
end

local ADAMANT_CHARGE_THRESHOLDS = {
	aggressive = { density_nearby = 1, density_max_dist = 14 },
	balanced = { density_nearby = 2, density_max_dist = 10 },
	conservative = { density_nearby = 3, density_max_dist = 7 },
}

local function _can_activate_adamant_charge(context, thresholds)
	local target_distance = context.target_enemy_distance
	if target_distance and target_distance < 3 then
		return false, "adamant_charge_block_target_too_close"
	end
	if context.ally_interacting and (context.ally_interacting_distance or math.huge) <= 12 then
		return false, "adamant_charge_block_protecting_interactor"
	end
	if _target_ally_needs_hard_aid(context) and (context.target_ally_distance or math.huge) > 3 then
		return true, "adamant_charge_ally_aid"
	end
	if context.num_nearby == 0 and not context.priority_target_enemy and not context.target_is_elite_special then
		return false, "adamant_charge_block_no_pressure"
	end
	if
		_forceful_stacks_full(context)
		and target_distance
		and target_distance > 3
		and target_distance < thresholds.density_max_dist
	then
		return true, "adamant_charge_forceful_full_stacks"
	end
	if
		context.num_nearby >= thresholds.density_nearby
		and target_distance
		and target_distance > 3
		and target_distance < thresholds.density_max_dist
	then
		return true, "adamant_charge_density"
	end
	if
		context.target_is_elite_special
		and target_distance
		and target_distance > 3
		and target_distance < thresholds.density_max_dist
	then
		return true, "adamant_charge_elite_special"
	end
	if context.priority_target_enemy and target_distance and target_distance > 3 then
		return true, "adamant_charge_priority_target"
	end

	return false, "adamant_charge_hold"
end

local ADAMANT_SHOUT_THRESHOLDS = {
	aggressive = {
		low_toughness = 0.40,
		low_toughness_nearby = 1,
		density_nearby = 3,
		density_toughness = 0.75,
		elite_toughness = 0.65,
	},
	balanced = {
		low_toughness = 0.25,
		low_toughness_nearby = 2,
		density_nearby = 4,
		density_toughness = 0.60,
		elite_toughness = 0.50,
	},
	conservative = {
		low_toughness = 0.15,
		low_toughness_nearby = 3,
		density_nearby = 5,
		density_toughness = 0.45,
		elite_toughness = 0.35,
	},
}

local function _can_activate_adamant_shout(context, thresholds)
	if context.ally_interacting and context.num_nearby >= 1 then
		return true, "adamant_shout_protect_interactor"
	end
	if context.toughness_pct < thresholds.low_toughness and context.num_nearby >= thresholds.low_toughness_nearby then
		return true, "adamant_shout_low_toughness"
	end
	if context.num_nearby >= thresholds.density_nearby and context.toughness_pct < thresholds.density_toughness then
		return true, "adamant_shout_density"
	end
	if
		(context.elite_count + context.special_count) >= 1
		and context.num_nearby >= 2
		and context.toughness_pct < thresholds.elite_toughness
	then
		return true, "adamant_shout_elite_pressure"
	end

	return false, "adamant_shout_hold"
end

local DRONE_THRESHOLDS = {
	aggressive = {
		block_low_value_enemies = 1,
		team_horde_nearby = 3,
		overwhelmed_nearby = 4,
		overwhelmed_toughness = 0.65,
	},
	balanced = {
		block_low_value_enemies = 2,
		team_horde_nearby = 4,
		overwhelmed_nearby = 5,
		overwhelmed_toughness = 0.50,
	},
	conservative = {
		block_low_value_enemies = 3,
		team_horde_nearby = 5,
		overwhelmed_nearby = 6,
		overwhelmed_toughness = 0.35,
	},
}

local function _can_activate_drone(context, thresholds)
	-- #86: a downed ally may not count toward coherency, so this runs before that block.
	-- The drone's ally buff carries revive_speed_modifier with the Arbites drone talent
	-- (adamant_buff_templates.lua:454-462).
	if context.revive_cover_target and context.num_nearby >= 1 then
		return true, "drone_revive_cover"
	end
	-- Allies inside the drone's 7.5 m buff radius (talent_settings_adamant.lua:76,
	-- player_projectile_templates.lua:1199), not the coherency count.
	local allies_in_range = context.allies_within_drone_radius or 0
	if allies_in_range == 0 then
		return false, "drone_block_no_allies"
	end
	if _is_monster_signal_allowed(context) and allies_in_range >= 1 then
		return true, "drone_monster_fight"
	end
	if context.num_nearby <= thresholds.block_low_value_enemies then
		return false, "drone_block_low_value"
	end
	local team_horde_threshold = thresholds.team_horde_nearby
	if context.ally_interacting then
		team_horde_threshold = team_horde_threshold - 1
	end
	if allies_in_range >= 2 and context.num_nearby >= team_horde_threshold then
		return true, "drone_team_horde"
	end
	if
		context.num_nearby >= thresholds.overwhelmed_nearby
		and context.toughness_pct < thresholds.overwhelmed_toughness
	then
		return true, "drone_overwhelmed"
	end
	return false, "drone_hold"
end

return {
	init = function(deps)
		assert(deps.is_monster_signal_allowed, "heuristics_arbites: is_monster_signal_allowed dep required")
		_is_monster_signal_allowed = deps.is_monster_signal_allowed
		_is_talent_aware_enabled = deps.is_talent_aware_enabled
	end,
	template_heuristics = {
		adamant_stance = _can_activate_adamant_stance,
		adamant_charge = _can_activate_adamant_charge,
		adamant_shout = _can_activate_adamant_shout,
	},
	heuristic_thresholds = {
		adamant_stance = ADAMANT_STANCE_THRESHOLDS,
		adamant_charge = ADAMANT_CHARGE_THRESHOLDS,
		adamant_shout = ADAMANT_SHOUT_THRESHOLDS,
	},
	item_heuristics = {
		adamant_area_buff_drone = _can_activate_drone,
	},
	item_thresholds = {
		adamant_area_buff_drone = DRONE_THRESHOLDS,
	},
}

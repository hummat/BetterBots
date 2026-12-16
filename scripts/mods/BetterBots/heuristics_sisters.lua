-- Sisters Novitiate (archetype `dauntless`) ability heuristics. Rules and their rationale:
-- docs/classes/sisters-tactics.md. Each ability can sit in the combat or the blitz slot
-- (dauntless_tree.lua ability_choice nodes), so the same rule serves the item fallback
-- (combat slot) and the grenade fallback (blitz slot). Both slots spend one faith pool of
-- 100 that refills 1 per second (talent_settings_dauntless.lua:14-17).

local _is_monster_signal_allowed
local _shared_rules
local _holy_grenade_rule
-- Runtime refs from wire() (bootstrap); absent in specs that only run init().
local _is_feature_enabled
local _debug_log
local _debug_enabled
local _unit_label
local _fixed_time

-- Interactions where a downed or disabled ally depends on the interactor.
local RESCUE_INTERACTIONS = {
	revive = true,
	rescue = true,
	pull_up = true,
	remove_net = true,
}

-- Banner: 100 faith, 30 s; every 1.2 s each player in its line of sight gains toughness
-- (dauntless_banner_system.lua:62-106, talent_settings_dauntless.lua:170-212). It costs the
-- whole base pool, so it waits for a fight the team holds.
local BANNER_THRESHOLDS = {
	aggressive = {
		horde_nearby = 4,
		horde_allies = 1,
		team_toughness = 0.7,
		team_toughness_nearby = 2,
		revive_cover_nearby = 2,
	},
	balanced = {
		horde_nearby = 6,
		horde_allies = 2,
		team_toughness = 0.6,
		team_toughness_nearby = 3,
		revive_cover_nearby = 3,
	},
	conservative = {
		horde_nearby = 8,
		horde_allies = 2,
		team_toughness = 0.5,
		team_toughness_nearby = 4,
		revive_cover_nearby = 4,
	},
}

-- Buff drone: 50 faith, thrown forward; 8 pulses, 2 s apart, that stagger enemies in a lane
-- in the drone's facing and pulse only while enemies stand in it
-- (talent_settings_dauntless.lua:62-92, proximity_dauntless_area_buff_drone.lua:171-216).
local BUFF_DRONE_THRESHOLDS = {
	aggressive = {
		min_nearby = 2,
		horde_nearby = 4,
		peel_toughness = 0.5,
		peel_melee = 2,
	},
	balanced = {
		min_nearby = 3,
		horde_nearby = 5,
		peel_toughness = 0.35,
		peel_melee = 3,
	},
	conservative = {
		min_nearby = 4,
		horde_nearby = 7,
		peel_toughness = 0.25,
		peel_melee = 4,
	},
}

-- Prayer: 65 faith, a 1 s uninterruptible cast, then 5 s of x0.25 damage taken, unkillable
-- and undisableable for the Sister and every player within 12.5 m not behind her
-- (dauntless_buff_templates.lua:259-340, action_dauntless_prayer.lua:94-137). It is the
-- emergency button: next to a banner it would otherwise eat the faith the banner needs.
local PRAYER_THRESHOLDS = {
	aggressive = {
		self_toughness = 0.45,
		self_melee = 1,
		low_health = 0.5,
		team_toughness = 0.45,
		team_nearby = 2,
		interactor_nearby = 1,
		monster_toughness = 0.8,
		crowd_nearby = 5,
		crowd_toughness = 0.6,
		revive_cover_nearby = 1,
	},
	-- #123: the balanced prayer never fired in the 2026-12 Solo Play runs. enemies_in_proximity
	-- counts only 5 m (bot_perception_extension.lua:8), so 2 melee enemies under 25 % toughness
	-- or 4 enemies with the team under 30 % rarely lined up before a bot went down.
	balanced = {
		self_toughness = 0.35,
		self_melee = 2,
		low_health = 0.4,
		team_toughness = 0.4,
		team_nearby = 3,
		interactor_nearby = 1,
		monster_toughness = 0.7,
		crowd_nearby = 6,
		crowd_toughness = 0.5,
		revive_cover_nearby = 1,
	},
	conservative = {
		self_toughness = 0.2,
		self_melee = 3,
		low_health = 0.3,
		team_toughness = 0.25,
		team_nearby = 4,
		interactor_nearby = 2,
		monster_toughness = 0.5,
		crowd_nearby = 8,
		crowd_toughness = 0.35,
		revive_cover_nearby = 2,
	},
}

-- Syringe: 75 faith; 100 golden health to an ally, half of it plus a forced assist (revive,
-- net cut, pull-up) when the ally needs one (dauntless_syringe.lua:33-56, :790-866;
-- talent_settings_dauntless.lua:154-169). Reach is 3 m, 21 m with syringe_dash
-- (smart_targeting_templates.lua:540-561); context.syringe_ally_* holds the candidate in reach.
local SYRINGE_THRESHOLDS = {
	aggressive = { heal_health = 0.4, cleanse_corruption = 0.2 },
	balanced = { heal_health = 0.25, cleanse_corruption = 0.3 },
	conservative = { heal_health = 0.15, cleanse_corruption = 0.4 },
}
-- syringe_group_heal also heals allies within 5 m of the target (talent_settings_dauntless.lua:
-- 162-165), so a group cast pays off earlier.
local SYRINGE_GROUP_HEAL_BONUS = 0.1
local SYRINGE_CLEANSE_TALENT = "dauntless_ability_syringe_cleanse"
local SYRINGE_GROUP_HEAL_TALENT = "dauntless_ability_syringe_group_heal"

-- Whip: 20 faith per lash, hits enemies in front (dot > 0.55, 0.95 with focused attacks)
-- within 6.25 m; damage falls to a quarter at full range, so it is a stagger and stun tool
-- (talent_settings_dauntless.lua:105-153, action_dauntless_whip.lua:187-212, :289-360).
-- context.whip_front_count counts those enemies.
local WHIP_THRESHOLDS = {
	aggressive = { crowd = 2, peel_toughness = 0.5, second_lash_front = 2 },
	balanced = { crowd = 3, peel_toughness = 0.35, second_lash_front = 3 },
	conservative = { crowd = 4, peel_toughness = 0.25, second_lash_front = 4 },
}
local WHIP_RANGE = 6.25
local WHIP_PEEL_MELEE = 2
-- whip_replenish_toughness: each enemy hit restores 5 % toughness, up to 25 % per lash
-- (talent_settings_dauntless.lua:150-153).
local WHIP_REPLENISH_TALENT = "dauntless_ability_whip_replenish_toughness"
local WHIP_REPLENISH_TOUGHNESS = 0.6
local WHIP_REPLENISH_FRONT = 2

local PRAYER_BUFF = "dauntless_prayer"
-- banner_vs_monsters: monsters near the banner take more damage (dauntless_buff_templates.lua
-- :240-258; tree node dauntless_tree.lua:2264). Without it the banner has no monster value.
local BANNER_VS_MONSTERS_TALENT = "dauntless_ability_banner_vs_monsters"
local BANNER_MONSTER_RANGE = 10
local BANNER_MOVING_ENEMY_RANGE = 8

local function _has_talent(context, talent_name)
	local talents = context.talents
	return talents ~= nil and talents[talent_name] ~= nil
end

local function _ally_rescue_in_progress(context)
	return context.ally_interacting and RESCUE_INTERACTIONS[context.ally_interaction_type] == true
end

local function _can_activate_dauntless_banner(context, thresholds)
	-- A new banner replaces the owner's old one (dauntless_banner.lua:181-248); context.
	-- own_banner_alive comes from sisters_abilities (dauntless_banner_system.lua:9, :20-29).
	if context.own_banner_alive then
		return false, "dauntless_banner_block_active"
	end
	if context.num_nearby == 0 then
		return false, "dauntless_banner_block_no_enemies"
	end
	-- The banner stays where it is planted; a team on the move leaves it behind.
	if
		context.sisters_self_moving
		and (context.allies_within_3m_moving or 0) >= 1
		and (context.target_enemy_distance or math.huge) > BANNER_MOVING_ENEMY_RANGE
	then
		return false, "dauntless_banner_block_moving"
	end
	if
		_has_talent(context, BANNER_VS_MONSTERS_TALENT)
		and _is_monster_signal_allowed(context)
		and (context.target_enemy_distance or math.huge) <= BANNER_MONSTER_RANGE
	then
		return true, "dauntless_banner_monster"
	end
	if context.num_nearby >= thresholds.horde_nearby and context.allies_in_coherency >= thresholds.horde_allies then
		return true, "dauntless_banner_horde"
	end
	if
		context.avg_ally_toughness_pct < thresholds.team_toughness
		and context.num_nearby >= thresholds.team_toughness_nearby
	then
		return true, "dauntless_banner_team_toughness"
	end
	-- Revive cover (#123): plant the banner (toughness regen, suppression immunity) before the
	-- bot starts reviving. The "_revive_cover" suffix makes area_placement hold the interaction.
	if context.revive_cover_target and context.num_nearby >= thresholds.revive_cover_nearby then
		return true, "dauntless_banner_revive_cover"
	end

	return false, "dauntless_banner_hold"
end

local function _can_activate_dauntless_buff_drone(context, thresholds)
	if context.num_nearby < thresholds.min_nearby then
		return false, "dauntless_buff_drone_block_few_enemies"
	end
	if context.num_nearby >= thresholds.horde_nearby then
		return true, "dauntless_buff_drone_horde"
	end
	if _ally_rescue_in_progress(context) then
		return true, "dauntless_buff_drone_protect_interactor"
	end
	if context.toughness_pct < thresholds.peel_toughness and context.melee_count >= thresholds.peel_melee then
		return true, "dauntless_buff_drone_peel"
	end

	return false, "dauntless_buff_drone_hold"
end

local function _can_activate_dauntless_prayer(context, thresholds)
	-- Re-casting refreshes the 5 s buff instead of stacking it (dauntless_buff_templates.lua:
	-- 259-270, refresh_duration_on_stack, max_stacks 1); the pray action gives it to self
	-- (dauntless_prayer.lua:89-90, action_dauntless_prayer.lua:69-73).
	if context.current_stacks and context.current_stacks(PRAYER_BUFF) > 0 then
		return false, "dauntless_prayer_block_active"
	end
	if context.num_nearby == 0 then
		return false, "dauntless_prayer_block_no_enemies"
	end
	if context.toughness_pct < thresholds.self_toughness and context.melee_count >= thresholds.self_melee then
		return true, "dauntless_prayer_self_emergency"
	end
	if context.health_pct < thresholds.low_health then
		return true, "dauntless_prayer_low_health"
	end
	if context.revive_cover_target and context.num_nearby >= thresholds.revive_cover_nearby then
		return true, "dauntless_prayer_revive_cover"
	end
	if _ally_rescue_in_progress(context) and context.num_nearby >= thresholds.interactor_nearby then
		return true, "dauntless_prayer_protect_interactor"
	end
	if context.avg_ally_toughness_pct < thresholds.team_toughness and context.num_nearby >= thresholds.team_nearby then
		return true, "dauntless_prayer_team_emergency"
	end
	if _is_monster_signal_allowed(context) and context.toughness_pct < thresholds.monster_toughness then
		return true, "dauntless_prayer_monster"
	end
	if context.num_nearby >= thresholds.crowd_nearby and context.toughness_pct < thresholds.crowd_toughness then
		return true, "dauntless_prayer_crowd_pressure"
	end

	return false, "dauntless_prayer_hold"
end

-- The ally candidate comes from sisters_abilities.augment_context, which also seeds it into
-- the syringe's ally targeting; the rule only decides whether the candidate is worth 75 faith.
-- No ally in reach is a block, not a hold: the testing preset must not inject a syringe that
-- the engine would hold in select_aim with no target (dauntless_syringe.lua:704-745).
local function _can_activate_dauntless_syringe(context, thresholds)
	if not context.syringe_ally_unit then
		return false, "dauntless_syringe_block_no_ally"
	end
	if context.syringe_ally_needs_help then
		return true, "dauntless_syringe_revive"
	end

	local heal_health = thresholds.heal_health
	if _has_talent(context, SYRINGE_GROUP_HEAL_TALENT) then
		heal_health = heal_health + SYRINGE_GROUP_HEAL_BONUS
	end
	if (context.syringe_ally_health_pct or 1) < heal_health then
		return true, "dauntless_syringe_heal"
	end
	if
		_has_talent(context, SYRINGE_CLEANSE_TALENT)
		and (context.syringe_ally_corruption_pct or 0) >= thresholds.cleanse_corruption
	then
		return true, "dauntless_syringe_cleanse"
	end

	return false, "dauntless_syringe_hold"
end

local function _can_activate_dauntless_whip(context, thresholds)
	local front = context.whip_front_count or 0
	if front == 0 then
		return false, "dauntless_whip_block_no_front"
	end
	if front >= thresholds.crowd then
		return true, "dauntless_whip_crowd"
	end
	local priority_target = context.target_is_elite_special or context.target_is_monster
	if priority_target and (context.target_enemy_distance or math.huge) <= WHIP_RANGE then
		return true, "dauntless_whip_stagger_priority"
	end
	if context.toughness_pct < thresholds.peel_toughness and context.melee_count >= WHIP_PEEL_MELEE then
		return true, "dauntless_whip_peel"
	end
	if
		_has_talent(context, WHIP_REPLENISH_TALENT)
		and context.toughness_pct < WHIP_REPLENISH_TOUGHNESS
		and front >= WHIP_REPLENISH_FRONT
	then
		return true, "dauntless_whip_replenish_toughness"
	end

	return false, "dauntless_whip_hold"
end

-- Faith reserve (#123): both slots spend the one faith pool, so a cheaper, lower-value cast may
-- not drain what the other slot's cast needs (shared_rules.faith_slot_reserve). Applied only
-- when the rule wants to cast; emergency rules bypass it.
local function _faith_reserve_allows(ability_name, context)
	if not _shared_rules or context.faith_remaining == nil then
		return true
	end
	if _is_feature_enabled and not _is_feature_enabled("dauntless_faith_reserve") then
		return true
	end

	local own_cost, other_name, other_cost
	if context.faith_combat_ability == ability_name then
		own_cost, other_name, other_cost =
			context.faith_combat_cost, context.faith_grenade_ability, context.faith_grenade_cost
	elseif context.faith_grenade_ability == ability_name then
		own_cost, other_name, other_cost =
			context.faith_grenade_cost, context.faith_combat_ability, context.faith_combat_cost
	else
		return true
	end

	local allowed = _shared_rules.faith_slot_reserve(
		ability_name,
		own_cost,
		other_name,
		other_cost,
		context.faith_remaining,
		context.faith_max
	)
	if not allowed and _debug_enabled and _debug_enabled() and context.faith_unit then
		_debug_log(
			"sisters_faith_reserve:" .. ability_name .. ":" .. _unit_label(context.faith_unit),
			_fixed_time(),
			"sisters faith reserve held "
				.. ability_name
				.. " (faith="
				.. tostring(context.faith_remaining)
				.. ", cost="
				.. tostring(own_cost)
				.. ", reserved for "
				.. tostring(other_name)
				.. "="
				.. tostring(other_cost)
				.. ")"
		)
	end

	return allowed
end

-- Block rule names carry no "_hold", so the testing preset cannot flip them.
local function _with_faith_reserve(ability_name, rule_fn)
	local block_rule = ability_name .. "_block_faith_reserve"
	return function(context, thresholds)
		local ok, rule = rule_fn(context, thresholds)
		if not ok or _shared_rules.is_faith_emergency_rule(rule) or _faith_reserve_allows(ability_name, context) then
			return ok, rule
		end

		return false, block_rule
	end
end

-- Second whip lash (#123): the press after action_whip_left chains action_aim_right ->
-- action_whip_right for another 20 faith (dauntless_whip.lua:150-360). sisters_abilities gates
-- that press on this rule, with the bot's live context.
local function _whip_second_lash(context)
	local thresholds = WHIP_THRESHOLDS[context.preset] or WHIP_THRESHOLDS.balanced
	local front = context.whip_front_count or 0
	if front < thresholds.second_lash_front then
		return false, "dauntless_whip_block_second_lash_few"
	end
	if not _faith_reserve_allows("dauntless_whip", context) then
		return false, "dauntless_whip_block_faith_reserve"
	end

	return true, "dauntless_whip_second_lash"
end

local _banner_rule = _with_faith_reserve("dauntless_banner", _can_activate_dauntless_banner)
local _buff_drone_rule = _with_faith_reserve("dauntless_buff_drone", _can_activate_dauntless_buff_drone)
local _prayer_rule = _with_faith_reserve("dauntless_prayer", _can_activate_dauntless_prayer)
local _syringe_rule = _with_faith_reserve("dauntless_syringe", _can_activate_dauntless_syringe)
local _whip_rule = _with_faith_reserve("dauntless_whip", _can_activate_dauntless_whip)

-- The holy grenade rule lives in heuristics_grenade; the Sisters entry overrides it in the
-- merged grenade table (heuristics.lua), so it calls that rule and adds the faith reserve.
local function _holy_grenade_rule_with_reserve(context)
	if not _holy_grenade_rule then
		return false, "dauntless_holy_grenade_block_unwired"
	end
	local ok, rule = _holy_grenade_rule(context)
	if not ok or _faith_reserve_allows("dauntless_holy_grenade", context) then
		return ok, rule
	end

	return false, "dauntless_holy_grenade_block_faith_reserve"
end

-- The grenade dispatcher passes only the context (heuristics.evaluate_grenade_heuristic),
-- so the blitz-slot rules pick their preset here.
local function _blitz_rule(rule, thresholds_by_preset)
	return function(context)
		return rule(context, thresholds_by_preset[context.preset] or thresholds_by_preset.balanced)
	end
end

return {
	init = function(deps)
		assert(deps.is_monster_signal_allowed, "heuristics_sisters: is_monster_signal_allowed dep required")
		_is_monster_signal_allowed = deps.is_monster_signal_allowed
		_shared_rules = deps.shared_rules
		_holy_grenade_rule = deps.holy_grenade_rule
	end,
	wire = function(refs)
		_is_feature_enabled = refs.is_feature_enabled
		_debug_log = refs.debug_log
		_debug_enabled = refs.debug_enabled
		_unit_label = refs.unit_label
		_fixed_time = refs.fixed_time
	end,
	whip_second_lash = _whip_second_lash,
	item_heuristics = {
		dauntless_banner = _banner_rule,
		dauntless_buff_drone = _buff_drone_rule,
		dauntless_prayer = _prayer_rule,
		dauntless_syringe = _syringe_rule,
		dauntless_whip = _whip_rule,
	},
	item_thresholds = {
		dauntless_banner = BANNER_THRESHOLDS,
		dauntless_buff_drone = BUFF_DRONE_THRESHOLDS,
		dauntless_prayer = PRAYER_THRESHOLDS,
		dauntless_syringe = SYRINGE_THRESHOLDS,
		dauntless_whip = WHIP_THRESHOLDS,
	},
	grenade_heuristics = {
		dauntless_banner = _blitz_rule(_banner_rule, BANNER_THRESHOLDS),
		dauntless_buff_drone = _blitz_rule(_buff_drone_rule, BUFF_DRONE_THRESHOLDS),
		dauntless_prayer = _blitz_rule(_prayer_rule, PRAYER_THRESHOLDS),
		dauntless_syringe = _blitz_rule(_syringe_rule, SYRINGE_THRESHOLDS),
		dauntless_whip = _blitz_rule(_whip_rule, WHIP_THRESHOLDS),
		dauntless_holy_grenade = _holy_grenade_rule_with_reserve,
		-- A Sister with a single ability pick keeps this faith-pool placeholder in the other slot
		-- (dauntless_archetype.lua:65-83 base_talents). It has no template or item to activate.
		dauntless_dummy_ability_resource_pool = function()
			return false, "dauntless_empty_slot"
		end,
	},
}

-- Sisters Novitiate (archetype `dauntless`) ability heuristics. Rules and their rationale:
-- docs/classes/sisters-tactics.md. Each ability can sit in the combat or the blitz slot
-- (dauntless_tree.lua ability_choice nodes), so the same rule serves the item fallback
-- (combat slot) and the grenade fallback (blitz slot). Both slots spend one faith pool of
-- 100 that refills 1 per second (talent_settings_dauntless.lua:14-17).

local _is_monster_signal_allowed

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
	},
	balanced = {
		horde_nearby = 6,
		horde_allies = 2,
		team_toughness = 0.6,
		team_toughness_nearby = 3,
	},
	conservative = {
		horde_nearby = 8,
		horde_allies = 2,
		team_toughness = 0.5,
		team_toughness_nearby = 4,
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
		self_toughness = 0.4,
		self_melee = 1,
		low_health = 0.5,
		team_toughness = 0.4,
		team_nearby = 3,
		interactor_nearby = 1,
		monster_toughness = 0.75,
	},
	balanced = {
		self_toughness = 0.25,
		self_melee = 2,
		low_health = 0.35,
		team_toughness = 0.3,
		team_nearby = 4,
		interactor_nearby = 2,
		monster_toughness = 0.6,
	},
	conservative = {
		self_toughness = 0.15,
		self_melee = 3,
		low_health = 0.25,
		team_toughness = 0.2,
		team_nearby = 5,
		interactor_nearby = 3,
		monster_toughness = 0.4,
	},
}

local function _ally_rescue_in_progress(context)
	return context.ally_interacting and RESCUE_INTERACTIONS[context.ally_interaction_type] == true
end

local function _can_activate_dauntless_banner(context, thresholds)
	if context.num_nearby == 0 then
		return false, "dauntless_banner_block_no_enemies"
	end
	if _is_monster_signal_allowed(context) then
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
	if context.num_nearby == 0 then
		return false, "dauntless_prayer_block_no_enemies"
	end
	if context.toughness_pct < thresholds.self_toughness and context.melee_count >= thresholds.self_melee then
		return true, "dauntless_prayer_self_emergency"
	end
	if context.health_pct < thresholds.low_health then
		return true, "dauntless_prayer_low_health"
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

	return false, "dauntless_prayer_hold"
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
	end,
	item_heuristics = {
		dauntless_banner = _can_activate_dauntless_banner,
		dauntless_buff_drone = _can_activate_dauntless_buff_drone,
		dauntless_prayer = _can_activate_dauntless_prayer,
	},
	item_thresholds = {
		dauntless_banner = BANNER_THRESHOLDS,
		dauntless_buff_drone = BUFF_DRONE_THRESHOLDS,
		dauntless_prayer = PRAYER_THRESHOLDS,
	},
	grenade_heuristics = {
		dauntless_banner = _blitz_rule(_can_activate_dauntless_banner, BANNER_THRESHOLDS),
		dauntless_buff_drone = _blitz_rule(_can_activate_dauntless_buff_drone, BUFF_DRONE_THRESHOLDS),
		dauntless_prayer = _blitz_rule(_can_activate_dauntless_prayer, PRAYER_THRESHOLDS),
		-- A Sister with a single ability pick keeps this faith-pool placeholder in the other slot
		-- (dauntless_archetype.lua:65-83 base_talents). It has no template or item to activate.
		dauntless_dummy_ability_resource_pool = function()
			return false, "dauntless_empty_slot"
		end,
	},
}

local _is_monster_signal_allowed
local _is_daemonhost_avoidance_enabled
local _warp_weapon_peril_threshold
local _is_talent_aware_enabled
local WHISTLE_EFFECT_RADIUS_SQ = 5 * 5
local WHISTLE_COMPANION_HORDE_COUNT = 5
local WHISTLE_COMPANION_PRIORITY_COUNT = 3
local WHISTLE_COMPANION_MONSTER_COUNT = 1
local DEFAULT_ASSAIL_PERIL_THRESHOLD = 0.85
-- Force field lifetime: duration 8 s, 12 s with the duration talent
-- (talent_settings_cryptic.lua:164-168; cryptic_force_field.lua:26-55;
-- cryptic_talents.lua:828-851). The charge is spent at activation, so time since the
-- last charge tells whether the shield is still up.
local FORCE_FIELD_DURATION_S = 8
local FORCE_FIELD_INCREASED_DURATION_S = 12
local FORCE_FIELD_DURATION_TALENT = "cryptic_force_field_duration_increase"
-- Holy grenade: a 6 m blast leaves a 15 s holy-water cloud that stacks damage on enemies
-- inside (talent_settings_dauntless.lua:93-104; player_projectile_templates.lua:1314-1340).
-- Faith is spent at the throw, so time since the last charge tells whether the cloud is up.
local HOLY_GRENADE_CLOUD_S = 15
-- The holy grenade flies on arc distance 20 at speed 20 (grenade_weapon_template_generator.lua:
-- 300-306). On the testing preset a lone special 23-30 m away flipped grenade_holy_hold into a
-- throw every ~5.5 s; with no enemy within 5 m the bot keeps moving, the aim (allowed_during_sprint
-- = false, :279-297) never released a throw, and each attempt ended in the 3 s unwield timeout.
-- These blocks carry no "_hold" in their name, so the testing override cannot flip them
-- (heuristics.lua _testing_profile_can_override_rule).
local HOLY_GRENADE_MAX_RANGE = 20
-- holy_grenade_smoke turns the cloud into a smoke fog that blocks line of sight
-- (player_projectile_templates.lua:1333-1337; tree node dauntless_tree.lua:2118), so it
-- also pays against a ranged group that is not a horde (#123, sisters-tactics.md).
local HOLY_GRENADE_SMOKE_TALENT = "dauntless_ability_holy_grenade_smoke"
local HOLY_GRENADE_SMOKE_RANGED = 3
-- Committed throws start only with the target at least 4 m away (#71). The
-- aim-window re-check after the wield accepts 3 m: a crowd closing in crosses
-- 4 m during the wield (3.4-3.9 m for the three aborted Stunstorm throws in the
-- 2026-12-12 Solo Play log), and aborting there costs a second weapon swap.
local MELEE_BLOCK_DISTANCE = 4
local REVALIDATION_MELEE_BLOCK_DISTANCE = 3

local GRENADE_HORDE_PRESETS = {
	aggressive = { nearby_offset = -1, challenge_offset = -0.5 },
	balanced = { nearby_offset = 0, challenge_offset = 0 },
	conservative = { nearby_offset = 1, challenge_offset = 0.5 },
}

local GRENADE_PRIORITY_PRESETS = {
	aggressive = { distance_offset = -1 },
	balanced = { distance_offset = 0 },
	conservative = { distance_offset = 1 },
}

local GRENADE_DEFENSIVE_PRESETS = {
	aggressive = { toughness_offset = 0.10, count_offset = -1 },
	balanced = { toughness_offset = 0, count_offset = 0 },
	conservative = { toughness_offset = -0.10, count_offset = 1 },
}

local GRENADE_MINE_PRESETS = {
	aggressive = { elite_offset = -1, density_offset = -1 },
	balanced = { elite_offset = 0, density_offset = 0 },
	conservative = { elite_offset = 1, density_offset = 1 },
}

-- Bot policy, not a game-authored rule: reserve enough Assail shards for priority
-- use before spending them on horde softening. See docs/classes/psyker-tactics.md.
local ASSAIL_CROWD_MIN_CHARGES = {
	aggressive = 4,
	balanced = 5,
	conservative = 6,
}

-- Shared pacing window for non-explosive grenades so bots do not double-throw
-- defensive/disruption tools back-to-back. See docs/classes/psyker-tactics.md.
local NONEXPLOSIVE_GRENADE_REUSE_DELAY_S = {
	aggressive = 6,
	balanced = 8,
	conservative = 10,
}

local HIGH_ARMOR_BREEDS = {
	chaos_ogryn_bulwark = true,
	chaos_ogryn_executor = true,
	renegade_executor = true,
}

local STAFF_CHARGED_PACK_TEMPLATES = {
	forcestaff_p1_m1 = true,
	forcestaff_p2_m1 = true,
	forcestaff_p3_m1 = true,
	forcestaff_p4_m1 = true,
}

local CHAIN_LIGHTNING_THRESHOLDS = {
	aggressive = { crowd = 3, mixed_nearby = 2 },
	balanced = { crowd = 4, mixed_nearby = 3 },
	conservative = { crowd = 5, mixed_nearby = 4 },
}

-- max_entry_peril: the bot's Brain Burst cycle costs 0.45 base warp charge, 0.2 for
-- the 2.0 s sticky lock (0.3 over 3 s, weapon_charge_templates.lua:155-160,
-- shared_overheat_and_warp_charge_functions.lua:26-42) plus 0.25 flat on use_power
-- (:161-166, action_damage_target.lua:57-86; grenade_profiles followup_delay 2.0).
-- Balanced starts only with room to finish below full peril (1 - 0.45); aggressive may
-- end capped at 1.0, which is still explosion-safe below the 0.97 extreme threshold
-- (archetype_warp_charge_templates.lua:43, action_damage_target.lua:37-54).
local SMITE_THRESHOLDS = {
	aggressive = { hard_min_distance = 4, priority_min_distance = 7, melee_pressure = 4, max_entry_peril = 0.70 },
	balanced = { hard_min_distance = 5, priority_min_distance = 8, melee_pressure = 3, max_entry_peril = 0.55 },
	conservative = { hard_min_distance = 6, priority_min_distance = 9, melee_pressure = 2, max_entry_peril = 0.45 },
}

-- Boom Bringer: 7 m blast with a 4 m close radius
-- (player_grenade_explosion_templates.lua:189-195). An armored pack that closed in is
-- still worth a rocket once the target is outside the close radius.
local MISSILE_ARMORED_PACK_MIN_DISTANCE = 5
local WHISTLE_RETASK_SLOTS = { "priority_target_enemy", "opportunity_target_enemy", "urgent_target_enemy" }

local function _has_talent(context, talent_name)
	local talents = context and context.talents or nil

	return type(talents) == "table" and talents[talent_name] ~= nil
end

-- #38 Empowered Psionics: the visual buff (keyword psyker_empowered_grenade) holds one
-- stack per banked empowered charge (psyker_buff_templates.lua:2255-2273, :2382-2408).
-- Empowered Smite pays no peril and cannot overload (warp_charge.lua:62,120 with
-- psyker_smite_cost_multiplier 0; action_damage_target.lua:47-52), empowered Assail
-- spends no shard (action_spawn_projectile.lua:220-232), and empowered Chain
-- Lightning hits harder and jumps twice as fast (psyker_buff_templates.lua:2398-2399).
local function _psyker_empowered(context)
	-- Talent-driven rule: off with enable_talent_aware_abilities like the class talent rules.
	if _is_talent_aware_enabled and _is_talent_aware_enabled() ~= true then
		return false
	end
	local current_stacks = context.current_stacks
	if not current_stacks then
		return false
	end
	return (current_stacks("psyker_empowered_grenades_passive_visual_buff") or 0)
			+ (current_stacks("psyker_empowered_grenades_passive_visual_buff_increased") or 0)
		> 0
end

local function _assail_peril_threshold()
	return _warp_weapon_peril_threshold and _warp_weapon_peril_threshold() or DEFAULT_ASSAIL_PERIL_THRESHOLD
end

local function _grenade_blocked_by_melee_engagement(context, rule_prefix, opts)
	opts = opts or {}

	if opts.skip_melee_engagement_block then
		return false, nil
	end

	local target_distance = context.target_enemy_distance
	local block_distance = context.grenade_revalidation and REVALIDATION_MELEE_BLOCK_DISTANCE or MELEE_BLOCK_DISTANCE
	if target_distance and target_distance < block_distance then
		return true, rule_prefix .. "_block_melee_range"
	end

	return false, nil
end

local function _grenade_horde(context, min_nearby, min_challenge, rule_prefix, preset)
	local blocked, blocked_rule = _grenade_blocked_by_melee_engagement(context, rule_prefix)
	if blocked then
		return false, blocked_rule
	end

	local t = GRENADE_HORDE_PRESETS[preset] or GRENADE_HORDE_PRESETS.balanced
	local interaction_offset = context.ally_interacting and 1 or 0
	local adj_nearby = min_nearby + t.nearby_offset - interaction_offset
	local adj_challenge = min_challenge + t.challenge_offset
	if context.num_nearby >= adj_nearby and context.challenge_rating_sum >= adj_challenge then
		return true, rule_prefix .. "_horde"
	end

	return false, rule_prefix .. "_hold"
end

local function _grenade_frag(context, preset)
	local blocked, blocked_rule = _grenade_blocked_by_melee_engagement(context, "grenade_frag")
	if blocked then
		return false, blocked_rule
	end

	local horde_ok, horde_rule = _grenade_horde(context, 6, 2.5, "grenade_frag", preset)
	if horde_ok then
		return true, horde_rule
	end

	local elite_pressure = (context.elite_count or 0) + (context.special_count or 0)
	local pressure_challenge = _has_talent(context, "veteran_grenade_apply_bleed") and 4.0 or 4.5

	if
		elite_pressure >= 2
		and context.num_nearby >= 3
		and context.challenge_rating_sum >= pressure_challenge
		and (context.target_enemy_distance or 0) >= 6
	then
		return true, "grenade_frag_pressure"
	end

	return false, horde_rule
end

local function _grenade_ogryn_frag(context)
	local blocked, blocked_rule = _grenade_blocked_by_melee_engagement(context, "grenade_ogryn_frag")
	if blocked then
		return false, blocked_rule
	end

	local target_distance = context.target_enemy_distance or 0
	if _is_monster_signal_allowed(context) and target_distance >= 6 then
		return true, "grenade_ogryn_frag_monster"
	end

	local priority_pressure = (context.elite_count or 0) + (context.special_count or 0) + (context.monster_count or 0)
	if
		priority_pressure >= 3
		and context.num_nearby >= 4
		and context.challenge_rating_sum >= 5.0
		and target_distance >= 6
	then
		return true, "grenade_ogryn_frag_priority_pack"
	end

	return false, "grenade_ogryn_frag_hold"
end

local function _grenade_priority_target(context, rule_prefix, opts, preset)
	opts = opts or {}

	-- #17: refuse any priority-target grenade/blitz against a dormant
	-- daemonhost. target_is_dormant_daemonhost is only true when avoidance
	-- is enabled AND the DH has not yet aggroed (aggro lifts globally).
	if
		context.target_is_dormant_daemonhost
		and _is_daemonhost_avoidance_enabled
		and _is_daemonhost_avoidance_enabled()
	then
		return false, rule_prefix .. "_block_dormant_daemonhost"
	end

	local blocked, blocked_rule = _grenade_blocked_by_melee_engagement(context, rule_prefix, opts)
	if blocked then
		return false, blocked_rule
	end

	if opts.max_peril and context.peril_pct and context.peril_pct >= opts.max_peril then
		return false, rule_prefix .. "_block_peril"
	end

	if opts.block_super_armor and context.target_is_super_armor then
		return false, rule_prefix .. "_block_super_armor"
	end
	if opts.block_monster and context.target_is_monster then
		return false, rule_prefix .. "_block_monster"
	end

	local target_distance = context.target_enemy_distance or 0
	local t = GRENADE_PRIORITY_PRESETS[preset] or GRENADE_PRIORITY_PRESETS.balanced
	local min_distance = (opts.min_distance or 0) + t.distance_offset
	local has_priority_target = _is_monster_signal_allowed(context)
		or context.target_is_elite_special
		or context.priority_target_enemy ~= nil
		or context.opportunity_target_enemy ~= nil
		or context.urgent_target_enemy ~= nil

	-- elite/special/monster counts are aggroed enemies within 5 m of the bot
	-- (extension_systems/perception/bot_perception_extension.lua:8-10,175-194),
	-- so the pack fallback is subject to the same crowd and distance gates.
	local has_priority_pack = not opts.require_priority_target
		and ((context.elite_count or 0) + (context.special_count or 0) + (context.monster_count or 0)) >= 1

	if
		(has_priority_target or has_priority_pack)
		and not opts.skip_priority_melee_pressure_block
		and context.num_nearby >= 4
	then
		return false, rule_prefix .. "_block_priority_melee_pressure"
	end

	if target_distance < min_distance then
		return false, rule_prefix .. "_hold"
	end

	if has_priority_target then
		return true, rule_prefix .. "_priority_target"
	end

	if has_priority_pack then
		return true, rule_prefix .. "_priority_pack"
	end

	return false, rule_prefix .. "_hold"
end

local function _grenade_krak(context, preset)
	local hard_target_context = {}
	for k, v in pairs(context) do
		hard_target_context[k] = v
	end

	local breed_name = context.target_breed_name
	local high_armor_breed = breed_name ~= nil and HIGH_ARMOR_BREEDS[breed_name] == true
	hard_target_context.target_is_elite_special = context.target_is_super_armor == true or high_armor_breed
	hard_target_context.priority_target_enemy = nil
	hard_target_context.opportunity_target_enemy = nil
	hard_target_context.urgent_target_enemy = nil

	if context.target_is_monster then
		hard_target_context.target_is_elite_special = true
	end

	return _grenade_priority_target(
		hard_target_context,
		"grenade_krak",
		{ min_distance = 4, require_priority_target = true },
		preset
	)
end

local function _grenade_zealot_knives(context)
	if
		context.target_is_dormant_daemonhost
		and _is_daemonhost_avoidance_enabled
		and _is_daemonhost_avoidance_enabled()
	then
		return false, "grenade_knives_block_dormant_daemonhost"
	end
	if context.target_is_monster then
		return false, "grenade_knives_block_monster"
	end
	if context.target_is_super_armor then
		return false, "grenade_knives_block_super_armor"
	end
	local breed_name = context.target_breed_name
	if breed_name ~= nil and HIGH_ARMOR_BREEDS[breed_name] == true then
		return false, "grenade_knives_block_hard_armor"
	end
	if not context.target_is_elite_special then
		return false, "grenade_knives_hold"
	end

	return _grenade_priority_target(context, "grenade_knives", {
		min_distance = 5,
		skip_melee_engagement_block = true,
		skip_priority_melee_pressure_block = true,
	}, context.preset)
end

local function _charged_staff_should_own_pack(context)
	local weapon_name = context.current_weapon_template_name
	if not (weapon_name and STAFF_CHARGED_PACK_TEMPLATES[weapon_name]) then
		return false
	end

	local target_distance = context.target_enemy_distance or 0
	if target_distance < 6 then
		return false
	end

	if context.num_nearby >= 4 and context.challenge_rating_sum >= 2.0 then
		return true
	end

	return (context.elite_count + context.special_count + context.monster_count) >= 2 and context.num_nearby >= 2
end

local function _grenade_defensive(context, rule_prefix, preset, skip_melee_pressure)
	local blocked, blocked_rule = _grenade_blocked_by_melee_engagement(context, rule_prefix)
	if blocked then
		return false, blocked_rule
	end

	local t = GRENADE_DEFENSIVE_PRESETS[preset] or GRENADE_DEFENSIVE_PRESETS.balanced
	local interaction_offset = context.ally_interacting and 1 or 0
	if context.target_ally_needs_aid and context.num_nearby >= 2 then
		return true, rule_prefix .. "_ally_aid"
	end

	local ranged_threshold = math.max(1, 2 + t.count_offset - interaction_offset)
	if context.ranged_count >= ranged_threshold and context.toughness_pct < (0.50 + t.toughness_offset) then
		return true, rule_prefix .. "_pressure"
	end

	if skip_melee_pressure then
		return false, rule_prefix .. "_hold"
	end

	local melee_threshold = math.max(2, 4 + t.count_offset - interaction_offset)
	if context.num_nearby >= melee_threshold and context.toughness_pct < (0.35 + t.toughness_offset) then
		return true, rule_prefix .. "_pressure"
	end

	return false, rule_prefix .. "_hold"
end

local function _grenade_disruption(context, rule_prefix, opts, preset)
	opts = opts or {}

	local blocked, blocked_rule = _grenade_blocked_by_melee_engagement(context, rule_prefix)
	if blocked then
		return false, blocked_rule
	end

	local interaction_offset = context.ally_interacting and 1 or 0
	local target_distance = context.target_enemy_distance or 0
	local priority_pressure = (context.elite_count or 0) + (context.special_count or 0)
	local pack_nearby = math.max(2, (opts.pack_nearby or 4) - interaction_offset)
	local pack_challenge = opts.pack_challenge or 3.5
	local min_distance = opts.min_distance or 6

	if
		priority_pressure >= (opts.pack_targets or 2)
		and context.num_nearby >= pack_nearby
		and context.challenge_rating_sum >= pack_challenge
		and target_distance >= min_distance
	then
		return true, rule_prefix .. "_interrupt_pack"
	end

	local target_nearby = math.max(2, (opts.target_nearby or 3) - interaction_offset)
	if context.target_is_elite_special and context.num_nearby >= target_nearby and target_distance >= min_distance then
		return true, rule_prefix .. "_interrupt_target"
	end

	local crowd_nearby = math.max(3, (opts.crowd_nearby or 6) - interaction_offset)
	if context.num_nearby >= crowd_nearby and context.challenge_rating_sum >= (opts.crowd_challenge or 2.5) then
		return true, rule_prefix .. "_crowd"
	end

	return _grenade_defensive(context, rule_prefix, preset)
end

local function _grenade_denial(context, rule_prefix, min_nearby, min_challenge, opts, preset)
	opts = opts or {}

	local blocked, blocked_rule = _grenade_blocked_by_melee_engagement(context, rule_prefix)
	if blocked then
		return false, blocked_rule
	end

	local target_distance = context.target_enemy_distance or 0
	local min_distance = opts.min_distance or 6
	if opts.use_monster and _is_monster_signal_allowed(context) and target_distance >= min_distance then
		return true, rule_prefix .. "_monster"
	end

	local interaction_offset = context.ally_interacting and 1 or 0
	local priority_pressure = (context.elite_count or 0) + (context.special_count or 0) + (context.monster_count or 0)
	local pack_nearby = math.max(3, (opts.pack_nearby or 4) - interaction_offset)
	if
		priority_pressure >= (opts.pack_targets or 2)
		and context.num_nearby >= pack_nearby
		and context.challenge_rating_sum >= (opts.pack_challenge or 4.0)
		and target_distance >= min_distance
	then
		return true, rule_prefix .. "_priority_pack"
	end

	local horde_ok, horde_rule = _grenade_horde(context, min_nearby, min_challenge, rule_prefix, preset)
	if horde_ok then
		return true, horde_rule
	end

	return false, horde_rule
end

-- #38: Big Box combo follow-through. The Ogryn taunt with Valuable Distraction
-- marks enemies with a +20% damage-taken debuff for 15 s (shout_ability.lua:150-167;
-- ogryn_buff_templates.lua:466-474); throw the box at a marked elite while it lasts.
local TAUNT_DEBUFF = "ogryn_taunt_increased_damage_taken_buff"

local function _grenade_box_taunt_combo(context, rule_prefix)
	if _is_talent_aware_enabled and _is_talent_aware_enabled() ~= true then
		return false
	end
	if not (context.target_is_elite and context.enemy_buff_stacks) then
		return false
	end
	if context.enemy_buff_stacks(context.target_enemy, TAUNT_DEBUFF) < 1 then
		return false
	end
	return true, rule_prefix .. "_taunt_combo"
end

local function _grenade_ogryn_box(context, preset)
	local blocked, blocked_rule = _grenade_blocked_by_melee_engagement(context, "grenade_box")
	if blocked then
		return false, blocked_rule
	end

	local combo, combo_rule = _grenade_box_taunt_combo(context, "grenade_box")
	if combo then
		return true, combo_rule
	end

	local target_distance = context.target_enemy_distance or 0
	local priority_pressure = (context.elite_count or 0) + (context.special_count or 0)
	if
		priority_pressure >= 2
		and context.num_nearby >= 4
		and context.challenge_rating_sum >= 4.5
		and target_distance >= 8
	then
		return true, "grenade_box_priority_pack"
	end

	local horde_ok, horde_rule = _grenade_horde(context, 5, 3.0, "grenade_box", preset)
	if horde_ok then
		return true, horde_rule
	end

	return false, horde_rule
end

local function _grenade_mine(context, rule_prefix, preset)
	local blocked, blocked_rule = _grenade_blocked_by_melee_engagement(context, rule_prefix)
	if blocked then
		return false, blocked_rule
	end

	local t = GRENADE_MINE_PRESETS[preset] or GRENADE_MINE_PRESETS.balanced
	local interaction_offset = context.ally_interacting and 1 or 0
	if context.elite_count >= (3 + t.elite_offset) then
		return true, rule_prefix .. "_elite_pack"
	end

	if context.num_nearby >= (5 + t.density_offset - interaction_offset) and context.challenge_rating_sum >= 3.0 then
		return true, rule_prefix .. "_hold_point"
	end

	return false, rule_prefix .. "_hold"
end

-- Boom Bringer charges only come back from pickups (talent_settings_broker.lua:192-204;
-- broker_talents.lua:736-742), so the last one is kept for a live monster
-- (hive-scum-tactics.md:182). grenade_monster_alive comes from grenade_tactics.plan.
local function _grenade_missile(context)
	if
		context.grenade_charges_remaining == 1
		and context.grenade_monster_alive
		and not _is_monster_signal_allowed(context)
	then
		return false, "grenade_missile_block_reserve_monster"
	end

	local breed_name = context.target_breed_name
	local armored_target = context.target_is_super_armor
		or (breed_name ~= nil and HIGH_ARMOR_BREEDS[breed_name] == true)
	if
		armored_target
		and not context.target_is_dormant_daemonhost
		and ((context.elite_count or 0) + (context.special_count or 0)) >= 2
		and context.num_nearby >= 4
		and (context.target_enemy_distance or 0) >= MISSILE_ARMORED_PACK_MIN_DISTANCE
	then
		return true, "grenade_missile_armored_pack"
	end

	return _grenade_priority_target(context, "grenade_missile", { min_distance = 8 }, context.preset)
end

local function _grenade_whistle(context)
	if not context.companion_unit then
		return false, "grenade_whistle_block_no_companion"
	end

	if not context.companion_position then
		return false, "grenade_whistle_block_companion_position_missing"
	end

	if not context.target_enemy or not context.target_enemy_position then
		return false, "grenade_whistle_block_no_target"
	end

	if (context.companion_nearby_monster_count or 0) >= WHISTLE_COMPANION_MONSTER_COUNT then
		return true, "grenade_whistle_companion_monster"
	end

	if (context.companion_nearby_elite_special_count or 0) >= WHISTLE_COMPANION_PRIORITY_COUNT then
		return true, "grenade_whistle_companion_priority_pack"
	end

	if (context.companion_nearby_count or 0) >= WHISTLE_COMPANION_HORDE_COUNT then
		return true, "grenade_whistle_companion_horde"
	end

	-- Retask instead of detonating: a priority-slot enemy sits outside the dog's 5 m
	-- order radius (action_order_companion.lua:47-66). companion_tag.lua (#49) points the
	-- dog at it, so the whistle charge waits for the dog to arrive.
	local position_lookup = POSITION_LOOKUP
	if position_lookup then
		for i = 1, #WHISTLE_RETASK_SLOTS do
			local retask_unit = context[WHISTLE_RETASK_SLOTS[i]]
			local retask_position = retask_unit and position_lookup[retask_unit]
			if
				retask_position
				and Vector3.distance_squared(context.companion_position, retask_position) > WHISTLE_EFFECT_RADIUS_SQ
			then
				return false, "grenade_whistle_retask"
			end
		end
	end

	if
		Vector3.distance_squared(context.companion_position, context.target_enemy_position) > WHISTLE_EFFECT_RADIUS_SQ
	then
		return false, "grenade_whistle_block_companion_far"
	end

	-- The dog is already working the bot's target: leave it on that assignment.
	return false, "grenade_whistle_hold"
end

local function _grenade_smite(context)
	-- Brain Burst is a long stationary charge. Treat it as a selective
	-- hard-target delete, not a generic "some priority target exists" blitz.
	if
		context.target_is_dormant_daemonhost
		and _is_daemonhost_avoidance_enabled
		and _is_daemonhost_avoidance_enabled()
	then
		return false, "grenade_smite_block_dormant_daemonhost"
	end

	-- Entry gate from the cycle cost (see SMITE_THRESHOLDS), not the configurable
	-- warp-weapon threshold.
	local t = SMITE_THRESHOLDS[context.preset] or SMITE_THRESHOLDS.balanced
	if context.peril_pct and context.peril_pct >= t.max_entry_peril and not _psyker_empowered(context) then
		return false, "grenade_smite_block_peril"
	end

	if not context.target_enemy then
		return false, "grenade_smite_hold"
	end

	local target_distance = context.target_enemy_distance or 0
	local is_hard_target = context.target_is_super_armor or _is_monster_signal_allowed(context)
	local is_explicit_priority_target = context.target_enemy == context.priority_target_enemy
		or context.target_enemy == context.opportunity_target_enemy
		or context.target_enemy == context.urgent_target_enemy
	local has_smite_on_hit = _has_talent(context, "psyker_smite_on_hit")

	if target_distance < t.hard_min_distance then
		return false, "grenade_smite_block_melee_range"
	end

	if context.num_nearby >= t.melee_pressure and not is_hard_target then
		return false, "grenade_smite_block_melee_pressure"
	end

	if context.target_is_super_armor and target_distance >= t.hard_min_distance then
		return true, "grenade_smite_super_armor"
	end

	if _is_monster_signal_allowed(context) and target_distance >= t.priority_min_distance then
		return true, "grenade_smite_monster"
	end

	if
		has_smite_on_hit
		and context.target_is_elite_special
		and not context.target_is_bomber
		and not context.target_is_super_armor
		and not _is_monster_signal_allowed(context)
		and not is_explicit_priority_target
	then
		return false, "grenade_smite_block_proc_cover"
	end

	if
		(context.target_is_elite_special or is_explicit_priority_target)
		and target_distance >= t.priority_min_distance
	then
		return true, "grenade_smite_priority_target"
	end

	return false, "grenade_smite_hold"
end

local function _grenade_assail(context)
	-- #17: refuse assail against dormant daemonhost — the projectile is
	-- ballistic, so "aim" is enough to consume a charge on a DH.
	if
		context.target_is_dormant_daemonhost
		and _is_daemonhost_avoidance_enabled
		and _is_daemonhost_avoidance_enabled()
	then
		return false, "grenade_assail_block_dormant_daemonhost"
	end

	if context.peril_pct and context.peril_pct >= _assail_peril_threshold() then
		return false, "grenade_assail_block_peril"
	end

	if context.target_is_super_armor then
		return false, "grenade_assail_block_super_armor"
	end

	local target_distance = context.target_enemy_distance or 0
	local has_resolved_target = context.target_enemy ~= nil
		or context.priority_target_enemy ~= nil
		or context.opportunity_target_enemy ~= nil
		or context.urgent_target_enemy ~= nil
	if not has_resolved_target then
		return false, "grenade_assail_hold"
	end

	local has_priority_target = _is_monster_signal_allowed(context)
		or context.target_is_elite_special
		or context.priority_target_enemy ~= nil
		or context.opportunity_target_enemy ~= nil
		or context.urgent_target_enemy ~= nil

	if
		_charged_staff_should_own_pack(context)
		and context.target_is_elite
		and not context.target_is_special
		and not context.target_is_monster
	then
		return false, "grenade_assail_block_staff_pack"
	end

	if has_priority_target then
		return true, "grenade_assail_priority_target"
	end

	if context.target_enemy_type == "ranged" or context.ranged_count >= 2 then
		if _charged_staff_should_own_pack(context) then
			return false, "grenade_assail_block_staff_pack"
		end

		return true, "grenade_assail_ranged_pressure"
	end

	if context.ranged_count >= 1 and target_distance >= 8 then
		if _charged_staff_should_own_pack(context) then
			return false, "grenade_assail_block_staff_pack"
		end

		return true, "grenade_assail_ranged_pressure"
	end

	if (context.elite_count + context.special_count + context.monster_count) >= 1 then
		if _charged_staff_should_own_pack(context) then
			return false, "grenade_assail_block_staff_pack"
		end

		return true, "grenade_assail_priority_pack"
	end

	if context.num_nearby >= 4 and context.challenge_rating_sum >= 2.0 then
		-- #38: an empowered throw spends no shard, so the crowd reserve does not apply.
		if _psyker_empowered(context) then
			return true, "grenade_assail_crowd_empowered"
		end
		local min_crowd_charges = ASSAIL_CROWD_MIN_CHARGES[context.preset] or ASSAIL_CROWD_MIN_CHARGES.balanced
		local charges_remaining = context.grenade_charges_remaining
		if charges_remaining == nil then
			return false, "grenade_assail_block_unknown_charges"
		end
		if charges_remaining < min_crowd_charges then
			return false, "grenade_assail_block_low_charges"
		end

		return true, "grenade_assail_crowd_soften"
	end

	return false, "grenade_assail_hold"
end

local function _block_recent_nonexplosive_grenade_use(context, rule_prefix, preset)
	local min_reuse_delay = NONEXPLOSIVE_GRENADE_REUSE_DELAY_S[preset] or NONEXPLOSIVE_GRENADE_REUSE_DELAY_S.balanced
	local since_last_charge = context.seconds_since_last_grenade_charge
	if since_last_charge ~= nil and since_last_charge < min_reuse_delay then
		return false, rule_prefix .. "_block_recent_use"
	end

	return true, nil
end

local function _grenade_fire(context, preset)
	local should_throw, rule = _grenade_horde(context, 5, 2.5, "grenade_fire", preset)
	if not should_throw then
		return false, rule
	end

	local allowed, blocked_rule = _block_recent_nonexplosive_grenade_use(context, "grenade_fire", preset)
	if not allowed then
		return false, blocked_rule
	end

	return true, rule
end

local function _grenade_holy(context, preset)
	if (context.target_enemy_distance or 0) > HOLY_GRENADE_MAX_RANGE then
		return false, "grenade_holy_block_out_of_range"
	end
	if context.num_nearby == 0 then
		return false, "grenade_holy_block_no_crowd"
	end

	local should_throw, rule = _grenade_horde(context, 5, 2.5, "grenade_holy", preset)
	if not should_throw then
		if
			rule ~= "grenade_holy_hold"
			or not _has_talent(context, HOLY_GRENADE_SMOKE_TALENT)
			or (context.ranged_count or 0) < HOLY_GRENADE_SMOKE_RANGED
		then
			return false, rule
		end
		rule = "grenade_holy_smoke"
	end

	local since_last_charge = context.seconds_since_last_grenade_charge
	if since_last_charge ~= nil and since_last_charge < HOLY_GRENADE_CLOUD_S then
		return false, "grenade_holy_block_cloud_active"
	end

	return true, rule
end

-- Smoke only blocks the line of sight enemies need to detect a target
-- (minion_perception_extension.lua:529-546, 804-849; smoke_fog_system.lua:230), so a
-- melee crowd already on the bot keeps swinging. Throw it for ally aid and ranged pressure.
local function _grenade_smoke(context, preset)
	local rule_prefix = "grenade_smoke"
	local should_throw, rule = _grenade_defensive(context, rule_prefix, preset, true)
	if not should_throw then
		return false, rule
	end

	local allowed, blocked_rule = _block_recent_nonexplosive_grenade_use(context, rule_prefix, preset)
	if not allowed then
		return false, blocked_rule
	end

	return true, rule
end

local function _grenade_disruption_nonexplosive(context, rule_prefix, opts, preset)
	local should_throw, rule = _grenade_disruption(context, rule_prefix, opts, preset)
	if not should_throw then
		return false, rule
	end

	local allowed, blocked_rule = _block_recent_nonexplosive_grenade_use(context, rule_prefix, preset)
	if not allowed then
		return false, blocked_rule
	end

	return true, rule
end

local function _grenade_mine_nonexplosive(context, rule_prefix, preset)
	local should_throw, rule = _grenade_mine(context, rule_prefix, preset)
	if not should_throw then
		return false, rule
	end

	local allowed, blocked_rule = _block_recent_nonexplosive_grenade_use(context, rule_prefix, preset)
	if not allowed then
		return false, blocked_rule
	end

	return true, rule
end

local function _grenade_chain_lightning(context)
	if context.peril_pct and context.peril_pct >= 0.85 then
		return false, "grenade_chain_lightning_block_peril"
	end

	local t = CHAIN_LIGHTNING_THRESHOLDS[context.preset] or CHAIN_LIGHTNING_THRESHOLDS.balanced
	local interaction_offset = context.ally_interacting and 1 or 0
	if context.num_nearby >= t.crowd - interaction_offset then
		return true, "grenade_chain_lightning_crowd"
	end

	if
		context.num_nearby >= t.mixed_nearby - interaction_offset
		and (context.elite_count + context.special_count) >= 1
	then
		return true, "grenade_chain_lightning_crowd"
	end

	-- #38: an empowered cast hits harder and jumps faster, so open one enemy earlier.
	if
		context.num_nearby >= t.mixed_nearby - 1 - interaction_offset
		and context.num_nearby >= 2
		and _psyker_empowered(context)
	then
		return true, "grenade_chain_lightning_empowered"
	end

	return false, "grenade_chain_lightning_hold"
end

local function _grenade_arc(context, preset)
	if context.num_nearby == 0 then
		return false, "arc_grenade_block_no_enemies"
	end

	local horde_ok, horde_rule = _grenade_horde(context, 6, 0, "arc_grenade", preset)
	if horde_ok then
		return true, horde_rule
	end
	if horde_rule == "arc_grenade_block_melee_range" then
		return false, horde_rule
	end

	-- elite_count covers aggroed elites within 5 m of the bot
	-- (extension_systems/perception/bot_perception_extension.lua:8-10,175-194);
	-- the 10 m arc explosion (player_grenade_explosion_templates.lua:484-491) covers them.
	if (context.elite_count or 0) >= 2 then
		return true, "arc_grenade_elites"
	end

	return false, horde_rule
end

local function _grenade_cryptic_force_field(context)
	if context.num_nearby == 0 then
		return false, "cryptic_force_field_block_no_enemies"
	end

	local duration = _has_talent(context, FORCE_FIELD_DURATION_TALENT) and FORCE_FIELD_INCREASED_DURATION_S
		or FORCE_FIELD_DURATION_S
	local since_last_charge = context.seconds_since_last_grenade_charge
	if since_last_charge ~= nil and since_last_charge < duration then
		return false, "cryptic_force_field_block_active"
	end

	if (context.ranged_count or 0) >= 3 then
		return true, "cryptic_force_field_ranged_pressure"
	end

	if (context.toughness_pct or 1) < 0.40 and context.num_nearby >= 3 then
		return true, "cryptic_force_field_low_toughness"
	end

	if context.ally_interacting and context.num_nearby >= 2 then
		return true, "cryptic_force_field_protect_interactor"
	end

	return false, "cryptic_force_field_hold"
end

-- The base order buffs only the hacking skull (companion_servo_skull_ability.lua:18-37,
-- looked up via spawned_unit_lookup(cryptic_servo_skull_hack)), but the charge is spent at
-- start either way (cryptic_servo_skull_order_base.lua:28-38). A base-order build spawns
-- only that skull (spawn_companions_from_talent.lua:14-19), and it registers in
-- companion_units() (minion_companion_servo_skull_unit_template.lua:133, :220), so
-- context.companion_unit is the live hacking skull.
local function _grenade_cryptic_servo_skull_order(context)
	if not context.companion_unit then
		return false, "cryptic_servo_skull_order_block_no_skull"
	end

	-- A hacking skull runs hack_decode ahead of its shoot branch
	-- (companion_servo_skull_behavior_tree.lua:9-58), so the fire-rate buff would be wasted.
	if context.companion_hacking then
		return false, "cryptic_servo_skull_order_block_hacking"
	end

	if context.num_nearby == 0 then
		return false, "cryptic_servo_skull_order_block_no_enemies"
	end

	if context.num_nearby >= 2 or context.target_is_elite_special or _is_monster_signal_allowed(context) then
		return true, "cryptic_servo_skull_order_engaged"
	end

	return false, "cryptic_servo_skull_order_hold"
end

-- Full order (flamethrower / inject ally) aims through servo_skull_order_target_finder
-- (cryptic_servo_skull_order.lua:58-95). servo_skull_order.lua drives it; the grenade
-- fallback holds it so the two never queue on grenade_ability_action together.
local function _grenade_cryptic_servo_skull_order_dedicated_path()
	return false, "cryptic_servo_skull_order_dedicated_path"
end

-- Talent-granted inactive order: max_charges 0 and no template (cryptic_abilities.lua:196-199);
-- the skull carries the order buff permanently (spawn_companions_from_talent.lua:29-40).
-- can_use_ability is true at 0 max charges (player_unit_ability_extension.lua:647-652),
-- so without this hold the fallback would reach profile resolution every evaluation.
local function _grenade_cryptic_servo_skull_order_inactive()
	return false, "cryptic_servo_skull_order_inactive_passive"
end

local BROKER_FLASH_DISRUPTION_OPTS = {
	pack_nearby = 4,
	pack_challenge = 3.5,
	crowd_nearby = 5,
	crowd_challenge = 2.5,
	min_distance = 6,
}

local GRENADE_HEURISTICS = {
	veteran_frag_grenade = function(context)
		return _grenade_frag(context, context.preset)
	end,
	veteran_krak_grenade = function(context)
		return _grenade_krak(context, context.preset)
	end,
	veteran_smoke_grenade = function(context)
		return _grenade_smoke(context, context.preset)
	end,
	zealot_fire_grenade = function(context)
		return _grenade_fire(context, context.preset)
	end,
	zealot_shock_grenade = function(context)
		return _grenade_disruption_nonexplosive(context, "grenade_shock", {
			pack_nearby = 4,
			pack_challenge = 3.5,
			crowd_nearby = 5,
			crowd_challenge = 2.5,
			min_distance = 6,
		}, context.preset)
	end,
	zealot_throwing_knives = function(context)
		return _grenade_zealot_knives(context)
	end,
	ogryn_grenade_box = function(context)
		return _grenade_ogryn_box(context, context.preset)
	end,
	ogryn_grenade_box_cluster = function(context)
		local blocked = _grenade_blocked_by_melee_engagement(context, "grenade_box_cluster")
		local combo, combo_rule = _grenade_box_taunt_combo(context, "grenade_box_cluster")
		if combo and not blocked then
			return true, combo_rule
		end
		return _grenade_horde(context, 5, 3.0, "grenade_box_cluster", context.preset)
	end,
	ogryn_grenade_frag = _grenade_ogryn_frag,
	ogryn_grenade_friend_rock = function(context)
		return _grenade_priority_target(context, "grenade_rock", { min_distance = 6 }, context.preset)
	end,
	adamant_grenade = function(context)
		return _grenade_horde(context, 4, 2.0, "grenade_adamant", context.preset)
	end,
	adamant_grenade_improved = function(context)
		return _grenade_horde(context, 4, 2.0, "grenade_adamant", context.preset)
	end,
	adamant_shock_mine = function(context)
		return _grenade_mine_nonexplosive(context, "grenade_shock_mine", context.preset)
	end,
	adamant_whistle = _grenade_whistle,
	broker_flash_grenade = function(context)
		return _grenade_disruption_nonexplosive(context, "grenade_flash", BROKER_FLASH_DISRUPTION_OPTS, context.preset)
	end,
	broker_flash_grenade_improved = function(context)
		return _grenade_disruption_nonexplosive(context, "grenade_flash", BROKER_FLASH_DISRUPTION_OPTS, context.preset)
	end,
	broker_tox_grenade = function(context)
		return _grenade_denial(context, "grenade_tox", 6, 3.0, {
			use_monster = true,
			pack_targets = 2,
			pack_nearby = 4,
			pack_challenge = 4.0,
			min_distance = 6,
		}, context.preset)
	end,
	broker_missile_launcher = function(context)
		return _grenade_missile(context)
	end,
	psyker_throwing_knives = _grenade_assail,
	psyker_smite = _grenade_smite,
	psyker_chain_lightning = _grenade_chain_lightning,
	arc_grenade = function(context)
		return _grenade_arc(context, context.preset)
	end,
	cryptic_force_field = _grenade_cryptic_force_field,
	cryptic_servo_skull_order_base = _grenade_cryptic_servo_skull_order,
	cryptic_servo_skull_order = _grenade_cryptic_servo_skull_order_dedicated_path,
	cryptic_servo_skull_order_base_inactive = _grenade_cryptic_servo_skull_order_inactive,
	dauntless_holy_grenade = function(context)
		return _grenade_holy(context, context.preset)
	end,
}

return {
	init = function(deps)
		assert(deps.is_monster_signal_allowed, "heuristics_grenade: is_monster_signal_allowed dep required")
		_is_monster_signal_allowed = deps.is_monster_signal_allowed
		_is_daemonhost_avoidance_enabled = deps.is_daemonhost_avoidance_enabled or function()
			return true
		end
		_warp_weapon_peril_threshold = deps.warp_weapon_peril_threshold
		_is_talent_aware_enabled = deps.is_talent_aware_enabled
	end,
	grenade_heuristics = GRENADE_HEURISTICS,
}

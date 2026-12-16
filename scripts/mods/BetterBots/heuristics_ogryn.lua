local _debug_log
local _debug_enabled
local _is_talent_aware_enabled
local _fixed_time
local _missing_talents_context_logged = false

-- #38 talent-aware rules. Tree nodes (scripts/ui/views/talent_builder_view/layouts/ogryn_tree.lua).
-- Heavy Plating keystone: 10 child stacks (start full), -3% toughness damage taken each; a
-- non-blocked hit strips one (1 s internal cd), stacks return over time
-- (ogryn_buff_templates.lua:584-700). Stripped plates mean every hit lands harder.
local CARAPACE_ARMOR = "ogryn_carapace_armor"
local CARAPACE_CHILD_BUFF = "ogryn_carapace_armor_child"
local CARAPACE_STRIPPED_STACKS = 3
local CARAPACE_FULL_STACKS = 8
-- Bull Rush modifiers: longer charge runs 24 m instead of 12 m and only monsters stop it
-- (talent_settings_ogryn.lua:286-288, :385-389; settings/lunge/ogryn_lunge_templates.lua:87-93).
local LONGER_CHARGE = "ogryn_longer_charge"
local LONGER_CHARGE_MAX_DIST = 24
-- Charge toughness: each enemy hit by the charge restores 10% toughness
-- (talent_settings_ogryn.lua:391-394; ogryn_buff_templates.lua:1790-1817).
local CHARGE_TOUGHNESS = "ogryn_charge_toughness"
-- Taunt modifiers. No Pain!: 10% toughness at once plus 0.5% per hit taken while taunting, 3.25 s
-- (talent_settings_ogryn.lua:150-155; ogryn_buff_templates.lua:3340-3376).
local TAUNT_RESTORE_TOUGHNESS = "ogryn_taunt_restore_toughness"
-- Valuable Distraction: taunted enemies take increased damage from all sources
-- (ogryn_talents.lua:114-142).
local TAUNT_DAMAGE_TAKEN = "ogryn_taunt_damage_taken_increase"
-- Go Again: every stagger the taunt causes cuts its cooldown (ogryn_buff_templates.lua:425-457).
local TAUNT_STAGGER_CDR = "ogryn_taunt_staggers_reduce_cooldown"
-- Big Box combo (ogryn-tactics.md): taunt an elite pack while a Big Box of Hurt is in hand, so
-- the box lands on targets under the +20% Valuable Distraction debuff (15 s,
-- ogryn_buff_templates.lua:466-474). Without the talent the taunt applies no debuff
-- (shout_ability.lua:150-167; shout_target_templates.lua:76). Both box variants qualify:
-- the base box and the ogryn_box_explodes cluster box (ogryn_talents.lua:198-205, :1170-1192).
local BIG_BOX_ABILITIES = {
	ogryn_grenade_box = true,
	ogryn_grenade_box_cluster = true,
}
local BIG_BOX_COMBO_ELITES = 2

local function _talent_rule(context, talent_name)
	if _is_talent_aware_enabled and not _is_talent_aware_enabled() then
		return false
	end

	local talents = context and context.talents
	return talents ~= nil and talents[talent_name] ~= nil
end

local function _stacks(context, buff_name)
	local current_stacks = context.current_stacks
	return current_stacks and current_stacks(buff_name) or 0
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

local HARD_ALLY_AID_TYPES = {
	knocked_down = true,
	ledge = true,
	netted = true,
	hogtied = true,
}

local function _target_ally_needs_hard_aid(context)
	return context.target_ally_needs_aid == true and HARD_ALLY_AID_TYPES[context.target_ally_need_type] == true
end

local OGRYN_CHARGE_THRESHOLDS = {
	aggressive = {
		opportunity_min_dist = 4,
		opportunity_max_dist = 28,
		escape_nearby = 2,
		escape_toughness = 0.45,
	},
	balanced = {
		opportunity_min_dist = 6,
		opportunity_max_dist = 20,
		escape_nearby = 3,
		escape_toughness = 0.30,
	},
	conservative = {
		opportunity_min_dist = 8,
		opportunity_max_dist = 15,
		escape_nearby = 4,
		escape_toughness = 0.20,
	},
}

local function _can_activate_ogryn_charge(context, thresholds)
	local target_distance = context.target_enemy_distance
	if target_distance and target_distance < 4 then
		return false, "ogryn_charge_block_target_too_close"
	end
	if context.ally_interacting and (context.ally_interacting_distance or math.huge) <= 12 then
		return false, "ogryn_charge_block_protecting_interactor"
	end
	if context.priority_target_enemy and target_distance and target_distance > 4 then
		return true, "ogryn_charge_priority_target"
	end
	if _target_ally_needs_hard_aid(context) and (context.target_ally_distance or math.huge) > 6 then
		return true, "ogryn_charge_ally_aid"
	end
	if
		context.opportunity_target_enemy
		and target_distance
		and target_distance >= thresholds.opportunity_min_dist
		and target_distance <= thresholds.opportunity_max_dist
	then
		return true, "ogryn_charge_opportunity_target"
	end
	if
		context.opportunity_target_enemy
		and target_distance
		and target_distance > thresholds.opportunity_max_dist
		and target_distance <= LONGER_CHARGE_MAX_DIST
		and _talent_rule(context, LONGER_CHARGE)
	then
		return _talent_decision(true, "ogryn_charge_longer_opportunity", LONGER_CHARGE)
	end
	if context.num_nearby >= thresholds.escape_nearby and context.toughness_pct < thresholds.escape_toughness then
		return true, "ogryn_charge_escape"
	end
	if
		context.num_nearby >= thresholds.escape_nearby
		and context.toughness_pct < thresholds.escape_toughness + 0.20
		and _talent_rule(context, CHARGE_TOUGHNESS)
	then
		return _talent_decision(true, "ogryn_charge_toughness_crowd", CHARGE_TOUGHNESS)
	end
	if
		context.num_nearby >= math.max(thresholds.escape_nearby - 1, 1)
		and context.toughness_pct < thresholds.escape_toughness + 0.15
		and _talent_rule(context, CARAPACE_ARMOR)
		and _stacks(context, CARAPACE_CHILD_BUFF) <= CARAPACE_STRIPPED_STACKS
	then
		return _talent_decision(true, "ogryn_charge_carapace_stripped_escape", CARAPACE_ARMOR)
	end
	if context.num_nearby == 0 and not context.priority_target_enemy and not context.target_ally_needs_aid then
		return false, "ogryn_charge_block_no_pressure"
	end
	if not context.target_enemy and not context.priority_target_enemy then
		return false, "ogryn_charge_block_no_target"
	end

	return false, "ogryn_charge_hold"
end

local OGRYN_TAUNT_THRESHOLDS = {
	aggressive = {
		horde_nearby = 2,
		horde_toughness = 0.20,
		horde_health = 0.15,
		high_threat_cr = 3.0,
	},
	balanced = {
		horde_nearby = 3,
		horde_toughness = 0.35,
		horde_health = 0.25,
		high_threat_cr = 4.0,
	},
	conservative = {
		horde_nearby = 4,
		horde_toughness = 0.50,
		horde_health = 0.35,
		high_threat_cr = 5.0,
	},
}

local function _can_activate_ogryn_taunt(context, thresholds)
	if context.toughness_pct < 0.20 and context.health_pct < 0.30 then
		return false, "ogryn_taunt_block_too_fragile"
	end
	-- The taunt pulls every nearby attack onto the Ogryn; with No Pain! those hits refill toughness.
	if
		context.num_nearby >= 2
		and context.toughness_pct <= 0.40
		and context.health_pct >= 0.30
		and _talent_rule(context, TAUNT_RESTORE_TOUGHNESS)
	then
		return _talent_decision(true, "ogryn_taunt_no_pain_toughness", TAUNT_RESTORE_TOUGHNESS)
	end
	-- Stripped plates: drawing aggro now costs toughness and health at full rate.
	if
		_talent_rule(context, CARAPACE_ARMOR)
		and _stacks(context, CARAPACE_CHILD_BUFF) <= CARAPACE_STRIPPED_STACKS
		and context.toughness_pct < 0.50
		and not context.ally_interacting
		and not _target_ally_needs_hard_aid(context)
	then
		return _talent_decision(false, "ogryn_taunt_block_carapace_stripped", CARAPACE_ARMOR)
	end
	if context.ally_interacting and context.num_nearby >= 1 and context.toughness_pct > 0.30 then
		return true, "ogryn_taunt_protect_interactor"
	end
	if context.target_ally_needs_aid and context.num_nearby >= 2 and context.toughness_pct > 0.30 then
		return true, "ogryn_taunt_ally_aid"
	end
	if
		context.elite_count >= BIG_BOX_COMBO_ELITES
		and BIG_BOX_ABILITIES[context.grenade_ability_name]
		and (context.grenade_ability_charges or 0) >= 1
		and _talent_rule(context, TAUNT_DAMAGE_TAKEN)
	then
		return _talent_decision(true, "ogryn_taunt_big_box_combo", TAUNT_DAMAGE_TAKEN)
	end
	if
		context.num_nearby >= thresholds.horde_nearby
		and context.toughness_pct > thresholds.horde_toughness
		and context.health_pct > thresholds.horde_health
	then
		return true, "ogryn_taunt_horde_control"
	end
	if
		(context.elite_count + context.monster_count) >= 1
		and context.num_nearby >= 1
		and context.toughness_pct > 0.30
		and _talent_rule(context, TAUNT_DAMAGE_TAKEN)
	then
		return _talent_decision(true, "ogryn_taunt_distraction_priority", TAUNT_DAMAGE_TAKEN)
	end
	if
		context.num_nearby >= math.max(thresholds.horde_nearby - 1, 1)
		and context.toughness_pct > thresholds.horde_toughness
		and context.health_pct > thresholds.horde_health
		and _talent_rule(context, TAUNT_STAGGER_CDR)
	then
		return _talent_decision(true, "ogryn_taunt_go_again_horde", TAUNT_STAGGER_CDR)
	end
	if
		context.num_nearby >= math.max(thresholds.horde_nearby - 1, 1)
		and context.toughness_pct > 0.20
		and _talent_rule(context, CARAPACE_ARMOR)
		and _stacks(context, CARAPACE_CHILD_BUFF) >= CARAPACE_FULL_STACKS
	then
		return _talent_decision(true, "ogryn_taunt_carapace_full_plates", CARAPACE_ARMOR)
	end
	if
		context.challenge_rating_sum >= thresholds.high_threat_cr
		and context.num_nearby >= 2
		and context.toughness_pct > 0.30
	then
		return true, "ogryn_taunt_high_threat"
	end

	return false, "ogryn_taunt_hold"
end

local OGRYN_GUNLUGGER_THRESHOLDS = {
	aggressive = {
		block_melee_nearby = 5,
		block_low_threat_cr = 1.0,
		high_threat_cr = 3.0,
		high_threat_max_enemies = 3,
	},
	balanced = {
		block_melee_nearby = 4,
		block_low_threat_cr = 1.5,
		high_threat_cr = 4.0,
		high_threat_max_enemies = 2,
	},
	conservative = {
		block_melee_nearby = 3,
		block_low_threat_cr = 2.0,
		high_threat_cr = 5.5,
		high_threat_max_enemies = 1,
	},
}

local function _has_talent(context, talent_name)
	local talents = context and context.talents

	if talents == nil then
		if _debug_log and _debug_enabled and _debug_enabled() and not _missing_talents_context_logged then
			_missing_talents_context_logged = true
			_debug_log(
				"missing_talents_context:ogryn",
				0,
				"ogryn heuristic context missing talents table; build-aware checks falling back to untuned defaults",
				nil,
				"debug"
			)
		end

		return false
	end

	return talents[talent_name] ~= nil
end

local function _resolve_ogryn_gunlugger_tuning(context, thresholds)
	return {
		block_melee_nearby = thresholds.block_melee_nearby,
		block_low_threat_cr = thresholds.block_low_threat_cr,
		high_threat_cr = thresholds.high_threat_cr,
		high_threat_max_enemies = thresholds.high_threat_max_enemies,
		min_target_distance = 4,
		commit_target_distance = 5,
		fire_shots = _has_talent(context, "ogryn_special_ammo_fire_shots"),
		armor_pen = _has_talent(context, "ogryn_special_ammo_armor_pen"),
		toughness_regen = _has_talent(context, "ogryn_ranged_stance_toughness_regen"),
	}
end

local function _current_target_is_priority(context)
	return context and context.target_enemy ~= nil and context.target_enemy == context.priority_target_enemy
end

local function _can_activate_ogryn_gunlugger(context, thresholds)
	local target_distance = context.target_enemy_distance
	local tuning = _resolve_ogryn_gunlugger_tuning(context, thresholds)
	if context.num_nearby >= tuning.block_melee_nearby then
		return false, "ogryn_gunlugger_block_melee_pressure"
	end
	if target_distance and target_distance < tuning.min_target_distance then
		return false, "ogryn_gunlugger_block_target_too_close"
	end
	if
		tuning.armor_pen
		and target_distance
		and target_distance > tuning.commit_target_distance
		and context.num_nearby <= tuning.high_threat_max_enemies
		and (context.target_is_super_armor or context.target_is_monster or _current_target_is_priority(context))
	then
		return true, "ogryn_gunlugger_armor_pen_target"
	end
	if
		tuning.fire_shots
		and target_distance
		and target_distance > tuning.commit_target_distance
		and context.num_nearby >= 2
		and context.challenge_rating_sum >= tuning.block_low_threat_cr
	then
		return true, "ogryn_gunlugger_fire_shots_pressure"
	end
	if
		tuning.toughness_regen
		and target_distance
		and target_distance > tuning.commit_target_distance
		and context.toughness_pct < 0.60
		and context.target_enemy_type == "ranged"
		and context.challenge_rating_sum >= tuning.block_low_threat_cr
	then
		return true, "ogryn_gunlugger_toughness_regen_sustain"
	end
	if context.challenge_rating_sum < tuning.block_low_threat_cr then
		return false, "ogryn_gunlugger_block_low_threat"
	end
	if
		context.urgent_target_enemy
		and context.num_nearby <= 1
		and target_distance
		and target_distance > tuning.commit_target_distance
	then
		return true, "ogryn_gunlugger_urgent_target"
	end
	if
		context.target_enemy_type == "ranged"
		and target_distance
		and target_distance > tuning.commit_target_distance
		and (context.elite_count + context.special_count) >= 1
	then
		return true, "ogryn_gunlugger_ranged_pack"
	end
	if
		context.challenge_rating_sum >= tuning.high_threat_cr
		and target_distance
		and target_distance > tuning.commit_target_distance
		and context.num_nearby <= tuning.high_threat_max_enemies
	then
		return true, "ogryn_gunlugger_high_threat"
	end

	return false, "ogryn_gunlugger_hold"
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
		ogryn_charge = _can_activate_ogryn_charge,
		ogryn_taunt_shout = _can_activate_ogryn_taunt,
		ogryn_gunlugger_stance = _can_activate_ogryn_gunlugger,
	},
	heuristic_thresholds = {
		ogryn_charge = OGRYN_CHARGE_THRESHOLDS,
		ogryn_taunt_shout = OGRYN_TAUNT_THRESHOLDS,
		ogryn_gunlugger_stance = OGRYN_GUNLUGGER_THRESHOLDS,
	},
}

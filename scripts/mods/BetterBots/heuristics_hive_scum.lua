local _debug_log
local _debug_enabled
local _is_talent_aware_enabled
local _fixed_time
local _missing_talents_context_logged = false

-- #38 talent-aware rules. Tree nodes (scripts/ui/views/talent_builder_view/layouts/broker_tree.lua):
-- Adrenaline Junkie keystone, Desperado modifier sub_3 (kill refunds), Rampage modifier sub_3
-- (improved shout). The keystone's stacks come from melee hits (broker_buff_templates.lua:3621-3676);
-- 30 stacks proc Frenzy (`broker_keystone_adrenaline_junkie_proc`, :3677-3751), +10% melee attack
-- speed and +25% melee damage for 10 s (:3752; talent_settings_broker.lua:465-481).
local ADRENALINE_JUNKIE = "broker_keystone_adrenaline_junkie"
local ADRENALINE_STACK_BUFF = "broker_keystone_adrenaline_junkie_stack"
local ADRENALINE_FRENZY_BUFF = "broker_keystone_adrenaline_junkie_proc"
-- Rampage adds +20% melee attack speed (talent_settings_broker.lua:161), so it reaches the
-- 30-stack Frenzy proc sooner once half the stacks are built.
local ADRENALINE_PUSH_STACKS = 15
-- Desperado kills refund 0.5 s of cooldown, elite and special kills 1 s, up to 5 s per stance
-- (broker_buff_templates.lua:282-302; talent_settings_broker.lua:122-124).
local FOCUS_KILL_REFUND = "broker_ability_focus_sub_3"
-- The improved shout staggers enemies within 4.5 m on activation and slows their melee attacks
-- by 50% for 5 s (broker_buff_templates.lua:479-531, :632-636; talent_settings_broker.lua:147-148,
-- :163), so it clears enemies off an ally the bot stands next to.
local RAGE_IMPROVED_SHOUT = "broker_ability_punk_rage_sub_3"
local RAGE_SHOUT_ALLY_DIST = 4.5

local function _has_talent(context, talent_name)
	local talents = context and context.talents

	if talents == nil then
		if _debug_log and _debug_enabled and _debug_enabled() and not _missing_talents_context_logged then
			_missing_talents_context_logged = true
			_debug_log(
				"missing_talents_context:hive_scum",
				0,
				"hive scum heuristic context missing talents table; talent-aware rules stay off",
				nil,
				"debug"
			)
		end
		return false
	end

	return talents[talent_name] ~= nil
end

-- Talent rules added for #38 obey the enable_talent_aware_abilities toggle.
local function _talent_rule(context, talent_name)
	if _is_talent_aware_enabled and not _is_talent_aware_enabled() then
		return false
	end

	return _has_talent(context, talent_name)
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

-- Per-preset thresholds. Balanced keeps the original hardcoded values; testing
-- fires at the lowest bar so live runs exercise the abilities often, then the
-- testing profile override in heuristics._apply_behavior_profile still applies.
-- `low_toughness` fires when toughness_pct is below it; the `*_nearby` and
-- `*_count` values are minimum enemy counts.
-- `low_ammo_reserve` fires when the secondary weapon's reserve fraction is below it with at
-- least `low_ammo_nearby` enemies: the stance sets free_ammunition_transfer on slot_secondary
-- (broker_buff_templates.lua:368-372), so its reloads cost no reserve (utilities/ammo.lua:453-466).
local BROKER_FOCUS_THRESHOLDS = {
	testing = {
		low_toughness = 0.80,
		ranged_nearby = 1,
		density_nearby = 2,
		low_ammo_reserve = 0.50,
		low_ammo_nearby = 2,
	},
	aggressive = {
		low_toughness = 0.65,
		ranged_nearby = 1,
		density_nearby = 3,
		low_ammo_reserve = 0.35,
		low_ammo_nearby = 3,
	},
	balanced = {
		low_toughness = 0.50,
		ranged_nearby = 2,
		density_nearby = 4,
		low_ammo_reserve = 0.25,
		low_ammo_nearby = 3,
	},
	conservative = {
		low_toughness = 0.35,
		ranged_nearby = 3,
		density_nearby = 6,
		low_ammo_reserve = 0.15,
		low_ammo_nearby = 4,
	},
}

local BROKER_RAGE_THRESHOLDS = {
	testing = { low_toughness = 0.80, melee_nearby = 2, melee_count = 1, density_nearby = 3 },
	aggressive = { low_toughness = 0.65, melee_nearby = 2, melee_count = 1, density_nearby = 4 },
	balanced = { low_toughness = 0.50, melee_nearby = 3, melee_count = 2, density_nearby = 5 },
	conservative = { low_toughness = 0.35, melee_nearby = 4, melee_count = 3, density_nearby = 7 },
}

-- `corruption_pct` fires when the most corrupted coherent ally is above it.
-- `stimm_lab_allies` allies within the field's 3 m and `stimm_lab_nearby` enemies fire the
-- Stimm Lab team buff.
local STIMM_FIELD_THRESHOLDS = {
	testing = { corruption_pct = 0.10, aid_nearby = 1, stimm_lab_allies = 1, stimm_lab_nearby = 1 },
	aggressive = { corruption_pct = 0.20, aid_nearby = 1, stimm_lab_allies = 1, stimm_lab_nearby = 2 },
	balanced = { corruption_pct = 0.30, aid_nearby = 2, stimm_lab_allies = 2, stimm_lab_nearby = 3 },
	conservative = { corruption_pct = 0.45, aid_nearby = 3, stimm_lab_allies = 2, stimm_lab_nearby = 4 },
}
-- The crate lands at most 2 m along the look direction (broker_stimm_field.lua:118-123,
-- aim_placement.lua:58-79) and its field reaches 3 m (talent_settings_broker.lua:183), so
-- revive cover only fires when the bot is that close to the downed ally.
local STIMM_REVIVE_COVER_RANGE = 3

local function _can_activate_broker_focus(context, thresholds)
	if context.num_nearby == 0 then
		return false, "broker_focus_block_no_enemies"
	end
	if context.toughness_pct < thresholds.low_toughness then
		return true, "broker_focus_low_toughness"
	end
	-- Desperado auto-wields the ranged weapon (broker_focus.lua:31), which stops the melee hits
	-- that keep Adrenaline Frenzy's stacks coming.
	if _talent_rule(context, ADRENALINE_JUNKIE) and _stacks(context, ADRENALINE_FRENZY_BUFF) > 0 then
		return _talent_decision(false, "broker_focus_block_adrenaline_frenzy", ADRENALINE_JUNKIE)
	end
	local ammo_reserve_pct = context.secondary_ammo_reserve_pct
	if
		ammo_reserve_pct ~= nil
		and ammo_reserve_pct < thresholds.low_ammo_reserve
		and context.num_nearby >= thresholds.low_ammo_nearby
	then
		return true, "broker_focus_low_ammo_free_reload"
	end
	if
		_talent_rule(context, FOCUS_KILL_REFUND)
		and (context.elite_count + context.special_count) >= 1
		and context.target_enemy_type == "ranged"
	then
		return _talent_decision(true, "broker_focus_kill_refund_elite", FOCUS_KILL_REFUND)
	end
	if context.target_enemy_type == "ranged" and context.num_nearby >= thresholds.ranged_nearby then
		return true, "broker_focus_ranged_pressure"
	end
	if context.num_nearby >= thresholds.density_nearby then
		-- A pure melee crowd wastes the ranged stance (docs/classes/hive-scum-tactics.md).
		if context.ranged_count == 0 and context.melee_count >= context.num_nearby then
			return false, "broker_focus_block_melee_only"
		end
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
	if _talent_rule(context, ADRENALINE_JUNKIE) and context.melee_count >= 1 then
		if _stacks(context, ADRENALINE_FRENZY_BUFF) > 0 then
			return _talent_decision(true, "broker_rage_adrenaline_frenzy_chain", ADRENALINE_JUNKIE)
		end
		if _stacks(context, ADRENALINE_STACK_BUFF) >= ADRENALINE_PUSH_STACKS and context.melee_count >= 2 then
			return _talent_decision(true, "broker_rage_adrenaline_push_to_frenzy", ADRENALINE_JUNKIE)
		end
	end
	if
		_talent_rule(context, RAGE_IMPROVED_SHOUT)
		and context.target_ally_needs_aid
		and (context.target_ally_distance or math.huge) <= RAGE_SHOUT_ALLY_DIST
		and context.num_nearby >= 2
	then
		return _talent_decision(true, "broker_rage_improved_shout_ally_aid", RAGE_IMPROVED_SHOUT)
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
	-- #86: a downed ally may not count toward coherency, so this runs before that block.
	if
		context.revive_cover_target
		and (context.revive_cover_distance or math.huge) <= STIMM_REVIVE_COVER_RANGE
		and context.num_nearby >= 1
	then
		return true, "stimm_revive_cover"
	end
	if context.allies_in_coherency == 0 then
		return false, "stimm_block_no_allies"
	end
	if context.ally_interacting and context.num_nearby >= 1 then
		return true, "stimm_protect_interactor"
	end
	-- A stationary field left behind by a moving team buffs nobody. heuristics_context
	-- counts allies within 3 m and those moving at 3 m/s or more.
	local allies_close = context.allies_within_3m or 0
	if allies_close >= 1 and (context.allies_within_3m_moving or 0) >= allies_close then
		return false, "stimm_block_team_moving"
	end
	if context.max_ally_corruption_pct > thresholds.corruption_pct then
		-- #119: the field only cleanses allies inside its 3 m radius.
		if context.area_placement_enabled and allies_close == 0 then
			return false, "stimm_wait_allies_in_range"
		end
		return true, "stimm_corruption_heal"
	end
	-- Stimm Lab: the field spends the broker syringe charge to buff everyone inside it
	-- (proximity_broker_stimm_field.lua:63-103).
	if
		context.broker_syringe_ready
		and allies_close >= thresholds.stimm_lab_allies
		and context.num_nearby >= thresholds.stimm_lab_nearby
	then
		return true, "stimm_lab_team_buff"
	end
	if context.target_ally_needs_aid and context.num_nearby >= thresholds.aid_nearby then
		return true, "stimm_ally_aid"
	end
	return false, "stimm_hold"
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

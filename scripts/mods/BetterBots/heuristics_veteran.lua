local _combat_ability_identity
local _debug_log
local _debug_enabled
local _is_talent_aware_enabled
local _fixed_time

-- #38 talent-aware rules. Tree nodes (scripts/ui/views/talent_builder_view/layouts/veteran_tree.lua).
-- Voice of Command modifier: the shout revives knocked-down allies inside its radius
-- (shout_ability.lua:266-298); radius 9 m (talent_settings_veteran.lua:199) times the talent's
-- -0.33 shout_radius_modifier (veteran_buff_templates.lua:2490-2498), so about 6 m.
local VOC_REVIVE = "veteran_combat_ability_revive_nearby_allies"
local VOC_REVIVE_RADIUS = 9 * (1 - 0.33)
-- Duty and Honour: the shout grants coherent allies bonus toughness on top of the refill
-- (veteran_buff_templates.lua:2307-2325).
local VOC_TEAM_TOUGHNESS = "veteran_combat_ability_increase_and_restore_toughness_to_coherency"
-- Executioner's Stance: outlines elites and specials, and killing an outlined enemy refreshes
-- the stance (veteran_talents.lua:330-340; veteran_buff_templates.lua:143-166, :373-401).
local STANCE_EXECUTIONER = "veteran_combat_ability_elite_and_special_outlines"
-- Ogryn and monster outlines: monsters, captains and ogryns become outlined refresh targets
-- (veteran_buff_templates.lua:390-398).
local STANCE_OGRYN_OUTLINES = "veteran_combat_ability_ogryn_outlines"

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

local function _resolve_combat_identity(ability_template_name, ability_extension)
	return _combat_ability_identity.resolve(nil, ability_extension, { template_name = ability_template_name })
end

-- Per-preset threshold tables: aggressive fires abilities at first sign of pressure
-- (accepts resource waste), balanced is the default, conservative holds for genuine
-- emergencies (risks missed opportunities). The "testing" preset has no threshold
-- entries — it intentionally falls back to "balanced" thresholds via the
-- `or table.balanced` pattern, then the testing profile override in
-- _apply_behavior_profile loosens decisions post-heuristic.
-- Item heuristics (broker_ability_stimm_field, etc.) are dispatched separately.
local VETERAN_VOC_THRESHOLDS = {
	aggressive = {
		surrounded = 2,
		low_toughness = 0.65,
		low_toughness_nearby = 1,
		critical_toughness = 0.40,
		ally_aid_dist = 14,
	},
	balanced = {
		surrounded = 3,
		low_toughness = 0.50,
		low_toughness_nearby = 2,
		critical_toughness = 0.25,
		ally_aid_dist = 9,
	},
	conservative = {
		surrounded = 4,
		low_toughness = 0.35,
		low_toughness_nearby = 3,
		critical_toughness = 0.15,
		ally_aid_dist = 6,
	},
}

local VETERAN_STANCE_THRESHOLDS = {
	aggressive = { block_surrounded = 7, urgent_max_enemies = 3 },
	balanced = { block_surrounded = 5, urgent_max_enemies = 2 },
	conservative = { block_surrounded = 4, urgent_max_enemies = 1 },
}

local function _voc_should_help_ally(context)
	if not context.target_ally_needs_aid then
		return false
	end
	if context.target_ally_need_type == "knocked_down" then
		return true
	end
	return context.num_nearby >= 1
end

local function _can_activate_veteran_combat_ability(
	conditions,
	unit,
	blackboard,
	scratchpad,
	condition_args,
	action_data,
	is_running,
	ability_extension,
	context,
	thresholds
)
	local identity = _resolve_combat_identity("veteran_combat_ability", ability_extension)
	local class_tag = identity.class_tag
	local source = identity.class_tag_source
	if class_tag == "squad_leader" then
		local thresholds_voc = thresholds
		if context.in_hazard and context.num_nearby >= 1 then
			return true, "veteran_voc_hazard"
		end
		if context.ally_interacting and context.num_nearby >= 1 then
			return true, "veteran_voc_protect_interactor"
		end
		local knocked_ally = context.target_ally_needs_aid and context.target_ally_need_type == "knocked_down"
		if knocked_ally and _talent_rule(context, VOC_REVIVE) then
			if (context.target_ally_distance or math.huge) <= VOC_REVIVE_RADIUS then
				return _talent_decision(true, "veteran_voc_revive_talent", VOC_REVIVE)
			end
			-- Out of shout reach the revive is wasted; keep the charge unless the fight needs it.
			if context.num_nearby == 0 then
				return _talent_decision(false, "veteran_voc_hold_revive_out_of_range", VOC_REVIVE)
			end
		end
		-- A full-toughness shout against a couple of enemies wastes the refill
		-- (docs/classes/veteran-tactics.md).
		if
			context.toughness_pct > 0.80
			and context.num_nearby <= 2
			and not context.target_ally_needs_aid
			and (context.avg_ally_toughness_pct or 1) >= 0.50
		then
			return false, "veteran_voc_block_full_toughness"
		end
		if
			_talent_rule(context, VOC_TEAM_TOUGHNESS)
			and context.allies_in_coherency >= 2
			and (context.avg_ally_toughness_pct or 1) < 0.50
			and context.num_nearby >= 1
		then
			return _talent_decision(true, "veteran_voc_duty_and_honour_team", VOC_TEAM_TOUGHNESS)
		end
		if context.num_nearby >= thresholds_voc.surrounded then
			return true, "veteran_voc_surrounded"
		end
		if
			context.toughness_pct < thresholds_voc.low_toughness
			and context.num_nearby >= thresholds_voc.low_toughness_nearby
		then
			return true, "veteran_voc_low_toughness"
		end
		if context.toughness_pct < thresholds_voc.critical_toughness and context.num_nearby >= 1 then
			return true, "veteran_voc_critical_toughness"
		end
		if
			_voc_should_help_ally(context)
			and (context.target_ally_distance or math.huge) <= thresholds_voc.ally_aid_dist
		then
			return true, "veteran_voc_ally_aid"
		end

		return false, "veteran_voc_hold"
	end

	if class_tag == "base" or class_tag == "ranger" then
		if context.num_nearby > thresholds.block_surrounded and context.target_enemy_type == "melee" then
			return false, "veteran_stance_block_surrounded"
		end

		local can_activate_vanilla = conditions._can_activate_veteran_ranger_ability(
			unit,
			blackboard,
			scratchpad,
			condition_args,
			action_data,
			is_running
		)
		if can_activate_vanilla then
			return true, "veteran_stance_target_elite_special"
		end

		-- Any outlined target in reach: each outlined kill refreshes the full window.
		if
			(context.elite_count + context.special_count) >= 1
			and context.target_enemy ~= nil
			and _talent_rule(context, STANCE_EXECUTIONER)
		then
			return _talent_decision(true, "veteran_stance_executioner_refresh", STANCE_EXECUTIONER)
		end

		if context.target_is_monster and _talent_rule(context, STANCE_OGRYN_OUTLINES) then
			return _talent_decision(true, "veteran_stance_ogryn_outlines_monster", STANCE_OGRYN_OUTLINES)
		end

		if context.urgent_target_enemy and context.num_nearby <= thresholds.urgent_max_enemies then
			return true, "veteran_stance_urgent_target"
		end

		return false, "veteran_stance_hold"
	end

	return nil, "veteran_variant_" .. source
end

local VETERAN_STEALTH_THRESHOLDS = {
	aggressive = {
		critical_toughness = 0.35,
		low_health = 0.55,
		overwhelmed_nearby = 4,
		overwhelmed_toughness = 0.65,
	},
	balanced = {
		critical_toughness = 0.25,
		low_health = 0.40,
		overwhelmed_nearby = 5,
		overwhelmed_toughness = 0.50,
	},
	conservative = {
		critical_toughness = 0.15,
		low_health = 0.25,
		overwhelmed_nearby = 6,
		overwhelmed_toughness = 0.35,
	},
}

local function _can_activate_veteran_stealth(context, thresholds)
	if context.num_nearby == 0 then
		return false, "veteran_stealth_block_no_enemies"
	end
	if context.toughness_pct < thresholds.critical_toughness and context.num_nearby >= 2 then
		return true, "veteran_stealth_critical_toughness"
	end
	if context.health_pct < thresholds.low_health and context.num_nearby >= 1 then
		return true, "veteran_stealth_low_health"
	end
	if
		context.target_ally_needs_aid
		and (context.target_ally_distance or math.huge) <= 20
		and context.num_nearby >= 2
	then
		return true, "veteran_stealth_ally_aid"
	end
	if
		context.num_nearby >= thresholds.overwhelmed_nearby
		and context.toughness_pct < thresholds.overwhelmed_toughness
	then
		return true, "veteran_stealth_overwhelmed"
	end

	return false, "veteran_stealth_hold"
end

return {
	init = function(deps)
		assert(deps.combat_ability_identity, "heuristics_veteran: combat_ability_identity dep required")
		_combat_ability_identity = deps.combat_ability_identity
		_debug_log = deps.debug_log
		_debug_enabled = deps.debug_enabled
		_is_talent_aware_enabled = deps.is_talent_aware_enabled
		_fixed_time = deps.fixed_time
	end,
	template_heuristics = {
		veteran_stealth_combat_ability = _can_activate_veteran_stealth,
	},
	heuristic_thresholds = {
		veteran_stealth_combat_ability = VETERAN_STEALTH_THRESHOLDS,
	},
	evaluate_veteran_combat_ability = function(
		conditions,
		unit,
		blackboard,
		scratchpad,
		condition_args,
		action_data,
		is_running,
		ability_extension,
		context,
		preset
	)
		local identity = _resolve_combat_identity("veteran_combat_ability", ability_extension)
		local threshold_table = (identity.semantic_key == "veteran_combat_ability_shout") and VETERAN_VOC_THRESHOLDS
			or VETERAN_STANCE_THRESHOLDS
		local thresholds = threshold_table[preset] or threshold_table.balanced

		return _can_activate_veteran_combat_ability(
			conditions,
			unit,
			blackboard,
			scratchpad,
			condition_args,
			action_data,
			is_running,
			ability_extension,
			context,
			thresholds
		)
	end,
}

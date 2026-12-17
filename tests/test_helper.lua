-- Minimal test helper for BetterBots unit tests.
-- Pure sub-modules don't call engine globals at load time, so no stubs needed
-- for phase 1. This file provides shared context builders and mock factories.

local M = {}

-- Install a minimal ScriptUnit stub that returns nil for all extensions.
-- build_context() gracefully handles nil extensions and produces a default
-- context (all zeros/nils). Call teardown_engine_stubs() to restore.
local _saved_script_unit

function M.setup_engine_stubs()
	_saved_script_unit = rawget(_G, "ScriptUnit")
	_G.ScriptUnit = {
		has_extension = function()
			return nil
		end,
	}
end

function M.teardown_engine_stubs()
	_G.ScriptUnit = _saved_script_unit
	_saved_script_unit = nil
end

-- Build a default context table with sane defaults.
-- Override any field by passing a table of overrides.
function M.make_context(overrides)
	local ctx = {
		num_nearby = 0,
		challenge_rating_sum = 0,
		elite_count = 0,
		special_count = 0,
		monster_count = 0,
		ranged_count = 0,
		melee_count = 0,
		health_pct = 1,
		toughness_pct = 1,
		peril_pct = nil,
		combat_ability_active = false,
		combat_ability_charges = nil,
		target_enemy = nil,
		current_weapon_template_name = nil,
		target_breed_name = nil,
		target_enemy_position = nil,
		target_enemy_distance = nil,
		target_enemy_type = nil,
		priority_target_enemy = nil,
		opportunity_target_enemy = nil,
		urgent_target_enemy = nil,
		companion_unit = nil,
		companion_position = nil,
		companion_nearby_count = 0,
		companion_nearby_challenge = 0,
		companion_nearby_elite_special_count = 0,
		companion_nearby_monster_count = 0,
		target_ally_needs_aid = false,
		target_ally_need_type = nil,
		target_ally_distance = nil,
		target_ally_unit = nil,
		target_is_elite = false,
		target_is_special = false,
		target_is_elite_special = false,
		target_is_unarmored_elite = false,
		target_is_bomber = false,
		target_is_monster = false,
		target_is_dormant_daemonhost = false,
		target_is_near_dormant_daemonhost = false,
		target_daemonhost_aggro_state = nil,
		target_daemonhost_stage = nil,
		target_is_super_armor = false,
		grenade_charges_remaining = nil,
		seconds_since_last_grenade_charge = nil,
		allies_in_coherency = 0,
		allies_within_drone_radius = 0,
		avg_ally_toughness_pct = 1,
		max_ally_corruption_pct = 0,
		in_hazard = false,
		ally_interacting = false,
		ally_interaction_type = nil,
		ally_interacting_unit = nil,
		ally_interacting_distance = nil,
		ally_interaction_profile = nil,
	}

	if overrides then
		for k, v in pairs(overrides) do
			ctx[k] = v
		end
	end

	return ctx
end

-- Build a mock ability_extension for veteran class_tag resolution.
function M.make_veteran_ability_extension(class_tag, ability_name)
	return {
		_equipped_abilities = {
			combat_ability = {
				name = ability_name or "",
				ability_template_tweak_data = class_tag and { class_tag = class_tag } or nil,
			},
		},
	}
end

-- Build a mock conditions table for veteran vanilla fallback.
function M.make_conditions(vanilla_result)
	return {
		_can_activate_veteran_ranger_ability = function()
			return vanilla_result
		end,
	}
end

local function _copy_table(source)
	local result = {}
	if source then
		for k, v in pairs(source) do
			result[k] = v
		end
	end
	return result
end

function M.make_split_heuristics_deps(overrides)
	local deps = {
		fixed_time = function()
			return 0
		end,
		decision_context_cache = {},
		resolve_decision_cache = {},
		resolve_decision_cache_hits_logged = {},
		super_armor_breed_cache = {},
		ARMOR_TYPE_SUPER_ARMOR = 6,
		is_testing_profile = function()
			return false
		end,
		resolve_preset = function()
			return "balanced"
		end,
		unit_label = tostring,
		debug_log = function() end,
		debug_enabled = function()
			return false
		end,
		shared_rules = dofile("scripts/mods/BetterBots/shared_rules.lua"),
		combat_ability_identity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua"),
		context_module = dofile("scripts/mods/BetterBots/heuristics_context.lua"),
		veteran_module = dofile("scripts/mods/BetterBots/heuristics_veteran.lua"),
		zealot_module = dofile("scripts/mods/BetterBots/heuristics_zealot.lua"),
		psyker_module = dofile("scripts/mods/BetterBots/heuristics_psyker.lua"),
		ogryn_module = dofile("scripts/mods/BetterBots/heuristics_ogryn.lua"),
		arbites_module = dofile("scripts/mods/BetterBots/heuristics_arbites.lua"),
		hive_scum_module = dofile("scripts/mods/BetterBots/heuristics_hive_scum.lua"),
		skitarii_module = dofile("scripts/mods/BetterBots/heuristics_skitarii.lua"),
		sisters_module = dofile("scripts/mods/BetterBots/heuristics_sisters.lua"),
		grenade_module = dofile("scripts/mods/BetterBots/heuristics_grenade.lua"),
		is_daemonhost_avoidance_enabled = function()
			return true
		end,
		warp_weapon_peril_threshold = function()
			return 0.99
		end,
	}

	for key, value in pairs(overrides or {}) do
		deps[key] = value
	end

	return deps
end

function M.init_split_heuristics(heuristics, overrides)
	heuristics.init(M.make_split_heuristics_deps(overrides))
	return heuristics
end

function M.load_split_heuristics(overrides)
	local heuristics = dofile("scripts/mods/BetterBots/heuristics.lua")
	return M.init_split_heuristics(heuristics, overrides)
end

local function _apply_audited_overrides(builder_name, ext, overrides, allowed_keys)
	if not overrides then
		return
	end

	for key, value in pairs(overrides) do
		if not allowed_keys[key] then
			error(
				string.format(
					"tests/test_helper.lua: unknown audited override key '%s' for %s",
					tostring(key),
					builder_name
				)
			)
		end

		ext[key] = value
	end
end

function M.make_player_unit_data_extension(components, overrides)
	local ext = {
		read_component = function(_, component_name)
			return components and components[component_name] or nil
		end,
	}

	_apply_audited_overrides("make_player_unit_data_extension", ext, overrides, {
		read_component = true,
		-- player_unit_data_extension.lua:711
		write_component = true,
		-- player_unit_data_extension.lua:812
		archetype = true,
		archetype_name = true,
		breed = true,
		breed_name = true,
		is_companion = true,
		is_resimulating = true,
	})

	return ext
end

function M.make_minion_unit_data_extension(breed, overrides)
	local resolved_breed = breed or {}
	local ext = {
		breed = function()
			return resolved_breed
		end,
		faction_name = function()
			return resolved_breed.faction_name
		end,
		is_companion = function()
			return resolved_breed.is_companion == true
		end,
		breed_name = function()
			return resolved_breed.name
		end,
		breed_size_variation = function()
			return resolved_breed.breed_size_variation
		end,
	}

	_apply_audited_overrides("make_minion_unit_data_extension", ext, overrides, {
		breed = true,
		faction_name = true,
		is_companion = true,
		breed_name = true,
		breed_size_variation = true,
	})

	return ext
end

function M.make_player_locomotion_extension(overrides)
	local velocity = overrides and overrides.current_velocity or nil
	local ext = {
		current_velocity = function()
			return velocity
		end,
	}

	_apply_audited_overrides("make_player_locomotion_extension", ext, overrides, {
		current_velocity = true,
	})

	return ext
end

function M.make_minion_locomotion_extension(current_velocity, overrides)
	local ext = {
		current_velocity = function()
			return current_velocity
		end,
	}

	_apply_audited_overrides("make_minion_locomotion_extension", ext, overrides, {
		current_velocity = true,
	})

	return ext
end

function M.make_player_ability_extension(opts)
	opts = opts or {}
	local equipped_abilities = opts.equipped_abilities or opts._equipped_abilities or {}
	local ext = {
		can_use_ability = opts.can_use_ability or function(_, ability_type)
			if opts.can_use_by_type then
				return opts.can_use_by_type(ability_type)
			end
			if opts.can_use_ability_result ~= nil then
				return opts.can_use_ability_result
			end
			return true
		end,
		action_input_is_currently_valid = opts.action_input_is_currently_valid
			or function(_, _component_name, _action_input, _used_input, _current_fixed_t)
				if opts.action_input_is_currently_valid_result ~= nil then
					return opts.action_input_is_currently_valid_result
				end
				return true
			end,
		remaining_ability_charges = opts.remaining_ability_charges or function(_, _ability_type)
			return opts.remaining_ability_charges_value or 1
		end,
		_equipped_abilities = equipped_abilities,
	}

	_apply_audited_overrides("make_player_ability_extension", ext, opts.overrides, {
		can_use_ability = true,
		action_input_is_currently_valid = true,
		remaining_ability_charges = true,
		max_ability_charges = true,
		get_current_grenade_ability_name = true,
		ability_name = true,
		missing_ability_resource_until_next_charge = true,
		max_regen_time_for_ability_charge = true,
		has_ability_type = true,
		remaining_ability_resource = true,
		has_enough_ability_resource = true,
		get_ability_resource_cost_per_use = true,
		-- player_unit_ability_extension.lua:715
		has_enough_ability_charge_percentage = true,
		-- player_unit_ability_extension.lua:369, :1403
		equipped_abilities = true,
		max_ability_resource = true,
		_equipped_abilities = true,
		-- player_unit_ability_extension.lua:391
		ability_type_by_ability_name = true,
		-- player_unit_ability_extension.lua:941
		set_ability_charges = true,
	})

	return ext
end

function M.make_player_action_input_extension(opts)
	opts = opts or {}
	local ext = {
		_action_input_parsers = opts.action_input_parsers or {},
		bot_queue_action_input = opts.bot_queue_action_input or function() end,
	}

	_apply_audited_overrides("make_player_action_input_extension", ext, opts.overrides, {
		bot_queue_action_input = true,
		_action_input_parsers = true,
	})

	return ext
end

function M.make_bot_unit_input(overrides)
	local ext = {
		set_aiming = function() end,
		set_aim_rotation = function() end,
		set_aim_position = function() end,
	}

	_apply_audited_overrides("make_bot_unit_input", ext, overrides, {
		set_aiming = true,
		set_aim_rotation = true,
		set_aim_position = true,
	})

	return ext
end

function M.make_player_input_extension(opts)
	opts = opts or {}
	local bot_unit_input = opts.bot_unit_input or M.make_bot_unit_input()
	local ext = {
		bot_unit_input = function()
			return bot_unit_input
		end,
	}

	_apply_audited_overrides("make_player_input_extension", ext, opts.overrides, {
		bot_unit_input = true,
	})

	return ext
end

function M.make_bot_perception_extension(opts)
	opts = opts or {}
	local enemies = opts.enemies or {}
	local num_enemies = opts.num_enemies
	local ext = {
		enemies_in_proximity = opts.enemies_in_proximity or function()
			return enemies, num_enemies or #enemies
		end,
	}

	_apply_audited_overrides("make_bot_perception_extension", ext, opts.overrides, {
		enemies_in_proximity = true,
	})

	return ext
end

function M.make_bot_behavior_extension(opts)
	opts = opts or {}
	local ext = {
		_brain = opts.brain or opts._brain,
	}

	_apply_audited_overrides("make_bot_behavior_extension", ext, opts.overrides, {
		_brain = true,
	})

	return ext
end

-- MinionBehaviorExtension.running_action returns (action_name, action_data)
-- (minion_behavior_extension.lua:253).
function M.make_minion_behavior_extension(opts)
	opts = opts or {}
	local action_name = opts.running_action_name
	local ext = {
		running_action = function()
			if action_name then
				return action_name, opts.running_action_data or {}
			end

			return nil, nil
		end,
	}

	_apply_audited_overrides("make_minion_behavior_extension", ext, opts.overrides, {
		-- minion_behavior_extension.lua:253
		running_action = true,
	})

	return ext
end

function M.make_interactor_extension(opts)
	opts = opts or {}
	local can_interact = opts.can_interact
	local max_interaction_distance = opts.max_interaction_distance or 2.5
	local ext = {
		can_interact = type(can_interact) == "function" and can_interact or function()
			return can_interact ~= false
		end,
		_max_interaction_distance = function()
			return max_interaction_distance
		end,
	}

	_apply_audited_overrides("make_interactor_extension", ext, opts.overrides, {
		can_interact = true,
		_max_interaction_distance = true,
	})

	return ext
end

function M.make_minion_perception_extension(opts)
	opts = opts or {}
	local has_line_of_sight = opts.has_line_of_sight
	local ext = {
		has_line_of_sight = opts.has_line_of_sight_fn
			or (type(has_line_of_sight) == "function" and has_line_of_sight)
			or function()
				if has_line_of_sight ~= nil then
					return has_line_of_sight
				end
				return true
			end,
	}

	_apply_audited_overrides("make_minion_perception_extension", ext, opts.overrides, {
		has_line_of_sight = true,
	})

	return ext
end

function M.make_script_unit_mock(extension_map)
	return {
		has_extension = function(unit, system_name)
			local exts = extension_map[unit]
			return exts and exts[system_name] or nil
		end,
		extension = function(unit, system_name)
			local exts = extension_map[unit]
			return exts and exts[system_name] or nil
		end,
	}
end

function M.make_smart_tag_extension(tag_ids, overrides)
	tag_ids = tag_ids or {}
	local ext = {
		tag_ids = type(tag_ids) == "function" and tag_ids or function()
			return tag_ids
		end,
	}

	_apply_audited_overrides("make_smart_tag_extension", ext, overrides, {
		tag_ids = true,
	})

	return ext
end

function M.make_coherency_extension(current_radius, overrides)
	local ext = {
		current_radius = function()
			return current_radius
		end,
	}

	_apply_audited_overrides("make_coherency_extension", ext, overrides, {
		current_radius = true,
		-- unit_coherency_extension.lua:59
		num_units_in_coherency = true,
	})

	return ext
end

function M.make_player_talent_extension(opts)
	opts = opts or {}
	local special_rules = opts.special_rules or {}
	local talents = opts.talents
	local ext = {
		has_special_rule = opts.has_special_rule or function(_, rule_name)
			if special_rules[rule_name] ~= nil then
				return special_rules[rule_name]
			end
			return false
		end,
		talents = function()
			return talents
		end,
	}

	_apply_audited_overrides("make_player_talent_extension", ext, opts.overrides, {
		has_special_rule = true,
		talents = true,
	})

	return ext
end

function M.make_player_buff_extension(opts)
	opts = opts or {}
	local stacks = opts.stacks or {}
	local ext = {
		current_stacks = function(_, buff_name)
			return stacks[buff_name] or 0
		end,
	}

	_apply_audited_overrides("make_player_buff_extension", ext, opts.overrides, {
		current_stacks = true,
		-- player_unit_buff_extension.lua:230 (buff_extension_base.lua:472)
		add_externally_controlled_buff = true,
		-- player_unit_buff_extension.lua:342
		remove_externally_controlled_buff = true,
		remove_externally_controlled_buff_with_linger = true,
		_buffs = true,
		-- buff_extension_base.lua:954
		has_keyword = true,
		-- buff_extension_base.lua:988
		stat_buffs = true,
	})

	return ext
end

function M.make_companion_spawner_extension(opts)
	opts = opts or {}
	local companion_units = opts.companion_units
	local should_have = opts.should_have_companion

	local ext = {
		should_have_companion = function()
			if should_have ~= nil then
				return should_have
			end
			return companion_units ~= nil and #companion_units > 0 or false
		end,
		companion_units = function()
			return companion_units
		end,
	}

	_apply_audited_overrides("make_companion_spawner_extension", ext, opts.overrides, {
		should_have_companion = true,
		companion_units = true,
		spawned_unit_lookup = true,
	})

	return ext
end

function M.make_side_system_double(opts)
	opts = opts or {}
	local ext = {
		side_by_unit = opts.side_by_unit or {},
		sides = opts.sides or function()
			return opts.side_list
		end,
		get_side_from_name = opts.get_side_from_name or function()
			return nil
		end,
	}

	_apply_audited_overrides("make_side_system_double", ext, opts.overrides, {
		side_by_unit = true,
		sides = true,
		get_side_from_name = true,
	})

	return ext
end

-- SmartTagSystem manager double; every member is a caller-supplied override.
function M.make_smart_tag_system_double(overrides)
	local ext = {}

	_apply_audited_overrides("make_smart_tag_system_double", ext, overrides, {
		-- smart_tag_system.lua:482
		unit_tag_ids = true,
		-- smart_tag_system.lua:508
		tag_by_id = true,
		-- smart_tag_system.lua:336
		set_contextual_unit_tag = true,
		-- smart_tag_system.lua:363
		trigger_tag_interaction = true,
	})

	return ext
end

function M.make_liquid_area_system_double(opts)
	opts = opts or {}
	local ext = {
		find_liquid_areas_in_position = opts.find_liquid_areas_in_position or function()
			return nil
		end,
		is_position_in_liquid = opts.is_position_in_liquid or function()
			return false
		end,
		is_bots_allowed_to_assist_at_position = opts.is_bots_allowed_to_assist_at_position or function()
			return true
		end,
	}

	_apply_audited_overrides("make_liquid_area_system_double", ext, opts.overrides, {
		find_liquid_areas_in_position = true,
		is_position_in_liquid = true,
		is_bots_allowed_to_assist_at_position = true,
	})

	return ext
end

function M.make_group_system_double(opts)
	opts = opts or {}
	local bot_groups = opts.bot_groups or opts._bot_groups
	local ext = {
		_is_server = opts.is_server ~= nil and opts.is_server or opts._is_server,
		_bot_groups = bot_groups,
		bot_groups_from_sides = opts.bot_groups_from_sides or function(self, sides)
			local groups = self._bot_groups
			if not (groups and sides) then
				return nil
			end

			local result = {}
			for i = 1, #sides do
				result[#result + 1] = groups[sides[i]]
			end

			return result
		end,
	}

	_apply_audited_overrides("make_group_system_double", ext, opts.overrides, {
		_is_server = true,
		_bot_groups = true,
		bot_groups_from_sides = true,
	})

	return ext
end

function M.copy_table(source)
	return _copy_table(source)
end

return M

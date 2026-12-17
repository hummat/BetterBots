-- Shared fixtures for the melee_attack_choice_*_spec files: the module loader, attack metadata,
-- hook installers and scratchpads. saved_script_unit and saved_armor hold the globals each spec
-- restores after every test.
local assert = require("luassert")
local test_helper = require("tests.test_helper")

local function load_module()
	local ok, mod = pcall(dofile, "scripts/mods/BetterBots/melee_attack_choice.lua")
	assert.is_true(ok, "melee_attack_choice.lua should load")
	mod.wire({ special_policies = dofile("scripts/mods/BetterBots/melee_special_policies.lua") })
	return mod
end

local ARMORED = 2
local SUPER_ARMOR = 6
local saved_script_unit = rawget(_G, "ScriptUnit")
local saved_armor = rawget(_G, "Armor")

local function install_player_unit_data_mock(components)
	_G.ScriptUnit = {
		has_extension = function(_, system_name)
			if system_name and system_name ~= "unit_data_system" then
				return nil
			end

			return test_helper.make_player_unit_data_extension(components)
		end,
	}
end

local function attack_meta(opts)
	opts = opts or {}
	return {
		arc = opts.arc or 0,
		penetrating = opts.penetrating or false,
		no_damage = opts.no_damage or false,
		max_range = 2.5,
		action_inputs = opts.action_inputs or {
			{ action_input = "start_attack", timing = 0 },
			{ action_input = "light_attack", timing = 0 },
		},
	}
end

local function install_enter_handler(MeleeAttackChoice)
	local enter_handler
	local stub_mod = {
		hook = function(_, _, method_name, handler)
			if method_name == "enter" then
				enter_handler = handler
			end
		end,
	}

	install_player_unit_data_mock({
		inventory = { wielded_slot = "slot_primary" },
		slot_primary = { special_active = false },
	})

	MeleeAttackChoice.init({
		mod = stub_mod,
		unit_label = tostring,
		debug_log = function() end,
		debug_enabled = function()
			return false
		end,
		fixed_time = function()
			return 13
		end,
		ARMOR_TYPE_ARMORED = ARMORED,
		ARMOR_TYPE_SUPER_ARMOR = SUPER_ARMOR,
	})

	MeleeAttackChoice.install_melee_hooks({})

	return enter_handler
end

local function install_choose_attack_handler(MeleeAttackChoice, target_armor)
	local choose_attack_handler
	local stub_mod = {
		hook = function(_, _, method_name, handler)
			if method_name == "_choose_attack" then
				choose_attack_handler = handler
			end
		end,
	}

	_G.Armor = {
		armor_type = function()
			return target_armor
		end,
	}

	MeleeAttackChoice.init({
		mod = stub_mod,
		unit_label = tostring,
		debug_log = function() end,
		debug_enabled = function()
			return false
		end,
		fixed_time = function()
			return 13
		end,
		ARMOR_TYPE_ARMORED = ARMORED,
		ARMOR_TYPE_SUPER_ARMOR = SUPER_ARMOR,
	})

	MeleeAttackChoice.install_melee_hooks({})

	return choose_attack_handler
end

local function init_defend_suppression(MeleeAttackChoice, target_armor, opts)
	opts = opts or {}
	local debug_logs = {}
	local stub_mod = {
		hook = function() end,
	}

	_G.Armor = {
		armor_type = function()
			return target_armor
		end,
	}

	MeleeAttackChoice.init({
		mod = stub_mod,
		unit_label = tostring,
		debug_log = function(key, fixed_t, message)
			debug_logs[#debug_logs + 1] = {
				key = key,
				fixed_t = fixed_t,
				message = message,
			}
		end,
		debug_enabled = function()
			return opts.debug_enabled == true
		end,
		fixed_time = function()
			return 13
		end,
		ARMOR_TYPE_ARMORED = ARMORED,
		ARMOR_TYPE_SUPER_ARMOR = SUPER_ARMOR,
		is_enabled = opts.is_enabled,
	})

	return debug_logs
end

-- Breed shapes mirror the engine tag tables in
-- settings/breed/breeds/chaos/chaos_poxwalker_breed.lua:59 and
-- settings/breed/breeds/chaos/chaos_ogryn_executor_breed.lua:71.
local POXWALKER_BREED = {
	name = "chaos_poxwalker",
	tags = { horde = true, melee = true, minion = true },
}
local CRUSHER_BREED = {
	name = "chaos_ogryn_executor",
	tags = { elite = true, melee = true, ogryn = true },
}

local function defend_scratchpad(num_attackers, num_nearby, proximity_enemies)
	return {
		num_enemies_in_proximity = num_nearby or num_attackers,
		weapon_template = { name = "ogryn_club_p1_m1" },
		attack_intensity_extension = {
			num_melee_attackers = function()
				return num_attackers
			end,
		},
		perception_extension = test_helper.make_bot_perception_extension({ enemies = proximity_enemies or {} }),
	}
end

-- Mirrors BtBotMeleeAction._is_attacking_me(self, self_unit, enemy_unit)
-- (bt_bot_melee_action.lua:583) with a fixed set of attacking enemy units.
local function attacking_self_node(attacking_units)
	return {
		_is_attacking_me = function(_, _, enemy_unit)
			return attacking_units[enemy_unit] == true
		end,
	}
end

local function install_enemy_breeds(breeds_by_unit)
	local extension_map = {}
	for enemy_unit, breed in pairs(breeds_by_unit) do
		extension_map[enemy_unit] = {
			unit_data_system = test_helper.make_minion_unit_data_extension(breed),
		}
	end
	_G.ScriptUnit = test_helper.make_script_unit_mock(extension_map)
end

local function make_faith_ability_extension(faith, combat_cost, grenade_cost)
	return test_helper.make_player_ability_extension({
		overrides = {
			remaining_ability_resource = function()
				return faith
			end,
			has_enough_ability_resource = function(_, _ability_type, resource_needed)
				return resource_needed <= faith, resource_needed
			end,
			get_ability_resource_cost_per_use = function(_, ability_type)
				return ability_type == "combat_ability" and combat_cost or grenade_cost
			end,
		},
	})
end

local function install_bless_choose_handler(MeleeAttackChoice, ability_extension, debug_logs)
	local choose_attack_handler

	_G.Armor = {
		armor_type = function()
			return 1
		end,
	}
	_G.ScriptUnit = {
		has_extension = function(unit, system_name)
			if unit == "bot_unit" and system_name == "ability_system" then
				return ability_extension
			end
			return nil
		end,
	}

	MeleeAttackChoice.init({
		mod = {
			hook = function(_, _, method_name, handler)
				if method_name == "_choose_attack" then
					choose_attack_handler = handler
				end
			end,
		},
		unit_label = tostring,
		debug_log = function(key, _fixed_t, message)
			debug_logs[#debug_logs + 1] = { key = key, message = message }
		end,
		debug_enabled = function()
			return true
		end,
		fixed_time = function()
			return 13
		end,
		ARMOR_TYPE_ARMORED = ARMORED,
		ARMOR_TYPE_SUPER_ARMOR = SUPER_ARMOR,
		shared_rules = dofile("scripts/mods/BetterBots/shared_rules.lua"),
	})
	MeleeAttackChoice.install_melee_hooks({})

	return choose_attack_handler
end

local function bless_scratchpad(opts)
	return {
		bb_unit = "bot_unit",
		num_enemies_in_proximity = opts.num_enemies or 1,
		weapon_template = {
			name = "combatsword_p4_m1",
			attack_meta_data = {
				light_attack = attack_meta(),
			},
		},
		special_action_meta = {
			action_input = "special_action",
			action_name = "action_special_bless",
			chain_time = 1.225,
			family = "sister_bless",
			ability_resource_cost = 20,
		},
		inventory_slot_component = { special_active = false },
		weapon_extension = {
			action_input_is_currently_valid = function()
				return opts.special_valid ~= false
			end,
		},
	}
end

local function find_log(debug_logs, key_prefix)
	for i = 1, #debug_logs do
		if string.sub(debug_logs[i].key, 1, #key_prefix) == key_prefix then
			return debug_logs[i]
		end
	end
	return nil
end

return {
	test_helper = test_helper,
	load_module = load_module,
	ARMORED = ARMORED,
	SUPER_ARMOR = SUPER_ARMOR,
	saved_script_unit = saved_script_unit,
	saved_armor = saved_armor,
	install_player_unit_data_mock = install_player_unit_data_mock,
	attack_meta = attack_meta,
	install_enter_handler = install_enter_handler,
	install_choose_attack_handler = install_choose_attack_handler,
	init_defend_suppression = init_defend_suppression,
	POXWALKER_BREED = POXWALKER_BREED,
	CRUSHER_BREED = CRUSHER_BREED,
	defend_scratchpad = defend_scratchpad,
	attacking_self_node = attacking_self_node,
	install_enemy_breeds = install_enemy_breeds,
	make_faith_ability_extension = make_faith_ability_extension,
	install_bless_choose_handler = install_bless_choose_handler,
	bless_scratchpad = bless_scratchpad,
	find_log = find_log,
}

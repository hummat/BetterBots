local test_helper = require("tests.test_helper")

local function load_module()
	local ok, mod = pcall(dofile, "scripts/mods/BetterBots/melee_attack_choice.lua")
	assert.is_true(ok, "melee_attack_choice.lua should load")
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

describe("melee_attack_choice", function()
	after_each(function()
		_G.ScriptUnit = saved_script_unit
		_G.Armor = saved_armor
	end)

	it("prefers light attacks into unarmored hordes when heavy only wins on wide-arc bias", function()
		local MeleeAttackChoice = load_module()
		local weapon_meta_data = {
			light_attack = attack_meta({ arc = 0, penetrating = false }),
			heavy_attack = attack_meta({ arc = 2, penetrating = true }),
		}

		local chosen = MeleeAttackChoice.choose_attack_meta_data(weapon_meta_data, 1, 4, ARMORED)

		assert.equals(weapon_meta_data.light_attack, chosen)
	end)

	it("preserves heavy preference against armored targets", function()
		local MeleeAttackChoice = load_module()
		local weapon_meta_data = {
			light_attack = attack_meta({ arc = 0, penetrating = false }),
			heavy_attack = attack_meta({ arc = 2, penetrating = true }),
		}

		local chosen = MeleeAttackChoice.choose_attack_meta_data(weapon_meta_data, ARMORED, 4, ARMORED)

		assert.equals(weapon_meta_data.heavy_attack, chosen)
	end)

	it("treats super-armor targets as armored for attack scoring", function()
		local MeleeAttackChoice = load_module()
		local weapon_meta_data = {
			light_attack = attack_meta({ arc = 0, penetrating = false }),
			heavy_attack = attack_meta({ arc = 2, penetrating = true }),
		}

		local chosen = MeleeAttackChoice.choose_attack_meta_data(weapon_meta_data, SUPER_ARMOR, 1, ARMORED, SUPER_ARMOR)

		assert.equals(weapon_meta_data.heavy_attack, chosen)
	end)

	it("falls back to the vanilla light-only default when attack_meta_data is missing", function()
		local MeleeAttackChoice = load_module()

		local chosen = MeleeAttackChoice.choose_attack_meta_data(nil, 1, 1, ARMORED)

		assert.equals("light_attack", chosen.action_inputs[2].action_input)
	end)

	it("falls back to the vanilla light-only default when attack_meta_data is not a table", function()
		local MeleeAttackChoice = load_module()

		local chosen = MeleeAttackChoice.choose_attack_meta_data("broken", 1, 1, ARMORED)

		assert.equals("light_attack", chosen.action_inputs[2].action_input)
	end)

	it("prefers medium-arc control swings against a small crowd when armor is equal", function()
		local MeleeAttackChoice = load_module()
		local weapon_meta_data = {
			jab_attack = attack_meta({ arc = 0, penetrating = false }),
			control_attack = attack_meta({ arc = 1, penetrating = false }),
		}

		local chosen = MeleeAttackChoice.choose_attack_meta_data(weapon_meta_data, ARMORED, 2, ARMORED)

		assert.equals(weapon_meta_data.control_attack, chosen)
	end)

	it("prefers non-damaging wide control swings only when massively outnumbered", function()
		local MeleeAttackChoice = load_module()
		local weapon_meta_data = {
			light_attack = attack_meta({ arc = 0, penetrating = false, no_damage = true }),
			control_attack = attack_meta({ arc = 2, penetrating = false, no_damage = true }),
		}

		local chosen = MeleeAttackChoice.choose_attack_meta_data(weapon_meta_data, ARMORED, 4, ARMORED)

		assert.equals(weapon_meta_data.control_attack, chosen)
	end)

	it("treats missing attack meta fields as safe defaults", function()
		local MeleeAttackChoice = load_module()
		local weapon_meta_data = {
			light_attack = {
				action_inputs = {
					{ action_input = "start_attack", timing = 0 },
					{ action_input = "light_attack", timing = 0 },
				},
			},
			heavy_attack = attack_meta({ arc = 2, penetrating = true }),
		}

		local chosen = MeleeAttackChoice.choose_attack_meta_data(weapon_meta_data, 1, 4, ARMORED)

		assert.equals(weapon_meta_data.light_attack, chosen)
	end)

	it("backfills chosen attack entries with a safe max_range default", function()
		local MeleeAttackChoice = load_module()
		local weapon_meta_data = {
			light_attack = {
				action_inputs = {
					{ action_input = "start_attack", timing = 0 },
					{ action_input = "light_attack", timing = 0 },
				},
			},
			heavy_attack = attack_meta({ arc = 2, penetrating = true }),
		}

		local chosen = MeleeAttackChoice.choose_attack_meta_data(weapon_meta_data, 1, 4, ARMORED)

		assert.equals(weapon_meta_data.light_attack, chosen)
		assert.equals(2.5, chosen.max_range)
	end)

	it("skips malformed attack entries that cannot drive a bot attack", function()
		local MeleeAttackChoice = load_module()
		local weapon_meta_data = {
			light_attack = {
				max_range = 2.5,
			},
			heavy_attack = attack_meta({ arc = 2, penetrating = true }),
		}

		local chosen = MeleeAttackChoice.choose_attack_meta_data(weapon_meta_data, 1, 4, ARMORED)

		assert.equals(weapon_meta_data.heavy_attack, chosen)
	end)

	it("installs the attack and defend hooks via install_melee_hooks", function()
		local MeleeAttackChoice = load_module()
		local hooked_methods = {}
		local stub_mod = {
			hook = function(_, _, method_name, _handler)
				hooked_methods[#hooked_methods + 1] = method_name
			end,
		}

		_G.Armor = {
			armor_type = function()
				return 1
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
				return 0
			end,
			ARMOR_TYPE_ARMORED = ARMORED,
		})

		MeleeAttackChoice.install_melee_hooks({})

		table.sort(hooked_methods)
		assert.same({ "_choose_attack", "_stop_defend", "_update_start_defend", "enter" }, hooked_methods)
	end)

	it("installs melee hooks only once per shared BtBotMeleeAction table", function()
		local MeleeAttackChoice = load_module()
		local hook_calls = {}
		local stub_mod = {
			hook = function(_, target, method_name)
				hook_calls[#hook_calls + 1] = {
					target = target,
					method = method_name,
				}
			end,
		}
		local BtBotMeleeAction = {}

		MeleeAttackChoice.init({
			mod = stub_mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return 0
			end,
			ARMOR_TYPE_ARMORED = ARMORED,
		})

		MeleeAttackChoice.install_melee_hooks(BtBotMeleeAction)
		MeleeAttackChoice.install_melee_hooks(BtBotMeleeAction)

		-- enter, _choose_attack, _update_start_defend, _stop_defend: once each.
		assert.equals(4, #hook_calls)
	end)

	it("reinstalls melee hooks for a freshly loaded module on the same engine class (#116)", function()
		-- Ctrl+Shift+R: DMF restores every engine method and drops all mod hooks,
		-- then BetterBots re-executes. The engine class table survives, so an
		-- install guard that outlives the module load leaves the bot unhooked.
		local hook_calls = {}
		local stub_mod = {
			hook = function(_, target, method_name)
				hook_calls[#hook_calls + 1] = {
					target = target,
					method = method_name,
				}
			end,
		}
		local BtBotMeleeAction = {}
		local function load_and_install()
			local MeleeAttackChoice = load_module()
			MeleeAttackChoice.init({
				mod = stub_mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 0
				end,
				ARMOR_TYPE_ARMORED = ARMORED,
			})
			MeleeAttackChoice.install_melee_hooks(BtBotMeleeAction)
		end

		load_and_install()
		load_and_install()

		-- Four hooks per load, and the second load installs them again.
		assert.equals(8, #hook_calls)
	end)

	-- Transcribed from ../Darktide-Source-Code/scripts/extension_systems/behavior/
	-- nodes/actions/bot/bt_bot_melee_action.lua:289-318. Scoring every pairs()
	-- entry is what makes string metadata lethal, so the test has to run the real
	-- shape rather than a stub that returns a canned value.
	local function vanilla_choose_attack(_self, target_unit, target_breed, scratchpad)
		local num_enemies = scratchpad.num_enemies_in_proximity
		local outnumbered = num_enemies > 1
		local massively_outnumbered = num_enemies > 3
		local target_armor = _G.Armor.armor_type(target_unit, target_breed)
		local weapon_meta_data = scratchpad.weapon_template.attack_meta_data or {}
		local best_attack_meta_data, best_utility = nil, -math.huge

		for _, attack_meta_data in pairs(weapon_meta_data) do
			local utility = 0

			if outnumbered and attack_meta_data.arc == 1 then
				utility = utility + 1
			elseif attack_meta_data.no_damage and massively_outnumbered and attack_meta_data.arc > 1 then
				utility = utility + 2
			elseif
				not attack_meta_data.no_damage
				and (outnumbered and attack_meta_data.arc > 1 or not outnumbered and attack_meta_data.arc == 0)
			then
				utility = utility + 4
			end

			if target_armor ~= ARMORED or attack_meta_data.penetrating then
				utility = utility + 8
			end

			if best_utility < utility then
				best_attack_meta_data, best_utility = attack_meta_data, utility
			end
		end

		return best_attack_meta_data
	end

	for _, num_enemies in ipairs({ 1, 3 }) do
		it("survives ranged string metadata while disabled with " .. num_enemies .. " enemies nearby (#116)", function()
			-- Vanilla scores unaim_action_name = "action_unzoom" like an attack:
			-- solo it wins and crashes _calculate_melee_range on max_range,
			-- outnumbered it crashes the scoring loop itself on arc > 1.
			local MeleeAttackChoice = load_module()
			local choose_handler
			local stub_mod = {
				hook = function(_, _, method_name, handler)
					if method_name == "_choose_attack" then
						choose_handler = handler
					end
				end,
			}

			_G.Armor = {
				armor_type = function()
					return 1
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
					return 0
				end,
				ARMOR_TYPE_ARMORED = ARMORED,
				is_enabled = function()
					return false
				end,
			})
			MeleeAttackChoice.install_melee_hooks({})

			local light_attack = {
				arc = 0,
				penetrating = false,
				max_range = 2.1,
				action_inputs = { { action_input = "light_attack", timing = 0 } },
			}
			local ranged_meta_data = {
				light_attack = light_attack,
				aim_action_name = "action_zoom",
				aim_fire_action_name = "action_shoot_zoomed",
				fire_action_name = "action_shoot_hip",
				unaim_action_name = "action_unzoom",
			}
			local weapon_template = { attack_meta_data = ranged_meta_data }
			local scratchpad = {
				num_enemies_in_proximity = num_enemies,
				weapon_template = weapon_template,
			}

			local chosen = choose_handler(vanilla_choose_attack, {}, "target_unit", nil, scratchpad)

			assert.equals(light_attack, chosen)
			assert.equals("number", type(chosen.max_range))
			assert.equals(weapon_template, scratchpad.weapon_template)
			assert.equals(ranged_meta_data, weapon_template.attack_meta_data)
		end)
	end

	it(
		"requests vanilla defend suppression for a high-value armored melee commit when the target is not attacking",
		function()
			local MeleeAttackChoice = load_module()
			local debug_logs = init_defend_suppression(MeleeAttackChoice, SUPER_ARMOR, {
				debug_enabled = true,
			})
			install_enemy_breeds({ poxwalker_unit = POXWALKER_BREED })

			local self_node = attacking_self_node({ poxwalker_unit = true })
			local scratchpad = defend_scratchpad(1, 2, { "target_unit", "poxwalker_unit" })

			local suppress = MeleeAttackChoice.should_suppress_defend(
				self_node,
				"bot_unit",
				"target_unit",
				scratchpad,
				CRUSHER_BREED
			)

			assert.is_true(suppress)
			assert.equals(1, #debug_logs)
			assert.matches("melee defend suppressed for attack commit", debug_logs[1].message, 1, true)
		end
	)

	it("does not suppress vanilla defend when a second elite is swinging at the bot", function()
		local MeleeAttackChoice = load_module()
		local debug_logs = init_defend_suppression(MeleeAttackChoice, SUPER_ARMOR, {
			debug_enabled = true,
		})
		install_enemy_breeds({ crusher_b = CRUSHER_BREED })

		local self_node = attacking_self_node({ crusher_b = true })
		local scratchpad = defend_scratchpad(1, 2, { "crusher_a", "crusher_b" })

		local suppress =
			MeleeAttackChoice.should_suppress_defend(self_node, "bot_unit", "crusher_a", scratchpad, CRUSHER_BREED)

		assert.is_false(suppress)
		assert.equals(1, #debug_logs)
		assert.equals("melee_defend_kept_threat:bot_unit", debug_logs[1].key)
		assert.matches("attacker=chaos_ogryn_executor", debug_logs[1].message, 1, true)
	end)

	it("does not suppress vanilla defend when the counted attacker is not in the proximity list", function()
		local MeleeAttackChoice = load_module()
		init_defend_suppression(MeleeAttackChoice, SUPER_ARMOR)
		install_enemy_breeds({})

		local self_node = attacking_self_node({})
		local scratchpad = defend_scratchpad(1, 1, { "target_unit" })

		local suppress =
			MeleeAttackChoice.should_suppress_defend(self_node, "bot_unit", "target_unit", scratchpad, CRUSHER_BREED)

		assert.is_false(suppress)
	end)

	it("does not suppress vanilla defend when the current high-value target is actively attacking the bot", function()
		local MeleeAttackChoice = load_module()
		init_defend_suppression(MeleeAttackChoice, SUPER_ARMOR)

		local self_node = {
			_is_attacking_me = function()
				return true
			end,
		}
		local target_breed = {
			name = "chaos_ogryn_executor",
			tags = { elite = true },
		}

		local suppress = MeleeAttackChoice.should_suppress_defend(
			self_node,
			"bot_unit",
			"target_unit",
			defend_scratchpad(1, 1),
			target_breed
		)

		assert.is_false(suppress)
	end)

	it("does not suppress vanilla defend under horde melee pressure", function()
		local MeleeAttackChoice = load_module()
		init_defend_suppression(MeleeAttackChoice, SUPER_ARMOR)

		local self_node = {
			_is_attacking_me = function()
				return false
			end,
		}
		local target_breed = {
			name = "chaos_ogryn_executor",
			tags = { elite = true },
		}

		local suppress = MeleeAttackChoice.should_suppress_defend(
			self_node,
			"bot_unit",
			"target_unit",
			defend_scratchpad(3, 4),
			target_breed
		)

		assert.is_false(suppress)
	end)

	it("does not suppress vanilla defend when melee improvements are disabled", function()
		local MeleeAttackChoice = load_module()
		init_defend_suppression(MeleeAttackChoice, SUPER_ARMOR, {
			is_enabled = function()
				return false
			end,
		})

		local self_node = {
			_is_attacking_me = function()
				return false
			end,
		}
		local target_breed = {
			name = "chaos_ogryn_executor",
			tags = { elite = true },
		}

		local suppress = MeleeAttackChoice.should_suppress_defend(
			self_node,
			"bot_unit",
			"target_unit",
			defend_scratchpad(1, 1),
			target_breed
		)

		assert.is_false(suppress)
	end)

	it("logs the chosen attack context for unarmored horde targets", function()
		local MeleeAttackChoice = load_module()
		local hook_handler
		local debug_logs = {}
		local stub_mod = {
			hook = function(_, _, _, handler)
				hook_handler = handler
			end,
		}

		_G.Armor = {
			armor_type = function()
				return 1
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
				return true
			end,
			fixed_time = function()
				return 42
			end,
			ARMOR_TYPE_ARMORED = ARMORED,
		})

		MeleeAttackChoice.install_melee_hooks({})

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({ arc = 2, penetrating = true })
		local scratchpad = {
			num_enemies_in_proximity = 4,
			weapon_template = {
				name = "powermaul_shield_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
		}

		local chosen = hook_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", {}, scratchpad)

		assert.equals(light_attack, chosen)
		assert.equals(1, #debug_logs)
		assert.matches("melee choice light_attack vs unarmored target", debug_logs[1].message, 1, true)
	end)

	it("prepends special_action before elite-target attacks for supported powered weapons", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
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
		})

		MeleeAttackChoice.install_melee_hooks({})

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "powersword_2h_p1_m2",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.65,
				family = "powersword_2h",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function(_self, _id, action_input)
					return action_input == "special_action"
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { tags = { elite = true } }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("start_attack", chosen.action_inputs[2].action_input)
		assert.equals(0.65, chosen.action_inputs[2].timing)
		assert.equals("heavy_attack", chosen.action_inputs[3].action_input)
		assert.equals(heavy_attack.max_range, chosen.max_range)
	end)

	it("wraps specials without erroring when init omits fixed_time", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
			end,
		}

		MeleeAttackChoice.init({
			mod = stub_mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			ARMOR_TYPE_ARMORED = ARMORED,
		})

		MeleeAttackChoice.install_melee_hooks({})

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "powersword_2h_p1_m2",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.65,
				family = "powersword_2h",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function(_self, _id, action_input)
					return action_input == "special_action"
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { tags = { elite = true } }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
	end)

	it("resolves powersword_2h specials through enter when the template uses toggle_special", function()
		local MeleeAttackChoice = load_module()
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

		local scratchpad = {
			weapon_template = {
				name = "powersword_2h_p1_m1",
				actions = {
					action_toggle_special = {
						start_input = "special_action",
						kind = "toggle_special",
						allowed_chain_actions = {
							start_attack = {
								chain_time = 0.2,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_toggle_special",
			chain_time = 0.2,
			family = "powersword_2h",
		}, scratchpad.special_action_meta)
	end)

	it("does not arm 1h power swords for solo trash cleanup", function()
		local MeleeAttackChoice = load_module()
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
				return 1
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "powersword_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.3,
				family = "powersword_1h",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", {}, scratchpad)

		assert.equals(light_attack, chosen)
	end)

	it("arms 1h power swords against non-elite pack pressure", function()
		local MeleeAttackChoice = load_module()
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
				return 1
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 3,
			weapon_template = {
				name = "powersword_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.3,
				family = "powersword_1h",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", {}, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("start_attack", chosen.action_inputs[2].action_input)
	end)

	it("does not arm 1h power swords against non-elite hordes", function()
		local MeleeAttackChoice = load_module()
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
				return 1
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 5,
			weapon_template = {
				name = "powersword_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.3,
				family = "powersword_1h",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", {}, scratchpad)

		assert.equals(light_attack, chosen)
	end)

	it("keeps 1h force swords targeted at elite or harder targets", function()
		local MeleeAttackChoice = load_module()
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
				return 1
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 3,
			weapon_template = {
				name = "forcesword_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.3,
				family = "forcesword_1h",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", {}, scratchpad)

		assert.equals(light_attack, chosen)
	end)

	it("requires middle charge before arming 2h force sword specials", function()
		local MeleeAttackChoice = load_module()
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
				return 1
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 5,
			weapon_template = {
				name = "forcesword_2h_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.7,
				family = "forcesword_2h",
			},
			inventory_slot_component = {
				special_active = false,
				num_special_charges = 9,
			},
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", {}, scratchpad)

		assert.equals(light_attack, chosen)
	end)

	it("prepends 2h force sword specials for middle-charge unarmored hordes", function()
		local MeleeAttackChoice = load_module()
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
				return 1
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 5,
			weapon_template = {
				name = "forcesword_2h_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.7,
				family = "forcesword_2h",
			},
			inventory_slot_component = {
				special_active = false,
				num_special_charges = 10,
			},
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", {}, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("start_attack", chosen.action_inputs[2].action_input)
		assert.equals("light_attack", chosen.action_inputs[3].action_input)
	end)

	it("skips the 1h force sword special prelude when its peril cost would cross the warp stop line", function()
		local charge_templates_path = "scripts/settings/equipment/weapon_handling_templates/weapon_charge_templates"
		local saved_charge_templates = package.loaded[charge_templates_path]
		-- weapon_charge_templates.lua:269-274: activating the force sword special pays 0.5 peril
		-- at basic stats (WeaponSpecialWarpChargedAttacks.on_special_activation).
		package.loaded[charge_templates_path] = {
			forcesword_p1_m1_weapon_special_hit = {
				warp_charge_percent = { lerp_basic = 0.5, lerp_perfect = 0 },
			},
		}
		finally(function()
			package.loaded[charge_templates_path] = saved_charge_templates
		end)

		local MeleeAttackChoice = load_module()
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
				return 1
			end,
		}

		local debug_logs = {}
		local function find_skip_log()
			for i = 1, #debug_logs do
				if debug_logs[i].key:find("melee_special_peril_skip:", 1, true) == 1 then
					return debug_logs[i]
				end
			end
			return nil
		end
		MeleeAttackChoice.init({
			mod = stub_mod,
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
			warp_weapon_peril_threshold = function()
				return 0.99
			end,
		})

		MeleeAttackChoice.install_melee_hooks({})

		local warp_charge = { current_percentage = 0.3 }
		_G.ScriptUnit = test_helper.make_script_unit_mock({
			bot_3 = {
				unit_data_system = test_helper.make_player_unit_data_extension({ warp_charge = warp_charge }),
			},
		})

		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			bb_unit = "bot_3",
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "forcesword_p1_m2",
				attack_meta_data = { heavy_attack = heavy_attack },
				actions = {
					action_activate_special = {
						charge_template = "forcesword_p1_m1_weapon_special_hit",
						kind = "activate_special",
						start_input = "special_action",
					},
				},
			},
			special_action_meta = {
				action_input = "special_action",
				action_name = "action_activate_special",
				chain_time = 0.4,
				family = "forcesword_1h",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}
		local executor = { name = "chaos_ogryn_executor", tags = { elite = true } }
		local original = function()
			error("original _choose_attack should not run")
		end

		local chosen = choose_attack_handler(original, nil, "target_unit", executor, scratchpad)
		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.is_nil(find_skip_log())

		-- bot3 (psyker_dome) queued the prelude at 0.70 peril in the 22:38 run: 0.70 + 0.5 saturates.
		warp_charge.current_percentage = 0.7
		chosen = choose_attack_handler(original, nil, "target_unit", executor, scratchpad)

		assert.equals(heavy_attack, chosen)
		local skip_log = find_skip_log()
		assert.is_truthy(skip_log)
		assert.equals("melee_special_peril_skip:bot_3", skip_log.key)
		assert.equals("skipped special_action prelude for bot_3 (peril=70%, cost=50%, stop=99%)", skip_log.message)
	end)

	it("does not prepend 2h force sword specials into armored or high-value targets", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 5,
			weapon_template = {
				name = "forcesword_2h_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.7,
				family = "forcesword_2h",
			},
			inventory_slot_component = {
				special_active = false,
				num_special_charges = 10,
			},
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)

		assert.equals(heavy_attack, chosen)
	end)

	it("widens thunder hammer special use to armored elites", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "thunderhammer_2h_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.45,
				family = "thunderhammer",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { tags = { elite = true } }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("start_attack", chosen.action_inputs[2].action_input)
	end)

	it("skips the special-action prelude when the powered state is already active", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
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
		})

		MeleeAttackChoice.install_melee_hooks({})

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "powersword_2h_p1_m2",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.65,
			},
			inventory_slot_component = { special_active = true },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { tags = { elite = true } }, scratchpad)

		assert.equals(heavy_attack, chosen)
	end)

	it("resolves chainaxe toggle specials during enter and prepends them for elite targets", function()
		local MeleeAttackChoice = load_module()
		local enter_handler
		local choose_attack_handler
		local stub_mod = {
			hook = function(_, _, method_name, handler)
				if method_name == "enter" then
					enter_handler = handler
				elseif method_name == "_choose_attack" then
					choose_attack_handler = handler
				end
			end,
		}
		local slot_component = { special_active = false }

		install_player_unit_data_mock({
			inventory = { wielded_slot = "slot_primary" },
			slot_primary = slot_component,
		})
		_G.Armor = {
			armor_type = function()
				return ARMORED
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "chainaxe_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
				actions = {
					action_toggle_special = {
						start_input = "special_action",
						kind = "toggle_special",
						activation_time = 0.3,
						allowed_chain_actions = {
							start_attack = {
								chain_time = 0.4,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_toggle_special",
			chain_time = 0.4,
			family = "chain",
		}, scratchpad.special_action_meta)

		scratchpad.weapon_extension = {
			action_input_is_currently_valid = function(_self, _id, action_input)
				return action_input == "special_action"
			end,
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { tags = { elite = true } }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("start_attack", chosen.action_inputs[2].action_input)
		assert.equals(0.4, chosen.action_inputs[2].timing)
		assert.equals("heavy_attack", chosen.action_inputs[3].action_input)
	end)

	it("prepends chain specials for super-armor targets and keeps the heavy opener", function()
		local MeleeAttackChoice = load_module()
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
				return SUPER_ARMOR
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "chainsword_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.3,
				family = "chain",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", {}, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("heavy_attack", chosen.action_inputs[3].action_input)
	end)

	it("logs supported special families missing action metadata once", function()
		local MeleeAttackChoice = load_module()
		local enter_handler
		local debug_logs = {}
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
			debug_log = function(key, fixed_t, message)
				debug_logs[#debug_logs + 1] = {
					key = key,
					fixed_t = fixed_t,
					message = message,
				}
			end,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return 13
			end,
			ARMOR_TYPE_ARMORED = ARMORED,
			ARMOR_TYPE_SUPER_ARMOR = SUPER_ARMOR,
		})

		MeleeAttackChoice.install_melee_hooks({})

		local weapon_template = {
			name = "chainaxe_p1_m1",
			actions = {
				action_toggle_special = {
					start_input = "special_action",
					kind = "activate_special",
				},
			},
		}
		local first_scratchpad = { weapon_template = weapon_template }
		local second_scratchpad = { weapon_template = weapon_template }

		enter_handler(function() end, nil, "bot_unit", nil, nil, first_scratchpad, nil, 13)
		enter_handler(function() end, nil, "bot_unit", nil, nil, second_scratchpad, nil, 13)

		assert.is_nil(first_scratchpad.special_action_meta)
		assert.is_nil(second_scratchpad.special_action_meta)
		assert.equals(1, #debug_logs)
		assert.equals("special_action_meta_missing:chainaxe_p1_m1", debug_logs[1].key)
		assert.matches(
			"supported special family missing action metadata %(weapon=chainaxe_p1_m1, family=chain%)",
			debug_logs[1].message
		)
	end)

	it("resolves 2h chainsword specials through action_start_special", function()
		local MeleeAttackChoice = load_module()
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

		local scratchpad = {
			weapon_template = {
				name = "chainsword_2h_p1_m1",
				actions = {
					action_start_special = {
						start_input = "special_action",
						kind = "toggle_special",
						activation_time = 0.3,
						allowed_chain_actions = {
							start_attack = {
								chain_time = 0.65,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_start_special",
			chain_time = 0.65,
			family = "chain",
		}, scratchpad.special_action_meta)
	end)

	it("does not prepend chain specials for specialist-only targets", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "chainsword_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.3,
				family = "chain",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { tags = { special = true } }, scratchpad)

		assert.equals(heavy_attack, chosen)
	end)

	it("does not prepend specials when inventory_slot_component is missing", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "chainsword_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.3,
				family = "chain",
			},
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { tags = { elite = true } }, scratchpad)

		assert.equals(heavy_attack, chosen)
	end)

	it("resolves array start_attack chains to their latest chain time during enter", function()
		-- Transcribed from ../Darktide-Source-Code (1.14.2): ogryn_club_p1_m2.lua:1129-1157 and
		-- powersword_2h_p1_m1.lua:1776-1802. The engine tries array entries in order
		-- (action_handler.lua:851-866); before the fix the fold resolved to its 0.3 s activation_time.
		local cases = {
			{
				weapon_name = "ogryn_club_p1_m2",
				action_name = "action_special_activate",
				activation_time = 0.3,
				start_attack = {
					{ action_name = "action_melee_start_left_special", chain_time = 0.62 },
					{ action_name = "action_melee_start_left", chain_time = 0.62 },
				},
				chain_time = 0.62,
				family = "ogryn_latrine_shovel",
			},
			{
				weapon_name = "powersword_2h_p1_m1",
				action_name = "action_weapon_special_sprint",
				activation_time = 0.45,
				start_attack = {
					{ action_name = "action_melee_start_sprint", chain_time = 0.65 },
					{ action_name = "action_melee_start_left", chain_time = 0.7 },
				},
				chain_time = 0.7,
				family = "powersword_2h",
			},
		}

		for i = 1, #cases do
			local case = cases[i]
			local MeleeAttackChoice = load_module()
			local enter_handler = install_enter_handler(MeleeAttackChoice)
			local scratchpad = {
				weapon_template = {
					name = case.weapon_name,
					actions = {
						[case.action_name] = {
							start_input = "special_action",
							kind = "toggle_special",
							activation_time = case.activation_time,
							allowed_chain_actions = {
								start_attack = case.start_attack,
							},
						},
					},
				},
			}

			enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

			assert.same({
				action_input = "special_action",
				action_name = case.action_name,
				chain_time = case.chain_time,
				family = case.family,
			}, scratchpad.special_action_meta, case.weapon_name)
		end
	end)

	it("prepends latrine shovel specials for high-health targets", function()
		local MeleeAttackChoice = load_module()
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
				return 1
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "ogryn_club_p1_m3",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.62,
				family = "ogryn_latrine_shovel",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "cultist_mutant", tags = { special = true } }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("start_attack", chosen.action_inputs[2].action_input)
		assert.equals("light_attack", chosen.action_inputs[3].action_input)
	end)

	it(
		"uses special plus heavy for armored high-health latrine shovel targets even when generic scoring ties",
		function()
			local MeleeAttackChoice = load_module()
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
					return ARMORED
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

			local light_attack = attack_meta({ arc = 0, penetrating = true })
			local heavy_attack = attack_meta({
				arc = 2,
				penetrating = true,
				action_inputs = {
					{ action_input = "start_attack", timing = 0 },
					{ action_input = "heavy_attack", timing = 0 },
				},
			})
			local scratchpad = {
				num_enemies_in_proximity = 1,
				weapon_template = {
					name = "ogryn_club_p1_m2",
					attack_meta_data = {
						light_attack = light_attack,
						heavy_attack = heavy_attack,
					},
				},
				special_action_meta = {
					action_input = "special_action",
					chain_time = 0.62,
					family = "ogryn_latrine_shovel",
				},
				inventory_slot_component = { special_active = false },
				weapon_extension = {
					action_input_is_currently_valid = function()
						return true
					end,
				},
			}

			local chosen = choose_attack_handler(function()
				error("original _choose_attack should not run")
			end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)

			assert.equals("special_action", chosen.action_inputs[1].action_input)
			assert.equals("start_attack", chosen.action_inputs[2].action_input)
			assert.equals("heavy_attack", chosen.action_inputs[3].action_input)
		end
	)

	it("does not prepend latrine shovel specials for low-health elite unarmored targets", function()
		local MeleeAttackChoice = load_module()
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
				return 1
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "ogryn_club_p1_m3",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.62,
				family = "ogryn_latrine_shovel",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "cultist_gunner", tags = { elite = true } }, scratchpad)

		assert.equals(light_attack, chosen)
	end)

	it("does not prepend latrine shovel specials for specialist-only targets", function()
		local MeleeAttackChoice = load_module()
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
				return 1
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "ogryn_club_p1_m3",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.62,
				family = "ogryn_latrine_shovel",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { tags = { special = true } }, scratchpad)

		assert.equals(light_attack, chosen)
	end)

	it("resolves Ogryn club uppercut specials during enter", function()
		local MeleeAttackChoice = load_module()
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

		local scratchpad = {
			weapon_template = {
				name = "ogryn_club_p1_m1",
				actions = {
					action_special_uppercut = {
						start_input = "special_action",
						kind = "sweep",
						allowed_chain_actions = {
							start_attack = {
								chain_time = 0.45,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_special_uppercut",
			chain_time = 0.45,
			family = "ogryn_club_uppercut",
		}, scratchpad.special_action_meta)
	end)

	it("prepends Ogryn club uppercut specials for armored targets", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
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

		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "ogryn_club_p1_m1",
				attack_meta_data = {
					light_attack = attack_meta({ arc = 0, penetrating = false }),
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.45,
				family = "ogryn_club_uppercut",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("start_attack", chosen.action_inputs[2].action_input)
		assert.equals("heavy_attack", chosen.action_inputs[3].action_input)
	end)

	it("resolves Ogryn club fist specials during enter", function()
		local MeleeAttackChoice = load_module()
		local enter_handler = install_enter_handler(MeleeAttackChoice)
		local scratchpad = {
			weapon_template = {
				name = "ogryn_club_p2_m1",
				actions = {
					action_weapon_special = {
						start_input = "special_action",
						kind = "sweep",
						allowed_chain_actions = {
							start_attack = {
								chain_time = 0.4,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_weapon_special",
			chain_time = 0.4,
			family = "ogryn_club_fist",
		}, scratchpad.special_action_meta)
	end)

	it("resolves Ogryn pickaxe specials during enter", function()
		local MeleeAttackChoice = load_module()
		local enter_handler = install_enter_handler(MeleeAttackChoice)
		local scratchpad = {
			weapon_template = {
				name = "ogryn_pickaxe_2h_p1_m2",
				actions = {
					action_special = {
						start_input = "special_action",
						kind = "sweep",
						allowed_chain_actions = {
							start_attack = {
								chain_time = 0.57,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_special",
			chain_time = 0.57,
			family = "ogryn_pickaxe",
		}, scratchpad.special_action_meta)
	end)

	it("resolves Ogryn combat blade uppercut specials during enter", function()
		local MeleeAttackChoice = load_module()
		local enter_handler = install_enter_handler(MeleeAttackChoice)
		local scratchpad = {
			weapon_template = {
				name = "ogryn_combatblade_p1_m1",
				actions = {
					action_special_uppercut = {
						start_input = "special_action",
						kind = "sweep",
						allowed_chain_actions = {
							start_attack = {
								chain_time = 0.6,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_special_uppercut",
			chain_time = 0.6,
			family = "ogryn_combatblade_uppercut",
		}, scratchpad.special_action_meta)
	end)

	it("prepends remaining Ogryn direct specials for armored targets", function()
		local cases = {
			{
				weapon_name = "ogryn_club_p2_m3",
				family = "ogryn_club_fist",
				chain_time = 0.4,
			},
			{
				weapon_name = "ogryn_pickaxe_2h_p1_m3",
				family = "ogryn_pickaxe",
				chain_time = 0.57,
			},
			{
				weapon_name = "ogryn_combatblade_p1_m2",
				family = "ogryn_combatblade_uppercut",
				chain_time = 0.6,
			},
		}

		for i = 1, #cases do
			local case = cases[i]
			local MeleeAttackChoice = load_module()
			local choose_attack_handler = install_choose_attack_handler(MeleeAttackChoice, ARMORED)
			local heavy_attack = attack_meta({
				arc = 2,
				penetrating = true,
				action_inputs = {
					{ action_input = "start_attack", timing = 0 },
					{ action_input = "heavy_attack", timing = 0 },
				},
			})
			local scratchpad = {
				num_enemies_in_proximity = 1,
				weapon_template = {
					name = case.weapon_name,
					attack_meta_data = {
						light_attack = attack_meta({ arc = 0, penetrating = false }),
						heavy_attack = heavy_attack,
					},
				},
				special_action_meta = {
					action_input = "special_action",
					chain_time = case.chain_time,
					family = case.family,
				},
				inventory_slot_component = { special_active = false },
				weapon_extension = {
					action_input_is_currently_valid = function()
						return true
					end,
				},
			}

			local chosen = choose_attack_handler(function()
				error("original _choose_attack should not run")
			end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)

			assert.equals("special_action", chosen.action_inputs[1].action_input)
			assert.equals("start_attack", chosen.action_inputs[2].action_input)
			assert.equals("heavy_attack", chosen.action_inputs[3].action_input)
		end
	end)

	it("paces Ogryn club fist specials after a queued direct special", function()
		local MeleeAttackChoice = load_module()
		local choose_attack_handler
		local fixed_t = 13
		local debug_logs = {}
		local stub_mod = {
			hook = function(_, _, method_name, handler)
				if method_name == "_choose_attack" then
					choose_attack_handler = handler
				end
			end,
		}

		_G.Armor = {
			armor_type = function()
				return ARMORED
			end,
		}
		install_player_unit_data_mock({
			weapon_action = { template_name = "ogryn_club_p2_m3" },
		})

		MeleeAttackChoice.init({
			mod = stub_mod,
			unit_label = tostring,
			debug_log = function(key, _, message)
				debug_logs[#debug_logs + 1] = {
					key = key,
					message = message,
				}
			end,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return fixed_t
			end,
			ARMOR_TYPE_ARMORED = ARMORED,
			ARMOR_TYPE_SUPER_ARMOR = SUPER_ARMOR,
		})
		MeleeAttackChoice.install_melee_hooks({})

		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			bb_unit = "bot_unit",
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "ogryn_club_p2_m3",
				attack_meta_data = {
					light_attack = attack_meta({ arc = 0, penetrating = false }),
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.4,
				family = "ogryn_club_fist",
				is_direct_attack = true,
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local first_chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)
		assert.equals("special_action", first_chosen.action_inputs[1].action_input)

		MeleeAttackChoice.observe_queued_weapon_action("bot_unit", "special_action")
		fixed_t = 14

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)

		assert.equals(heavy_attack, chosen)
		local paced_log
		for i = 1, #debug_logs do
			if string.find(debug_logs[i].message, "melee direct special paced", 1, true) then
				paced_log = debug_logs[i]
				break
			end
		end
		assert.is_truthy(paced_log)

		fixed_t = 20
		chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
	end)

	it("paces direct sweep specials for power mauls after queue confirmation", function()
		local MeleeAttackChoice = load_module()
		local choose_attack_handler
		local fixed_t = 13
		local stub_mod = {
			hook = function(_, _, method_name, handler)
				if method_name == "_choose_attack" then
					choose_attack_handler = handler
				end
			end,
		}

		_G.Armor = {
			armor_type = function()
				return ARMORED
			end,
		}
		install_player_unit_data_mock({
			weapon_action = { template_name = "powermaul_p1_m1" },
		})

		MeleeAttackChoice.init({
			mod = stub_mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return fixed_t
			end,
			ARMOR_TYPE_ARMORED = ARMORED,
			ARMOR_TYPE_SUPER_ARMOR = SUPER_ARMOR,
		})
		MeleeAttackChoice.install_melee_hooks({})

		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			bb_unit = "bot_unit",
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "powermaul_p1_m1",
				attack_meta_data = {
					light_attack = attack_meta({ arc = 0, penetrating = false }),
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.5,
				family = "powermaul",
				is_direct_attack = true,
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local first_chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)
		assert.equals("special_action", first_chosen.action_inputs[1].action_input)

		MeleeAttackChoice.observe_queued_weapon_action("bot_unit", "special_action")
		fixed_t = 14

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)

		assert.equals(heavy_attack, chosen)
	end)

	it("does not prepend remaining Ogryn direct specials for ordinary unarmored specialists", function()
		local cases = {
			{
				weapon_name = "ogryn_club_p2_m1",
				family = "ogryn_club_fist",
			},
			{
				weapon_name = "ogryn_pickaxe_2h_p1_m1",
				family = "ogryn_pickaxe",
			},
			{
				weapon_name = "ogryn_combatblade_p1_m3",
				family = "ogryn_combatblade_uppercut",
			},
		}

		for i = 1, #cases do
			local case = cases[i]
			local MeleeAttackChoice = load_module()
			local choose_attack_handler = install_choose_attack_handler(MeleeAttackChoice, 1)
			local light_attack = attack_meta({ arc = 0, penetrating = false })
			local scratchpad = {
				num_enemies_in_proximity = 1,
				weapon_template = {
					name = case.weapon_name,
					attack_meta_data = {
						light_attack = light_attack,
						heavy_attack = attack_meta({
							arc = 2,
							penetrating = true,
							action_inputs = {
								{ action_input = "start_attack", timing = 0 },
								{ action_input = "heavy_attack", timing = 0 },
							},
						}),
					},
				},
				special_action_meta = {
					action_input = "special_action",
					chain_time = 0.5,
					family = case.family,
				},
				inventory_slot_component = { special_active = false },
				weapon_extension = {
					action_input_is_currently_valid = function()
						return true
					end,
				},
			}

			local chosen = choose_attack_handler(function()
				error("original _choose_attack should not run")
			end, nil, "target_unit", { name = "cultist_gunner", tags = { special = true } }, scratchpad)

			assert.equals(light_attack, chosen)
		end
	end)

	it("resolves human direct melee specials during enter", function()
		local cases = {
			{
				weapon_name = "combataxe_p1_m2",
				action_name = "action_special_stab",
				chain_time = 1,
				family = "combat_axe_special",
			},
			{
				weapon_name = "combataxe_p2_m1",
				action_name = "action_special_down_right",
				chain_time = 0.5,
				family = "combat_axe_special",
			},
			{
				weapon_name = "combatsword_p2_m1",
				action_name = "action_attack_special",
				chain_time = 0.8,
				family = "combat_sword_special",
			},
			{
				weapon_name = "combatknife_p1_m1",
				action_name = "action_special_jab",
				chain_time = 0.32,
				family = "combat_knife_jab",
			},
		}

		for i = 1, #cases do
			local case = cases[i]
			local MeleeAttackChoice = load_module()
			local enter_handler = install_enter_handler(MeleeAttackChoice)
			local scratchpad = {
				weapon_template = {
					name = case.weapon_name,
					actions = {
						[case.action_name] = {
							start_input = "special_action",
							kind = "sweep",
							allowed_chain_actions = {
								start_attack = {
									chain_time = case.chain_time,
								},
							},
						},
					},
				},
			}

			enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

			assert.same({
				action_input = "special_action",
				action_name = case.action_name,
				chain_time = case.chain_time,
				family = case.family,
			}, scratchpad.special_action_meta)
		end
	end)

	it("does not resolve combat axe mode-switch variants as direct melee specials", function()
		local MeleeAttackChoice = load_module()
		local enter_handler = install_enter_handler(MeleeAttackChoice)
		local scratchpad = {
			weapon_template = {
				name = "combataxe_p3_m2",
				actions = {
					action_special_activate = {
						start_input = "special_action",
						kind = "toggle_special",
						allowed_chain_actions = {
							start_attack = {
								chain_time = 0.3,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.is_nil(scratchpad.special_action_meta)
	end)

	it("prepends human direct melee specials for armored targets", function()
		local cases = {
			{
				weapon_name = "combataxe_p3_m1",
				family = "combat_axe_special",
			},
			{
				weapon_name = "combatsword_p2_m3",
				family = "combat_sword_special",
			},
			{
				weapon_name = "combatknife_p1_m2",
				family = "combat_knife_jab",
			},
		}

		for i = 1, #cases do
			local case = cases[i]
			local MeleeAttackChoice = load_module()
			local choose_attack_handler = install_choose_attack_handler(MeleeAttackChoice, ARMORED)
			local heavy_attack = attack_meta({
				arc = 2,
				penetrating = true,
				action_inputs = {
					{ action_input = "start_attack", timing = 0 },
					{ action_input = "heavy_attack", timing = 0 },
				},
			})
			local scratchpad = {
				num_enemies_in_proximity = 1,
				weapon_template = {
					name = case.weapon_name,
					attack_meta_data = {
						light_attack = attack_meta({ arc = 0, penetrating = false }),
						heavy_attack = heavy_attack,
					},
				},
				special_action_meta = {
					action_input = "special_action",
					chain_time = 0.5,
					family = case.family,
				},
				inventory_slot_component = { special_active = false },
				weapon_extension = {
					action_input_is_currently_valid = function()
						return true
					end,
				},
			}

			local chosen = choose_attack_handler(function()
				error("original _choose_attack should not run")
			end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)

			assert.equals("special_action", chosen.action_inputs[1].action_input)
			assert.equals("start_attack", chosen.action_inputs[2].action_input)
			assert.equals("heavy_attack", chosen.action_inputs[3].action_input)
		end
	end)

	it("does not prepend human direct melee specials for ordinary unarmored specialists", function()
		local cases = {
			{
				weapon_name = "combataxe_p1_m1",
				family = "combat_axe_special",
			},
			{
				weapon_name = "combatsword_p2_m2",
				family = "combat_sword_special",
			},
			{
				weapon_name = "combatknife_p1_m1",
				family = "combat_knife_jab",
			},
		}

		for i = 1, #cases do
			local case = cases[i]
			local MeleeAttackChoice = load_module()
			local choose_attack_handler = install_choose_attack_handler(MeleeAttackChoice, 1)
			local light_attack = attack_meta({ arc = 0, penetrating = false })
			local scratchpad = {
				num_enemies_in_proximity = 1,
				weapon_template = {
					name = case.weapon_name,
					attack_meta_data = {
						light_attack = light_attack,
						heavy_attack = attack_meta({
							arc = 2,
							penetrating = true,
							action_inputs = {
								{ action_input = "start_attack", timing = 0 },
								{ action_input = "heavy_attack", timing = 0 },
							},
						}),
					},
				},
				special_action_meta = {
					action_input = "special_action",
					chain_time = 0.5,
					family = case.family,
				},
				inventory_slot_component = { special_active = false },
				weapon_extension = {
					action_input_is_currently_valid = function()
						return true
					end,
				},
			}

			local chosen = choose_attack_handler(function()
				error("original _choose_attack should not run")
			end, nil, "target_unit", { name = "cultist_gunner", tags = { special = true } }, scratchpad)

			assert.equals(light_attack, chosen)
		end
	end)

	it("resolves human power maul special attacks during enter", function()
		local MeleeAttackChoice = load_module()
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

		local scratchpad = {
			weapon_template = {
				name = "powermaul_p1_m1",
				actions = {
					action_special_action = {
						start_input = "special_action",
						kind = "sweep",
						allowed_chain_actions = {
							start_attack = {
								chain_time = 1,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_special_action",
			chain_time = 1,
			family = "powermaul",
		}, scratchpad.special_action_meta)
	end)

	it("resolves Ogryn power maul activation specials during enter", function()
		local MeleeAttackChoice = load_module()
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
			slot_primary = { special_active = false, num_special_charges = 4 },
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

		local scratchpad = {
			weapon_template = {
				name = "ogryn_powermaul_p1_m1",
				actions = {
					action_weapon_special = {
						start_input = "special_action",
						kind = "activate_special",
						activation_time = 0.75,
						allowed_chain_actions = {
							start_attack = {
								chain_time = 0.85,
							},
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_weapon_special",
			chain_time = 0.85,
			family = "ogryn_powermaul",
		}, scratchpad.special_action_meta)
	end)

	it("does not resolve shield maul block-charge specials as simple attack preludes", function()
		local MeleeAttackChoice = load_module()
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

		local scratchpad = {
			weapon_template = {
				name = "powermaul_shield_p1_m1",
				actions = {
					action_special_start = {
						start_input = "special_action",
						kind = "block_windup",
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, scratchpad, nil, 13)

		assert.is_nil(scratchpad.special_action_meta)
	end)

	it("prepends power maul specials for armored targets", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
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

		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "powermaul_p2_m1",
				attack_meta_data = {
					light_attack = attack_meta({ arc = 0, penetrating = false }),
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.5,
				family = "powermaul",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_executor", tags = { elite = true } }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("start_attack", chosen.action_inputs[2].action_input)
		assert.equals("heavy_attack", chosen.action_inputs[3].action_input)
	end)

	it("does not prepend specials when special_action is currently invalid", function()
		local MeleeAttackChoice = load_module()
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
				return ARMORED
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

		local light_attack = attack_meta({ arc = 0, penetrating = false })
		local heavy_attack = attack_meta({
			arc = 2,
			penetrating = true,
			action_inputs = {
				{ action_input = "start_attack", timing = 0 },
				{ action_input = "heavy_attack", timing = 0 },
			},
		})
		local scratchpad = {
			num_enemies_in_proximity = 1,
			weapon_template = {
				name = "chainsword_p1_m1",
				attack_meta_data = {
					light_attack = light_attack,
					heavy_attack = heavy_attack,
				},
			},
			special_action_meta = {
				action_input = "special_action",
				chain_time = 0.3,
				family = "chain",
			},
			inventory_slot_component = { special_active = false },
			weapon_extension = {
				action_input_is_currently_valid = function()
					return false
				end,
			},
		}

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { tags = { elite = true } }, scratchpad)

		assert.equals(heavy_attack, chosen)
	end)

	it("resolves Sister blesses with their faith cost and first start_attack chain during enter", function()
		local MeleeAttackChoice = load_module()
		local enter_handler = install_enter_handler(MeleeAttackChoice)
		local blade = {
			weapon_template = {
				name = "combatsword_p4_m1",
				actions = {
					action_special_bless = {
						start_input = "special_action",
						kind = "block",
						ability_resource_cost = 20,
						allowed_chain_actions = {
							start_attack = {
								{ action_name = "action_melee_start_5_special", chain_time = 1.225 },
								{ action_name = "action_melee_start_5", chain_time = 1.225 },
							},
						},
					},
				},
			},
		}
		local shield = {
			weapon_template = {
				name = "combatsword_shield_p1_m2",
				actions = {
					action_bless = {
						start_input = "special_action",
						kind = "block",
						ability_resource_cost = 20,
						allowed_chain_actions = {
							start_attack = { action_name = "action_melee_start_2", chain_time = 1.7 },
						},
					},
				},
			},
		}

		enter_handler(function() end, nil, "bot_unit", nil, nil, blade, nil, 13)
		enter_handler(function() end, nil, "bot_unit", nil, nil, shield, nil, 13)

		assert.same({
			action_input = "special_action",
			action_name = "action_special_bless",
			chain_time = 1.225,
			family = "sister_bless",
			ability_resource_cost = 20,
		}, blade.special_action_meta)
		assert.same({
			action_input = "special_action",
			action_name = "action_bless",
			chain_time = 1.7,
			family = "sister_bless",
			ability_resource_cost = 20,
		}, shield.special_action_meta)
	end)

	it("queues the Sister bless when faith stays above the Act of Faith reserve", function()
		local MeleeAttackChoice = load_module()
		local debug_logs = {}
		local choose_attack_handler =
			install_bless_choose_handler(MeleeAttackChoice, make_faith_ability_extension(90, 65, 0), debug_logs)
		local scratchpad = bless_scratchpad({ num_enemies = 1 })

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_gunner", tags = { elite = true } }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
		assert.equals("start_attack", chosen.action_inputs[2].action_input)
		assert.equals(1.225, chosen.action_inputs[2].timing)
		local log = find_log(debug_logs, "melee_bless:sister_bless:bot_unit")
		assert.is_not_nil(log)
		assert.truthy(string.find(log.message, "faith=90, cost=20, reserve=65", 1, true))
	end)

	it("queues the Sister bless for a crowd without a priority target", function()
		local MeleeAttackChoice = load_module()
		local choose_attack_handler =
			install_bless_choose_handler(MeleeAttackChoice, make_faith_ability_extension(100, 65, 0), {})
		local scratchpad = bless_scratchpad({ num_enemies = 3 })

		local chosen = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "chaos_poxwalker", tags = {} }, scratchpad)

		assert.equals("special_action", chosen.action_inputs[1].action_input)
	end)

	it("holds the Sister bless when paying it would dip into the reserve of either slot", function()
		local cases = {
			{ faith = 80, combat_cost = 65, grenade_cost = 0 },
			{ faith = 65, combat_cost = 65, grenade_cost = 0 },
			{ faith = 80, combat_cost = 0, grenade_cost = 65 },
		}

		for i = 1, #cases do
			local case = cases[i]
			local MeleeAttackChoice = load_module()
			local debug_logs = {}
			local choose_attack_handler = install_bless_choose_handler(
				MeleeAttackChoice,
				make_faith_ability_extension(case.faith, case.combat_cost, case.grenade_cost),
				debug_logs
			)
			local scratchpad = bless_scratchpad({ num_enemies = 1 })

			local chosen = choose_attack_handler(function()
				error("original _choose_attack should not run")
			end, nil, "target_unit", { name = "renegade_gunner", tags = { elite = true } }, scratchpad)

			assert.equals("start_attack", chosen.action_inputs[1].action_input)
			assert.is_nil(find_log(debug_logs, "melee_bless:"))
		end
	end)

	it("holds the Sister bless while its buff is up or the fight is a lone trash target", function()
		local MeleeAttackChoice = load_module()
		local choose_attack_handler =
			install_bless_choose_handler(MeleeAttackChoice, make_faith_ability_extension(100, 65, 0), {})
		-- The bless condition rejects special_action while its buff is active
		-- (combatsword_p4_m1.lua:1520-1525), which the engine reports as an invalid input.
		local buffed = bless_scratchpad({ num_enemies = 3, special_valid = false })
		local lone_trash = bless_scratchpad({ num_enemies = 1 })

		local buffed_choice = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "renegade_gunner", tags = { elite = true } }, buffed)
		local trash_choice = choose_attack_handler(function()
			error("original _choose_attack should not run")
		end, nil, "target_unit", { name = "chaos_poxwalker", tags = {} }, lone_trash)

		assert.equals("start_attack", buffed_choice.action_inputs[1].action_input)
		assert.equals("start_attack", trash_choice.action_inputs[1].action_input)
	end)

	-- #81: settings wiring
	it("disables horde light bias when melee_horde_light_bias=0", function()
		local MeleeAttackChoice = load_module()
		MeleeAttackChoice.init({
			mod = nil,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return 0
			end,
			ARMOR_TYPE_ARMORED = ARMORED,
			melee_horde_light_bias = function()
				return 0
			end,
		})

		-- With bias=0, light should NOT get the extra bias in unarmored hordes.
		-- Both light (arc=0) and heavy (arc=2,penetrating) compete on base utility only.
		local weapon_meta_data = {
			light_attack = attack_meta({ arc = 0, penetrating = false }),
			heavy_attack = attack_meta({ arc = 2, penetrating = true }),
		}

		-- With 4 unarmored enemies and bias=0, the heavy's wide arc + penetrating
		-- should beat the light since the light bias is gone.
		local chosen = MeleeAttackChoice.choose_attack_meta_data(weapon_meta_data, 1, 4, ARMORED)
		assert.equals(weapon_meta_data.heavy_attack, chosen)
	end)
end)

describe("melee_attack_choice extended weapon specials (#33)", function()
	local BOT = "bot_unit"
	local TARGET = "target_unit"

	after_each(function()
		_G.ScriptUnit = saved_script_unit
		_G.Armor = saved_armor
	end)

	-- Installs every BtBotMeleeAction hook by name with the given toggles.
	local function install(opts)
		opts = opts or {}
		local MeleeAttackChoice = load_module()
		local hooks = {}
		local debug_logs = {}

		_G.Armor = {
			armor_type = function()
				return opts.target_armor or 1
			end,
		}

		MeleeAttackChoice.init({
			mod = {
				hook = function(_, _, method_name, handler)
					hooks[method_name] = handler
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
			is_extended_specials_enabled = function()
				return opts.extended ~= false
			end,
			is_parry_specials_enabled = function()
				return opts.parry ~= false
			end,
		})
		MeleeAttackChoice.install_melee_hooks({})

		return MeleeAttackChoice, hooks, debug_logs
	end

	local function resolve(hooks, weapon_template)
		install_player_unit_data_mock({
			inventory = { wielded_slot = "slot_primary" },
			slot_primary = { special_active = false },
		})
		local scratchpad = { weapon_template = weapon_template }
		hooks.enter(function() end, nil, BOT, nil, nil, scratchpad, nil, 13)
		return scratchpad
	end

	-- Template fragments copy the start action and its chains from the decompiled templates.
	local SISTER_SWORD = {
		name = "combatsword_p4_m2",
		actions = {
			action_attack_special = {
				start_input = "special_action",
				kind = "sweep",
				allowed_chain_actions = { start_attack = { action_name = "action_melee_start_3", chain_time = 0.45 } },
			},
		},
	}
	local CHAINSWORD_2H_P2 = {
		name = "chainsword_2h_p2_m1",
		actions = {
			action_special_start_1 = {
				start_input = "special_action",
				kind = "windup",
				allowed_chain_actions = {
					light_attack_special = { action_name = "action_special_1", chain_time = 0.8 },
					heavy_attack_special = { action_name = "action_special_1", chain_time = 0.8 },
				},
			},
		},
	}
	local POWERSWORD_P3 = {
		name = "powersword_p3_m1",
		actions = {
			action_melee_start_left_special = {
				start_input = "start_attack_special",
				kind = "windup",
				allowed_chain_actions = {
					light_attack_special = { action_name = "action_light_1_special" },
					heavy_attack_special = { action_name = "action_heavy_1_special", chain_time = 0.8 },
				},
			},
		},
	}
	local MAUL_SHIELD = {
		name = "powermaul_shield_p1_m1",
		actions = {
			action_special_start = {
				start_input = "special_action",
				kind = "block_windup",
				allowed_chain_actions = {
					block = { action_name = "action_block", chain_time = 0.1 },
					special_action_release = { action_name = "action_special_activation", chain_time = 0.4 },
				},
			},
		},
	}
	local SHIVS = {
		name = "dual_shivs_p1_m1",
		actions = {
			action_special_throw = {
				start_input = "special_action",
				kind = "weapon_throw",
				allowed_chain_actions = { block = { action_name = "action_block", chain_time = 0.3 } },
			},
		},
	}
	local SHOVEL = {
		name = "combataxe_p3_m2",
		actions = {
			action_special_activate = {
				start_input = "special_action",
				kind = "toggle_special",
				allowed_chain_actions = {
					start_attack = { action_name = "action_melee_start_left_special", chain_time = 0.5 },
				},
			},
		},
	}
	local MAUL_2H = {
		name = "maul_2h_p1_m1",
		actions = {
			action_special_activation_1 = {
				start_input = "special_action",
				kind = "weapon_shout",
				allowed_chain_actions = { start_attack = { action_name = "action_melee_start_2", chain_time = 0.55 } },
			},
		},
	}

	it("resolves prelude families and replacement sequences from the template chains", function()
		local _, hooks = install()

		local stab = resolve(hooks, SISTER_SWORD).special_action_meta
		assert.equals("sister_sword_stab", stab.family)
		assert.equals(0.45, stab.chain_time)
		assert.is_nil(stab.sequence)

		assert.same({
			{ action_input = "special_action", timing = 0 },
			{ action_input = "light_attack_special", timing = 0.8 },
		}, resolve(hooks, CHAINSWORD_2H_P2).special_action_meta.sequence)

		local moveset = resolve(hooks, POWERSWORD_P3).special_action_meta
		assert.equals("start_attack_special", moveset.action_input)
		assert.same({
			{ action_input = "start_attack_special", timing = 0 },
			{ action_input = "heavy_attack_special", timing = 0.8 },
		}, moveset.sequence)

		assert.same({
			{ action_input = "special_action", timing = 0 },
			{ action_input = "special_action_release", timing = 0.4 },
		}, resolve(hooks, MAUL_SHIELD).special_action_meta.sequence)

		assert.same(
			{ { action_input = "special_action", timing = 0 } },
			resolve(hooks, SHIVS).special_action_meta.sequence
		)
	end)

	it("leaves extended families unresolved while the setting is off", function()
		local _, hooks = install({ extended = false })

		assert.is_nil(resolve(hooks, SISTER_SWORD).special_action_meta)
		assert.is_nil(resolve(hooks, CHAINSWORD_2H_P2).special_action_meta)
		assert.is_nil(resolve(hooks, SHOVEL).special_action_meta)
	end)

	local function choose(hooks, weapon_template, target_breed, opts)
		opts = opts or {}
		local scratchpad = resolve(hooks, weapon_template)
		scratchpad.bb_unit = BOT
		scratchpad.num_enemies_in_proximity = opts.num_enemies or 1
		scratchpad.inventory_slot_component = { special_active = false }
		scratchpad.weapon_template.attack_meta_data = { light_attack = attack_meta() }
		scratchpad.weapon_extension = {
			action_input_is_currently_valid = function(_, _component, action_input)
				return (opts.valid_input or "special_action") == action_input
			end,
		}
		_G.ScriptUnit = test_helper.make_script_unit_mock({})

		return hooks._choose_attack(function() end, nil, TARGET, target_breed, scratchpad), scratchpad
	end

	local function first_inputs(chosen)
		local inputs = {}
		for i = 1, #chosen.action_inputs do
			inputs[i] = chosen.action_inputs[i].action_input
		end
		return inputs
	end

	it("folds the sapper shovel for armor and keeps plain swings for trash", function()
		local _, hooks = install({ target_armor = ARMORED })
		local chosen = choose(hooks, SHOVEL, CRUSHER_BREED)
		assert.same({ "special_action", "start_attack", "light_attack" }, first_inputs(chosen))
		assert.equals(0.5, chosen.action_inputs[2].timing)

		_, hooks = install({ target_armor = 1 })
		chosen = choose(hooks, SHOVEL, POXWALKER_BREED)
		assert.same({ "start_attack", "light_attack" }, first_inputs(chosen))
	end)

	it("shouts with the 2h maul into a crowd but not at a lone monster", function()
		local _, hooks, debug_logs = install()
		local chosen = choose(hooks, MAUL_2H, POXWALKER_BREED, { num_enemies = 4 })
		assert.same({ "special_action", "start_attack", "light_attack" }, first_inputs(chosen))
		assert.is_truthy(find_log(debug_logs, "melee_special_prelude:"))

		_, hooks = install()
		chosen = choose(hooks, MAUL_2H, { name = "chaos_spawn", tags = { monster = true } }, { num_enemies = 1 })
		assert.same({ "start_attack", "light_attack" }, first_inputs(chosen))
	end)

	it("replaces the attack with the shield bash sequence and the shiv throw only for their targets", function()
		local _, hooks = install()
		local chosen = choose(hooks, MAUL_SHIELD, CRUSHER_BREED, { num_enemies = 1 })
		assert.same({ "special_action", "special_action_release" }, first_inputs(chosen))

		_, hooks = install()
		chosen = choose(hooks, SHIVS, { name = "renegade_netgunner", tags = { special = true } })
		assert.same({ "special_action" }, first_inputs(chosen))

		_, hooks = install()
		chosen = choose(hooks, SHIVS, POXWALKER_BREED)
		assert.same({ "start_attack", "light_attack" }, first_inputs(chosen))
	end)

	it("validates the special moveset with start_attack_special, not special_action", function()
		local _, hooks = install({ target_armor = ARMORED })
		local chosen = choose(hooks, POWERSWORD_P3, CRUSHER_BREED, { valid_input = "start_attack_special" })
		assert.same({ "start_attack_special", "heavy_attack_special" }, first_inputs(chosen))

		_, hooks = install({ target_armor = ARMORED })
		chosen = choose(hooks, POWERSWORD_P3, CRUSHER_BREED, { valid_input = "special_action" })
		assert.same({ "start_attack", "light_attack" }, first_inputs(chosen))
	end)

	describe("defense specials", function()
		local PARRY_SWORD = {
			name = "combatsword_p1_m1",
			actions = {
				action_parry_special = {
					start_input = "special_action",
					kind = "block",
					parry_block = true,
					allowed_chain_actions = {
						parry = { action_name = "action_attack_special", chain_time = 0.25 },
						block = { action_name = "action_block", chain_time = 1.25 },
					},
				},
			},
		}
		local SLAB_SHIELD = {
			name = "ogryn_powermaul_slabshield_p1_m1",
			actions = {
				action_weapon_special = {
					start_input = "special_action_hold",
					stop_input = "special_action_release",
					kind = "block",
					block_goes_brrr = true,
				},
			},
		}
		local ATTACKER = "enemy_1"

		local function defend_setup(hooks, weapon_template, attacker_breed, current_action_name)
			local scratchpad = resolve(hooks, weapon_template)
			local queued = {}
			scratchpad.bb_unit = BOT
			scratchpad.perception_extension = test_helper.make_bot_perception_extension({ enemies = { ATTACKER } })
			scratchpad.weapon_extension = {
				action_input_is_currently_valid = function()
					return true
				end,
			}
			scratchpad.action_input_extension = {
				bot_queue_action_input = function(_, component, action_input)
					queued[#queued + 1] = component .. ":" .. action_input
					return #queued
				end,
			}
			_G.ScriptUnit = test_helper.make_script_unit_mock({
				[BOT] = {
					unit_data_system = test_helper.make_player_unit_data_extension({
						weapon_action = { current_action_name = current_action_name or "none" },
					}),
				},
				[ATTACKER] = {
					unit_data_system = test_helper.make_minion_unit_data_extension(attacker_breed),
				},
			})

			return scratchpad, queued
		end

		it("parries an elite swing, then hands back to the normal block when the parry ends", function()
			local _, hooks, debug_logs = install()
			local scratchpad, queued = defend_setup(hooks, PARRY_SWORD, CRUSHER_BREED)
			local vanilla_called = false

			hooks._update_start_defend(function()
				vanilla_called = true
			end, attacking_self_node({ [ATTACKER] = true }), scratchpad, {})

			assert.is_false(vanilla_called)
			assert.same({ "weapon_action:special_action" }, queued)
			assert.equals(1, scratchpad.start_defend_request_id)
			assert.is_truthy(find_log(debug_logs, "melee_defense_special:parry:"))

			-- Vanilla flags the defend once the request is consumed; the riposte keeps it.
			scratchpad.is_defending = true
			_G.ScriptUnit = test_helper.make_script_unit_mock({
				[BOT] = {
					unit_data_system = test_helper.make_player_unit_data_extension({
						weapon_action = { current_action_name = "action_attack_special" },
					}),
				},
			})
			hooks._choose_attack(function() end, nil, TARGET, CRUSHER_BREED, scratchpad)
			assert.is_true(scratchpad.is_defending)

			_G.ScriptUnit = test_helper.make_script_unit_mock({
				[BOT] = {
					unit_data_system = test_helper.make_player_unit_data_extension({
						weapon_action = { current_action_name = "none" },
					}),
				},
			})
			hooks._choose_attack(function() end, nil, TARGET, CRUSHER_BREED, scratchpad)
			assert.is_false(scratchpad.is_defending)
			assert.is_truthy(find_log(debug_logs, "melee_defense_special_end:parry:"))
		end)

		it("keeps the normal block against trash swings and while parry specials are off", function()
			local _, hooks = install()
			local scratchpad, queued = defend_setup(hooks, PARRY_SWORD, POXWALKER_BREED)
			local vanilla_called = false
			hooks._update_start_defend(function()
				vanilla_called = true
			end, attacking_self_node({ [ATTACKER] = true }), scratchpad, {})
			assert.is_true(vanilla_called)
			assert.same({}, queued)

			_, hooks = install({ parry = false })
			scratchpad, queued = defend_setup(hooks, PARRY_SWORD, CRUSHER_BREED)
			vanilla_called = false
			hooks._update_start_defend(function()
				vanilla_called = true
			end, attacking_self_node({ [ATTACKER] = true }), scratchpad, {})
			assert.is_true(vanilla_called)
			assert.same({}, queued)
		end)

		it("braces the slab shield and releases it with its own stop input", function()
			local _, hooks = install()
			local scratchpad, queued = defend_setup(hooks, SLAB_SHIELD, CRUSHER_BREED)

			hooks._update_start_defend(function() end, attacking_self_node({ [ATTACKER] = true }), scratchpad, {})
			assert.same({ "weapon_action:special_action_hold" }, queued)

			local vanilla_stop = false
			hooks._stop_defend(function()
				vanilla_stop = true
			end, nil, scratchpad, { stop_action_input = "block_release" })
			assert.is_false(vanilla_stop)
			assert.same({ "weapon_action:special_action_hold", "weapon_action:special_action_release" }, queued)

			-- With no special running, the stop goes back to vanilla's block_release.
			hooks._stop_defend(function()
				vanilla_stop = true
			end, nil, scratchpad, { stop_action_input = "block_release" })
			assert.is_true(vanilla_stop)
		end)
	end)
end)

-- melee_attack_choice: human direct and power maul specials, the Sister bless and the horde light-bias setting.
-- Fixtures live in melee_attack_choice_helper.lua.
local H = require("tests.melee_attack_choice_helper")
local load_module = H.load_module
local ARMORED = H.ARMORED
local SUPER_ARMOR = H.SUPER_ARMOR
local saved_script_unit = H.saved_script_unit
local saved_armor = H.saved_armor
local install_player_unit_data_mock = H.install_player_unit_data_mock
local attack_meta = H.attack_meta
local install_enter_handler = H.install_enter_handler
local install_choose_attack_handler = H.install_choose_attack_handler
local make_faith_ability_extension = H.make_faith_ability_extension
local install_bless_choose_handler = H.install_bless_choose_handler
local bless_scratchpad = H.bless_scratchpad
local find_log = H.find_log

describe("melee_attack_choice", function()
	after_each(function()
		_G.ScriptUnit = saved_script_unit
		_G.Armor = saved_armor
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

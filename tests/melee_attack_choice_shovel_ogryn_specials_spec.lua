-- melee_attack_choice: latrine shovel and Ogryn direct specials and their pacing.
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

describe("melee_attack_choice", function()
	after_each(function()
		_G.ScriptUnit = saved_script_unit
		_G.Armor = saved_armor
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
end)

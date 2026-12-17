-- melee_attack_choice: special-action preludes for thunder hammers and chain weapons, and
-- special resolution edge cases.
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

describe("melee_attack_choice", function()
	after_each(function()
		_G.ScriptUnit = saved_script_unit
		_G.Armor = saved_armor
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
end)

-- melee_attack_choice: special-action preludes for power swords and force swords.
-- Fixtures live in melee_attack_choice_helper.lua.
local H = require("tests.melee_attack_choice_helper")
local test_helper = H.test_helper
local load_module = H.load_module
local ARMORED = H.ARMORED
local SUPER_ARMOR = H.SUPER_ARMOR
local saved_script_unit = H.saved_script_unit
local saved_armor = H.saved_armor
local install_player_unit_data_mock = H.install_player_unit_data_mock
local attack_meta = H.attack_meta

describe("melee_attack_choice", function()
	after_each(function()
		_G.ScriptUnit = saved_script_unit
		_G.Armor = saved_armor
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
end)

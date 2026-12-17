-- melee_attack_choice: attack scoring, hook installation, vanilla-defend suppression and attack logging.
-- Fixtures live in melee_attack_choice_helper.lua.
local H = require("tests.melee_attack_choice_helper")
local load_module = H.load_module
local ARMORED = H.ARMORED
local SUPER_ARMOR = H.SUPER_ARMOR
local saved_script_unit = H.saved_script_unit
local saved_armor = H.saved_armor
local attack_meta = H.attack_meta
local init_defend_suppression = H.init_defend_suppression
local POXWALKER_BREED = H.POXWALKER_BREED
local CRUSHER_BREED = H.CRUSHER_BREED
local defend_scratchpad = H.defend_scratchpad
local attacking_self_node = H.attacking_self_node
local install_enemy_breeds = H.install_enemy_breeds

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
end)

-- melee_attack_choice: the extended weapon specials (#33) and defense specials.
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
local POXWALKER_BREED = H.POXWALKER_BREED
local CRUSHER_BREED = H.CRUSHER_BREED
local attacking_self_node = H.attacking_self_node
local find_log = H.find_log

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

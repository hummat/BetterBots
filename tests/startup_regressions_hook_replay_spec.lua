-- startup regressions: hook_require replay against already-loaded engine modules and dispatch
-- through extracted modules. Shared helpers live in startup_regressions_helper.lua.
local H = require("tests.startup_regressions_helper")
local read_file = H.read_file
local find_named_call = H.find_named_call
local count_install_calls = H.count_install_calls
local count_warnings = H.count_warnings
local sorted_keys = H.sorted_keys
local count_hooks = H.count_hooks
local make_bootstrap_harness = H.make_bootstrap_harness

describe("startup regressions", function()
	it("registers every hook_require path declared in BetterBots.lua", function()
		local harness = make_bootstrap_harness()
		harness:load()

		assert.same({
			"scripts/extension_systems/ability/actions/action_character_state_change",
			"scripts/extension_systems/ability/player_unit_ability_extension",
			"scripts/extension_systems/behavior/bot_behavior_extension",
			"scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_melee_action",
			"scripts/extension_systems/behavior/nodes/actions/bt_melee_attack_action",
			"scripts/extension_systems/behavior/nodes/bt_random_utility_node",
			"scripts/extension_systems/group/bot_group",
			"scripts/extension_systems/hazard_prop/hazard_prop_extension",
			"scripts/extension_systems/input/bot_unit_input",
			"scripts/extension_systems/interaction/interactor_extension",
			"scripts/extension_systems/perception/bot_perception_extension",
			"scripts/extension_systems/weapon/actions/action_place_predicted_unit",
			"scripts/extension_systems/weapon/actions/action_shoot_projectile",
			"scripts/extension_systems/weapon/actions/action_zealot_channel",
			"scripts/extension_systems/weapon/player_unit_weapon_extension",
			"scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective",
			"scripts/managers/game_mode/game_modes/game_mode_expedition",
			"scripts/managers/game_mode/game_modes/game_mode_survival",
			"scripts/settings/ability/ability_templates/ability_templates",
			"scripts/settings/bot/bot_settings",
			"scripts/settings/equipment/weapon_templates/weapon_templates",
			"scripts/utilities/attack/damage",
		}, sorted_keys(harness.hook_require_callbacks))
	end)

	it("installs melee action hooks when the engine module was already loaded before hook_require", function()
		local melee_action = {
			_choose_attack = function() end,
			enter = function() end,
			_should_defend = function() end,
			_allow_engage = function() end,
			_is_in_engage_range = function() end,
		}
		local harness = make_bootstrap_harness({
			__require_modules = {
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_melee_action"] = melee_action,
			},
		})

		harness:load()
		harness:invoke_hook_require(
			"scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_melee_action",
			melee_action
		)

		assert.equals(2, count_install_calls(harness.install_calls, "MeleeAttackChoice", "install_melee_hooks"))
		assert.equals(2, count_install_calls(harness.install_calls, "Poxburster", "install_melee_hooks"))
		assert.equals(2, count_install_calls(harness.install_calls, "EngagementLeash", "install_melee_hooks"))
	end)

	it("ignores a nil melee action hook target", function()
		local harness = make_bootstrap_harness()

		harness:load()
		harness:invoke_hook_require("scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_melee_action", nil)

		assert.equals(0, count_install_calls(harness.install_calls, "MeleeAttackChoice", "install_melee_hooks"))
		assert.equals(0, count_install_calls(harness.install_calls, "Poxburster", "install_melee_hooks"))
		assert.equals(0, count_install_calls(harness.install_calls, "EngagementLeash", "install_melee_hooks"))
	end)

	it("patches weapon templates when the engine module was already loaded before hook_require", function()
		local weapon_templates = {}
		local harness = make_bootstrap_harness({
			__require_modules = {
				["scripts/settings/equipment/weapon_templates/weapon_templates"] = weapon_templates,
			},
		})

		harness:load()
		harness:invoke_hook_require("scripts/settings/equipment/weapon_templates/weapon_templates", weapon_templates)

		assert.equals(2, count_install_calls(harness.install_calls, "MeleeMetaData", "inject"))
		assert.equals(2, count_install_calls(harness.install_calls, "RangedMetaData", "inject"))
		assert.equals(2, count_install_calls(harness.install_calls, "GrenadeFallback", "prime_weapon_templates"))
	end)

	it("cached weapon-template replay fills melee max_range before bot melee range calculation", function()
		local real_melee_meta_data = dofile("scripts/mods/BetterBots/melee_meta_data.lua")
		local weapon_templates = {
			sword = {
				keywords = { "melee" },
				actions = {
					action_melee_start_left = {
						start_input = "start_attack",
						allowed_chain_actions = {
							light_attack = {
								action_name = "action_left_light",
								chain_time = 0.12,
							},
						},
					},
					action_left_light = {
						damage_profile = {
							cleave_distribution = {
								attack = { 0.5, 1 },
							},
							armor_damage_modifier = {
								attack = {
									[2] = { 0.25, 0.5 },
								},
							},
						},
					},
				},
			},
		}
		local harness = make_bootstrap_harness({
			MeleeMetaData = real_melee_meta_data,
			Settings = {
				is_feature_enabled = function(feature_name)
					return feature_name == "melee_improvements"
				end,
			},
			__require_modules = {
				["scripts/settings/equipment/weapon_templates/weapon_templates"] = weapon_templates,
			},
		})

		harness:load()

		local light_attack = weapon_templates.sword.attack_meta_data.light_attack
		assert.equals(2.5, light_attack.max_range)
		assert.same({
			{ action_input = "start_attack", timing = 0 },
			{ action_input = "light_attack", timing = 0.12 },
		}, light_attack.action_inputs)
	end)

	it("patches ability templates when the engine module was already loaded before hook_require", function()
		local ability_templates = {}
		local harness = make_bootstrap_harness({
			__require_modules = {
				["scripts/settings/ability/ability_templates/ability_templates"] = ability_templates,
			},
		})

		harness:load()
		harness:invoke_hook_require("scripts/settings/ability/ability_templates/ability_templates", ability_templates)

		assert.equals(2, count_install_calls(harness.install_calls, "MetaData", "inject"))
	end)

	it("installs perception hooks when the engine module was already loaded before hook_require", function()
		local perception_ext = {
			_update_target_enemy = function() end,
		}
		local harness = make_bootstrap_harness({
			__require_modules = {
				["scripts/extension_systems/perception/bot_perception_extension"] = perception_ext,
			},
		})

		harness:load()

		assert.equals(1, #harness.hook_registrations)
		assert.equals(perception_ext, harness.hook_registrations[1].target)
		assert.equals("_update_target_enemy", harness.hook_registrations[1].method)
	end)

	it("warns and rethrows cached hook_require_now installer failures", function()
		local weapon_templates = {}
		local harness = make_bootstrap_harness({
			MeleeMetaData = {
				inject = function()
					error("synthetic melee installer failure")
				end,
			},
			__require_modules = {
				["scripts/settings/equipment/weapon_templates/weapon_templates"] = weapon_templates,
			},
		})

		local ok, err = pcall(function()
			harness:load()
		end)

		assert.is_false(ok)
		assert.truthy(tostring(err):find("synthetic melee installer failure", 1, true))
		assert.equals(1, count_warnings(harness.warnings, "hook_require_now installer failed"))
	end)

	it("rejects non-table cached hook_require_now targets before callback dispatch", function()
		local harness = make_bootstrap_harness({
			__require_modules = {
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_melee_action"] = true,
			},
		})

		local ok, err = pcall(function()
			harness:load()
		end)

		assert.is_false(ok)
		assert.truthy(tostring(err):find("cached module is boolean", 1, true))
		assert.equals(1, count_warnings(harness.warnings, "cached module is boolean"))
	end)

	it("dispatches consume_ability_usage_cost through ChargeTracker.handle", function()
		local harness = make_bootstrap_harness()
		harness:load()

		local handled = {}
		harness.modules.ChargeTracker.handle = function(self, ability_type, optional_usage_cost_override)
			handled[#handled + 1] = {
				self = self,
				ability_type = ability_type,
				charges = optional_usage_cost_override,
			}
		end

		local ability_ext = {
			consume_ability_usage_cost = function(_self, ability_type, optional_usage_cost_override)
				return "orig", ability_type, optional_usage_cost_override
			end,
		}

		harness:invoke_hook_require("scripts/extension_systems/ability/player_unit_ability_extension", ability_ext)
		local tag, ability_type, charges = ability_ext:consume_ability_usage_cost("combat_ability", 2)

		assert.equals("orig", tag)
		assert.equals("combat_ability", ability_type)
		assert.equals(2, charges)
		assert.equals(1, #handled)
		assert.same(ability_ext, handled[1].self)
		assert.equals("combat_ability", handled[1].ability_type)
		assert.equals(2, handled[1].charges)
	end)

	it("dispatches ActionShootProjectile._set_current_ammo through ChargeTracker", function()
		local harness = make_bootstrap_harness()
		harness:load()

		local forwarded = {}
		harness.modules.ChargeTracker.handle_grenade_weapon_ammo = function(func, self, ammo, t, fire_config)
			forwarded[#forwarded + 1] = { self = self, ammo = ammo, t = t }
			return func(self, ammo, t, fire_config)
		end

		local action = {
			_set_current_ammo = function(_self, ammo, t)
				return "orig-ammo", ammo, t
			end,
		}

		harness:invoke_hook_require("scripts/extension_systems/weapon/actions/action_shoot_projectile", action)
		local tag, ammo, t = action:_set_current_ammo(1, 7, {})

		assert.equals("orig-ammo", tag)
		assert.equals(1, ammo)
		assert.equals(7, t)
		assert.equals(1, #forwarded)
		assert.same(action, forwarded[1].self)
	end)

	it("dispatches ActionCharacterStateChange.finish through ItemFallback", function()
		local harness = make_bootstrap_harness()
		harness:load()

		local forwarded = {}
		harness.modules.ItemFallback.on_state_change_finish = function(func, self, reason, data, t, time_in_action)
			forwarded[#forwarded + 1] = {
				self = self,
				reason = reason,
				t = t,
				time_in_action = time_in_action,
			}
			return func(self, reason, data, t, time_in_action)
		end

		local action = {
			finish = function(_self, reason, _data, t, time_in_action)
				return "orig-finish", reason, t, time_in_action
			end,
		}

		harness:invoke_hook_require("scripts/extension_systems/ability/actions/action_character_state_change", action)
		local tag, reason, t, time_in_action = action:finish("interrupted", {}, 12, 0.1)

		assert.equals("orig-finish", tag)
		assert.equals("interrupted", reason)
		assert.equals(12, t)
		assert.equals(0.1, time_in_action)
		assert.equals(1, #forwarded)
		assert.same(action, forwarded[1].self)
		assert.equals("interrupted", forwarded[1].reason)
		assert.equals(12, forwarded[1].t)
		assert.equals(0.1, forwarded[1].time_in_action)
	end)

	it("defers grenade fallback after a template combat ability was queued", function()
		local harness = make_bootstrap_harness()
		harness:load()

		local ability_init = find_named_call(harness.init_calls, "AbilityQueue")
		local grenade_wire = find_named_call(harness.wire_calls, "GrenadeFallback")
		local fallback_state_by_unit = ability_init.deps.fallback_state_by_unit
		fallback_state_by_unit.bot_unit = { active = true }

		-- The active branch names the equipped ability through ScriptUnit.
		local saved_script_unit = rawget(_G, "ScriptUnit")
		rawset(_G, "ScriptUnit", {
			has_extension = function()
				return nil
			end,
		})
		local active, ability_name = grenade_wire.refs.is_combat_ability_active("bot_unit")
		rawset(_G, "ScriptUnit", saved_script_unit)

		assert.is_true(active)
		assert.equals("unknown", ability_name)
	end)

	it("defers grenade fallback while an item ability waits for its wield", function()
		-- The item lock only engages once slot_combat_ability is wielded; a grenade started in
		-- the wield gap blocks the relic's slot switch and times the relic attempt out.
		local harness = make_bootstrap_harness()
		harness:load()

		local ability_init = find_named_call(harness.init_calls, "AbilityQueue")
		local grenade_wire = find_named_call(harness.wire_calls, "GrenadeFallback")
		ability_init.deps.fallback_state_by_unit.bot_unit = {
			item_stage = "waiting_wield",
			item_ability_name = "zealot_relic",
		}

		local active, ability_name = grenade_wire.refs.is_combat_ability_active("bot_unit")

		assert.is_true(active)
		assert.equals("zealot_relic", ability_name)
	end)

	it("installs behavior hooks once and dispatches update/init through extracted modules", function()
		local harness = make_bootstrap_harness()
		harness:load()

		local dispatched = { update = 0, inject = 0 }
		harness.modules.UpdateDispatcher.dispatch = function(self, unit)
			dispatched.update = dispatched.update + 1
			dispatched.last_self = self
			dispatched.last_unit = unit
		end
		harness.modules.GestaltInjector.inject = function(gestalts_or_nil, unit)
			dispatched.inject = dispatched.inject + 1
			dispatched.inject_unit = unit
			return gestalts_or_nil or { ranged = "killshot" }, true
		end

		local behavior_ext = {
			update = function() end,
			_init_blackboard_components = function(_self, _blackboard, _physics_world, gestalts_or_nil)
				return gestalts_or_nil
			end,
			_verify_target_ally_aid_destination = function() end,
			_refresh_destination = function() end,
		}

		harness:invoke_hook_require("scripts/extension_systems/behavior/bot_behavior_extension", behavior_ext)
		harness:invoke_hook_require("scripts/extension_systems/behavior/bot_behavior_extension", behavior_ext)

		assert.equals(1, count_hooks(harness.hook_registrations, behavior_ext, "_refresh_destination", "hook_safe"))
		assert.equals(
			1,
			count_hooks(harness.hook_registrations, behavior_ext, "_verify_target_ally_aid_destination", "hook_safe")
		)
		assert.equals(1, count_hooks(harness.hook_registrations, behavior_ext, "_init_blackboard_components", "hook"))
		assert.equals(1, count_hooks(harness.hook_registrations, behavior_ext, "update", "hook_safe"))

		behavior_ext._unit = "bot_unit_1"
		behavior_ext:update("bot_unit_1")
		local gestalts = behavior_ext:_init_blackboard_components({}, nil, nil)

		assert.equals(1, dispatched.update)
		assert.same(behavior_ext, dispatched.last_self)
		assert.equals("bot_unit_1", dispatched.last_unit)
		assert.equals(1, dispatched.inject)
		assert.equals("bot_unit_1", dispatched.inject_unit)
		assert.equals("killshot", gestalts.ranged)
	end)

	it("times hooks and engine wraps without the engine functions they call", function()
		local real_clock = os.clock
		local now = 0
		local function spend(us)
			now = now + us * 1e-6
		end
		local function us(value)
			return math.floor(value + 0.5)
		end
		os.clock = function() -- luacheck: ignore 122
			return now
		end

		local ok, err = pcall(function()
			local harness = make_bootstrap_harness({ __settings = { enable_perf_timing = true } })
			harness:load()
			local Perf = harness.modules.Perf
			Perf.enter_run()
			harness.modules.UpdateDispatcher.dispatch = function()
				spend(40)
			end
			harness.modules.GestaltInjector.inject = function(gestalts_or_nil)
				spend(7)
				return gestalts_or_nil, false
			end

			local behavior_ext = {
				__class_name = "BotBehaviorExtension",
				update = function()
					spend(500)
				end,
				_init_blackboard_components = function()
					spend(300)
				end,
				_verify_target_ally_aid_destination = function() end,
				_refresh_destination = function() end,
			}
			harness:invoke_hook_require("scripts/extension_systems/behavior/bot_behavior_extension", behavior_ext)
			behavior_ext:update("bot_unit_1")
			behavior_ext:_init_blackboard_components({}, nil, nil)

			local wrap_engine_field
			for _, call in ipairs(harness.init_calls) do
				wrap_engine_field = wrap_engine_field or call.deps and call.deps.wrap_engine_field
			end
			local engine_table = {
				apply = function(value)
					spend(200)
					return value
				end,
			}
			wrap_engine_field(engine_table, "apply", function(original)
				return function(value)
					spend(3)
					return original(value)
				end
			end)
			assert.equals("x", engine_table.apply("x"))

			local tags = Perf.report_and_reset().tags
			assert.equals(40, us(tags["BetterBots:BotBehaviorExtension.update"].total_us), "hook_safe handler")
			assert.equals(
				7,
				us(tags["BetterBots:BotBehaviorExtension._init_blackboard_components"].total_us),
				"hook handler without the engine function"
			)
			assert.equals(
				3,
				us(tags["startup_regressions_hook_replay_spec:apply"].total_us),
				"engine wrap without its original, tagged with the installer's file"
			)
		end)
		os.clock = real_clock -- luacheck: ignore 122
		assert(ok, err)
	end)

	it("registers a single hook on BotBehaviorExtension._refresh_destination from BetterBots.lua", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")
		local count = 0
		for _ in source:gmatch('"_refresh_destination"') do
			count = count + 1
		end

		assert.equals(1, count)
	end)

	it("registers a single hook on BotPerceptionExtension._update_target_enemy from BetterBots.lua", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")
		local count = 0
		for _ in source:gmatch('"_update_target_enemy"') do
			count = count + 1
		end

		assert.equals(1, count)
	end)

	it("reinstalls the _update_target_enemy hook after a hot reload (file re-execution)", function()
		-- Simulates Ctrl+Shift+R: DMF's hooks_unload restores every engine method
		-- and drops all mod hooks, then BetterBots.lua re-executes while the
		-- BotPerceptionExtension class table survives. The install guard must die
		-- with the load, otherwise the bot runs unhooked vanilla code (#116).
		local perception_ext = { _update_target_enemy = function() end }

		local harness1 = make_bootstrap_harness()
		harness1:load()
		harness1:invoke_hook_require("scripts/extension_systems/perception/bot_perception_extension", perception_ext)

		local harness2 = make_bootstrap_harness()
		harness2:load()
		harness2:invoke_hook_require("scripts/extension_systems/perception/bot_perception_extension", perception_ext)

		assert.equals(1, count_hooks(harness1.hook_registrations, perception_ext, "_update_target_enemy", "hook"))
		assert.equals(1, count_hooks(harness2.hook_registrations, perception_ext, "_update_target_enemy", "hook"))
	end)
end)

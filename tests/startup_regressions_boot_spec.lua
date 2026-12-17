-- startup regressions: log formatting, fixed_time safety, module loading and boot wiring. Shared
-- helpers live in startup_regressions_helper.lua.
local H = require("tests.startup_regressions_helper")
local test_helper = H.test_helper
local Localization = H.Localization
local has_bare_percent = H.has_bare_percent
local read_bootstrap_surface = H.read_bootstrap_surface
local assert_module_loaded = H.assert_module_loaded
local find_named_call = H.find_named_call
local find_install_call = H.find_install_call
local find_echo = H.find_echo
local count_echoes = H.count_echoes
local make_bootstrap_harness = H.make_bootstrap_harness

describe("startup regressions", function()
	it("escapes percent signs in localized setting labels", function()
		for key, entry in pairs(Localization) do
			local english = entry and entry.en

			if type(english) == "string" then
				assert.is_false(
					has_bare_percent(english),
					string.format("localization key %s contains bare %% in %q", key, english)
				)
			end
		end
	end)

	it("loads log_levels through mod io without a double .lua suffix", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('mod:io_dofile%("BetterBots/scripts/mods/BetterBots/log_levels"%)', 1))
	end)

	it("keeps fixed_time bootstrap-safe before extension managers exist", function()
		local fixed_time_seen
		local harness = make_bootstrap_harness({
			__fixed_frame = {
				get_latest_fixed_time = function()
					error("fixed_frame unavailable during bootstrap")
				end,
			},
			PocketablePickup = {
				init = function(deps)
					fixed_time_seen = deps.fixed_time()
				end,
			},
		})

		harness:load()

		assert.equals(0, fixed_time_seen)
	end)

	it("keeps fixed_time bootstrap-safe when the extension manager lacks latest_fixed_t", function()
		local fixed_frame_calls = 0
		local fixed_time_seen
		local harness = make_bootstrap_harness({
			__managers = {
				state = {
					extension = {},
				},
			},
			__fixed_frame = {
				get_latest_fixed_time = function()
					fixed_frame_calls = fixed_frame_calls + 1
					error("FixedFrame should not be touched without latest_fixed_t")
				end,
			},
			PocketablePickup = {
				init = function(deps)
					fixed_time_seen = deps.fixed_time()
				end,
			},
		})

		harness:load()

		assert.equals(0, fixed_time_seen)
		assert.equals(0, fixed_frame_calls)
	end)

	it("calls FixedFrame when the extension manager exposes latest_fixed_t", function()
		local fixed_frame_calls = 0
		local fixed_time_seen
		local harness = make_bootstrap_harness({
			__managers = {
				state = {
					extension = {
						latest_fixed_t = 123.45,
					},
				},
			},
			__fixed_frame = {
				get_latest_fixed_time = function()
					fixed_frame_calls = fixed_frame_calls + 1
					return 123.45
				end,
			},
			PocketablePickup = {
				init = function(deps)
					fixed_time_seen = deps.fixed_time()
				end,
			},
		})

		harness:load()

		assert.equals(123.45, fixed_time_seen)
		assert.equals(1, fixed_frame_calls)
	end)

	it("emits a one-shot debug breadcrumb when fixed_time is unavailable during bootstrap", function()
		local harness = make_bootstrap_harness({
			__settings = {
				enable_debug_logs = 2,
			},
			LogLevels = {
				resolve_setting = function(value)
					return value
				end,
				should_log = function(_current, _level)
					return true
				end,
				level_name = function()
					return "debug"
				end,
			},
			PocketablePickup = {
				init = function(deps)
					deps.fixed_time()
					deps.fixed_time()
				end,
			},
		})

		harness:load()

		local breadcrumb = find_echo(harness.echoes, "fixed_time unavailable during bootstrap")
		assert.is_not_nil(breadcrumb)
		assert.equals(1, count_echoes(harness.echoes, "fixed_time unavailable during bootstrap"))
	end)

	it("keeps percent signs in computed messages that DMF logging formats", function()
		local module_deps
		local harness = make_bootstrap_harness({
			__settings = {
				enable_debug_logs = 2,
			},
			LogLevels = {
				resolve_setting = function(value)
					return value
				end,
				should_log = function(_current, _level)
					return true
				end,
				level_name = function()
					return "debug"
				end,
			},
			PocketablePickup = {
				init = function(deps)
					module_deps = deps
				end,
			},
		})

		local mod = harness:load()
		mod:echo("BetterBots: scenario wounded_ally_stim wounded bot2 to 40% health")
		mod:warning("BetterBots: skipped custom bot profile 100%_mine")
		module_deps.debug_log("percent", 0, "bot_health=75%, threshold=90%")

		assert.same({}, harness.format_errors)
		assert.is_not_nil(find_echo(harness.echoes, "wounded bot2 to 40% health"))
		assert.is_not_nil(find_echo(harness.echoes, "BetterBots DEBUG: bot_health=75%, threshold=90%"))
		assert.equals("BetterBots: skipped custom bot profile 100%_mine", harness.warnings[#harness.warnings])
	end)

	it("loads shared helper modules through mod io", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('mod:io_dofile%("BetterBots/scripts/mods/BetterBots/shared_rules"%)', 1))
		assert.is_truthy(source:find('mod:io_dofile%("BetterBots/scripts/mods/BetterBots/bot_targeting"%)', 1))
	end)

	it("loads split heuristics modules through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "heuristics_context")
		assert_module_loaded(source, "heuristics_veteran")
		assert_module_loaded(source, "heuristics_zealot")
		assert_module_loaded(source, "heuristics_psyker")
		assert_module_loaded(source, "heuristics_ogryn")
		assert_module_loaded(source, "heuristics_arbites")
		assert_module_loaded(source, "heuristics_hive_scum")
		assert_module_loaded(source, "heuristics_skitarii")
		assert_module_loaded(source, "heuristics_sisters")
		assert_module_loaded(source, "heuristics_grenade")
	end)

	it("loads smart_targeting through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "smart_targeting")
	end)

	it("loads animation_guard through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "animation_guard")
	end)

	it("loads airlock_guard through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "airlock_guard")
	end)

	it("loads melee_attack_choice through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "melee_attack_choice")
	end)

	it("loads revive_ability through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "revive_ability")
	end)

	it("loads sustained_fire through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "sustained_fire")
	end)

	it("loads mule_pickup through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "mule_pickup")
	end)

	it("loads pocketable_pickup through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "pocketable_pickup")
	end)

	it("loads com_wheel_response through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "com_wheel_response")
	end)

	it("loads companion_tag through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "companion_tag")
	end)

	it("loads charge_nav_validation through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "charge_nav_validation")
	end)

	it("loads bot_compensation through mod io", function()
		local source = read_bootstrap_surface()

		assert_module_loaded(source, "bot_compensation")
	end)

	it("initializes and registers extracted runtime modules", function()
		local source = read_bootstrap_surface()

		assert.is_truthy(source:find("AnimationGuard%.init%(", 1))
		assert.is_truthy(source:find("AnimationGuard%.register_hooks%(", 1))
		assert.is_truthy(source:find("AirlockGuard%.init%(", 1))
		assert.is_truthy(source:find("AirlockGuard%.register_hooks%(", 1))
		assert.is_truthy(source:find("SmartTargeting%.init%(", 1))
		assert.is_truthy(source:find("SmartTargeting%.register_hooks%(", 1))
		assert.is_truthy(source:find("MeleeAttackChoice%.init%(", 1))
		assert.is_truthy(source:find("MeleeAttackChoice%.register_hooks%(", 1))
		assert.is_truthy(source:find("ReviveAbility%.init%(", 1))
		assert.is_truthy(source:find("ReviveAbility%.register_hooks%(", 1))
		assert.is_truthy(source:find("SustainedFire%.init%(", 1))
		assert.is_truthy(source:find('mod:hook_require_now%("scripts/extension_systems/input/bot_unit_input"', 1))
		assert.is_truthy(source:find("SustainedFire%.install_bot_unit_input_hooks%(", 1))
		assert.is_truthy(source:find("Sprint%.install_bot_unit_input_hooks%(", 1))
		assert.is_truthy(source:find('mod:hook_require_now%("scripts/extension_systems/group/bot_group"', 1))
		assert.is_truthy(source:find("HazardAvoidance%.install_bot_group_hooks%(", 1))
		assert.is_truthy(
			source:find('mod:hook_require_now%("scripts/extension_systems/hazard_prop/hazard_prop_extension"', 1)
		)
		assert.is_truthy(source:find("HealingDeferral%.install_bot_group_hooks%(", 1))
		assert.is_truthy(source:find("MulePickup%.install_bot_group_hooks%(", 1))
		assert.is_truthy(source:find("MulePickup%.init%(", 1))
		assert.is_truthy(source:find("MulePickup%.register_hooks%(", 1))
		assert.is_truthy(source:find("ComWheelResponse%.init%(", 1))
		assert.is_truthy(source:find("ComWheelResponse%.register_hooks%(", 1))
		assert.is_truthy(source:find("SmartTagOrders%.init%(", 1))
		assert.is_truthy(source:find("SmartTagOrders%.register_hooks%(", 1))
		assert.is_truthy(source:find("BotCompensation%.init%(", 1))
		assert.is_truthy(source:find("BotCompensation%.register_hooks%(", 1))
		assert.is_truthy(source:find("ChargeTracker%.init%(", 1))
		assert.is_truthy(source:find("ChargeTracker%.handle%(", 1))
		assert.is_truthy(source:find("GestaltInjector%.init%(", 1))
		assert.is_truthy(source:find("GestaltInjector%.inject%(", 1))
		assert.is_truthy(source:find("UpdateDispatcher%.init%(", 1))
		assert.is_truthy(source:find("UpdateDispatcher%.dispatch%(", 1))
		assert.is_truthy(source:find("CompanionTag%.init%(", 1))
	end)

	it("boots BetterBots.lua against fake mod and asserts runtime wiring", function()
		local harness = make_bootstrap_harness()
		local mod = harness:load()

		assert.is_truthy(mod)
		assert.is_truthy(find_named_call(harness.init_calls, "Settings"))
		assert.is_truthy(find_named_call(harness.init_calls, "AbilityQueue"))
		assert.is_truthy(find_named_call(harness.wire_calls, "ItemFallback"))
		assert.is_truthy(find_named_call(harness.register_calls, "WeaponAction"))

		local item_wire = find_named_call(harness.wire_calls, "ItemFallback")
		assert.equals(harness.modules.Heuristics.build_context, item_wire.refs.build_context)
		assert.equals(harness.modules.Settings.is_item_ability_enabled, item_wire.refs.is_item_ability_enabled)

		local debug_wire = find_named_call(harness.wire_calls, "Debug")
		assert.equals(harness.modules.Heuristics.build_context, debug_wire.refs.build_context)
		assert.equals(harness.modules.Heuristics.resolve_decision, debug_wire.refs.resolve_decision)
		assert.equals(harness.modules.ItemFallback.can_use_item_fallback, debug_wire.refs.can_use_item_fallback)

		local condition_wire = find_named_call(harness.wire_calls, "ConditionPatch")
		assert.equals(harness.modules.Debug, condition_wire.refs.Debug)
		assert.equals(harness.modules.Settings.bot_ranged_ammo_threshold, condition_wire.refs.bot_ranged_ammo_threshold)

		local ability_wire = find_named_call(harness.wire_calls, "AbilityQueue")
		assert.equals(harness.modules.ItemFallback, ability_wire.refs.ItemFallback)
		assert.equals(harness.modules.EngagementLeash, ability_wire.refs.EngagementLeash)
		assert.equals(harness.modules.ChargeNavValidation, ability_wire.refs.ChargeNavValidation)
		assert.equals(harness.modules.CombatAbilityIdentity, ability_wire.refs.CombatAbilityIdentity)
		assert.equals(harness.modules.HumanLikeness, ability_wire.refs.HumanLikeness)

		local smart_tag_init = find_named_call(harness.init_calls, "SmartTagOrders")
		assert.is_truthy(smart_tag_init)
		assert.equals(harness.modules.Debug.bot_slot_for_unit, smart_tag_init.deps.bot_slot_for_unit)

		local com_wheel_init = find_named_call(harness.init_calls, "ComWheelResponse")
		assert.is_truthy(com_wheel_init)
		assert.is_function(com_wheel_init.deps.is_enabled)

		local settings_wire = find_named_call(harness.wire_calls, "Settings")
		assert.is_truthy(settings_wire)
		assert.equals(
			harness.modules.ComWheelResponse.override_behavior_profile,
			settings_wire.refs.behavior_profile_override
		)

		local smart_tag_wire = find_named_call(harness.wire_calls, "SmartTagOrders")
		assert.is_truthy(smart_tag_wire)
		assert.is_function(smart_tag_wire.refs.should_block_pickup_order)

		local revive_wire = find_named_call(harness.wire_calls, "ReviveAbility")
		assert.equals(harness.modules.MetaData, revive_wire.refs.MetaData)
		assert.equals(harness.modules.EventLog, revive_wire.refs.EventLog)
		assert.equals(harness.modules.Debug, revive_wire.refs.Debug)
		assert.equals(harness.modules.Settings.is_combat_template_enabled, revive_wire.refs.is_combat_template_enabled)
		assert.equals(harness.modules.GrenadeFallback.is_sequence_active, revive_wire.refs.is_grenade_sequence_active)

		local grenade_wire = find_named_call(harness.wire_calls, "GrenadeFallback")
		assert.equals(harness.modules.Heuristics.build_context, grenade_wire.refs.build_context)
		assert.equals(harness.modules.Heuristics.normalize_grenade_context, grenade_wire.refs.normalize_grenade_context)
		assert.equals(
			harness.modules.Heuristics.evaluate_grenade_heuristic,
			grenade_wire.refs.evaluate_grenade_heuristic
		)
		assert.equals(harness.modules.Settings.is_grenade_enabled, grenade_wire.refs.is_grenade_enabled)
		assert.equals(harness.modules.BotTargeting, grenade_wire.refs.bot_targeting)

		local charge_init = find_named_call(harness.init_calls, "ChargeTracker")
		assert.equals(harness.modules.GrenadeFallback, charge_init.deps.grenade_fallback)
		assert.equals(harness.modules.Settings, charge_init.deps.settings)
		assert.equals(harness.modules.TeamCooldown, charge_init.deps.team_cooldown)
		assert.equals(harness.modules.CombatAbilityIdentity, charge_init.deps.combat_ability_identity)
		assert.equals(harness.modules.EventLog, charge_init.deps.event_log)

		local bot_profiles_init = find_named_call(harness.init_calls, "BotProfiles")
		assert.equals(harness.modules.BotProfileTemplates, bot_profiles_init.deps.profile_templates)
		assert.equals(harness.modules.PlayerAdaptation, bot_profiles_init.deps.player_adaptation)
		assert.equals(harness.modules.OutfitTiers, bot_profiles_init.deps.outfit_tiers)
		assert.equals(harness.modules.Settings.is_feature_enabled, bot_profiles_init.deps.is_feature_enabled)

		local item_fallback_init = find_named_call(harness.init_calls, "ItemFallback")
		assert.equals(harness.modules.ItemProfiles, item_fallback_init.deps.item_profiles)

		local weapon_action_init = find_named_call(harness.init_calls, "WeaponAction")
		assert.equals(harness.modules.WeaponActionLogging, weapon_action_init.deps.weapon_action_logging)
		assert.equals(harness.modules.WeaponActionShoot, weapon_action_init.deps.weapon_action_shoot)
		assert.equals(harness.modules.WeaponActionVoidblast, weapon_action_init.deps.weapon_action_voidblast)

		local grenade_fallback_init = find_named_call(harness.init_calls, "GrenadeFallback")
		assert.equals(harness.modules.GrenadeProfiles, grenade_fallback_init.deps.grenade_profiles)
		assert.equals(harness.modules.GrenadeAim, grenade_fallback_init.deps.grenade_aim)
		assert.equals(harness.modules.GrenadeRuntime, grenade_fallback_init.deps.grenade_runtime)

		local gestalt_init = find_named_call(harness.init_calls, "GestaltInjector")
		assert.equals("killshot", gestalt_init.deps.default_ranged_gestalt)
		assert.equals("linesman", gestalt_init.deps.default_melee_gestalt)
		assert.equals("table", type(gestalt_init.deps.injected_units))

		local dispatcher_init = find_named_call(harness.init_calls, "UpdateDispatcher")
		assert.equals(harness.modules.Perf, dispatcher_init.deps.perf)
		assert.equals(harness.modules.EventLog, dispatcher_init.deps.event_log)
		assert.equals(harness.modules.Debug, dispatcher_init.deps.debug)
		assert.equals(harness.modules.AbilityQueue, dispatcher_init.deps.ability_queue)
		assert.equals(harness.modules.GrenadeFallback, dispatcher_init.deps.grenade_fallback)
		assert.equals(harness.modules.ServoSkullOrder, dispatcher_init.deps.servo_skull_order)
		assert.equals(harness.modules.PingSystem, dispatcher_init.deps.ping_system)
		assert.equals(harness.modules.CompanionTag, dispatcher_init.deps.companion_tag)
		assert.equals(harness.modules.Settings, dispatcher_init.deps.settings)
		assert.equals(harness.modules.Heuristics.build_context, dispatcher_init.deps.build_context)
		assert.equals("table", type(dispatcher_init.deps.session_start_state))
		assert.equals("number", type(dispatcher_init.deps.snapshot_interval_s))

		local scenario_init = find_named_call(harness.init_calls, "ScenarioHarness")
		assert.equals(harness.modules.EventLog, scenario_init.deps.event_log)
		assert.equals(harness.modules.Debug, scenario_init.deps.debug)

		local weapon_register = find_named_call(harness.register_calls, "WeaponAction")
		assert.is_function(weapon_register.args[1].should_lock_weapon_switch)
		assert.is_function(weapon_register.args[1].should_block_wield_input)
		assert.is_function(weapon_register.args[1].should_block_weapon_action_input)
		assert.is_function(weapon_register.args[1].rewrite_weapon_action_input)

		local ranged_special_init = find_named_call(harness.init_calls, "RangedSpecialAction")
		assert.equals(harness.modules.Debug.bot_slot_for_unit, ranged_special_init.deps.bot_slot_for_unit)

		local scenario_register = find_named_call(harness.register_calls, "ScenarioHarness")
		assert.is_truthy(scenario_register)

		harness:invoke_hook_require("scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_melee_action", {
			attack = function() end,
		})
		harness:invoke_hook_require("scripts/extension_systems/behavior/nodes/actions/bt_melee_attack_action", {
			run = function() end,
		})
		harness:invoke_hook_require("scripts/extension_systems/perception/bot_perception_extension", {
			_update_target_enemy = function() end,
		})
		harness:invoke_hook_require("scripts/extension_systems/behavior/nodes/bt_random_utility_node", {
			evaluate = function() end,
		})
		harness:invoke_hook_require("scripts/extension_systems/input/bot_unit_input", {})
		harness:invoke_hook_require("scripts/extension_systems/group/bot_group", {})
		harness:invoke_hook_require("scripts/extension_systems/hazard_prop/hazard_prop_extension", {})
		harness:invoke_hook_require("scripts/settings/bot/bot_settings", {})

		assert.is_truthy(find_install_call(harness.install_calls, "MeleeAttackChoice", "install_melee_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "Poxburster", "install_melee_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "EngagementLeash", "install_melee_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "TimedDodge", "install_bot_melee_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "PerfectBlock", "install_bot_melee_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "WeakspotAim", "install_melee_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "TimedDodge", "install_minion_attack_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "SustainedFire", "install_bot_unit_input_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "Sprint", "install_bot_unit_input_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "HealingDeferral", "install_bot_group_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "MulePickup", "install_bot_group_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "HazardAvoidance", "install_bot_group_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "FriendlyZones", "install_bot_group_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "FormationSpacing", "install_bot_group_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "HazardAvoidance", "install_hazard_prop_hooks"))
		assert.is_truthy(find_install_call(harness.install_calls, "HumanLikeness", "patch_bot_settings"))
		assert.is_truthy(find_install_call(harness.install_calls, "RangedEngagement", "install_utility_hook"))
		assert.is_truthy(find_echo(harness.echoes, "BetterBots loaded"))
	end)

	it("blocks weapon actions against a non-aggroed daemonhost target", function()
		local bot = "bot_1"
		local daemonhost = "daemonhost_1"
		local non_aggroed = true
		local harness = make_bootstrap_harness({
			Settings = {
				is_feature_enabled = function(setting_id)
					return setting_id == "daemonhost_avoidance"
				end,
			},
			SharedRules = {
				DAEMONHOST_BREED_NAMES = {
					chaos_daemonhost = true,
				},
				is_non_aggroed_daemonhost = function(target_unit)
					assert.equals(daemonhost, target_unit)
					if non_aggroed then
						return true, "passive", 1
					end
					return false, "aggroed", 6
				end,
			},
		})
		harness:load()
		local weapon_register = find_named_call(harness.register_calls, "WeaponAction")
		local saved_blackboards = rawget(_G, "BLACKBOARDS")
		local saved_script_unit = rawget(_G, "ScriptUnit")

		rawset(_G, "BLACKBOARDS", {
			[bot] = {
				perception = {
					target_enemy = daemonhost,
				},
			},
		})
		rawset(_G, "ScriptUnit", {
			has_extension = function(unit, system_name)
				if unit == daemonhost and system_name == "unit_data_system" then
					return test_helper.make_minion_unit_data_extension({ name = "chaos_daemonhost" })
				end
				return nil
			end,
		})

		local blocked, reason, details = weapon_register.args[1].should_block_weapon_action_input(bot, "shoot_pressed")
		local cleanup_blocked = weapon_register.args[1].should_block_weapon_action_input(bot, "unwield_to_previous")
		non_aggroed = false
		local aggroed_blocked = weapon_register.args[1].should_block_weapon_action_input(bot, "shoot_pressed")

		rawset(_G, "ScriptUnit", saved_script_unit)
		rawset(_G, "BLACKBOARDS", saved_blackboards)

		assert.is_true(blocked)
		assert.equals("daemonhost_avoidance", reason)
		assert.matches("target=chaos_daemonhost", details)
		assert.matches("stage=1", details)
		assert.matches("aggro_state=passive", details)
		assert.is_false(cleanup_blocked)
		assert.is_false(aggroed_blocked)
	end)
end)

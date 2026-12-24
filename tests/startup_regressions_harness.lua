-- Fake-mod bootstrap harness for the startup_regressions_*_spec files: make_bootstrap_harness
-- boots BetterBots.lua against fake runtime modules and records hooks, installs, echoes and warnings.
local assert = require("luassert")
local BOT_PROFILE_TEMPLATE_CLASS_MODULES = dofile("scripts/mods/BetterBots/bot_profile_templates.lua").CLASS_MODULES
local function BOT_PROFILE_TEMPLATE_CLASS()
	return {}
end
local unpack_results = unpack
if table and table.unpack then -- luacheck: ignore 143
	unpack_results = table.unpack -- luacheck: ignore 143
end

local function make_runtime_module(module_name, install_calls, extra)
	local module = extra or {}

	if module.init == nil then
		module.init = function(deps)
			install_calls.init_calls[#install_calls.init_calls + 1] = {
				module = module_name,
				deps = deps,
			}
		end
	end

	if module.wire == nil then
		module.wire = function(refs)
			install_calls.wire_calls[#install_calls.wire_calls + 1] = {
				module = module_name,
				refs = refs,
			}
		end
	end

	if module.register_hooks == nil then
		module.register_hooks = function(...)
			install_calls.register_calls[#install_calls.register_calls + 1] = {
				module = module_name,
				args = { ... },
			}
		end
	end

	return module
end

local function make_bootstrap_harness(module_overrides)
	local saved_get_mod = rawget(_G, "get_mod")
	local saved_require = require
	local saved_script_unit = rawget(_G, "ScriptUnit")
	local saved_blackboards = rawget(_G, "BLACKBOARDS")
	local saved_managers = rawget(_G, "Managers")
	local hook_require_callbacks = {}
	local install_calls = {
		init_calls = {},
		wire_calls = {},
		register_calls = {},
		install_calls = {},
	}
	local echoes = {}
	local warnings = {}
	local format_errors = {}
	local commands = {}
	local hook_registrations = {}
	local settings = {
		enable_debug_logs = 0,
		enable_event_log = false,
		enable_perf_timing = false,
	}
	module_overrides = module_overrides or {}
	if module_overrides.__settings then
		for key, value in pairs(module_overrides.__settings) do
			settings[key] = value
		end
	end
	local fixed_frame_module = module_overrides.__fixed_frame
		or {
			get_latest_fixed_time = function()
				return 0
			end,
		}
	local managers = module_overrides.__managers
	local require_modules = module_overrides.__require_modules or {}
	local persistent_tables = module_overrides.__persistent_tables or {}

	local function record_install(module_name, method_name, ...)
		install_calls.install_calls[#install_calls.install_calls + 1] = {
			module = module_name,
			method = method_name,
			args = { ... },
		}
	end

	local modules = {}

	modules.LogLevels = make_runtime_module("LogLevels", install_calls, {
		resolve_setting = function()
			return 0
		end,
		should_log = function()
			return false
		end,
		level_name = function()
			return "off"
		end,
	})
	if module_overrides.LogLevels then
		for key, value in pairs(module_overrides.LogLevels) do
			modules.LogLevels[key] = value
		end
	end

	modules.Bootstrap = dofile("scripts/mods/BetterBots/bootstrap.lua")
	modules.SharedRules = {}
	modules.BotTargeting = {}
	modules.CombatAbilityIdentity = make_runtime_module("CombatAbilityIdentity", install_calls, {
		resolve = function()
			return nil
		end,
	})
	modules.TeamCooldown = make_runtime_module("TeamCooldown", install_calls, {
		record = function() end,
		reset = function() end,
	})
	modules.MetaData = make_runtime_module("MetaData", install_calls, {
		inject = function(target)
			record_install("MetaData", "inject", target)
		end,
	})
	modules.Settings = make_runtime_module("Settings", install_calls, {
		migrate_legacy_slot_defaults = function()
			return false
		end,
		migrate_bot_progression = function() end,
		bot_progression = function()
			return { level = "max", outfit = "endgame", gear = "auto" }
		end,
		resolve_human_timing_config = function()
			return {}
		end,
		resolve_pressure_leash_config = function()
			return {}
		end,
		bot_config_identifier_override = function()
			return nil
		end,
		bot_compensation_buff_enabled = function()
			return true
		end,
		bot_incoming_damage_reduction_enabled = function()
			return true
		end,
		is_testing_profile = function()
			return false
		end,
		resolve_preset = function()
			return "default"
		end,
		is_feature_enabled = function()
			return false
		end,
		sprint_follow_distance = function()
			return 12
		end,
		player_tag_bonus = function()
			return 1
		end,
		special_chase_penalty_range = function()
			return 8
		end,
		bot_ranged_ammo_threshold = function()
			return 20
		end,
		melee_horde_light_bias = function()
			return 0.5
		end,
		is_item_ability_enabled = function()
			return true
		end,
		is_combat_template_enabled = function()
			return true
		end,
		is_grenade_enabled = function()
			return true
		end,
		is_bot_grimoire_pickup_enabled = function()
			return false
		end,
		formation_spread_m = function()
			return 0
		end,
		DEFAULTS = {},
	})
	modules.Heuristics = make_runtime_module("Heuristics", install_calls, {
		build_context = function()
			return {}
		end,
		resolve_decision = function()
			return false, "noop", {}
		end,
		evaluate_item_heuristic = function()
			return false, "noop"
		end,
		evaluate_grenade_heuristic = function()
			return false, "noop"
		end,
		normalize_grenade_context = function(_unit, context)
			return context
		end,
		enemy_breed = function()
			return nil
		end,
	})
	modules.HeuristicsContext = make_runtime_module("HeuristicsContext", install_calls)
	modules.HeuristicsVeteran = make_runtime_module("HeuristicsVeteran", install_calls)
	modules.HeuristicsZealot = make_runtime_module("HeuristicsZealot", install_calls)
	modules.HeuristicsPsyker = make_runtime_module("HeuristicsPsyker", install_calls)
	modules.HeuristicsOgryn = make_runtime_module("HeuristicsOgryn", install_calls)
	modules.HeuristicsArbites = make_runtime_module("HeuristicsArbites", install_calls)
	modules.HeuristicsHiveScum = make_runtime_module("HeuristicsHiveScum", install_calls)
	modules.HeuristicsSkitarii = make_runtime_module("HeuristicsSkitarii", install_calls)
	modules.HeuristicsSisters = make_runtime_module("HeuristicsSisters", install_calls)
	modules.HeuristicsGrenade = make_runtime_module("HeuristicsGrenade", install_calls)
	modules.ItemProfiles = make_runtime_module("ItemProfiles", install_calls, {})
	modules.ItemFallback = make_runtime_module("ItemFallback", install_calls, {
		should_lock_weapon_switch = function()
			return false
		end,
		can_use_item_fallback = function()
			return false
		end,
		schedule_retry = function() end,
		reset_item_sequence_state = function() end,
	})
	modules.AreaPlacement = make_runtime_module("AreaPlacement", install_calls, {
		on_can_interact = function(func, self, target_unit, interaction_type)
			return func(self, target_unit, interaction_type)
		end,
	})
	modules.ChargeTracker = make_runtime_module("ChargeTracker", install_calls, {
		handle = function() end,
	})
	modules.GestaltInjector = make_runtime_module("GestaltInjector", install_calls, {
		inject = function(gestalts_or_nil)
			return gestalts_or_nil, false
		end,
	})
	modules.UpdateDispatcher = make_runtime_module("UpdateDispatcher", install_calls, {
		dispatch = function() end,
	})
	modules.Debug = make_runtime_module("Debug", install_calls, {
		context_snapshot = function(context)
			return context
		end,
		fallback_state_snapshot = function(state)
			return state
		end,
		bot_slot_for_unit = function()
			return 1
		end,
		unit_label = tostring,
		register_commands = function() end,
		log_combat_utility = function() end,
		collect_alive_bots = function()
			return {}
		end,
	})
	modules.EventLog = make_runtime_module("EventLog", install_calls, {
		is_enabled = function()
			return false
		end,
		set_enabled = function() end,
		start_session = function() end,
		end_session = function() end,
		try_flush = function() end,
		next_attempt_id = function()
			return 1
		end,
		emit = function() end,
	})
	modules.ScenarioDefinitions = { SCENARIOS = {}, SCENARIO_ORDER = {} }
	modules.ScenarioHarness = make_runtime_module("ScenarioHarness", install_calls, {
		register_commands = function()
			install_calls.register_calls[#install_calls.register_calls + 1] = {
				module = "ScenarioHarness",
				args = {},
			}
		end,
	})
	modules.Autopilot = make_runtime_module("Autopilot", install_calls, {
		update = function() end,
	})
	modules.HazardAvoidance = make_runtime_module("HazardAvoidance", install_calls, {
		install_hazard_prop_hooks = function(target)
			record_install("HazardAvoidance", "install_hazard_prop_hooks", target)
		end,
		install_bot_group_hooks = function(target)
			record_install("HazardAvoidance", "install_bot_group_hooks", target)
		end,
		on_bot_input_movement_updated = function() end,
	})
	-- The real module: BetterBots.lua installs every hook and engine wrap through its timers.
	modules.Perf = make_runtime_module("Perf", install_calls, dofile("scripts/mods/BetterBots/perf.lua"))
	modules.Sprint = make_runtime_module("Sprint", install_calls, {
		DAEMONHOST_COMBAT_RANGE_SQ = 9,
		is_near_daemonhost = function()
			return false
		end,
		install_bot_unit_input_hooks = function(target)
			record_install("Sprint", "install_bot_unit_input_hooks", target)
		end,
	})
	modules.MeleeMetaData = make_runtime_module("MeleeMetaData", install_calls, {
		inject = function(target)
			record_install("MeleeMetaData", "inject", target)
		end,
		sync_all = function() end,
	})
	modules.MeleeSpecialPolicies = { SPECIAL_WEAPON_POLICIES = {}, DIRECT_SPECIAL_KINDS = {} }
	modules.MeleeAttackChoice = make_runtime_module("MeleeAttackChoice", install_calls, {
		install_melee_hooks = function(target)
			record_install("MeleeAttackChoice", "install_melee_hooks", target)
		end,
	})
	modules.RangedMetaData = make_runtime_module("RangedMetaData", install_calls, {
		inject = function(target)
			record_install("RangedMetaData", "inject", target)
		end,
		sync_all = function() end,
	})
	modules.TargetSelection = make_runtime_module("TargetSelection", install_calls)
	modules.Poxburster = make_runtime_module("Poxburster", install_calls, {
		post_update_target_enemy = function() end,
		install_melee_hooks = function(target)
			record_install("Poxburster", "install_melee_hooks", target)
		end,
	})
	modules.SmartTargeting = make_runtime_module("SmartTargeting", install_calls)
	modules.AnimationGuard = make_runtime_module("AnimationGuard", install_calls)
	modules.AirlockGuard = make_runtime_module("AirlockGuard", install_calls)
	modules.SuppressionGuard = make_runtime_module("SuppressionGuard", install_calls)
	modules.VfxSuppression = make_runtime_module("VfxSuppression", install_calls, {
		install_ability_ext_hooks = function(target)
			record_install("VfxSuppression", "install_ability_ext_hooks", target)
		end,
	})
	modules.WeaponActionLogging = make_runtime_module("WeaponActionLogging", install_calls, {})
	modules.WeaponActionShoot = make_runtime_module("WeaponActionShoot", install_calls, {})
	modules.WeaponActionVoidblast = make_runtime_module("WeaponActionVoidblast", install_calls, {})
	modules.WeaponAction = make_runtime_module("WeaponAction", install_calls)
	modules.RangedSpecialAction = make_runtime_module("RangedSpecialAction", install_calls)
	modules.SustainedFire = make_runtime_module("SustainedFire", install_calls, {
		install_bot_unit_input_hooks = function(target)
			record_install("SustainedFire", "install_bot_unit_input_hooks", target)
		end,
		observe_queued_weapon_action = function() end,
	})
	modules.ConditionPatch = make_runtime_module("ConditionPatch", install_calls)
	modules.AbilityQueue = make_runtime_module("AbilityQueue", install_calls, {
		try_queue = function() end,
	})
	modules.GrenadeFallback = make_runtime_module("GrenadeFallback", install_calls, {
		prime_weapon_templates = function(target)
			record_install("GrenadeFallback", "prime_weapon_templates", target)
		end,
		should_lock_weapon_switch = function()
			return false
		end,
		is_sequence_active = function()
			return false
		end,
		should_block_wield_input = function()
			return false
		end,
		should_block_weapon_action_input = function()
			return false
		end,
		record_charge_event = function() end,
		try_queue = function() end,
	})
	modules.GrenadeProfiles = make_runtime_module("GrenadeProfiles", install_calls, {})
	modules.GrenadeAim = make_runtime_module("GrenadeAim", install_calls, {
		prime_weapon_templates = function(target)
			record_install("GrenadeAim", "prime_weapon_templates", target)
		end,
	})
	modules.GrenadeRuntime = make_runtime_module("GrenadeRuntime", install_calls, {})
	modules.GrenadeTactics = make_runtime_module("GrenadeTactics", install_calls, {
		reset = function() end,
	})
	modules.PingSystem = make_runtime_module("PingSystem", install_calls, {
		update = function() end,
	})
	modules.CompanionTag = make_runtime_module("CompanionTag", install_calls, {
		update = function() end,
		is_recent_command_target = function()
			return false
		end,
	})
	modules.HealingDeferral = make_runtime_module("HealingDeferral", install_calls, {
		install_bot_group_hooks = function(target)
			record_install("HealingDeferral", "install_bot_group_hooks", target)
		end,
		install_behavior_ext_hooks = function(target)
			record_install("HealingDeferral", "install_behavior_ext_hooks", target)
		end,
	})
	modules.AmmoPolicy = make_runtime_module("AmmoPolicy", install_calls, {
		install_behavior_ext_hooks = function(target)
			record_install("AmmoPolicy", "install_behavior_ext_hooks", target)
		end,
	})
	modules.ComWheelResponse = make_runtime_module("ComWheelResponse", install_calls, {
		override_behavior_profile = function()
			return nil
		end,
		reset = function() end,
	})
	modules.MulePickup = make_runtime_module("MulePickup", install_calls, {
		install_bot_group_hooks = function(target)
			record_install("MulePickup", "install_bot_group_hooks", target)
		end,
		install_behavior_ext_hooks = function(target)
			record_install("MulePickup", "install_behavior_ext_hooks", target)
		end,
		patch_pickups = function() end,
		sync_live_bot_groups = function() end,
		should_block_pickup_order = function()
			return false
		end,
	})
	modules.MaterialPickup = make_runtime_module("MaterialPickup", install_calls, {
		install_bot_group_hooks = function(target)
			record_install("MaterialPickup", "install_bot_group_hooks", target)
		end,
	})
	modules.BotTeammates = make_runtime_module("BotTeammates", install_calls)
	modules.PocketablePickup = make_runtime_module("PocketablePickup", install_calls, {
		patch_pickups = function() end,
		register_ally_seed = function() end,
	})
	modules.FriendlyZones = make_runtime_module("FriendlyZones", install_calls, {
		install_bot_group_hooks = function(target)
			record_install("FriendlyZones", "install_bot_group_hooks", target)
		end,
	})
	modules.CoverSeeking = make_runtime_module("CoverSeeking", install_calls, {
		install_behavior_ext_hooks = function(target)
			record_install("CoverSeeking", "install_behavior_ext_hooks", target)
		end,
	})
	modules.FormationSpacing = make_runtime_module("FormationSpacing", install_calls, {
		install_bot_group_hooks = function(target)
			record_install("FormationSpacing", "install_bot_group_hooks", target)
		end,
	})
	modules.SistersAbilities = make_runtime_module("SistersAbilities", install_calls, {
		augment_context = function() end,
		should_block_weapon_action_input = function()
			return false
		end,
		note_ability_cost_consumed = function() end,
		syringe_seed_target = function()
			return nil
		end,
	})
	modules.ServoSkullOrder = make_runtime_module("ServoSkullOrder", install_calls, {
		update = function() end,
		seed_target_unit = function()
			return nil
		end,
	})
	modules.ServoSkullHack = make_runtime_module("ServoSkullHack", install_calls, {
		update = function() end,
	})
	modules.SmartTagOrders = make_runtime_module("SmartTagOrders", install_calls)
	modules.BotProfileTemplates = make_runtime_module("BotProfileTemplates", install_calls, {
		DEFAULT_PROFILE_TEMPLATES = {},
		CLASS_MODULES = BOT_PROFILE_TEMPLATE_CLASS_MODULES,
		load = function(load_file)
			for _, filename in ipairs(BOT_PROFILE_TEMPLATE_CLASS_MODULES) do
				load_file(filename)
			end
			return modules.BotProfileTemplates
		end,
	})
	modules.PlayerAdaptation = {
		snapshot = function()
			return nil
		end,
	}
	modules.OutfitTiers = {
		overrides_for = function()
			return nil, "endgame"
		end,
	}
	modules.UserProfiles = make_runtime_module("UserProfiles", install_calls, {
		load = function() end,
		report_lines = function()
			return {}
		end,
	})
	modules.BotProfiles = make_runtime_module("BotProfiles", install_calls, {
		reset = function() end,
		register_hooks = function()
			install_calls.register_calls[#install_calls.register_calls + 1] = {
				module = "BotProfiles",
				args = {},
			}
		end,
	})
	modules.BotCompensation = make_runtime_module("BotCompensation", install_calls, {
		install_game_mode_hooks = function(target)
			record_install("BotCompensation", "install_game_mode_hooks", target)
		end,
	})
	modules.HumanLikeness = make_runtime_module("HumanLikeness", install_calls, {
		patch_bot_settings = function(target)
			record_install("HumanLikeness", "patch_bot_settings", target)
		end,
	})
	modules.CombatStats = dofile("scripts/mods/BetterBots/combat_stats.lua")
	modules.SkillAdaptation = make_runtime_module("SkillAdaptation", install_calls, {
		reaction_factor = function()
			return 1
		end,
		update = function()
			return false
		end,
		start_mission = function() end,
		end_mission = function()
			return nil
		end,
		live_status = function()
			return nil
		end,
		install_game_mode_hooks = function(target)
			record_install("SkillAdaptation", "install_game_mode_hooks", target)
		end,
	})
	modules.BotPerformance = make_runtime_module("BotPerformance", install_calls)
	modules.SkillReportTemplate = { HTML_HEAD = "", HTML_TAIL = "" }
	modules.SkillReport = make_runtime_module("SkillReport", install_calls, {
		render = function()
			return ""
		end,
		write = function()
			return nil
		end,
		open = function()
			return false
		end,
	})
	modules.SkillHistory = make_runtime_module("SkillHistory", install_calls, {
		records = function()
			return {}
		end,
		latest = function()
			return nil
		end,
		append = function()
			return false
		end,
		history_path = function()
			return "./dump/betterbots_skill_history.json"
		end,
		report_path = function()
			return "./dump/betterbots_skill_report.html"
		end,
	})
	modules.TargetTypeHysteresis = make_runtime_module("TargetTypeHysteresis", install_calls, {
		post_update_target_enemy = function() end,
	})
	modules.WeakspotAim = make_runtime_module("WeakspotAim", install_calls, {
		install_melee_hooks = function(target)
			record_install("WeakspotAim", "install_melee_hooks", target)
		end,
	})
	modules.RangedEngagement = make_runtime_module("RangedEngagement", install_calls, {
		is_active = function()
			return false
		end,
		set_evaluate_context = function() end,
		install_utility_hook = function(...)
			record_install("RangedEngagement", "install_utility_hook", ...)
		end,
	})
	modules.ChargeNavValidation = make_runtime_module("ChargeNavValidation", install_calls, {
		should_validate = function()
			return false
		end,
		validate = function()
			return true
		end,
	})
	modules.EngagementLeash = make_runtime_module("EngagementLeash", install_calls, {
		install_melee_hooks = function(target)
			record_install("EngagementLeash", "install_melee_hooks", target)
		end,
		is_movement_ability = function()
			return false
		end,
		record_charge = function() end,
	})
	modules.TimedDodge = make_runtime_module("TimedDodge", install_calls, {
		install_minion_attack_hooks = function(target)
			record_install("TimedDodge", "install_minion_attack_hooks", target)
		end,
		install_bot_melee_hooks = function(target)
			record_install("TimedDodge", "install_bot_melee_hooks", target)
		end,
	})
	modules.PerfectBlock = make_runtime_module("PerfectBlock", install_calls, {
		install_bot_melee_hooks = function(target)
			record_install("PerfectBlock", "install_bot_melee_hooks", target)
		end,
	})
	modules.RevivePriority = {}
	modules.ReviveAbility = make_runtime_module("ReviveAbility", install_calls, {
		install_behavior_ext_hooks = function(target)
			record_install("ReviveAbility", "install_behavior_ext_hooks", target)
		end,
	})
	modules.SkillDashboardDefinitions = { layout = {}, build = function() end }
	modules.SkillDashboard = make_runtime_module("SkillDashboard", install_calls, {
		toggle = function()
			return true
		end,
		toggle_from_keybind = function()
			return true
		end,
	})

	for module_name, override in pairs(module_overrides) do
		if
			module_name == "__fixed_frame"
			or module_name == "__managers"
			or module_name == "__settings"
			or module_name == "__require_modules"
			or module_name == "__persistent_tables"
		then
			-- test-only harness knobs, not runtime modules
			local _ = override
		elseif override.__strict then
			modules[module_name] = override
		else
			local module = assert(modules[module_name], "unknown fake module override: " .. tostring(module_name))
			for key, value in pairs(override) do
				module[key] = value
			end
		end
	end

	local module_path_map = {
		["BetterBots/scripts/mods/BetterBots/bootstrap"] = modules.Bootstrap,
		["BetterBots/scripts/mods/BetterBots/log_levels"] = modules.LogLevels,
		["BetterBots/scripts/mods/BetterBots/log_report"] = {
			new = function()
				return { watch = function() end }
			end,
		},
		["BetterBots/scripts/mods/BetterBots/shared_rules"] = modules.SharedRules,
		["BetterBots/scripts/mods/BetterBots/combat_ability_identity"] = modules.CombatAbilityIdentity,
		["BetterBots/scripts/mods/BetterBots/bot_targeting"] = modules.BotTargeting,
		["BetterBots/scripts/mods/BetterBots/team_cooldown"] = modules.TeamCooldown,
		["BetterBots/scripts/mods/BetterBots/meta_data"] = modules.MetaData,
		["BetterBots/scripts/mods/BetterBots/settings"] = modules.Settings,
		["BetterBots/scripts/mods/BetterBots/heuristics_context"] = modules.HeuristicsContext,
		["BetterBots/scripts/mods/BetterBots/heuristics_veteran"] = modules.HeuristicsVeteran,
		["BetterBots/scripts/mods/BetterBots/heuristics_zealot"] = modules.HeuristicsZealot,
		["BetterBots/scripts/mods/BetterBots/heuristics_psyker"] = modules.HeuristicsPsyker,
		["BetterBots/scripts/mods/BetterBots/heuristics_ogryn"] = modules.HeuristicsOgryn,
		["BetterBots/scripts/mods/BetterBots/heuristics_arbites"] = modules.HeuristicsArbites,
		["BetterBots/scripts/mods/BetterBots/heuristics_hive_scum"] = modules.HeuristicsHiveScum,
		["BetterBots/scripts/mods/BetterBots/heuristics_skitarii"] = modules.HeuristicsSkitarii,
		["BetterBots/scripts/mods/BetterBots/heuristics_sisters"] = modules.HeuristicsSisters,
		["BetterBots/scripts/mods/BetterBots/heuristics_grenade"] = modules.HeuristicsGrenade,
		["BetterBots/scripts/mods/BetterBots/heuristics"] = modules.Heuristics,
		["BetterBots/scripts/mods/BetterBots/item_profiles"] = modules.ItemProfiles,
		["BetterBots/scripts/mods/BetterBots/item_fallback"] = modules.ItemFallback,
		["BetterBots/scripts/mods/BetterBots/area_placement"] = modules.AreaPlacement,
		["BetterBots/scripts/mods/BetterBots/charge_tracker"] = modules.ChargeTracker,
		["BetterBots/scripts/mods/BetterBots/gestalt_injector"] = modules.GestaltInjector,
		["BetterBots/scripts/mods/BetterBots/update_dispatcher"] = modules.UpdateDispatcher,
		["BetterBots/scripts/mods/BetterBots/debug"] = modules.Debug,
		["BetterBots/scripts/mods/BetterBots/event_log"] = modules.EventLog,
		["BetterBots/scripts/mods/BetterBots/scenario_definitions"] = modules.ScenarioDefinitions,
		["BetterBots/scripts/mods/BetterBots/scenario_harness"] = modules.ScenarioHarness,
		["BetterBots/scripts/mods/BetterBots/autopilot"] = modules.Autopilot,
		["BetterBots/scripts/mods/BetterBots/hazard_avoidance"] = modules.HazardAvoidance,
		["BetterBots/scripts/mods/BetterBots/perf"] = modules.Perf,
		["BetterBots/scripts/mods/BetterBots/sprint"] = modules.Sprint,
		["BetterBots/scripts/mods/BetterBots/melee_meta_data"] = modules.MeleeMetaData,
		["BetterBots/scripts/mods/BetterBots/melee_special_policies"] = modules.MeleeSpecialPolicies,
		["BetterBots/scripts/mods/BetterBots/melee_attack_choice"] = modules.MeleeAttackChoice,
		["BetterBots/scripts/mods/BetterBots/ranged_meta_data"] = modules.RangedMetaData,
		["BetterBots/scripts/mods/BetterBots/target_selection"] = modules.TargetSelection,
		["BetterBots/scripts/mods/BetterBots/poxburster"] = modules.Poxburster,
		["BetterBots/scripts/mods/BetterBots/smart_targeting"] = modules.SmartTargeting,
		["BetterBots/scripts/mods/BetterBots/animation_guard"] = modules.AnimationGuard,
		["BetterBots/scripts/mods/BetterBots/airlock_guard"] = modules.AirlockGuard,
		["BetterBots/scripts/mods/BetterBots/suppression_guard"] = modules.SuppressionGuard,
		["BetterBots/scripts/mods/BetterBots/vfx_suppression"] = modules.VfxSuppression,
		["BetterBots/scripts/mods/BetterBots/weapon_action_logging"] = modules.WeaponActionLogging,
		["BetterBots/scripts/mods/BetterBots/weapon_action_shoot"] = modules.WeaponActionShoot,
		["BetterBots/scripts/mods/BetterBots/weapon_action_voidblast"] = modules.WeaponActionVoidblast,
		["BetterBots/scripts/mods/BetterBots/weapon_action"] = modules.WeaponAction,
		["BetterBots/scripts/mods/BetterBots/ranged_special_action"] = modules.RangedSpecialAction,
		["BetterBots/scripts/mods/BetterBots/sustained_fire"] = modules.SustainedFire,
		["BetterBots/scripts/mods/BetterBots/condition_patch"] = modules.ConditionPatch,
		["BetterBots/scripts/mods/BetterBots/ability_queue"] = modules.AbilityQueue,
		["BetterBots/scripts/mods/BetterBots/grenade_fallback"] = modules.GrenadeFallback,
		["BetterBots/scripts/mods/BetterBots/grenade_profiles"] = modules.GrenadeProfiles,
		["BetterBots/scripts/mods/BetterBots/grenade_aim"] = modules.GrenadeAim,
		["BetterBots/scripts/mods/BetterBots/grenade_runtime"] = modules.GrenadeRuntime,
		["BetterBots/scripts/mods/BetterBots/grenade_tactics"] = modules.GrenadeTactics,
		["BetterBots/scripts/mods/BetterBots/ping_system"] = modules.PingSystem,
		["BetterBots/scripts/mods/BetterBots/companion_tag"] = modules.CompanionTag,
		["BetterBots/scripts/mods/BetterBots/healing_deferral"] = modules.HealingDeferral,
		["BetterBots/scripts/mods/BetterBots/ammo_policy"] = modules.AmmoPolicy,
		["BetterBots/scripts/mods/BetterBots/com_wheel_response"] = modules.ComWheelResponse,
		["BetterBots/scripts/mods/BetterBots/mule_pickup"] = modules.MulePickup,
		["BetterBots/scripts/mods/BetterBots/material_pickup"] = modules.MaterialPickup,
		["BetterBots/scripts/mods/BetterBots/bot_teammates"] = modules.BotTeammates,
		["BetterBots/scripts/mods/BetterBots/pocketable_pickup"] = modules.PocketablePickup,
		["BetterBots/scripts/mods/BetterBots/friendly_zones"] = modules.FriendlyZones,
		["BetterBots/scripts/mods/BetterBots/cover_seeking"] = modules.CoverSeeking,
		["BetterBots/scripts/mods/BetterBots/formation_spacing"] = modules.FormationSpacing,
		["BetterBots/scripts/mods/BetterBots/sisters_abilities"] = modules.SistersAbilities,
		["BetterBots/scripts/mods/BetterBots/servo_skull_order"] = modules.ServoSkullOrder,
		["BetterBots/scripts/mods/BetterBots/servo_skull_hack"] = modules.ServoSkullHack,
		["BetterBots/scripts/mods/BetterBots/smart_tag_orders"] = modules.SmartTagOrders,
		["BetterBots/scripts/mods/BetterBots/bot_profile_templates"] = modules.BotProfileTemplates,
		["BetterBots/scripts/mods/BetterBots/bot_profile_templates_veteran"] = BOT_PROFILE_TEMPLATE_CLASS,
		["BetterBots/scripts/mods/BetterBots/bot_profile_templates_zealot"] = BOT_PROFILE_TEMPLATE_CLASS,
		["BetterBots/scripts/mods/BetterBots/bot_profile_templates_psyker"] = BOT_PROFILE_TEMPLATE_CLASS,
		["BetterBots/scripts/mods/BetterBots/bot_profile_templates_ogryn"] = BOT_PROFILE_TEMPLATE_CLASS,
		["BetterBots/scripts/mods/BetterBots/bot_profile_templates_adamant"] = BOT_PROFILE_TEMPLATE_CLASS,
		["BetterBots/scripts/mods/BetterBots/bot_profile_templates_broker"] = BOT_PROFILE_TEMPLATE_CLASS,
		["BetterBots/scripts/mods/BetterBots/bot_profile_templates_cryptic"] = BOT_PROFILE_TEMPLATE_CLASS,
		["BetterBots/scripts/mods/BetterBots/bot_profile_templates_dauntless"] = BOT_PROFILE_TEMPLATE_CLASS,
		["BetterBots/scripts/mods/BetterBots/player_adaptation"] = modules.PlayerAdaptation,
		["BetterBots/scripts/mods/BetterBots/outfit_tiers"] = modules.OutfitTiers,
		["BetterBots/scripts/mods/BetterBots/user_profiles"] = modules.UserProfiles,
		["BetterBots/scripts/mods/BetterBots/bot_profiles"] = modules.BotProfiles,
		["BetterBots/scripts/mods/BetterBots/bot_compensation"] = modules.BotCompensation,
		["BetterBots/scripts/mods/BetterBots/human_likeness"] = modules.HumanLikeness,
		["BetterBots/scripts/mods/BetterBots/combat_stats"] = modules.CombatStats,
		["BetterBots/scripts/mods/BetterBots/skill_adaptation"] = modules.SkillAdaptation,
		["BetterBots/scripts/mods/BetterBots/bot_performance"] = modules.BotPerformance,
		["BetterBots/scripts/mods/BetterBots/skill_report_template"] = modules.SkillReportTemplate,
		["BetterBots/scripts/mods/BetterBots/skill_report"] = modules.SkillReport,
		["BetterBots/scripts/mods/BetterBots/skill_history"] = modules.SkillHistory,
		["BetterBots/scripts/mods/BetterBots/target_type_hysteresis"] = modules.TargetTypeHysteresis,
		["BetterBots/scripts/mods/BetterBots/weakspot_aim"] = modules.WeakspotAim,
		["BetterBots/scripts/mods/BetterBots/ranged_engagement"] = modules.RangedEngagement,
		["BetterBots/scripts/mods/BetterBots/charge_nav_validation"] = modules.ChargeNavValidation,
		["BetterBots/scripts/mods/BetterBots/engagement_leash"] = modules.EngagementLeash,
		["BetterBots/scripts/mods/BetterBots/timed_dodge"] = modules.TimedDodge,
		["BetterBots/scripts/mods/BetterBots/perfect_block"] = modules.PerfectBlock,
		["BetterBots/scripts/mods/BetterBots/revive_ability"] = modules.ReviveAbility,
		["BetterBots/scripts/mods/BetterBots/revive_priority"] = modules.RevivePriority,
		["BetterBots/scripts/mods/BetterBots/skill_dashboard_definitions"] = modules.SkillDashboardDefinitions,
		["BetterBots/scripts/mods/BetterBots/skill_dashboard"] = modules.SkillDashboard,
	}

	local fake_mod = {
		get = function(_, setting_id)
			return settings[setting_id]
		end,
		set = function(_, setting_id, value)
			settings[setting_id] = value
		end,
		io_dofile = function(_, path)
			return assert(module_path_map[path], "missing fake io_dofile module: " .. path)
		end,
		hook_require = function(_, path, callback)
			hook_require_callbacks[path] = callback
		end,
		hook = function(_, target, method_name, handler)
			local original = assert(target[method_name], "missing hook target method: " .. tostring(method_name))
			assert.equals("function", type(original), "hook target must be callable: " .. tostring(method_name))
			hook_registrations[#hook_registrations + 1] = { target = target, method = method_name, hook_type = "hook" }
			target[method_name] = function(...)
				return handler(original, ...)
			end
		end,
		hook_safe = function(_, target, method_name, handler)
			local original = assert(target[method_name], "missing hook target method: " .. tostring(method_name))
			assert.equals("function", type(original), "hook target must be callable: " .. tostring(method_name))
			hook_registrations[#hook_registrations + 1] =
				{ target = target, method = method_name, hook_type = "hook_safe" }
			target[method_name] = function(...)
				local results = { original(...) }
				handler(...)
				return unpack_results(results)
			end
		end,
		command = function(_, name, _description, callback)
			commands[name] = callback
		end,
		-- DMF runs every log message through string.format and drops it with a
		-- "(logging) string.format" error when that fails (dmf logging.lua safe_format).
		echo = function(_, message, ...)
			local ok, text = pcall(string.format, tostring(message), ...)
			if ok then
				echoes[#echoes + 1] = text
			else
				format_errors[#format_errors + 1] = text
			end
		end,
		warning = function(_, message, ...)
			local ok, text = pcall(string.format, tostring(message), ...)
			if ok then
				warnings[#warnings + 1] = text
			else
				format_errors[#format_errors + 1] = text
			end
		end,
		persistent_table = function(_, id, default)
			if persistent_tables[id] == nil then
				persistent_tables[id] = default or {}
			end
			return persistent_tables[id]
		end,
	}

	local harness = {
		mod = fake_mod,
		modules = modules,
		echoes = echoes,
		warnings = warnings,
		format_errors = format_errors,
		commands = commands,
		hook_require_callbacks = hook_require_callbacks,
		hook_registrations = hook_registrations,
		init_calls = install_calls.init_calls,
		wire_calls = install_calls.wire_calls,
		register_calls = install_calls.register_calls,
		install_calls = install_calls.install_calls,
		load = function()
			local saved_package_loaded = {}
			for path, target in pairs(require_modules) do
				saved_package_loaded[path] = package.loaded[path]
				package.loaded[path] = target
			end

			rawset(_G, "get_mod", function(mod_name)
				assert.equals("BetterBots", mod_name)
				return fake_mod
			end)
			rawset(_G, "ScriptUnit", {
				has_extension = function()
					return nil
				end,
				extension = function()
					return nil
				end,
			})
			rawset(_G, "BLACKBOARDS", {})
			rawset(_G, "Managers", managers)
			rawset(_G, "require", function(path)
				if path == "scripts/utilities/fixed_frame" then
					return fixed_frame_module
				end
				if path == "scripts/settings/damage/armor_settings" then
					return {
						types = {
							super_armor = 4,
							armored = 2,
						},
					}
				end
				if path == "scripts/settings/bot/bot_settings" then
					return {}
				end
				if require_modules[path] ~= nil then
					return require_modules[path]
				end
				return saved_require(path)
			end)

			local ok, loaded = pcall(dofile, "scripts/mods/BetterBots/BetterBots.lua")
			for path in pairs(require_modules) do
				package.loaded[path] = saved_package_loaded[path]
			end
			rawset(_G, "require", saved_require)
			rawset(_G, "get_mod", saved_get_mod)
			rawset(_G, "ScriptUnit", saved_script_unit)
			rawset(_G, "BLACKBOARDS", saved_blackboards)
			rawset(_G, "Managers", saved_managers)

			assert.is_true(ok, tostring(loaded))
			return fake_mod
		end,
		invoke_hook_require = function(_, path, target)
			local callback = assert(hook_require_callbacks[path], "missing hook_require callback for " .. path)
			callback(target)
		end,
	}

	return harness
end

return {
	make_runtime_module = make_runtime_module,
	make_bootstrap_harness = make_bootstrap_harness,
}

local test_helper = require("tests.test_helper")
local Localization = dofile("scripts/mods/BetterBots/BetterBots_localization.lua")
local BOT_PROFILE_TEMPLATE_CLASS_MODULES = dofile("scripts/mods/BetterBots/bot_profile_templates.lua").CLASS_MODULES
local function BOT_PROFILE_TEMPLATE_CLASS()
	return {}
end
local unpack_results = unpack
if table and table.unpack then -- luacheck: ignore 143
	unpack_results = table.unpack -- luacheck: ignore 143
end

local function has_bare_percent(str)
	local i = 1

	while i <= #str do
		local char = str:sub(i, i)

		if char == "%" then
			local next_char = str:sub(i + 1, i + 1)

			if next_char ~= "%" then
				return true
			end

			i = i + 2
		else
			i = i + 1
		end
	end

	return false
end

local function each_mod_source_file(callback)
	local handle = assert(io.popen("find scripts/mods/BetterBots -maxdepth 1 -name '*.lua' | sort"))
	for path in handle:lines() do
		callback(path)
	end
	handle:close()
end

local function read_file(path)
	local handle = assert(io.open(path, "r"))
	local source = assert(handle:read("*a"))
	handle:close()
	return source
end

local function read_bootstrap_surface()
	return read_file("scripts/mods/BetterBots/BetterBots.lua")
		.. "\n"
		.. read_file("scripts/mods/BetterBots/bootstrap.lua")
end

local function assert_module_loaded(source, filename)
	local direct = 'mod:io_dofile("BetterBots/scripts/mods/BetterBots/' .. filename .. '")'
	local via_bootstrap = 'load_module(mod, "' .. filename .. '")'

	assert.is_truthy(source:find(direct, 1, true) or source:find(via_bootstrap, 1, true))
end

local function find_named_call(calls, module_name)
	for i = 1, #calls do
		if calls[i].module == module_name then
			return calls[i]
		end
	end

	return nil
end

local function find_install_call(calls, module_name, method_name)
	for i = 1, #calls do
		local entry = calls[i]
		if entry.module == module_name and entry.method == method_name then
			return entry
		end
	end

	return nil
end

local function count_install_calls(calls, module_name, method_name)
	local count = 0

	for i = 1, #calls do
		local entry = calls[i]
		if entry.module == module_name and entry.method == method_name then
			count = count + 1
		end
	end

	return count
end

local function count_warnings(warnings, pattern)
	local count = 0

	for i = 1, #warnings do
		if string.find(warnings[i], pattern, 1, true) then
			count = count + 1
		end
	end

	return count
end

local function find_echo(echoes, pattern)
	for i = 1, #echoes do
		if string.find(echoes[i], pattern, 1, true) then
			return echoes[i]
		end
	end

	return nil
end

local function count_echoes(echoes, pattern)
	local count = 0

	for i = 1, #echoes do
		if string.find(echoes[i], pattern, 1, true) then
			count = count + 1
		end
	end

	return count
end

local function sorted_keys(map)
	local keys = {}

	for key in pairs(map) do
		keys[#keys + 1] = key
	end

	table.sort(keys)

	return keys
end

local function count_hooks(hook_registrations, target, method_name, hook_type)
	local count = 0

	for _, reg in ipairs(hook_registrations) do
		if reg.target == target and reg.method == method_name and reg.hook_type == hook_type then
			count = count + 1
		end
	end

	return count
end

local function trim(str)
	return (str:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function line_for_position(source, position)
	local line = 1
	for _ in source:sub(1, position):gmatch("\n") do
		line = line + 1
	end

	return line
end

local function read_call_argument(source, position)
	local depth = 0
	local quote
	local escaped = false

	for i = position, #source do
		local char = source:sub(i, i)
		if quote then
			if escaped then
				escaped = false
			elseif char == "\\" then
				escaped = true
			elseif char == quote then
				quote = nil
			end
		else
			if char == '"' or char == "'" then
				quote = char
			elseif char == "(" or char == "{" or char == "[" then
				depth = depth + 1
			elseif char == ")" or char == "}" or char == "]" then
				if depth > 0 then
					depth = depth - 1
				end
			elseif char == "," and depth == 0 then
				return trim(source:sub(position, i - 1)), i + 1
			end
		end
	end

	return nil, position
end

local function collect_method_hooks(path, source)
	local hooks = {}
	local patterns = {
		{ hook_type = "hook_safe", pattern = "([_%w]*mod):hook_safe%s*%(" },
		{ hook_type = "hook", pattern = "([_%w]*mod):hook%s*%(" },
	}

	for _, spec in ipairs(patterns) do
		local position = 1
		while true do
			local start_pos, open_pos = source:find(spec.pattern, position)
			if not start_pos then
				break
			end

			local target, method_pos = read_call_argument(source, open_pos + 1)
			local method_arg = target and read_call_argument(source, method_pos)
			local method_name = method_arg and method_arg:match([[^%s*["']([^"']+)["']%s*$]])
			if method_name then
				hooks[#hooks + 1] = {
					path = path,
					line = line_for_position(source, start_pos),
					target = target,
					method_name = method_name,
					hook_type = spec.hook_type,
				}
			end

			position = open_pos + 1
		end
	end

	return hooks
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
	modules.Perf = make_runtime_module("Perf", install_calls, {
		begin = function()
			return 0
		end,
		finish = function() end,
		sync_setting = function() end,
		enter_run = function() end,
		mark_bot_frame = function() end,
		report_and_reset = function()
			return nil
		end,
		format_report_lines = function()
			return {}
		end,
		is_enabled = function()
			return false
		end,
	})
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
		["BetterBots/scripts/mods/BetterBots/scenario_harness"] = modules.ScenarioHarness,
		["BetterBots/scripts/mods/BetterBots/autopilot"] = modules.Autopilot,
		["BetterBots/scripts/mods/BetterBots/hazard_avoidance"] = modules.HazardAvoidance,
		["BetterBots/scripts/mods/BetterBots/perf"] = modules.Perf,
		["BetterBots/scripts/mods/BetterBots/sprint"] = modules.Sprint,
		["BetterBots/scripts/mods/BetterBots/melee_meta_data"] = modules.MeleeMetaData,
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
		["BetterBots/scripts/mods/BetterBots/skill_adaptation"] = modules.SkillAdaptation,
		["BetterBots/scripts/mods/BetterBots/bot_performance"] = modules.BotPerformance,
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

local function make_engine_stub()
	return setmetatable({}, {
		__index = function(stub, key)
			local child = make_engine_stub()
			rawset(stub, key, child)
			return child
		end,
	})
end

-- Boots BetterBots.lua with the real module files behind io_dofile, so every
-- hook_require that BetterBots.lua and the modules' init/register_hooks issue at
-- load passes through the real duplicate-path guard in BetterBots.lua. Only the
-- engine side (require of game scripts, engine globals, DMF) is faked. A path
-- built from a table element, loop variable, parameter or another file's
-- constant reaches the guard as its runtime value, so the static source scan's
-- blind spots do not apply here.
local function boot_betterbots_with_real_modules()
	local global_names = { "get_mod", "require", "ScriptUnit", "BLACKBOARDS", "Managers" }
	local saved_globals = {}
	for _, name in ipairs(global_names) do
		saved_globals[name] = rawget(_G, name)
	end
	local saved_require = require
	local registered_paths = {}
	local hook_require_callbacks = {}
	local settings = {}
	local persistent_tables = {}
	local engine_modules = {}
	-- DMF keeps one hook per (mod, obj, method) across hook/hook_safe/hook_origin
	-- and discards a second one with "Attempting to rehook active hook"
	-- (docs/dev/architecture.md Rule 1). Record every second hook instead.
	local hooked_methods = {}
	local duplicate_hooks = {}
	local function engine_label(obj)
		for path, module in pairs(engine_modules) do
			if module == obj then
				return path
			end
		end
		return tostring(obj)
	end
	local function record_hook(kind, obj, method)
		local methods = hooked_methods[obj]
		if not methods then
			methods = {}
			hooked_methods[obj] = methods
		end
		if methods[method] then
			duplicate_hooks[#duplicate_hooks + 1] =
				string.format("%s.%s (%s after %s)", engine_label(obj), tostring(method), kind, methods[method])
		else
			methods[method] = kind
		end
	end

	local fake_mod = {
		get = function(_, setting_id)
			return settings[setting_id]
		end,
		set = function(_, setting_id, value)
			settings[setting_id] = value
		end,
		io_dofile = function(_, path)
			local file = assert(
				path:match("^BetterBots/(scripts/mods/BetterBots/[%w_]+)$"),
				"unexpected io_dofile path: " .. tostring(path)
			)
			return dofile(file .. ".lua")
		end,
		hook_require = function(_, path, callback)
			registered_paths[#registered_paths + 1] = path
			hook_require_callbacks[path] = callback
		end,
		hook = function(_, obj, method)
			record_hook("hook", obj, method)
		end,
		hook_safe = function(_, obj, method)
			record_hook("hook_safe", obj, method)
		end,
		hook_origin = function(_, obj, method)
			record_hook("hook_origin", obj, method)
		end,
		persistent_table = function(_, id, default)
			if persistent_tables[id] == nil then
				persistent_tables[id] = default or {}
			end
			return persistent_tables[id]
		end,
	}
	-- The rest of the DMF API (hooks, commands, views, keybinds, logging, ...) is a
	-- no-op here. DMF has no `_`-prefixed members and no native hook_require_now, so
	-- those stay nil and BetterBots.lua installs its own guard exactly as in game.
	setmetatable(fake_mod, {
		__index = function(_, key)
			if type(key) ~= "string" or key:sub(1, 1) == "_" or key == "hook_require_now" then
				return nil
			end
			return function() end
		end,
	})

	rawset(_G, "get_mod", function(mod_name)
		assert.equals("BetterBots", mod_name)
		return fake_mod
	end)
	rawset(_G, "ScriptUnit", make_engine_stub())
	rawset(_G, "BLACKBOARDS", {})
	rawset(_G, "Managers", nil)
	rawset(_G, "require", function(path)
		if type(path) == "string" and path:match("^scripts/") then
			engine_modules[path] = engine_modules[path] or make_engine_stub()
			return engine_modules[path]
		end
		return saved_require(path)
	end)

	local ok, err = pcall(dofile, "scripts/mods/BetterBots/BetterBots.lua")

	-- Fire every hook_require callback against the engine stub, as the game does
	-- on first require, so hooks installed inside callbacks reach record_hook.
	-- Stub targets are not faithful engine tables, so callback errors are
	-- returned per path rather than failing the boot.
	local callback_errors = {}
	if ok then
		for path, callback in pairs(hook_require_callbacks) do
			local callback_ok, callback_err = pcall(callback, require(path))
			if not callback_ok then
				callback_errors[path] = tostring(callback_err)
			end
		end
	end

	for _, name in ipairs(global_names) do
		rawset(_G, name, saved_globals[name])
	end

	return ok, err, registered_paths, duplicate_hooks, callback_errors
end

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

	describe("_update_target_enemy dispatcher", function()
		local PERCEPTION_PATH = "scripts/extension_systems/perception/bot_perception_extension"
		local SELF_POSITION = { x = 1, y = 2, z = 3 }
		local BEHAVIOR_COMPONENT = { melee_gestalt = "linesman" }
		local ENEMIES_IN_PROXIMITY = { "enemy_1" }
		local SIDE = { ai_target_units = { "enemy_1" } }
		local BOT_GROUP = { name = "bot_group" }

		-- Stands in for vanilla, which writes the new target into perception_component
		-- and returns nothing (bot_perception_extension.lua:154-211).
		local function make_perception_ext(on_original)
			return {
				_update_target_enemy = function(
					_self,
					_self_unit,
					_self_position,
					perception_component,
					_behavior_component,
					_enemies_in_proximity,
					_side,
					_bot_group,
					_dt,
					t
				)
					if on_original then
						on_original()
					end
					perception_component.target_enemy = "new_target"
					perception_component.target_enemy_type = "ranged"
					perception_component.target_enemy_reevaluation_t = t + 0.3
				end,
			}
		end

		local function make_perception_component()
			return {
				target_enemy = "old_target",
				target_enemy_type = "melee",
				target_enemy_reevaluation_t = 4,
			}
		end

		local function run_dispatch(overrides, on_original)
			local harness = make_bootstrap_harness(overrides)
			harness:load()
			local perception_ext = make_perception_ext(on_original)
			harness:invoke_hook_require(PERCEPTION_PATH, perception_ext)

			local perception_component = make_perception_component()
			local result_count = select(
				"#",
				perception_ext:_update_target_enemy(
					"bot_1",
					SELF_POSITION,
					perception_component,
					BEHAVIOR_COMPONENT,
					ENEMIES_IN_PROXIMITY,
					SIDE,
					BOT_GROUP,
					0.1,
					5
				)
			)

			return {
				harness = harness,
				perception_ext = perception_ext,
				perception_component = perception_component,
				result_count = result_count,
			}
		end

		it("captures the perception pre-state before the original _update_target_enemy runs", function()
			local seen_pre_state
			local run = run_dispatch({
				TargetTypeHysteresis = {
					post_update_target_enemy = function(_self, pre_state)
						seen_pre_state = pre_state
					end,
				},
			})

			assert.same(make_perception_component(), seen_pre_state)
			assert.equals("new_target", run.perception_component.target_enemy)
		end)

		it("hands each perception post-processor its arguments in order after the original", function()
			local calls = {}
			local function record(name)
				return function(...)
					calls[#calls + 1] = { name = name, n = select("#", ...), args = { ... } }
				end
			end
			local run = run_dispatch({
				TargetTypeHysteresis = { post_update_target_enemy = record("hysteresis") },
				Poxburster = { post_update_target_enemy = record("poxburster") },
			}, function()
				calls[#calls + 1] = { name = "original" }
			end)

			assert.same({ "original", "hysteresis", "poxburster" }, { calls[1].name, calls[2].name, calls[3].name })

			local hysteresis = calls[2]
			assert.equals(11, hysteresis.n)
			assert.equals(run.perception_ext, hysteresis.args[1])
			assert.equals("old_target", hysteresis.args[2].target_enemy)
			assert.equals("bot_1", hysteresis.args[3])
			assert.equals(SELF_POSITION, hysteresis.args[4])
			assert.equals(run.perception_component, hysteresis.args[5])
			assert.equals(BEHAVIOR_COMPONENT, hysteresis.args[6])
			assert.equals(ENEMIES_IN_PROXIMITY, hysteresis.args[7])
			assert.equals(SIDE, hysteresis.args[8])
			assert.equals(BOT_GROUP, hysteresis.args[9])
			assert.equals(0.1, hysteresis.args[10])
			assert.equals(5, hysteresis.args[11])

			local poxburster = calls[3]
			assert.equals(5, poxburster.n)
			assert.equals(run.perception_ext, poxburster.args[1])
			assert.equals("bot_1", poxburster.args[2])
			assert.equals(SELF_POSITION, poxburster.args[3])
			assert.equals(run.perception_component, poxburster.args[4])
			assert.equals(SIDE, poxburster.args[5])
		end)

		it("still runs poxburster and keeps the original's result when hysteresis throws", function()
			local poxburster_seen_target
			local run = run_dispatch({
				TargetTypeHysteresis = {
					post_update_target_enemy = function()
						error("hysteresis boom")
					end,
				},
				Poxburster = {
					post_update_target_enemy = function(_self, _self_unit, _self_position, perception_component)
						poxburster_seen_target = perception_component.target_enemy
					end,
				},
			})

			assert.equals("new_target", poxburster_seen_target)
			assert.equals("new_target", run.perception_component.target_enemy)
			assert.equals("ranged", run.perception_component.target_enemy_type)
			assert.equals(0, run.result_count)
			assert.is_truthy(find_echo(run.harness.echoes, "hysteresis boom"))
		end)

		it("keeps the original and hysteresis results when poxburster throws", function()
			local run = run_dispatch({
				TargetTypeHysteresis = {
					post_update_target_enemy = function(...)
						local perception_component = select(5, ...)
						perception_component.target_enemy_type = "melee"
					end,
				},
				Poxburster = {
					post_update_target_enemy = function()
						error("poxburster boom")
					end,
				},
			})

			assert.equals("new_target", run.perception_component.target_enemy)
			assert.equals("melee", run.perception_component.target_enemy_type)
			assert.equals(0, run.result_count)
			assert.is_truthy(find_echo(run.harness.echoes, "poxburster boom"))
		end)
	end)

	it("re-resolves the auto human timing profile from each mission's difficulty", function()
		local function reaction_times_per_mission(profile)
			local RealSettings = dofile("scripts/mods/BetterBots/settings.lua")
			local RealHumanLikeness = dofile("scripts/mods/BetterBots/human_likeness.lua")
			local harness = make_bootstrap_harness({
				__settings = { human_timing_profile = profile, enable_debug_logs = "debug" },
				LogLevels = dofile("scripts/mods/BetterBots/log_levels.lua"),
				Settings = { resolve_human_timing_config = RealSettings.resolve_human_timing_config },
				HumanLikeness = {
					init = RealHumanLikeness.init,
					patch_bot_settings = RealHumanLikeness.patch_bot_settings,
				},
			})
			RealSettings.init({ mod = harness.mod, combat_ability_identity = {} })
			local mod = harness:load()

			local bot_settings = { opportunity_target_reaction_times = { normal = { min = 10, max = 20 } } }
			harness:invoke_hook_require("scripts/settings/bot/bot_settings", bot_settings)
			local normal = bot_settings.opportunity_target_reaction_times.normal

			local results = {}
			local saved_managers = rawget(_G, "Managers")
			local ok, err = pcall(function()
				for _, challenge in ipairs({ 1, 5 }) do
					-- DifficultyManager:get_challenge (difficulty_manager.lua:68), created
					-- before GameplayStateRun (gameplay_init_step_managers.lua:99).
					rawset(_G, "Managers", {
						state = {
							difficulty = {
								get_challenge = function()
									return challenge
								end,
							},
						},
					})
					mod.on_game_state_changed("enter", "GameplayStateRun")
					results[#results + 1] = { min = normal.min, max = normal.max }
					mod.on_game_state_changed("exit", "GameplayStateRun")
				end
			end)
			rawset(_G, "Managers", saved_managers)
			assert.is_true(ok, tostring(err))

			return results, harness.echoes
		end

		local auto_results, auto_echoes = reaction_times_per_mission("auto")
		assert.same({ { min = 3, max = 6 }, { min = 1, max = 3 } }, auto_results)
		-- The patch log is the in-game proof that the mission-entry patch ran; a throttle
		-- keyed on a constant time would print it once per Lua state.
		assert.is_truthy(
			find_echo(auto_echoes, "patched opportunity reaction times (min=1, max=3)"),
			"second mission entry must log its patched reaction times"
		)
		assert.same({ { min = 3, max = 6 }, { min = 3, max = 6 } }, reaction_times_per_mission("slow"))
	end)

	it("reinstalls _refresh_destination hooks after a hot reload (file re-execution)", function()
		local behavior_ext = {
			_refresh_destination = function() end,
			_verify_target_ally_aid_destination = function() end,
			_init_blackboard_components = function() end,
			update = function() end,
		}

		local harness1 = make_bootstrap_harness()
		harness1:load()
		harness1:invoke_hook_require("scripts/extension_systems/behavior/bot_behavior_extension", behavior_ext)

		local harness2 = make_bootstrap_harness()
		harness2:load()
		harness2:invoke_hook_require("scripts/extension_systems/behavior/bot_behavior_extension", behavior_ext)

		assert.equals(1, count_hooks(harness1.hook_registrations, behavior_ext, "_refresh_destination", "hook_safe"))
		assert.equals(1, count_hooks(harness2.hook_registrations, behavior_ext, "_refresh_destination", "hook_safe"))
		assert.equals(
			1,
			count_hooks(harness2.hook_registrations, behavior_ext, "_verify_target_ally_aid_destination", "hook_safe")
		)
		assert.equals(1, count_hooks(harness2.hook_registrations, behavior_ext, "_init_blackboard_components", "hook"))
		assert.equals(1, count_hooks(harness2.hook_registrations, behavior_ext, "update", "hook_safe"))
	end)

	it("reinstalls BotGroup hooks after a hot reload (file re-execution)", function()
		local bot_group = {
			init = function() end,
			_update_mule_pickups = function() end,
			_update_pickups_and_deployables_near_player = function() end,
		}

		local harness1 = make_bootstrap_harness()
		harness1:load()
		harness1:invoke_hook_require("scripts/extension_systems/group/bot_group", bot_group)

		local harness2 = make_bootstrap_harness()
		harness2:load()
		harness2:invoke_hook_require("scripts/extension_systems/group/bot_group", bot_group)

		assert.equals(1, count_install_calls(harness1.install_calls, "HealingDeferral", "install_bot_group_hooks"))
		assert.equals(1, count_install_calls(harness2.install_calls, "HealingDeferral", "install_bot_group_hooks"))
		assert.equals(1, count_install_calls(harness2.install_calls, "MulePickup", "install_bot_group_hooks"))
		assert.equals(1, count_install_calls(harness2.install_calls, "HazardAvoidance", "install_bot_group_hooks"))
	end)

	it("routes each game-mode class through one dispatcher to its installers", function()
		local coop = {}
		local expedition = {}
		local survival = {}
		local harness = make_bootstrap_harness()
		harness:load()
		harness:invoke_hook_require("scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective", coop)
		harness:invoke_hook_require("scripts/managers/game_mode/game_modes/game_mode_expedition", expedition)
		harness:invoke_hook_require("scripts/managers/game_mode/game_modes/game_mode_survival", survival)
		-- A second replay on the same class (cached-module replay) must not reinstall.
		harness:invoke_hook_require("scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective", coop)

		local installed = {}
		for _, call in ipairs(harness.install_calls) do
			if call.method == "install_game_mode_hooks" then
				local target = call.args[1]
				local name = target == coop and "coop" or target == expedition and "expedition" or "survival"
				installed[#installed + 1] = call.module .. ":" .. name
			end
		end
		table.sort(installed)

		assert.same({
			"BotCompensation:coop",
			"BotCompensation:expedition",
			"SkillAdaptation:coop",
			"SkillAdaptation:expedition",
			"SkillAdaptation:survival",
		}, installed)
	end)

	it("wires the reload-safe field registries into every raw-replacement module (#116)", function()
		-- These modules replace engine fields outright instead of using
		-- mod:hook, so DMF never restores them. Without the shared registries
		-- each reload wraps the previous load's wrapper (functions) or adopts
		-- our own patched values as vanilla (plain values).
		local harness = make_bootstrap_harness()
		harness:load()

		local required_dep = {
			SuppressionGuard = "wrap_engine_field",
			WeaponAction = "wrap_engine_field",
			ConditionPatch = "wrap_engine_field",
			ReviveAbility = "wrap_engine_field",
			HumanLikeness = "pristine_engine_value",
		}

		for module_name, dep_name in pairs(required_dep) do
			local init_call = find_named_call(harness.init_calls, module_name)
			assert.is_truthy(init_call, module_name .. " was never initialised")
			assert.is_function(init_call.deps[dep_name], module_name .. " is missing the " .. dep_name .. " dep")
		end
	end)

	it("unwraps its own wrapper but never a foreign one when re-wrapping a field (#116)", function()
		-- Exercises the real registry from BetterBots.lua, not a spec double.
		local harness = make_bootstrap_harness()
		harness:load()

		local wrap_engine_field = find_named_call(harness.init_calls, "WeaponAction").deps.wrap_engine_field
		local vanilla_calls = 0
		local target = {
			fn = function()
				vanilla_calls = vanilla_calls + 1
				return "vanilla"
			end,
		}
		local vanilla = target.fn

		local function install()
			return wrap_engine_field(target, "fn", function(original)
				return function(...)
					return original(...)
				end
			end)
		end

		assert.equals(vanilla, install())
		assert.equals(vanilla, install(), "a reload must unwrap back past our own wrapper")

		local ours = target.fn
		local foreign_calls = 0
		target.fn = function(...)
			foreign_calls = foreign_calls + 1
			return ours(...)
		end
		local foreign = target.fn

		assert.equals(foreign, install(), "a foreign wrapper must stay in the chain")
		assert.equals("vanilla", target.fn())
		assert.equals(1, vanilla_calls)
		assert.equals(1, foreign_calls)
	end)

	local PER_LOAD_TOKENS = { M = true, LOAD_TOKEN = true }

	it("stores the per-load token in every hook-install sentinel (#116)", function()
		-- DMF removes every mod hook on reload but the engine class table keeps
		-- whatever we wrote on it. Any process-lifetime value (`true`, a string,
		-- a number) therefore permanently disables the installer; the value must
		-- be the current load's table identity.
		local offenders = {}

		each_mod_source_file(function(path)
			local line_number = 0
			for line in read_file(path):gmatch("[^\n]*") do
				line_number = line_number + 1
				local written = line:match("%[[%w_]*SENTINEL[%w_]*%]%s*=%s*([%w_]+)")
					or line:match("rawset%(%s*[%w_.]+%s*,%s*[%w_]*SENTINEL[%w_]*%s*,%s*([%w_]+)%s*%)")
				if written and not PER_LOAD_TOKENS[written] then
					offenders[#offenders + 1] = path .. ":" .. line_number .. " = " .. written
				end
			end
		end)

		assert.same({}, offenders)
	end)

	it("compares hook-install sentinels against a per-load token (#116)", function()
		-- A truthy-only read (`if rawget(T, SENTINEL) then`) reintroduces #116
		-- even when the write side stores the right value, so every read has to
		-- compare against this load's token.
		local offenders = {}

		each_mod_source_file(function(path)
			local line_number = 0
			for line in read_file(path):gmatch("[^\n]*") do
				line_number = line_number + 1
				local reads_sentinel = (
					line:match("rawget%(%s*[%w_.]+%s*,%s*[%w_]*SENTINEL[%w_]*%s*%)")
					or (line:match("%[[%w_]*SENTINEL[%w_]*%]") and not line:match("%[[%w_]*SENTINEL[%w_]*%]%s*="))
				)
						and true
					or false
				local compared = line:match("==%s*([%w_]+)")
				if reads_sentinel and not (compared and PER_LOAD_TOKENS[compared]) then
					offenders[#offenders + 1] = path .. ":" .. line_number
				end
			end
		end)

		assert.same({}, offenders)
	end)

	it("fails bootstrap when a required module API is missing", function()
		local harness = make_bootstrap_harness({
			WeaponAction = {
				__strict = true,
				init = function() end,
			},
		})

		local ok, err = pcall(function()
			harness:load()
		end)

		assert.is_false(ok)
		assert.matches("register_hooks", tostring(err))
	end)

	it("fails when fake hook wrappers target a missing method", function()
		local harness = make_bootstrap_harness()

		local ok, err = pcall(function()
			harness.mod:hook({}, "extensions_ready", function() end)
		end)

		assert.is_false(ok)
		assert.matches("extensions_ready", tostring(err))
	end)

	it("wires Perf into AbilityQueue initialization", function()
		local source = read_bootstrap_surface()
		local init_block = assert(source:match("AbilityQueue%.init%(%{%s*(.-)%s*%}%)"))

		assert.is_truthy(init_block:find("perf%s*=%s*Perf", 1))
	end)

	it("restores close-range daemonhost suppression for ability activation", function()
		local source = read_bootstrap_surface()
		local condition_init_block = assert(source:match("ConditionPatch%.init%(%{%s*(.-)%s*%}%)"))

		assert.is_truthy(source:find("Sprint%.is_near_daemonhost%(unit, Sprint%.DAEMONHOST_COMBAT_RANGE_SQ%)", 1))
		assert.is_truthy(condition_init_block:find("is_near_daemonhost%s*=%s*function%(unit%)", 1))
		assert.is_truthy(
			condition_init_block:find("Sprint%.is_near_daemonhost%(unit, Sprint%.DAEMONHOST_COMBAT_RANGE_SQ%)", 1)
		)
	end)

	it("suppresses auto perf dumps when no bot frames were sampled", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")
		local auto_dump = assert(source:match("local function _auto_dump_perf_report%(%)%s*(.-)%s*end"))

		assert.is_truthy(auto_dump:find("report%.bot_frames%s*<=%s*0", 1))
	end)

	it("guards vanilla bot_groups_from_sides calls behind server bot-group state", function()
		local unsafe_paths = {}

		each_mod_source_file(function(path)
			local source = read_file(path)
			if source:find("bot_groups_from_sides", 1, true) then
				local has_server_guard = source:find("_is_server", 1, true) ~= nil
				local has_bot_groups_guard = source:find("_bot_groups", 1, true) ~= nil
				if not (has_server_guard and has_bot_groups_guard) then
					unsafe_paths[#unsafe_paths + 1] = path
				end
			end
		end)

		assert.same({}, unsafe_paths)
	end)

	it("labels units through unit_label instead of tostring in logs and throttle keys", function()
		-- tostring(unit) prints the unit's resource ID, which every instance of a model shares, so
		-- per-bot log lines and throttle keys collided across bots. Allowed: breed-name display
		-- fallbacks and Debug.unit_label's own passthrough for non-unit values.
		local function is_unit_operand(operand)
			local path = operand:match("^[%a_][%w_%.]*$")
			if path then
				local last = path:match("([%w_]+)$")
				return last:match("unit$") ~= nil
					or last == "target_enemy"
					or last == "target_ally"
					or last:match("_target$") ~= nil
			end

			local callee = operand:match("^([%a_][%w_%.:]*)%(%)$")
			return callee ~= nil and callee:match("_unit$") ~= nil and callee:match("for_unit$") == nil
		end

		local function value_operands(args)
			-- Collapse nested calls so only top-level `or` alternatives remain; in `a and b` only b
			-- can be a unit-valued result.
			local flat = args:gsub("%b()", "()")
			local operands = {}
			for alternative in (flat .. " or "):gmatch("(.-)%s+or%s+") do
				local value = alternative
				for piece in (alternative .. " and "):gmatch("(.-)%s+and%s+") do
					value = piece
				end
				operands[#operands + 1] = value:match("^%s*(.-)%s*$")
			end
			return operands
		end

		local offenders = {}
		each_mod_source_file(function(path)
			local source = read_file(path)
			local search_from = 1
			while true do
				local call_start, open_paren = source:find("tostring%(", search_from)
				if not call_start then
					break
				end
				local args = source:match("^%b()", open_paren):sub(2, -2)
				local prefix = source:sub(math.max(1, call_start - 40), call_start - 1)
				local exempt = prefix:find("breed%.name%)?%s+or%s+$") ~= nil
					or (path:match("/debug%.lua$") ~= nil and prefix:find('~= "table" then%s+return%s+$') ~= nil)
				if not exempt then
					for _, operand in ipairs(value_operands(args)) do
						if is_unit_operand(operand) then
							local line = select(2, source:sub(1, call_start):gsub("\n", "")) + 1
							offenders[#offenders + 1] = path .. ":" .. line .. ": tostring(" .. args .. ")"
						end
					end
				end
				search_from = open_paren + 1
			end
		end)

		assert.same({}, offenders)
	end)

	it("rejects duplicate or unresolvable hook_require targets across BetterBots source files", function()
		local owners_by_target = {}
		local duplicates = {}
		local unresolved = {}
		-- Names that register a path with DMF (directly or through the guard).
		local registration_call_names = {
			hook_require = true,
			hook_require_now = true,
			_hook_require_now = true,
			_original_hook_require = true,
		}
		-- Functions that only forward their caller's `path` parameter: the guard
		-- in BetterBots.lua and the leaf _hook_require_now shims. Their callers'
		-- paths are what get checked.
		local forwarding_functions = {
			["mod:hook_require"] = true,
			["mod:hook_require_now"] = true,
			_hook_require_now = true,
		}
		-- Sites whose path argument the scanner cannot resolve, keyed by
		-- `file:argument`, with every path they register. These still count
		-- toward duplicate detection, and each path must stay a literal in that
		-- file so the list cannot silently go stale.
		local allowed_unresolved_sites = {
			-- register_hooks loops over RESCUE_INTERACTION_HOOK_PATHS records.
			["scripts/mods/BetterBots/revive_ability.lua:path"] = {
				"scripts/extension_systems/interaction/interactions/revive_interaction",
				"scripts/extension_systems/interaction/interactions/remove_net_interaction",
				"scripts/extension_systems/interaction/interactions/pull_up_interaction",
				"scripts/extension_systems/interaction/interactions/rescue_interaction",
			},
		}

		local function record_owner(target, path)
			local owners = owners_by_target[target]
			if not owners then
				owners = {}
				owners_by_target[target] = owners
			end

			for i = 1, #owners do
				if owners[i] == path then
					return
				end
			end

			owners[#owners + 1] = path
		end

		each_mod_source_file(function(path)
			local source = read_file(path)

			-- Collect `local IDENT = "LITERAL"` assignments so that
			-- `hook_require(IDENT, cb)` resolves to the underlying path.
			-- Without this step, wrapping the path in a module-local constant
			-- silently bypasses the duplicate check (as happened with #92 in
			-- weakspot_aim.lua before Codex caught the P0 at runtime).
			local local_string_consts = {}
			for ident, literal in source:gmatch('local%s+([%w_]+)%s*=%s*"([^"]+)"') do
				local_string_consts[ident] = literal
			end

			-- `local IDENT = { "a", CONST_B }` path lists, so that
			-- `hook_require(IDENT[i], cb)` resolves to every element. A table
			-- with any non-path entry is not a path list and stays unresolved.
			local local_path_lists = {}
			for ident, body in source:gmatch("local%s+([%w_]+)%s*=%s*(%b{})") do
				local entries = {}
				local is_path_list = true
				for raw_entry in body:sub(2, -2):gsub("%-%-[^\n]*", ""):gmatch("[^,]+") do
					local entry = trim(raw_entry)
					if entry ~= "" then
						local resolved = entry:match('^"([^"]+)"$') or local_string_consts[entry]
						if not resolved then
							is_path_list = false
							break
						end
						entries[#entries + 1] = resolved
					end
				end
				if is_path_list and #entries > 0 then
					local_path_lists[ident] = entries
				end
			end

			-- Every hook_require registration's path must resolve here. A path
			-- passed as a table element, loop variable, parameter or another
			-- file's constant used to be skipped silently, which hid the
			-- duplicate game_mode hook_require behind the cold-boot crash.
			local position = 1
			while true do
				local call_start, open_paren, name = source:find("%f[%w_]([%w_]*hook_require[%w_]*)%s*%(", position)
				if not call_start then
					break
				end

				local is_declaration = source
					:sub(math.max(1, call_start - 40), call_start - 1)
					:find("function%s+[%w_.:]*$") ~= nil
				if registration_call_names[name] and not is_declaration then
					local arg, next_position = read_call_argument(source, open_paren + 1)
					-- Skip the receiver of explicit-self calls: f(_mod, path, ...).
					if arg == "self" or arg == "_mod" then
						arg = read_call_argument(source, next_position)
					end
					local literal = arg and (arg:match('^"([^"]+)"$') or local_string_consts[arg])
					local list = arg and local_path_lists[arg:match("^([%w_]+)%[[%w_]+%]$") or ""]
					local enclosing
					for fn_name in source:sub(1, call_start):gmatch("function%s+([%w_.:]+)%s*%(") do
						enclosing = fn_name
					end

					if literal then
						record_owner(literal, path)
					elseif list then
						for i = 1, #list do
							record_owner(list[i], path)
						end
					elseif not (arg == "path" and forwarding_functions[enclosing]) then
						local allowed = allowed_unresolved_sites[path .. ":" .. tostring(arg)]
						if allowed then
							for _, allowed_target in ipairs(allowed) do
								assert.is_truthy(
									source:find('"' .. allowed_target .. '"', 1, true),
									path .. " no longer declares allowlisted hook_require path " .. allowed_target
								)
								record_owner(allowed_target, path)
							end
						else
							unresolved[#unresolved + 1] = path
								.. ":"
								.. line_for_position(source, call_start)
								.. ": "
								.. tostring(arg)
						end
					end
				end

				position = open_paren + 1
			end
		end)

		for target, owners in pairs(owners_by_target) do
			if #owners > 1 then
				table.sort(owners)
				duplicates[#duplicates + 1] = target .. " => " .. table.concat(owners, ", ")
			end
		end

		table.sort(duplicates)
		assert.same({}, duplicates)
		table.sort(unresolved)
		assert.same({}, unresolved)
	end)

	it("boots BetterBots.lua with the real module files through the runtime hook_require guard", function()
		local ok, err, registered_paths, duplicate_hooks, callback_errors = boot_betterbots_with_real_modules()

		assert.is_true(ok, tostring(err))

		local registered = {}
		for i = 1, #registered_paths do
			registered[registered_paths[i]] = (registered[registered_paths[i]] or 0) + 1
		end
		-- Real module register_hooks ran (not stubs), so their paths reached the guard.
		assert.equals(1, registered["scripts/managers/bot/bot_spawning"])
		assert.equals(1, registered["scripts/managers/stats/stats_manager"])
		assert.equals(1, registered["scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective"])
		assert.equals(1, registered["scripts/managers/game_mode/game_modes/game_mode_expedition"])
		assert.equals(1, registered["scripts/managers/game_mode/game_modes/game_mode_survival"])

		-- A second mod:hook on the same engine (obj, method) from two modules is
		-- silently dropped by DMF. The bt_random_utility_node callback hosts the
		-- evaluate dispatcher that once collided with a module's own hook.
		assert.is_nil(callback_errors["scripts/extension_systems/behavior/nodes/bt_random_utility_node"])
		table.sort(duplicate_hooks)
		assert.same({}, duplicate_hooks)
	end)

	it("requires production hook_require call sites to use eager cached-module replay", function()
		local bare_hook_require_sites = {}
		local allow_bare_hook_require = {
			["scripts/mods/BetterBots/BetterBots.lua:scripts/extension_systems/behavior/nodes/bt_random_utility_node"] = true,
		}

		each_mod_source_file(function(path)
			local source = read_file(path)

			for target in source:gmatch('[:%.]hook_require%(%s*"([^"]+)"') do
				local key = path .. ":" .. target
				if not allow_bare_hook_require[key] then
					bare_hook_require_sites[#bare_hook_require_sites + 1] = key
				end
			end

			local local_string_consts = {}
			for ident, literal in source:gmatch('local%s+([%w_]+)%s*=%s*"([^"]+)"') do
				local_string_consts[ident] = literal
			end
			for ident in source:gmatch("[:%.]hook_require%(%s*([%w_]+)[,%)]") do
				local target = local_string_consts[ident]
				if target then
					local key = path .. ":" .. target
					if not allow_bare_hook_require[key] then
						bare_hook_require_sites[#bare_hook_require_sites + 1] = key
					end
				elseif ident ~= "path" then
					local key = path .. ":" .. ident
					bare_hook_require_sites[#bare_hook_require_sites + 1] = key
				end
			end
		end)

		table.sort(bare_hook_require_sites)
		assert.same({}, bare_hook_require_sites)
	end)

	it("keeps hook_require_now patch-state caches persistent across hot reload", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")

		assert.is_truthy(source:find('_persistent_weak_table%("bb_patched_ability_templates"', 1))
		assert.is_truthy(source:find('_persistent_weak_table%("bb_patched_weapon_templates"', 1))
		assert.is_truthy(source:find('_persistent_weak_table%("bb_patched_weapon_templates_ranged"', 1))
	end)

	it("warns hook install failures instead of echoing them as chat-only messages", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")

		assert.is_nil(source:find('mod:echo%("BetterBots: [^"]*hook install failed', 1))
		assert.is_truthy(source:find('mod:warning%("BetterBots: [^"]*hook install failed', 1))
	end)

	it("requires leaf hook_require_now shims to warn on fallback and preserve real callsites", function()
		local offenders = {}

		each_mod_source_file(function(path)
			local source = read_file(path)
			if source:find("local function _hook_require_now", 1, true) then
				if not source:find("hook_require_now_missing", 1, true) then
					offenders[#offenders + 1] = path .. ":missing warning"
				end
				if not source:find("hook_require_now%(_mod, path, callback, 4%)", 1) then
					offenders[#offenders + 1] = path .. ":missing caller-level override"
				end
			end
		end)

		table.sort(offenders)
		assert.same({}, offenders)
	end)

	it("does not hide hook_require_now installer failures behind pcall require", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")

		assert.is_nil(source:find("pcall%(require", 1))
		assert.is_truthy(source:find("package%.loaded%[path%]", 1))
	end)

	it("guards hook_require registration against same-path clobbers at runtime", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")

		-- The raw DMF function must be stashed on the shared mod table so repeated script
		-- executions (hot reload) don't recursively wrap the previous guard.
		assert.is_truthy(source:find("mod%._raw_hook_require = mod%.hook_require", 1))
		assert.is_truthy(source:find("local _original_hook_require = mod%._raw_hook_require", 1))
		assert.is_truthy(source:find("local _hook_require_callsite_by_path = {}", 1, true))
		assert.is_truthy(source:find("BetterBots duplicate hook_require for %%s", 1))
	end)

	it("rejects duplicate DMF method hook ownership across BetterBots source files", function()
		local allowed_duplicates = {
			-- Test-only legacy helpers kept beside the production consolidated
			-- BotPerceptionExtension dispatcher; BetterBots.lua owns runtime install.
			["BotPerceptionExtension::_update_target_enemy"] = true,
		}
		local owners_by_target_method = {}
		local duplicates = {}

		each_mod_source_file(function(path)
			local source = read_file(path)
			for _, hook in ipairs(collect_method_hooks(path, source)) do
				local key = hook.target .. "::" .. hook.method_name
				local owners = owners_by_target_method[key]
				if not owners then
					owners = {}
					owners_by_target_method[key] = owners
				end

				owners[#owners + 1] = string.format("%s:%d:%s", hook.path, hook.line, hook.hook_type)
			end
		end)

		for key, owners in pairs(owners_by_target_method) do
			if #owners > 1 and not allowed_duplicates[key] then
				table.sort(owners)
				duplicates[#duplicates + 1] = key .. " => " .. table.concat(owners, ", ")
			end
		end

		table.sort(duplicates)
		assert.same({}, duplicates)
	end)

	it("keeps mod-local helper loading in BetterBots.lua instead of leaf modules", function()
		each_mod_source_file(function(path)
			if path ~= "scripts/mods/BetterBots/BetterBots.lua" then
				local handle = assert(io.open(path, "r"))
				local source = assert(handle:read("*a"))
				handle:close()

				assert.is_nil(
					source:find('require%("scripts/mods/BetterBots/', 1),
					path .. " must not require BetterBots local modules directly"
				)
				assert.is_nil(
					source:find('dofile%("scripts/mods/BetterBots/', 1),
					path .. " must not dofile BetterBots local modules directly"
				)
			end
		end)
	end)

	it("routes startup debug chatter through the log-level gate instead of unconditional echo", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_nil(source:find('mod:echo%("BetterBots DEBUG: logging enabled %(level=', 1))
		assert.is_truthy(source:find('_debug_log%(%s*"startup:logging"', 1))
	end)

	it("keeps the startup banner free of hardcoded module counts", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('mod:echo%("BetterBots loaded"%)', 1))
		assert.is_nil(source:find('mod:echo%("BetterBots loaded %(', 1))
		assert.is_nil(source:find("local _MODULE_COUNT =", 1, true))
	end)

	it("emits an install log for the consolidated bt_bot_melee_action hook", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('"hook_require:bt_bot_melee_action"', 1))
	end)

	it("keeps BotBehaviorExtension hook_require consolidated in BetterBots.lua", function()
		local main_source = read_file("scripts/mods/BetterBots/BetterBots.lua")
		local revive_source = read_file("scripts/mods/BetterBots/revive_ability.lua")

		local hook_pattern = 'hook_require_now%("scripts/extension_systems/behavior/bot_behavior_extension"'
		local main_count = 0
		for _ in main_source:gmatch(hook_pattern) do
			main_count = main_count + 1
		end
		local revive_count = 0
		for _ in revive_source:gmatch(hook_pattern) do
			revive_count = revive_count + 1
		end

		assert.equals(1, main_count)
		assert.equals(0, revive_count)
		assert.is_truthy(main_source:find("ReviveAbility%.on_refresh_destination", 1))
		assert.is_truthy(main_source:find("MulePickup%.on_refresh_destination", 1))
	end)

	it("restores session-scoped EventLog behavior on bootstrap after hot reload", function()
		local saved_mods = rawget(_G, "Mods")
		local event_log = dofile("scripts/mods/BetterBots/event_log.lua")

		_G.Mods = {
			lua = {
				io = {
					open = function()
						return nil
					end,
				},
				os = {
					execute = function() end,
					time = function()
						return 123
					end,
				},
			},
		}

		event_log._reset()

		local harness = make_bootstrap_harness({
			Debug = {
				collect_alive_bots = function()
					return { { unit = "bot_unit_1" } }
				end,
			},
			EventLog = event_log,
		})

		harness.mod:set("enable_event_log", true)
		harness:load()

		assert.is_true(event_log.is_enabled())
		assert.are.equal(0, #event_log._get_buffer())
		event_log.emit({ event = "probe" })
		assert.are.equal(1, #event_log._get_buffer())

		_G.Mods = saved_mods
	end)

	it("persists /bb_reset through DMF instead of the BetterBots mod object", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('rawget%(_G, "dmf"%)', 1))
		assert.is_truthy(source:find('type%(dmf_module%.save_unsaved_settings_to_file%) == "function"', 1))
		assert.is_truthy(source:find("dmf_module%.save_unsaved_settings_to_file%(", 1))
		assert.is_nil(source:find("mod%.save_unsaved_settings_to_file", 1))
		assert.is_nil(source:find("mod:save_unsaved_settings_to_file", 1))
	end)

	it("reports /bb_reset persistence failures instead of claiming success", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find("local save_ok", 1, true))
		assert.is_truthy(source:find("saving to disk failed", 1, true))
	end)

	it("refreshes human-likeness BotSettings patch when setting changes", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find("function mod%.on_setting_changed%(setting_id%)", 1))
		assert.is_truthy(source:find("local TIMING_SETTING_IDS = {", 1, true))
		assert.is_truthy(source:find("human_timing_profile = true", 1, true))
		assert.is_truthy(source:find("human_timing_opportunistic_jitter_max_ms = true", 1, true))
		assert.is_truthy(source:find("if TIMING_SETTING_IDS%[setting_id%] then", 1))
		assert.is_truthy(source:find("HumanLikeness%.patch_bot_settings%(", 1))
		assert.is_nil(source:find('if setting_id == "enable_human_likeness" then', 1, true))
	end)

	it("eagerly patches BotSettings in case bot_settings was already required", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('mod:hook_require_now%("scripts/settings/bot/bot_settings"', 1))
	end)

	it("refreshes live mule pickup state when the grimoire setting changes", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('if setting_id == "enable_bot_grimoire_pickup" then', 1, true))
		assert.is_truthy(source:find("MulePickup%.patch_pickups%(", 1))
		assert.is_truthy(source:find("MulePickup%.sync_live_bot_groups%(", 1))
	end)

	it("exposes the full 0-100 bot ranged ammo slider and warp peril slider in DMF settings", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots_data.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('make_numeric("bot_ranged_ammo_threshold", { 0, 100 }, 5)', 1, true))
		assert.is_truthy(source:find('make_numeric("warp_weapon_peril_threshold", { 0, 100 }, 1)', 1, true))
	end)

	it("surfaces weapon-special behavior in the melee and ranged settings copy", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots_localization.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find("supported melee weapon specials", 1, true))
		assert.is_truthy(source:find("supported shotgun special shells", 1, true))
		assert.is_truthy(source:find("warp_weapon_peril_threshold = {", 1, true))
	end)

	it("keeps settings UI organized through behavior-focused groups", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots_data.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find("local DEFAULTS = Settings.DEFAULTS", 1, true))
		assert.is_truthy(source:find("local function make_slot_dropdown", 1, true))
		assert.is_truthy(source:find("local function make_checkbox", 1, true))
		local team_setup_index = assert(source:find('setting_id = "bot_profiles_group"', 1, true))
		local abilities_index = assert(source:find('setting_id = "abilities_group"', 1, true))
		local combat_index = assert(source:find('setting_id = "bot_feature_toggles_group"', 1, true))
		local support_index = assert(source:find('setting_id = "bot_tuning_group"', 1, true))
		local diagnostics_index = assert(source:find('setting_id = "diagnostics_group"', 1, true))
		assert.is_true(team_setup_index < abilities_index)
		assert.is_true(abilities_index < combat_index)
		assert.is_true(combat_index < support_index)
		assert.is_true(support_index < diagnostics_index)
		assert.is_nil(source:find('setting_id = "healing_deferral_group"', 1, true))
		assert.is_truthy(source:find("make_slot_dropdown%(1, DEFAULTS%.bot_slot_1_profile%)"))
		assert.is_truthy(source:find("make_slot_dropdown%(5, DEFAULTS%.bot_slot_5_profile%)"))
		assert.is_truthy(source:find('setting_id = "bot_weapon_quality"', 1, true))
		assert.is_truthy(source:find('setting_id = "bot_survivability_profile"', 1, true))
		assert.is_truthy(source:find('make_checkbox("enable_bot_incoming_damage_reduction")', 1, true))
		assert.is_truthy(source:find('make_checkbox("enable_melee_improvements", {', 1, true))
		assert.is_truthy(source:find('make_checkbox("enable_ammo_policy", {', 1, true))
		assert.is_truthy(source:find('make_checkbox("enable_charge_nav_validation")', combat_index, true))
		local diagnostics_body = source:sub(diagnostics_index)
		assert.is_nil(diagnostics_body:find('make_checkbox("enable_charge_nav_validation")', 1, true))
		assert.is_nil(source:find('setting_id = "bot_slots_core_group"', 1, true))
		assert.is_nil(source:find('setting_id = "bot_slots_tertium_group"', 1, true))
		assert.is_truthy(source:find('text = "behavior_profile_testing", value = "testing"', 1, true))
		local loc_handle = assert(io.open("scripts/mods/BetterBots/BetterBots_localization.lua", "r"))
		local localization = assert(loc_handle:read("*a"))
		loc_handle:close()
		assert.is_truthy(localization:find('en = title("Combat Abilities")', 1, true))
		assert.is_truthy(localization:find('en = title("Combat Behavior")', 1, true))
		assert.is_truthy(localization:find('en = title("Support & Pickups")', 1, true))
		assert.is_truthy(localization:find('en = title("Bot Team Setup")', 1, true))
		assert.is_truthy(localization:find('en = "Prevent unsafe charge paths"', 1, true))
		assert.is_truthy(localization:find('bot_weapon_quality = {%s*en = "Bot weapon quality"', 1))
		assert.is_nil(localization:find("bot_slots_core_group = {", 1, true))
		assert.is_nil(localization:find("bot_slots_tertium_group = {", 1, true))
		assert.is_truthy(localization:find('bot_weapon_quality_max = {%s*en = "Max %(fully upgraded%)"', 1))
		assert.is_nil(localization:find("vanilla"))
		assert.is_nil(localization:find("Game default", 1, true))
		assert.is_nil(localization:find("Bot Tweaks", 1, true))
		assert.is_nil(localization:find("Bot Tuning", 1, true))
		assert.is_nil(localization:find("Healing Priority", 1, true))
	end)

	it("centralizes combat ability identity instead of duplicating veteran sniffers", function()
		local function read(path)
			local handle = assert(io.open(path, "r"))
			local source = assert(handle:read("*a"))
			handle:close()
			return source
		end

		local settings = read("scripts/mods/BetterBots/settings.lua")
		local heuristics = read("scripts/mods/BetterBots/heuristics.lua")
		local revive = read("scripts/mods/BetterBots/revive_ability.lua")

		assert.is_nil(settings:find("local function _veteran_class_tag", 1, true))
		assert.is_nil(heuristics:find("local function _resolve_veteran_class_tag", 1, true))
		assert.is_nil(revive:find("local function _combat_ability_name", 1, true))
	end)

	it("heuristics_context.lua uses breed.ranged for ranged_count (not tags.ranged)", function()
		local handle = assert(io.open("scripts/mods/BetterBots/heuristics_context.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_nil(
			source:find('_is_tagged%(tags, "ranged"%)'),
			"ranged_count must use enemy_breed.ranged, not _is_tagged(tags, 'ranged')"
		)
		assert.is_not_nil(
			source:find("enemy_breed%.ranged"),
			"ranged_count classification must check enemy_breed.ranged"
		)
	end)

	describe("cross-module category drift guard", function()
		local function extract_table_keys(source, table_name)
			local block = source:match("local%s+" .. table_name .. "%s*=%s*(%b{})")
			assert.is_not_nil(block, "could not find '" .. table_name .. "' in source")
			local keys = {}
			-- Match bare identifiers on the LHS of '=' (not inside ["string"] form)
			for key in block:gmatch("([%w_]+)%s*=") do
				keys[key] = true
			end
			return keys
		end

		it("TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY keys all exist in team_cooldown CATEGORY_MAP", function()
			local identity_source = read_file("scripts/mods/BetterBots/combat_ability_identity.lua")
			local team_source = read_file("scripts/mods/BetterBots/team_cooldown.lua")

			local identity_keys = extract_table_keys(identity_source, "TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY")
			local team_keys = extract_table_keys(team_source, "CATEGORY_MAP")

			assert.is_true(next(identity_keys) ~= nil, "identity TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY is empty")
			assert.is_true(next(team_keys) ~= nil, "team_cooldown CATEGORY_MAP is empty")

			for key in pairs(identity_keys) do
				assert.is_true(
					team_keys[key] == true,
					"combat_ability_identity.TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY key '"
						.. key
						.. "' is missing from team_cooldown.CATEGORY_MAP — drift detected"
				)
			end

			-- Inverse: team_cooldown CATEGORY_MAP entries that look like semantic keys
			-- (not raw engine templates) should be known to the identity module.
			for key in pairs(team_keys) do
				assert.is_true(
					identity_keys[key] == true,
					"team_cooldown.CATEGORY_MAP key '"
						.. key
						.. "' is missing from combat_ability_identity.TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY — drift detected"
				)
			end
		end)

		it("CATEGORY_SETTING_BY_SEMANTIC_KEY entries match settings.lua CATEGORY_* tables", function()
			local Settings = dofile("scripts/mods/BetterBots/settings.lua")
			local identity_source = read_file("scripts/mods/BetterBots/combat_ability_identity.lua")

			local identity_keys = extract_table_keys(identity_source, "CATEGORY_SETTING_BY_SEMANTIC_KEY")
			assert.is_true(next(identity_keys) ~= nil, "CATEGORY_SETTING_BY_SEMANTIC_KEY is empty")

			local settings_union = {}
			assert.is_not_nil(Settings._CATEGORY_TABLES, "settings._CATEGORY_TABLES not exposed")
			for _, tbl in pairs(Settings._CATEGORY_TABLES) do
				for template_name in pairs(tbl) do
					settings_union[template_name] = true
				end
			end

			-- Forward: every non-veteran semantic key in the identity module must appear
			-- in at least one of settings.lua's CATEGORY_* tables. Veteran shared templates
			-- (veteran_combat_ability_stance/shout) are resolved by the identity module
			-- itself and intentionally absent from the settings tables.
			for key in pairs(identity_keys) do
				if not key:match("^veteran_") then
					assert.is_true(
						settings_union[key] == true,
						"combat_ability_identity semantic key '"
							.. key
							.. "' is missing from settings.lua CATEGORY_* tables — drift detected"
					)
				end
			end

			-- Inverse: every template in the settings CATEGORY_* tables must have a
			-- category_setting_id entry in the identity module.
			for template_name in pairs(settings_union) do
				assert.is_true(
					identity_keys[template_name] == true,
					"settings.lua CATEGORY_* template '"
						.. template_name
						.. "' is missing from combat_ability_identity.CATEGORY_SETTING_BY_SEMANTIC_KEY — drift detected"
				)
			end
		end)
	end)

	describe("widget parity guard", function()
		it("surfaces the new human-likeness profile widgets and localization keys", function()
			local data_source = read_file("scripts/mods/BetterBots/BetterBots_data.lua")
			local localization_source = read_file("scripts/mods/BetterBots/BetterBots_localization.lua")

			assert.is_truthy(data_source:find('setting_id = "human_timing_profile"', 1, true))
			assert.is_truthy(data_source:find('setting_id = "pressure_leash_profile"', 1, true))
			assert.is_truthy(data_source:find('text = "human_timing_profile_auto", value = "auto"', 1, true))
			assert.is_truthy(data_source:find('text = "pressure_leash_profile_auto", value = "auto"', 1, true))
			assert.is_nil(data_source:find('setting_id = "enable_human_likeness"', 1, true))
			assert.is_truthy(data_source:find("show_widgets = { 1, 2, 3, 4, 5, 6, 7 }", 1, true))
			assert.is_truthy(data_source:find("show_widgets = { 1, 2, 3, 4 }", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_description = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_auto = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_off = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_fast = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_medium = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_slow = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_custom = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_reaction_min_description = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_reaction_max_description = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_defensive_jitter_min_ms_description = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_defensive_jitter_max_ms_description = {", 1, true))
			assert.is_truthy(
				localization_source:find("human_timing_opportunistic_jitter_min_ms_description = {", 1, true)
			)
			assert.is_truthy(
				localization_source:find("human_timing_opportunistic_jitter_max_ms_description = {", 1, true)
			)
			assert.is_truthy(localization_source:find("pressure_leash_profile = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_description = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_auto = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_off = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_light = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_medium = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_strong = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_custom = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_start_rating_description = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_full_rating_description = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_scale_percent_description = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_floor_m_description = {", 1, true))
		end)

		it("every widget setting_id has a matching Settings.DEFAULTS entry and vice versa", function()
			local Settings = dofile("scripts/mods/BetterBots/settings.lua")
			local data_source = read_file("scripts/mods/BetterBots/BetterBots_data.lua")

			-- Extract all setting_id string literals from the widget definitions.
			-- Skip fragment strings that are part of Lua concatenations (..) used by
			-- factory functions like make_slot_dropdown — those are synthesized below.
			local widget_ids = {}
			for prefix, setting_id, suffix in data_source:gmatch('([%.]?)setting_id%s*=%s*"([^"]+)"([^,}]*)') do
				local is_concat_fragment = suffix:find("%.%.") ~= nil
				if not is_concat_fragment and not setting_id:match("_group$") and prefix ~= "." then
					widget_ids[setting_id] = true
				end
			end

			-- Synthesized slot dropdowns are generated by make_slot_dropdown(1..5) and
			-- only appear in the source as 'bot_slot_" .. tostring(slot) .. "_profile'.
			-- Detect the factory call and inject the expected ids.
			if data_source:find("make_slot_dropdown%(%s*1%s*,") then
				for slot = 1, 5 do
					widget_ids["bot_slot_" .. slot .. "_profile"] = true
				end
			end
			-- make_numeric("foo", ...) is already covered by the setting_id regex pattern
			-- because make_numeric passes the id through as a string literal at call site.
			for setting_id in data_source:gmatch('make_numeric%(%s*"([^"]+)"') do
				widget_ids[setting_id] = true
			end
			for setting_id in data_source:gmatch('make_checkbox%(%s*"([^"]+)"') do
				widget_ids[setting_id] = true
			end

			assert.is_true(next(widget_ids) ~= nil, "no widget setting_ids discovered in BetterBots_data.lua")

			-- Forward: every widget id must map to a DEFAULTS entry
			for id in pairs(widget_ids) do
				assert.is_not_nil(
					Settings.DEFAULTS[id],
					"widget setting_id '" .. id .. "' has no matching entry in Settings.DEFAULTS"
				)
			end

			-- Inverse: every DEFAULTS key must have a matching widget
			for id in pairs(Settings.DEFAULTS) do
				assert.is_true(
					widget_ids[id] == true,
					"Settings.DEFAULTS['" .. id .. "'] has no matching widget in BetterBots_data.lua"
				)
			end
		end)
	end)

	it("engagement_leash module loads without error", function()
		local ok, result = pcall(dofile, "scripts/mods/BetterBots/engagement_leash.lua")
		assert.is_true(ok, "engagement_leash.lua failed to load: " .. tostring(result))
		assert.is_not_nil(result)
		assert.is_not_nil(result.init)
		assert.is_not_nil(result.register_hooks)
		assert.is_not_nil(result.compute_effective_leash)
		assert.is_not_nil(result.record_charge)
		assert.is_not_nil(result.is_movement_ability)
	end)
	it("passes split heuristics modules into Heuristics.init", function()
		local harness = make_bootstrap_harness()
		harness:load()

		local heuristics_init = find_named_call(harness.init_calls, "Heuristics")

		assert.equals(harness.modules.HeuristicsContext, heuristics_init.deps.context_module)
		assert.equals(harness.modules.HeuristicsVeteran, heuristics_init.deps.veteran_module)
		assert.equals(harness.modules.HeuristicsZealot, heuristics_init.deps.zealot_module)
		assert.equals(harness.modules.HeuristicsPsyker, heuristics_init.deps.psyker_module)
		assert.equals(harness.modules.HeuristicsOgryn, heuristics_init.deps.ogryn_module)
		assert.equals(harness.modules.HeuristicsArbites, heuristics_init.deps.arbites_module)
		assert.equals(harness.modules.HeuristicsHiveScum, heuristics_init.deps.hive_scum_module)
		assert.equals(harness.modules.HeuristicsSkitarii, heuristics_init.deps.skitarii_module)
		assert.equals(harness.modules.HeuristicsSisters, heuristics_init.deps.sisters_module)
		assert.equals(harness.modules.HeuristicsGrenade, heuristics_init.deps.grenade_module)
	end)
end)

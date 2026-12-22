-- Loads BetterBots modules and wires the cross-module dependency graph.
-- BetterBots.lua stays responsible for DMF entrypoints; this owns startup order.
local M = {}

local MODULE_ROOT = "BetterBots/scripts/mods/BetterBots/"

local function load_module(mod, filename)
	local module = mod:io_dofile(MODULE_ROOT .. filename)
	assert(module, "BetterBots: failed to load " .. filename .. " module")

	return module
end

local function solo_play_mod_active()
	local get_mod = rawget(_G, "get_mod")
	if not get_mod then
		return false
	end

	local ok, solo_play_mod = pcall(get_mod, "SoloPlay")
	if not (ok and solo_play_mod and solo_play_mod.is_soloplay) then
		return false
	end

	local active_ok, active = pcall(solo_play_mod.is_soloplay)

	return active_ok and active == true
end

local function singleplay_host_type()
	local multiplayer_session = Managers and Managers.multiplayer_session
	if not (multiplayer_session and multiplayer_session.host_type) then
		return false
	end

	local ok, host_type = pcall(multiplayer_session.host_type, multiplayer_session)

	return ok and (host_type == "singleplay" or host_type == "singleplay_backend_session")
end

local function local_solo_session()
	if solo_play_mod_active() or singleplay_host_type() then
		return true
	end

	local game_mode_manager = Managers and Managers.state and Managers.state.game_mode
	local settings = game_mode_manager and game_mode_manager.settings and game_mode_manager:settings() or nil

	return settings and settings.host_singleplay == true or false
end

function M.load_and_init(ctx)
	local mod = ctx.mod
	local modules = {
		LogLevels = ctx.LogLevels,
		SharedRules = ctx.SharedRules,
		CombatAbilityIdentity = ctx.CombatAbilityIdentity,
		BotTargeting = ctx.BotTargeting,
		TeamCooldown = ctx.TeamCooldown,
	}

	modules.MetaData = load_module(mod, "meta_data")
	modules.Settings = load_module(mod, "settings")
	modules.HeuristicsContext = load_module(mod, "heuristics_context")
	modules.HeuristicsVeteran = load_module(mod, "heuristics_veteran")
	modules.HeuristicsZealot = load_module(mod, "heuristics_zealot")
	modules.HeuristicsPsyker = load_module(mod, "heuristics_psyker")
	modules.HeuristicsOgryn = load_module(mod, "heuristics_ogryn")
	modules.HeuristicsArbites = load_module(mod, "heuristics_arbites")
	modules.HeuristicsHiveScum = load_module(mod, "heuristics_hive_scum")
	modules.HeuristicsSkitarii = load_module(mod, "heuristics_skitarii")
	modules.HeuristicsSisters = load_module(mod, "heuristics_sisters")
	modules.HeuristicsGrenade = load_module(mod, "heuristics_grenade")
	modules.Heuristics = load_module(mod, "heuristics")
	modules.ItemProfiles = load_module(mod, "item_profiles")
	modules.ItemFallback = load_module(mod, "item_fallback")
	modules.AreaPlacement = load_module(mod, "area_placement")
	modules.ChargeTracker = load_module(mod, "charge_tracker")
	modules.GestaltInjector = load_module(mod, "gestalt_injector")
	modules.UpdateDispatcher = load_module(mod, "update_dispatcher")
	modules.Debug = load_module(mod, "debug")
	modules.EventLog = load_module(mod, "event_log")
	modules.ScenarioDefinitions = load_module(mod, "scenario_definitions")
	modules.ScenarioHarness = load_module(mod, "scenario_harness")
	modules.Autopilot = load_module(mod, "autopilot")
	modules.HazardAvoidance = load_module(mod, "hazard_avoidance")
	modules.Perf = load_module(mod, "perf")
	modules.Sprint = load_module(mod, "sprint")
	modules.MeleeMetaData = load_module(mod, "melee_meta_data")
	modules.MeleeSpecialPolicies = load_module(mod, "melee_special_policies")
	modules.MeleeAttackChoice = load_module(mod, "melee_attack_choice")
	modules.RangedMetaData = load_module(mod, "ranged_meta_data")
	modules.TargetSelection = load_module(mod, "target_selection")
	modules.Poxburster = load_module(mod, "poxburster")
	modules.SmartTargeting = load_module(mod, "smart_targeting")
	modules.AnimationGuard = load_module(mod, "animation_guard")
	modules.AirlockGuard = load_module(mod, "airlock_guard")
	modules.SuppressionGuard = load_module(mod, "suppression_guard")
	modules.VfxSuppression = load_module(mod, "vfx_suppression")
	modules.WeaponActionLogging = load_module(mod, "weapon_action_logging")
	modules.WeaponActionShoot = load_module(mod, "weapon_action_shoot")
	modules.WeaponActionVoidblast = load_module(mod, "weapon_action_voidblast")
	modules.WeaponAction = load_module(mod, "weapon_action")
	modules.RangedSpecialAction = load_module(mod, "ranged_special_action")
	modules.SustainedFire = load_module(mod, "sustained_fire")
	modules.ConditionPatch = load_module(mod, "condition_patch")
	modules.AbilityQueue = load_module(mod, "ability_queue")
	modules.GrenadeFallback = load_module(mod, "grenade_fallback")
	modules.GrenadeProfiles = load_module(mod, "grenade_profiles")
	modules.GrenadeAim = load_module(mod, "grenade_aim")
	modules.GrenadeRuntime = load_module(mod, "grenade_runtime")
	modules.GrenadeTactics = load_module(mod, "grenade_tactics")
	modules.PingSystem = load_module(mod, "ping_system")
	modules.CompanionTag = load_module(mod, "companion_tag")
	modules.HealingDeferral = load_module(mod, "healing_deferral")
	modules.AmmoPolicy = load_module(mod, "ammo_policy")
	modules.ComWheelResponse = load_module(mod, "com_wheel_response")
	modules.MulePickup = load_module(mod, "mule_pickup")
	modules.MaterialPickup = load_module(mod, "material_pickup")
	modules.BotTeammates = load_module(mod, "bot_teammates")
	modules.PocketablePickup = load_module(mod, "pocketable_pickup")
	modules.ServoSkullOrder = load_module(mod, "servo_skull_order")
	modules.ServoSkullHack = load_module(mod, "servo_skull_hack")
	modules.SmartTagOrders = load_module(mod, "smart_tag_orders")
	modules.BotProfileTemplates = load_module(mod, "bot_profile_templates").load(function(filename)
		return load_module(mod, filename)
	end)
	modules.PlayerAdaptation = load_module(mod, "player_adaptation")
	modules.OutfitTiers = load_module(mod, "outfit_tiers")
	modules.UserProfiles = load_module(mod, "user_profiles")
	modules.BotProfiles = load_module(mod, "bot_profiles")
	modules.BotCompensation = load_module(mod, "bot_compensation")
	modules.HumanLikeness = load_module(mod, "human_likeness")
	modules.CombatStats = load_module(mod, "combat_stats")
	modules.SkillAdaptation = load_module(mod, "skill_adaptation")
	modules.BotPerformance = load_module(mod, "bot_performance")
	modules.SkillReportTemplate = load_module(mod, "skill_report_template")
	modules.SkillReport = load_module(mod, "skill_report")
	modules.SkillHistory = load_module(mod, "skill_history")
	modules.TargetTypeHysteresis = load_module(mod, "target_type_hysteresis")
	modules.WeakspotAim = load_module(mod, "weakspot_aim")
	modules.RangedEngagement = load_module(mod, "ranged_engagement")
	modules.ChargeNavValidation = load_module(mod, "charge_nav_validation")
	modules.EngagementLeash = load_module(mod, "engagement_leash")
	modules.TimedDodge = load_module(mod, "timed_dodge")
	modules.PerfectBlock = load_module(mod, "perfect_block")
	modules.FriendlyZones = load_module(mod, "friendly_zones")
	modules.CoverSeeking = load_module(mod, "cover_seeking")
	modules.FormationSpacing = load_module(mod, "formation_spacing")
	modules.ReviveAbility = load_module(mod, "revive_ability")
	modules.RevivePriority = load_module(mod, "revive_priority")
	modules.SistersAbilities = load_module(mod, "sisters_abilities")
	modules.SkillDashboardDefinitions = load_module(mod, "skill_dashboard_definitions")
	modules.SkillDashboard = load_module(mod, "skill_dashboard")

	local Settings = modules.Settings
	local CombatAbilityIdentity = modules.CombatAbilityIdentity
	local BotTargeting = modules.BotTargeting
	local SharedRules = modules.SharedRules
	local TeamCooldown = modules.TeamCooldown
	local MetaData = modules.MetaData
	local Heuristics = modules.Heuristics
	local HeuristicsContext = modules.HeuristicsContext
	local HeuristicsVeteran = modules.HeuristicsVeteran
	local HeuristicsZealot = modules.HeuristicsZealot
	local HeuristicsPsyker = modules.HeuristicsPsyker
	local HeuristicsOgryn = modules.HeuristicsOgryn
	local HeuristicsArbites = modules.HeuristicsArbites
	local HeuristicsHiveScum = modules.HeuristicsHiveScum
	local HeuristicsSkitarii = modules.HeuristicsSkitarii
	local HeuristicsSisters = modules.HeuristicsSisters
	local HeuristicsGrenade = modules.HeuristicsGrenade
	local ItemProfiles = modules.ItemProfiles
	local ItemFallback = modules.ItemFallback
	local AreaPlacement = modules.AreaPlacement
	local ChargeTracker = modules.ChargeTracker
	local GestaltInjector = modules.GestaltInjector
	local UpdateDispatcher = modules.UpdateDispatcher
	local Debug = modules.Debug
	local EventLog = modules.EventLog
	local ScenarioHarness = modules.ScenarioHarness
	local Autopilot = modules.Autopilot
	local HazardAvoidance = modules.HazardAvoidance
	local Perf = modules.Perf
	local Sprint = modules.Sprint
	local MeleeMetaData = modules.MeleeMetaData
	local MeleeAttackChoice = modules.MeleeAttackChoice
	local RangedMetaData = modules.RangedMetaData
	local TargetSelection = modules.TargetSelection
	local Poxburster = modules.Poxburster
	local SmartTargeting = modules.SmartTargeting
	local AnimationGuard = modules.AnimationGuard
	local AirlockGuard = modules.AirlockGuard
	local SuppressionGuard = modules.SuppressionGuard
	local VfxSuppression = modules.VfxSuppression
	local WeaponActionLogging = modules.WeaponActionLogging
	local WeaponActionShoot = modules.WeaponActionShoot
	local WeaponActionVoidblast = modules.WeaponActionVoidblast
	local WeaponAction = modules.WeaponAction
	local RangedSpecialAction = modules.RangedSpecialAction
	local SustainedFire = modules.SustainedFire
	local ConditionPatch = modules.ConditionPatch
	local AbilityQueue = modules.AbilityQueue
	local GrenadeFallback = modules.GrenadeFallback
	local GrenadeProfiles = modules.GrenadeProfiles
	local GrenadeAim = modules.GrenadeAim
	local GrenadeRuntime = modules.GrenadeRuntime
	local GrenadeTactics = modules.GrenadeTactics
	local PingSystem = modules.PingSystem
	local CompanionTag = modules.CompanionTag
	local HealingDeferral = modules.HealingDeferral
	local AmmoPolicy = modules.AmmoPolicy
	local ComWheelResponse = modules.ComWheelResponse
	local MulePickup = modules.MulePickup
	local MaterialPickup = modules.MaterialPickup
	local BotTeammates = modules.BotTeammates
	local PocketablePickup = modules.PocketablePickup
	local ServoSkullOrder = modules.ServoSkullOrder
	local ServoSkullHack = modules.ServoSkullHack
	local SmartTagOrders = modules.SmartTagOrders
	local BotProfileTemplates = modules.BotProfileTemplates
	local BotProfiles = modules.BotProfiles
	local BotCompensation = modules.BotCompensation
	local HumanLikeness = modules.HumanLikeness
	local SkillAdaptation = modules.SkillAdaptation
	local TargetTypeHysteresis = modules.TargetTypeHysteresis
	local WeakspotAim = modules.WeakspotAim
	local RangedEngagement = modules.RangedEngagement
	local ChargeNavValidation = modules.ChargeNavValidation
	local EngagementLeash = modules.EngagementLeash
	local TimedDodge = modules.TimedDodge
	local PerfectBlock = modules.PerfectBlock
	local ReviveAbility = modules.ReviveAbility
	local SistersAbilities = modules.SistersAbilities

	CombatAbilityIdentity.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
	})

	Settings.init({
		mod = mod,
		combat_ability_identity = CombatAbilityIdentity,
	})
	if Settings.migrate_legacy_slot_defaults() then
		mod:echo("BetterBots: bot slots now pick random builds. Choose fixed builds in the mod options.")
	end
	Settings.migrate_bot_progression()

	-- User-authored bot profiles (#84): read and checked once at load, warnings for invalid ones.
	local user_profiles_mods_lua = rawget(_G, "Mods")
	local user_profiles_cjson = rawget(_G, "cjson")
	modules.UserProfiles.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		io = user_profiles_mods_lua and user_profiles_mods_lua.lua and user_profiles_mods_lua.lua.io,
		os = user_profiles_mods_lua and user_profiles_mods_lua.lua and user_profiles_mods_lua.lua.os,
		json_decode = user_profiles_cjson and user_profiles_cjson.decode,
		profile_templates = BotProfileTemplates,
	})
	modules.UserProfiles.load()

	BotProfiles.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		profile_templates = BotProfileTemplates,
		player_adaptation = modules.PlayerAdaptation,
		outfit_tiers = modules.OutfitTiers,
		bot_progression = Settings.bot_progression,
		user_profiles = modules.UserProfiles,
	})

	BotCompensation.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_config_identifier_override = Settings.bot_config_identifier_override,
		bot_compensation_buff_enabled = Settings.bot_compensation_buff_enabled,
		bot_incoming_damage_reduction_enabled = Settings.bot_incoming_damage_reduction_enabled,
	})

	-- Version stamps for mission records. APPLICATION_SETTINGS is Application.settings()
	-- (boot_state_set_globals.lua:24); game_version and content_revision are what the game
	-- reports in telemetry (telemetry_settings.lua:60-62), with LOCAL_CONTENT_REVISION as the
	-- content fallback (boot_init.lua:29-31).
	local function record_versions()
		local app_settings = rawget(_G, "APPLICATION_SETTINGS")
		local content_revision = app_settings and app_settings.content_revision or rawget(_G, "LOCAL_CONTENT_REVISION")
		return {
			betterbots_version = ctx.MOD_VERSION,
			game_version = app_settings and app_settings.game_version and tostring(app_settings.game_version) or nil,
			game_content_revision = content_revision and tostring(content_revision) or nil,
		}
	end

	-- Bot performance records ride on the mission records, so either toggle tracks.
	local function mission_tracking_enabled()
		return Settings.is_feature_enabled("skill_tracking") or Settings.is_feature_enabled("bot_performance_tracking")
	end

	modules.BotPerformance.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		unit_label = Debug.unit_label,
		fixed_time = ctx.fixed_time,
		is_enabled = function()
			return Settings.is_feature_enabled("bot_performance_tracking")
		end,
		counter_names = modules.CombatStats.COUNTERS,
		defaults = Settings.DEFAULTS,
		resolve_preset = Settings.resolve_preset,
		autopilot_active = function()
			local autopilot = get_mod("autopilot")
			return autopilot ~= nil and autopilot.is_active() == true
		end,
		versions = record_versions,
	})

	SkillAdaptation.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		skill_mode = function()
			return Settings.adapt_player_skill_mode()
		end,
		is_tracking_enabled = mission_tracking_enabled,
		is_host_singleplay = local_solo_session,
		bot_performance = modules.BotPerformance,
		combat_stats = modules.CombatStats,
		versions = record_versions,
	})

	local mods_lua = rawget(_G, "Mods")
	local cjson_lib = rawget(_G, "cjson")
	modules.SkillReport.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		io = mods_lua and mods_lua.lua and mods_lua.lua.io,
		os = mods_lua and mods_lua.lua and mods_lua.lua.os,
		report_path = function()
			return modules.SkillHistory and modules.SkillHistory.report_path()
		end,
		echo = function(message)
			mod:echo(message)
		end,
		template = modules.SkillReportTemplate,
	})
	modules.SkillHistory.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		is_enabled = mission_tracking_enabled,
		io = mods_lua and mods_lua.lua and mods_lua.lua.io,
		os = mods_lua and mods_lua.lua and mods_lua.lua.os,
		json_encode = cjson_lib and cjson_lib.encode,
		json_decode = cjson_lib and cjson_lib.decode,
		write_report = modules.SkillReport and modules.SkillReport.write,
	})

	modules.SkillDashboard.init({
		mod = mod,
		debug_log = ctx.debug_log,
		records = modules.SkillHistory.records,
		live_status = SkillAdaptation.live_status,
		is_tracking_enabled = function()
			return Settings.is_feature_enabled("skill_tracking")
		end,
		-- DMF injects registered views into the UIViewHandler list, which is
		-- this Views table (ui_manager.lua:79); open_view indexes it unguarded.
		view_registered = function()
			local Views = require("scripts/ui/views/views")
			return Views[modules.SkillDashboard.VIEW_NAME] ~= nil
		end,
		definitions = modules.SkillDashboardDefinitions,
		os = mods_lua and mods_lua.lua and mods_lua.lua.os,
	})

	HumanLikeness.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		pristine_engine_value = ctx.pristine_engine_value,
		get_timing_config = Settings.resolve_human_timing_config,
		get_pressure_leash_config = Settings.resolve_pressure_leash_config,
		skill_reaction_factor = SkillAdaptation.reaction_factor,
	})

	TargetTypeHysteresis.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		close_range_ranged_policy = RangedMetaData.close_range_ranged_policy,
		anti_armor_ranged_policy = RangedMetaData.anti_armor_ranged_policy,
		immediate_melee_pressure_distance = Settings.immediate_melee_pressure_distance,
		is_stance_retention_enabled = function()
			return Settings.is_combat_template_enabled("cryptic_precision_stance")
		end,
		is_conserve_ammo_on_trash_enabled = function()
			return Settings.is_feature_enabled("conserve_ammo_on_trash")
		end,
		is_enabled = function()
			return Settings.is_feature_enabled("target_type_hysteresis")
		end,
		perf = Perf,
	})

	WeakspotAim.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		is_enabled = function()
			return Settings.is_feature_enabled("weakspot_aim")
		end,
		is_melee_enabled = function()
			return Settings.is_feature_enabled("melee_head_aim")
		end,
		head_aim_chance = function(kind)
			return SkillAdaptation.player_weakspot_rate(kind) or Settings.precision_chance()
		end,
	})

	RangedEngagement.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		engagement_distance = Settings.ranged_engagement_distance,
		close_range_ranged_policy = RangedMetaData.close_range_ranged_policy,
	})

	ChargeNavValidation.init({
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_targeting = BotTargeting,
		is_enabled = function()
			return Settings.is_feature_enabled("charge_nav_validation")
		end,
		is_position_near_daemonhost = function(unit, position)
			return Sprint.is_position_near_daemonhost(unit, position, Sprint.daemonhost_keepout_range_sq())
		end,
	})

	EngagementLeash.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		perf = Perf,
		is_enabled = function()
			return Settings.is_feature_enabled("engagement_leash")
		end,
		HumanLikeness = HumanLikeness,
		Heuristics = Heuristics,
	})

	MetaData.init({
		mod = mod,
		patched_ability_templates = ctx.patched_ability_templates,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		META_PATCH_VERSION = ctx.META_PATCH_VERSION,
	})

	Heuristics.init({
		fixed_time = ctx.fixed_time,
		decision_context_cache = ctx.decision_context_cache_by_unit,
		resolve_decision_cache = ctx.resolve_decision_cache_by_unit,
		resolve_decision_cache_hits_logged = ctx.resolve_decision_cache_hits_logged_by_unit,
		super_armor_breed_cache = ctx.super_armor_breed_flag_by_name,
		ARMOR_TYPE_SUPER_ARMOR = ctx.ARMOR_TYPE_SUPER_ARMOR,
		is_testing_profile = Settings.is_testing_profile,
		resolve_preset = Settings.resolve_preset,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		combat_ability_identity = CombatAbilityIdentity,
		shared_rules = SharedRules,
		is_daemonhost_avoidance_enabled = function()
			return Settings.is_feature_enabled("daemonhost_avoidance")
		end,
		is_position_near_daemonhost = function(unit, position)
			return Sprint.is_position_near_daemonhost(unit, position, Sprint.daemonhost_keepout_range_sq())
		end,
		is_talent_aware_enabled = function()
			return Settings.is_feature_enabled("talent_aware_abilities")
		end,
		warp_weapon_peril_threshold = Settings.warp_weapon_peril_threshold,
		context_module = HeuristicsContext,
		veteran_module = HeuristicsVeteran,
		zealot_module = HeuristicsZealot,
		psyker_module = HeuristicsPsyker,
		ogryn_module = HeuristicsOgryn,
		arbites_module = HeuristicsArbites,
		hive_scum_module = HeuristicsHiveScum,
		skitarii_module = HeuristicsSkitarii,
		sisters_module = HeuristicsSisters,
		grenade_module = HeuristicsGrenade,
	})

	ItemFallback.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		equipped_combat_ability_name = ctx.equipped_combat_ability_name,
		fallback_state_by_unit = ctx.fallback_state_by_unit,
		last_charge_event_by_unit = ctx.last_charge_event_by_unit,
		fallback_queue_dumped_by_key = ctx.fallback_queue_dumped_by_key,
		ITEM_WIELD_TIMEOUT_S = 1.5,
		ITEM_SEQUENCE_RETRY_S = 1.0,
		ITEM_CHARGE_CONFIRM_TIMEOUT_S = 1.2,
		ITEM_DEFAULT_START_DELAY_S = 0.2,
		event_log = EventLog,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		item_profiles = ItemProfiles,
		combat_ability_identity = CombatAbilityIdentity,
		bot_performance = modules.BotPerformance,
		is_relic_channel_abort_enabled = function()
			return Settings.is_feature_enabled("relic_channel_abort")
		end,
	})

	AreaPlacement.init({
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		is_feature_enabled = Settings.is_feature_enabled,
	})

	HeuristicsContext.wire({
		is_revive_cover_enabled = function()
			return Settings.is_feature_enabled("revive_cover")
		end,
		is_area_placement_enabled = function()
			return Settings.is_feature_enabled("team_area_placement")
		end,
		augment_sisters_context = SistersAbilities.augment_context,
	})

	-- Sisters (#123): faith reserve, syringe ally, whip second lash, bot faith sound.
	SistersAbilities.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		is_feature_enabled = Settings.is_feature_enabled,
	})
	SistersAbilities.wire({
		build_context = Heuristics.build_context,
		whip_second_lash = HeuristicsSisters.whip_second_lash,
	})
	HeuristicsSisters.wire({
		is_feature_enabled = Settings.is_feature_enabled,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		unit_label = Debug.unit_label,
		fixed_time = ctx.fixed_time,
	})

	Debug.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		equipped_combat_ability_name = ctx.equipped_combat_ability_name,
		fallback_state_by_unit = ctx.fallback_state_by_unit,
		last_charge_event_by_unit = ctx.last_charge_event_by_unit,
	})

	EventLog.init({
		mod = mod,
		context_snapshot = Debug.context_snapshot,
	})

	ScenarioHarness.init({
		mod = mod,
		event_log = EventLog,
		fixed_time = ctx.fixed_time,
		debug = Debug,
		definitions = modules.ScenarioDefinitions,
	})

	Autopilot.init({
		mod = mod,
		scenario_harness = ScenarioHarness,
		skill_dashboard = modules.SkillDashboard,
		io = mods_lua and mods_lua.lua and mods_lua.lua.io,
		storage_dir = modules.SkillHistory and modules.SkillHistory.storage_dir,
	})

	HazardAvoidance.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		is_hazard_movement_avoidance_enabled = function()
			return Settings.is_feature_enabled("hazard_movement_avoidance")
		end,
		hazard_avoidance_buffer = Settings.hazard_avoidance_buffer,
	})

	ChargeTracker.init({
		fixed_time = ctx.fixed_time,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		last_charge_event_by_unit = ctx.last_charge_event_by_unit,
		fallback_state_by_unit = ctx.fallback_state_by_unit,
		grenade_fallback = GrenadeFallback,
		settings = Settings,
		team_cooldown = TeamCooldown,
		combat_ability_identity = CombatAbilityIdentity,
		event_log = EventLog,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		bot_performance = modules.BotPerformance,
	})

	GestaltInjector.init({
		default_ranged_gestalt = ctx.DEFAULT_RANGED_GESTALT,
		default_melee_gestalt = ctx.DEFAULT_MELEE_GESTALT,
		injected_units = ctx.gestalt_injected_units,
	})

	UpdateDispatcher.init({
		perf = Perf,
		event_log = EventLog,
		debug = Debug,
		ability_queue = AbilityQueue,
		grenade_fallback = GrenadeFallback,
		pocketable_pickup = PocketablePickup,
		servo_skull_order = ServoSkullOrder,
		servo_skull_hack = ServoSkullHack,
		ping_system = PingSystem,
		companion_tag = CompanionTag,
		settings = Settings,
		build_context = Heuristics.build_context,
		equipped_combat_ability_name = ctx.equipped_combat_ability_name,
		fallback_state_by_unit = ctx.fallback_state_by_unit,
		last_snapshot_t_by_unit = ctx.last_snapshot_t_by_unit,
		session_start_state = ctx.session_start_state,
		snapshot_interval_s = ctx.SNAPSHOT_INTERVAL_S,
		meta_patch_version = ctx.META_PATCH_VERSION,
		fixed_time = ctx.fixed_time,
	})

	Perf.init({
		get_setting = function(setting_id)
			return mod:get(setting_id)
		end,
		setting_id = ctx.PERF_SETTING_ID,
	})

	Sprint.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		perf = Perf,
		shared_rules = SharedRules,
		sprint_follow_distance = Settings.sprint_follow_distance,
		daemonhost_keepout_distance = Settings.daemonhost_keepout_distance,
		hazard_avoidance = HazardAvoidance,
		is_daemonhost_avoidance_enabled = function()
			return Settings.is_feature_enabled("daemonhost_avoidance")
		end,
		is_ability_sequence_active = function(unit)
			return GrenadeFallback.is_sequence_active(unit) or ItemFallback.should_lock_weapon_switch(unit)
		end,
	})

	MeleeMetaData.init({
		mod = mod,
		patched_weapon_templates = ctx.patched_weapon_templates,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		ARMOR_TYPE_ARMORED = ctx.ARMOR_TYPES and ctx.ARMOR_TYPES.armored,
		is_enabled = function()
			return Settings.is_feature_enabled("melee_improvements")
		end,
	})

	MeleeAttackChoice.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		ARMOR_TYPE_ARMORED = ctx.ARMOR_TYPES and ctx.ARMOR_TYPES.armored,
		ARMOR_TYPE_SUPER_ARMOR = ctx.ARMOR_TYPE_SUPER_ARMOR,
		is_enabled = function()
			return Settings.is_feature_enabled("melee_improvements")
		end,
		melee_horde_light_bias = Settings.melee_horde_light_bias,
		warp_weapon_peril_threshold = Settings.warp_weapon_peril_threshold,
		shared_rules = SharedRules,
		is_extended_specials_enabled = function()
			return Settings.is_feature_enabled("extended_weapon_specials")
		end,
		is_parry_specials_enabled = function()
			return Settings.is_feature_enabled("parry_specials")
		end,
	})
	MeleeAttackChoice.wire({
		special_policies = modules.MeleeSpecialPolicies,
	})

	TimedDodge.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		is_enabled = function()
			return Settings.is_feature_enabled("timed_dodge")
		end,
		is_tracking_enabled = function()
			return Settings.is_feature_enabled("timed_dodge") or Settings.is_feature_enabled("perfect_block_timing")
		end,
		defense_special_covers = MeleeAttackChoice.defense_special_covers,
		bot_performance = modules.BotPerformance,
	})

	PerfectBlock.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		is_enabled = function()
			return Settings.is_feature_enabled("perfect_block_timing")
		end,
		next_incoming_hit_t = TimedDodge.next_incoming_hit_t,
		precision_chance = Settings.precision_chance,
		is_bot = TimedDodge.is_bot,
		bot_performance = modules.BotPerformance,
	})

	RangedMetaData.init({
		mod = mod,
		patched_weapon_templates = ctx.patched_weapon_templates_ranged,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		is_enabled = function()
			return Settings.is_feature_enabled("ranged_improvements")
		end,
		rippergun_bayonet_distance = Settings.rippergun_bayonet_distance,
	})

	TargetSelection.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		perf = Perf,
		player_tag_bonus = Settings.player_tag_bonus,
		special_chase_penalty_range = Settings.special_chase_penalty_range,
		shared_rules = SharedRules,
		is_daemonhost_avoidance_enabled = function()
			return Settings.is_feature_enabled("daemonhost_avoidance")
		end,
		is_smart_targeting_enabled = function()
			return Settings.is_feature_enabled("smart_targeting")
		end,
	})

	Poxburster.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		perf = Perf,
		is_enabled = function()
			return Settings.is_feature_enabled("poxburster")
		end,
		-- Poxburster owns BetterBots' _should_defend hook; a committed swing wins over a held block.
		should_suppress_defend = function(self, unit, target_unit, scratchpad)
			return MeleeAttackChoice.should_suppress_defend(self, unit, target_unit, scratchpad)
				or PerfectBlock.should_hold_defend(self, unit, target_unit, scratchpad)
		end,
	})

	AnimationGuard.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
	})

	AirlockGuard.init({
		mod = mod,
		debug_log = ctx.debug_log,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
	})

	SuppressionGuard.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		wrap_engine_field = ctx.wrap_engine_field,
	})

	SmartTargeting.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_targeting = BotTargeting,
		is_enabled = function()
			return Settings.is_feature_enabled("smart_targeting")
		end,
		seed_target_unit = ServoSkullOrder.seed_target_unit,
	})

	VfxSuppression.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
	})

	WeaponAction.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		wrap_engine_field = ctx.wrap_engine_field,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		perf = Perf,
		ranged_ads_policy = RangedMetaData.ranged_ads_policy,
		is_ads_policy_enabled = function()
			return Settings.is_feature_enabled("ranged_ads_policy")
		end,
		is_burst_fire_enabled = function()
			return Settings.is_feature_enabled("ranged_burst_fire")
		end,
		is_enabled = function()
			return Settings.is_feature_enabled("ranged_improvements")
		end,
		warp_weapon_peril_threshold = Settings.warp_weapon_peril_threshold,
		is_peril_talent_vent_enabled = function()
			return Settings.is_feature_enabled("peril_talent_vent_window")
		end,
		peril_talent_vent_start = Settings.peril_talent_vent_start,
		is_weakspot_aim_enabled = function()
			return Settings.is_feature_enabled("weakspot_aim")
		end,
		weapon_action_logging = WeaponActionLogging,
		weapon_action_shoot = WeaponActionShoot,
		weapon_action_voidblast = WeaponActionVoidblast,
		is_voidblast_charged_fire_enabled = function()
			return Settings.is_feature_enabled("voidblast_charged_fire")
		end,
		voidblast_min_charge = Settings.voidblast_min_charge,
	})

	RangedSpecialAction.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		ARMOR_TYPE_ARMORED = ctx.ARMOR_TYPES and ctx.ARMOR_TYPES.armored,
		ARMOR_TYPE_SUPER_ARMOR = ctx.ARMOR_TYPE_SUPER_ARMOR,
		is_enabled = function()
			return Settings.is_feature_enabled("ranged_improvements")
		end,
		rippergun_bayonet_distance = Settings.rippergun_bayonet_distance,
		ranged_bash_distance = Settings.ranged_bash_distance,
		shared_rules = SharedRules,
		is_extended_specials_enabled = function()
			return Settings.is_feature_enabled("extended_weapon_specials")
		end,
	})

	SustainedFire.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		is_enabled = function()
			return Settings.is_feature_enabled("ranged_improvements")
		end,
	})

	ConditionPatch.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		patched_bt_bot_conditions = ctx.patched_bt_bot_conditions,
		patched_bt_conditions = ctx.patched_bt_conditions,
		wrap_engine_field = ctx.wrap_engine_field,
		CONDITIONS_PATCH_VERSION = ctx.CONDITIONS_PATCH_VERSION,
		shared_rules = SharedRules,
		is_daemonhost_avoidance_enabled = function()
			return Settings.is_feature_enabled("daemonhost_avoidance")
		end,
		warp_vent_window = WeaponAction.warp_vent_window,
		is_near_daemonhost = function(unit)
			return Sprint.is_near_daemonhost(unit, Sprint.DAEMONHOST_COMBAT_RANGE_SQ)
		end,
		is_position_near_daemonhost = function(unit, position)
			return Sprint.is_position_near_daemonhost(unit, position, Sprint.daemonhost_keepout_range_sq())
		end,
	})

	AbilityQueue.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		equipped_combat_ability = ctx.equipped_combat_ability,
		equipped_combat_ability_name = ctx.equipped_combat_ability_name,
		is_suppressed = ctx.is_suppressed,
		fallback_state_by_unit = ctx.fallback_state_by_unit,
		fallback_queue_dumped_by_key = ctx.fallback_queue_dumped_by_key,
		DEBUG_SKIP_RELIC_LOG_INTERVAL_S = ctx.DEBUG_SKIP_RELIC_LOG_INTERVAL_S,
		perf = Perf,
		shared_rules = SharedRules,
		bot_performance = modules.BotPerformance,
	})

	ReviveAbility.init({
		mod = mod,
		revive_priority = modules.RevivePriority,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		wrap_engine_field = ctx.wrap_engine_field,
		is_suppressed = ctx.is_suppressed,
		equipped_combat_ability_name = ctx.equipped_combat_ability_name,
		fallback_state_by_unit = ctx.fallback_state_by_unit,
		perf = Perf,
		shared_rules = SharedRules,
		combat_ability_identity = CombatAbilityIdentity,
		is_feature_enabled = Settings.is_feature_enabled,
		bot_performance = modules.BotPerformance,
		hogtied_rescue_distance = Settings.hogtied_rescue_distance,
	})

	GrenadeTactics.init({
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		has_line_of_sight = GrenadeAim.has_line_of_sight,
		is_enabled = function()
			return Settings.is_feature_enabled("grenade_tactics")
		end,
		is_team_stagger_enabled = function()
			return Settings.is_feature_enabled("grenade_team_stagger")
		end,
	})

	GrenadeFallback.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		event_log = EventLog,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		is_suppressed = ctx.is_suppressed,
		grenade_state_by_unit = ctx.grenade_state_by_unit,
		last_grenade_charge_event_by_unit = ctx.last_grenade_charge_event_by_unit,
		perf = Perf,
		warp_weapon_peril_threshold = Settings.warp_weapon_peril_threshold,
		grenade_profiles = GrenadeProfiles,
		grenade_aim = GrenadeAim,
		grenade_runtime = GrenadeRuntime,
		grenade_tactics = GrenadeTactics,
		bot_performance = modules.BotPerformance,
	})

	ServoSkullOrder.init({
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		equipped_grenade_ability = ctx.equipped_grenade_ability,
		is_grenade_enabled = Settings.is_grenade_enabled,
		is_suppressed = ctx.is_suppressed,
		build_context = Heuristics.build_context,
		has_line_of_sight = GrenadeAim.has_line_of_sight,
		last_grenade_charge_event_by_unit = ctx.last_grenade_charge_event_by_unit,
	})

	ServoSkullHack.init({
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		is_enabled = function()
			return Settings.is_feature_enabled("servo_skull_hack")
		end,
		is_host_singleplay = function()
			return local_solo_session()
		end,
	})

	PingSystem.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		bot_targeting = BotTargeting,
		has_recent_companion_target = CompanionTag.is_recent_command_target,
		commands_companion = CompanionTag.commands_companion,
		tagger_faces_target = CompanionTag.tagger_faces_target,
		shared_rules = SharedRules,
		is_daemonhost_avoidance_enabled = function()
			return Settings.is_feature_enabled("daemonhost_avoidance")
		end,
	})

	CompanionTag.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		bot_targeting = BotTargeting,
		shared_rules = SharedRules,
		is_daemonhost_avoidance_enabled = function()
			return Settings.is_feature_enabled("daemonhost_avoidance")
		end,
		is_servo_skull_tag_enabled = function()
			return Settings.is_feature_enabled("servo_skull_tag")
		end,
	})

	HealingDeferral.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		perf = Perf,
		com_wheel = ComWheelResponse,
		health_station_recently_tagged = SmartTagOrders.health_station_recently_tagged,
		station_team_distance = Settings.health_station_team_distance,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
	})

	AmmoPolicy.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		perf = Perf,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		settings = Settings,
		com_wheel = ComWheelResponse,
		pickup_recently_tagged = SmartTagOrders.pickup_recently_tagged,
		is_enabled = function()
			return Settings.is_feature_enabled("ammo_policy")
		end,
	})

	ComWheelResponse.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		is_enabled = function()
			return Settings.is_feature_enabled("com_wheel_responses")
		end,
	})

	PocketablePickup.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		state_by_unit = ctx.pocketable_state_by_unit,
		build_context = Heuristics.build_context,
		com_wheel = ComWheelResponse,
		is_enabled = function()
			return Settings.is_feature_enabled("pocketable_support")
		end,
		is_talent_aware_enabled = function()
			return Settings.is_feature_enabled("talent_aware_abilities")
		end,
		is_broker_syringe_enabled = function()
			return Settings.is_feature_enabled("broker_syringe")
		end,
		is_ally_use_enabled = function()
			return Settings.is_feature_enabled("pocketable_ally_use")
		end,
		is_handover_enabled = function()
			return Settings.is_feature_enabled("pocketable_handover")
		end,
		is_spare_healing_enabled = function()
			return Settings.is_feature_enabled("pocketable_spare_healing")
		end,
		ally_range = Settings.pocketable_ally_range,
	})
	-- After init: init clears the provider list (pocketable_pickup.lua M.init).
	PocketablePickup.register_ally_seed(SistersAbilities.syringe_seed_target)

	SmartTagOrders.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		is_enabled = function()
			return Settings.is_feature_enabled("smart_tag_orders")
		end,
		is_host_singleplay = function()
			return local_solo_session()
		end,
	})

	MulePickup.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		is_grimoire_pickup_enabled = function()
			return Settings.is_bot_grimoire_pickup_enabled()
		end,
		is_tome_pickup_enabled = function()
			return Settings.is_feature_enabled("bot_tome_pickup")
		end,
		should_allow_mule_pickup = PocketablePickup.should_allow_mule_pickup,
		should_block_pickup_order = PocketablePickup.should_block_pickup_order,
		pickups_require_tag = Settings.pickups_require_tag,
		pickup_recently_tagged = SmartTagOrders.pickup_recently_tagged,
		is_host_singleplay = function()
			return local_solo_session()
		end,
	})

	MaterialPickup.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		bot_slot_for_unit = Debug.bot_slot_for_unit,
		is_enabled = function()
			return Settings.is_feature_enabled("material_pickup")
		end,
		pickup_radius = function()
			return Settings.material_pickup_radius()
		end,
		pickups_require_tag = Settings.pickups_require_tag,
		pickup_recently_tagged = SmartTagOrders.pickup_recently_tagged,
		is_host_singleplay = function()
			return local_solo_session()
		end,
	})

	BotTeammates.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		capture_zones_enabled = function()
			return Settings.is_feature_enabled("bot_capture_zones")
		end,
		mortis_boons_enabled = function()
			return Settings.is_feature_enabled("bot_mortis_boons")
		end,
		is_host_singleplay = function()
			return local_solo_session()
		end,
	})

	SmartTagOrders.wire({
		should_block_pickup_order = MulePickup.should_block_pickup_order,
		needs_ammo_pickup = function(unit)
			local Ammo = require("scripts/utilities/ammo")
			local missing_reserve_ammo = Ammo and not Ammo.reserve_ammo_is_full(unit) or false

			return missing_reserve_ammo
				or (
					AmmoPolicy.needs_ammo_pickup_for_grenade_refill
					and AmmoPolicy.needs_ammo_pickup_for_grenade_refill(unit)
				)
		end,
		can_reserve_grenade_pickup = AmmoPolicy.can_reserve_grenade_pickup,
		reserve_grenade_pickup = AmmoPolicy.reserve_tagged_grenade_pickup,
		can_reserve_health_station = HealingDeferral.can_reserve_health_station,
		reserve_health_station = HealingDeferral.reserve_tagged_health_station,
		is_material_pickup_enabled = MaterialPickup.is_enabled,
		can_reserve_material_pickup = MaterialPickup.can_assign_tagged,
		reserve_material_pickup = MaterialPickup.assign_tagged,
	})

	modules.FriendlyZones.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		is_enabled = function()
			return Settings.is_feature_enabled("zone_seeking")
		end,
	})

	modules.CoverSeeking.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		perf = Perf,
		is_enabled = function()
			return Settings.is_feature_enabled("cover_seeking")
		end,
	})

	modules.FormationSpacing.init({
		mod = mod,
		debug_log = ctx.debug_log,
		unit_label = Debug.unit_label,
		debug_enabled = ctx.debug_enabled,
		fixed_time = ctx.fixed_time,
		formation_spread = Settings.formation_spread_m,
	})

	Settings.wire({
		behavior_profile_override = ComWheelResponse.override_behavior_profile,
	})

	ItemFallback.wire({
		build_context = Heuristics.build_context,
		context_snapshot = Debug.context_snapshot,
		fallback_state_snapshot = Debug.fallback_state_snapshot,
		evaluate_item_heuristic = Heuristics.evaluate_item_heuristic,
		is_item_ability_enabled = Settings.is_item_ability_enabled,
		query_weapon_switch_lock = function(unit)
			local should_lock, ability_name, lock_reason, slot_to_keep = ItemFallback.should_lock_weapon_switch(unit)
			if should_lock then
				return should_lock, ability_name, lock_reason, slot_to_keep
			end

			return GrenadeFallback.should_lock_weapon_switch(unit)
		end,
		is_grenade_sequence_active = GrenadeFallback.is_sequence_active,
		area_placement = AreaPlacement,
	})

	Debug.wire({
		build_context = Heuristics.build_context,
		resolve_decision = Heuristics.resolve_decision,
		enemy_breed = Heuristics.enemy_breed,
		can_use_item_fallback = ItemFallback.can_use_item_fallback,
	})

	ConditionPatch.wire({
		Debug = Debug,
		bot_ranged_ammo_threshold = Settings.bot_ranged_ammo_threshold,
	})

	AbilityQueue.wire({
		Heuristics = Heuristics,
		MetaData = MetaData,
		ItemFallback = ItemFallback,
		Debug = Debug,
		EventLog = EventLog,
		EngagementLeash = EngagementLeash,
		ChargeNavValidation = ChargeNavValidation,
		TeamCooldown = TeamCooldown,
		CombatAbilityIdentity = CombatAbilityIdentity,
		HumanLikeness = HumanLikeness,
		is_combat_template_enabled = Settings.is_combat_template_enabled,
		is_item_driven_template = CombatAbilityIdentity.is_item_driven_template,
		is_grenade_sequence_active = GrenadeFallback.is_sequence_active,
		is_team_cooldown_enabled = function()
			return Settings.is_feature_enabled("team_cooldown")
		end,
	})

	return modules
end

return M

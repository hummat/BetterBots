local mod = get_mod("BetterBots")
local Settings = mod:io_dofile("BetterBots/scripts/mods/BetterBots/settings")
local DEFAULTS = Settings.DEFAULTS

local BOT_PROFILE_OPTIONS = {
	{ text = "bot_profile_random", value = "random" },
	{ text = "bot_profile_none", value = "none" },
	{ text = "bot_profile_veteran", value = "veteran" },
	{ text = "bot_profile_veteran_infiltrate", value = "veteran_infiltrate" },
	{ text = "bot_profile_veteran_executioner", value = "veteran_executioner" },
	{ text = "bot_profile_veteran_smoke", value = "veteran_smoke" },
	{ text = "bot_profile_zealot", value = "zealot" },
	{ text = "bot_profile_zealot_chorus", value = "zealot_chorus" },
	{ text = "bot_profile_zealot_shroudfield", value = "zealot_shroudfield" },
	{ text = "bot_profile_psyker", value = "psyker" },
	{ text = "bot_profile_psyker_dome", value = "psyker_dome" },
	{ text = "bot_profile_psyker_shriek", value = "psyker_shriek" },
	{ text = "bot_profile_psyker_assail", value = "psyker_assail" },
	{ text = "bot_profile_psyker_voidblast", value = "psyker_voidblast" },
	{ text = "bot_profile_psyker_smite", value = "psyker_smite" },
	{ text = "bot_profile_ogryn", value = "ogryn" },
	{ text = "bot_profile_ogryn_gunlugger", value = "ogryn_gunlugger" },
	{ text = "bot_profile_ogryn_indomitable", value = "ogryn_indomitable" },
	{ text = "bot_profile_ogryn_carapace", value = "ogryn_carapace" },
	{ text = "bot_profile_adamant_charge", value = "adamant_charge" },
	{ text = "bot_profile_adamant_stance", value = "adamant_stance" },
	{ text = "bot_profile_adamant_nuncio", value = "adamant_nuncio" },
	{ text = "bot_profile_adamant_grenade", value = "adamant_grenade" },
	{ text = "bot_profile_broker_rage", value = "broker_rage" },
	{ text = "bot_profile_broker_stimm", value = "broker_stimm" },
	{ text = "bot_profile_broker_desperado", value = "broker_desperado" },
	{ text = "bot_profile_broker_adrenaline", value = "broker_adrenaline" },
	{ text = "bot_profile_broker_vulture", value = "broker_vulture" },
	{ text = "bot_profile_cryptic_discharge", value = "cryptic_discharge" },
	{ text = "bot_profile_cryptic_chordclaw", value = "cryptic_chordclaw" },
	{ text = "bot_profile_cryptic_precision", value = "cryptic_precision" },
	{ text = "bot_profile_cryptic_arc_grenade", value = "cryptic_arc_grenade" },
	{ text = "bot_profile_cryptic_hack", value = "cryptic_hack" },
	{ text = "bot_profile_dauntless_banner", value = "dauntless_banner" },
	{ text = "bot_profile_dauntless_prayer", value = "dauntless_prayer" },
	{ text = "bot_profile_dauntless_syringe", value = "dauntless_syringe" },
	{ text = "bot_profile_dauntless_whip", value = "dauntless_whip" },
	{ text = "bot_profile_dauntless_drone", value = "dauntless_drone" },
}

-- Custom bot profiles (#84): user_profiles.lua reads and checks the profile file here, because
-- DMF builds the settings widgets from this file before BetterBots.lua runs
-- (dmf_mod_manager.lua new_mod: localization, then data, then script). This copy gets no `mod`,
-- so it stays silent; bootstrap.lua loads the file again and warns about invalid profiles.
local function user_profile_options()
	local mods_lua = rawget(_G, "Mods")
	local cjson = rawget(_G, "cjson")
	local UserProfiles = mod:io_dofile("BetterBots/scripts/mods/BetterBots/user_profiles")
	UserProfiles.init({
		io = mods_lua and mods_lua.lua and mods_lua.lua.io,
		os = mods_lua and mods_lua.lua and mods_lua.lua.os,
		json_decode = cjson and cjson.decode,
		profile_templates = mod:io_dofile("BetterBots/scripts/mods/BetterBots/bot_profile_templates")
			.load(function(filename)
				return mod:io_dofile("BetterBots/scripts/mods/BetterBots/" .. filename)
			end),
	})
	local ok, options = pcall(UserProfiles.dropdown_options)
	return ok and options or {}
end

local USER_PROFILE_OPTIONS = user_profile_options()

-- DMF localizes option.text in place, and only all of a dropdown's options or none
-- (options.lua localize_dropdown_data). User profile names are not localization ids, so the
-- slot dropdowns turn DMF's pass off and carry finished text; the localization table is
-- loaded before this file. Each dropdown still gets its own option tables.
local function make_slot_dropdown(slot, default_value)
	local options = { localize = false }
	for i = 1, #BOT_PROFILE_OPTIONS do
		local src = BOT_PROFILE_OPTIONS[i]
		options[i] = { text = mod:localize(src.text), value = src.value }
	end
	local user_prefix = mod:localize("bot_profile_user")
	for i = 1, #USER_PROFILE_OPTIONS do
		local src = USER_PROFILE_OPTIONS[i]
		options[#options + 1] = { text = user_prefix .. src.name, value = src.value }
	end
	return {
		setting_id = "bot_slot_" .. tostring(slot) .. "_profile",
		type = "dropdown",
		default_value = default_value,
		options = options,
	}
end

local function make_numeric(setting_id, range, step_size)
	return {
		setting_id = setting_id,
		type = "numeric",
		default_value = DEFAULTS[setting_id],
		range = range,
		step_size = step_size,
		tooltip = setting_id .. "_description",
	}
end

local function make_checkbox(setting_id, sub_widgets)
	local widget = {
		setting_id = setting_id,
		type = "checkbox",
		default_value = DEFAULTS[setting_id],
	}

	if sub_widgets then
		widget.sub_widgets = sub_widgets
	end

	return widget
end

return {
	name = mod:localize("mod_name"),
	description = mod:localize("mod_description"),
	is_togglable = false,
	options = {
		widgets = {
			{
				setting_id = "bot_profiles_group",
				type = "group",
				sub_widgets = {
					{
						setting_id = "behavior_profile",
						type = "dropdown",
						default_value = DEFAULTS.behavior_profile,
						options = {
							{ text = "behavior_profile_aggressive", value = "aggressive" },
							{ text = "behavior_profile_balanced", value = "balanced" },
							{ text = "behavior_profile_conservative", value = "conservative" },
							{ text = "behavior_profile_testing", value = "testing" },
						},
					},
					{
						setting_id = "human_timing_profile",
						type = "dropdown",
						default_value = DEFAULTS.human_timing_profile,
						tooltip = "human_timing_profile_description",
						options = {
							{ text = "human_timing_profile_auto", value = "auto" },
							{ text = "human_timing_profile_off", value = "off" },
							{ text = "human_timing_profile_fast", value = "fast" },
							{ text = "human_timing_profile_medium", value = "medium" },
							{ text = "human_timing_profile_slow", value = "slow" },
							{
								text = "human_timing_profile_custom",
								value = "custom",
								show_widgets = { 1, 2, 3, 4, 5, 6, 7 },
							},
						},
						sub_widgets = {
							make_numeric("human_timing_reaction_min", { 0, 20 }, 1),
							make_numeric("human_timing_reaction_max", { 0, 20 }, 1),
							make_numeric("human_timing_defensive_jitter_min_ms", { 0, 1000 }, 25),
							make_numeric("human_timing_defensive_jitter_max_ms", { 0, 1000 }, 25),
							make_numeric("human_timing_opportunistic_jitter_min_ms", { 0, 1500 }, 25),
							make_numeric("human_timing_opportunistic_jitter_max_ms", { 0, 1500 }, 25),
							make_numeric("human_timing_precision_percent", { 0, 100 }, 5),
						},
					},
					make_slot_dropdown(1, DEFAULTS.bot_slot_1_profile),
					make_slot_dropdown(2, DEFAULTS.bot_slot_2_profile),
					make_slot_dropdown(3, DEFAULTS.bot_slot_3_profile),
					make_slot_dropdown(4, DEFAULTS.bot_slot_4_profile),
					make_slot_dropdown(5, DEFAULTS.bot_slot_5_profile),
					{
						setting_id = "bot_survivability_profile",
						type = "dropdown",
						default_value = DEFAULTS.bot_survivability_profile,
						options = {
							{ text = "bot_survivability_profile_auto", value = "auto" },
							{ text = "bot_survivability_profile_none", value = "none" },
							{ text = "bot_survivability_profile_medium", value = "medium" },
							{ text = "bot_survivability_profile_high", value = "high" },
						},
					},
					make_checkbox("enable_bot_incoming_damage_reduction"),
					make_checkbox("enable_bot_capture_zones"),
					make_checkbox("enable_bot_mortis_boons"),
				},
			},
			{
				setting_id = "bot_progression_group",
				type = "group",
				sub_widgets = {
					{
						setting_id = "bot_level_mode",
						type = "dropdown",
						default_value = DEFAULTS.bot_level_mode,
						tooltip = "bot_level_mode_description",
						options = {
							{ text = "bot_level_mode_match", value = "match" },
							{ text = "bot_level_mode_fixed", value = "fixed", show_widgets = { 1 } },
							{ text = "bot_level_mode_max", value = "max" },
						},
						sub_widgets = {
							make_numeric("bot_fixed_level", { 1, 30 }, 1),
						},
					},
					{
						setting_id = "bot_outfit_mode",
						type = "dropdown",
						default_value = DEFAULTS.bot_outfit_mode,
						tooltip = "bot_outfit_mode_description",
						options = {
							{ text = "bot_outfit_mode_level", value = "level" },
							{ text = "bot_outfit_mode_starter", value = "starter" },
							{ text = "bot_outfit_mode_mid", value = "mid" },
							{ text = "bot_outfit_mode_endgame", value = "endgame" },
						},
					},
					{
						setting_id = "bot_gear_mode",
						type = "dropdown",
						default_value = DEFAULTS.bot_gear_mode,
						tooltip = "bot_gear_mode_description",
						options = {
							{ text = "bot_gear_mode_match", value = "match" },
							{ text = "bot_gear_mode_auto", value = "auto" },
							{ text = "bot_gear_mode_low", value = "low" },
							{ text = "bot_gear_mode_medium", value = "medium" },
							{ text = "bot_gear_mode_high", value = "high" },
							{ text = "bot_gear_mode_max", value = "max" },
						},
					},
					{
						setting_id = "adapt_player_skill_mode",
						type = "dropdown",
						default_value = DEFAULTS.adapt_player_skill_mode,
						tooltip = "adapt_player_skill_mode_description",
						options = {
							{ text = "adapt_player_skill_mode_off", value = "off" },
							{ text = "adapt_player_skill_mode_match", value = "match" },
							{ text = "adapt_player_skill_mode_compensate", value = "compensate" },
						},
					},
					make_checkbox("enable_skill_tracking"),
					{
						setting_id = "skill_dashboard_keybind",
						type = "keybind",
						default_value = {},
						keybind_trigger = "pressed",
						keybind_type = "function_call",
						function_name = "toggle_skill_dashboard",
					},
				},
			},
			{
				setting_id = "abilities_group",
				type = "group",
				sub_widgets = {
					make_checkbox("enable_stances"),
					make_checkbox("enable_charges"),
					make_checkbox("enable_shouts"),
					make_checkbox("enable_stealth"),
					make_checkbox("enable_deployables"),
					make_checkbox("enable_team_area_placement"),
					make_checkbox("enable_revive_cover"),
					make_checkbox("enable_chordclaw"),
					make_checkbox("enable_dauntless_syringe"),
					make_checkbox("enable_dauntless_whip"),
					make_checkbox("enable_dauntless_faith_reserve"),
					make_checkbox("enable_broker_syringe"),
					make_checkbox("enable_talent_aware_abilities"),
					make_checkbox("enable_relic_channel_abort"),
					make_checkbox("enable_grenades"),
					make_checkbox("enable_grenade_tactics"),
					make_checkbox("enable_grenade_team_stagger"),
					make_checkbox("enable_servo_skull_order"),
					make_checkbox("enable_servo_skull_hack"),
					make_checkbox("enable_team_cooldown"),
				},
			},
			{
				setting_id = "bot_feature_toggles_group",
				type = "group",
				sub_widgets = {
					make_checkbox("enable_melee_improvements", {
						make_numeric("melee_horde_light_bias", { 0, 10 }, 1),
					}),
					make_checkbox("enable_ranged_improvements", {
						make_numeric("rippergun_bayonet_distance", { 0, 6 }, 0.5),
						make_numeric("ranged_bash_distance", { 0, 6 }, 0.5),
						make_numeric("warp_weapon_peril_threshold", { 0, 100 }, 1),
					}),
					make_checkbox("enable_extended_weapon_specials"),
					make_checkbox("enable_parry_specials"),
					make_checkbox("enable_timed_dodge"),
					make_checkbox("enable_perfect_block_timing"),
					make_checkbox("enable_voidblast_charged_fire", {
						make_numeric("voidblast_min_charge", { 0, 100 }, 5),
					}),
					make_checkbox("enable_peril_talent_vent_window", {
						make_numeric("peril_talent_vent_start", { 50, 95 }, 5),
					}),
					make_checkbox("enable_smart_targeting", {
						make_numeric("special_chase_penalty_range", { 0, 30 }, 2),
						make_numeric("player_tag_bonus", { 0, 10 }, 1),
					}),
					make_checkbox("enable_engagement_leash"),
					{
						setting_id = "pressure_leash_profile",
						type = "dropdown",
						default_value = DEFAULTS.pressure_leash_profile,
						tooltip = "pressure_leash_profile_description",
						options = {
							{ text = "pressure_leash_profile_auto", value = "auto" },
							{ text = "pressure_leash_profile_off", value = "off" },
							{ text = "pressure_leash_profile_light", value = "light" },
							{ text = "pressure_leash_profile_medium", value = "medium" },
							{ text = "pressure_leash_profile_strong", value = "strong" },
							{
								text = "pressure_leash_profile_custom",
								value = "custom",
								show_widgets = { 1, 2, 3, 4 },
							},
						},
						sub_widgets = {
							make_numeric("pressure_leash_start_rating", { 0, 40 }, 1),
							make_numeric("pressure_leash_full_rating", { 1, 50 }, 1),
							make_numeric("pressure_leash_scale_percent", { 25, 100 }, 5),
							make_numeric("pressure_leash_floor_m", { 4, 12 }, 1),
						},
					},
					make_checkbox("enable_target_type_hysteresis", {
						make_numeric("immediate_melee_pressure_distance", { 1, 6 }, 0.5),
						make_checkbox("enable_conserve_ammo_on_trash"),
					}),
					make_numeric("sprint_follow_distance", { 0, 30 }, 2),
					make_checkbox("enable_poxburster"),
					make_checkbox("enable_charge_nav_validation"),
					make_checkbox("enable_daemonhost_avoidance", {
						make_numeric("daemonhost_keepout_distance", { 7.5, 20 }, 0.5),
					}),
					make_checkbox("enable_hazard_movement_avoidance", {
						make_numeric("hazard_avoidance_buffer", { 0, 5 }, 0.5),
					}),
					make_checkbox("enable_zone_seeking"),
					make_checkbox("enable_cover_seeking"),
					make_numeric("formation_spread_m", { 3, 6 }, 0.5),
					make_checkbox("enable_weakspot_aim"),
					make_checkbox("enable_melee_head_aim"),
					make_checkbox("enable_ranged_ads_policy"),
					make_checkbox("enable_ranged_burst_fire"),
					make_numeric("ranged_engagement_distance", { 0, 50 }, 5),
				},
			},
			{
				setting_id = "bot_tuning_group",
				type = "group",
				sub_widgets = {
					{
						setting_id = "healing_deferral_mode",
						type = "dropdown",
						default_value = DEFAULTS.healing_deferral_mode,
						options = {
							{ text = "healing_deferral_mode_off", value = "off", show_widgets = {} },
							{
								text = "healing_deferral_mode_stations_only",
								value = "stations_only",
								show_widgets = { 1, 2, 3 },
							},
							{
								text = "healing_deferral_mode_stations_and_deployables",
								value = "stations_and_deployables",
								show_widgets = { 1, 2, 3 },
							},
						},
						sub_widgets = {
							make_numeric("healing_deferral_human_threshold", { 50, 100 }, 5),
							make_numeric("healing_deferral_emergency_threshold", { 0, 50 }, 5),
							{
								setting_id = "healing_deferral_require_station_tag",
								type = "checkbox",
								default_value = DEFAULTS.healing_deferral_require_station_tag,
							},
						},
					},
					make_numeric("health_station_team_distance", { 5, 30 }, 1),
					make_checkbox("enable_human_revive_priority", {
						make_numeric("hogtied_rescue_distance", { 0, 60 }, 5),
					}),
					make_checkbox("enable_ammo_policy", {
						make_numeric("bot_ranged_ammo_threshold", { 0, 100 }, 5),
						make_numeric("bot_human_ammo_reserve_threshold", { 50, 100 }, 5),
						make_numeric("bot_human_grenade_reserve_threshold", { 0, 100 }, 5),
					}),
					make_checkbox("enable_pocketable_support"),
					make_checkbox("enable_pocketable_ally_use", {
						make_numeric("pocketable_ally_range", { 2, 6 }, 1),
					}),
					make_checkbox("enable_pocketable_handover"),
					make_checkbox("enable_pocketable_spare_healing"),
					make_checkbox("enable_bot_tome_pickup"),
					make_checkbox("enable_bot_grimoire_pickup"),
					make_checkbox("enable_material_pickup", {
						make_numeric("material_pickup_radius", { 5, 40 }, 1),
					}),
					make_checkbox("pickup_require_tag"),
					make_checkbox("enable_pinging"),
					make_checkbox("enable_servo_skull_tag"),
					make_checkbox("enable_smart_tag_orders"),
					make_checkbox("enable_com_wheel_responses"),
				},
			},
			{
				setting_id = "diagnostics_group",
				type = "group",
				sub_widgets = {
					{
						setting_id = "enable_debug_logs",
						type = "dropdown",
						default_value = DEFAULTS.enable_debug_logs,
						options = {
							{ text = "debug_log_level_off", value = "off", show_widgets = {} },
							{ text = "debug_log_level_info", value = "info", show_widgets = { 1, 2 } },
							{ text = "debug_log_level_debug", value = "debug", show_widgets = { 1, 2 } },
							{ text = "debug_log_level_trace", value = "trace", show_widgets = { 1, 2 } },
						},
						sub_widgets = {
							{
								setting_id = "enable_event_log",
								type = "checkbox",
								default_value = DEFAULTS.enable_event_log,
							},
							{
								setting_id = "enable_perf_timing",
								type = "checkbox",
								default_value = DEFAULTS.enable_perf_timing,
							},
						},
					},
					make_checkbox("enable_bot_performance_tracking"),
				},
			},
		},
	},
}

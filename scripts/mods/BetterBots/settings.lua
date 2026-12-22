local M = {}

local _mod
local _combat_ability_identity
local _behavior_profile_override

-- Category → setting ID mapping
-- These tables are the authoritative list of templates covered by each gate.
-- They are parsed by settings_spec.lua (source scan) to enforce heuristic coverage
-- and referenced by M._CATEGORY_TABLES below so introspection stays possible.
-- Runtime gating happens through combat_ability_identity.category_setting_id,
-- not a reverse lookup on these tables.
-- Keyed by ability template name (combat_ability_action.template_name), never by
-- equipped ability name: talent variants such as zealot_targeted_dash share a template.
local CATEGORY_STANCES = {
	-- veteran_combat_ability is NOT here — semantic resolver maps it to stance or shout
	psyker_overcharge_stance = true,
	ogryn_gunlugger_stance = true,
	adamant_stance = true,
	broker_focus = true,
	broker_punk_rage = true,
	cryptic_precision_stance = true,
}

local CATEGORY_CHARGES = {
	zealot_dash = true,
	ogryn_charge = true,
	adamant_charge = true,
}

local CATEGORY_SHOUTS = {
	psyker_shout = true,
	ogryn_taunt_shout = true,
	adamant_shout = true,
	cryptic_discharge_base = true,
	cryptic_discharge = true,
}

local CATEGORY_STEALTH = {
	veteran_stealth_combat_ability = true,
	zealot_invisibility = true,
}

M._CATEGORY_TABLES = {
	enable_stances = CATEGORY_STANCES,
	enable_charges = CATEGORY_CHARGES,
	enable_shouts = CATEGORY_SHOUTS,
	enable_stealth = CATEGORY_STEALTH,
}

-- Deployable item abilities (all map to enable_deployables)
local DEPLOYABLE_ITEMS = {
	zealot_relic = true,
	psyker_force_field = true,
	psyker_force_field_improved = true,
	psyker_force_field_dome = true,
	adamant_area_buff_drone = true,
	broker_ability_stimm_field = true,
	dauntless_banner = true,
	dauntless_buff_drone = true,
}

-- Item abilities that work as shouts (map to enable_shouts): the Sisters prayer pulses a
-- team buff from the bot (dauntless_prayer.lua:68-99).
local SHOUT_ITEMS = {
	dauntless_prayer = true,
}

-- Item abilities with their own toggle instead of enable_deployables: ability_name → feature_name
local ITEM_ABILITY_FEATURES = {
	cryptic_chordclaw = "chordclaw",
	-- Sisters syringe and whip (#123): the same item serves either slot.
	dauntless_syringe = "dauntless_syringe",
	dauntless_whip = "dauntless_whip",
}

-- Blitz sub-toggles under the enable_grenades master switch: grenade_name → feature_name
local GRENADE_FEATURES = {
	cryptic_servo_skull_order_base = "servo_skull_order",
	cryptic_servo_skull_order = "servo_skull_order",
	dauntless_syringe = "dauntless_syringe",
	dauntless_whip = "dauntless_whip",
}

-- Feature gates: feature_name → setting_id
-- sprint and special_penalty replaced by slider-with-zero (#81).
local FEATURE_GATES = {
	pinging = "enable_pinging",
	poxburster = "enable_poxburster",
	melee_improvements = "enable_melee_improvements",
	ranged_improvements = "enable_ranged_improvements",
	team_cooldown = "enable_team_cooldown",
	grenade_tactics = "enable_grenade_tactics",
	grenade_team_stagger = "enable_grenade_team_stagger",
	engagement_leash = "enable_engagement_leash",
	smart_targeting = "enable_smart_targeting",
	daemonhost_avoidance = "enable_daemonhost_avoidance",
	target_type_hysteresis = "enable_target_type_hysteresis",
	conserve_ammo_on_trash = "enable_conserve_ammo_on_trash",
	ammo_policy = "enable_ammo_policy",
	pocketable_support = "enable_pocketable_support",
	pocketable_ally_use = "enable_pocketable_ally_use",
	pocketable_handover = "enable_pocketable_handover",
	pocketable_spare_healing = "enable_pocketable_spare_healing",
	broker_syringe = "enable_broker_syringe",
	talent_aware_abilities = "enable_talent_aware_abilities",
	relic_channel_abort = "enable_relic_channel_abort",
	smart_tag_orders = "enable_smart_tag_orders",
	com_wheel_responses = "enable_com_wheel_responses",
	human_revive_priority = "enable_human_revive_priority",
	bot_tome_pickup = "enable_bot_tome_pickup",
	weakspot_aim = "enable_weakspot_aim",
	ranged_ads_policy = "enable_ranged_ads_policy",
	ranged_burst_fire = "enable_ranged_burst_fire",
	charge_nav_validation = "enable_charge_nav_validation",
	hazard_movement_avoidance = "enable_hazard_movement_avoidance",
	zone_seeking = "enable_zone_seeking",
	cover_seeking = "enable_cover_seeking",
	team_area_placement = "enable_team_area_placement",
	revive_cover = "enable_revive_cover",
	servo_skull_order = "enable_servo_skull_order",
	servo_skull_hack = "enable_servo_skull_hack",
	servo_skull_tag = "enable_servo_skull_tag",
	chordclaw = "enable_chordclaw",
	dauntless_syringe = "enable_dauntless_syringe",
	dauntless_whip = "enable_dauntless_whip",
	dauntless_faith_reserve = "enable_dauntless_faith_reserve",
	material_pickup = "enable_material_pickup",
	bot_capture_zones = "enable_bot_capture_zones",
	bot_mortis_boons = "enable_bot_mortis_boons",
	skill_tracking = "enable_skill_tracking",
	bot_performance_tracking = "enable_bot_performance_tracking",
	peril_talent_vent_window = "enable_peril_talent_vent_window",
	extended_weapon_specials = "enable_extended_weapon_specials",
	parry_specials = "enable_parry_specials",
	timed_dodge = "enable_timed_dodge",
	perfect_block_timing = "enable_perfect_block_timing",
	melee_head_aim = "enable_melee_head_aim",
	voidblast_charged_fire = "enable_voidblast_charged_fire",
}

-- Preset system
local _warned_unknown_features = {}

local VALID_PRESETS = {
	testing = true,
	aggressive = true,
	balanced = true,
	conservative = true,
}
local DEFAULT_BOT_RANGED_AMMO_THRESHOLD = 0.20
local DEFAULT_HUMAN_AMMO_RESERVE_THRESHOLD = 0.80
local BOT_RANGED_AMMO_THRESHOLD_SETTING_ID = "bot_ranged_ammo_threshold"
local HUMAN_AMMO_RESERVE_THRESHOLD_SETTING_ID = "bot_human_ammo_reserve_threshold"
local DEFAULT_HUMAN_GRENADE_RESERVE_THRESHOLD = 1.00
local HUMAN_GRENADE_RESERVE_THRESHOLD_SETTING_ID = "bot_human_grenade_reserve_threshold"
local DEFAULT_WARP_WEAPON_PERIL_THRESHOLD = 0.99
local WARP_WEAPON_PERIL_THRESHOLD_SETTING_ID = "warp_weapon_peril_threshold"
local DEFAULT_PERIL_TALENT_VENT_START = 0.75
local PERIL_TALENT_VENT_START_SETTING_ID = "peril_talent_vent_start"
M.DEFAULTS = {
	enable_stances = true,
	enable_charges = true,
	enable_shouts = true,
	enable_stealth = true,
	enable_deployables = true,
	enable_team_area_placement = true,
	enable_revive_cover = true,
	enable_grenades = true,
	enable_grenade_tactics = true,
	enable_grenade_team_stagger = true,
	enable_servo_skull_order = true,
	enable_servo_skull_hack = true,
	enable_servo_skull_tag = false,
	enable_chordclaw = true,
	enable_dauntless_syringe = true,
	enable_dauntless_whip = true,
	enable_dauntless_faith_reserve = true,
	behavior_profile = "balanced",
	enable_pinging = true,
	enable_poxburster = true,
	enable_melee_improvements = true,
	enable_ranged_improvements = true,
	enable_team_cooldown = true,
	enable_engagement_leash = true,
	enable_smart_targeting = true,
	enable_daemonhost_avoidance = true,
	enable_target_type_hysteresis = true,
	enable_conserve_ammo_on_trash = true,
	enable_ammo_policy = true,
	enable_pocketable_support = true,
	enable_pocketable_ally_use = true,
	pocketable_ally_range = 3,
	enable_pocketable_handover = true,
	enable_pocketable_spare_healing = false,
	enable_broker_syringe = true,
	enable_talent_aware_abilities = true,
	enable_relic_channel_abort = true,
	enable_smart_tag_orders = true,
	enable_com_wheel_responses = true,
	enable_human_revive_priority = true,
	hogtied_rescue_distance = 30,
	enable_bot_tome_pickup = true,
	enable_weakspot_aim = true,
	enable_melee_head_aim = true,
	enable_ranged_ads_policy = true,
	enable_ranged_burst_fire = true,
	ranged_engagement_distance = 0,
	enable_charge_nav_validation = true,
	enable_hazard_movement_avoidance = true,
	enable_zone_seeking = false,
	enable_cover_seeking = false,
	formation_spread_m = 3,
	human_timing_profile = "auto",
	pressure_leash_profile = "auto",
	human_timing_reaction_min = 2,
	human_timing_reaction_max = 4,
	human_timing_defensive_jitter_min_ms = 100,
	human_timing_defensive_jitter_max_ms = 250,
	human_timing_opportunistic_jitter_min_ms = 250,
	human_timing_opportunistic_jitter_max_ms = 700,
	human_timing_precision_percent = 50,
	pressure_leash_start_rating = 12,
	pressure_leash_full_rating = 30,
	pressure_leash_scale_percent = 65,
	pressure_leash_floor_m = 7,
	enable_bot_grimoire_pickup = false,
	pickup_require_tag = false,
	enable_material_pickup = true,
	material_pickup_radius = 20,
	bot_level_mode = "match",
	bot_fixed_level = 1,
	bot_outfit_mode = "level",
	bot_gear_mode = "match",
	adapt_player_skill_mode = "off",
	enable_skill_tracking = true,
	skill_dashboard_keybind = {},
	sprint_follow_distance = 12,
	daemonhost_keepout_distance = 14,
	hazard_avoidance_buffer = 1.5,
	special_chase_penalty_range = 18,
	player_tag_bonus = 3,
	melee_horde_light_bias = 4,
	rippergun_bayonet_distance = 3,
	ranged_bash_distance = 3,
	enable_extended_weapon_specials = true,
	enable_parry_specials = true,
	enable_timed_dodge = true,
	enable_perfect_block_timing = true,
	enable_voidblast_charged_fire = true,
	voidblast_min_charge = 75,
	immediate_melee_pressure_distance = 2.5,
	bot_ranged_ammo_threshold = 20,
	bot_human_ammo_reserve_threshold = 80,
	bot_human_grenade_reserve_threshold = 100,
	warp_weapon_peril_threshold = 99,
	enable_peril_talent_vent_window = true,
	peril_talent_vent_start = 75,
	healing_deferral_mode = "stations_and_deployables",
	healing_deferral_human_threshold = 90,
	healing_deferral_emergency_threshold = 25,
	healing_deferral_require_station_tag = false,
	health_station_team_distance = 10,
	bot_slot_1_profile = "random",
	bot_slot_2_profile = "random",
	bot_slot_3_profile = "random",
	bot_slot_4_profile = "random",
	bot_slot_5_profile = "random",
	bot_survivability_profile = "auto",
	enable_bot_incoming_damage_reduction = true,
	enable_bot_capture_zones = true,
	enable_bot_mortis_boons = true,
	enable_debug_logs = "off",
	enable_event_log = false,
	enable_bot_performance_tracking = false,
	enable_perf_timing = false,
}

-- Unset gates fall back to their DEFAULTS entry; gates without a boolean
-- default stay on so legacy toggles keep their opt-out behaviour.
local function _setting_enabled(setting_id)
	if not _mod then
		return M.DEFAULTS[setting_id] ~= false
	end

	local value = _mod:get(setting_id)
	if value == nil then
		return M.DEFAULTS[setting_id] ~= false
	end

	return value == true
end

local function _read_percent_setting(setting_id, default_value, min_value, max_value)
	if not _mod then
		return default_value
	end

	local raw_value = _mod:get(setting_id)
	local numeric_value = tonumber(raw_value)
	if not numeric_value then
		return default_value
	end

	if numeric_value < min_value or numeric_value > max_value then
		return default_value
	end

	return numeric_value / 100
end

function M.init(deps)
	assert(deps.combat_ability_identity, "settings: combat_ability_identity dep required")
	_mod = deps.mod
	_combat_ability_identity = deps.combat_ability_identity
	_behavior_profile_override = nil
end

function M.wire(refs)
	_behavior_profile_override = refs and refs.behavior_profile_override or nil
end

-- DMF stores every default the first time a mod loads (dmf options.lua:720-721), so slots
-- nobody touched still hold the old defaults. Move that exact set to the Random default once;
-- the marker keeps a later deliberate pick of the same builds.
local LEGACY_SLOT_DEFAULTS = { "zealot", "psyker", "ogryn", "none", "none" }
local SLOT_MIGRATION_MARKER = "bot_slot_random_default_migrated"

function M.migrate_legacy_slot_defaults()
	if not _mod or _mod:get(SLOT_MIGRATION_MARKER) then
		return false
	end

	local legacy = true
	for slot, value in ipairs(LEGACY_SLOT_DEFAULTS) do
		if _mod:get("bot_slot_" .. slot .. "_profile") ~= value then
			legacy = false
			break
		end
	end
	if legacy then
		for slot = 1, #LEGACY_SLOT_DEFAULTS do
			local setting_id = "bot_slot_" .. slot .. "_profile"
			_mod:set(setting_id, M.DEFAULTS[setting_id])
		end
	end
	_mod:set(SLOT_MIGRATION_MARKER, true)

	return legacy
end

local BOT_LEVEL_MODES = { match = true, fixed = true, max = true }
-- `level` follows the bot level; the others are outfit_tiers.lua tiers.
local BOT_OUTFIT_MODES = { level = true, starter = true, mid = true, endgame = true }
local BOT_GEAR_MODES = { match = true, auto = true, low = true, medium = true, high = true, max = true }

local PROGRESSION_MIGRATION_MARKER = "bot_progression_migrated"

-- The dropdowns replaced three checkboxes and "Bot weapon quality" (#126). Carry over what a
-- 2.1 config turned off, once; the marker keeps later picks.
function M.migrate_bot_progression()
	if not _mod or _mod:get(PROGRESSION_MIGRATION_MARKER) then
		return
	end

	if _mod:get("enable_adapt_player_level") == false then
		_mod:set("bot_level_mode", "max")
	end
	if _mod:get("enable_adapt_player_outfit") == false then
		_mod:set("bot_outfit_mode", "endgame")
	end
	if _mod:get("enable_adapt_player_gear") == false then
		local quality = _mod:get("bot_weapon_quality")
		_mod:set("bot_gear_mode", quality ~= "match" and BOT_GEAR_MODES[quality] and quality or "auto")
	end
	_mod:set(PROGRESSION_MIGRATION_MARKER, true)
end

function M.resolve_preset()
	if not _mod then
		return "balanced"
	end

	local value = _mod:get("behavior_profile")

	-- Silent migration: "standard" → "balanced"
	if value == "standard" then
		return "balanced"
	end

	if VALID_PRESETS[value] then
		local override = _behavior_profile_override and _behavior_profile_override(value) or nil
		if VALID_PRESETS[override] then
			return override
		end

		return value
	end

	return "balanced"
end

function M.is_testing_profile()
	return M.resolve_preset() == "testing"
end

function M.bot_ranged_ammo_threshold()
	return _read_percent_setting(BOT_RANGED_AMMO_THRESHOLD_SETTING_ID, DEFAULT_BOT_RANGED_AMMO_THRESHOLD, 0, 100)
end

function M.human_ammo_reserve_threshold()
	return _read_percent_setting(HUMAN_AMMO_RESERVE_THRESHOLD_SETTING_ID, DEFAULT_HUMAN_AMMO_RESERVE_THRESHOLD, 50, 100)
end

-- Read a raw numeric setting (no percentage conversion).
-- Returns default_value when nil, non-numeric, or out of [min_value, max_value].
local function _read_numeric_setting(setting_id, default_value, min_value, max_value)
	if not _mod then
		return default_value
	end

	local raw_value = _mod:get(setting_id)
	local numeric_value = tonumber(raw_value)
	if not numeric_value then
		return default_value
	end

	if numeric_value < min_value or numeric_value > max_value then
		return default_value
	end

	return numeric_value
end

local HUMAN_TIMING_PROFILES = {
	off = {
		enabled = false,
		reaction_min = 10,
		reaction_max = 20,
		defensive_jitter_min_s = 0,
		defensive_jitter_max_s = 0,
		opportunistic_jitter_min_s = 0,
		opportunistic_jitter_max_s = 0,
	},
	fast = {
		enabled = true,
		reaction_min = 1,
		reaction_max = 3,
		defensive_jitter_min_s = 0.05,
		defensive_jitter_max_s = 0.15,
		opportunistic_jitter_min_s = 0.15,
		opportunistic_jitter_max_s = 0.45,
	},
	medium = {
		enabled = true,
		reaction_min = 2,
		reaction_max = 4,
		defensive_jitter_min_s = 0.10,
		defensive_jitter_max_s = 0.25,
		opportunistic_jitter_min_s = 0.25,
		opportunistic_jitter_max_s = 0.70,
	},
	slow = {
		enabled = true,
		reaction_min = 3,
		reaction_max = 6,
		defensive_jitter_min_s = 0.15,
		defensive_jitter_max_s = 0.35,
		opportunistic_jitter_min_s = 0.40,
		opportunistic_jitter_max_s = 1.00,
	},
}

local PRESSURE_LEASH_PROFILES = {
	off = {
		enabled = false,
		start_rating = 10,
		full_rating = 30,
		scale_multiplier = 1.0,
		floor_m = 6,
	},
	light = {
		enabled = true,
		start_rating = 16,
		full_rating = 36,
		scale_multiplier = 0.80,
		floor_m = 8,
	},
	medium = {
		enabled = true,
		start_rating = 12,
		full_rating = 30,
		scale_multiplier = 0.65,
		floor_m = 7,
	},
	strong = {
		enabled = true,
		start_rating = 8,
		full_rating = 24,
		scale_multiplier = 0.50,
		floor_m = 6,
	},
}

local AUTO_HUMAN_TIMING_PROFILE_BY_CHALLENGE = {
	[1] = "slow",
	[2] = "slow",
	[3] = "medium",
	[4] = "fast",
	[5] = "fast",
}

-- Chance a bot aims at the head of a target (weakspot_aim.lua) or times a block for the
-- perfect-block window (perfect_block.lua). Medium matches vanilla's even head/spine pick
-- (bt_bot_shoot_action.lua:53-57).
local PRECISION_BY_TIMING_PROFILE = {
	off = 1,
	fast = 0.7,
	medium = 0.5,
	slow = 0.3,
}

local AUTO_PRESSURE_LEASH_PROFILE_BY_CHALLENGE = {
	[1] = "light",
	[2] = "light",
	[3] = "medium",
	[4] = "medium",
	[5] = "strong",
}

local HUMAN_TIMING_PROFILE_OPTIONS = {
	auto = true,
	off = true,
	fast = true,
	medium = true,
	slow = true,
	custom = true,
}

local PRESSURE_LEASH_PROFILE_OPTIONS = {
	auto = true,
	off = true,
	light = true,
	medium = true,
	strong = true,
	custom = true,
}

local BOT_SURVIVABILITY_PROFILE_OPTIONS = {
	auto = true,
	none = true,
	medium = true,
	high = true,
}

local BOT_CONFIG_IDENTIFIER_BY_SURVIVABILITY_PROFILE = {
	medium = "medium",
	high = "high",
}

local function _copy_config(config)
	local copy = {}
	for key, value in pairs(config) do
		copy[key] = value
	end
	return copy
end

local function _resolve_profile(setting_id, sibling_setting_id, legacy_id, valid_values, default_value)
	if not _mod then
		return default_value
	end

	local explicit_value = _mod:get(setting_id)
	if explicit_value ~= nil then
		if valid_values[explicit_value] then
			return explicit_value
		end
		return default_value
	end

	if _mod:get(sibling_setting_id) == nil and _mod:get(legacy_id) == false then
		return "off"
	end

	return default_value
end

local function _current_challenge()
	local difficulty_manager = Managers and Managers.state and Managers.state.difficulty
	return difficulty_manager and difficulty_manager:get_challenge() or 3
end

local function _resolve_auto_profile(auto_profiles_by_challenge, fallback_profile)
	local challenge = _current_challenge()
	local profile = auto_profiles_by_challenge[challenge]

	if profile then
		return profile
	end

	return auto_profiles_by_challenge[3] or fallback_profile
end

local function _read_custom_numeric_setting(setting_id, min_value, max_value)
	if not _mod then
		return nil
	end

	local raw_value = _mod:get(setting_id)
	local numeric_value = tonumber(raw_value)
	if not numeric_value then
		return nil
	end

	if numeric_value < min_value or numeric_value > max_value then
		return nil
	end

	return numeric_value
end

function M.human_grenade_reserve_threshold()
	return _read_percent_setting(
		HUMAN_GRENADE_RESERVE_THRESHOLD_SETTING_ID,
		DEFAULT_HUMAN_GRENADE_RESERVE_THRESHOLD,
		0,
		100
	)
end

function M.pickups_require_tag()
	if not _mod then
		return M.DEFAULTS.pickup_require_tag
	end

	local value = _mod:get("pickup_require_tag")
	if value == nil then
		return M.DEFAULTS.pickup_require_tag
	end

	return value == true
end

function M.warp_weapon_peril_threshold()
	return _read_percent_setting(WARP_WEAPON_PERIL_THRESHOLD_SETTING_ID, DEFAULT_WARP_WEAPON_PERIL_THRESHOLD, 0, 100)
end

function M.peril_talent_vent_start()
	return _read_percent_setting(PERIL_TALENT_VENT_START_SETTING_ID, DEFAULT_PERIL_TALENT_VENT_START, 50, 95)
end

-- Slider-with-zero migration helper: read the slider setting, but if it's nil
-- (user hasn't touched it) AND a legacy checkbox was explicitly false, return 0.
local function _read_slider_with_legacy(slider_id, legacy_id, default_value, min_value, max_value)
	if not _mod then
		return default_value
	end

	local slider_raw = _mod:get(slider_id)
	if slider_raw ~= nil then
		return _read_numeric_setting(slider_id, default_value, min_value, max_value)
	end

	-- Slider not set — check legacy checkbox migration
	local legacy_value = _mod:get(legacy_id)
	if legacy_value == false then
		return 0
	end

	return default_value
end

function M.player_tag_bonus()
	return _read_numeric_setting("player_tag_bonus", 3, 0, 10)
end

function M.melee_horde_light_bias()
	return _read_numeric_setting("melee_horde_light_bias", 4, 0, 10)
end

function M.rippergun_bayonet_distance()
	return _read_numeric_setting("rippergun_bayonet_distance", 3, 0, 6)
end

function M.ranged_bash_distance()
	return _read_numeric_setting("ranged_bash_distance", 3, 0, 6)
end

function M.voidblast_min_charge()
	return _read_numeric_setting("voidblast_min_charge", 75, 0, 100) / 100
end

function M.immediate_melee_pressure_distance()
	return _read_numeric_setting("immediate_melee_pressure_distance", 2.5, 1, 6)
end

function M.sprint_follow_distance()
	return _read_slider_with_legacy("sprint_follow_distance", "enable_sprint", 12, 0, 30)
end

function M.daemonhost_keepout_distance()
	return _read_numeric_setting("daemonhost_keepout_distance", 14, 7.5, 20)
end

function M.hazard_avoidance_buffer()
	return _read_numeric_setting("hazard_avoidance_buffer", 1.5, 0, 5)
end

-- 3 is the vanilla follow fan range (bot_group.lua:899); the 6 m cap stays
-- below the 8 m coherency radius (player_character_constants.lua:908-909) (#117).
function M.formation_spread_m()
	return _read_numeric_setting("formation_spread_m", M.DEFAULTS.formation_spread_m, 3, 6)
end

-- 0 keeps vanilla combat-vs-follow utility; otherwise ranged targets up to this
-- many metres keep the combat branch competitive (#115).
function M.ranged_engagement_distance()
	return _read_numeric_setting("ranged_engagement_distance", M.DEFAULTS.ranged_engagement_distance, 0, 50)
end

function M.special_chase_penalty_range()
	return _read_slider_with_legacy("special_chase_penalty_range", "enable_special_penalty", 18, 0, 30)
end

-- 0 turns hogtied rescue off; otherwise the straight-line cap in metres.
function M.hogtied_rescue_distance()
	return _read_numeric_setting("hogtied_rescue_distance", M.DEFAULTS.hogtied_rescue_distance, 0, 60)
end

function M.pocketable_ally_range()
	return _read_numeric_setting("pocketable_ally_range", M.DEFAULTS.pocketable_ally_range, 2, 6)
end

function M.material_pickup_radius()
	return _read_numeric_setting("material_pickup_radius", M.DEFAULTS.material_pickup_radius, 5, 40)
end

function M.health_station_team_distance()
	return _read_numeric_setting("health_station_team_distance", M.DEFAULTS.health_station_team_distance, 5, 30)
end

local function _read_choice(setting_id, valid_values)
	local value = _mod and _mod:get(setting_id)
	return valid_values[value] and value or M.DEFAULTS[setting_id]
end

function M.bot_progression()
	return {
		level = _read_choice("bot_level_mode", BOT_LEVEL_MODES),
		fixed_level = _read_numeric_setting("bot_fixed_level", M.DEFAULTS.bot_fixed_level, 1, 30),
		outfit = _read_choice("bot_outfit_mode", BOT_OUTFIT_MODES),
		gear = _read_choice("bot_gear_mode", BOT_GEAR_MODES),
	}
end

local ADAPT_PLAYER_SKILL_MODES = {
	off = true,
	match = true,
	compensate = true,
}

function M.adapt_player_skill_mode()
	if not _mod then
		return M.DEFAULTS.adapt_player_skill_mode
	end

	local value = _mod:get("adapt_player_skill_mode")
	if ADAPT_PLAYER_SKILL_MODES[value] then
		return value
	end

	return M.DEFAULTS.adapt_player_skill_mode
end

function M.human_timing_profile()
	return _resolve_profile(
		"human_timing_profile",
		"pressure_leash_profile",
		"enable_human_likeness",
		HUMAN_TIMING_PROFILE_OPTIONS,
		"auto"
	)
end

function M.pressure_leash_profile()
	return _resolve_profile(
		"pressure_leash_profile",
		"human_timing_profile",
		"enable_human_likeness",
		PRESSURE_LEASH_PROFILE_OPTIONS,
		"auto"
	)
end

function M.bot_survivability_profile()
	if not _mod then
		return M.DEFAULTS.bot_survivability_profile
	end

	local value = _mod:get("bot_survivability_profile")
	if BOT_SURVIVABILITY_PROFILE_OPTIONS[value] then
		return value
	end

	return M.DEFAULTS.bot_survivability_profile
end

function M.bot_config_identifier_override()
	return BOT_CONFIG_IDENTIFIER_BY_SURVIVABILITY_PROFILE[M.bot_survivability_profile()]
end

function M.bot_compensation_buff_enabled()
	return M.bot_survivability_profile() ~= "none"
end

function M.bot_incoming_damage_reduction_enabled()
	if not _mod then
		return M.DEFAULTS.enable_bot_incoming_damage_reduction
	end

	local value = _mod:get("enable_bot_incoming_damage_reduction")
	if value == nil then
		return M.DEFAULTS.enable_bot_incoming_damage_reduction
	end

	return value == true
end

function M.resolve_human_timing_config()
	local profile = M.human_timing_profile()
	if profile == "auto" then
		profile = _resolve_auto_profile(AUTO_HUMAN_TIMING_PROFILE_BY_CHALLENGE, "medium")
	end
	if profile ~= "custom" then
		return _copy_config(HUMAN_TIMING_PROFILES[profile] or HUMAN_TIMING_PROFILES.medium)
	end

	local fallback = HUMAN_TIMING_PROFILES.medium
	local reaction_min = _read_custom_numeric_setting("human_timing_reaction_min", 0, 20)
	local reaction_max = _read_custom_numeric_setting("human_timing_reaction_max", 0, 20)
	local defensive_min_ms = _read_custom_numeric_setting("human_timing_defensive_jitter_min_ms", 0, 1000)
	local defensive_max_ms = _read_custom_numeric_setting("human_timing_defensive_jitter_max_ms", 0, 1000)
	local opportunistic_min_ms = _read_custom_numeric_setting("human_timing_opportunistic_jitter_min_ms", 0, 1500)
	local opportunistic_max_ms = _read_custom_numeric_setting("human_timing_opportunistic_jitter_max_ms", 0, 1500)

	if
		not reaction_min
		or not reaction_max
		or not defensive_min_ms
		or not defensive_max_ms
		or not opportunistic_min_ms
		or not opportunistic_max_ms
		or reaction_min > reaction_max
		or defensive_min_ms > defensive_max_ms
		or opportunistic_min_ms > opportunistic_max_ms
	then
		return _copy_config(fallback)
	end

	return {
		enabled = true,
		reaction_min = reaction_min,
		reaction_max = reaction_max,
		defensive_jitter_min_s = defensive_min_ms / 1000,
		defensive_jitter_max_s = defensive_max_ms / 1000,
		opportunistic_jitter_min_s = opportunistic_min_ms / 1000,
		opportunistic_jitter_max_s = opportunistic_max_ms / 1000,
	}
end

function M.precision_chance()
	local profile = M.human_timing_profile()
	if profile == "auto" then
		profile = _resolve_auto_profile(AUTO_HUMAN_TIMING_PROFILE_BY_CHALLENGE, "medium")
	end
	if profile == "custom" then
		local percent = _read_custom_numeric_setting("human_timing_precision_percent", 0, 100)
		return (percent or M.DEFAULTS.human_timing_precision_percent) / 100
	end

	return PRECISION_BY_TIMING_PROFILE[profile] or PRECISION_BY_TIMING_PROFILE.medium
end

function M.resolve_pressure_leash_config()
	local profile = M.pressure_leash_profile()
	if profile == "auto" then
		profile = _resolve_auto_profile(AUTO_PRESSURE_LEASH_PROFILE_BY_CHALLENGE, "medium")
	end
	if profile ~= "custom" then
		return _copy_config(PRESSURE_LEASH_PROFILES[profile] or PRESSURE_LEASH_PROFILES.medium)
	end

	local fallback = PRESSURE_LEASH_PROFILES.medium
	local start_rating = _read_custom_numeric_setting("pressure_leash_start_rating", 0, 40)
	local full_rating = _read_custom_numeric_setting("pressure_leash_full_rating", 1, 50)
	local scale_percent = _read_custom_numeric_setting("pressure_leash_scale_percent", 25, 100)
	local floor_m = _read_custom_numeric_setting("pressure_leash_floor_m", 4, 12)

	if not start_rating or not full_rating or not scale_percent or not floor_m or full_rating <= start_rating then
		return _copy_config(fallback)
	end

	return {
		enabled = true,
		start_rating = start_rating,
		full_rating = full_rating,
		scale_multiplier = scale_percent / 100,
		floor_m = floor_m,
	}
end

function M.is_combat_template_enabled(template_name, ability_extension)
	local identity = _combat_ability_identity.resolve(nil, ability_extension, { template_name = template_name })
	local semantic_setting_id = _combat_ability_identity.category_setting_id(identity)
	if not semantic_setting_id then
		return true
	end

	return _setting_enabled(semantic_setting_id)
end

function M.is_item_ability_enabled(ability_name)
	if DEPLOYABLE_ITEMS[ability_name] then
		return _setting_enabled("enable_deployables")
	end

	if SHOUT_ITEMS[ability_name] then
		return _setting_enabled("enable_shouts")
	end

	local feature_name = ITEM_ABILITY_FEATURES[ability_name]
	if feature_name then
		return M.is_feature_enabled(feature_name)
	end

	return true
end

function M.is_grenade_enabled(grenade_name)
	if not _setting_enabled("enable_grenades") then
		return false
	end

	local feature_name = GRENADE_FEATURES[grenade_name]
	if feature_name then
		return M.is_feature_enabled(feature_name)
	end

	return true
end

function M.is_bot_grimoire_pickup_enabled()
	if not _mod then
		return M.DEFAULTS.enable_bot_grimoire_pickup
	end

	local value = _mod:get("enable_bot_grimoire_pickup")
	if value == nil then
		return M.DEFAULTS.enable_bot_grimoire_pickup
	end

	return value == true
end

-- Feature gates are mod-internal constants (unlike template names, which come from
-- game data). An unknown feature_name is always a bug — but we fail open to avoid
-- crashing in production. The test suite validates all wired feature names.
function M.is_feature_enabled(feature_name)
	local setting_id = FEATURE_GATES[feature_name]
	if not setting_id then
		if not _warned_unknown_features[feature_name] and _mod and _mod.warning then
			_warned_unknown_features[feature_name] = true
			_mod:warning("BetterBots: unknown feature gate '" .. tostring(feature_name) .. "' (defaulting to enabled)")
		end
		return true
	end

	return _setting_enabled(setting_id)
end

return M

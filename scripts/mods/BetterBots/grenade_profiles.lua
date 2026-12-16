-- Data-driven grenade/blitz sequence profiles.
-- The fallback state machine consumes these profiles; this module has no queue side effects.
local M = {}

local _warp_weapon_peril_threshold

local DEFAULT_THROW_DELAY_S = 0.3

-- Maps player-ability names to throw profiles.
-- Number value: throw_delay seconds, using default aim_hold/aim_released/auto-unwield.
-- Boolean true: supported but resolved dynamically by M.resolve_template_entry().
-- Table value: explicit queued-input sequence for custom chains.
local SUPPORTED_THROW_TEMPLATES = {
	veteran_frag_grenade = DEFAULT_THROW_DELAY_S,
	veteran_smoke_grenade = DEFAULT_THROW_DELAY_S,
	veteran_krak_grenade = 1.0,
	zealot_fire_grenade = DEFAULT_THROW_DELAY_S,
	zealot_shock_grenade = 1.0,
	psyker_throwing_knives = true,
	psyker_chain_lightning = {
		aim_input = "charge_heavy",
		followup_input = "shoot_heavy_hold",
		followup_delay = 0.8,
		release_input = "shoot_heavy_hold_release",
		throw_delay = 0.9,
		auto_unwield = true,
		allow_external_wield_cleanup = true,
		confirmation_action = "action_spread_charged",
	},
	psyker_smite = {
		aim_input = "charge_power_sticky",
		followup_input = "use_power",
		followup_delay = 2.0,
		auto_unwield = true,
		allow_external_wield_cleanup = true,
		confirmation_action = "action_use_power",
	},
	ogryn_grenade_box = 1.1,
	ogryn_grenade_box_cluster = 1.1,
	ogryn_grenade_frag = 0.8,
	ogryn_grenade_friend_rock = 0.6,
	adamant_grenade = DEFAULT_THROW_DELAY_S,
	adamant_grenade_improved = DEFAULT_THROW_DELAY_S,
	-- Blinder: the plain grenade-slot wield is blocked for quick_flash_grenade
	-- (base_template_settings.lua:121); the wield request runs
	-- grenade_ability_quick_flash_grenade from the current weapon instead (:223-253, :360),
	-- so there is no aim/release chain to queue.
	broker_flash_grenade = {
		auto_unwield = true,
	},
	broker_flash_grenade_improved = {
		auto_unwield = true,
	},
	broker_tox_grenade = DEFAULT_THROW_DELAY_S,
	adamant_shock_mine = 1.0,
	zealot_throwing_knives = {
		auto_unwield = true,
	},
	adamant_whistle = {
		component = "grenade_ability_action",
		aim_input = "aim_pressed",
		release_input = "aim_released",
		throw_delay = 0.15,
	},
	broker_missile_launcher = {
		aim_input = "shoot_charge",
		auto_unwield = true,
	},
	-- Skitarii arc grenade: standard generator throw (arc_grenade.lua:5).
	arc_grenade = DEFAULT_THROW_DELAY_S,
	-- One-press component blitzes: the only action input is aim_pressed and the action
	-- consumes its charge at start (cryptic_force_field.lua:8-36,
	-- cryptic_servo_skull_order_base.lua:10-38). No release input exists, so the state
	-- machine goes straight to wait_unwield and completes on the charge event.
	cryptic_force_field = {
		component = "grenade_ability_action",
		aim_input = "aim_pressed",
	},
	cryptic_servo_skull_order_base = {
		component = "grenade_ability_action",
		aim_input = "aim_pressed",
	},
	-- Sisters Novitiate holy grenade: standard generator throw; its wield chains aim_hold
	-- at 0.8 s (holy_grenade.lua:5-17). The ability has no ability_template, so the item
	-- route applies (dauntless_abilities.lua:89-108).
	dauntless_holy_grenade = DEFAULT_THROW_DELAY_S,
	-- Sisters Novitiate abilities in the blitz slot (the item is the same in either slot).
	-- Prayer's wield chains the pray action and the weapon leaves on its own
	-- (dauntless_prayer.lua:54-110). Banner and buff drone chain an aim dummy once the wield
	-- ends (1.1 s and 0.3 s); place_aim_end only chains from that dummy and places the unit
	-- (dauntless_banner.lua:96-173, dauntless_area_buff_drone.lua:96-178).
	dauntless_prayer = {
		auto_unwield = true,
	},
	dauntless_banner = {
		aim_input = "place_aim_end",
		aim_delay = 1.3,
	},
	dauntless_buff_drone = {
		aim_input = "place_aim_end",
		aim_delay = 0.5,
	},
	-- Syringe (#123): the wield chains select_aim, which targets the ally seeded by
	-- sisters_abilities.syringe_seed_target; select_lunge_or_use injects or lunges, and the
	-- use spends the faith (dauntless_syringe.lua:487-866, action_use_syringe.lua:92-120).
	-- The target is an ally, so the bot needs no enemy to aim at.
	dauntless_syringe = {
		aim_input = "select_lunge_or_use",
		aim_delay = 0.4,
		no_enemy_aim = true,
	},
	-- Whip (#123): the wield auto-chains the first lash 0.5 s in; aim_input repeats that press.
	-- The followup press lands 0.36 s into action_whip_left and chains the second lash, which
	-- sisters_abilities.should_block_weapon_action_input drops unless the crowd persists.
	-- Each lash leaves through unwield_to_previous (dauntless_whip.lua:156-383), so the
	-- engine owns the exit: a queued unwield would cut the second lash.
	dauntless_whip = {
		aim_input = "ability_pressed",
		followup_input = "ability_pressed",
		followup_delay = 0.75,
		auto_unwield = true,
		allow_external_wield_cleanup = true,
		confirmation_action = "action_whip_right",
	},
}

local ASSAIL_FAST_PROFILE = {
	aim_input = "shoot",
	auto_unwield = true,
	allow_external_wield_cleanup = true,
	require_charge_confirmation = true,
}

local ASSAIL_BURST_PROFILE = {
	aim_input = "shoot",
	followup_input = "shoot",
	followup_delay = { 0.5, 0.9 },
	auto_unwield = true,
	allow_external_wield_cleanup = true,
	continue_followup_until_depleted = true,
	require_charge_confirmation = true,
	stop_followup_peril_pct = function()
		return _warp_weapon_peril_threshold and _warp_weapon_peril_threshold() or nil
	end,
}

local ASSAIL_AIMED_PROFILE = {
	aim_input = "zoom",
	followup_input = "zoom_shoot",
	followup_delay = 0.5,
	auto_unwield = true,
	allow_external_wield_cleanup = true,
	confirmation_action = "action_rapid_zoomed",
	require_charge_confirmation = true,
}

local PRECISION_TARGET_GRENADE_NAMES = {
	psyker_smite = true,
	psyker_throwing_knives = true,
}

local function should_use_assail_aimed_profile(context, rule_text)
	if not context then
		return false
	end

	if context.target_is_special then
		return true
	end

	local target_distance = context.target_enemy_distance or 0
	if target_distance >= 8 and string.find(rule_text, "priority", 1, true) then
		return true
	end

	return false
end

function M.init(deps)
	deps = deps or {}
	_warp_weapon_peril_threshold = deps.warp_weapon_peril_threshold
end

function M.resolve_template_entry(grenade_name, context, rule)
	if grenade_name ~= "psyker_throwing_knives" then
		return SUPPORTED_THROW_TEMPLATES[grenade_name]
	end

	local rule_text = tostring(rule or "")

	if string.find(rule_text, "crowd_soften", 1, true) then
		return ASSAIL_BURST_PROFILE
	end

	if should_use_assail_aimed_profile(context, rule_text) then
		return ASSAIL_AIMED_PROFILE
	end

	return ASSAIL_FAST_PROFILE
end

function M.is_precision_target_grenade(grenade_name)
	return PRECISION_TARGET_GRENADE_NAMES[grenade_name] == true
end

return M

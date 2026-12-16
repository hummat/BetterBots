-- Item ability sequence profiles and selector logic.
-- item_fallback.lua owns queueing; this module only chooses the sequence shape.
local M = {}

local LOCK_WEAPON_SWITCH_WHILE_ACTIVE_ABILITY = {
	zealot_relic = true,
}

local LOCK_WEAPON_SWITCH_DURING_ITEM_SEQUENCE = {
	zealot_relic = true,
	psyker_force_field = true,
	psyker_force_field_improved = true,
	psyker_force_field_dome = true,
	adamant_area_buff_drone = true,
	-- Stimm Supply: a weapon switch or bot-node stop during the 0.54 s
	-- place_deployable window cancels the placement
	-- (equipment/weapon_templates/combat_abilities/broker_stimm_field.lua:102-136).
	broker_ability_stimm_field = true,
	-- Chordclaw: the lock covers wield -> strike until the activation spends the charge
	-- (action_cryptic_chordclaw_activation.lua:36). No active lock: combat_ability.active
	-- stays set until the claw leaves slot_combat_ability (cryptic_buff_templates.lua:930-944),
	-- so an active lock would redirect the claw's own unwield_to_previous back into it.
	cryptic_chordclaw = true,
	-- Sisters banner and buff drone: a weapon switch during the wield or the aim dummy ends
	-- the placement unspent (dauntless_banner.lua:96-173). Prayer spends its faith when the
	-- pray action starts (dauntless_prayer.lua:68-99), which releases the lock.
	dauntless_banner = true,
	dauntless_buff_drone = true,
	dauntless_prayer = true,
	-- Syringe: a switch during aim or lunge ends the use unspent; the faith goes at the use
	-- (dauntless_syringe.lua:704-866).
	dauntless_syringe = true,
	dauntless_whip = true,
}

-- Actions that keep the sequence lock after the charge is spent, because the cast is still
-- running: a whip lash spends its faith at the start (consume_usage_cost_at_start) and
-- "wield" chains to action_unwield from every lash state (dauntless_whip.lua:156-383).
-- The weapon's own exit runs action_unwield_to_previous, which is not listed, so the lock
-- never bounces it back.
local LOCK_WEAPON_SWITCH_DURING_ACTION = {
	dauntless_whip = {
		action_aim_left = true,
		action_whip_left = true,
		action_aim_right = true,
		action_whip_right = true,
	},
}

local ITEM_SEQUENCE_PROFILES = {
	channel = {
		required_inputs = { "channel", "wield_previous" },
		start_input = "channel",
		start_delay_after_wield = 0,
		unwield_input = nil,
		unwield_delay = 5.6,
		charge_confirm_timeout = 1.5,
	},
	press_release = {
		required_inputs = { "ability_pressed", "ability_released", "unwield_to_previous" },
		start_input = "ability_pressed",
		start_delay_after_wield = 0,
		followup_input = "ability_released",
		followup_delay = 0.6,
		unwield_input = "unwield_to_previous",
		unwield_delay = 0.7,
	},
	force_field_regular = {
		required_inputs = { "aim_force_field", "place_force_field", "unwield_to_previous" },
		start_input = "aim_force_field",
		start_delay_after_wield = 0.05,
		followup_input = "place_force_field",
		followup_delay = 0.35,
		unwield_input = "unwield_to_previous",
		unwield_delay = 1.6,
		charge_confirm_timeout = 2.2,
	},
	force_field_instant = {
		required_inputs = { "instant_aim_force_field", "instant_place_force_field", "unwield_to_previous" },
		start_input = "instant_aim_force_field",
		start_delay_after_wield = 0.05,
		followup_input = "instant_place_force_field",
		followup_delay = 0.12,
		unwield_input = "unwield_to_previous",
		unwield_delay = 0.5,
		charge_confirm_timeout = 2.0,
	},
	drone_regular = {
		required_inputs = { "aim_drone", "release_drone", "unwield_to_previous" },
		start_input = "aim_drone",
		start_delay_after_wield = 0.05,
		followup_input = "release_drone",
		followup_delay = 0.35,
		unwield_input = "unwield_to_previous",
		unwield_delay = 2.3,
		charge_confirm_timeout = 2.2,
	},
	drone_instant = {
		required_inputs = { "instant_aim_drone", "instant_release_drone", "unwield_to_previous" },
		start_input = "instant_aim_drone",
		start_delay_after_wield = 0.05,
		followup_input = "instant_release_drone",
		followup_delay = 0.1,
		unwield_input = "unwield_to_previous",
		unwield_delay = 1.1,
		charge_confirm_timeout = 2.0,
	},
	-- Transonic claw (cryptic_transonic_claw.lua): action_wield chains instant_ability_use
	-- -> action_instant_use -> cryptic_chordclaw_activation (:355-369, :457-511), which
	-- spends the charge and strikes; the weapon then exits on its own through
	-- attack_chain_end -> unwield_to_previous. Missing the 0.21 s wield window leaves the
	-- claw in action_lunge_aim until lunge_aim_end (:371-409), the second profile.
	-- unwield_to_previous only fires if the claw is still out after unwield_delay.
	chordclaw_instant = {
		required_inputs = { "instant_ability_use", "unwield_to_previous" },
		start_input = "instant_ability_use",
		start_delay_after_wield = 0,
		unwield_input = "unwield_to_previous",
		unwield_delay = 2.0,
		charge_confirm_timeout = 1.5,
	},
	chordclaw_charge = {
		required_inputs = { "lunge_aim_end", "unwield_to_previous" },
		start_input = "lunge_aim_end",
		start_delay_after_wield = 0.25,
		unwield_input = "unwield_to_previous",
		unwield_delay = 2.0,
		charge_confirm_timeout = 1.5,
	},
	-- Sisters banner and buff drone (dauntless_banner.lua:96-173,
	-- dauntless_area_buff_drone.lua:96-178): the wield action chains place_aim_start into
	-- an endless aim dummy when it ends (banner after 1.1 s, drone after 0.3 s), and
	-- place_aim_end then places the unit and spends the faith. place_aim_end only chains
	-- from the aim dummy, so it waits out the wield; the weapon exits on its own through
	-- unwield_to_previous.
	place_banner = {
		required_inputs = { "place_aim_start", "place_aim_end", "no_running_action_unwield_to_previous" },
		start_input = "place_aim_end",
		start_delay_after_wield = 1.3,
		unwield_input = nil,
		unwield_delay = 0.6,
		charge_confirm_timeout = 2.0,
	},
	place_drone = {
		required_inputs = { "place_aim_start", "place_aim_end", "no_running_action_unwield_to_previous" },
		start_input = "place_aim_end",
		start_delay_after_wield = 0.5,
		unwield_input = nil,
		unwield_delay = 0.6,
		charge_confirm_timeout = 2.0,
	},
	-- Sisters syringe (dauntless_syringe.lua:487-866): action_wield chains select_aim, which
	-- targets the seeded ally (sisters_abilities.syringe_seed_target); select_lunge_or_use then
	-- injects in close range or lunges first with syringe_dash (up to 21 m at 6-24 m/s,
	-- dauntless_lunge_templates.lua:8-47), and the use exits through unwield_to_previous.
	-- With no target the syringe stays in its aim, so unwield_to_previous cleans up after the
	-- longest lunge.
	syringe_use = {
		required_inputs = { "select_lunge_or_use", "unwield_to_previous" },
		start_input = "select_lunge_or_use",
		start_delay_after_wield = 0.4,
		unwield_input = "unwield_to_previous",
		unwield_delay = 3.0,
		charge_confirm_timeout = 1.0,
	},
	-- Sisters whip (dauntless_whip.lua:156-383): action_wield (0.1 s) chains action_aim_left,
	-- which auto-chains the first lash after 0.4 s; the start press only repeats that chain.
	-- The followup press lands 0.36 s into action_whip_left and chains the second lash;
	-- sisters_abilities.should_block_weapon_action_input drops it unless the crowd persists.
	-- Each lash ends through unwield_to_previous.
	whip_lash = {
		required_inputs = { "ability_pressed", "unwield_to_previous" },
		start_input = "ability_pressed",
		start_delay_after_wield = 0.05,
		followup_input = "ability_pressed",
		followup_delay = 0.85,
		unwield_input = nil,
		unwield_delay = 1.2,
		charge_confirm_timeout = 1.0,
	},
}

local ITEM_DEFAULT_PROFILE_ORDER = {
	"channel",
	"press_release",
	"force_field_regular",
	"force_field_instant",
	"drone_regular",
	"drone_instant",
}

local ITEM_PROFILE_ORDER_BY_ABILITY = {
	zealot_relic = { "channel" },
	psyker_force_field = { "force_field_regular", "force_field_instant" },
	psyker_force_field_improved = { "force_field_regular", "force_field_instant" },
	psyker_force_field_dome = { "force_field_regular", "force_field_instant" },
	adamant_area_buff_drone = { "drone_regular", "drone_instant" },
	broker_ability_stimm_field = { "press_release" },
	cryptic_chordclaw = { "chordclaw_instant", "chordclaw_charge" },
	-- Prayer: the wield action chains channel into the pray action itself
	-- (dauntless_prayer.lua:54-69), like the relic.
	dauntless_prayer = { "channel" },
	dauntless_banner = { "place_banner" },
	dauntless_buff_drone = { "place_drone" },
	dauntless_syringe = { "syringe_use" },
	dauntless_whip = { "whip_lash" },
}

local function ordered_profile_ids(ability_name)
	local ordered_ids = {}
	local seen = {}
	local preferred_ids = ITEM_PROFILE_ORDER_BY_ABILITY[ability_name]

	if preferred_ids then
		for i = 1, #preferred_ids do
			local profile_name = preferred_ids[i]

			if not seen[profile_name] then
				ordered_ids[#ordered_ids + 1] = profile_name
				seen[profile_name] = true
			end
		end
	end

	for i = 1, #ITEM_DEFAULT_PROFILE_ORDER do
		local profile_name = ITEM_DEFAULT_PROFILE_ORDER[i]

		if not seen[profile_name] then
			ordered_ids[#ordered_ids + 1] = profile_name
		end
	end

	return ordered_ids
end

local function action_inputs_include_all(action_inputs, required_inputs)
	if not action_inputs then
		return false
	end

	for i = 1, #required_inputs do
		if action_inputs[required_inputs[i]] == nil then
			return false
		end
	end

	return true
end

local function item_cast_sequences_for_weapon(ability_name, weapon_template)
	local action_inputs = weapon_template and weapon_template.action_inputs
	if not action_inputs then
		return {}
	end

	local ordered_ids = ordered_profile_ids(ability_name)
	local sequence_candidates = {}

	for i = 1, #ordered_ids do
		local profile_name = ordered_ids[i]
		local profile = ITEM_SEQUENCE_PROFILES[profile_name]

		if profile and action_inputs_include_all(action_inputs, profile.required_inputs) then
			sequence_candidates[#sequence_candidates + 1] = {
				profile_name = profile_name,
				start_input = profile.start_input,
				start_delay_after_wield = profile.start_delay_after_wield,
				followup_input = profile.followup_input,
				followup_delay = profile.followup_delay,
				unwield_input = profile.unwield_input,
				unwield_delay = profile.unwield_delay,
				charge_confirm_timeout = profile.charge_confirm_timeout,
			}
		end
	end

	return sequence_candidates
end

function M.select_sequence(state, ability_name, weapon_template_name, weapon_template)
	local sequence_candidates = item_cast_sequences_for_weapon(ability_name, weapon_template)

	if #sequence_candidates == 0 then
		return nil
	end

	if not state.item_profile_index_by_key then
		state.item_profile_index_by_key = {}
	end

	local profile_key = ability_name .. ":" .. tostring(weapon_template_name)
	local selected_index = state.item_profile_index_by_key[profile_key] or 1
	local candidate_count = #sequence_candidates

	if selected_index > candidate_count then
		selected_index = 1
	end

	state.item_profile_index_by_key[profile_key] = selected_index

	return sequence_candidates[selected_index], profile_key, selected_index, candidate_count
end

function M.rotate_profile(state)
	local profile_key = state.item_profile_key
	local profile_count = state.item_profile_count or 0
	local index_by_key = state.item_profile_index_by_key

	if not profile_key or not index_by_key or profile_count <= 1 then
		return false
	end

	local current_index = index_by_key[profile_key] or 1
	local next_index = current_index + 1
	if next_index > profile_count then
		next_index = 1
	end

	index_by_key[profile_key] = next_index
	return next_index ~= current_index
end

function M.should_lock_active_ability(ability_name)
	return LOCK_WEAPON_SWITCH_WHILE_ACTIVE_ABILITY[ability_name] == true
end

function M.should_lock_sequence(ability_name)
	return LOCK_WEAPON_SWITCH_DURING_ITEM_SEQUENCE[ability_name] == true
end

function M.should_lock_during_action(ability_name, action_name)
	local actions = LOCK_WEAPON_SWITCH_DURING_ACTION[ability_name]
	return actions ~= nil and actions[action_name] == true
end

return M

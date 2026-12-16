-- Shared rule tables used across multiple BetterBots modules.
-- Keep duplicated gameplay identifiers here so drift becomes a single-file edit.
local M = {}

M.DAEMONHOST_BREED_NAMES = {
	chaos_daemonhost = true,
	chaos_mutator_daemonhost = true,
}

M.DAEMONHOST_STAGE_AGGROED = 6

M.RESCUE_CHARGE_RULES = {
	ogryn_charge_ally_aid = true,
	zealot_dash_ally_aid = true,
	adamant_charge_ally_aid = true,
}

-- Parser-level pre-check for bot ability inputs. Checks whether the action
-- input has a matching sequence config in the parser before falling back to
-- the action handler's action_input_is_currently_valid.
function M.action_input_is_bot_queueable(
	action_input_extension,
	ability_extension,
	ability_component_name,
	ability_template_name,
	action_input,
	used_input,
	fixed_t
)
	local parser = action_input_extension
		and action_input_extension._action_input_parsers
		and action_input_extension._action_input_parsers[ability_component_name]
	local sequence_configs = parser
		and parser._ACTION_INPUT_SEQUENCE_CONFIGS
		and parser._ACTION_INPUT_SEQUENCE_CONFIGS[ability_template_name]

	if sequence_configs and sequence_configs[action_input] then
		return true
	end

	if not ability_extension then
		return false
	end

	return ability_extension:action_input_is_currently_valid(ability_component_name, action_input, used_input, fixed_t)
end

function M.daemonhost_state(target_unit)
	local target_blackboard = BLACKBOARDS and BLACKBOARDS[target_unit]
	local target_perception = target_blackboard and target_blackboard.perception
	local aggro_state = target_perception and target_perception.aggro_state or nil
	local managers_state = Managers and Managers.state
	local unit_spawner = managers_state and managers_state.unit_spawner
	local game_session_manager = managers_state and managers_state.game_session
	local game_session = game_session_manager
		and game_session_manager.game_session
		and game_session_manager:game_session()
	local game_object_id = unit_spawner and unit_spawner.game_object_id and unit_spawner:game_object_id(target_unit)
	local stage = nil

	local game_session_api = rawget(_G, "GameSession")
	if game_session and game_object_id ~= nil and game_session_api and game_session_api.game_object_field then
		stage = game_session_api.game_object_field(game_session, game_object_id, "stage")
	end

	return aggro_state, stage
end

function M.is_non_aggroed_daemonhost(target_unit)
	local aggro_state, stage = M.daemonhost_state(target_unit)
	if stage ~= nil then
		return stage < M.DAEMONHOST_STAGE_AGGROED, aggro_state, stage
	end
	if aggro_state ~= nil then
		return aggro_state ~= "aggroed", aggro_state, stage
	end
	return true, aggro_state, stage
end

-- Sister weapon blesses spend the shared faith pool `combat_ability` that both Act of Faith
-- slots draw from (dauntless_abilities.lua resource_pool_override; bless conditions read
-- has_enough_ability_resource("combat_ability", cost), e.g. combatsword_p4_m1.lua:1513-1531).
-- A bless may only spend faith above the dearer of the two slots' per-use costs, so it never
-- delays an Act of Faith. Cost and consumption go through the engine's own stat buff math
-- (player_unit_ability_extension.lua:735-744, :1485-1522).
-- Returns allowed, remaining, reserve, consumption.
function M.faith_after_cost_keeps_reserve(ability_extension, cost)
	local _, consumption = ability_extension:has_enough_ability_resource("combat_ability", cost)
	local remaining = ability_extension:remaining_ability_resource("combat_ability")
	local reserve = math.max(
		ability_extension:get_ability_resource_cost_per_use("combat_ability"),
		ability_extension:get_ability_resource_cost_per_use("grenade_ability")
	)

	return remaining - consumption >= reserve, remaining, reserve, consumption
end

-- Act of Faith value tiers for the two-slot faith reserve (#123). Both slots draw from the
-- one `combat_ability` pool (dauntless_abilities.lua resource_pool_override), so a cheap cast
-- delays the other slot: costs whip 20, holy grenade 35, drone 50, prayer 65, syringe 75,
-- banner 100 against a base pool of 100 at 1 faith/s (talent_settings_dauntless.lua:14-212).
-- Banner and prayer are the team-saving casts, drone and syringe the targeted support.
M.FAITH_ABILITY_TIER = {
	dauntless_banner = 3,
	dauntless_prayer = 3,
	dauntless_buff_drone = 2,
	dauntless_syringe = 2,
	dauntless_holy_grenade = 1,
	dauntless_whip = 1,
}

-- Emergency rules bypass the reserve (sisters-tactics.md, faith reserve): self or team
-- emergencies, rescues and revive cover. Banner and prayer sit in the top tier, so their
-- entries only matter if the tiers change.
M.FAITH_RESERVE_EMERGENCY_RULES = {
	dauntless_prayer_self_emergency = true,
	dauntless_prayer_low_health = true,
	dauntless_prayer_team_emergency = true,
	dauntless_prayer_protect_interactor = true,
	dauntless_buff_drone_protect_interactor = true,
	dauntless_buff_drone_peel = true,
	dauntless_syringe_revive = true,
	dauntless_whip_peel = true,
}

function M.is_faith_emergency_rule(rule)
	if rule == nil then
		return false
	end
	-- Revive cover (#86): any rule named "<ability>_revive_cover".
	return M.FAITH_RESERVE_EMERGENCY_RULES[rule] == true or string.sub(rule, -13) == "_revive_cover"
end

-- May an Act of Faith of own_name spend own_cost while other_name (the other slot, other_cost)
-- is worth more? A lower tier may spend only what leaves the other slot's cost in the pool,
-- or from a full pool: a full pool regenerates nothing, so holding it would starve the cheap
-- slot forever while the dear one waits for its trigger.
-- Returns allowed, reason ("no_reserve", "full_pool", "above_reserve" or "reserve").
function M.faith_slot_reserve(own_name, own_cost, other_name, other_cost, remaining, max)
	local own_tier = M.FAITH_ABILITY_TIER[own_name]
	local other_tier = M.FAITH_ABILITY_TIER[other_name]
	if not own_tier or not other_tier or own_tier >= other_tier then
		return true, "no_reserve"
	end
	if remaining == nil or own_cost == nil or other_cost == nil then
		return true, "no_reserve"
	end
	if max and remaining >= max then
		return true, "full_pool"
	end
	if remaining - own_cost >= other_cost then
		return true, "above_reserve"
	end

	return false, "reserve"
end

return M

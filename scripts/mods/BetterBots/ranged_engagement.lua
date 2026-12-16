-- ranged_engagement.lua — keep long-gun bots in the combat branch at range (#115).
--
-- Root cause: the bot `in_combat` node is a BtRandomUtilityNode that rolls
-- between `combat` and `follow` (bot_behavior_tree.lua:115-199). The combat
-- utility reads target_enemy_distance over max_value 40 with spline
-- (0,1)(0.25,0.25)(0.75,0)(1,0) (bot_utility_considerations.lua:4-19): 0.25 at
-- 10 m, falling to 0 at 30 m, and Utility.get_action_utility returns 0 as soon
-- as one consideration is <= 0 (utility.lua:23-62). Follow meanwhile climbs with
-- target_ally_distance (bot_utility_considerations.lua:20-36). A bot with a
-- lasgun therefore stops shooting a gunner at ~25-30 m and walks after the
-- player instead.
--
-- Fix: while the in_combat node evaluates, floor the combat utility at the
-- vanilla 10 m value for ranged targets up to the configured distance, only for
-- bots whose ranged weapon is not a close-range family. Follow keeps its own
-- curve, so a player who moves away still pulls the bot along, and the ranged
-- branch keeps its vanilla ammo/overheat/obstruction condition
-- (bt_bot_conditions.lua has_target_and_ammo_greater_than).

local _mod
local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _engagement_distance
local _close_range_ranged_policy

local M = {}

local INSTALL_SENTINEL = "__bb_ranged_engagement_installed"
local COMBAT_ACTION_NAME = "combat"
-- Vanilla combat utility at 10 m: spline point (0.25, 0.25) of max_value 40.
M.COMBAT_UTILITY_FLOOR = 0.25

local _active_unit
local _active_blackboard

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_engagement_distance = deps.engagement_distance
	_close_range_ranged_policy = deps.close_range_ranged_policy
	_active_unit = nil
	_active_blackboard = nil
end

local function _secondary_is_close_range(unit)
	local visual_loadout_extension = ScriptUnit.has_extension(unit, "visual_loadout_system")
	-- player_unit_visual_loadout_extension.lua:914
	local weapon_template = visual_loadout_extension
		and visual_loadout_extension:weapon_template_from_slot("slot_secondary")
	if not weapon_template then
		return true
	end

	return _close_range_ranged_policy ~= nil and _close_range_ranged_policy(weapon_template) ~= nil
end

-- Returns the floored utility when the floor applies, else nil.
function M.combat_utility_floor(unit, blackboard, utility)
	local max_distance = _engagement_distance and _engagement_distance() or 0
	if not max_distance or max_distance <= 0 or utility >= M.COMBAT_UTILITY_FLOOR then
		return nil
	end

	local perception = blackboard and blackboard.perception
	if not perception or perception.target_enemy_type ~= "ranged" or perception.target_ally_needs_aid then
		return nil
	end

	local distance = perception.target_enemy_distance
	if not distance or distance > max_distance then
		return nil
	end

	if _secondary_is_close_range(unit) then
		return nil
	end

	if _debug_enabled() then
		_debug_log(
			"ranged_engagement:" .. _unit_label(unit),
			_fixed_time(),
			"combat utility floored for ranged target (distance="
				.. string.format("%.1f", distance)
				.. ", vanilla="
				.. string.format("%.3f", utility)
				.. ", floor="
				.. string.format("%.2f", M.COMBAT_UTILITY_FLOOR)
				.. ", max="
				.. tostring(max_distance)
				.. ")"
		)
	end

	return M.COMBAT_UTILITY_FLOOR
end

-- True when the floor can apply, so the evaluate dispatcher in BetterBots.lua
-- only pays for the context capture when the setting is on.
function M.is_active()
	local max_distance = _engagement_distance and _engagement_distance() or 0

	return max_distance ~= nil and max_distance > 0
end

-- The single BtRandomUtilityNode.evaluate hook (BetterBots.lua) sets the bot
-- whose in_combat node is evaluating and restores the previous pair afterwards.
-- Returns the previous pair.
function M.set_evaluate_context(unit, blackboard)
	local previous_unit, previous_blackboard = _active_unit, _active_blackboard
	_active_unit, _active_blackboard = unit, blackboard

	return previous_unit, previous_blackboard
end

-- Utility defaults to the engine module; specs pass a stand-in.
-- _randomize_actions reads Utility.get_action_utility at call time
-- (bt_random_utility_node.lua:69-71), so this hook sees every roll.
function M.install_utility_hook(Utility)
	Utility = Utility or require("scripts/extension_systems/behavior/utilities/utility")
	if not Utility or rawget(Utility, INSTALL_SENTINEL) == M then
		return
	end
	Utility[INSTALL_SENTINEL] = M

	_mod:hook(Utility, "get_action_utility", function(func, action, blackboard, t, utility_data)
		local utility = func(action, blackboard, t, utility_data)
		if
			_active_blackboard == nil
			or blackboard ~= _active_blackboard
			or not action
			or action.name ~= COMBAT_ACTION_NAME
		then
			return utility
		end

		return M.combat_utility_floor(_active_unit, blackboard, utility) or utility
	end)
end

return M

-- Shared setup for the heuristics_*_spec.lua files split from the original heuristics spec.

local helper = require("test_helper")
local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
local Heuristics = helper.load_split_heuristics({
	combat_ability_identity = CombatAbilityIdentity,
})

local ctx = helper.make_context
local evaluate = Heuristics.evaluate_heuristic

return {
	helper = helper,
	CombatAbilityIdentity = CombatAbilityIdentity,
	Heuristics = Heuristics,
	ctx = ctx,
	evaluate = evaluate,
}

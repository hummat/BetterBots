-- heuristics_arbites_spec.lua — Castigator's Stance opener/blocks and Arbites talent rules (#38)

local helper = require("tests.test_helper")
local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
local Heuristics = helper.load_split_heuristics({
	combat_ability_identity = CombatAbilityIdentity,
})

local ctx = helper.make_context
local evaluate = Heuristics.evaluate_heuristic

local function forceful_stacks(count)
	return function(buff_name)
		return buff_name == "adamant_forceful_stacks" and count or 0
	end
end

describe("heuristics_arbites adamant_stance", function()
	local T = "adamant_stance"

	it("opens on a melee pack at full toughness", function()
		local ok, rule = evaluate(T, ctx({ num_nearby = 2, melee_count = 2, target_enemy_type = "melee" }))

		assert.is_true(ok)
		assert.equals("adamant_stance_melee_opener", rule)
	end)

	it("does not open while the bot is engaging at range", function()
		local ok, rule = evaluate(T, ctx({ num_nearby = 2, melee_count = 2, target_enemy_type = "ranged" }))

		assert.is_false(ok)
		assert.equals("adamant_stance_hold", rule)
	end)

	it("conservative needs a third melee enemy to open", function()
		local context = ctx({ num_nearby = 2, melee_count = 2, target_enemy_type = "melee" })

		local ok, rule = evaluate(T, context, { preset = "conservative" })

		assert.is_false(ok)
		assert.equals("adamant_stance_hold", rule)
	end)

	it("blocks with healthy toughness and nothing nearby", function()
		local ok, rule = evaluate(
			T,
			ctx({
				num_nearby = 0,
				toughness_pct = 0.9,
				target_enemy = "mauler",
				target_enemy_distance = 4,
				target_is_elite = true,
				talents = { adamant_stance_elite_kills_stack_damage = {} },
			})
		)

		assert.is_false(ok)
		assert.equals("adamant_stance_block_idle", rule)
	end)

	it("blocks while the bot must run to a downed ally", function()
		local ok, rule = evaluate(
			T,
			ctx({
				num_nearby = 3,
				melee_count = 3,
				target_enemy_type = "melee",
				target_ally_needs_aid = true,
				target_ally_need_type = "knocked_down",
				target_ally_distance = 10,
			})
		)

		assert.is_false(ok)
		assert.equals("adamant_stance_block_sprint_to_ally", rule)
	end)

	it("still fires the low-toughness emergency on the way to an ally", function()
		local ok, rule = evaluate(
			T,
			ctx({
				num_nearby = 3,
				toughness_pct = 0.2,
				target_ally_needs_aid = true,
				target_ally_need_type = "knocked_down",
				target_ally_distance = 10,
			})
		)

		assert.is_true(ok)
		assert.equals("adamant_stance_low_toughness", rule)
	end)

	it("opens on an elite in reach with the elite-kill damage talent", function()
		local ok, rule = evaluate(
			T,
			ctx({
				num_nearby = 1,
				melee_count = 1,
				target_enemy = "mauler",
				target_enemy_distance = 4,
				target_is_elite = true,
				talents = { adamant_stance_elite_kills_stack_damage = {} },
			})
		)

		assert.is_true(ok)
		assert.equals("adamant_stance_elite_kill_window", rule)
	end)

	it("holds on a lone elite without the elite-kill damage talent", function()
		local ok, rule = evaluate(
			T,
			ctx({
				num_nearby = 1,
				melee_count = 1,
				target_enemy = "mauler",
				target_enemy_distance = 4,
				target_is_elite = true,
				talents = {},
			})
		)

		assert.is_false(ok)
		assert.equals("adamant_stance_hold", rule)
	end)

	it("cashes in full Forceful stacks with the Forceful ability talent", function()
		local ok, rule = evaluate(
			T,
			ctx({
				num_nearby = 1,
				melee_count = 1,
				talents = { adamant_forceful_ability_damage = {} },
				current_stacks = forceful_stacks(10),
			})
		)

		assert.is_true(ok)
		assert.equals("adamant_stance_forceful_full_stacks", rule)
	end)

	it("keeps building Forceful below 10 stacks", function()
		local ok, rule = evaluate(
			T,
			ctx({
				num_nearby = 1,
				melee_count = 1,
				talents = { adamant_forceful_ability_damage = {} },
				current_stacks = forceful_stacks(9),
			})
		)

		assert.is_false(ok)
		assert.equals("adamant_stance_hold", rule)
	end)
end)

describe("heuristics_arbites adamant_charge", function()
	local T = "adamant_charge"

	it("charges at full Forceful stacks with the Forceful ability talent", function()
		local ok, rule = evaluate(
			T,
			ctx({
				num_nearby = 1,
				target_enemy = "gunner",
				target_enemy_distance = 6,
				talents = { adamant_forceful_ability_damage = {} },
				current_stacks = forceful_stacks(10),
			})
		)

		assert.is_true(ok)
		assert.equals("adamant_charge_forceful_full_stacks", rule)
	end)

	it("holds on the same light pressure without the talent", function()
		local ok, rule = evaluate(
			T,
			ctx({
				num_nearby = 1,
				target_enemy = "gunner",
				target_enemy_distance = 6,
				talents = {},
				current_stacks = forceful_stacks(10),
			})
		)

		assert.is_false(ok)
		assert.equals("adamant_charge_hold", rule)
	end)
end)

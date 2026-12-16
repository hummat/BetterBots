local helper = require("test_helper")

-- #38 talent-aware Veteran rules (heuristics_veteran.lua).

local talent_aware = true
local Heuristics = helper.load_split_heuristics({
	is_talent_aware_enabled = function()
		return talent_aware
	end,
})

local evaluate = Heuristics.evaluate_heuristic
local T = "veteran_combat_ability"

local function talents(...)
	local result = {}
	for i = 1, select("#", ...) do
		result[select(i, ...)] = { tier = 1 }
	end
	return result
end

local function ctx(overrides)
	local context = helper.make_context(overrides)
	context.talents = context.talents or {}
	return context
end

local function voc_opts()
	return {
		ability_extension = helper.make_veteran_ability_extension("squad_leader", "veteran_shout"),
		conditions = helper.make_conditions(false),
	}
end

local function stance_opts()
	return {
		ability_extension = helper.make_veteran_ability_extension("ranger", "veteran_stance"),
		conditions = helper.make_conditions(false),
	}
end

local function downed_ally(distance, extra)
	local overrides = {
		num_nearby = 0,
		target_ally_needs_aid = true,
		target_ally_need_type = "knocked_down",
		target_ally_distance = distance,
	}
	for k, v in pairs(extra or {}) do
		overrides[k] = v
	end
	return ctx(overrides)
end

describe("heuristics_veteran talent rules", function()
	before_each(function()
		talent_aware = true
	end)

	describe("Voice of Command", function()
		it("revives a downed ally inside the reduced shout radius", function()
			local ok, rule = evaluate(
				T,
				downed_ally(5, { talents = talents("veteran_combat_ability_revive_nearby_allies") }),
				voc_opts()
			)

			assert.is_true(ok)
			assert.equals("veteran_voc_revive_talent", rule)
		end)

		it("keeps the generic ally-aid shout without the revive talent", function()
			local ok, rule = evaluate(T, downed_ally(5), voc_opts())

			assert.is_true(ok)
			assert.equals("veteran_voc_ally_aid", rule)
		end)

		it("holds the revive shout for a downed ally beyond 6 m", function()
			local ok, rule = evaluate(
				T,
				downed_ally(7, { talents = talents("veteran_combat_ability_revive_nearby_allies") }),
				voc_opts()
			)

			assert.is_false(ok)
			assert.equals("veteran_voc_hold_revive_out_of_range", rule)
		end)

		it("shouts at 7 m without the revive talent", function()
			local ok, rule = evaluate(T, downed_ally(7), voc_opts())

			assert.is_true(ok)
			assert.equals("veteran_voc_ally_aid", rule)
		end)

		it("blocks a full-toughness shout against two enemies", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 2, toughness_pct = 0.90 }), voc_opts())

			assert.is_false(ok)
			assert.equals("veteran_voc_block_full_toughness", rule)
		end)

		it("shouts at full toughness once surrounded", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3, toughness_pct = 0.90 }), voc_opts())

			assert.is_true(ok)
			assert.equals("veteran_voc_surrounded", rule)
		end)

		it("shouts at full toughness when the team is low", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					toughness_pct = 0.90,
					allies_in_coherency = 2,
					avg_ally_toughness_pct = 0.30,
					talents = talents("veteran_combat_ability_increase_and_restore_toughness_to_coherency"),
				}),
				voc_opts()
			)

			assert.is_true(ok)
			assert.equals("veteran_voc_duty_and_honour_team", rule)
		end)

		it("holds for a low team without Duty and Honour", function()
			local ok, rule = evaluate(
				T,
				ctx({ num_nearby = 1, toughness_pct = 0.90, allies_in_coherency = 2, avg_ally_toughness_pct = 0.30 }),
				voc_opts()
			)

			assert.is_false(ok)
			assert.equals("veteran_voc_hold", rule)
		end)
	end)

	describe("Executioner's Stance", function()
		it("holds with no elite or special in sight", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 3,
					target_enemy = "enemy",
					talents = talents("veteran_combat_ability_elite_and_special_outlines"),
				}),
				stance_opts()
			)

			assert.is_false(ok)
			assert.equals("veteran_stance_hold", rule)
		end)

		it("casts on one outlined target with Executioner's Stance", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					elite_count = 1,
					target_enemy = "enemy",
					talents = talents("veteran_combat_ability_elite_and_special_outlines"),
				}),
				stance_opts()
			)

			assert.is_true(ok)
			assert.equals("veteran_stance_executioner_refresh", rule)
		end)

		it("holds the same fight without the outline talent", function()
			local ok, rule =
				evaluate(T, ctx({ num_nearby = 1, elite_count = 1, target_enemy = "enemy" }), stance_opts())

			assert.is_false(ok)
			assert.equals("veteran_stance_hold", rule)
		end)

		it("casts on a monster target with ogryn outlines", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					target_enemy = "monster",
					target_is_monster = true,
					talents = talents("veteran_combat_ability_ogryn_outlines"),
				}),
				stance_opts()
			)

			assert.is_true(ok)
			assert.equals("veteran_stance_ogryn_outlines_monster", rule)
		end)

		it("holds on a monster without ogryn outlines", function()
			local ok, rule =
				evaluate(T, ctx({ num_nearby = 1, target_enemy = "monster", target_is_monster = true }), stance_opts())

			assert.is_false(ok)
			assert.equals("veteran_stance_hold", rule)
		end)

		it("holds when talent-aware abilities are off", function()
			talent_aware = false
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					elite_count = 1,
					target_enemy = "enemy",
					talents = talents("veteran_combat_ability_elite_and_special_outlines"),
				}),
				stance_opts()
			)

			assert.is_false(ok)
			assert.equals("veteran_stance_hold", rule)
		end)
	end)
end)

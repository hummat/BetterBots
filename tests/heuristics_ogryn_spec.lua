local helper = require("test_helper")

-- #38 talent-aware Ogryn rules (heuristics_ogryn.lua).

local talent_aware = true
local Heuristics = helper.load_split_heuristics({
	is_talent_aware_enabled = function()
		return talent_aware
	end,
})

local evaluate = Heuristics.evaluate_heuristic

local function talents(...)
	local result = {}
	for i = 1, select("#", ...) do
		result[select(i, ...)] = { tier = 1 }
	end
	return result
end

local function plates(count)
	return function(buff_name)
		return buff_name == "ogryn_carapace_armor_child" and count or 0
	end
end

local function ctx(overrides)
	local context = helper.make_context(overrides)
	context.talents = context.talents or {}
	context.current_stacks = context.current_stacks or plates(0)
	return context
end

describe("Big Box throw on a taunted elite", function()
	local evaluate_grenade = Heuristics.evaluate_grenade_heuristic

	local function marked_target(stacks_on_target, distance)
		local context = ctx({
			num_nearby = 1,
			target_enemy = "crusher",
			target_is_elite = true,
			target_is_elite_special = true,
			target_enemy_distance = distance,
		})
		context.enemy_buff_stacks = function(enemy_unit, buff_name)
			if enemy_unit == "crusher" and buff_name == "ogryn_taunt_increased_damage_taken_buff" then
				return stacks_on_target
			end
			return 0
		end
		return context
	end

	before_each(function()
		talent_aware = true
	end)

	it("throws the box at an elite under the taunt debuff", function()
		local ok, rule = evaluate_grenade("ogryn_grenade_box", marked_target(1, 6))

		assert.is_true(ok)
		assert.equals("grenade_box_taunt_combo", rule)
	end)

	it("throws the cluster box at an elite under the taunt debuff", function()
		local ok, rule = evaluate_grenade("ogryn_grenade_box_cluster", marked_target(1, 6))

		assert.is_true(ok)
		assert.equals("grenade_box_cluster_taunt_combo", rule)
	end)

	it("holds the box for an unmarked elite", function()
		local ok = evaluate_grenade("ogryn_grenade_box", marked_target(0, 6))

		assert.is_false(ok)
	end)

	it("keeps the point-blank block for a marked elite", function()
		local ok, rule = evaluate_grenade("ogryn_grenade_box", marked_target(1, 2))

		assert.is_false(ok)
		assert.equals("grenade_box_block_melee_range", rule)
	end)
end)

describe("heuristics_ogryn talent rules", function()
	before_each(function()
		talent_aware = true
	end)

	describe("ogryn_charge", function()
		local function longer_charge_target(with_talent)
			return ctx({
				num_nearby = 1,
				target_enemy = "enemy",
				opportunity_target_enemy = "enemy",
				target_enemy_distance = 22,
				talents = with_talent and talents("ogryn_longer_charge") or nil,
			})
		end

		it("reaches an opportunity target past the base range with the longer charge", function()
			local ok, rule = evaluate("ogryn_charge", longer_charge_target(true))

			assert.is_true(ok)
			assert.equals("ogryn_charge_longer_opportunity", rule)
		end)

		it("holds the same target without the longer charge", function()
			local ok, rule = evaluate("ogryn_charge", longer_charge_target(false))

			assert.is_false(ok)
			assert.equals("ogryn_charge_hold", rule)
		end)

		it("holds beyond the longer charge's 24 m", function()
			local context = longer_charge_target(true)
			context.target_enemy_distance = 30

			local ok, rule = evaluate("ogryn_charge", context)

			assert.is_false(ok)
			assert.equals("ogryn_charge_hold", rule)
		end)

		it("charges through a crowd for toughness with the toughness modifier", function()
			local ok, rule = evaluate(
				"ogryn_charge",
				ctx({
					num_nearby = 3,
					toughness_pct = 0.45,
					target_enemy = "enemy",
					target_enemy_distance = 5,
					talents = talents("ogryn_charge_toughness"),
				})
			)

			assert.is_true(ok)
			assert.equals("ogryn_charge_toughness_crowd", rule)
		end)

		it("holds that crowd without the toughness modifier", function()
			local ok, rule = evaluate(
				"ogryn_charge",
				ctx({ num_nearby = 3, toughness_pct = 0.45, target_enemy = "enemy", target_enemy_distance = 5 })
			)

			assert.is_false(ok)
			assert.equals("ogryn_charge_hold", rule)
		end)

		it("escapes once Heavy Plating is stripped", function()
			local ok, rule = evaluate(
				"ogryn_charge",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.40,
					target_enemy = "enemy",
					target_enemy_distance = 5,
					talents = talents("ogryn_carapace_armor"),
					current_stacks = plates(2),
				})
			)

			assert.is_true(ok)
			assert.equals("ogryn_charge_carapace_stripped_escape", rule)
		end)

		it("stays while the plates hold", function()
			local ok, rule = evaluate(
				"ogryn_charge",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.40,
					target_enemy = "enemy",
					target_enemy_distance = 5,
					talents = talents("ogryn_carapace_armor"),
					current_stacks = plates(9),
				})
			)

			assert.is_false(ok)
			assert.equals("ogryn_charge_hold", rule)
		end)
	end)

	describe("ogryn_taunt_shout", function()
		it("taunts at low toughness with No Pain! to refill on hits", function()
			local ok, rule = evaluate(
				"ogryn_taunt_shout",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.35,
					health_pct = 0.80,
					talents = talents("ogryn_taunt_restore_toughness"),
				})
			)

			assert.is_true(ok)
			assert.equals("ogryn_taunt_no_pain_toughness", rule)
		end)

		it("holds at low toughness without No Pain!", function()
			local ok, rule =
				evaluate("ogryn_taunt_shout", ctx({ num_nearby = 2, toughness_pct = 0.35, health_pct = 0.80 }))

			assert.is_false(ok)
			assert.equals("ogryn_taunt_hold", rule)
		end)

		it("skips horde aggro once Heavy Plating is stripped", function()
			local ok, rule = evaluate(
				"ogryn_taunt_shout",
				ctx({
					num_nearby = 3,
					toughness_pct = 0.45,
					talents = talents("ogryn_carapace_armor"),
					current_stacks = plates(2),
				})
			)

			assert.is_false(ok)
			assert.equals("ogryn_taunt_block_carapace_stripped", rule)
		end)

		it("still taunts the horde without Heavy Plating", function()
			local ok, rule = evaluate("ogryn_taunt_shout", ctx({ num_nearby = 3, toughness_pct = 0.45 }))

			assert.is_true(ok)
			assert.equals("ogryn_taunt_horde_control", rule)
		end)

		it("still covers a downed ally with stripped plates", function()
			local ok, rule = evaluate(
				"ogryn_taunt_shout",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.45,
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
					talents = talents("ogryn_carapace_armor"),
					current_stacks = plates(2),
				})
			)

			assert.is_true(ok)
			assert.equals("ogryn_taunt_ally_aid", rule)
		end)

		it("taunts with full plates against a smaller crowd", function()
			local ok, rule = evaluate(
				"ogryn_taunt_shout",
				ctx({ num_nearby = 2, talents = talents("ogryn_carapace_armor"), current_stacks = plates(10) })
			)

			assert.is_true(ok)
			assert.equals("ogryn_taunt_carapace_full_plates", rule)
		end)

		it("holds that crowd with half the plates", function()
			local ok, rule = evaluate(
				"ogryn_taunt_shout",
				ctx({ num_nearby = 2, talents = talents("ogryn_carapace_armor"), current_stacks = plates(5) })
			)

			assert.is_false(ok)
			assert.equals("ogryn_taunt_hold", rule)
		end)

		it("taunts an elite to mark it with Valuable Distraction", function()
			local ok, rule = evaluate(
				"ogryn_taunt_shout",
				ctx({ num_nearby = 1, elite_count = 1, talents = talents("ogryn_taunt_damage_taken_increase") })
			)

			assert.is_true(ok)
			assert.equals("ogryn_taunt_distraction_priority", rule)
		end)

		it("holds a lone elite without Valuable Distraction", function()
			local ok, rule = evaluate("ogryn_taunt_shout", ctx({ num_nearby = 1, elite_count = 1 }))

			assert.is_false(ok)
			assert.equals("ogryn_taunt_hold", rule)
		end)

		it("taunts a smaller horde with Go Again", function()
			local ok, rule = evaluate(
				"ogryn_taunt_shout",
				ctx({ num_nearby = 2, talents = talents("ogryn_taunt_staggers_reduce_cooldown") })
			)

			assert.is_true(ok)
			assert.equals("ogryn_taunt_go_again_horde", rule)
		end)

		local function elite_pack(grenade_name, charges, with_talent)
			return ctx({
				num_nearby = 2,
				elite_count = 2,
				toughness_pct = 0.25,
				health_pct = 0.80,
				grenade_ability_name = grenade_name,
				grenade_ability_charges = charges,
				talents = with_talent and talents("ogryn_taunt_damage_taken_increase") or nil,
			})
		end

		it("taunts an elite pack to set up a ready Big Box", function()
			local ok, rule = evaluate("ogryn_taunt_shout", elite_pack("ogryn_grenade_box", 1, true))

			assert.is_true(ok)
			assert.equals("ogryn_taunt_big_box_combo", rule)
		end)

		it("counts the cluster box as a Big Box", function()
			local ok, rule = evaluate("ogryn_taunt_shout", elite_pack("ogryn_grenade_box_cluster", 2, true))

			assert.is_true(ok)
			assert.equals("ogryn_taunt_big_box_combo", rule)
		end)

		it("skips the combo with the box out of charges", function()
			local ok, rule = evaluate("ogryn_taunt_shout", elite_pack("ogryn_grenade_box", 0, true))

			assert.is_false(ok)
			assert.equals("ogryn_taunt_hold", rule)
		end)

		it("skips the combo with a rock in hand", function()
			local ok, rule = evaluate("ogryn_taunt_shout", elite_pack("ogryn_grenade_friend_rock", 3, true))

			assert.is_false(ok)
			assert.equals("ogryn_taunt_hold", rule)
		end)

		it("skips the combo without Valuable Distraction, which applies the debuff", function()
			local ok, rule = evaluate("ogryn_taunt_shout", elite_pack("ogryn_grenade_box", 1, false))

			assert.is_false(ok)
			assert.equals("ogryn_taunt_hold", rule)
		end)

		it("holds the smaller horde when talent-aware abilities are off", function()
			talent_aware = false
			local ok, rule = evaluate(
				"ogryn_taunt_shout",
				ctx({ num_nearby = 2, talents = talents("ogryn_taunt_staggers_reduce_cooldown") })
			)

			assert.is_false(ok)
			assert.equals("ogryn_taunt_hold", rule)
		end)
	end)
end)

local H = require("tests.heuristics_helper")
local helper = H.helper
local CombatAbilityIdentity = H.CombatAbilityIdentity
local ctx = H.ctx
local evaluate = H.evaluate

describe("heuristics", function()
	-- ogryn_charge
	describe("ogryn_charge", function()
		local T = "ogryn_charge"

		it("blocks when target too close", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 3,
				})
			)
			assert.is_false(ok)
			assert.matches("too_close", rule)
		end)

		it("activates on priority target", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 8,
					priority_target_enemy = "priority",
				})
			)
			assert.is_true(ok)
			assert.matches("priority_target", rule)
		end)

		it("activates for ally aid", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
					target_ally_distance = 10,
				})
			)
			assert.is_true(ok)
			assert.matches("ally_aid", rule)
		end)

		it("does not charge for soft ally aid during a lull", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_ally_needs_aid = true,
					target_ally_need_type = "in_need_of_heal",
					target_ally_distance = 10,
				})
			)
			assert.is_false(ok)
			assert.matches("no_target", rule)
		end)

		it("blocks when ally too close for charge", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_ally_needs_aid = true,
					target_ally_distance = 5,
					num_nearby = 1,
					target_enemy = "unit",
					target_enemy_distance = 8,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("activates as escape when overwhelmed", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 4,
					toughness_pct = 0.15,
					target_enemy = "unit",
					target_enemy_distance = 8,
				})
			)
			assert.is_true(ok)
			assert.matches("escape", rule)
		end)

		it("blocks with no pressure", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 0 }))
			assert.is_false(ok)
			assert.matches("no_pressure", rule)
		end)
	end)

	-- ogryn_taunt_shout
	describe("ogryn_taunt", function()
		local T = "ogryn_taunt_shout"

		it("blocks when too fragile", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 3,
					toughness_pct = 0.15,
					health_pct = 0.25,
				})
			)
			assert.is_false(ok)
			assert.matches("too_fragile", rule)
		end)

		it("activates for ally aid when healthy", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					target_ally_needs_aid = true,
					toughness_pct = 0.50,
				})
			)
			assert.is_true(ok)
			assert.matches("ally_aid", rule)
		end)

		it("activates for horde control", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 4,
					toughness_pct = 0.50,
					health_pct = 0.40,
				})
			)
			assert.is_true(ok)
			assert.matches("horde_control", rule)
		end)

		it("holds low-value use", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					challenge_rating_sum = 1.0,
					toughness_pct = 0.80,
				})
			)
			assert.is_false(ok)
			assert.equals("ogryn_taunt_hold", rule)
		end)
	end)

	-- ogryn_gunlugger_stance
	describe("ogryn_gunlugger", function()
		local T = "ogryn_gunlugger_stance"

		it("blocks under melee pressure", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 4, target_enemy_distance = 10 }))
			assert.is_false(ok)
			assert.matches("melee_pressure", rule)
		end)

		it("blocks when target too close", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					target_enemy_distance = 3,
					challenge_rating_sum = 3.0,
				})
			)
			assert.is_false(ok)
			assert.matches("too_close", rule)
		end)

		it("blocks low threat", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					target_enemy_distance = 10,
					challenge_rating_sum = 1.0,
				})
			)
			assert.is_false(ok)
			assert.matches("low_threat", rule)
		end)

		it("activates on urgent target", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					target_enemy_distance = 8,
					challenge_rating_sum = 3.0,
					urgent_target_enemy = "urgent",
				})
			)
			assert.is_true(ok)
			assert.matches("urgent_target", rule)
		end)

		it("activates on ranged pack", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					target_enemy_distance = 10,
					target_enemy_type = "ranged",
					challenge_rating_sum = 3.0,
					elite_count = 1,
					special_count = 1,
				})
			)
			assert.is_true(ok)
			assert.matches("ranged_pack", rule)
		end)

		it("allows armor-pen builds to spend Point-Blank Barrage on hard range targets", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					target_enemy_distance = 8,
					challenge_rating_sum = 2.0,
					target_is_super_armor = true,
					talents = {
						ogryn_special_ammo_armor_pen = true,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("armor_pen_target", rule)
		end)

		it("allows armor-pen builds to spend Point-Blank Barrage on the current priority target", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					target_enemy = "priority_unit",
					priority_target_enemy = "priority_unit",
					target_enemy_distance = 8,
					challenge_rating_sum = 1.0,
					talents = {
						ogryn_special_ammo_armor_pen = true,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("armor_pen_target", rule)
		end)

		it(
			"does not spend armor-pen Barrage on a non-priority current target just because another priority enemy exists",
			function()
				local ok, rule = evaluate(
					T,
					ctx({
						num_nearby = 1,
						target_enemy = "current_unit",
						priority_target_enemy = "other_priority_unit",
						target_enemy_distance = 8,
						challenge_rating_sum = 1.0,
						talents = {
							ogryn_special_ammo_armor_pen = true,
						},
					})
				)
				assert.is_false(ok)
				assert.matches("block_low_threat", rule)
			end
		)

		it("lets fire-shots builds trigger on medium-range crowd pressure", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					target_enemy_distance = 7,
					target_enemy_type = "melee",
					challenge_rating_sum = 2.0,
					talents = {
						ogryn_special_ammo_fire_shots = true,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("fire_shots_pressure", rule)
		end)

		it("uses toughness-regen builds as ranged sustain instead of only damage burst", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					target_enemy_distance = 8,
					target_enemy_type = "ranged",
					toughness_pct = 0.45,
					challenge_rating_sum = 2.0,
					talents = {
						ogryn_ranged_stance_toughness_regen = true,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("toughness_regen_sustain", rule)
		end)

		it("does not use toughness-regen sustain when toughness is above the threshold", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					target_enemy_distance = 8,
					target_enemy_type = "ranged",
					toughness_pct = 0.65,
					challenge_rating_sum = 2.0,
					talents = {
						ogryn_ranged_stance_toughness_regen = true,
					},
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("logs once when build-aware ogryn heuristics receive a nil talents table", function()
			local debug_logs = {}
			local DiagnosticHeuristics = helper.load_split_heuristics({
				combat_ability_identity = CombatAbilityIdentity,
				debug_log = function(key, fixed_t, message)
					debug_logs[#debug_logs + 1] = {
						key = key,
						fixed_t = fixed_t,
						message = message,
					}
				end,
				debug_enabled = function()
					return true
				end,
			})
			local first_context = ctx({
				num_nearby = 1,
				target_enemy_distance = 8,
				challenge_rating_sum = 3.0,
				urgent_target_enemy = "urgent",
			})
			local second_context = ctx({
				num_nearby = 1,
				target_enemy_distance = 8,
				challenge_rating_sum = 3.0,
				urgent_target_enemy = "urgent",
			})

			first_context.talents = nil
			second_context.talents = nil

			DiagnosticHeuristics.evaluate_heuristic(T, first_context)
			DiagnosticHeuristics.evaluate_heuristic(T, second_context)

			assert.equals(1, #debug_logs)
			assert.equals("missing_talents_context:ogryn", debug_logs[1].key)
			assert.matches(
				"ogryn heuristic context missing talents table; build-aware checks falling back to untuned defaults",
				debug_logs[1].message,
				1,
				true
			)
		end)
	end)

	-- adamant_stance
	describe("adamant_stance", function()
		local T = "adamant_stance"

		it("activates on low toughness", function()
			local ok, rule = evaluate(T, ctx({ toughness_pct = 0.25 }))
			assert.is_true(ok)
			assert.matches("low_toughness", rule)
		end)

		it("activates when surrounded", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3, toughness_pct = 0.55 }))
			assert.is_true(ok)
			assert.matches("surrounded", rule)
		end)

		it("activates on monster pressure", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_is_monster = true,
					target_enemy_distance = 5,
				})
			)
			assert.is_true(ok)
			assert.matches("monster_pressure", rule)
		end)

		it("holds in safe state", function()
			local ok, rule = evaluate(T, ctx({ toughness_pct = 0.80, num_nearby = 1 }))
			assert.is_false(ok)
			assert.equals("adamant_stance_hold", rule)
		end)
	end)

	-- adamant_charge
	describe("adamant_charge", function()
		local T = "adamant_charge"

		it("blocks when target too close", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 2,
				})
			)
			assert.is_false(ok)
			assert.matches("too_close", rule)
		end)

		it("blocks with no pressure", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 0 }))
			assert.is_false(ok)
			assert.matches("no_pressure", rule)
		end)

		it("activates on density", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					target_enemy_distance = 6,
				})
			)
			assert.is_true(ok)
			assert.matches("density", rule)
		end)

		it("activates on elite at range", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_is_elite_special = true,
					target_enemy_distance = 6,
				})
			)
			assert.is_true(ok)
			assert.matches("elite_special", rule)
		end)

		it("activates for ally rescue at range", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy_distance = 6,
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
					target_ally_distance = 10,
				})
			)
			assert.is_true(ok)
			assert.matches("ally_aid", rule)
		end)

		it("does not charge for soft ally aid during a lull", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy_distance = 6,
					target_ally_needs_aid = true,
					target_ally_need_type = "in_need_of_heal",
					target_ally_distance = 10,
				})
			)
			assert.is_false(ok)
			assert.matches("no_pressure", rule)
		end)

		it("blocks ally rescue when ally too close", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					target_enemy_distance = 6,
					target_ally_needs_aid = true,
					target_ally_distance = 2,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)
	end)

	-- adamant_shout
	describe("adamant_shout", function()
		local T = "adamant_shout"

		it("activates on low toughness + crowd", function()
			local ok, rule = evaluate(T, ctx({ toughness_pct = 0.20, num_nearby = 2 }))
			assert.is_true(ok)
			assert.matches("low_toughness", rule)
		end)

		it("activates on high density", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 5, toughness_pct = 0.45 }))
			assert.is_true(ok)
			assert.matches("density", rule)
		end)

		it("activates on elite pressure", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					elite_count = 1,
					toughness_pct = 0.45,
				})
			)
			assert.is_true(ok)
			assert.matches("elite_pressure", rule)
		end)

		it("holds when safe", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 1, toughness_pct = 0.80 }))
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)
	end)

	-- broker_focus
	describe("broker_focus", function()
		local T = "broker_focus"

		it("blocks with no enemies", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 0 }))
			assert.is_false(ok)
			assert.matches("no_enemies", rule)
		end)

		it("activates on low toughness", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 1, toughness_pct = 0.35 }))
			assert.is_true(ok)
			assert.matches("low_toughness", rule)
		end)

		it("activates on ranged pressure", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					target_enemy_type = "ranged",
				})
			)
			assert.is_true(ok)
			assert.matches("ranged_pressure", rule)
		end)

		it("activates on density", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 5 }))
			assert.is_true(ok)
			assert.matches("density", rule)
		end)

		it("holds when safe", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 2, toughness_pct = 0.80 }))
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)
	end)

	-- broker_punk_rage
	describe("broker_rage", function()
		local T = "broker_punk_rage"

		it("blocks with no enemies", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 0 }))
			assert.is_false(ok)
			assert.matches("no_enemies", rule)
		end)

		it("activates on low toughness", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 1, toughness_pct = 0.35 }))
			assert.is_true(ok)
			assert.matches("low_toughness", rule)
		end)

		it("activates on melee pressure", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3, melee_count = 2 }))
			assert.is_true(ok)
			assert.matches("melee_pressure", rule)
		end)

		it("activates on elite pressure", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 1, elite_count = 1 }))
			assert.is_true(ok)
			assert.matches("elite_pressure", rule)
		end)

		it("blocks ranged-only low count", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					target_enemy_type = "ranged",
					toughness_pct = 0.80,
				})
			)
			assert.is_false(ok)
			assert.matches("ranged_only", rule)
		end)
	end)
end)

local H = require("tests.heuristics_helper")
local helper = H.helper
local Heuristics = H.Heuristics
local ctx = H.ctx
local evaluate = H.evaluate

describe("heuristics", function()
	-- zealot_relic (item-based)
	describe("zealot_relic", function()
		local eval_item = Heuristics.evaluate_item_heuristic

		it("blocks when overwhelmed and fragile", function()
			local ok, rule = eval_item(
				"zealot_relic",
				ctx({
					num_nearby = 5,
					toughness_pct = 0.20,
					allies_in_coherency = 2,
				})
			)
			assert.is_false(ok)
			assert.matches("overwhelmed", rule)
		end)

		it("does not block overwhelmed if toughness ok", function()
			local ok, rule = eval_item(
				"zealot_relic",
				ctx({
					num_nearby = 6,
					toughness_pct = 0.50,
					allies_in_coherency = 2,
					avg_ally_toughness_pct = 0.30,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("activates on team low toughness", function()
			local ok, rule = eval_item(
				"zealot_relic",
				ctx({
					num_nearby = 1,
					allies_in_coherency = 2,
					avg_ally_toughness_pct = 0.30,
				})
			)
			assert.is_true(ok)
			assert.matches("team_low_toughness", rule)
		end)

		it("activates on self critical toughness even without allies", function()
			local ok, rule = eval_item(
				"zealot_relic",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.20,
					allies_in_coherency = 0,
				})
			)
			assert.is_true(ok)
			assert.matches("self_critical", rule)
		end)

		it("blocks with no allies when toughness is fine", function()
			local ok, rule = eval_item(
				"zealot_relic",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.60,
					allies_in_coherency = 0,
				})
			)
			assert.is_false(ok)
			assert.matches("no_allies", rule)
		end)

		it("holds in safe state with allies", function()
			local ok, rule = eval_item(
				"zealot_relic",
				ctx({
					num_nearby = 1,
					allies_in_coherency = 2,
					avg_ally_toughness_pct = 0.80,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("blocks self_critical when num_nearby too high", function()
			local ok, rule = eval_item(
				"zealot_relic",
				ctx({
					num_nearby = 3,
					toughness_pct = 0.20,
					allies_in_coherency = 0,
				})
			)
			assert.is_false(ok)
			assert.matches("no_allies", rule)
		end)

		it("does not block overwhelmed at exact threshold", function()
			local ok, rule = eval_item(
				"zealot_relic",
				ctx({
					num_nearby = 5,
					toughness_pct = 0.30,
					allies_in_coherency = 2,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("activates in hazard with nearby enemies", function()
			local ok, rule = eval_item(
				"zealot_relic",
				ctx({
					in_hazard = true,
					num_nearby = 2,
					allies_in_coherency = 0,
				})
			)
			assert.is_true(ok)
			assert.matches("hazard", rule)
		end)

		it("returns false for unknown item ability", function()
			local ok, rule = eval_item("unknown_ability_xyz", ctx({ num_nearby = 5 }))
			assert.is_false(ok)
			assert.matches("unknown_item", rule)
		end)
	end)

	-- force_field (item-based)
	describe("force_field", function()
		local eval_item = Heuristics.evaluate_item_heuristic

		it("blocks with no threats", function()
			local ok, rule = eval_item("psyker_force_field", ctx({ num_nearby = 0 }))
			assert.is_false(ok)
			assert.matches("no_threats", rule)
		end)

		it("blocks when safe", function()
			local ok, rule = eval_item(
				"psyker_force_field",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.90,
				})
			)
			assert.is_false(ok)
			assert.matches("safe", rule)
		end)

		it("activates under pressure", function()
			local ok, rule = eval_item(
				"psyker_force_field",
				ctx({
					num_nearby = 4,
					toughness_pct = 0.30,
				})
			)
			assert.is_true(ok)
			assert.matches("pressure", rule)
		end)

		it("activates on ally aid", function()
			local ok, rule = eval_item(
				"psyker_force_field",
				ctx({
					num_nearby = 1,
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
				})
			)
			assert.is_true(ok)
			assert.matches("ally_aid", rule)
		end)

		it("holds soft ally aid with only light pressure", function()
			local ok, rule = eval_item(
				"psyker_force_field",
				ctx({
					num_nearby = 1,
					toughness_pct = 0.95,
					target_ally_needs_aid = true,
					target_ally_need_type = "in_need_of_heal",
				})
			)
			assert.is_false(ok)
			assert.matches("safe", rule)
		end)

		it("activates soft ally aid with real pressure", function()
			local ok, rule = eval_item(
				"psyker_force_field",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.95,
					target_ally_needs_aid = true,
					target_ally_need_type = "in_need_of_heal",
				})
			)
			assert.is_true(ok)
			assert.matches("ally_aid", rule)
		end)

		it("activates on ranged pressure without num_nearby gate", function()
			local ok, rule = eval_item(
				"psyker_force_field",
				ctx({
					num_nearby = 0,
					target_enemy_type = "ranged",
					toughness_pct = 0.40,
					target_enemy = true,
				})
			)
			assert.is_true(ok)
			assert.matches("ranged", rule)
		end)

		it("all variants use same heuristic", function()
			local c = ctx({ num_nearby = 4, toughness_pct = 0.30 })
			local ok1, rule1 = eval_item("psyker_force_field", c)
			local ok2, rule2 = eval_item("psyker_force_field_improved", c)
			local ok3, rule3 = eval_item("psyker_force_field_dome", c)
			assert.is_true(ok1)
			assert.is_true(ok2)
			assert.is_true(ok3)
			assert.are.equal(rule1, rule2)
			assert.are.equal(rule2, rule3)
		end)

		it("holds in moderate state", function()
			local ok, rule = eval_item(
				"psyker_force_field",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.60,
					target_enemy = true,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("activates on ally aid even when toughness is high", function()
			local ok, rule = eval_item(
				"psyker_force_field",
				ctx({
					num_nearby = 1,
					toughness_pct = 0.95,
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
				})
			)
			assert.is_true(ok)
			assert.matches("ally_aid", rule)
		end)

		it("does not block safe at exact boundary", function()
			local ok, rule = eval_item(
				"psyker_force_field",
				ctx({
					num_nearby = 4,
					toughness_pct = 0.80,
					target_enemy = true,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)
	end)

	-- adamant_area_buff_drone (item-based)
	describe("adamant_area_buff_drone", function()
		local eval_item = Heuristics.evaluate_item_heuristic

		it("blocks with no allies", function()
			local ok, rule = eval_item(
				"adamant_area_buff_drone",
				ctx({
					num_nearby = 5,
					allies_in_coherency = 2,
					allies_within_drone_radius = 0,
				})
			)
			assert.is_false(ok)
			assert.matches("no_allies", rule)
		end)

		it("blocks with few enemies", function()
			local ok, rule = eval_item(
				"adamant_area_buff_drone",
				ctx({
					num_nearby = 2,
					allies_within_drone_radius = 2,
				})
			)
			assert.is_false(ok)
			assert.matches("low_value", rule)
		end)

		it("activates on team horde", function()
			local ok, rule = eval_item(
				"adamant_area_buff_drone",
				ctx({
					num_nearby = 5,
					allies_within_drone_radius = 2,
				})
			)
			assert.is_true(ok)
			assert.matches("team_horde", rule)
		end)

		it("activates on monster fight with ally", function()
			local ok, rule = eval_item(
				"adamant_area_buff_drone",
				ctx({
					num_nearby = 3,
					allies_within_drone_radius = 1,
					target_is_monster = true,
				})
			)
			assert.is_true(ok)
			assert.matches("monster", rule)
		end)

		it("activates on monster fight even with few enemies", function()
			local ok, rule = eval_item(
				"adamant_area_buff_drone",
				ctx({
					num_nearby = 1,
					allies_within_drone_radius = 1,
					target_is_monster = true,
				})
			)
			assert.is_true(ok)
			assert.matches("monster", rule)
		end)

		it("activates when overwhelmed", function()
			local ok, rule = eval_item(
				"adamant_area_buff_drone",
				ctx({
					num_nearby = 6,
					allies_within_drone_radius = 1,
					toughness_pct = 0.40,
				})
			)
			assert.is_true(ok)
			assert.matches("overwhelmed", rule)
		end)

		it("holds in moderate state", function()
			local ok, rule = eval_item(
				"adamant_area_buff_drone",
				ctx({
					num_nearby = 3,
					allies_within_drone_radius = 1,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)
	end)

	-- broker_ability_stimm_field (item-based)
	describe("broker_ability_stimm_field", function()
		local eval_item = Heuristics.evaluate_item_heuristic

		it("blocks with no allies", function()
			local ok, rule = eval_item(
				"broker_ability_stimm_field",
				ctx({
					num_nearby = 3,
					allies_in_coherency = 0,
				})
			)
			assert.is_false(ok)
			assert.matches("no_allies", rule)
		end)

		it("activates on ally corruption", function()
			local ok, rule = eval_item(
				"broker_ability_stimm_field",
				ctx({
					num_nearby = 2,
					allies_in_coherency = 1,
					max_ally_corruption_pct = 0.40,
				})
			)
			assert.is_true(ok)
			assert.matches("corruption", rule)
		end)

		it("activates on ally corruption during lull", function()
			local ok, rule = eval_item(
				"broker_ability_stimm_field",
				ctx({
					num_nearby = 0,
					allies_in_coherency = 2,
					max_ally_corruption_pct = 0.50,
				})
			)
			assert.is_true(ok)
			assert.matches("corruption", rule)
		end)

		it("does not activate on low corruption", function()
			local ok, rule = eval_item(
				"broker_ability_stimm_field",
				ctx({
					num_nearby = 2,
					allies_in_coherency = 1,
					max_ally_corruption_pct = 0.20,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("activates on ally aid with pressure", function()
			local ok, rule = eval_item(
				"broker_ability_stimm_field",
				ctx({
					num_nearby = 3,
					allies_in_coherency = 1,
					target_ally_needs_aid = true,
				})
			)
			assert.is_true(ok)
			assert.matches("ally_aid", rule)
		end)

		it("holds in safe state", function()
			local ok, rule = eval_item(
				"broker_ability_stimm_field",
				ctx({
					num_nearby = 2,
					allies_in_coherency = 2,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)
	end)

	-- interaction protection branches (#37 Task 3)
	describe("interaction protection", function()
		local eval_item = Heuristics.evaluate_item_heuristic

		describe("ogryn_taunt", function()
			it("activates with ally interacting and 1 enemy", function()
				local ok, rule = evaluate(
					"ogryn_taunt_shout",
					ctx({
						ally_interacting = true,
						num_nearby = 1,
						toughness_pct = 0.50,
					})
				)
				assert.is_true(ok)
				assert.matches("protect_interactor", rule)
			end)

			it("blocks when too fragile overrides interactor protection", function()
				local ok, rule = evaluate(
					"ogryn_taunt_shout",
					ctx({
						ally_interacting = true,
						num_nearby = 2,
						toughness_pct = 0.15,
						health_pct = 0.25,
					})
				)
				assert.is_false(ok)
				assert.matches("too_fragile", rule)
			end)

			it("holds with 0 enemies despite ally interacting", function()
				local ok, rule = evaluate(
					"ogryn_taunt_shout",
					ctx({
						ally_interacting = true,
						num_nearby = 0,
						toughness_pct = 0.50,
					})
				)
				assert.is_false(ok)
				assert.equals("ogryn_taunt_hold", rule)
			end)
		end)

		describe("force_field", function()
			it("activates with ranged threats during interaction", function()
				local ok, rule = eval_item(
					"psyker_force_field",
					ctx({
						ally_interacting = true,
						ranged_count = 1,
						num_nearby = 0,
						target_enemy = "unit",
					})
				)
				assert.is_true(ok)
				assert.matches("protect_interactor", rule)
			end)

			it("activates with 2+ melee during interaction", function()
				local ok, rule = eval_item(
					"psyker_force_field",
					ctx({
						ally_interacting = true,
						ranged_count = 0,
						num_nearby = 2,
						target_enemy = "unit",
					})
				)
				assert.is_true(ok)
				assert.matches("protect_interactor", rule)
			end)
		end)

		describe("zealot_relic", function()
			it("activates with ally interacting and allies in coherency", function()
				local ok, rule = eval_item(
					"zealot_relic",
					ctx({
						ally_interacting = true,
						allies_in_coherency = 1,
						num_nearby = 1,
					})
				)
				assert.is_true(ok)
				assert.matches("protect_interactor", rule)
			end)

			it("holds with an interactor present and zero nearby enemies", function()
				local ok, rule = eval_item(
					"zealot_relic",
					ctx({
						ally_interacting = true,
						allies_in_coherency = 1,
						num_nearby = 0,
					})
				)
				assert.is_false(ok)
				assert.matches("hold", rule)
			end)
		end)

		describe("drone", function()
			it("activates at lowered threshold with ally interacting", function()
				local ok, rule = eval_item(
					"adamant_area_buff_drone",
					ctx({
						ally_interacting = true,
						num_nearby = 3,
						allies_within_drone_radius = 2,
					})
				)
				assert.is_true(ok)
				assert.matches("team_horde", rule)
			end)

			it("holds at 3 enemies without ally interacting", function()
				local ok, rule = eval_item(
					"adamant_area_buff_drone",
					ctx({
						ally_interacting = false,
						num_nearby = 3,
						allies_within_drone_radius = 2,
					})
				)
				assert.is_false(ok)
				assert.matches("hold", rule)
			end)
		end)

		describe("stimm_field", function()
			it("activates with ally interacting and 1 enemy", function()
				local ok, rule = eval_item(
					"broker_ability_stimm_field",
					ctx({
						ally_interacting = true,
						allies_in_coherency = 1,
						num_nearby = 1,
					})
				)
				assert.is_true(ok)
				assert.matches("stimm_protect_interactor", rule)
			end)

			it("holds with 0 enemies despite ally interacting", function()
				local ok, rule = eval_item(
					"broker_ability_stimm_field",
					ctx({
						ally_interacting = true,
						allies_in_coherency = 1,
						num_nearby = 0,
					})
				)
				assert.is_false(ok)
				assert.matches("stimm_hold", rule)
			end)
		end)

		describe("adamant_shout", function()
			it("activates with 1 enemy during interaction", function()
				local ok, rule = evaluate(
					"adamant_shout",
					ctx({
						ally_interacting = true,
						num_nearby = 1,
					})
				)
				assert.is_true(ok)
				assert.matches("protect_interactor", rule)
			end)
		end)

		describe("veteran_voc", function()
			it("activates with 1 enemy during interaction", function()
				local ok, rule = evaluate(
					"veteran_combat_ability",
					ctx({
						ally_interacting = true,
						num_nearby = 1,
						toughness_pct = 0.90,
					}),
					{
						ability_extension = helper.make_veteran_ability_extension("squad_leader", "veteran_shout"),
						conditions = helper.make_conditions(false),
					}
				)
				assert.is_true(ok)
				assert.matches("protect_interactor", rule)
			end)
		end)

		describe("charge suppression", function()
			it("zealot_dash blocks when ally interacting within 12m", function()
				local ok, rule = evaluate(
					"zealot_dash",
					ctx({
						ally_interacting = true,
						ally_interacting_distance = 8,
						target_enemy = "enemy",
						target_enemy_distance = 10,
						target_ally_needs_aid = true,
						target_ally_distance = 10,
					})
				)
				assert.is_false(ok)
				assert.matches("block_protecting_interactor", rule)
			end)

			it("zealot_dash does not block when ally beyond 12m", function()
				local ok, rule = evaluate(
					"zealot_dash",
					ctx({
						ally_interacting = true,
						ally_interacting_distance = 15,
						target_enemy = "enemy",
						target_enemy_distance = 10,
						target_ally_needs_aid = true,
						target_ally_need_type = "knocked_down",
						target_ally_distance = 10,
					})
				)
				assert.is_true(ok)
				assert.matches("ally_aid", rule)
			end)

			it("zealot_dash overrides ally_aid when protecting interactor", function()
				local ok, rule = evaluate(
					"zealot_dash",
					ctx({
						ally_interacting = true,
						ally_interacting_distance = 6,
						target_enemy = "enemy",
						target_enemy_distance = 8,
						target_ally_needs_aid = true,
						target_ally_distance = 5,
					})
				)
				assert.is_false(ok)
				assert.matches("block_protecting_interactor", rule)
			end)

			it("ogryn_charge blocks when ally interacting within 12m", function()
				local ok, rule = evaluate(
					"ogryn_charge",
					ctx({
						ally_interacting = true,
						ally_interacting_distance = 8,
						target_enemy = "enemy",
						target_enemy_distance = 10,
					})
				)
				assert.is_false(ok)
				assert.matches("block_protecting_interactor", rule)
			end)

			it("adamant_charge blocks when ally interacting within 12m", function()
				local ok, rule = evaluate(
					"adamant_charge",
					ctx({
						ally_interacting = true,
						ally_interacting_distance = 8,
						target_enemy = "enemy",
						target_enemy_distance = 10,
					})
				)
				assert.is_false(ok)
				assert.matches("block_protecting_interactor", rule)
			end)
		end)
	end)

	-- unknown template
	describe("unknown template", function()
		it("returns nil with unhandled rule", function()
			local ok, rule = evaluate("nonexistent_template", ctx({ num_nearby = 5 }))
			assert.is_nil(ok)
			assert.equals("fallback_unhandled_template", rule)
		end)
	end)
end)

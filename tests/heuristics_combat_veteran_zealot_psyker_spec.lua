local H = require("tests.heuristics_helper")
local helper = H.helper
local CombatAbilityIdentity = H.CombatAbilityIdentity
local ctx = H.ctx
local evaluate = H.evaluate

describe("heuristics", function()
	-- veteran_stealth_combat_ability
	describe("veteran_stealth", function()
		local T = "veteran_stealth_combat_ability"

		it("blocks with no enemies", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 0 }))
			assert.is_false(ok)
			assert.matches("no_enemies", rule)
		end)

		it("activates on critical toughness + crowd", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3, toughness_pct = 0.10 }))
			assert.is_true(ok)
			assert.matches("critical_toughness", rule)
		end)

		it("activates on low health", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 2, health_pct = 0.30 }))
			assert.is_true(ok)
			assert.matches("low_health", rule)
		end)

		it("activates on ally aid within range", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					target_ally_needs_aid = true,
					target_ally_distance = 15,
				})
			)
			assert.is_true(ok)
			assert.matches("ally_aid", rule)
		end)

		it("blocks ally aid when too far", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					target_ally_needs_aid = true,
					target_ally_distance = 25,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("activates when overwhelmed", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 7, toughness_pct = 0.35 }))
			assert.is_true(ok)
			assert.matches("overwhelmed", rule)
		end)

		it("holds when not threatened enough", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3, toughness_pct = 0.80, health_pct = 0.90 }))
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)
	end)

	-- zealot_dash
	describe("zealot_dash", function()
		local T = "zealot_dash"

		it("blocks with no target", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3 }))
			assert.is_false(ok)
			assert.matches("no_target", rule)
		end)

		it("blocks when target too close", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 2,
					num_nearby = 3,
				})
			)
			assert.is_false(ok)
			assert.matches("too_close", rule)
		end)

		it("blocks super armor targets", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 8,
					target_is_super_armor = true,
				})
			)
			assert.is_false(ok)
			assert.matches("super_armor", rule)
		end)

		it("activates on priority target at range", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 8,
					priority_target_enemy = "priority_unit",
				})
			)
			assert.is_true(ok)
			assert.matches("priority_target", rule)
		end)

		it("activates on low toughness gap close", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 10,
					toughness_pct = 0.20,
					num_nearby = 2,
				})
			)
			assert.is_true(ok)
			assert.matches("low_toughness", rule)
		end)

		it("activates on elite at range", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 10,
					target_is_elite_special = true,
				})
			)
			assert.is_true(ok)
			assert.matches("elite_special_gap", rule)
		end)

		it("blocks dashes into enemies standing near a dormant daemonhost", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 10,
					target_is_elite_special = true,
					target_is_near_dormant_daemonhost = true,
				})
			)
			assert.is_false(ok)
			assert.matches("daemonhost_nearby_target", rule)
		end)

		it("blocks activation when the target itself is a dormant daemonhost", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 10,
					target_is_elite_special = true,
					target_is_dormant_daemonhost = true,
				})
			)
			assert.is_false(ok)
			assert.matches("daemonhost_dormant_target", rule)
		end)

		it("activates on combat gap close with multiple enemies", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 8,
					num_nearby = 2,
				})
			)
			assert.is_true(ok)
			assert.matches("combat_gap_close", rule)
		end)

		it("holds when conditions not met", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 8,
					toughness_pct = 0.80,
					num_nearby = 1,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("activates for ally rescue at range", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 8,
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
					target_ally_distance = 10,
				})
			)
			assert.is_true(ok)
			assert.matches("ally_aid", rule)
		end)

		it("holds soft ally aid at range", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 8,
					target_ally_needs_aid = true,
					target_ally_need_type = "in_need_of_heal",
					target_ally_distance = 10,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("blocks ally rescue when ally too close", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 8,
					target_ally_needs_aid = true,
					target_ally_distance = 2,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("blocks ally rescue when target too close", function()
			local ok, rule = evaluate(
				T,
				ctx({
					target_enemy = "unit",
					target_enemy_distance = 2,
					target_ally_needs_aid = true,
					target_ally_distance = 10,
				})
			)
			assert.is_false(ok)
			assert.matches("too_close", rule)
		end)
	end)

	-- zealot_invisibility
	describe("zealot_invisibility", function()
		local T = "zealot_invisibility"

		it("logs once when build-aware zealot heuristics receive a nil talents table", function()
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
			local first_context = ctx({ num_nearby = 1, health_pct = 0.20 })
			local second_context = ctx({ num_nearby = 1, health_pct = 0.20 })

			first_context.talents = nil
			second_context.talents = nil

			DiagnosticHeuristics.evaluate_heuristic(T, first_context)
			DiagnosticHeuristics.evaluate_heuristic(T, second_context)

			assert.equals(1, #debug_logs)
			assert.equals("missing_talents_context:zealot", debug_logs[1].key)
			assert.matches(
				"zealot heuristic context missing talents table; build-aware checks falling back to untuned defaults",
				debug_logs[1].message,
				1,
				true
			)
		end)

		it("blocks with no enemies", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 0 }))
			assert.is_false(ok)
			assert.matches("no_enemies", rule)
		end)

		it("activates on emergency", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3, toughness_pct = 0.15 }))
			assert.is_true(ok)
			assert.matches("emergency", rule)
		end)

		it("activates on low health alone", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 1, health_pct = 0.20 }))
			assert.is_true(ok)
			assert.matches("emergency", rule)
		end)

		it("holds low-health-only stealth panic for Martyrdom", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					health_pct = 0.20,
					talents = {
						zealot_martyrdom = 1,
					},
				})
			)
			assert.is_false(ok)
			assert.matches("martyrdom_low_health", rule)
		end)

		it("still activates on low toughness emergency for Martyrdom", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 3,
					toughness_pct = 0.15,
					health_pct = 0.20,
					talents = {
						zealot_martyrdom = 1,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("emergency", rule)
		end)

		it("activates when overwhelmed", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 5, toughness_pct = 0.45 }))
			assert.is_true(ok)
			assert.matches("overwhelmed", rule)
		end)

		it("activates for ally reposition", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					target_ally_needs_aid = true,
					target_ally_distance = 10,
				})
			)
			assert.is_true(ok)
			assert.matches("ally_reposition", rule)
		end)

		it("holds in safe state", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 2, toughness_pct = 0.80, health_pct = 0.90 }))
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)
	end)

	-- psyker_shout
	describe("psyker_shout", function()
		local T = "psyker_shout"

		it("blocks with no enemies", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 0 }))
			assert.is_false(ok)
			assert.matches("no_enemies", rule)
		end)

		it("activates on high peril", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 1, peril_pct = 0.80 }))
			assert.is_true(ok)
			assert.matches("high_peril", rule)
		end)

		it("preserves peril longer with Warp Siphon damage talents", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					peril_pct = 0.80,
					talents = {
						psyker_damage_based_on_warp_charge = 1,
						psyker_warp_glass_cannon = 1,
					},
				})
			)
			assert.is_false(ok)
			assert.matches("preserve_peril", rule)
		end)

		it("uses an even later peril threshold with vent-on-shout talent", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					peril_pct = 0.85,
					talents = {
						psyker_damage_based_on_warp_charge = 1,
						psyker_warp_glass_cannon = 1,
						psyker_shout_vent_warp_charge = 1,
					},
				})
			)
			assert.is_false(ok)
			assert.matches("preserve_peril", rule)
		end)

		it("still vents at very high peril with the talent-aware threshold", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					peril_pct = 0.90,
					talents = {
						psyker_damage_based_on_warp_charge = 1,
						psyker_warp_glass_cannon = 1,
						psyker_shout_vent_warp_charge = 1,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("high_peril", rule)
		end)

		it("activates when surrounded", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3 }))
			assert.is_true(ok)
			assert.matches("surrounded", rule)
		end)

		it("activates on low toughness", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 1, toughness_pct = 0.15 }))
			assert.is_true(ok)
			assert.matches("low_toughness", rule)
		end)

		it("holds low-value use", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					peril_pct = 0.20,
					toughness_pct = 0.60,
				})
			)
			assert.is_false(ok)
			assert.equals("psyker_shout_hold", rule)
		end)
	end)

	-- psyker_overcharge_stance
	describe("psyker_stance", function()
		local T = "psyker_overcharge_stance"

		it("returns nil when peril missing", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3 }))
			assert.is_nil(ok)
			assert.matches("missing_peril", rule)
		end)

		it("blocks with no enemies", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 0, peril_pct = 0.50 }))
			assert.is_false(ok)
			assert.matches("no_enemies", rule)
		end)

		it("blocks on low health", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3, peril_pct = 0.50, health_pct = 0.20 }))
			assert.is_false(ok)
			assert.matches("low_health", rule)
		end)

		it("blocks outside peril window", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 3, peril_pct = 0.15 }))
			assert.is_false(ok)
			assert.matches("peril_window", rule)

			ok, rule = evaluate(T, ctx({ num_nearby = 3, peril_pct = 0.95 }))
			assert.is_false(ok)
			assert.matches("peril_window", rule)
		end)

		it("activates with opportunity target in peril window", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					peril_pct = 0.50,
					opportunity_target_enemy = "opp_unit",
				})
			)
			assert.is_true(ok)
			assert.matches("target_window", rule)
		end)

		it("activates on high challenge rating in peril window", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 3,
					peril_pct = 0.50,
					challenge_rating_sum = 6.0,
				})
			)
			assert.is_true(ok)
			assert.matches("threat_window", rule)
		end)

		it("widens the high-peril ceiling for Warp Unbound builds", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					peril_pct = 0.95,
					opportunity_target_enemy = "opp_unit",
					talents = {
						psyker_overcharge_stance_infinite_casting = true,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("target_window", rule)
		end)

		it("keeps Warp Unbound as the final high-peril ceiling when combined with reduced-warp-charge", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					peril_pct = 0.95,
					opportunity_target_enemy = "opp_unit",
					talents = {
						psyker_overcharge_reduced_warp_charge = true,
						psyker_overcharge_stance_infinite_casting = true,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("target_window", rule)
		end)

		it("lowers the threat gate for Disrupt Destiny or weakspot-kill Scrier builds", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					peril_pct = 0.50,
					challenge_rating_sum = 3.2,
					talents = {
						psyker_new_mark_passive = true,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("threat_window_build", rule)
		end)

		it("treats weakspot-kill Scrier builds as aggressive even without Disrupt Destiny", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					peril_pct = 0.50,
					challenge_rating_sum = 3.2,
					talents = {
						psyker_overcharge_weakspot_kill_bonuses = true,
					},
				})
			)
			assert.is_true(ok)
			assert.matches("threat_window_build", rule)
		end)

		it("bypasses peril gate when peril is 0 (bot no warp attacks)", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 3,
					peril_pct = 0,
					challenge_rating_sum = 6.0,
				})
			)
			assert.is_true(ok)
			assert.matches("threat_window", rule)
		end)

		it("bypasses peril gate for target window at peril 0", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 2,
					peril_pct = 0,
					opportunity_target_enemy = "opp_unit",
				})
			)
			assert.is_true(ok)
			assert.matches("target_window", rule)
		end)

		it("activates at peril 0 with combat density", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 3,
					peril_pct = 0,
					challenge_rating_sum = 2.0,
				})
			)
			assert.is_true(ok)
			assert.matches("combat_density", rule)
		end)

		it("does not spend Scrier's Gaze on a lone enemy in the zero-peril fallback for aggressive builds", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					peril_pct = 0,
					challenge_rating_sum = 2.0,
					talents = {
						psyker_new_mark_passive = true,
					},
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("still blocks at peril 0 with low threat", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					peril_pct = 0,
					challenge_rating_sum = 2.0,
				})
			)
			assert.is_false(ok)
			assert.matches("hold", rule)
		end)

		it("logs once when build-aware psyker heuristics receive a nil talents table", function()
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
				num_nearby = 3,
				peril_pct = 0.50,
				challenge_rating_sum = 6.0,
			})
			local second_context = ctx({
				num_nearby = 3,
				peril_pct = 0.50,
				challenge_rating_sum = 6.0,
			})

			first_context.talents = nil
			second_context.talents = nil

			DiagnosticHeuristics.evaluate_heuristic(T, first_context)
			DiagnosticHeuristics.evaluate_heuristic(T, second_context)

			assert.equals(1, #debug_logs)
			assert.equals("missing_talents_context:psyker", debug_logs[1].key)
			assert.matches(
				"psyker heuristic context missing talents table; build-aware checks falling back to untuned defaults",
				debug_logs[1].message,
				1,
				true
			)
		end)
	end)

	-- veteran_combat_ability (needs opts for class_tag resolution)
	describe("veteran_combat_ability", function()
		local T = "veteran_combat_ability"

		describe("squad_leader (VoC)", function()
			local function voc_opts(conditions_result)
				return {
					ability_extension = helper.make_veteran_ability_extension("squad_leader", "veteran_shout"),
					conditions = helper.make_conditions(conditions_result or false),
				}
			end

			it("activates when surrounded", function()
				local ok, rule = evaluate(T, ctx({ num_nearby = 4 }), voc_opts())
				assert.is_true(ok)
				assert.matches("voc_surrounded", rule)
			end)

			it("activates on low toughness + enemies", function()
				local ok, rule = evaluate(T, ctx({ num_nearby = 2, toughness_pct = 0.40 }), voc_opts())
				assert.is_true(ok)
				assert.matches("voc_low_toughness", rule)
			end)

			it("activates on critical toughness with few enemies", function()
				local ok, rule = evaluate(T, ctx({ num_nearby = 1, toughness_pct = 0.20 }), voc_opts())
				assert.is_true(ok)
				assert.matches("voc_critical_toughness", rule)
			end)

			it("activates for ally aid with pressure", function()
				local ok, rule = evaluate(
					T,
					ctx({
						num_nearby = 1,
						target_ally_needs_aid = true,
						target_ally_need_type = "in_need_of_heal",
						target_ally_distance = 8,
					}),
					voc_opts()
				)
				assert.is_true(ok)
				assert.matches("voc_ally_aid", rule)
			end)

			it("holds soft ally aid during a lull", function()
				local ok, rule = evaluate(
					T,
					ctx({
						num_nearby = 0,
						toughness_pct = 0.90,
						target_ally_needs_aid = true,
						target_ally_need_type = "in_need_of_heal",
						target_ally_distance = 8,
					}),
					voc_opts()
				)
				assert.is_false(ok)
				assert.equals("veteran_voc_hold", rule)
			end)

			it("activates for knocked-down ally aid during a lull", function()
				local ok, rule = evaluate(
					T,
					ctx({
						num_nearby = 0,
						toughness_pct = 0.90,
						target_ally_needs_aid = true,
						target_ally_need_type = "knocked_down",
						target_ally_distance = 8,
					}),
					voc_opts()
				)
				assert.is_true(ok)
				assert.matches("voc_ally_aid", rule)
			end)

			it("holds ally aid when too far", function()
				local ok, rule = evaluate(
					T,
					ctx({
						target_ally_needs_aid = true,
						target_ally_distance = 15,
						toughness_pct = 0.90,
						num_nearby = 1,
					}),
					voc_opts()
				)
				assert.is_false(ok)
				assert.equals("veteran_voc_hold", rule)
			end)

			it("holds in safe state", function()
				local ok, rule = evaluate(T, ctx({ toughness_pct = 0.90, num_nearby = 1 }), voc_opts())
				assert.is_false(ok)
				assert.equals("veteran_voc_block_full_toughness", rule)
			end)

			it("activates in hazard with nearby enemies", function()
				local ok, rule = evaluate(
					T,
					ctx({
						in_hazard = true,
						num_nearby = 1,
						toughness_pct = 0.90,
					}),
					voc_opts()
				)
				assert.is_true(ok)
				assert.matches("voc_hazard", rule)
			end)
		end)

		describe("ranger (Executioner Stance)", function()
			local function ranger_opts(vanilla_result)
				return {
					ability_extension = helper.make_veteran_ability_extension("ranger", "veteran_stance"),
					conditions = helper.make_conditions(vanilla_result),
				}
			end

			it("blocks when surrounded by melee", function()
				local ok, rule = evaluate(
					T,
					ctx({
						num_nearby = 6,
						target_enemy_type = "melee",
					}),
					ranger_opts(false)
				)
				assert.is_false(ok)
				assert.matches("block_surrounded", rule)
			end)

			it("activates when vanilla condition passes", function()
				local ok, rule = evaluate(T, ctx({ num_nearby = 2 }), ranger_opts(true))
				assert.is_true(ok)
				assert.matches("target_elite_special", rule)
			end)

			it("activates on urgent target with few enemies", function()
				local ok, rule = evaluate(
					T,
					ctx({
						num_nearby = 2,
						urgent_target_enemy = "urgent",
					}),
					ranger_opts(false)
				)
				assert.is_true(ok)
				assert.matches("urgent_target", rule)
			end)

			it("holds when no conditions met", function()
				local ok, rule = evaluate(T, ctx({ num_nearby = 2 }), ranger_opts(false))
				assert.is_false(ok)
				assert.matches("stance_hold", rule)
			end)
		end)

		describe("unknown variant", function()
			it("returns nil for unresolved class_tag", function()
				local opts = {
					ability_extension = helper.make_veteran_ability_extension(nil, "something_new"),
					conditions = helper.make_conditions(false),
				}
				local ok, rule = evaluate(T, ctx({ num_nearby = 3 }), opts)
				assert.is_nil(ok)
				assert.matches("veteran_variant", rule)
			end)
		end)
	end)
end)

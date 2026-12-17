local H = require("tests.heuristics_helper")
local helper = H.helper
local CombatAbilityIdentity = H.CombatAbilityIdentity
local Heuristics = H.Heuristics
local ctx = H.ctx
local evaluate = H.evaluate

describe("heuristics", function()
	describe("behavior_profile", function()
		it("keeps standard combat behavior unchanged", function()
			local ok, rule = evaluate("psyker_shout", helper.make_context({ num_nearby = 2 }), {
				behavior_profile = "standard",
			})

			assert.is_false(ok)
			assert.equals("psyker_shout_hold", rule)
		end)

		it("makes combat heuristics more lenient in testing mode", function()
			local ok, rule = evaluate("psyker_shout", helper.make_context({ num_nearby = 2 }), {
				behavior_profile = "testing",
			})

			assert.is_true(ok)
			assert.matches("testing_profile", rule)
		end)

		it("makes grenade heuristics more lenient in testing mode", function()
			local ok, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					num_nearby = 3,
					peril_pct = 0.30,
				}),
				{
					behavior_profile = "testing",
				}
			)

			assert.is_true(ok)
			assert.matches("testing_profile", rule)
		end)

		it("keeps grenade peril blocks in testing mode", function()
			local ok, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_smite",
				helper.make_context({
					target_enemy = "trapper",
					target_is_elite_special = true,
					target_enemy_distance = 12,
					peril_pct = 0.90,
				}),
				{
					behavior_profile = "testing",
				}
			)

			assert.is_false(ok)
			assert.matches("peril", rule)
		end)

		it("makes item heuristics more lenient in testing mode", function()
			local ok, rule = Heuristics.evaluate_item_heuristic(
				"psyker_force_field_dome",
				helper.make_context({
					num_nearby = 2,
					toughness_pct = 0.50,
				}),
				{
					behavior_profile = "testing",
				}
			)

			assert.is_true(ok)
			assert.matches("testing_profile", rule)
		end)

		it("keeps grenade super armor blocks in testing mode", function()
			local ok, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					target_enemy = "crusher",
					target_enemy_distance = 10,
					target_is_super_armor = true,
					peril_pct = 0.30,
					num_nearby = 3,
				}),
				{
					behavior_profile = "testing",
				}
			)

			assert.is_false(ok)
			assert.matches("super_armor", rule)
		end)
	end)

	describe("preset thresholds", function()
		it("aggressive triggers veteran_stealth at higher toughness than balanced", function()
			-- balanced critical_toughness = 0.25, aggressive = 0.35
			-- toughness 0.30 is < 0.35 (aggressive fires) but not < 0.25 (balanced doesn't)
			local borderline = ctx({ num_nearby = 3, toughness_pct = 0.30 })
			local ok_agg = evaluate("veteran_stealth_combat_ability", borderline, { preset = "aggressive" })
			local ok_bal = evaluate("veteran_stealth_combat_ability", borderline, { preset = "balanced" })
			assert.is_true(ok_agg)
			assert.is_false(ok_bal)
		end)

		it("balanced triggers zealot_dash elite gap at wider range than conservative", function()
			-- balanced elite_max_dist = 20, conservative = 15
			-- distance 17 is < 20 (balanced fires) but not < 15 (conservative doesn't)
			local borderline = ctx({
				target_enemy = "unit",
				target_enemy_distance = 17,
				target_is_elite_special = true,
			})
			local ok_bal = evaluate("zealot_dash", borderline, { preset = "balanced" })
			local ok_con = evaluate("zealot_dash", borderline, { preset = "conservative" })
			assert.is_true(ok_bal)
			assert.is_false(ok_con)
		end)

		it("aggressive triggers ogryn_taunt horde control with fewer enemies than balanced", function()
			-- aggressive horde_nearby = 2, balanced = 3
			-- num_nearby 2 is >= 2 (aggressive fires) but not >= 3 (balanced doesn't)
			local borderline = ctx({ num_nearby = 2, toughness_pct = 0.40, health_pct = 0.30 })
			local ok_agg = evaluate("ogryn_taunt_shout", borderline, { preset = "aggressive" })
			local ok_bal = evaluate("ogryn_taunt_shout", borderline, { preset = "balanced" })
			assert.is_true(ok_agg)
			assert.is_false(ok_bal)
		end)

		it("aggressive triggers psyker_shout surrounded with fewer enemies than balanced", function()
			-- aggressive surrounded = 2, balanced = 3
			-- num_nearby 2 is >= 2 (aggressive fires) but not >= 3 (balanced doesn't)
			local borderline = ctx({ num_nearby = 2 })
			local ok_agg = evaluate("psyker_shout", borderline, { preset = "aggressive" })
			local ok_bal = evaluate("psyker_shout", borderline, { preset = "balanced" })
			assert.is_true(ok_agg)
			assert.is_false(ok_bal)
		end)

		it("balanced triggers force_field pressure while conservative does not", function()
			-- balanced: pressure_nearby = 3, pressure_toughness = 0.40
			-- conservative: pressure_nearby = 4, pressure_toughness = 0.25
			-- num_nearby 3 meets balanced threshold but not conservative
			local borderline = ctx({ num_nearby = 3, toughness_pct = 0.35, target_enemy = "unit" })
			local ok_bal = Heuristics.evaluate_item_heuristic("psyker_force_field", borderline, { preset = "balanced" })
			local ok_con =
				Heuristics.evaluate_item_heuristic("psyker_force_field", borderline, { preset = "conservative" })
			assert.is_true(ok_bal)
			assert.is_false(ok_con)
		end)

		describe("Hive Scum", function()
			local function preset_results(template, context_val, presets)
				local results = {}
				for _, preset in ipairs(presets) do
					local ok, rule = evaluate(template, context_val, { preset = preset })
					results[preset] = { ok = ok, rule = rule }
				end
				return results
			end

			it("testing fires broker_focus on toughness that balanced still holds", function()
				-- testing low_toughness = 0.80, balanced = 0.50; one enemy keeps the
				-- testing crowd override out of the way
				local r = preset_results(
					"broker_focus",
					ctx({ num_nearby = 1, toughness_pct = 0.70 }),
					{ "testing", "balanced" }
				)
				assert.is_true(r.testing.ok)
				assert.equals("broker_focus_low_toughness", r.testing.rule)
				assert.is_false(r.balanced.ok)
			end)

			it("aggressive fires broker_focus density with fewer enemies than balanced", function()
				-- aggressive density_nearby = 3, balanced = 4
				local r = preset_results(
					"broker_focus",
					ctx({ num_nearby = 3, toughness_pct = 0.90 }),
					{ "aggressive", "balanced" }
				)
				assert.is_true(r.aggressive.ok)
				assert.equals("broker_focus_density", r.aggressive.rule)
				assert.is_false(r.balanced.ok)
			end)

			it("conservative holds broker_focus density that balanced fires", function()
				-- balanced density_nearby = 4, conservative = 6
				local r = preset_results(
					"broker_focus",
					ctx({ num_nearby = 4, toughness_pct = 0.90 }),
					{ "balanced", "conservative" }
				)
				assert.is_true(r.balanced.ok)
				assert.is_false(r.conservative.ok)
			end)

			it("testing fires broker_punk_rage melee pressure that balanced holds", function()
				-- testing melee_nearby = 2 / melee_count = 1, balanced = 3 / 2
				local r = preset_results(
					"broker_punk_rage",
					ctx({ num_nearby = 2, melee_count = 1, toughness_pct = 0.90 }),
					{ "testing", "balanced" }
				)
				assert.is_true(r.testing.ok)
				assert.equals("broker_rage_melee_pressure", r.testing.rule)
				assert.is_false(r.balanced.ok)
			end)

			it("aggressive fires broker_punk_rage density that balanced holds", function()
				-- aggressive density_nearby = 4, balanced = 5
				local r = preset_results(
					"broker_punk_rage",
					ctx({ num_nearby = 4, melee_count = 0, toughness_pct = 0.90 }),
					{ "aggressive", "balanced" }
				)
				assert.is_true(r.aggressive.ok)
				assert.equals("broker_rage_density", r.aggressive.rule)
				assert.is_false(r.balanced.ok)
			end)

			it("conservative holds broker_punk_rage on toughness that balanced fires", function()
				-- balanced low_toughness = 0.50, conservative = 0.35
				local r = preset_results(
					"broker_punk_rage",
					ctx({ num_nearby = 1, toughness_pct = 0.40 }),
					{ "balanced", "conservative" }
				)
				assert.is_true(r.balanced.ok)
				assert.is_false(r.conservative.ok)
			end)

			it("Stimm Supply corruption bar drops from conservative to testing", function()
				-- corruption_pct: testing 0.10, aggressive 0.20, balanced 0.30, conservative 0.45
				local function fires(preset, corruption)
					local ok, rule = Heuristics.evaluate_item_heuristic(
						"broker_ability_stimm_field",
						ctx({ num_nearby = 0, allies_in_coherency = 1, max_ally_corruption_pct = corruption }),
						{ preset = preset }
					)
					return ok and rule == "stimm_corruption_heal"
				end

				assert.is_true(fires("testing", 0.15))
				assert.is_false(fires("aggressive", 0.15))
				assert.is_true(fires("aggressive", 0.25))
				assert.is_false(fires("balanced", 0.25))
				assert.is_true(fires("balanced", 0.40))
				assert.is_false(fires("conservative", 0.40))
			end)

			it("Stimm Supply ally aid needs fewer enemies under aggressive than balanced", function()
				-- aggressive aid_nearby = 1, balanced = 2
				local function eval(preset)
					return Heuristics.evaluate_item_heuristic(
						"broker_ability_stimm_field",
						ctx({ num_nearby = 1, allies_in_coherency = 1, target_ally_needs_aid = true }),
						{ preset = preset }
					)
				end

				assert.is_true((eval("aggressive")))
				assert.is_false((eval("balanced")))
			end)
		end)

		it("balanced preset matches hardcoded defaults exactly", function()
			-- Verify that balanced produces identical results to no-preset calls
			local scenarios = {
				{ "psyker_shout", ctx({ num_nearby = 3, peril_pct = 0.50 }) },
				{
					"ogryn_charge",
					ctx({ target_enemy = "unit", target_enemy_distance = 10, opportunity_target_enemy = "opp" }),
				},
				{ "adamant_stance", ctx({ toughness_pct = 0.25 }) },
			}
			for _, scenario in ipairs(scenarios) do
				local template, context_val = scenario[1], scenario[2]
				local ok_default, rule_default = evaluate(template, context_val)
				local ok_balanced, rule_balanced = evaluate(template, context_val, { preset = "balanced" })
				assert.are.equal(ok_default, ok_balanced)
				assert.are.equal(rule_default, rule_balanced)
			end
		end)
	end)

	-- Issue #17: Dormant daemonhost must not be treated as a priority target.
	-- The bot's target_enemy can be a dormant daemonhost (vanilla target
	-- selection quirk); in that case every monster-aware heuristic must
	-- refuse to fire. Once the daemonhost aggroes on the bot, normal
	-- self-defense behavior resumes (ctx.target_is_dormant_daemonhost=false).
	describe("dormant daemonhost carve-out (#17)", function()
		-- Every template that uses the _grenade_priority_target dispatch or
		-- the _grenade_assail monster fast-path. Each must refuse the decision
		-- when target_is_dormant_daemonhost is true. Most resume normal
		-- self-defense when the DH has aggroed on this bot (flag=false);
		-- Zealot knives still hold because their own policy blocks monsters.
		describe("priority-target grenades/blitzes", function()
			local priority_grenades = {
				{ template = "psyker_smite", distance = 12, peril_pct = 0.30 },
				{ template = "psyker_throwing_knives", distance = 10, peril_pct = 0.30 },
				{ template = "veteran_krak_grenade", distance = 10 },
				{ template = "zealot_throwing_knives", distance = 10, blocks_aggroed_monster = true },
				{ template = "ogryn_grenade_friend_rock", distance = 12 },
				{ template = "broker_missile_launcher", distance = 14 },
			}

			for _, grenade in ipairs(priority_grenades) do
				it("refuses " .. grenade.template .. " against dormant daemonhost", function()
					local result, rule = Heuristics.evaluate_grenade_heuristic(
						grenade.template,
						helper.make_context({
							target_enemy = "daemonhost_unit",
							target_is_monster = true,
							target_is_dormant_daemonhost = true,
							target_enemy_distance = grenade.distance,
							peril_pct = grenade.peril_pct,
						})
					)
					assert.is_false(result)
					assert.matches("daemonhost", rule)
				end)

				it("approves " .. grenade.template .. " when daemonhost aggroed on bot", function()
					-- target_is_dormant_daemonhost=false means DH is either
					-- not a DH, or it is aggroed on this specific bot. Either
					-- way, self-defense behavior must still fire.
					local result, rule = Heuristics.evaluate_grenade_heuristic(
						grenade.template,
						helper.make_context({
							target_enemy = "daemonhost_unit",
							target_is_monster = true,
							target_is_dormant_daemonhost = false,
							target_enemy_distance = grenade.distance,
							peril_pct = grenade.peril_pct,
						})
					)
					if grenade.blocks_aggroed_monster then
						assert.is_false(result)
						assert.matches("monster", rule)
						return
					end
					assert.is_true(result)
					if grenade.template == "psyker_smite" then
						assert.matches("monster", rule)
					else
						assert.matches("priority", rule)
					end
				end)
			end

			it("refuses krak grenades into enemies standing near a dormant daemonhost", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"veteran_krak_grenade",
					helper.make_context({
						target_enemy = "executor_unit",
						target_breed_name = "renegade_executor",
						target_is_elite_special = true,
						target_is_near_dormant_daemonhost = true,
						target_enemy_distance = 10,
					})
				)
				assert.is_false(result)
				assert.matches("daemonhost_nearby_target", rule)
			end)
		end)

		describe("adamant_stance monster_pressure", function()
			it("refuses monster_pressure clause against dormant daemonhost", function()
				local ok, rule = evaluate(
					"adamant_stance",
					ctx({
						target_is_monster = true,
						target_is_dormant_daemonhost = true,
						target_enemy_distance = 5,
						toughness_pct = 0.80,
						num_nearby = 0,
					})
				)
				assert.is_false(ok)
				assert.is_not.matches("monster_pressure", rule or "")
			end)

			it("keeps monster_pressure clause against aggroed daemonhost", function()
				local ok, rule = evaluate(
					"adamant_stance",
					ctx({
						target_is_monster = true,
						target_is_dormant_daemonhost = false,
						target_enemy_distance = 5,
						toughness_pct = 0.80,
						num_nearby = 0,
					})
				)
				assert.is_true(ok)
				assert.matches("monster_pressure", rule)
			end)
		end)

		describe("adamant_area_buff_drone monster_fight", function()
			local eval_item = Heuristics.evaluate_item_heuristic

			it("refuses drone monster_fight against dormant daemonhost", function()
				local ok, rule = eval_item(
					"adamant_area_buff_drone",
					ctx({
						num_nearby = 1,
						allies_within_drone_radius = 1,
						target_is_monster = true,
						target_is_dormant_daemonhost = true,
					})
				)
				assert.is_false(ok)
				assert.is_not.matches("monster", rule or "")
			end)

			it("keeps drone monster_fight against aggroed daemonhost", function()
				local ok, rule = eval_item(
					"adamant_area_buff_drone",
					ctx({
						num_nearby = 1,
						allies_within_drone_radius = 1,
						target_is_monster = true,
						target_is_dormant_daemonhost = false,
					})
				)
				assert.is_true(ok)
				assert.matches("monster", rule)
			end)
		end)

		describe("daemonhost_avoidance setting toggle", function()
			after_each(function()
				-- Restore default (avoidance enabled) for the rest of the suite.
				helper.init_split_heuristics(Heuristics, {
					combat_ability_identity = CombatAbilityIdentity,
				})
			end)

			it("does not block dormant DH when avoidance is disabled", function()
				helper.init_split_heuristics(Heuristics, {
					combat_ability_identity = CombatAbilityIdentity,
					is_daemonhost_avoidance_enabled = function()
						return false
					end,
				})

				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"psyker_smite",
					helper.make_context({
						target_enemy = "daemonhost_unit",
						target_is_monster = true,
						target_is_dormant_daemonhost = true,
						target_enemy_distance = 12,
						peril_pct = 0.30,
					})
				)
				assert.is_true(result)
				assert.matches("monster", rule)
			end)
		end)
	end)
end)

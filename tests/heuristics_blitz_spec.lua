local H = require("tests.heuristics_helper")
local helper = H.helper
local CombatAbilityIdentity = H.CombatAbilityIdentity
local Heuristics = H.Heuristics

describe("heuristics", function()
	describe("evaluate_grenade_heuristic", function()
		before_each(function()
			helper.init_split_heuristics(Heuristics, {
				combat_ability_identity = CombatAbilityIdentity,
			})
		end)

		it("uses Assail against elite targets at safe peril", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					target_enemy = "gunner",
					target_is_elite_special = true,
					target_enemy_distance = 10,
					peril_pct = 0.30,
				})
			)
			assert.is_true(result)
			assert.matches("priority", rule)
		end)

		it("uses Assail under ranged pressure without a flagged priority target", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					target_enemy = "gunner",
					num_nearby = 3,
					ranged_count = 2,
					target_enemy_distance = 10,
				})
			)
			assert.is_true(result)
			assert.matches("ranged", rule)
		end)

		it("lets charged staffs own ranged pack pressure instead of Assail", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					current_weapon_template_name = "forcestaff_p1_m1",
					target_enemy = "rifleman",
					target_enemy_type = "ranged",
					target_enemy_distance = 10,
					num_nearby = 4,
					challenge_rating_sum = 2.5,
					ranged_count = 2,
				})
			)
			assert.is_false(result)
			assert.matches("staff_pack", rule)
		end)

		it("still uses Assail on specials while a charged staff is wielded", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					current_weapon_template_name = "forcestaff_p1_m1",
					target_enemy = "trapper",
					target_is_elite_special = true,
					target_is_special = true,
					target_enemy_distance = 10,
					num_nearby = 4,
					challenge_rating_sum = 2.5,
					ranged_count = 2,
				})
			)
			assert.is_true(result)
			assert.matches("priority", rule)
		end)

		it("lets charged staffs own ordinary elite packs instead of Assail", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					current_weapon_template_name = "forcestaff_p4_m1",
					target_enemy = "rager",
					target_is_elite = true,
					target_is_elite_special = true,
					target_enemy_distance = 10,
					num_nearby = 3,
					challenge_rating_sum = 3.0,
					elite_count = 2,
				})
			)
			assert.is_false(result)
			assert.matches("staff_pack", rule)
		end)

		it("holds Assail ranged pressure when no target unit is resolved", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					num_nearby = 3,
					ranged_count = 2,
					target_enemy_distance = 10,
				})
			)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)

		it("holds Assail crowd soften when the balanced shard reserve is not met", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					target_enemy = "poxwalker",
					target_enemy_distance = 7,
					num_nearby = 5,
					challenge_rating_sum = 2.5,
					grenade_charges_remaining = 4,
				})
			)
			assert.is_false(result)
			assert.matches("low_charges", rule)
		end)

		it("uses Assail crowd soften when the balanced shard reserve is met", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					target_enemy = "poxwalker",
					target_enemy_distance = 7,
					num_nearby = 5,
					challenge_rating_sum = 2.5,
					grenade_charges_remaining = 5,
				})
			)
			assert.is_true(result)
			assert.matches("crowd", rule)
		end)

		it("still starts Assail crowd soften with enough shards while a charged staff is wielded", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					current_weapon_template_name = "forcestaff_p1_m1",
					target_enemy = "poxwalker",
					target_enemy_distance = 7,
					num_nearby = 5,
					challenge_rating_sum = 2.5,
					grenade_charges_remaining = 5,
				})
			)
			assert.is_true(result)
			assert.matches("crowd", rule)
		end)

		it("lets aggressive Assail crowd soften start one shard earlier than balanced", function()
			local context = helper.make_context({
				target_enemy = "poxwalker",
				target_enemy_distance = 7,
				num_nearby = 5,
				challenge_rating_sum = 2.5,
				grenade_charges_remaining = 4,
			})

			local ok_agg, rule_agg = Heuristics.evaluate_grenade_heuristic("psyker_throwing_knives", context, {
				preset = "aggressive",
			})
			local ok_bal, rule_bal = Heuristics.evaluate_grenade_heuristic("psyker_throwing_knives", context, {
				preset = "balanced",
			})

			assert.is_true(ok_agg)
			assert.matches("crowd", rule_agg)
			assert.is_false(ok_bal)
			assert.matches("low_charges", rule_bal)
		end)

		it("makes conservative Assail crowd soften require one more shard than balanced", function()
			local context = helper.make_context({
				target_enemy = "poxwalker",
				target_enemy_distance = 7,
				num_nearby = 5,
				challenge_rating_sum = 2.5,
				grenade_charges_remaining = 5,
			})

			local ok_bal, rule_bal = Heuristics.evaluate_grenade_heuristic("psyker_throwing_knives", context, {
				preset = "balanced",
			})
			local ok_con, rule_con = Heuristics.evaluate_grenade_heuristic("psyker_throwing_knives", context, {
				preset = "conservative",
			})

			assert.is_true(ok_bal)
			assert.matches("crowd", rule_bal)
			assert.is_false(ok_con)
			assert.matches("low_charges", rule_con)
		end)

		it("holds Assail crowd soften when the remaining shard count is unavailable", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					target_enemy = "poxwalker",
					target_enemy_distance = 7,
					num_nearby = 5,
					challenge_rating_sum = 2.5,
					grenade_charges_remaining = nil,
				})
			)
			assert.is_false(result)
			assert.matches("unknown_charges", rule)
		end)

		it("holds Assail on super armor", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					target_enemy = "crusher",
					target_enemy_distance = 10,
					target_is_super_armor = true,
					peril_pct = 0.30,
				})
			)
			assert.is_false(result)
			assert.matches("super_armor", rule)
		end)

		it("uses Assail below the configured warp peril threshold", function()
			helper.init_split_heuristics(Heuristics, {
				combat_ability_identity = CombatAbilityIdentity,
				warp_weapon_peril_threshold = function()
					return 0.95
				end,
			})

			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					target_enemy = "gunner",
					target_is_elite_special = true,
					target_enemy_distance = 10,
					peril_pct = 0.90,
				})
			)
			assert.is_true(result)
			assert.matches("priority", rule)
		end)

		it("holds Assail at or above the configured warp peril threshold", function()
			helper.init_split_heuristics(Heuristics, {
				combat_ability_identity = CombatAbilityIdentity,
				warp_weapon_peril_threshold = function()
					return 0.95
				end,
			})

			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_throwing_knives",
				helper.make_context({
					target_enemy = "gunner",
					target_is_elite_special = true,
					target_enemy_distance = 10,
					peril_pct = 0.95,
				})
			)
			assert.is_false(result)
			assert.matches("peril", rule)
		end)

		it("paces fire grenades after a recent confirmed throw", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_fire_grenade",
				helper.make_context({
					target_enemy = "poxwalker",
					target_enemy_distance = 10,
					num_nearby = 6,
					challenge_rating_sum = 3.0,
					seconds_since_last_grenade_charge = 4.0,
				})
			)
			assert.is_false(result)
			assert.matches("recent", rule)
		end)

		it("paces smoke grenades after a recent confirmed throw", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_smoke_grenade",
				helper.make_context({
					target_enemy = "gunner",
					target_enemy_distance = 10,
					ranged_count = 3,
					toughness_pct = 0.35,
					seconds_since_last_grenade_charge = 4.0,
				})
			)
			assert.is_false(result)
			assert.matches("recent", rule)
		end)

		it("lets aggressive non-explosive pacing reopen at six seconds while balanced still blocks", function()
			local context = helper.make_context({
				target_enemy = "gunner",
				target_enemy_distance = 10,
				ranged_count = 3,
				toughness_pct = 0.35,
				seconds_since_last_grenade_charge = 6.0,
			})

			local ok_agg, rule_agg = Heuristics.evaluate_grenade_heuristic("veteran_smoke_grenade", context, {
				preset = "aggressive",
			})
			local ok_bal, rule_bal = Heuristics.evaluate_grenade_heuristic("veteran_smoke_grenade", context, {
				preset = "balanced",
			})

			assert.is_true(ok_agg)
			assert.matches("pressure", rule_agg)
			assert.is_false(ok_bal)
			assert.matches("recent", rule_bal)
		end)

		it("allows fire grenades again once the pacing window expires", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_fire_grenade",
				helper.make_context({
					target_enemy = "poxwalker",
					target_enemy_distance = 10,
					num_nearby = 6,
					challenge_rating_sum = 3.0,
					seconds_since_last_grenade_charge = 9.0,
				})
			)
			assert.is_true(result)
			assert.matches("horde", rule)
		end)

		it("keeps conservative non-explosive pacing closed at nine seconds while balanced already allows", function()
			local context = helper.make_context({
				target_enemy = "poxwalker",
				target_enemy_distance = 10,
				num_nearby = 6,
				challenge_rating_sum = 3.0,
				seconds_since_last_grenade_charge = 9.0,
			})

			local ok_bal, rule_bal = Heuristics.evaluate_grenade_heuristic("zealot_fire_grenade", context, {
				preset = "balanced",
			})
			local ok_con, rule_con = Heuristics.evaluate_grenade_heuristic("zealot_fire_grenade", context, {
				preset = "conservative",
			})

			assert.is_true(ok_bal)
			assert.matches("horde", rule_bal)
			assert.is_false(ok_con)
			assert.matches("recent", rule_con)
		end)

		it("paces zealot shock grenades after a recent confirmed throw", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_shock_grenade",
				helper.make_context({
					num_nearby = 4,
					elite_count = 2,
					challenge_rating_sum = 4.0,
					target_enemy = "rager",
					target_is_elite_special = true,
					target_enemy_distance = 8,
					toughness_pct = 0.90,
					seconds_since_last_grenade_charge = 4.0,
				})
			)
			assert.is_false(result)
			assert.matches("recent", rule)
		end)

		it("paces broker flash grenades after a recent confirmed throw", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"broker_flash_grenade",
				helper.make_context({
					num_nearby = 4,
					special_count = 2,
					challenge_rating_sum = 4.0,
					target_enemy = "trapper",
					target_is_elite_special = true,
					target_enemy_distance = 8,
					toughness_pct = 0.95,
					seconds_since_last_grenade_charge = 4.0,
				})
			)
			assert.is_false(result)
			assert.matches("recent", rule)
		end)

		it("paces improved broker flash grenades after a recent confirmed throw", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"broker_flash_grenade_improved",
				helper.make_context({
					num_nearby = 4,
					special_count = 2,
					challenge_rating_sum = 4.0,
					target_enemy = "trapper",
					target_is_elite_special = true,
					target_enemy_distance = 8,
					toughness_pct = 0.95,
					seconds_since_last_grenade_charge = 4.0,
				})
			)
			assert.is_false(result)
			assert.matches("recent", rule)
		end)

		it("paces shock mines after a recent confirmed deploy", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"adamant_shock_mine",
				helper.make_context({
					num_nearby = 5,
					challenge_rating_sum = 3.5,
					elite_count = 3,
					target_enemy = "rager",
					target_enemy_distance = 8,
					seconds_since_last_grenade_charge = 4.0,
				})
			)
			assert.is_false(result)
			assert.matches("recent", rule)
		end)

		it("keeps zealot throwing knives opted out of the melee gate", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_throwing_knives",
				helper.make_context({
					num_nearby = 4,
					target_enemy = "gunner",
					target_breed_name = "cultist_gunner",
					target_is_elite_special = true,
					target_enemy_distance = 7,
				})
			)
			assert.is_true(result)
			assert.matches("priority", rule)
		end)

		it("allows zealot throwing knives against berserker specials", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_throwing_knives",
				helper.make_context({
					target_enemy = "netgunner",
					target_breed_name = "renegade_netgunner",
					target_is_elite_special = true,
					target_enemy_distance = 20,
				})
			)
			assert.is_true(result)
			assert.matches("priority", rule)
		end)

		it("holds zealot throwing knives against super armor targets", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_throwing_knives",
				helper.make_context({
					target_enemy = "mauler",
					target_breed_name = "renegade_executor",
					target_is_elite_special = true,
					target_is_super_armor = true,
					target_enemy_distance = 20,
				})
			)
			assert.is_false(result)
			assert.matches("super_armor", rule)
		end)

		it("holds zealot throwing knives against hard-armored elite breeds without super armor metadata", function()
			for _, breed_name in ipairs({
				"renegade_executor",
				"chaos_ogryn_bulwark",
				"chaos_ogryn_executor",
			}) do
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"zealot_throwing_knives",
					helper.make_context({
						target_enemy = breed_name,
						target_breed_name = breed_name,
						target_is_elite_special = true,
						target_enemy_distance = 20,
					})
				)
				assert.is_false(result, breed_name)
				assert.matches("hard_armor", rule)
			end
		end)

		it("holds zealot throwing knives against monsters", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_throwing_knives",
				helper.make_context({
					target_enemy = "chaos_spawn",
					target_is_monster = true,
					target_enemy_distance = 20,
				})
			)
			assert.is_false(result)
			assert.matches("monster", rule)
		end)

		it("uses Smite on priority targets at safe peril", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_smite",
				helper.make_context({
					target_enemy = "trapper",
					target_is_elite_special = true,
					target_enemy_distance = 12,
					peril_pct = 0.50,
				})
			)
			assert.is_true(result)
			assert.matches("priority", rule)
		end)

		it("de-prioritizes manual Smite on ordinary elite or special targets when smite-on-hit is equipped", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_smite",
				helper.make_context({
					talents = { psyker_smite_on_hit = 1 },
					target_enemy = "trapper",
					target_is_elite_special = true,
					target_enemy_distance = 12,
					peril_pct = 0.50,
				})
			)
			assert.is_false(result)
			assert.matches("proc_cover", rule)
		end)

		it("keeps manual Smite live for bombers when smite-on-hit is equipped", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_smite",
				helper.make_context({
					talents = { psyker_smite_on_hit = 1 },
					target_enemy = "poxburster",
					target_is_elite_special = true,
					target_is_bomber = true,
					target_enemy_distance = 12,
					peril_pct = 0.50,
				})
			)
			assert.is_true(result)
			assert.matches("priority", rule)
		end)

		it("holds Smite at high peril", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_smite",
				helper.make_context({
					target_enemy = "trapper",
					target_is_elite_special = true,
					target_enemy_distance = 12,
					peril_pct = 0.90,
				})
			)
			assert.is_false(result)
			assert.matches("peril", rule)
		end)

		it("blocks Smite under close melee pressure on non-hard targets", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_smite",
				helper.make_context({
					num_nearby = 4,
					target_enemy = "trapper",
					target_is_elite_special = true,
					target_enemy_distance = 7,
					peril_pct = 0.50,
				})
			)
			assert.is_false(result)
			assert.matches("melee_pressure", rule)
		end)

		it("still allows Smite on super-armor targets under moderate pressure", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_smite",
				helper.make_context({
					num_nearby = 3,
					target_enemy = "crusher",
					target_is_super_armor = true,
					target_enemy_distance = 7,
					peril_pct = 0.50,
				})
			)
			assert.is_true(result)
			assert.matches("super_armor", rule)
		end)

		it("uses Chain Lightning for low-peril crowd control", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_chain_lightning",
				helper.make_context({
					num_nearby = 5,
					peril_pct = 0.40,
				})
			)
			assert.is_true(result)
			assert.matches("crowd", rule)
		end)

		it("holds Chain Lightning on sparse fights", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"psyker_chain_lightning",
				helper.make_context({
					num_nearby = 2,
					peril_pct = 0.40,
				})
			)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)
	end)
end)

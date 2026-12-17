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

		it("uses anti-horde rules for frag grenades", function()
			local local_ctx = helper.make_context({ num_nearby = 6, challenge_rating_sum = 3.0 })
			local result, rule = Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", local_ctx)
			assert.is_true(result)
			assert.matches("horde", rule)
		end)

		it("holds frag grenades for small groups", function()
			local local_ctx = helper.make_context({ num_nearby = 3, challenge_rating_sum = 1.0 })
			local result, rule = Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", local_ctx)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)

		it("uses frag grenades on severe elite packs even without bleed talent", function()
			local local_ctx = helper.make_context({
				num_nearby = 3,
				elite_count = 3,
				challenge_rating_sum = 4.5,
				target_enemy_distance = 8,
				talents = {},
			})
			local result, rule = Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", local_ctx)
			assert.is_true(result)
			assert.matches("pressure", rule)
		end)

		it("lets bleed lower the frag elite-pack threshold", function()
			local local_ctx = helper.make_context({
				num_nearby = 3,
				elite_count = 2,
				special_count = 1,
				challenge_rating_sum = 4.0,
				target_enemy_distance = 8,
			})
			local baseline_result, baseline_rule =
				Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", local_ctx)
			assert.is_false(baseline_result)
			assert.matches("hold", baseline_rule)

			local local_ctx_bleed = helper.make_context({
				num_nearby = 3,
				elite_count = 2,
				special_count = 1,
				challenge_rating_sum = 4.0,
				target_enemy_distance = 8,
				talents = {
					veteran_grenade_apply_bleed = 1,
				},
			})
			local result, rule = Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", local_ctx_bleed)
			assert.is_true(result)
			assert.matches("pressure", rule)
		end)

		it("holds frag grenades on small elite groups without enough pressure", function()
			local local_ctx = helper.make_context({
				num_nearby = 3,
				elite_count = 2,
				challenge_rating_sum = 3.5,
				target_enemy_distance = 8,
				talents = {},
			})
			local result, rule = Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", local_ctx)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)

		it("revalidation hysteresis relaxes frag horde threshold by one nearby", function()
			-- Frag needs num_nearby >= 6 on the initial check. At 5 nearby
			-- the default call should hold, but once the bot has committed
			-- to an aim window the revalidation check must accept to avoid
			-- aborting an already-queued throw over a one-enemy dip.
			local baseline = helper.make_context({ num_nearby = 5, challenge_rating_sum = 3.0 })
			local baseline_result = Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", baseline)
			assert.is_false(baseline_result)

			local revalidate = helper.make_context({ num_nearby = 5, challenge_rating_sum = 3.0 })
			local relaxed_result, relaxed_rule =
				Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", revalidate, { revalidation = true })
			assert.is_true(relaxed_result)
			assert.matches("horde", relaxed_rule)
			-- The relaxation must not mutate the caller's context.
			assert.equals(5, revalidate.num_nearby)
		end)

		it("revalidation hysteresis does not rescue truly empty context", function()
			-- Threshold relaxation is one enemy, not unbounded: 0 nearby
			-- must still hold even on the revalidation path.
			local local_ctx = helper.make_context({ num_nearby = 0, challenge_rating_sum = 0 })
			local result, rule =
				Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", local_ctx, { revalidation = true })
			assert.is_false(result)
			assert.matches("hold", rule)
			assert.equals(0, local_ctx.num_nearby)
		end)

		it("revalidation lowers the melee-range block from 4 m to 3 m", function()
			-- 2026-12-12 log: three Stunstorm throws aborted after the wield with the
			-- crowd at 3.4-3.9 m; each had passed the 4 m check 0.2 s before.
			local function shock(distance, opts)
				local context = helper.make_context({
					num_nearby = 6,
					challenge_rating_sum = 3,
					target_enemy = "chaos_newly_infected",
					target_enemy_distance = distance,
					toughness_pct = 0.95,
				})
				local result, rule = Heuristics.evaluate_grenade_heuristic("zealot_shock_grenade", context, opts)
				assert.is_nil(context.grenade_revalidation, "the flag must not leak into the caller's context")
				return result, rule
			end

			assert.same({ false, "grenade_shock_block_melee_range" }, { shock(3.6) })
			local ok_result, ok_rule = shock(3.6, { revalidation = true })
			assert.is_true(ok_result)
			assert.matches("crowd", ok_rule)
			assert.same({ false, "grenade_shock_block_melee_range" }, { shock(2.9, { revalidation = true }) })
		end)

		it("returns false for nil context", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic("veteran_frag_grenade", nil)
			assert.is_false(result)
			assert.equals("grenade_no_context", rule)
		end)

		it("uses anti-elite rules for krak grenades", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_krak_grenade",
				helper.make_context({
					target_enemy = "crusher",
					target_is_elite_special = true,
					target_is_super_armor = true,
					target_enemy_distance = 9,
				})
			)
			assert.is_true(result)
			assert.matches("priority", rule)
		end)

		it("blocks grenades and blitzes against targets standing inside dormant daemonhost keepout", function()
			local cases = {
				{
					template = "veteran_krak_grenade",
					context = {
						target_enemy = "mauler",
						target_breed_name = "renegade_executor",
						target_is_elite_special = true,
						target_enemy_distance = 9,
					},
				},
				{
					template = "ogryn_grenade_frag",
					context = {
						target_enemy = "plague_ogryn",
						target_is_monster = true,
						monster_count = 1,
						target_enemy_distance = 10,
					},
				},
				{
					template = "psyker_smite",
					context = {
						target_enemy = "crusher",
						target_is_super_armor = true,
						target_enemy_distance = 9,
						peril_pct = 0.2,
					},
				},
			}

			for _, case in ipairs(cases) do
				local local_ctx = helper.make_context(case.context)
				local_ctx.target_is_near_dormant_daemonhost = true
				local_ctx.target_is_dormant_daemonhost = false

				local result, rule = Heuristics.evaluate_grenade_heuristic(case.template, local_ctx)
				assert.is_false(result, case.template)
				assert.matches("daemonhost_nearby_target", rule)
			end
		end)

		it("holds krak grenades against non-armored specials so plasma can handle them", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_krak_grenade",
				helper.make_context({
					target_enemy = "hound",
					target_breed_name = "chaos_hound",
					target_is_elite_special = true,
					target_is_special = true,
					target_enemy_distance = 9,
				})
			)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)

		it("uses krak grenades against named high-armor elites", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_krak_grenade",
				helper.make_context({
					target_enemy = "mauler",
					target_breed_name = "renegade_executor",
					target_is_elite_special = true,
					target_enemy_distance = 9,
				})
			)
			assert.is_true(result)
			assert.matches("priority", rule)
		end)

		it("holds krak grenades against trash", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_krak_grenade",
				helper.make_context({
					num_nearby = 5,
					target_enemy = "poxwalker",
					target_enemy_distance = 7,
				})
			)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)

		it("blocks horde grenades in melee range", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"ogryn_grenade_box",
				helper.make_context({
					num_nearby = 6,
					challenge_rating_sum = 3.5,
					target_enemy = "poxwalker",
					target_enemy_distance = 3,
				})
			)
			assert.is_false(result)
			assert.matches("melee_range", rule)
		end)

		it("keeps horde grenades available outside melee range", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"ogryn_grenade_box",
				helper.make_context({
					num_nearby = 6,
					challenge_rating_sum = 3.5,
					target_enemy = "poxwalker",
					target_enemy_distance = 8,
				})
			)
			assert.is_true(result)
			assert.matches("horde", rule)
		end)

		it("uses standard Ogryn box on mixed elite packs outside melee range", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"ogryn_grenade_box",
				helper.make_context({
					num_nearby = 4,
					elite_count = 2,
					special_count = 1,
					challenge_rating_sum = 4.5,
					target_enemy = "gunner",
					target_is_elite_special = true,
					target_enemy_distance = 10,
				})
			)
			assert.is_true(result)
			assert.matches("priority_pack", rule)
		end)

		it("uses Ogryn frag as a scarce nuke against monsters", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"ogryn_grenade_frag",
				helper.make_context({
					target_enemy = "plague_ogryn",
					target_is_monster = true,
					monster_count = 1,
					target_enemy_distance = 10,
				})
			)
			assert.is_true(result)
			assert.matches("monster", rule)
		end)

		it("uses Ogryn frag on high-challenge mixed packs", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"ogryn_grenade_frag",
				helper.make_context({
					num_nearby = 5,
					elite_count = 3,
					special_count = 1,
					challenge_rating_sum = 6.0,
					target_enemy = "crusher",
					target_is_elite_special = true,
					target_enemy_distance = 9,
				})
			)
			assert.is_true(result)
			assert.matches("priority_pack", rule)
		end)

		it("holds Ogryn frag on ordinary horde pressure", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"ogryn_grenade_frag",
				helper.make_context({
					num_nearby = 6,
					challenge_rating_sum = 3.5,
					target_enemy = "poxwalker",
					target_enemy_distance = 8,
				})
			)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)

		it("blocks priority grenades under crowd pressure", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"ogryn_grenade_friend_rock",
				helper.make_context({
					num_nearby = 4,
					target_enemy = "gunner",
					target_is_elite_special = true,
					target_enemy_distance = 10,
				})
			)
			assert.is_false(result)
			assert.matches("priority_melee_pressure", rule)
		end)

		it("blocks krak grenades in melee range", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_krak_grenade",
				helper.make_context({
					num_nearby = 2,
					target_enemy = "crusher",
					target_is_elite_special = true,
					target_enemy_distance = 3,
				})
			)
			assert.is_false(result)
			assert.matches("melee_range", rule)
		end)

		it("blocks krak grenades under crowd pressure", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_krak_grenade",
				helper.make_context({
					num_nearby = 4,
					target_enemy = "crusher",
					target_is_elite_special = true,
					target_is_super_armor = true,
					target_enemy_distance = 9,
				})
			)
			assert.is_false(result)
			assert.matches("priority_melee_pressure", rule)
		end)

		it("holds krak grenades against non-armored targets even with elites nearby", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_krak_grenade",
				helper.make_context({
					num_nearby = 2,
					elite_count = 1,
					special_count = 1,
					target_enemy = "hound",
					target_breed_name = "chaos_hound",
					target_is_elite_special = true,
					target_is_special = true,
					target_enemy_distance = 9,
				})
			)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)

		it("holds rock and missile below their minimum distance even with elites nearby", function()
			local cases = {
				{ template = "ogryn_grenade_friend_rock", distance = 5 },
				{ template = "broker_missile_launcher", distance = 7 },
			}

			for _, case in ipairs(cases) do
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					case.template,
					helper.make_context({
						num_nearby = 2,
						elite_count = 1,
						target_enemy = "gunner",
						target_is_elite_special = true,
						target_enemy_distance = case.distance,
					})
				)
				assert.is_false(result, case.template)
				assert.matches("hold", rule)
			end
		end)

		it("holds the priority pack rule under crowd pressure", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"ogryn_grenade_friend_rock",
				helper.make_context({
					num_nearby = 4,
					elite_count = 1,
					target_enemy = "poxwalker",
					target_enemy_distance = 10,
				})
			)
			assert.is_false(result)
			assert.matches("priority_melee_pressure", rule)
		end)

		it("still fires the priority pack rule above the minimum distance", function()
			local cases = {
				{ template = "ogryn_grenade_friend_rock", distance = 7 },
				{ template = "broker_missile_launcher", distance = 9 },
			}

			for _, case in ipairs(cases) do
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					case.template,
					helper.make_context({
						num_nearby = 2,
						elite_count = 1,
						target_enemy = "poxwalker",
						target_enemy_distance = case.distance,
					})
				)
				assert.is_true(result, case.template)
				assert.matches("priority_pack", rule)
			end
		end)

		it("uses defensive smoke only under pressure", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_smoke_grenade",
				helper.make_context({
					num_nearby = 4,
					ranged_count = 2,
					toughness_pct = 0.25,
				})
			)
			assert.is_true(result)
			assert.matches("pressure", rule)
		end)

		it("holds smoke grenades in safe states", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_smoke_grenade",
				helper.make_context({
					num_nearby = 4,
					toughness_pct = 0.90,
				})
			)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)

		it("holds smoke against a pure melee crowd, which smoke does not slow", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"veteran_smoke_grenade",
				helper.make_context({
					num_nearby = 5,
					ranged_count = 0,
					toughness_pct = 0.20,
					target_enemy_distance = 5,
				})
			)
			assert.is_false(result)
			assert.equals("grenade_smoke_hold", rule)
		end)

		it("uses zealot shock grenades to interrupt clustered elite pressure", function()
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
				})
			)
			assert.is_true(result)
			assert.matches("interrupt", rule)
		end)

		it("uses broker flash grenades to interrupt clustered specials without needing low toughness", function()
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
				})
			)
			assert.is_true(result)
			assert.matches("interrupt", rule)
		end)

		it("holds broker flash grenades on isolated priority targets in calm states", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"broker_flash_grenade",
				helper.make_context({
					num_nearby = 1,
					special_count = 1,
					target_enemy = "trapper",
					target_is_elite_special = true,
					target_enemy_distance = 8,
					toughness_pct = 0.95,
				})
			)
			assert.is_false(result)
			assert.matches("hold", rule)
		end)

		it("uses broker tox grenades on monsters at safe range", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"broker_tox_grenade",
				helper.make_context({
					target_enemy = "plague_ogryn",
					target_is_monster = true,
					monster_count = 1,
					target_enemy_distance = 10,
				})
			)
			assert.is_true(result)
			assert.matches("monster", rule)
		end)

		it("uses broker tox grenades on high-challenge mixed packs", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"broker_tox_grenade",
				helper.make_context({
					num_nearby = 5,
					elite_count = 2,
					special_count = 1,
					challenge_rating_sum = 4.5,
					target_enemy = "gunner",
					target_is_elite_special = true,
					target_enemy_distance = 9,
				})
			)
			assert.is_true(result)
			assert.matches("priority_pack", rule)
		end)

		it(
			"fires disruption interrupt_target when priority pressure is low but the focused target is elite/special",
			function()
				-- Isolates the target-interrupt branch from interrupt_pack: priority_pressure
				-- below pack_targets, challenge_rating_sum below pack_challenge, but a
				-- focused elite/special in a ≥3 cluster at safe distance.
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"broker_flash_grenade",
					helper.make_context({
						num_nearby = 3,
						special_count = 1,
						elite_count = 0,
						challenge_rating_sum = 1.0,
						target_enemy = "trapper",
						target_is_elite_special = true,
						target_enemy_distance = 8,
						toughness_pct = 0.95,
					})
				)
				assert.is_true(result)
				assert.matches("interrupt_target", rule)
			end
		)

		it("fires disruption crowd on pure trash pressure with no priority target", function()
			-- Isolates the crowd branch: no elite/special, no focused priority
			-- target, but a crowd at or above crowd_nearby and crowd_challenge.
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"broker_flash_grenade",
				helper.make_context({
					num_nearby = 5,
					elite_count = 0,
					special_count = 0,
					challenge_rating_sum = 2.5,
					target_enemy = "poxwalker",
					target_is_elite_special = false,
					target_enemy_distance = 8,
					toughness_pct = 0.95,
				})
			)
			assert.is_true(result)
			assert.matches("crowd", rule)
		end)

		it("relaxes disruption pack_nearby by one while an ally is interacting", function()
			-- num_nearby = pack_nearby - 1. Without the ally relaxation the pack
			-- branch must NOT fire; the -1 offset is the only thing that flips
			-- the throw from hold to interrupt_pack.
			local baseline_ok, baseline_rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_shock_grenade",
				helper.make_context({
					num_nearby = 3,
					elite_count = 2,
					special_count = 0,
					challenge_rating_sum = 3.5,
					target_enemy = "rager",
					target_is_elite_special = false,
					target_enemy_distance = 8,
					toughness_pct = 0.95,
					ally_interacting = false,
				})
			)
			assert.is_false(baseline_ok, "baseline without ally_interacting must hold")
			assert.matches("hold", baseline_rule)

			local ally_ok, ally_rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_shock_grenade",
				helper.make_context({
					num_nearby = 3,
					elite_count = 2,
					special_count = 0,
					challenge_rating_sum = 3.5,
					target_enemy = "rager",
					target_is_elite_special = false,
					target_enemy_distance = 8,
					toughness_pct = 0.95,
					ally_interacting = true,
				})
			)
			assert.is_true(ally_ok, "ally_interacting must relax pack_nearby by one")
			assert.matches("interrupt_pack", ally_rule)
		end)

		it("relaxes disruption crowd_nearby by one while an ally is interacting", function()
			-- num_nearby = crowd_nearby - 1. No elite/special, no focused priority,
			-- so only the crowd branch (or the defensive fallback) can fire.
			local baseline_ok = Heuristics.evaluate_grenade_heuristic(
				"zealot_shock_grenade",
				helper.make_context({
					num_nearby = 4,
					elite_count = 0,
					special_count = 0,
					challenge_rating_sum = 2.5,
					target_enemy = "poxwalker",
					target_is_elite_special = false,
					target_enemy_distance = 8,
					toughness_pct = 0.95,
					ally_interacting = false,
				})
			)
			assert.is_false(baseline_ok, "baseline without ally_interacting must hold")

			local ally_ok, ally_rule = Heuristics.evaluate_grenade_heuristic(
				"zealot_shock_grenade",
				helper.make_context({
					num_nearby = 4,
					elite_count = 0,
					special_count = 0,
					challenge_rating_sum = 2.5,
					target_enemy = "poxwalker",
					target_is_elite_special = false,
					target_enemy_distance = 8,
					toughness_pct = 0.95,
					ally_interacting = true,
				})
			)
			assert.is_true(ally_ok, "ally_interacting must relax crowd_nearby by one")
			assert.matches("crowd", ally_rule)
		end)

		it("relaxes denial pack_nearby by one while an ally is interacting", function()
			-- num_nearby = pack_nearby - 1 for broker_tox (pack_nearby = 4, so num_nearby = 3).
			-- Without the relaxation the priority_pack branch fails and horde fallback
			-- (min_nearby 6) cannot fire at 3; should return false.
			local baseline_ok = Heuristics.evaluate_grenade_heuristic(
				"broker_tox_grenade",
				helper.make_context({
					num_nearby = 3,
					elite_count = 2,
					special_count = 0,
					monster_count = 0,
					challenge_rating_sum = 4.0,
					target_enemy = "shocktrooper",
					target_is_elite_special = true,
					target_is_monster = false,
					target_enemy_distance = 8,
					ally_interacting = false,
				})
			)
			assert.is_false(baseline_ok, "baseline without ally_interacting must hold")

			local ally_ok, ally_rule = Heuristics.evaluate_grenade_heuristic(
				"broker_tox_grenade",
				helper.make_context({
					num_nearby = 3,
					elite_count = 2,
					special_count = 0,
					monster_count = 0,
					challenge_rating_sum = 4.0,
					target_enemy = "shocktrooper",
					target_is_elite_special = true,
					target_is_monster = false,
					target_enemy_distance = 8,
					ally_interacting = true,
				})
			)
			assert.is_true(ally_ok, "ally_interacting must relax pack_nearby by one")
			assert.matches("priority_pack", ally_rule)
		end)

		it("blocks shock mine only in melee range", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"adamant_shock_mine",
				helper.make_context({
					num_nearby = 5,
					challenge_rating_sum = 3.5,
					elite_count = 3,
					target_enemy = "rager",
					target_enemy_distance = 3,
				})
			)
			assert.is_false(result)
			assert.matches("melee_range", rule)
		end)

		it("keeps shock mine available under crowd pressure when not in melee range", function()
			local result, rule = Heuristics.evaluate_grenade_heuristic(
				"adamant_shock_mine",
				helper.make_context({
					num_nearby = 5,
					challenge_rating_sum = 3.5,
					elite_count = 3,
					target_enemy = "rager",
					target_enemy_distance = 8,
				})
			)
			assert.is_true(result)
			assert.matches("elite_pack", rule)
		end)
	end)
end)

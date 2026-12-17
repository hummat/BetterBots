local H = require("tests.heuristics_helper")
local helper = H.helper
local CombatAbilityIdentity = H.CombatAbilityIdentity
local Heuristics = H.Heuristics
local ctx = H.ctx

describe("heuristics", function()
	describe("evaluate_grenade_heuristic", function()
		before_each(function()
			helper.init_split_heuristics(Heuristics, {
				combat_ability_identity = CombatAbilityIdentity,
			})
		end)

		describe("adamant_whistle", function()
			local saved_vector3

			before_each(function()
				saved_vector3 = rawget(_G, "Vector3")
				_G.Vector3 = {
					distance_squared = function(a, b)
						local dx = a[1] - b[1]
						local dy = a[2] - b[2]
						local dz = a[3] - b[3]
						return dx * dx + dy * dy + dz * dz
					end,
				}
			end)

			after_each(function()
				_G.Vector3 = saved_vector3
			end)

			it("holds whistle for a lone elite or special target", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"adamant_whistle",
					helper.make_context({
						target_enemy = "gunner",
						target_enemy_position = { 5, 0, 0 },
						target_is_elite_special = true,
						companion_unit = "mastiff",
						companion_position = { 1, 0, 0 },
					})
				)
				assert.is_false(result)
				assert.matches("hold", rule)
			end)

			it("uses whistle when three elites or specials are clustered around the companion", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"adamant_whistle",
					helper.make_context({
						target_enemy = "gunner",
						target_enemy_position = { 5, 0, 0 },
						companion_unit = "mastiff",
						companion_position = { 1, 0, 0 },
						companion_nearby_count = 3,
						companion_nearby_elite_special_count = 3,
					})
				)
				assert.is_true(result)
				assert.matches("priority_pack", rule)
			end)

			it("uses whistle when a monster is near the companion", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"adamant_whistle",
					helper.make_context({
						target_enemy = "monster",
						target_enemy_position = { 12, 0, 0 },
						companion_unit = "mastiff",
						companion_position = { 0, 0, 0 },
						companion_nearby_count = 1,
						companion_nearby_monster_count = 1,
					})
				)
				assert.is_true(result)
				assert.matches("monster", rule)
			end)

			it("holds whistle when the companion is outside the 5m effect radius from the target", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"adamant_whistle",
					helper.make_context({
						target_enemy = "gunner",
						target_enemy_position = { 7, 0, 0 },
						target_is_elite_special = true,
						companion_unit = "mastiff",
						companion_position = { 1, 0, 0 },
					})
				)
				assert.is_false(result)
				assert.matches("companion_far", rule)
			end)

			it("holds whistle when the live companion has no position in context", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"adamant_whistle",
					helper.make_context({
						target_enemy = "gunner",
						target_enemy_position = { 11, 0, 0 },
						target_is_elite_special = true,
						companion_unit = "mastiff",
						companion_position = nil,
					})
				)
				assert.is_false(result)
				assert.matches("companion_position_missing", rule)
			end)

			it("holds whistle when the companion is too far from the target", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"adamant_whistle",
					helper.make_context({
						target_enemy = "gunner",
						target_enemy_position = { 11, 0, 0 },
						target_is_elite_special = true,
						companion_unit = "mastiff",
						companion_position = { 0, 0, 0 },
					})
				)
				assert.is_false(result)
				assert.matches("companion_far", rule)
			end)

			it("holds whistle for four trash enemies clustered around the companion", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"adamant_whistle",
					helper.make_context({
						target_enemy = "poxwalker",
						target_enemy_position = { 2, 0, 0 },
						companion_unit = "mastiff",
						companion_position = { 0, 0, 0 },
						companion_nearby_count = 4,
						companion_nearby_challenge = 2.0,
					})
				)
				assert.is_false(result)
				assert.matches("hold", rule)
			end)

			it("uses whistle when five enemies are clustered around the companion", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"adamant_whistle",
					helper.make_context({
						target_enemy = "poxwalker",
						target_enemy_position = { 2, 0, 0 },
						companion_unit = "mastiff",
						companion_position = { 0, 0, 0 },
						companion_nearby_count = 5,
					})
				)
				assert.is_true(result)
				assert.matches("companion_horde", rule)
			end)

			it("uses whistle for companion horde even when the current target is outside the effect radius", function()
				local result, rule = Heuristics.evaluate_grenade_heuristic(
					"adamant_whistle",
					helper.make_context({
						target_enemy = "poxwalker",
						target_enemy_position = { 12, 0, 0 },
						companion_unit = "mastiff",
						companion_position = { 0, 0, 0 },
						companion_nearby_count = 6,
						companion_nearby_challenge = 11,
					})
				)
				assert.is_true(result)
				assert.matches("companion_horde", rule)
			end)
		end)

		describe("Skitarii blitz", function()
			local evaluate_blitz = function(name, overrides)
				return Heuristics.evaluate_grenade_heuristic(name, helper.make_context(overrides))
			end

			it("throws arc_grenade into a six-enemy horde", function()
				local result, rule = evaluate_blitz("arc_grenade", {
					num_nearby = 6,
					challenge_rating_sum = 3,
					target_enemy_distance = 8,
				})
				assert.is_true(result)
				assert.equals("arc_grenade_horde", rule)
			end)

			it("throws arc_grenade at two nearby elites below horde density", function()
				local result, rule = evaluate_blitz("arc_grenade", {
					num_nearby = 3,
					elite_count = 2,
					target_enemy_distance = 6,
				})
				assert.is_true(result)
				assert.equals("arc_grenade_elites", rule)
			end)

			it("holds arc_grenade for a small trash group", function()
				local result, rule = evaluate_blitz("arc_grenade", {
					num_nearby = 3,
					elite_count = 1,
					target_enemy_distance = 8,
				})
				assert.is_false(result)
				assert.equals("arc_grenade_hold", rule)
			end)

			it("blocks arc_grenade when the target is in melee range", function()
				local result, rule = evaluate_blitz("arc_grenade", {
					num_nearby = 8,
					elite_count = 3,
					challenge_rating_sum = 6,
					target_enemy_distance = 2,
				})
				assert.is_false(result)
				assert.equals("arc_grenade_block_melee_range", rule)
			end)

			it("raises the force field under ranged pressure", function()
				local result, rule = evaluate_blitz("cryptic_force_field", { num_nearby = 4, ranged_count = 3 })
				assert.is_true(result)
				assert.equals("cryptic_force_field_ranged_pressure", rule)
			end)

			it("raises the force field at low toughness when surrounded", function()
				local result, rule = evaluate_blitz("cryptic_force_field", { num_nearby = 3, toughness_pct = 0.3 })
				assert.is_true(result)
				assert.equals("cryptic_force_field_low_toughness", rule)
			end)

			it("raises the force field to cover an interacting ally", function()
				local result, rule = evaluate_blitz("cryptic_force_field", { num_nearby = 2, ally_interacting = true })
				assert.is_true(result)
				assert.equals("cryptic_force_field_protect_interactor", rule)
			end)

			it("holds the force field at full toughness against melee trash", function()
				local result, rule = evaluate_blitz("cryptic_force_field", { num_nearby = 5, melee_count = 5 })
				assert.is_false(result)
				assert.equals("cryptic_force_field_hold", rule)
			end)

			it("blocks a second force field while the 8 s shield is still up", function()
				local result, rule = evaluate_blitz("cryptic_force_field", {
					num_nearby = 4,
					ranged_count = 4,
					seconds_since_last_grenade_charge = 7,
				})
				assert.is_false(result)
				assert.equals("cryptic_force_field_block_active", rule)

				result = evaluate_blitz("cryptic_force_field", {
					num_nearby = 4,
					ranged_count = 4,
					seconds_since_last_grenade_charge = 9,
				})
				assert.is_true(result)
			end)

			it("extends the force field block to 12 s with the duration talent", function()
				local result, rule = evaluate_blitz("cryptic_force_field", {
					num_nearby = 4,
					ranged_count = 4,
					seconds_since_last_grenade_charge = 9,
					talents = { cryptic_force_field_duration_increase = 1 },
				})
				assert.is_false(result)
				assert.equals("cryptic_force_field_block_active", rule)
			end)

			it("blocks the force field with no enemies nearby", function()
				local result, rule = evaluate_blitz("cryptic_force_field", { num_nearby = 0, toughness_pct = 0.1 })
				assert.is_false(result)
				assert.equals("cryptic_force_field_block_no_enemies", rule)
			end)

			it("orders the base servo-skull when it is alive and enemies are engaged", function()
				local result, rule = evaluate_blitz("cryptic_servo_skull_order_base", {
					num_nearby = 2,
					companion_unit = "servo_skull",
				})
				assert.is_true(result)
				assert.equals("cryptic_servo_skull_order_engaged", rule)
			end)

			it("orders the base servo-skull against a lone monster", function()
				local result, rule = evaluate_blitz("cryptic_servo_skull_order_base", {
					num_nearby = 1,
					target_is_monster = true,
					companion_unit = "servo_skull",
				})
				assert.is_true(result)
				assert.equals("cryptic_servo_skull_order_engaged", rule)
			end)

			it("does not spend the base order without a live skull", function()
				local result, rule = evaluate_blitz("cryptic_servo_skull_order_base", {
					num_nearby = 6,
					target_is_elite_special = true,
				})
				assert.is_false(result)
				assert.equals("cryptic_servo_skull_order_block_no_skull", rule)
			end)

			it("holds the base order against a single trash enemy", function()
				local result, rule = evaluate_blitz("cryptic_servo_skull_order_base", {
					num_nearby = 1,
					companion_unit = "servo_skull",
				})
				assert.is_false(result)
				assert.equals("cryptic_servo_skull_order_hold", rule)
			end)

			it("holds the full servo-skull order for its dedicated module", function()
				local result, rule = evaluate_blitz("cryptic_servo_skull_order", {
					num_nearby = 10,
					challenge_rating_sum = 10,
					companion_unit = "servo_skull",
				})
				assert.is_false(result)
				assert.equals("cryptic_servo_skull_order_dedicated_path", rule)
			end)

			it("always holds the passive inactive servo-skull order", function()
				local result, rule = evaluate_blitz("cryptic_servo_skull_order_base_inactive", {
					num_nearby = 10,
					companion_unit = "servo_skull",
				})
				assert.is_false(result)
				assert.equals("cryptic_servo_skull_order_inactive_passive", rule)
			end)

			it("keeps both servo-skull holds under the testing profile", function()
				for _, name in ipairs({ "cryptic_servo_skull_order", "cryptic_servo_skull_order_base_inactive" }) do
					local result = Heuristics.evaluate_grenade_heuristic(
						name,
						helper.make_context({ num_nearby = 10, challenge_rating_sum = 10, target_is_monster = true }),
						{ preset = "testing" }
					)
					assert.is_false(result)
				end
			end)
		end)

		describe("grenade preset offsets", function()
			local evaluate_grenade = Heuristics.evaluate_grenade_heuristic

			it("aggressive frag triggers at lower density than balanced", function()
				-- frag base: min_nearby=6. aggressive offset=-1 → 5. balanced offset=0 → 6.
				local c = helper.make_context({ num_nearby = 5, challenge_rating_sum = 2.0 })
				local ok_agg = evaluate_grenade("veteran_frag_grenade", c, { preset = "aggressive" })
				local ok_bal = evaluate_grenade("veteran_frag_grenade", c, { preset = "balanced" })
				assert.is_true(ok_agg)
				assert.is_false(ok_bal)
			end)

			it("conservative chain_lightning requires more enemies than balanced", function()
				-- balanced crowd=4, conservative crowd=5
				local c = helper.make_context({ num_nearby = 4, peril_pct = 0.30 })
				local ok_bal = evaluate_grenade("psyker_chain_lightning", c, { preset = "balanced" })
				local ok_con = evaluate_grenade("psyker_chain_lightning", c, { preset = "conservative" })
				assert.is_true(ok_bal)
				assert.is_false(ok_con)
			end)
		end)

		describe("interaction protection - grenade thresholds", function()
			local evaluate_grenade = Heuristics.evaluate_grenade_heuristic

			it("horde grenade activates at lower threshold with ally interacting", function()
				local ok, rule = evaluate_grenade(
					"veteran_frag_grenade",
					ctx({
						ally_interacting = true,
						num_nearby = 5,
						challenge_rating_sum = 2.5,
						target_enemy_distance = 8,
					})
				)
				assert.is_true(ok)
				assert.matches("horde", rule)
			end)

			it("horde grenade holds at normal threshold without ally interacting", function()
				local ok = evaluate_grenade(
					"veteran_frag_grenade",
					ctx({
						ally_interacting = false,
						num_nearby = 5,
						challenge_rating_sum = 2.5,
						target_enemy_distance = 8,
					})
				)
				assert.is_false(ok)
			end)

			it("chain_lightning activates at lower crowd with ally interacting", function()
				local ok, rule = evaluate_grenade(
					"psyker_chain_lightning",
					ctx({
						ally_interacting = true,
						num_nearby = 3,
					})
				)
				assert.is_true(ok)
				assert.matches("crowd", rule)
			end)

			it("chain_lightning holds at normal threshold without ally interacting", function()
				local ok = evaluate_grenade(
					"psyker_chain_lightning",
					ctx({
						ally_interacting = false,
						num_nearby = 3,
					})
				)
				assert.is_false(ok)
			end)

			it("defensive grenade activates at lower ranged count with ally interacting", function()
				local pressure = {
					num_nearby = 3,
					ranged_count = 1,
					toughness_pct = 0.30,
					target_enemy_distance = 8,
				}
				local ok = evaluate_grenade("veteran_smoke_grenade", ctx(pressure))
				assert.is_false(ok, "one shooter is below the threshold without an interacting ally")

				pressure.ally_interacting = true
				local rule
				ok, rule = evaluate_grenade("veteran_smoke_grenade", ctx(pressure))
				assert.is_true(ok)
				assert.matches("pressure", rule)
			end)

			it("mine activates at lower density with ally interacting", function()
				local ok, rule = evaluate_grenade(
					"adamant_shock_mine",
					ctx({
						ally_interacting = true,
						num_nearby = 4,
						challenge_rating_sum = 3.0,
						target_enemy_distance = 8,
					})
				)
				assert.is_true(ok)
				assert.matches("hold_point", rule)
			end)

			it("single-target blitz unchanged with ally interacting", function()
				local ok_with = evaluate_grenade(
					"veteran_krak_grenade",
					ctx({
						ally_interacting = true,
						num_nearby = 1,
						target_enemy_distance = 8,
					})
				)
				local ok_without = evaluate_grenade(
					"veteran_krak_grenade",
					ctx({
						ally_interacting = false,
						num_nearby = 1,
						target_enemy_distance = 8,
					})
				)
				assert.equals(ok_with, ok_without)
			end)
		end)
	end)
end)

local helper = require("test_helper")
local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
local Heuristics = helper.load_split_heuristics({
	combat_ability_identity = CombatAbilityIdentity,
})

local ctx = helper.make_context
local evaluate = Heuristics.evaluate_heuristic
local evaluate_item = Heuristics.evaluate_item_heuristic

describe("heuristics_skitarii", function()
	for _, template_name in ipairs({ "cryptic_discharge_base", "cryptic_discharge" }) do
		describe(template_name, function()
			it("blocks with no enemies even at full charges", function()
				local ok, rule = evaluate(template_name, ctx({ num_nearby = 0, combat_ability_charges = 3 }))

				assert.is_false(ok)
				assert.equals("cryptic_discharge_block_no_enemies", rule)
			end)

			it("covers an interacting ally at any charge count", function()
				local ok, rule = evaluate(
					template_name,
					ctx({ num_nearby = 1, ally_interacting = true, combat_ability_charges = 1 })
				)

				assert.is_true(ok)
				assert.equals("cryptic_discharge_protect_interactor", rule)
			end)

			it("fires in a melee emergency below full charges", function()
				local ok, rule = evaluate(
					template_name,
					ctx({ num_nearby = 2, melee_count = 2, toughness_pct = 0.20, combat_ability_charges = 1 })
				)

				assert.is_true(ok)
				assert.equals("cryptic_discharge_emergency", rule)
			end)

			it("banks charges against a crowd below 3 charges", function()
				local ok, rule = evaluate(template_name, ctx({ num_nearby = 6, combat_ability_charges = 2 }))

				assert.is_false(ok)
				assert.equals("cryptic_discharge_hold", rule)
			end)

			it("releases the full-radius stun on a crowd at 3 charges", function()
				local ok, rule = evaluate(template_name, ctx({ num_nearby = 4, combat_ability_charges = 3 }))

				assert.is_true(ok)
				assert.equals("cryptic_discharge_full_crowd", rule)
			end)

			it("fires at 3 charges on an elite inside the 1-charge radius", function()
				local ok, rule = evaluate(
					template_name,
					ctx({ num_nearby = 2, elite_count = 1, target_enemy_distance = 5, combat_ability_charges = 3 })
				)

				assert.is_true(ok)
				assert.equals("cryptic_discharge_full_elite", rule)
			end)

			it("holds at 3 charges when the elite is beyond the 1-charge radius", function()
				local ok, rule = evaluate(
					template_name,
					ctx({ num_nearby = 2, elite_count = 1, target_enemy_distance = 9, combat_ability_charges = 3 })
				)

				assert.is_false(ok)
				assert.equals("cryptic_discharge_hold", rule)
			end)

			it("treats a missing charge reading as no charges", function()
				local ok, rule = evaluate(template_name, ctx({ num_nearby = 8, combat_ability_charges = nil }))

				assert.is_false(ok)
				assert.equals("cryptic_discharge_hold", rule)
			end)
		end)
	end

	describe("discharge presets", function()
		it("aggressive fires on a smaller crowd than conservative", function()
			local context = ctx({ num_nearby = 3, combat_ability_charges = 3 })

			local aggressive_ok = evaluate("cryptic_discharge", context, { preset = "aggressive" })
			local conservative_ok = evaluate("cryptic_discharge", context, { preset = "conservative" })

			assert.is_true(aggressive_ok)
			assert.is_false(conservative_ok)
		end)
	end)

	describe("weapon malfunction", function()
		local context_values = { num_nearby = 3, ranged_count = 3, combat_ability_charges = 2 }

		it("upgraded Discharge disarms ranged enemies at 2 charges", function()
			local ok, rule = evaluate("cryptic_discharge", ctx(context_values))

			assert.is_true(ok)
			assert.equals("cryptic_discharge_malfunction_ranged", rule)
		end)

		it("base Discharge has no malfunction and keeps banking", function()
			local ok, rule = evaluate("cryptic_discharge_base", ctx(context_values))

			assert.is_false(ok)
			assert.equals("cryptic_discharge_hold", rule)
		end)
	end)

	describe("cryptic_precision_stance", function()
		local T = "cryptic_precision_stance"

		it("never re-presses while the stance is active", function()
			local ok, rule = evaluate(
				T,
				ctx({ num_nearby = 6, ranged_count = 6, target_enemy_type = "ranged", combat_ability_active = true })
			)

			assert.is_false(ok)
			assert.equals("cryptic_precision_stance_block_active", rule)
		end)

		it("stays blocked while active under the testing profile", function()
			local ok, rule = evaluate(
				T,
				ctx({ num_nearby = 6, elite_count = 2, combat_ability_active = true }),
				{ behavior_profile = "testing" }
			)

			assert.is_false(ok)
			assert.equals("cryptic_precision_stance_block_active", rule)
		end)

		it("blocks with no enemies", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 0 }))

			assert.is_false(ok)
			assert.equals("cryptic_precision_stance_block_no_enemies", rule)
		end)

		it("blocks under melee pressure that would end the stance", function()
			local ok, rule =
				evaluate(T, ctx({ num_nearby = 6, melee_count = 3, ranged_count = 5, target_enemy_type = "ranged" }))

			assert.is_false(ok)
			assert.equals("cryptic_precision_stance_block_melee_pressure", rule)
		end)

		it("activates on a ranged elite target", function()
			local ok, rule = evaluate(
				T,
				ctx({ num_nearby = 2, ranged_count = 1, target_enemy_type = "ranged", target_is_elite_special = true })
			)

			assert.is_true(ok)
			assert.equals("cryptic_precision_stance_ranged_priority", rule)
		end)

		it("activates on a ranged target with a second gunner", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 2, ranged_count = 2, target_enemy_type = "ranged" }))

			assert.is_true(ok)
			assert.equals("cryptic_precision_stance_ranged_priority", rule)
		end)

		it("activates on ranged density while targeting melee", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 5, ranged_count = 4, target_enemy_type = "melee" }))

			assert.is_true(ok)
			assert.equals("cryptic_precision_stance_ranged_density", rule)
		end)

		it("holds against a melee-only crowd", function()
			local ok, rule = evaluate(T, ctx({ num_nearby = 4, melee_count = 2, target_enemy_type = "melee" }))

			assert.is_false(ok)
			assert.equals("cryptic_precision_stance_hold", rule)
		end)
	end)

	describe("cryptic_chordclaw", function()
		local T = "cryptic_chordclaw"

		local function claw_ctx(overrides)
			local values = {
				num_nearby = 3,
				target_enemy = "target_unit",
				target_enemy_distance = 2,
				talents = {},
				current_stacks = function()
					return 0
				end,
			}
			for key, value in pairs(overrides or {}) do
				values[key] = value
			end

			return ctx(values)
		end

		it("blocks without a target", function()
			-- A nil override is dropped by the pairs() merge, so clear the target afterwards.
			local context = claw_ctx({ target_is_monster = true })
			context.target_enemy = nil
			local ok, rule = evaluate_item(T, context)

			assert.is_false(ok)
			assert.equals("cryptic_chordclaw_block_out_of_reach", rule)
		end)

		it("blocks a priority target beyond claw reach", function()
			local ok, rule = evaluate_item(T, claw_ctx({ target_enemy_distance = 4, target_is_elite_special = true }))

			assert.is_false(ok)
			assert.equals("cryptic_chordclaw_block_out_of_reach", rule)
		end)

		it("strikes an elite or special in reach", function()
			local ok, rule = evaluate_item(T, claw_ctx({ target_is_elite_special = true }))

			assert.is_true(ok)
			assert.equals("cryptic_chordclaw_priority_target", rule)
		end)

		it("strikes a monster in reach", function()
			local ok, rule = evaluate_item(T, claw_ctx({ target_is_monster = true }))

			assert.is_true(ok)
			assert.equals("cryptic_chordclaw_priority_target", rule)
		end)

		it("uses the stun-immunity buff when swarmed at low toughness", function()
			local ok, rule = evaluate_item(T, claw_ctx({ toughness_pct = 0.30, melee_count = 3 }))

			assert.is_true(ok)
			assert.equals("cryptic_chordclaw_emergency", rule)
		end)

		it("chains while the consecutive bonus is stacked", function()
			local ok, rule = evaluate_item(
				T,
				claw_ctx({
					melee_count = 2,
					talents = { cryptic_chordclaw_consecutive_bonus = 1 },
					current_stacks = function(buff_name)
						return buff_name == "cryptic_chordclaw_consecutive_bonus" and 1 or 0
					end,
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_chordclaw_chain", rule)
		end)

		it("does not chain when talent-aware abilities are off", function()
			local disabled = helper.load_split_heuristics({
				combat_ability_identity = CombatAbilityIdentity,
				is_talent_aware_enabled = function()
					return false
				end,
			})

			local ok, rule = disabled.evaluate_item_heuristic(
				T,
				claw_ctx({
					melee_count = 2,
					talents = { cryptic_chordclaw_consecutive_bonus = 1 },
					current_stacks = function(buff_name)
						return buff_name == "cryptic_chordclaw_consecutive_bonus" and 1 or 0
					end,
				})
			)

			assert.is_false(ok)
			assert.equals("cryptic_chordclaw_hold", rule)
		end)

		it("does not chain without the consecutive-bonus talent", function()
			local ok, rule = evaluate_item(
				T,
				claw_ctx({
					melee_count = 2,
					current_stacks = function()
						return 2
					end,
				})
			)

			assert.is_false(ok)
			assert.equals("cryptic_chordclaw_hold", rule)
		end)

		it("holds on trash in reach", function()
			local ok, rule = evaluate_item(T, claw_ctx({ melee_count = 2 }))

			assert.is_false(ok)
			assert.equals("cryptic_chordclaw_hold", rule)
		end)
	end)

	-- #38: gunners stand beyond the 5 m proximity radius that fills num_nearby and
	-- ranged_count, so the stance must read the wider aggroed-ranged count.
	describe("cryptic_precision_stance at range", function()
		local T = "cryptic_precision_stance"

		local function ranged_scan(count)
			return function(max_distance)
				return max_distance >= 30 and count or 0
			end
		end

		it("activates on a distant gunner line with nothing within 5 m", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 0,
					target_enemy = "gunner",
					target_enemy_type = "ranged",
					target_enemy_distance = 20,
					count_ranged_enemies = ranged_scan(3),
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_precision_stance_ranged_priority", rule)
		end)

		it("activates on distant ranged density while a melee enemy is targeted", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 1,
					melee_count = 1,
					target_enemy = "poxwalker",
					target_enemy_type = "melee",
					count_ranged_enemies = ranged_scan(4),
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_precision_stance_ranged_density", rule)
		end)

		it("holds on a single distant trash gunner", function()
			local ok, rule = evaluate(
				T,
				ctx({
					num_nearby = 0,
					target_enemy = "gunner",
					target_enemy_type = "ranged",
					target_enemy_distance = 20,
					count_ranged_enemies = ranged_scan(1),
				})
			)

			assert.is_false(ok)
			assert.equals("cryptic_precision_stance_hold", rule)
		end)
	end)

	describe("keystones", function()
		local function stacks_fn(stacks)
			return function(buff_name)
				return stacks[buff_name] or 0
			end
		end

		local function with(values, extra)
			for key, value in pairs(extra or {}) do
				values[key] = value
			end
			return ctx(values)
		end

		-- stepped keystone buffs report one base stack (stack_offset = -1)
		local overload_15 = stacks_fn({ cryptic_overload_keystone_stack = 16 })
		local overload_10 = stacks_fn({ cryptic_overload_keystone_stack = 11 })

		it("Discharge completes Overload when 3 charges reach 30 stacks", function()
			local ok, rule = evaluate(
				"cryptic_discharge_base",
				with({
					num_nearby = 2,
					combat_ability_charges = 3,
					allies_in_coherency = 1,
					talents = { cryptic_overload_keystone_abilities = {} },
					current_stacks = overload_15,
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_discharge_overload_trigger", rule)
		end)

		it("Discharge keeps banking when the spend falls short of the Overload trigger", function()
			local ok, rule = evaluate(
				"cryptic_discharge_base",
				with({
					num_nearby = 2,
					combat_ability_charges = 3,
					allies_in_coherency = 1,
					talents = { cryptic_overload_keystone_abilities = {} },
					current_stacks = overload_10,
				})
			)

			assert.is_false(ok)
			assert.equals("cryptic_discharge_hold", rule)
		end)

		it("Discharge ignores Overload stacks without the ability-stacks talent", function()
			local ok, rule = evaluate(
				"cryptic_discharge_base",
				with({
					num_nearby = 2,
					combat_ability_charges = 3,
					allies_in_coherency = 1,
					talents = { cryptic_overload_keystone = {} },
					current_stacks = overload_15,
				})
			)

			assert.is_false(ok)
			assert.equals("cryptic_discharge_hold", rule)
		end)

		it("Discharge refills low Dissector stacks at 2 charges", function()
			local ok, rule = evaluate(
				"cryptic_discharge_base",
				with({
					num_nearby = 2,
					combat_ability_charges = 2,
					talents = { cryptic_dissector_ability_stacks = {} },
					current_stacks = stacks_fn({ cryptic_dissector_stack = 3 }),
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_discharge_dissector_restore", rule)
		end)

		it("Discharge keeps banking while Dissector stacks are high", function()
			local ok, rule = evaluate(
				"cryptic_discharge_base",
				with({
					num_nearby = 2,
					combat_ability_charges = 2,
					talents = { cryptic_dissector_ability_stacks = {} },
					current_stacks = stacks_fn({ cryptic_dissector_stack = 7 }),
				})
			)

			assert.is_false(ok)
			assert.equals("cryptic_discharge_hold", rule)
		end)

		it("Discharge spends at the Redline charge cap", function()
			local ok, rule = evaluate(
				"cryptic_discharge_base",
				with({
					num_nearby = 2,
					combat_ability_charges = 4,
					combat_ability_max_charges = 4,
					talents = { cryptic_redline = {} },
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_discharge_redline_capped", rule)
		end)

		it("Discharge keeps banking below the Redline cap", function()
			local ok, rule = evaluate(
				"cryptic_discharge_base",
				with({
					num_nearby = 2,
					combat_ability_charges = 3,
					combat_ability_max_charges = 4,
					talents = { cryptic_redline = {} },
				})
			)

			assert.is_false(ok)
			assert.equals("cryptic_discharge_hold", rule)
		end)

		it("Precision Stance refills low Dissector stacks on a ranged target", function()
			local ok, rule = evaluate(
				"cryptic_precision_stance",
				with({
					num_nearby = 0,
					target_enemy = "gunner",
					target_enemy_type = "ranged",
					target_enemy_distance = 20,
					talents = { cryptic_dissector_ability_stacks = {} },
					current_stacks = stacks_fn({ cryptic_dissector_stack = 2 }),
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_precision_stance_dissector_restore", rule)
		end)

		local function claw(extra)
			return with({
				num_nearby = 3,
				melee_count = 1,
				target_enemy = "target_unit",
				target_enemy_distance = 2,
			}, extra)
		end

		it("Chordclaw completes Overload with the last 5 stacks", function()
			local ok, rule = evaluate_item(
				"cryptic_chordclaw",
				claw({
					allies_in_coherency = 1,
					talents = { cryptic_overload_keystone_abilities = {} },
					current_stacks = stacks_fn({ cryptic_overload_keystone_stack = 26 }),
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_chordclaw_overload_trigger", rule)
		end)

		it("Chordclaw does not trigger Overload with no ally in coherency", function()
			local ok, rule = evaluate_item(
				"cryptic_chordclaw",
				claw({
					allies_in_coherency = 0,
					talents = { cryptic_overload_keystone_abilities = {} },
					current_stacks = stacks_fn({ cryptic_overload_keystone_stack = 26 }),
				})
			)

			assert.is_false(ok)
			assert.equals("cryptic_chordclaw_hold", rule)
		end)

		it("Chordclaw refills low Dissector stacks in melee", function()
			local ok, rule = evaluate_item(
				"cryptic_chordclaw",
				claw({
					talents = { cryptic_dissector_ability_stacks = {} },
					current_stacks = stacks_fn({ cryptic_dissector_stack = 1 }),
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_chordclaw_dissector_restore", rule)
		end)

		it("Chordclaw spends at the Redline charge cap", function()
			local ok, rule = evaluate_item(
				"cryptic_chordclaw",
				claw({
					combat_ability_charges = 4,
					combat_ability_max_charges = 4,
					talents = { cryptic_redline = {} },
				})
			)

			assert.is_true(ok)
			assert.equals("cryptic_chordclaw_redline_capped", rule)
		end)

		it("ignores keystones when talent-aware abilities are off", function()
			local disabled = helper.load_split_heuristics({
				combat_ability_identity = CombatAbilityIdentity,
				is_talent_aware_enabled = function()
					return false
				end,
			})

			local ok, rule = disabled.evaluate_item_heuristic(
				"cryptic_chordclaw",
				claw({
					combat_ability_charges = 4,
					combat_ability_max_charges = 4,
					talents = { cryptic_redline = {} },
				})
			)

			assert.is_false(ok)
			assert.equals("cryptic_chordclaw_hold", rule)
		end)
	end)
end)

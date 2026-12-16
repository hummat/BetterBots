-- heuristics_psyker_spec.lua — talent-aware Psyker rules (#38)

local helper = require("tests.test_helper")
local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
local Heuristics = helper.load_split_heuristics({
	combat_ability_identity = CombatAbilityIdentity,
})

local ctx = helper.make_context
local evaluate = Heuristics.evaluate_heuristic
local evaluate_grenade = Heuristics.evaluate_grenade_heuristic

local function stacks_fn(stacks)
	return function(buff_name)
		return stacks[buff_name] or 0
	end
end

describe("heuristics_psyker talents", function()
	describe("psyker_shout Discharge debuff", function()
		local pack = { num_nearby = 2, elite_count = 1, peril_pct = 0.1 }

		it("opens on an elite pack with the debuff talent", function()
			local values = { talents = { psyker_discharge_damage_debuff = {} } }
			for key, value in pairs(pack) do
				values[key] = value
			end

			local ok, rule = evaluate("psyker_shout", ctx(values))

			assert.is_true(ok)
			assert.equals("psyker_shout_discharge_debuff", rule)
		end)

		it("holds on the same pack without the talent", function()
			local values = { talents = {} }
			for key, value in pairs(pack) do
				values[key] = value
			end

			local ok, rule = evaluate("psyker_shout", ctx(values))

			assert.is_false(ok)
			assert.equals("psyker_shout_hold", rule)
		end)

		it("holds on a trash pack even with the talent", function()
			local ok, rule = evaluate(
				"psyker_shout",
				ctx({ num_nearby = 2, peril_pct = 0.1, talents = { psyker_discharge_damage_debuff = {} } })
			)

			assert.is_false(ok)
			assert.equals("psyker_shout_hold", rule)
		end)
	end)

	describe("Warp Siphon souls", function()
		local siphon = { psyker_passive_souls_from_elite_kills = {} }

		it("shouts to spend souls at the 4-soul cap", function()
			local ok, rule = evaluate(
				"psyker_shout",
				ctx({
					num_nearby = 1,
					peril_pct = 0.1,
					talents = siphon,
					current_stacks = stacks_fn({ psyker_souls = 4 }),
				})
			)

			assert.is_true(ok)
			assert.equals("psyker_shout_souls_full", rule)
		end)

		it("keeps collecting below the cap", function()
			local ok, rule = evaluate(
				"psyker_shout",
				ctx({
					num_nearby = 1,
					peril_pct = 0.1,
					talents = siphon,
					current_stacks = stacks_fn({ psyker_souls = 3 }),
				})
			)

			assert.is_false(ok)
			assert.equals("psyker_shout_hold", rule)
		end)

		it("waits for 6 souls with the increased-souls talent", function()
			local talents = { psyker_passive_souls_from_elite_kills = {}, psyker_increased_max_souls = {} }

			local held_ok, held_rule = evaluate(
				"psyker_shout",
				ctx({
					num_nearby = 1,
					peril_pct = 0.1,
					talents = talents,
					current_stacks = stacks_fn({ psyker_souls_increased_max_stacks = 4 }),
				})
			)
			local full_ok, full_rule = evaluate(
				"psyker_shout",
				ctx({
					num_nearby = 1,
					peril_pct = 0.1,
					talents = talents,
					current_stacks = stacks_fn({ psyker_souls_increased_max_stacks = 6 }),
				})
			)

			assert.is_false(held_ok)
			assert.equals("psyker_shout_hold", held_rule)
			assert.is_true(full_ok)
			assert.equals("psyker_shout_souls_full", full_rule)
		end)

		it("enters Scrier's Gaze at the soul cap without the threat gate", function()
			local ok, rule = evaluate(
				"psyker_overcharge_stance",
				ctx({
					num_nearby = 1,
					peril_pct = 0.5,
					talents = siphon,
					current_stacks = stacks_fn({ psyker_souls = 4 }),
				})
			)

			assert.is_true(ok)
			assert.equals("psyker_stance_souls_full", rule)
		end)

		it("holds Scrier's Gaze on light pressure without Warp Siphon", function()
			local ok, rule = evaluate(
				"psyker_overcharge_stance",
				ctx({ num_nearby = 1, peril_pct = 0.5, talents = {}, current_stacks = stacks_fn({ psyker_souls = 4 }) })
			)

			assert.is_false(ok)
			assert.equals("psyker_stance_hold", rule)
		end)

		it("ignores the souls when talent-aware abilities are off", function()
			local disabled = helper.load_split_heuristics({
				combat_ability_identity = CombatAbilityIdentity,
				is_talent_aware_enabled = function()
					return false
				end,
			})

			local ok, rule = disabled.evaluate_heuristic(
				"psyker_shout",
				ctx({
					num_nearby = 1,
					peril_pct = 0.1,
					talents = siphon,
					current_stacks = stacks_fn({ psyker_souls = 4 }),
				})
			)

			assert.is_false(ok)
			assert.equals("psyker_shout_hold", rule)
		end)
	end)

	describe("Empowered Psionics blitzes", function()
		local empowered = stacks_fn({ psyker_empowered_grenades_passive_visual_buff = 1 })

		it("casts empowered Brain Burst above the peril entry gate", function()
			local values = {
				num_nearby = 0,
				peril_pct = 0.7,
				target_enemy = "elite",
				target_enemy_distance = 12,
				target_is_elite = true,
				target_is_elite_special = true,
			}

			local plain_ok, plain_rule = evaluate_grenade("psyker_smite", ctx(values))
			values.current_stacks = empowered
			local ok, rule = evaluate_grenade("psyker_smite", ctx(values))

			assert.is_false(plain_ok)
			assert.equals("grenade_smite_block_peril", plain_rule)
			assert.is_true(ok)
			assert.equals("grenade_smite_priority_target", rule)
		end)

		it("throws an empowered Assail into a crowd without the shard reserve", function()
			local values = {
				num_nearby = 5,
				melee_count = 5,
				challenge_rating_sum = 3,
				grenade_charges_remaining = 1,
				target_enemy = "poxwalker",
				target_enemy_distance = 6,
				target_enemy_type = "melee",
			}

			local plain_ok, plain_rule = evaluate_grenade("psyker_throwing_knives", ctx(values))
			values.current_stacks = empowered
			local ok, rule = evaluate_grenade("psyker_throwing_knives", ctx(values))

			assert.is_false(plain_ok)
			assert.equals("grenade_assail_block_low_charges", plain_rule)
			assert.is_true(ok)
			assert.equals("grenade_assail_crowd_empowered", rule)
		end)

		it("opens empowered Chain Lightning one enemy earlier", function()
			local values = { num_nearby = 2, peril_pct = 0.2, target_enemy = "poxwalker" }

			local plain_ok, plain_rule = evaluate_grenade("psyker_chain_lightning", ctx(values))
			values.current_stacks = empowered
			local ok, rule = evaluate_grenade("psyker_chain_lightning", ctx(values))

			assert.is_false(plain_ok)
			assert.equals("grenade_chain_lightning_hold", plain_rule)
			assert.is_true(ok)
			assert.equals("grenade_chain_lightning_empowered", rule)
		end)

		it("ignores the empowered buff when talent-aware abilities are off", function()
			local disabled = helper.load_split_heuristics({
				combat_ability_identity = CombatAbilityIdentity,
				is_talent_aware_enabled = function()
					return false
				end,
			})
			local function eval(template_name, values)
				values.current_stacks = empowered
				return disabled.evaluate_grenade_heuristic(template_name, ctx(values))
			end

			local smite_ok, smite_rule = eval("psyker_smite", {
				num_nearby = 0,
				peril_pct = 0.7,
				target_enemy = "elite",
				target_enemy_distance = 12,
				target_is_elite = true,
				target_is_elite_special = true,
			})
			local assail_ok, assail_rule = eval("psyker_throwing_knives", {
				num_nearby = 5,
				melee_count = 5,
				challenge_rating_sum = 3,
				grenade_charges_remaining = 1,
				target_enemy = "poxwalker",
				target_enemy_distance = 6,
				target_enemy_type = "melee",
			})
			local chain_ok, chain_rule =
				eval("psyker_chain_lightning", { num_nearby = 2, peril_pct = 0.2, target_enemy = "poxwalker" })

			assert.same({ false, "grenade_smite_block_peril" }, { smite_ok, smite_rule })
			assert.same({ false, "grenade_assail_block_low_charges" }, { assail_ok, assail_rule })
			assert.same({ false, "grenade_chain_lightning_hold" }, { chain_ok, chain_rule })
		end)
	end)
end)

describe("weapon_action warp_vent_window", function()
	local WeaponActionLogging = dofile("scripts/mods/BetterBots/weapon_action_logging.lua")
	local WeaponActionShoot = dofile("scripts/mods/BetterBots/weapon_action_shoot.lua")
	local WeaponActionVoidblast = dofile("scripts/mods/BetterBots/weapon_action_voidblast.lua")
	local WeaponAction = dofile("scripts/mods/BetterBots/weapon_action.lua")

	local saved_script_unit
	local extensions
	local debug_logs
	local window_enabled
	local unit = "psyker_bot"

	local function init_weapon_action()
		WeaponAction.init({
			mod = {},
			unit_label = tostring,
			debug_log = function(key, _fixed_t, message)
				debug_logs[#debug_logs + 1] = { key = key, message = message }
			end,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return 5
			end,
			is_peril_talent_vent_enabled = function()
				return window_enabled
			end,
			peril_talent_vent_start = function()
				return 0.75
			end,
			weapon_action_logging = WeaponActionLogging,
			weapon_action_shoot = WeaponActionShoot,
			weapon_action_voidblast = WeaponActionVoidblast,
		})
	end

	local function with_talents(talents)
		extensions[unit] = { talent_system = helper.make_player_talent_extension({ talents = talents }) }
	end

	setup(function()
		saved_script_unit = rawget(_G, "ScriptUnit")
		rawset(_G, "ScriptUnit", {
			has_extension = function(u, system_name)
				local exts = extensions[u]
				return exts and exts[system_name] or nil
			end,
		})
	end)

	teardown(function()
		rawset(_G, "ScriptUnit", saved_script_unit)
	end)

	before_each(function()
		extensions = {}
		debug_logs = {}
		window_enabled = true
		init_weapon_action()
	end)

	it("raises the vent window for a peril-scaling talent and logs the held vent", function()
		with_talents({ psyker_damage_based_on_warp_charge = {} })

		local start_min, stop = WeaponAction.warp_vent_window(unit, 0.5, 0.1, 0.6, false)

		assert.equals(0.75, start_min)
		assert.equals(0.5, stop)
		assert.equals(1, #debug_logs)
		assert.equals("peril_talent_vent_hold:psyker_bot", debug_logs[1].key)
	end)

	it("keeps the vanilla window without a peril-scaling talent", function()
		with_talents({ psyker_passive_souls_from_elite_kills = {} })

		local start_min, stop = WeaponAction.warp_vent_window(unit, 0.5, 0.1, 0.6, false)

		assert.equals(0.5, start_min)
		assert.equals(0.1, stop)
		assert.equals(0, #debug_logs)
	end)

	it("keeps the vanilla window when the setting is off", function()
		window_enabled = false
		with_talents({ psyker_warp_attacks_rending = {} })

		local start_min, stop = WeaponAction.warp_vent_window(unit, 0.5, 0.1, 0.6, false)

		assert.equals(0.5, start_min)
		assert.equals(0.1, stop)
	end)
end)

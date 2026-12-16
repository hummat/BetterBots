local helper = require("test_helper")

-- #38 talent-aware Hive Scum rules (heuristics_hive_scum.lua) and the Chemical Dependency
-- Cartel Special refresh (pocketable_pickup.lua).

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

local function stacks(by_name)
	return function(buff_name)
		return by_name[buff_name] or 0
	end
end

local function ctx(overrides)
	local context = helper.make_context(overrides)
	context.talents = context.talents or {}
	context.current_stacks = context.current_stacks or stacks({})
	return context
end

describe("heuristics_hive_scum talent rules", function()
	before_each(function()
		talent_aware = true
	end)

	describe("broker_focus", function()
		it("fires to refill a low ranged reserve with free reloads", function()
			local ok, rule = evaluate("broker_focus", ctx({ num_nearby = 3, secondary_ammo_reserve_pct = 0.10 }))

			assert.is_true(ok)
			assert.equals("broker_focus_low_ammo_free_reload", rule)
		end)

		it("holds with a healthy ranged reserve", function()
			local ok, rule = evaluate("broker_focus", ctx({ num_nearby = 3, secondary_ammo_reserve_pct = 0.60 }))

			assert.is_false(ok)
			assert.equals("broker_focus_hold", rule)
		end)

		it("holds on low reserve with too few enemies", function()
			local ok, rule = evaluate("broker_focus", ctx({ num_nearby = 2, secondary_ammo_reserve_pct = 0.10 }))

			assert.is_false(ok)
			assert.equals("broker_focus_hold", rule)
		end)

		it("blocks the density trigger against a pure melee crowd", function()
			local ok, rule = evaluate("broker_focus", ctx({ num_nearby = 5, melee_count = 5, ranged_count = 0 }))

			assert.is_false(ok)
			assert.equals("broker_focus_block_melee_only", rule)
		end)

		it("keeps the density trigger when the crowd has shooters", function()
			local ok, rule = evaluate("broker_focus", ctx({ num_nearby = 5, melee_count = 4, ranged_count = 1 }))

			assert.is_true(ok)
			assert.equals("broker_focus_density", rule)
		end)

		it("keeps the melee build in melee while Adrenaline Frenzy is up", function()
			local ok, rule = evaluate(
				"broker_focus",
				ctx({
					num_nearby = 2,
					target_enemy_type = "ranged",
					talents = talents("broker_keystone_adrenaline_junkie"),
					current_stacks = stacks({ broker_keystone_adrenaline_junkie_proc = 1 }),
				})
			)

			assert.is_false(ok)
			assert.equals("broker_focus_block_adrenaline_frenzy", rule)
		end)

		it("ignores Frenzy stacks without Adrenaline Junkie", function()
			local ok, rule = evaluate(
				"broker_focus",
				ctx({
					num_nearby = 2,
					target_enemy_type = "ranged",
					current_stacks = stacks({ broker_keystone_adrenaline_junkie_proc = 1 }),
				})
			)

			assert.is_true(ok)
			assert.equals("broker_focus_ranged_pressure", rule)
		end)

		it("fires on a single ranged elite with the kill-refund modifier", function()
			local ok, rule = evaluate(
				"broker_focus",
				ctx({
					num_nearby = 1,
					elite_count = 1,
					target_enemy_type = "ranged",
					talents = talents("broker_ability_focus_sub_3"),
				})
			)

			assert.is_true(ok)
			assert.equals("broker_focus_kill_refund_elite", rule)
		end)

		it("holds on a single ranged elite without the kill-refund modifier", function()
			local ok, rule =
				evaluate("broker_focus", ctx({ num_nearby = 1, elite_count = 1, target_enemy_type = "ranged" }))

			assert.is_false(ok)
			assert.equals("broker_focus_hold", rule)
		end)

		it("drops the talent rules when talent-aware abilities are off", function()
			talent_aware = false
			local ok, rule = evaluate(
				"broker_focus",
				ctx({
					num_nearby = 1,
					elite_count = 1,
					target_enemy_type = "ranged",
					talents = talents("broker_ability_focus_sub_3"),
				})
			)

			assert.is_false(ok)
			assert.equals("broker_focus_hold", rule)
		end)
	end)

	describe("broker_punk_rage", function()
		it("chains Rampage into an active Frenzy with one melee enemy", function()
			local ok, rule = evaluate(
				"broker_punk_rage",
				ctx({
					num_nearby = 1,
					melee_count = 1,
					talents = talents("broker_keystone_adrenaline_junkie"),
					current_stacks = stacks({ broker_keystone_adrenaline_junkie_proc = 1 }),
				})
			)

			assert.is_true(ok)
			assert.equals("broker_rage_adrenaline_frenzy_chain", rule)
		end)

		it("holds the same fight without Adrenaline Junkie", function()
			local ok, rule = evaluate(
				"broker_punk_rage",
				ctx({
					num_nearby = 1,
					melee_count = 1,
					current_stacks = stacks({ broker_keystone_adrenaline_junkie_proc = 1 }),
				})
			)

			assert.is_false(ok)
			assert.equals("broker_rage_hold", rule)
		end)

		it("pushes half-built Adrenaline stacks to Frenzy", function()
			local ok, rule = evaluate(
				"broker_punk_rage",
				ctx({
					num_nearby = 2,
					melee_count = 2,
					talents = talents("broker_keystone_adrenaline_junkie"),
					current_stacks = stacks({ broker_keystone_adrenaline_junkie_stack = 20 }),
				})
			)

			assert.is_true(ok)
			assert.equals("broker_rage_adrenaline_push_to_frenzy", rule)
		end)

		it("waits while Adrenaline stacks are still low", function()
			local ok, rule = evaluate(
				"broker_punk_rage",
				ctx({
					num_nearby = 2,
					melee_count = 2,
					talents = talents("broker_keystone_adrenaline_junkie"),
					current_stacks = stacks({ broker_keystone_adrenaline_junkie_stack = 10 }),
				})
			)

			assert.is_false(ok)
			assert.equals("broker_rage_hold", rule)
		end)

		it("shouts enemies off an ally inside the improved shout radius", function()
			local ok, rule = evaluate(
				"broker_punk_rage",
				ctx({
					num_nearby = 2,
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
					target_ally_distance = 3,
					talents = talents("broker_ability_punk_rage_sub_3"),
				})
			)

			assert.is_true(ok)
			assert.equals("broker_rage_improved_shout_ally_aid", rule)
		end)

		it("holds when the ally is beyond the shout radius", function()
			local ok, rule = evaluate(
				"broker_punk_rage",
				ctx({
					num_nearby = 2,
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
					target_ally_distance = 8,
					talents = talents("broker_ability_punk_rage_sub_3"),
				})
			)

			assert.is_false(ok)
			assert.equals("broker_rage_hold", rule)
		end)

		it("holds for a nearby ally without the improved shout", function()
			local ok, rule = evaluate(
				"broker_punk_rage",
				ctx({
					num_nearby = 2,
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
					target_ally_distance = 3,
				})
			)

			assert.is_false(ok)
			assert.equals("broker_rage_hold", rule)
		end)
	end)
end)

describe("heuristics_context secondary ammo reserve", function()
	local saved_script_unit
	local extensions

	before_each(function()
		saved_script_unit = rawget(_G, "ScriptUnit")
		extensions = {}
		_G.ScriptUnit = {
			has_extension = function(unit, system_name)
				local exts = extensions[unit]
				return exts and exts[system_name] or nil
			end,
		}
	end)

	after_each(function()
		_G.ScriptUnit = saved_script_unit
	end)

	it("exposes the slot_secondary reserve fraction", function()
		extensions.ammo_bot = {
			unit_data_system = helper.make_player_unit_data_extension({
				slot_secondary = { current_ammunition_reserve = 30, max_ammunition_reserve = 120 },
			}),
		}

		local context = Heuristics.build_context("ammo_bot", nil)

		assert.equals(0.25, context.secondary_ammo_reserve_pct)
	end)

	it("leaves the fraction nil for a weapon without a reserve", function()
		extensions.no_reserve_bot = {
			unit_data_system = helper.make_player_unit_data_extension({
				slot_secondary = { current_ammunition_reserve = 0, max_ammunition_reserve = 0 },
			}),
		}

		local context = Heuristics.build_context("no_reserve_bot", nil)

		assert.is_nil(context.secondary_ammo_reserve_pct)
	end)
end)

describe("pocketable_pickup Chemical Dependency refresh", function()
	local PocketablePickup
	local saved_script_unit
	local debug_logs
	local queued_inputs
	local context
	local talent_gate
	local unit = "broker_bot"
	local extension_map

	local function has_log(key)
		for i = 1, #debug_logs do
			if debug_logs[i].key == key then
				return debug_logs[i]
			end
		end

		return nil
	end

	before_each(function()
		saved_script_unit = rawget(_G, "ScriptUnit")
		debug_logs = {}
		queued_inputs = {}
		talent_gate = true
		-- One enemy and no elite: below the stim_threat bar.
		context = helper.make_context({ num_nearby = 1 })
		context.talents = talents("broker_keystone_chemical_dependency")
		context.current_stacks = stacks({ broker_keystone_chemical_dependency_stack = 1 })

		local inventory_component = {
			wielded_slot = "slot_primary",
			slot_pocketable = "not_equipped",
			slot_pocketable_small = "broker_syringe_item",
		}
		local carried_templates = {
			slot_pocketable_small = {
				swap_pickup_name = "syringe_broker_pocketable",
				give_pickup_name = "syringe_broker_pocketable",
				action_inputs = { use_self = {} },
			},
		}
		extension_map = {
			[unit] = {
				action_input_system = helper.make_player_action_input_extension({
					bot_queue_action_input = function(_self, component, input_name, raw_input)
						queued_inputs[#queued_inputs + 1] = {
							component = component,
							input = input_name,
							raw_input = raw_input,
						}
					end,
				}),
				unit_data_system = helper.make_player_unit_data_extension({
					inventory = inventory_component,
				}, {
					archetype_name = function()
						return "broker"
					end,
				}),
				visual_loadout_system = {},
				ability_system = helper.make_player_ability_extension({
					can_use_by_type = function(ability_type)
						return ability_type == "pocketable_ability"
					end,
					overrides = {
						has_ability_type = function(_, ability_type)
							return ability_type == "pocketable_ability"
						end,
						ability_name = function(_, ability_type)
							if ability_type == "combat_ability" then
								return "broker_ability_focus"
							end
							return "broker_ability_syringe"
						end,
					},
				}),
			},
		}
		_G.ScriptUnit = helper.make_script_unit_mock(extension_map)

		PocketablePickup = dofile("scripts/mods/BetterBots/pocketable_pickup.lua")
		PocketablePickup.init({
			mod = {},
			unit_label = tostring,
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = { key = key, message = message }
			end,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return 10
			end,
			state_by_unit = {},
			build_context = function()
				return context
			end,
			pickups = { by_name = {} },
			is_enabled = function()
				return true
			end,
			is_broker_syringe_enabled = function()
				return true
			end,
			is_talent_aware_enabled = function()
				return talent_gate
			end,
			human_units = function()
				return {}
			end,
			allied_units = function()
				return nil
			end,
			script_unit_has_extension = function(target_unit, system_name)
				local exts = extension_map[target_unit]
				return exts and exts[system_name] or nil
			end,
			visual_loadout_api = {
				weapon_template_from_slot = function(_, slot_name)
					return carried_templates[slot_name]
				end,
			},
			health_module = {},
			ammo_module = {},
			unit_get_data = function()
				return nil
			end,
		})
	end)

	after_each(function()
		_G.ScriptUnit = saved_script_unit
	end)

	it("injects outside high threat to keep the stacks up", function()
		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals("wield", queued_inputs[1] and queued_inputs[1].input)
		local log = has_log("broker_syringe:chemical_dependency:broker_bot")
		assert.is_not_nil(log)
		assert.matches("stacks=1/3", log.message, 1, true)
		assert.matches(
			"reason=chemical_dependency_refresh",
			has_log("broker_syringe:wield:broker_bot").message,
			1,
			true
		)
	end)

	it("holds at full stacks", function()
		context.current_stacks = stacks({ broker_keystone_chemical_dependency_stack = 3 })

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals(0, #queued_inputs)
	end)

	it("counts the fourth stack from the max-stacks modifier", function()
		context.talents = talents("broker_keystone_chemical_dependency", "broker_keystone_chemical_dependency_sub_3")
		context.current_stacks = stacks({ broker_keystone_chemical_dependency_stack = 3 })

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals("wield", queued_inputs[1] and queued_inputs[1].input)
	end)

	it("holds without the keystone", function()
		context.talents = {}

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals(0, #queued_inputs)
	end)

	it("refreshes out of combat too, since the stacks only lapse on their timer", function()
		context.num_nearby = 0

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals("wield", queued_inputs[1] and queued_inputs[1].input)
	end)

	it("holds when talent-aware abilities are off", function()
		talent_gate = false

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals(0, #queued_inputs)
	end)
end)

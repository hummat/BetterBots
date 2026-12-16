local helper = require("test_helper")

-- #38 talent-aware Zealot rules (heuristics_zealot.lua) and the relic channel abort
-- (item_fallback.lua).

local talent_aware = true
local Heuristics = helper.load_split_heuristics({
	is_talent_aware_enabled = function()
		return talent_aware
	end,
})

local evaluate = Heuristics.evaluate_heuristic
local evaluate_item = Heuristics.evaluate_item_heuristic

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

describe("heuristics_zealot talent rules", function()
	before_each(function()
		talent_aware = true
	end)

	describe("zealot_dash", function()
		local function dying(with_talent)
			return ctx({
				num_nearby = 2,
				health_pct = 0.20,
				target_enemy = "enemy",
				target_enemy_distance = 2,
				talents = with_talent and talents("zealot_resist_death_ability") or nil,
			})
		end

		it("dashes for the Until Death unkillable window at low health", function()
			local ok, rule = evaluate("zealot_dash", dying(true))

			assert.is_true(ok)
			assert.equals("zealot_dash_resist_death_emergency", rule)
		end)

		it("keeps the point-blank block without the talent", function()
			local ok, rule = evaluate("zealot_dash", dying(false))

			assert.is_false(ok)
			assert.equals("zealot_dash_block_target_too_close", rule)
		end)

		it("holds the emergency when talent-aware abilities are off", function()
			talent_aware = false
			local ok, rule = evaluate("zealot_dash", dying(true))

			assert.is_false(ok)
			assert.equals("zealot_dash_block_target_too_close", rule)
		end)

		local function close_elite(charges, with_talent)
			return ctx({
				target_enemy = "elite",
				target_is_elite_special = true,
				target_enemy_distance = 4,
				combat_ability_charges = charges,
				talents = with_talent and talents("zealot_additional_charge_of_ability") or nil,
			})
		end

		it("spends a spare charge on a close elite", function()
			local ok, rule = evaluate("zealot_dash", close_elite(2, true))

			assert.is_true(ok)
			assert.equals("zealot_dash_spare_charge_elite", rule)
		end)

		it("keeps the last charge for the regular gap rule", function()
			local ok, rule = evaluate("zealot_dash", close_elite(1, true))

			assert.is_false(ok)
			assert.equals("zealot_dash_hold", rule)
		end)

		it("holds the close elite without the extra charge talent", function()
			local ok, rule = evaluate("zealot_dash", close_elite(2, false))

			assert.is_false(ok)
			assert.equals("zealot_dash_hold", rule)
		end)
	end)

	describe("zealot_invisibility", function()
		it("resets toughness through stealth with the leave-stealth talent", function()
			local ok, rule = evaluate(
				"zealot_invisibility",
				ctx({
					num_nearby = 2,
					toughness_pct = 0.45,
					talents = talents("zealot_leaving_stealth_restores_toughness"),
				})
			)

			assert.is_true(ok)
			assert.equals("zealot_stealth_leave_toughness_reset", rule)
		end)

		it("holds at the same toughness without the talent", function()
			local ok, rule = evaluate("zealot_invisibility", ctx({ num_nearby = 2, toughness_pct = 0.45 }))

			assert.is_false(ok)
			assert.equals("zealot_stealth_hold", rule)
		end)
	end)

	describe("zealot_relic", function()
		it("channels against a monster within 20 m", function()
			local ok, rule = evaluate_item(
				"zealot_relic",
				ctx({
					num_nearby = 1,
					allies_in_coherency = 1,
					target_enemy = "monster",
					target_is_monster = true,
					target_enemy_distance = 15,
				})
			)

			assert.is_true(ok)
			assert.equals("zealot_relic_monster", rule)
		end)

		it("channels for an aggroed monster within 20 m that is not the target", function()
			local context = ctx({ num_nearby = 1, target_enemy = "poxwalker", target_enemy_distance = 3 })
			local scanned_radius
			context.nearest_aggroed_monster_distance = function(max_distance)
				scanned_radius = max_distance
				return 12
			end

			local ok, rule = evaluate_item("zealot_relic", context)

			assert.is_true(ok)
			assert.equals("zealot_relic_monster", rule)
			assert.equals(20, scanned_radius)
		end)

		it("holds when no aggroed monster is within 20 m", function()
			local context = ctx({ num_nearby = 1, allies_in_coherency = 1 })
			context.nearest_aggroed_monster_distance = function()
				return nil
			end

			local ok, rule = evaluate_item("zealot_relic", context)

			assert.is_false(ok)
			assert.equals("zealot_relic_hold", rule)
		end)

		it("ignores a dormant daemonhost target", function()
			local ok, rule = evaluate_item(
				"zealot_relic",
				ctx({
					num_nearby = 1,
					allies_in_coherency = 1,
					target_enemy = "daemonhost",
					target_is_monster = true,
					target_is_dormant_daemonhost = true,
					target_enemy_distance = 15,
				})
			)

			assert.is_false(ok)
			assert.is_not.equals("zealot_relic_monster", rule)
		end)

		it("holds for a monster beyond 20 m", function()
			local ok, rule = evaluate_item(
				"zealot_relic",
				ctx({
					num_nearby = 1,
					allies_in_coherency = 1,
					target_enemy = "monster",
					target_is_monster = true,
					target_enemy_distance = 25,
				})
			)

			assert.is_false(ok)
			assert.equals("zealot_relic_hold", rule)
		end)

		it("cleanses corrupted allies with the Mortis Trials relic buff", function()
			local ok, rule = evaluate_item(
				"zealot_relic",
				ctx({
					allies_in_coherency = 2,
					max_ally_corruption_pct = 0.30,
					current_stacks = stacks({ hordes_buff_zealot_channel_heals_corruption = 1 }),
				})
			)

			assert.is_true(ok)
			assert.equals("zealot_relic_corruption_heal", rule)
		end)

		it("holds for corrupted allies without the relic buff", function()
			local ok, rule =
				evaluate_item("zealot_relic", ctx({ allies_in_coherency = 2, max_ally_corruption_pct = 0.30 }))

			assert.is_false(ok)
			assert.equals("zealot_relic_hold", rule)
		end)
	end)
end)

describe("heuristics_context nearest aggroed monster", function()
	local saved
	local breeds

	before_each(function()
		saved = {
			ScriptUnit = rawget(_G, "ScriptUnit"),
			Managers = rawget(_G, "Managers"),
			POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP"),
			HEALTH_ALIVE = rawget(_G, "HEALTH_ALIVE"),
		}
		breeds = {
			spawn_far = { name = "chaos_spawn", tags = { monster = true } },
			spawn_near = { name = "chaos_spawn", tags = { monster = true } },
			crusher = { name = "chaos_ogryn_executor", tags = { elite = true } },
			spawn_dead = { name = "chaos_spawn", tags = { monster = true } },
		}
		local side = {
			aggroed_minion_target_units = { "spawn_far", "crusher", "spawn_near", "spawn_dead" },
			num_aggroed_minion_target_units = 4,
		}
		local side_system = helper.make_side_system_double({
			side_by_unit = { relic_scan_bot = side, relic_scan_bot_far = side },
		})
		_G.Managers = {
			state = {
				extension = {
					system = function(_self, system_name)
						if system_name == "side_system" then
							return side_system
						end
						return nil
					end,
				},
			},
		}
		_G.POSITION_LOOKUP = {
			relic_scan_bot = { x = 0, y = 0, z = 0 },
			relic_scan_bot_far = { x = 100, y = 0, z = 0 },
			spawn_far = { x = 18, y = 0, z = 0 },
			spawn_near = { x = 0, y = 9, z = 0 },
			crusher = { x = 2, y = 0, z = 0 },
			spawn_dead = { x = 1, y = 0, z = 0 },
		}
		_G.HEALTH_ALIVE = { spawn_far = true, spawn_near = true, crusher = true, spawn_dead = false }
		_G.ScriptUnit = {
			has_extension = function(unit, system_name)
				local breed = breeds[unit]
				if breed and system_name == "unit_data_system" then
					return helper.make_minion_unit_data_extension(breed)
				end
				return nil
			end,
		}
	end)

	after_each(function()
		_G.ScriptUnit = saved.ScriptUnit
		_G.Managers = saved.Managers
		_G.POSITION_LOOKUP = saved.POSITION_LOOKUP
		_G.HEALTH_ALIVE = saved.HEALTH_ALIVE
	end)

	it("returns the closest live aggroed monster and skips other breeds", function()
		local context = Heuristics.build_context("relic_scan_bot", nil)

		assert.equals(9, context.nearest_aggroed_monster_distance(20))
	end)

	it("returns nil when every aggroed monster is out of range", function()
		local context = Heuristics.build_context("relic_scan_bot_far", nil)

		assert.is_nil(context.nearest_aggroed_monster_distance(20))
	end)
end)

describe("item_fallback relic channel abort", function()
	local ItemFallback
	local saved_script_unit
	local unit = "relic_bot"
	local queued
	local debug_logs
	local context
	local weapon_action_component
	local combat_ability_component
	local inventory_component
	local unit_data_extension
	local now
	local states
	local abort_enabled

	local relic = {
		name = "zealot_relic",
		inventory_item_name = "content/items/weapons/player/zealot_relic",
	}

	before_each(function()
		saved_script_unit = rawget(_G, "ScriptUnit")
		queued = {}
		debug_logs = {}
		states = {}
		abort_enabled = true
		now = 20
		context = helper.make_context({ health_pct = 0.15, num_nearby = 4, allies_in_coherency = 0 })
		weapon_action_component = {
			template_name = "zealot_relic",
			current_action_name = "action_zealot_channel",
			start_t = 19,
		}
		combat_ability_component = { active = true }
		inventory_component = { wielded_slot = "slot_combat_ability" }
		unit_data_extension = helper.make_player_unit_data_extension({
			weapon_action = weapon_action_component,
			combat_ability = combat_ability_component,
			inventory = inventory_component,
			interaction = { target_unit = nil },
		})
		local extensions = {
			unit_data_system = unit_data_extension,
			action_input_system = helper.make_player_action_input_extension({
				bot_queue_action_input = function(_self, component, input_name)
					queued[#queued + 1] = { component = component, input = input_name }
				end,
			}),
		}
		_G.ScriptUnit = {
			has_extension = function(u, system_name)
				return u == unit and extensions[system_name] or nil
			end,
			extension = function(u, system_name)
				return u == unit and extensions[system_name] or nil
			end,
		}

		ItemFallback = dofile("scripts/mods/BetterBots/item_fallback.lua")
		ItemFallback.init({
			mod = { echo = function() end, dump = function() end },
			unit_label = tostring,
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = { key = key, message = message }
			end,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return now
			end,
			equipped_combat_ability_name = function()
				return "zealot_relic"
			end,
			fallback_state_by_unit = states,
			last_charge_event_by_unit = {},
			fallback_queue_dumped_by_key = {},
			ITEM_WIELD_TIMEOUT_S = 2,
			ITEM_SEQUENCE_RETRY_S = 1,
			ITEM_CHARGE_CONFIRM_TIMEOUT_S = 1.5,
			ITEM_DEFAULT_START_DELAY_S = 0,
			item_profiles = dofile("scripts/mods/BetterBots/item_profiles.lua"),
			combat_ability_identity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua"),
			is_relic_channel_abort_enabled = function()
				return abort_enabled
			end,
		})
		ItemFallback.wire({
			build_context = function()
				return context
			end,
		})
	end)

	after_each(function()
		_G.ScriptUnit = saved_script_unit
	end)

	-- next_try_t in the future: the abort check runs before the retry gate.
	local function tick(state)
		ItemFallback.try_queue_item(unit, unit_data_extension, {}, state, now, relic, {})
	end

	it("cancels a channel that leaves the bot near death with nobody to buff", function()
		local state = { next_try_t = 100 }

		tick(state)

		assert.same({ component = "weapon_action", input = "cancel_channeling" }, queued[1])
		assert.equals("relic_channel_abort:relic_bot", debug_logs[1].key)
	end)

	it("queues the cancel once per channel", function()
		local state = { next_try_t = 100 }

		tick(state)
		now = 20.5
		tick(state)

		assert.equals(1, #queued)
	end)

	it("lets the channel run when the abort setting is off", function()
		abort_enabled = false

		tick({ next_try_t = 100 })

		assert.equals(0, #queued)
	end)

	it("lets the channel run while an ally is in coherency", function()
		context.allies_in_coherency = 1

		tick({ next_try_t = 100 })

		assert.equals(0, #queued)
	end)

	it("lets the channel run at safe health", function()
		context.health_pct = 0.60

		tick({ next_try_t = 100 })

		assert.equals(0, #queued)
	end)

	it("waits for the 0.5 s cancel chain window", function()
		weapon_action_component.start_t = 19.8

		tick({ next_try_t = 100 })

		assert.equals(0, #queued)
	end)

	it("releases the active weapon-switch lock so the cancel can unwield", function()
		local state = { next_try_t = 100 }
		states[unit] = state
		assert.is_true((ItemFallback.should_lock_weapon_switch(unit)))

		tick(state)

		assert.is_false((ItemFallback.should_lock_weapon_switch(unit)))
	end)

	it("restores the active lock once the abort window passes", function()
		local state = { next_try_t = 100 }
		states[unit] = state

		tick(state)
		now = 23

		assert.is_true((ItemFallback.should_lock_weapon_switch(unit)))
	end)
end)

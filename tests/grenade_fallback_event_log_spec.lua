local H = require("tests.grenade_fallback_helper")
local S = H.state
local _extensions = H._extensions
local unit = H.unit
local mock_ability_extension = H.mock_ability_extension
local GrenadeFallback = H.GrenadeFallback
local find_debug_log = H.find_debug_log
local reset = H.reset

setup(H.install_globals)
teardown(H.restore_globals)

describe("grenade_fallback", function()
	before_each(function()
		reset()
	end)

	describe("event log emissions (#59)", function()
		local function find_events(event_type)
			local found = {}
			for i = 1, #S.event_emissions do
				if S.event_emissions[i].event == event_type then
					found[#found + 1] = S.event_emissions[i]
				end
			end
			return found
		end

		it("emits queued event with attempt_id and rule on item-based grenade start", function()
			S.heuristic_result = true
			S.heuristic_rule = "frag_horde"
			GrenadeFallback.try_queue(unit, S.blackboard)

			local queued = find_events("queued")
			assert.equals(1, #queued)
			assert.equals("veteran_frag_grenade", queued[1].ability)
			assert.equals("frag_horde", queued[1].rule)
			assert.equals("grenade", queued[1].source)
			assert.equals("slot1", queued[1].bot)
			assert.equals(7, queued[1].attempt_id)
			assert.equals("wield", queued[1].input)
			assert.equals("wield", queued[1].stage)
		end)

		it("emits grenade_stage events through standard throw lifecycle", function()
			S.heuristic_result = true
			S.heuristic_rule = "frag_horde"
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Wield succeeds
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Aim delay passes
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Throw delay passes
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)

			local stages = find_events("grenade_stage")
			assert.is_true(#stages >= 3) -- wait_aim, wait_throw (from aim), wait_unwield (from release)
		end)

		it("emits complete event when slot returns after throw", function()
			S.heuristic_result = true
			S.heuristic_rule = "frag_horde"
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Wield
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Aim
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Throw
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Slot returns
			S.wielded_slot = "slot_secondary"
			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.try_queue(unit, S.blackboard)

			local complete = find_events("complete")
			assert.equals(1, #complete)
			assert.equals("slot_returned", complete[1].reason)
			assert.equals("grenade", complete[1].source)
			assert.equals(7, complete[1].attempt_id)
		end)

		it("emits blocked event on wield timeout", function()
			S.heuristic_result = true
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Wield never succeeds, time out
			S.mock_time = S.mock_time + 3.0
			GrenadeFallback.try_queue(unit, S.blackboard)

			local blocked = find_events("blocked")
			assert.equals(1, #blocked)
			assert.equals("wield_timeout", blocked[1].reason)
			assert.equals("wield", blocked[1].stage)
		end)

		it(
			"emits slot_locked before the initial grenade_ability queue when another ability already holds a different slot",
			function()
				S.debug_enabled_result = true
				S.heuristic_result = true
				S.query_weapon_switch_lock = function()
					return true, "zealot_relic", "active", "slot_combat_ability"
				end

				GrenadeFallback.try_queue(unit, S.blackboard)

				local blocked = find_events("blocked")
				assert.equals(1, #blocked)
				assert.equals("slot_locked", blocked[1].reason)
				assert.equals("wield", blocked[1].stage)
				assert.equals("zealot_relic", blocked[1].blocked_by)
				assert.equals("slot_combat_ability", blocked[1].held_slot)
				assert.equals(10.35, S.grenade_state_by_unit[unit].next_try_t)
				assert.is_nil(S.grenade_state_by_unit[unit].stage)
				assert.equals(0, #S.recorded_inputs)
				assert.is_not_nil(find_debug_log("grenade blocked during wield by zealot_relic active"))
			end
		)

		it("emits slot_locked instead of wield_timeout when another ability holds a different slot", function()
			S.debug_enabled_result = true
			S.heuristic_result = true
			GrenadeFallback.try_queue(unit, S.blackboard)

			S.query_weapon_switch_lock = function()
				return true, "zealot_relic", "active", "slot_combat_ability"
			end

			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.try_queue(unit, S.blackboard)

			local blocked = find_events("blocked")
			assert.equals(1, #blocked)
			assert.equals("slot_locked", blocked[1].reason)
			assert.equals("wield", blocked[1].stage)
			assert.equals("zealot_relic", blocked[1].blocked_by)
			assert.equals("slot_combat_ability", blocked[1].held_slot)
			assert.equals(10.45, S.grenade_state_by_unit[unit].next_try_t)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.is_not_nil(find_debug_log("grenade blocked during wield by zealot_relic active"))
		end)

		it("emits blocked event on lost wield during aim", function()
			S.heuristic_result = true
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Wield succeeds
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Wield lost during aim
			S.wielded_slot = "slot_secondary"
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			local blocked = find_events("blocked")
			assert.equals(1, #blocked)
			assert.equals("lost_wield", blocked[1].reason)
			assert.equals("wait_aim", blocked[1].stage)
		end)

		it("emits blocked event and resets immediately when action_input_system disappears mid-sequence", function()
			S.debug_enabled_result = true
			S.heuristic_result = true
			GrenadeFallback.try_queue(unit, S.blackboard)

			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			_extensions[unit].action_input_system = nil
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			local blocked = find_events("blocked")
			assert.equals(1, #blocked)
			assert.equals("action_input_missing", blocked[1].reason)
			assert.equals("wait_aim", blocked[1].stage)
			assert.equals("aim_hold", blocked[1].input)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.is_truthy(find_debug_log("missing action_input_system for aim_hold"))
		end)

		it("emits blocked event on revalidation failure", function()
			S.heuristic_result = true
			S.heuristic_rule = "frag_horde"
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Wield succeeds
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Heuristic changes mind before aim fires
			S.heuristic_result = false
			S.heuristic_rule = "frag_horde_too_few"
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			local blocked = find_events("blocked")
			assert.equals(1, #blocked)
			assert.equals("revalidation", blocked[1].reason)
			assert.equals("frag_horde_too_few", blocked[1].rule)
		end)

		it("emits complete event for auto-fire template (zealot knives)", function()
			-- Override to zealot_throwing_knives
			GrenadeFallback.wire({
				build_context = function()
					return { num_nearby = 3, target_enemy = "enemy_1" }
				end,
				evaluate_grenade_heuristic = function()
					return S.heuristic_result, S.heuristic_rule
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "zealot_throwing_knives" }
				end,
				is_combat_ability_active = function()
					return false
				end,
				is_grenade_enabled = function()
					return true
				end,
			})

			S.heuristic_result = true
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Wield triggers auto-fire → wait_unwield
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Slot returns
			S.wielded_slot = "slot_secondary"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)

			local queued = find_events("queued")
			assert.equals(1, #queued)
			local complete = find_events("complete")
			assert.equals(1, #complete)
			assert.equals("slot_returned", complete[1].reason)
		end)
	end)
end)

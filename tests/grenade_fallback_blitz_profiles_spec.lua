local H = require("tests.grenade_fallback_helper")
local S = H.state
local test_helper = H.test_helper
local unit = H.unit
local mock_ability_extension = H.mock_ability_extension
local GrenadeFallback = H.GrenadeFallback
local find_debug_log = H.find_debug_log
local reset = H.reset
local advance_to_stage = H.advance_to_stage

setup(H.install_globals)
teardown(H.restore_globals)

describe("grenade_fallback", function()
	before_each(function()
		reset()
	end)

	describe("profile-driven blitz templates", function()
		it("treats number entries as default aim_hold/aim_released profile", function()
			-- Wire with shock_mine (number entry = same as standard grenades)
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_generic"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "adamant_shock_mine" }
				end,
			})
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("wield", S.recorded_inputs[1].input)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)
		end)

		it("ability-based blitz queues inputs on grenade_ability_action without wield", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_generic"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "adamant_whistle" }
				end,
			})

			-- Idle → queues aim_pressed on grenade_ability_action, goes to wait_throw (no wield)
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("aim_pressed", S.recorded_inputs[1].input)
			assert.equals("grenade_ability_action", S.recorded_inputs[1].component)

			-- wait_throw → queues aim_released on grenade_ability_action
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("aim_released", S.recorded_inputs[1].input)
			assert.equals("grenade_ability_action", S.recorded_inputs[1].component)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
		end)

		it("logs grenade ability component state when whistle activates", function()
			S.debug_enabled_result = true
			S.component_state_by_name.grenade_ability_action = {
				template_name = "adamant_whistle",
				current_action_name = "none",
			}

			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_generic"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "adamant_whistle" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)

			local log_entry = find_debug_log("ability blitz activated adamant_whistle")
			assert.truthy(log_entry)
			assert.truthy(string.find(log_entry.message, "template=adamant_whistle", 1, true))
			assert.truthy(string.find(log_entry.message, "action=none", 1, true))
		end)

		it("logs grenade ability component state when whistle times out", function()
			S.debug_enabled_result = true
			S.component_state_by_name.grenade_ability_action = {
				template_name = "adamant_whistle",
				current_action_name = "none",
			}

			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_generic"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "adamant_whistle" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)

			S.component_state_by_name.grenade_ability_action.current_action_name = "action_aim"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)

			S.mock_time = S.mock_time + 5.0
			GrenadeFallback.try_queue(unit, S.blackboard)

			local log_entry = find_debug_log("ability blitz complete (timeout")
			assert.truthy(log_entry)
			assert.truthy(string.find(log_entry.message, "template=adamant_whistle", 1, true))
			assert.truthy(string.find(log_entry.message, "action=action_aim", 1, true))
		end)

		it("skips aim/throw stages for auto-fire templates", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_generic"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "zealot_throwing_knives" }
				end,
			})

			-- Idle → wield
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)

			-- Wield confirmed → straight to wait_unwield (no wait_aim/wait_throw)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			S.recorded_inputs = {}
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
			assert.equals(0, #S.recorded_inputs) -- no aim/throw inputs queued
		end)

		it("completes auto-fire item templates on charge confirm without stable grenade slot", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_generic"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "zealot_throwing_knives" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)

			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.record_charge_event(unit, "zealot_throwing_knives", S.mock_time)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.05
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(0, #S.recorded_inputs)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.truthy(S.grenade_state_by_unit[unit].next_try_t)
		end)

		it("completes 1.13 quick-throw blitzes that consume a charge without leaving the current slot", function()
			-- broker_flash_grenade has no aim chain: since 1.13 the wield request itself fires
			-- grenade_ability_quick_flash_grenade from the current weapon
			-- (base_template_settings.lua:121, :223-253, :360).
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_generic"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "broker_flash_grenade" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)
			assert.is_nil(S.grenade_state_by_unit[unit].aim_input)

			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.record_charge_event(unit, "broker_flash_grenade", S.mock_time)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.05
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(0, #S.recorded_inputs)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.truthy(S.grenade_state_by_unit[unit].next_try_t)
		end)

		it("skips wait_throw when release_input is nil", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_generic"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "broker_missile_launcher" }
				end,
			})

			-- Idle → wield
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)

			-- Wield confirmed → wait_aim
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

			-- wait_aim → queues shoot_charge, skips to wait_unwield
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot_charge", S.recorded_inputs[1].input)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
		end)

		it("ability-based blitz completes on charge confirm without unwield", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_generic"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "adamant_whistle" }
				end,
			})

			-- Idle → aim_pressed → wait_throw
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)

			-- wait_throw → aim_released → wait_unwield
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			-- Simulate charge consumed
			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.record_charge_event(unit, "adamant_whistle", S.mock_time)

			-- Next tick: should complete without queueing unwield_to_previous
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.05
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(0, #S.recorded_inputs) -- no unwield queued
			assert.is_nil(S.grenade_state_by_unit[unit].stage) -- state reset
		end)

		describe("Skitarii blitz variants", function()
			local function wire_grenade(grenade_name, evaluate)
				GrenadeFallback.wire({
					build_context = function()
						return { target_enemy = "enemy_1", num_nearby = 3 }
					end,
					evaluate_grenade_heuristic = evaluate or function()
						return true, "test_rule"
					end,
					equipped_grenade_ability = function()
						return mock_ability_extension, { name = grenade_name }
					end,
				})
			end

			local function find_event(event_type, reason)
				for i = 1, #S.event_emissions do
					local ev = S.event_emissions[i]
					if ev.event == event_type and ev.reason == reason then
						return ev
					end
				end
				return nil
			end

			-- Both templates expose only aim_pressed and consume at start
			-- (cryptic_force_field.lua:8-36, cryptic_servo_skull_order_base.lua:10-38).
			for _, grenade_name in ipairs({ "cryptic_force_field", "cryptic_servo_skull_order_base" }) do
				it(grenade_name .. " queues one aim_pressed and completes on the charge without a release", function()
					wire_grenade(grenade_name)

					GrenadeFallback.try_queue(unit, S.blackboard)
					assert.equals(1, #S.recorded_inputs)
					assert.equals("grenade_ability_action", S.recorded_inputs[1].component)
					assert.equals("aim_pressed", S.recorded_inputs[1].input)
					assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
					assert.equals("slot_secondary", S.wielded_slot)

					S.mock_time = S.mock_time + 0.1
					GrenadeFallback.record_charge_event(unit, grenade_name, S.mock_time)
					S.mock_time = S.mock_time + 0.05
					GrenadeFallback.try_queue(unit, S.blackboard)

					assert.equals(1, #S.recorded_inputs)
					assert.is_nil(S.grenade_state_by_unit[unit].stage)
					assert.truthy(find_event("complete", "charge_confirmed"))
				end)
			end

			it("resets a one-press component blitz on timeout when no charge is spent", function()
				wire_grenade("cryptic_force_field")

				GrenadeFallback.try_queue(unit, S.blackboard)
				assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

				S.mock_time = S.mock_time + 1.0
				GrenadeFallback.try_queue(unit, S.blackboard)
				assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

				S.mock_time = S.mock_time + 2.5
				GrenadeFallback.try_queue(unit, S.blackboard)
				assert.equals(1, #S.recorded_inputs)
				assert.is_nil(S.grenade_state_by_unit[unit].stage)
				assert.truthy(find_event("blocked", "timeout"))
			end)

			it("throws arc_grenade with the standard aim_hold / aim_released chain", function()
				wire_grenade("arc_grenade")

				advance_to_stage("wait_unwield")

				local inputs = {}
				for i = 1, #S.recorded_inputs do
					inputs[i] = S.recorded_inputs[i].input
				end
				assert.same({ "wield", "aim_hold", "aim_released" }, inputs)
				assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
			end)

			for _, case in ipairs({
				{ name = "cryptic_servo_skull_order", rule = "cryptic_servo_skull_order_dedicated_path" },
				{
					name = "cryptic_servo_skull_order_base_inactive",
					rule = "cryptic_servo_skull_order_inactive_passive",
				},
			}) do
				it("holds " .. case.name .. " with an explicit rule instead of grenade_unsupported", function()
					S.debug_enabled_result = true
					local Heuristics = test_helper.load_split_heuristics()
					wire_grenade(case.name, Heuristics.evaluate_grenade_heuristic)

					GrenadeFallback.try_queue(unit, S.blackboard)

					assert.equals(0, #S.recorded_inputs)
					assert.is_nil(S.grenade_state_by_unit[unit].stage)
					assert.is_nil(find_debug_log("unsupported grenade template"))
					assert.truthy(find_debug_log("grenade held " .. case.name))
					assert.truthy(find_debug_log("rule=" .. case.rule))
				end)
			end
		end)

		it("waits out the Sisters banner wield before queueing place_aim_end from the blitz slot", function()
			-- dauntless_banner.lua:96-173: the 1.1 s wield chains place_aim_start into the aim
			-- dummy, and place_aim_end only chains from that dummy.
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "test_rule"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "dauntless_banner" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.05
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 1.1
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(0, #S.recorded_inputs, "place_aim_end while the wield still runs")

			S.mock_time = S.mock_time + 0.25
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("place_aim_end", S.recorded_inputs[1].input)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
		end)
	end)
end)

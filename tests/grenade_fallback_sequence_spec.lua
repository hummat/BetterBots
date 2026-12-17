local H = require("tests.grenade_fallback_helper")
local S = H.state
local test_helper = H.test_helper
local _extensions = H._extensions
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

	it("does nothing when grenade charges depleted", function()
		S.can_use_grenade = false
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("does nothing when grenade gating is disabled", function()
		S.grenades_enabled_result = false
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("logs the interaction guard on idle-path deferrals", function()
		S.debug_enabled_result = true
		S.blackboard.behavior = {
			current_interaction_unit = "med_station",
		}

		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(0, #S.recorded_inputs)
		assert.is_truthy(find_debug_log("grenade blocked: interacting with med_station"))
	end)

	it("does nothing when heuristic blocks", function()
		S.heuristic_result = false
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("emits grenade decision events when heuristic blocks", function()
		S.heuristic_result = false
		S.heuristic_rule = "grenade_smoke_hold"
		S.debug_enabled_result = true
		GrenadeFallback.wire({
			build_context = function()
				return {
					num_nearby = 6,
					challenge_rating_sum = 4.5,
					elite_count = 2,
					special_count = 1,
					monster_count = 0,
					target_enemy = "enemy_1",
					target_enemy_distance = 11,
					target_enemy_position = "target_pos",
					target_breed_name = "renegade_executor",
					peril_pct = 0,
					companion_unit = "dog_unit",
					companion_position = "dog_pos",
					companion_nearby_count = 4,
					companion_nearby_challenge = 2,
					companion_nearby_elite_special_count = 3,
					companion_nearby_monster_count = 1,
				}
			end,
			evaluate_grenade_heuristic = function()
				return S.heuristic_result, S.heuristic_rule
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "veteran_frag_grenade" }
			end,
			is_combat_ability_active = function()
				return S.combat_ability_active
			end,
			is_grenade_enabled = function()
				return S.grenades_enabled_result
			end,
			query_weapon_switch_lock = function(unit_arg)
				return S.query_weapon_switch_lock(unit_arg)
			end,
		})

		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(1, #S.event_decisions)
		assert.equals("slot1", S.event_decisions[1].bot)
		assert.equals("veteran_frag_grenade", S.event_decisions[1].ability)
		assert.equals("veteran_frag_grenade", S.event_decisions[1].template)
		assert.is_false(S.event_decisions[1].result)
		assert.equals("grenade", S.event_decisions[1].source)
		assert.equals("grenade_smoke_hold", S.event_decisions[1].rule)
		assert.truthy(find_debug_log("grenade held veteran_frag_grenade"))
		assert.truthy(find_debug_log("bot=slot1"))
		assert.truthy(find_debug_log("distance=11"))
		assert.truthy(find_debug_log("challenge=4.5"))
		assert.truthy(find_debug_log("elites=2"))
		assert.truthy(find_debug_log("specials=1"))
		assert.truthy(find_debug_log("monsters=0"))
		assert.truthy(find_debug_log("breed=renegade_executor"))
		assert.truthy(find_debug_log("companion=present"))
		assert.truthy(find_debug_log("companion_pos=present"))
		assert.truthy(find_debug_log("target_pos=present"))
		assert.truthy(find_debug_log("companion_nearby=4"))
		assert.truthy(find_debug_log("companion_challenge=2"))
		assert.truthy(find_debug_log("companion_priority=3"))
		assert.truthy(find_debug_log("companion_monsters=1"))
	end)

	it("logs whistle companion position holds with companion state", function()
		S.heuristic_result = false
		S.heuristic_rule = "grenade_whistle_block_companion_position_missing"
		S.debug_enabled_result = true
		GrenadeFallback.wire({
			build_context = function()
				return {
					num_nearby = 1,
					target_enemy = "enemy_1",
					target_enemy_position = "target_pos",
					companion_unit = "dog_unit",
				}
			end,
			evaluate_grenade_heuristic = function()
				return S.heuristic_result, S.heuristic_rule
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "adamant_whistle" }
			end,
			is_combat_ability_active = function()
				return S.combat_ability_active
			end,
			is_grenade_enabled = function()
				return S.grenades_enabled_result
			end,
			query_weapon_switch_lock = function(unit_arg)
				return S.query_weapon_switch_lock(unit_arg)
			end,
		})

		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.truthy(find_debug_log("grenade held adamant_whistle"))
		assert.truthy(find_debug_log("bot=slot1"))
		assert.truthy(find_debug_log("rule=grenade_whistle_block_companion_position_missing"))
		assert.truthy(find_debug_log("companion=present"))
		assert.truthy(find_debug_log("companion_pos=missing"))
		assert.truthy(find_debug_log("target_pos=present"))
	end)

	it("logs non-explosive reuse pacing holds with the blocking rule", function()
		S.heuristic_result = false
		S.heuristic_rule = "grenade_fire_block_recent_use"
		S.debug_enabled_result = true
		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 6, target_enemy = "enemy_1" }
			end,
			evaluate_grenade_heuristic = function()
				return S.heuristic_result, S.heuristic_rule
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "zealot_fire_grenade" }
			end,
			is_combat_ability_active = function()
				return S.combat_ability_active
			end,
			is_grenade_enabled = function()
				return S.grenades_enabled_result
			end,
			query_weapon_switch_lock = function(unit_arg)
				return S.query_weapon_switch_lock(unit_arg)
			end,
		})

		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(0, #S.recorded_inputs)
		assert.truthy(find_debug_log("grenade held zealot_fire_grenade"))
		assert.truthy(find_debug_log("rule=grenade_fire_block_recent_use"))
	end)

	it("queues the grenade slot switch through the shared wield input when idle and heuristic passes", function()
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(1, #S.recorded_inputs)
		assert.equals("weapon_action", S.recorded_inputs[1].component)
		assert.equals("wield", S.recorded_inputs[1].input)
		assert.equals("grenade_ability_pressed", S.recorded_inputs[1].extra)
		local state = S.grenade_state_by_unit[unit]
		assert.equals("wield", state.stage)
	end)

	it("does not start an aimed grenade sequence when the target has no line of sight", function()
		S.debug_enabled_result = true
		_extensions.enemy_1 = {
			perception_system = test_helper.make_minion_perception_extension({
				has_line_of_sight_fn = function(_self, candidate_unit)
					return candidate_unit ~= unit
				end,
			}),
			unit_data_system = test_helper.make_minion_unit_data_extension({
				name = "renegade_rifleman",
			}),
		}

		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(0, #S.recorded_inputs)
		assert.is_nil(S.grenade_state_by_unit[unit].stage)
		assert.truthy(find_debug_log("grenade aim unavailable for veteran_frag_grenade (no_los)"))
		assert.truthy(find_debug_log("target=enemy_1"))
		assert.truthy(find_debug_log("target_alive=alive"))
		assert.truthy(find_debug_log("target_breed=renegade_rifleman"))
	end)

	it("does not throw Zealot knives from the wield when the target has no line of sight", function()
		S.debug_enabled_result = true
		_extensions.enemy_1 = {
			perception_system = test_helper.make_minion_perception_extension({
				has_line_of_sight_fn = function(_self, candidate_unit)
					return candidate_unit ~= unit
				end,
			}),
		}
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

		assert.equals(0, #S.recorded_inputs)
		assert.is_nil(S.grenade_state_by_unit[unit].stage)
		assert.truthy(find_debug_log("grenade aim unavailable for zealot_throwing_knives (no_los)"))
	end)

	it("waits the idle decision interval before re-planning a throw blocked by line of sight", function()
		_extensions.enemy_1 = {
			perception_system = test_helper.make_minion_perception_extension({
				has_line_of_sight_fn = function(_self, candidate_unit)
					return candidate_unit ~= unit
				end,
			}),
		}

		GrenadeFallback.try_queue(unit, S.blackboard)
		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(1, S.heuristic_calls, "a throw blocked by line of sight must not re-plan every frame")

		S.mock_time = S.mock_time + 0.15
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(2, S.heuristic_calls)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("marks the grenade sequence active before queueing grenade_ability", function()
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("wield", S.recorded_inputs[1].stage_at_queue)
	end)

	it("defers item grenade activation while the bot is unarmed", function()
		S.wielded_slot = "slot_unarmed"
		S.component_state_by_name.weapon_action.template_name = "unarmed"
		S.debug_enabled_result = true

		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(0, #S.recorded_inputs)
		assert.is_nil(S.grenade_state_by_unit[unit].stage)
		assert.truthy(find_debug_log("grenade deferred while unarmed"))
	end)

	it("retries item grenade activation after leaving unarmed", function()
		S.wielded_slot = "slot_unarmed"
		S.component_state_by_name.weapon_action.template_name = "unarmed"

		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(0, #S.recorded_inputs)
		assert.is_nil(S.grenade_state_by_unit[unit].stage)

		S.wielded_slot = "slot_secondary"
		S.component_state_by_name.weapon_action.template_name = "autogun_p1_m1"
		S.mock_time = S.mock_time + 0.1
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(1, #S.recorded_inputs)
		assert.equals("weapon_action", S.recorded_inputs[1].component)
		assert.equals("wield", S.recorded_inputs[1].input)
		assert.equals("wield", S.grenade_state_by_unit[unit].stage)
	end)

	it("emits grenade decision events when heuristic passes", function()
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(1, #S.event_decisions)
		assert.equals("slot1", S.event_decisions[1].bot)
		assert.is_true(S.event_decisions[1].result)
		assert.equals("grenade_generic", S.event_decisions[1].rule)
		assert.equals("grenade", S.event_decisions[1].source)
	end)

	it("waits in wield stage until slot changes", function()
		advance_to_stage("wield")
		assert.equals("wield", S.grenade_state_by_unit[unit].stage)

		-- Still on secondary slot — should remain in wield
		S.recorded_inputs = {}
		S.mock_time = 10.5
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals("wield", S.grenade_state_by_unit[unit].stage)
		assert.equals(0, #S.recorded_inputs)

		-- Slot changes to grenade — should transition to wait_aim
		S.wielded_slot = "slot_grenade_ability"
		S.mock_time = 11.0
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)
	end)

	it("times out wield stage and retries", function()
		advance_to_stage("wield")

		S.mock_time = 13.0
		S.recorded_inputs = {}
		GrenadeFallback.try_queue(unit, S.blackboard)

		local state = S.grenade_state_by_unit[unit]
		assert.is_nil(state.stage)
		assert.truthy(state.next_try_t)
		assert.truthy(state.next_try_t > S.mock_time)
	end)

	it("queues aim_hold in wait_aim stage", function()
		advance_to_stage("wait_aim")
		assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 1.0
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(1, #S.recorded_inputs)
		assert.equals("weapon_action", S.recorded_inputs[1].component)
		assert.equals("aim_hold", S.recorded_inputs[1].input)
		assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)
	end)

	it("aborts an aimed grenade sequence when line of sight is lost before aim_hold", function()
		S.debug_enabled_result = true
		advance_to_stage("wait_aim")
		_extensions.enemy_1 = {
			perception_system = test_helper.make_minion_perception_extension({
				has_line_of_sight_fn = function(_self, candidate_unit)
					return candidate_unit ~= unit
				end,
			}),
		}

		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 1.0
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(0, #S.recorded_inputs)
		assert.is_nil(S.grenade_state_by_unit[unit].stage)
		assert.truthy(find_debug_log("grenade aim unavailable for veteran_frag_grenade (no_los)"))
	end)

	it("queues aim_released in wait_throw stage", function()
		advance_to_stage("wait_throw")
		assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)

		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 1.0
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(1, #S.recorded_inputs)
		assert.equals("weapon_action", S.recorded_inputs[1].component)
		assert.equals("aim_released", S.recorded_inputs[1].input)
		assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
	end)

	it("logs grenade release target context once per actual throw", function()
		S.debug_enabled_result = true
		advance_to_stage("wait_throw")
		S.recorded_inputs = {}

		S.mock_time = S.mock_time + 1.0
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.truthy(find_debug_log("grenade releasing toward enemy_1"))
	end)

	it("completes when slot leaves grenade in wait_unwield", function()
		advance_to_stage("wait_unwield")
		assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

		S.wielded_slot = "slot_secondary"
		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 1.0
		GrenadeFallback.try_queue(unit, S.blackboard)

		local state = S.grenade_state_by_unit[unit]
		assert.is_nil(state.stage)
		assert.truthy(state.next_try_t)
		assert.truthy(state.next_try_t > S.mock_time)
	end)

	it("forces unwield on timeout in wait_unwield", function()
		advance_to_stage("wait_unwield")
		assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 5.0
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(1, #S.recorded_inputs)
		assert.equals("weapon_action", S.recorded_inputs[1].component)
		assert.equals("unwield_to_previous", S.recorded_inputs[1].input)
		local state = S.grenade_state_by_unit[unit]
		assert.is_nil(state.stage)
	end)

	it("queues explicit unwield after grenade charge confirmation", function()
		advance_to_stage("wait_unwield")
		assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

		S.mock_time = S.mock_time + 0.1
		S.last_grenade_charge_event_by_unit[unit] = {
			grenade_name = "veteran_frag_grenade",
			fixed_t = S.mock_time,
		}

		S.recorded_inputs = {}
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(1, #S.recorded_inputs)
		assert.equals("weapon_action", S.recorded_inputs[1].component)
		assert.equals("unwield_to_previous", S.recorded_inputs[1].input)
		assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
	end)

	it("ignores stale grenade charge events from before the current throw", function()
		advance_to_stage("wait_unwield")
		assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

		S.last_grenade_charge_event_by_unit[unit] = {
			grenade_name = "veteran_frag_grenade",
			fixed_t = S.mock_time - 1.0,
		}

		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 0.1
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals(0, #S.recorded_inputs)
		assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
	end)

	it("respects retry cooldown between throws", function()
		-- Complete a throw cycle
		advance_to_stage("wait_unwield")
		S.wielded_slot = "slot_secondary"
		S.mock_time = S.mock_time + 1.0
		GrenadeFallback.try_queue(unit, S.blackboard)

		local state = S.grenade_state_by_unit[unit]
		assert.is_nil(state.stage)
		assert.truthy(state.next_try_t)

		-- Try again within cooldown
		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("resets when wield lost during wait_aim", function()
		advance_to_stage("wait_aim")
		assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

		-- Slot changes away (e.g., stagger forced weapon switch)
		S.wielded_slot = "slot_secondary"
		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 0.1
		GrenadeFallback.try_queue(unit, S.blackboard)

		local state = S.grenade_state_by_unit[unit]
		assert.is_nil(state.stage)
		assert.truthy(state.next_try_t)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("drives bot aim toward the current target while waiting to throw", function()
		advance_to_stage("wait_aim")
		S.aim_calls = {}

		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("set_aiming", S.aim_calls[1].method)
		assert.is_true(S.aim_calls[1].aiming)
		assert.is_false(S.aim_calls[1].soft)
		assert.is_false(S.aim_calls[1].use_rotation)
		assert.equals("set_aim_position", S.aim_calls[2].method)
		assert.same(POSITION_LOOKUP.enemy_1, S.aim_calls[2].position)
	end)
end)

local H = require("tests.grenade_fallback_helper")
local S = H.state
local test_helper = H.test_helper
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

	describe("profile-driven blitz templates", function()
		it("uses fast Assail throws for ranged pressure trash", function()
			S.debug_enabled_result = true
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3, target_enemy_distance = 12, ranged_count = 2 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_ranged_pressure"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)

			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot", S.recorded_inputs[1].input)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
			assert.truthy(find_debug_log("grenade queued shoot for psyker_throwing_knives"))
		end)

		it("supports Assail as a rapid close-range burst to depletion under crowd pressure", function()
			S.remaining_grenade_charges = 5
			S.debug_enabled_result = true
			GrenadeFallback.wire({
				build_context = function()
					return {
						target_enemy = "enemy_1",
						num_nearby = 5,
						challenge_rating_sum = 2.5,
						target_enemy_distance = 4,
						peril_pct = 0.2,
					}
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_crowd_soften"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)

			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot", S.recorded_inputs[1].input)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)
			assert.truthy(find_debug_log("grenade queued shoot for psyker_throwing_knives"))

			S.remaining_grenade_charges = 4
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot", S.recorded_inputs[1].input)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			S.remaining_grenade_charges = 3
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.9
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot", S.recorded_inputs[1].input)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			S.remaining_grenade_charges = 2
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot", S.recorded_inputs[1].input)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			S.remaining_grenade_charges = 1
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.9
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot", S.recorded_inputs[1].input)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
		end)

		it("refuses to start an Assail crowd burst when the remaining shard count is unavailable", function()
			S.remaining_grenade_charges = nil
			S.debug_enabled_result = true
			GrenadeFallback.wire({
				build_context = function()
					return {
						target_enemy = "enemy_1",
						num_nearby = 5,
						challenge_rating_sum = 2.5,
						target_enemy_distance = 4,
					}
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_crowd_soften"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.equals(0, #S.recorded_inputs)
			assert.truthy(find_debug_log("grenade burst unavailable for psyker_throwing_knives"))
		end)

		it("fails closed when the live grenade charge query throws during Assail crowd soften", function()
			S.debug_enabled_result = true
			local broken_ability_extension = {
				can_use_ability = function(_self, ability_name)
					return ability_name == "grenade_ability"
				end,
				remaining_ability_charges = function()
					error("boom")
				end,
			}

			GrenadeFallback.wire({
				build_context = function()
					return {
						target_enemy = "enemy_1",
						num_nearby = 5,
						challenge_rating_sum = 2.5,
						target_enemy_distance = 4,
					}
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_crowd_soften"
				end,
				equipped_grenade_ability = function()
					return broken_ability_extension, { name = "psyker_throwing_knives" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.equals(0, #S.recorded_inputs)
			assert.truthy(find_debug_log("grenade charge query failed for psyker_throwing_knives"))
			assert.truthy(find_debug_log("grenade burst unavailable for psyker_throwing_knives"))
		end)

		it("uses the configured warp peril threshold to stop an Assail crowd burst mid-sequence", function()
			S.remaining_grenade_charges = 5
			S.debug_enabled_result = true
			S.warp_weapon_peril_threshold = 0.95
			local current_context = {
				target_enemy = "enemy_1",
				num_nearby = 5,
				challenge_rating_sum = 2.5,
				target_enemy_distance = 4,
				peril_pct = 0.2,
			}
			GrenadeFallback.wire({
				build_context = function()
					return current_context
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_crowd_soften"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			current_context.peril_pct = 0.9
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot", S.recorded_inputs[1].input)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)
			assert.is_nil(find_debug_log("grenade followup stopped at peril for psyker_throwing_knives"))

			current_context.peril_pct = 0.95
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.9
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(0, #S.recorded_inputs)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
			assert.truthy(find_debug_log("grenade followup stopped at peril for psyker_throwing_knives"))
		end)

		it("stops an Assail crowd burst when the peril reading disappears mid-sequence", function()
			S.remaining_grenade_charges = 5
			S.debug_enabled_result = true
			S.warp_weapon_peril_threshold = 0.95
			local current_context = {
				target_enemy = "enemy_1",
				num_nearby = 5,
				challenge_rating_sum = 2.5,
				target_enemy_distance = 4,
				peril_pct = 0.2,
			}
			GrenadeFallback.wire({
				build_context = function()
					return current_context
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_crowd_soften"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			current_context.peril_pct = nil
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(0, #S.recorded_inputs)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
			assert.truthy(find_debug_log("grenade followup stopped at peril guard for psyker_throwing_knives"))
		end)

		it("aims Assail at specials even inside the old long-range cutoff", function()
			GrenadeFallback.wire({
				build_context = function()
					return {
						target_enemy = "enemy_1",
						num_nearby = 2,
						target_enemy_distance = 6,
						target_is_special = true,
					}
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_priority_target"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)

			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("zoom", S.recorded_inputs[1].input)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.6
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("zoom_shoot", S.recorded_inputs[1].input)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
		end)

		it("normalizes Assail to the precision-priority target before evaluating", function()
			local seen_context
			local BotTargeting = dofile("scripts/mods/BetterBots/bot_targeting.lua")
			local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
			local Heuristics = test_helper.load_split_heuristics({
				combat_ability_identity = CombatAbilityIdentity,
				decision_context_cache = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = "super_armor",
			})
			_extensions.enemy_1 = {
				unit_data_system = test_helper.make_minion_unit_data_extension({
					name = "chaos_poxwalker",
					tags = {},
					game_object_type = "minion",
				}),
			}
			_extensions.priority_enemy = {
				unit_data_system = test_helper.make_minion_unit_data_extension({
					name = "chaos_traitor_gunner",
					tags = { special = true },
					ranged = true,
					game_object_type = "minion_ranged",
				}),
			}
			_G.POSITION_LOOKUP.priority_enemy = { x = 14, y = 0, z = 0 }

			GrenadeFallback.wire({
				build_context = function()
					return {
						num_nearby = 3,
						target_enemy = "enemy_1",
						target_enemy_distance = 4,
						priority_target_enemy = "priority_enemy",
					}
				end,
				evaluate_grenade_heuristic = function(_, context)
					seen_context = context
					return true, "grenade_assail_priority_target"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
				is_combat_ability_active = function()
					return false
				end,
				is_grenade_enabled = function()
					return true
				end,
				bot_targeting = BotTargeting,
				normalize_grenade_context = Heuristics.normalize_grenade_context,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals("priority_enemy", seen_context.target_enemy)
			assert.equals(14, seen_context.target_enemy_distance)
			assert.is_true(seen_context.target_is_special)
			assert.equals("zoom", S.grenade_state_by_unit[unit].aim_input)
		end)

		it("does not queue invalid unwield_to_previous cleanup for Assail", function()
			GrenadeFallback.wire({
				build_context = function()
					return {
						target_enemy = "enemy_1",
						num_nearby = 3,
						target_enemy_distance = 10,
						target_is_special = true,
					}
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_priority_target"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
				is_combat_ability_active = function()
					return false
				end,
				is_grenade_enabled = function()
					return true
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.6
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			GrenadeFallback.record_charge_event(unit, "psyker_throwing_knives", S.mock_time + 0.1)
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(0, #S.recorded_inputs)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
		end)

		it("does not reset Assail state on action_rapid_zoomed confirmation alone", function()
			S.debug_enabled_result = true
			GrenadeFallback.wire({
				build_context = function()
					return {
						target_enemy = "enemy_1",
						num_nearby = 3,
						target_enemy_distance = 10,
						target_is_special = true,
					}
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_priority_target"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
				is_combat_ability_active = function()
					return false
				end,
				is_grenade_enabled = function()
					return true
				end,
			})

			-- Advance aimed Assail to wait_unwield: wield → wait_aim → zoom → zoom_shoot
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.6
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			-- Simulate the engine entering action_rapid_zoomed (knife throw animation)
			-- but NO charge consumption yet
			S.component_state_by_name.weapon_action = {
				current_action_name = "action_rapid_zoomed",
			}

			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.try_queue(unit, S.blackboard)

			-- Bug: previously this would reset state, letting the BT switch to staff
			-- before the knife charge was consumed.
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
		end)

		it("holds Assail wield lock until charge consumption even with action confirmation", function()
			S.debug_enabled_result = true
			GrenadeFallback.wire({
				build_context = function()
					return {
						target_enemy = "enemy_1",
						num_nearby = 3,
						target_enemy_distance = 10,
						target_is_special = true,
					}
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_priority_target"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
				is_combat_ability_active = function()
					return false
				end,
				is_grenade_enabled = function()
					return true
				end,
			})

			-- Advance aimed Assail to wait_unwield
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.6
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			-- action_rapid_zoomed fires but no charge yet — lock must hold
			S.component_state_by_name.weapon_action = {
				current_action_name = "action_rapid_zoomed",
			}
			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.is_true(GrenadeFallback.should_block_wield_input(unit))
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			-- Now charge is consumed — state should reset
			GrenadeFallback.record_charge_event(unit, "psyker_throwing_knives", S.mock_time + 0.15)
			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
		end)

		it("releases Assail wield lock on timeout when charge event never arrives", function()
			GrenadeFallback.wire({
				build_context = function()
					return {
						target_enemy = "enemy_1",
						num_nearby = 3,
						target_enemy_distance = 10,
						target_is_special = true,
					}
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_priority_target"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_throwing_knives" }
				end,
				is_combat_ability_active = function()
					return false
				end,
				is_grenade_enabled = function()
					return true
				end,
			})

			-- Advance aimed Assail to wait_unwield
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.6
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			-- No charge event — wield lock must hold
			assert.is_true(GrenadeFallback.should_block_wield_input(unit))

			-- Advance past UNWIELD_TIMEOUT_S (3.0s) — timeout must release everything
			S.mock_time = S.mock_time + 3.1
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.is_false(GrenadeFallback.should_block_wield_input(unit))
		end)

		it("supports Chain Lightning charged crowd-control sequence", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 5 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_chain_lightning_crowd"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_chain_lightning" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)

			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("charge_heavy", S.recorded_inputs[1].input)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot_heavy_hold", S.recorded_inputs[1].input)
			assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shoot_heavy_hold_release", S.recorded_inputs[1].input)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
		end)

		it("does not queue invalid unwield_to_previous cleanup for Chain Lightning", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 4, peril_pct = 0.2 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_chain_lightning_crowd"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_chain_lightning" }
				end,
				is_combat_ability_active = function()
					return false
				end,
				is_grenade_enabled = function()
					return true
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 3.1
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(0, #S.recorded_inputs)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.same({}, S.recorded_casts, "a timeout is no cast")
		end)

		it("completes Chain Lightning cleanup immediately on charged action confirmation", function()
			S.debug_enabled_result = true
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 4, peril_pct = 0.2 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_chain_lightning_crowd"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_chain_lightning" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			S.component_state_by_name.weapon_action = {
				current_action_name = "action_spread_charged",
			}

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(0, #S.recorded_inputs)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.truthy(find_debug_log("grenade external action confirmed for psyker_chain_lightning"))
			assert.truthy(find_debug_log("grenade released cleanup lock without explicit unwield (action confirmed)"))
			assert.same({ { unit = unit, kind = "grenade" } }, S.recorded_casts, "the confirmed cast counts as spent")
		end)

		it("completes Chain Lightning cleanup when the engine unwields away from grenade slot", function()
			S.debug_enabled_result = true
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 4, peril_pct = 0.2 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_chain_lightning_crowd"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_chain_lightning" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			S.wielded_slot = "slot_secondary"
			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(0, #S.recorded_inputs)
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.truthy(find_debug_log("grenade released cleanup lock without explicit unwield (slot changed)"))
			assert.same({}, S.recorded_casts, "no charged action was seen, so no cast counts")
		end)

		it("counts a Chain Lightning cast the engine finished before the release was checked", function()
			S.debug_enabled_result = true
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 4, peril_pct = 0.2 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_chain_lightning_crowd"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_chain_lightning" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)

			-- The charged action runs during the hold (2026-12-12 tower run: three of seven
			-- casts had ended and switched back by the first wait_unwield tick).
			S.component_state_by_name.weapon_action = { current_action_name = "action_spread_charged" }
			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.component_state_by_name.weapon_action = { current_action_name = "action_wield" }
			S.mock_time = S.mock_time + 0.9
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			S.wielded_slot = "slot_secondary"
			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.truthy(find_debug_log("grenade external action confirmed for psyker_chain_lightning"))
			assert.same({ { unit = unit, kind = "grenade" } }, S.recorded_casts, "the cast seen during the hold counts")
		end)

		it("supports Smite sticky-charge startup", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 1 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_smite_priority"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_smite" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wield", S.grenade_state_by_unit[unit].stage)

			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("charge_power_sticky", S.recorded_inputs[1].input)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)
		end)

		it("queues explicit Smite use_power after sticky charge", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 1, peril_pct = 0.1 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_smite_priority_target"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_smite" }
				end,
			})

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"

			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("charge_power_sticky", S.recorded_inputs[1].input)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			S.recorded_inputs = {}
			S.mock_time = S.mock_time + 2.1
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("use_power", S.recorded_inputs[1].input)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
		end)

		it("holds the behavior tree's weapon switch after use_power until the Smite cast starts", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 1, peril_pct = 0.1 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_smite_priority_target"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_smite" }
				end,
			})

			local function queue_use_power()
				GrenadeFallback.try_queue(unit, S.blackboard)
				S.wielded_slot = "slot_grenade_ability"
				S.mock_time = S.mock_time + 0.5
				GrenadeFallback.try_queue(unit, S.blackboard)
				S.mock_time = S.mock_time + 0.5
				GrenadeFallback.try_queue(unit, S.blackboard)
				S.mock_time = S.mock_time + 2.1
				GrenadeFallback.try_queue(unit, S.blackboard)
				assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
			end

			queue_use_power()
			-- A wield queued now would clear use_power from the input queue.
			assert.is_true(GrenadeFallback.should_block_wield_input(unit, "wield_1"), "switch held before the cast")

			S.component_state_by_name.weapon_action = { current_action_name = "action_use_power" }
			S.mock_time = S.mock_time + 0.03
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.is_false(GrenadeFallback.should_block_wield_input(unit, "wield_1"), "switch free once cast")
			assert.same({ { unit = unit, kind = "grenade" } }, S.recorded_casts)

			-- A cast that never starts frees the switch after the hold, not the 3 s deadline.
			S.component_state_by_name.weapon_action = { current_action_name = "none" }
			S.mock_time = S.mock_time + 3
			queue_use_power()
			S.mock_time = S.mock_time + 0.6
			assert.is_false(GrenadeFallback.should_block_wield_input(unit, "wield_1"), "switch freed after the hold")
		end)
	end)
end)

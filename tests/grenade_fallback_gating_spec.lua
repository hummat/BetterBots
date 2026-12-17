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
local perf_tags = H.perf_tags

setup(H.install_globals)
teardown(H.restore_globals)

describe("grenade_fallback", function()
	it("test helper exposes engine-accurate player/minion extension builders", function()
		local player_ext = test_helper.make_player_unit_data_extension({
			locomotion = { velocity_current = { x = 1, y = 2, z = 3 } },
		})
		local minion_ext = test_helper.make_minion_unit_data_extension({
			name = "chaos_poxwalker",
			tags = {},
		})
		local minion_locomotion = test_helper.make_minion_locomotion_extension({ x = 4, y = 5, z = 6 })

		assert.is_function(player_ext.read_component)
		assert.is_nil(player_ext.breed)
		assert.is_function(minion_ext.breed)
		assert.is_nil(minion_ext.read_component)
		assert.is_function(minion_locomotion.current_velocity)
	end)

	before_each(function()
		reset()
	end)

	describe("perf breakdowns", function()
		it("throttles repeated idle heuristic misses without delaying the retry window", function()
			S.heuristic_result = false

			GrenadeFallback.try_queue(unit, S.blackboard)
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(1, S.build_context_calls)
			assert.equals(1, S.heuristic_calls)
			assert.equals(1, #S.event_decisions)

			S.mock_time = S.mock_time + 0.2
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals(2, S.build_context_calls)
			assert.equals(2, S.heuristic_calls)
			assert.equals(2, #S.event_decisions)
		end)

		it("records idle-path profile resolution and launch buckets", function()
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.same({
				"grenade_fallback.build_context:false",
				"grenade_fallback.heuristic:false",
				"grenade_fallback.profile_resolution:false",
				"grenade_fallback.launch:false",
			}, perf_tags())
		end)

		it("records a stage-machine bucket while advancing an active sequence", function()
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.perf_calls = {}

			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.same({
				"grenade_fallback.stage_machine:false",
			}, perf_tags())
		end)

		it("defers new grenade sequences while a non-grenade weapon charge is active", function()
			S.debug_enabled_result = true
			S.component_state_by_name.weapon_action = {
				template_name = "forcestaff_p1_m1",
				current_action_name = "action_charge",
			}
			GrenadeFallback.wire({
				build_context = function()
					return {
						target_enemy = "enemy_1",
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

			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.equals(0, #S.recorded_inputs)
			assert.truthy(find_debug_log("grenade deferred during active weapon charge"))
		end)

		-- #38 vent cut: queueing the grenade wield during action_vent cancelled the
		-- vent through its wield chain, and the BT re-queued reload every frame.
		local function wire_chain_lightning_crowd()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", target_enemy_distance = 6, num_nearby = 4, peril_pct = 0.7 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "testing_profile_crowd"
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
		end

		it("defers a blitz while the staff vent action runs", function()
			S.debug_enabled_result = true
			S.component_state_by_name.weapon_action = {
				template_name = "forcestaff_p1_m1",
				current_action_name = "action_vent",
			}
			S.component_state_by_name.warp_charge = { current_percentage = 0.7 }
			wire_chain_lightning_crowd()

			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.equals(0, #S.recorded_inputs)
			assert.truthy(find_debug_log("grenade deferred during active vent"))
		end)

		it("starts the blitz once the vent action has ended", function()
			S.debug_enabled_result = true
			S.component_state_by_name.weapon_action = {
				template_name = "forcestaff_p1_m1",
				current_action_name = "none",
			}
			wire_chain_lightning_crowd()

			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals("wield", S.grenade_state_by_unit[unit].stage)
			assert.is_nil(find_debug_log("grenade deferred during active vent"))
		end)
	end)

	describe("should_block_wield_input", function()
		it("does not block outside an active grenade sequence", function()
			assert.is_false(GrenadeFallback.should_block_wield_input(unit))
		end)

		it("blocks in wield stage", function()
			advance_to_stage("wield")
			assert.is_true(GrenadeFallback.should_block_wield_input(unit))
		end)

		it("blocks in wait_unwield so BT cannot abort the throw mid-air", function()
			advance_to_stage("wait_unwield")
			assert.is_true(GrenadeFallback.should_block_wield_input(unit))
		end)

		it("does not block wield cleanup for chain lightning in wait_unwield", function()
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
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)
			assert.is_false(GrenadeFallback.should_block_wield_input(unit))
		end)
	end)

	describe("should_lock_weapon_switch", function()
		it("does not lock outside an active grenade sequence", function()
			local should_lock = GrenadeFallback.should_lock_weapon_switch(unit)
			assert.is_false(should_lock)
		end)

		it("locks weapon switches to keep grenade slot during active sequence", function()
			advance_to_stage("wait_aim")
			local should_lock, grenade_name, reason, slot_to_keep = GrenadeFallback.should_lock_weapon_switch(unit)
			assert.is_true(should_lock)
			assert.equals("veteran_frag_grenade", grenade_name)
			assert.equals("sequence", reason)
			assert.equals("slot_grenade_ability", slot_to_keep)
		end)

		it("does not lock after grenade slot is already lost", function()
			advance_to_stage("wait_aim")
			S.wielded_slot = "slot_secondary"
			local should_lock = GrenadeFallback.should_lock_weapon_switch(unit)
			assert.is_false(should_lock)
		end)

		it("does not lock in wait_unwield so post-throw auto-chain can proceed", function()
			advance_to_stage("wait_unwield")
			local should_lock = GrenadeFallback.should_lock_weapon_switch(unit)
			assert.is_false(should_lock)
		end)

		-- Interaction entry wields slot_unarmed for most templates, but
		-- setup_decoding, scanning, servo_skull_activator, and
		-- setup_breach_charge wield slot_device instead. Redirecting either back
		-- to the grenade slot leaves the interaction animation events running
		-- against the grenade state machine, which crashes the engine.
		it("does not lock while an interaction is pending or active", function()
			advance_to_stage("wait_aim")
			S.component_state_by_name.interaction = { target_unit = "door_1" }
			S.debug_enabled_result = true
			local should_lock = GrenadeFallback.should_lock_weapon_switch(unit)
			assert.is_false(should_lock)
			local log = find_debug_log("released grenade weapon lock for interaction")
			assert.is_not_nil(log)
			assert.equals("grenade_interaction_unlock:" .. tostring(unit), log.key)

			GrenadeFallback.should_lock_weapon_switch(unit)
			assert.equals(1, #S.debug_logs)

			S.component_state_by_name.interaction.target_unit = "door_2"
			GrenadeFallback.should_lock_weapon_switch(unit)
			assert.equals(2, #S.debug_logs)
		end)

		it("locks again once the interaction target clears", function()
			advance_to_stage("wait_aim")
			S.component_state_by_name.interaction = { target_unit = "door_1" }
			assert.is_false(GrenadeFallback.should_lock_weapon_switch(unit))
			S.component_state_by_name.interaction = { target_unit = nil }
			assert.is_true(GrenadeFallback.should_lock_weapon_switch(unit))
		end)
	end)

	describe("should_block_weapon_action_input", function()
		it("does not block outside an active grenade sequence", function()
			assert.is_false(GrenadeFallback.should_block_weapon_action_input(unit, "charge_release"))
		end)

		it("blocks foreign weapon actions during item-based grenade wield stage", function()
			advance_to_stage("wield")

			assert.is_true(GrenadeFallback.should_block_weapon_action_input(unit, "zoom"))
			assert.is_false(GrenadeFallback.should_block_weapon_action_input(unit, "wield"))
		end)

		it("blocks foreign weapon actions during Assail cleanup", function()
			GrenadeFallback.wire({
				build_context = function()
					return { target_enemy = "enemy_1", num_nearby = 3, ranged_count = 2, target_enemy_distance = 10 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_ranged_pressure"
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
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.6
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

			assert.is_true(GrenadeFallback.should_block_weapon_action_input(unit, "charge_release"))
			assert.is_false(GrenadeFallback.should_block_weapon_action_input(unit, "wield"))
		end)

		it("aborts instead of throwing blind when bot aim cannot be established", function()
			S.debug_enabled_result = true
			_extensions[unit].input_system = nil

			GrenadeFallback.try_queue(unit, S.blackboard)
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.is_truthy(find_debug_log("grenade aim unavailable for veteran_frag_grenade"))
			assert.equals(1, #S.recorded_inputs)
			assert.equals("wield", S.recorded_inputs[1].input)
		end)

		it("never enters state machine when no target_enemy is available", function()
			S.debug_enabled_result = true
			GrenadeFallback.wire({
				build_context = function()
					-- ranged_count triggers the heuristic, but no target_enemy
					return { num_nearby = 3, ranged_count = 2, target_enemy_distance = 12 }
				end,
				evaluate_grenade_heuristic = function()
					return true, "grenade_assail_ranged_pressure"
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

			-- Should never have entered the state machine — no wield queued
			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.equals(0, #S.recorded_inputs)
		end)

		it("normalizes priority-only targets before evaluating and selecting Assail profile", function()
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
					name = "chaos_traitor_gunner",
					tags = { special = true },
					ranged = true,
					game_object_type = "minion_ranged",
				}),
			}

			GrenadeFallback.wire({
				build_context = function()
					return {
						num_nearby = 1,
						target_enemy = nil,
						target_enemy_distance = nil,
						priority_target_enemy = "enemy_1",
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

			assert.equals("enemy_1", seen_context.target_enemy)
			assert.equals(10, seen_context.target_enemy_distance)
			assert.equals("ranged", seen_context.target_enemy_type)
			assert.is_true(seen_context.target_is_elite_special)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("weapon_action", S.recorded_inputs[1].component)
			assert.equals("wield", S.recorded_inputs[1].input)
			assert.equals("zoom", S.grenade_state_by_unit[unit].aim_input)
		end)

		it("normalizes Smite to the precision-priority target before evaluating", function()
			local seen_context
			local BotTargeting = dofile("scripts/mods/BetterBots/bot_targeting.lua")
			local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
			local Heuristics = test_helper.load_split_heuristics({
				combat_ability_identity = CombatAbilityIdentity,
				decision_context_cache = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = "super_armor",
			})
			_extensions.priority_enemy = {
				unit_data_system = test_helper.make_minion_unit_data_extension({
					name = "chaos_ogryn_bulwark",
					tags = { elite = true },
					game_object_type = "minion",
					hit_zone_armor_override = {
						center_mass = "super_armor",
					},
				}),
			}
			_G.POSITION_LOOKUP.priority_enemy = { x = 14, y = 0, z = 0 }

			GrenadeFallback.wire({
				build_context = function()
					return {
						num_nearby = 1,
						target_enemy = "enemy_1",
						target_enemy_distance = 10,
						priority_target_enemy = "priority_enemy",
						peril_pct = 0.2,
					}
				end,
				evaluate_grenade_heuristic = function(_, context)
					seen_context = context
					return true, "grenade_smite_super_armor"
				end,
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "psyker_smite" }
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
			assert.is_true(seen_context.target_is_super_armor)
			assert.equals(14, seen_context.target_enemy_distance)
		end)

		it("allows the expected Smite followup input", function()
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
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			assert.is_false(GrenadeFallback.should_block_weapon_action_input(unit, "use_power"))
			assert.is_true(GrenadeFallback.should_block_weapon_action_input(unit, "charge_release"))
		end)

		it("aborts when grenade slot is lost during wait_followup", function()
			S.debug_enabled_result = true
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
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)

			S.wielded_slot = "slot_secondary"
			S.mock_time = S.mock_time + 0.1
			GrenadeFallback.try_queue(unit, S.blackboard)

			assert.is_nil(S.grenade_state_by_unit[unit].stage)
			assert.truthy(find_debug_log("grenade lost wield during followup"))
		end)

		it("allows the expected Chain Lightning release input", function()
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
			S.wielded_slot = "slot_grenade_ability"
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 0.5
			GrenadeFallback.try_queue(unit, S.blackboard)
			S.mock_time = S.mock_time + 1.0
			GrenadeFallback.try_queue(unit, S.blackboard)
			assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)

			assert.is_false(GrenadeFallback.should_block_weapon_action_input(unit, "shoot_heavy_hold_release"))
			assert.is_true(GrenadeFallback.should_block_weapon_action_input(unit, "charge_release"))
		end)

		it(
			"does not block weapon actions or weapon switches during the whistle's ability-component sequence",
			function()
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
				assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)
				assert.equals("grenade_ability_action", S.grenade_state_by_unit[unit].component)

				assert.is_false(GrenadeFallback.should_block_weapon_action_input(unit, "start_attack"))
				assert.is_false(GrenadeFallback.should_block_weapon_action_input(unit, "block"))
				assert.is_false(GrenadeFallback.should_block_wield_input(unit, "wield_1"))
				-- Other BetterBots abilities still wait for the whistle sequence.
				assert.is_true(GrenadeFallback.is_sequence_active(unit))
			end
		)
	end)

	describe("should_block_wield_input", function()
		it("lets only the grenade slot-switch request through during the wield stage", function()
			advance_to_stage("wield")

			assert.is_false(GrenadeFallback.should_block_wield_input(unit, "grenade_ability_pressed"))
			assert.is_true(GrenadeFallback.should_block_wield_input(unit, "wield_1"))
			assert.is_true(GrenadeFallback.should_block_wield_input(unit, "combat_ability_pressed"))
			assert.is_true(GrenadeFallback.should_block_wield_input(unit))
		end)

		it("blocks the grenade slot-switch raw input once the grenade is wielded", function()
			advance_to_stage("wait_aim")

			assert.is_true(GrenadeFallback.should_block_wield_input(unit, "grenade_ability_pressed"))
		end)
	end)
end)

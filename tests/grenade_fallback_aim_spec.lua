local H = require("tests.grenade_fallback_helper")
local S = H.state
local test_helper = H.test_helper
local _original_require = H._original_require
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

	it("uses aim rotation for supported ballistic projectiles", function()
		local mock_rotation = { yaw = 1, pitch = 2 }

		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 3, target_enemy = "enemy_1", target_enemy_distance = 20 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_frag_horde"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "veteran_frag_grenade" }
			end,
			is_combat_ability_active = function()
				return false
			end,
			is_grenade_enabled = function()
				return true
			end,
			resolve_grenade_projectile_data = function()
				return {
					mode = "ballistic",
					speed = 30,
					gravity = 12.5,
				}
			end,
			solve_ballistic_rotation = function()
				return mock_rotation
			end,
		})

		advance_to_stage("wait_aim")
		S.aim_calls = {}

		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("set_aiming", S.aim_calls[1].method)
		assert.is_true(S.aim_calls[1].use_rotation)
		assert.equals("set_aim_rotation", S.aim_calls[2].method)
		assert.same(mock_rotation, S.aim_calls[2].rotation)
	end)

	it("resolves standard grenade ballistics from projectile templates", function()
		local mock_rotation = { yaw = 5, pitch = 6 }

		_G.require = function(path)
			if path == "scripts/settings/equipment/weapon_templates/weapon_templates" then
				return {}
			end

			if path == "scripts/settings/projectile/projectile_templates" then
				return {
					veteran_frag_grenade = {
						item_name = "content/items/weapons/player/grenade_frag",
						locomotion_template = {
							integrator_parameters = {
								gravity = 12.5,
							},
							trajectory_parameters = {
								-- Engine-shaped `grenade` throw config
								-- (grenade_projectile_locomotion_templates.lua:9-24).
								throw = {
									offset_forward = 1,
									offset_right = 0,
									speed_charge_duration = 0.5,
									speed_initial = 15,
									speed_maximal = 30,
								},
							},
						},
					},
				}
			end

			return _original_require(path)
		end

		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 3, target_enemy = "enemy_1", target_enemy_distance = 20 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_frag_horde"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension,
					{
						name = "veteran_frag_grenade",
						inventory_item_name = "content/items/weapons/player/grenade_frag",
					}
			end,
			is_combat_ability_active = function()
				return false
			end,
			is_grenade_enabled = function()
				return true
			end,
			solve_ballistic_rotation = function(_unit, _aim_unit, projectile_data)
				assert.equals("ballistic", projectile_data.mode)
				-- Without a weapon template there is no aim release chain to model, so the
				-- hold is 0 and the speed is speed_initial (aim_projectile.lua:24-31); the
				-- forward offset lands twice (action_throw_grenade.lua:99,103).
				assert.equals("modelled", projectile_data.speed_source)
				assert.equals(15, projectile_data.speed)
				assert.equals(2, projectile_data.offset_forward)
				assert.equals(12.5, projectile_data.gravity)
				return mock_rotation
			end,
		})

		advance_to_stage("wait_aim")
		S.aim_calls = {}

		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("set_aiming", S.aim_calls[1].method)
		assert.is_true(S.aim_calls[1].use_rotation)
		assert.equals("set_aim_rotation", S.aim_calls[2].method)
		assert.same(mock_rotation, S.aim_calls[2].rotation)
	end)

	it("uses ballistic aim for zealot throwing knives during auto-fire wield", function()
		local mock_rotation = { yaw = 3, pitch = 4 }

		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 3, target_enemy = "enemy_1", target_enemy_distance = 15 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_knives_pressure"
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
			resolve_grenade_projectile_data = function()
				return {
					mode = "ballistic",
					speed = 75,
					gravity = 17.5,
				}
			end,
			solve_ballistic_rotation = function()
				return mock_rotation
			end,
		})

		GrenadeFallback.try_queue(unit, S.blackboard)
		S.wielded_slot = "slot_grenade_ability"
		S.aim_calls = {}

		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("set_aiming", S.aim_calls[1].method)
		assert.is_true(S.aim_calls[1].use_rotation)
		assert.equals("set_aim_rotation", S.aim_calls[2].method)
		assert.same(mock_rotation, S.aim_calls[2].rotation)
	end)

	it("falls back to flat aim for excluded projectile families", function()
		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 3, target_enemy = "enemy_1", target_enemy_distance = 20 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_missile_launcher"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "broker_missile_launcher" }
			end,
			is_combat_ability_active = function()
				return false
			end,
			is_grenade_enabled = function()
				return true
			end,
			resolve_grenade_projectile_data = function()
				return {
					mode = "flat",
					reason = "excluded_family",
				}
			end,
		})

		advance_to_stage("wait_aim")
		S.aim_calls = {}

		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("set_aiming", S.aim_calls[1].method)
		assert.is_false(S.aim_calls[1].use_rotation)
		assert.equals("set_aim_position", S.aim_calls[2].method)
		assert.same(POSITION_LOOKUP.enemy_1, S.aim_calls[2].position)
	end)

	it("falls back to flat aim when ballistic solver fails", function()
		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 3, target_enemy = "enemy_1", target_enemy_distance = 20 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_frag_horde"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "veteran_frag_grenade" }
			end,
			is_combat_ability_active = function()
				return false
			end,
			is_grenade_enabled = function()
				return true
			end,
			resolve_grenade_projectile_data = function()
				return {
					mode = "ballistic",
					speed = 75,
					gravity = 17.5,
				}
			end,
			solve_ballistic_rotation = function()
				return nil, "trajectory_solver_failed"
			end,
		})

		advance_to_stage("wait_aim")
		S.aim_calls = {}

		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("set_aiming", S.aim_calls[1].method)
		assert.is_false(S.aim_calls[1].use_rotation)
		assert.equals("set_aim_position", S.aim_calls[2].method)
		assert.same(POSITION_LOOKUP.enemy_1, S.aim_calls[2].position)
	end)

	it("logs ballistic aim path when debug is enabled", function()
		S.debug_enabled_result = true

		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 3, target_enemy = "enemy_1", target_enemy_distance = 20 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_frag_horde"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "veteran_frag_grenade" }
			end,
			is_combat_ability_active = function()
				return false
			end,
			is_grenade_enabled = function()
				return true
			end,
			resolve_grenade_projectile_data = function()
				return {
					mode = "ballistic",
					speed = 30,
					gravity = 12.5,
				}
			end,
			solve_ballistic_rotation = function()
				return { yaw = 1, pitch = 2 }
			end,
		})

		advance_to_stage("wait_aim")
		S.debug_logs = {}

		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.truthy(find_debug_log("grenade aim ballistic for veteran_frag_grenade"))
	end)

	it("does not crash when target has minion-style unit_data (no read_component)", function()
		-- MinionUnitDataExtension has breed() but no read_component.
		-- _target_velocity must guard read_component before calling it.
		-- Regression: without the guard this crashes with
		-- "attempt to call method 'read_component' (a nil value)".
		_extensions.enemy_1 = {
			unit_data_system = test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker" }),
		}

		-- Mock engine math globals so the default solver can run end-to-end.
		-- Real Vector3 is C userdata with operator overloads; we emulate with metatables.
		local saved_vector3 = _G.Vector3
		local saved_quaternion = _G.Quaternion
		local saved_require = require

		local vec_mt = {
			__add = function(a, b)
				return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }
			end,
			__sub = function(a, b)
				return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
			end,
		}
		local function vec(x, y, z)
			return setmetatable({ x = x, y = y, z = z }, vec_mt)
		end

		_G.POSITION_LOOKUP[unit] = vec(0, 0, 0)
		_G.POSITION_LOOKUP.enemy_1 = vec(10, 0, 0)
		-- The solver launches from the first-person position
		-- (player_unit_data_component_config.lua:628-641).
		S.component_state_by_name.first_person = { position = vec(0, 0, 1.6) }

		_G.Vector3 = setmetatable({
			zero = function()
				return vec(0, 0, 0)
			end,
			flat = function(v)
				return vec(v.x, 0, v.z)
			end,
			normalize = function(v)
				return v
			end,
			up = function()
				return vec(0, 1, 0)
			end,
			right = function()
				return vec(1, 0, 0)
			end,
			length_squared = function(_v)
				return 100
			end,
		}, {
			__call = function(_, x, y, z)
				return vec(x, y, z)
			end,
		})
		local mock_rotation = { yaw = 5, pitch = 6 }
		local mock_trajectory = {
			angle_to_hit_moving_target = function()
				return 0.5, vec(10, 0, 2)
			end,
		}
		rawset(_G, "require", function(path)
			if path == "scripts/utilities/trajectory" then
				return mock_trajectory
			end
			return saved_require(path)
		end)
		_G.Quaternion = setmetatable({
			look = function()
				return mock_rotation
			end,
			multiply = function()
				return mock_rotation
			end,
			rotate = function()
				return vec(0, 0, 0)
			end,
		}, {
			__call = function()
				return mock_rotation
			end,
		})

		-- Do NOT inject solve_ballistic_rotation — exercise the default solver
		-- which calls _target_velocity internally.
		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 3, target_enemy = "enemy_1", target_enemy_distance = 20 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_frag_horde"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "veteran_frag_grenade" }
			end,
			is_combat_ability_active = function()
				return false
			end,
			is_grenade_enabled = function()
				return true
			end,
			resolve_grenade_projectile_data = function()
				return {
					mode = "ballistic",
					speed = 30,
					gravity = 12.5,
				}
			end,
		})

		advance_to_stage("wait_aim")
		S.aim_calls = {}

		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("set_aiming", S.aim_calls[1].method)
		assert.is_true(S.aim_calls[1].use_rotation)
		assert.equals("set_aim_rotation", S.aim_calls[2].method)

		_extensions.enemy_1 = nil
		_G.POSITION_LOOKUP[unit] = { x = 0, y = 0, z = 0 }
		_G.POSITION_LOOKUP.enemy_1 = { x = 10, y = 0, z = 0 }
		_G.Vector3 = saved_vector3
		_G.Quaternion = saved_quaternion
		rawset(_G, "require", saved_require)
	end)

	it("clears bot aim when the grenade state resets", function()
		advance_to_stage("wait_aim")
		S.aim_calls = {}

		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)
		S.wielded_slot = "slot_secondary"
		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("set_aiming", S.aim_calls[#S.aim_calls].method)
		assert.is_false(S.aim_calls[#S.aim_calls].aiming)
	end)

	it("abandons the throw if wait_aim revalidation fails", function()
		advance_to_stage("wait_aim")
		S.recorded_inputs = {}
		S.aim_calls = {}
		S.heuristic_result = false
		S.heuristic_rule = "grenade_block_melee_range"

		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.is_nil(S.grenade_state_by_unit[unit].stage)
		assert.equals(0, #S.recorded_inputs)
		assert.equals("set_aiming", S.aim_calls[#S.aim_calls].method)
		assert.is_false(S.aim_calls[#S.aim_calls].aiming)
	end)

	it("continues an already-aimed grenade when revalidation soft-holds", function()
		S.debug_enabled_result = true
		advance_to_stage("wait_aim")
		S.recorded_inputs = {}
		S.aim_calls = {}
		S.heuristic_result = false
		S.heuristic_rule = "grenade_ogryn_frag_hold"

		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)
		assert.equals(1, #S.recorded_inputs)
		assert.equals("aim_hold", S.recorded_inputs[1].input)
		assert.truthy(find_debug_log("grenade soft-hold ignored after commit"))
	end)

	it("aborts when target despawns mid-sequence (position disappears)", function()
		S.debug_enabled_result = true
		advance_to_stage("wait_aim")
		S.aim_calls = {}

		-- Target's position disappears (enemy died/despawned)
		_G.POSITION_LOOKUP = {}

		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.is_nil(S.grenade_state_by_unit[unit].stage)
		assert.truthy(find_debug_log("grenade aim unavailable for veteran_frag_grenade"))
	end)

	it("retains stale aim target when context loses target_enemy", function()
		advance_to_stage("wait_aim")
		S.aim_calls = {}

		-- Context stops providing target_enemy but POSITION_LOOKUP still valid
		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 3 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_generic"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "veteran_frag_grenade" }
			end,
			is_combat_ability_active = function()
				return false
			end,
			is_grenade_enabled = function()
				return true
			end,
		})

		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)

		-- Sequence continues using sticky aim from original target
		assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)
		assert.equals("set_aim_position", S.aim_calls[#S.aim_calls].method)
		assert.same(POSITION_LOOKUP.enemy_1, S.aim_calls[#S.aim_calls].position)
	end)

	it("treats HEALTH_ALIVE-only minion targets as live during grenade wield handoff", function()
		S.debug_enabled_result = true

		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals("wield", S.grenade_state_by_unit[unit].stage)

		_G.ALIVE.enemy_1 = nil
		_G.Unit.alive = function(target_unit)
			return target_unit == unit
		end

		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("wield", S.grenade_state_by_unit[unit].stage)
		assert.is_nil(find_debug_log("grenade aim unavailable for veteran_frag_grenade"))
	end)

	it("retains a live precision target when Assail loses perception during the throw handoff", function()
		S.debug_enabled_result = true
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
		})

		GrenadeFallback.try_queue(unit, S.blackboard)
		S.wielded_slot = "slot_grenade_ability"
		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 0, challenge_rating_sum = 0 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_assail_priority_target"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "psyker_throwing_knives" }
			end,
		})

		S.aim_calls = {}
		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("wait_followup", S.grenade_state_by_unit[unit].stage)
		assert.equals("set_aim_position", S.aim_calls[#S.aim_calls].method)
		assert.same(POSITION_LOOKUP.enemy_1, S.aim_calls[#S.aim_calls].position)
		assert.truthy(find_debug_log("grenade retained live precision target for psyker_throwing_knives"))
	end)

	it("retains a HEALTH_ALIVE-only Assail precision target when perception drops during wield", function()
		S.debug_enabled_result = true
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
		})

		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals("wield", S.grenade_state_by_unit[unit].stage)

		GrenadeFallback.wire({
			build_context = function()
				return { num_nearby = 0, challenge_rating_sum = 0 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_assail_priority_target"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "psyker_throwing_knives" }
			end,
		})

		_G.ALIVE.enemy_1 = nil
		_G.Unit.alive = function(target_unit)
			return target_unit == unit
		end

		S.mock_time = S.mock_time + 0.05
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.equals("wield", S.grenade_state_by_unit[unit].stage)
		assert.truthy(find_debug_log("grenade retained live precision target for psyker_throwing_knives"))
		assert.is_nil(find_debug_log("grenade aim unavailable for psyker_throwing_knives"))
	end)

	it("rejects dead precision targets even if POSITION_LOOKUP still has a location", function()
		S.debug_enabled_result = true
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
		})

		GrenadeFallback.try_queue(unit, S.blackboard)
		S.wielded_slot = "slot_grenade_ability"
		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

		_G.ALIVE.enemy_1 = false
		_G.HEALTH_ALIVE.enemy_1 = false
		S.aim_calls = {}
		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.is_nil(S.grenade_state_by_unit[unit].stage)
		assert.equals("set_aiming", S.aim_calls[#S.aim_calls].method)
		assert.is_false(S.aim_calls[#S.aim_calls].aiming)
		assert.truthy(find_debug_log("grenade aim lost dead target for psyker_throwing_knives"))
		assert.is_nil(find_debug_log("grenade aim unavailable for psyker_throwing_knives (no target unit resolved)"))
	end)

	it("rejects precision targets when ALIVE and Unit.alive are unavailable", function()
		S.debug_enabled_result = true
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
		})

		GrenadeFallback.try_queue(unit, S.blackboard)
		S.wielded_slot = "slot_grenade_ability"
		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals("wait_aim", S.grenade_state_by_unit[unit].stage)

		rawset(_G, "ALIVE", nil)
		rawset(_G, "HEALTH_ALIVE", nil)
		rawset(_G, "Unit", nil)
		S.aim_calls = {}
		S.mock_time = S.mock_time + 0.5
		GrenadeFallback.try_queue(unit, S.blackboard)

		assert.is_nil(S.grenade_state_by_unit[unit].stage)
		assert.equals("set_aiming", S.aim_calls[#S.aim_calls].method)
		assert.is_false(S.aim_calls[#S.aim_calls].aiming)
		assert.truthy(find_debug_log("grenade aim unavailable for psyker_throwing_knives"))
	end)

	it("resets when wield lost during wait_throw", function()
		advance_to_stage("wait_throw")
		assert.equals("wait_throw", S.grenade_state_by_unit[unit].stage)

		-- Slot changes away
		S.wielded_slot = "slot_secondary"
		S.recorded_inputs = {}
		S.mock_time = S.mock_time + 0.1
		GrenadeFallback.try_queue(unit, S.blackboard)

		local state = S.grenade_state_by_unit[unit]
		assert.is_nil(state.stage)
		assert.truthy(state.next_try_t)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("blocks when suppressed", function()
		S.is_suppressed_result = true
		S.is_suppressed_reason = "dodging"
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("blocks during interaction", function()
		S.blackboard = { behavior = { current_interaction_unit = "revive_target" } }
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("defers to combat ability when weapon lock is active", function()
		S.combat_ability_active = true
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(0, #S.recorded_inputs)
	end)

	it("blocks unsupported blitz templates", function()
		S.debug_enabled_result = true
		-- Wire with a blitz template that uses a different input chain
		GrenadeFallback.wire({
			build_context = function()
				return { target_enemy = "enemy_1", num_nearby = 3 }
			end,
			evaluate_grenade_heuristic = function()
				return true, "grenade_generic"
			end,
			equipped_grenade_ability = function()
				return mock_ability_extension, { name = "unknown_psyker_blitz" }
			end,
		})
		GrenadeFallback.try_queue(unit, S.blackboard)
		assert.equals(0, #S.recorded_inputs)
		assert.truthy(find_debug_log("unsupported grenade template unknown_psyker_blitz"))
	end)
end)

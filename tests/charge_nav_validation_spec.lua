local saved_script_unit = rawget(_G, "ScriptUnit")
local saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
local saved_quaternion = rawget(_G, "Quaternion")
local saved_vector3 = rawget(_G, "Vector3")
local saved_gw_nav_queries = rawget(_G, "GwNavQueries")
local saved_physics_world = rawget(_G, "PhysicsWorld")
local saved_world = rawget(_G, "World")
local saved_unit = rawget(_G, "Unit")

local function vec(x, y, z)
	return { x = x or 0, y = y or 0, z = z or 0 }
end

describe("charge_nav_validation", function()
	local ChargeNavValidation
	local fixed_t
	local nav_queries
	local nav_extension
	local unit_data_extension
	local first_person_forward

	-- Mirrors the bot's PlayerUnitDataExtension:read_component("first_person")
	-- (player_unit_data_extension.lua:551); rotation is the field the lunging
	-- state reads (player_character_state_lunging.lua:120).
	local function set_first_person_forward(forward)
		first_person_forward = forward
		unit_data_extension = {
			read_component = function(_, component_name)
				if component_name == "first_person" then
					return { rotation = "bot_rotation" }
				end
				return nil
			end,
		}
	end

	before_each(function()
		fixed_t = 10
		nav_queries = {
			ray_can_go = function()
				error("ray_can_go stub not configured")
			end,
		}
		nav_extension = nil
		unit_data_extension = nil
		first_person_forward = nil

		_G.POSITION_LOOKUP = {}
		_G.ScriptUnit = {
			has_extension = function(_, system_name)
				if system_name == "navigation_system" then
					return nav_extension
				end
				if system_name == "unit_data_system" then
					return unit_data_extension
				end
				return nil
			end,
		}
		_G.Quaternion = {
			forward = function(rotation)
				assert.equals("bot_rotation", rotation)
				return first_person_forward
			end,
		}
		_G.Vector3 = setmetatable({}, {
			__call = function(_, x, y, z)
				return vec(x, y, z)
			end,
		})

		ChargeNavValidation = dofile("scripts/mods/BetterBots/charge_nav_validation.lua")
		ChargeNavValidation.init({
			fixed_time = function()
				return fixed_t
			end,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			nav_queries = nav_queries,
		})
	end)

	after_each(function()
		_G.ScriptUnit = saved_script_unit
		_G.POSITION_LOOKUP = saved_position_lookup
		_G.Quaternion = saved_quaternion
		_G.Vector3 = saved_vector3
		_G.GwNavQueries = saved_gw_nav_queries
		_G.PhysicsWorld = saved_physics_world
		_G.World = saved_world
		_G.Unit = saved_unit
	end)

	it("recognizes charge and dash ability templates but not talent ability names", function()
		assert.is_true(ChargeNavValidation.should_validate("zealot_dash"))
		assert.is_true(ChargeNavValidation.should_validate("ogryn_charge"))
		assert.is_true(ChargeNavValidation.should_validate("adamant_charge"))
		assert.is_false(ChargeNavValidation.should_validate("zealot_targeted_dash"))
		assert.is_false(ChargeNavValidation.should_validate("zealot_targeted_dash_improved"))
		assert.is_false(ChargeNavValidation.should_validate("zealot_targeted_dash_improved_double"))
		assert.is_false(ChargeNavValidation.should_validate("ogryn_charge_increased_distance"))
		assert.is_false(ChargeNavValidation.should_validate("psyker_shout"))
	end)

	it("fails open before runtime deps are wired", function()
		local uninitialized = dofile("scripts/mods/BetterBots/charge_nav_validation.lua")
		local ok_call, ok = pcall(uninitialized.validate, "bot_unit", "zealot_dash", "fallback")

		assert.is_true(ok_call)
		assert.is_true(ok)
	end)

	it("respects the feature gate", function()
		ChargeNavValidation.init({
			fixed_time = function()
				return fixed_t
			end,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			is_enabled = function()
				return false
			end,
			nav_queries = nav_queries,
		})

		assert.is_false(ChargeNavValidation.should_validate("zealot_dash"))
		assert.is_true(ChargeNavValidation.validate("bot_unit", "zealot_dash", "fallback"))
	end)

	it("suppresses cached block reasons from event logging", function()
		assert.is_true(ChargeNavValidation.should_emit_block_event("ray_blocked"))
		assert.is_true(ChargeNavValidation.should_emit_block_event(nil))
		assert.is_false(ChargeNavValidation.should_emit_block_event("cached_ray_blocked"))
		assert.is_false(ChargeNavValidation.should_emit_block_event("cached_daemonhost_target_near"))
	end)

	it("blocks when the bot has no navigation extension", function()
		_G.POSITION_LOOKUP.bot_unit = vec(0, 0, 0)

		local ok, reason = ChargeNavValidation.validate("bot_unit", "zealot_dash", "fallback")

		assert.is_false(ok)
		assert.equals("missing_navigation_extension", reason)
	end)

	it("caches same-destination failures for a short cooldown", function()
		local calls = 0
		_G.POSITION_LOOKUP.bot_unit = vec(0, 0, 0)
		nav_extension = {
			destination = function()
				return vec(12, 0, 0)
			end,
			destination_reached = function()
				return false
			end,
			_nav_world = "nav_world",
			_traverse_logic = "traverse_logic",
		}
		nav_queries.ray_can_go = function()
			calls = calls + 1
			return false, vec(0, 0, 0), vec(12, 0, 0)
		end

		local first_ok, first_reason = ChargeNavValidation.validate("bot_unit", "zealot_dash", "fallback")
		fixed_t = 10.2
		local second_ok, second_reason = ChargeNavValidation.validate("bot_unit", "zealot_dash", "fallback")

		assert.is_false(first_ok)
		assert.equals("ray_blocked", first_reason)
		assert.is_false(second_ok)
		assert.equals("cached_ray_blocked", second_reason)
		assert.equals(1, calls)
	end)

	it("keeps negative-cache state isolated per bot unit", function()
		local calls = 0

		_G.POSITION_LOOKUP.bot_a = vec(0, 0, 0)
		_G.POSITION_LOOKUP.bot_b = vec(0, 0, 0)
		nav_extension = {
			destination = function()
				return vec(12, 0, 0)
			end,
			destination_reached = function()
				return false
			end,
			_nav_world = "nav_world",
			_traverse_logic = "traverse_logic",
		}
		nav_queries.ray_can_go = function()
			calls = calls + 1
			return false, vec(0, 0, 0), vec(12, 0, 0)
		end

		local first_ok, first_reason = ChargeNavValidation.validate("bot_a", "zealot_dash", "fallback")
		fixed_t = 10.2
		local second_ok, second_reason = ChargeNavValidation.validate("bot_b", "zealot_dash", "fallback")

		assert.is_false(first_ok)
		assert.equals("ray_blocked", first_reason)
		assert.is_false(second_ok)
		assert.equals("ray_blocked", second_reason)
		assert.equals(2, calls)
	end)

	it("revalidates immediately when the navigation destination changes", function()
		local calls = 0
		local destination = vec(12, 0, 0)

		_G.POSITION_LOOKUP.bot_unit = vec(0, 0, 0)
		nav_extension = {
			destination = function()
				return destination
			end,
			destination_reached = function()
				return false
			end,
			_nav_world = "nav_world",
			_traverse_logic = "traverse_logic",
		}
		nav_queries.ray_can_go = function(_, _, _, _, _, _)
			calls = calls + 1
			if calls == 1 then
				return false, vec(0, 0, 0), vec(12, 0, 0)
			end
			return true, vec(0, 0, 0), vec(20, 0, 0)
		end

		local first_ok, first_reason = ChargeNavValidation.validate("bot_unit", "zealot_dash", "fallback")
		destination = vec(20, 0, 0)
		fixed_t = 10.2
		local second_ok, second_reason = ChargeNavValidation.validate("bot_unit", "zealot_dash", "fallback")

		assert.is_false(first_ok)
		assert.equals("ray_blocked", first_reason)
		assert.is_true(second_ok)
		assert.is_nil(second_reason)
		assert.equals(2, calls)
	end)

	it("uses the targeted dash enemy position instead of a reached nav destination", function()
		local ray_end_position
		local blackboard = {
			perception = {
				target_enemy = "enemy_unit",
			},
		}

		_G.POSITION_LOOKUP.bot_unit = vec(0, 0, 0)
		_G.POSITION_LOOKUP.enemy_unit = vec(15, 0, 0)
		nav_extension = {
			destination = function()
				return vec(0, 0, 0)
			end,
			destination_reached = function()
				return true
			end,
			_nav_world = "nav_world",
			_traverse_logic = "traverse_logic",
		}
		nav_queries.ray_can_go = function(_, _, destination)
			ray_end_position = destination
			return true, vec(0, 0, 0), destination
		end

		local ok, reason = ChargeNavValidation.validate("bot_unit", "zealot_dash", "fallback", {
			blackboard = blackboard,
		})

		assert.is_true(ok)
		assert.is_nil(reason)
		assert.same(vec(15, 0, 0), ray_end_position)
	end)

	it("blocks targeted dashes whose endpoint is inside dormant daemonhost keepout", function()
		local ray_called = false
		local blackboard = {
			perception = {
				target_enemy = "enemy_unit",
			},
		}

		ChargeNavValidation.init({
			fixed_time = function()
				return fixed_t
			end,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			nav_queries = nav_queries,
			is_position_near_daemonhost = function(unit, position)
				assert.equals("bot_unit", unit)
				assert.same(vec(15, 0, 0), position)
				return true
			end,
		})

		_G.POSITION_LOOKUP.bot_unit = vec(0, 0, 0)
		_G.POSITION_LOOKUP.enemy_unit = vec(15, 0, 0)
		nav_extension = {
			destination = function()
				return vec(0, 0, 0)
			end,
			destination_reached = function()
				return true
			end,
			_nav_world = "nav_world",
			_traverse_logic = "traverse_logic",
		}
		nav_queries.ray_can_go = function()
			ray_called = true
			return true, vec(0, 0, 0), vec(15, 0, 0)
		end

		local ok, reason = ChargeNavValidation.validate("bot_unit", "zealot_dash", "fallback", {
			blackboard = blackboard,
		})

		assert.is_false(ok)
		assert.equals("daemonhost_target_near", reason)
		assert.is_false(ray_called)
	end)

	it("blocks explicit Ogryn and Arbites charge endpoints inside dormant daemonhost keepout", function()
		local ray_called = false

		ChargeNavValidation.init({
			fixed_time = function()
				return fixed_t
			end,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			nav_queries = nav_queries,
			is_position_near_daemonhost = function(unit, position)
				assert.equals("bot_unit", unit)
				assert.same(vec(20, 0, 0), position)
				return true
			end,
		})

		_G.POSITION_LOOKUP.bot_unit = vec(0, 0, 0)
		nav_extension = {
			destination = function()
				return vec(4, 0, 0)
			end,
			destination_reached = function()
				return false
			end,
			_nav_world = "nav_world",
			_traverse_logic = "traverse_logic",
		}
		nav_queries.ray_can_go = function()
			ray_called = true
			return true, vec(0, 0, 0), vec(20, 0, 0)
		end

		for _, template_name in ipairs({ "ogryn_charge", "adamant_charge" }) do
			local ok, reason = ChargeNavValidation.validate("bot_unit", template_name, "fallback", {
				target_position = vec(20, 0, 0),
			})

			assert.is_false(ok, template_name)
			assert.equals("daemonhost_target_near", reason, template_name)
		end
		assert.is_false(ray_called)
	end)

	it("prefers an explicit launch target position over the nav destination", function()
		local ray_end_position

		_G.POSITION_LOOKUP.bot_unit = vec(0, 0, 0)
		nav_extension = {
			destination = function()
				return vec(4, 0, 0)
			end,
			destination_reached = function()
				return false
			end,
			_nav_world = "nav_world",
			_traverse_logic = "traverse_logic",
		}
		nav_queries.ray_can_go = function(_, _, destination)
			ray_end_position = destination
			if destination.x == 20 then
				return false, vec(0, 0, 0), destination
			end
			return true, vec(0, 0, 0), destination
		end

		local ok, reason = ChargeNavValidation.validate("bot_unit", "ogryn_charge", "fallback", {
			target_position = vec(20, 0, 0),
		})

		assert.is_false(ok)
		assert.equals("ray_blocked", reason)
		assert.same(vec(20, 0, 0), ray_end_position)
	end)

	describe("non-directional Ogryn and Arbites lunges", function()
		local FORWARD_LUNGE_CASES = {
			{ template_name = "ogryn_charge", end_position = vec(2, 12, 1), distance = 12 },
			{ template_name = "adamant_charge", end_position = vec(2, 3.75, 1), distance = 3.75 },
		}
		local nav_edge_y
		local static_hit_distance
		local physics_world
		local physics_ray_calls
		local physics_ray_args

		before_each(function()
			_G.POSITION_LOOKUP.bot_unit = vec(2, 0, 1)
			-- Pitched view: the lunge uses the flattened forward, so the
			-- endpoint keeps the bot's height and the full lunge distance.
			set_first_person_forward(vec(0, 0.5, 0.75))
			nav_extension = {
				destination = function()
					return vec(2, 0, 1)
				end,
				destination_reached = function()
					return true
				end,
				_nav_world = "nav_world",
				_traverse_logic = "traverse_logic",
			}

			nav_edge_y = 3
			static_hit_distance = nil
			physics_world = "physics_world"
			physics_ray_calls = 0
			physics_ray_args = nil
			-- GwNavQueries.raycast(nav_world, from, to, traverse_logic) -> success, hit_position
			-- (bot_group.lua:814, netted.lua:69).
			_G.GwNavQueries = {
				raycast = function(nav_world, from, to, traverse_logic)
					assert.equals("nav_world", nav_world)
					assert.equals("traverse_logic", traverse_logic)
					assert.same(vec(2, 0, 1), from)
					if nav_edge_y >= to.y then
						return true, to
					end
					return false, vec(2, nav_edge_y, 1)
				end,
			}
			-- Unit.world / World.physics_world as in hang_ledge.lua:126-127.
			_G.Unit = {
				world = function(unit)
					assert.equals("bot_unit", unit)
					return "level_world"
				end,
			}
			_G.World = {
				physics_world = function(world)
					assert.equals("level_world", world)
					return physics_world
				end,
			}
			-- PhysicsWorld.raycast -> hit, hit_position, hit_distance, normal, actor
			-- (bt_chaos_hound_leap_action.lua:315, object_penetration.lua:26).
			_G.PhysicsWorld = {
				raycast = function(world, from, direction, length, ...)
					physics_ray_calls = physics_ray_calls + 1
					physics_ray_args = { world = world, from = from, direction = direction, length = length, ... }
					if static_hit_distance and static_hit_distance <= length then
						return true, vec(2, static_hit_distance, 2), static_hit_distance, vec(0, -1, 0), "actor"
					end
					return false
				end,
			}
		end)

		it("validates along the first-person forward while the nav destination is reached", function()
			for _, case in ipairs(FORWARD_LUNGE_CASES) do
				local ray_end_position
				nav_queries.ray_can_go = function(_, _, destination)
					ray_end_position = destination
					return true, vec(2, 0, 1), destination
				end

				local ok, reason = ChargeNavValidation.validate("bot_unit", case.template_name, "fallback", {})

				assert.is_true(ok, case.template_name)
				assert.is_nil(reason, case.template_name)
				assert.same(case.end_position, ray_end_position, case.template_name)
			end
		end)

		it("blocks when the forward endpoint is off the navmesh with no wall to stop the lunge", function()
			for _, case in ipairs(FORWARD_LUNGE_CASES) do
				local ray_end_position
				nav_queries.ray_can_go = function(_, _, destination)
					ray_end_position = destination
					return false, vec(2, 0, 1), nil
				end
				nav_edge_y = case.distance / 2

				local ok, reason = ChargeNavValidation.validate("bot_unit", case.template_name, "fallback", {})

				assert.is_false(ok, case.template_name)
				assert.equals("projection_failed", reason, case.template_name)
				assert.same(case.end_position, ray_end_position, case.template_name)
			end
			assert.equals(#FORWARD_LUNGE_CASES, physics_ray_calls)
		end)

		it("validates a charge into a wall inside lunge distance while the nav ray is blocked", function()
			for _, case in ipairs(FORWARD_LUNGE_CASES) do
				nav_queries.ray_can_go = function(_, _, destination)
					return false, vec(2, 0, 1), destination
				end
				nav_edge_y = case.distance - 2
				static_hit_distance = case.distance - 1.5

				local ok, reason = ChargeNavValidation.validate("bot_unit", case.template_name, "fallback", {})

				assert.is_true(ok, case.template_name)
				assert.is_nil(reason, case.template_name)
				assert.equals("physics_world", physics_ray_args.world, case.template_name)
				assert.same(vec(2, 0, 2), physics_ray_args.from, case.template_name)
				assert.same(vec(0, 1, 0), physics_ray_args.direction, case.template_name)
				assert.equals(case.distance, physics_ray_args.length, case.template_name)
				assert.same({ "closest", "types", "statics", "collision_filter", "filter_player_mover" }, {
					physics_ray_args[1],
					physics_ray_args[2],
					physics_ray_args[3],
					physics_ray_args[4],
					physics_ray_args[5],
				}, case.template_name)
			end
		end)

		it("blocks when the navmesh ends at a ledge before a wall further ahead", function()
			nav_queries.ray_can_go = function(_, _, destination)
				return false, vec(2, 0, 1), destination
			end
			nav_edge_y = 3
			static_hit_distance = 10

			local ok, reason = ChargeNavValidation.validate("bot_unit", "ogryn_charge", "fallback", {})

			assert.is_false(ok)
			assert.equals("ray_blocked", reason)
			assert.equals(1, physics_ray_calls)
		end)

		it("keeps blocking a nav-blocked forward lunge when the physics world is unavailable", function()
			nav_queries.ray_can_go = function(_, _, destination)
				return false, vec(2, 0, 1), destination
			end
			nav_edge_y = 10
			static_hit_distance = 10.5
			physics_world = nil

			local ok, reason = ChargeNavValidation.validate("bot_unit", "ogryn_charge", "fallback", {})

			assert.is_false(ok)
			assert.equals("ray_blocked", reason)
			assert.equals(0, physics_ray_calls)
		end)

		it("blocks when the forward lunge endpoint is inside dormant daemonhost keepout", function()
			local ray_called = false
			local daemonhost_position

			ChargeNavValidation.init({
				fixed_time = function()
					return fixed_t
				end,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				nav_queries = nav_queries,
				is_position_near_daemonhost = function(unit, position)
					assert.equals("bot_unit", unit)
					return position.x == daemonhost_position.x
						and position.y == daemonhost_position.y
						and position.z == daemonhost_position.z
				end,
			})
			nav_queries.ray_can_go = function(_, _, destination)
				ray_called = true
				return true, vec(2, 0, 1), destination
			end

			for _, case in ipairs(FORWARD_LUNGE_CASES) do
				daemonhost_position = case.end_position

				local ok, reason = ChargeNavValidation.validate("bot_unit", case.template_name, "fallback", {})

				assert.is_false(ok, case.template_name)
				assert.equals("daemonhost_target_near", reason, case.template_name)
			end
			assert.is_false(ray_called)
		end)

		it("caches a blocked forward endpoint and revalidates once the bot turns", function()
			local calls = 0
			nav_queries.ray_can_go = function(_, _, destination)
				calls = calls + 1
				if destination.y > 0 then
					return false, vec(2, 0, 1), destination
				end
				return true, vec(2, 0, 1), destination
			end

			local first_ok, first_reason = ChargeNavValidation.validate("bot_unit", "ogryn_charge", "fallback", {})
			fixed_t = 10.2
			local second_ok, second_reason = ChargeNavValidation.validate("bot_unit", "ogryn_charge", "fallback", {})
			set_first_person_forward(vec(0, -1, 0))
			local third_ok, third_reason = ChargeNavValidation.validate("bot_unit", "ogryn_charge", "fallback", {})

			assert.is_false(first_ok)
			assert.equals("ray_blocked", first_reason)
			assert.is_false(second_ok)
			assert.equals("cached_ray_blocked", second_reason)
			assert.is_true(third_ok)
			assert.is_nil(third_reason)
			assert.equals(2, calls)
			assert.equals(1, physics_ray_calls)
		end)

		it("blocks when the bot has no first-person rotation to lunge along", function()
			unit_data_extension = nil
			nav_queries.ray_can_go = function()
				error("ray_can_go must not run without a lunge direction")
			end

			local ok, reason = ChargeNavValidation.validate("bot_unit", "adamant_charge", "fallback", {})

			assert.is_false(ok)
			assert.equals("missing_lunge_direction", reason)
		end)
	end)
end)

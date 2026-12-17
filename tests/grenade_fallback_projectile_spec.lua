local H = require("tests.grenade_fallback_helper")
local S = H.state
local unit = H.unit
local mock_ability_extension = H.mock_ability_extension
local GrenadeFallback = H.GrenadeFallback
local GrenadeAim = H.GrenadeAim
local find_debug_log = H.find_debug_log
local reset = H.reset
local advance_to_stage = H.advance_to_stage

setup(H.install_globals)
teardown(H.restore_globals)

describe("grenade_fallback", function()
	before_each(function()
		reset()
	end)

	describe("grenade projectile data", function()
		it("resolves the item from inventory_item_reference (1.13 Zealot knives, Broker quick flash)", function()
			local item = "content/items/weapons/player/zealot_throwing_knives"
			-- Engine-shaped zealot_throwing_knife_projectile locomotion
			-- (grenade_projectile_locomotion_templates.lua:343-372); spawn_offset is a
			-- Vector3Box (action_spawn_projectile.lua:512 unboxes it).
			GrenadeAim.prime_weapon_templates({
				zealot_throwing_knives = {
					actions = {
						action_throw = {
							projectile_template = {
								item_name = item,
								locomotion_template = {
									integrator_parameters = { gravity = 17.5 },
									trajectory_parameters = { spawn = {} },
									spawn_projectile_parameters = {
										initial_speed = 75,
										spawn_offset = {
											unbox = function()
												return { x = 0, y = 0.2, z = 0 }
											end,
										},
									},
								},
							},
						},
					},
				},
			})
			GrenadeAim.wire({
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "zealot_throwing_knives", inventory_item_reference = item }
				end,
			})

			assert.same({
				mode = "ballistic",
				speed = 75,
				speed_source = "fixed",
				gravity = 17.5,
				offset_right = 0,
				offset_forward = 0.2,
				offset_up = 0,
			}, GrenadeAim.resolve_grenade_projectile_data(unit, "zealot_throwing_knives", nil))
		end)

		it("solves from the first-person launch point at the engine's charged release speed", function()
			-- Engine-shaped `grenade` locomotion throw config
			-- (grenade_projectile_locomotion_templates.lua:7-61) and the aim action's
			-- release chain (grenade_weapon_template_generator.lua:298-322).
			local item = "content/items/weapons/player/grenade_frag"
			GrenadeAim.prime_weapon_templates({
				frag_grenade = {
					name = "frag_grenade",
					actions = {
						action_aim = {
							kind = "aim_projectile",
							allowed_chain_actions = {
								aim_released = { action_name = "action_throw_grenade", chain_time = 0.1 },
							},
						},
					},
					projectile_template = {
						item_name = item,
						locomotion_template = {
							integrator_parameters = { gravity = 12.5 },
							trajectory_parameters = {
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
				},
			})
			GrenadeAim.wire({
				equipped_grenade_ability = function()
					return mock_ability_extension, { name = "veteran_frag_grenade", inventory_item_name = item }
				end,
			})

			local saved_vector3 = rawget(_G, "Vector3")
			local saved_quaternion = rawget(_G, "Quaternion")
			local saved_require = rawget(_G, "require")
			local atan2 = math.atan2 or math.atan

			local vec_mt = {}
			local function vec(x, y, z)
				return setmetatable({ x = x, y = y, z = z }, vec_mt)
			end
			vec_mt.__add = function(a, b)
				return vec(a.x + b.x, a.y + b.y, a.z + b.z)
			end
			vec_mt.__sub = function(a, b)
				return vec(a.x - b.x, a.y - b.y, a.z - b.z)
			end
			local function length(v)
				return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
			end
			-- Stingray axes: x right, y forward, z up (aim_projectile.lua:11).
			rawset(
				_G,
				"Vector3",
				setmetatable({
					zero = function()
						return vec(0, 0, 0)
					end,
					up = function()
						return vec(0, 0, 1)
					end,
					right = function()
						return vec(1, 0, 0)
					end,
					flat = function(v)
						return vec(v.x, v.y, 0)
					end,
					length_squared = function(v)
						return v.x * v.x + v.y * v.y + v.z * v.z
					end,
					normalize = function(v)
						local l = length(v)
						return vec(v.x / l, v.y / l, v.z / l)
					end,
				}, {
					__call = function(_, x, y, z)
						return vec(x, y, z)
					end,
				})
			)

			local function quat(x, y, z, w)
				return { x = x, y = y, z = z, w = w }
			end
			local function axis_angle(axis, angle)
				local s = math.sin(angle * 0.5)
				return quat(axis.x * s, axis.y * s, axis.z * s, math.cos(angle * 0.5))
			end
			local function multiply(a, b)
				return quat(
					a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
					a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
					a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
					a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
				)
			end
			local function rotate(q, v)
				local p = multiply(multiply(q, quat(v.x, v.y, v.z, 0)), quat(-q.x, -q.y, -q.z, q.w))
				return vec(p.x, p.y, p.z)
			end
			rawset(
				_G,
				"Quaternion",
				setmetatable({
					multiply = multiply,
					rotate = rotate,
					look = function(direction)
						-- Forward (+y) onto `direction`: yaw about +z, then pitch about local +x.
						local yaw = atan2(-direction.x, direction.y)
						local pitch = math.asin(direction.z / length(direction))
						return multiply(axis_angle(vec(0, 0, 1), yaw), axis_angle(vec(1, 0, 0), pitch))
					end,
				}, {
					__call = function(_, axis, angle)
						return axis_angle(axis, angle)
					end,
				})
			)

			-- Stationary-target branch of Trajectory.angle_to_hit_moving_target
			-- (trajectory.lua:41-67).
			local trajectory_calls = {}
			local mock_trajectory = {
				angle_to_hit_moving_target = function(from, target, speed, _velocity, gravity, _accuracy, use_greatest)
					trajectory_calls[#trajectory_calls + 1] = { from = from, speed = speed }
					local flat_distance = length(vec(target.x - from.x, target.y - from.y, 0))
					local height = target.z - from.z
					local speed_sq = speed * speed
					local root = math.sqrt(
						speed_sq * speed_sq
							- gravity * (gravity * flat_distance * flat_distance + 2 * height * speed_sq)
					)
					local angle1 = math.atan((speed_sq + root) / (gravity * flat_distance))
					local angle2 = math.atan((speed_sq - root) / (gravity * flat_distance))
					return use_greatest and math.max(angle1, angle2) or math.min(angle1, angle2), target
				end,
			}
			rawset(_G, "require", function(path)
				if path == "scripts/utilities/trajectory" then
					return mock_trajectory
				end
				return saved_require(path)
			end)

			local eye = vec(0, 0, 1.6)
			local target = vec(12, 5, 0)
			_G.POSITION_LOOKUP[unit] = vec(0, 0, 0)
			_G.POSITION_LOOKUP.enemy_1 = target
			S.component_state_by_name.first_person = { position = eye }

			local projectile_data =
				GrenadeAim.resolve_grenade_projectile_data(unit, "veteran_frag_grenade", "aim_released")
			local rotation = GrenadeAim.solve_ballistic_rotation(unit, "enemy_1", projectile_data)

			-- Replay the engine throw: first-person position plus the forward offset
			-- applied twice, launched along the look direction at the charged speed
			-- (action_throw_grenade.lua:96-113, aim_projectile.lua:7-31).
			-- The release chains 0.1 s into the aim: lerp(15, 30, 0.1 / 0.5).
			local speed = 15 + (30 - 15) * (0.1 / 0.5)
			local launch = eye + rotate(rotation, vec(0, 2, 0))
			local direction = rotate(rotation, vec(0, 1, 0))
			local flight_t = length(vec(target.x - launch.x, target.y - launch.y, 0))
				/ (speed * length(vec(direction.x, direction.y, 0)))
			local landing = vec(
				launch.x + direction.x * speed * flight_t,
				launch.y + direction.y * speed * flight_t,
				launch.z + direction.z * speed * flight_t - 0.5 * 12.5 * flight_t * flight_t
			)

			rawset(_G, "Vector3", saved_vector3)
			rawset(_G, "Quaternion", saved_quaternion)
			rawset(_G, "require", saved_require)

			assert.equals("modelled", projectile_data.speed_source)
			assert.near(0.1, projectile_data.hold_s, 1e-9)
			assert.near(speed, projectile_data.speed, 1e-9)
			assert.near(1.6, trajectory_calls[1].from.z, 1e-9)
			assert.near(speed, trajectory_calls[#trajectory_calls].speed, 1e-9)
			assert.is_true(length(landing - target) <= 0.1)
		end)

		describe("live aim speed", function()
			local item = "content/items/weapons/player/grenade_frag"

			before_each(function()
				-- Shape of grenade_weapon_template_generator.lua:279-345.
				GrenadeAim.prime_weapon_templates({
					frag_grenade = {
						name = "frag_grenade",
						actions = {
							action_wield = { kind = "wield" },
							action_aim = {
								kind = "aim_projectile",
								allowed_chain_actions = {
									aim_released = { action_name = "action_throw_grenade", chain_time = 0.1 },
								},
							},
							action_throw_grenade = { kind = "throw_grenade" },
							action_unwield_to_previous = { kind = "unwield_to_previous" },
						},
						projectile_template = {
							item_name = item,
							locomotion_template = {
								integrator_parameters = { gravity = 12.5 },
								trajectory_parameters = {
									throw = {
										offset_forward = 1,
										speed_charge_duration = 0.5,
										speed_initial = 15,
										speed_maximal = 30,
									},
								},
							},
						},
					},
				})
				GrenadeAim.wire({
					equipped_grenade_ability = function()
						return mock_ability_extension, { name = "veteran_frag_grenade", inventory_item_name = item }
					end,
				})
				-- weapon_action and action_aim_projectile fields:
				-- player_unit_data_component_config.lua:800-815,883-889.
				S.component_state_by_name.weapon_action = {
					template_name = "frag_grenade",
					slot_name = "slot_grenade_ability",
					current_action_name = "action_aim",
					previous_action_name = "action_wield",
				}
				S.component_state_by_name.action_aim_projectile = { speed = 27 }
			end)

			it("uses the engine's live aim speed while the aim action runs", function()
				local projectile_data =
					GrenadeAim.resolve_grenade_projectile_data(unit, "veteran_frag_grenade", "aim_released")

				assert.equals(27, projectile_data.speed)
				assert.equals("live", projectile_data.speed_source)
			end)

			it("keeps the live aim speed during the throw that chained from the aim", function()
				S.component_state_by_name.weapon_action.current_action_name = "action_throw_grenade"
				S.component_state_by_name.weapon_action.previous_action_name = "action_aim"

				local projectile_data =
					GrenadeAim.resolve_grenade_projectile_data(unit, "veteran_frag_grenade", "aim_released")

				assert.equals(27, projectile_data.speed)
				assert.equals("live", projectile_data.speed_source)
			end)

			it("ignores a stale aim speed when the aim action is not running", function()
				S.component_state_by_name.weapon_action.current_action_name = "action_wield"
				S.component_state_by_name.weapon_action.previous_action_name = "action_unwield_to_previous"

				local projectile_data =
					GrenadeAim.resolve_grenade_projectile_data(unit, "veteran_frag_grenade", "aim_released")

				assert.equals("modelled", projectile_data.speed_source)
				assert.near(15 + (30 - 15) * (0.1 / 0.5), projectile_data.speed, 1e-9)
			end)

			it("ignores the aim speed when the weapon action is on another slot", function()
				S.component_state_by_name.weapon_action.slot_name = "slot_secondary"

				local projectile_data =
					GrenadeAim.resolve_grenade_projectile_data(unit, "veteran_frag_grenade", "aim_released")

				assert.equals("modelled", projectile_data.speed_source)
			end)

			it("re-aims with the live speed after the release is queued and logs the source", function()
				S.debug_enabled_result = true
				local solved_speeds = {}
				GrenadeFallback.wire({
					build_context = function()
						return { num_nearby = 3, target_enemy = "enemy_1" }
					end,
					evaluate_grenade_heuristic = function()
						return true, "grenade_frag_horde"
					end,
					equipped_grenade_ability = function()
						return mock_ability_extension, { name = "veteran_frag_grenade", inventory_item_name = item }
					end,
					solve_ballistic_rotation = function(_unit, _aim_unit, projectile_data)
						solved_speeds[#solved_speeds + 1] = projectile_data.speed
						return { yaw = 1, pitch = 2 }
					end,
				})
				-- The engine is still in action_wield while the bot works through its stages.
				S.component_state_by_name.weapon_action.current_action_name = "action_wield"
				advance_to_stage("wait_unwield")
				assert.equals("wait_unwield", S.grenade_state_by_unit[unit].stage)

				S.component_state_by_name.weapon_action.current_action_name = "action_aim"
				solved_speeds = {}
				S.mock_time = S.mock_time + 0.05
				GrenadeFallback.try_queue(unit, S.blackboard)

				assert.same({ 27 }, solved_speeds)
				assert.truthy(find_debug_log("grenade aim ballistic for veteran_frag_grenade (speed=27.0 live)"))
			end)
		end)
	end)

	describe("record_charge_event", function()
		it("records grenade charge event", function()
			GrenadeFallback.record_charge_event(unit, "frag_grenade", 5.0)
			assert.truthy(S.last_grenade_charge_event_by_unit[unit])
			assert.equals("frag_grenade", S.last_grenade_charge_event_by_unit[unit].grenade_name)
			assert.equals(5.0, S.last_grenade_charge_event_by_unit[unit].fixed_t)
		end)
	end)
end)

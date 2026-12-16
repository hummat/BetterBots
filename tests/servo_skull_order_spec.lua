local test_helper = require("tests.test_helper")

local SKULL_ABILITY_PATH = "scripts/utilities/companion/companion_servo_skull_ability"

-- Independent replay of BallisticRaycast.cast (ballistic_raycast.lua:9-38) with the
-- MultiTargetingActionModule arguments (multi_targeting_action_module.lua:52-61), against a
-- flat floor at `floor_z`. Returns the flat landing distance for a first-person pitch.
local function engine_landing_distance(pitch, eye_z, floor_z)
	local angle = pitch + math.pi / 16
	local time_step = 2 / 5
	local vx, vz = 12.5 * math.cos(angle), 12.5 * math.sin(angle)
	local x, z = 0, eye_z
	for _ = 1, 5 do
		local nx, nz = x + vx * time_step, z + vz * time_step
		if nz <= floor_z then
			return x + (nx - x) * (z - floor_z) / (z - nz)
		end
		vz = vz - 19.64 * time_step
		x, z = nx, nz
	end
	return nil
end

describe("servo_skull_order", function()
	local ServoSkullOrder
	local bot, ally, far_ally, enemy, inject_skull, flamer_skull
	local now, debug_keys, queued, aim_calls, charge_events, grenade_enabled
	local special_rules, skulls, remaining_charges, context, inject_valid, skull_ready
	local components, saved_globals

	local function unit_label(unit)
		return type(unit) == "table" and unit.name or tostring(unit)
	end

	local function has_log(prefix)
		for i = 1, #debug_keys do
			if debug_keys[i]:sub(1, #prefix) == prefix then
				return true
			end
		end
		return false
	end

	local function inputs()
		local names = {}
		for i = 1, #queued do
			names[i] = queued[i].component .. ":" .. queued[i].input
		end
		return names
	end

	local function step(dt)
		now = now + (dt or 0)
		ServoSkullOrder.update(bot, { behavior = {} })
	end

	before_each(function()
		bot = { name = "bot" }
		ally = { name = "ally" }
		far_ally = { name = "far_ally" }
		enemy = { name = "enemy" }
		inject_skull = { name = "inject_skull" }
		flamer_skull = { name = "flamer_skull" }
		now = 10
		debug_keys = {}
		queued = {}
		aim_calls = {}
		charge_events = {}
		grenade_enabled = true
		special_rules = { cryptic_servo_skull_inject_ally = true }
		skulls = { cryptic_servo_skull_inject_ally = inject_skull, cryptic_servo_skull_flamethrower = flamer_skull }
		remaining_charges = 3
		context = test_helper.make_context()
		-- Stand-ins for the engine's validators: inject_valid[ally] says whether the ally's
		-- character state passes validate_target_func_inject_ally_ability.
		inject_valid = { [ally] = true, [far_ally] = true }
		skull_ready = { [inject_skull] = true, [flamer_skull] = true }
		components = {
			grenade_ability_action = { current_action_name = "none" },
			action_module_ability_target_finder = {},
			action_module_position_finder = { position_valid = false },
			first_person = { position = { x = 0, y = 0, z = 1.6 } },
		}

		saved_globals = {
			ScriptUnit = rawget(_G, "ScriptUnit"),
			Managers = rawget(_G, "Managers"),
			POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP"),
			Vector3 = rawget(_G, "Vector3"),
			Quaternion = rawget(_G, "Quaternion"),
		}

		local ability_extension = test_helper.make_player_ability_extension({
			equipped_abilities = { grenade_ability = { name = "cryptic_servo_skull_order" } },
			remaining_ability_charges = function()
				return remaining_charges
			end,
		})
		local extensions = {
			[bot] = {
				unit_data_system = test_helper.make_player_unit_data_extension(components),
				talent_system = test_helper.make_player_talent_extension({ special_rules = special_rules }),
				companion_spawner_system = test_helper.make_companion_spawner_extension({
					overrides = {
						spawned_unit_lookup = function(_, rule)
							return skulls[rule]
						end,
					},
				}),
				ability_system = ability_extension,
				action_input_system = test_helper.make_player_action_input_extension({
					bot_queue_action_input = function(_, component, input)
						queued[#queued + 1] = { component = component, input = input }
					end,
				}),
				input_system = test_helper.make_player_input_extension({
					bot_unit_input = test_helper.make_bot_unit_input({
						set_aiming = function(_, aiming, soft, use_rotation)
							aim_calls[#aim_calls + 1] = { aiming = aiming, soft = soft, use_rotation = use_rotation }
						end,
						set_aim_rotation = function(_, rotation)
							aim_calls[#aim_calls + 1] = { rotation = rotation }
						end,
					}),
				}),
			},
		}
		_G.ScriptUnit = test_helper.make_script_unit_mock(extensions)
		local side = { valid_player_units = { bot, ally, far_ally } }
		local side_system = test_helper.make_side_system_double({ side_by_unit = { [bot] = side } })
		_G.Managers = {
			state = {
				extension = {
					system = function(_, name)
						return name == "side_system" and side_system or nil
					end,
				},
			},
		}
		_G.POSITION_LOOKUP = {
			[bot] = { x = 0, y = 0, z = 0 },
			[ally] = { x = 0, y = 12, z = 0 },
			[far_ally] = { x = 0, y = 30, z = 0 },
			[enemy] = { x = 7, y = 0, z = 0 },
		}
		_G.Vector3 = setmetatable({
			up = function()
				return { x = 0, y = 0, z = 1 }
			end,
			right = function()
				return { x = 1, y = 0, z = 0 }
			end,
		}, {
			__call = function(_, x, y, z)
				return { x = x, y = y, z = z }
			end,
		})
		-- Quaternion(axis, angle), Quaternion.look and Quaternion.multiply as composed in
		-- ballistic_raycast.lua:17 and bot_unit_input.lua:188-196.
		_G.Quaternion = setmetatable({
			look = function(direction)
				return { look = direction }
			end,
			multiply = function(a, b)
				return { look = a.look, pitch = b.angle }
			end,
		}, {
			__call = function(_, axis, angle)
				return { axis = axis, angle = angle }
			end,
		})
		package.loaded[SKULL_ABILITY_PATH] = {
			-- companion_servo_skull_ability.lua:328 (target_unit, ability_extension, companion_unit)
			validate_target_func_inject_ally_ability = function(target_unit, _, companion_unit)
				return companion_unit == inject_skull
					and skull_ready[companion_unit] == true
					and inject_valid[target_unit] == true
			end,
			-- companion_servo_skull_ability.lua:266 (position_valid, ability_extension, companion_unit)
			validate_target_func_flamethrower_ability = function(position_valid, _, companion_unit)
				return skull_ready[companion_unit] == true and remaining_charges >= 1 and position_valid
			end,
		}

		ServoSkullOrder = dofile("scripts/mods/BetterBots/servo_skull_order.lua")
		ServoSkullOrder.init({
			debug_log = function(key)
				debug_keys[#debug_keys + 1] = key
			end,
			unit_label = unit_label,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return now
			end,
			equipped_grenade_ability = function(unit)
				local exts = extensions[unit]
				local ext = exts and exts.ability_system
				return ext, ext and ext._equipped_abilities.grenade_ability
			end,
			is_grenade_enabled = function(name)
				assert.equals("cryptic_servo_skull_order", name)
				return grenade_enabled
			end,
			is_suppressed = function()
				return false
			end,
			build_context = function()
				return context
			end,
			has_line_of_sight = function()
				return true
			end,
			last_grenade_charge_event_by_unit = charge_events,
		})
	end)

	after_each(function()
		for name, value in pairs(saved_globals) do
			_G[name] = value
		end
		package.loaded[SKULL_ABILITY_PATH] = nil
	end)

	describe("inject ally", function()
		it("orders the inject skull onto the nearest downed ally and confirms the charge", function()
			step(0)
			assert.same({ "grenade_ability_action:aim_pressed" }, inputs())
			assert.equals(ally, ServoSkullOrder.seed_target_unit(bot))
			assert.is_true(has_log("servo_skull_order:press:inject_ally:bot"))

			-- action_aim runs, but the engine has not picked the ally yet: keep holding.
			components.grenade_ability_action.current_action_name = "action_aim"
			components.grenade_ability_action.start_t = now
			step(0.2)
			assert.equals(1, #queued)

			components.action_module_ability_target_finder.target_unit_1 = ally
			step(0.02)
			assert.same({ "grenade_ability_action:aim_pressed", "grenade_ability_action:aim_released" }, inputs())
			assert.is_nil(ServoSkullOrder.seed_target_unit(bot))
			assert.is_true(has_log("servo_skull_order:release:inject_ally:bot"))

			charge_events[bot] = { grenade_name = "cryptic_servo_skull_order", fixed_t = now }
			step(0.02)
			assert.is_true(has_log("servo_skull_order:charge:inject_ally:bot"))
			assert.is_false(ServoSkullOrder.is_sequence_active(bot))
		end)

		it("skips allies the engine validator rejects and allies beyond the 25 m target range", function()
			inject_valid[ally] = false
			step(0)
			assert.same({}, inputs())
			assert.is_true(has_log("servo_skull_order:hold:no_disabled_ally:bot"))
		end)

		it("cancels with block_cancel when the engine never confirms the ally", function()
			step(0)
			components.grenade_ability_action.current_action_name = "action_aim"
			components.grenade_ability_action.start_t = now
			step(0.5)
			step(0.6)
			assert.same({ "grenade_ability_action:aim_pressed", "grenade_ability_action:block_cancel" }, inputs())
			assert.is_true(has_log("servo_skull_order:cancel:aim_timeout:bot"))
		end)

		it("cancels when the ally stops needing help mid-aim", function()
			step(0)
			components.grenade_ability_action.current_action_name = "action_aim"
			components.grenade_ability_action.start_t = now
			inject_valid[ally] = false
			step(0.2)
			assert.same({ "grenade_ability_action:aim_pressed", "grenade_ability_action:block_cancel" }, inputs())
			assert.is_true(has_log("servo_skull_order:cancel:target_invalid:bot"))
		end)

		it("retries the cancel after minimum_hold_time when the aim timeout fires early in the action", function()
			step(0)
			step(0.95)
			components.grenade_ability_action.current_action_name = "action_aim"
			components.grenade_ability_action.start_t = now
			step(0.06)
			assert.is_true(has_log("servo_skull_order:cancel:aim_timeout:bot"))
			-- 0.06 s into action_aim: a block_cancel now would be dropped unread.
			assert.same({ "grenade_ability_action:aim_pressed" }, inputs())

			step(0.05)
			assert.same({ "grenade_ability_action:aim_pressed", "grenade_ability_action:block_cancel" }, inputs())
			assert.is_true(has_log("servo_skull_order:orphan_cancel:bot"))
		end)

		it("cancels an action_aim left running after a release the engine dropped", function()
			step(0)
			components.grenade_ability_action.current_action_name = "action_aim"
			components.grenade_ability_action.start_t = now
			components.action_module_ability_target_finder.target_unit_1 = ally
			step(0.2)
			assert.same({ "grenade_ability_action:aim_pressed", "grenade_ability_action:aim_released" }, inputs())

			-- Released, but action_aim never chained into the start action.
			step(0.1)
			assert.equals(2, #queued)
			step(0.15)
			assert.same({
				"grenade_ability_action:aim_pressed",
				"grenade_ability_action:aim_released",
				"grenade_ability_action:block_cancel",
			}, inputs())
			assert.is_true(has_log("servo_skull_order:orphan_cancel:bot"))
		end)
	end)

	describe("inject ally targets", function()
		-- Ally half of validate_target_func_inject_ally_ability (companion_servo_skull_ability.lua:365-389):
		-- REQUIRES_ALLIED_INTERACTION_HELP (player_unit_status.lua:35-40), minus ledge hanging
		-- (:213-215), minus an assist already in progress (assisted_state_input.in_progress, :234-235).
		local REQUIRES_HELP = { hogtied = true, knocked_down = true, ledge_hanging = true, netted = true }

		local function set_ally_state(unit, state_name, assist_in_progress)
			inject_valid[unit] = REQUIRES_HELP[state_name] == true
				and state_name ~= "ledge_hanging"
				and not assist_in_progress
		end

		for _, state_name in ipairs({ "knocked_down", "netted", "hogtied" }) do
			it("sends the skull to a " .. state_name .. " ally", function()
				set_ally_state(ally, state_name, false)
				set_ally_state(far_ally, "walking", false)
				step(0)
				assert.same({ "grenade_ability_action:aim_pressed" }, inputs())
				assert.equals(ally, ServoSkullOrder.seed_target_unit(bot))
			end)
		end

		for _, case in ipairs({
			{ state = "ledge_hanging", assisted = false },
			{ state = "walking", assisted = false },
			{ state = "knocked_down", assisted = true },
		}) do
			it("holds for a " .. case.state .. (case.assisted and " ally already being revived" or " ally"), function()
				set_ally_state(ally, case.state, case.assisted)
				set_ally_state(far_ally, "walking", false)
				step(0)
				assert.same({}, inputs())
				assert.is_true(has_log("servo_skull_order:hold:no_disabled_ally:bot"))
			end)
		end

		it("passes over a nearer ledge-hanging ally for a netted one in range", function()
			local netted_ally = { name = "netted_ally" }
			POSITION_LOOKUP[netted_ally] = { x = 0, y = 20, z = 0 }
			table.insert(
				Managers.state.extension:system("side_system").side_by_unit[bot].valid_player_units,
				netted_ally
			)
			set_ally_state(ally, "ledge_hanging", false)
			set_ally_state(netted_ally, "netted", false)
			set_ally_state(far_ally, "knocked_down", false)
			step(0)
			assert.equals(netted_ally, ServoSkullOrder.seed_target_unit(bot))
		end)
	end)

	describe("flamer", function()
		before_each(function()
			special_rules.cryptic_servo_skull_flamethrower = true
			inject_valid[ally] = false
			inject_valid[far_ally] = false
			context = test_helper.make_context({ target_enemy = enemy, num_nearby = 6 })
		end)

		it("aims the stepped cast onto a horde target and releases once the engine position lands there", function()
			step(0)
			assert.same({ "grenade_ability_action:aim_pressed" }, inputs())
			assert.same({ aiming = true, soft = false, use_rotation = true }, aim_calls[1])
			local rotation = aim_calls[2].rotation
			assert.same({ x = 7, y = 0, z = 0 }, rotation.look)

			components.grenade_ability_action.current_action_name = "action_aim"
			components.grenade_ability_action.start_t = now
			components.action_module_position_finder.position_valid = true
			components.action_module_position_finder.position = { x = 0, y = 7, z = 2 }
			step(0.2)
			assert.equals(1, #queued)

			components.action_module_position_finder.position = { x = 6.5, y = 0.4, z = 2 }
			step(0.02)
			assert.same({ "grenade_ability_action:aim_pressed", "grenade_ability_action:aim_released" }, inputs())
			assert.is_true(has_log("servo_skull_order:release:flamer:bot"))

			charge_events[bot] = { grenade_name = "cryptic_servo_skull_order", fixed_t = now }
			step(0.02)
			assert.is_true(has_log("servo_skull_order:charge:flamer:bot"))
			assert.same({ aiming = false, soft = false, use_rotation = false }, aim_calls[#aim_calls])
		end)

		it("holds a low-value target", function()
			context = test_helper.make_context({ target_enemy = enemy, num_nearby = 1 })
			step(0)
			assert.same({}, inputs())
			assert.is_true(has_log("servo_skull_order:hold:low_value:bot"))
		end)

		it("holds a target past the cast's reach", function()
			POSITION_LOOKUP[enemy] = { x = 15, y = 0, z = 0 }
			step(0)
			assert.same({}, inputs())
			assert.is_true(has_log("servo_skull_order:hold:out_of_reach:bot"))
		end)

		it("keeps the last charge for a downed ally while the inject skull is ready", function()
			remaining_charges = 1
			step(0)
			assert.same({}, inputs())
			assert.is_true(has_log("servo_skull_order:hold:flamer_reserve_for_inject:bot"))
		end)

		-- Live run 2026-12-03 21:13:48: the order was cancelled (too_close) 57 ms after
		-- aim_pressed was queued, before the engine had started action_aim. The press then
		-- started an infinite action_aim nobody owned.
		it("cancels an action_aim that a queued press starts after the order was cancelled", function()
			step(0)
			assert.same({ "grenade_ability_action:aim_pressed" }, inputs())

			POSITION_LOOKUP[enemy] = { x = 2, y = 0, z = 0 }
			step(0.057)
			assert.is_true(has_log("servo_skull_order:cancel:too_close:bot"))
			assert.is_false(ServoSkullOrder.is_sequence_active(bot))
			assert.same({ "grenade_ability_action:aim_pressed" }, inputs())

			-- The queued press starts action_aim a few frames later (start_t is the fixed frame it began).
			step(0.033)
			components.grenade_ability_action.current_action_name = "action_aim"
			components.grenade_ability_action.start_t = now
			step(0.033)
			-- Still inside minimum_hold_time: the engine would ignore and drop a block_cancel.
			assert.same({ "grenade_ability_action:aim_pressed" }, inputs())

			step(0.1)
			assert.same({ "grenade_ability_action:aim_pressed", "grenade_ability_action:block_cancel" }, inputs())
			assert.is_true(has_log("servo_skull_order:orphan_cancel:bot"))

			-- The engine dropped that cancel: resend on the next fixed frame until action_aim ends.
			step(0.033)
			assert.equals(3, #queued)
			assert.equals("block_cancel", queued[3].input)

			components.grenade_ability_action.current_action_name = "none"
			step(0.033)
			assert.equals(3, #queued)
		end)
	end)

	it("does nothing when enable_servo_skull_order is off", function()
		grenade_enabled = false
		step(0)
		assert.same({}, inputs())
		assert.is_true(has_log("servo_skull_order:disabled:bot"))
	end)

	describe("launch solver", function()
		for _, case in ipairs({
			{ distance = 4, eye_z = 1.6, floor_z = 0 },
			{ distance = 7, eye_z = 1.6, floor_z = 0 },
			{ distance = 10.5, eye_z = 1.6, floor_z = 0 },
			{ distance = 8, eye_z = 1.6, floor_z = 2.5 },
			{ distance = 6, eye_z = 1.6, floor_z = -3 },
		}) do
			local name =
				string.format("lands the engine cast within 0.05 m at %.1f m, floor %.1f", case.distance, case.floor_z)
			it(name, function()
				local alpha = ServoSkullOrder.solve_launch_angle(case.distance, case.floor_z - case.eye_z)
				assert.is_not_nil(alpha)
				local landing =
					engine_landing_distance(ServoSkullOrder.aim_pitch_for_launch_angle(alpha), case.eye_z, case.floor_z)
				assert.is_true(math.abs(landing - case.distance) < 0.05, tostring(landing))
			end)
		end

		it("reports targets the 2 s cast cannot reach", function()
			local alpha, reason = ServoSkullOrder.solve_launch_angle(14, -1.6)
			assert.is_nil(alpha)
			assert.equals("out_of_reach", reason)
		end)
	end)
end)

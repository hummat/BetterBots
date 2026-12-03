-- luacheck: globals ScriptUnit Managers POSITION_LOOKUP Vector3 Quaternion
-- Skitarii targeted servo-skull order (`cryptic_servo_skull_order`, #113).
-- The talents cryptic_servo_skull_inject_ally / cryptic_flamethrower swap the blitz to
-- this ability (cryptic_talents.lua:670-778). Its template is a hold-and-release target
-- finder on grenade_ability_action (ability_templates/cryptic_servo_skull_order.lua):
-- aim_pressed starts action_aim, aim_released chains into
-- CompanionServoSkullAbility.start_order_ability, which sends the inject skull to
-- target_unit_1 or the flamer skull to the ground position, and spends the charge there
-- (companion_servo_skull_ability.lua:39-79, :229-264, :305-326).
--
-- Bots drive it directly (no slot wield, same as the arbites whistle):
--   * inject ally: the smart-targeting hook seeds the chosen ally into
--     targeting_data.unit while this module aims (seed_target_unit below);
--   * flamer: the module aims the bot's first-person pitch so the engine's ballistic
--     cast (multi_targeting_action_module.lua:52-61) lands on the chosen enemy.
-- The release is queued only once the engine's own target components confirm the
-- target, and the charge spend comes back through charge_tracker.
local M = {}

local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _equipped_grenade_ability
local _is_grenade_enabled
local _is_suppressed
local _build_context
local _has_line_of_sight
local _last_grenade_charge_event_by_unit
local _servo_skull_ability

local GRENADE_NAME = "cryptic_servo_skull_order"
local COMPONENT = "grenade_ability_action"
local AIM_ACTION = "action_aim"
local SERVO_SKULL_ABILITY_PATH = "scripts/utilities/companion/companion_servo_skull_ability"
-- special_rules_settings.lua:5 builds special_rules with table.enum, so each rule's value is its name.
local RULE_INJECT_ALLY = "cryptic_servo_skull_inject_ally"
local RULE_FLAMETHROWER = "cryptic_servo_skull_flamethrower"
-- target_servo_skull_target.precision_target.max_range (smart_targeting_templates.lua:537-565)
-- = CompanionServoSkullSettings.max_target_distance_range (companion_servo_skull_settings.lua:21).
-- smart_target_targeting_action_module.lua:60-66 compares squared distance with it.
local INJECT_MAX_RANGE = 25
local INJECT_MAX_RANGE_SQ = INJECT_MAX_RANGE * INJECT_MAX_RANGE

-- BallisticRaycast.cast arguments in MultiTargetingActionModule.fixed_update
-- (multi_targeting_action_module.lua:52-61): 5 steps over 2 s, speed 12.5, launch tilt
-- pi/16 above the first-person rotation, gravity -19.64. The cast steps explicitly
-- (ballistic_raycast.lua:21-35), so the analytic parabola misses by metres; the solver
-- below replays the same steps.
local CAST_STEPS = 5
local CAST_TIME = 2
local CAST_SPEED = 12.5
local CAST_ANGLE = math.pi / 16
local CAST_GRAVITY = 19.64
local SOLVE_MIN_ANGLE = -1.2
local SOLVE_MAX_ANGLE = 0.7
local SOLVE_ITERATIONS = 24
-- The landing range of the cast tops out near 12 m on flat ground.
local FLAMER_MIN_RANGE = 3
local FLAMER_MAX_RANGE = 11
local FLAMER_HORDE_COUNT = 5
-- The engine adds 2 m above the hit (multi_targeting_action_module.lua:79); we compare flat.
local FLAMER_LANDING_TOLERANCE = 2.5

-- action_aim has minimum_hold_time 0.1 (cryptic_servo_skull_order.lua:58-85). Its stop_input
-- block_cancel is ignored until then (action_handler.lua:1019-1026) and, with buffer_time 0
-- (cryptic_servo_skull_order.lua:31-32), dropped from the queue on the next frame
-- (action_input_parser.lua:697-708). A cancel only counts once the hold has passed.
local ENGINE_MIN_HOLD_S = 0.1
local MIN_HOLD_S = 0.15
-- aim_pressed buffers 0.2 s (cryptic_servo_skull_order.lua:12-13); past that the engine has
-- started action_aim or dropped the press. aim_released buffers 0.1 s (:21-22).
local PRESS_SETTLE_S = 0.3
local RELEASE_SETTLE_S = 0.2
local AIM_TIMEOUT_S = 1.0
local CHARGE_TIMEOUT_S = 1.0
local IDLE_INTERVAL_S = 0.25
local RETRY_COOLDOWN_S = 1.0
local SUCCESS_COOLDOWN_S = 2.0

local _state_by_unit = setmetatable({}, { __mode = "k" })

local function _log(key, unit, fixed_t, message)
	_debug_log("servo_skull_order:" .. key .. ":" .. _unit_label(unit), fixed_t, message)
end

local function _skull_ability()
	if not _servo_skull_ability then
		_servo_skull_ability = require(SERVO_SKULL_ABILITY_PATH)
	end

	return _servo_skull_ability
end

-- Flat distance at which the engine's stepped cast crosses height `height_delta`
-- (relative to the eye) on its way down, for launch angle `alpha`. Mirrors
-- ballistic_raycast.lua:19-35 without geometry; nil when it never comes down to that
-- height within the cast.
function M.landing_distance(alpha, height_delta)
	local time_step = CAST_TIME / CAST_STEPS
	local velocity_flat = CAST_SPEED * math.cos(alpha)
	local velocity_z = CAST_SPEED * math.sin(alpha)
	local x, z = 0, 0

	for _ = 1, CAST_STEPS do
		local next_x = x + velocity_flat * time_step
		local next_z = z + velocity_z * time_step
		if z > height_delta and next_z <= height_delta then
			return x + (next_x - x) * (z - height_delta) / (z - next_z)
		end
		velocity_z = velocity_z - CAST_GRAVITY * time_step
		x, z = next_x, next_z
	end

	return nil
end

-- Launch angle whose cast lands `flat_distance` away at `height_delta`, or nil plus a reason.
function M.solve_launch_angle(flat_distance, height_delta)
	local far = M.landing_distance(SOLVE_MAX_ANGLE, height_delta)
	if not far or far < flat_distance then
		return nil, "out_of_reach"
	end

	local near = M.landing_distance(SOLVE_MIN_ANGLE, height_delta) or 0
	if near > flat_distance then
		return nil, "too_close"
	end

	local low, high = SOLVE_MIN_ANGLE, SOLVE_MAX_ANGLE
	for _ = 1, SOLVE_ITERATIONS do
		local mid = (low + high) * 0.5
		if (M.landing_distance(mid, height_delta) or 0) < flat_distance then
			low = mid
		else
			high = mid
		end
	end

	return (low + high) * 0.5
end

-- First-person pitch to hold so the cast's launch angle equals `alpha`: the engine tilts
-- the first-person rotation up by CAST_ANGLE about its right axis (ballistic_raycast.lua:17).
function M.aim_pitch_for_launch_angle(alpha)
	return alpha - CAST_ANGLE
end

local function _bot_unit_input(unit)
	local input_extension = ScriptUnit.has_extension(unit, "input_system")

	return input_extension and input_extension:bot_unit_input() or nil
end

local function _queue_input(unit, input_name)
	local action_input_extension = ScriptUnit.has_extension(unit, "action_input_system")
	if not action_input_extension then
		return false
	end

	action_input_extension:bot_queue_action_input(COMPONENT, input_name, nil)

	return true
end

local function _clear_aim(unit, state)
	if state.aiming_set then
		local bot_unit_input = _bot_unit_input(unit)
		if bot_unit_input then
			bot_unit_input:set_aiming(false, false, false)
		end
		state.aiming_set = nil
	end
end

local function _reset(unit, state, next_try_t)
	_clear_aim(unit, state)
	state.stage = nil
	state.mode = nil
	state.target_unit = nil
	state.reason = nil
	state.press_t = nil
	state.deadline_t = nil
	state.release_t = nil
	state.next_try_t = next_try_t
end

local function _flat_offset(from, to)
	local dx = to.x - from.x
	local dy = to.y - from.y

	return dx, dy, math.sqrt(dx * dx + dy * dy), to.z - from.z
end

-- Returns the wanted first-person rotation toward the enemy's feet, or nil plus a reason.
local function _flamer_rotation(unit_data_extension, target_unit)
	local first_person = unit_data_extension:read_component("first_person")
	local eye_position = first_person and first_person.position
	local target_position = POSITION_LOOKUP[target_unit]
	if not (eye_position and target_position) then
		return nil, "position_missing"
	end

	local dx, dy, flat_distance, height_delta = _flat_offset(eye_position, target_position)
	if flat_distance < FLAMER_MIN_RANGE then
		return nil, "too_close"
	end
	if flat_distance > FLAMER_MAX_RANGE then
		return nil, "out_of_reach"
	end

	local alpha, reason = M.solve_launch_angle(flat_distance, height_delta)
	if not alpha then
		return nil, reason
	end

	local look = Quaternion.look(Vector3(dx, dy, 0), Vector3.up())

	return Quaternion.multiply(look, Quaternion(Vector3.right(), M.aim_pitch_for_launch_angle(alpha))),
		nil,
		flat_distance
end

local function _apply_flamer_aim(unit, state, unit_data_extension)
	local rotation, reason = _flamer_rotation(unit_data_extension, state.target_unit)
	if not rotation then
		return false, reason
	end

	local bot_unit_input = _bot_unit_input(unit)
	if not bot_unit_input then
		return false, "bot_input_missing"
	end

	bot_unit_input:set_aiming(true, false, true)
	bot_unit_input:set_aim_rotation(rotation)
	state.aiming_set = true

	return true
end

local function _nearest_inject_target(unit, ability_extension, skull_unit)
	local extension_manager = Managers.state and Managers.state.extension
	local side_system = extension_manager and extension_manager:system("side_system")
	local side = side_system and side_system.side_by_unit[unit]
	local player_units = side and side.valid_player_units
	local bot_position = POSITION_LOOKUP[unit]
	if not (player_units and bot_position) then
		return nil
	end

	local validate = _skull_ability().validate_target_func_inject_ally_ability
	local best_unit, best_distance_sq
	for i = 1, #player_units do
		local ally_unit = player_units[i]
		local ally_position = ally_unit ~= unit and POSITION_LOOKUP[ally_unit]
		if ally_position then
			local dx = ally_position.x - bot_position.x
			local dy = ally_position.y - bot_position.y
			local dz = ally_position.z - bot_position.z
			local distance_sq = dx * dx + dy * dy + dz * dz
			if
				distance_sq < INJECT_MAX_RANGE_SQ
				and (not best_distance_sq or distance_sq < best_distance_sq)
				and validate(ally_unit, ability_extension, skull_unit)
			then
				best_unit, best_distance_sq = ally_unit, distance_sq
			end
		end
	end

	return best_unit, best_distance_sq and math.sqrt(best_distance_sq) or nil
end

local function _flamer_trigger(context)
	if context.target_is_dormant_daemonhost or context.target_is_near_dormant_daemonhost then
		return nil, "dormant_daemonhost"
	end
	if (context.num_nearby or 0) >= FLAMER_HORDE_COUNT then
		return "horde"
	end
	if context.target_is_elite_special then
		return "elite_special"
	end
	if context.target_is_monster then
		return "monster"
	end

	return nil, "low_value"
end

-- Charges, skull alive and skull following: the engine's flamer validator with a valid
-- position (companion_servo_skull_ability.lua:266-292). The inject validator runs the same
-- checks before the ally ones (:328-389), so this also tells whether the inject skull is free.
local function _skull_ready(skull_unit, ability_extension)
	return _skull_ability().validate_target_func_flamethrower_ability(true, ability_extension, skull_unit) == true
end

-- Picks the order to give: inject a disabled ally first, then the flamer.
-- Returns mode, target_unit, reason; mode nil means hold.
local function _choose_order(unit, blackboard, unit_data_extension, ability_extension)
	local talent_extension = ScriptUnit.has_extension(unit, "talent_system")
	local spawner_extension = ScriptUnit.has_extension(unit, "companion_spawner_system")
	if not (talent_extension and spawner_extension) then
		return nil, nil, "extensions_missing"
	end

	local inject_ready = false
	if talent_extension:has_special_rule(RULE_INJECT_ALLY) then
		local inject_skull = spawner_extension:spawned_unit_lookup(RULE_INJECT_ALLY)
		if inject_skull and _skull_ready(inject_skull, ability_extension) then
			inject_ready = true
			local ally_unit, distance = _nearest_inject_target(unit, ability_extension, inject_skull)
			if ally_unit then
				return "inject_ally", ally_unit, string.format("ally_disabled dist=%.1f", distance or -1)
			end
		end
	end

	if not talent_extension:has_special_rule(RULE_FLAMETHROWER) then
		return nil, nil, inject_ready and "no_disabled_ally" or "inject_skull_unavailable"
	end

	local flamer_skull = spawner_extension:spawned_unit_lookup(RULE_FLAMETHROWER)
	if not (flamer_skull and _skull_ready(flamer_skull, ability_extension)) then
		return nil, nil, "flamer_skull_unavailable"
	end

	-- Keep one charge for a downed ally when the inject skull is ready.
	if inject_ready and ability_extension:remaining_ability_charges("grenade_ability") < 2 then
		return nil, nil, "flamer_reserve_for_inject"
	end

	local context = _build_context(unit, blackboard)
	local target_unit = context and context.target_enemy
	if not target_unit then
		return nil, nil, "no_enemy_target"
	end

	local trigger, hold_reason = _flamer_trigger(context)
	if not trigger then
		return nil, nil, hold_reason
	end

	local rotation, reason, flat_distance = _flamer_rotation(unit_data_extension, target_unit)
	if not rotation then
		return nil, nil, reason
	end

	if not _has_line_of_sight(unit, target_unit) then
		return nil, nil, "no_los"
	end

	return "flamer", target_unit, string.format("%s dist=%.1f", trigger, flat_distance)
end

local function _try_start(unit, blackboard, state, fixed_t)
	local behavior = blackboard and blackboard.behavior
	if behavior and behavior.current_interaction_unit ~= nil then
		return
	end

	local suppressed = _is_suppressed and _is_suppressed(unit)
	if suppressed then
		return
	end

	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local action_component = unit_data_extension and unit_data_extension:read_component(COMPONENT)
	if not action_component or action_component.current_action_name ~= "none" then
		return
	end

	local ability_extension = _equipped_grenade_ability(unit)
	local mode, target_unit, reason = _choose_order(unit, blackboard, unit_data_extension, ability_extension)
	if not mode then
		if _debug_enabled() then
			_log("hold:" .. reason, unit, fixed_t, "servo-skull order held (" .. reason .. ")")
		end
		return
	end

	if mode == "flamer" then
		state.target_unit = target_unit
		local aimed, aim_reason = _apply_flamer_aim(unit, state, unit_data_extension)
		if not aimed then
			if _debug_enabled() then
				_log(
					"hold:" .. tostring(aim_reason),
					unit,
					fixed_t,
					"servo-skull order held (" .. tostring(aim_reason) .. ")"
				)
			end
			_reset(unit, state, fixed_t + RETRY_COOLDOWN_S)
			return
		end
	end

	if not _queue_input(unit, "aim_pressed") then
		_reset(unit, state, fixed_t + RETRY_COOLDOWN_S)
		return
	end

	state.stage = "aiming"
	state.mode = mode
	state.target_unit = target_unit
	state.reason = reason
	state.press_t = fixed_t
	state.pending_press_t = fixed_t
	state.deadline_t = fixed_t + AIM_TIMEOUT_S

	if _debug_enabled() then
		_log(
			"press:" .. mode,
			unit,
			fixed_t,
			"servo-skull order aiming " .. mode .. " at " .. _unit_label(target_unit) .. " (" .. reason .. ")"
		)
	end
end

local function _cancel(unit, state, fixed_t, reason, action_component)
	-- A block_cancel inside minimum_hold_time is dropped unread, and a press still in the
	-- queue starts action_aim later; _sweep_unowned_aim cancels both once the order is reset.
	if
		action_component
		and action_component.current_action_name == AIM_ACTION
		and fixed_t >= action_component.start_t + ENGINE_MIN_HOLD_S
	then
		_queue_input(unit, "block_cancel")
		state.cancel_sent_t = fixed_t
	end
	state.cancel_reason = reason
	if _debug_enabled() then
		_log(
			"cancel:" .. reason,
			unit,
			fixed_t,
			"servo-skull order cancelled "
				.. tostring(state.mode)
				.. " at "
				.. _unit_label(state.target_unit)
				.. " ("
				.. reason
				.. ")"
		)
	end
	_reset(unit, state, fixed_t + RETRY_COOLDOWN_S)
end

-- Returns confirmed, detail. Reads the engine's own target components.
local function _target_confirmed(state, unit_data_extension)
	local target_finder = unit_data_extension:read_component("action_module_ability_target_finder")
	if state.mode == "inject_ally" then
		return target_finder and target_finder.target_unit_1 == state.target_unit, "target_unit_1"
	end

	if target_finder and target_finder.target_unit_1 then
		return false, "ally_target_overrides_ground"
	end

	local position_finder = unit_data_extension:read_component("action_module_position_finder")
	local position = position_finder and position_finder.position_valid and position_finder.position
	local target_position = POSITION_LOOKUP[state.target_unit]
	if not (position and target_position) then
		return false, "position_invalid"
	end

	local _, _, error_distance = _flat_offset(position, target_position)

	return error_distance <= FLAMER_LANDING_TOLERANCE, string.format("landing_error=%.1f", error_distance)
end

local function _update_aiming(unit, state, fixed_t)
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local action_component = unit_data_extension and unit_data_extension:read_component(COMPONENT)
	if not action_component then
		_cancel(unit, state, fixed_t, "unit_data_missing", nil)
		return
	end

	local ability_extension = _equipped_grenade_ability(unit)
	if state.mode == "inject_ally" then
		local spawner_extension = ScriptUnit.has_extension(unit, "companion_spawner_system")
		local skull_unit = spawner_extension and spawner_extension:spawned_unit_lookup(RULE_INJECT_ALLY)
		if
			not (
				skull_unit
				and _skull_ability().validate_target_func_inject_ally_ability(
					state.target_unit,
					ability_extension,
					skull_unit
				)
			)
		then
			_cancel(unit, state, fixed_t, "target_invalid", action_component)
			return
		end
	else
		local aimed, aim_reason = _apply_flamer_aim(unit, state, unit_data_extension)
		if not aimed then
			_cancel(unit, state, fixed_t, tostring(aim_reason), action_component)
			return
		end
	end

	if action_component.current_action_name == AIM_ACTION and fixed_t >= state.press_t + MIN_HOLD_S then
		local confirmed, detail = _target_confirmed(state, unit_data_extension)
		if confirmed then
			if not _queue_input(unit, "aim_released") then
				_cancel(unit, state, fixed_t, "action_input_missing", action_component)
				return
			end
			state.stage = "wait_charge"
			state.release_t = fixed_t
			state.deadline_t = fixed_t + CHARGE_TIMEOUT_S
			if _debug_enabled() then
				_log(
					"release:" .. state.mode,
					unit,
					fixed_t,
					"servo-skull order released "
						.. state.mode
						.. " at "
						.. _unit_label(state.target_unit)
						.. " (engine "
						.. detail
						.. ")"
				)
			end
			return
		end
	end

	if fixed_t >= state.deadline_t then
		_cancel(unit, state, fixed_t, "aim_timeout", action_component)
	end
end

local function _update_wait_charge(unit, state, fixed_t)
	local event = _last_grenade_charge_event_by_unit[unit]
	if event and event.grenade_name == GRENADE_NAME and event.fixed_t >= state.release_t then
		if _debug_enabled() then
			_log(
				"charge:" .. state.mode,
				unit,
				fixed_t,
				"servo-skull order spent a charge on " .. state.mode .. " at " .. _unit_label(state.target_unit)
			)
		end
		_reset(unit, state, fixed_t + SUCCESS_COOLDOWN_S)
		return
	end

	if fixed_t >= state.deadline_t then
		if _debug_enabled() then
			_log(
				"no_charge:" .. state.mode,
				unit,
				fixed_t,
				"servo-skull order released but no charge was spent (" .. state.mode .. ")"
			)
		end
		_reset(unit, state, fixed_t + RETRY_COOLDOWN_S)
	end
end

local function _owns_aim(state, fixed_t)
	if state.stage == "aiming" then
		return true
	end

	return state.stage == "wait_charge" and fixed_t < state.release_t + RELEASE_SETTLE_S
end

-- action_aim never ends by itself (total_time = math.huge, cryptic_servo_skull_order.lua:71),
-- so every action_aim this module does not own gets block_cancel: one left by a cancel, by a
-- press still queued when the order reset, or by a release the engine dropped. The cancel is
-- resent once per fixed frame past minimum_hold_time until the action ends. Returns true while
-- an unowned aim runs or our last press is unresolved, so no new press goes out.
local function _sweep_unowned_aim(unit, state, fixed_t)
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local action_component = unit_data_extension and unit_data_extension:read_component(COMPONENT)
	if not action_component then
		return false
	end

	if action_component.current_action_name ~= AIM_ACTION then
		state.cancel_reason = nil
		if state.pending_press_t and fixed_t >= state.pending_press_t + PRESS_SETTLE_S then
			state.pending_press_t = nil
		end

		return state.pending_press_t ~= nil
	end

	state.pending_press_t = nil
	if _owns_aim(state, fixed_t) then
		return false
	end
	if fixed_t < action_component.start_t + ENGINE_MIN_HOLD_S or state.cancel_sent_t == fixed_t then
		return true
	end

	state.cancel_sent_t = fixed_t
	_queue_input(unit, "block_cancel")
	if _debug_enabled() then
		_log(
			"orphan_cancel",
			unit,
			fixed_t,
			"servo-skull order cancelling an action_aim it does not own (after "
				.. (state.cancel_reason or state.stage or "reset")
				.. ")"
		)
	end

	return true
end

function M.update(unit, blackboard)
	local _, grenade_ability = _equipped_grenade_ability(unit)
	if not grenade_ability or grenade_ability.name ~= GRENADE_NAME then
		return
	end

	local fixed_t = _fixed_time()
	local state = _state_by_unit[unit]
	if not state then
		state = {}
		_state_by_unit[unit] = state
	end

	local unowned_aim = _sweep_unowned_aim(unit, state, fixed_t)

	if state.stage == "aiming" then
		_update_aiming(unit, state, fixed_t)
		return
	end
	if state.stage == "wait_charge" then
		_update_wait_charge(unit, state, fixed_t)
		return
	end
	if unowned_aim then
		return
	end

	if state.next_try_t and fixed_t < state.next_try_t then
		return
	end
	state.next_try_t = fixed_t + IDLE_INTERVAL_S

	if not _is_grenade_enabled(GRENADE_NAME) then
		if _debug_enabled() then
			_log("disabled", unit, fixed_t, "servo-skull order disabled by setting")
		end
		return
	end

	_try_start(unit, blackboard, state, fixed_t)
end

-- Ally the smart-targeting hook seeds into targeting_data while an inject order aims.
function M.seed_target_unit(unit)
	local state = _state_by_unit[unit]
	if state and state.stage == "aiming" and state.mode == "inject_ally" then
		return state.target_unit
	end

	return nil
end

function M.is_sequence_active(unit)
	local state = _state_by_unit[unit]

	return state ~= nil and state.stage ~= nil
end

function M.init(deps)
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_equipped_grenade_ability = deps.equipped_grenade_ability
	_is_grenade_enabled = deps.is_grenade_enabled
	_is_suppressed = deps.is_suppressed
	_build_context = deps.build_context
	_has_line_of_sight = deps.has_line_of_sight
	_last_grenade_charge_event_by_unit = deps.last_grenade_charge_event_by_unit
	_servo_skull_ability = nil
	_state_by_unit = setmetatable({}, { __mode = "k" })
end

return M

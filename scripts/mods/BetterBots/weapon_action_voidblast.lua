-- Voidblast-specific BtBotShootAction helpers.
-- Maintains force-staff charge anchors and charged-fire input correction.
local M = {}

local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _scratchpad_player_unit
local _current_weapon_action_template_name
local _is_charged_fire_enabled
local _min_charge
local _warp_weapon_peril_threshold

local VOIDBLAST_TEMPLATE_NAME = "forcestaff_p1_m1"
local VOIDBLAST_CHARGE_ACTION_NAME = "action_charge"
local VOIDBLAST_CHARGED_FIRE_INPUT = "trigger_explosion"
local VOIDBLAST_MIN_LEAD_TIME = 0.3
local VOIDBLAST_MAX_LEAD_TIME = 0.6
local VOIDBLAST_CHARGE_INPUT = "charge"
local DEFAULT_MIN_CHARGE = 0.75
local DEFAULT_PERIL_THRESHOLD = 0.99
-- action_charge pays its warp charge on start, then a full-charge drain, then the
-- blast pays its own (forcestaff_p1_m1.lua:315-330 charge_template
-- forcestaff_p1_m1_charge_aoe, :406 use_aoe; weapon_charge_templates.lua:168-190,
-- basic-stat lerps 0.3 + 0.06 + 0.09).
local VOIDBLAST_WORST_CASE_PERIL = 0.45
-- action_charge places the blast with a ballistic cast from the eye: speed 15,
-- gravity 9.82, 1.5 s of flight (ballistic_raycast.lua:4-8, used by
-- ballistic_raycast_position_finder_action_module.lua:23-26). A straight look at the
-- target lands the blast short, and a target the arc cannot reach in 1.5 s gets
-- the blast at the end of the arc instead.
local BALLISTIC_SPEED = 15
local BALLISTIC_GRAVITY = 9.82
local BALLISTIC_MAX_TIME = 1.5

local _voidblast_anchor_logged_scratchpads = setmetatable({}, { __mode = "k" })
local _voidblast_fallback_logged_scratchpads = setmetatable({}, { __mode = "k" })

function M.scratchpad_player_unit(scratchpad)
	return _scratchpad_player_unit(scratchpad)
end

local function current_weapon_action_name(unit)
	local unit_data_extension = unit and ScriptUnit.has_extension(unit, "unit_data_system")
	local weapon_action_component = unit_data_extension and unit_data_extension:read_component("weapon_action") or nil

	return weapon_action_component and weapon_action_component.current_action_name or nil
end

function M.is_voidblast_staff(scratchpad)
	local unit = M.scratchpad_player_unit(scratchpad)

	return _current_weapon_action_template_name(unit) == VOIDBLAST_TEMPLATE_NAME
end

function M.is_charge_active(scratchpad)
	if not M.is_voidblast_staff(scratchpad) then
		return false
	end

	if scratchpad and scratchpad.charging_shot then
		return true
	end

	local unit = M.scratchpad_player_unit(scratchpad)
	local current_action_name = current_weapon_action_name(unit)
	if current_action_name == VOIDBLAST_CHARGE_ACTION_NAME then
		return true
	end

	return scratchpad and scratchpad.aiming_shot and scratchpad.aim_action_input == "charge" or false
end

function M.should_lock_anchor(scratchpad)
	return scratchpad and M.is_charge_active(scratchpad) or false
end

function M.charged_fire_input(scratchpad)
	if not M.is_voidblast_staff(scratchpad) then
		return nil
	end

	local aim_fire_action_input = scratchpad and scratchpad.aim_fire_action_input or nil
	local fire_action_input = scratchpad and scratchpad.fire_action_input or nil

	if aim_fire_action_input and aim_fire_action_input ~= fire_action_input then
		return aim_fire_action_input
	end

	return VOIDBLAST_CHARGED_FIRE_INPUT
end

function M.forced_fire_input(scratchpad)
	if not scratchpad then
		return nil
	end

	if M.is_charge_active(scratchpad) then
		local fire_action_input = scratchpad.fire_action_input
		local charged_fire_input = M.charged_fire_input(scratchpad)
		if charged_fire_input and charged_fire_input ~= fire_action_input then
			return charged_fire_input
		end
	end

	local fire_action_input = scratchpad.fire_action_input
	if scratchpad.aiming_shot then
		local aim_fire_action_input = scratchpad.aim_fire_action_input
		if aim_fire_action_input and aim_fire_action_input ~= fire_action_input then
			return aim_fire_action_input
		end

		return nil
	end

	if scratchpad.charging_shot then
		local charged_fire_input = M.charged_fire_input(scratchpad)
		if charged_fire_input and charged_fire_input ~= fire_action_input then
			return charged_fire_input
		end
	end

	return nil
end

function M.should_force_charged_fire(scratchpad)
	return scratchpad and M.is_charge_active(scratchpad) and M.forced_fire_input(scratchpad) ~= nil or false
end

function M.clear_anchor(scratchpad, suppress_reanchor)
	if scratchpad then
		scratchpad.__bb_voidblast_anchor = nil
		scratchpad.__bb_voidblast_anchor_suppressed = suppress_reanchor and true or nil
	end
end

local function vector3_flat(v)
	if Vector3 and Vector3.flat then
		return Vector3.flat(v)
	end

	return nil
end

local function vector3_normalize(v)
	if Vector3 and Vector3.normalize then
		return Vector3.normalize(v)
	end

	return nil
end

local function vector3_up()
	if Vector3 and Vector3.up then
		return Vector3.up()
	end

	return nil
end

local function vector3_length_squared(v)
	if Vector3 and Vector3.length_squared then
		return Vector3.length_squared(v)
	end

	return v and (v.x * v.x + v.y * v.y + v.z * v.z) or 0
end

local function lead_time(scratchpad)
	local minimum_charge_time = scratchpad and scratchpad.minimum_charge_time or 0
	local resolved = math.max(VOIDBLAST_MIN_LEAD_TIME, minimum_charge_time or 0)

	return math.min(VOIDBLAST_MAX_LEAD_TIME, resolved)
end

function M.aim_rotation(current_position, anchor_position)
	if not current_position or not anchor_position then
		return nil, "missing_anchor_position"
	end

	local delta = anchor_position - current_position
	if vector3_length_squared(delta) <= 1e-6 then
		return nil, "degenerate_anchor_delta"
	end

	local up = vector3_up()
	if not up or not Quaternion or not Quaternion.look then
		return nil, "missing_rotation_math"
	end

	if not (_is_charged_fire_enabled and _is_charged_fire_enabled()) then
		local direction = vector3_normalize(delta)
		if not direction then
			return nil, "missing_rotation_math"
		end

		return Quaternion.look(direction, up), nil
	end

	local angle = M.ballistic_angle(delta)
	if not angle then
		return nil, "beyond_ballistic_range"
	end

	local flat_direction = vector3_normalize(vector3_flat(delta))
	if not flat_direction or not Quaternion.multiply or not Vector3.right then
		return nil, "missing_rotation_math"
	end

	-- Same composition vanilla uses for gravity projectiles (bt_bot_shoot_action.lua:323).
	return Quaternion.multiply(Quaternion.look(flat_direction, up), Quaternion(Vector3.right(), angle)), nil
end

-- Low-angle launch pitch that puts the position finder's ballistic arc on the
-- target (closed form from trajectory.lua:57-66). Nil when the arc cannot reach
-- the point within the cast's 1.5 s.
function M.ballistic_angle(delta)
	local flat_distance = math.sqrt(delta.x * delta.x + delta.y * delta.y)
	if flat_distance < 0.001 then
		return nil
	end

	local speed_sq = BALLISTIC_SPEED * BALLISTIC_SPEED
	local gravity = BALLISTIC_GRAVITY
	local sqrt_val = speed_sq * speed_sq - gravity * (gravity * flat_distance * flat_distance + 2 * delta.z * speed_sq)
	if sqrt_val <= 0 then
		return nil
	end

	local angle = math.atan((speed_sq - math.sqrt(sqrt_val)) / (gravity * flat_distance))
	local flight_time = flat_distance / (BALLISTIC_SPEED * math.cos(angle))
	if flight_time > BALLISTIC_MAX_TIME then
		return nil
	end

	return angle
end

local function charged_fire_enabled()
	return _is_charged_fire_enabled ~= nil and _is_charged_fire_enabled() == true
end

local function current_peril(unit)
	local unit_data_extension = unit and ScriptUnit.has_extension(unit, "unit_data_system")
	local warp_charge = unit_data_extension and unit_data_extension:read_component("warp_charge") or nil

	return warp_charge and warp_charge.current_percentage or 0
end

local function charge_start_blocker(scratchpad, unit)
	local perception_component = scratchpad.perception_component
	local target_unit = perception_component and perception_component.target_enemy or nil
	local target_position = target_unit and POSITION_LOOKUP and POSITION_LOOKUP[target_unit] or nil
	if not target_position then
		return "no_target"
	end

	-- Mirrors vanilla _should_aim: never start a charge while an ally needs aid
	-- (bt_bot_shoot_action.lua:142-148).
	if perception_component.target_ally_needs_aid and perception_component.target_ally then
		return "ally_needs_aid"
	end

	local first_person_component = scratchpad.first_person_component
	local eye_position = first_person_component and first_person_component.position or nil
	if not eye_position or not M.ballistic_angle(target_position - eye_position) then
		return "beyond_ballistic_range"
	end

	local threshold = _warp_weapon_peril_threshold and _warp_weapon_peril_threshold() or DEFAULT_PERIL_THRESHOLD
	if current_peril(unit) + VOIDBLAST_WORST_CASE_PERIL >= threshold then
		return "peril"
	end

	return nil
end

-- #43: vanilla queues `charge` only from _start_aiming on a target change
-- (bt_bot_shoot_action.lua:131-136, 161-171) and only wants aim within 8 m of an
-- ally under the killshot gestalt (:150-158). After the first trigger_explosion,
-- aiming_shot stays true with no action_charge running, so the forced
-- trigger_explosion is never valid again (it only chains from action_charge,
-- forcestaff_p1_m1.lua:376-379). Re-queue `charge` whenever the staff can take it.
function M.update_charge_cycle(scratchpad, t)
	if not scratchpad or not charged_fire_enabled() or not M.is_voidblast_staff(scratchpad) then
		return nil
	end
	if scratchpad.aim_action_input ~= VOIDBLAST_CHARGE_INPUT then
		return nil
	end

	local action_input_extension = scratchpad.action_input_extension
	local weapon_extension = scratchpad.weapon_extension
	if not action_input_extension or not weapon_extension then
		return nil
	end

	local request_id = scratchpad.__bb_voidblast_charge_request_id
	if request_id then
		if not action_input_extension:bot_queue_request_is_consumed("weapon_action", request_id) then
			return "pending"
		end
		scratchpad.__bb_voidblast_charge_request_id = nil
	end

	local unit = M.scratchpad_player_unit(scratchpad)
	if current_weapon_action_name(unit) == VOIDBLAST_CHARGE_ACTION_NAME then
		return "charging"
	end

	local blocker = charge_start_blocker(scratchpad, unit)
	if blocker then
		-- Hand an idle staff back to the primary bolt instead of holding an aim
		-- that can never fire (vanilla _fire queues aim_fire while aiming_shot).
		if scratchpad.aiming_shot then
			scratchpad.aiming_shot = false
			scratchpad.aim_done_t = 0
		end

		return blocker
	end

	local fixed_t = _fixed_time()
	if not weapon_extension:action_input_is_currently_valid("weapon_action", VOIDBLAST_CHARGE_INPUT, nil, fixed_t) then
		return "charge_not_valid"
	end

	local start = scratchpad.aiming_shot and "rearm" or "forced_start"
	scratchpad.aiming_shot = true
	scratchpad.aim_done_t = t
	scratchpad.__bb_voidblast_charge_ready_logged = nil
	scratchpad.__bb_voidblast_charge_request_id =
		action_input_extension:bot_queue_action_input("weapon_action", VOIDBLAST_CHARGE_INPUT, nil)

	if _debug_enabled and _debug_enabled() then
		local label = _unit_label(unit)
		_debug_log(
			"voidblast_charge:" .. start .. ":" .. label,
			fixed_t,
			"voidblast charge queued (start="
				.. start
				.. ", bot="
				.. label
				.. ", peril="
				.. string.format("%.0f%%", current_peril(unit) * 100)
				.. ")"
		)
	end

	return start
end

-- Hold trigger_explosion until action_charge has built the configured level;
-- the blast reads and resets charge_level (action_trigger_explosion.lua:24-28) and
-- action_charge fills it over 0.5-3 s (weapon_charge_templates.lua:168-173).
function M.should_hold_charge(scratchpad)
	if not scratchpad or not charged_fire_enabled() or not M.is_voidblast_staff(scratchpad) then
		return false
	end

	local unit = M.scratchpad_player_unit(scratchpad)
	if current_weapon_action_name(unit) ~= VOIDBLAST_CHARGE_ACTION_NAME then
		return false
	end

	local min_charge = _min_charge and _min_charge() or DEFAULT_MIN_CHARGE
	if min_charge <= 0 then
		return false
	end

	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local charge_component = unit_data_extension and unit_data_extension:read_component("action_module_charge") or nil
	local charge_level = charge_component and charge_component.charge_level or nil
	if not charge_level then
		return false
	end

	if charge_level < min_charge then
		return true
	end

	if _debug_enabled and _debug_enabled() and not scratchpad.__bb_voidblast_charge_ready_logged then
		scratchpad.__bb_voidblast_charge_ready_logged = true
		local label = _unit_label(unit)
		_debug_log(
			"voidblast_charge_ready:" .. label,
			_fixed_time(),
			"voidblast charge ready (level="
				.. string.format("%.2f", charge_level)
				.. ", min="
				.. string.format("%.2f", min_charge)
				.. ", bot="
				.. label
				.. ")"
		)
	end

	return false
end

function M.log_fallback(scratchpad, self_unit, target_unit, reason)
	if not (_debug_enabled and _debug_enabled()) or not scratchpad or not reason then
		return nil
	end

	local logged_reasons = _voidblast_fallback_logged_scratchpads[scratchpad]
	if not logged_reasons then
		logged_reasons = {}
		_voidblast_fallback_logged_scratchpads[scratchpad] = logged_reasons
	end
	if logged_reasons[reason] then
		return nil
	end
	logged_reasons[reason] = true

	_debug_log(
		"voidblast_fallback:" .. _unit_label(self_unit) .. ":" .. tostring(reason),
		_fixed_time(),
		"voidblast aim fallback (reason="
			.. tostring(reason)
			.. ", bot="
			.. _unit_label(self_unit)
			.. ", target="
			.. _unit_label(target_unit)
			.. ")"
	)
end

local function target_velocity(self, target_unit, target_breed)
	if not (self and self._target_velocity) then
		return nil, nil
	end

	local ok, velocity = pcall(self._target_velocity, self, target_unit, target_breed)
	if not ok then
		return nil, "target_velocity_unavailable"
	end

	return velocity, nil
end

function M.resolve_anchor_state(self, self_unit, scratchpad, target_unit)
	if not M.should_lock_anchor(scratchpad) then
		M.clear_anchor(scratchpad)
		return nil, nil
	end
	if scratchpad.__bb_voidblast_anchor_suppressed then
		return nil, "anchor_suppressed"
	end

	local state = scratchpad.__bb_voidblast_anchor
	if state and state.target_unit then
		target_unit = state.target_unit
	end

	local target_position = POSITION_LOOKUP and target_unit and POSITION_LOOKUP[target_unit] or nil
	if not target_position then
		return nil, "missing_target_position"
	end

	local resolved_lead_time = lead_time(scratchpad)
	local velocity, velocity_reason = target_velocity(self, target_unit, scratchpad.target_breed)
	if velocity_reason then
		M.clear_anchor(scratchpad, true)
		return nil, velocity_reason
	end

	local anchor_position = target_position
	local flat_velocity = velocity and vector3_flat(velocity) or nil
	if flat_velocity then
		anchor_position = anchor_position + flat_velocity * resolved_lead_time
	end

	state = state or {}
	state.target_unit = target_unit
	state.position = anchor_position
	state.lead_time = resolved_lead_time
	scratchpad.__bb_voidblast_anchor = state

	if _debug_enabled and _debug_enabled() and not _voidblast_anchor_logged_scratchpads[scratchpad] then
		_voidblast_anchor_logged_scratchpads[scratchpad] = true
		_debug_log(
			"voidblast_anchor:" .. _unit_label(self_unit) .. ":" .. _unit_label(target_unit),
			_fixed_time(),
			"voidblast anchor locked (lead="
				.. string.format("%.2f", resolved_lead_time)
				.. ", bot="
				.. _unit_label(self_unit)
				.. ", target="
				.. _unit_label(target_unit)
				.. ", pos="
				.. string.format("%.2f", anchor_position.x)
				.. ","
				.. string.format("%.2f", anchor_position.y)
				.. ","
				.. string.format("%.2f", anchor_position.z)
				.. ")"
		)
	end

	return state
end

function M.init(deps)
	deps = deps or {}
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_scratchpad_player_unit = deps.scratchpad_player_unit
	assert(_scratchpad_player_unit, "BetterBots: weapon_action_voidblast requires scratchpad_player_unit")
	_current_weapon_action_template_name = deps.current_weapon_action_template_name
	_is_charged_fire_enabled = deps.is_charged_fire_enabled
	_min_charge = deps.min_charge
	_warp_weapon_peril_threshold = deps.warp_weapon_peril_threshold
	assert(
		_current_weapon_action_template_name,
		"BetterBots: weapon_action_voidblast requires current_weapon_action_template_name"
	)
	_voidblast_anchor_logged_scratchpads = setmetatable({}, { __mode = "k" })
	_voidblast_fallback_logged_scratchpads = setmetatable({}, { __mode = "k" })
end

return M

-- Grenade/blitz aim helpers: target retention, projectile metadata lookup,
-- ballistic trajectory solving, and BotUnitInput aim writes.
local M = {}

local _equipped_grenade_ability
local _mod
local _debug_log
local _unit_label
local _debug_enabled
local _grenade_profiles
local _resolve_bot_target_unit_fn
local _resolve_precision_target_unit_fn
local _resolve_grenade_projectile_data
local _solve_ballistic_rotation
local _grenade_tactics
local _weapon_template_by_inventory_item_name
local _projectile_template_by_inventory_item_name
local _weapon_templates
local _Trajectory
local _missing_los_method_warned

local BALLISTIC_GRAVITY_EPSILON = 0.5
local ACCEPTABLE_ACCURACY = 0.1
-- ActionThrowGrenade._spawn_projectile takes the position that
-- get_spawn_parameters_from_current_aim already offset and passes it through
-- AimProjectile.aim_parameters again, so the throw offset lands twice
-- (action_throw_grenade.lua:99,103; aim_projectile.lua:11-13,92-97).
local THROW_OFFSET_APPLICATIONS = 2
-- The launch offset turns with the solved pitch; re-solve until the angle settles.
local LAUNCH_SOLVE_PASSES = 3
local LAUNCH_ANGLE_EPSILON = 0.001
local GRENADE_SLOT_NAME = "slot_grenade_ability"
local WEAPON_TEMPLATES_PATH = "scripts/settings/equipment/weapon_templates/weapon_templates"

local EXCLUDED_FLAT_GRENADE_NAMES = {
	adamant_shock_mine = true,
	adamant_whistle = true,
	broker_missile_launcher = true,
	psyker_chain_lightning = true,
	psyker_smite = true,
	psyker_throwing_knives = true,
}

local function extract_projectile_template(weapon_template)
	if not weapon_template then
		return nil
	end

	if weapon_template.projectile_template then
		return weapon_template.projectile_template
	end

	local actions = weapon_template.actions
	if not actions then
		return nil
	end

	for _, action in pairs(actions) do
		if action.projectile_template then
			return action.projectile_template
		end
	end

	return nil
end

function M.prime_weapon_templates(WeaponTemplates)
	_weapon_templates = WeaponTemplates
	_weapon_template_by_inventory_item_name = {}

	for _, weapon_template in pairs(WeaponTemplates or {}) do
		local projectile_template = extract_projectile_template(weapon_template)
		local item_name = projectile_template and projectile_template.item_name
		if item_name and not _weapon_template_by_inventory_item_name[item_name] then
			_weapon_template_by_inventory_item_name[item_name] = weapon_template
		end
	end
end

local function weapon_template_by_item_name(inventory_item_name)
	if not inventory_item_name then
		return nil
	end

	if not _weapon_template_by_inventory_item_name then
		M.prime_weapon_templates(require(WEAPON_TEMPLATES_PATH))
	end

	return _weapon_template_by_inventory_item_name[inventory_item_name]
end

local function projectile_template_by_item_name(inventory_item_name)
	if not inventory_item_name then
		return nil
	end

	if not _projectile_template_by_inventory_item_name then
		_projectile_template_by_inventory_item_name = {}
		local ProjectileTemplates = require("scripts/settings/projectile/projectile_templates")

		for _, projectile_template in pairs(ProjectileTemplates) do
			local item_name = projectile_template and projectile_template.item_name
			if item_name and not _projectile_template_by_inventory_item_name[item_name] then
				_projectile_template_by_inventory_item_name[item_name] = projectile_template
			end
		end
	end

	return _projectile_template_by_inventory_item_name[inventory_item_name]
end

-- Release speed of an aim/throw config after `hold_s` seconds in the aim action
-- (aim_projectile.lua:14-31). Every player grenade throw config has
-- rotation_charge_duration = 0 and zero rotation offsets
-- (grenade_projectile_locomotion_templates.lua), so the launch direction is the
-- look direction and the pitch-scaled speed boost (aim_projectile.lua:45-63)
-- never applies.
local function throw_launch_speed(throw_parameters, hold_s)
	local speed_initial = throw_parameters.speed_initial
	local speed_maximal = math.max(throw_parameters.speed_maximal, speed_initial)
	local speed_charge_duration = throw_parameters.speed_charge_duration
	if not speed_charge_duration or speed_charge_duration <= 0 then
		return speed_maximal
	end

	local alpha = math.min(math.max(hold_s / speed_charge_duration, 0), 1)
	return speed_initial + (speed_maximal - speed_initial) * alpha
end

-- Modelled time in the aim action before the release input chains to the throw.
-- The bot queues the release AIM_DELAY_S + throw_delay after the slot wield, but
-- the wield only chains to the aim after 1.4 s at the stat-lerped time_scale_1_5
-- (grenade_weapon_template_generator.lua:279-291, weapon_handling_templates.lua:3-7,67-69,
-- action_handler.lua:383-400), so the release usually waits in the input queue
-- (action_input_parser.lua:243-298,682-707) and fires at the aim action's own chain
-- time: 0.1 s for grenade_weapon_template_generator.lua:319-322, 0.8 s for the
-- handleless and mine generators. The aim action has no weapon_handling_template,
-- so that chain time is unscaled (action_handler.lua:298,890).
local function modelled_release_hold_s(weapon_template, release_input)
	local actions = release_input and weapon_template and weapon_template.actions
	if not actions then
		return 0
	end

	for _, action in pairs(actions) do
		local chain_action = action.kind == "aim_projectile"
			and action.allowed_chain_actions
			and action.allowed_chain_actions[release_input]
		if chain_action then
			local chain_time = chain_action.chain_time
			if type(chain_time) == "table" then
				chain_time = chain_time.default
			end
			return chain_time or 0
		end
	end

	return 0
end

-- Running weapon action settings when the weapon action handler is on the grenade
-- slot (action_handler.lua:85-90,305; player_unit_data_component_config.lua:800-815).
local function grenade_weapon_action(unit_data_extension)
	local weapon_action = unit_data_extension and unit_data_extension:read_component("weapon_action")
	if not weapon_action or weapon_action.slot_name ~= GRENADE_SLOT_NAME then
		return nil
	end

	if not _weapon_templates then
		M.prime_weapon_templates(require(WEAPON_TEMPLATES_PATH))
	end
	local weapon_template = _weapon_templates and _weapon_templates[weapon_action.template_name]
	local actions = weapon_template and weapon_template.actions
	return actions and actions[weapon_action.current_action_name], actions, weapon_action
end

-- Live release speed: ActionAimProjectile writes it from the real time_in_action every
-- fixed frame (action_aim_projectile.lua:41-59) and ActionThrowGrenade spawns with it
-- (action_throw_grenade.lua:101-111). The component keeps the previous throw's values,
-- so it is read only while the aim runs or while the throw that chained from it runs
-- (action_handler.lua:249 records the aim as previous_action_name).
local function live_aim_speed(unit_data_extension)
	local current_action, actions, weapon_action = grenade_weapon_action(unit_data_extension)
	if not current_action or not actions or not weapon_action then
		return nil
	end

	local kind = current_action.kind
	if kind == "throw_grenade" then
		local fire_configuration = current_action.fire_configuration
		if fire_configuration and fire_configuration.skip_aiming then
			return nil
		end
		local previous_action = actions[weapon_action.previous_action_name]
		if not previous_action or previous_action.kind ~= "aim_projectile" then
			return nil
		end
	elseif kind ~= "aim_projectile" then
		return nil
	end

	local action_aim_projectile = unit_data_extension:read_component("action_aim_projectile")
	return action_aim_projectile and action_aim_projectile.speed
end

-- True while the engine is still wielding, aiming or throwing the grenade.
function M.throw_in_progress(unit)
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local current_action = grenade_weapon_action(unit_data_extension)
	local kind = current_action and current_action.kind
	return kind == "wield" or kind == "aim_projectile" or kind == "throw_grenade"
end

-- release_input: the input the bot releases the aim with (nil for quick throws).
function M.resolve_grenade_projectile_data(unit, grenade_name, release_input)
	if EXCLUDED_FLAT_GRENADE_NAMES[grenade_name] then
		return {
			mode = "flat",
			reason = "excluded_family",
		}
	end

	local grenade_ability = _equipped_grenade_ability and select(2, _equipped_grenade_ability(unit))
	-- 1.13.0 moved Zealot knives and Broker quick flash to inventory_item_reference;
	-- the engine reads either field (ActionUtility, PackageSynchronizerClient).
	local inventory_item_name = grenade_ability
		and (grenade_ability.inventory_item_name or grenade_ability.inventory_item_reference)
	if not inventory_item_name then
		return {
			mode = "flat",
			reason = "inventory_item_missing",
		}
	end

	local weapon_template = weapon_template_by_item_name(inventory_item_name)
	local projectile_template = weapon_template and extract_projectile_template(weapon_template)
		or projectile_template_by_item_name(inventory_item_name)
	if not projectile_template then
		return {
			mode = "flat",
			reason = "projectile_template_missing",
		}
	end

	local locomotion_template = projectile_template and projectile_template.locomotion_template
	local integrator_parameters = locomotion_template and locomotion_template.integrator_parameters
	local trajectory_parameters = locomotion_template and locomotion_template.trajectory_parameters
	local throw_parameters = trajectory_parameters and trajectory_parameters.throw
	local spawn_parameters = locomotion_template and locomotion_template.spawn_projectile_parameters
	local gravity = integrator_parameters and integrator_parameters.gravity
	local speed, speed_source, hold_s, offset_right, offset_forward, offset_up
	if throw_parameters and throw_parameters.speed_initial and throw_parameters.speed_maximal then
		-- Aim/throw path: action_aim_projectile.lua:41-60 charges the speed while the
		-- aim is held; action_throw_grenade.lua:96-113 spawns from the first-person
		-- position plus the throw offset.
		speed = live_aim_speed(ScriptUnit.has_extension(unit, "unit_data_system"))
		if speed then
			speed_source = "live"
		else
			speed_source = "modelled"
			hold_s = modelled_release_hold_s(weapon_template, release_input)
			speed = throw_launch_speed(throw_parameters, hold_s)
		end
		offset_right = THROW_OFFSET_APPLICATIONS * (throw_parameters.offset_right or 0)
		offset_forward = THROW_OFFSET_APPLICATIONS * (throw_parameters.offset_forward or 0)
		offset_up = THROW_OFFSET_APPLICATIONS * (throw_parameters.offset_up or 0)
	elseif spawn_parameters and spawn_parameters.initial_speed then
		-- Quick-throw path: action_spawn_projectile.lua:498-518,605 spawns from the
		-- first-person position plus spawn_offset at a fixed initial_speed.
		speed = spawn_parameters.initial_speed
		speed_source = "fixed"
		local spawn_offset = spawn_parameters.spawn_offset and spawn_parameters.spawn_offset:unbox()
		if spawn_offset then
			offset_right, offset_forward, offset_up = spawn_offset.x, spawn_offset.y, spawn_offset.z
		end
	end

	if not speed then
		return {
			mode = "flat",
			reason = "speed_missing",
		}
	end

	if not gravity or gravity <= BALLISTIC_GRAVITY_EPSILON then
		return {
			mode = "flat",
			reason = "non_ballistic_projectile",
		}
	end

	return {
		mode = "ballistic",
		speed = speed,
		speed_source = speed_source,
		hold_s = hold_s,
		gravity = gravity,
		offset_right = offset_right or 0,
		offset_forward = offset_forward or 0,
		offset_up = offset_up or 0,
	}
end

local function target_velocity(target_unit)
	-- Player units use PlayerUnitDataExtension (has read_component); minions use
	-- MinionUnitDataExtension (has breed/faction only). Guard the component path.
	local unit_data_extension = ScriptUnit.has_extension(target_unit, "unit_data_system")
	if unit_data_extension and unit_data_extension.read_component then
		local locomotion_component = unit_data_extension:read_component("locomotion")
		if locomotion_component and locomotion_component.velocity_current then
			return locomotion_component.velocity_current
		end
	end

	local locomotion_extension = ScriptUnit.has_extension(target_unit, "locomotion_system")
	if locomotion_extension and locomotion_extension.current_velocity then
		return locomotion_extension:current_velocity()
	end

	return Vector3.zero()
end

local function solve_rotation_to_position(unit, target_position, velocity, projectile_data)
	if not _Trajectory then
		_Trajectory = require("scripts/utilities/trajectory")
	end

	-- Player throws spawn from the first-person (eye) position, not the unit root
	-- (action_throw_grenade.lua:96-99, action_spawn_projectile.lua:498-510).
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local first_person_component = unit_data_extension and unit_data_extension:read_component("first_person")
	local eye_position = first_person_component and first_person_component.position
	if not eye_position then
		return nil, "first_person_missing"
	end

	local delta_flat = Vector3.flat(target_position - eye_position)
	if Vector3.length_squared(delta_flat) < 0.001 then
		return nil, "degenerate_direction"
	end

	local local_offset =
		Vector3(projectile_data.offset_right or 0, projectile_data.offset_forward or 0, projectile_data.offset_up or 0)
	local rotation = Quaternion.look(Vector3.normalize(delta_flat), Vector3.up())
	local previous_angle
	for _ = 1, LAUNCH_SOLVE_PASSES do
		-- aim_projectile.lua:11-13 rotates the local throw offset by the look rotation.
		local launch_position = eye_position + Quaternion.rotate(rotation, local_offset)
		local angle, solved_target_position = _Trajectory.angle_to_hit_moving_target(
			launch_position,
			target_position,
			projectile_data.speed,
			velocity,
			projectile_data.gravity,
			ACCEPTABLE_ACCURACY,
			false
		)
		if not angle then
			return nil, "trajectory_solver_failed"
		end

		local solved_flat = Vector3.flat(solved_target_position - launch_position)
		if Vector3.length_squared(solved_flat) < 0.001 then
			return nil, "degenerate_direction"
		end
		local look_rotation = Quaternion.look(Vector3.normalize(solved_flat), Vector3.up())
		rotation = Quaternion.multiply(look_rotation, Quaternion(Vector3.right(), angle))
		if previous_angle and math.abs(angle - previous_angle) < LAUNCH_ANGLE_EPSILON then
			break
		end
		previous_angle = angle
	end

	return rotation
end

function M.solve_ballistic_rotation(unit, aim_unit, projectile_data)
	local target_position = POSITION_LOOKUP and POSITION_LOOKUP[aim_unit]
	if not target_position then
		return nil, "position_lookup_missing"
	end

	return solve_rotation_to_position(unit, target_position, target_velocity(aim_unit), projectile_data)
end

-- Static world point (mine placement): no target velocity.
function M.solve_ballistic_rotation_to_position(unit, position, projectile_data)
	return solve_rotation_to_position(
		unit,
		Vector3(position.x, position.y, position.z),
		Vector3.zero(),
		projectile_data
	)
end

local function target_breed(unit)
	local unit_data_extension = unit and ScriptUnit.has_extension(unit, "unit_data_system") or nil
	return unit_data_extension and unit_data_extension:breed() or nil
end

function M.resolve_aim_unit(context, grenade_name)
	if _grenade_profiles.is_precision_target_grenade(grenade_name) and _resolve_precision_target_unit_fn then
		return _resolve_precision_target_unit_fn(context)
	end

	if _resolve_bot_target_unit_fn then
		return _resolve_bot_target_unit_fn(context)
	end

	if not context then
		return nil
	end

	return context.target_enemy
		or context.priority_target_enemy
		or context.opportunity_target_enemy
		or context.urgent_target_enemy
end

function M.unit_alive_state(unit)
	-- HEALTH_ALIVE is the authoritative liveness table for minions. ALIVE can lag or
	-- be absent on enemy units, so check HEALTH_ALIVE first whenever it exists.
	if HEALTH_ALIVE ~= nil then
		local alive = HEALTH_ALIVE[unit]
		if alive ~= nil then
			return alive == true, "health_alive"
		end
	end

	if ALIVE ~= nil then
		local alive = ALIVE[unit]
		if alive ~= nil then
			return alive == true, "alive"
		end
	end

	if Unit and Unit.alive then
		return Unit.alive(unit), "unit_alive"
	end

	return false, "unknown"
end

local function alive_label(alive)
	return alive and "alive" or "dead"
end

function M.aim_target_log_suffix(unit, aim_unit)
	local target_alive = nil
	local target_alive_source = nil
	if aim_unit then
		target_alive, target_alive_source = M.unit_alive_state(aim_unit)
	end

	local breed = aim_unit and target_breed(aim_unit) or nil
	local target_breed_name = breed and breed.name or "unknown"

	return " (bot="
		.. _unit_label(unit)
		.. ", target="
		.. _unit_label(aim_unit or "none")
		.. ", target_alive="
		.. (aim_unit and alive_label(target_alive) or "none")
		.. ", target_alive_source="
		.. tostring(target_alive_source or "none")
		.. ", target_breed="
		.. tostring(target_breed_name)
		.. ")"
end

function M.aim_target_log_key(base_key, unit, aim_unit)
	return base_key .. ":" .. _unit_label(unit) .. ":" .. _unit_label(aim_unit or "none")
end

local function unit_is_alive(unit)
	local alive = M.unit_alive_state(unit)

	return alive
end

function M.has_line_of_sight(unit, aim_unit)
	local target_perception_extension = ScriptUnit.has_extension(aim_unit, "perception_system")
	if not target_perception_extension then
		return true
	end

	if target_perception_extension.has_line_of_sight then
		return target_perception_extension:has_line_of_sight(unit)
	end

	if not _missing_los_method_warned and _mod and _mod.warning then
		_missing_los_method_warned = true
		_mod:warning("BetterBots: perception_system missing has_line_of_sight method for grenade aiming")
	end

	return true
end

function M.set_bot_aim(unit, aim_unit, grenade_name, release_input)
	if not aim_unit then
		return false, nil, "no_target_unit"
	end

	if not unit_is_alive(aim_unit) then
		return false, nil, "target_dead"
	end

	if not M.has_line_of_sight(unit, aim_unit) then
		return false, nil, "no_los"
	end

	if not POSITION_LOOKUP then
		return false, nil, "position_lookup_unavailable"
	end

	local input_extension = ScriptUnit.has_extension(unit, "input_system")
	local bot_unit_input = input_extension and input_extension.bot_unit_input and input_extension:bot_unit_input()
	if not bot_unit_input then
		return false, nil, "bot_input_missing"
	end

	local projectile_data = _resolve_grenade_projectile_data
			and _resolve_grenade_projectile_data(unit, grenade_name, release_input)
		or nil
	if projectile_data and projectile_data.mode == "ballistic" then
		local wanted_rotation, reason = _solve_ballistic_rotation(unit, aim_unit, projectile_data)
		if wanted_rotation then
			bot_unit_input:set_aiming(true, false, true)
			bot_unit_input:set_aim_rotation(wanted_rotation)

			return true, "ballistic", nil, projectile_data
		end

		local aim_position = POSITION_LOOKUP[aim_unit]
		if not aim_position then
			return false, nil, "target_position_missing"
		end

		bot_unit_input:set_aiming(true, false, false)
		bot_unit_input:set_aim_position(aim_position)

		return true, "flat", reason
	end

	local aim_position = POSITION_LOOKUP[aim_unit]
	if not aim_position then
		return false, nil, "target_position_missing"
	end

	bot_unit_input:set_aiming(true, false, false)
	bot_unit_input:set_aim_position(aim_position)

	return true, "flat", projectile_data and projectile_data.reason or "projectile_data_unavailable"
end

-- Mine placement: aim at a world point (no LOS gate; the point is on the bot's side
-- of the threat, see grenade_tactics._resolve_mine).
function M.set_bot_aim_position(unit, position, grenade_name, release_input)
	if not position then
		return false, nil, "no_position"
	end

	local input_extension = ScriptUnit.has_extension(unit, "input_system")
	local bot_unit_input = input_extension and input_extension.bot_unit_input and input_extension:bot_unit_input()
	if not bot_unit_input then
		return false, nil, "bot_input_missing"
	end

	local projectile_data = _resolve_grenade_projectile_data
			and _resolve_grenade_projectile_data(unit, grenade_name, release_input)
		or nil
	local reason = projectile_data and projectile_data.reason or "projectile_data_unavailable"
	if projectile_data and projectile_data.mode == "ballistic" then
		local wanted_rotation, solve_reason = M.solve_ballistic_rotation_to_position(unit, position, projectile_data)
		if wanted_rotation then
			bot_unit_input:set_aiming(true, false, true)
			bot_unit_input:set_aim_rotation(wanted_rotation)

			return true, "ballistic", nil, projectile_data
		end
		reason = solve_reason or reason
	end

	bot_unit_input:set_aiming(true, false, false)
	bot_unit_input:set_aim_position(Vector3(position.x, position.y, position.z))

	return true, "flat", reason
end

function M.clear_bot_aim(unit)
	local input_extension = ScriptUnit.has_extension(unit, "input_system")
	local bot_unit_input = input_extension and input_extension.bot_unit_input and input_extension:bot_unit_input()
	if not bot_unit_input then
		return false, "bot input missing"
	end

	bot_unit_input:set_aiming(false, false, false)
	return true
end

-- Debug-only: callers check _debug_enabled() first.
local function log_aim_result(unit, state, fixed_t, aim_mode, aim_reason, projectile_data)
	if aim_mode == "ballistic" then
		local speed_source = projectile_data and projectile_data.speed_source
		local speed_label
		if speed_source == "modelled" then
			speed_label = string.format(
				" (speed=%.1f modelled, hold=%.2fs)",
				projectile_data.speed or 0,
				projectile_data.hold_s or 0
			)
		else
			speed_label = string.format(
				" (speed=%.1f %s)",
				projectile_data and projectile_data.speed or 0,
				tostring(speed_source)
			)
		end
		_debug_log(
			M.aim_target_log_key("grenade_aim_ballistic", unit, state.aim_unit),
			fixed_t,
			"grenade aim ballistic for "
				.. tostring(state.grenade_name)
				.. speed_label
				.. M.aim_target_log_suffix(unit, state.aim_unit)
		)
	else
		_debug_log(
			M.aim_target_log_key("grenade_aim_flat_fallback", unit, state.aim_unit),
			fixed_t,
			"grenade aim flat fallback for "
				.. tostring(state.grenade_name)
				.. " ("
				.. tostring(aim_reason)
				.. ")"
				.. M.aim_target_log_suffix(unit, state.aim_unit)
		)
	end
end

-- Keeps the decision's committed anchor instead of re-resolving target_enemy; a dead
-- anchor is replaced per the decision's commit policy (grenade_tactics.replacement_target).
local function refresh_committed_aim(unit, state, decision, context, fixed_t)
	local anchor = decision.target_unit
	if not (anchor and unit_is_alive(anchor)) then
		local replacement, reason =
			_grenade_tactics.replacement_target(unit, decision, context, state.continue_followup_until_depleted == true)
		if _debug_enabled() then
			_debug_log(
				"grenade_tactics_reanchor:" .. reason .. ":" .. _unit_label(unit),
				fixed_t,
				"grenade tactics anchor lost for "
					.. tostring(state.grenade_name)
					.. " ("
					.. reason
					.. ", new="
					.. (replacement and _unit_label(replacement) or "none")
					.. ")"
			)
		end
		anchor = replacement
	end
	state.aim_unit = anchor
	if not anchor then
		return false
	end

	local aim_ok, aim_mode, aim_reason, projectile_data =
		M.set_bot_aim(unit, anchor, state.grenade_name, state.release_input)
	if _debug_enabled() then
		if aim_ok then
			log_aim_result(unit, state, fixed_t, aim_mode, aim_reason, projectile_data)
		else
			_debug_log(
				M.aim_target_log_key("grenade_aim_unavailable", unit, anchor),
				fixed_t,
				"grenade aim unavailable for "
					.. tostring(state.grenade_name)
					.. " ("
					.. tostring(aim_reason)
					.. ")"
					.. M.aim_target_log_suffix(unit, anchor)
			)
		end
	end
	return aim_ok
end

local function refresh_position_aim(unit, state, position, fixed_t)
	local aim_ok, aim_mode, aim_reason = M.set_bot_aim_position(unit, position, state.grenade_name, state.release_input)
	if aim_ok and _debug_enabled() and not state.position_aim_logged then
		state.position_aim_logged = true
		_debug_log(
			"grenade_tactics_aim_position:" .. _unit_label(unit),
			fixed_t,
			"grenade tactics aim at placement for "
				.. tostring(state.grenade_name)
				.. " (mode="
				.. tostring(aim_mode)
				.. ", reason="
				.. tostring(aim_reason)
				.. ")"
		)
	end
	return aim_ok
end

function M.refresh_bot_aim(unit, state, context, fixed_t)
	local decision = state.decision
	if decision and _grenade_tactics then
		if _grenade_tactics.uses_position(decision) then
			return refresh_position_aim(unit, state, decision.placement_position, fixed_t)
		end
		if _grenade_tactics.tracks_unit(decision) then
			return refresh_committed_aim(unit, state, decision, context, fixed_t)
		end
	end

	local resolved_aim_unit = M.resolve_aim_unit(context, state.grenade_name)
	local is_precision_target_grenade = _grenade_profiles.is_precision_target_grenade(state.grenade_name)
	local lost_dead_target = false
	local resolved_aim_alive, resolved_aim_state = nil, nil
	if resolved_aim_unit then
		resolved_aim_alive, resolved_aim_state = M.unit_alive_state(resolved_aim_unit)
	end
	if resolved_aim_unit and not resolved_aim_alive then
		resolved_aim_unit = nil
		lost_dead_target = resolved_aim_state ~= "unknown"
	end

	local retained_aim_alive, retained_aim_state = nil, nil
	if state.aim_unit then
		retained_aim_alive, retained_aim_state = M.unit_alive_state(state.aim_unit)
	end
	if state.aim_unit and not retained_aim_alive then
		state.aim_unit = nil
		lost_dead_target = lost_dead_target or retained_aim_state ~= "unknown"
	end

	if resolved_aim_unit then
		state.aim_unit = resolved_aim_unit
		state.precision_target_retained_logged = nil
	elseif is_precision_target_grenade and state.aim_unit and unit_is_alive(state.aim_unit) then
		if _debug_enabled() and not state.precision_target_retained_logged then
			state.precision_target_retained_logged = true
			_debug_log(
				"grenade_precision_target_retained:" .. _unit_label(unit),
				fixed_t,
				"grenade retained live precision target for " .. tostring(state.grenade_name)
			)
		end
	elseif is_precision_target_grenade then
		state.aim_unit = nil
		state.precision_target_retained_logged = nil
	end
	state.aim_distance = context and context.target_enemy_distance or nil

	if not state.aim_unit then
		if _debug_enabled() then
			if lost_dead_target then
				_debug_log(
					"grenade_aim_lost_dead:" .. _unit_label(unit),
					fixed_t,
					"grenade aim lost dead target for " .. tostring(state.grenade_name)
				)
			else
				_debug_log(
					M.aim_target_log_key("grenade_aim_no_target", unit, state.aim_unit),
					fixed_t,
					"grenade aim unavailable for "
						.. tostring(state.grenade_name)
						.. " (no target unit resolved)"
						.. M.aim_target_log_suffix(unit, state.aim_unit)
				)
			end
		end
		return false
	end

	local aim_ok, aim_mode, aim_reason, projectile_data =
		M.set_bot_aim(unit, state.aim_unit, state.grenade_name, state.release_input)
	if aim_ok then
		if _debug_enabled() then
			log_aim_result(unit, state, fixed_t, aim_mode, aim_reason, projectile_data)
		end
		return true
	end

	if _debug_enabled() then
		_debug_log(
			M.aim_target_log_key("grenade_aim_unavailable", unit, state.aim_unit),
			fixed_t,
			"grenade aim unavailable for "
				.. tostring(state.grenade_name)
				.. " ("
				.. tostring(aim_reason)
				.. ")"
				.. M.aim_target_log_suffix(unit, state.aim_unit)
		)
	end

	return false
end

-- After the release input is queued the engine can still be in the wield action:
-- the bot queues the release AIM_DELAY_S + throw_delay after the slot wield, before
-- the 1.4 s aim_hold chain at time_scale_1_5 (grenade_weapon_template_generator.lua:279-291).
-- The throw spawns along the look rotation at spawn_at_time
-- (action_throw_grenade.lua:40,96-111), so keep re-solving against the committed
-- target while the engine wields, aims or throws. The release is committed, so a
-- failed solve keeps the last aim instead of aborting.
function M.hold_release_aim(unit, state, fixed_t)
	local decision = state.decision
	if decision and _grenade_tactics and _grenade_tactics.uses_position(decision) then
		return (M.set_bot_aim_position(unit, decision.placement_position, state.grenade_name, state.release_input))
	end

	local aim_ok, aim_mode, aim_reason, projectile_data =
		M.set_bot_aim(unit, state.aim_unit, state.grenade_name, state.release_input)
	if aim_ok and _debug_enabled() then
		log_aim_result(unit, state, fixed_t, aim_mode, aim_reason, projectile_data)
	end

	return aim_ok
end

function M.init(deps)
	deps = deps or {}
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled or function()
		return false
	end
	_equipped_grenade_ability = deps.equipped_grenade_ability
	_grenade_profiles = deps.grenade_profiles
	_grenade_tactics = deps.grenade_tactics
	_resolve_grenade_projectile_data = M.resolve_grenade_projectile_data
	_solve_ballistic_rotation = M.solve_ballistic_rotation
	_weapon_templates = nil
	_weapon_template_by_inventory_item_name = nil
	_projectile_template_by_inventory_item_name = nil
	_Trajectory = nil
	_missing_los_method_warned = nil
end

function M.wire(refs)
	refs = refs or {}
	local bot_targeting = refs.bot_targeting
	_equipped_grenade_ability = refs.equipped_grenade_ability or _equipped_grenade_ability
	_resolve_bot_target_unit_fn = bot_targeting and bot_targeting.resolve_bot_target_unit or nil
	_resolve_precision_target_unit_fn = bot_targeting and bot_targeting.resolve_precision_target_unit or nil
	_resolve_grenade_projectile_data = refs.resolve_grenade_projectile_data or M.resolve_grenade_projectile_data
	_solve_ballistic_rotation = refs.solve_ballistic_rotation or M.solve_ballistic_rotation
end

return M

-- Shared setup for the grenade_fallback_*_spec.lua files (grenade throw state machine, #4).

local test_helper = require("tests.test_helper")

-- Per-test mutable state. reset() reassigns these fields exactly as the
-- original spec reassigned its upvalues.
local S = {}

-- Controllable mock time
S.mock_time = 0
local _original_require = require

-- Mock extensions per unit
local _extensions = {}

-- Recorded action_input calls
S.recorded_inputs = {}
S.debug_logs = {}
S.event_decisions = {}
S.event_emissions = {}
S.aim_calls = {}
S.grenade_state_by_unit = {}
S.last_grenade_charge_event_by_unit = {}
S.perf_calls = {}
S.recorded_casts = {}
S.build_context_calls = 0
S.heuristic_calls = 0
local _saved_globals = {}
local unit = "bot_unit_1"

-- Mock ability_extension
S.can_use_grenade = true
S.remaining_grenade_charges = 10

local mock_ability_extension = test_helper.make_player_ability_extension({
	can_use_ability = function(_self, ability_name)
		if ability_name == "grenade_ability" then
			return S.can_use_grenade
		end
		return false
	end,
	remaining_ability_charges = function()
		return S.remaining_grenade_charges
	end,
})

-- Mock action_input_extension
local mock_action_input_extension = test_helper.make_player_action_input_extension({
	bot_queue_action_input = function(_self, component, input_name, extra)
		S.recorded_inputs[#S.recorded_inputs + 1] = {
			component = component,
			input = input_name,
			extra = extra,
			stage_at_queue = S.grenade_state_by_unit[unit] and S.grenade_state_by_unit[unit].stage or nil,
		}
	end,
})

local mock_bot_unit_input = test_helper.make_bot_unit_input({
	set_aiming = function(_self, aiming, soft, use_rotation)
		S.aim_calls[#S.aim_calls + 1] = {
			method = "set_aiming",
			aiming = aiming,
			soft = soft,
			use_rotation = use_rotation,
		}
	end,
	set_aim_rotation = function(_self, rotation)
		S.aim_calls[#S.aim_calls + 1] = {
			method = "set_aim_rotation",
			rotation = rotation,
		}
	end,
	set_aim_position = function(_self, position)
		S.aim_calls[#S.aim_calls + 1] = {
			method = "set_aim_position",
			position = position,
		}
	end,
})

local mock_input_extension = test_helper.make_player_input_extension({
	bot_unit_input = mock_bot_unit_input,
})

-- Mock unit_data component state
S.wielded_slot = "slot_secondary"
S.component_state_by_name = {}

-- Mock ScriptUnit
-- Mock heuristic result
S.heuristic_result = true
S.heuristic_rule = "grenade_generic"

-- Mock suppression
S.is_suppressed_result = false
S.is_suppressed_reason = nil

-- Mock combat ability lock
S.combat_ability_active = false
S.debug_enabled_result = false
S.grenades_enabled_result = true
S.warp_weapon_peril_threshold = 0.99
S.query_weapon_switch_lock = function()
	return false
end

-- Load the module
local GrenadeFallback = dofile("scripts/mods/BetterBots/grenade_fallback.lua")
local GrenadeProfiles = dofile("scripts/mods/BetterBots/grenade_profiles.lua")
local GrenadeAim = dofile("scripts/mods/BetterBots/grenade_aim.lua")
local GrenadeRuntime = dofile("scripts/mods/BetterBots/grenade_runtime.lua")

local function install_globals()
	_saved_globals.ScriptUnit = rawget(_G, "ScriptUnit")
	_saved_globals.ALIVE = rawget(_G, "ALIVE")
	_saved_globals.HEALTH_ALIVE = rawget(_G, "HEALTH_ALIVE")
	_saved_globals.Unit = rawget(_G, "Unit")

	rawset(_G, "ScriptUnit", {
		has_extension = function(u, system_name)
			local exts = _extensions[u]
			return exts and exts[system_name] or nil
		end,
	})
end

local function restore_globals()
	rawset(_G, "ScriptUnit", _saved_globals.ScriptUnit)
	rawset(_G, "ALIVE", _saved_globals.ALIVE)
	rawset(_G, "HEALTH_ALIVE", _saved_globals.HEALTH_ALIVE)
	rawset(_G, "Unit", _saved_globals.Unit)
end

S.blackboard = {}

local function find_debug_log(pattern)
	for i = 1, #S.debug_logs do
		if string.find(S.debug_logs[i].message, pattern, 1, true) then
			return S.debug_logs[i]
		end
	end

	return nil
end

local function reset()
	S.mock_time = 10.0
	_G.require = _original_require
	S.can_use_grenade = true
	S.remaining_grenade_charges = 10
	S.wielded_slot = "slot_secondary"
	S.heuristic_result = true
	S.heuristic_rule = "grenade_generic"
	S.is_suppressed_result = false
	S.is_suppressed_reason = nil
	S.combat_ability_active = false
	S.debug_enabled_result = false
	S.grenades_enabled_result = true
	S.warp_weapon_peril_threshold = 0.99
	S.query_weapon_switch_lock = function()
		return false
	end
	S.recorded_inputs = {}
	S.debug_logs = {}
	S.event_decisions = {}
	S.event_emissions = {}
	S.aim_calls = {}
	S.grenade_state_by_unit = {}
	S.last_grenade_charge_event_by_unit = {}
	S.perf_calls = {}
	S.recorded_casts = {}
	S.build_context_calls = 0
	S.heuristic_calls = 0
	S.component_state_by_name = {}
	S.component_state_by_name.weapon_action = {
		template_name = "autogun_p1_m1",
		current_action_name = "none",
	}
	S.blackboard = {}

	_extensions[unit] = {
		ability_system = mock_ability_extension,
		action_input_system = mock_action_input_extension,
		input_system = mock_input_extension,
		unit_data_system = test_helper.make_player_unit_data_extension({
			inventory = { wielded_slot = S.wielded_slot },
			weapon_action = S.component_state_by_name.weapon_action,
		}, {
			read_component = function(_self, component_name)
				if component_name == "inventory" then
					return { wielded_slot = S.wielded_slot }
				end
				return S.component_state_by_name[component_name]
			end,
		}),
	}
	_extensions.enemy_1 = nil

	_G.POSITION_LOOKUP = {
		[unit] = { x = 0, y = 0, z = 0 },
		enemy_1 = { x = 10, y = 0, z = 0 },
	}
	_G.ALIVE = {
		[unit] = true,
		enemy_1 = true,
	}
	_G.HEALTH_ALIVE = {
		enemy_1 = true,
	}
	_G.Unit = {
		alive = function(target_unit)
			return _G.ALIVE and _G.ALIVE[target_unit] == true
		end,
	}

	GrenadeFallback.init({
		mod = { echo = function() end },
		unit_label = tostring,
		debug_log = function(key, fixed_t, message)
			S.debug_logs[#S.debug_logs + 1] = {
				key = key,
				fixed_t = fixed_t,
				message = message,
			}
		end,
		debug_enabled = function()
			return S.debug_enabled_result
		end,
		fixed_time = function()
			return S.mock_time
		end,
		event_log = {
			is_enabled = function()
				return true
			end,
			next_attempt_id = function()
				return 7
			end,
			emit = function(event)
				S.event_emissions[#S.event_emissions + 1] = event
			end,
			emit_decision = function(_fixed_t, bot_slot, ability_name, template_name, result, rule, source, context)
				S.event_decisions[#S.event_decisions + 1] = {
					bot = bot_slot,
					ability = ability_name,
					template = template_name,
					result = result,
					rule = rule,
					source = source,
					context = context,
				}
			end,
		},
		bot_slot_for_unit = function()
			return "slot1"
		end,
		is_suppressed = function()
			return S.is_suppressed_result, S.is_suppressed_reason
		end,
		warp_weapon_peril_threshold = function()
			return S.warp_weapon_peril_threshold
		end,
		grenade_state_by_unit = S.grenade_state_by_unit,
		last_grenade_charge_event_by_unit = S.last_grenade_charge_event_by_unit,
		perf = {
			begin = function()
				return {}
			end,
			finish = function(tag, _start_clock, _elapsed_s, opts)
				S.perf_calls[#S.perf_calls + 1] = {
					tag = tag,
					include_total = not (opts and opts.include_total == false),
				}
			end,
		},
		grenade_profiles = GrenadeProfiles,
		grenade_aim = GrenadeAim,
		grenade_runtime = GrenadeRuntime,
		bot_performance = {
			record_queued = function() end,
			record_blocked = function() end,
			record_cast = function(cast_unit, kind)
				S.recorded_casts[#S.recorded_casts + 1] = { unit = cast_unit, kind = kind }
			end,
		},
	})

	GrenadeFallback.wire({
		build_context = function()
			S.build_context_calls = S.build_context_calls + 1
			return { num_nearby = 3, target_enemy = "enemy_1" }
		end,
		evaluate_grenade_heuristic = function(_name, _ctx)
			S.heuristic_calls = S.heuristic_calls + 1
			return S.heuristic_result, S.heuristic_rule
		end,
		equipped_grenade_ability = function(_u)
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
end

-- Helper: advance state machine from idle to a target stage
local function advance_to_stage(target_stage)
	GrenadeFallback.try_queue(unit, S.blackboard)
	if target_stage == "wield" then
		return
	end

	S.wielded_slot = "slot_grenade_ability"
	S.mock_time = S.mock_time + 0.5
	GrenadeFallback.try_queue(unit, S.blackboard)
	if target_stage == "wait_aim" then
		return
	end

	S.mock_time = S.mock_time + 0.5
	GrenadeFallback.try_queue(unit, S.blackboard)
	if target_stage == "wait_throw" then
		return
	end

	S.mock_time = S.mock_time + 0.5
	GrenadeFallback.try_queue(unit, S.blackboard)
	-- now in wait_unwield
end

local function perf_tags()
	local tags = {}
	for i = 1, #S.perf_calls do
		local call = S.perf_calls[i]
		tags[#tags + 1] = call.tag .. ":" .. tostring(call.include_total)
	end
	return tags
end

return {
	state = S,
	test_helper = test_helper,
	_original_require = _original_require,
	_extensions = _extensions,
	unit = unit,
	mock_ability_extension = mock_ability_extension,
	mock_action_input_extension = mock_action_input_extension,
	mock_bot_unit_input = mock_bot_unit_input,
	mock_input_extension = mock_input_extension,
	GrenadeFallback = GrenadeFallback,
	GrenadeProfiles = GrenadeProfiles,
	GrenadeAim = GrenadeAim,
	GrenadeRuntime = GrenadeRuntime,
	install_globals = install_globals,
	restore_globals = restore_globals,
	find_debug_log = find_debug_log,
	reset = reset,
	advance_to_stage = advance_to_stage,
	perf_tags = perf_tags,
}

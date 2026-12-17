-- Shared setup for the revive_ability_*_spec.lua files.

local test_helper = require("tests.test_helper")

-- Per-test mutable state. reset() and init_module() reassign these fields
-- exactly as the original spec reassigned its upvalues.
local S = {}

S.extensions = {}
S.debug_logs = {}
S.debug_on = false
S.recorded_inputs = {}
S.suppressed = false
S.suppressed_reason = nil
S.combat_template_enabled = true
S.grenade_sequence_active = false
S.hook_require_callbacks = {}
S.hook_safe_calls = {}
S.hook_calls = {}
local _saved_globals = {}

local _orig_require = require
local _ability_templates = {}
S.bot_actions = {}
local function _mock_require(path)
	if path == "scripts/settings/ability/ability_templates/ability_templates" then
		return _ability_templates
	end
	if path == "scripts/settings/breed/breed_actions/bot_actions" then
		return S.bot_actions
	end
	if path:match("^scripts/") then
		return {}
	end
	return _orig_require(path)
end

local SharedRules = dofile("scripts/mods/BetterBots/shared_rules.lua")
local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
local ReviveAbility = dofile("scripts/mods/BetterBots/revive_ability.lua")
local RevivePriority = dofile("scripts/mods/BetterBots/revive_priority.lua")

local function install_globals()
	_saved_globals.ScriptUnit = rawget(_G, "ScriptUnit")
	_saved_globals.ALIVE = rawget(_G, "ALIVE")
	_saved_globals.HEALTH_ALIVE = rawget(_G, "HEALTH_ALIVE")
	_saved_globals.POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP")
	_saved_globals.Managers = rawget(_G, "Managers")
	_saved_globals.require = rawget(_G, "require")

	rawset(_G, "ScriptUnit", {
		has_extension = function(unit, system_name)
			local unit_exts = S.extensions[unit]
			return unit_exts and unit_exts[system_name] or nil
		end,
		extension = function(unit, system_name)
			local ext = S.extensions[unit] and S.extensions[unit][system_name]
			if not ext then
				error("No extension " .. system_name .. " for " .. tostring(unit))
			end
			return ext
		end,
	})
	rawset(
		_G,
		"ALIVE",
		setmetatable({}, {
			__index = function()
				return true
			end,
		})
	)
	rawset(
		_G,
		"HEALTH_ALIVE",
		setmetatable({}, {
			__index = function()
				return true
			end,
		})
	)
	rawset(_G, "POSITION_LOOKUP", {})
	rawset(_G, "Managers", {
		state = {
			extension = {
				system = function()
					return nil
				end,
			},
		},
	})
	rawset(_G, "require", _mock_require)
end

local function restore_globals()
	rawset(_G, "require", _saved_globals.require)
	rawset(_G, "Managers", _saved_globals.Managers)
	rawset(_G, "POSITION_LOOKUP", _saved_globals.POSITION_LOOKUP)
	rawset(_G, "HEALTH_ALIVE", _saved_globals.HEALTH_ALIVE)
	rawset(_G, "ALIVE", _saved_globals.ALIVE)
	rawset(_G, "ScriptUnit", _saved_globals.ScriptUnit)
end

-- Mock factories
local function make_unit(id)
	return { _test_id = id or "bot_1" }
end

local function make_action_input_ext()
	return test_helper.make_player_action_input_extension({
		bot_queue_action_input = function(_, component, input, raw)
			S.recorded_inputs[#S.recorded_inputs + 1] = {
				component = component,
				input = input,
				raw = raw,
			}
		end,
		action_input_parsers = {},
	})
end

local function make_ability_ext(can_use, charges, opts)
	local combat_ability_name = opts and opts.combat_ability_name or "test_combat_ability"
	local combat_ability_tweak_data = opts and opts.combat_ability_tweak_data or nil
	return test_helper.make_player_ability_extension({
		can_use_ability = function(_, _ability_type)
			return can_use
		end,
		remaining_ability_charges = function(_, _ability_type)
			return charges or 1
		end,
		action_input_is_currently_valid = function(_, _ability_component_name, _action_input, _used_input, _fixed_t)
			return true
		end,
		_equipped_abilities = {
			combat_ability = {
				name = combat_ability_name,
				ability_template_tweak_data = combat_ability_tweak_data,
			},
		},
	})
end

local function make_unit_data_ext(template_name, state_name)
	return test_helper.make_player_unit_data_extension({
		combat_ability_action = { template_name = template_name or "none" },
		character_state = { state_name = state_name or "walking" },
	})
end

local function setup_human_unit(unit, state_name, disabling_type, disabling_unit)
	local components = {
		combat_ability_action = { template_name = "none" },
		character_state = { state_name = state_name or "walking" },
		disabled_character_state = {
			is_disabled = disabling_type ~= nil,
			disabling_type = disabling_type or "none",
			disabling_unit = disabling_unit,
		},
	}
	S.extensions[unit] = {
		unit_data_system = test_helper.make_player_unit_data_extension(components),
	}
	return components
end

local _perception_enemy_count = 3

local function make_perception_ext(num_enemies)
	return test_helper.make_bot_perception_extension({
		enemies_in_proximity = function()
			local n = num_enemies or _perception_enemy_count
			return {}, n
		end,
	})
end

local function setup_unit(unit, template_name, can_use, charges, num_enemies, opts)
	local action_input_ext = make_action_input_ext()
	local ability_ext = make_ability_ext(can_use ~= false, charges or 1, opts)
	local unit_data_ext = make_unit_data_ext(template_name)
	local perception_ext = make_perception_ext(num_enemies)
	S.extensions[unit] = {
		unit_data_system = unit_data_ext,
		ability_system = ability_ext,
		action_input_system = action_input_ext,
		perception_system = perception_ext,
	}
	return action_input_ext, ability_ext, unit_data_ext
end

local function make_blackboard()
	return {}
end

S.fallback_state = {}
S.event_log_events = {}
S.fixed_t = 100

local function init_module(opts)
	S.fallback_state = {}
	S.event_log_events = {}
	S.debug_logs = {}
	S.recorded_inputs = {}
	S.suppressed = false
	S.suppressed_reason = nil
	S.combat_template_enabled = true
	S.grenade_sequence_active = false
	S.fixed_t = 100
	S.bot_actions = opts and opts.bot_actions
		or {
			shoot = {
				aim_speed = { 10, 10, 12, 20, 20 },
			},
			shoot_priority_target = {},
		}

	ReviveAbility.init({
		revive_priority = RevivePriority,
		mod = {
			echo = function() end,
			hook = function() end,
			hook_require = function() end,
		},
		unit_label = tostring,
		debug_log = function(key, fixed_t, message)
			S.debug_logs[#S.debug_logs + 1] = { key = key, fixed_t = fixed_t, message = message }
		end,
		debug_enabled = function()
			return S.debug_on
		end,
		fixed_time = function()
			return S.fixed_t
		end,
		is_suppressed = function()
			return S.suppressed, S.suppressed_reason
		end,
		equipped_combat_ability_name = function()
			return "test_ability"
		end,
		fallback_state_by_unit = S.fallback_state,
		perf = nil,
		shared_rules = SharedRules,
		combat_ability_identity = CombatAbilityIdentity,
		is_feature_enabled = function(feature_name)
			if opts and opts.disabled_features and opts.disabled_features[feature_name] then
				return false
			end
			return true
		end,
		hogtied_rescue_distance = function()
			return opts and opts.hogtied_rescue_distance or 30
		end,
	})

	local mock_meta_data = {
		inject = function() end,
	}
	local mock_event_log = {
		is_enabled = function()
			return true
		end,
		emit = function(evt)
			S.event_log_events[#S.event_log_events + 1] = evt
		end,
	}
	local mock_debug = {
		bot_slot_for_unit = function()
			return 1
		end,
	}

	ReviveAbility.wire({
		MetaData = opts and opts.meta_data or mock_meta_data,
		EventLog = mock_event_log,
		Debug = mock_debug,
		is_combat_template_enabled = function()
			return S.combat_template_enabled
		end,
		is_grenade_sequence_active = function()
			return S.grenade_sequence_active, S.grenade_sequence_active and "frag_grenade" or nil
		end,
	})
end

-- Body of the original top-level before_each.
local function reset()
	S.extensions = {}
	S.hook_require_callbacks = {}
	S.hook_safe_calls = {}
	S.hook_calls = {}
	init_module()
end

return {
	state = S,
	test_helper = test_helper,
	_ability_templates = _ability_templates,
	SharedRules = SharedRules,
	CombatAbilityIdentity = CombatAbilityIdentity,
	ReviveAbility = ReviveAbility,
	install_globals = install_globals,
	restore_globals = restore_globals,
	make_unit = make_unit,
	make_action_input_ext = make_action_input_ext,
	make_ability_ext = make_ability_ext,
	make_unit_data_ext = make_unit_data_ext,
	setup_human_unit = setup_human_unit,
	make_perception_ext = make_perception_ext,
	setup_unit = setup_unit,
	make_blackboard = make_blackboard,
	init_module = init_module,
	reset = reset,
}

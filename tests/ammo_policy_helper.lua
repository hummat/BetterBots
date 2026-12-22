-- Shared setup for the ammo_policy_*_spec.lua files.

local AmmoPolicy = dofile("scripts/mods/BetterBots/ammo_policy.lua")

-- Per-test mutable state. reset() reassigns these fields exactly as the
-- original spec reassigned its upvalues.
local S = {}
S.captured_hook_require = {}
local saved_unit
local saved_script_unit
local saved_position_lookup
local saved_vector3
local saved_blackboards

local function reset()
	S.update_hook = nil
	S.captured_hook_require = {}
	S.debug_logs = {}
	S.now = 100
	saved_unit = rawget(_G, "Unit")
	saved_script_unit = rawget(_G, "ScriptUnit")
	saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
	saved_vector3 = rawget(_G, "Vector3")
	saved_blackboards = rawget(_G, "BLACKBOARDS")
end

local function restore_globals()
	_G.Unit = saved_unit
	_G.ScriptUnit = saved_script_unit
	_G.POSITION_LOOKUP = saved_position_lookup
	_G.Vector3 = saved_vector3
	_G.BLACKBOARDS = saved_blackboards
end

local function install_module(overrides)
	AmmoPolicy.init({
		mod = {
			hook_safe = function(_, _, _, fn)
				-- One call per second, so each call is past the ammo check interval.
				S.update_hook = function(...)
					S.now = S.now + 1
					return fn(...)
				end
			end,
			hook = function(_, target, method_name, handler)
				local original = target[method_name]
				target[method_name] = function(...)
					return handler(original, ...)
				end
			end,
			hook_require = function(_, path, callback)
				S.captured_hook_require[path] = callback
			end,
		},
		unit_label = tostring,
		debug_log = function(key, fixed_t, message)
			S.debug_logs[#S.debug_logs + 1] = {
				key = key,
				fixed_t = fixed_t,
				message = message,
			}
		end,
		debug_enabled = function()
			return overrides and overrides.debug_enabled or false
		end,
		fixed_time = overrides and overrides.fixed_time or function()
			return S.now
		end,
		perf = nil,
		ammo_module = overrides and overrides.ammo_module,
		ability_extension = overrides and overrides.ability_extension,
		nearby_grenade_pickups = overrides and overrides.nearby_grenade_pickups,
		bot_slot_for_unit = overrides and overrides.bot_slot_for_unit,
		settings = overrides and overrides.settings,
		com_wheel = overrides and overrides.com_wheel,
		is_enabled = overrides and overrides.is_enabled,
		pickup_recently_tagged = overrides and overrides.pickup_recently_tagged,
		bot_group_for_unit = overrides and overrides.bot_group_for_unit,
		blackboard_write_component = overrides and overrides.blackboard_write_component,
	})
end

local function find_debug_log(pattern)
	for i = 1, #S.debug_logs do
		if string.find(S.debug_logs[i].message, pattern, 1, true) then
			return S.debug_logs[i]
		end
	end

	return nil
end

local function count_debug_logs(pattern)
	local count = 0

	for i = 1, #S.debug_logs do
		if string.find(S.debug_logs[i].message, pattern, 1, true) then
			count = count + 1
		end
	end

	return count
end

return {
	state = S,
	AmmoPolicy = AmmoPolicy,
	reset = reset,
	restore_globals = restore_globals,
	install_module = install_module,
	find_debug_log = find_debug_log,
	count_debug_logs = count_debug_logs,
}

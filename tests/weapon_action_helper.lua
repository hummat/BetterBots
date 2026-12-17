-- Shared setup for the weapon_action_*_spec.lua files.

local assert = require("luassert")
local test_helper = require("tests.test_helper")

-- Per-test mutable state. reset() reassigns these fields exactly as the
-- original spec reassigned its upvalues.
local S = {}

local _extensions = {}
local _blackboards = {}
S.debug_logs = {}
S.echoes = {}
S.warnings = {}
local _saved_globals = {}
local _saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
local _saved_vector3 = rawget(_G, "Vector3")
local _saved_quaternion = rawget(_G, "Quaternion")

local WeaponActionLogging = dofile("scripts/mods/BetterBots/weapon_action_logging.lua")
local WeaponActionShoot = dofile("scripts/mods/BetterBots/weapon_action_shoot.lua")
local WeaponActionVoidblast = dofile("scripts/mods/BetterBots/weapon_action_voidblast.lua")
local WeaponAction = dofile("scripts/mods/BetterBots/weapon_action.lua")

local vec_mt = {}

vec_mt.__add = function(a, b)
	return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, vec_mt)
end

vec_mt.__sub = function(a, b)
	return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, vec_mt)
end

vec_mt.__mul = function(a, b)
	if type(a) == "number" then
		return setmetatable({ x = a * b.x, y = a * b.y, z = a * b.z }, vec_mt)
	end

	return setmetatable({ x = a.x * b, y = a.y * b, z = a.z * b }, vec_mt)
end

local function vec(x, y, z)
	return setmetatable({ x = x, y = y, z = z }, vec_mt)
end

local function install_rotation_math_globals()
	_G.Vector3 = {
		flat = function(v)
			return vec(v.x, v.y, 0)
		end,
		normalize = function(v)
			local length = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
			if length == 0 then
				return vec(0, 0, 0)
			end

			return vec(v.x / length, v.y / length, v.z / length)
		end,
		up = function()
			return vec(0, 0, 1)
		end,
		right = function()
			return vec(1, 0, 0)
		end,
		length_squared = function(v)
			return v.x * v.x + v.y * v.y + v.z * v.z
		end,
	}

	local Quaternion = {}
	Quaternion.look = function(direction)
		local yaw = math.atan(direction.x, direction.y)
		local flat_length = math.sqrt(direction.x * direction.x + direction.y * direction.y)
		local pitch = math.atan(direction.z, flat_length)

		return {
			yaw = yaw,
			pitch = pitch,
		}
	end
	Quaternion.multiply = function(a, b)
		return {
			yaw = a.yaw or 0,
			pitch = (a.pitch or 0) + (b.angle or 0),
		}
	end
	Quaternion.to_yaw_pitch_roll = function(rotation)
		return rotation.yaw or 0, rotation.pitch or 0, rotation.roll or 0
	end
	Quaternion.from_yaw_pitch_roll = function(yaw, pitch, roll)
		return {
			yaw = yaw,
			pitch = pitch,
			roll = roll,
		}
	end

	setmetatable(Quaternion, {
		__call = function(_, axis, angle)
			return {
				axis = axis,
				angle = angle,
			}
		end,
	})

	_G.Quaternion = Quaternion
end

local function install_globals()
	_saved_globals.ScriptUnit = rawget(_G, "ScriptUnit")
	_saved_globals.BLACKBOARDS = rawget(_G, "BLACKBOARDS")
	_saved_globals.HEALTH_ALIVE = rawget(_G, "HEALTH_ALIVE")
	_saved_globals.ALIVE = rawget(_G, "ALIVE")
	_saved_globals.Unit = rawget(_G, "Unit")

	rawset(_G, "ScriptUnit", {
		has_extension = function(unit, system_name)
			local exts = _extensions[unit]
			return exts and exts[system_name] or nil
		end,
	})

	rawset(
		_G,
		"BLACKBOARDS",
		setmetatable({}, {
			__index = function(_, unit)
				return _blackboards[unit]
			end,
		})
	)
end

local function restore_globals()
	rawset(_G, "BLACKBOARDS", _saved_globals.BLACKBOARDS)
	rawset(_G, "ScriptUnit", _saved_globals.ScriptUnit)
end

local function reset(opts)
	opts = opts or {}
	local ammo = opts.ammo

	for unit in pairs(_extensions) do
		_extensions[unit] = nil
	end
	for unit in pairs(_blackboards) do
		_blackboards[unit] = nil
	end
	S.debug_logs = {}
	S.echoes = {}
	S.warnings = {}
	if ammo == nil and not opts.no_ammo then
		ammo = {
			current_slot_percentage = function()
				return 0.35
			end,
		}
	end

	WeaponAction.init({
		mod = opts.mod or {
			hook_require = function() end,
			hook = function() end,
			hook_safe = function() end,
			echo = function(_, message)
				S.echoes[#S.echoes + 1] = message
			end,
			warning = function(_, message)
				S.warnings[#S.warnings + 1] = message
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
			return true
		end,
		fixed_time = function()
			return 12
		end,
		bot_slot_for_unit = function()
			return 3
		end,
		ammo = ammo,
		is_enabled = opts.is_enabled,
		ranged_ads_policy = opts.ranged_ads_policy or function(weapon_template)
			local keywords = weapon_template and weapon_template.keywords or {}
			for i = 1, #keywords do
				if keywords[i] == "flamer" then
					return {
						family = "flamer",
						hipfire_distance_sq = 100,
					}
				end
			end

			return nil
		end,
		is_ads_policy_enabled = opts.is_ads_policy_enabled,
		is_burst_fire_enabled = opts.is_burst_fire_enabled,
		warp_weapon_peril_threshold = opts.warp_weapon_peril_threshold or function()
			return 0.99
		end,
		is_weakspot_aim_enabled = opts.is_weakspot_aim_enabled or function()
			return true
		end,
		weapon_action_logging = WeaponActionLogging,
		weapon_action_shoot = WeaponActionShoot,
		weapon_action_voidblast = WeaponActionVoidblast,
	})
end

local function make_hooking_mod(hook_targets)
	return {
		hook_require = function(_, path, callback)
			local target = hook_targets[path]
			if target then
				callback(target)
			end
		end,
		hook = function(_, target, method_name, handler)
			local original = target[method_name]
			target[method_name] = function(...)
				return handler(original, ...)
			end
		end,
		hook_safe = function(_, target, method_name, handler)
			local original = target[method_name]
			target[method_name] = function(...)
				local result = original(...)
				handler(...)
				return result
			end
		end,
		echo = function(_, message)
			S.echoes[#S.echoes + 1] = message
		end,
		warning = function(_, message)
			S.warnings[#S.warnings + 1] = message
		end,
	}
end

local function make_duplicate_detecting_hooking_mod(hook_targets)
	local installed = {}

	local function install_hook(hook_type, target, method_name, installer)
		local key = tostring(target) .. ":" .. tostring(method_name) .. ":" .. tostring(hook_type)
		assert.is_nil(installed[key], "duplicate " .. hook_type .. " install for " .. tostring(method_name))
		installed[key] = true
		return installer()
	end

	return {
		hook_require = function(_, path, callback)
			local target = hook_targets[path]
			if target then
				callback(target)
				callback(target)
			end
		end,
		hook = function(_, target, method_name, handler)
			return install_hook("hook", target, method_name, function()
				local original = target[method_name]
				target[method_name] = function(...)
					return handler(original, ...)
				end
			end)
		end,
		hook_safe = function(_, target, method_name, handler)
			return install_hook("hook_safe", target, method_name, function()
				local original = target[method_name]
				target[method_name] = function(...)
					local result = original(...)
					handler(...)
					return result
				end
			end)
		end,
		echo = function(_, message)
			S.echoes[#S.echoes + 1] = message
		end,
		warning = function(_, message)
			S.warnings[#S.warnings + 1] = message
		end,
	}
end

local function make_classname_duplicate_detecting_hooking_mod(path_to_targets)
	local installed = {}

	local function target_name(target)
		return tostring(rawget(target, "__name") or rawget(target, "name") or target)
	end

	local function install_hook(hook_type, target, method_name, installer)
		local key = target_name(target) .. ":" .. tostring(method_name) .. ":" .. tostring(hook_type)
		assert.is_nil(installed[key], "duplicate " .. hook_type .. " install for " .. tostring(method_name))
		installed[key] = true
		return installer()
	end

	return {
		hook_require = function(_, path, callback)
			local targets = path_to_targets[path]
			if targets then
				for i = 1, #targets do
					callback(targets[i])
				end
			end
		end,
		hook = function(_, target, method_name, handler)
			return install_hook("hook", target, method_name, function()
				local original = target[method_name]
				target[method_name] = function(...)
					return handler(original, ...)
				end
			end)
		end,
		hook_safe = function(_, target, method_name, handler)
			return install_hook("hook_safe", target, method_name, function()
				local original = target[method_name]
				target[method_name] = function(...)
					local result = original(...)
					handler(...)
					return result
				end
			end)
		end,
		echo = function(_, message)
			S.echoes[#S.echoes + 1] = message
		end,
		warning = function(_, message)
			S.warnings[#S.warnings + 1] = message
		end,
	}
end

local function make_dmf_like_hooking_mod(path_to_targets)
	local installed = {}

	local function install_hook(target, method_name, handler, installer)
		local key = tostring(target) .. ":" .. tostring(method_name)
		assert.is_nil(installed[key], "dmf duplicate method hook for " .. tostring(method_name))
		installed[key] = handler
		return installer()
	end

	return {
		hook_require = function(_, path, callback)
			local target = path_to_targets[path]
			if target then
				callback(target)
			end
		end,
		hook = function(_, target, method_name, handler)
			return install_hook(target, method_name, handler, function()
				local original = target[method_name]
				target[method_name] = function(...)
					return handler(original, ...)
				end
			end)
		end,
		hook_safe = function(_, target, method_name, handler)
			return install_hook(target, method_name, handler, function()
				local original = target[method_name]
				target[method_name] = function(...)
					local result = original(...)
					handler(...)
					return result
				end
			end)
		end,
		echo = function(_, message)
			S.echoes[#S.echoes + 1] = message
		end,
		warning = function(_, message)
			S.warnings[#S.warnings + 1] = message
		end,
	}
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

local function find_warning(pattern)
	for i = 1, #S.warnings do
		if string.find(S.warnings[i], pattern, 1, true) then
			return S.warnings[i]
		end
	end

	return nil
end

local function find_echo(pattern)
	for i = 1, #S.echoes do
		if string.find(S.echoes[i], pattern, 1, true) then
			return S.echoes[i]
		end
	end

	return nil
end
-- Body of the original weapon_action describe's after_each.
local function restore_globals_after_each()
	rawset(_G, "POSITION_LOOKUP", _saved_position_lookup)
	rawset(_G, "Vector3", _saved_vector3)
	rawset(_G, "Quaternion", _saved_quaternion)
	rawset(_G, "HEALTH_ALIVE", _saved_globals.HEALTH_ALIVE)
	rawset(_G, "ALIVE", _saved_globals.ALIVE)
	rawset(_G, "Unit", _saved_globals.Unit)
end

return {
	state = S,
	test_helper = test_helper,
	_extensions = _extensions,
	_blackboards = _blackboards,
	_saved_globals = _saved_globals,
	WeaponActionLogging = WeaponActionLogging,
	WeaponActionShoot = WeaponActionShoot,
	WeaponActionVoidblast = WeaponActionVoidblast,
	WeaponAction = WeaponAction,
	vec = vec,
	install_rotation_math_globals = install_rotation_math_globals,
	install_globals = install_globals,
	restore_globals = restore_globals,
	restore_globals_after_each = restore_globals_after_each,
	reset = reset,
	make_hooking_mod = make_hooking_mod,
	make_duplicate_detecting_hooking_mod = make_duplicate_detecting_hooking_mod,
	make_classname_duplicate_detecting_hooking_mod = make_classname_duplicate_detecting_hooking_mod,
	make_dmf_like_hooking_mod = make_dmf_like_hooking_mod,
	find_debug_log = find_debug_log,
	count_debug_logs = count_debug_logs,
	find_warning = find_warning,
	find_echo = find_echo,
}

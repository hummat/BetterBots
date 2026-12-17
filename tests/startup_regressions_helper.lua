-- Shared helpers for the startup_regressions_*_spec files: source scanners, call and log finders,
-- and a boot of BetterBots.lua with the real module files. The fake-mod harness lives in
-- startup_regressions_harness.lua and is re-exported here.
local assert = require("luassert")
local test_helper = require("tests.test_helper")
local Localization = dofile("scripts/mods/BetterBots/BetterBots_localization.lua")
local Harness = require("tests.startup_regressions_harness")
local make_runtime_module = Harness.make_runtime_module
local make_bootstrap_harness = Harness.make_bootstrap_harness

local function has_bare_percent(str)
	local i = 1

	while i <= #str do
		local char = str:sub(i, i)

		if char == "%" then
			local next_char = str:sub(i + 1, i + 1)

			if next_char ~= "%" then
				return true
			end

			i = i + 2
		else
			i = i + 1
		end
	end

	return false
end

local function each_mod_source_file(callback)
	local handle = assert(io.popen("find scripts/mods/BetterBots -maxdepth 1 -name '*.lua' | sort"))
	for path in handle:lines() do
		callback(path)
	end
	handle:close()
end

local function read_file(path)
	local handle = assert(io.open(path, "r"))
	local source = assert(handle:read("*a"))
	handle:close()
	return source
end

local function read_bootstrap_surface()
	return read_file("scripts/mods/BetterBots/BetterBots.lua")
		.. "\n"
		.. read_file("scripts/mods/BetterBots/bootstrap.lua")
end

local function assert_module_loaded(source, filename)
	local direct = 'mod:io_dofile("BetterBots/scripts/mods/BetterBots/' .. filename .. '")'
	local via_bootstrap = 'load_module(mod, "' .. filename .. '")'

	assert.is_truthy(source:find(direct, 1, true) or source:find(via_bootstrap, 1, true))
end

local function find_named_call(calls, module_name)
	for i = 1, #calls do
		if calls[i].module == module_name then
			return calls[i]
		end
	end

	return nil
end

local function find_install_call(calls, module_name, method_name)
	for i = 1, #calls do
		local entry = calls[i]
		if entry.module == module_name and entry.method == method_name then
			return entry
		end
	end

	return nil
end

local function count_install_calls(calls, module_name, method_name)
	local count = 0

	for i = 1, #calls do
		local entry = calls[i]
		if entry.module == module_name and entry.method == method_name then
			count = count + 1
		end
	end

	return count
end

local function count_warnings(warnings, pattern)
	local count = 0

	for i = 1, #warnings do
		if string.find(warnings[i], pattern, 1, true) then
			count = count + 1
		end
	end

	return count
end

local function find_echo(echoes, pattern)
	for i = 1, #echoes do
		if string.find(echoes[i], pattern, 1, true) then
			return echoes[i]
		end
	end

	return nil
end

local function count_echoes(echoes, pattern)
	local count = 0

	for i = 1, #echoes do
		if string.find(echoes[i], pattern, 1, true) then
			count = count + 1
		end
	end

	return count
end

local function sorted_keys(map)
	local keys = {}

	for key in pairs(map) do
		keys[#keys + 1] = key
	end

	table.sort(keys)

	return keys
end

local function count_hooks(hook_registrations, target, method_name, hook_type)
	local count = 0

	for _, reg in ipairs(hook_registrations) do
		if reg.target == target and reg.method == method_name and reg.hook_type == hook_type then
			count = count + 1
		end
	end

	return count
end

local function trim(str)
	return (str:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function line_for_position(source, position)
	local line = 1
	for _ in source:sub(1, position):gmatch("\n") do
		line = line + 1
	end

	return line
end

local function read_call_argument(source, position)
	local depth = 0
	local quote
	local escaped = false

	for i = position, #source do
		local char = source:sub(i, i)
		if quote then
			if escaped then
				escaped = false
			elseif char == "\\" then
				escaped = true
			elseif char == quote then
				quote = nil
			end
		else
			if char == '"' or char == "'" then
				quote = char
			elseif char == "(" or char == "{" or char == "[" then
				depth = depth + 1
			elseif char == ")" or char == "}" or char == "]" then
				if depth > 0 then
					depth = depth - 1
				end
			elseif char == "," and depth == 0 then
				return trim(source:sub(position, i - 1)), i + 1
			end
		end
	end

	return nil, position
end

local function collect_method_hooks(path, source)
	local hooks = {}
	local patterns = {
		{ hook_type = "hook_safe", pattern = "([_%w]*mod):hook_safe%s*%(" },
		{ hook_type = "hook", pattern = "([_%w]*mod):hook%s*%(" },
	}

	for _, spec in ipairs(patterns) do
		local position = 1
		while true do
			local start_pos, open_pos = source:find(spec.pattern, position)
			if not start_pos then
				break
			end

			local target, method_pos = read_call_argument(source, open_pos + 1)
			local method_arg = target and read_call_argument(source, method_pos)
			local method_name = method_arg and method_arg:match([[^%s*["']([^"']+)["']%s*$]])
			if method_name then
				hooks[#hooks + 1] = {
					path = path,
					line = line_for_position(source, start_pos),
					target = target,
					method_name = method_name,
					hook_type = spec.hook_type,
				}
			end

			position = open_pos + 1
		end
	end

	return hooks
end

local function make_engine_stub()
	return setmetatable({}, {
		__index = function(stub, key)
			local child = make_engine_stub()
			rawset(stub, key, child)
			return child
		end,
	})
end

-- Boots BetterBots.lua with the real module files behind io_dofile, so every
-- hook_require that BetterBots.lua and the modules' init/register_hooks issue at
-- load passes through the real duplicate-path guard in BetterBots.lua. Only the
-- engine side (require of game scripts, engine globals, DMF) is faked. A path
-- built from a table element, loop variable, parameter or another file's
-- constant reaches the guard as its runtime value, so the static source scan's
-- blind spots do not apply here.
local function boot_betterbots_with_real_modules()
	local global_names = { "get_mod", "require", "ScriptUnit", "BLACKBOARDS", "Managers" }
	local saved_globals = {}
	for _, name in ipairs(global_names) do
		saved_globals[name] = rawget(_G, name)
	end
	local saved_require = require
	local registered_paths = {}
	local hook_require_callbacks = {}
	local settings = {}
	local persistent_tables = {}
	local engine_modules = {}
	-- DMF keeps one hook per (mod, obj, method) across hook/hook_safe/hook_origin
	-- and discards a second one with "Attempting to rehook active hook"
	-- (docs/dev/architecture.md Rule 1). Record every second hook instead.
	local hooked_methods = {}
	local duplicate_hooks = {}
	local function engine_label(obj)
		for path, module in pairs(engine_modules) do
			if module == obj then
				return path
			end
		end
		return tostring(obj)
	end
	local function record_hook(kind, obj, method)
		local methods = hooked_methods[obj]
		if not methods then
			methods = {}
			hooked_methods[obj] = methods
		end
		if methods[method] then
			duplicate_hooks[#duplicate_hooks + 1] =
				string.format("%s.%s (%s after %s)", engine_label(obj), tostring(method), kind, methods[method])
		else
			methods[method] = kind
		end
	end

	local fake_mod = {
		get = function(_, setting_id)
			return settings[setting_id]
		end,
		set = function(_, setting_id, value)
			settings[setting_id] = value
		end,
		io_dofile = function(_, path)
			local file = assert(
				path:match("^BetterBots/(scripts/mods/BetterBots/[%w_]+)$"),
				"unexpected io_dofile path: " .. tostring(path)
			)
			return dofile(file .. ".lua")
		end,
		hook_require = function(_, path, callback)
			registered_paths[#registered_paths + 1] = path
			hook_require_callbacks[path] = callback
		end,
		hook = function(_, obj, method)
			record_hook("hook", obj, method)
		end,
		hook_safe = function(_, obj, method)
			record_hook("hook_safe", obj, method)
		end,
		hook_origin = function(_, obj, method)
			record_hook("hook_origin", obj, method)
		end,
		persistent_table = function(_, id, default)
			if persistent_tables[id] == nil then
				persistent_tables[id] = default or {}
			end
			return persistent_tables[id]
		end,
	}
	-- The rest of the DMF API (hooks, commands, views, keybinds, logging, ...) is a
	-- no-op here. DMF has no `_`-prefixed members and no native hook_require_now, so
	-- those stay nil and BetterBots.lua installs its own guard exactly as in game.
	setmetatable(fake_mod, {
		__index = function(_, key)
			if type(key) ~= "string" or key:sub(1, 1) == "_" or key == "hook_require_now" then
				return nil
			end
			return function() end
		end,
	})

	rawset(_G, "get_mod", function(mod_name)
		assert.equals("BetterBots", mod_name)
		return fake_mod
	end)
	rawset(_G, "ScriptUnit", make_engine_stub())
	rawset(_G, "BLACKBOARDS", {})
	rawset(_G, "Managers", nil)
	rawset(_G, "require", function(path)
		if type(path) == "string" and path:match("^scripts/") then
			engine_modules[path] = engine_modules[path] or make_engine_stub()
			return engine_modules[path]
		end
		return saved_require(path)
	end)

	local ok, err = pcall(dofile, "scripts/mods/BetterBots/BetterBots.lua")

	-- Fire every hook_require callback against the engine stub, as the game does
	-- on first require, so hooks installed inside callbacks reach record_hook.
	-- Stub targets are not faithful engine tables, so callback errors are
	-- returned per path rather than failing the boot.
	local callback_errors = {}
	if ok then
		for path, callback in pairs(hook_require_callbacks) do
			local callback_ok, callback_err = pcall(callback, require(path))
			if not callback_ok then
				callback_errors[path] = tostring(callback_err)
			end
		end
	end

	for _, name in ipairs(global_names) do
		rawset(_G, name, saved_globals[name])
	end

	return ok, err, registered_paths, duplicate_hooks, callback_errors
end

return {
	test_helper = test_helper,
	Localization = Localization,
	has_bare_percent = has_bare_percent,
	each_mod_source_file = each_mod_source_file,
	read_file = read_file,
	read_bootstrap_surface = read_bootstrap_surface,
	assert_module_loaded = assert_module_loaded,
	find_named_call = find_named_call,
	find_install_call = find_install_call,
	count_install_calls = count_install_calls,
	count_warnings = count_warnings,
	find_echo = find_echo,
	count_echoes = count_echoes,
	sorted_keys = sorted_keys,
	count_hooks = count_hooks,
	trim = trim,
	line_for_position = line_for_position,
	read_call_argument = read_call_argument,
	collect_method_hooks = collect_method_hooks,
	make_runtime_module = make_runtime_module,
	make_bootstrap_harness = make_bootstrap_harness,
	make_engine_stub = make_engine_stub,
	boot_betterbots_with_real_modules = boot_betterbots_with_real_modules,
}

-- Shared setup for the ability_queue_*_spec.lua files.

local test_helper = require("tests.test_helper")

local SharedRules = dofile("scripts/mods/BetterBots/shared_rules.lua")
local AbilityQueue = dofile("scripts/mods/BetterBots/ability_queue.lua")
AbilityQueue.init({ shared_rules = SharedRules })

-- Saved globals that restore_globals() puts back after each test. Tests
-- reassign these fields, as they reassigned the original spec's upvalues.
local S = {}
S.saved_script_unit = _G.ScriptUnit
local saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
S.saved_require = require
local function make_perf_stub()
	local calls = {}
	return {
		calls = calls,
		begin = function()
			return {}
		end,
		finish = function(tag, _start_clock, _elapsed_s, opts)
			calls[#calls + 1] = {
				tag = tag,
				include_total = not (opts and opts.include_total == false),
			}
		end,
	}
end

-- Mirrors meta_data.lua's exported surface (inject, resolve) for templates
-- without a mod-owned override.
local function make_meta_data_stub(inject)
	return {
		inject = inject or function() end,
		resolve = function(_template_name, ability_template)
			return ability_template and ability_template.ability_meta_data
		end,
	}
end

local function restore_globals()
	_G.ScriptUnit = S.saved_script_unit
	_G.POSITION_LOOKUP = saved_position_lookup
	rawset(_G, "require", S.saved_require)
end

return {
	state = S,
	test_helper = test_helper,
	SharedRules = SharedRules,
	AbilityQueue = AbilityQueue,
	make_perf_stub = make_perf_stub,
	make_meta_data_stub = make_meta_data_stub,
	restore_globals = restore_globals,
}

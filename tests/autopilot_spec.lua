-- autopilot_spec.lua -- BetterBots scenario schedule on top of the devkit autopilot mod

local _saved_get_mod
local Autopilot
local _devkit
local _scenarios_run
local _echoes

-- Stub of the darktide-devkit `autopilot` mod's pull API (is_active, plan_value,
-- mission_elapsed_s); a test mod, not an engine class.
local function devkit(plan)
	return {
		active = true,
		elapsed = nil,
		is_active = function()
			return _devkit.active
		end,
		plan_value = function(key)
			return plan[key]
		end,
		mission_elapsed_s = function()
			return _devkit.elapsed
		end,
	}
end

local function at(elapsed)
	if _devkit then
		_devkit.elapsed = elapsed
	end
	Autopilot.update()
end

setup(function()
	_saved_get_mod = rawget(_G, "get_mod")
end)

teardown(function()
	rawset(_G, "get_mod", _saved_get_mod)
end)

before_each(function()
	_devkit = nil
	_scenarios_run = {}
	_echoes = {}
	_G.get_mod = function(name)
		assert.equals("autopilot", name)
		return _devkit
	end
	Autopilot = dofile("scripts/mods/BetterBots/autopilot.lua")
	Autopilot.init({
		mod = {
			echo = function(_self, message)
				_echoes[#_echoes + 1] = message
			end,
		},
		scenario_harness = {
			run = function(name)
				_scenarios_run[#_scenarios_run + 1] = name
				return true
			end,
		},
	})
end)

describe("autopilot", function()
	it("stays inert without the devkit autopilot mod", function()
		at(0)
		at(500)

		assert.same({}, _scenarios_run)
	end)

	it("runs nothing while the run is inactive or outside a mission", function()
		_devkit = devkit({ scenarios = "crusher_pack" })
		at(nil)
		_devkit.active = false
		at(30)

		assert.same({}, _scenarios_run)
	end)

	it("runs the planned scenarios from mission settle, one per interval", function()
		_devkit = devkit({
			scenarios = " crusher_pack, poxburster_push,,daemonhost_passive_near ",
			scenario_interval_s = "30",
		})
		at(0)
		assert.same({ "crusher_pack" }, _scenarios_run)
		at(29)
		assert.same({ "crusher_pack" }, _scenarios_run)
		at(30)
		at(45)
		assert.same({ "crusher_pack", "poxburster_push" }, _scenarios_run)
		at(60)
		at(500)
		assert.same({ "crusher_pack", "poxburster_push", "daemonhost_passive_near" }, _scenarios_run)
		assert.equals("BetterBots autopilot: scenario poxburster_push at 30s (spawned=true)", _echoes[2])
	end)

	it("falls back to a 60 s interval when the plan has none or an invalid one", function()
		_devkit = devkit({ scenarios = "crusher_pack,poxburster_push", scenario_interval_s = "soon" })
		at(0)
		at(59)
		assert.same({ "crusher_pack" }, _scenarios_run)
		at(60)
		assert.same({ "crusher_pack", "poxburster_push" }, _scenarios_run)
	end)
end)

-- autopilot_spec.lua -- BetterBots scenario schedule on top of the devkit autopilot mod

local _saved_get_mod
local Autopilot
local _devkit
local _scenarios_run
local _echoes
local _dashboard_calls

local function mod_stub()
	return {
		echo = function(_self, message)
			_echoes[#_echoes + 1] = message
		end,
	}
end

-- SkillDashboard's open/close API (skill_dashboard.lua); records the calls.
local function dashboard_stub()
	return {
		open = function()
			_dashboard_calls[#_dashboard_calls + 1] = "open"
		end,
		close = function()
			_dashboard_calls[#_dashboard_calls + 1] = "close"
		end,
	}
end

local function init_autopilot(skill_dashboard)
	Autopilot.init({
		mod = mod_stub(),
		scenario_harness = {
			run = function(name)
				_scenarios_run[#_scenarios_run + 1] = name
				return true
			end,
		},
		skill_dashboard = skill_dashboard,
	})
end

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
	_dashboard_calls = {}
	_G.get_mod = function(name)
		assert.equals("autopilot", name)
		return _devkit
	end
	Autopilot = dofile("scripts/mods/BetterBots/autopilot.lua")
	init_autopilot(nil)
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

	describe("skill dashboard capture", function()
		it("opens the dashboard at skill_dashboard_at_s and closes it 15 s later", function()
			init_autopilot(dashboard_stub())
			_devkit = devkit({ skill_dashboard_at_s = "40" })
			at(0)
			at(39)
			assert.same({}, _dashboard_calls)
			at(40)
			assert.same({ "open" }, _dashboard_calls)
			at(54)
			assert.same({ "open" }, _dashboard_calls)
			at(55)
			at(500)
			assert.same({ "open", "close" }, _dashboard_calls)
			assert.same({
				"BetterBots autopilot: skill dashboard opened at 40s",
				"BetterBots autopilot: skill dashboard closed at 55s",
			}, _echoes)
		end)

		it("writes the marker file scripts/autopilot.sh watches when it opens the dashboard", function()
			-- Darktide buffers its console log for minutes, so the screenshot watcher cannot
			-- wait for the "opened" log line; it waits for this file instead.
			local files = {}
			Autopilot.init({
				mod = mod_stub(),
				scenario_harness = {
					run = function()
						return true
					end,
				},
				skill_dashboard = dashboard_stub(),
				-- Mods.lua.io: only open/write/close of the standard Lua io library.
				io = {
					open = function(path, mode)
						assert.equals("w", mode)
						local parts = {}
						return {
							write = function(_self, text)
								parts[#parts + 1] = text
							end,
							close = function()
								files[path] = table.concat(parts)
							end,
						}
					end,
				},
				storage_dir = function()
					return "C:/Roaming/Fatshark/Darktide/"
				end,
			})
			_devkit = devkit({ skill_dashboard_at_s = "40" })
			at(0)
			at(39)
			assert.same({}, files)
			at(40)
			assert.same({ ["C:/Roaming/Fatshark/Darktide/betterbots_autopilot_dashboard.txt"] = "40\n" }, files)
		end)

		it("keeps the dashboard schedule running after the last scenario", function()
			init_autopilot(dashboard_stub())
			_devkit = devkit({ scenarios = "crusher_pack", skill_dashboard_at_s = "90" })
			at(0)
			at(90)
			at(105)
			assert.same({ "crusher_pack" }, _scenarios_run)
			assert.same({ "open", "close" }, _dashboard_calls)
		end)

		it("ignores the plan key without the dashboard module or with an invalid value", function()
			_devkit = devkit({ skill_dashboard_at_s = "10" })
			at(0)
			at(10)
			at(30)
			assert.same({ "BetterBots autopilot: ignored skill_dashboard_at_s: skill dashboard not loaded" }, _echoes)

			_echoes = {}
			init_autopilot(dashboard_stub())
			_devkit = devkit({ skill_dashboard_at_s = "soon" })
			at(0)
			at(500)
			assert.same({}, _dashboard_calls)
			assert.same({ "BetterBots autopilot: ignored skill_dashboard_at_s 'soon'" }, _echoes)
		end)
	end)
end)

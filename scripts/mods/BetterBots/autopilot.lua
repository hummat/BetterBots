-- autopilot.lua -- BetterBots scenarios during an unattended devkit autopilot run (dev tooling).
-- The darktide-devkit `autopilot` mod reads the plan, drives the menus and ends the run.
-- This module reads only the BetterBots plan keys `scenarios` (comma list) and
-- `scenario_interval_s` through that mod's pull API and runs the scenarios on an interval.
-- Without the devkit mod or an active plan it does nothing.
local M = {}

local DEFAULT_INTERVAL_S = 60

local _mod
local _scenario_harness
local _scenarios -- nil until the first mission frame of an active run
local _interval_s
local _next_index
local _next_t

local function _log(message)
	_mod:echo("BetterBots autopilot: " .. message)
end

local function _read_schedule(autopilot)
	_scenarios = {}
	for name in (autopilot.plan_value("scenarios") or ""):gmatch("[^,%s]+") do
		_scenarios[#_scenarios + 1] = name
	end

	local interval_text = autopilot.plan_value("scenario_interval_s")
	_interval_s = tonumber(interval_text) or DEFAULT_INTERVAL_S
	if interval_text and not tonumber(interval_text) then
		_log("ignored scenario_interval_s '" .. interval_text .. "'")
	end
end

function M.init(deps)
	_mod = deps.mod
	_scenario_harness = deps.scenario_harness
	_scenarios = nil
	_interval_s = DEFAULT_INTERVAL_S
	_next_index = 1
	_next_t = 0
end

function M.update()
	if _scenarios and _next_index > #_scenarios then
		return
	end

	local autopilot = get_mod("autopilot")
	if not autopilot or not autopilot.is_active() then
		return
	end

	-- Seconds since the devkit's mission settle (20 s after the player unit spawns).
	local elapsed = autopilot.mission_elapsed_s()
	if not elapsed then
		return
	end

	if not _scenarios then
		_read_schedule(autopilot)
	end

	if _next_index <= #_scenarios and elapsed >= _next_t then
		local name = _scenarios[_next_index]
		_next_index = _next_index + 1
		_next_t = elapsed + _interval_s
		local spawned = _scenario_harness.run(name)
		_log(string.format("scenario %s at %.0fs (spawned=%s)", name, elapsed, tostring(spawned)))
	end
end

return M

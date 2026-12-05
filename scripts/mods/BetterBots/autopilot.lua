-- autopilot.lua -- BetterBots scenarios during an unattended devkit autopilot run (dev tooling).
-- The darktide-devkit `autopilot` mod reads the plan, drives the menus and ends the run.
-- This module reads only the BetterBots plan keys `scenarios` (comma list),
-- `scenario_interval_s` and `skill_dashboard_at_s` through that mod's pull API, runs the
-- scenarios on an interval and opens the skill dashboard once for scripts/autopilot.sh's
-- screenshots, writing a marker file the script's watcher waits for. Without the devkit mod
-- or an active plan it does nothing.
local M = {}

local DEFAULT_INTERVAL_S = 60
-- How long the dashboard stays open; scripts/autopilot.sh captures within this window.
local DASHBOARD_OPEN_S = 15
-- Written to the skill history directory when the dashboard opens. Darktide buffers its console
-- log for minutes, so scripts/autopilot.sh cannot wait for the "opened" log line.
local DASHBOARD_MARKER_FILE = "betterbots_autopilot_dashboard.txt"

local _mod
local _scenario_harness
local _skill_dashboard -- SkillDashboard module, nil when it failed to load
local _io -- Mods.lua.io, nil when unavailable
local _storage_dir -- returns the skill history directory (trailing slash)
local _scenarios -- nil until the first mission frame of an active run
local _interval_s
local _next_index
local _next_t
local _dashboard_open_t -- mission second to open the dashboard; nil when not planned or opened
local _dashboard_close_t -- mission second to close it; set only while it is open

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

	local dashboard_text = autopilot.plan_value("skill_dashboard_at_s")
	if dashboard_text then
		local at_s = tonumber(dashboard_text)
		if not at_s then
			_log("ignored skill_dashboard_at_s '" .. dashboard_text .. "'")
		elseif not _skill_dashboard then
			_log("ignored skill_dashboard_at_s: skill dashboard not loaded")
		else
			_dashboard_open_t = at_s
		end
	end
end

-- Silent without io (unit tests, a build without Mods.lua); the watcher then reports no screenshots.
local function _write_dashboard_marker(elapsed)
	if not (_io and _storage_dir) then
		return
	end
	local path = _storage_dir() .. DASHBOARD_MARKER_FILE
	local handle, err = _io.open(path, "w")
	if not handle then
		_log("skill dashboard marker not written (" .. tostring(err) .. ")")
		return
	end
	handle:write(string.format("%.0f\n", elapsed))
	handle:close()
end

local function _update_dashboard(elapsed)
	if _dashboard_open_t and elapsed >= _dashboard_open_t then
		_dashboard_open_t = nil
		_dashboard_close_t = elapsed + DASHBOARD_OPEN_S
		_skill_dashboard.open()
		_write_dashboard_marker(elapsed)
		_log(string.format("skill dashboard opened at %.0fs", elapsed))
	elseif _dashboard_close_t and elapsed >= _dashboard_close_t then
		_dashboard_close_t = nil
		_skill_dashboard.close()
		_log(string.format("skill dashboard closed at %.0fs", elapsed))
	end
end

function M.init(deps)
	_mod = deps.mod
	_scenario_harness = deps.scenario_harness
	_skill_dashboard = deps.skill_dashboard
	_io = deps.io
	_storage_dir = deps.storage_dir
	_scenarios = nil
	_interval_s = DEFAULT_INTERVAL_S
	_next_index = 1
	_next_t = 0
	_dashboard_open_t = nil
	_dashboard_close_t = nil
end

function M.update()
	if _scenarios and _next_index > #_scenarios and not _dashboard_open_t and not _dashboard_close_t then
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

	_update_dashboard(elapsed)
end

return M

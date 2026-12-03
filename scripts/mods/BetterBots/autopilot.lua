-- autopilot.lua -- unattended validation run driven by a plan file (dev tooling).
-- scripts/autopilot.sh writes the plan into the game's working directory and launches the
-- game. Without that file this module does nothing. The plan is deleted as soon as it is
-- read, so a later manual launch never repeats the run.
local M = {}

local PLAN_PATH = "./betterbots_autopilot.txt"
local MENU_RETRY_S = 10 -- between menu actions that did not move the game on
local MAIN_MENU_SETTLE_S = 5 -- the selected character loads after main_menu_view opens
local MISSION_SETTLE_S = 20 -- bots spawn and the level streams in after the player unit
local NON_MISSION_GAME_MODES = { hub = true, prologue_hub = true, shooting_range = true }
local NUMBER_DEFAULTS = { duration_s = 600, scenario_interval_s = 60, timeout_s = 1200 }

local _mod
local _scenario_harness
local _plan
local _clock
local _last_menu_action_t
local _main_menu_since_t
local _mission_start_t
local _next_scenario_index
local _next_scenario_t
local _invulnerable_applied
local _finished
local _state_title_exited

local function _log(message)
	_mod:echo("BetterBots autopilot: " .. message)
end

local function _parse_plan(text)
	local plan = {
		duration_s = NUMBER_DEFAULTS.duration_s,
		scenario_interval_s = NUMBER_DEFAULTS.scenario_interval_s,
		timeout_s = NUMBER_DEFAULTS.timeout_s,
		scenarios = {},
		invulnerable = false,
	}

	for line in string.gmatch(text, "[^\r\n]+") do
		local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
		if key == "scenarios" then
			for name in value:gmatch("[^,%s]+") do
				plan.scenarios[#plan.scenarios + 1] = name
			end
		elseif key == "invulnerable" then
			plan.invulnerable = value == "true"
		elseif key and NUMBER_DEFAULTS[key] and tonumber(value) then
			plan[key] = tonumber(value)
		else
			_log("ignored plan line '" .. line .. "'")
		end
	end

	return plan
end

local function _read_plan()
	local mods_table = rawget(_G, "Mods")
	local lua_libs = mods_table and mods_table.lua
	local io_lib = lua_libs and lua_libs.io
	local file = io_lib and io_lib.open(PLAN_PATH, "r")
	if not file then
		return nil
	end

	local text = file:read("*a") or ""
	file:close()
	if lua_libs.os then
		lua_libs.os.remove(PLAN_PATH)
	end

	return _parse_plan(text)
end

local function _quit(reason)
	_finished = true
	_log("quitting (" .. reason .. ")")
	Application.quit()
end

local function _view_active(view_name)
	local ui_manager = Managers.ui
	return ui_manager ~= nil and ui_manager:view_active(view_name)
end

-- The title view stays open while sign-in runs (about 12 s), so the view alone cannot tell
-- whether a continue is still needed. StateTitle is "idle" before the first continue and
-- again after a failed sign-in resets it. The view also outlives StateTitle by a few frames,
-- and reading the destroyed state raises "Cannot access property ... on destroyed object".
local function _title_state()
	if _state_title_exited then
		return nil
	end

	local title_view = Managers.ui:view_instance("title_view")
	local state_title = title_view and title_view._parent
	return state_title and state_title:state()
end

local function _local_player_unit()
	local player_manager = Managers.player
	local player = player_manager and player_manager:local_player(1)
	local unit = player and player.player_unit
	return unit and Unit.alive(unit) and unit or nil
end

local function _in_mission()
	local game_mode_manager = Managers.state and Managers.state.game_mode
	local game_mode_name = game_mode_manager and game_mode_manager:game_mode_name()

	return game_mode_name ~= nil and not NON_MISSION_GAME_MODES[game_mode_name] and _local_player_unit() ~= nil
end

local function _drive_menus()
	if _last_menu_action_t and _clock - _last_menu_action_t < MENU_RETRY_S then
		return
	end

	if _view_active("title_view") then
		if _title_state() ~= "idle" then
			return
		end

		_last_menu_action_t = _clock
		_log("continuing past the title screen")
		Managers.event:trigger("event_state_title_continue")
	elseif _view_active("main_menu_view") then
		_main_menu_since_t = _main_menu_since_t or _clock
		if _clock - _main_menu_since_t < MAIN_MENU_SETTLE_S then
			return
		end

		_last_menu_action_t = _clock
		local solo_play = get_mod("SoloPlay")
		if not (solo_play and solo_play.start_game) then
			_quit("SoloPlay is not loaded")
			return
		end

		_log("starting the SoloPlay mission from the main menu")
		solo_play.start_game("normal")
	end
end

local function _make_player_invulnerable()
	_invulnerable_applied = true
	local player_unit = _local_player_unit()
	local health_extension = player_unit and ScriptUnit.has_extension(player_unit, "health_system")
	if not health_extension then
		_log("could not make the player invulnerable (no live player unit)")
		return
	end

	health_extension:set_invulnerable(true)
	_log("player is invulnerable")
end

local function _run_mission()
	local elapsed = _clock - _mission_start_t
	if elapsed < MISSION_SETTLE_S then
		return
	end

	if _plan.invulnerable and not _invulnerable_applied then
		_make_player_invulnerable()
	end

	if _next_scenario_index <= #_plan.scenarios and elapsed >= _next_scenario_t then
		local name = _plan.scenarios[_next_scenario_index]
		_next_scenario_index = _next_scenario_index + 1
		_next_scenario_t = elapsed + _plan.scenario_interval_s
		local spawned = _scenario_harness.run(name)
		_log(string.format("scenario %s at %.0fs (spawned=%s)", name, elapsed, tostring(spawned)))
	end

	if elapsed >= _plan.duration_s then
		_quit("mission duration reached")
	end
end

function M.init(deps)
	_mod = deps.mod
	_scenario_harness = deps.scenario_harness
	_clock = 0
	_last_menu_action_t = nil
	_main_menu_since_t = nil
	_mission_start_t = nil
	_next_scenario_index = 1
	_next_scenario_t = MISSION_SETTLE_S
	_invulnerable_applied = false
	_finished = false
	_state_title_exited = false
	_plan = _read_plan()

	if _plan then
		_log(
			string.format(
				"plan loaded (duration=%ds, scenarios=%s, interval=%ds, invulnerable=%s, timeout=%ds)",
				_plan.duration_s,
				#_plan.scenarios > 0 and table.concat(_plan.scenarios, ",") or "none",
				_plan.scenario_interval_s,
				tostring(_plan.invulnerable),
				_plan.timeout_s
			)
		)
	end
end

function M.update(dt)
	if not _plan or _finished then
		return
	end

	_clock = _clock + dt
	if _clock >= _plan.timeout_s then
		_quit("timeout")
	elseif _mission_start_t then
		_run_mission()
	elseif _in_mission() then
		_mission_start_t = _clock
		_log("mission started")
	else
		_drive_menus()
	end
end

function M.on_game_state_changed(status, state)
	if state == "StateTitle" then
		_state_title_exited = status == "exit"
	end

	if _plan and not _finished and _mission_start_t and status == "exit" and state == "GameplayStateRun" then
		_quit("mission ended")
	end
end

return M

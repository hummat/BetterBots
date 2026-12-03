-- autopilot_spec.lua -- plan-file driven unattended validation run

local GLOBAL_NAMES = { "Managers", "Unit", "ScriptUnit", "Application", "Mods", "get_mod" }
local PLAN_PATH = "./betterbots_autopilot.txt"

local _saved_globals = {}
local Autopilot
local _plan_text
local _removed_paths
local _echoes
local _events
local _active_view
local _title_state
local _title_destroyed
local _game_mode_name
local _solo_starts
local _scenarios_run
local _invulnerable_calls
local _quits

local function start(plan_text)
	_plan_text = plan_text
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
end

local function tick(seconds)
	Autopilot.update(seconds)
end

local function enter_mission()
	_active_view = nil
	_game_mode_name = "coop_complete_objective"
	tick(1)
end

setup(function()
	for _, name in ipairs(GLOBAL_NAMES) do
		_saved_globals[name] = rawget(_G, name)
	end
end)

teardown(function()
	for _, name in ipairs(GLOBAL_NAMES) do
		rawset(_G, name, _saved_globals[name])
	end
end)

before_each(function()
	_plan_text = nil
	_removed_paths = {}
	_echoes = {}
	_events = {}
	_active_view = nil
	_title_state = "idle"
	_title_destroyed = false
	_game_mode_name = nil
	_solo_starts = {}
	_scenarios_run = {}
	_invulnerable_calls = {}
	_quits = 0

	_G.Mods = {
		lua = {
			io = {
				open = function(path, mode)
					assert.equals(PLAN_PATH, path)
					assert.equals("r", mode)
					if not _plan_text then
						return nil
					end
					return {
						read = function(_self, format)
							assert.equals("*a", format)
							return _plan_text
						end,
						close = function() end,
					}
				end,
			},
			os = {
				remove = function(path)
					_removed_paths[#_removed_paths + 1] = path
				end,
			},
		},
	}
	_G.Managers = {
		ui = {
			view_active = function(_self, view_name)
				return view_name == _active_view
			end,
			-- TitleView keeps its StateTitle as _parent (title_view.lua:22); StateTitle:state().
			-- The view outlives StateTitle by a few frames, and the engine's class system raises
			-- on any property read from a destroyed object.
			view_instance = function(_self, view_name)
				if view_name ~= "title_view" or _active_view ~= "title_view" then
					return nil
				end
				local state_title = setmetatable({}, {
					__index = function(_, key)
						if _title_destroyed then
							error('Cannot access property "' .. key .. '" on destroyed object of type StateTitle')
						end
						if key == "state" then
							return function(_state_self)
								return _title_state
							end
						end
					end,
				})
				return { _parent = state_title }
			end,
		},
		event = {
			trigger = function(_self, event_name)
				_events[#_events + 1] = event_name
			end,
		},
		player = {
			local_player = function(_self, local_player_id)
				assert.equals(1, local_player_id)
				return { player_unit = "player_unit" }
			end,
		},
		state = {
			game_mode = {
				game_mode_name = function()
					return _game_mode_name
				end,
			},
		},
	}
	_G.Unit = {
		alive = function(unit)
			return unit == "player_unit"
		end,
	}
	_G.ScriptUnit = {
		has_extension = function(unit, system_name)
			assert.equals("player_unit", unit)
			assert.equals("health_system", system_name)
			return {
				set_invulnerable = function(_self, value)
					_invulnerable_calls[#_invulnerable_calls + 1] = value
				end,
			}
		end,
	}
	_G.Application = {
		quit = function()
			_quits = _quits + 1
		end,
	}
	_G.get_mod = function(name)
		assert.equals("SoloPlay", name)
		return {
			start_game = function(mode)
				_solo_starts[#_solo_starts + 1] = mode
			end,
		}
	end
end)

describe("autopilot", function()
	it("stays inert when no plan file exists", function()
		start(nil)
		_active_view = "title_view"
		tick(100)
		enter_mission()
		tick(5000)

		assert.same({}, _events)
		assert.same({}, _removed_paths)
		assert.equals(0, _quits)
	end)

	it("drives the menus into a SoloPlay mission, runs the planned scenarios, and quits on time", function()
		start("duration_s = 90\nscenarios = crusher_pack, poxburster_push\nscenario_interval_s=30\ninvulnerable=true\n")
		assert.same({ PLAN_PATH }, _removed_paths, "the plan is consumed so a manual launch never repeats it")

		_active_view = "title_view"
		tick(1)
		_title_state = "signing_in"
		tick(15)
		assert.same({ "event_state_title_continue" }, _events, "no second continue while sign-in runs")
		_title_state = "idle"
		tick(1)
		assert.same(
			{ "event_state_title_continue", "event_state_title_continue" },
			_events,
			"a sign-in that fell back to idle is continued again"
		)

		_title_state = "done"
		_title_destroyed = true
		Autopilot.on_game_state_changed("exit", "StateTitle")
		tick(15)
		assert.equals(2, #_events, "the title view closing after StateTitle exits is left alone")

		_active_view = "main_menu_view"
		tick(10)
		assert.same({}, _solo_starts, "waits for the selected character to load")
		tick(5)
		assert.same({ "normal" }, _solo_starts)

		enter_mission()
		tick(19)
		assert.same({}, _scenarios_run, "nothing runs while the mission settles")
		tick(1)
		assert.same({ true }, _invulnerable_calls)
		assert.same({ "crusher_pack" }, _scenarios_run)
		tick(30)
		tick(30)
		assert.same({ "crusher_pack", "poxburster_push" }, _scenarios_run)
		assert.equals(0, _quits)

		tick(10)
		tick(10)
		assert.equals(1, _quits, "quits once when the mission duration is reached")
	end)

	it("quits when the mission ends before the planned duration", function()
		start("duration_s=600\n")
		Autopilot.on_game_state_changed("exit", "GameplayStateRun")
		assert.equals(0, _quits, "leaving a state before the mission does not count")

		enter_mission()
		Autopilot.on_game_state_changed("exit", "GameplayStateRun")
		assert.equals(1, _quits)
		assert.same({}, _invulnerable_calls, "the player stays mortal unless the plan asks otherwise")
	end)
end)

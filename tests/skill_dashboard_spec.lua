local SkillDashboard = dofile("scripts/mods/BetterBots/skill_dashboard.lua")

-- The fake UI manager carries only real UIManager members: open_view
-- (ui_manager.lua:591), close_view (:643), view_active (:651), is_view_closing
-- (:655), chat_using_input (:841). The fake mod carries only the DMF members the
-- controller uses: add_require_path (dmf/modules/core/require.lua:40) and
-- register_view (dmf/modules/gui/custom_views.lua:277).

local BOX = { width = 100, height = 50, min = 0, max = 1 }

local function record(score_end, extra)
	local r = {
		v = 1,
		mission = "dm_forge",
		result = "won",
		score_end = score_end,
		kills = 100,
		knockdowns = 1,
	}
	for key, value in pairs(extra or {}) do
		r[key] = value
	end

	return r
end

describe("skill_dashboard geometry", function()
	it("returns no points and no segments for an empty series", function()
		local points = SkillDashboard.chart_points({}, BOX)

		assert.same({}, points)
		assert.same({}, SkillDashboard.chart_segments(points))
	end)

	it("centres a single point horizontally and draws no segment", function()
		local points = SkillDashboard.chart_points({ 0.5 }, BOX)

		assert.same({ { x = 50, y = 25 } }, points)
		assert.same({}, SkillDashboard.chart_segments(points))
	end)

	it("draws a flat series as horizontal segments spanning the box", function()
		local points = SkillDashboard.chart_points({ 0.75, 0.75, 0.75 }, BOX)
		local segments = SkillDashboard.chart_segments(points)

		assert.equals(2, #segments)
		for i = 1, 2 do
			assert.equals(12.5, segments[i].y)
			assert.equals(50, segments[i].length)
			assert.equals(0, segments[i].angle)
		end
		assert.equals(0, segments[1].x)
		assert.equals(50, segments[2].x)
	end)

	it("clamps values outside the score range to the box edges", function()
		local points = SkillDashboard.chart_points({ -0.5, 2 }, BOX)

		assert.equals(50, points[1].y)
		assert.equals(0, points[2].y)
	end)

	it("spaces points by their x values when given", function()
		local points = SkillDashboard.chart_points({ 0, 1, 1 }, BOX, { 10, 20, 50 })

		assert.equals(0, points[1].x)
		assert.equals(25, points[2].x)
		assert.equals(100, points[3].x)
	end)

	it("gives a rising segment a negative angle in y-down UI space", function()
		local segments = SkillDashboard.chart_segments({ { x = 0, y = 40 }, { x = 30, y = 0 } })

		assert.equals(50, segments[1].length)
		-- Direction (0.6, -0.8): right and up on screen.
		assert.is_true(math.abs(math.cos(segments[1].angle) - 0.6) < 1e-9)
		assert.is_true(math.abs(math.sin(segments[1].angle) + 0.8) < 1e-9)
		assert.equals(0, segments[1].x)
		assert.equals(40, segments[1].y)
	end)
end)

describe("skill_dashboard controller", function()
	local saved_managers
	local logs
	local registered
	local require_paths
	local records
	local live
	local tracking
	local view_registered
	local ui
	local opened

	local function make_ui()
		local active = {}

		return {
			open_view = function(_, view_name, _transition, _close_previous, _close_all, _close_time, context)
				active[view_name] = true
				opened[#opened + 1] = { name = view_name, context = context }
				return true
			end,
			close_view = function(_, view_name)
				active[view_name] = nil
			end,
			view_active = function(_, view_name)
				return active[view_name] == true
			end,
			is_view_closing = function()
				return false
			end,
			chat_using_input = function()
				return false
			end,
		}
	end

	local function init()
		SkillDashboard.init({
			mod = {
				add_require_path = function(_, path)
					require_paths[#require_paths + 1] = path
				end,
				register_view = function(_, view_data)
					registered[#registered + 1] = view_data
					return true
				end,
			},
			debug_log = function(key, t, message, interval, level)
				logs[#logs + 1] = { key = key, t = t, message = message, interval = interval, level = level }
			end,
			records = function()
				return records
			end,
			live_status = function()
				return live
			end,
			is_tracking_enabled = function()
				return tracking
			end,
			view_registered = function()
				return view_registered
			end,
			os = {
				date = function(_, ts)
					return "D" .. ts
				end,
			},
		})
	end

	local function logs_with_key(key)
		local found = {}
		for i = 1, #logs do
			if logs[i].key == key then
				found[#found + 1] = logs[i]
			end
		end

		return found
	end

	before_each(function()
		saved_managers = rawget(_G, "Managers")
		logs, registered, require_paths, opened = {}, {}, {}, {}
		records, live, tracking, view_registered = {}, nil, true, true
		ui = make_ui()
		_G.Managers = { ui = ui }
		init()
	end)

	after_each(function()
		_G.Managers = saved_managers
	end)

	it("registers the view under the same path it adds to the require paths", function()
		assert.equals(1, #registered)
		local view = registered[1]
		assert.equals(SkillDashboard.VIEW_NAME, view.view_name)
		assert.same({ view.view_settings.path }, require_paths)
		assert.equals("function", type(view.view_settings.init_view_function))
		assert.same({}, view.view_transitions)
	end)

	it("toggles the view open and closed and logs the open with record count", function()
		records = { record(0.8), record(0.9) }

		assert.is_true(SkillDashboard.toggle())
		assert.is_true(SkillDashboard.is_open())
		assert.equals(1, #opened)
		assert.equals(SkillDashboard.VIEW_NAME, opened[1].name)
		assert.equals(SkillDashboard, opened[1].context.dashboard)

		local open_logs = logs_with_key("skill_dashboard:open")
		assert.equals(1, #open_logs)
		assert.equals("skill dashboard opened (2 records, live=false)", open_logs[1].message)
		assert.equals("info", open_logs[1].level)

		assert.is_true(SkillDashboard.toggle())
		assert.is_false(SkillDashboard.is_open())
	end)

	it("does not reopen a view that is already open", function()
		assert.is_true(SkillDashboard.open())
		assert.is_true(SkillDashboard.open())

		assert.equals(1, #opened)
	end)

	it("reports live=true when a mission is tracked", function()
		live = { score = 0.7, elapsed_s = 60, samples = {} }

		SkillDashboard.open()

		assert.equals("skill dashboard opened (0 records, live=true)", logs_with_key("skill_dashboard:open")[1].message)
	end)

	it("close is a no-op when the view is not open", function()
		assert.is_false(SkillDashboard.close())
	end)

	it("fails without a UI manager and logs that only once", function()
		_G.Managers = nil

		local ok, reason = SkillDashboard.toggle()
		SkillDashboard.open()

		assert.is_false(ok)
		assert.equals("ui_manager_missing", reason)
		assert.is_false(SkillDashboard.is_open())
		assert.equals(1, #logs_with_key("skill_dashboard:unavailable:ui_manager_missing"))
	end)

	it("refuses to open before DMF injected the view", function()
		view_registered = false

		local ok, reason = SkillDashboard.open()

		assert.is_false(ok)
		assert.equals("view_not_registered", reason)
		assert.equals(0, #opened)
	end)

	it("ignores the keybind while chat has input focus", function()
		ui.chat_using_input = function()
			return true
		end

		assert.is_false(SkillDashboard.toggle_from_keybind())
		assert.equals(0, #opened)
	end)

	it("explains the empty state when tracking is off and no records exist", function()
		tracking = false

		local snapshot = SkillDashboard.snapshot()

		assert.equals(0, snapshot.record_count)
		assert.is_false(snapshot.live)
		assert.matches("Skill tracking is off", snapshot.message, 1, true)
		assert.is_nil(snapshot.chart)
		assert.is_nil(snapshot.tiles)
		assert.is_nil(snapshot.recent_text)
		assert.equals("Last mission score: -", snapshot.score_line)
		assert.equals(SkillDashboard.HINT, snapshot.hint)
	end)

	it("explains the empty state when tracking is on but nothing was recorded", function()
		local snapshot = SkillDashboard.snapshot()

		assert.matches("No missions recorded yet", snapshot.message, 1, true)
		assert.is_nil(snapshot.chart)
	end)

	it("handles a missing live_status provider", function()
		SkillDashboard.init({
			mod = { add_require_path = function() end, register_view = function() end },
			debug_log = function() end,
			records = function()
				return { record(0.5) }
			end,
		})

		local snapshot = SkillDashboard.snapshot()

		assert.is_false(snapshot.live)
		assert.same({ 0.5 }, snapshot.chart.values)
	end)

	it("charts the last 20 end scores and lists the 5 newest missions", function()
		for i = 1, 25 do
			records[i] = record(i / 100, { ended_at = i, mission_label = "M" .. i })
		end

		local snapshot = SkillDashboard.snapshot()

		assert.equals(20, #snapshot.chart.values)
		assert.equals(0.06, snapshot.chart.values[1])
		assert.equals(0.25, snapshot.chart.values[20])
		local lines = {}
		for line in snapshot.recent_text:gmatch("[^\n]+") do
			lines[#lines + 1] = line
		end
		assert.equals(6, #lines)
		assert.equals("D25  M25  (won)  score 0.25  100 kills, 1 downs", lines[2])
		assert.matches("^D21  M21", lines[6])
	end)

	it("marks the last score's trend against the previous missions", function()
		records = { record(0.5), record(0.5), record(0.7) }

		local snapshot = SkillDashboard.snapshot()

		assert.equals("up", snapshot.trend)
		assert.matches("^Last mission score: 0.70", snapshot.score_line)
		assert.matches("+0.20 vs recent", snapshot.score_line, 1, true)
	end)

	it("shows the live curve with the current point and metric tiles in mission", function()
		records = { record(0.9) }
		live = {
			score = 0.6,
			elapsed_s = 125,
			samples = { { 0, 0.8 }, { 60, 0.7 } },
			kills = 40,
			kills_elite = 3,
			kills_special = 2,
			kill_share = 0.256,
			damage_taken = 120.4,
			knockdowns = 1,
			deaths = 0,
			mode = "match",
			factor = 1.2,
			ranged_accuracy = 0.456,
			ranged_weakspot_rate = 0.25,
			melee_hit_rate = 0.8,
			dodges = 14,
			blocks = 9,
			toughness_breaks = 3,
			special_clear_s = 8.44,
		}

		local snapshot = SkillDashboard.snapshot()

		assert.is_true(snapshot.live)
		assert.equals("down", snapshot.trend)
		assert.same({ 0.8, 0.7, 0.6 }, snapshot.chart.values)
		assert.same({ 0, 60, 125 }, snapshot.chart.xs)
		assert.is_nil(snapshot.recent_text)
		assert.same({
			{ label = "Kills", value = "40" },
			{ label = "Elites / Specials", value = "3 / 2" },
			{ label = "Kill share", value = "26%" },
			{ label = "Damage taken", value = "120" },
			{ label = "Knockdowns", value = "1" },
			{ label = "Mode", value = "match x1.20" },
			{ label = "Ranged accuracy", value = "46%" },
			{ label = "Ranged weakspots", value = "25%" },
			{ label = "Melee hit rate", value = "80%" },
			{ label = "Dodges / Blocks", value = "14 / 9" },
			{ label = "Toughness breaks", value = "3" },
			{ label = "Special clear time", value = "8.4 s" },
		}, snapshot.tiles)
	end)

	it("shows '-' for live ratios below the sample threshold, never 0%", function()
		-- live_status() leaves the ratios and special_clear_s nil until enough
		-- shots, swings and special kills exist; the raw counts start at 0.
		live = {
			score = 0.6,
			elapsed_s = 30,
			samples = {},
			shots = 4,
			shots_hit = 0,
			swings = 2,
			dodges = 0,
			blocks = 0,
			toughness_breaks = 0,
			special_clear_n = 1,
		}

		local tiles = SkillDashboard.snapshot().tiles

		assert.same({ label = "Ranged accuracy", value = "-" }, tiles[7])
		assert.same({ label = "Ranged weakspots", value = "-" }, tiles[8])
		assert.same({ label = "Melee hit rate", value = "-" }, tiles[9])
		assert.same({ label = "Dodges / Blocks", value = "0 / 0" }, tiles[10])
		assert.same({ label = "Toughness breaks", value = "0" }, tiles[11])
		assert.same({ label = "Special clear time", value = "-" }, tiles[12])
	end)

	it("shows the latest record's combat tiles outside a mission", function()
		records = {
			record(0.5, { ranged_accuracy = 0.1, dodges = 1, blocks = 1 }),
			record(0.7, {
				ranged_accuracy = 0.333,
				ranged_weakspot_rate = 0.5,
				melee_hit_rate = 0.62,
				dodges = 30.0,
				blocks = 12.0,
				toughness_breaks = 5.0,
				special_clear_s = 12,
			}),
		}

		local snapshot = SkillDashboard.snapshot()

		assert.is_false(snapshot.live)
		assert.is_not_nil(snapshot.recent_text)
		assert.same({
			{ label = "Ranged accuracy", value = "33%" },
			{ label = "Ranged weakspots", value = "50%" },
			{ label = "Melee hit rate", value = "62%" },
			{ label = "Dodges / Blocks", value = "30 / 12" },
			{ label = "Toughness breaks", value = "5" },
			{ label = "Special clear time", value = "12.0 s" },
		}, snapshot.tiles)
	end)

	it("shows '-' for every combat tile of a record from before the fields existed", function()
		records = { record(0.7) }

		local snapshot = SkillDashboard.snapshot()

		assert.same({
			{ label = "Ranged accuracy", value = "-" },
			{ label = "Ranged weakspots", value = "-" },
			{ label = "Melee hit rate", value = "-" },
			{ label = "Dodges / Blocks", value = "-" },
			{ label = "Toughness breaks", value = "-" },
			{ label = "Special clear time", value = "-" },
		}, snapshot.tiles)
	end)

	it("caps the live curve at the chart's point budget", function()
		local samples = {}
		for i = 1, SkillDashboard.MAX_CHART_POINTS + 10 do
			samples[i] = { i, 0.5 }
		end
		live = { score = 0.5, elapsed_s = 1000, samples = samples }

		local chart = SkillDashboard.snapshot().chart

		assert.equals(SkillDashboard.MAX_CHART_POINTS, #chart.values)
		assert.equals(1000, chart.xs[#chart.xs])
	end)
end)

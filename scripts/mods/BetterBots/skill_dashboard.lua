-- In-game player skill dashboard (#122): a compact modal panel showing the
-- current or last skill score with a trend arrow, a live score curve and metric
-- tiles while a mission is tracked, and the end-of-mission score over recent
-- missions plus a short mission list otherwise. Aim, melee, defense and special
-- clear time tiles show in both states: from live_status() in mission, from the
-- latest record outside one. The full history lives in the HTML report
-- (/bb_skill_report).
--
-- This module owns opening/closing and all data shaping. The view
-- (skill_dashboard_view.lua) is a thin BaseView subclass that the engine
-- instantiates through the DMF-registered require path; it receives this
-- module through the view context and only copies `snapshot()` output and
-- chart geometry into its widgets.
--
-- Engine surface (Managers.ui is a UIManager):
--   open_view          ui_manager.lua:591 (crashes in view_is_available,
--                      ui_manager.lua:1830-1832, when the view is not in Views)
--   close_view         ui_manager.lua:643
--   view_active        ui_manager.lua:651
--   is_view_closing    ui_manager.lua:655
--   chat_using_input   ui_manager.lua:841
-- DMF surface: DMFMod:add_require_path (dmf/modules/core/require.lua:40),
-- DMFMod:register_view (dmf/modules/gui/custom_views.lua:277), which injects
-- view_settings into the UIViewHandler view list (custom_views.lua:94) that is
-- the same table as scripts/ui/views/views (ui_manager.lua:79).
local M = {}

M.VIEW_NAME = "betterbots_skill_dashboard_view"
M.VIEW_PATH = "BetterBots/scripts/mods/BetterBots/skill_dashboard_view"

-- Missions shown in the out-of-mission score chart.
M.HISTORY_POINTS = 20
-- Missions listed below the chart, newest first.
M.RECENT_COUNT = 5
-- Live curve cap: SkillAdaptation stores <= 60 samples, plus the current point.
M.MAX_CHART_POINTS = 64
-- Chart points are drawn as dots only up to this many values.
M.MAX_DOT_POINTS = 24
-- Score axis of both charts (SkillAdaptation clamps scores to [0, 1]).
M.SCORE_MIN = 0
M.SCORE_MAX = 1
M.HINT = "Full report: /bb_skill_report    Esc to close"

-- Baseline for the trend arrow: mean end score of this many latest missions.
local TREND_WINDOW = 5
-- Score change below this counts as flat.
local TREND_EPS = 0.02
-- UTF-8 arrows (U+2191, U+2193, U+2192) as byte escapes; Lua 5.1 has no \u{}.
local TREND_ARROWS = {
	up = "\226\134\145",
	down = "\226\134\147",
	flat = "\226\134\146",
}

local _mod
local _debug_log
local _records
local _live_status
local _is_tracking_enabled
local _view_registered
local _definitions
local _os
local _unavailable_logged = {}
local _view_context = {}

local atan2 = math.atan2 or math.atan
local sqrt = math.sqrt

local function _clamp(value, low, high)
	if value < low then
		return low
	end
	if value > high then
		return high
	end

	return value
end

-- Maps a value series onto a chart box. `box` = { width, height, min, max } in
-- UI units; returned points are { x, y } relative to the box's top-left corner
-- with y growing downward (UI scenegraph convention, ui_scenegraph.lua:145).
-- `xs` (optional, same length as `values`) spaces points by their x value, e.g.
-- sample times; otherwise points are spaced evenly. Values outside [min, max]
-- are clamped to the box edge. A single point, or a zero x span, sits in the
-- horizontal centre; a zero value span draws on the vertical centre.
function M.chart_points(values, box, xs)
	local points = {}
	local n = values and #values or 0
	if n == 0 then
		return points
	end

	local width, height = box.width, box.height
	local low, high = box.min, box.max
	local value_span = high - low
	local x_first = xs and xs[1]
	local x_span = xs and (xs[n] - x_first) or (n - 1)

	for i = 1, n do
		local x
		if x_span <= 0 then
			x = width / 2
		elseif xs then
			x = width * (xs[i] - x_first) / x_span
		else
			x = width * (i - 1) / x_span
		end

		local y
		if value_span <= 0 then
			y = height / 2
		else
			local fraction = (_clamp(values[i], low, high) - low) / value_span
			y = height * (1 - fraction)
		end

		points[i] = { x = _clamp(x, 0, width), y = y }
	end

	return points
end

-- Turns consecutive chart points into line segments for rotated_rect passes:
-- { x, y } is the segment start, `length` its length and `angle` the direction
-- in radians measured in UI space (y down, so a positive angle points down-right).
function M.chart_segments(points)
	local segments = {}
	for i = 2, #points do
		local from, to = points[i - 1], points[i]
		local dx, dy = to.x - from.x, to.y - from.y
		segments[i - 1] = {
			x = from.x,
			y = from.y,
			length = sqrt(dx * dx + dy * dy),
			angle = atan2(dy, dx),
		}
	end

	return segments
end

local function _score_end(record)
	local score = record.score_end
	if type(score) == "number" then
		return score
	end

	return nil
end

local function _format_score(score)
	return string.format("%.2f", score)
end

local function _trend(score, baseline)
	if not (score and baseline) then
		return nil, nil
	end

	local delta = score - baseline
	if delta > TREND_EPS then
		return "up", delta
	end
	if delta < -TREND_EPS then
		return "down", delta
	end

	return "flat", delta
end

-- Mean end score of the latest `TREND_WINDOW` records, skipping the newest
-- `skip_newest` (out of mission the newest is the score being compared).
local function _baseline(records, skip_newest)
	local sum, count = 0, 0
	local i = #records - skip_newest
	while i >= 1 and count < TREND_WINDOW do
		local score = _score_end(records[i])
		if score then
			sum = sum + score
			count = count + 1
		end
		i = i - 1
	end

	if count == 0 then
		return nil
	end

	return sum / count
end

local function _score_line(label, score, trend, delta)
	if not score then
		return label .. ": -"
	end

	local line = label .. ": " .. _format_score(score)
	if trend then
		line = line .. "  " .. TREND_ARROWS[trend] .. " " .. string.format("%+.2f", delta) .. " vs recent"
	end

	return line
end

-- Counts as integer text whatever numeric subtype the record carries (JSON
-- decoding yields floats on Lua 5.3+); missing counts read as 0.
local function _int_text(value)
	return string.format("%d", math.floor((type(value) == "number" and value or 0) + 0.5))
end

local function _mode_text(live)
	local mode = live.mode or "off"
	if mode == "off" or type(live.factor) ~= "number" then
		return mode
	end

	return string.format("%s x%.2f", mode, live.factor)
end

-- Ratio as whole percent; nil (below the tracker's sample threshold, or a
-- record from before the field existed) shows "-", never 0%.
local function _percent_text(ratio)
	return type(ratio) == "number" and (_int_text(ratio * 100) .. "%") or "-"
end

-- Count that older records lack: missing shows "-" instead of a fake 0.
local function _count_text(value)
	return type(value) == "number" and _int_text(value) or "-"
end

local function _defense_text(source)
	if type(source.dodges) ~= "number" and type(source.blocks) ~= "number" then
		return "-"
	end

	return _count_text(source.dodges) .. " / " .. _count_text(source.blocks)
end

local function _seconds_text(value)
	return type(value) == "number" and string.format("%.1f s", value) or "-"
end

-- Aim, melee, defense and special clear time tiles, appended to `tiles`.
-- `source` is live_status() in mission or the latest record outside one; the
-- ratios and special_clear_s arrive already thresholded by SkillAdaptation.
local function _append_combat_tiles(tiles, source)
	tiles[#tiles + 1] = { label = "Ranged accuracy", value = _percent_text(source.ranged_accuracy) }
	tiles[#tiles + 1] = { label = "Ranged weakspots", value = _percent_text(source.ranged_weakspot_rate) }
	tiles[#tiles + 1] = { label = "Melee hit rate", value = _percent_text(source.melee_hit_rate) }
	tiles[#tiles + 1] = { label = "Dodges / Blocks", value = _defense_text(source) }
	tiles[#tiles + 1] = { label = "Toughness breaks", value = _count_text(source.toughness_breaks) }
	tiles[#tiles + 1] = { label = "Special clear time", value = _seconds_text(source.special_clear_s) }

	return tiles
end

local function _live_tiles(live)
	local downs = _int_text(live.knockdowns)
	if type(live.deaths) == "number" and live.deaths > 0 then
		downs = downs .. " (" .. _int_text(live.deaths) .. " dead)"
	end

	return _append_combat_tiles({
		{ label = "Kills", value = _int_text(live.kills) },
		{ label = "Elites / Specials", value = _int_text(live.kills_elite) .. " / " .. _int_text(live.kills_special) },
		{ label = "Kill share", value = _percent_text(live.kill_share) },
		{ label = "Damage taken", value = _int_text(live.damage_taken) },
		{ label = "Knockdowns", value = downs },
		{ label = "Mode", value = _mode_text(live) },
	}, live)
end

local function _mission_name(record)
	return record.mission_label or record.mission or "Unknown mission"
end

local function _recent_line(record)
	local parts = {}
	local ended_at = record.ended_at
	if type(ended_at) == "number" and _os and _os.date then
		parts[#parts + 1] = _os.date("%m-%d %H:%M", ended_at)
	end
	parts[#parts + 1] = _mission_name(record)
	if record.result then
		parts[#parts + 1] = "(" .. record.result .. ")"
	end
	local score = _score_end(record)
	parts[#parts + 1] = "score " .. (score and _format_score(score) or "-")
	parts[#parts + 1] = _int_text(record.kills) .. " kills, " .. _int_text(record.knockdowns) .. " downs"

	return table.concat(parts, "  ")
end

local function _history_chart(records)
	local values = {}
	for i = #records, 1, -1 do
		local score = _score_end(records[i])
		if score then
			table.insert(values, 1, score)
			if #values >= M.HISTORY_POINTS then
				break
			end
		end
	end

	return {
		values = values,
		caption = "End-of-mission score, last " .. #values .. " of " .. #records .. " missions",
	}
end

local function _live_chart(live)
	local values, xs = {}, {}
	local samples = live.samples
	if type(samples) == "table" then
		for i = 1, #samples do
			local sample = samples[i]
			values[#values + 1] = sample[2]
			xs[#xs + 1] = sample[1]
		end
	end

	local elapsed, score = live.elapsed_s, live.score
	if type(elapsed) == "number" and type(score) == "number" and (#xs == 0 or elapsed > xs[#xs]) then
		values[#values + 1] = score
		xs[#xs + 1] = elapsed
	end

	local overflow = #values - M.MAX_CHART_POINTS
	if overflow > 0 then
		for _ = 1, overflow do
			table.remove(values, 1)
			table.remove(xs, 1)
		end
	end

	local minutes = type(elapsed) == "number" and math.floor(elapsed / 60) or 0

	return {
		values = values,
		xs = xs,
		caption = "Live score, this mission (" .. minutes .. " min)",
	}
end

local function _empty_message(tracking_enabled)
	if not tracking_enabled then
		return "Skill tracking is off.\nTurn on 'Track player skill' in the BetterBots mod settings,\n"
			.. "then finish a mission to start your history."
	end

	return "No missions recorded yet.\nFinish a mission (at least 30 s of play) to start your history."
end

-- Everything the view shows, as plain strings and numbers. Safe with no
-- records, no live mission and tracking off.
function M.snapshot()
	local records = _records and _records() or {}
	local live = _live_status and _live_status() or nil
	local tracking_enabled = _is_tracking_enabled ~= nil and _is_tracking_enabled() == true
	local count = #records

	local snapshot = {
		record_count = count,
		live = live ~= nil,
		tracking_enabled = tracking_enabled,
		title = "BetterBots skill dashboard",
		hint = M.HINT,
	}

	if live then
		local score = type(live.score) == "number" and live.score or nil
		local trend, delta = _trend(score, _baseline(records, 0))
		snapshot.score_line = _score_line("Current score", score, trend, delta)
		snapshot.trend = trend
		snapshot.chart = _live_chart(live)
		snapshot.tiles = _live_tiles(live)

		return snapshot
	end

	if count == 0 then
		snapshot.score_line = _score_line("Last mission score", nil)
		snapshot.message = _empty_message(tracking_enabled)

		return snapshot
	end

	local latest = records[count]
	local score = _score_end(latest)
	local trend, delta = _trend(score, _baseline(records, 1))
	snapshot.score_line = _score_line("Last mission score", score, trend, delta)
	snapshot.trend = trend
	snapshot.chart = _history_chart(records)
	snapshot.tiles = _append_combat_tiles({}, latest)

	local recent = { "Last missions:" }
	for i = count, math.max(1, count - M.RECENT_COUNT + 1), -1 do
		recent[#recent + 1] = _recent_line(records[i])
	end
	snapshot.recent_text = table.concat(recent, "\n")
	if not tracking_enabled then
		snapshot.recent_text = snapshot.recent_text .. "\n(Skill tracking is off: new missions are not recorded.)"
	end

	return snapshot
end

function M.definitions()
	return _definitions
end

local function _ui_manager()
	return Managers and Managers.ui or nil
end

-- Logs each unavailability reason once per load; callers echo to the player.
local function _unavailable(reason)
	if not _unavailable_logged[reason] then
		_unavailable_logged[reason] = true
		local message = "skill dashboard unavailable (" .. reason .. ")"
		_debug_log("skill_dashboard:unavailable:" .. reason, 0, message, nil, "info")
	end

	return false, reason
end

function M.is_open()
	local ui = _ui_manager()

	return ui ~= nil and ui:view_active(M.VIEW_NAME) == true
end

-- Returns true when the view is open (or was already), else false and a reason.
function M.open()
	local ui = _ui_manager()
	if not ui then
		return _unavailable("ui_manager_missing")
	end
	if not (_view_registered and _view_registered()) then
		return _unavailable("view_not_registered")
	end
	-- open_view itself force-closes a view that is still closing
	-- (ui_manager.lua:609-616), so only a settled open view is a no-op.
	if ui:view_active(M.VIEW_NAME) and not ui:is_view_closing(M.VIEW_NAME) then
		return true
	end

	local records = _records and _records() or {}
	local live = _live_status and _live_status() or nil
	if not ui:open_view(M.VIEW_NAME, nil, nil, nil, nil, _view_context) then
		return _unavailable("open_rejected")
	end

	_debug_log(
		"skill_dashboard:open",
		0,
		"skill dashboard opened (" .. #records .. " records, live=" .. tostring(live ~= nil) .. ")",
		0,
		"info"
	)

	return true
end

-- Returns true when the view was open and is now closing.
function M.close()
	local ui = _ui_manager()
	if not (ui and ui:view_active(M.VIEW_NAME)) or ui:is_view_closing(M.VIEW_NAME) then
		return false
	end

	ui:close_view(M.VIEW_NAME)
	_debug_log("skill_dashboard:close", 0, "skill dashboard closed", 0, "info")

	return true
end

function M.toggle()
	if M.is_open() then
		return M.close()
	end

	return M.open()
end

-- DMF function_call keybinds fire on raw key state even while the player types
-- in chat (dmf/modules/core/keybindings.lua:49-73), so skip those presses.
function M.toggle_from_keybind()
	local ui = _ui_manager()
	if ui and ui:chat_using_input() then
		return false
	end

	return M.toggle()
end

local function _register_view()
	_mod:add_require_path(M.VIEW_PATH)
	_mod:register_view({
		view_name = M.VIEW_NAME,
		view_settings = {
			init_view_function = function()
				return true
			end,
			class = "SkillDashboardView",
			path = M.VIEW_PATH,
			state_bound = true,
			disable_game_world = false,
			game_world_blur = 0.6,
			load_always = true,
			load_in_hub = true,
			enter_sound_events = { "wwise/events/ui/play_ui_enter_short" },
			exit_sound_events = { "wwise/events/ui/play_ui_back_short" },
		},
		view_transitions = {},
		view_options = {
			close_all = false,
			close_previous = false,
		},
	})
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_records = deps.records
	_live_status = deps.live_status
	_is_tracking_enabled = deps.is_tracking_enabled
	_view_registered = deps.view_registered
	_definitions = deps.definitions
	local mods_lua = rawget(_G, "Mods")
	_os = deps.os or (mods_lua and mods_lua.lua and mods_lua.lua.os) or rawget(_G, "os")
	_unavailable_logged = {}
	_view_context = { dashboard = M }
	_register_view()
end

return M

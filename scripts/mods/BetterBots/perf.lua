local M = {}

local _get_setting
local _setting_id
local _enabled = false
local _total_s = 0
local _total_calls = 0
local _bot_frames = 0
local _tag_stats = {}

-- Boundary timing. A boundary is BetterBots code the game calls: a hook handler,
-- an engine field wrapper, mod.update. The headline total sums each boundary's
-- own time, without the hooked engine function it wraps (vanilla runs that
-- anyway) and without boundaries nested inside that, so it counts what
-- BetterBots adds. Engine functions BetterBots calls on its own count, since
-- vanilla would not call them.
local _depth = 0
-- _excluded[d]: seconds the open frame at depth d spent in nested frames.
local _excluded = {}
-- engine function -> the same function timed as an excluded frame. DMF passes the
-- same `func` to a hook handler on every call, so this stays small.
local _engine_calls = {}

local function _sorted_rows(tags)
	local rows = {}
	for tag, stats in pairs(tags or {}) do
		rows[#rows + 1] = {
			tag = tag,
			total_us = stats.total_us,
			calls = stats.calls,
			avg_us_per_call = stats.avg_us_per_call,
			boundary = stats.boundary,
		}
	end

	table.sort(rows, function(a, b)
		if a.boundary ~= b.boundary then
			return a.boundary
		end
		if a.total_us == b.total_us then
			return a.tag < b.tag
		end

		return a.total_us > b.total_us
	end)

	return rows
end

local function _reset_counters()
	_total_s = 0
	_total_calls = 0
	_bot_frames = 0
	_tag_stats = {}
	-- Frames a raising handler left open; every caller runs outside any boundary.
	_depth = 0
end

local function _setting_enabled()
	return _get_setting and _get_setting(_setting_id) == true or false
end

function M.init(deps)
	_get_setting = deps.get_setting
	_setting_id = deps.setting_id
	_enabled = false
	_reset_counters()
end

function M.enter_run()
	_enabled = _setting_enabled()
	_reset_counters()
end

function M.sync_setting()
	local enabled = _setting_enabled()

	if enabled == _enabled then
		return _enabled
	end

	if enabled then
		_reset_counters()
	end

	_enabled = enabled

	return _enabled
end

function M.is_enabled()
	return _enabled
end

local function _record(tag, duration_s, boundary)
	local stats = _tag_stats[tag]

	if not stats then
		stats = {
			total_s = 0,
			calls = 0,
			boundary = boundary,
		}
		_tag_stats[tag] = stats
	end

	stats.total_s = stats.total_s + duration_s
	stats.calls = stats.calls + 1

	if boundary then
		_total_s = _total_s + duration_s
		_total_calls = _total_calls + 1
	end
end

function M.begin()
	if not _enabled then
		return nil
	end

	return os.clock()
end

-- Breakdown timer: shows where a boundary's time goes and never adds to the
-- total, since the boundary around it already counts it.
function M.finish(tag, start_clock, elapsed_s)
	if not tag or (not start_clock and not elapsed_s) then
		return
	end

	_record(tag, elapsed_s or (os.clock() - start_clock), false)
end

local function _enter()
	local depth = _depth + 1
	_depth = depth
	_excluded[depth] = 0

	return depth
end

-- Closes the frame at `depth` and returns its own time. Frames above it are
-- ones an error skipped (a guard's pcall around an engine call); closing this
-- frame drops them, and their time stays in this frame's own time.
local function _leave(depth, start_clock)
	local elapsed = os.clock() - start_clock
	local own = elapsed - (_excluded[depth] or 0)
	local parent = depth - 1
	_depth = parent
	if parent > 0 then
		_excluded[parent] = (_excluded[parent] or 0) + elapsed
	end

	return own
end

local function _close_boundary(tag, depth, start_clock, ...)
	_record(tag, _leave(depth, start_clock), true)

	return ...
end

local function _close_engine_call(depth, start_clock, ...)
	_leave(depth, start_clock)

	return ...
end

-- `func` timed as a frame excluded from the boundary that calls it. Outside a
-- boundary (timing off, or a call from elsewhere) it runs untimed.
local function _engine_call(func)
	local timed = _engine_calls[func]
	if not timed then
		timed = function(...)
			if _depth == 0 then
				return func(...)
			end

			return _close_engine_call(_enter(), os.clock(), func(...))
		end
		_engine_calls[func] = timed
	end

	return timed
end

M.engine_call = _engine_call

-- A boundary around `fn`: a hook_safe handler, an engine field wrapper (built
-- over M.engine_call(original)) or mod.update.
function M.timed(tag, fn)
	return function(...)
		if not _enabled then
			return fn(...)
		end

		return _close_boundary(tag, _enter(), os.clock(), fn(...))
	end
end

-- A boundary around a mod:hook handler(func, ...); the engine `func` it calls
-- is excluded.
function M.timed_hook(tag, handler)
	return function(func, ...)
		if not _enabled then
			return handler(func, ...)
		end

		return _close_boundary(tag, _enter(), os.clock(), handler(_engine_call(func), ...))
	end
end

function M.mark_bot_frame()
	if not _enabled then
		return
	end

	_bot_frames = _bot_frames + 1
end

function M.report_and_reset()
	if _total_calls == 0 then
		return nil
	end

	local tags = {}
	for tag, stats in pairs(_tag_stats) do
		tags[tag] = {
			total_us = stats.total_s * 1e6,
			calls = stats.calls,
			avg_us_per_call = stats.total_s / stats.calls * 1e6,
			boundary = stats.boundary,
		}
	end

	local report = {
		total_calls = _total_calls,
		total_us = _total_s * 1e6,
		bot_frames = _bot_frames,
		total_us_per_bot_frame = _bot_frames > 0 and (_total_s / _bot_frames * 1e6) or nil,
		tags = tags,
	}

	_reset_counters()

	return report
end

-- Boundary rows first (their own times sum to the total), then the breakdown
-- rows marked `inside`, which include any engine calls they make.
function M.format_report_lines(report, prefix)
	if not report then
		return nil
	end

	local resolved_prefix = prefix or "bb-perf:"
	local lines = {
		string.format(
			"%s %.1f µs/bot/frame total (%d bot frames, %d calls, %.3f ms total)",
			resolved_prefix,
			report.total_us_per_bot_frame or 0,
			report.bot_frames,
			report.total_calls,
			report.total_us / 1000
		),
	}

	local rows = _sorted_rows(report.tags)
	for i = 1, #rows do
		local row = rows[i]
		lines[#lines + 1] = string.format(
			"%s %s%s %.3f ms total (%d calls, %.1f µs/call)",
			resolved_prefix,
			row.boundary and "" or "inside ",
			row.tag,
			row.total_us / 1000,
			row.calls,
			row.avg_us_per_call
		)
	end

	return lines
end

return M

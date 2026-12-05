-- Scenegraph and widget definitions for the skill dashboard view, built on
-- demand so every open starts from fresh tables. Only primitive passes are used
-- (rect, rotated_rect, circle, text; ui_passes.lua:558,589,639,712), so the
-- view needs no texture package (UIManager.load_view with no package calls back
-- synchronously, ui_manager.lua:1211-1220).
local M = {}

local PANEL_WIDTH = 820
local PAD = 30
local CHART_LEFT = 70
local CHART_TOP = 120
local CHART_WIDTH = PANEL_WIDTH - CHART_LEFT - PAD
local CHART_HEIGHT = 190
-- In mission: 6 mission tiles + 6 combat tiles (aim, melee, defense, special
-- clear time) in 4 rows. Out of mission only the 6 combat tiles of the latest
-- record show (rows 1-2) and the recent-missions list sits below them.
local TILE_COLUMNS = 3
local TILE_COUNT = 12
local TILE_ROWS = math.ceil(TILE_COUNT / TILE_COLUMNS)
local TILE_WIDTH = 240
local TILE_HEIGHT = 74
local TILE_GAP = 15
local RECENT_TOP = 2 * (TILE_HEIGHT + TILE_GAP)
-- Header line, 5 missions and the tracking-off note at font size 18.
local RECENT_HEIGHT = 180
local BODY_TOP = CHART_TOP + CHART_HEIGHT + 46
local BODY_HEIGHT = math.max(TILE_ROWS * TILE_HEIGHT + (TILE_ROWS - 1) * TILE_GAP, RECENT_TOP + RECENT_HEIGHT)
local PANEL_HEIGHT = BODY_TOP + BODY_HEIGHT + 60

-- Pass budget of the chart widget; the controller never sends more points.
local MAX_POINTS = 64
local MAX_SEGMENTS = MAX_POINTS - 1

local COLORS = {
	panel = { 235, 8, 10, 8 },
	frame = { 255, 108, 128, 92 },
	chart_background = { 200, 22, 28, 22 },
	grid = { 110, 108, 128, 92 },
	history_line = { 255, 226, 199, 126 },
	live_line = { 255, 120, 210, 140 },
	point = { 255, 250, 232, 170 },
	tile = { 160, 30, 38, 30 },
	title = { 255, 226, 199, 126 },
	text = { 255, 220, 220, 205 },
	dim = { 255, 150, 155, 140 },
}

local function _id_list(prefix, count)
	local ids = {}
	for i = 1, count do
		ids[i] = prefix .. i
	end

	return ids
end

-- Geometry and ids the view needs to fill the chart and tiles.
M.layout = {
	chart_width = CHART_WIDTH,
	chart_height = CHART_HEIGHT,
	line_thickness = 3,
	point_size = 8,
	max_points = MAX_POINTS,
	max_segments = MAX_SEGMENTS,
	segment_ids = _id_list("segment_", MAX_SEGMENTS),
	point_ids = _id_list("point_", MAX_POINTS),
	tile_names = _id_list("tile_", TILE_COUNT),
	colors = COLORS,
}

local function _text_style(font_size, color, overrides)
	local style = {
		font_type = "proxima_nova_bold",
		font_size = font_size,
		text_color = color,
		text_horizontal_alignment = "left",
		text_vertical_alignment = "top",
		offset = { 0, 0, 3 },
	}
	if overrides then
		for key, value in pairs(overrides) do
			style[key] = value
		end
	end

	return style
end

local function _text_pass(value_id, style)
	return {
		pass_type = "text",
		value_id = value_id,
		style_id = value_id,
		value = "",
		style = style,
	}
end

local function _node(parent, x, y, width, height, z)
	return {
		parent = parent,
		horizontal_alignment = "left",
		vertical_alignment = "top",
		size = { width, height },
		position = { x, y, z or 1 },
	}
end

local function _scenegraph()
	local scenegraph = {
		screen = {
			scale = "fit",
			size = { 1920, 1080 },
			position = { 0, 0, 0 },
		},
		panel = {
			parent = "screen",
			horizontal_alignment = "center",
			vertical_alignment = "center",
			size = { PANEL_WIDTH, PANEL_HEIGHT },
			position = { 0, 0, 100 },
		},
		title = _node("panel", PAD, 18, PANEL_WIDTH - 2 * PAD, 36),
		score = _node("panel", PAD, 60, PANEL_WIDTH - 2 * PAD, 32),
		chart = _node("panel", CHART_LEFT, CHART_TOP, CHART_WIDTH, CHART_HEIGHT),
		chart_axis = _node("panel", PAD - 6, CHART_TOP - 10, CHART_LEFT - PAD, CHART_HEIGHT + 20),
		chart_caption = _node("panel", CHART_LEFT, CHART_TOP + CHART_HEIGHT + 8, CHART_WIDTH, 28),
		body = _node("panel", PAD, BODY_TOP, PANEL_WIDTH - 2 * PAD, BODY_HEIGHT),
		recent = _node("body", 0, RECENT_TOP, PANEL_WIDTH - 2 * PAD, RECENT_HEIGHT),
		hint = _node("panel", PAD, PANEL_HEIGHT - 44, PANEL_WIDTH - 2 * PAD, 28),
	}

	for i = 1, TILE_COUNT do
		local column = (i - 1) % TILE_COLUMNS
		local row = math.floor((i - 1) / TILE_COLUMNS)
		scenegraph[M.layout.tile_names[i]] =
			_node("body", column * (TILE_WIDTH + TILE_GAP), row * (TILE_HEIGHT + TILE_GAP), TILE_WIDTH, TILE_HEIGHT)
	end

	return scenegraph
end

local function _frame_passes()
	local edge = 2
	local passes = {
		{ pass_type = "rect", style = { color = COLORS.panel, offset = { 0, 0, 0 } } },
	}
	local edges = {
		{ 0, 0, PANEL_WIDTH, edge },
		{ 0, PANEL_HEIGHT - edge, PANEL_WIDTH, edge },
		{ 0, 0, edge, PANEL_HEIGHT },
		{ PANEL_WIDTH - edge, 0, edge, PANEL_HEIGHT },
	}
	for i = 1, #edges do
		local e = edges[i]
		passes[#passes + 1] = {
			pass_type = "rect",
			style = { color = COLORS.frame, offset = { e[1], e[2], 1 }, size = { e[3], e[4] } },
		}
	end

	return passes
end

local function _chart_passes(layout)
	local passes = {
		{ pass_type = "rect", style_id = "background", style = { color = COLORS.chart_background } },
	}
	for i = 0, 4 do
		passes[#passes + 1] = {
			pass_type = "rect",
			style = {
				color = COLORS.grid,
				offset = { 0, math.floor(CHART_HEIGHT * i / 4), 1 },
				size = { CHART_WIDTH, 1 },
			},
		}
	end

	local thickness = layout.line_thickness
	for i = 1, layout.max_segments do
		passes[#passes + 1] = {
			pass_type = "rotated_rect",
			style_id = layout.segment_ids[i],
			style = {
				visible = false,
				angle = 0,
				color = COLORS.history_line,
				offset = { 0, 0, 2 },
				size = { 0, thickness },
				-- Rotate around the segment start (left edge, vertical middle).
				pivot = { 0, thickness / 2 },
			},
		}
	end

	local point_size = layout.point_size
	for i = 1, layout.max_points do
		passes[#passes + 1] = {
			pass_type = "circle",
			style_id = layout.point_ids[i],
			style = {
				visible = false,
				color = COLORS.point,
				offset = { 0, 0, 3 },
				size = { point_size, point_size },
			},
		}
	end

	passes[#passes + 1] = _text_pass(
		"message",
		_text_style(22, COLORS.text, {
			text_horizontal_alignment = "center",
			text_vertical_alignment = "center",
			offset = { 0, 0, 4 },
		})
	)

	return passes
end

local function _tile_definition(UIWidget, scenegraph_id)
	return UIWidget.create_definition({
		{ pass_type = "rect", style = { color = COLORS.tile } },
		_text_pass("label", _text_style(16, COLORS.dim, { offset = { 12, 10, 3 } })),
		_text_pass("value", _text_style(28, COLORS.text, { offset = { 12, 32, 3 } })),
	}, scenegraph_id)
end

-- UIWidget is passed in by the view so this module stays loadable outside the game.
function M.build(UIWidget)
	local layout = M.layout
	local widget_definitions = {
		frame = UIWidget.create_definition(_frame_passes(), "panel"),
		title = UIWidget.create_definition({ _text_pass("text", _text_style(28, COLORS.title)) }, "title"),
		score = UIWidget.create_definition({ _text_pass("text", _text_style(24, COLORS.text)) }, "score"),
		chart = UIWidget.create_definition(_chart_passes(layout), "chart"),
		chart_axis = UIWidget.create_definition({
			_text_pass("top", _text_style(16, COLORS.dim)),
			_text_pass(
				"bottom",
				_text_style(16, COLORS.dim, { text_vertical_alignment = "bottom", offset = { 0, 0, 3 } })
			),
		}, "chart_axis"),
		chart_caption = UIWidget.create_definition(
			{ _text_pass("text", _text_style(18, COLORS.dim)) },
			"chart_caption"
		),
		recent = UIWidget.create_definition({ _text_pass("text", _text_style(18, COLORS.text)) }, "recent"),
		hint = UIWidget.create_definition({ _text_pass("text", _text_style(16, COLORS.dim)) }, "hint"),
	}
	for i = 1, TILE_COUNT do
		local name = layout.tile_names[i]
		widget_definitions[name] = _tile_definition(UIWidget, name)
	end

	return {
		scenegraph_definition = _scenegraph(),
		widget_definitions = widget_definitions,
	}
end

return M

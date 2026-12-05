-- BaseView subclass for the skill dashboard. UIViewHandler._open requires this
-- file through the path DMF registered (ui_view_handler.lua:797-799; DMF routes
-- the require to io_dofile, dmf/modules/core/require.lua:67-70) and constructs
-- it with the context SkillDashboard.open passes, so the controller and its
-- definitions arrive through `context.dashboard` instead of a module load here.
--
-- The view only copies SkillDashboard.snapshot() into widget content/style,
-- twice a second; nothing is computed or allocated per frame.
local UIWidget = require("scripts/managers/ui/ui_widget")
require("scripts/ui/views/base_view")

local class = rawget(_G, "class")

local REFRESH_INTERVAL_S = 0.5
-- Segment angles come from atan2 in UI space (y down). Rotation2D's sense in
-- the UI gui has no vanilla rotated_rect caller to confirm it; flip this to -1
-- if chart lines mirror vertically in game.
local ANGLE_SIGN = 1
local NO_POINTS = {}

local SkillDashboardView = class("SkillDashboardView", "BaseView")

SkillDashboardView.init = function(self, settings, context)
	local dashboard = context.dashboard
	local definitions = dashboard.definitions()
	local layout = definitions.layout

	-- BaseView.init enters synchronously when the view has no package
	-- (base_view.lua:45, ui_manager.lua:1211-1220), so set state first.
	self._dashboard = dashboard
	self._layout = layout
	self._chart_box = {
		width = layout.chart_width,
		height = layout.chart_height,
		min = dashboard.SCORE_MIN,
		max = dashboard.SCORE_MAX,
	}
	self._refresh_in_s = REFRESH_INTERVAL_S

	SkillDashboardView.super.init(self, definitions.build(UIWidget), settings, context)

	-- Lets UIManager close the view on the "back" action (Esc), ui_manager.lua:560-566.
	self._allow_close_hotkey = true
end

SkillDashboardView.on_enter = function(self)
	SkillDashboardView.super.on_enter(self)

	local axis = self._widgets_by_name.chart_axis.content
	axis.top = string.format("%.1f", self._dashboard.SCORE_MAX)
	axis.bottom = string.format("%.1f", self._dashboard.SCORE_MIN)

	self:_refresh()
end

SkillDashboardView.update = function(self, dt, t, input_service)
	if self._entered then
		self._refresh_in_s = self._refresh_in_s - dt
		if self._refresh_in_s <= 0 then
			self._refresh_in_s = REFRESH_INTERVAL_S
			self:_refresh()
		end
	end

	return SkillDashboardView.super.update(self, dt, t, input_service)
end

SkillDashboardView._apply_chart = function(self, chart, live)
	local dashboard = self._dashboard
	local layout = self._layout
	local style = self._widgets_by_name.chart.style
	local points = NO_POINTS
	local segments = NO_POINTS
	if chart and #chart.values > 0 then
		points = dashboard.chart_points(chart.values, self._chart_box, chart.xs)
		segments = dashboard.chart_segments(points)
	end

	local line_color = live and layout.colors.live_line or layout.colors.history_line
	local half_thickness = layout.line_thickness / 2
	for i = 1, layout.max_segments do
		local segment_style = style[layout.segment_ids[i]]
		local segment = segments[i]
		if segment then
			segment_style.visible = true
			segment_style.color = line_color
			segment_style.angle = ANGLE_SIGN * segment.angle
			segment_style.offset[1] = segment.x
			segment_style.offset[2] = segment.y - half_thickness
			segment_style.size[1] = segment.length
		else
			segment_style.visible = false
		end
	end

	local num_points = #points
	local mark_all = num_points <= dashboard.MAX_DOT_POINTS
	local half_point = layout.point_size / 2
	for i = 1, layout.max_points do
		local point_style = style[layout.point_ids[i]]
		local point = points[i]
		-- A dense live curve only marks its newest point.
		if point and (mark_all or i == num_points) then
			point_style.visible = true
			point_style.offset[1] = point.x - half_point
			point_style.offset[2] = point.y - half_point
		else
			point_style.visible = false
		end
	end
end

SkillDashboardView._refresh = function(self)
	local snapshot = self._dashboard.snapshot()
	local widgets = self._widgets_by_name

	widgets.title.content.text = snapshot.title
	widgets.score.content.text = snapshot.score_line
	widgets.hint.content.text = snapshot.hint

	local chart = snapshot.chart
	self:_apply_chart(chart, snapshot.live)
	widgets.chart.content.message = snapshot.message or ""
	widgets.chart_axis.visible = chart ~= nil
	widgets.chart_caption.content.text = chart and chart.caption or ""

	local tiles = snapshot.tiles
	local tile_names = self._layout.tile_names
	for i = 1, #tile_names do
		local widget = widgets[tile_names[i]]
		local tile = tiles and tiles[i]
		widget.visible = tile ~= nil
		if tile then
			widget.content.label = tile.label
			widget.content.value = tile.value
		end
	end

	local recent = widgets.recent
	recent.visible = snapshot.recent_text ~= nil
	recent.content.text = snapshot.recent_text or ""
end

return SkillDashboardView

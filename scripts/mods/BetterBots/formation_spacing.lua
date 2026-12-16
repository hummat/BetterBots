-- Formation spacing (#117): widen the idle follow fan around the leader.
--
-- BotGroup._find_destination_points (bot_group.lua:901-913) raycasts a fan of
-- left/right vectors from the cluster point and spaces one slot per metre up to
-- the file-local DESTINATION_POINTS_RANGE = 3 (bot_group.lua:899). The constant
-- is a local upvalue, so the hook re-runs the same body with a larger range:
-- self:_find_points(...) (bot_group.lua:722-806) and the same origin padding
-- when the nav mesh yields fewer points than bots.
--
-- At the vanilla range the hook calls the original untouched. The slider is
-- capped at 6 m, below the 8 m base coherency radius
-- (player_character_constants.lua:908-909): with a stationary leader the
-- velocity is zeroed (bot_group.lua:842-844), so the cluster point is the
-- leader's nav position and every slot stays within the cap of the leader.
-- A moving leader already pulls the vanilla cluster point ahead by
-- 0.6 * 5 * velocity (bot_group.lua:862-864), which coherency stickiness covers.

local M = {}

local _mod
local _debug_log
local _debug_enabled
local _unit_label
local _fixed_time
local _formation_spread

-- The fan is recomputed several times a second; log the point count and each bot's
-- coherency only when they change.
local _last_points_key
local _last_coherency_by_unit = setmetatable({}, { __mode = "k" })

local BOT_GROUP_SENTINEL = "__bb_formation_spacing_installed"

-- bot_group.lua:899.
local VANILLA_SPACE_PER_PLAYER = 1
local VANILLA_RANGE = 3
local MAX_RANGE = 6
local RANGE_EPSILON = 0.01

local function _spread()
	local value = _formation_spread and _formation_spread() or VANILLA_RANGE
	if type(value) ~= "number" or value < VANILLA_RANGE then
		return VANILLA_RANGE
	end

	return math.min(value, MAX_RANGE)
end

M.spread = _spread

local function _log_points(bot_group, spread, found, needed)
	local t = _fixed_time and _fixed_time() or 0

	local points_key = string.format("%.1f:%d:%d", spread, found, needed)
	if points_key ~= _last_points_key then
		_last_points_key = points_key
		_debug_log(
			"formation_spread:points:" .. points_key,
			t,
			string.format("formation spread %.1fm: found %d/%d destination points", spread, found, needed),
			nil,
			"debug"
		)
	end

	local bot_data = bot_group._bot_data
	if not bot_data then
		return
	end

	for unit in pairs(bot_data) do
		local coherency_extension = ScriptUnit.has_extension(unit, "coherency_system")
		local members = coherency_extension and coherency_extension:num_units_in_coherency()
		if members and members ~= _last_coherency_by_unit[unit] then
			_last_coherency_by_unit[unit] = members
			_debug_log(
				"formation_spread:coherency:" .. members .. ":" .. _unit_label(unit),
				t,
				string.format("formation spread %.1fm: %s coherency members=%d", spread, _unit_label(unit), members),
				nil,
				"debug"
			)
		end
	end
end

-- Same body as BotGroup._find_destination_points (bot_group.lua:901-913) with
-- the range argument replaced. Keeps #points == needed_points so the
-- permutation in _assign_destination_points stays well-formed.
function M.find_destination_points(bot_group, nav_world, origin_point, rotation, needed_points, spread)
	local points = bot_group:_find_points(
		nav_world,
		origin_point,
		rotation,
		bot_group._left_vectors,
		bot_group._right_vectors,
		VANILLA_SPACE_PER_PLAYER,
		spread,
		needed_points
	)
	local found = #points

	for i = found + 1, needed_points do
		points[i] = origin_point
	end

	if _debug_enabled() then
		_log_points(bot_group, spread, math.min(found, needed_points), needed_points)
	end

	return points
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_unit_label = deps.unit_label
	_fixed_time = deps.fixed_time
	_formation_spread = deps.formation_spread
	_last_points_key = nil
	_last_coherency_by_unit = setmetatable({}, { __mode = "k" })
end

-- Called from the consolidated bot_group hook_require in BetterBots.lua.
function M.install_bot_group_hooks(BotGroup)
	if not BotGroup or rawget(BotGroup, BOT_GROUP_SENTINEL) == M then
		return
	end

	BotGroup[BOT_GROUP_SENTINEL] = M

	_mod:hook(
		BotGroup,
		"_find_destination_points",
		function(func, self, nav_world, origin_point, rotation, needed_points)
			local spread = _spread()
			if spread <= VANILLA_RANGE + RANGE_EPSILON then
				return func(self, nav_world, origin_point, rotation, needed_points)
			end

			return M.find_destination_points(self, nav_world, origin_point, rotation, needed_points, spread)
		end
	)
end

M._CONSTANTS = {
	VANILLA_RANGE = VANILLA_RANGE,
	MAX_RANGE = MAX_RANGE,
}

return M

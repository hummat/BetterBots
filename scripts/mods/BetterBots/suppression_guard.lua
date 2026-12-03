-- suppression_guard.lua — guard a vanilla suppression LOS bookkeeping crash
-- when a suppressing attacker lacks the minion-style enemy aim node.
-- luacheck: globals Unit
local M = {}

local _mod
local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _wrap_engine_field
local _wrap_fallback_warned = false

-- Raw field replacement, so DMF's hooks_unload never restores it on reload and
-- the live field still holds the previous load's wrapper. The registry behind
-- this dep unwraps back to what we originally wrapped (#116).
local function _wrap(target, key, make_wrapper)
	if _wrap_engine_field then
		return _wrap_engine_field(target, key, make_wrapper)
	end

	if not _wrap_fallback_warned then
		_wrap_fallback_warned = true
		if _mod and _mod.warning then
			_mod:warning("BetterBots: suppression_guard missing wrap_engine_field dep; reload safety disabled")
		end
	end

	local original = target[key]
	if original == nil then
		return nil
	end

	local wrapper = make_wrapper(original)
	if type(wrapper) == "function" then
		target[key] = wrapper
	end

	return original
end

local SUPPRESSION_PATH = "scripts/utilities/attack/suppression"
local SUPPRESSION_SENTINEL = "__bb_suppression_guard_installed"
local AIM_NODE_NAME = "enemy_aim_target_03"
-- Node 1 is a unit's root; the engine reads it this way throughout
-- (e.g. components/explosive.lua:68).
local ROOT_NODE_INDEX = 1
local _logged_missing_node_by_attacker = setmetatable({}, { __mode = "k" })
local _logged_missing_node_by_label = {}
local _root_node_attacker
local _engine_unit_node
local unpack_results = unpack
if table and table.unpack then -- luacheck: ignore 143
	unpack_results = table.unpack -- luacheck: ignore 143
end

local function _hook_require_now(path, callback)
	local hook_require_now = _mod and _mod.hook_require_now
	if hook_require_now then
		return hook_require_now(_mod, path, callback, 4)
	end

	if _mod and _mod.warning and _mod._raw_hook_require then
		_mod:warning("BetterBots: hook_require_now_missing for " .. tostring(path))
	end
	return _mod["hook_require"](_mod, path, callback)
end

local function _is_guarded_missing_node_error(err)
	local message = tostring(err)

	return message:find(SUPPRESSION_PATH .. ".lua", 1, true) ~= nil
		and message:find("UnitApi node failed", 1, true) ~= nil
		and message:find("was not found in unit", 1, true) ~= nil
end

local function _log_dedup_state(attacking_unit)
	local unit_type = type(attacking_unit)
	if unit_type == "table" or unit_type == "userdata" then
		return _logged_missing_node_by_attacker, attacking_unit
	end

	return _logged_missing_node_by_label, _unit_label(attacking_unit)
end

local function _log_guard(attacking_unit, label, detail)
	if not (_debug_enabled and _debug_enabled() and _debug_log) then
		return
	end

	local key = "suppression_guard:" .. _unit_label(attacking_unit)
	local logged_by_unit, log_key = _log_dedup_state(attacking_unit)
	if logged_by_unit[log_key] then
		return
	end

	logged_by_unit[log_key] = true
	_debug_log(
		key,
		_fixed_time and _fixed_time() or 0,
		label .. " (attacker=" .. _unit_label(attacking_unit) .. ", detail=" .. tostring(detail) .. ")",
		nil,
		"warning"
	)
end

-- Stand-in for Unit.node while one area-suppression call runs for an attacker
-- without the aim node: that lookup alone resolves to the root node, every
-- other lookup goes to the engine function.
local function _unit_node_with_root_fallback(unit, node_name)
	if unit == _root_node_attacker and node_name == AIM_NODE_NAME then
		return ROOT_NODE_INDEX
	end

	return _engine_unit_node(unit, node_name)
end

local function _attacker_lacks_aim_node(attacking_unit)
	if attacking_unit == nil or _root_node_attacker ~= nil then
		return false
	end

	local ok, has_node = pcall(Unit.has_node, attacking_unit, AIM_NODE_NAME)

	return ok and has_node == false
end

local function _call_guarded(original, attacking_unit, ...)
	local results = { pcall(original, ...) }
	local ok = results[1]
	if ok then
		return unpack_results(results, 2)
	end

	local err = results[2]
	if _is_guarded_missing_node_error(err) then
		-- Direct suppression raises only after suppression, aggro and alert ran
		-- for its single target (utilities/attack/suppression.lua:339), so
		-- swallowing here loses just the LOS-position write.
		_log_guard(attacking_unit, "guarded vanilla suppression missing-node crash", err)
		return nil
	end

	error(err, 0)
end

local function _set_unit_node(node_fn)
	Unit.node = node_fn
end

-- The area loop (utilities/attack/suppression.lua:128-152) hits the same raise
-- on the first enemy it alerts, which would leave every later enemy without
-- suppression, alert or cover release. The raise depends only on the attacker,
-- so for an attacker without the node the aim-node lookup resolves to its root
-- for the length of the call and the loop runs to the end. `Unit` is an engine
-- global, so if it cannot take the swap this falls back to the swallow-and-log
-- path, which also catches any leftover missing-node raise.
local function _call_area_guarded(original, attacking_unit, ...)
	if not _attacker_lacks_aim_node(attacking_unit) then
		return _call_guarded(original, attacking_unit, attacking_unit, ...)
	end

	local engine_unit_node = Unit.node
	if type(engine_unit_node) ~= "function" then
		return _call_guarded(original, attacking_unit, attacking_unit, ...)
	end

	_engine_unit_node = engine_unit_node
	_root_node_attacker = attacking_unit
	if not pcall(_set_unit_node, _unit_node_with_root_fallback) then
		_root_node_attacker = nil
		_engine_unit_node = nil
		return _call_guarded(original, attacking_unit, attacking_unit, ...)
	end

	_log_guard(attacking_unit, "area suppression attacker lacks aim node; using root node for LOS", AIM_NODE_NAME)

	local results = { pcall(_call_guarded, original, attacking_unit, attacking_unit, ...) }

	pcall(_set_unit_node, engine_unit_node)
	_root_node_attacker = nil
	_engine_unit_node = nil

	if not results[1] then
		error(results[2], 0)
	end

	return unpack_results(results, 2)
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_wrap_engine_field = deps.wrap_engine_field
end

function M.install(Suppression)
	if not Suppression or rawget(Suppression, SUPPRESSION_SENTINEL) == M then
		return
	end

	if
		type(Suppression.apply_suppression) ~= "function"
		or type(Suppression.apply_area_minion_suppression) ~= "function"
	then
		return
	end

	Suppression[SUPPRESSION_SENTINEL] = M

	_wrap(Suppression, "apply_suppression", function(original)
		return function(hit_unit, attacking_unit, ...)
			return _call_guarded(original, attacking_unit, hit_unit, attacking_unit, ...)
		end
	end)

	_wrap(Suppression, "apply_area_minion_suppression", function(original)
		return function(attacking_unit, ...)
			return _call_area_guarded(original, attacking_unit, ...)
		end
	end)
end

function M.register_hooks()
	_hook_require_now(SUPPRESSION_PATH, M.install)
end

return M

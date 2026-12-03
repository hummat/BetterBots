-- airlock_guard.lua — unconditional guards against vanilla crashes that
-- BetterBots bot activity exposes in SoloPlay sessions.
--
-- 1. door_extension.lua teleport crash when more bots exist than hardcoded
--    teleport nodes. Fatshark's teleport_bots() indexes a 4-entry node name
--    table without a nil guard, causing "bad argument #2 to 'has_node'
--    (string expected, got nil)" when bot count exceeds the number of door
--    teleport locations. BetterBots doesn't modify bot counts, but users
--    running SoloPlay mods commonly hit this edge case.
-- 2. Hive Scum Stimm Field teardown crash (Nexus report, BetterBots v1.2.1).
--    ProximityBrokerStimmField stores each unit's buff extension when the unit
--    enters the field (proximity_broker_stimm_field.lua:127-135) and, with the
--    linger talent, `_make_linger` later calls
--    remove_externally_controlled_buff_with_linger on that stored extension
--    without any liveness check (:346-364). When mission teardown deletes the
--    player unit's PlayerUnitBuffExtension first, `class()` has swapped in a
--    metatable that raises on every read (foundation/utilities/class.lua:5-11,
--    :86-95). The guard drops that unit's entry instead of touching the dead
--    extension; the unit is gone, so there is no buff left to linger.

local _mod
local M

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

local _debug_log
local _debug_enabled
local _fixed_time
local _warned = false
local DOOR_EXTENSION_SENTINEL = "__bb_airlock_guard_installed"
local STIMM_FIELD_SENTINEL = "__bb_stimm_field_guard_installed"
local STIMM_FIELD_PATH = "scripts/extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field"

local function _is_known_nil_node_crash(err)
	local message = tostring(err)

	return message:find("bad argument #2 to 'has_node'", 1, true) ~= nil
		and message:find("string expected, got nil", 1, true) ~= nil
end

-- `class()` sets `__deleted` before swapping in the raising metatable, so a raw
-- read is the only liveness check that cannot itself raise.
local function _is_deleted(object)
	return type(object) == "table" and rawget(object, "__deleted") == true
end

local function _guard_stimm_field_make_linger(func, self, unit, t, linger_time)
	local units_in_proximity = self._units_in_proximity
	local buff_data = units_in_proximity and units_in_proximity[unit]
	local buff_extension = buff_data and buff_data.buff_extension

	if not _is_deleted(buff_extension) then
		return func(self, unit, t, linger_time)
	end

	units_in_proximity[unit] = nil

	-- No unit label in the key: this runs during mission teardown, when the
	-- player-unit-spawn manager that names units may itself be destroyed.
	if _debug_enabled() then
		_debug_log(
			"stimm_field_guard:make_linger",
			_fixed_time(),
			"Stimm Field teardown guarded: skipped linger removal on a destroyed buff extension",
			nil,
			"warning"
		)
	end
end

local function register_hooks()
	_hook_require_now("scripts/extension_systems/door/door_extension", function(DoorExtension)
		if not DoorExtension or rawget(DoorExtension, DOOR_EXTENSION_SENTINEL) == M then
			return
		end

		DoorExtension[DOOR_EXTENSION_SENTINEL] = M

		_mod:hook(DoorExtension, "teleport_bots", function(func, self)
			local ok, err = pcall(func, self)
			if not ok then
				if not _is_known_nil_node_crash(err) then
					error(err, 0)
				end

				if not _warned then
					_warned = true
					if _mod.warning then
						_mod:warning(
							"BetterBots: airlock teleport guard caught vanilla crash — bots will catch up normally"
						)
					end
				end
				if _debug_enabled() then
					_debug_log(
						"airlock_guard:teleport",
						_fixed_time(),
						"airlock teleport guarded — vanilla crash prevented: " .. tostring(err),
						nil,
						"warning"
					)
				end
			end
		end)
	end)

	_hook_require_now(STIMM_FIELD_PATH, function(ProximityBrokerStimmField)
		if not ProximityBrokerStimmField or rawget(ProximityBrokerStimmField, STIMM_FIELD_SENTINEL) == M then
			return
		end

		ProximityBrokerStimmField[STIMM_FIELD_SENTINEL] = M

		_mod:hook(ProximityBrokerStimmField, "_make_linger", _guard_stimm_field_make_linger)
	end)
end

M = {
	init = function(deps)
		_mod = deps.mod
		_debug_log = deps.debug_log
		_debug_enabled = deps.debug_enabled
		_fixed_time = deps.fixed_time
	end,
	register_hooks = register_hooks,
}

return M

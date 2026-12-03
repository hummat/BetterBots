-- smart_targeting.lua — seed bot precision targeting from bot perception.
-- Keeps vanilla sticky/range validation by swapping the candidate unit only
-- for the duration of SmartTargetingActionModule.fixed_update().
local _mod -- luacheck: ignore 231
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
local _unit_label
local _debug_enabled
local _fixed_time
local _is_enabled
local _logged_disabled = false
local _last_logged_target_by_component = setmetatable({}, { __mode = "k" })
local _resolve_bot_target_unit_fn
local _resolve_precision_target_unit_fn
local _seed_target_unit_fn

local SMART_TARGETING_PATCH_SENTINEL = "__bb_smart_targeting_installed"
local TARGETING_MODULE_PATHS = {
	"scripts/extension_systems/weapon/actions/modules/smart_target_targeting_action_module",
	"scripts/extension_systems/weapon/actions/modules/psyker_smite_targeting_action_module",
}

local function resolve_bot_target_unit(perception_component)
	if _resolve_bot_target_unit_fn then
		return _resolve_bot_target_unit_fn(perception_component)
	end

	if not perception_component then
		return nil
	end

	return perception_component.target_enemy
		or perception_component.priority_target_enemy
		or perception_component.opportunity_target_enemy
		or perception_component.urgent_target_enemy
end

local function resolve_precision_target_unit(perception_component)
	if _resolve_precision_target_unit_fn then
		return _resolve_precision_target_unit_fn(perception_component)
	end

	if not perception_component then
		return nil
	end

	return perception_component.priority_target_enemy
		or perception_component.opportunity_target_enemy
		or perception_component.urgent_target_enemy
		or perception_component.target_enemy
end

-- Runs fixed_update with targeting_data.unit swapped to `seed_unit`, then restores it.
local function call_with_seeded_target(func, self, dt, t, targeting_data, seed_unit)
	local original_target_unit = targeting_data and targeting_data.unit
	if not targeting_data or original_target_unit == seed_unit then
		return func(self, dt, t)
	end

	targeting_data.unit = seed_unit

	local ok, err = pcall(func, self, dt, t)
	targeting_data.unit = original_target_unit
	if not ok then
		error(err)
	end
end

local function install_fixed_update_hook(TargetingActionModule)
	if not TargetingActionModule or rawget(TargetingActionModule, SMART_TARGETING_PATCH_SENTINEL) == M then
		return
	end

	TargetingActionModule[SMART_TARGETING_PATCH_SENTINEL] = M

	_mod:hook(TargetingActionModule, "fixed_update", function(func, self, dt, t)
		local unit_data_extension = self and self._unit_data_extension
		if unit_data_extension and unit_data_extension.is_resimulating then
			return func(self, dt, t)
		end

		local smart_targeting_extension = self and self._smart_targeting_extension
		local player = smart_targeting_extension and smart_targeting_extension._player
		if not player or player:is_human_controlled() then
			return func(self, dt, t)
		end

		local bot_unit = self and (self._player_unit or self._unit) or nil

		-- A servo-skull inject order aims at an ally, not the perception enemy. It has its own
		-- setting, so it seeds even with smart blitz targeting off.
		local seed_unit = _seed_target_unit_fn and _seed_target_unit_fn(bot_unit)
		if seed_unit then
			if _debug_enabled() and _last_logged_target_by_component[self._component] ~= seed_unit then
				_last_logged_target_by_component[self._component] = seed_unit
				_debug_log(
					"smart_targeting:servo_skull_seed:" .. _unit_label(bot_unit) .. ":" .. _unit_label(seed_unit),
					_fixed_time(),
					"smart targeting seeding servo-skull order ally " .. _unit_label(seed_unit),
					nil,
					"info"
				)
			end

			return call_with_seeded_target(func, self, dt, t, smart_targeting_extension:targeting_data(), seed_unit)
		end

		if _is_enabled and not _is_enabled() then
			if _debug_enabled() and not _logged_disabled then
				_logged_disabled = true
				_debug_log(
					"smart_targeting_disabled",
					_fixed_time(),
					"smart blitz targeting disabled by setting",
					nil,
					"info"
				)
			end
			return func(self, dt, t)
		end

		local perception_component = unit_data_extension and unit_data_extension:read_component("perception")
		local bot_target_unit = resolve_precision_target_unit(perception_component)
		local targeting_data = smart_targeting_extension and smart_targeting_extension:targeting_data()
		if not (bot_target_unit and targeting_data) then
			return func(self, dt, t)
		end

		local original_target_unit = targeting_data.unit
		if _debug_enabled() and _last_logged_target_by_component[self._component] ~= bot_target_unit then
			_last_logged_target_by_component[self._component] = bot_target_unit
			_debug_log(
				"smart_targeting:" .. _unit_label(bot_unit) .. ":" .. _unit_label(bot_target_unit),
				_fixed_time(),
				"smart targeting using bot perception target "
					.. _unit_label(bot_target_unit)
					.. " (already_seeded="
					.. tostring(original_target_unit == bot_target_unit)
					.. ")",
				nil,
				"info"
			)
		end

		return call_with_seeded_target(func, self, dt, t, targeting_data, bot_target_unit)
	end)
end

local function register_hooks()
	for i = 1, #TARGETING_MODULE_PATHS do
		_hook_require_now(TARGETING_MODULE_PATHS[i], install_fixed_update_hook)
	end
end

M = {
	init = function(deps)
		_mod = deps.mod
		_debug_log = deps.debug_log
		_unit_label = deps.unit_label
		_debug_enabled = deps.debug_enabled
		_fixed_time = deps.fixed_time
		_is_enabled = deps.is_enabled
		local bot_targeting = deps.bot_targeting
		_resolve_bot_target_unit_fn = bot_targeting and bot_targeting.resolve_bot_target_unit or nil
		_resolve_precision_target_unit_fn = bot_targeting and bot_targeting.resolve_precision_target_unit or nil
		_seed_target_unit_fn = deps.seed_target_unit
	end,
	register_hooks = register_hooks,
	resolve_bot_target_unit = resolve_bot_target_unit,
	resolve_precision_target_unit = resolve_precision_target_unit,
}

return M

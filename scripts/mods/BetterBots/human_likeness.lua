local M = {}

local _mod
local _pristine_engine_value
-- Fallback only: without the persistent registry a reload would capture our own
-- patched reaction times as the "vanilla" baseline (#116).
local _original_bot_settings = setmetatable({}, { __mode = "k" })
local _pristine_fallback_warned = false

local function _vanilla_reaction_time(normal, key)
	if _pristine_engine_value then
		return _pristine_engine_value(normal, key)
	end

	if not _pristine_fallback_warned then
		_pristine_fallback_warned = true
		if _mod and _mod.warning then
			_mod:warning("BetterBots: human_likeness missing pristine_engine_value dep; reload safety disabled")
		end
	end

	local original = _original_bot_settings[normal]
	if not original then
		original = { min = normal.min, max = normal.max }
		_original_bot_settings[normal] = original
	end

	return original[key]
end
local _warned_missing_reaction_times_shape = false

local _debug_log
local _debug_enabled
local _get_timing_config
local _get_pressure_leash_config
local _skill_reaction_factor

-- Sane bounds for the skill adaptation multiplier (#122) and for the scaled
-- reaction times, which the engine feeds to math.random(min, max) as whole
-- seconds (bot_target_selection.lua:217-229).
local SKILL_FACTOR_MIN = 0.5
local SKILL_FACTOR_MAX = 2
local REACTION_TIME_MAX_S = 20

local DEFAULT_TIMING_CONFIG = {
	enabled = true,
	reaction_min = 2,
	reaction_max = 4,
	defensive_jitter_min_s = 0.10,
	defensive_jitter_max_s = 0.25,
	opportunistic_jitter_min_s = 0.25,
	opportunistic_jitter_max_s = 0.70,
}

local DEFAULT_PRESSURE_LEASH_CONFIG = {
	enabled = true,
	start_rating = 12,
	full_rating = 30,
	scale_multiplier = 0.65,
	floor_m = 7,
}

local function _contains(haystack, needle)
	return haystack and string.find(haystack, needle, 1, true) ~= nil
end

local function _lerp(a, b, t)
	return a + (b - a) * t
end

local function _skill_factor()
	local factor = _skill_reaction_factor and _skill_reaction_factor()
	if type(factor) ~= "number" or factor == 1 then
		return 1
	end
	if factor < SKILL_FACTOR_MIN then
		return SKILL_FACTOR_MIN
	end
	if factor > SKILL_FACTOR_MAX then
		return SKILL_FACTOR_MAX
	end

	return factor
end

local function _scaled_reaction_time(seconds, factor)
	local scaled = math.floor(seconds * factor + 0.5)
	if scaled < 0 then
		return 0
	end
	if scaled > REACTION_TIME_MAX_S then
		return REACTION_TIME_MAX_S
	end

	return scaled
end

function M.init(deps)
	_mod = deps.mod
	_pristine_engine_value = deps.pristine_engine_value
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_get_timing_config = deps.get_timing_config
	_get_pressure_leash_config = deps.get_pressure_leash_config
	_skill_reaction_factor = deps.skill_reaction_factor
	_warned_missing_reaction_times_shape = false
end

local function _timing_config()
	if _get_timing_config then
		return _get_timing_config()
	end

	return DEFAULT_TIMING_CONFIG
end

local function _pressure_leash_config()
	if _get_pressure_leash_config then
		return _get_pressure_leash_config()
	end

	return DEFAULT_PRESSURE_LEASH_CONFIG
end

local function _restore_original_bot_settings(normal)
	local min, max = _vanilla_reaction_time(normal, "min"), _vanilla_reaction_time(normal, "max")
	if min == nil or max == nil then
		return false
	end

	normal.min = min
	normal.max = max

	return true
end

function M.patch_bot_settings(bot_settings)
	if not bot_settings then
		return
	end

	local times = bot_settings.opportunity_target_reaction_times
	local normal = times and times.normal
	if not normal then
		if not _warned_missing_reaction_times_shape and _mod and _mod.warning then
			_warned_missing_reaction_times_shape = true
			_mod:warning(
				"HumanLikeness: BotSettings.opportunity_target_reaction_times is nil or missing .normal; "
					.. "reaction-time patch skipped"
			)
		end
		return
	end

	-- Capture the vanilla values before the first overwrite; on later loads the
	-- registry already holds them, so the restore path stays truthful.
	local original = {
		min = _vanilla_reaction_time(normal, "min"),
		max = _vanilla_reaction_time(normal, "max"),
	}

	local config = _timing_config()
	-- Runs only at load, on each mission entry and on a timing-setting change. The
	-- throttle would compare two zero timestamps and drop every line after the first.
	if not config.enabled then
		if _restore_original_bot_settings(normal) and _debug_enabled and _debug_enabled() then
			_debug_log(
				"human_likeness_restore",
				0,
				"restored opportunity reaction times (min="
					.. tostring(original.min)
					.. ", max="
					.. tostring(original.max)
					.. ")",
				0
			)
		end
		return
	end

	-- Skill adaptation scales the selected profile; factor 1 (mode off) keeps the
	-- profile values untouched.
	local factor = _skill_factor()
	local reaction_min = config.reaction_min
	local reaction_max = config.reaction_max
	if factor ~= 1 then
		reaction_min = _scaled_reaction_time(reaction_min, factor)
		reaction_max = _scaled_reaction_time(reaction_max, factor)
		if reaction_max < reaction_min then
			reaction_max = reaction_min
		end
	end

	normal.min = reaction_min
	normal.max = reaction_max

	if _debug_enabled and _debug_enabled() then
		_debug_log(
			"human_likeness_patch",
			0,
			"patched opportunity reaction times (min="
				.. tostring(reaction_min)
				.. ", max="
				.. tostring(reaction_max)
				.. (factor ~= 1 and (", skill x" .. string.format("%.2f", factor)) or "")
				.. ")",
			0
		)
	end
end

function M.jitter_bucket_for_rule(rule)
	if not rule then
		return "opportunistic"
	end

	if
		_contains(rule, "ally_aid")
		or _contains(rule, "panic")
		or _contains(rule, "last_stand")
		or _contains(rule, "hazard")
		or _contains(rule, "emergency")
		or _contains(rule, "escape")
		or _contains(rule, "high_peril")
	then
		return "immediate"
	end

	if
		_contains(rule, "protect_interactor")
		or _contains(rule, "critical")
		or _contains(rule, "low_health")
		or _contains(rule, "self_critical")
		or _contains(rule, "low_toughness")
		or _contains(rule, "surrounded")
		or _contains(rule, "overwhelmed")
		or _contains(rule, "pressure")
		or _contains(rule, "high_threat")
		or _contains(rule, "ally_reposition")
	then
		return "defensive"
	end

	return "opportunistic"
end

function M.should_bypass_ability_jitter(rule)
	local config = _timing_config()
	if not config.enabled then
		return true
	end

	return M.jitter_bucket_for_rule(rule) == "immediate"
end

function M.random_ability_jitter_delay(rule)
	local config = _timing_config()
	local bucket = M.jitter_bucket_for_rule(rule)
	local min_s
	local max_s

	if bucket == "defensive" then
		min_s = config.defensive_jitter_min_s
		max_s = config.defensive_jitter_max_s
	else
		min_s = config.opportunistic_jitter_min_s
		max_s = config.opportunistic_jitter_max_s
	end

	local delay = _lerp(min_s, max_s, math.random())
	local factor = _skill_factor()
	if factor == 1 then
		return delay
	end

	return delay * factor
end

function M.scale_engage_leash(effective_leash, challenge_rating_sum)
	local config = _pressure_leash_config()
	if not config.enabled then
		return effective_leash
	end

	local lerp_t = (challenge_rating_sum - config.start_rating) / (config.full_rating - config.start_rating)

	if lerp_t <= 0 then
		return effective_leash
	end

	local challenge_leash = math.max(config.floor_m, effective_leash * config.scale_multiplier)
	local result
	if lerp_t >= 1 then
		result = challenge_leash
	else
		-- Quadratic ease-in: tightens slowly at low pressure, rapidly at high
		result = _lerp(effective_leash, challenge_leash, lerp_t * lerp_t)
	end

	if _debug_enabled and _debug_enabled() then
		_debug_log(
			"human_likeness_leash_scale",
			0,
			"leash scaled "
				.. tostring(effective_leash)
				.. " -> "
				.. string.format("%.1f", result)
				.. " (pressure="
				.. tostring(challenge_rating_sum)
				.. ")"
		)
	end

	return result
end

return M

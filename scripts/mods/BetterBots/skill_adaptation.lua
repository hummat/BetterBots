-- Skill adaptation (#122): tracks a skill score for the local human during a
-- mission and turns it into a multiplier on the human-likeness timing
-- (reaction times to specials/elites, ability jitter). `match` gives a
-- struggling player slower bots, `compensate` gives them sharper ones.
--
-- Signals come from the engine's stat triggers, which the host records for
-- every player whether or not the stats session tracks them:
--   hook_damage_taken  attack.lua:897  (health damage only, not while knocked down)
--   hook_knocked_down  player_death.lua:57
--   hook_kill          attack.lua:857  (any player-owned attacker, bots included)
-- all funnelled through StatsManager.record_private (stats_manager.lua:1033),
-- which we hook_safe before its tracking-state guard.
local M = {}

local _mod
local _debug_log
local _debug_enabled
local _fixed_time
local _skill_mode

local STATS_MANAGER_PATH = "scripts/managers/stats/stats_manager"
local STATS_MANAGER_SENTINEL = "__bb_skill_adaptation_installed"

-- Polling cadence for the score integration. Event counters accumulate in
-- between; nothing runs per frame beyond one time compare.
local TICK_S = 1
-- Level that maps to a prior of 1 (max operative level).
local MAX_LEVEL = 30
-- How far live performance can move the score away from the level prior.
-- perf is in [-1, 1], so the score target stays within prior +/- 0.35.
local PERF_WEIGHT = 0.35
-- Time constant of the score smoothing and of the damage/kill windows (s).
-- A one-minute window keeps one bad fight from swinging the score fully: a
-- 10 s spike reaches ~15% of its target after the double smoothing.
local SCORE_TAU_S = 60
local SIGNAL_TAU_S = 60
-- Knockdowns weigh longer than chip damage.
local DOWN_TAU_S = 180
-- Health damage per minute, as a fraction of max health, that counts as par
-- (term 0). No damage scores +0.5, two par rates score -1.
local DMG_PAR_FRAC_PER_MIN = 0.5
local DMG_TERM_MAX = 0.5
-- Solo Play team: the human plus three bots, so an even kill share is 1/4.
local EXPECTED_KILL_SHARE = 0.25
-- Ignore kill share until the windowed team kill count reaches this.
local KILL_SHARE_MIN_KILLS = 3
-- perf weights (sum 1): damage, knockdowns, kill share.
local W_DMG = 0.4
local W_DOWN = 0.35
local W_KILL = 0.25
-- Re-apply the BotSettings patch only when the factor moved this much.
local REAPPLY_DELTA = 0.05
-- Factor endpoints: score 0 -> FACTOR_SLOW in `match`, score 1 -> FACTOR_FAST.
local FACTOR_SLOW = 1.5
local FACTOR_FAST = 0.75
local LOG_INTERVAL_S = 10
local APPLY_LOG_FORMAT = "skill adaptation %s: score %.2f (prior %.2f, perf %+.2f: dmg/min %.0f, downs %d, "
	.. "kill share %.2f) -> reaction x%.2f"

local _active = false
local _tracking = false
local _human_player
local _prior
local _score
local _applied_score
local _last_tick_t
local _next_tick_t = 0
local _max_health

local _pending_damage = 0
local _pending_downs = 0
local _pending_human_kills = 0
local _pending_team_kills = 0

local _dmg_per_min = 0
local _down_pressure = 0
local _human_kills_w = 0
local _team_kills_w = 0
local _downs_total = 0
local _last_perf = 0
local _last_kill_share = EXPECTED_KILL_SHARE

local function _clamp(value, low, high)
	if value < low then
		return low
	end
	if value > high then
		return high
	end

	return value
end

local function _lerp(a, b, t)
	return a + (b - a) * t
end

local function _clear_pending()
	_pending_damage = 0
	_pending_downs = 0
	_pending_human_kills = 0
	_pending_team_kills = 0
end

local function _reset_state()
	_human_player = nil
	_prior = nil
	_score = nil
	_applied_score = nil
	_last_tick_t = nil
	_next_tick_t = 0
	_max_health = nil
	_tracking = false
	_clear_pending()
	_dmg_per_min = 0
	_down_pressure = 0
	_human_kills_w = 0
	_team_kills_w = 0
	_downs_total = 0
	_last_perf = 0
	_last_kill_share = EXPECTED_KILL_SHARE
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_skill_mode = deps.skill_mode
	_active = false
	_reset_state()
end

local function _mode()
	local mode = _skill_mode and _skill_mode() or "off"
	if mode == "match" or mode == "compensate" then
		return mode
	end

	return "off"
end

function M.prior_for_level(level)
	if type(level) ~= "number" then
		return nil
	end

	return _clamp(level / MAX_LEVEL, 0, 1)
end

function M.factor(score, mode)
	if mode == "match" then
		return _lerp(FACTOR_SLOW, FACTOR_FAST, _clamp(score, 0, 1))
	end
	if mode == "compensate" then
		return _lerp(FACTOR_FAST, FACTOR_SLOW, _clamp(score, 0, 1))
	end

	return 1
end

-- Maps windowed signals to a performance term in [-1, 1].
-- dmg_frac_per_min: health damage per minute / max health.
-- down_pressure: decaying knockdown count (1 right after a down).
-- kill_share: human kills / team kills in the window, nil when too few kills.
function M.performance(dmg_frac_per_min, down_pressure, kill_share)
	local dmg_term = _clamp((DMG_PAR_FRAC_PER_MIN - dmg_frac_per_min) / DMG_PAR_FRAC_PER_MIN, -1, DMG_TERM_MAX)
	local down_term = -_clamp(down_pressure, 0, 1)
	local kill_term = 0
	if kill_share then
		kill_term = _clamp((kill_share - EXPECTED_KILL_SHARE) / EXPECTED_KILL_SHARE, -1, 1)
	end

	return _clamp(W_DMG * dmg_term + W_DOWN * down_term + W_KILL * kill_term, -1, 1)
end

function M.score_target(prior, perf)
	return _clamp(prior + PERF_WEIGHT * perf, 0, 1)
end

-- One EMA step of `current` toward `target` over dt seconds.
function M.smooth(current, target, dt, tau_s)
	return current + (target - current) * (1 - math.exp(-dt / tau_s))
end

local function _local_player()
	local player_manager = Managers and Managers.player
	return player_manager and player_manager:local_player(1) or nil
end

local function _resolve_prior()
	local player = _local_player()
	_human_player = player
	local profile = player and player:profile()
	local prior = M.prior_for_level(profile and profile.current_level)
	if prior then
		_prior = prior
		_score = prior
		_applied_score = prior
	end

	return prior ~= nil
end

local function _refresh_max_health()
	local player = _human_player
	if not player or not player:unit_is_alive() then
		return
	end

	local health_extension = ScriptUnit.has_extension(player.player_unit, "health_system")
	local max_health = health_extension and health_extension:max_health()
	if max_health and max_health > 0 then
		_max_health = max_health
	end
end

local function _on_stat(stat_name, player, value)
	if not _tracking or player == nil then
		return
	end

	if stat_name == "hook_kill" then
		_pending_team_kills = _pending_team_kills + 1
		if player == _human_player then
			_pending_human_kills = _pending_human_kills + 1
		end
	elseif player ~= _human_player then
		return
	elseif stat_name == "hook_damage_taken" then
		if type(value) == "number" then
			_pending_damage = _pending_damage + value
		end
	elseif stat_name == "hook_knocked_down" then
		_pending_downs = _pending_downs + 1
	end
end

M._on_stat = _on_stat

local function _integrate(dt)
	local signal_alpha = 1 - math.exp(-dt / SIGNAL_TAU_S)
	local instant_dmg_per_min = _pending_damage * 60 / dt
	_dmg_per_min = _dmg_per_min + (instant_dmg_per_min - _dmg_per_min) * signal_alpha

	_down_pressure = _down_pressure * math.exp(-dt / DOWN_TAU_S) + _pending_downs
	_downs_total = _downs_total + _pending_downs

	local keep = 1 - signal_alpha
	_human_kills_w = _human_kills_w * keep + _pending_human_kills
	_team_kills_w = _team_kills_w * keep + _pending_team_kills
	_clear_pending()

	local kill_share
	if _team_kills_w >= KILL_SHARE_MIN_KILLS then
		kill_share = _human_kills_w / _team_kills_w
		_last_kill_share = kill_share
	end

	local dmg_frac = _max_health and _dmg_per_min / _max_health or 0
	_last_perf = M.performance(dmg_frac, _down_pressure, kill_share)
	_score = M.smooth(_score, M.score_target(_prior, _last_perf), dt, SCORE_TAU_S)
end

local function _log_apply(mode, t, factor)
	if not (_debug_enabled and _debug_enabled()) then
		return
	end

	_debug_log(
		"skill_adaptation:" .. mode,
		t,
		string.format(
			APPLY_LOG_FORMAT,
			mode,
			_score,
			_prior,
			_last_perf,
			_dmg_per_min,
			_downs_total,
			_last_kill_share,
			factor
		),
		LOG_INTERVAL_S,
		"info"
	)
end

-- Called every frame from mod.update(). Returns true when the reaction factor
-- moved past REAPPLY_DELTA and the caller should re-patch BotSettings.
function M.update()
	if not _active then
		return false
	end

	local t = _fixed_time()
	if t < _next_tick_t then
		return false
	end
	_next_tick_t = t + TICK_S

	local dt = _last_tick_t and t - _last_tick_t or 0
	_last_tick_t = t

	local mode = _mode()
	if mode == "off" then
		_tracking = false
		_clear_pending()
		return false
	end
	_tracking = true

	if not _prior then
		if not _resolve_prior() then
			return false
		end
		_log_apply(mode, t, M.factor(_applied_score, mode))
		return true
	end

	_human_player = _local_player()
	if not _max_health then
		_refresh_max_health()
	end

	if dt <= 0 then
		return false
	end
	_integrate(dt)

	local factor = M.factor(_score, mode)
	if math.abs(factor - M.factor(_applied_score, mode)) <= REAPPLY_DELTA then
		return false
	end

	_applied_score = _score
	_log_apply(mode, t, factor)

	return true
end

-- Multiplier on reaction times and ability jitter. 1 when off or before the
-- prior resolved. Uses the last applied score so reaction times and jitter
-- move together.
function M.reaction_factor()
	if not _applied_score then
		return 1
	end

	return M.factor(_applied_score, _mode())
end

function M.start_mission()
	_reset_state()
	_active = true
	_resolve_prior()
	_tracking = _prior ~= nil and _mode() ~= "off"
end

function M.end_mission()
	_active = false
	_reset_state()
end

function M.register_hooks()
	_mod:hook_require_now(STATS_MANAGER_PATH, function(StatsManager)
		if not StatsManager or StatsManager[STATS_MANAGER_SENTINEL] == M then
			return
		end

		_mod:hook_safe(StatsManager, "record_private", function(_, stat_name, player, value)
			_on_stat(stat_name, player, value)
		end)

		StatsManager[STATS_MANAGER_SENTINEL] = M
	end)
end

M.TICK_S = TICK_S
M.REAPPLY_DELTA = REAPPLY_DELTA

return M

-- Skill tracking and adaptation (#122). Tracks a skill score and per-mission
-- metrics for the local human in real missions, and, in `match`/`compensate`
-- mode, turns the score into a multiplier on the human-likeness timing
-- (reaction times to specials/elites, ability jitter). `match` gives a
-- struggling player slower bots, `compensate` gives them sharper ones.
--
-- Tracking runs when the `skill_tracking` gate is on or the skill mode is not
-- off; the reaction factor stays 1 unless the mode is match/compensate. With
-- bot performance tracking on (bot_performance.lua), every player's stat events
-- are also counted into that module's per-player counters, and the mission
-- record carries its `bot_performance` table.
--
-- Signals come from the engine's stat triggers, which the host records for
-- every player whether or not the stats session tracks them:
--   hook_damage_taken  attack.lua:897  (health damage only, not while knocked down;
--                                       damage_dealt, attack_type, attacker_breed)
--   hook_damage_dealt  attack.lua:854  (_attack_table.damage_dealt, attack.lua:834)
--   hook_kill          attack.lua:857  (any player-owned attacker, bots included;
--                                       _attack_table.target_breed_name, attack.lua:848)
--   hook_knocked_down  player_death.lua:57
--   hook_death         player_death.lua:33
--   hook_assist_ally   revive/pull_up/remove_net_interaction.lua via
--   hook_rescue_ally   assist_base_interaction.lua:42-44 (interactor is the player)
--   hook_ranged_attack_concluded  action_shoot.lua:1179 (hit_minion, hit_weakspot,
--                                 killing_blow, last_round_in_clip; projectile
--                                 launchers and chain lightning never report)
--   hook_sweep_finished  action_sweep.lua:963 (num_hit_enemies, num_killed_enemies,
--                        combo_count, hit_weakspot, is_heavy; every melee sweep)
--   hook_dodged_attack   dodge.lua:224 (melee), hit_scan.lua:193 (ranged)
--                        (breed_name, attack_type, ...)
--   hook_blocked_damage  attack.lua:881
--   hook_toughness_broken  player_unit_toughness_extension.lua:498
-- all funnelled through StatsManager.record_private (stats_manager.lua:1033),
-- which we hook_safe before its tracking-state guard.
--
-- Special clear time: seconds from a special's spawn (MinionSpawnManager.
-- spawn_minion, minion_spawn_manager.lua:121-247) to its death by the player.
-- Spawn and kill meet on the unit's blackboard table: BLACKBOARDS[unit] exists
-- right after spawn_network_unit returns (minion_spawn_manager.lua:178,200;
-- blackboard_extension.lua:10) and the kill carries it as
-- _attack_table.target_blackboard (attack.lua:801,847). It is the director's
-- spawn time, so it includes the special's approach, not a reaction time.
local M = {}

local _mod
local _debug_log
local _debug_enabled
local _fixed_time
local _skill_mode
local _is_tracking_enabled
local _breeds
local _os
local _bot_performance
local _is_host_singleplay
local _versions

local STATS_MANAGER_PATH = "scripts/managers/stats/stats_manager"
local BREEDS_PATH = "scripts/settings/breed/breeds"
local MINION_SPAWN_MANAGER_PATH = "scripts/managers/minion/minion_spawn_manager"
local HOOK_SENTINEL = "__bb_skill_adaptation_installed"

-- Game modes that are real missions (game_mode_settings_*.lua `name`). The hub,
-- prologue, prologue_hub, shooting_range and training_grounds are skipped.
local REAL_MISSION_GAME_MODES = {
	coop_complete_objective = true,
	survival = true,
	expedition = true,
}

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
-- Ignore kill share until the windowed (or mission) team kill count reaches this.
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
-- Score curve: one sample every SAMPLE_INTERVAL_S of tracked time; when the
-- curve holds MAX_SAMPLES points every other point is dropped and the
-- interval doubles, so a mission never stores more than MAX_SAMPLES points.
local SAMPLE_INTERVAL_S = 15
local MAX_SAMPLES = 60
-- Missions with less tracked time produce no record.
local MIN_RECORD_S = 30
local RECORD_VERSION = 1
local LOG_INTERVAL_S = 10
local APPLY_LOG_FORMAT = "skill adaptation %s: score %.2f (prior %.2f, perf %+.2f: dmg/min %.0f, downs %d, "
	.. "kill share %.2f) -> reaction x%.2f"
-- Hit and weakspot rates stay nil until their denominator reaches this.
local RATIO_MIN_SAMPLES = 10
-- Special clear median stays nil below this many timed special kills.
local SPECIAL_CLEAR_MIN_N = 3
-- AttackSettings.attack_types (attack_settings.lua:20).
local ATTACK_TYPE_MELEE = "melee"
local ATTACK_TYPE_RANGED = "ranged"
local WEAK_KEYS = { __mode = "k" }
local COMBAT_LOG_FORMAT = "skill tracking combat: shots %d (hit %s, weakspot %s, kills %d), "
	.. "swings %d (hit %s, weakspot %s, heavy %d, enemies hit %d), dodges %d (melee %d, ranged %d), "
	.. "blocks %d, toughness breaks %d, dmg taken melee %.0f ranged %.0f other %.0f, "
	.. "special clear %s s (n %d)"

local _active = false
local _tracking = false
local _human_player
local _prior
local _score
local _applied_score
local _last_tick_t
local _next_tick_t = 0
local _max_health
local _mode_seen = "off"
local _damage_types_logged = {} -- attack types already logged this mission

-- Event counters, named as their record fields. Events since the last tick
-- land in _pending first; the tracking gate is re-read only on the tick, so
-- they reach the windows and the mission totals (_totals) only when that tick
-- is still tracking, and a tick that finds the gate off drops them. Tables
-- instead of one local per counter keep the closures below LuaJIT's upvalue
-- limit (60). PLAYER_COUNTERS are the ones one player's events fill, the bot
-- records' counters too.
local PLAYER_COUNTERS = {
	"damage_taken",
	"damage_taken_melee",
	"damage_taken_ranged",
	"damage_taken_other",
	"damage_dealt",
	"knockdowns",
	"deaths",
	"kills",
	"kills_elite",
	"kills_special",
	"kills_monster",
	"revives",
	"shots",
	"shots_hit",
	"shots_weakspot",
	"shots_kill",
	"swings",
	"swings_hit",
	"swings_weakspot",
	"swings_heavy",
	"melee_enemies_hit",
	"dodges",
	"dodges_melee",
	"dodges_ranged",
	"blocks",
	"toughness_breaks",
}
M.PLAYER_COUNTERS = PLAYER_COUNTERS
local COUNTERS = { "team_kills" }
for i = 1, #PLAYER_COUNTERS do
	COUNTERS[#COUNTERS + 1] = PLAYER_COUNTERS[i]
end
local _pending = {}
local _totals = {}

-- Special clear times: spawn time by blackboard (weak keys, so despawned
-- specials drop out), durations since the last tick, and the mission's
-- committed durations kept sorted for the median.
local _special_spawn_t = setmetatable({}, WEAK_KEYS)
local _pending_clear_s = {}
local _special_clear_s = {}

local _dmg_per_min = 0
local _down_pressure = 0
local _human_kills_w = 0
local _team_kills_w = 0
local _last_perf = 0
local _last_kill_share = EXPECTED_KILL_SHARE

-- Score statistics over tracked time.
local _tracked_s = 0
local _score_start
local _score_min
local _score_max
local _score_sum = 0
local _perf_sum = 0
local _factor_sum = 0
local _samples = {}
local _sample_interval_s = SAMPLE_INTERVAL_S
local _next_sample_s = 0

-- Mission context, captured at start_mission.
local _mission
local _mission_label
local _challenge
local _resistance
local _circumstance
local _archetype
local _level
local _result = "unknown"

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
	for i = 1, #COUNTERS do
		_pending[COUNTERS[i]] = 0
	end
	for i = #_pending_clear_s, 1, -1 do
		_pending_clear_s[i] = nil
	end
end

local function _insert_sorted(list, value)
	local i = #list
	while i > 0 and list[i] > value do
		list[i + 1] = list[i]
		i = i - 1
	end
	list[i + 1] = value
end

local function _commit_pending()
	for i = 1, #COUNTERS do
		local name = COUNTERS[i]
		_totals[name] = _totals[name] + _pending[name]
	end
	for i = 1, #_pending_clear_s do
		_insert_sorted(_special_clear_s, _pending_clear_s[i])
	end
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
	_mode_seen = "off"
	_damage_types_logged = {}
	_clear_pending()
	_dmg_per_min = 0
	_down_pressure = 0
	_human_kills_w = 0
	_team_kills_w = 0
	_last_perf = 0
	_last_kill_share = EXPECTED_KILL_SHARE

	for i = 1, #COUNTERS do
		_totals[COUNTERS[i]] = 0
	end
	_special_spawn_t = setmetatable({}, WEAK_KEYS)
	_special_clear_s = {}

	_tracked_s = 0
	_score_start = nil
	_score_min = nil
	_score_max = nil
	_score_sum = 0
	_perf_sum = 0
	_factor_sum = 0
	_samples = {}
	_sample_interval_s = SAMPLE_INTERVAL_S
	_next_sample_s = 0

	_mission = nil
	_mission_label = nil
	_challenge = nil
	_resistance = nil
	_circumstance = nil
	_archetype = nil
	_level = nil
	_result = "unknown"
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_skill_mode = deps.skill_mode
	_is_tracking_enabled = deps.is_tracking_enabled
	_bot_performance = deps.bot_performance
	_is_host_singleplay = deps.is_host_singleplay
	_versions = deps.versions
	_breeds = deps.breeds
	local mods_lua = rawget(_G, "Mods")
	_os = deps.os or (mods_lua and mods_lua.lua and mods_lua.lua.os) or rawget(_G, "os")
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

local function _should_track(mode)
	return mode ~= "off" or (_is_tracking_enabled ~= nil and _is_tracking_enabled() == true)
end

local function _log_enabled()
	return _debug_enabled ~= nil and _debug_enabled()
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

local function _state_manager(name)
	local state = Managers and Managers.state
	return state and state[name] or nil
end

-- GameModeManager.game_mode_name (game_mode_manager.lua:177); the manager is
-- set during gameplay init (gameplay_init_step_game_mode.lua:55).
local function _game_mode_name()
	local game_mode_manager = _state_manager("game_mode")
	return game_mode_manager and game_mode_manager:game_mode_name() or nil
end

local function _capture_mission_context()
	-- MissionManager.mission_name / mission (mission_manager.lua:61-67);
	-- the template's mission_name is a loc key the UI passes to Localize
	-- (view_element_mission_board_mission_location.lua:92).
	local mission_manager = _state_manager("mission")
	if mission_manager then
		_mission = mission_manager:mission_name()
		local template = mission_manager:mission()
		local localize = rawget(_G, "Localize")
		if template and template.mission_name and localize then
			_mission_label = localize(template.mission_name)
		end
	end

	-- DifficultyManager.get_challenge/get_resistance (difficulty_manager.lua:68-74).
	local difficulty_manager = _state_manager("difficulty")
	if difficulty_manager then
		_challenge = difficulty_manager:get_challenge()
		_resistance = difficulty_manager:get_resistance()
	end

	-- CircumstanceManager.circumstance_name (circumstance_manager.lua:25).
	local circumstance_manager = _state_manager("circumstance")
	if circumstance_manager then
		_circumstance = circumstance_manager:circumstance_name()
	end
end

local function _resolve_prior()
	local player = _local_player()
	_human_player = player
	if not player then
		return false
	end
	local profile = player:profile()
	local level = profile and profile.current_level
	local prior = M.prior_for_level(level)
	if not prior then
		return false
	end

	_prior = prior
	_score = prior
	_applied_score = prior
	_score_start = prior
	_score_min = prior
	_score_max = prior
	_level = level
	-- HumanPlayer.archetype_name (human_player.lua:135).
	_archetype = player:archetype_name()

	return true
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

local function _breed_tags(breed_name)
	if not breed_name then
		return nil
	end
	if not _breeds then
		_breeds = require(BREEDS_PATH)
	end
	local breed = _breeds[breed_name]

	return breed and breed.tags or nil
end

-- Kill categories are exclusive: monster first, then special, then elite.
local function _count_kill_category(counters, attack_table)
	local tags = type(attack_table) == "table" and _breed_tags(attack_table.target_breed_name) or nil
	if not tags then
		return
	end

	if tags.monster then
		counters.kills_monster = counters.kills_monster + 1
	elseif tags.special then
		counters.kills_special = counters.kills_special + 1
	elseif tags.elite then
		counters.kills_elite = counters.kills_elite + 1
	end
end

-- Specials only (special tag, not monster: the tags _count_kill_category uses).
local function _record_special_spawn(unit, breed_name)
	local tags = _breed_tags(breed_name)
	if not tags or not tags.special or tags.monster then
		return
	end

	local blackboard = BLACKBOARDS and BLACKBOARDS[unit]
	if blackboard then
		_special_spawn_t[blackboard] = _fixed_time()
	end
end

-- Any kill retires the spawn entry; only the player's kills time it.
local function _record_special_kill(attack_table, by_human)
	local blackboard = type(attack_table) == "table" and attack_table.target_blackboard or nil
	if not blackboard then
		return
	end
	local spawn_t = _special_spawn_t[blackboard]
	if not spawn_t then
		return
	end

	_special_spawn_t[blackboard] = nil
	if by_human then
		_pending_clear_s[#_pending_clear_s + 1] = _fixed_time() - spawn_t
	end
end

local function _count_damage_taken(counters, damage, attack_type)
	if type(damage) ~= "number" then
		return
	end

	counters.damage_taken = counters.damage_taken + damage
	if attack_type == ATTACK_TYPE_MELEE then
		counters.damage_taken_melee = counters.damage_taken_melee + damage
	elseif attack_type == ATTACK_TYPE_RANGED then
		counters.damage_taken_ranged = counters.damage_taken_ranged + damage
	else
		counters.damage_taken_other = counters.damage_taken_other + damage
	end
end

-- attacker_breed is the attacker owner's breed table, or "none" (attack.lua:895).
local function _log_damage_type(damage, attack_type, attacker_breed)
	local type_name = tostring(attack_type)
	if type(damage) ~= "number" or _damage_types_logged[type_name] or not _log_enabled() then
		return
	end
	_damage_types_logged[type_name] = true
	local breed_name = type(attacker_breed) == "table" and attacker_breed.name or attacker_breed
	_debug_log(
		"skill_tracking:damage_type:" .. type_name,
		_fixed_time(),
		string.format("skill tracking damage taken: first %s hit (%s, %.0f)", type_name, tostring(breed_name), damage),
		0,
		"info"
	)
end

local function _count_shot(counters, hit_minion, hit_weakspot, killing_blow)
	counters.shots = counters.shots + 1
	if hit_minion then
		counters.shots_hit = counters.shots_hit + 1
	end
	if hit_weakspot then
		counters.shots_weakspot = counters.shots_weakspot + 1
	end
	if killing_blow then
		counters.shots_kill = counters.shots_kill + 1
	end
end

local function _count_swing(counters, num_hit_enemies, _, _, hit_weakspot, is_heavy)
	counters.swings = counters.swings + 1
	if type(num_hit_enemies) == "number" and num_hit_enemies > 0 then
		counters.swings_hit = counters.swings_hit + 1
		counters.melee_enemies_hit = counters.melee_enemies_hit + num_hit_enemies
	end
	if hit_weakspot then
		counters.swings_weakspot = counters.swings_weakspot + 1
	end
	if is_heavy then
		counters.swings_heavy = counters.swings_heavy + 1
	end
end

local function _count_dodge(counters, _, attack_type)
	counters.dodges = counters.dodges + 1
	if attack_type == ATTACK_TYPE_MELEE then
		counters.dodges_melee = counters.dodges_melee + 1
	elseif attack_type == ATTACK_TYPE_RANGED then
		counters.dodges_ranged = counters.dodges_ranged + 1
	end
end

-- Counts one player's stat event into a table holding PLAYER_COUNTERS.
local function _count_player_stat(counters, stat_name, ...)
	if stat_name == "hook_kill" then
		counters.kills = counters.kills + 1
		_count_kill_category(counters, ...)
	elseif stat_name == "hook_damage_dealt" then
		local attack_table = ...
		local damage = type(attack_table) == "table" and attack_table.damage_dealt
		if type(damage) == "number" then
			counters.damage_dealt = counters.damage_dealt + damage
		end
	elseif stat_name == "hook_damage_taken" then
		_count_damage_taken(counters, ...)
	elseif stat_name == "hook_ranged_attack_concluded" then
		_count_shot(counters, ...)
	elseif stat_name == "hook_sweep_finished" then
		_count_swing(counters, ...)
	elseif stat_name == "hook_dodged_attack" then
		_count_dodge(counters, ...)
	elseif stat_name == "hook_blocked_damage" then
		counters.blocks = counters.blocks + 1
	elseif stat_name == "hook_toughness_broken" then
		counters.toughness_breaks = counters.toughness_breaks + 1
	elseif stat_name == "hook_knocked_down" then
		counters.knockdowns = counters.knockdowns + 1
	elseif stat_name == "hook_death" then
		counters.deaths = counters.deaths + 1
	elseif stat_name == "hook_assist_ally" or stat_name == "hook_rescue_ally" then
		counters.revives = counters.revives + 1
	end
end

-- `...` are record_private's arguments after the player.
local function _on_stat(stat_name, player, ...)
	if not _tracking or player == nil then
		return
	end

	local by_human = player == _human_player
	if stat_name == "hook_kill" then
		_pending.team_kills = _pending.team_kills + 1
		_record_special_kill(..., by_human)
	end
	if by_human then
		_count_player_stat(_pending, stat_name, ...)
		if stat_name == "hook_damage_taken" then
			_log_damage_type(...)
		end
	end

	local counters = _bot_performance and _bot_performance.counters_for(player)
	if counters then
		_count_player_stat(counters, stat_name, ...)
	end
end

M._on_stat = _on_stat

local function _on_gamemode_complete(result)
	if _active and (result == "won" or result == "lost") then
		_result = result
	end
end

M._on_gamemode_complete = _on_gamemode_complete

local function _integrate(dt)
	local signal_alpha = 1 - math.exp(-dt / SIGNAL_TAU_S)
	local instant_dmg_per_min = _pending.damage_taken * 60 / dt
	_dmg_per_min = _dmg_per_min + (instant_dmg_per_min - _dmg_per_min) * signal_alpha

	_down_pressure = _down_pressure * math.exp(-dt / DOWN_TAU_S) + _pending.knockdowns

	local keep = 1 - signal_alpha
	_human_kills_w = _human_kills_w * keep + _pending.kills
	_team_kills_w = _team_kills_w * keep + _pending.team_kills
	_commit_pending()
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

local function _add_sample(t_s, score)
	if #_samples >= MAX_SAMPLES then
		local kept = 0
		for i = 1, #_samples, 2 do
			kept = kept + 1
			_samples[kept] = _samples[i]
		end
		for i = #_samples, kept + 1, -1 do
			_samples[i] = nil
		end
		_sample_interval_s = _sample_interval_s * 2
	end

	_samples[#_samples + 1] = { t_s, score }
end

local function _accumulate(dt, factor)
	_tracked_s = _tracked_s + dt
	_score_sum = _score_sum + _score * dt
	_perf_sum = _perf_sum + _last_perf * dt
	_factor_sum = _factor_sum + factor * dt
	if _score < _score_min then
		_score_min = _score
	end
	if _score > _score_max then
		_score_max = _score
	end

	if _tracked_s >= _next_sample_s then
		_add_sample(math.floor(_tracked_s + 0.5), _score)
		_next_sample_s = _next_sample_s + _sample_interval_s
	end
end

local function _log_apply(mode, t, factor)
	if not _log_enabled() then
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
			_totals.knockdowns,
			_last_kill_share,
			factor
		),
		LOG_INTERVAL_S,
		"info"
	)
end

local function _log_start(t, mode)
	if not _log_enabled() then
		return
	end

	_debug_log(
		"skill_tracking:start",
		t,
		string.format(
			"skill tracking start: %s (%s) challenge %s resistance %s circumstance %s, "
				.. "%s level %s, mode %s, prior %.2f",
			tostring(_mission),
			tostring(_mission_label),
			tostring(_challenge),
			tostring(_resistance),
			tostring(_circumstance),
			tostring(_archetype),
			tostring(_level),
			mode,
			_prior
		),
		0,
		"info"
	)
end

-- Resolves the level prior and opens the score curve; false while the local
-- player's profile is not available yet.
local function _begin_tracking(t, mode)
	if not _resolve_prior() then
		return false
	end

	_log_start(t, mode)
	_add_sample(0, _score)
	_next_sample_s = _sample_interval_s
	if mode ~= "off" then
		_log_apply(mode, t, M.factor(_applied_score, mode))
	end

	return true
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

	local mode = _mode()
	if not _should_track(mode) then
		_tracking = false
		-- Restart dt when tracking resumes so the paused time is not counted.
		_last_tick_t = nil
		_clear_pending()
		return false
	end
	_tracking = true
	_mode_seen = mode
	if _bot_performance then
		_bot_performance.tick(t)
	end

	local dt = _last_tick_t and t - _last_tick_t or 0
	_last_tick_t = t

	if not _prior then
		-- Re-patch only when the late prior changes the factor.
		return _begin_tracking(t, mode) and mode ~= "off"
	end

	_human_player = _local_player()
	if not _max_health then
		_refresh_max_health()
	end

	if dt <= 0 then
		return false
	end
	_integrate(dt)

	local reapply = false
	if mode == "off" then
		-- Keep the applied score current so switching the mode on applies it.
		_applied_score = _score
	else
		local factor = M.factor(_score, mode)
		if math.abs(factor - M.factor(_applied_score, mode)) > REAPPLY_DELTA then
			_applied_score = _score
			_log_apply(mode, t, factor)
			reapply = true
		end
	end

	_accumulate(dt, M.factor(_applied_score, mode))

	return reapply
end

-- Multiplier on reaction times and ability jitter. 1 when off, outside a real
-- mission or before the prior resolved. Uses the last applied score so
-- reaction times and jitter move together.
function M.reaction_factor()
	if not _active or not _applied_score then
		return 1
	end

	return M.factor(_applied_score, _mode())
end

local function _mission_kill_share()
	if _totals.team_kills < KILL_SHARE_MIN_KILLS then
		return nil
	end

	return _totals.kills / _totals.team_kills
end

-- part / total, nil while total is below RATIO_MIN_SAMPLES.
local function _ratio(part, total)
	if total < RATIO_MIN_SAMPLES then
		return nil
	end

	return part / total
end

-- The player's share of weakspot hits this mission, "melee" or "ranged", for bot
-- head aim in match mode (weakspot_aim.lua). nil in other modes and below
-- RATIO_MIN_SAMPLES hits.
function M.player_weakspot_rate(kind)
	if not _active or _mode() ~= "match" then
		return nil
	end
	if kind == "melee" then
		return _ratio(_totals.swings_weakspot, _totals.swings_hit)
	end

	return _ratio(_totals.shots_weakspot, _totals.shots_hit)
end

local function _special_clear_median()
	local n = #_special_clear_s
	if n < SPECIAL_CLEAR_MIN_N then
		return nil
	end

	local mid = math.floor((n + 1) / 2)
	if n % 2 == 1 then
		return _special_clear_s[mid]
	end

	return (_special_clear_s[mid] + _special_clear_s[mid + 1]) / 2
end

-- Fills the metric fields shared by the record and live_status.
local function _fill_metrics(out)
	out.mission = _mission
	out.mission_label = _mission_label
	out.challenge = _challenge
	out.resistance = _resistance
	out.circumstance = _circumstance
	out.result = _result
	out.duration_s = math.floor(_tracked_s + 0.5)
	out.archetype = _archetype
	out.level = _level
	out.prior = _prior
	out.score_start = _score_start
	out.score_min = _score_min
	out.score_max = _score_max
	if _tracked_s > 0 then
		out.score_mean = _score_sum / _tracked_s
		out.perf_mean = _perf_sum / _tracked_s
		out.factor_mean = _factor_sum / _tracked_s
	else
		out.score_mean = _score
		out.perf_mean = 0
		out.factor_mean = 1
	end
	for i = 1, #COUNTERS do
		local name = COUNTERS[i]
		out[name] = _totals[name]
	end
	out.kill_share = _mission_kill_share()
	out.ranged_accuracy = _ratio(_totals.shots_hit, _totals.shots)
	out.ranged_weakspot_rate = _ratio(_totals.shots_weakspot, _totals.shots_hit)
	out.melee_hit_rate = _ratio(_totals.swings_hit, _totals.swings)
	out.melee_weakspot_rate = _ratio(_totals.swings_weakspot, _totals.swings_hit)
	out.special_clear_n = #_special_clear_s
	out.special_clear_s = _special_clear_median()
	out.samples = _samples

	return out
end

-- Metrics of the mission in progress plus the live score terms; nil when
-- nothing is tracked. `samples` is the live array: read it, do not keep it.
function M.live_status()
	if not _active or not _tracking or not _prior then
		return nil
	end

	local mode = _mode()
	local status = _fill_metrics({})
	status.score = _score
	status.perf = _last_perf
	status.factor = M.factor(_applied_score, mode)
	status.mode = mode
	status.elapsed_s = status.duration_s

	return status
end

function M.start_mission()
	_reset_state()

	local mode = _mode()
	local game_mode_name = _game_mode_name()
	if not REAL_MISSION_GAME_MODES[game_mode_name] then
		_active = false
		if _should_track(mode) and _log_enabled() then
			local reason = game_mode_name or "unknown"
			_debug_log(
				"skill_tracking:skip:" .. reason,
				0,
				"skill tracking skipped: not a real mission (game mode " .. reason .. ")",
				0,
				"info"
			)
		end
		return
	end

	-- In a Fatshark-hosted mission this client sees no kill, damage or result
	-- stats (public match records held kills 0, damage 0, result unknown), and
	-- the bots' ability extensions are husks whose can_use_ability raises.
	if not (_is_host_singleplay and _is_host_singleplay()) then
		_active = false
		if _should_track(mode) and _log_enabled() then
			_debug_log(
				"skill_tracking:skip:not_host",
				0,
				"skill tracking skipped: mission not hosted locally",
				0,
				"info"
			)
		end
		return
	end

	_active = true
	_capture_mission_context()
	if _bot_performance then
		_bot_performance.start_mission()
	end

	if _should_track(mode) then
		_tracking = true
		_mode_seen = mode
		local t = _fixed_time()
		_last_tick_t = t
		_begin_tracking(t, mode)
	end
end

-- Formats an optional number for the logs; nil prints as `-`.
local function _optional_number_text(value, format)
	return value and string.format(format, value) or "-"
end

local function _log_record(record)
	if not _log_enabled() then
		return
	end

	_debug_log(
		"skill_tracking:record",
		0,
		string.format(
			"skill tracking record: %s %s %s, %ds, mode %s, score %.2f->%.2f (mean %.2f, min %.2f, max %.2f), "
				.. "kills %d (elite %d, special %d, monster %d) of %d, downs %d, deaths %d, revives %d, "
				.. "dmg taken %.0f, dmg dealt %.0f",
			tostring(record.mission),
			tostring(record.challenge),
			record.result,
			record.duration_s,
			record.mode,
			record.score_start,
			record.score_end,
			record.score_mean,
			record.score_min,
			record.score_max,
			record.kills,
			record.kills_elite,
			record.kills_special,
			record.kills_monster,
			record.team_kills,
			record.knockdowns,
			record.deaths,
			record.revives,
			record.damage_taken,
			record.damage_dealt
		),
		0,
		"info"
	)

	_debug_log(
		"skill_tracking:record_combat",
		0,
		string.format(
			COMBAT_LOG_FORMAT,
			record.shots,
			_optional_number_text(record.ranged_accuracy, "%.2f"),
			_optional_number_text(record.ranged_weakspot_rate, "%.2f"),
			record.shots_kill,
			record.swings,
			_optional_number_text(record.melee_hit_rate, "%.2f"),
			_optional_number_text(record.melee_weakspot_rate, "%.2f"),
			record.swings_heavy,
			record.melee_enemies_hit,
			record.dodges,
			record.dodges_melee,
			record.dodges_ranged,
			record.blocks,
			record.toughness_breaks,
			record.damage_taken_melee,
			record.damage_taken_ranged,
			record.damage_taken_other,
			_optional_number_text(record.special_clear_s, "%.1f"),
			record.special_clear_n
		),
		0,
		"info"
	)
end

-- Ends the mission; returns the mission record (schema v1) or nil when the
-- mission was not tracked, not a real mission, or shorter than MIN_RECORD_S.
function M.end_mission()
	local record
	local bot_performance = _bot_performance and _bot_performance.end_mission()
	-- Events after the last tick count only if tracking is still on.
	if _tracking and _should_track(_mode()) then
		_commit_pending()
	end
	_clear_pending()
	if _active and _prior and _tracked_s >= MIN_RECORD_S then
		record = _fill_metrics({ v = RECORD_VERSION })
		record.ended_at = _os and math.floor(_os.time()) or nil
		record.mode = _mode_seen
		record.score_end = _score
		local last = _samples[#_samples]
		if not last or last[1] < record.duration_s then
			_add_sample(record.duration_s, _score)
		end
		record.samples = _samples
		record.bot_performance = bot_performance
		-- Optional in v1: records saved before these stamps have none.
		local versions = _versions and _versions()
		if versions then
			record.betterbots_version = versions.betterbots_version
			record.game_version = versions.game_version
			record.game_content_revision = versions.game_content_revision
		end
		_log_record(record)
	end

	_active = false
	_reset_state()

	return record
end

function M.register_hooks()
	_mod:hook_require_now(STATS_MANAGER_PATH, function(StatsManager)
		if not StatsManager or StatsManager[HOOK_SENTINEL] == M then
			return
		end

		_mod:hook_safe(StatsManager, "record_private", function(_, stat_name, player, ...)
			_on_stat(stat_name, player, ...)
		end)

		StatsManager[HOOK_SENTINEL] = M
	end)

	-- The final breed may differ from the argument (replacement_breed,
	-- minion_spawn_manager.lua:122-126), so look it up again after the spawn.
	_mod:hook_require_now(MINION_SPAWN_MANAGER_PATH, function(MinionSpawnManager)
		if not MinionSpawnManager or MinionSpawnManager[HOOK_SENTINEL] == M then
			return
		end

		_mod:hook(MinionSpawnManager, "spawn_minion", function(func, self, breed_name, ...)
			local unit = func(self, breed_name, ...)
			if _tracking then
				_record_special_spawn(unit, self:replacement_breed(breed_name) or breed_name)
			end

			return unit
		end)

		MinionSpawnManager[HOOK_SENTINEL] = M
	end)
end

-- Mission result: each game mode calls its own _gamemode_complete("won"/"lost")
-- once on the host (game_mode_coop_complete_objective.lua:107,132,153;
-- game_mode_expedition.lua:330,365,386; game_mode_survival.lua:242,267,288).
-- BetterBots.lua owns the hook_require of those paths and calls this per class.
function M.install_game_mode_hooks(GameMode)
	if not GameMode or GameMode[HOOK_SENTINEL] == M then
		return
	end

	_mod:hook_safe(GameMode, "_gamemode_complete", function(_, result)
		_on_gamemode_complete(result)
	end)

	GameMode[HOOK_SENTINEL] = M
end

M.TICK_S = TICK_S
M.REAPPLY_DELTA = REAPPLY_DELTA
M.MAX_SAMPLES = MAX_SAMPLES

return M

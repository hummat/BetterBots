-- Per-bot performance records (#125; `enable_bot_performance_tracking`, off by
-- default). While on, each mission record that skill tracking saves carries a
-- `bot_performance` table with one entry per bot: its build (BetterBots template
-- or the profile's source, class, level, talents, weapons, abilities), the
-- player record's combat counters, and per ability slot and activation rule how
-- often the bot queued the ability, spent a charge, and what followed in the
-- next WINDOW_S seconds. Entry size depends on the bots and rules, not on the
-- mission's length, and the history keeps 500 missions, so the file stays in the
-- low megabytes.
--
-- skill_adaptation.lua drives the lifecycle (start_mission, tick, end_mission)
-- and counts every player's stat events into counters_for(player); the ability
-- modules report queued inputs (record_queued), charge_tracker.lua spent
-- charges (record_consumed), and grenade_runtime.lua confirmed casts of free
-- blitzes, which spend no charge (record_cast).
--
-- skill_adaptation.lua starts it only in missions this client hosts: in a
-- Fatshark-hosted mission the server runs vanilla bots, and this client holds
-- husk extensions for them, which raise on can_use_ability
-- (player_husk_ability_extension.lua:256).
--
-- The ability modules also report each heuristic decision that held a ready
-- ability (record_blocked); per slot and rule the record keeps how many hold
-- episodes there were and how long they lasted.
--
-- timed_dodge.lua and perfect_block.lua count their outcomes into BOT_COUNTERS
-- (count).
local M = {}

-- 2: free blitzes (Smite, Chain Lightning) count confirmed casts as spent and
-- carry no ready_s.
-- 3: per-slot `decision_blocks` and the BetterBots and game version stamps.
-- 4: combat_stats.lua's new counters (hits taken, perfect blocks, coherency,
-- ...) and BOT_COUNTERS.
local RECORD_VERSION = 4
-- Bot-only counters:
--   timed_dodges, timed_dodges_evaded: swings timed_dodge.lua dodged that reached
--     their hit, and how many of those the dodge evaded
--   timed_blocks, timed_blocks_perfect: melee blocks perfect_block.lua timed, and
--     how many landed as perfect blocks
local BOT_COUNTERS = { "timed_dodges", "timed_dodges_evaded", "timed_blocks", "timed_blocks_perfect" }
-- Seconds after a spent charge whose kills and damage count toward its rule.
-- Windows close on the first 1 s tick past this.
local WINDOW_S = 10
-- Rule for charges spent before BetterBots queued that ability this mission.
local NO_RULE = "none"
-- A rule's hold episode continues while it keeps blocking within this gap. The
-- combat fallback decides every frame, the blitz fallback every 0.15 s while
-- holding (grenade_fallback.lua IDLE_DECISION_INTERVAL_S).
local BLOCK_EPISODE_GAP_S = 1
-- Distinct block rules kept per ability slot; later rules count under
-- OVERFLOW_RULE, which takes the last place.
local MAX_BLOCK_RULES = 24
local OVERFLOW_RULE = "other"
local ABILITY_TYPES = { combat = "combat_ability", grenade = "grenade_ability" }

local _mod
local _debug_log
local _debug_enabled
local _unit_label
local _fixed_time
local _is_enabled
local _counter_names
local _defaults
local _resolve_preset
local _autopilot_active
local _versions

local _active = false
local _players = {} -- player -> entry; the human's entry only feeds the team sums
local _bots = {} -- bot entries in first-seen order
local _windows = {} -- open windows after spent charges
local _last_tick_t
local _preset
local _settings
local _autopilot

local function _reset()
	_active = false
	_players = {}
	_bots = {}
	_windows = {}
	_last_tick_t = nil
	_preset = nil
	_settings = nil
	_autopilot = nil
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_unit_label = deps.unit_label
	_fixed_time = deps.fixed_time
	_is_enabled = deps.is_enabled
	_counter_names = deps.counter_names
	_defaults = deps.defaults
	_resolve_preset = deps.resolve_preset
	_autopilot_active = deps.autopilot_active
	_versions = deps.versions
	_reset()
end

local function _log_enabled()
	return _debug_enabled ~= nil and _debug_enabled()
end

local function _round(value)
	return math.floor(value + 0.5)
end

-- Smite and Chain Lightning set max_charges = 0 (psyker_abilities.lua:100,111):
-- they cost peril, never spend a charge, and can_use_ability is always true for
-- them (player_unit_ability_extension.lua:647-652, :1431-1442).
local function _is_free(ability)
	return ability ~= nil and ability.max_charges == 0 and (ability.usage_cost_type or "charges") == "charges"
end

local function _owner(unit)
	local spawn_manager = Managers.state and Managers.state.player_unit_spawn

	return spawn_manager and spawn_manager:owner(unit)
end

local function _new_ability()
	return { queued = 0, consumed = 0, ready_s = 0, rules = {}, blocks = {}, block_rules = 0 }
end

local function _rule_entry(ability, rule)
	local entry = ability.rules[rule]
	if not entry then
		entry = {
			queued = 0,
			consumed = 0,
			after = { n = 0, kills = 0, damage_dealt = 0, damage_taken = 0, team_kills = 0, team_damage_taken = 0 },
		}
		ability.rules[rule] = entry
	end

	return entry
end

local function _item_name(item)
	local name = type(item) == "table" and item.name
	return type(name) == "string" and name:match("[^/]+$") or nil
end

-- Talent names only for builds without a template: a template names its build.
local function _record_talents(entry, talents)
	local count = 0
	local names = not entry.template and {} or nil
	for name in pairs(type(talents) == "table" and talents or {}) do
		count = count + 1
		if names and type(name) == "string" then
			names[#names + 1] = name
		end
	end
	if names then
		table.sort(names)
		entry.talent_names = names
	end
	entry.talents = count
end

local function _log_identity(entry, unit)
	_debug_log(
		"bot_performance:bot:" .. _unit_label(unit),
		_fixed_time(),
		string.format(
			"bot performance tracking bot%s: %s (%s level %s, %d talents, combat %s, blitz %s, weapons %s / %s)",
			tostring(entry.slot),
			tostring(entry.template or entry.source),
			tostring(entry.archetype),
			tostring(entry.level),
			entry.talents,
			tostring(entry.combat.name),
			tostring(entry.grenade.name),
			tostring(entry.weapon_primary),
			tostring(entry.weapon_secondary)
		),
		0,
		"info"
	)
end

-- The engine equips a bot's abilities a few frames after its unit spawns
-- (2026-12-11 log: 25-35 ms later), so identity waits for the combat ability;
-- tick retries every second.
local function _identify(entry, player)
	local unit = player.player_unit
	local ability_extension = unit and ScriptUnit.has_extension(unit, "ability_system")
	local equipped = ability_extension and ability_extension._equipped_abilities
	local combat = equipped and equipped[ABILITY_TYPES.combat]
	if not combat then
		return
	end

	local grenade = equipped[ABILITY_TYPES.grenade]
	local profile = player:profile() or {}
	local loadout = profile.loadout or {}
	entry.identified = true
	entry.slot = player:slot()
	entry.template = profile._bb_template
	-- Same test bot_profiles.lua uses to keep a backend player character (Tertium).
	entry.source = entry.template and "betterbots" or (profile.character_id and profile.name and "character") or "other"
	entry.archetype = player:archetype_name()
	entry.level = profile.current_level
	_record_talents(entry, profile.talents)
	entry.weapon_primary = _item_name(loadout.slot_primary)
	entry.weapon_secondary = _item_name(loadout.slot_secondary)
	entry.combat.name = combat.name
	entry.combat.free = _is_free(combat)
	entry.grenade.name = grenade and grenade.name
	entry.grenade.free = _is_free(grenade)

	if _log_enabled() then
		_log_identity(entry, unit)
	end
end

local function _entry(player)
	local entry = _players[player]
	if entry then
		return entry
	end

	local counters = {}
	for i = 1, #_counter_names do
		counters[_counter_names[i]] = 0
	end
	entry = { counters = counters }
	_players[player] = entry
	if not player:is_human_controlled() then
		for i = 1, #BOT_COUNTERS do
			counters[BOT_COUNTERS[i]] = 0
		end
		entry.combat = _new_ability()
		entry.grenade = _new_ability()
		_bots[#_bots + 1] = entry
		_identify(entry, player)
	end

	return entry
end

local function _team_sum(field)
	local sum = 0
	for _, entry in pairs(_players) do
		sum = sum + entry.counters[field]
	end

	return sum
end

-- Counter table skill_adaptation.lua counts this player's stat events into; nil
-- while inactive. Covers the human too, for the team sums.
function M.counters_for(player)
	if not _active then
		return nil
	end

	return _entry(player).counters
end

-- Adds 1 to a bot's BOT_COUNTERS entry `name`; the human's units are ignored.
function M.count(unit, name)
	if not _active then
		return
	end

	local player = _owner(unit)
	if not player or player:is_human_controlled() then
		return
	end

	local counters = _entry(player).counters
	counters[name] = counters[name] + 1
end

-- kind: "combat" or "grenade"; rule: the activation rule that allowed the input.
-- The rule stays pending for the slot until the next queue, so every charge a
-- burst spends (Assail shards, knife throws) counts toward it.
function M.record_queued(unit, kind, rule)
	if not _active then
		return
	end

	local player = _owner(unit)
	local ability = player and _entry(player)[kind]
	if not ability then
		return
	end

	rule = type(rule) == "string" and rule or NO_RULE
	ability.queued = ability.queued + 1
	ability.pending_rule = rule
	local rule_entry = _rule_entry(ability, rule)
	rule_entry.queued = rule_entry.queued + 1
end

function M.record_consumed(player, kind)
	if not _active then
		return
	end

	local entry = _entry(player)
	local ability = entry[kind]
	if not ability then
		return
	end

	ability.consumed = ability.consumed + 1
	local rule_entry = _rule_entry(ability, ability.pending_rule or NO_RULE)
	rule_entry.consumed = rule_entry.consumed + 1

	local counters = entry.counters
	_windows[#_windows + 1] = {
		after = rule_entry.after,
		counters = counters,
		end_t = _fixed_time() + WINDOW_S,
		kills = counters.kills,
		damage_dealt = counters.damage_dealt,
		damage_taken = counters.damage_taken,
		team_kills = _team_sum("kills"),
		team_damage_taken = _team_sum("damage_taken"),
	}
end

-- A heuristic decision that held a ready ability (kind "combat" or "grenade").
-- Counts one episode per rule until that rule stops blocking for more than
-- BLOCK_EPISODE_GAP_S, and sums the held seconds over the gaps it bridges.
function M.record_blocked(unit, kind, rule)
	if not _active then
		return
	end

	local player = _owner(unit)
	local ability = player and _entry(player)[kind]
	if not ability then
		return
	end

	rule = type(rule) == "string" and rule or NO_RULE
	local blocks = ability.blocks
	local block = blocks[rule]
	if not block then
		if ability.block_rules >= MAX_BLOCK_RULES - 1 then
			rule = OVERFLOW_RULE
			block = blocks[rule]
		end
		if not block then
			block = { n = 0, s = 0 }
			blocks[rule] = block
			ability.block_rules = ability.block_rules + 1
		end
	end

	local t = _fixed_time()
	local last_t = block.last_t
	if last_t and t - last_t <= BLOCK_EPISODE_GAP_S then
		block.s = block.s + t - last_t
	else
		block.n = block.n + 1
	end
	block.last_t = t
end

-- A cast the grenade fallback confirmed (weapon action started). Counts only for
-- free abilities: a charged one already counts through record_consumed.
function M.record_cast(unit, kind)
	if not _active then
		return
	end

	local player = _owner(unit)
	local ability = player and _entry(player)[kind]
	if ability and ability.free then
		M.record_consumed(player, kind)
	end
end

local function _close_windows(t)
	local n = #_windows
	local kept = 0
	local team_kills, team_damage_taken
	for i = 1, n do
		local window = _windows[i]
		if t >= window.end_t then
			if not team_kills then
				team_kills = _team_sum("kills")
				team_damage_taken = _team_sum("damage_taken")
			end
			local after, counters = window.after, window.counters
			after.n = after.n + 1
			after.kills = after.kills + counters.kills - window.kills
			after.damage_dealt = after.damage_dealt + counters.damage_dealt - window.damage_dealt
			after.damage_taken = after.damage_taken + counters.damage_taken - window.damage_taken
			after.team_kills = after.team_kills + team_kills - window.team_kills
			after.team_damage_taken = after.team_damage_taken + team_damage_taken - window.team_damage_taken
		else
			kept = kept + 1
			_windows[kept] = window
		end
	end
	for i = n, kept + 1, -1 do
		_windows[i] = nil
	end
end

local function _add_ready_time(entry, unit, dt)
	local ability_extension = unit and ScriptUnit.has_extension(unit, "ability_system")
	if not ability_extension then
		return
	end

	for kind, ability_type in pairs(ABILITY_TYPES) do
		local ability = entry[kind]
		if not ability.free and ability_extension:can_use_ability(ability_type) then
			ability.ready_s = ability.ready_s + dt
		end
	end
end

-- Called once per second while skill tracking runs.
function M.tick(t)
	if not _active then
		return
	end

	local dt = _last_tick_t and t - _last_tick_t or 0
	_last_tick_t = t

	for _, player in pairs(Managers.player:players()) do
		if not player:is_human_controlled() then
			local entry = _entry(player)
			if not entry.identified then
				_identify(entry, player)
			end
			if dt > 0 then
				_add_ready_time(entry, player.player_unit, dt)
			end
		end
	end

	_close_windows(t)
end

local function _changed_settings()
	local changed = {}
	for setting_id, default in pairs(_defaults) do
		local value = _mod:get(setting_id)
		if value ~= nil and value ~= default and type(value) ~= "table" then
			changed[setting_id] = value
		end
	end

	return changed
end

-- Reads the gate once; a change mid-mission applies from the next mission.
function M.start_mission()
	_reset()
	if not (_is_enabled and _is_enabled()) then
		return
	end

	_active = true
	_preset = _resolve_preset()
	_settings = _changed_settings()
	_autopilot = _autopilot_active() == true

	if _log_enabled() then
		local changed = 0
		for _ in pairs(_settings) do
			changed = changed + 1
		end
		local versions = _versions and _versions() or {}
		_debug_log(
			"bot_performance:start",
			_fixed_time(),
			string.format(
				"bot performance tracking on: preset %s, %d changed settings, autopilot %s, "
					.. "BetterBots %s, game %s (content %s)",
				tostring(_preset),
				changed,
				tostring(_autopilot),
				tostring(versions.betterbots_version),
				tostring(versions.game_version),
				tostring(versions.game_content_revision)
			),
			0,
			"info"
		)
	end
end

local function _blocks_record(blocks)
	local record = {}
	for rule, block in pairs(blocks) do
		record[rule] = { n = block.n, s = _round(block.s) }
	end

	return record
end

local function _ability_record(ability)
	return {
		name = ability.name,
		queued = ability.queued,
		consumed = ability.consumed,
		ready_s = not ability.free and _round(ability.ready_s) or nil,
		rules = ability.rules,
		-- Not `blocks`: the bot record already has that counter (blocked melee hits).
		decision_blocks = _blocks_record(ability.blocks),
	}
end

local function _bot_record(entry)
	local record = {
		slot = entry.slot,
		template = entry.template,
		source = entry.source,
		archetype = entry.archetype,
		level = entry.level,
		talents = entry.talents,
		talent_names = entry.talent_names,
		weapon_primary = entry.weapon_primary,
		weapon_secondary = entry.weapon_secondary,
		combat = _ability_record(entry.combat),
		grenade = _ability_record(entry.grenade),
	}
	for i = 1, #_counter_names do
		local name = _counter_names[i]
		record[name] = _round(entry.counters[name])
	end
	for i = 1, #BOT_COUNTERS do
		local name = BOT_COUNTERS[i]
		record[name] = entry.counters[name]
	end
	for _, ability in ipairs({ record.combat, record.grenade }) do
		for _, rule_entry in pairs(ability.rules) do
			local after = rule_entry.after
			after.damage_dealt = _round(after.damage_dealt)
			after.damage_taken = _round(after.damage_taken)
			after.team_damage_taken = _round(after.team_damage_taken)
		end
	end

	return record
end

local function _rules_text(ability)
	local parts = {}
	for rule, rule_entry in pairs(ability.rules) do
		parts[#parts + 1] = string.format("%s %d/%d", rule, rule_entry.consumed, rule_entry.queued)
	end
	table.sort(parts)

	return #parts > 0 and table.concat(parts, ", ") or "-"
end

local function _blocks_text(blocks)
	local parts = {}
	for rule, block in pairs(blocks) do
		parts[#parts + 1] = string.format("%s %d/%d s", rule, block.n, block.s)
	end
	table.sort(parts)

	return #parts > 0 and table.concat(parts, ", ") or "-"
end

local function _ready_text(ready_s)
	return ready_s and string.format("%d s", ready_s) or "n/a"
end

local function _log_bot_record(record)
	local key = "bot_performance:record:" .. tostring(record.slot)
	_debug_log(
		key,
		_fixed_time(),
		string.format(
			"bot performance record bot%s %s: kills %d (elite %d, special %d, monster %d), dmg dealt %d, "
				.. "dmg taken %d, downs %d, deaths %d, revives %d; combat %s spent %d of %d queued (ready %s), "
				.. "blitz %s spent %d of %d queued (ready %s)",
			tostring(record.slot),
			tostring(record.template or record.source),
			record.kills,
			record.kills_elite,
			record.kills_special,
			record.kills_monster,
			record.damage_dealt,
			record.damage_taken,
			record.knockdowns,
			record.deaths,
			record.revives,
			tostring(record.combat.name),
			record.combat.consumed,
			record.combat.queued,
			_ready_text(record.combat.ready_s),
			tostring(record.grenade.name),
			record.grenade.consumed,
			record.grenade.queued,
			_ready_text(record.grenade.ready_s)
		),
		0,
		"info"
	)
	local avoided = record.dodges + record.blocks
	local attacks = avoided + record.hits_taken_melee + record.hits_taken_ranged
	_debug_log(
		key .. ":combat",
		_fixed_time(),
		string.format(
			"bot performance combat bot%s: avoidance %s (dodged %d, blocked %d, hits taken %d), perfect blocks %d, "
				.. "timed dodges evaded %d/%d, timed blocks perfect %d/%d, toughness dmg taken %d, disabled %d s, "
				.. "coherency %d s, ammo used %d",
			tostring(record.slot),
			attacks > 0 and string.format("%.2f", avoided / attacks) or "-",
			record.dodges,
			record.blocks,
			record.hits_taken_melee + record.hits_taken_ranged,
			record.perfect_blocks,
			record.timed_dodges_evaded,
			record.timed_dodges,
			record.timed_blocks_perfect,
			record.timed_blocks,
			record.toughness_damage_taken,
			record.disabled_s,
			record.coherency_s,
			record.ammo_used
		),
		0,
		"info"
	)
	_debug_log(
		key .. ":rules",
		_fixed_time(),
		string.format(
			"bot performance rules bot%s (spent/queued): combat %s; blitz %s",
			tostring(record.slot),
			_rules_text(record.combat),
			_rules_text(record.grenade)
		),
		0,
		"info"
	)
	_debug_log(
		key .. ":blocks",
		_fixed_time(),
		string.format(
			"bot performance blocks bot%s (hold episodes/held s): combat %s; blitz %s",
			tostring(record.slot),
			_blocks_text(record.combat.decision_blocks),
			_blocks_text(record.grenade.decision_blocks)
		),
		0,
		"info"
	)
end

-- Ends the mission; returns the bot_performance table for the mission record,
-- or nil when tracking was off at mission start. Windows still open at the end
-- are dropped, so `after` sums cover full windows only (`after.n` of them).
function M.end_mission()
	if not _active then
		_reset()
		return nil
	end

	local bots = {}
	for i = 1, #_bots do
		bots[i] = _bot_record(_bots[i])
	end
	if _log_enabled() then
		for i = 1, #bots do
			_log_bot_record(bots[i])
		end
	end

	local result = {
		v = RECORD_VERSION,
		window_s = WINDOW_S,
		preset = _preset,
		autopilot = _autopilot,
		settings = _settings,
		bots = bots,
	}
	local versions = _versions and _versions()
	if versions then
		result.betterbots_version = versions.betterbots_version
		result.game_version = versions.game_version
		result.game_content_revision = versions.game_content_revision
	end
	_reset()

	return result
end

M.MAX_BLOCK_RULES = MAX_BLOCK_RULES

return M

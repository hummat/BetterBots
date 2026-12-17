-- perfect_block.lua — bots raise their block just before a swing lands, so it counts as perfect.
--
-- A block is perfect for PERFECT_BLOCK_WINDOW = 0.3 s plus stat_buffs.perfect_block_timing
-- after it starts (block.lua:284-304), and a perfect block raises on_perfect_block
-- (player_unit_weapon_extension.lua:963-975). Vanilla bots block as soon as any enemy
-- counts as a melee attacker (bt_bot_melee_action.lua:146-151, 388-396), which happens
-- 0.2-0.5 s before the hit (bt_melee_attack_action.lua:114-117, 250, 334, 524-528), so
-- only part of their blocks are still inside the window when the hit lands.
--
-- With the feature on, and as often as the timing profile's precision says, the bot holds
-- the block (and any new attack) until BLOCK_LEAD_S before the earliest hit timed_dodge.lua
-- recorded for it. It never holds once it is blocking, mid-swing, or has the block input
-- queued, so chaining a swing into a block stays as early as vanilla's.

local M = {}

local _mod
local _debug_log
local _unit_label
local _debug_enabled
local _is_enabled
local _next_incoming_hit_t
local _precision_chance
local _is_bot
local _bot_performance
local _random = math.random

local BOT_MELEE_HOOK_SENTINEL = "__bb_perfect_block_bot_melee_installed"

-- A queued bot input reaches the weapon on the next fixed frame
-- (action_input_parser.lua:670-678); this lead keeps the block start before the hit and the
-- hit inside the 0.3 s window.
local BLOCK_LEAD_S = 0.2
-- _start_attack runs in the same frame as the defend check, at the same gameplay time.
local SAME_FRAME_S = 0.001
local STATS_LOG_INTERVAL_S = 5
-- poxburster.lua pushes an approaching Poxburster out of a raised block; that block never waits.
local POXBURSTER_BREED_NAME = "chaos_poxwalker_bomber"

-- A block counts for its timed swing until this long after the swing's hit time; a swing
-- missed or cut short leaves no attribution for a later block. Sweeps keep start_sweep_t
-- while they sweep (bt_melee_attack_action.lua:534-578), the window timed_dodge.lua uses.
local TIMED_SWING_S = 1

-- bot unit -> attacker unit whose swing the last held block was timed for, and its hit time.
local _timed_attacker = setmetatable({}, { __mode = "k" })
local _timed_hit_t = setmetatable({}, { __mode = "k" })
-- bot unit -> { timed, timed_perfect, other, other_perfect } melee block counts.
local _stats = setmetatable({}, { __mode = "k" })

local function _gameplay_time()
	local time_manager = Managers.time

	return time_manager and time_manager:time("gameplay")
end

local function _is_poxburster(unit)
	local unit_data_extension = unit and ScriptUnit.has_extension(unit, "unit_data_system")
	local breed = unit_data_extension and unit_data_extension:breed()

	return breed ~= nil and breed.name == POXBURSTER_BREED_NAME
end

-- Chained into Poxburster's _should_defend hook through the should_suppress_defend dep
-- (bootstrap.lua), since DMF allows one BetterBots hook per function. True while the bot
-- holds its block for the perfect-block window.
function M.should_hold_defend(_self, unit, target_unit, scratchpad)
	if
		not _is_enabled()
		or scratchpad.is_defending
		or scratchpad.is_attacking
		or scratchpad.start_defend_request_id
	then
		return false
	end

	local t = _gameplay_time()
	if not t then
		return false
	end

	local hit_t, attacker_unit = _next_incoming_hit_t(unit, t)
	if not hit_t then
		return false
	end

	if scratchpad.__bb_pb_hit_t ~= hit_t then
		scratchpad.__bb_pb_hit_t = hit_t
		scratchpad.__bb_pb_timed = _random() < _precision_chance()
		scratchpad.__bb_pb_held = nil
	end
	if not scratchpad.__bb_pb_timed then
		return false
	end

	if hit_t - t > BLOCK_LEAD_S then
		if _is_poxburster(target_unit) then
			return false
		end

		scratchpad.__bb_pb_hold_t = t
		scratchpad.__bb_pb_held = true

		return true
	end

	if scratchpad.__bb_pb_held then
		scratchpad.__bb_pb_held = nil
		_timed_attacker[unit] = attacker_unit
		_timed_hit_t[unit] = hit_t
		if _debug_enabled() then
			_debug_log(
				"perfect_block_timed:" .. _unit_label(unit),
				t,
				string.format("perfect block timed (lead=%.2f, bot=%s)", hit_t - t, _unit_label(unit))
			)
		end
	end

	return false
end

-- Confirmation: counts the bot's melee blocks and how many were perfect, split by whether
-- this module timed them. Bot performance tracking counts every timed block.
function M.on_blocked_attack(unit, attacking_unit, attack_type, is_perfect_block)
	if attack_type ~= "melee" then
		return
	end

	local timed = false
	local timed_attacker = _timed_attacker[unit]
	if timed_attacker then
		local t = _gameplay_time()
		if not t or t > _timed_hit_t[unit] + TIMED_SWING_S then
			_timed_attacker[unit] = nil
		elseif timed_attacker == attacking_unit then
			timed = true
			_timed_attacker[unit] = nil
		end
	end
	if timed then
		if _bot_performance then
			_bot_performance.count(unit, "timed_blocks")
			if is_perfect_block then
				_bot_performance.count(unit, "timed_blocks_perfect")
			end
		end
	end
	if not _debug_enabled() or not _is_bot(unit) then
		return
	end

	local stats = _stats[unit]
	if not stats then
		stats = { timed = 0, timed_perfect = 0, other = 0, other_perfect = 0 }
		_stats[unit] = stats
	end
	local kind = timed and "timed" or "other"
	stats[kind] = stats[kind] + 1
	if is_perfect_block then
		stats[kind .. "_perfect"] = stats[kind .. "_perfect"] + 1
	end

	_debug_log(
		"perfect_block_stats:" .. _unit_label(unit),
		_gameplay_time() or 0,
		string.format(
			"melee blocks perfect: timed %d/%d, other %d/%d (bot=%s)",
			stats.timed_perfect,
			stats.timed,
			stats.other_perfect,
			stats.other,
			_unit_label(unit)
		),
		STATS_LOG_INTERVAL_S
	)
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_is_enabled = deps.is_enabled
	_next_incoming_hit_t = deps.next_incoming_hit_t
	_precision_chance = deps.precision_chance
	_is_bot = deps.is_bot
	_bot_performance = deps.bot_performance
	_random = deps.random or math.random
end

-- Called from the consolidated bt_bot_melee_action hook_require in BetterBots.lua (#67).
function M.install_bot_melee_hooks(BtBotMeleeAction)
	if not BtBotMeleeAction or rawget(BtBotMeleeAction, BOT_MELEE_HOOK_SENTINEL) == M then
		return
	end

	BtBotMeleeAction[BOT_MELEE_HOOK_SENTINEL] = M

	-- A held block must not turn into a swing the block then has to wait for.
	_mod:hook(BtBotMeleeAction, "_start_attack", function(func, self, attack_meta_data, scratchpad, t)
		local hold_t = scratchpad.__bb_pb_hold_t
		if hold_t and math.abs(t - hold_t) < SAME_FRAME_S and _is_enabled() then
			return
		end

		return func(self, attack_meta_data, scratchpad, t)
	end)
end

return M

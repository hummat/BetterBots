local test_helper = require("tests.test_helper")

local BOT = { _test_id = "bot" }
local ATTACKER = { _test_id = "attacker" }
local OTHER_ATTACKER = { _test_id = "other_attacker" }
local TARGET = { _test_id = "target" }
local POXBURSTER = { _test_id = "poxburster" }

local saved_globals = {}
local GLOBAL_NAMES = { "Managers", "ScriptUnit" }

local PerfectBlock
local state

local function setup(opts)
	opts = opts or {}
	state = {
		t = 9.5,
		enabled = true,
		chance = opts.chance or 1,
		rolls = opts.rolls or { 0 },
		hit_t = 10,
		attacker = ATTACKER,
		logs = {},
		debug = true,
		counted = {},
	}

	_G.Managers = {
		-- TimeManager.time (time_manager.lua)
		time = {
			time = function(_, name)
				assert.equals("gameplay", name)
				return state.t
			end,
		},
	}
	_G.ScriptUnit = test_helper.make_script_unit_mock({
		[TARGET] = { unit_data_system = test_helper.make_minion_unit_data_extension({ name = "renegade_berzerker" }) },
		[POXBURSTER] = {
			unit_data_system = test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker_bomber" }),
		},
	})

	PerfectBlock = dofile("scripts/mods/BetterBots/perfect_block.lua")
	PerfectBlock.init({
		mod = {
			hook = function(_, target, method, handler)
				local original = assert(target[method], "missing hook target " .. method)
				target[method] = function(...)
					return handler(original, ...)
				end
			end,
		},
		debug_log = function(key, _, message)
			state.logs[#state.logs + 1] = { key = key, message = message }
		end,
		unit_label = function(unit)
			return unit._test_id
		end,
		debug_enabled = function()
			return state.debug
		end,
		is_enabled = function()
			return state.enabled
		end,
		bot_performance = {
			count = function(unit, name)
				state.counted[#state.counted + 1] = unit._test_id .. ":" .. name
			end,
		},
		next_incoming_hit_t = function(unit, t)
			assert.equals(BOT, unit)
			assert.equals(state.t, t)
			return state.hit_t, state.attacker
		end,
		precision_chance = function()
			return state.chance
		end,
		is_bot = function(unit)
			return unit == BOT
		end,
		random = function()
			return table.remove(state.rolls, 1) or 0
		end,
	})
end

-- BtBotMeleeAction._start_attack (bt_bot_melee_action.lua:612-617).
local function make_melee_action()
	local action = { attacks = 0 }
	action._start_attack = function(self, _attack_meta_data, _scratchpad, _t)
		self.attacks = self.attacks + 1
	end
	PerfectBlock.install_bot_melee_hooks(action)

	return action
end

local function hold_at(scratchpad, t, target_unit)
	state.t = t
	return PerfectBlock.should_hold_defend(nil, BOT, target_unit or TARGET, scratchpad)
end

local function last_log(prefix)
	for i = #state.logs, 1, -1 do
		if state.logs[i].key:find(prefix, 1, true) == 1 then
			return state.logs[i].message
		end
	end
end

describe("perfect_block", function()
	before_each(function()
		for _, name in ipairs(GLOBAL_NAMES) do
			saved_globals[name] = rawget(_G, name)
		end
	end)

	after_each(function()
		for _, name in ipairs(GLOBAL_NAMES) do
			rawset(_G, name, saved_globals[name])
		end
	end)

	it("holds block and swings until just before the earliest hit, then counts the perfect block", function()
		setup()
		local action = make_melee_action()
		local scratchpad = {}

		assert.is_true(hold_at(scratchpad, 9.5), "0.5 s before the hit the block waits")
		action:_start_attack({}, scratchpad, 9.5)
		assert.equals(0, action.attacks, "no new swing while the block waits")

		assert.is_false(hold_at(scratchpad, 9.81), "0.19 s before the hit the block goes up")
		action:_start_attack({}, scratchpad, 9.81)
		assert.equals(1, action.attacks, "the hold lasts only the frame it was decided in")
		assert.is_truthy(last_log("perfect_block_timed:bot"))

		PerfectBlock.on_blocked_attack(BOT, ATTACKER, "melee", true)
		PerfectBlock.on_blocked_attack(BOT, OTHER_ATTACKER, "melee", false)
		PerfectBlock.on_blocked_attack(BOT, ATTACKER, "ranged", false)
		assert.equals(
			"melee blocks perfect: timed 1/1, other 0/1 (bot=bot)",
			last_log("perfect_block_stats:bot"),
			"only the swing the block was timed for counts as timed; ranged blocks are left out"
		)
	end)

	it("counts timed blocks for bot performance with debug logging off, during the timed swing only", function()
		setup()
		state.debug = false
		local scratchpad = {}
		assert.is_true(hold_at(scratchpad, 9.5))
		assert.is_false(hold_at(scratchpad, 9.81))

		state.t = 10
		PerfectBlock.on_blocked_attack(BOT, OTHER_ATTACKER, "melee", true)
		PerfectBlock.on_blocked_attack(BOT, ATTACKER, "melee", true)
		PerfectBlock.on_blocked_attack(BOT, ATTACKER, "melee", true)

		-- The next timed swing misses; the attacker's later swing is blocked the vanilla way.
		state.hit_t, state.rolls = 20, { 0 }
		scratchpad = {}
		assert.is_true(hold_at(scratchpad, 19.5))
		assert.is_false(hold_at(scratchpad, 19.81))
		state.t = 23
		PerfectBlock.on_blocked_attack(BOT, ATTACKER, "melee", true)

		assert.same(
			{ "bot:timed_blocks", "bot:timed_blocks_perfect" },
			state.counted,
			"only the first block against the timed attacker during its swing counts as timed"
		)
	end)

	local vanilla_cases = {
		{ name = "already blocking", scratchpad = { is_defending = true } },
		{ name = "mid-swing", scratchpad = { is_attacking = true } },
		{ name = "block input queued", scratchpad = { start_defend_request_id = 3 } },
		{ name = "a Poxburster target", target = POXBURSTER },
		{ name = "no known hit", hit_t = false },
		{ name = "the feature off", enabled = false },
	}

	for _, case in ipairs(vanilla_cases) do
		it("keeps vanilla's immediate block with " .. case.name, function()
			setup()
			state.enabled = case.enabled ~= false
			if case.hit_t == false then
				state.hit_t = nil
			end
			local action = make_melee_action()
			local scratchpad = case.scratchpad or {}

			assert.is_false(hold_at(scratchpad, 9.5, case.target))
			action:_start_attack({}, scratchpad, 9.5)
			assert.equals(1, action.attacks)
		end)
	end

	it("rolls the precision chance once per hit", function()
		setup({ chance = 0.5, rolls = { 0.6, 0, 0.2 } })
		local scratchpad = {}

		assert.is_false(hold_at(scratchpad, 9.5), "lost roll: vanilla timing for this hit")
		assert.is_false(hold_at(scratchpad, 9.6), "no reroll for the same hit")

		state.hit_t = 11
		assert.is_true(hold_at(scratchpad, 10.5), "next hit gets its own roll")
	end)
end)

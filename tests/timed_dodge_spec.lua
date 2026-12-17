local test_helper = require("tests.test_helper")

local BOT = { _test_id = "bot" }
local OTHER_BOT = { _test_id = "other_bot" }
local HUMAN = { _test_id = "human" }
local ATTACKER = { _test_id = "attacker" }
local OTHER_ATTACKER = { _test_id = "other_attacker" }

local SWORD = {
	name = "sword",
	action_inputs = { block = {} },
	actions = {},
}
local GUN = {
	name = "gun",
	action_inputs = { shoot_pressed = {} },
	actions = {},
}
-- Inner/outer block costs as in a weapon stamina template's block_cost_default.
local STAMINA_TEMPLATE = { block_cost_default = { inner = 0.5, outer = 1.5 } }
local BASE_STAMINA = 4

local saved_globals = {}
local GLOBAL_NAMES = { "Managers", "ScriptUnit", "POSITION_LOOKUP", "Vector3", "Quaternion" }

local TimedDodge
local state

local function make_threat()
	return {
		expires = -math.huge,
		dodge_t = -math.huge,
		escape_direction = {
			-- Vector3Box:store
			store = function(self, vector)
				self.stored = vector
			end,
		},
	}
end

-- PlayerGroupExtension.bot_group_data (player_group_extension.lua:43).
local function make_group_extension(threat)
	return {
		bot_group_data = function()
			return { aoe_threat = threat }
		end,
	}
end

local function make_player_extensions(opts)
	local components = {
		weapon_action = { template_name = opts.weapon.name, current_action_name = "none" },
		-- Bot looks along +y.
		first_person = { rotation = "look_north" },
		stamina = { current_fraction = opts.stamina_fraction or 1 },
	}

	return {
		unit_data_system = test_helper.make_player_unit_data_extension(components, {
			archetype = function()
				return { stamina = { base_stamina = BASE_STAMINA } }
			end,
		}),
		buff_system = test_helper.make_player_buff_extension({
			overrides = {
				has_keyword = function()
					return false
				end,
				stat_buffs = function()
					return {}
				end,
			},
		}),
		-- player_unit_weapon_extension.lua:1694
		weapon_system = {
			stamina_template = function()
				return STAMINA_TEMPLATE
			end,
		},
		group_system = make_group_extension(opts.threat),
		-- bot_navigation_extension.lua:517-521
		navigation_system = {
			nav_world = function()
				return "nav_world"
			end,
			traverse_logic = function()
				return "traverse_logic"
			end,
		},
	}
end

local function setup(opts)
	opts = opts or {}
	state = {
		threat = make_threat(),
		other_threat = make_threat(),
		human_threat = make_threat(),
		enabled = true,
		tracking = true,
		debug = true,
		counted = {},
		parry_covers = opts.parry_covers or false,
		nav_blocked = opts.nav_blocked or function()
			return false
		end,
	}

	local weapon = opts.weapon or SWORD
	_G.Managers = {
		state = {
			-- player_unit_spawn_manager.lua:304
			player_unit_spawn = {
				owner = function(_, unit)
					local human = unit == HUMAN
					if unit == BOT or unit == OTHER_BOT or human then
						return {
							-- bot_player.lua:25, human_player.lua:94
							is_human_controlled = function()
								return human
							end,
						}
					end
					return nil
				end,
			},
		},
	}
	_G.ScriptUnit = test_helper.make_script_unit_mock({
		[BOT] = make_player_extensions({
			weapon = weapon,
			threat = state.threat,
			stamina_fraction = opts.stamina_fraction,
		}),
		[OTHER_BOT] = make_player_extensions({ weapon = SWORD, threat = state.other_threat }),
		[HUMAN] = make_player_extensions({ weapon = SWORD, threat = state.human_threat }),
	})
	_G.POSITION_LOOKUP = {
		[BOT] = { x = 0, y = 0, z = 0 },
		[OTHER_BOT] = { x = 3, y = 0, z = 0 },
		[HUMAN] = { x = 0, y = 0, z = 0 },
		[ATTACKER] = opts.attacker_position or { x = 0, y = 1, z = 0 },
	}
	_G.Vector3 = function(x, y, z)
		return { x = x, y = y, z = z }
	end
	_G.Quaternion = {
		forward = function(rotation)
			assert.equals("look_north", rotation)
			return { x = 0, y = 1, z = 0 }
		end,
	}

	TimedDodge = dofile("scripts/mods/BetterBots/timed_dodge.lua")
	TimedDodge.init({
		mod = {
			hook = function(_, target, method, handler)
				local original = assert(target[method], "missing hook target " .. method)
				target[method] = function(...)
					return handler(original, ...)
				end
			end,
			hook_safe = function(_, target, method, handler)
				local original = assert(target[method], "missing hook target " .. method)
				target[method] = function(...)
					original(...)
					handler(...)
				end
			end,
		},
		debug_log = function() end,
		unit_label = function(unit)
			return unit._test_id
		end,
		debug_enabled = function()
			return state.debug
		end,
		is_enabled = function()
			return state.enabled
		end,
		is_tracking_enabled = function()
			return state.tracking
		end,
		bot_performance = {
			count = function(unit, name)
				state.counted[#state.counted + 1] = unit._test_id .. ":" .. name
			end,
		},
		defense_special_covers = function()
			return state.parry_covers
		end,
		-- Shortest lead (LEAD_MIN_S = 0.3 s, sweeps 0.12 s), escape to the right first.
		random = function()
			return 0
		end,
		weapon_template = {
			current_weapon_template = function(component)
				return component.template_name == "gun" and GUN or SWORD
			end,
		},
		-- Block.attack_is_blockable without block_unblockable talents or parry actions.
		block = {
			attack_is_blockable = function(damage_profile)
				return not damage_profile.unblockable
			end,
		},
		-- stamina.lua:151, without stamina buffs.
		stamina = {
			current_and_max_value = function(_, stamina_component, archetype_stamina)
				local max_value = archetype_stamina.base_stamina
				return max_value * stamina_component.current_fraction, max_value
			end,
		},
		nav_queries = {
			ray_can_go = function(_, _, to)
				return not state.nav_blocked(to)
			end,
		},
	})
end

-- A BtMeleeAttackAction stand-in whose run raises vanilla's aoe threat on every bot it
-- reaches, the way BotGroup.aoe_threat_created does (bot_group.lua:166-177).
local function make_attack_action()
	local action = {
		_extract_override_damage_data = function()
			return nil
		end,
		_create_bot_aoe_threat = function(_, _, _, duration)
			local expires = state.t + duration
			for _, threat in ipairs({ state.threat, state.other_threat }) do
				if expires > threat.expires then
					threat.expires = expires
				end
			end
		end,
		run = function(self, unit, _, _, scratchpad, action_data)
			if scratchpad.raise_vanilla_threat then
				self:_create_bot_aoe_threat(unit, action_data, 0.5)
			end
		end,
		leave = function() end,
	}
	TimedDodge.install_minion_attack_hooks(action)

	return action
end

local function make_scratchpad(target_unit, overrides)
	local scratchpad = {
		perception_component = { target_unit = target_unit },
		attack_timing = 10,
		dodge_window = 9.5,
	}
	for key, value in pairs(overrides or {}) do
		scratchpad[key] = value
	end

	return scratchpad
end

local function run_at(action, scratchpad, action_data, t)
	state.t = t
	action:run(ATTACKER, { name = "renegade_berzerker" }, {}, scratchpad, action_data, 0.016, t)
end

local UNBLOCKABLE = { damage_profile = { unblockable = true }, attack_type = "oobb" }
local BLOCKABLE = { damage_profile = {}, attack_type = "oobb" }

describe("timed_dodge", function()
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

	it("dodges each hit of an unblockable swing early enough to clear its reach, backwards and to the side", function()
		setup()
		local action = make_attack_action()
		local scratchpad = make_scratchpad(BOT)

		-- The hit lands at t = 10; the dodge is due 0.3 s before, so it covers its distance.
		run_at(action, scratchpad, UNBLOCKABLE, 9.0)
		run_at(action, scratchpad, UNBLOCKABLE, 9.69)
		assert.equals(-math.huge, state.threat.expires, "no dodge before the planned moment")

		run_at(action, scratchpad, UNBLOCKABLE, 9.71)
		assert.equals(9.71, state.threat.dodge_t)
		assert.is_true(state.threat.expires > 9.71)
		local dir = state.threat.escape_direction.stored
		assert.is_true(dir.y < -0.2, "a forward move cancels the dodge (dodge.lua:62-70)")
		assert.is_true(math.abs(dir.x) > 0.5, "diagonal escape, not straight back")

		-- Next hit of a multi-hit attack.
		scratchpad.attack_timing = 10.6
		run_at(action, scratchpad, UNBLOCKABLE, 10.2)
		run_at(action, scratchpad, UNBLOCKABLE, 10.29)
		assert.equals(9.71, state.threat.dodge_t, "second hit not dodged early")
		run_at(action, scratchpad, UNBLOCKABLE, 10.31)
		assert.equals(10.31, state.threat.dodge_t, "second hit gets its own dodge")
	end)

	it("counts a dodged swing as evaded unless its attacker damaged that bot, with debug logging off", function()
		setup()
		state.debug = false
		local action = make_attack_action()
		-- Damage.deal_damage(unit, breed_or_nil, attacking_unit, ...) (damage.lua:30).
		local Damage = { deal_damage = function(_unit, _breed, _attacking_unit) end }
		TimedDodge.install_damage_hooks(Damage)
		local scratchpad = make_scratchpad(BOT)

		run_at(action, scratchpad, UNBLOCKABLE, 9.71)
		assert.equals(9.71, state.threat.dodge_t)
		-- Another unit dodged the swing first and set its flag (minion_attack.lua:1045-1049),
		-- yet the swing still hit the bot.
		scratchpad.successful_dodge = true
		Damage.deal_damage(OTHER_BOT, nil, ATTACKER)
		Damage.deal_damage(BOT, nil, OTHER_ATTACKER)
		Damage.deal_damage(BOT, nil, ATTACKER)
		run_at(action, scratchpad, UNBLOCKABLE, 10.0)

		-- The attack's next hit keeps the flag set (bt_melee_attack_action.lua:613-616).
		scratchpad.attack_timing = 10.6
		run_at(action, scratchpad, UNBLOCKABLE, 10.31)
		assert.equals(10.31, state.threat.dodge_t)
		run_at(action, scratchpad, UNBLOCKABLE, 10.6)

		-- A swing cut short before its hit has no outcome.
		local interrupted = make_scratchpad(BOT, { attack_timing = 12 })
		run_at(action, interrupted, UNBLOCKABLE, 11.71)
		action:leave(ATTACKER, {}, {}, interrupted)
		run_at(action, interrupted, UNBLOCKABLE, 12.0)

		assert.same(
			{ "bot:timed_dodges", "bot:timed_dodges", "bot:timed_dodges_evaded" },
			state.counted,
			"one outcome per dodged swing, judged by the planned bot's own hits"
		)
	end)

	it("dodges a sweep late enough to still be dodging when it sweeps", function()
		setup()
		local action = make_attack_action()
		local sweep = { damage_profile = { unblockable = true }, attack_type = "sweep" }
		local scratchpad = make_scratchpad(BOT, { attack_timing = false, start_sweep_t = 10 })

		run_at(action, scratchpad, sweep, 9.0)
		run_at(action, scratchpad, sweep, 9.87)
		assert.equals(-math.huge, state.threat.expires, "a sweep is not dodged at the early lead")

		run_at(action, scratchpad, sweep, 9.89)
		assert.equals(9.89, state.threat.dodge_t)
	end)

	it("never dodges before the dodge window opens", function()
		setup()
		local action = make_attack_action()
		local scratchpad = make_scratchpad(BOT, { dodge_window = 9.85 })

		run_at(action, scratchpad, UNBLOCKABLE, 9.0)
		run_at(action, scratchpad, UNBLOCKABLE, 9.9)
		assert.equals(-math.huge, state.threat.expires, "a dodge right at the window start counts as too early")

		run_at(action, scratchpad, UNBLOCKABLE, 9.96)
		assert.equals(9.96, state.threat.dodge_t)
	end)

	local reason_cases = {
		{ name = "blocks a blockable swing with stamina to spare", data = BLOCKABLE, dodges = false },
		{ name = "dodges when the block would break", data = BLOCKABLE, stamina = 0.1, dodges = true },
		{
			name = "blocks a front swing on low stamina",
			data = BLOCKABLE,
			stamina = 0.3,
			dodges = false,
		},
		{
			name = "dodges the same swing from behind, where blocks cost more",
			data = BLOCKABLE,
			stamina = 0.3,
			attacker = { x = 0, y = -1, z = 0 },
			dodges = true,
		},
		{ name = "dodges with a gun in hand", data = BLOCKABLE, weapon = GUN, dodges = true },
		{ name = "leaves the swing to the parry special", data = UNBLOCKABLE, parry = true, dodges = false },
	}

	for _, case in ipairs(reason_cases) do
		it(case.name, function()
			setup({
				stamina_fraction = case.stamina,
				attacker_position = case.attacker,
				weapon = case.weapon,
				parry_covers = case.parry,
			})
			local action = make_attack_action()
			local scratchpad = make_scratchpad(BOT)

			run_at(action, scratchpad, case.data, 9.0)
			run_at(action, scratchpad, case.data, 9.9)

			assert.equals(case.dodges, state.threat.dodge_t == 9.9)
		end)
	end

	it("takes the other side when the first escape is off the navmesh, and stays put when every escape is", function()
		setup({
			nav_blocked = function(to)
				return to.x > 0
			end,
		})
		local action = make_attack_action()
		local scratchpad = make_scratchpad(BOT)
		run_at(action, scratchpad, UNBLOCKABLE, 9.0)
		run_at(action, scratchpad, UNBLOCKABLE, 9.9)
		local dir = state.threat.escape_direction.stored
		assert.is_true(dir.x < -0.5 and dir.y < -0.5, "left-back diagonal after the right one is blocked")

		setup({
			nav_blocked = function()
				return true
			end,
		})
		action = make_attack_action()
		scratchpad = make_scratchpad(BOT)
		run_at(action, scratchpad, UNBLOCKABLE, 9.0)
		run_at(action, scratchpad, UNBLOCKABLE, 9.9)
		assert.equals(-math.huge, state.threat.expires)
	end)

	it("leaves human players alone", function()
		setup()
		local action = make_attack_action()
		local scratchpad = make_scratchpad(HUMAN)

		run_at(action, scratchpad, UNBLOCKABLE, 9.0)
		run_at(action, scratchpad, UNBLOCKABLE, 9.9)

		assert.equals(-math.huge, state.human_threat.expires)
	end)

	it("keeps vanilla's random-timed threat off the targeted bot only", function()
		setup()
		local action = make_attack_action()
		local scratchpad = make_scratchpad(BOT, { raise_vanilla_threat = true })

		run_at(action, scratchpad, BLOCKABLE, 9.0)
		assert.equals(-math.huge, state.threat.expires, "targeted bot keeps its own timing")
		assert.equals(9.5, state.other_threat.expires, "bystander bots still get vanilla's threat")

		state.enabled = false
		run_at(action, make_scratchpad(BOT, { raise_vanilla_threat = true }), BLOCKABLE, 9.1)
		assert.equals(9.6, state.threat.expires, "vanilla threat returns with the feature off")
	end)

	it("records each swing's hit time for the bot it targets until the swing ends", function()
		setup()
		state.enabled = false
		local action = make_attack_action()
		local scratchpad = make_scratchpad(BOT)
		local other_scratchpad = make_scratchpad(BOT, { attack_timing = 9.6 })
		local function run_other(t)
			action:run(OTHER_ATTACKER, { name = "renegade_berzerker" }, {}, other_scratchpad, BLOCKABLE, 0.016, t)
		end

		run_at(action, scratchpad, BLOCKABLE, 9.0)
		assert.same({ 10, ATTACKER }, { TimedDodge.next_incoming_hit_t(BOT, 9.0) })

		run_other(9.1)
		assert.same({ 9.6, OTHER_ATTACKER }, { TimedDodge.next_incoming_hit_t(BOT, 9.1) }, "earliest hit first")
		assert.same(
			{ 9.6, OTHER_ATTACKER },
			{ TimedDodge.next_incoming_hit_t(BOT, 9.7) },
			"a hit that just landed still counts"
		)

		action:leave(OTHER_ATTACKER, {}, {}, other_scratchpad)
		assert.same({ 10, ATTACKER }, { TimedDodge.next_incoming_hit_t(BOT, 9.7) }, "left attackers drop out")

		scratchpad.attack_timing = nil
		run_at(action, scratchpad, BLOCKABLE, 10.1)
		assert.is_nil(TimedDodge.next_incoming_hit_t(BOT, 10.1), "finished swings drop out")

		run_at(action, make_scratchpad(HUMAN), BLOCKABLE, 10.2)
		assert.is_nil(TimedDodge.next_incoming_hit_t(HUMAN, 10.2), "human targets are not tracked")

		state.tracking = false
		run_at(action, make_scratchpad(BOT), BLOCKABLE, 10.3)
		assert.is_nil(TimedDodge.next_incoming_hit_t(BOT, 10.3), "nothing is tracked with both features off")
	end)

	it("switches off vanilla's random dodge only while enabled", function()
		setup()
		local calls = 0
		local melee_action = {
			_update_dodge = function()
				calls = calls + 1
			end,
		}
		TimedDodge.install_bot_melee_hooks(melee_action)

		melee_action:_update_dodge(BOT, {}, ATTACKER, 1)
		state.enabled = false
		melee_action:_update_dodge(BOT, {}, ATTACKER, 2)

		assert.equals(1, calls)
	end)
end)

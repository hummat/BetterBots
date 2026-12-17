local SkillAdaptation = dofile("scripts/mods/BetterBots/skill_adaptation.lua")
local BotPerformance = dofile("scripts/mods/BetterBots/bot_performance.lua")
local CombatStats = dofile("scripts/mods/BetterBots/combat_stats.lua")
local SkillReport = dofile("scripts/mods/BetterBots/skill_report.lua")

-- Doubles carry only members of the real engine classes: HumanPlayer /
-- BotPlayer is_human_controlled / slot / profile / archetype_name /
-- unit_is_alive / player_unit (human_player.lua:56,80,127,135,188,
-- bot_player.lua:25); PlayerManager.local_player / players (player_manager.lua:
-- 420,490); PlayerUnitSpawnManager.owner (player_unit_spawn_manager.lua:304);
-- PlayerUnitAbilityExtension._equipped_abilities / can_use_ability
-- (player_unit_ability_extension.lua:628); PlayerHuskAbilityExtension, which a
-- client gets for every player unit it does not own, raises on can_use_ability
-- (player_husk_ability_extension.lua:256); profile.current_level / talents /
-- loadout / character_id / name (profile_utils.lua); MasterItems item.name; the
-- mission, difficulty and game mode managers as in skill_adaptation_spec.lua.
local HUMAN_UNIT = { name = "human_unit" }
local BOT_A_UNIT = { name = "bot_a_unit" }
local BOT_B_UNIT = { name = "bot_b_unit" }
local BREEDS = {
	renegade_executor = { tags = { elite = true } },
	chaos_poxwalker = { tags = { horde = true } },
}
local DEFAULTS = {
	behavior_profile = "balanced",
	bot_slot_2_profile = "psyker",
	skill_dashboard_keybind = {},
	enable_bot_performance_tracking = false,
}
-- Shape of bootstrap.lua record_versions(): MOD_VERSION, APPLICATION_SETTINGS.game_version
-- and content_revision (telemetry_settings.lua:60-62).
local VERSIONS = { betterbots_version = "2.0.0", game_version = "1.14.3", game_content_revision = "312345" }
local function versions()
	return VERSIONS
end

describe("bot_performance", function()
	local saved_managers
	local saved_script_unit
	local saved_localize
	local saved_blackboards
	local now
	local perf_enabled
	local host_singleplay
	local extensions
	local settings
	local human
	local bot_a
	local bot_b
	local logs

	local function make_player(unit, slot, archetype, profile, is_human)
		return {
			player_unit = unit,
			is_human_controlled = function()
				return is_human
			end,
			slot = function()
				return slot
			end,
			profile = function()
				return profile
			end,
			archetype_name = function()
				return archetype
			end,
			unit_is_alive = function()
				return true
			end,
		}
	end

	local function ability_extension(combat_name, grenade_name, ready)
		return {
			_equipped_abilities = {
				combat_ability = { name = combat_name },
				grenade_ability = { name = grenade_name },
			},
			can_use_ability = function(self, ability_type)
				return self._equipped_abilities[ability_type] ~= nil and ready[ability_type] == true
			end,
		}
	end

	local function husk_ability_extension(combat_name, grenade_name)
		return {
			_equipped_abilities = {
				combat_ability = { name = combat_name },
				grenade_ability = { name = grenade_name },
			},
			can_use_ability = function()
				error("not allowed to call on husk")
			end,
		}
	end

	local function run_ticks(n)
		for _ = 1, n do
			now = now + SkillAdaptation.TICK_S
			SkillAdaptation.update()
		end
	end

	local function stat(player, stat_name, ...)
		SkillAdaptation._on_stat(stat_name, player, ...)
	end

	local function bot_by_slot(bots, slot)
		for i = 1, #bots do
			if bots[i].slot == slot then
				return bots[i]
			end
		end

		return nil
	end

	before_each(function()
		saved_managers = _G.Managers
		saved_script_unit = _G.ScriptUnit
		saved_localize = rawget(_G, "Localize")
		saved_blackboards = rawget(_G, "BLACKBOARDS")
		rawset(_G, "BLACKBOARDS", {})
		now = 0
		perf_enabled = true
		host_singleplay = true
		logs = {}
		settings = {
			behavior_profile = "balanced",
			bot_slot_2_profile = "dauntless_banner",
			skill_dashboard_keybind = { "f5" },
			enable_bot_performance_tracking = true,
		}

		human = make_player(HUMAN_UNIT, 1, "veteran", { current_level = 30 }, true)
		bot_a = make_player(BOT_A_UNIT, 2, "zealot", {
			_bb_template = "zealot",
			current_level = 30,
			talents = { zealot_a = 1, zealot_b = 1, zealot_c = 1 },
			loadout = {
				slot_primary = { name = "content/items/weapons/player/melee/thunderhammer_2h_p1_m1" },
				slot_secondary = { name = "content/items/weapons/player/ranged/flamer_p1_m1" },
			},
		}, false)
		bot_b = make_player(BOT_B_UNIT, 3, "veteran", {
			character_id = "c1",
			name = "Rennick",
			current_level = 24,
			talents = { veteran_b = 1, veteran_a = 1 },
			loadout = {},
		}, false)
		local owners = { [HUMAN_UNIT] = human, [BOT_A_UNIT] = bot_a, [BOT_B_UNIT] = bot_b }
		extensions = {
			[BOT_A_UNIT] = ability_extension(
				"zealot_targeted_dash",
				"zealot_throwing_knives",
				{ combat_ability = true }
			),
			[BOT_B_UNIT] = ability_extension("veteran_combat_ability_stance", "veteran_frag_grenade", {}),
		}

		_G.Managers = {
			player = {
				local_player = function()
					return human
				end,
				players = function()
					return { human, bot_a, bot_b }
				end,
			},
			state = {
				player_unit_spawn = {
					owner = function(_, unit)
						return owners[unit]
					end,
				},
				game_mode = {
					game_mode_name = function()
						return "coop_complete_objective"
					end,
				},
				mission = {
					mission_name = function()
						return "dm_forge"
					end,
					mission = function()
						return { mission_name = "loc_mission_name_dm_forge" }
					end,
				},
				difficulty = {
					get_challenge = function()
						return 4
					end,
					get_resistance = function()
						return 3
					end,
				},
				circumstance = {
					circumstance_name = function()
						return "default"
					end,
				},
			},
		}
		_G.ScriptUnit = {
			has_extension = function(unit, system_name)
				if system_name == "ability_system" then
					return extensions[unit]
				end
				if unit == HUMAN_UNIT and system_name == "health_system" then
					return {
						max_health = function()
							return 200
						end,
					}
				end

				return nil
			end,
		}
		rawset(_G, "Localize", function(key)
			return key
		end)

		local debug_log = function(key, t, message, interval, level)
			logs[#logs + 1] = { key = key, t = t, message = message, interval = interval, level = level }
		end
		local debug_enabled = function()
			return true
		end
		local fixed_time = function()
			return now
		end
		CombatStats.init({ breeds = BREEDS })
		BotPerformance.init({
			mod = {
				get = function(_, setting_id)
					return settings[setting_id]
				end,
			},
			debug_log = debug_log,
			debug_enabled = debug_enabled,
			unit_label = function(unit)
				return unit.name
			end,
			fixed_time = fixed_time,
			is_enabled = function()
				return perf_enabled
			end,
			counter_names = CombatStats.COUNTERS,
			defaults = DEFAULTS,
			resolve_preset = function()
				return "balanced"
			end,
			autopilot_active = function()
				return true
			end,
			versions = versions,
		})
		SkillAdaptation.init({
			mod = {},
			debug_log = debug_log,
			debug_enabled = debug_enabled,
			fixed_time = fixed_time,
			skill_mode = function()
				return "off"
			end,
			is_tracking_enabled = function()
				return true
			end,
			is_host_singleplay = function()
				return host_singleplay
			end,
			bot_performance = BotPerformance,
			versions = versions,
			combat_stats = CombatStats,
			os = {
				time = function()
					return 1733312345
				end,
			},
		})
	end)

	after_each(function()
		SkillAdaptation.end_mission()
		_G.Managers = saved_managers
		_G.ScriptUnit = saved_script_unit
		rawset(_G, "Localize", saved_localize)
		rawset(_G, "BLACKBOARDS", saved_blackboards)
	end)

	it("records each bot's build, counters and ability use apart from the player's", function()
		-- The engine equips abilities a few frames after the unit spawns (2026-12-11
		-- Solo Play log: every bot was named with combat nil, blitz nil).
		local equipped = extensions[BOT_A_UNIT]._equipped_abilities
		extensions[BOT_A_UNIT]._equipped_abilities = {}
		SkillAdaptation.start_mission()
		run_ticks(1)
		extensions[BOT_A_UNIT]._equipped_abilities = equipped

		stat(bot_a, "hook_kill", { target_breed_name = "renegade_executor" })
		stat(human, "hook_kill", { target_breed_name = "chaos_poxwalker" })
		stat(human, "hook_damage_taken", 10, "melee")
		stat(bot_a, "hook_damage_dealt", { damage_dealt = 150.4 })
		stat(bot_a, "hook_damage_taken", 20, "melee")
		stat(bot_a, "bb_hit_taken", 12, "ranged")
		BotPerformance.count(BOT_A_UNIT, "timed_dodges")
		BotPerformance.count(BOT_A_UNIT, "timed_dodges_evaded")
		BotPerformance.count(HUMAN_UNIT, "timed_dodges")
		BotPerformance.record_queued(BOT_A_UNIT, "combat", "zealot_dash_ally_aid")
		BotPerformance.record_queued(BOT_A_UNIT, "grenade", "zealot_knife_priority")
		BotPerformance.record_consumed(bot_a, "combat")
		-- Inside the dash's window: two more bot kills, the player takes 30.
		stat(bot_a, "hook_kill", { target_breed_name = "chaos_poxwalker" })
		stat(bot_a, "hook_kill", { target_breed_name = "chaos_poxwalker" })
		stat(human, "hook_damage_taken", 30, "ranged")
		run_ticks(11)

		-- A second charge with no new queue, a knife queue that never throws, and a
		-- spent charge BetterBots did not queue.
		BotPerformance.record_consumed(bot_a, "combat")
		BotPerformance.record_queued(BOT_A_UNIT, "grenade", "zealot_knife_priority")
		BotPerformance.record_consumed(bot_b, "combat")
		run_ticks(23)

		local record = SkillAdaptation.end_mission()
		assert.equals(1, record.kills, "the player's record keeps only the player's kills")
		assert.equals(4, record.team_kills)

		local performance = record.bot_performance
		assert.equals(2, #performance.bots, "one entry per bot, none for the player")
		assert.equals("balanced", performance.preset)
		assert.is_true(performance.autopilot)
		assert.same(
			{ bot_slot_2_profile = "dauntless_banner", enable_bot_performance_tracking = true },
			performance.settings,
			"only changed scalar settings"
		)

		local a = bot_by_slot(performance.bots, 2)
		assert.equals("zealot", a.template)
		assert.equals("betterbots", a.source)
		assert.equals("zealot", a.archetype)
		assert.equals(30, a.level)
		assert.equals(3, a.talents)
		assert.is_nil(a.talent_names, "a template names its talents")
		assert.equals("thunderhammer_2h_p1_m1", a.weapon_primary)
		assert.equals("flamer_p1_m1", a.weapon_secondary)
		assert.equals(3, a.kills)
		assert.equals(1, a.kills_elite)
		assert.equals(150, a.damage_dealt)
		assert.equals(20, a.damage_taken_melee)
		assert.equals(1, a.hits_taken_ranged)
		assert.equals(12, a.toughness_damage_taken_ranged)
		assert.equals(1, a.timed_dodges)
		assert.equals(1, a.timed_dodges_evaded)
		assert.equals(0, a.timed_blocks)

		assert.equals("zealot_targeted_dash", a.combat.name)
		assert.equals(1, a.combat.queued)
		assert.equals(2, a.combat.consumed)
		assert.equals(34, a.combat.ready_s, "ready on every tick after the first")
		assert.same({
			queued = 1,
			consumed = 2,
			after = { n = 2, kills = 2, damage_dealt = 0, damage_taken = 0, team_kills = 2, team_damage_taken = 30 },
		}, a.combat.rules.zealot_dash_ally_aid, "the pending rule takes both charges and their windows")

		assert.equals("zealot_throwing_knives", a.grenade.name)
		assert.equals(2, a.grenade.queued)
		assert.equals(0, a.grenade.consumed, "a stalled blitz shows as queued, never spent")
		assert.equals(0, a.grenade.ready_s)

		local b = bot_by_slot(performance.bots, 3)
		assert.equals("character", b.source)
		assert.is_nil(b.template)
		assert.same({ "veteran_a", "veteran_b" }, b.talent_names, "player characters keep their talent names")
		assert.equals(0, b.kills)
		assert.equals(0, b.damage_taken, "the player's damage stays out of bot counters")
		assert.is_nil(record.timed_dodges, "bot-only counters stay out of the player's record")
		assert.equals(1, b.combat.rules.none.consumed)
		assert.equals(0, b.combat.rules.none.queued)

		local identity
		for i = 1, #logs do
			if logs[i].key == "bot_performance:bot:bot_a_unit" then
				identity = logs[i]
			end
		end
		assert.is_truthy(
			identity.message:find(
				"bot2: zealot (zealot level 30, 3 talents, combat zealot_targeted_dash, blitz zealot_throwing_knives",
				1,
				true
			),
			identity.message
		)
	end)

	it("counts confirmed Smite casts as spent and leaves its ready time out", function()
		-- Smite spends no charge (max_charges = 0, psyker_abilities.lua:100), so
		-- charge_tracker.lua never saw it (2026-12-12 log: spent 0 of 27 queued,
		-- ready 1466 s of a 1467 s mission).
		local psyker =
			ability_extension("psyker_shout", "psyker_smite", { combat_ability = true, grenade_ability = true })
		psyker._equipped_abilities.grenade_ability.max_charges = 0
		extensions[BOT_B_UNIT] = psyker
		SkillAdaptation.start_mission()
		run_ticks(1)

		BotPerformance.record_queued(BOT_B_UNIT, "grenade", "grenade_smite_priority_target")
		BotPerformance.record_cast(BOT_B_UNIT, "grenade")
		BotPerformance.record_queued(BOT_A_UNIT, "grenade", "zealot_knife_priority")
		BotPerformance.record_cast(BOT_A_UNIT, "grenade")
		run_ticks(34) -- skill_adaptation.lua MIN_RECORD_S = 30

		local performance = SkillAdaptation.end_mission().bot_performance
		local b = bot_by_slot(performance.bots, 3)
		assert.equals(1, b.grenade.consumed)
		assert.equals(1, b.grenade.rules.grenade_smite_priority_target.consumed)
		assert.is_nil(b.grenade.ready_s, "a free blitz is always ready")
		assert.equals(34, b.combat.ready_s)
		local a = bot_by_slot(performance.bots, 2)
		assert.equals(0, a.grenade.consumed, "a charged blitz counts through its charge alone")

		local record_log
		for i = 1, #logs do
			if logs[i].key == "bot_performance:record:3" then
				record_log = logs[i].message
			end
		end
		assert.is_truthy(record_log:find("blitz psyker_smite spent 1 of 1 queued (ready n/a)", 1, true), record_log)
	end)

	-- In a Fatshark-hosted mission the server runs vanilla bots and this client
	-- holds husk extensions for them (2026-12-11 public match: DMF update error
	-- every second from can_use_ability).
	for _, case in ipairs({
		{ name = "with the setting off", enabled = false, host_singleplay = true, player_record = true },
		{ name = "in a mission the client does not host", enabled = true, host_singleplay = false },
	}) do
		it("adds nothing and reads no bot ability " .. case.name, function()
			perf_enabled = case.enabled
			host_singleplay = case.host_singleplay
			extensions[BOT_A_UNIT] = husk_ability_extension("zealot_targeted_dash", "zealot_throwing_knives")
			extensions[BOT_B_UNIT] = husk_ability_extension("veteran_combat_ability_stance", "veteran_frag_grenade")

			SkillAdaptation.start_mission()
			run_ticks(1)
			stat(bot_a, "hook_kill", { target_breed_name = "renegade_executor" })
			BotPerformance.record_queued(BOT_A_UNIT, "combat", "zealot_dash_ally_aid")
			BotPerformance.record_consumed(bot_a, "combat")
			BotPerformance.record_blocked(BOT_A_UNIT, "combat", "zealot_dash_block_no_target")
			run_ticks(34)

			assert.is_nil(BotPerformance.counters_for(bot_a))
			local record = SkillAdaptation.end_mission()
			if case.player_record then
				assert.is_not_nil(record, "the player's record still saves")
				assert.is_nil(record.bot_performance)
			else
				assert.is_nil(record, "a mission the client does not host saves no record")
			end
		end)
	end

	it("keeps the record size independent of mission length", function()
		local rules = { "rule_a", "rule_b", "rule_c", "rule_d" }
		local function mission(rounds)
			SkillAdaptation.start_mission()
			run_ticks(1)
			for i = 1, rounds do
				local rule = rules[i % #rules + 1]
				for _, entry in ipairs({ { bot_a, BOT_A_UNIT }, { bot_b, BOT_B_UNIT } }) do
					local player, unit = entry[1], entry[2]
					stat(player, "hook_kill", { target_breed_name = "chaos_poxwalker" })
					stat(player, "hook_damage_dealt", { damage_dealt = 123.456 })
					stat(player, "hook_damage_taken", 7.25, "melee")
					stat(player, "hook_sweep_finished", 2, 0, 1, true, false)
					BotPerformance.record_queued(unit, "combat", rule)
					BotPerformance.record_consumed(player, "combat")
					BotPerformance.record_queued(unit, "grenade", rule)
					BotPerformance.record_consumed(player, "grenade")
					BotPerformance.record_blocked(unit, "combat", rule .. "_block")
					BotPerformance.record_blocked(unit, "grenade", rule .. "_block")
				end
				run_ticks(1)
			end
			run_ticks(30)

			return SkillReport.encode(SkillAdaptation.end_mission().bot_performance)
		end

		local short = mission(4)
		local long = mission(1000)

		-- The history keeps 500 records: with three bots that bounds bot data near 4.5 MB.
		assert.is_true(#long < 3000 * 2, "two bots encode to " .. #long .. " bytes")
		-- 250 times the events adds digits only (a per-event list would grow 250-fold).
		assert.is_true(#long < #short * 1.2, "grows only by digits: " .. #short .. " -> " .. #long)
	end)

	it("stamps the BetterBots and game versions on the mission record and its bot table", function()
		SkillAdaptation.start_mission()
		run_ticks(34)

		local record = SkillAdaptation.end_mission()
		for _, stamped in ipairs({ record, record.bot_performance }) do
			assert.equals("2.0.0", stamped.betterbots_version)
			assert.equals("1.14.3", stamped.game_version)
			assert.equals("312345", stamped.game_content_revision)
		end
		assert.equals(4, record.bot_performance.v)

		local start_log
		for i = 1, #logs do
			if logs[i].key == "bot_performance:start" then
				start_log = logs[i].message
			end
		end
		assert.is_truthy(start_log:find("BetterBots 2.0.0, game 1.14.3 (content 312345)", 1, true), start_log)
	end)

	it("counts block episodes and held seconds per rule and slot", function()
		SkillAdaptation.start_mission()
		run_ticks(1)

		-- The combat fallback re-decides every frame: one continuous 2 s hold is one episode.
		local start = now
		for step = 0, 20 do
			now = start + step * 0.1
			BotPerformance.record_blocked(BOT_A_UNIT, "combat", "zealot_dash_block_no_target")
		end
		-- A 3 s gap ends the episode; the next hold of the same rule is a second one.
		now = start + 5
		BotPerformance.record_blocked(BOT_A_UNIT, "combat", "zealot_dash_block_no_target")
		BotPerformance.record_blocked(BOT_A_UNIT, "grenade", "zealot_knife_block_low_value")
		BotPerformance.record_blocked(BOT_A_UNIT, "combat", nil)
		run_ticks(34)

		local a = bot_by_slot(SkillAdaptation.end_mission().bot_performance.bots, 2)
		assert.same({ n = 2, s = 2 }, a.combat.decision_blocks.zealot_dash_block_no_target)
		assert.same({ n = 1, s = 0 }, a.combat.decision_blocks.none, "a hold without a rule counts under none")
		assert.same({ n = 1, s = 0 }, a.grenade.decision_blocks.zealot_knife_block_low_value)
		assert.is_nil(a.combat.decision_blocks.zealot_knife_block_low_value, "slots keep separate blocks")
		assert.equals(0, a.combat.queued, "a block is not a queue")

		local blocks_log
		for i = 1, #logs do
			if logs[i].key == "bot_performance:record:2:blocks" then
				blocks_log = logs[i].message
			end
		end
		local expected = "combat none 1/0 s, zealot_dash_block_no_target 2/2 s; "
			.. "blitz zealot_knife_block_low_value 1/0 s"
		assert.is_truthy(blocks_log:find(expected, 1, true), blocks_log)
	end)

	it("caps distinct block rules per slot and counts the rest under other", function()
		SkillAdaptation.start_mission()
		run_ticks(1)

		-- 2 s apart, so every call is a new episode.
		local cap = BotPerformance.MAX_BLOCK_RULES
		for i = 1, cap + 10 do
			now = now + 2
			BotPerformance.record_blocked(BOT_A_UNIT, "combat", "rule_" .. i)
		end
		now = now + 2
		BotPerformance.record_blocked(BOT_A_UNIT, "combat", "rule_1")
		run_ticks(34)

		local blocks = bot_by_slot(SkillAdaptation.end_mission().bot_performance.bots, 2).combat.decision_blocks
		local keys = 0
		for _ in pairs(blocks) do
			keys = keys + 1
		end
		assert.equals(cap, keys)
		assert.equals(11, blocks.other.n, "rules past the cap share one entry")
		assert.same({ n = 2, s = 0 }, blocks.rule_1, "a rule seen before the cap keeps its own entry")
		assert.is_nil(blocks["rule_" .. cap])
	end)
end)

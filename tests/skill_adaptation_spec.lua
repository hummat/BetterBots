local test_helper = require("tests.test_helper")
local SkillAdaptation = dofile("scripts/mods/BetterBots/skill_adaptation.lua")
local CombatStats = dofile("scripts/mods/BetterBots/combat_stats.lua")

-- Doubles carry only members of the real engine classes:
-- PlayerManager.local_player (player_manager.lua:490); HumanPlayer.profile /
-- archetype_name / unit_is_alive / player_unit (human_player.lua:127,135,188);
-- profile.current_level (profile_utils.lua:89); PlayerUnitHealthExtension.max_health
-- (player_unit_health_extension.lua:181); StatsManager.record_private
-- (stats_manager.lua:1033); GameModeManager.game_mode_name (game_mode_manager.lua:177);
-- MissionManager.mission_name / mission (mission_manager.lua:61-67) and the template's
-- mission_name loc key; DifficultyManager.get_challenge / get_resistance
-- (difficulty_manager.lua:68-74); CircumstanceManager.circumstance_name
-- (circumstance_manager.lua:25); GameMode*._gamemode_complete
-- (game_mode_coop_complete_objective.lua:153); breed.tags
-- (renegade_executor_breed.lua:63-64, chaos_hound_breed.lua:66, chaos_spawn_breed.lua:68);
-- _attack_table.target_breed_name / damage_dealt / target_blackboard (attack.lua:834,847,848);
-- record_private arguments of hook_ranged_attack_concluded (action_shoot.lua:1179),
-- hook_sweep_finished (action_sweep.lua:963), hook_dodged_attack (dodge.lua:224,
-- hit_scan.lua:193), hook_blocked_damage (attack.lua:881), hook_toughness_broken
-- (player_unit_toughness_extension.lua:498), hook_damage_taken (attack.lua:897);
-- attack types (attack_settings.lua:20), dodge types (dodge_settings.lua:5);
-- MinionSpawnManager.spawn_minion / replacement_breed (minion_spawn_manager.lua:36,121);
-- the BLACKBOARDS global (global_tables.lua:5, filled by blackboard_extension.lua:10);
-- PlayerUnitToughnessExtension.add_damage / _unit (player_unit_toughness_extension.lua:
-- 363-405), PlayerCharacterStateDodging.on_enter (player_character_state_dodging.lua:178),
-- PlayerUnitSpawnManager.owner (player_unit_spawn_manager.lua:304) and
-- PlayerUnitDataExtension.read_component("character_state").state_name
-- (player_unit_status.lua:94-98).
local HUMAN_UNIT = { name = "human_unit" }
local MAX_HEALTH = 200
local BREEDS = {
	renegade_executor = { tags = { elite = true } },
	chaos_hound = { tags = { special = true } },
	chaos_spawn = { tags = { monster = true } },
	chaos_poxwalker = { tags = { horde = true } },
}
-- PlayerUnitStatus.is_disabled (player_unit_status.lua:94-100), two of its DISABLED_STATES.
local PLAYER_UNIT_STATUS = {
	is_disabled = function(character_state_component)
		local disabled = ({ knocked_down = true, netted = true })[character_state_component.state_name]
		return disabled, disabled
	end,
}

describe("skill_adaptation", function()
	local saved_managers
	local saved_script_unit
	local saved_localize
	local saved_blackboards
	local now
	local mode
	local tracking_enabled
	local host_singleplay
	local level
	local game_mode_name
	local human
	local bot
	local logs

	local function make_player(unit, level_getter, archetype)
		return {
			player_unit = unit,
			profile = function()
				return { current_level = level_getter() }
			end,
			archetype_name = function()
				return archetype
			end,
			unit_is_alive = function()
				return true
			end,
		}
	end

	local function deps(extra)
		local result = {
			mod = {},
			debug_log = function(key, t, message, interval, log_level)
				logs[#logs + 1] = { key = key, t = t, message = message, interval = interval, level = log_level }
			end,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return now
			end,
			skill_mode = function()
				return mode
			end,
			is_tracking_enabled = function()
				return tracking_enabled
			end,
			is_host_singleplay = function()
				return host_singleplay
			end,
			combat_stats = CombatStats,
			os = {
				time = function()
					return 1733312345
				end,
			},
		}
		for key, value in pairs(extra or {}) do
			result[key] = value
		end

		return result
	end

	local function init(extra)
		CombatStats.init({ breeds = BREEDS, player_unit_status = PLAYER_UNIT_STATUS })
		SkillAdaptation.init(deps(extra))
	end

	-- Advances fixed time one tick per step; `each` may record stats before the tick.
	-- Returns how many ticks asked the caller to re-patch BotSettings.
	local function run_ticks(n, each)
		local reapplies = 0
		for i = 1, n do
			now = now + SkillAdaptation.TICK_S
			if each then
				each(i)
			end
			if SkillAdaptation.update() then
				reapplies = reapplies + 1
			end
		end

		return reapplies
	end

	local function bad_second()
		SkillAdaptation._on_stat("hook_damage_taken", human, 10)
		SkillAdaptation._on_stat("hook_kill", bot)
	end

	local function find_log(key)
		for i = 1, #logs do
			if logs[i].key == key then
				return logs[i]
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
		mode = "match"
		tracking_enabled = false
		host_singleplay = true
		level = 15
		game_mode_name = "coop_complete_objective"
		logs = {}
		human = make_player(HUMAN_UNIT, function()
			return level
		end, "veteran")
		bot = make_player({ name = "bot_unit" }, function()
			return 30
		end, "zealot")
		_G.Managers = {
			player = {
				local_player = function(_, local_player_id)
					assert.equals(1, local_player_id)
					return human
				end,
			},
			state = {
				game_mode = {
					game_mode_name = function()
						return game_mode_name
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
				if unit == HUMAN_UNIT and system_name == "health_system" then
					return {
						max_health = function()
							return MAX_HEALTH
						end,
					}
				end

				return nil
			end,
		}
		rawset(_G, "Localize", function(key)
			return key == "loc_mission_name_dm_forge" and "Ascension Riser 31" or key
		end)
		init()
	end)

	after_each(function()
		SkillAdaptation.end_mission()
		_G.Managers = saved_managers
		_G.ScriptUnit = saved_script_unit
		rawset(_G, "Localize", saved_localize)
		rawset(_G, "BLACKBOARDS", saved_blackboards)
	end)

	describe("prior", function()
		it("maps level to [0, 1] over 30 levels", function()
			assert.is_near(1 / 30, SkillAdaptation.prior_for_level(1), 1e-9)
			assert.is_near(0.5, SkillAdaptation.prior_for_level(15), 1e-9)
			assert.equals(1, SkillAdaptation.prior_for_level(30))
			assert.equals(1, SkillAdaptation.prior_for_level(45))
			assert.is_nil(SkillAdaptation.prior_for_level(nil))
		end)
	end)

	describe("performance", function()
		it("scores par damage, no downs and an even kill share as zero", function()
			assert.is_near(0, SkillAdaptation.performance(0.5, 0, 0.25), 1e-9)
		end)

		it("caps the no-damage bonus so quiet stretches do not max the score", function()
			assert.is_near(0.2, SkillAdaptation.performance(0, 0, nil), 1e-9)
		end)

		it("reaches -1 for heavy damage, a fresh knockdown and no kills", function()
			assert.is_near(-1, SkillAdaptation.performance(3, 1, 0), 1e-9)
		end)

		it("rewards a high kill share and stays within [-1, 1]", function()
			assert.is_true(SkillAdaptation.performance(0.5, 0, 0.5) > 0)
			assert.is_true(SkillAdaptation.performance(0, 0, 1) <= 1)
			assert.is_true(SkillAdaptation.performance(100, 50, 0) >= -1)
		end)
	end)

	describe("smoothing and bounds", function()
		it("keeps the score target within prior +/- 0.35 and [0, 1]", function()
			assert.is_near(0.15, SkillAdaptation.score_target(0.5, -1), 1e-9)
			assert.is_near(0.85, SkillAdaptation.score_target(0.5, 1), 1e-9)
			assert.equals(1, SkillAdaptation.score_target(0.9, 1))
			assert.equals(0, SkillAdaptation.score_target(0.1, -1))
		end)

		it("moves 1 - 1/e of the way to the target over one time constant", function()
			assert.is_near(1 - math.exp(-1), SkillAdaptation.smooth(0, 1, 60, 60), 1e-9)
			assert.is_true(SkillAdaptation.smooth(0.5, 0.2, 1000, 60) >= 0.2)
		end)
	end)

	describe("factor", function()
		it("is 1 when off", function()
			assert.equals(1, SkillAdaptation.factor(0, "off"))
			assert.equals(1, SkillAdaptation.factor(1, "off"))
		end)

		it("slows bots for a struggling player in match mode", function()
			assert.is_near(1.5, SkillAdaptation.factor(0, "match"), 1e-9)
			assert.is_near(0.75, SkillAdaptation.factor(1, "match"), 1e-9)
		end)

		it("inverts the direction in compensate mode", function()
			assert.is_near(0.75, SkillAdaptation.factor(0, "compensate"), 1e-9)
			assert.is_near(1.5, SkillAdaptation.factor(1, "compensate"), 1e-9)
			assert.is_near(SkillAdaptation.factor(0.5, "match"), SkillAdaptation.factor(0.5, "compensate"), 1e-9)
		end)
	end)

	describe("adaptation", function()
		it("does nothing when the mode and tracking are both off", function()
			mode = "off"
			SkillAdaptation.start_mission()

			local reapplies = run_ticks(120, bad_second)

			assert.equals(0, reapplies)
			assert.equals(1, SkillAdaptation.reaction_factor())
			assert.is_nil(SkillAdaptation.live_status())
			assert.equals(0, #logs)
			assert.is_nil(SkillAdaptation.end_mission())
		end)

		it("applies the level prior at mission start", function()
			SkillAdaptation.start_mission()

			assert.is_near(SkillAdaptation.factor(0.5, "match"), SkillAdaptation.reaction_factor(), 1e-9)
			assert.equals(0, run_ticks(1))
		end)

		it("returns 1 until the local player profile resolves, then asks for a re-patch", function()
			local resolved = false
			_G.Managers.player.local_player = function()
				return resolved and human or nil
			end
			SkillAdaptation.start_mission()

			assert.equals(1, SkillAdaptation.reaction_factor())
			assert.equals(0, run_ticks(3))

			resolved = true
			assert.equals(1, run_ticks(1))
			assert.is_near(SkillAdaptation.factor(0.5, "match"), SkillAdaptation.reaction_factor(), 1e-9)
		end)

		it("does not re-patch for one short bad fight", function()
			SkillAdaptation.start_mission()
			run_ticks(1)

			local reapplies = run_ticks(10, function(i)
				bad_second()
				if i == 1 then
					SkillAdaptation._on_stat("hook_knocked_down", human)
				end
			end)

			assert.equals(0, reapplies)
			assert.is_near(SkillAdaptation.factor(0.5, "match"), SkillAdaptation.reaction_factor(), 1e-9)
		end)

		it("slows bots after sustained damage and knockdowns in match mode, bounded by the prior", function()
			SkillAdaptation.start_mission()
			run_ticks(1)

			local reapplies = run_ticks(180, function(i)
				bad_second()
				if i % 60 == 1 then
					SkillAdaptation._on_stat("hook_knocked_down", human)
				end
			end)

			assert.is_true(reapplies > 0)
			assert.is_true(SkillAdaptation.reaction_factor() > SkillAdaptation.factor(0.5, "match") + 0.05)
			assert.is_true(SkillAdaptation.reaction_factor() <= SkillAdaptation.factor(0.15, "match") + 1e-9)

			local apply = find_log("skill_adaptation:match")
			assert.equals("info", apply.level)
			assert.is_truthy(apply.message:find("skill adaptation match: score ", 1, true))
		end)

		it("sharpens bots for the same struggle in compensate mode", function()
			mode = "compensate"
			SkillAdaptation.start_mission()
			run_ticks(1)

			run_ticks(180, bad_second)

			assert.is_true(SkillAdaptation.reaction_factor() < SkillAdaptation.factor(0.5, "compensate") - 0.05)
		end)

		it("ignores damage and downs of other players", function()
			SkillAdaptation.start_mission()
			run_ticks(1)

			local reapplies = run_ticks(180, function()
				SkillAdaptation._on_stat("hook_damage_taken", bot, 50)
				SkillAdaptation._on_stat("hook_knocked_down", bot)
				SkillAdaptation._on_stat("hook_kill", human)
				SkillAdaptation._on_stat("hook_kill", bot)
			end)

			assert.is_true(reapplies > 0)
			assert.is_true(SkillAdaptation.reaction_factor() < SkillAdaptation.factor(0.5, "match"))
		end)

		it("resets to factor 1 when the mission ends", function()
			SkillAdaptation.start_mission()
			run_ticks(1)
			SkillAdaptation.end_mission()

			assert.equals(1, SkillAdaptation.reaction_factor())
			assert.is_false(SkillAdaptation.update())
		end)
	end)

	describe("tracking", function()
		it("tracks with the mode off while keeping the factor at 1", function()
			mode = "off"
			tracking_enabled = true
			SkillAdaptation.start_mission()

			local reapplies = run_ticks(120, bad_second)

			assert.equals(0, reapplies)
			assert.equals(1, SkillAdaptation.reaction_factor())
			assert.is_nil(find_log("skill_adaptation:off"))
			assert.is_not_nil(find_log("skill_tracking:start"))

			local status = SkillAdaptation.live_status()
			assert.equals("off", status.mode)
			assert.equals(1, status.factor)
			assert.is_true(status.score < 0.5)
			assert.equals(1200, status.damage_taken)
			assert.equals(120, status.elapsed_s)

			local record = SkillAdaptation.end_mission()
			assert.equals("off", record.mode)
			assert.equals(1, record.factor_mean)
			assert.is_true(record.score_end < record.score_start)
		end)

		it("skips the hub and other non-mission game modes", function()
			tracking_enabled = true
			game_mode_name = "hub"
			SkillAdaptation.start_mission()

			assert.equals(0, run_ticks(60, bad_second))
			assert.equals(1, SkillAdaptation.reaction_factor())
			assert.is_nil(SkillAdaptation.live_status())
			assert.is_nil(SkillAdaptation.end_mission())

			local skip = find_log("skill_tracking:skip:hub")
			assert.equals("info", skip.level)
			assert.is_nil(find_log("skill_tracking:start"))
		end)

		it("skips a mission the client does not host", function()
			-- Public match records held kills 0, damage 0 and result unknown.
			tracking_enabled = true
			host_singleplay = false
			SkillAdaptation.start_mission()

			assert.equals(0, run_ticks(60, bad_second))
			assert.equals(1, SkillAdaptation.reaction_factor())
			assert.is_nil(SkillAdaptation.end_mission())
			assert.equals("info", find_log("skill_tracking:skip:not_host").level)
		end)

		it("skips training grounds even when adaptation is on", function()
			game_mode_name = "training_grounds"
			SkillAdaptation.start_mission()

			assert.equals(0, run_ticks(10, bad_second))
			assert.equals(1, SkillAdaptation.reaction_factor())
			assert.is_not_nil(find_log("skill_tracking:skip:training_grounds"))
		end)

		it("produces no record for less than 30 s of tracked time", function()
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(20)

			assert.is_nil(SkillAdaptation.end_mission())
		end)

		it("builds a schema v1 record with mission context and downsampled samples", function()
			mode = "off"
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(1800, function(i)
				if i % 10 == 0 then
					bad_second()
				end
			end)

			local record = SkillAdaptation.end_mission()

			assert.equals(1, record.v)
			assert.equals(1733312345, record.ended_at)
			assert.equals("dm_forge", record.mission)
			assert.equals("Ascension Riser 31", record.mission_label)
			assert.equals(4, record.challenge)
			assert.equals(3, record.resistance)
			assert.equals("default", record.circumstance)
			assert.equals("unknown", record.result)
			assert.equals(1800, record.duration_s)
			assert.equals("veteran", record.archetype)
			assert.equals(15, record.level)
			assert.is_near(0.5, record.prior, 1e-9)
			assert.is_near(0.5, record.score_start, 1e-9)
			assert.is_true(record.score_min <= record.score_mean and record.score_mean <= record.score_max)
			assert.is_true(record.score_min <= record.score_end and record.score_end <= record.score_max)
			assert.equals("number", type(record.perf_mean))
			assert.equals(1800, record.damage_taken)
			assert.equals(180, record.team_kills)
			assert.equals(0, record.kills)
			assert.equals(0, record.kill_share)
			assert.equals(0, record.revives)
			assert.equals(0, record.damage_dealt)

			local samples = record.samples
			assert.is_true(#samples <= SkillAdaptation.MAX_SAMPLES)
			assert.is_true(#samples >= SkillAdaptation.MAX_SAMPLES / 2)
			assert.same({ 0, 0.5 }, samples[1])
			assert.equals(1800, samples[#samples][1])
			for i = 2, #samples do
				assert.is_true(samples[i][1] > samples[i - 1][1])
			end

			local summary = find_log("skill_tracking:record")
			assert.equals("info", summary.level)
			assert.is_truthy(summary.message:find("dm_forge 4 unknown, 1800s", 1, true))
		end)

		it("leaves kill share nil below three team kills", function()
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(1)
			run_ticks(40, function(i)
				if i <= 2 then
					SkillAdaptation._on_stat("hook_kill", human)
				end
			end)

			local record = SkillAdaptation.end_mission()

			assert.equals(2, record.kills)
			assert.is_nil(record.kill_share)
		end)

		it("splits the player's kills into monster, special and elite", function()
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(1)
			run_ticks(40, function(i)
				if i == 1 then
					SkillAdaptation._on_stat("hook_kill", human, { target_breed_name = "renegade_executor" })
					SkillAdaptation._on_stat("hook_kill", human, { target_breed_name = "renegade_executor" })
					SkillAdaptation._on_stat("hook_kill", human, { target_breed_name = "chaos_hound" })
					SkillAdaptation._on_stat("hook_kill", human, { target_breed_name = "chaos_spawn" })
					SkillAdaptation._on_stat("hook_kill", human, { target_breed_name = "chaos_poxwalker" })
					SkillAdaptation._on_stat("hook_kill", bot, { target_breed_name = "chaos_spawn" })
				end
			end)

			local record = SkillAdaptation.end_mission()

			assert.equals(5, record.kills)
			assert.equals(2, record.kills_elite)
			assert.equals(1, record.kills_special)
			assert.equals(1, record.kills_monster)
			assert.equals(6, record.team_kills)
			assert.is_near(5 / 6, record.kill_share, 1e-9)
		end)

		it("counts the player's deaths, knockdowns, revives and damage dealt", function()
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(1)
			run_ticks(40, function(i)
				if i == 1 then
					SkillAdaptation._on_stat("hook_knocked_down", human)
					SkillAdaptation._on_stat("hook_death", human)
					SkillAdaptation._on_stat("hook_assist_ally", human, 2, "revive")
					SkillAdaptation._on_stat("hook_rescue_ally", human, 3)
					SkillAdaptation._on_stat("hook_damage_dealt", human, { damage_dealt = 120 })
					SkillAdaptation._on_stat("hook_damage_dealt", human, { damage_dealt = 30.5 })
					SkillAdaptation._on_stat("hook_assist_ally", bot, 1, "revive")
					SkillAdaptation._on_stat("hook_death", bot)
					SkillAdaptation._on_stat("hook_damage_dealt", bot, { damage_dealt = 999 })
				end
			end)

			local record = SkillAdaptation.end_mission()

			assert.equals(1, record.knockdowns)
			assert.equals(1, record.deaths)
			assert.equals(2, record.revives)
			assert.is_near(150.5, record.damage_dealt, 1e-9)
		end)

		it("derives aim and melee rates from the player's shots and swings, nil below 10 samples", function()
			local stat = SkillAdaptation._on_stat
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(1)
			run_ticks(40, function(i)
				if i == 1 then
					-- hit_minion, hit_weakspot, killing_blow, last_round_in_clip
					for shot = 1, 9 do
						stat("hook_ranged_attack_concluded", human, true, shot <= 3, shot == 1, false)
					end
					-- num_hit_enemies, num_killed_enemies, combo_count, hit_weakspot, is_heavy
					for swing = 1, 12 do
						local hits = swing <= 10 and 2 or 0
						stat("hook_sweep_finished", human, hits, 0, swing, swing <= 4, swing == 12)
					end
					stat("hook_ranged_attack_concluded", bot, true, true, true, false)
					stat("hook_sweep_finished", bot, 3, 1, 1, true, true)
				end
			end)

			local status = SkillAdaptation.live_status()
			assert.equals(9, status.shots)
			assert.equals(9, status.shots_hit)
			assert.equals(3, status.shots_weakspot)
			assert.equals(1, status.shots_kill)
			assert.is_nil(status.ranged_accuracy)
			assert.is_nil(status.ranged_weakspot_rate)
			assert.equals(12, status.swings)
			assert.equals(10, status.swings_hit)
			assert.equals(4, status.swings_weakspot)
			assert.equals(1, status.swings_heavy)
			assert.equals(20, status.melee_enemies_hit)
			assert.is_near(10 / 12, status.melee_hit_rate, 1e-9)
			assert.is_near(0.4, status.melee_weakspot_rate, 1e-9)
			assert.is_near(0.4, SkillAdaptation.player_weakspot_rate("melee"), 1e-9, "bot head aim in match mode")
			assert.is_nil(SkillAdaptation.player_weakspot_rate("ranged"), "below 10 hits")
			mode = "compensate"
			assert.is_nil(SkillAdaptation.player_weakspot_rate("melee"), "only match mode copies the player")
			mode = "match"

			-- A miss after the last tick still counts at the mission end.
			stat("hook_ranged_attack_concluded", human, false, false, false, true)
			local record = SkillAdaptation.end_mission()

			assert.equals(10, record.shots)
			assert.is_near(0.9, record.ranged_accuracy, 1e-9)
			assert.is_nil(record.ranged_weakspot_rate)
			assert.is_near(10 / 12, record.melee_hit_rate, 1e-9)
			assert.is_truthy(find_log("skill_tracking:record_combat").message:find("weakspot -,", 1, true))
		end)

		it("splits the player's dodges and damage taken by attack type and counts blocks", function()
			local stat = SkillAdaptation._on_stat
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(1)
			run_ticks(40, function(i)
				if i == 1 then
					-- breed_name, attack_type, dodge_type, attack_action, previously_dodged, buff_keywords
					stat("hook_dodged_attack", human, "renegade_executor", "melee", "dodge", nil, false, {})
					stat("hook_dodged_attack", human, "renegade_executor", "melee", "slide", nil, true, {})
					stat("hook_dodged_attack", human, "chaos_hound", "ranged", "sprint", nil, false, {})
					stat("hook_dodged_attack", bot, "chaos_hound", "melee", "dodge", nil, false, {})
					stat("hook_blocked_damage", human, "combatsword_p1_m1", 12)
					stat("hook_blocked_damage", bot, "combatsword_p1_m1", 12)
					stat("hook_toughness_broken", human)
					stat("hook_toughness_broken", bot)
					-- damage_dealt, attack_type, attacker owner breed table or "none" (attack.lua:895)
					stat("hook_damage_taken", human, 30, "melee", { name = "renegade_executor" })
					stat("hook_damage_taken", human, 7, "melee", { name = "chaos_poxwalker" })
					stat("hook_damage_taken", human, 20, "ranged", { name = "chaos_hound" })
					stat("hook_damage_taken", human, 5, "explosion", { name = "chaos_poxwalker" })
					stat("hook_damage_taken", human, 5, "buff", "none")
					stat("hook_damage_taken", bot, 99, "melee", { name = "renegade_executor" })
				end
			end)

			local record = SkillAdaptation.end_mission()

			assert.equals(3, record.dodges)
			assert.equals(2, record.dodges_melee)
			assert.equals(1, record.dodges_ranged)
			assert.equals(1, record.blocks)
			assert.equals(1, record.toughness_breaks)
			assert.equals(67, record.damage_taken)
			assert.equals(37, record.damage_taken_melee)
			assert.equals(20, record.damage_taken_ranged)
			assert.equals(10, record.damage_taken_other)

			-- One line per attack type per mission, so a run shows which types reached the split.
			local first_hits = {}
			for _, entry in ipairs(logs) do
				if entry.key:find("^skill_tracking:damage_type:") then
					first_hits[#first_hits + 1] = entry.message
				end
			end
			assert.same({
				"skill tracking damage taken: first melee hit (renegade_executor, 30)",
				"skill tracking damage taken: first ranged hit (chaos_hound, 20)",
				"skill tracking damage taken: first explosion hit (chaos_poxwalker, 5)",
				"skill tracking damage taken: first buff hit (none, 5)",
			}, first_hits)
		end)

		it("stops counting while tracking is off mid-mission", function()
			mode = "off"
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(40)

			tracking_enabled = false
			run_ticks(100, function()
				bad_second()
				SkillAdaptation._on_stat("hook_ranged_attack_concluded", human, true, true, false, false)
				SkillAdaptation._on_stat("hook_sweep_finished", human, 1, 0, 1, true, false)
				SkillAdaptation._on_stat("hook_dodged_attack", human, "renegade_executor", "melee", "dodge")
				SkillAdaptation._on_stat("hook_blocked_damage", human, "combatsword_p1_m1", 12)
				SkillAdaptation._on_stat("hook_toughness_broken", human)
			end)
			tracking_enabled = true
			run_ticks(10)

			local record = SkillAdaptation.end_mission()

			assert.equals(49, record.duration_s)
			assert.equals(0, record.damage_taken)
			assert.equals(0, record.damage_taken_other)
			assert.equals(0, record.shots)
			assert.equals(0, record.swings)
			assert.equals(0, record.melee_enemies_hit)
			assert.equals(0, record.dodges)
			assert.equals(0, record.blocks)
			assert.equals(0, record.toughness_breaks)
		end)
	end)

	describe("hooks", function()
		local StatsManager
		local MinionSpawnManager
		local ToughnessExtension
		local DodgingState
		local replacements
		local last_spawned
		local hook_count

		local DODGING_PATH = "scripts/extension_systems/character_state_machine/character_states/"
			.. "player_character_state_dodging"

		local function hook_mod()
			return {
				hook_require_now = function(_, path, callback)
					local targets = {
						["scripts/managers/stats/stats_manager"] = StatsManager,
						["scripts/managers/minion/minion_spawn_manager"] = MinionSpawnManager,
						["scripts/extension_systems/toughness/player_unit_toughness_extension"] = ToughnessExtension,
						[DODGING_PATH] = DodgingState,
					}
					local target = targets[path]
					assert.is_not_nil(target, "unexpected hook path " .. path)
					callback(target)
					callback(target)
				end,
				hook_safe = function(_, target, method_name, handler)
					hook_count = hook_count + 1
					local original = target[method_name]
					target[method_name] = function(...)
						original(...)
						handler(...)
					end
				end,
				hook = function(_, target, method_name, handler)
					hook_count = hook_count + 1
					local original = target[method_name]
					target[method_name] = function(...)
						return handler(original, ...)
					end
				end,
			}
		end

		local function init_with_hooks()
			StatsManager = { record_private = function() end }
			-- Returns the toughness the hit took, which is what the real one returns.
			ToughnessExtension = {
				add_damage = function(_, damage_amount)
					return damage_amount
				end,
			}
			DodgingState = { on_enter = function() end }
			replacements = {}
			MinionSpawnManager = {
				replacement_breed = function(_, breed_name)
					return replacements[breed_name]
				end,
				spawn_minion = function()
					local unit = {}
					_G.BLACKBOARDS[unit] = {}
					last_spawned = unit

					return unit
				end,
			}
			hook_count = 0
			init({ mod = hook_mod() })
			SkillAdaptation.register_hooks()
		end

		it("installs each hook once and routes record_private into the tracker", function()
			init_with_hooks()
			assert.equals(4, hook_count)

			SkillAdaptation.start_mission()
			run_ticks(1)
			local reapplies = run_ticks(180, function()
				StatsManager:record_private("hook_damage_taken", human, 10, "melee", "renegade_executor")
				StatsManager:record_private("hook_kill", bot, { target_breed_name = "chaos_spawn" })
			end)

			assert.is_true(reapplies > 0)
			assert.is_true(SkillAdaptation.reaction_factor() > SkillAdaptation.factor(0.5, "match"))
			assert.equals(1800, SkillAdaptation.live_status().damage_taken_melee)
		end)

		it("times special clears from spawn to the player's kill", function()
			init_with_hooks()
			replacements.chaos_poxwalker = "chaos_hound"
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(1)

			local units = {}
			local function spawn(key, breed_name)
				-- self, breed_name, position, rotation, side_id
				local unit = MinionSpawnManager:spawn_minion(breed_name, nil, nil, 2)
				assert.equals(last_spawned, unit)
				units[key] = unit
			end
			local function kill(player, key, breed_name)
				local blackboard = _G.BLACKBOARDS[units[key]]
				StatsManager:record_private(
					"hook_kill",
					player,
					{ target_breed_name = breed_name, target_blackboard = blackboard }
				)
			end

			-- Spawns at t = 2; tick i runs at t = 1 + i.
			run_ticks(10, function(i)
				if i == 1 then
					spawn("hound_a", "chaos_hound")
					spawn("hound_b", "chaos_hound")
					spawn("replaced", "chaos_poxwalker")
					spawn("bot_hound", "chaos_hound")
					spawn("executor", "renegade_executor")
					spawn("spawn", "chaos_spawn")
				elseif i == 5 then
					kill(human, "hound_a", "chaos_hound")
					kill(bot, "bot_hound", "chaos_hound")
					kill(human, "executor", "renegade_executor")
					kill(human, "spawn", "chaos_spawn")
				elseif i == 7 then
					kill(human, "hound_b", "chaos_hound")
				end
			end)

			local status = SkillAdaptation.live_status()
			assert.equals(2, status.special_clear_n)
			assert.is_nil(status.special_clear_s)

			run_ticks(40, function(i)
				if i == 2 then
					kill(human, "replaced", "chaos_hound")
					-- Already killed by a bot: no spawn time left.
					kill(human, "bot_hound", "chaos_hound")
				end
			end)

			local record = SkillAdaptation.end_mission()

			assert.equals(3, record.special_clear_n)
			-- Clear times 4, 6 and 11 s.
			assert.equals(6, record.special_clear_s)
		end)

		it("counts hits past block and dodge, perfect blocks and dodges into the mission record", function()
			init_with_hooks()
			tracking_enabled = true
			local character_state = { state_name = "walking" }
			_G.Managers.state.player_unit_spawn = {
				owner = function(_, unit)
					return unit == HUMAN_UNIT and human or nil
				end,
			}
			local has_extension = _G.ScriptUnit.has_extension
			_G.ScriptUnit.has_extension = function(unit, system_name)
				if unit == HUMAN_UNIT and system_name == "unit_data_system" then
					return test_helper.make_player_unit_data_extension({ character_state = character_state })
				end

				return has_extension(unit, system_name)
			end
			local toughness = setmetatable({ _unit = HUMAN_UNIT }, { __index = ToughnessExtension })
			SkillAdaptation.start_mission()
			run_ticks(1)

			run_ticks(2, function(i)
				if i == 1 then
					-- self, damage_amount, attack_result, hit_actor, damage_profile, attack_type
					assert.equals(15, toughness:add_damage(15, "toughness_absorbed", nil, {}, "melee"))
					toughness:add_damage(10, nil, nil, {}, "melee") -- break_toughness: not a hit
					for _ = 1, 5 do
						StatsManager:record_private("hook_dodged_attack", human, "renegade_berzerker", "melee")
					end
					for _ = 1, 4 do
						StatsManager:record_private("hook_blocked_damage", human)
					end
					SkillAdaptation.on_blocked_attack(HUMAN_UNIT, false, true)
					-- self, unit, dt, t, previous_state, params
					DodgingState.on_enter(DodgingState, HUMAN_UNIT, 0.016, 1, "walking", {})
				else
					character_state.state_name = "knocked_down"
					toughness:add_damage(30, "toughness_absorbed", nil, {}, "ranged")
				end
			end)
			run_ticks(30) -- MIN_RECORD_S

			local record = SkillAdaptation.end_mission()
			assert.equals(1, record.hits_taken_melee)
			assert.equals(0, record.hits_taken_ranged, "a hit while knocked down does not count")
			assert.equals(15, record.toughness_damage_taken)
			assert.equals(1, record.perfect_blocks)
			assert.equals(1, record.dodges_started)
			assert.equals(0.9, record.avoidance_rate, "9 avoided of 10 attacks")
			assert.is_truthy(find_log("skill_tracking:record_defense"))
		end)

		it("does not time specials spawned while tracking is off", function()
			init_with_hooks()
			mode = "off"
			SkillAdaptation.start_mission()
			local unit = MinionSpawnManager:spawn_minion("chaos_hound", nil, nil, 2)
			assert.equals(last_spawned, unit)

			tracking_enabled = true
			run_ticks(40, function(i)
				if i == 2 then
					StatsManager:record_private("hook_kill", human, {
						target_breed_name = "chaos_hound",
						target_blackboard = _G.BLACKBOARDS[unit],
					})
				end
			end)

			local record = SkillAdaptation.end_mission()

			assert.equals(1, record.kills_special)
			assert.equals(0, record.special_clear_n)
		end)

		describe("game mode result", function()
			local GameMode

			before_each(function()
				hook_count = 0
				GameMode = { _gamemode_complete = function() end }
				init({ mod = hook_mod() })
				SkillAdaptation.install_game_mode_hooks(GameMode)
				SkillAdaptation.install_game_mode_hooks(GameMode)
			end)

			it("hooks a game mode class once and records the result", function()
				assert.equals(1, hook_count)
				SkillAdaptation.start_mission()
				run_ticks(60)

				GameMode:_gamemode_complete("won", "objectives_complete")

				assert.equals("won", SkillAdaptation.end_mission().result)
			end)

			it("captures a lost survival mission", function()
				game_mode_name = "survival"
				SkillAdaptation.start_mission()
				run_ticks(60)

				GameMode:_gamemode_complete("lost", "all_players_dead")

				assert.equals("lost", SkillAdaptation.end_mission().result)
			end)

			it("ignores a result outside a tracked mission", function()
				GameMode:_gamemode_complete("won", "objectives_complete")

				SkillAdaptation.start_mission()
				run_ticks(60)

				assert.equals("unknown", SkillAdaptation.end_mission().result)
			end)
		end)
	end)
end)

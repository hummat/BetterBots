local SkillAdaptation = dofile("scripts/mods/BetterBots/skill_adaptation.lua")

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
-- _attack_table.target_breed_name / damage_dealt (attack.lua:834,848).
local HUMAN_UNIT = { name = "human_unit" }
local MAX_HEALTH = 200
local BREEDS = {
	renegade_executor = { tags = { elite = true } },
	chaos_hound = { tags = { special = true } },
	chaos_spawn = { tags = { monster = true } },
	chaos_poxwalker = { tags = { horde = true } },
}

describe("skill_adaptation", function()
	local saved_managers
	local saved_script_unit
	local saved_localize
	local now
	local mode
	local tracking_enabled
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
			breeds = BREEDS,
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
		now = 0
		mode = "match"
		tracking_enabled = false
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

		it("stops counting while tracking is off mid-mission", function()
			mode = "off"
			tracking_enabled = true
			SkillAdaptation.start_mission()
			run_ticks(40)

			tracking_enabled = false
			run_ticks(100, bad_second)
			tracking_enabled = true
			run_ticks(10)

			local record = SkillAdaptation.end_mission()

			assert.equals(49, record.duration_s)
			assert.equals(0, record.damage_taken)
		end)
	end)

	describe("hooks", function()
		local StatsManager
		local game_modes
		local hook_count

		local function init_with_hooks()
			StatsManager = { record_private = function() end }
			game_modes = {
				["scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective"] = {
					_gamemode_complete = function() end,
				},
				["scripts/managers/game_mode/game_modes/game_mode_expedition"] = {
					_gamemode_complete = function() end,
				},
				["scripts/managers/game_mode/game_modes/game_mode_survival"] = {
					_gamemode_complete = function() end,
				},
			}
			hook_count = 0
			init({
				mod = {
					hook_require_now = function(_, path, callback)
						local target = path == "scripts/managers/stats/stats_manager" and StatsManager
							or game_modes[path]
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
				},
			})
			SkillAdaptation.register_hooks()
		end

		it("installs each hook once and routes record_private into the tracker", function()
			init_with_hooks()
			assert.equals(4, hook_count)

			SkillAdaptation.start_mission()
			run_ticks(1)
			local reapplies = run_ticks(180, function()
				StatsManager:record_private("hook_damage_taken", human, 10)
				StatsManager:record_private("hook_kill", bot, { target_breed_name = "chaos_spawn" })
			end)

			assert.is_true(reapplies > 0)
			assert.is_true(SkillAdaptation.reaction_factor() > SkillAdaptation.factor(0.5, "match"))
		end)

		it("captures the mission result from _gamemode_complete", function()
			init_with_hooks()
			local coop = game_modes["scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective"]
			SkillAdaptation.start_mission()
			run_ticks(60)

			coop:_gamemode_complete("won", "objectives_complete")

			assert.equals("won", SkillAdaptation.end_mission().result)
		end)

		it("captures a lost survival mission", function()
			init_with_hooks()
			local survival = game_modes["scripts/managers/game_mode/game_modes/game_mode_survival"]
			game_mode_name = "survival"
			SkillAdaptation.start_mission()
			run_ticks(60)

			survival:_gamemode_complete("lost", "all_players_dead")

			assert.equals("lost", SkillAdaptation.end_mission().result)
		end)

		it("ignores a result outside a tracked mission", function()
			init_with_hooks()
			local coop = game_modes["scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective"]
			coop:_gamemode_complete("won", "objectives_complete")

			SkillAdaptation.start_mission()
			run_ticks(60)

			assert.equals("unknown", SkillAdaptation.end_mission().result)
		end)
	end)
end)

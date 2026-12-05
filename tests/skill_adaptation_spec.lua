local SkillAdaptation = dofile("scripts/mods/BetterBots/skill_adaptation.lua")

-- Doubles carry only members of the real engine classes:
-- PlayerManager.local_player (player_manager.lua:490), HumanPlayer.profile /
-- unit_is_alive / player_unit (human_player.lua:127,188), profile.current_level
-- (profile_utils.lua:89), PlayerUnitHealthExtension.max_health
-- (player_unit_health_extension.lua:181), StatsManager.record_private
-- (stats_manager.lua:1033).
local HUMAN_UNIT = { name = "human_unit" }
local MAX_HEALTH = 200

describe("skill_adaptation", function()
	local saved_managers
	local saved_script_unit
	local now
	local mode
	local level
	local human
	local bot
	local logs

	local function make_player(unit, level_getter)
		return {
			player_unit = unit,
			profile = function()
				return { current_level = level_getter() }
			end,
			unit_is_alive = function()
				return true
			end,
		}
	end

	local function init(debug_enabled)
		SkillAdaptation.init({
			mod = {},
			debug_log = function(key, t, message, interval, log_level)
				logs[#logs + 1] = { key = key, t = t, message = message, interval = interval, level = log_level }
			end,
			debug_enabled = function()
				return debug_enabled == true
			end,
			fixed_time = function()
				return now
			end,
			skill_mode = function()
				return mode
			end,
		})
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

	before_each(function()
		saved_managers = _G.Managers
		saved_script_unit = _G.ScriptUnit
		now = 0
		mode = "match"
		level = 15
		logs = {}
		human = make_player(HUMAN_UNIT, function()
			return level
		end)
		bot = make_player({ name = "bot_unit" }, function()
			return 30
		end)
		_G.Managers = {
			player = {
				local_player = function(_, local_player_id)
					assert.equals(1, local_player_id)
					return human
				end,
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
		init(false)
	end)

	after_each(function()
		SkillAdaptation.end_mission()
		_G.Managers = saved_managers
		_G.ScriptUnit = saved_script_unit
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

	describe("mission tracking", function()
		it("stays at factor 1 and never asks for a re-patch when off", function()
			mode = "off"
			init(true)
			SkillAdaptation.start_mission()

			local reapplies = run_ticks(120, bad_second)

			assert.equals(0, reapplies)
			assert.equals(1, SkillAdaptation.reaction_factor())
			assert.equals(0, #logs)
		end)

		it("starts from the level prior at mission start", function()
			SkillAdaptation.start_mission()

			assert.is_near(SkillAdaptation.factor(0.5, "match"), SkillAdaptation.reaction_factor(), 1e-9)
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
			init(true)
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

			local last = logs[#logs]
			assert.equals("info", last.level)
			assert.equals("skill_adaptation:match", last.key)
			assert.is_truthy(last.message:find("skill adaptation match: score ", 1, true))
			assert.is_truthy(last.message:find("downs [1-3], kill share 0%.00%) %-> reaction x1%.%d%d$"))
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
			SkillAdaptation.end_mission()

			assert.equals(1, SkillAdaptation.reaction_factor())
			assert.is_false(SkillAdaptation.update())
		end)
	end)

	describe("stat hook", function()
		it("routes StatsManager.record_private into the tracker once", function()
			local StatsManager = {
				record_private = function() end,
			}
			local hook_count = 0
			SkillAdaptation.init({
				mod = {
					hook_require_now = function(_, path, callback)
						assert.equals("scripts/managers/stats/stats_manager", path)
						callback(StatsManager)
						callback(StatsManager)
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
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return now
				end,
				skill_mode = function()
					return mode
				end,
			})
			SkillAdaptation.register_hooks()
			assert.equals(1, hook_count)

			SkillAdaptation.start_mission()
			run_ticks(1)
			local reapplies = run_ticks(180, function()
				StatsManager:record_private("hook_damage_taken", human, 10)
				StatsManager:record_private("hook_kill", bot)
			end)

			assert.is_true(reapplies > 0)
			assert.is_true(SkillAdaptation.reaction_factor() > SkillAdaptation.factor(0.5, "match"))
		end)
	end)
end)

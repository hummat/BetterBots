-- Stub globals that engagement_leash.lua needs
local test_helper = require("tests.test_helper")

local BLACKBOARDS_STUB = {}
local POSITION_LOOKUP_STUB = {}

local function setup_globals()
	_G.BLACKBOARDS = BLACKBOARDS_STUB
	_G.POSITION_LOOKUP = POSITION_LOOKUP_STUB
	_G.ScriptUnit = {
		has_extension = function()
			return nil
		end,
	}
	_G.Managers = { time = {
		time = function()
			return 0
		end,
	} }
	_G.Vector3 = {
		distance_squared = function(a, b)
			local dx = (a.x or 0) - (b.x or 0)
			local dy = (a.y or 0) - (b.y or 0)
			local dz = (a.z or 0) - (b.z or 0)
			return dx * dx + dy * dy + dz * dz
		end,
	}
end

local function teardown_globals()
	_G.BLACKBOARDS = nil
	_G.POSITION_LOOKUP = nil
	_G.ScriptUnit = nil
	_G.Managers = nil
	_G.Vector3 = nil
end

local function make_unit(id)
	return { _test_id = id }
end

local function make_pos(x, y, z)
	return { x = x or 0, y = y or 0, z = z or 0 }
end

local function make_breed(overrides)
	local b = { name = "test_breed", tags = {}, challenge_rating = 1 }
	if overrides then
		for k, v in pairs(overrides) do
			b[k] = v
		end
	end
	return b
end

local EngagementLeash

describe("engagement_leash", function()
	before_each(function()
		setup_globals()
		-- Fresh load each test
		package.loaded["scripts.mods.BetterBots.engagement_leash"] = nil
		EngagementLeash = dofile("scripts/mods/BetterBots/engagement_leash.lua")
		EngagementLeash.init({
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return 0
			end,
			perf = nil,
			is_enabled = function()
				return true
			end,
		})
	end)

	after_each(function()
		teardown_globals()
	end)

	describe("compute_effective_leash", function()
		local unit, target

		before_each(function()
			unit = make_unit("bot1")
			target = make_unit("enemy1")
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			POSITION_LOOKUP_STUB[target] = make_pos(10, 0, 0)
		end)

		after_each(function()
			POSITION_LOOKUP_STUB[unit] = nil
			POSITION_LOOKUP_STUB[target] = nil
			BLACKBOARDS_STUB[target] = nil
		end)

		it("returns base leash (12m) for idle bot with default coherency", function()
			local breed = make_breed()
			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, breed, false, 0)
			assert.equals(12, leash)
			assert.equals("base", reason)
		end)

		it("scales base leash with coherency radius", function()
			_G.ScriptUnit = {
				has_extension = function(_, ext_name)
					if ext_name == "coherency_system" then
						return test_helper.make_coherency_extension(14)
					end
					return nil
				end,
			}

			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, make_breed(), false, 2)
			assert.equals(18, leash)
			assert.equals("base", reason)
		end)

		it("returns stickiness_limit (20m) when already engaged", function()
			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, make_breed(), true, 0)
			assert.equals(20, leash)
			assert.equals("already_engaged", reason)
		end)

		it("returns stickiness_limit (20m) during post-charge grace", function()
			EngagementLeash.record_charge(unit, 10)
			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, make_breed(), false, 12)
			assert.equals(20, leash)
			assert.equals("post_charge_grace", reason)
		end)

		it("returns base leash after post-charge grace expires", function()
			EngagementLeash.record_charge(unit, 10)
			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, make_breed(), false, 15)
			assert.equals(12, leash)
			assert.equals("base", reason)
		end)

		it("returns stickiness_limit (20m) when enemy within 3m (under attack)", function()
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			POSITION_LOOKUP_STUB[target] = make_pos(2, 0, 0)
			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, make_breed(), false, 0)
			assert.equals(20, leash)
			assert.equals("under_attack", reason)
		end)

		it("does not trigger under_attack when enemy beyond 3m", function()
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			POSITION_LOOKUP_STUB[target] = make_pos(4, 0, 0)
			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, make_breed(), false, 0)
			assert.equals(12, leash)
			assert.equals("base", reason)
		end)

		it("returns stickiness_limit (20m) for ranged foray", function()
			local breed = make_breed({ ranged = true })
			BLACKBOARDS_STUB[target] = {
				perception = { target_unit = unit },
			}
			POSITION_LOOKUP_STUB[target] = make_pos(15, 0, 0)
			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, breed, false, 0)
			assert.equals(20, leash)
			assert.equals("ranged_foray", reason)
		end)

		it("does not trigger ranged foray when enemy not targeting bot", function()
			local breed = make_breed({ ranged = true })
			local other_unit = make_unit("other_player")
			BLACKBOARDS_STUB[target] = {
				perception = { target_unit = other_unit },
			}
			POSITION_LOOKUP_STUB[target] = make_pos(15, 0, 0)
			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, breed, false, 0)
			assert.equals(12, leash)
			assert.equals("base", reason)
		end)

		it("does not trigger ranged foray for melee breeds", function()
			local breed = make_breed({ ranged = false })
			BLACKBOARDS_STUB[target] = {
				perception = { target_unit = unit },
			}
			POSITION_LOOKUP_STUB[target] = make_pos(15, 0, 0)
			local leash, reason = EngagementLeash.compute_effective_leash(unit, target, breed, false, 0)
			assert.equals(12, leash)
			assert.equals("base", reason)
		end)

		it("hard cap is 25m by default", function()
			EngagementLeash.record_charge(unit, 0)
			local leash, _ = EngagementLeash.compute_effective_leash(unit, target, make_breed(), true, 1)
			assert.is_true(leash <= 25)
		end)

		it("hard cap is 30m with always-in-coherency talent", function()
			_G.ScriptUnit = {
				has_extension = function(_, ext_name)
					if ext_name == "talent_system" then
						return test_helper.make_player_talent_extension({
							has_special_rule = function(_, rule_name)
								return rule_name == "zealot_always_at_least_one_coherency"
							end,
						})
					end
					return nil
				end,
			}
			local leash, _ = EngagementLeash.compute_effective_leash(unit, target, make_breed(), true, 2)
			assert.equals(20, leash)
			assert.equals(30, EngagementLeash._CONSTANTS.HARD_CAP_ALWAYS_COHERENCY)
		end)

		it("priority action_data check: post_charge_grace takes precedence over already_engaged", function()
			EngagementLeash.record_charge(unit, 10)
			local _, reason = EngagementLeash.compute_effective_leash(unit, target, make_breed(), true, 12)
			assert.equals("post_charge_grace", reason)
		end)
	end)

	describe("should_extend_approach", function()
		it("returns false when no extension condition", function()
			local unit = make_unit("bot")
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			local target = make_unit("enemy")
			POSITION_LOOKUP_STUB[target] = make_pos(10, 0, 0)
			assert.is_false(EngagementLeash.should_extend_approach(unit, target, make_breed(), false, 0))
		end)

		it("returns true when already engaged", function()
			local unit = make_unit("bot")
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			local target = make_unit("enemy")
			POSITION_LOOKUP_STUB[target] = make_pos(10, 0, 0)
			assert.is_true(EngagementLeash.should_extend_approach(unit, target, make_breed(), true, 0))
		end)

		it("returns true during post-charge grace", function()
			local unit = make_unit("bot")
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			local target = make_unit("enemy")
			POSITION_LOOKUP_STUB[target] = make_pos(10, 0, 0)
			EngagementLeash.record_charge(unit, 5)
			assert.is_true(EngagementLeash.should_extend_approach(unit, target, make_breed(), false, 7))
		end)
	end)

	describe("challenge pressure scaling", function()
		it("shrinks leash under higher challenge pressure", function()
			local unit = make_unit("bot-pressure")
			local target = make_unit("enemy-pressure")
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			POSITION_LOOKUP_STUB[target] = make_pos(10, 0, 0)
			BLACKBOARDS_STUB[unit] = {}

			local HumanLikeness = {
				scale_engage_leash = function(leash, pressure)
					if pressure >= 30 then
						return leash * 0.5
					end
					return leash
				end,
			}

			EngagementLeash.init({
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 0
				end,
				perf = nil,
				is_enabled = function()
					return true
				end,
				HumanLikeness = HumanLikeness,
				Heuristics = {
					build_context = function()
						return { challenge_rating_sum = 30 }
					end,
				},
			})

			local leash, _ = EngagementLeash.compute_effective_leash(unit, target, make_breed(), false, 0)
			assert.equals(6, leash)

			BLACKBOARDS_STUB[unit] = nil
			POSITION_LOOKUP_STUB[unit] = nil
			POSITION_LOOKUP_STUB[target] = nil
		end)
	end)

	describe("is_movement_ability", function()
		it("recognizes base charge/dash templates", function()
			assert.is_true(EngagementLeash.is_movement_ability("zealot_dash"))
			assert.is_true(EngagementLeash.is_movement_ability("ogryn_charge"))
			assert.is_true(EngagementLeash.is_movement_ability("adamant_charge"))
		end)

		it("rejects talent variant names (template_name always uses base form)", function()
			assert.is_false(EngagementLeash.is_movement_ability("zealot_targeted_dash"))
			assert.is_false(EngagementLeash.is_movement_ability("zealot_targeted_dash_improved"))
			assert.is_false(EngagementLeash.is_movement_ability("zealot_targeted_dash_improved_double"))
			assert.is_false(EngagementLeash.is_movement_ability("ogryn_charge_increased_distance"))
		end)

		it("rejects non-movement abilities", function()
			assert.is_false(EngagementLeash.is_movement_ability("psyker_overcharge_stance"))
			assert.is_false(EngagementLeash.is_movement_ability("veteran_combat_ability"))
			assert.is_false(EngagementLeash.is_movement_ability("ogryn_taunt_shout"))
			assert.is_false(EngagementLeash.is_movement_ability("unknown"))
		end)
	end)

	describe("record_charge", function()
		it("records timestamp and enables grace period", function()
			local unit = make_unit("bot")
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			local target = make_unit("enemy")
			POSITION_LOOKUP_STUB[target] = make_pos(10, 0, 0)

			local _, reason1 = EngagementLeash.compute_effective_leash(unit, target, make_breed(), false, 10)
			assert.equals("base", reason1)

			EngagementLeash.record_charge(unit, 10)
			local _, reason2 = EngagementLeash.compute_effective_leash(unit, target, make_breed(), false, 12)
			assert.equals("post_charge_grace", reason2)

			local _, reason3 = EngagementLeash.compute_effective_leash(unit, target, make_breed(), false, 15)
			assert.equals("base", reason3)
		end)

		it("logs post-charge grace start when debug is enabled", function()
			local unit = make_unit("bot")
			local debug_logs = {}

			EngagementLeash.init({
				unit_label = tostring,
				debug_log = function(key, fixed_t, message, interval, level)
					debug_logs[#debug_logs + 1] = {
						key = key,
						fixed_t = fixed_t,
						message = message,
						interval = interval,
						level = level,
					}
				end,
				debug_enabled = function()
					return true
				end,
				fixed_time = function()
					return 0
				end,
				perf = nil,
				is_enabled = function()
					return true
				end,
			})

			EngagementLeash.record_charge(unit, 7)

			assert.equals(1, #debug_logs)
			assert.equals("leash:charge_recorded:" .. tostring(unit), debug_logs[1].key)
			assert.equals(7, debug_logs[1].fixed_t)
			assert.equals("debug", debug_logs[1].level)
			assert.matches("post%-charge grace started", debug_logs[1].message)
			assert.matches("4", debug_logs[1].message)
		end)
	end)

	describe("action_data restoration", function()
		it("does not reinstall melee hooks when the same action table is replayed", function()
			local hook_count = 0
			local stub_mod = {
				hook = function()
					hook_count = hook_count + 1
				end,
			}
			local BtBotMeleeAction = {}

			EngagementLeash.init({
				mod = stub_mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 0
				end,
				perf = nil,
				is_enabled = function()
					return true
				end,
			})
			EngagementLeash.install_melee_hooks(BtBotMeleeAction)
			EngagementLeash.install_melee_hooks(BtBotMeleeAction)

			assert.equals(2, hook_count)
		end)

		it("compute_effective_leash is pure (no side effects on inputs)", function()
			local unit = make_unit("bot")
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			local target = make_unit("enemy")
			POSITION_LOOKUP_STUB[target] = make_pos(10, 0, 0)
			local breed = make_breed()

			EngagementLeash.record_charge(unit, 0)
			EngagementLeash.compute_effective_leash(unit, target, breed, true, 1)

			assert.is_nil(breed.ranged)
			assert.equals("test_breed", breed.name)
		end)

		-- Vanilla's follow-segment check (bt_bot_melee_action.lua:694-705). SideSystem drops
		-- hogtied allies from valid_player_units, so the main path has no segment for them.
		describe("follow segment check", function()
			local bot, ally, leader, segments, enabled, allow_engage, scratchpad

			local function vanilla_allow_engage(_, self_unit, _, _, _, pad)
				local perception = pad.perception_component
				local target_ally, needs_aid = perception.target_ally, perception.target_ally_needs_aid
				local follow_unit = needs_aid and target_ally or pad.bot_group_data.follow_unit
				local main_path = Managers.state.main_path

				if follow_unit and main_path:is_main_path_ready() then
					if main_path:segment_index_by_unit(self_unit) < main_path:segment_index_by_unit(follow_unit) then
						return false
					end
				end

				return pad.engaging
			end

			local function engage()
				return allow_engage(vanilla_allow_engage, nil, bot, nil, nil, nil, scratchpad, {
					override_engage_range_to_follow_position = 12,
					override_engage_range_to_follow_position_challenge = 6,
				}, true)
			end

			before_each(function()
				bot, ally, leader = make_unit("bot"), make_unit("ally"), make_unit("leader")
				segments = { [bot] = 2, [leader] = 2 }
				enabled = true
				_G.Managers.state = {
					main_path = {
						is_main_path_ready = function()
							return true
						end,
						segment_index_by_unit = function(_, unit)
							return segments[unit]
						end,
					},
				}
				scratchpad = {
					engaging = true,
					bot_group_data = { follow_unit = leader },
					perception_component = { target_ally = ally, target_ally_needs_aid = true },
				}
				EngagementLeash.init({
					mod = {
						hook = function(_, _, method_name, handler)
							if method_name == "_allow_engage" then
								allow_engage = handler
							end
						end,
					},
					unit_label = tostring,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					fixed_time = function()
						return 0
					end,
					is_enabled = function()
						return enabled
					end,
				})
				EngagementLeash.install_melee_hooks({})
			end)

			it("lets a bot fight while its hogtied ally has no segment, leash on or off", function()
				assert.is_true(engage())
				enabled = false
				assert.is_true(engage())
				assert.equals(ally, scratchpad.perception_component.target_ally)
				assert.equals(leader, scratchpad.bot_group_data.follow_unit)
			end)

			it("survives a missing segment for the leader or the bot itself", function()
				scratchpad.perception_component.target_ally_needs_aid = false
				segments[leader] = nil
				assert.is_true(engage())
				segments[leader], segments[bot] = 2, nil
				assert.is_true(engage())
			end)

			it("keeps vanilla's refusal when the bot is a segment behind", function()
				segments[ally] = 3
				assert.is_false(engage())
			end)
		end)

		it("restores shared override ranges when _allow_engage throws", function()
			local hook_handlers = {}
			local debug_logs = {}
			local stub_mod = {
				hook = function(_, _, method_name, handler)
					hook_handlers[method_name] = handler
				end,
			}

			EngagementLeash.init({
				mod = stub_mod,
				unit_label = tostring,
				debug_log = function(key, fixed_t, message, interval, level)
					debug_logs[#debug_logs + 1] = {
						key = key,
						fixed_t = fixed_t,
						message = message,
						interval = interval,
						level = level,
					}
				end,
				debug_enabled = function()
					return true
				end,
				fixed_time = function()
					return 0
				end,
				perf = nil,
				is_enabled = function()
					return true
				end,
			})
			EngagementLeash.install_melee_hooks({})

			local unit = make_unit("bot")
			local target = make_unit("enemy")
			POSITION_LOOKUP_STUB[unit] = make_pos(0, 0, 0)
			POSITION_LOOKUP_STUB[target] = make_pos(10, 0, 0)
			local action_data = {
				override_engage_range_to_follow_position = 99,
				override_engage_range_to_follow_position_challenge = 88,
			}

			local ok = pcall(function()
				hook_handlers._allow_engage(
					function()
						error("boom")
					end,
					nil,
					unit,
					target,
					nil,
					make_breed(),
					{
						perception_component = {},
						bot_group_data = {},
					},
					action_data,
					false,
					nil,
					nil
				)
			end)

			assert.is_false(ok)
			assert.equals(99, action_data.override_engage_range_to_follow_position)
			assert.equals(88, action_data.override_engage_range_to_follow_position_challenge)
			assert.equals(1, #debug_logs)
			assert.equals("leash_restore_error:" .. tostring(unit), debug_logs[1].key)
			assert.equals("info", debug_logs[1].level)
			assert.matches("restored engagement leash overrides after vanilla error", debug_logs[1].message, 1, true)
		end)

		it("restores shared engage_range when _is_in_engage_range throws", function()
			local hook_handlers = {}
			local debug_logs = {}
			local stub_mod = {
				hook = function(_, _, method_name, handler)
					hook_handlers[method_name] = handler
				end,
			}

			EngagementLeash.init({
				mod = stub_mod,
				unit_label = tostring,
				debug_log = function(key, fixed_t, message, interval, level)
					debug_logs[#debug_logs + 1] = {
						key = key,
						fixed_t = fixed_t,
						message = message,
						interval = interval,
						level = level,
					}
				end,
				debug_enabled = function()
					return true
				end,
				fixed_time = function()
					return 0
				end,
				perf = nil,
				is_enabled = function()
					return true
				end,
			})
			EngagementLeash.install_melee_hooks({})

			local action_data = {
				engage_range = 77,
				engage_range_near_follow_position = 11,
			}

			local ok = pcall(function()
				hook_handlers._is_in_engage_range(function()
					error("boom")
				end, nil, nil, nil, action_data, nil)
			end)

			assert.is_false(ok)
			assert.equals(77, action_data.engage_range)
			assert.equals(1, #debug_logs)
			assert.equals("leash_range_restore_error:" .. tostring(action_data), debug_logs[1].key)
			assert.equals("info", debug_logs[1].level)
			assert.matches("restored engagement range after vanilla error", debug_logs[1].message, 1, true)
		end)
	end)
end)

local PingSystem = require("scripts.mods.BetterBots.ping_system")
local test_helper = require("tests.test_helper")
local SharedRules = dofile("scripts/mods/BetterBots/shared_rules.lua")
local CompanionTag = require("scripts.mods.BetterBots.companion_tag")

-- PlayerUnitDataExtension.archetype_name (player_unit_data_extension.lua:815-820).
local function make_bot_unit_data(archetype_name)
	return test_helper.make_player_unit_data_extension({}, {
		archetype_name = function()
			return archetype_name
		end,
	})
end

describe("ping_system", function()
	local mod_mock, debug_log_mock, fixed_time_mock, bot_unit
	local current_time = 0
	local game_object_ids, game_object_fields

	local function reinit_with_debug(enabled, opts)
		opts = opts or {}
		PingSystem.init({
			mod = mod_mock,
			unit_label = tostring,
			debug_log = debug_log_mock,
			debug_enabled = function()
				return enabled
			end,
			fixed_time = fixed_time_mock,
			bot_slot_for_unit = function()
				return 1
			end,
			has_recent_companion_target = opts.has_recent_companion_target,
			shared_rules = SharedRules,
			commands_companion = CompanionTag.commands_companion,
			tagger_faces_target = opts.tagger_faces_target,
		})
	end

	before_each(function()
		current_time = 0
		bot_unit = { name = "bot_unit" }
		fixed_time_mock = function()
			return current_time
		end
		mod_mock = {
			warning = spy.new(function() end),
		}
		debug_log_mock = spy.new(function() end)

		test_helper.setup_engine_stubs()

		reinit_with_debug(false)

		_G.Unit = {
			alive = function(unit)
				return unit ~= nil
			end,
		}
		_G.POSITION_LOOKUP = {}
		_G.Vector3 = {
			distance_squared = function(a, b)
				local dx = a.x - b.x
				local dy = a.y - b.y
				local dz = a.z - b.z
				return dx * dx + dy * dy + dz * dz
			end,
		}
		_G.Managers = {
			state = {
				extension = {
					system = function()
						return nil
					end,
				},
				unit_spawner = {
					game_object_id = function(_, unit)
						return game_object_ids[unit]
					end,
				},
				game_session = {
					game_session = function()
						return "test_game_session"
					end,
				},
			},
		}
		_G.GameSession = {
			game_object_field = function(game_session, game_object_id, field_name)
				assert.equals("test_game_session", game_session)
				local fields = game_object_fields[game_object_id]
				return fields and fields[field_name] or nil
			end,
		}
		game_object_ids = {}
		game_object_fields = {}
	end)

	after_each(function()
		test_helper.teardown_engine_stubs()
		_G.Unit = nil
		_G.POSITION_LOOKUP = nil
		_G.Vector3 = nil
		_G.Managers = nil
		_G.GameSession = nil
	end)

	it("does not crash when Managers.state is nil", function()
		_G.Managers.state = nil
		local elite = { name = "elite" }
		local blackboard = {
			perception = {
				priority_target_enemy = elite,
			},
		}

		-- Setup valid elite target
		_G.ScriptUnit.has_extension = function(_unit, ext)
			if ext == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({ tags = { elite = true } })
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(debug_log_mock).was_not_called()
	end)

	it("returns when no target exists", function()
		local blackboard = { perception = {} }
		PingSystem.update(bot_unit, blackboard)
		assert.spy(debug_log_mock).was_not_called()
	end)

	it("prioritizes priority_target_enemy", function()
		local priority_target = { name = "priority" }
		local opportunity_target = { name = "opportunity" }

		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
				opportunity_target_enemy = opportunity_target,
			},
		}

		local has_los_calls = {}
		local has_los_mock = function(self, seen_unit)
			has_los_calls[#has_los_calls + 1] = {
				self = self,
				unit = seen_unit,
			}
			return true
		end
		local tag_id_mock = function()
			return {}
		end
		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(tag_id_mock)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = has_los_mock,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({ tags = { elite = true } })
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)

		assert.equals(1, #has_los_calls)
		assert.is_table(has_los_calls[1].self)
		assert.equals(bot_unit, has_los_calls[1].unit)
		assert
			.spy(set_contextual_unit_tag_mock)
			.was_called_with(match.is_table(), match.is_ref(bot_unit), match.is_ref(priority_target))
	end)

	it("falls back to next candidate if top priority is already tagged", function()
		local priority_target = { name = "priority" }
		local opportunity_target = { name = "opportunity" }

		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
				opportunity_target_enemy = opportunity_target,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(function()
					return unit == priority_target and { 123 } or {}
				end)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({ tags = { elite = true } })
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)

		assert
			.spy(set_contextual_unit_tag_mock)
			.was_called_with(match.is_table(), match.is_ref(bot_unit), match.is_ref(opportunity_target))
	end)

	it("lets Focus Target veterans override an existing tag on a priority target", function()
		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		reinit_with_debug(true)
		local ids = { 123, 124 }
		local owner
		local set_contextual_unit_tag_mock = spy.new(function()
			ids[2] = ids[2] + 1
		end)

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if unit == bot_unit and extension_name == "talent_system" then
				return test_helper.make_player_talent_extension({
					talents = {
						veteran_improved_tag = 1,
					},
				})
			elseif extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(ids)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_grenadier",
					tags = { elite = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					set_contextual_unit_tag = set_contextual_unit_tag_mock,
					tag_by_id = function()
						return {
							tagger_unit = function()
								return owner
							end,
						}
					end,
				}
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)

		assert
			.spy(set_contextual_unit_tag_mock)
			.was_called_with(match.is_table(), match.is_ref(bot_unit), match.is_ref(priority_target))
		current_time = 0.1
		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)
		owner = bot_unit
		current_time = 3
		PingSystem.update(bot_unit, blackboard)
		assert.spy(debug_log_mock).was_called_with(
			"ping_system:" .. tostring(bot_unit),
			3,
			"bot 1 pinged renegade_grenadier (reason: priority_target_enemy_focus_target_override)"
		)
	end)

	it("does not normal-ping when an Arbites bot with a live companion sees a valid companion target", function()
		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if unit == bot_unit and extension_name == "unit_data_system" then
				return make_bot_unit_data("adamant")
			elseif unit == bot_unit and extension_name == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = true,
					companion_units = { { name = "cyber_mastiff" } },
				})
			elseif extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_grenadier",
					tags = { elite = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_not_called()
	end)

	it("still normal-pings when an Arbites bot is waiting for companion respawn", function()
		local priority_target = { name = "priority" }
		local dead_companion = { name = "dead_mastiff" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)
		local original_unit_alive = _G.Unit.alive
		_G.Unit.alive = function(unit)
			if unit == dead_companion then
				return false
			end
			return original_unit_alive(unit)
		end

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if unit == bot_unit and extension_name == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = true,
					companion_units = { dead_companion },
				})
			elseif extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_grenadier",
					tags = { elite = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)
	end)

	it("still normal-pings when a Skitarii bot has a live servo-skull", function()
		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if unit == bot_unit and extension_name == "unit_data_system" then
				return make_bot_unit_data("cryptic")
			elseif unit == bot_unit and extension_name == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = true,
					companion_units = { { name = "servo_skull" } },
				})
			elseif extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_grenadier",
					tags = { elite = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)
	end)

	it("does not normal-ping a target that was recently companion-tagged", function()
		local target = { name = "mutant" }
		local set_contextual_unit_tag_mock = spy.new(function() end)

		reinit_with_debug(false, {
			has_recent_companion_target = function(candidate, fixed_t)
				return candidate == target and fixed_t <= 2.0
			end,
		})

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "cultist_mutant",
					tags = { special = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, {
			perception = {
				priority_target_enemy = target,
			},
		})

		assert.spy(set_contextual_unit_tag_mock).was_not_called()
	end)

	it("holds the current tagged target instead of flipping to a new one", function()
		local priority_target = { name = "priority" }
		local opportunity_target = { name = "opportunity" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
				opportunity_target_enemy = opportunity_target,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)
		local tag_state = {}

		POSITION_LOOKUP[bot_unit] = { x = 0, y = 0, z = 0 }
		POSITION_LOOKUP[priority_target] = { x = 20, y = 0, z = 0 }
		POSITION_LOOKUP[opportunity_target] = { x = 18, y = 0, z = 0 }

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(function()
					return { tag_state[unit] }
				end)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({ tags = { elite = true } })
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					tag_by_id = function()
						return {
							tagger_unit = function()
								return bot_unit
							end,
						}
					end,
					set_contextual_unit_tag = function(_, user_unit, target_unit)
						tag_state[target_unit] = 123
						set_contextual_unit_tag_mock(_, user_unit, target_unit)
					end,
				}
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)
		assert
			.spy(set_contextual_unit_tag_mock)
			.was_called_with(match.is_table(), match.is_ref(bot_unit), match.is_ref(priority_target))

		current_time = 0.1
		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)
	end)

	it("retags the same target after its previous tag expires", function()
		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)
		local tag_state = {}

		POSITION_LOOKUP[bot_unit] = { x = 0, y = 0, z = 0 }
		POSITION_LOOKUP[priority_target] = { x = 20, y = 0, z = 0 }

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(function()
					return { tag_state[unit] }
				end)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({ tags = { elite = true } })
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					tag_by_id = function()
						return {
							tagger_unit = function()
								return bot_unit
							end,
						}
					end,
					set_contextual_unit_tag = function(_, user_unit, target_unit)
						tag_state[target_unit] = 123
						set_contextual_unit_tag_mock(_, user_unit, target_unit)
					end,
				}
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)

		current_time = 0.1
		tag_state[priority_target] = nil
		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(2)
		assert
			.spy(set_contextual_unit_tag_mock)
			.was_called_with(match.is_table(), match.is_ref(bot_unit), match.is_ref(priority_target))
	end)

	it("allows immediate retag when a new target is much closer", function()
		local priority_target = { name = "priority" }
		local opportunity_target = { name = "opportunity" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
				opportunity_target_enemy = opportunity_target,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)
		local tag_state = {}

		POSITION_LOOKUP[bot_unit] = { x = 0, y = 0, z = 0 }
		POSITION_LOOKUP[priority_target] = { x = 20, y = 0, z = 0 }
		POSITION_LOOKUP[opportunity_target] = { x = 10, y = 0, z = 0 }

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(function()
					return { tag_state[unit] }
				end)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({ tags = { elite = true } })
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					tag_by_id = function()
						return {
							tagger_unit = function()
								return bot_unit
							end,
						}
					end,
					set_contextual_unit_tag = function(_, user_unit, target_unit)
						tag_state[target_unit] = 123
						set_contextual_unit_tag_mock(_, user_unit, target_unit)
					end,
				}
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)

		current_time = 0.1
		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(2)
		assert
			.spy(set_contextual_unit_tag_mock)
			.was_called_with(match.is_table(), match.is_ref(bot_unit), match.is_ref(opportunity_target))
	end)

	it("does not tag if no line of sight", function()
		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = false,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({ tags = { elite = true } })
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_not_called()
	end)

	it("does not ping a dormant daemonhost when avoidance is enabled", function()
		local daemonhost = { name = "daemonhost" }
		local blackboard = {
			perception = {
				priority_target_enemy = daemonhost,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.BLACKBOARDS = {
			[daemonhost] = {
				perception = {
					aggro_state = "passive",
				},
			},
		}

		PingSystem.init({
			mod = mod_mock,
			unit_label = tostring,
			debug_log = debug_log_mock,
			debug_enabled = function()
				return true
			end,
			fixed_time = fixed_time_mock,
			bot_slot_for_unit = function()
				return 1
			end,
			is_daemonhost_avoidance_enabled = function()
				return true
			end,
			shared_rules = SharedRules,
			commands_companion = CompanionTag.commands_companion,
		})

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "chaos_daemonhost",
					tags = { monster = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_not_called()
	end)

	it("still pings an aggroed daemonhost when avoidance is enabled", function()
		local daemonhost = { name = "daemonhost" }
		local blackboard = {
			perception = {
				priority_target_enemy = daemonhost,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.BLACKBOARDS = {
			[daemonhost] = {
				perception = {
					aggro_state = "aggroed",
				},
			},
		}

		PingSystem.init({
			mod = mod_mock,
			unit_label = tostring,
			debug_log = debug_log_mock,
			debug_enabled = function()
				return false
			end,
			fixed_time = fixed_time_mock,
			bot_slot_for_unit = function()
				return 1
			end,
			is_daemonhost_avoidance_enabled = function()
				return true
			end,
			shared_rules = SharedRules,
			commands_companion = CompanionTag.commands_companion,
		})

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "chaos_daemonhost",
					tags = { monster = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)
	end)

	it("still treats waking daemonhost stages as dormant even if aggro_state already flipped", function()
		local daemonhost = { name = "daemonhost" }
		local blackboard = {
			perception = {
				priority_target_enemy = daemonhost,
			},
		}
		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.BLACKBOARDS = {
			[daemonhost] = {
				perception = {
					aggro_state = "aggroed",
				},
			},
		}
		game_object_ids[daemonhost] = "daemonhost_go"
		game_object_fields.daemonhost_go = { stage = 5 }

		PingSystem.init({
			mod = mod_mock,
			unit_label = tostring,
			debug_log = debug_log_mock,
			debug_enabled = function()
				return true
			end,
			fixed_time = fixed_time_mock,
			bot_slot_for_unit = function()
				return 1
			end,
			is_daemonhost_avoidance_enabled = function()
				return true
			end,
			shared_rules = SharedRules,
			commands_companion = CompanionTag.commands_companion,
		})

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "chaos_daemonhost",
					tags = { monster = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_not_called()
	end)

	it("pings even if perception_system is missing", function()
		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({ tags = { elite = true } })
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)
	end)

	it("ignores enemy whose breed has no tags field", function()
		local blackboard = {
			perception = {
				priority_target_enemy = { name = "unknown" },
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({})
			elseif extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_not_called()
	end)

	it("ignores regular enemies for tagging in all slots", function()
		local blackboard = {
			perception = {
				priority_target_enemy = { name = "trash1" },
				opportunity_target_enemy = { name = "trash2" },
				urgent_target_enemy = { name = "trash3" },
				target_enemy = { name = "trash4" },
			},
		}

		local set_contextual_unit_tag_mock = spy.new(function() end)

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({ tags = { horde = true } })
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_not_called()
	end)

	it("logs already-tagged suppression once at debug level", function()
		reinit_with_debug(true)

		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension({ 123 })
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_grenadier",
					tags = { elite = true },
				})
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		PingSystem.update(bot_unit, blackboard)

		assert.spy(debug_log_mock).was_called(1)
		assert.spy(debug_log_mock).was_called_with(
			"ping_system_skip:already_tagged:renegade_grenadier",
			0,
			"bot 1 skipped ping for renegade_grenadier (reason: already_tagged)"
		)
	end)

	it("logs no-line-of-sight suppression once at debug level", function()
		reinit_with_debug(true)

		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = false,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "cultist_flamer",
					tags = { special = true },
				})
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		PingSystem.update(bot_unit, blackboard)

		assert.spy(debug_log_mock).was_called(1)
		local expected_msg = "bot 1 skipped ping for cultist_flamer (reason: no_los)"
		assert.spy(debug_log_mock).was_called_with("ping_system_skip:no_los:cultist_flamer", 0, expected_msg)
	end)

	it("logs hold-last-tag suppression once at debug level", function()
		reinit_with_debug(true)

		local priority_target = { name = "priority" }
		local opportunity_target = { name = "opportunity" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
				opportunity_target_enemy = opportunity_target,
			},
		}

		local tag_state = {}
		local set_contextual_unit_tag_mock = spy.new(function() end)

		POSITION_LOOKUP[bot_unit] = { x = 0, y = 0, z = 0 }
		POSITION_LOOKUP[priority_target] = { x = 20, y = 0, z = 0 }
		POSITION_LOOKUP[opportunity_target] = { x = 18, y = 0, z = 0 }

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(function()
					return { tag_state[unit] }
				end)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = unit == priority_target and "renegade_grenadier" or "cultist_flamer",
					tags = { elite = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					tag_by_id = function()
						return {
							tagger_unit = function()
								return bot_unit
							end,
						}
					end,
					set_contextual_unit_tag = function(_, user_unit, target_unit)
						tag_state[target_unit] = 123
						set_contextual_unit_tag_mock(_, user_unit, target_unit)
					end,
				}
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		PingSystem.update(bot_unit, blackboard)

		assert.spy(set_contextual_unit_tag_mock).was_called(1)
		assert.spy(debug_log_mock).was_called_with(
			"ping_system_skip:hold_last_tag:cultist_flamer",
			0,
			"bot 1 skipped ping for cultist_flamer (reason: hold_last_tag)"
		)
	end)

	it("logs failure-backoff suppression once at debug level", function()
		reinit_with_debug(true)

		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_grenadier",
					tags = { elite = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					set_contextual_unit_tag = function()
						error("boom")
					end,
				}
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		current_time = 0.1
		PingSystem.update(bot_unit, blackboard)

		assert
			.spy(debug_log_mock)
			.was_called_with("ping_system_skip:failure_backoff", 0.1, "bot 1 skipped pinging (reason: failure_backoff)")
	end)

	it("records a failure and backs off when the engine accepts the call but creates no tag", function()
		reinit_with_debug(true)

		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		local tag_state = {}
		local engine_accepts = false
		local set_contextual_unit_tag_mock = spy.new(function(_, _user_unit, target_unit)
			-- The server-side set_tag rejects a tag from a tagger that is not looking at
			-- the target with only a Log.warning (smart_tag_system.lua:270-272).
			if engine_accepts then
				tag_state[target_unit] = 77
			end
		end)

		_G.ScriptUnit.has_extension = function(unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(function()
					return { tag_state[unit] }
				end)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_grenadier",
					tags = { elite = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					set_contextual_unit_tag = set_contextual_unit_tag_mock,
					tag_by_id = function()
						return {
							tagger_unit = function()
								return bot_unit
							end,
						}
					end,
				}
			end
			return nil
		end

		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)
		assert.spy(debug_log_mock).was_called_with(
			"ping_system_rejected:" .. tostring(bot_unit),
			0,
			"bot 1 ping for renegade_grenadier rejected by engine (no tag created, reason: priority_target_enemy)"
		)

		current_time = 0.1
		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(1)

		engine_accepts = true
		current_time = 2.1
		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(2)
		assert
			.spy(debug_log_mock)
			.was_called_with(
				"ping_system:" .. tostring(bot_unit),
				2.1,
				"bot 1 pinged renegade_grenadier (reason: priority_target_enemy)"
			)

		current_time = 2.2
		PingSystem.update(bot_unit, blackboard)
		assert.spy(set_contextual_unit_tag_mock).was_called(2)
		assert.spy(mod_mock.warning).was_not_called()
	end)

	it("warns once when smart_tag_system lookup fails", function()
		local priority_target = { name = "priority" }
		local blackboard = {
			perception = {
				priority_target_enemy = priority_target,
			},
		}

		_G.ScriptUnit.has_extension = function(_unit, extension_name)
			if extension_name == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			elseif extension_name == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			elseif extension_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_grenadier",
					tags = { elite = true },
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function()
			error("missing smart tag system")
		end

		PingSystem.update(bot_unit, blackboard)
		current_time = 0.1
		PingSystem.update(bot_unit, blackboard)

		assert.spy(mod_mock.warning).was_called(1)
	end)

	-- The server drops a breed tag whose tagger does not face it
	-- (smart_tag_system.lua:62-104, :271-273); the gate is companion_tag's mirror of that test.
	describe("facing gate", function()
		local behind, ahead, bot_rotation, set_contextual_unit_tag_mock
		local vec_mt = {}
		local function vec(x, y, z)
			return setmetatable({ x = x, y = y, z = z }, vec_mt)
		end
		vec_mt.__sub = function(a, b)
			return vec(a.x - b.x, a.y - b.y, a.z - b.z)
		end

		before_each(function()
			reinit_with_debug(true, { tagger_faces_target = CompanionTag.tagger_faces_target })
			behind = { name = "behind" }
			ahead = { name = "ahead" }
			bot_rotation = { forward = vec(1, 0, 0) }
			local positions = {
				[bot_unit] = vec(0, 0, 0),
				[behind] = vec(-10, 0, 0),
				[ahead] = vec(10, 0, 0),
			}

			_G.Unit.get_data = function(unit, key)
				if key == "smart_tag_target_type" and (unit == behind or unit == ahead) then
					return "breed"
				end
				return nil
			end
			_G.Unit.world_position = function(unit, node)
				assert.equals(1, node)
				return positions[unit]
			end
			_G.Vector3.flat = function(v)
				return vec(v.x, v.y, 0)
			end
			_G.Vector3.length = function(v)
				return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
			end
			_G.Vector3.normalize = function(v)
				local length = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
				return vec(v.x / length, v.y / length, v.z / length)
			end
			_G.Vector3.dot = function(a, b)
				return a.x * b.x + a.y * b.y + a.z * b.z
			end
			_G.Quaternion = {
				forward = function(rotation)
					return rotation.forward
				end,
			}

			_G.ScriptUnit.has_extension = function(unit, extension_name)
				if unit == bot_unit then
					if extension_name == "unit_data_system" then
						return test_helper.make_player_unit_data_extension({
							first_person = { rotation = bot_rotation },
						})
					end
					return nil
				end
				if extension_name == "smart_tag_system" then
					return test_helper.make_smart_tag_extension(function()
						return {}
					end)
				elseif extension_name == "perception_system" then
					return test_helper.make_minion_perception_extension({ has_line_of_sight = true })
				elseif extension_name == "unit_data_system" then
					return test_helper.make_minion_unit_data_extension({
						name = "renegade_grenadier",
						tags = { elite = true },
					})
				end
				return nil
			end

			set_contextual_unit_tag_mock = spy.new(function() end)
			_G.Managers.state.extension.system = function(_, system_name)
				if system_name == "smart_tag_system" then
					return { set_contextual_unit_tag = set_contextual_unit_tag_mock }
				end
				return nil
			end
		end)

		after_each(function()
			_G.Quaternion = nil
		end)

		it("skips a higher-priority target behind the bot and pings the one it faces", function()
			PingSystem.update(bot_unit, {
				perception = { priority_target_enemy = behind, opportunity_target_enemy = ahead },
			})

			assert.spy(set_contextual_unit_tag_mock).was_called(1)
			assert
				.spy(set_contextual_unit_tag_mock)
				.was_called_with(match.is_table(), match.is_ref(bot_unit), match.is_ref(ahead))
			assert.spy(debug_log_mock).was_called_with(
				"ping_system_skip:not_facing:renegade_grenadier",
				0,
				"bot 1 skipped ping for renegade_grenadier (reason: not_facing)"
			)
		end)

		it("sends nothing while the bot faces away and pings once it turns, without a failure backoff", function()
			local blackboard = { perception = { priority_target_enemy = behind } }

			PingSystem.update(bot_unit, blackboard)
			assert.spy(set_contextual_unit_tag_mock).was_not_called()

			current_time = 0.1
			bot_rotation.forward = vec(-1, 0, 0)
			PingSystem.update(bot_unit, blackboard)

			assert.spy(set_contextual_unit_tag_mock).was_called(1)
			assert
				.spy(set_contextual_unit_tag_mock)
				.was_called_with(match.is_table(), match.is_ref(bot_unit), match.is_ref(behind))
		end)
	end)
end)

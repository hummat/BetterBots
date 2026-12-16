local CompanionTag = require("scripts.mods.BetterBots.companion_tag")
local test_helper = require("tests.test_helper")
local SharedRules = dofile("scripts/mods/BetterBots/shared_rules.lua")

-- PlayerUnitDataExtension.archetype_name (player_unit_data_extension.lua:815-820).
local function make_bot_unit_data(archetype_name, components)
	return test_helper.make_player_unit_data_extension(components or {}, {
		archetype_name = function()
			return archetype_name
		end,
	})
end

describe("companion_tag", function()
	local mod_mock, debug_log_mock, fixed_time_mock, bot_unit
	local current_time = 0
	local game_object_ids, game_object_fields

	local function reinit(opts)
		opts = opts or {}
		CompanionTag.init({
			mod = mod_mock,
			unit_label = tostring,
			debug_log = debug_log_mock,
			debug_enabled = function()
				return opts.debug or false
			end,
			fixed_time = fixed_time_mock,
			bot_slot_for_unit = opts.bot_slot_for_unit or function()
				return 1
			end,
			shared_rules = SharedRules,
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

		reinit()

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

	-- Helper: set up a bot with companion_spawner_extension
	local function setup_arbites_bot(has_companion)
		_G.ScriptUnit.has_extension = function(unit, ext)
			if unit == bot_unit and ext == "unit_data_system" then
				return make_bot_unit_data("adamant")
			end
			if unit == bot_unit and ext == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = has_companion,
					companion_units = has_companion and { { name = "cyber_mastiff" } } or nil,
				})
			end
			return nil
		end
	end

	-- Helper: set up full environment with targets and smart_tag_system
	local function setup_full_env(opts)
		opts = opts or {}
		local companion_unit = opts.companion_unit or { name = "cyber_mastiff" }
		local existing_companion_tags = opts.existing_companion_tags or {}
		-- Accepted contextual commands register the companion template on the target.
		local set_tag_mock = spy.new(function(_, _template_name, _tagger_unit, target_unit)
			existing_companion_tags[target_unit] = 1000
		end)

		_G.ScriptUnit.has_extension = function(unit, ext)
			if unit == bot_unit and ext == "unit_data_system" then
				return make_bot_unit_data(opts.archetype or "adamant")
			end
			if unit == bot_unit and ext == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = true,
					companion_units = { companion_unit },
				})
			end
			if ext == "unit_data_system" then
				local breed = opts.breeds and opts.breeds[unit]
				if breed then
					return test_helper.make_minion_unit_data_extension(breed)
				end
				return nil
			end
			if ext == "smart_tag_system" then
				return test_helper.make_smart_tag_extension({ existing_companion_tags[unit] })
			end
			if ext == "perception_system" then
				local has_los = opts.has_los
				if opts.has_los_by_unit and opts.has_los_by_unit[unit] ~= nil then
					has_los = opts.has_los_by_unit[unit]
				end
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = has_los ~= false,
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					set_contextual_unit_tag = function(self, tagger, target, double)
						assert.is_true(double)
						set_tag_mock(self, "enemy_companion_target", tagger, target, nil)
					end,
					unit_tag_ids = function(_, target)
						return { existing_companion_tags[target] }
					end,
					tag_by_id = function()
						return {
							template = function()
								return { name = "enemy_companion_target" }
							end,
						}
					end,
				}
			end
			return nil
		end

		return set_tag_mock, companion_unit
	end

	-- ── Guard checks ──────────────────────────────────────────────

	it("does nothing when bot has no companion_spawner_extension", function()
		-- ScriptUnit.has_extension returns nil for all (default stub)
		local blackboard = {
			perception = {
				priority_target_enemy = { name = "elite" },
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		-- Should not crash, should not call anything
	end)

	it("does nothing when bot has no live companion", function()
		setup_arbites_bot(false)

		local blackboard = {
			perception = {
				priority_target_enemy = { name = "elite" },
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		-- Should exit early, no crash
	end)

	it("does nothing when blackboard has no perception", function()
		setup_arbites_bot(true)
		CompanionTag.update(bot_unit, {})
	end)

	it("does not place the Arbites companion order for a Skitarii bot with a live servo-skull", function()
		reinit({ debug = true })
		local elite = { name = "elite_unit" }
		local set_tag_mock = setup_full_env({
			archetype = "cryptic",
			companion_unit = { name = "servo_skull" },
			breeds = {
				[elite] = { name = "renegade_captain", tags = { elite = true } },
			},
		})

		CompanionTag.update(bot_unit, {
			perception = {
				priority_target_enemy = elite,
			},
		})

		assert.spy(set_tag_mock).was_not_called()
		assert.is_false(CompanionTag.commands_companion(bot_unit))
		assert.spy(debug_log_mock).was_called_with(
			"companion_tag:wrong_archetype:" .. tostring(bot_unit),
			current_time,
			"companion tag skipped for archetype cryptic"
		)
	end)

	it("reports that an Arbites bot with a live companion takes companion orders", function()
		setup_arbites_bot(true)
		assert.is_true(CompanionTag.commands_companion(bot_unit))

		setup_arbites_bot(false)
		assert.is_false(CompanionTag.commands_companion(bot_unit))
	end)

	it("does nothing when no taggable target in any slot", function()
		local set_tag_mock = setup_full_env({
			breeds = {},
		})

		local blackboard = {
			perception = {
				priority_target_enemy = { name = "trash" },
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_not_called()
	end)

	it("does nothing when target is not elite/special/monster", function()
		local trash = { name = "trash_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[trash] = { name = "poxwalker", tags = { horde = true } },
			},
		})

		local blackboard = {
			perception = {
				priority_target_enemy = trash,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_not_called()
	end)

	it("does not companion-tag a target without line of sight", function()
		local gunner = { name = "gunner_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[gunner] = { name = "chaos_ogryn_gunner", tags = { elite = true } },
			},
			has_los_by_unit = {
				[gunner] = false,
			},
		})

		local blackboard = {
			perception = {
				priority_target_enemy = gunner,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_not_called()
	end)

	it("does not companion-tag while waiting for companion respawn", function()
		local elite = { name = "elite_unit" }
		local dead_companion = { name = "dead_mastiff" }
		local set_tag_mock = spy.new(function() end)
		local original_unit_alive = _G.Unit.alive
		_G.Unit.alive = function(unit)
			if unit == dead_companion then
				return false
			end
			return original_unit_alive(unit)
		end

		_G.ScriptUnit.has_extension = function(unit, ext)
			if unit == bot_unit and ext == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = true,
					companion_units = { dead_companion },
				})
			end
			if ext == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_captain",
					tags = { elite = true },
				})
			end
			if ext == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			end
			if ext == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					set_tag = set_tag_mock,
					unit_tag_ids = function()
						return nil
					end,
				}
			end
			return nil
		end

		CompanionTag.update(bot_unit, {
			perception = {
				priority_target_enemy = elite,
			},
		})
		assert.spy(set_tag_mock).was_not_called()
	end)

	it("marks a successfully commanded target as recently companion-tagged", function()
		local mutant = { name = "mutant_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[mutant] = { name = "cultist_mutant", tags = { special = true } },
			},
		})

		CompanionTag.update(bot_unit, {
			perception = {
				priority_target_enemy = mutant,
			},
		})

		assert.spy(set_tag_mock).was_called(1)
		assert.is_true(CompanionTag.is_recent_command_target(mutant, current_time))

		current_time = current_time + 2.1
		assert.is_false(CompanionTag.is_recent_command_target(mutant, current_time))
	end)

	it("uses per-bot throttle keys for skipped companion-tag logs", function()
		local second_bot = { name = "bot_unit_two" }
		local gunner = { name = "gunner_unit" }

		reinit({
			debug = true,
			bot_slot_for_unit = function(unit)
				if unit == second_bot then
					return 2
				end

				return 1
			end,
		})

		_G.ScriptUnit.has_extension = function(unit, ext)
			if (unit == bot_unit or unit == second_bot) and ext == "unit_data_system" then
				return make_bot_unit_data("adamant")
			end
			if (unit == bot_unit or unit == second_bot) and ext == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = true,
					companion_units = { { name = "cyber_mastiff" } },
				})
			end
			if unit == gunner and ext == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "chaos_ogryn_gunner",
					tags = { elite = true },
				})
			end
			if unit == gunner and ext == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			end
			if unit == gunner and ext == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = false,
				})
			end

			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					set_tag = spy.new(function() end),
					unit_tag_ids = function()
						return nil
					end,
				}
			end

			return nil
		end

		local blackboard = {
			perception = {
				priority_target_enemy = gunner,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		CompanionTag.update(second_bot, blackboard)

		assert.spy(debug_log_mock).was_called(2)
		assert.spy(debug_log_mock).was_called_with(
			"companion_tag_skip:no_los:chaos_ogryn_gunner:" .. tostring(bot_unit),
			current_time,
			"bot 1 skipped companion tag for chaos_ogryn_gunner (reason: no_los)"
		)
		assert.spy(debug_log_mock).was_called_with(
			"companion_tag_skip:no_los:chaos_ogryn_gunner:" .. tostring(second_bot),
			current_time,
			"bot 2 skipped companion tag for chaos_ogryn_gunner (reason: no_los)"
		)
	end)

	-- ── Target selection ──────────────────────────────────────────

	it("tags highest-priority elite target with companion-command tag", function()
		local elite = { name = "elite_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[elite] = { name = "renegade_captain", tags = { elite = true } },
			},
		})

		local blackboard = {
			perception = {
				priority_target_enemy = elite,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_called(1)
		assert
			.spy(set_tag_mock)
			.was_called_with(match.is_table(), "enemy_companion_target", match.is_ref(bot_unit), match.is_ref(elite), nil)
	end)

	it("tags specials", function()
		local special = { name = "special_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[special] = { name = "cultist_flamer", tags = { special = true } },
			},
		})

		local blackboard = {
			perception = {
				priority_target_enemy = special,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_called(1)
	end)

	it("tags monsters", function()
		local monster = { name = "monster_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[monster] = { name = "chaos_spawn", tags = { monster = true } },
			},
		})

		local blackboard = {
			perception = {
				priority_target_enemy = monster,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_called(1)
	end)

	it("does not companion-tag a dormant daemonhost when avoidance is enabled", function()
		local daemonhost = { name = "daemonhost_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[daemonhost] = { name = "chaos_daemonhost", tags = { monster = true } },
			},
		})

		_G.BLACKBOARDS = {
			[daemonhost] = {
				perception = {
					aggro_state = "passive",
				},
			},
		}

		CompanionTag.init({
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
		})

		local blackboard = {
			perception = {
				priority_target_enemy = daemonhost,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_not_called()
	end)

	it("still companion-tags an aggroed daemonhost when avoidance is enabled", function()
		local daemonhost = { name = "daemonhost_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[daemonhost] = { name = "chaos_daemonhost", tags = { monster = true } },
			},
		})

		_G.BLACKBOARDS = {
			[daemonhost] = {
				perception = {
					aggro_state = "aggroed",
				},
			},
		}

		CompanionTag.init({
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
		})

		local blackboard = {
			perception = {
				priority_target_enemy = daemonhost,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_called(1)
	end)

	it("still treats waking daemonhost stages as dormant even if aggro_state already flipped", function()
		local daemonhost = { name = "daemonhost_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[daemonhost] = { name = "chaos_daemonhost", tags = { monster = true } },
			},
		})

		_G.BLACKBOARDS = {
			[daemonhost] = {
				perception = {
					aggro_state = "aggroed",
				},
			},
		}
		game_object_ids[daemonhost] = "daemonhost_go"
		game_object_fields.daemonhost_go = { stage = 5 }

		CompanionTag.init({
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
		})

		local blackboard = {
			perception = {
				priority_target_enemy = daemonhost,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_not_called()
	end)

	it("follows ping slot priority order", function()
		local low = { name = "low_priority" }
		local high = { name = "high_priority" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[low] = { name = "renegade_sniper", tags = { special = true } },
				[high] = { name = "renegade_captain", tags = { elite = true } },
			},
		})

		local blackboard = {
			perception = {
				priority_target_enemy = high,
				target_enemy = low,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert
			.spy(set_tag_mock)
			.was_called_with(match.is_table(), "enemy_companion_target", match.is_ref(bot_unit), match.is_ref(high), nil)
	end)

	it("falls back to next slot if top priority target is already companion-tagged", function()
		local tagged = { name = "already_tagged" }
		local untagged = { name = "untagged" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[tagged] = { name = "renegade_captain", tags = { elite = true } },
				[untagged] = { name = "renegade_sniper", tags = { special = true } },
			},
			existing_companion_tags = {
				[tagged] = 999,
			},
		})

		local blackboard = {
			perception = {
				priority_target_enemy = tagged,
				opportunity_target_enemy = untagged,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert
			.spy(set_tag_mock)
			.was_called_with(match.is_table(), "enemy_companion_target", match.is_ref(bot_unit), match.is_ref(untagged), nil)
	end)

	-- ── Dedup / hold ──────────────────────────────────────────────

	it("does not re-tag the same target on consecutive ticks", function()
		local elite = { name = "elite_unit" }
		local set_tag_mock = setup_full_env({
			breeds = {
				[elite] = { name = "renegade_captain", tags = { elite = true } },
			},
		})

		POSITION_LOOKUP[bot_unit] = { x = 0, y = 0, z = 0 }
		POSITION_LOOKUP[elite] = { x = 10, y = 0, z = 0 }

		local blackboard = {
			perception = {
				priority_target_enemy = elite,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_called(1)

		current_time = 0.1
		CompanionTag.update(bot_unit, blackboard)
		-- Should not re-tag — already companion-tagged
		assert.spy(set_tag_mock).was_called(1)
	end)

	it("uses the engine override interaction when upgrading an existing normal tag to companion order", function()
		local elite = { name = "elite_unit" }
		local set_tag_mock = spy.new(function() end)
		local trigger_tag_interaction_mock = spy.new(function(_, id)
			return id == 123
		end)

		_G.ScriptUnit.has_extension = function(unit, ext)
			if unit == bot_unit and ext == "unit_data_system" then
				return make_bot_unit_data("adamant")
			end
			if unit == bot_unit and ext == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = true,
					companion_units = { { name = "cyber_mastiff" } },
				})
			end
			if unit == elite and ext == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_captain",
					tags = { elite = true },
				})
			end
			if unit == elite and ext == "smart_tag_system" then
				return test_helper.make_smart_tag_extension({ 101, 123 })
			end
			if unit == elite and ext == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					set_tag = set_tag_mock,
					trigger_tag_interaction = trigger_tag_interaction_mock,
					unit_tag_ids = function(_, target)
						return target == elite and { 101, 123 } or {}
					end,
					tag_by_id = function()
						return {
							template = function()
								return { name = "enemy_over_here" }
							end,
						}
					end,
				}
			end
			return nil
		end

		CompanionTag.update(bot_unit, {
			perception = {
				priority_target_enemy = elite,
			},
		})

		assert.spy(trigger_tag_interaction_mock).was_called(2)
		assert
			.spy(trigger_tag_interaction_mock)
			.was_called_with(match.is_table(), 123, match.is_ref(bot_unit), match.is_ref(elite), true)
		assert.spy(set_tag_mock).was_not_called()
	end)

	it("holds the current companion tag during the minimum hold window", function()
		local current_target = { name = "current_target" }
		local lower_priority_target = { name = "lower_priority_target" }
		local existing_tags = {}
		local set_tag_mock = setup_full_env({
			breeds = {
				[current_target] = { name = "renegade_captain", tags = { elite = true } },
				[lower_priority_target] = { name = "renegade_sniper", tags = { special = true } },
			},
			existing_companion_tags = existing_tags,
		})

		CompanionTag.update(bot_unit, {
			perception = {
				priority_target_enemy = current_target,
			},
		})
		assert.spy(set_tag_mock).was_called(1)

		existing_tags[current_target] = 123
		current_time = 0.5

		CompanionTag.update(bot_unit, {
			perception = {
				priority_target_enemy = current_target,
				target_enemy = lower_priority_target,
			},
		})

		assert.spy(set_tag_mock).was_called(1)
	end)

	it("allows an early retag when a strictly higher-priority target appears", function()
		local current_target = { name = "current_target" }
		local higher_priority_target = { name = "higher_priority_target" }
		local existing_tags = {}
		local set_tag_mock = setup_full_env({
			breeds = {
				[current_target] = { name = "renegade_sniper", tags = { special = true } },
				[higher_priority_target] = { name = "chaos_ogryn_executor", tags = { elite = true } },
			},
			existing_companion_tags = existing_tags,
		})

		CompanionTag.update(bot_unit, {
			perception = {
				target_enemy = current_target,
			},
		})
		assert.spy(set_tag_mock).was_called(1)

		existing_tags[current_target] = 123
		current_time = 0.5

		CompanionTag.update(bot_unit, {
			perception = {
				priority_target_enemy = higher_priority_target,
				target_enemy = current_target,
			},
		})

		assert.spy(set_tag_mock).was_called(2)
		assert
			.spy(set_tag_mock)
			.was_called_with(
				match.is_table(),
				"enemy_companion_target",
				match.is_ref(bot_unit),
				match.is_ref(higher_priority_target),
				nil
			)
	end)

	it("allows a lower-priority retag after the hold window expires", function()
		local current_target = { name = "current_target" }
		local lower_priority_target = { name = "lower_priority_target" }
		local existing_tags = {}
		local set_tag_mock = setup_full_env({
			breeds = {
				[current_target] = { name = "renegade_captain", tags = { elite = true } },
				[lower_priority_target] = { name = "renegade_sniper", tags = { special = true } },
			},
			existing_companion_tags = existing_tags,
		})

		CompanionTag.update(bot_unit, {
			perception = {
				priority_target_enemy = current_target,
			},
		})
		assert.spy(set_tag_mock).was_called(1)

		existing_tags[current_target] = 123
		current_time = 2.5

		CompanionTag.update(bot_unit, {
			perception = {
				priority_target_enemy = current_target,
				target_enemy = lower_priority_target,
			},
		})

		assert.spy(set_tag_mock).was_called(2)
		assert
			.spy(set_tag_mock)
			.was_called_with(
				match.is_table(),
				"enemy_companion_target",
				match.is_ref(bot_unit),
				match.is_ref(lower_priority_target),
				nil
			)
	end)

	-- ── Failure backoff ───────────────────────────────────────────

	it("backs off after set_tag failure", function()
		local elite = { name = "elite_unit" }
		local call_count = 0

		setup_full_env({
			breeds = {
				[elite] = { name = "renegade_captain", tags = { elite = true } },
			},
		})

		-- Override to make set_tag fail
		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					set_contextual_unit_tag = function()
						call_count = call_count + 1
						error("boom")
					end,
					unit_tag_ids = function()
						return nil
					end,
				}
			end
			return nil
		end

		local blackboard = {
			perception = {
				priority_target_enemy = elite,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.equals(1, call_count)

		-- Immediate retry should be suppressed by backoff
		current_time = 0.5
		CompanionTag.update(bot_unit, blackboard)
		assert.equals(1, call_count)

		-- After backoff expires, should retry
		current_time = 3.0
		CompanionTag.update(bot_unit, blackboard)
		assert.equals(2, call_count)
	end)

	it("records a failure and backs off when set_tag returns without creating a tag", function()
		local elite = { name = "elite_unit" }
		local set_tag_mock = spy.new(function() end)

		setup_full_env({
			breeds = {
				[elite] = { name = "renegade_captain", tags = { elite = true } },
			},
		})

		_G.Managers.state.extension.system = function(_, system_name)
			if system_name == "smart_tag_system" then
				return {
					set_contextual_unit_tag = set_tag_mock,
					unit_tag_ids = function()
						return nil
					end,
				}
			end
			return nil
		end

		local blackboard = {
			perception = {
				priority_target_enemy = elite,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_called(1)
		assert.is_false(CompanionTag.is_recent_command_target(elite, current_time))

		current_time = 0.1
		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_called(1)

		current_time = 2.1
		CompanionTag.update(bot_unit, blackboard)
		assert.spy(set_tag_mock).was_called(2)
		assert.spy(mod_mock.warning).was_not_called()
	end)

	describe("engine view check before replacing a tag", function()
		local elite, human_unit, tags, trigger_tag_interaction_mock, set_tag_mock
		local vec_mt = {}
		local function vec(x, y, z)
			return setmetatable({ x = x, y = y, z = z }, vec_mt)
		end
		vec_mt.__sub = function(a, b)
			return vec(a.x - b.x, a.y - b.y, a.z - b.z)
		end

		local function setup_view_env(bot_forward)
			elite = { name = "elite_unit" }
			human_unit = { name = "human_player" }
			local positions = {
				[bot_unit] = vec(0, 0, 0),
				[elite] = vec(10, 0, 0),
			}
			tags = {
				[elite] = { tagger = human_unit, template_name = "enemy_over_here" },
			}

			_G.Unit.get_data = function(unit, key)
				if unit == elite and key == "smart_tag_target_type" then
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

			_G.ScriptUnit.has_extension = function(unit, ext)
				if unit == bot_unit and ext == "companion_spawner_system" then
					return test_helper.make_companion_spawner_extension({
						should_have_companion = true,
						companion_units = { { name = "cyber_mastiff" } },
					})
				end
				if unit == bot_unit and ext == "unit_data_system" then
					return make_bot_unit_data("adamant", {
						first_person = { rotation = { forward = bot_forward } },
					})
				end
				if unit == elite and ext == "unit_data_system" then
					return test_helper.make_minion_unit_data_extension({
						name = "renegade_captain",
						tags = { elite = true },
					})
				end
				if unit == elite and ext == "smart_tag_system" then
					return test_helper.make_smart_tag_extension(function()
						return tags[elite] and { 123 } or {}
					end)
				end
				if unit == elite and ext == "perception_system" then
					return test_helper.make_minion_perception_extension({
						has_line_of_sight = true,
					})
				end
				return nil
			end

			set_tag_mock = spy.new(function() end)
			-- Engine replace path for a can_override template (smart_tag_system.lua:341-355,
			-- 284-288): cancel the existing tag, then set_tag, which applies the view check.
			trigger_tag_interaction_mock = spy.new(function(_, _tag_id, interactor_unit, target_unit)
				tags[target_unit] = nil
				local to_target = positions[target_unit] - positions[interactor_unit]
				local length = math.sqrt(to_target.x * to_target.x + to_target.y * to_target.y)
				local dot = (bot_forward.x * to_target.x + bot_forward.y * to_target.y) / length
				if dot >= 0.75 then
					tags[target_unit] = { tagger = interactor_unit, template_name = "enemy_companion_target" }
				end
				return true
			end)

			_G.Managers.state.extension.system = function(_, system_name)
				if system_name == "smart_tag_system" then
					return {
						set_tag = set_tag_mock,
						trigger_tag_interaction = trigger_tag_interaction_mock,
						unit_tag_ids = function(_, target_unit)
							return tags[target_unit] and { 123 } or {}
						end,
						tag_by_id = function()
							local tag = tags[elite]
							if not tag then
								return nil
							end
							return {
								template = function()
									return { name = tag.template_name }
								end,
								tagger_unit = function()
									return tag.tagger
								end,
							}
						end,
					}
				end
				return nil
			end
		end

		after_each(function()
			_G.Quaternion = nil
		end)

		it("keeps a human tag and does not retry next frame when the bot is not facing the target", function()
			reinit({ debug = true })
			setup_view_env(vec(0, 1, 0))

			local blackboard = {
				perception = {
					priority_target_enemy = elite,
				},
			}

			CompanionTag.update(bot_unit, blackboard)

			assert.spy(trigger_tag_interaction_mock).was_not_called()
			assert.spy(set_tag_mock).was_not_called()
			assert.is_table(tags[elite])
			assert.equals(human_unit, tags[elite].tagger)
			assert.equals("enemy_over_here", tags[elite].template_name)
			assert.is_false(CompanionTag.is_recent_command_target(elite, current_time))
			assert.spy(debug_log_mock).was_called_with(
				"companion_tag_not_facing:" .. tostring(bot_unit),
				0,
				"bot 1 deferred companion tag on renegade_captain (not facing target; engine would reject)"
			)

			current_time = 0.1
			CompanionTag.update(bot_unit, blackboard)

			assert.spy(trigger_tag_interaction_mock).was_not_called()
			assert.spy(set_tag_mock).was_not_called()
			assert.equals(human_unit, tags[elite].tagger)
		end)

		it("replaces the human tag and records success when the bot faces the target", function()
			setup_view_env(vec(1, 0, 0))

			local blackboard = {
				perception = {
					priority_target_enemy = elite,
				},
			}

			CompanionTag.update(bot_unit, blackboard)

			assert.spy(trigger_tag_interaction_mock).was_called(1)
			assert
				.spy(trigger_tag_interaction_mock)
				.was_called_with(match.is_table(), 123, match.is_ref(bot_unit), match.is_ref(elite), true)
			assert.equals("enemy_companion_target", tags[elite].template_name)
			assert.is_true(CompanionTag.is_recent_command_target(elite, current_time))

			current_time = 0.1
			CompanionTag.update(bot_unit, blackboard)

			assert.spy(trigger_tag_interaction_mock).was_called(1)
		end)
	end)

	-- ── Managers.state nil safety ─────────────────────────────────

	it("does not crash when Managers.state is nil", function()
		_G.Managers.state = nil
		local elite = { name = "elite_unit" }

		_G.ScriptUnit.has_extension = function(unit, ext)
			if unit == bot_unit and ext == "unit_data_system" then
				return make_bot_unit_data("adamant")
			end
			if unit == bot_unit and ext == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = true,
					companion_units = { { name = "dog" } },
				})
			end
			if ext == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_captain",
					tags = { elite = true },
				})
			end
			return nil
		end

		local blackboard = {
			perception = {
				priority_target_enemy = elite,
			},
		}

		-- Should not crash
		CompanionTag.update(bot_unit, blackboard)
	end)

	-- ── Debug logging ─────────────────────────────────────────────

	it("logs successful companion tag at debug level", function()
		reinit({ debug = true })

		local elite = { name = "elite_unit" }
		setup_full_env({
			breeds = {
				[elite] = { name = "renegade_captain", tags = { elite = true } },
			},
		})

		local blackboard = {
			perception = {
				priority_target_enemy = elite,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		assert.spy(debug_log_mock).was_called()
	end)

	it("warns once when smart_tag_system lookup fails", function()
		local elite = { name = "elite_unit" }

		_G.ScriptUnit.has_extension = function(unit, ext)
			if unit == bot_unit and ext == "unit_data_system" then
				return make_bot_unit_data("adamant")
			end
			if unit == bot_unit and ext == "companion_spawner_system" then
				return test_helper.make_companion_spawner_extension({
					should_have_companion = true,
					companion_units = { { name = "dog" } },
				})
			end
			if ext == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension({
					name = "renegade_captain",
					tags = { elite = true },
				})
			end
			if ext == "smart_tag_system" then
				return test_helper.make_smart_tag_extension(nil)
			end
			if ext == "perception_system" then
				return test_helper.make_minion_perception_extension({
					has_line_of_sight = true,
				})
			end
			return nil
		end

		_G.Managers.state.extension.system = function()
			error("missing smart_tag_system")
		end

		local blackboard = {
			perception = {
				priority_target_enemy = elite,
			},
		}

		CompanionTag.update(bot_unit, blackboard)
		current_time = 3.0
		CompanionTag.update(bot_unit, blackboard)

		assert.spy(mod_mock.warning).was_called(1)
	end)

	describe("Skitarii servo-skull tag", function()
		local SKULL_ABILITY_PATH = "scripts/utilities/companion/companion_servo_skull_ability"
		local skull, elite, mastiff
		local tag_enabled, combat_charge_ok, skull_can_shoot, has_hack_skull
		local placed, saved_blackboards

		local function init_with_tag_setting()
			CompanionTag.init({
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
				shared_rules = SharedRules,
				is_servo_skull_tag_enabled = function()
					return tag_enabled
				end,
			})
		end

		local function setup_bot(archetype, companion_unit)
			local tags_by_target = {}
			placed = {}
			_G.ScriptUnit.has_extension = function(unit, ext)
				if unit == bot_unit then
					if ext == "unit_data_system" then
						return make_bot_unit_data(archetype)
					end
					if ext == "companion_spawner_system" then
						return test_helper.make_companion_spawner_extension({
							companion_units = { companion_unit },
							overrides = {
								-- spawned_unit_lookup(cryptic_servo_skull_hack) as in
								-- cryptic_double_tag_templates.lua:107
								spawned_unit_lookup = function(_, rule)
									return rule == "cryptic_servo_skull_hack" and has_hack_skull and skull or nil
								end,
							},
						})
					end
					if ext == "ability_system" then
						return test_helper.make_player_ability_extension({
							overrides = {
								has_enough_ability_charge_percentage = function(_, ability_type, percentage)
									assert.equals("combat_ability", ability_type)
									assert.equals(0.25, percentage)
									return combat_charge_ok
								end,
							},
						})
					end
					if ext == "talent_system" then
						return test_helper.make_player_talent_extension({
							special_rules = { cryptic_servo_skull_improved_tagging = true },
						})
					end
					return nil
				end
				if unit == elite and ext == "unit_data_system" then
					return test_helper.make_minion_unit_data_extension({
						name = "renegade_captain",
						tags = { elite = true },
					})
				end
				return nil
			end

			_G.Managers.state.extension.system = function(_, system_name)
				if system_name ~= "smart_tag_system" then
					return nil
				end
				return {
					-- The contextual double tag resolves per archetype
					-- (cryptic_double_tag_settings.lua:4-38, adamant_double_tag_settings).
					set_contextual_unit_tag = function(_, tagger, target, double)
						assert.is_true(double)
						local template_name = archetype == "cryptic" and "servo_skull_enemy_companion_target"
							or "enemy_companion_target"
						placed[#placed + 1] = { tagger = tagger, target = target, template = template_name }
						tags_by_target[target] = template_name
						if archetype == "cryptic" then
							-- start_shooting_ability (companion_servo_skull_ability.lua:492-499)
							BLACKBOARDS[skull].whistle.current_target = target
						end
					end,
					unit_tag_ids = function(_, target)
						return tags_by_target[target] and { 1 } or {}
					end,
					tag_by_id = function(_, _id)
						local name = tags_by_target[elite]
						return {
							template = function()
								return { name = name }
							end,
						}
					end,
				}
			end
		end

		before_each(function()
			skull = { name = "servo_skull" }
			elite = { name = "elite_unit" }
			mastiff = { name = "cyber_mastiff" }
			tag_enabled = true
			combat_charge_ok = true
			skull_can_shoot = true
			has_hack_skull = true
			saved_blackboards = rawget(_G, "BLACKBOARDS")
			_G.BLACKBOARDS = { [skull] = { whistle = {} } }
			package.loaded[SKULL_ABILITY_PATH] = {
				-- companion_servo_skull_ability.lua:520 (target_unit, ability_extension, companion_unit)
				validate_target_func_shooting_ability = function(target_unit, ability_extension, companion_unit)
					assert.is_not_nil(ability_extension)
					return companion_unit == skull and target_unit == elite and skull_can_shoot
				end,
			}
			init_with_tag_setting()
		end)

		after_each(function()
			_G.BLACKBOARDS = saved_blackboards
			package.loaded[SKULL_ABILITY_PATH] = nil
		end)

		it("double-tags an elite with the servo-skull template when the setting is on", function()
			setup_bot("cryptic", skull)

			assert.is_true(CompanionTag.commands_companion(bot_unit))
			CompanionTag.update(bot_unit, { perception = { priority_target_enemy = elite } })

			assert.equals(1, #placed)
			assert.equals("servo_skull_enemy_companion_target", placed[1].template)
			assert.equals(elite, BLACKBOARDS[skull].whistle.current_target)
			assert.spy(debug_log_mock).was_called_with(
				"companion_tag:servo_skull:" .. tostring(bot_unit),
				current_time,
				"bot 1 servo-skull-tagged renegade_captain (reason: priority_target_enemy, skull_on_target=true, "
					.. "improved_tagging=true)"
			)
		end)

		it("keeps the archetype skip when the setting is off", function()
			tag_enabled = false
			setup_bot("cryptic", skull)

			assert.is_false(CompanionTag.commands_companion(bot_unit))
			CompanionTag.update(bot_unit, { perception = { priority_target_enemy = elite } })

			assert.equals(0, #placed)
			assert.spy(debug_log_mock).was_called_with(
				"companion_tag:wrong_archetype:" .. tostring(bot_unit),
				current_time,
				"companion tag skipped for archetype cryptic"
			)
		end)

		it("leaves pinging to the ping system below a quarter combat charge", function()
			combat_charge_ok = false
			setup_bot("cryptic", skull)

			assert.is_false(CompanionTag.commands_companion(bot_unit))
			CompanionTag.update(bot_unit, { perception = { priority_target_enemy = elite } })
			assert.equals(0, #placed)
		end)

		it("does not command a Skitarii whose talents replaced the hacking skull", function()
			has_hack_skull = false
			setup_bot("cryptic", { name = "flamer_skull" })

			assert.is_false(CompanionTag.commands_companion(bot_unit))
		end)

		it("skips a target the engine's shooting validator refuses and backs off", function()
			skull_can_shoot = false
			setup_bot("cryptic", skull)

			CompanionTag.update(bot_unit, { perception = { priority_target_enemy = elite } })
			assert.equals(0, #placed)

			skull_can_shoot = true
			current_time = 1
			CompanionTag.update(bot_unit, { perception = { priority_target_enemy = elite } })
			assert.equals(0, #placed)

			current_time = 2.5
			CompanionTag.update(bot_unit, { perception = { priority_target_enemy = elite } })
			assert.equals(1, #placed)
		end)

		it("still places the Arbites dog order with the servo-skull setting on", function()
			setup_bot("adamant", mastiff)

			CompanionTag.update(bot_unit, { perception = { priority_target_enemy = elite } })

			assert.equals(1, #placed)
			assert.equals("enemy_companion_target", placed[1].template)
			assert.is_nil(BLACKBOARDS[skull].whistle.current_target)
		end)
	end)
end)

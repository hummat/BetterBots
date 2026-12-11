local test_helper = require("tests.test_helper")
local SharedRules = dofile("scripts/mods/BetterBots/shared_rules.lua")

describe("TargetSelection", function()
	local TargetSelection
	local _mod
	local original_slot_weight
	local original_line_of_sight_weight
	local original_opportunity_weight
	local game_object_ids
	local game_object_fields

	local function make_smart_tag_system(target_unit, is_human)
		return {
			unit_tag_ids = function(_, unit)
				return unit == target_unit and { 10, 20 } or {}
			end,
			tag_by_id = function(_, id)
				return {
					tagger_player = function()
						return {
							is_human_controlled = function()
								return id == 20 and is_human
							end,
						}
					end,
				}
			end,
		}
	end

	before_each(function()
		TargetSelection = require("scripts.mods.BetterBots.target_selection")
		_G.BLACKBOARDS = {}
		_G.ScriptUnit = {
			has_extension = function(unit, name)
				if name == "unit_data_system" and unit and unit._breed then
					return test_helper.make_minion_unit_data_extension(unit._breed)
				end
				if name == "visual_loadout_system" and unit and not unit._no_visual_loadout then
					return {
						slot_configuration_by_type = function()
							return {}
						end,
					}
				end
				return nil
			end,
		}

		-- Default: no smart tags
		_G.Managers = {
			state = {
				extension = {
					system = function(_self, name)
						if name == "smart_tag_system" then
							return {
								unit_tag_ids = function()
									return nil
								end,
							}
						end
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

		-- Mock the mod object
		_mod = {
			hook_require = function(_self, path, callback)
				if path == "scripts/utilities/bot_target_selection" then
					local mock_module = {}
					callback(mock_module)
				end
			end,
			hook = function(_self, _module, name, handler)
				_mod.handlers = _mod.handlers or {}
				_mod.handlers[name] = handler
			end,
		}

		TargetSelection.init({
			mod = _mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return 0
			end,
			shared_rules = SharedRules,
		})

		original_slot_weight = function(_unit, _target_unit, _target_distance_sq, _target_breed, _target_ally)
			return 5 -- arbitrary base score
		end
		original_line_of_sight_weight = function()
			return 1
		end
		original_opportunity_weight = function(_unit, _target_unit, _target_breed, _t)
			return 0, false
		end

		-- Mock Ammo
		package.loaded["scripts/utilities/ammo"] = {
			current_slot_percentage = function(unit, _slot)
				if unit.has_ammo then
					return 1.0
				end
				if unit.low_ammo then
					return 0.3
				end
				return 0.0
			end,
		}
		package.loaded["scripts/utilities/breed"] = {
			is_companion = function(breed)
				return breed and breed.breed_type == "companion"
			end,
		}

		TargetSelection.register_hooks()
	end)

	after_each(function()
		package.loaded["scripts/utilities/ammo"] = nil
		package.loaded["scripts/utilities/breed"] = nil
		_G.Managers = nil
		_G.BLACKBOARDS = nil
		_G.ScriptUnit = nil
		_G.GameSession = nil
	end)

	it("does not penalize normal targets at any distance", function()
		local unit = { has_ammo = true }
		local breed = { tags = {} } -- no special/elite tags

		-- < 18m (324 sq)
		local score1 = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 100, breed, nil)
		assert.are.equal(5, score1)

		-- > 18m
		local score2 = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 400, breed, nil)
		assert.are.equal(5, score2)
	end)

	it("does not penalize targets with nil tags", function()
		local unit = { has_ammo = true }
		local breed = {} -- nil tags

		local score = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 400, breed, nil)
		assert.are.equal(5, score)
	end)

	it("does not penalize special targets within 18m", function()
		local unit = { has_ammo = true }
		local breed_special = { tags = { special = true } }

		local score1 = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 324, breed_special, nil)
		assert.are.equal(5, score1)
	end)

	it("does not penalize elite targets even if >18m and has ammo", function()
		local unit = { has_ammo = true }
		local breed_elite = { tags = { elite = true } }

		local score1 = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 400, breed_elite, nil)
		assert.are.equal(5, score1)
	end)

	it("penalizes special targets >18m when bot has sufficient ranged ammo (>50%)", function()
		local unit = { has_ammo = true }
		local breed_special = { tags = { special = true } }

		-- 325 is just over 18m squared (324)
		local score1 = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 325, breed_special, nil)
		assert.are.equal(-95, score1) -- 5 - 100
	end)

	it("does not penalize special targets >18m when bot has low ranged ammo (<=50%)", function()
		local unit = { low_ammo = true }
		local breed_special = { tags = { special = true } }

		local score = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 400, breed_special, nil)
		assert.are.equal(5, score)
	end)

	it("does not penalize special targets >18m when bot has NO ranged ammo", function()
		local unit = { has_ammo = false }
		local breed_special = { tags = { special = true } }

		local score = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 400, breed_special, nil)
		assert.are.equal(5, score)
	end)

	it("does not penalize special targets >18m when ammo percentage is nil", function()
		-- Setup a unit without any ammo fields so it returns nil from mock if mock handled it.
		-- Actually mock currently returns 0.0 if not has_ammo and not low_ammo.
		-- Let's temporarily override the mock to return nil.
		package.loaded["scripts/utilities/ammo"].current_slot_percentage = function()
			return nil
		end

		local unit = {}
		local breed_special = { tags = { special = true } }

		local score = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 400, breed_special, nil)
		assert.are.equal(5, score)
	end)

	it("skips ammo lookup when unit lacks visual_loadout_system extension", function()
		-- Defense-in-depth: BotPerceptionExtension is server-only, so this hook
		-- is unreachable for husk bots on dedicated-server clients today. If
		-- Fatshark ever extends bot perception to husks, the husk
		-- visual_loadout extension lacks slot_configuration_by_type and the
		-- inner Ammo.current_slot_percentage call would crash. Same class of
		-- bug as the smart_tag_orders/mule_pickup public-match crash.
		local ammo_called = false
		package.loaded["scripts/utilities/ammo"].current_slot_percentage = function()
			ammo_called = true
			error("Ammo.current_slot_percentage must not run without visual_loadout extension")
		end

		local unit = { _no_visual_loadout = true }
		local breed_special = { tags = { special = true } }

		local score = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 400, breed_special, nil)

		assert.is_false(ammo_called)
		assert.are.equal(5, score)
	end)

	it("reuses smart-tag lookup within one fixed_t and refreshes on next frame", function()
		local target_unit = {}
		local smart_tag_calls = 0
		local fixed_t = 0

		_G.Managers.state.extension.system = function(_self, name)
			if name == "smart_tag_system" then
				return {
					unit_tag_ids = function(_, unit)
						if unit == target_unit then
							smart_tag_calls = smart_tag_calls + 1
							return { 1 }
						end
						return nil
					end,
					tag_by_id = function()
						return {
							tagger_player = function()
								return {
									is_human_controlled = function()
										return true
									end,
								}
							end,
						}
					end,
				}
			end
		end

		TargetSelection.init({
			mod = _mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return fixed_t
			end,
		})
		TargetSelection.register_hooks()

		local unit = { has_ammo = true }
		local breed = { tags = { elite = true }, name = "chaos_hound" }

		_mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
		_mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
		assert.are.equal(1, smart_tag_calls)

		fixed_t = 1
		_mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 1)
		assert.are.equal(2, smart_tag_calls)
	end)

	it("reuses companion-pin lookup within one fixed_t", function()
		local target_unit = {}
		local attacker_unit = {
			_breed = { breed_type = "companion" },
		}
		local fixed_t = 0
		local extension_calls = 0
		local saved_script_unit = _G.ScriptUnit

		_G.BLACKBOARDS[target_unit] = {
			disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
		}
		_G.ScriptUnit = {
			has_extension = function(unit, name)
				if unit == attacker_unit and name == "unit_data_system" then
					extension_calls = extension_calls + 1
				end
				if name == "unit_data_system" and unit and unit._breed then
					return test_helper.make_minion_unit_data_extension(unit._breed)
				end
				return nil
			end,
		}

		TargetSelection.init({
			mod = _mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return fixed_t
			end,
		})
		TargetSelection.register_hooks()

		local unit = { has_ammo = true }
		local breed = { tags = { elite = true }, name = "renegade_captain" }

		_mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)
		_mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)
		assert.are.equal(1, extension_calls)

		_G.ScriptUnit = saved_script_unit
	end)

	it("reuses slot ammo lookup within one fixed_t and refreshes on next frame", function()
		local target_unit = {}
		local ammo_calls = 0
		local fixed_t = 0

		package.loaded["scripts/utilities/ammo"].current_slot_percentage = function(unit, _slot)
			ammo_calls = ammo_calls + 1
			if unit.has_ammo then
				return 1.0
			end
			return 0.0
		end

		TargetSelection.init({
			mod = _mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return fixed_t
			end,
		})
		TargetSelection.register_hooks()

		local unit = { has_ammo = true }
		local breed = { tags = { special = true }, name = "chaos_hound" }

		_mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 400, breed, nil)
		_mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 400, breed, nil)
		assert.are.equal(1, ammo_calls)

		fixed_t = 1
		_mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 400, breed, nil)
		assert.are.equal(2, ammo_calls)
	end)

	-- #48: player tag boost
	it("has_human_player_tag returns true for human-tagged unit", function()
		local target_unit = {}
		_G.Managers = {
			state = {
				extension = {
					system = function(_self, name)
						if name == "smart_tag_system" then
							return make_smart_tag_system(target_unit, true)
						end
					end,
				},
			},
		}
		assert.is_true(TargetSelection.has_human_player_tag(target_unit))
	end)

	it("adds the player-tag bonus to opportunity_weight for a human-tagged enemy", function()
		local target_unit = {}
		_G.Managers = {
			state = {
				extension = {
					system = function(_self, name)
						if name == "smart_tag_system" then
							return make_smart_tag_system(target_unit, true)
						end
					end,
				},
			},
		}

		local unit = { has_ammo = true }
		local breed = { tags = { special = true }, name = "renegade_sniper" }
		local weight, is_opportunity_target = _mod.handlers.opportunity_weight(function()
			return 1, true
		end, unit, target_unit, breed, 0)
		assert.are.equal(4, weight) -- 1 + 3
		assert.is_true(is_opportunity_target)
	end)

	it("boosts a human-tagged enemy not slotted on the bot once across common and melee weights", function()
		local target_unit = {}
		_G.Managers.state.extension.system = function(_self, name)
			if name == "smart_tag_system" then
				return make_smart_tag_system(target_unit, true)
			end
		end

		local unit = { has_ammo = true }
		local breed = { tags = { elite = true }, name = "renegade_gunner" }
		local slot_score = _mod.handlers.slot_weight(function()
			return 0
		end, unit, target_unit, 100, breed, nil)
		local opportunity_score, is_opportunity_target =
			_mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)

		assert.are.equal(0, slot_score)
		assert.are.equal(3, opportunity_score)
		assert.is_false(is_opportunity_target)
		assert.are.equal(3, slot_score + opportunity_score)
	end)

	it("does not add the player-tag bonus to slot_weight", function()
		local target_unit = {}
		_G.Managers.state.extension.system = function(_self, name)
			if name == "smart_tag_system" then
				return make_smart_tag_system(target_unit, true)
			end
		end

		local unit = { has_ammo = true }
		local breed = { tags = { elite = true }, name = "chaos_hound" }
		local score = _mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)
		assert.are.equal(5, score)
	end)

	it("does not boost score when target is tagged by a bot (not human)", function()
		local target_unit = {}
		_G.Managers.state.extension.system = function(_self, name)
			if name == "smart_tag_system" then
				return make_smart_tag_system(target_unit, false)
			end
		end

		local unit = { has_ammo = true }
		local breed = { tags = { elite = true }, name = "chaos_hound" }
		local score = _mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
		assert.are.equal(0, score)
	end)

	it("does not boost score when target has no tag", function()
		local target_unit = {}
		local unit = { has_ammo = true }
		local breed = { tags = { elite = true }, name = "chaos_hound" }
		local score = _mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
		assert.are.equal(0, score)
	end)

	describe("Execution Order marks", function()
		local function make_buff_instance(template_name, template_data)
			return {
				template = function()
					return { name = template_name }
				end,
				template_data = function()
					return template_data
				end,
			}
		end

		local function stub_buff_extensions(buff_extension_by_unit)
			local has_extension = _G.ScriptUnit.has_extension
			_G.ScriptUnit.has_extension = function(unit, name)
				if name == "buff_system" then
					return buff_extension_by_unit[unit]
				end
				return has_extension(unit, name)
			end
		end

		local function best_target(bot_unit, candidates)
			local best, best_score
			for i = 1, #candidates do
				local candidate = candidates[i]
				local score = _mod.handlers.opportunity_weight(function()
					return candidate.base, candidate.base > 0
				end, bot_unit, candidate.unit, candidate.breed, 0)
				if not best_score or score > best_score then
					best, best_score = candidate.unit, score
				end
			end
			return best
		end

		local marked_enemy, unmarked_enemy, arbites_bot, veteran_bot, plain_arbites_bot, candidates

		before_each(function()
			marked_enemy = {}
			unmarked_enemy = {}
			arbites_bot = {}
			veteran_bot = {}
			plain_arbites_bot = {}
			local execution_order = make_buff_instance("adamant_execution_order", {
				targets = { [marked_enemy] = 12.5 },
			})
			stub_buff_extensions({
				[arbites_bot] = test_helper.make_player_buff_extension({
					overrides = { _buffs = { make_buff_instance("adamant_stance_damage", {}), execution_order } },
				}),
				[veteran_bot] = test_helper.make_player_buff_extension({ overrides = { _buffs = {} } }),
				[plain_arbites_bot] = test_helper.make_player_buff_extension({
					overrides = { _buffs = { make_buff_instance("adamant_whistle_explosion", {}) } },
				}),
			})
			-- The unmarked special scores slightly better on its own (vanilla
			-- opportunity weight 1 vs 0 for the marked elite).
			candidates = {
				{ unit = unmarked_enemy, base = 1, breed = { tags = { special = true }, name = "renegade_sniper" } },
				{ unit = marked_enemy, base = 0, breed = { tags = { elite = true }, name = "renegade_gunner" } },
			}
		end)

		it("makes the keystone bot prefer its own marked enemy over a slightly better unmarked one", function()
			assert.are.equal(marked_enemy, best_target(arbites_bot, candidates))
		end)

		it("leaves selection unchanged for bots without the keystone", function()
			assert.are.equal(unmarked_enemy, best_target(veteran_bot, candidates))
			assert.are.equal(unmarked_enemy, best_target(plain_arbites_bot, candidates))
		end)

		it("does not bias toward marks while smart targeting is disabled", function()
			TargetSelection.init({
				mod = _mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 0
				end,
				shared_rules = SharedRules,
				is_smart_targeting_enabled = function()
					return false
				end,
			})
			TargetSelection.register_hooks()

			assert.are.equal(unmarked_enemy, best_target(arbites_bot, candidates))
		end)
	end)

	it("does not boost a human-tagged enemy pinned by a friendly companion", function()
		local target_unit = {}
		local attacker_unit = {
			_breed = { breed_type = "companion" },
		}
		_G.BLACKBOARDS[target_unit] = {
			disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
		}
		_G.Managers.state.extension.system = function(_self, name)
			if name == "smart_tag_system" then
				return make_smart_tag_system(target_unit, true)
			end
		end

		local unit = { has_ammo = true }
		local breed = { tags = { elite = true }, name = "renegade_captain" }
		local score = _mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
		assert.are.equal(0, score)
	end)

	it("does not boost score for a human-tagged dormant daemonhost when avoidance is enabled", function()
		local target_unit = {}
		_G.BLACKBOARDS[target_unit] = {
			perception = {
				aggro_state = "passive",
			},
		}
		_G.Managers.state.extension.system = function(_self, name)
			if name == "smart_tag_system" then
				return make_smart_tag_system(target_unit, true)
			end
		end

		TargetSelection.init({
			mod = _mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return 0
			end,
			is_daemonhost_avoidance_enabled = function()
				return true
			end,
			shared_rules = SharedRules,
		})
		TargetSelection.register_hooks()

		local unit = { has_ammo = true }
		local breed = { tags = { monster = true }, name = "chaos_daemonhost" }
		local score = _mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
		assert.are.equal(0, score)
	end)

	it("still boosts score for a human-tagged aggroed daemonhost when avoidance is enabled", function()
		local target_unit = {}
		_G.BLACKBOARDS[target_unit] = {
			perception = {
				aggro_state = "aggroed",
			},
		}
		_G.Managers.state.extension.system = function(_self, name)
			if name == "smart_tag_system" then
				return make_smart_tag_system(target_unit, true)
			end
		end

		TargetSelection.init({
			mod = _mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return 0
			end,
			is_daemonhost_avoidance_enabled = function()
				return true
			end,
			shared_rules = SharedRules,
		})
		TargetSelection.register_hooks()

		local unit = { has_ammo = true }
		local breed = { tags = { monster = true }, name = "chaos_daemonhost" }
		local score = _mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
		assert.are.equal(3, score)
	end)

	it("does not boost score for a waking daemonhost stage even if aggro_state already flipped", function()
		local target_unit = {}
		_G.BLACKBOARDS[target_unit] = {
			perception = {
				aggro_state = "aggroed",
			},
		}
		game_object_ids[target_unit] = "daemonhost_go"
		game_object_fields.daemonhost_go = { stage = 5 }
		_G.Managers.state.extension.system = function(_self, name)
			if name == "smart_tag_system" then
				return make_smart_tag_system(target_unit, true)
			end
		end

		TargetSelection.init({
			mod = _mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			fixed_time = function()
				return 0
			end,
			is_daemonhost_avoidance_enabled = function()
				return true
			end,
			shared_rules = SharedRules,
		})
		TargetSelection.register_hooks()

		local unit = { has_ammo = true }
		local breed = { tags = { monster = true }, name = "chaos_daemonhost" }
		local score = _mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
		assert.are.equal(0, score)
	end)

	it("does not boost score when smart_tag_system is unavailable", function()
		_G.Managers.state.extension.system = function()
			return nil
		end
		local target_unit = {}
		local unit = { has_ammo = true }
		local breed = { tags = { elite = true }, name = "chaos_hound" }
		local score = _mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
		assert.are.equal(0, score)
	end)

	it("does not boost score when target_unit is nil", function()
		local unit = { has_ammo = true }
		local breed = { tags = {}, name = "cultist" }
		local score = _mod.handlers.opportunity_weight(original_opportunity_weight, unit, nil, breed, 0)
		assert.are.equal(0, score)
	end)

	-- #81: settings wiring tests
	describe("settings wiring (#81)", function()
		it("disables player tag boost when player_tag_bonus=0", function()
			local target_unit = {}
			_G.Managers.state.extension.system = function(_self, name)
				if name == "smart_tag_system" then
					return make_smart_tag_system(target_unit, true)
				end
			end

			TargetSelection.init({
				mod = _mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 0
				end,
				player_tag_bonus = function()
					return 0
				end,
			})
			TargetSelection.register_hooks()

			local unit = { has_ammo = true }
			local breed = { tags = { elite = true }, name = "chaos_hound" }
			local score = _mod.handlers.opportunity_weight(original_opportunity_weight, unit, target_unit, breed, 0)
			assert.are.equal(0, score) -- no boost when bonus=0
		end)

		it("disables special chase penalty when special_chase_penalty_range=0", function()
			TargetSelection.init({
				mod = _mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 0
				end,
				special_chase_penalty_range = function()
					return 0
				end,
			})
			TargetSelection.register_hooks()

			local unit = { has_ammo = true }
			local breed_special = { tags = { special = true } }
			local score = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 400, breed_special, nil)
			assert.are.equal(5, score) -- no penalty when range=0
		end)

		it("uses configurable chase range", function()
			TargetSelection.init({
				mod = _mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 0
				end,
				special_chase_penalty_range = function()
					return 24
				end,
			})
			TargetSelection.register_hooks()

			local unit = { has_ammo = true }
			local breed_special = { tags = { special = true } }
			-- 400 = 20m, which is < 24m threshold (576 sq) — should NOT penalize
			local score = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 400, breed_special, nil)
			assert.are.equal(5, score)

			-- 625 = 25m, which is > 24m threshold — SHOULD penalize
			local score2 = _mod.handlers.slot_weight(original_slot_weight, unit, nil, 625, breed_special, nil)
			assert.are.equal(-95, score2) -- 5 - 100
		end)
	end)

	-- #69: friendly mastiff-pinned targets should be de-prioritized, not boosted.
	describe("friendly companion pin handling (#69)", function()
		it("penalizes melee slot score for enemy pinned by friendly companion mastiff", function()
			local target_unit = {}
			local attacker_unit = {
				_breed = { breed_type = "companion" },
			}
			_G.BLACKBOARDS[target_unit] = {
				disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
			}

			local unit = { has_ammo = true }
			local breed = { tags = { elite = true }, name = "renegade_captain" }
			local score = _mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)
			assert.are.equal(-95, score) -- 5 base - 100 pinned-target penalty
		end)

		it("penalizes melee slot score even when base slot_weight is zero", function()
			local target_unit = {}
			local attacker_unit = {
				_breed = { breed_type = "companion" },
			}
			_G.BLACKBOARDS[target_unit] = {
				disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
			}

			local zero_slot_weight = function()
				return 0
			end

			local unit = { has_ammo = true }
			local breed = { tags = { elite = true }, name = "renegade_captain" }
			local score = _mod.handlers.slot_weight(zero_slot_weight, unit, target_unit, 100, breed, nil)
			assert.are.equal(-100, score)
		end)

		it("penalizes ranged line-of-sight score for enemy pinned by friendly companion mastiff", function()
			local target_unit = {}
			local attacker_unit = {
				_breed = { breed_type = "companion" },
			}
			_G.BLACKBOARDS[target_unit] = {
				disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
			}

			local unit = { has_ammo = true }
			local score = _mod.handlers.line_of_sight_weight(original_line_of_sight_weight, unit, target_unit)
			assert.are.equal(-99, score) -- 1 base - 100 pinned-target penalty
		end)

		it("does not penalize non-companion pounced targets", function()
			local target_unit = {}
			local attacker_unit = {
				_breed = { breed_type = "minion" },
			}
			_G.BLACKBOARDS[target_unit] = {
				disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
			}

			local unit = { has_ammo = true }
			local breed = { tags = { elite = true }, name = "renegade_captain" }
			local score = _mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)
			assert.are.equal(5, score)
		end)

		it("does not penalize non-pounced disabled enemies", function()
			local target_unit = {}
			local attacker_unit = {
				_breed = { breed_type = "companion" },
			}
			_G.BLACKBOARDS[target_unit] = {
				disable = { is_disabled = true, type = "consumed", attacker_unit = attacker_unit },
			}

			local unit = { has_ammo = true }
			local breed = { tags = { elite = true }, name = "renegade_captain" }
			local score = _mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)
			assert.are.equal(5, score)
		end)

		it("does not penalize when disable component is absent", function()
			local target_unit = {}
			_G.BLACKBOARDS[target_unit] = {}

			local unit = { has_ammo = true }
			local breed = { tags = {}, name = "cultist" }
			local score = _mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)
			assert.are.equal(5, score)
		end)

		it("does not penalize when enemy is not disabled", function()
			local target_unit = {}
			local attacker_unit = {
				_breed = { breed_type = "companion" },
			}
			_G.BLACKBOARDS[target_unit] = {
				disable = { is_disabled = false, type = "pounced", attacker_unit = attacker_unit },
			}

			local unit = { has_ammo = true }
			local breed = { tags = {}, name = "cultist" }
			local score = _mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)
			assert.are.equal(5, score)
		end)

		it("includes the acting bot in the companion-pin debug key and dedups repeated melee logs", function()
			local logs = {}
			TargetSelection.init({
				mod = _mod,
				unit_label = tostring,
				debug_log = function(key, fixed_t, message)
					logs[#logs + 1] = {
						key = key,
						fixed_t = fixed_t,
						message = message,
					}
				end,
				debug_enabled = function()
					return true
				end,
				fixed_time = function()
					return 0
				end,
			})
			TargetSelection.register_hooks()

			local target_unit = {}
			local unit = {}
			local attacker_unit = {
				_breed = { breed_type = "companion" },
			}
			_G.BLACKBOARDS[target_unit] = {
				disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
			}

			local breed = { tags = { elite = true }, name = "renegade_captain" }
			local score = _mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)
			local score_repeat = _mod.handlers.slot_weight(original_slot_weight, unit, target_unit, 100, breed, nil)

			assert.are.equal(-95, score)
			assert.are.equal(-95, score_repeat)
			assert.equals(1, #logs)
			assert.equals("target_sel_companion_pin:" .. tostring(target_unit) .. ":" .. tostring(unit), logs[1].key)
		end)

		it("dedups repeated ranged companion-pin logs", function()
			local logs = {}
			TargetSelection.init({
				mod = _mod,
				unit_label = tostring,
				debug_log = function(key, fixed_t, message)
					logs[#logs + 1] = {
						key = key,
						fixed_t = fixed_t,
						message = message,
					}
				end,
				debug_enabled = function()
					return true
				end,
				fixed_time = function()
					return 0
				end,
			})
			TargetSelection.register_hooks()

			local target_unit = {}
			local unit = {}
			local attacker_unit = {
				_breed = { breed_type = "companion" },
			}
			_G.BLACKBOARDS[target_unit] = {
				disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
			}

			local score = _mod.handlers.line_of_sight_weight(original_line_of_sight_weight, unit, target_unit)
			local score_repeat = _mod.handlers.line_of_sight_weight(original_line_of_sight_weight, unit, target_unit)

			assert.are.equal(-99, score)
			assert.are.equal(-99, score_repeat)
			assert.equals(1, #logs)
			assert.equals(
				"target_sel_companion_pin_ranged:" .. tostring(target_unit) .. ":" .. tostring(unit),
				logs[1].key
			)
		end)
	end)

	-- #69: pure function unit tests
	describe("is_friendly_companion_pin", function()
		it("returns true for enemy pinned by friendly companion", function()
			local enemy = {}
			local attacker_unit = {
				_breed = { breed_type = "companion" },
			}
			_G.BLACKBOARDS[enemy] = {
				disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
			}
			assert.is_true(TargetSelection.is_friendly_companion_pin(enemy))
		end)

		it("returns false for non-companion attacker", function()
			local enemy = {}
			local attacker_unit = {
				_breed = { breed_type = "minion" },
			}
			_G.BLACKBOARDS[enemy] = {
				disable = { is_disabled = true, type = "pounced", attacker_unit = attacker_unit },
			}
			assert.is_false(TargetSelection.is_friendly_companion_pin(enemy))
		end)

		it("returns false when no blackboard", function()
			assert.is_false(TargetSelection.is_friendly_companion_pin({}))
		end)

		it("returns false when disable not set", function()
			local enemy = {}
			_G.BLACKBOARDS[enemy] = {}
			assert.is_false(TargetSelection.is_friendly_companion_pin(enemy))
		end)

		it("returns false when enemy is not disabled", function()
			local enemy = {}
			local attacker_unit = {
				_breed = { breed_type = "companion" },
			}
			_G.BLACKBOARDS[enemy] = {
				disable = { is_disabled = false, type = "pounced", attacker_unit = attacker_unit },
			}
			assert.is_false(TargetSelection.is_friendly_companion_pin(enemy))
		end)
	end)
end)

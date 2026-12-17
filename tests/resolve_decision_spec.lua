local helper = require("test_helper")

-- resolve_decision calls build_context which needs ScriptUnit
helper.setup_engine_stubs()

local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")

local fixed_t = 100
local Heuristics = helper.load_split_heuristics({
	fixed_time = function()
		return fixed_t
	end,
	decision_context_cache = {},
	super_armor_breed_cache = {},
	ARMOR_TYPE_SUPER_ARMOR = 6,
	combat_ability_identity = CombatAbilityIdentity,
})

local resolve = Heuristics.resolve_decision

describe("resolve_decision", function()
	before_each(function()
		-- Bump fixed_t to bust the per-tick cache
		fixed_t = fixed_t + 1
		helper.init_split_heuristics(Heuristics, {
			fixed_time = function()
				return fixed_t
			end,
			decision_context_cache = {},
			super_armor_breed_cache = {},
			ARMOR_TYPE_SUPER_ARMOR = 6,
			combat_ability_identity = CombatAbilityIdentity,
		})
	end)

	teardown(function()
		helper.teardown_engine_stubs()
	end)

	describe("fallback_nearby", function()
		it("falls back to num_nearby check for unknown templates", function()
			-- ScriptUnit stub returns nil extensions, so build_context produces
			-- default context with num_nearby = 0 -> false
			local ok, rule, context = resolve("nonexistent_template", {}, "unit", nil, nil, nil, nil, false, nil)
			assert.is_false(ok)
			-- rule chain shows original reason + fallback action
			assert.matches("fallback_unhandled_template", rule)
			assert.matches("fallback_nearby", rule)
			assert.is_not_nil(string.find(rule, "->", 1, true))
			assert.is_table(context)
			assert.equals(0, context.num_nearby)
		end)

		it("result is based on num_nearby", function()
			local ok, _ = resolve("nonexistent_template", {}, "unit", nil, nil, nil, nil, false, nil)
			assert.is_false(ok) -- num_nearby=0 from stub -> false
		end)
	end)

	describe("fallback_veteran_vanilla", function()
		it("delegates to vanilla condition when heuristic returns nil", function()
			-- veteran_combat_ability with no class_tag -> returns nil
			-- -> fallback calls conditions._can_activate_veteran_ranger_ability
			local conditions = {
				_can_activate_veteran_ranger_ability = function()
					return true
				end,
			}
			local ability_ext = helper.make_veteran_ability_extension(nil, "something_unknown")

			local ok, rule =
				resolve("veteran_combat_ability", conditions, "unit", nil, nil, nil, nil, false, ability_ext)
			assert.is_true(ok)
			assert.matches("fallback_veteran_vanilla", rule)
		end)

		it("returns false when vanilla condition rejects", function()
			local conditions = {
				_can_activate_veteran_ranger_ability = function()
					return false
				end,
			}
			local ability_ext = helper.make_veteran_ability_extension(nil, "something_unknown")

			local ok, rule =
				resolve("veteran_combat_ability", conditions, "unit", nil, nil, nil, nil, false, ability_ext)
			assert.is_false(ok)
			assert.matches("fallback_veteran_vanilla", rule)
		end)

		it("appends to existing rule string", function()
			-- Unknown veteran variant produces rule like "veteran_variant_unknown"
			-- Fallback should append "->fallback_veteran_vanilla"
			local conditions = {
				_can_activate_veteran_ranger_ability = function()
					return true
				end,
			}
			local ability_ext = helper.make_veteran_ability_extension(nil, "something_unknown")

			local _, rule =
				resolve("veteran_combat_ability", conditions, "unit", nil, nil, nil, nil, false, ability_ext)
			assert.matches("veteran_variant", rule)
			assert.matches("fallback_veteran_vanilla", rule)
			assert.is_not_nil(string.find(rule, "->", 1, true))
		end)
	end)

	describe("known templates skip fallback", function()
		it("returns heuristic result directly for zealot_dash", function()
			-- Default context has no target_enemy -> zealot_dash blocks
			local ok, rule = resolve("zealot_dash", {}, "unit", nil, nil, nil, nil, false, nil)
			assert.is_false(ok)
			assert.matches("zealot_dash_block_no_target", rule)
			-- Should NOT contain "fallback"
			assert.is_nil(string.find(rule, "fallback"))
		end)

		it("returns heuristic result for psyker_shout", function()
			-- Default context has num_nearby=0 -> blocks
			local ok, rule = resolve("psyker_shout", {}, "unit", nil, nil, nil, nil, false, nil)
			assert.is_false(ok)
			assert.matches("psyker_shout_block_no_enemies", rule)
		end)
	end)

	describe("veteran threshold dispatch", function()
		-- Stub a perception_system that returns N enemies so build_context produces
		-- the surround pressure needed to distinguish VOC from stance thresholds.
		local _saved_has_extension
		local _num_enemies

		before_each(function()
			_saved_has_extension = _G.ScriptUnit.has_extension
			_G.ScriptUnit.has_extension = function(_unit, system_name)
				if system_name == "perception_system" then
					return helper.make_bot_perception_extension({
						num_enemies = _num_enemies or 0,
					})
				end

				return nil
			end
		end)

		after_each(function()
			_G.ScriptUnit.has_extension = _saved_has_extension
		end)

		it("dispatches squad_leader veteran to VOC thresholds (voc_surrounded at 4 enemies)", function()
			_num_enemies = 4
			local conditions = {
				_can_activate_veteran_ranger_ability = function()
					error("stance fallback must not be reached for squad_leader")
				end,
			}
			local ability_ext = helper.make_veteran_ability_extension("squad_leader", "veteran_combat_ability_shout")

			local ok, rule =
				resolve("veteran_combat_ability", conditions, "vet_bot_voc", nil, nil, nil, nil, false, ability_ext)

			assert.is_true(ok)
			assert.matches("veteran_voc_surrounded", rule)
			assert.is_nil(string.find(rule, "stance"))
			assert.is_nil(string.find(rule, "fallback_veteran_vanilla"))
		end)

		it("dispatches ranger veteran to stance thresholds (never VOC rule)", function()
			_num_enemies = 4
			local vanilla_called = false
			local conditions = {
				_can_activate_veteran_ranger_ability = function()
					vanilla_called = true
					return true
				end,
			}
			local ability_ext = helper.make_veteran_ability_extension("ranger", "veteran_combat_ability_stance")

			local ok, rule =
				resolve("veteran_combat_ability", conditions, "vet_bot_stance", nil, nil, nil, nil, false, ability_ext)

			assert.is_true(ok)
			assert.matches("veteran_stance", rule)
			assert.is_nil(string.find(rule, "voc"))
			assert.is_true(vanilla_called)
		end)
	end)

	describe("context is returned", function()
		it("always returns a context table as third value", function()
			local _, _, context = resolve("nonexistent_template", {}, "unit", nil, nil, nil, nil, false, nil)
			assert.is_table(context)
			assert.is_number(context.num_nearby)
			assert.is_number(context.health_pct)
			assert.is_number(context.toughness_pct)
		end)
	end)

	describe("same-frame decision caching", function()
		it("reuses veteran stance decisions for the same unit/template within one frame", function()
			local vanilla_calls = 0
			local conditions = {
				_can_activate_veteran_ranger_ability = function()
					vanilla_calls = vanilla_calls + 1
					return true
				end,
			}
			local ability_ext = helper.make_veteran_ability_extension("ranger", "veteran_combat_ability_stance")

			local first_ok, first_rule =
				resolve("veteran_combat_ability", conditions, "vet_bot", nil, nil, nil, nil, false, ability_ext)
			local second_ok, second_rule =
				resolve("veteran_combat_ability", conditions, "vet_bot", nil, nil, nil, nil, false, ability_ext)

			assert.is_true(first_ok)
			assert.is_true(second_ok)
			assert.equals(first_rule, second_rule)
			assert.equals(1, vanilla_calls)
		end)

		it("refreshes the cached decision when fixed_t advances", function()
			local vanilla_calls = 0
			local conditions = {
				_can_activate_veteran_ranger_ability = function()
					vanilla_calls = vanilla_calls + 1
					return true
				end,
			}
			local ability_ext = helper.make_veteran_ability_extension("ranger", "veteran_combat_ability_stance")

			resolve("veteran_combat_ability", conditions, "vet_bot", nil, nil, nil, nil, false, ability_ext)
			fixed_t = fixed_t + 1
			resolve("veteran_combat_ability", conditions, "vet_bot", nil, nil, nil, nil, false, ability_ext)

			assert.equals(2, vanilla_calls)
		end)

		it("does not reuse cached results across different templates in the same frame", function()
			local conditions = {
				_can_activate_veteran_ranger_ability = function()
					return true
				end,
			}
			local ability_ext = helper.make_veteran_ability_extension("ranger", "veteran_combat_ability_stance")

			local veteran_ok, veteran_rule =
				resolve("veteran_combat_ability", conditions, "shared_bot", nil, nil, nil, nil, false, ability_ext)
			local psyker_ok, psyker_rule = resolve("psyker_shout", {}, "shared_bot", nil, nil, nil, nil, false, nil)

			assert.is_true(veteran_ok)
			assert.matches("veteran_stance", veteran_rule)
			assert.is_false(psyker_ok)
			assert.equals("psyker_shout_block_no_enemies", psyker_rule)
		end)

		it("logs a one-shot cache-hit signal when debug logging is enabled", function()
			local debug_logs = {}
			helper.init_split_heuristics(Heuristics, {
				fixed_time = function()
					return fixed_t
				end,
				decision_context_cache = {},
				resolve_decision_cache = {},
				resolve_decision_cache_hits_logged = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = 6,
				combat_ability_identity = CombatAbilityIdentity,
				debug_enabled = function()
					return true
				end,
				debug_log = function(key, log_fixed_t, message, _min_interval_s, level)
					debug_logs[#debug_logs + 1] = {
						key = key,
						fixed_t = log_fixed_t,
						message = message,
						level = level,
					}
				end,
			})

			local conditions = {
				_can_activate_veteran_ranger_ability = function()
					return true
				end,
			}
			local ability_ext = helper.make_veteran_ability_extension("ranger", "veteran_combat_ability_stance")

			resolve("veteran_combat_ability", conditions, "vet_bot", nil, nil, nil, nil, false, ability_ext)
			resolve("veteran_combat_ability", conditions, "vet_bot", nil, nil, nil, nil, false, ability_ext)
			resolve("veteran_combat_ability", conditions, "vet_bot", nil, nil, nil, nil, false, ability_ext)

			assert.equals(1, #debug_logs)
			assert.equals("resolve_decision_cache_hit:veteran_combat_ability:vet_bot", debug_logs[1].key)
			assert.equals(fixed_t, debug_logs[1].fixed_t)
			assert.equals("debug", debug_logs[1].level)
			assert.matches("resolve_decision cache hit veteran_combat_ability", debug_logs[1].message)
		end)
	end)

	describe("build_context target sanitization", function()
		local _saved_has_extension
		local _saved_alive
		local _saved_health_alive
		local _saved_unit
		local _saved_position_lookup

		before_each(function()
			_saved_has_extension = _G.ScriptUnit.has_extension
			_saved_alive = rawget(_G, "ALIVE")
			_saved_health_alive = rawget(_G, "HEALTH_ALIVE")
			_saved_unit = rawget(_G, "Unit")
			_saved_position_lookup = rawget(_G, "POSITION_LOOKUP")

			_G.ScriptUnit.has_extension = function(unit, system_name)
				if unit == "enemy_1" and system_name == "unit_data_system" then
					return helper.make_minion_unit_data_extension({
						name = "renegade_shocktrooper",
						tags = { special = true },
						ranged = true,
						game_object_type = "minion_ranged",
					})
				end

				return nil
			end

			_G.POSITION_LOOKUP = {
				bot1 = { x = 0, y = 0, z = 0 },
				enemy_1 = { x = 10, y = 0, z = 0 },
			}
			_G.ALIVE = { enemy_1 = true }
			_G.HEALTH_ALIVE = { enemy_1 = true }
			_G.Unit = {
				alive = function(target_unit)
					return _G.ALIVE and _G.ALIVE[target_unit] == true
				end,
			}
		end)

		after_each(function()
			_G.ScriptUnit.has_extension = _saved_has_extension
			rawset(_G, "ALIVE", _saved_alive)
			rawset(_G, "HEALTH_ALIVE", _saved_health_alive)
			rawset(_G, "Unit", _saved_unit)
			rawset(_G, "POSITION_LOOKUP", _saved_position_lookup)
		end)

		it("drops stale target distance and type when target_enemy is nil", function()
			local blackboard = {
				perception = {
					target_enemy = nil,
					target_enemy_distance = 20,
					target_enemy_type = "ranged",
				},
			}

			local ctx = Heuristics.build_context("bot1", blackboard)
			local ok, rule = Heuristics.evaluate_grenade_heuristic("psyker_throwing_knives", ctx)

			assert.is_nil(ctx.target_enemy)
			assert.is_nil(ctx.target_enemy_distance)
			assert.is_nil(ctx.target_enemy_type)
			assert.is_false(ok)
			assert.equals("grenade_assail_hold", rule)
		end)

		it("drops HEALTH_ALIVE-dead target slots before heuristics inspect target metadata", function()
			_G.ALIVE.enemy_1 = true
			_G.HEALTH_ALIVE.enemy_1 = false

			local blackboard = {
				perception = {
					target_enemy = "enemy_1",
					target_enemy_distance = 10,
					target_enemy_type = "ranged",
				},
			}

			local ctx = Heuristics.build_context("bot1", blackboard)

			assert.is_nil(ctx.target_enemy)
			assert.is_nil(ctx.target_enemy_distance)
			assert.is_nil(ctx.target_enemy_type)
			assert.is_false(ctx.target_is_elite_special)
		end)

		it("refreshes same-frame build_context cache when perception target fields change", function()
			local blackboard = {
				perception = {
					target_enemy = "enemy_1",
					target_enemy_distance = 10,
					target_enemy_type = "ranged",
				},
			}

			local first = Heuristics.build_context("bot1", blackboard)
			blackboard.perception.target_enemy = nil
			blackboard.perception.target_enemy_distance = 20
			blackboard.perception.target_enemy_type = "ranged"
			local second = Heuristics.build_context("bot1", blackboard)

			assert.equals("enemy_1", first.target_enemy)
			assert.is_nil(second.target_enemy)
			assert.is_nil(second.target_enemy_distance)
			assert.is_nil(second.target_enemy_type)
		end)

		it("rebuilds the context on a new render frame within the same fixed frame", function()
			-- POSITION_LOOKUP positions are frame temporaries; a context cached for the
			-- fixed frame went stale on the next render frame ("[Stale Vector3]" in run D).
			-- TimeManager.has_timer / time (time_manager.lua:40-42, 82-84).
			local saved_managers = rawget(_G, "Managers")
			local main_t = 10
			_G.Managers = {
				time = {
					has_timer = function(_, name)
						return name == "main"
					end,
					time = function(_, name)
						assert(name == "main")
						return main_t
					end,
				},
			}
			helper.init_split_heuristics(Heuristics, {
				fixed_time = function()
					return fixed_t
				end,
				decision_context_cache = {},
				resolve_decision_cache = {},
				resolve_decision_cache_hits_logged = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = 6,
				combat_ability_identity = CombatAbilityIdentity,
			})
			local blackboard = { perception = {} }

			local first = Heuristics.build_context("bot1", blackboard)
			local _, _, first_resolved = resolve("zealot_dash", {}, "bot1", blackboard, nil, nil, nil, false, nil)
			assert.equals(first, Heuristics.build_context("bot1", blackboard), "same render frame reuses the context")

			main_t = 10.013
			local second = Heuristics.build_context("bot1", blackboard)
			local _, _, second_resolved = resolve("zealot_dash", {}, "bot1", blackboard, nil, nil, nil, false, nil)
			_G.Managers = saved_managers

			assert.are_not.equal(first, second, "a new render frame must rebuild the context")
			assert.are_not.equal(first_resolved, second_resolved, "a cached decision must not hand out an old context")
		end)

		it("refreshes same-frame resolve_decision cache when perception target fields change", function()
			helper.init_split_heuristics(Heuristics, {
				fixed_time = function()
					return fixed_t
				end,
				decision_context_cache = {},
				resolve_decision_cache = {},
				resolve_decision_cache_hits_logged = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = 6,
				combat_ability_identity = CombatAbilityIdentity,
			})

			local blackboard = {
				perception = {
					target_enemy = nil,
					target_enemy_distance = nil,
					target_enemy_type = nil,
				},
			}

			local first_ok, first_rule = resolve("zealot_dash", {}, "bot1", blackboard, nil, nil, nil, false, nil)
			blackboard.perception.target_enemy = "enemy_1"
			blackboard.perception.target_enemy_distance = 10
			blackboard.perception.target_enemy_type = "ranged"
			local second_ok, second_rule = resolve("zealot_dash", {}, "bot1", blackboard, nil, nil, nil, false, nil)

			assert.is_false(first_ok)
			assert.equals("zealot_dash_block_no_target", first_rule)
			assert.is_true(second_ok)
			assert.equals("zealot_dash_elite_special_gap", second_rule)
		end)
	end)

	-- Issue #17: Verify build_context actually populates the
	-- target_is_dormant_daemonhost flag from the target perception blackboard.
	-- The heuristic carve-out tests in heuristics_profiles_spec.lua inject the flag
	-- directly via make_context overrides; this test exercises the real
	-- BLACKBOARDS + perception read that runs in-game.
	describe("build_context dormant daemonhost flag (#17)", function()
		local SharedRules = dofile("scripts/mods/BetterBots/shared_rules.lua")
		local _saved_has_extension
		local _saved_blackboards
		local _saved_alive

		before_each(function()
			_saved_has_extension = _G.ScriptUnit.has_extension
			_saved_blackboards = rawget(_G, "BLACKBOARDS")
			_saved_alive = rawget(_G, "ALIVE")

			-- Re-init with shared_rules so build_context consults
			-- DAEMONHOST_BREED_NAMES when inspecting target_breed.
			helper.init_split_heuristics(Heuristics, {
				fixed_time = function()
					return fixed_t
				end,
				decision_context_cache = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = 6,
				combat_ability_identity = CombatAbilityIdentity,
				shared_rules = SharedRules,
			})

			-- Stub unit_data_system for the DH target unit so _enemy_breed
			-- returns a chaos_daemonhost breed with monster tag.
			_G.ScriptUnit.has_extension = function(unit, system_name)
				if unit == "dh_unit" and system_name == "unit_data_system" then
					return helper.make_minion_unit_data_extension({
						name = "chaos_daemonhost",
						tags = { monster = true, witch = true },
					})
				end
				return nil
			end

			_G.BLACKBOARDS = {}
			_G.ALIVE = setmetatable({}, {
				__index = function()
					return true
				end,
			})
		end)

		after_each(function()
			_G.ScriptUnit.has_extension = _saved_has_extension
			_G.BLACKBOARDS = _saved_blackboards
			_G.ALIVE = _saved_alive
		end)

		it("sets flag true when DH has no perception blackboard (fail-safe dormant)", function()
			local blackboard = { perception = { target_enemy = "dh_unit" } }
			local ctx = Heuristics.build_context("bot1", blackboard)
			assert.is_true(ctx.target_is_monster)
			assert.is_true(ctx.target_is_dormant_daemonhost)
			assert.equals("missing", ctx.target_daemonhost_aggro_state)
		end)

		it("sets flag true when DH perception aggro_state is passive", function()
			local blackboard = { perception = { target_enemy = "dh_unit" } }
			BLACKBOARDS["dh_unit"] = { perception = { aggro_state = "passive" } }
			local ctx = Heuristics.build_context("bot1", blackboard)
			assert.is_true(ctx.target_is_dormant_daemonhost)
			assert.equals("passive", ctx.target_daemonhost_aggro_state)
		end)

		it("sets flag true when DH perception aggro_state is alerted", function()
			local blackboard = { perception = { target_enemy = "dh_unit" } }
			BLACKBOARDS["dh_unit"] = { perception = { aggro_state = "alerted" } }
			local ctx = Heuristics.build_context("bot1", blackboard)
			assert.is_true(ctx.target_is_dormant_daemonhost)
			assert.equals("alerted", ctx.target_daemonhost_aggro_state)
		end)

		it("clears flag when DH perception aggro_state is aggroed", function()
			local blackboard = { perception = { target_enemy = "dh_unit" } }
			BLACKBOARDS["dh_unit"] = { perception = { aggro_state = "aggroed" } }
			local ctx = Heuristics.build_context("bot1", blackboard)
			assert.is_true(ctx.target_is_monster)
			assert.is_false(ctx.target_is_dormant_daemonhost)
			assert.equals("aggroed", ctx.target_daemonhost_aggro_state)
		end)

		it("clears flag when DH is aggroed on a different unit (global semantics)", function()
			-- The whole group commits once any DH enters aggroed — target_unit
			-- identity must not matter for the dormancy discriminator.
			local blackboard = { perception = { target_enemy = "dh_unit" } }
			BLACKBOARDS["dh_unit"] = {
				perception = { aggro_state = "aggroed", target_unit = "some_other_bot" },
			}
			local ctx = Heuristics.build_context("bot1", blackboard)
			assert.is_false(ctx.target_is_dormant_daemonhost)
			assert.equals("aggroed", ctx.target_daemonhost_aggro_state)
		end)

		it("leaves flag false for non-daemonhost monster breeds", function()
			_G.ScriptUnit.has_extension = function(unit, system_name)
				if unit == "beast_unit" and system_name == "unit_data_system" then
					return helper.make_minion_unit_data_extension({
						name = "chaos_beast_of_nurgle",
						tags = { monster = true },
					})
				end
				return nil
			end

			local blackboard = { perception = { target_enemy = "beast_unit" } }
			BLACKBOARDS["beast_unit"] = { perception = { aggro_state = "passive" } }
			local ctx = Heuristics.build_context("bot1", blackboard)
			assert.is_true(ctx.target_is_monster)
			assert.is_false(ctx.target_is_dormant_daemonhost)
			assert.is_nil(ctx.target_daemonhost_aggro_state)
		end)
	end)
end)

local H = require("tests.heuristics_helper")
local helper = H.helper
local CombatAbilityIdentity = H.CombatAbilityIdentity
local Heuristics = H.Heuristics

describe("heuristics", function()
	describe("build_context", function()
		local saved_managers
		local saved_position_lookup
		local saved_script_unit
		local saved_alive
		local saved_unit
		local liquid_results_return_mode
		local liquid_area_system
		local side_system
		local current_fixed_t
		local captured_liquid_results
		local script_unit_extensions
		local game_object_ids
		local game_object_fields
		local unit_alive_lookup
		local liquid_area_template_name
		local liquid_area_source_side
		local saved_liquid_area_templates
		-- Mirrors in_liquid_buff_template_name from
		-- settings/liquid_area/liquid_area_templates/minion_liquid_area_templates.lua:5-8,19-22,195-201
		-- and player_liquid_area_templates.lua:5-9.
		local LIQUID_AREA_TEMPLATES = {
			cultist_flamer_liquid_paint = { in_liquid_buff_template_name = "cultist_flamer_in_fire_liquid" },
			renegade_flamer_liquid_paint = { in_liquid_buff_template_name = "renegade_flamer_in_fire_liquid" },
			cultist_grenadier_gas = { in_liquid_buff_template_name = "in_cultist_grenadier_gas" },
			fire_grenade = { in_liquid_buff_template_name = "flame_grenade_liquid_area" },
		}

		before_each(function()
			liquid_results_return_mode = "table"
			liquid_area_system = nil
			liquid_area_template_name = "cultist_grenadier_gas"
			liquid_area_source_side = "villains"
			saved_liquid_area_templates = package.loaded["scripts/settings/liquid_area/liquid_area_templates"]
			package.loaded["scripts/settings/liquid_area/liquid_area_templates"] = LIQUID_AREA_TEMPLATES
			side_system = nil
			current_fixed_t = 42
			captured_liquid_results = {}
			saved_managers = rawget(_G, "Managers")
			saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
			saved_script_unit = rawget(_G, "ScriptUnit")
			saved_alive = rawget(_G, "ALIVE")
			saved_unit = rawget(_G, "Unit")
			script_unit_extensions = nil
			game_object_ids = {}
			game_object_fields = {}
			unit_alive_lookup = {}

			_G.Managers = {
				state = {
					extension = {
						system = function(_, system_name)
							if system_name == "liquid_area_system" then
								return liquid_area_system
							end
							if system_name == "side_system" then
								return side_system
							end

							assert.is_true(false, "unexpected system lookup: " .. tostring(system_name))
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
			_G.POSITION_LOOKUP = {
				hazard_bot = "hazard_pos",
				target_enemy = "target_pos",
				mastiff = "dog_pos",
			}
			_G.ALIVE = {
				mastiff = true,
			}
			_G.Unit = {
				alive = function(unit)
					return unit_alive_lookup[unit] == true
				end,
			}
			_G.ScriptUnit = {
				has_extension = function(unit, extension_name)
					local extensions = script_unit_extensions and script_unit_extensions[unit]
					return extensions and extensions[extension_name] or nil
				end,
			}
			liquid_area_system = helper.make_liquid_area_system_double({
				find_liquid_areas_in_position = function(_, position, results)
					captured_liquid_results[#captured_liquid_results + 1] = results

					if position == "hazard_pos" then
						results[1] = {
							source_side_name = function()
								return liquid_area_source_side
							end,
							area_template_name = function()
								return liquid_area_template_name
							end,
						}

						if liquid_results_return_mode == "number" then
							return 1
						end
					end

					return results
				end,
			})
			helper.init_split_heuristics(Heuristics, {
				fixed_time = function()
					return current_fixed_t
				end,
				decision_context_cache = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = 6,
				is_testing_profile = function()
					return false
				end,
				combat_ability_identity = CombatAbilityIdentity,
			})
		end)

		after_each(function()
			_G.Managers = saved_managers
			_G.POSITION_LOOKUP = saved_position_lookup
			_G.ScriptUnit = saved_script_unit
			_G.ALIVE = saved_alive
			_G.Unit = saved_unit
			_G.GameSession = nil
			package.loaded["scripts/settings/liquid_area/liquid_area_templates"] = saved_liquid_area_templates
		end)

		it("marks context as hazardous when hostile liquid overlaps the bot position", function()
			local context = Heuristics.build_context("hazard_bot", nil)
			assert.is_true(context.in_hazard)
		end)

		it("handles liquid area api returning the results table instead of a count", function()
			liquid_results_return_mode = "table"

			local ok, context = pcall(Heuristics.build_context, "hazard_bot", nil)

			assert.is_true(ok)
			assert.is_true(context.in_hazard)
		end)

		it("copies target ally need type from perception", function()
			local context = Heuristics.build_context("hazard_bot", {
				perception = {
					target_ally_needs_aid = true,
					target_ally_need_type = "in_need_of_heal",
					target_ally_distance = 7,
					target_ally = "ally_unit",
				},
			})

			assert.is_true(context.target_ally_needs_aid)
			assert.equals("in_need_of_heal", context.target_ally_need_type)
			assert.equals(7, context.target_ally_distance)
		end)

		it("reuses the liquid overlap buffer across frames", function()
			local first_context = Heuristics.build_context("hazard_bot", nil)
			current_fixed_t = 43
			local second_context = Heuristics.build_context("hazard_bot", nil)

			assert.is_true(first_context.in_hazard)
			assert.is_true(second_context.in_hazard)
			assert.are.equal(2, #captured_liquid_results)
			assert.are.equal(captured_liquid_results[1], captured_liquid_results[2])
		end)

		it("counts both flamer liquid paint templates as hazards for a villain source", function()
			for _, template_name in ipairs({ "cultist_flamer_liquid_paint", "renegade_flamer_liquid_paint" }) do
				liquid_area_template_name = template_name
				current_fixed_t = current_fixed_t + 1

				local context = Heuristics.build_context("hazard_bot", nil)

				assert.is_true(context.in_hazard, template_name)
			end
		end)

		it("does not count a hero-sourced liquid area as a hazard", function()
			liquid_area_template_name = "fire_grenade"
			liquid_area_source_side = "heroes"

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_false(context.in_hazard)
		end)

		it("captures the live companion unit and positions in context", function()
			_G.ALIVE.target_enemy = true
			unit_alive_lookup.mastiff = true
			script_unit_extensions = {
				hazard_bot = {
					companion_spawner_system = helper.make_companion_spawner_extension({
						companion_units = { "mastiff" },
					}),
				},
				target_enemy = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "chaos_poxwalker",
						tags = { minion = true },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", {
				perception = {
					target_enemy = "target_enemy",
				},
			})

			assert.equals("mastiff", context.companion_unit)
			assert.equals("dog_pos", context.companion_position)
			assert.equals("target_pos", context.target_enemy_position)
		end)

		it("counts enemies near the live companion position", function()
			_G.POSITION_LOOKUP = {
				hazard_bot = { x = 0, y = 0, z = 0 },
				mastiff = { x = 10, y = 0, z = 0 },
				enemy_1 = { x = 10, y = 0, z = 0 },
				enemy_2 = { x = 13, y = 0, z = 0 },
				enemy_3 = { x = 14.5, y = 0, z = 0 },
				enemy_4 = { x = 16, y = 0, z = 0 },
			}
			_G.ALIVE.enemy_1 = true
			_G.ALIVE.enemy_2 = true
			_G.ALIVE.enemy_3 = true
			_G.ALIVE.enemy_4 = true
			unit_alive_lookup.mastiff = true
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						relation_units = function(_, relation)
							assert.equals("enemy", relation)
							return { "enemy_1", "enemy_2", "enemy_3", "enemy_4" }
						end,
					},
				},
			})
			script_unit_extensions = {
				hazard_bot = {
					companion_spawner_system = helper.make_companion_spawner_extension({
						companion_units = { "mastiff" },
					}),
				},
				enemy_1 = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "chaos_poxwalker",
						tags = { minion = true },
						challenge_rating = 0.5,
					}),
				},
				enemy_2 = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "chaos_poxwalker",
						tags = { minion = true },
						challenge_rating = 0.5,
					}),
				},
				enemy_3 = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "chaos_poxwalker",
						tags = { minion = true },
						challenge_rating = 0.5,
					}),
				},
				enemy_4 = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "chaos_poxwalker",
						tags = { minion = true },
						challenge_rating = 0.5,
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.equals(3, context.companion_nearby_count)
			assert.equals(1.5, context.companion_nearby_challenge)
		end)

		it("counts priority enemies and monsters near the live companion position", function()
			_G.POSITION_LOOKUP = {
				hazard_bot = { x = 0, y = 0, z = 0 },
				mastiff = { x = 10, y = 0, z = 0 },
				elite_enemy = { x = 10, y = 0, z = 0 },
				special_enemy = { x = 13, y = 0, z = 0 },
				monster_enemy = { x = 14.5, y = 0, z = 0 },
				far_elite = { x = 16, y = 0, z = 0 },
			}
			_G.ALIVE.elite_enemy = true
			_G.ALIVE.special_enemy = true
			_G.ALIVE.monster_enemy = true
			_G.ALIVE.far_elite = true
			unit_alive_lookup.mastiff = true
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						relation_units = function(_, relation)
							assert.equals("enemy", relation)
							return { "elite_enemy", "special_enemy", "monster_enemy", "far_elite" }
						end,
					},
				},
			})
			script_unit_extensions = {
				hazard_bot = {
					companion_spawner_system = helper.make_companion_spawner_extension({
						companion_units = { "mastiff" },
					}),
				},
				elite_enemy = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "renegade_executor",
						tags = { elite = true },
					}),
				},
				special_enemy = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "renegade_gunner",
						tags = { special = true },
					}),
				},
				monster_enemy = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "chaos_plague_ogryn",
						tags = { monster = true },
					}),
				},
				far_elite = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "renegade_executor",
						tags = { elite = true },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.equals(3, context.companion_nearby_count)
			assert.equals(2, context.companion_nearby_elite_special_count)
			assert.equals(1, context.companion_nearby_monster_count)
		end)

		it("captures the live companion when ALIVE is missing but Unit.alive succeeds", function()
			_G.ALIVE.mastiff = nil
			unit_alive_lookup.mastiff = true
			script_unit_extensions = {
				hazard_bot = {
					companion_spawner_system = helper.make_companion_spawner_extension({
						companion_units = { "mastiff" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.equals("mastiff", context.companion_unit)
			assert.equals("dog_pos", context.companion_position)
		end)

		it("captures the live companion when ALIVE is stale but Unit.alive succeeds", function()
			_G.ALIVE.mastiff = false
			unit_alive_lookup.mastiff = true
			script_unit_extensions = {
				hazard_bot = {
					companion_spawner_system = helper.make_companion_spawner_extension({
						companion_units = { "mastiff" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.equals("mastiff", context.companion_unit)
			assert.equals("dog_pos", context.companion_position)
		end)

		it("treats waking daemonhost stages as dormant even if aggro_state already flipped", function()
			_G.ALIVE.target_enemy = true
			game_object_ids.target_enemy = "daemonhost_go"
			game_object_fields.daemonhost_go = { stage = 5 }
			script_unit_extensions = {
				target_enemy = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "chaos_daemonhost",
						tags = { monster = true },
					}),
				},
			}

			helper.init_split_heuristics(Heuristics, {
				fixed_time = function()
					return current_fixed_t
				end,
				decision_context_cache = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = 6,
				is_testing_profile = function()
					return false
				end,
				combat_ability_identity = CombatAbilityIdentity,
				shared_rules = dofile("scripts/mods/BetterBots/shared_rules.lua"),
				is_daemonhost_avoidance_enabled = function()
					return true
				end,
			})

			local context = Heuristics.build_context("hazard_bot", {
				perception = {
					target_enemy = "target_enemy",
				},
			})

			assert.is_true(context.target_is_dormant_daemonhost)
		end)

		it("uses the shared daemonhost aggro stage marker", function()
			_G.ALIVE.target_enemy = true
			script_unit_extensions = {
				target_enemy = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "chaos_daemonhost",
						tags = { monster = true },
					}),
				},
			}

			helper.init_split_heuristics(Heuristics, {
				fixed_time = function()
					return current_fixed_t
				end,
				decision_context_cache = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = 6,
				is_testing_profile = function()
					return false
				end,
				combat_ability_identity = CombatAbilityIdentity,
				shared_rules = {
					DAEMONHOST_BREED_NAMES = {
						chaos_daemonhost = true,
					},
					DAEMONHOST_STAGE_AGGROED = 42,
					daemonhost_state = function(unit)
						assert.equals("target_enemy", unit)
						return "alerted", 42
					end,
				},
				is_daemonhost_avoidance_enabled = function()
					return true
				end,
			})

			local context = Heuristics.build_context("hazard_bot", {
				perception = {
					target_enemy = "target_enemy",
				},
			})

			assert.is_false(context.target_is_dormant_daemonhost)
			assert.equals(42, context.target_daemonhost_stage)
		end)

		it("rechecks daemonhost keepout for a grenade aimed at another enemy than the target", function()
			-- Grenade tactics can aim at a pack member perception never targeted (#80).
			_G.POSITION_LOOKUP.near_daemonhost = "near_daemonhost_pos"
			_G.POSITION_LOOKUP.far_enemy = "far_enemy_pos"
			helper.init_split_heuristics(Heuristics, {
				fixed_time = function()
					return current_fixed_t
				end,
				decision_context_cache = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = 6,
				is_testing_profile = function()
					return false
				end,
				combat_ability_identity = CombatAbilityIdentity,
				is_daemonhost_avoidance_enabled = function()
					return true
				end,
				is_position_near_daemonhost = function(unit, position)
					assert.equals("hazard_bot", unit)
					return position == "near_daemonhost_pos", "daemonhost_unit", 4
				end,
			})
			local context = { target_enemy = "target_enemy", target_is_near_dormant_daemonhost = true }

			local away = Heuristics.normalize_grenade_context("hazard_bot", context, "far_enemy")
			assert.is_false(away.target_is_near_dormant_daemonhost, "an enemy outside keepout is a safe aim")

			context.target_is_near_dormant_daemonhost = false
			local near = Heuristics.normalize_grenade_context("hazard_bot", context, "near_daemonhost")
			assert.is_true(near.target_is_near_dormant_daemonhost, "an enemy inside keepout must veto the throw")
		end)

		it("logs current target distance to a known non-aggroed daemonhost once per range bucket", function()
			local debug_logs = {}
			_G.ALIVE.target_enemy = true
			script_unit_extensions = {
				target_enemy = {
					unit_data_system = helper.make_minion_unit_data_extension({
						name = "renegade_executor",
						tags = { elite = true },
					}),
				},
			}
			helper.init_split_heuristics(Heuristics, {
				fixed_time = function()
					return current_fixed_t
				end,
				decision_context_cache = {},
				super_armor_breed_cache = {},
				ARMOR_TYPE_SUPER_ARMOR = 6,
				is_testing_profile = function()
					return false
				end,
				combat_ability_identity = CombatAbilityIdentity,
				debug_enabled = function()
					return true
				end,
				debug_log = function(key, fixed_t, message)
					debug_logs[#debug_logs + 1] = {
						key = key,
						fixed_t = fixed_t,
						message = message,
					}
				end,
				is_position_near_daemonhost = function(unit, position)
					assert.equals("hazard_bot", unit)
					assert.equals("target_pos", position)
					return false, "daemonhost_unit", 16 * 16
				end,
			})

			Heuristics.build_context("hazard_bot", {
				perception = {
					target_enemy = "target_enemy",
				},
			})
			current_fixed_t = 43
			Heuristics.build_context("hazard_bot", {
				perception = {
					target_enemy = "target_enemy",
				},
			})

			assert.equals(1, #debug_logs)
			assert.equals("target_daemonhost_range:hazard_bot:target_enemy:daemonhost_unit:near", debug_logs[1].key)
			assert.matches("target near daemonhost scan target=renegade_executor", debug_logs[1].message)
			assert.matches("target_unit=target_enemy", debug_logs[1].message)
			assert.matches("daemonhost=daemonhost_unit", debug_logs[1].message)
			assert.matches("bucket=near", debug_logs[1].message)
			assert.matches("target_dh_dist=16.0", debug_logs[1].message)
		end)

		it("counts grenadiers (no breed.ranged, game_object_type=minion_ranged) as ranged", function()
			local grenadier_breed = {
				tags = { minion = true, special = true },
				game_object_type = "minion_ranged",
				challenge_rating = 2,
			}
			script_unit_extensions = {
				hazard_bot = {
					perception_system = helper.make_bot_perception_extension({
						enemies = { "grenadier_unit" },
					}),
				},
				grenadier_unit = {
					unit_data_system = helper.make_minion_unit_data_extension(grenadier_breed),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.equals(1, context.ranged_count)
			assert.equals(0, context.melee_count)
		end)

		it("captures the current weapon template in context", function()
			script_unit_extensions = {
				hazard_bot = {
					unit_data_system = helper.make_player_unit_data_extension({
						weapon_action = { template_name = "forcestaff_p1_m1" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.equals("forcestaff_p1_m1", context.current_weapon_template_name)
		end)

		it("defaults when no allies are interacting", function()
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						valid_player_units = { "hazard_bot" },
					},
				},
			})

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_false(context.ally_interacting)
			assert.is_nil(context.ally_interaction_type)
			assert.is_nil(context.ally_interacting_unit)
			assert.is_nil(context.ally_interacting_distance)
			assert.is_nil(context.ally_interaction_profile)
		end)

		it("detects shield interactions via interacting character state", function()
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						valid_player_units = { "hazard_bot", "ally_unit" },
					},
				},
			})
			_G.ALIVE.ally_unit = true
			_G.POSITION_LOOKUP.hazard_bot = { x = 0, y = 0, z = 0 }
			_G.POSITION_LOOKUP.ally_unit = { x = 3, y = 0, z = 0 }
			script_unit_extensions = {
				ally_unit = {
					unit_data_system = helper.make_player_unit_data_extension({
						character_state = { state_name = "interacting" },
						interacting_character_state = { interaction_template = "scanning" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_true(context.ally_interacting)
			assert.equals("scanning", context.ally_interaction_type)
			assert.equals("ally_unit", context.ally_interacting_unit)
			assert.equals("shield", context.ally_interaction_profile)
		end)

		it("detects live ally interactions when ALIVE is missing but Unit.alive succeeds", function()
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						valid_player_units = { "hazard_bot", "ally_unit" },
					},
				},
			})
			unit_alive_lookup.ally_unit = true
			_G.POSITION_LOOKUP.hazard_bot = { x = 0, y = 0, z = 0 }
			_G.POSITION_LOOKUP.ally_unit = { x = 3, y = 0, z = 0 }
			script_unit_extensions = {
				ally_unit = {
					unit_data_system = helper.make_player_unit_data_extension({
						character_state = { state_name = "interacting" },
						interacting_character_state = { interaction_template = "scanning" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_true(context.ally_interacting)
			assert.equals("scanning", context.ally_interaction_type)
			assert.equals("ally_unit", context.ally_interacting_unit)
			assert.equals("shield", context.ally_interaction_profile)
		end)

		it("detects shield interactions via minigame character state", function()
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						valid_player_units = { "hazard_bot", "ally_unit" },
					},
				},
			})
			_G.ALIVE.ally_unit = true
			_G.POSITION_LOOKUP.hazard_bot = { x = 0, y = 0, z = 0 }
			_G.POSITION_LOOKUP.ally_unit = { x = 3, y = 0, z = 0 }
			script_unit_extensions = {
				ally_unit = {
					unit_data_system = helper.make_player_unit_data_extension({
						character_state = { state_name = "minigame" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_true(context.ally_interacting)
			assert.equals("minigame", context.ally_interaction_type)
			assert.equals("ally_unit", context.ally_interacting_unit)
			assert.equals("shield", context.ally_interaction_profile)
		end)

		it("detects escort interactions via luggable slot", function()
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						valid_player_units = { "hazard_bot", "ally_unit" },
					},
				},
			})
			_G.ALIVE.ally_unit = true
			_G.POSITION_LOOKUP.hazard_bot = { x = 0, y = 0, z = 0 }
			_G.POSITION_LOOKUP.ally_unit = { x = 3, y = 0, z = 0 }
			script_unit_extensions = {
				ally_unit = {
					unit_data_system = helper.make_player_unit_data_extension({
						character_state = { state_name = "walking" },
						inventory = { wielded_slot = "slot_luggable" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_true(context.ally_interacting)
			assert.equals("luggable", context.ally_interaction_type)
			assert.equals("ally_unit", context.ally_interacting_unit)
			assert.equals("escort", context.ally_interaction_profile)
		end)

		it("skips self when scanning ally interactions", function()
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						valid_player_units = { "hazard_bot" },
					},
				},
			})
			script_unit_extensions = {
				hazard_bot = {
					unit_data_system = helper.make_player_unit_data_extension({
						character_state = { state_name = "minigame" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_false(context.ally_interacting)
			assert.is_nil(context.ally_interaction_type)
			assert.is_nil(context.ally_interacting_unit)
			assert.is_nil(context.ally_interaction_profile)
		end)

		it("ignores non-shield interaction types", function()
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						valid_player_units = { "hazard_bot", "ally_unit" },
					},
				},
			})
			_G.ALIVE.ally_unit = true
			script_unit_extensions = {
				ally_unit = {
					unit_data_system = helper.make_player_unit_data_extension({
						character_state = { state_name = "interacting" },
						interacting_character_state = { interaction_template = "ammunition" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_false(context.ally_interacting)
			assert.is_nil(context.ally_interaction_type)
			assert.is_nil(context.ally_interacting_unit)
			assert.is_nil(context.ally_interaction_profile)
		end)

		it("ignores dead allies", function()
			side_system = helper.make_side_system_double({
				side_by_unit = {
					hazard_bot = {
						valid_player_units = { "hazard_bot", "ally_unit" },
					},
				},
			})
			script_unit_extensions = {
				ally_unit = {
					unit_data_system = helper.make_player_unit_data_extension({
						character_state = { state_name = "minigame" },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_false(context.ally_interacting)
			assert.is_nil(context.ally_interaction_type)
			assert.is_nil(context.ally_interacting_unit)
			assert.is_nil(context.ally_interaction_profile)
		end)

		it("picks the closest interacting ally", function()
			side_system = helper.make_side_system_double({
				side_by_unit = {
					bot_unit = {
						valid_player_units = { "bot_unit", "far_ally", "close_ally" },
					},
				},
			})
			_G.ALIVE.far_ally = true
			_G.ALIVE.close_ally = true
			_G.POSITION_LOOKUP.bot_unit = { x = 0, y = 0, z = 0 }
			_G.POSITION_LOOKUP.far_ally = { x = 10, y = 0, z = 0 }
			_G.POSITION_LOOKUP.close_ally = { x = 5, y = 0, z = 0 }
			script_unit_extensions = {
				far_ally = {
					unit_data_system = helper.make_player_unit_data_extension({
						character_state = { state_name = "minigame" },
					}),
				},
				close_ally = {
					unit_data_system = helper.make_player_unit_data_extension({
						character_state = { state_name = "minigame" },
					}),
				},
			}

			local context = Heuristics.build_context("bot_unit", nil)

			assert.is_true(context.ally_interacting)
			assert.equals("close_ally", context.ally_interacting_unit)
			assert.equals("shield", context.ally_interaction_profile)
			assert.is_true(math.abs(context.ally_interacting_distance - 5) < 0.001)
		end)

		describe("interacting ally distance bound", function()
			local function setup_interactor(distance)
				side_system = helper.make_side_system_double({
					side_by_unit = {
						bot_unit = {
							valid_player_units = { "bot_unit", "ally_unit" },
						},
					},
				})
				_G.ALIVE.ally_unit = true
				_G.POSITION_LOOKUP.bot_unit = { x = 0, y = 0, z = 0 }
				_G.POSITION_LOOKUP.ally_unit = { x = distance, y = 0, z = 0 }
				script_unit_extensions = {
					ally_unit = {
						unit_data_system = helper.make_player_unit_data_extension({
							character_state = { state_name = "walking" },
							inventory = { wielded_slot = "slot_luggable" },
						}),
					},
				}
			end

			it("ignores an interacting ally beyond the bound", function()
				setup_interactor(13)

				local context = Heuristics.build_context("bot_unit", nil)

				assert.is_false(context.ally_interacting)
				assert.is_nil(context.ally_interacting_unit)
				assert.is_nil(context.ally_interacting_distance)
			end)

			it("ignores an interacting ally without a known position", function()
				setup_interactor(3)
				_G.POSITION_LOOKUP.ally_unit = nil

				local context = Heuristics.build_context("bot_unit", nil)

				assert.is_false(context.ally_interacting)
			end)

			it("holds zealot relic when the only interactor is beyond the bound", function()
				setup_interactor(13)

				local context = Heuristics.build_context("bot_unit", nil)
				context.num_nearby = 1
				context.allies_in_coherency = 1
				local ok, rule = Heuristics.evaluate_item_heuristic("zealot_relic", context)

				assert.is_false(ok)
				assert.is_not.matches("protect_interactor", rule)
			end)

			it("fires zealot relic when the interactor is inside the bound with an enemy nearby", function()
				setup_interactor(8)

				local context = Heuristics.build_context("bot_unit", nil)
				context.num_nearby = 1
				context.allies_in_coherency = 1
				local ok, rule = Heuristics.evaluate_item_heuristic("zealot_relic", context)

				assert.is_true(ok)
				assert.matches("protect_interactor", rule)
			end)
		end)

		it("exposes empty talents + zero current_stacks for vanilla bots lacking extensions", function()
			local context = Heuristics.build_context("hazard_bot", nil)

			assert.are.same({}, context.talents)
			assert.equals(0, context.current_stacks("zealot_martyrdom_base"))
			assert.equals(0, context.current_stacks("any_other_buff"))
		end)

		it("surfaces talent tiers and buff stacks when player extensions are present", function()
			script_unit_extensions = {
				hazard_bot = {
					talent_system = helper.make_player_talent_extension({
						talents = {
							zealot_martyrdom = 1,
							zealot_blazing_piety = 3,
						},
					}),
					buff_system = helper.make_player_buff_extension({
						stacks = {
							zealot_martyrdom_base = 2,
							psyker_warp_charge = 4,
						},
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.equals(1, context.talents["zealot_martyrdom"])
			assert.equals(3, context.talents["zealot_blazing_piety"])
			assert.is_nil(context.talents["zealot_not_taken"])
			assert.equals(2, context.current_stacks("zealot_martyrdom_base"))
			assert.equals(4, context.current_stacks("psyker_warp_charge"))
			assert.equals(0, context.current_stacks("absent_buff"))
		end)

		it("keeps current_stacks at zero when only the talent extension is present", function()
			script_unit_extensions = {
				hazard_bot = {
					talent_system = helper.make_player_talent_extension({
						talents = { zealot_martyrdom = 1 },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.equals(1, context.talents["zealot_martyrdom"])
			assert.equals(0, context.current_stacks("zealot_martyrdom_base"))
		end)

		it("keeps talents empty when only the buff extension is present", function()
			script_unit_extensions = {
				hazard_bot = {
					buff_system = helper.make_player_buff_extension({
						stacks = { psyker_warp_charge = 5 },
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.are.same({}, context.talents)
			assert.equals(5, context.current_stacks("psyker_warp_charge"))
		end)

		it("falls back to empty talents when the talent extension returns nil", function()
			script_unit_extensions = {
				hazard_bot = {
					talent_system = helper.make_player_talent_extension({
						talents = nil,
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.are.same({}, context.talents)
		end)

		it("exposes the combat ability's active flag and remaining charges", function()
			script_unit_extensions = {
				hazard_bot = {
					unit_data_system = helper.make_player_unit_data_extension({
						combat_ability = { active = true },
					}),
					ability_system = helper.make_player_ability_extension({
						remaining_ability_charges_value = 3,
					}),
				},
			}

			local context = Heuristics.build_context("hazard_bot", nil)

			assert.is_true(context.combat_ability_active)
			assert.equals(3, context.combat_ability_charges)
		end)
	end)
end)

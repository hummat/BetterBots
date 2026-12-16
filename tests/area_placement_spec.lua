local test_helper = require("tests.test_helper")

-- Independent replay of BallisticRaycast.cast (ballistic_raycast.lua:9-38) with the
-- ActionAimForceField arguments (action_aim_force_field.lua:35-40) over a flat floor
-- `drop` metres below the eye. Returns the flat landing distance for a first-person pitch.
local function force_field_landing_distance(pitch, drop)
	local angle = pitch + math.pi / 16
	local time_step = 2 / 10
	local vx, vz = 12.5 * math.cos(angle), 12.5 * math.sin(angle)
	local x, z = 0, 0
	for _ = 1, 10 do
		local nx, nz = x + vx * time_step, z + vz * time_step
		if nz <= -drop then
			return x + (nx - x) * (z + drop) / (z - nz)
		end
		vz = vz - 19.64 * time_step
		x, z = nx, nz
	end
	return nil
end

local function member(x, y, human)
	return { x = x, y = y, z = 0, human = human == true }
end

describe("area_placement", function()
	local AreaPlacement
	local bot, human, ally, enemy, other_ally
	local now, debug_logs, aim_calls, features, saved_globals

	local function unit_label(unit)
		return type(unit) == "table" and unit.name or tostring(unit)
	end

	local function find_log(prefix)
		for i = 1, #debug_logs do
			if debug_logs[i].key:sub(1, #prefix) == prefix then
				return debug_logs[i]
			end
		end
		return nil
	end

	before_each(function()
		bot = { name = "bot" }
		human = { name = "human" }
		ally = { name = "ally" }
		other_ally = { name = "other_ally" }
		enemy = { name = "enemy" }
		now = 10
		debug_logs = {}
		aim_calls = {}
		features = { team_area_placement = true, revive_cover = true }

		saved_globals = {
			ScriptUnit = rawget(_G, "ScriptUnit"),
			Managers = rawget(_G, "Managers"),
			POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP"),
			Vector3 = rawget(_G, "Vector3"),
			Quaternion = rawget(_G, "Quaternion"),
		}

		local extensions = {
			[bot] = {
				unit_data_system = test_helper.make_player_unit_data_extension({
					first_person = { position = { x = 0, y = 0, z = 1.6 } },
				}),
				input_system = test_helper.make_player_input_extension({
					bot_unit_input = test_helper.make_bot_unit_input({
						set_aiming = function(_, aiming, soft, use_rotation)
							aim_calls[#aim_calls + 1] = { aiming = aiming, soft = soft, use_rotation = use_rotation }
						end,
						set_aim_rotation = function(_, rotation)
							aim_calls[#aim_calls + 1] = { rotation = rotation }
						end,
					}),
				}),
			},
		}
		_G.ScriptUnit = test_helper.make_script_unit_mock(extensions)
		local side = { valid_player_units = { bot, human, ally } }
		local side_system = test_helper.make_side_system_double({ side_by_unit = { [bot] = side } })
		_G.Managers = {
			state = {
				extension = {
					system = function(_, name)
						return name == "side_system" and side_system or nil
					end,
				},
				-- PlayerUnitSpawnManager.owner (player_unit_spawn_manager.lua) and
				-- HumanPlayer/BotPlayer.is_human_controlled.
				player_unit_spawn = {
					owner = function(_, unit)
						return {
							is_human_controlled = function()
								return unit == human
							end,
						}
					end,
				},
			},
		}
		_G.POSITION_LOOKUP = {
			[bot] = { x = 0, y = 0, z = 0 },
			[human] = { x = 5, y = 0, z = 0 },
			[ally] = { x = 0, y = 20, z = 0 },
			[enemy] = { x = 5, y = 8, z = 0 },
			[other_ally] = { x = -3, y = 0, z = 0 },
		}
		_G.Vector3 = setmetatable({
			up = function()
				return { x = 0, y = 0, z = 1 }
			end,
			right = function()
				return { x = 1, y = 0, z = 0 }
			end,
		}, {
			__call = function(_, x, y, z)
				return { x = x, y = y, z = z }
			end,
		})
		-- Quaternion(axis, angle), Quaternion.look and Quaternion.multiply as composed in
		-- ballistic_raycast.lua:17 and bot_unit_input.lua:186-196.
		_G.Quaternion = setmetatable({
			look = function(direction)
				return { look = direction }
			end,
			multiply = function(a, b)
				return { look = a.look, pitch = b.angle }
			end,
		}, {
			__call = function(_, axis, angle)
				return { axis = axis, angle = angle }
			end,
		})

		AreaPlacement = dofile("scripts/mods/BetterBots/area_placement.lua")
		AreaPlacement.init({
			debug_log = function(key, t, message)
				debug_logs[#debug_logs + 1] = { key = key, t = t, message = message }
			end,
			unit_label = unit_label,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return now
			end,
			is_feature_enabled = function(name)
				return features[name] == true
			end,
		})
	end)

	after_each(function()
		for name, value in pairs(saved_globals) do
			rawset(_G, name, value)
		end
	end)

	describe("choose_point", function()
		local dome, wall

		before_each(function()
			dome = AreaPlacement.geometry("psyker_force_field_dome")
			wall = AreaPlacement.geometry("psyker_force_field")
		end)

		it("centres a dome on the human and the allies standing with them", function()
			local bot_position = member(0, 0)
			local members = { bot_position, member(5, 0, true), member(6, 1), member(5, -1) }

			local point, mode = AreaPlacement.choose_point(dome, bot_position, members, nil, nil, 9)
			local covered = AreaPlacement.coverage(point, members, dome.radius)

			assert.equals("human_team", mode)
			assert.is_true(math.abs(point.x - 16 / 3) < 1e-6)
			assert.is_true(math.abs(point.y) < 1e-6)
			assert.equals(4, covered)
		end)

		it("puts the dome on the human when the other allies stand apart", function()
			local bot_position = member(0, 0)
			local members = { bot_position, member(5, 0, true), member(5, 12) }

			local point = AreaPlacement.choose_point(dome, bot_position, members, nil, nil, 9)
			local covered, human_distance = AreaPlacement.coverage(point, members, dome.radius)

			assert.same({ x = 5, y = 0, z = 0 }, point)
			assert.equals(0, human_distance)
			assert.equals(2, covered)
		end)

		it("falls back to the bots' own group without a human in reach", function()
			local bot_position = member(0, 0)
			local members = { bot_position, member(2, 0), member(40, 0, true) }

			local point, mode = AreaPlacement.choose_point(dome, bot_position, members, nil, nil, 9)

			assert.equals("bot_team", mode)
			assert.same({ x = 1, y = 0, z = 0 }, point)
		end)

		it("pulls a point beyond the cast's reach back toward the caster", function()
			local bot_position = member(0, 0)
			local members = { bot_position, member(12, 0, true) }

			local point = AreaPlacement.choose_point(dome, bot_position, members, nil, nil, 9)

			assert.same({ x = 9, y = 0, z = 0 }, point)
		end)

		it("puts the shield between the team and the threat, on the threat's side", function()
			local bot_position = member(0, 0)
			local members = { bot_position, member(1, 0, true) }

			local east = AreaPlacement.choose_point(wall, bot_position, members, member(10, 0), nil, 9)
			local west = AreaPlacement.choose_point(wall, bot_position, members, member(-10, 0), nil, 9)
			local none, mode = AreaPlacement.choose_point(wall, bot_position, members, nil, nil, 9)

			assert.is_true(math.abs(east.x - 3.5) < 1e-9 and east.y == 0)
			assert.is_true(math.abs(west.x + 2.5) < 1e-9 and west.y == 0)
			assert.is_nil(none)
			assert.equals("no_threat", mode)
		end)

		it("keeps the shield halfway to a threat that is closer than the standoff", function()
			local bot_position = member(0, 0)

			local point = AreaPlacement.choose_point(wall, bot_position, { bot_position }, member(4, 0), nil, 9)

			assert.same({ x = 2, y = 0, z = 0 }, point)
		end)

		it("covers the downed ally instead of the team during revive cover", function()
			local bot_position = member(0, 0)
			local members = { bot_position, member(-6, 0, true), member(4, 3) }

			local dome_point, dome_mode =
				AreaPlacement.choose_point(dome, bot_position, members, member(10, 3), member(4, 3), 9)
			local wall_point = AreaPlacement.choose_point(wall, bot_position, members, member(10, 3), member(4, 3), 9)

			assert.equals("revive_cover", dome_mode)
			assert.same({ x = 4, y = 3, z = 0 }, dome_point)
			assert.same({ x = 7, y = 3, z = 0 }, wall_point)
		end)
	end)

	describe("solve_launch_angle", function()
		it("finds the angle whose cast lands at the requested distance", function()
			local cast = AreaPlacement.geometry("psyker_force_field_dome").cast

			local alpha = AreaPlacement.solve_launch_angle(cast, 6, -1.6)

			assert.is_true(math.abs(force_field_landing_distance(alpha - math.pi / 16, 1.6) - 6) < 0.05)
		end)

		it("reports a point the cast cannot reach", function()
			local cast = AreaPlacement.geometry("psyker_force_field_dome").cast

			local alpha, reason = AreaPlacement.solve_launch_angle(cast, 30, -1.6)

			assert.is_nil(alpha)
			assert.equals("out_of_reach", reason)
		end)
	end)

	describe("aim steering", function()
		it("logs the chosen point and steers the cast onto it until the plan ends", function()
			local context = test_helper.make_context()

			local plan = AreaPlacement.plan_cast(bot, "psyker_force_field_dome", context, "force_field_pressure", now)
			local steered = AreaPlacement.steer(plan, "force_field_regular", now)
			AreaPlacement.finish(plan, "placed", now)

			local place_log = find_log("area_place:psyker_force_field_dome:bot")
			assert.is_not_nil(place_log)
			assert.matches("point=%(5%.0, 0%.0, 0%.0%)", place_log.message)
			assert.matches("covered=2/3", place_log.message)
			assert.matches("human_dist=0.0", place_log.message)
			assert.is_true(steered)
			assert.same({ aiming = true, soft = false, use_rotation = true }, aim_calls[1])
			local rotation = aim_calls[2].rotation
			assert.same({ x = 5, y = 0, z = 0 }, rotation.look)
			assert.is_true(math.abs(force_field_landing_distance(rotation.pitch, 1.6) - 5) < 0.05)
			assert.same({ aiming = false, soft = false, use_rotation = false }, aim_calls[3])
			assert.is_not_nil(find_log("area_place_steer:psyker_force_field_dome:bot"))
		end)

		it("hands the aim back when the drone uses its instant profile", function()
			local plan = AreaPlacement.plan_cast(
				bot,
				"adamant_area_buff_drone",
				test_helper.make_context(),
				"drone_team_horde",
				now
			)

			AreaPlacement.steer(plan, nil, now)
			local steered = AreaPlacement.steer(plan, "drone_instant", now)

			assert.is_false(steered)
			assert.same({ aiming = false, soft = false, use_rotation = false }, aim_calls[#aim_calls])
			assert.is_not_nil(find_log("area_place_unsteerable:adamant_area_buff_drone:bot"))
		end)

		it("leaves the engine aim alone when team placement is off", function()
			features.team_area_placement = false

			local plan = AreaPlacement.plan_cast(
				bot,
				"psyker_force_field_dome",
				test_helper.make_context(),
				"force_field_pressure",
				now
			)

			assert.is_nil(plan)
		end)
	end)

	describe("revive cover", function()
		local held_target, released_target

		local function can_interact(target_unit)
			return AreaPlacement.on_can_interact(function()
				return true
			end, { _unit = bot }, target_unit, "revive")
		end

		before_each(function()
			held_target = test_helper.make_context({
				revive_cover_target = ally,
				revive_cover_distance = 4,
				target_ally_need_type = "knocked_down",
			})
			released_target = other_ally
		end)

		it("holds the revive until the cover item is placed", function()
			POSITION_LOOKUP[ally] = { x = 3, y = 4, z = 0 }
			local plan =
				AreaPlacement.plan_cast(bot, "psyker_force_field_dome", held_target, "force_field_revive_cover", now)

			local held = can_interact(ally)
			local other = can_interact(released_target)
			AreaPlacement.finish(plan, "placed", now + 0.8)
			local after = can_interact(ally)

			assert.is_false(held)
			assert.is_true(other)
			assert.is_true(after)
			assert.same({ x = 3, y = 4, z = 0 }, plan.point)
			assert.is_not_nil(find_log("revive_cover_cast:psyker_force_field_dome:bot"))
			assert.is_not_nil(find_log("revive_cover_hold:bot"))
			assert.matches("outcome=placed", find_log("revive_cover_release:psyker_force_field_dome:bot").message)
		end)

		it("releases a held revive once the hold times out", function()
			AreaPlacement.plan_cast(bot, "broker_ability_stimm_field", held_target, "stimm_revive_cover", now)

			local held = can_interact(ally)
			now = now + 3
			local after_timeout = can_interact(ally)

			assert.is_false(held)
			assert.is_true(after_timeout)
			assert.matches(
				"outcome=hold_timeout",
				find_log("revive_cover_release:broker_ability_stimm_field:bot").message
			)
		end)

		it("never holds a revive for a cast fired by another rule", function()
			AreaPlacement.plan_cast(bot, "psyker_force_field_dome", held_target, "force_field_pressure", now)

			assert.is_true(can_interact(ally))
			assert.is_nil(find_log("revive_cover_cast:"))
		end)

		it("never holds a revive while revive cover is off", function()
			features.revive_cover = false

			local plan =
				AreaPlacement.plan_cast(bot, "psyker_force_field_dome", held_target, "force_field_revive_cover", now)

			assert.is_nil(plan)
			assert.is_true(can_interact(ally))
		end)
	end)
end)

describe("revive cover context", function()
	local HeuristicsContext
	local bot, ally, now, cover_enabled, saved_globals, velocities

	local function build(behavior, overrides)
		now = now + 1
		local perception = {
			target_ally = ally,
			target_ally_needs_aid = true,
			target_ally_need_type = "knocked_down",
			target_ally_distance = 4,
		}
		for key, value in pairs(overrides or {}) do
			perception[key] = value
		end
		return HeuristicsContext.build_context(bot, { perception = perception, behavior = behavior })
	end

	before_each(function()
		bot = { name = "bot" }
		ally = { name = "ally" }
		now = 0
		cover_enabled = true
		velocities = {}
		saved_globals = {
			ScriptUnit = rawget(_G, "ScriptUnit"),
			Managers = rawget(_G, "Managers"),
			POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP"),
			HEALTH_ALIVE = rawget(_G, "HEALTH_ALIVE"),
		}

		_G.ScriptUnit = {
			has_extension = function(unit, system_name)
				if system_name == "locomotion_system" and velocities[unit] then
					-- PlayerUnitLocomotionExtension.current_velocity (player_unit_locomotion_extension.lua:1196).
					local velocity = velocities[unit]
					return test_helper.make_player_locomotion_extension({
						current_velocity = function()
							return velocity
						end,
					})
				end
				return nil
			end,
		}
		local side = { valid_player_units = { bot, ally } }
		local side_system = test_helper.make_side_system_double({ side_by_unit = { [bot] = side } })
		_G.Managers = {
			state = {
				extension = {
					system = function(_, name)
						return name == "side_system" and side_system or nil
					end,
				},
			},
		}
		_G.POSITION_LOOKUP = {
			[bot] = { x = 0, y = 0, z = 0 },
			[ally] = { x = 4, y = 0, z = 0 },
		}
		_G.HEALTH_ALIVE = { [ally] = true }

		HeuristicsContext = dofile("scripts/mods/BetterBots/heuristics_context.lua")
		HeuristicsContext.init({
			fixed_time = function()
				return now
			end,
			decision_context_cache = {},
			super_armor_breed_cache = {},
			ARMOR_TYPE_SUPER_ARMOR = 6,
			resolve_preset = function()
				return "balanced"
			end,
			debug_log = function() end,
			unit_label = tostring,
			debug_enabled = function()
				return false
			end,
			shared_rules = dofile("scripts/mods/BetterBots/shared_rules.lua"),
		})
		HeuristicsContext.wire({
			is_revive_cover_enabled = function()
				return cover_enabled
			end,
			is_area_placement_enabled = function()
				return true
			end,
		})
	end)

	after_each(function()
		for name, value in pairs(saved_globals) do
			rawset(_G, name, value)
		end
	end)

	it("names the downed ally the bot is walking to", function()
		local context = build({ interaction_unit = ally })

		assert.equals(ally, context.revive_cover_target)
		assert.equals(4, context.revive_cover_distance)
	end)

	it("drops the target once the bot has started the interaction", function()
		local context = build({ interaction_unit = ally, current_interaction_unit = ally })

		assert.is_nil(context.revive_cover_target)
	end)

	it("ignores an ally that only needs healing", function()
		local context = build({ interaction_unit = ally }, { target_ally_need_type = "in_need_of_attention_look" })

		assert.is_nil(context.revive_cover_target)
	end)

	it("ignores an ally beyond the cover range", function()
		_G.POSITION_LOOKUP[ally] = { x = 12, y = 0, z = 0 }

		local context = build({ interaction_unit = ally })

		assert.is_nil(context.revive_cover_target)
	end)

	it("stays empty while revive cover is off", function()
		cover_enabled = false

		local context = build({ interaction_unit = ally })

		assert.is_nil(context.revive_cover_target)
	end)

	it("counts allies inside the stimm radius and which of them are moving", function()
		_G.POSITION_LOOKUP[ally] = { x = 2, y = 0, z = 0 }
		velocities[ally] = { x = 3.5, y = 0, z = 0 }

		local moving = build({}, { target_ally_needs_aid = false })
		velocities[ally] = { x = 1, y = 0, z = 0 }
		local standing = build({}, { target_ally_needs_aid = false })

		assert.equals(1, moving.allies_within_3m)
		assert.equals(1, moving.allies_within_3m_moving)
		assert.equals(1, standing.allies_within_3m)
		assert.equals(0, standing.allies_within_3m_moving)
	end)

	it("counts allies inside the 7.5 m drone buff radius only", function()
		_G.POSITION_LOOKUP[ally] = { x = 7, y = 0, z = 0 }
		local inside = build({}, { target_ally_needs_aid = false })
		_G.POSITION_LOOKUP[ally] = { x = 8, y = 0, z = 0 }
		local outside = build({}, { target_ally_needs_aid = false })

		assert.equals(1, inside.allies_within_drone_radius)
		assert.equals(0, outside.allies_within_drone_radius)
	end)
end)

describe("revive cover and placement rules", function()
	local stimm, stimm_thresholds, force_field, drone

	before_each(function()
		local hive_scum = dofile("scripts/mods/BetterBots/heuristics_hive_scum.lua")
		stimm = hive_scum.item_heuristics.broker_ability_stimm_field
		stimm_thresholds = hive_scum.item_thresholds.broker_ability_stimm_field.balanced
		force_field = dofile("scripts/mods/BetterBots/heuristics_psyker.lua").item_heuristics.psyker_force_field_dome
		local arbites = dofile("scripts/mods/BetterBots/heuristics_arbites.lua")
		arbites.init({
			is_monster_signal_allowed = function()
				return false
			end,
		})
		drone = arbites.item_heuristics.adamant_area_buff_drone
	end)

	it("shields a downed ally before the revive while enemies are near", function()
		local cover =
			test_helper.make_context({ num_nearby = 1, revive_cover_target = "ally", revive_cover_distance = 6 })
		local no_cover = test_helper.make_context({ num_nearby = 1 })

		assert.same({ true, "force_field_revive_cover" }, { force_field(cover, { block_safe_toughness = 0.8 }) })
		assert.same({ false, "force_field_block_safe" }, { force_field(no_cover, { block_safe_toughness = 0.8 }) })
	end)

	it("drops the drone over a downed ally even without coherency", function()
		local cover =
			test_helper.make_context({ num_nearby = 2, revive_cover_target = "ally", revive_cover_distance = 6 })
		local quiet =
			test_helper.make_context({ num_nearby = 0, revive_cover_target = "ally", revive_cover_distance = 6 })

		assert.same({ true, "drone_revive_cover" }, { drone(cover, { block_low_value_enemies = 2 }) })
		assert.same({ false, "drone_block_no_allies" }, { drone(quiet, { block_low_value_enemies = 2 }) })
	end)

	it("drops Stimm Supply for revive cover only next to the downed ally", function()
		local close =
			test_helper.make_context({ num_nearby = 1, revive_cover_target = "ally", revive_cover_distance = 2.5 })
		local far =
			test_helper.make_context({ num_nearby = 1, revive_cover_target = "ally", revive_cover_distance = 6 })

		assert.same({ true, "stimm_revive_cover" }, { stimm(close, stimm_thresholds) })
		assert.same({ false, "stimm_block_no_allies" }, { stimm(far, stimm_thresholds) })
	end)

	it("fires Stimm Lab when allies cluster in a fight and the syringe is ready", function()
		local ready = test_helper.make_context({
			allies_in_coherency = 2,
			allies_within_3m = 2,
			num_nearby = 3,
			broker_syringe_ready = true,
		})
		local spent = test_helper.make_context({
			allies_in_coherency = 2,
			allies_within_3m = 2,
			num_nearby = 3,
			broker_syringe_ready = false,
		})

		assert.same({ true, "stimm_lab_team_buff" }, { stimm(ready, stimm_thresholds) })
		assert.same({ false, "stimm_hold" }, { stimm(spent, stimm_thresholds) })
	end)

	it("holds Stimm Supply while every close ally is on the move", function()
		local moving = test_helper.make_context({
			allies_in_coherency = 2,
			allies_within_3m = 2,
			allies_within_3m_moving = 2,
			num_nearby = 3,
			broker_syringe_ready = true,
		})
		local one_standing = test_helper.make_context({
			allies_in_coherency = 2,
			allies_within_3m = 2,
			allies_within_3m_moving = 1,
			num_nearby = 3,
			broker_syringe_ready = true,
		})

		assert.same({ false, "stimm_block_team_moving" }, { stimm(moving, stimm_thresholds) })
		assert.same({ true, "stimm_lab_team_buff" }, { stimm(one_standing, stimm_thresholds) })
	end)

	it("waits for a corrupted ally to come within the field before cleansing", function()
		local away = test_helper.make_context({
			allies_in_coherency = 1,
			max_ally_corruption_pct = 0.5,
			area_placement_enabled = true,
		})
		local close = test_helper.make_context({
			allies_in_coherency = 1,
			allies_within_3m = 1,
			max_ally_corruption_pct = 0.5,
			area_placement_enabled = true,
		})

		assert.same({ false, "stimm_wait_allies_in_range" }, { stimm(away, stimm_thresholds) })
		assert.same({ true, "stimm_corruption_heal" }, { stimm(close, stimm_thresholds) })
	end)
end)

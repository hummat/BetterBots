local test_helper = require("tests.test_helper")
local CoverSeeking = dofile("scripts/mods/BetterBots/cover_seeking.lua")

local C = CoverSeeking._CONSTANTS

describe("cover_seeking", function()
	local saved_globals
	local debug_logs
	local enabled
	local now
	local extensions
	local walls
	local los_calls
	local bot
	local leader
	local follow_position
	local side
	local ext
	local spawn_group
	local spawn_point_queries

	local function vec(x, y, z)
		return { x = x, y = y or 0, z = z or 0 }
	end

	local function find_log(fragment)
		for i = 1, #debug_logs do
			if debug_logs[i].message:find(fragment, 1, true) then
				return debug_logs[i]
			end
		end

		return nil
	end

	-- 2D segment intersection: a wall blocks a ray that crosses it.
	local function crosses(p1, p2, q1, q2)
		local function orient(a, b, c)
			return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
		end

		local d1, d2 = orient(q1, q2, p1), orient(q1, q2, p2)
		local d3, d4 = orient(p1, p2, q1), orient(p1, p2, q2)

		return d1 * d2 < 0 and d3 * d4 < 0
	end

	-- Aggroed minion against the bot's side (side_system.lua:287-298) with a
	-- MinionBehaviorExtension.running_action (minion_behavior_extension.lua:253,
	-- ai_brain.lua:280-293) and a perception blackboard (bt_shoot_action.lua:57).
	local function add_minion(label, position, action_name, target)
		local unit = { label = label }
		POSITION_LOOKUP[unit] = position
		_G.ALIVE[unit] = true
		BLACKBOARDS[unit] = { perception = { target_unit = target } }
		extensions[unit] = {
			behavior_system = test_helper.make_minion_behavior_extension({ running_action_name = action_name }),
		}
		side.num_aggroed_minion_target_units = side.num_aggroed_minion_target_units + 1
		side.aggroed_minion_target_units[side.num_aggroed_minion_target_units] = unit

		return unit
	end

	-- BotBehaviorExtension fields used by _update_cover/_find_cover
	-- (bot_behavior_extension.lua:27-34, 159-203).
	local function make_bot_extension()
		return {
			_unit = bot,
			_nav_world = {},
			-- GwNavSpawnPoints handle (bot_behavior_extension.lua:72-76).
			_nav_spawn_points = {},
			_traverse_logic = {},
			_side = side,
			_cover_data = {
				cover_hash = nil,
				fails = 0,
				threats = {},
				active_threats = {},
				failed_cover_positions = {},
			},
			-- BotGroup.in_cover (bot_group.lua:291-301).
			_bot_group = {
				_used_covers = {},
				in_cover = function(self, hash)
					for _, used in pairs(self._used_covers) do
						if used == hash then
							return true
						end
					end
					return false
				end,
			},
			_perception_component = {
				target_ally_needs_aid = false,
				target_ally_need_type = nil,
				priority_target_enemy = nil,
			},
			-- interaction component state (interaction_settings.lua:15).
			_interaction_component = { state = "none" },
			-- PlayerGroupExtension.bot_group_data (player_group_extension.lua:43).
			_group_extension = {
				bot_group_data = function()
					return { follow_position = follow_position, follow_unit = leader }
				end,
			},
		}
	end

	local function vanilla_find(num, positions)
		return function()
			return num, positions
		end
	end

	local function threats_snapshot(threats)
		local copy = {}
		for attacker, victim in pairs(threats) do
			copy[attacker] = victim
		end
		return copy
	end

	before_each(function()
		saved_globals = {
			Vector3 = rawget(_G, "Vector3"),
			POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP"),
			ALIVE = rawget(_G, "ALIVE"),
			BLACKBOARDS = rawget(_G, "BLACKBOARDS"),
			ScriptUnit = rawget(_G, "ScriptUnit"),
		}
		_G.Vector3 = function(x, y, z)
			return { x = x, y = y, z = z }
		end
		_G.POSITION_LOOKUP = {}
		_G.ALIVE = {}
		_G.BLACKBOARDS = {}
		extensions = {}
		_G.ScriptUnit = test_helper.make_script_unit_mock(extensions)

		debug_logs = {}
		enabled = true
		now = 10
		walls = {}
		los_calls = 0
		-- Side fields (side.lua:48-49).
		side = { aggroed_minion_target_units = {}, num_aggroed_minion_target_units = 0 }

		-- SpawnPointQueries (spawn_point_queries.lua:297-322). group_from_position
		-- returns nil when no spawn point group lies within 1.5 m above or below,
		-- and GwNavSpawnPoints.get_occluded_points crashes natively on a nil group
		-- (console-2026-12-16-18.36.49 crash dump), so the fake raises.
		spawn_group = 1
		spawn_point_queries = {
			group_from_position = function()
				return spawn_group
			end,
			occluded_positions_in_group = function(_nav_world, _nav_spawn_points, group_index)
				if group_index == nil then
					error("GwNavSpawnPoints.get_occluded_points: nil group_index")
				end
				return {}
			end,
		}

		bot = { label = "bot1" }
		POSITION_LOOKUP[bot] = vec(0)
		_G.ALIVE[bot] = true
		extensions[bot] = { perception_system = test_helper.make_bot_perception_extension({ enemies = {} }) }

		leader = { label = "player1" }
		POSITION_LOOKUP[leader] = vec(1)
		_G.ALIVE[leader] = true
		follow_position = vec(1)

		CoverSeeking.init({
			mod = {},
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = { key = key, message = message }
			end,
			debug_enabled = function()
				return true
			end,
			unit_label = function(unit)
				return unit and unit.label or "nil"
			end,
			fixed_time = function()
				return now
			end,
			is_enabled = function()
				return enabled
			end,
			-- NavQueries.position_on_mesh (nav_queries.lua:7-25): flat level, all on mesh.
			nav_queries = {
				position_on_mesh = function(_nav_world, position)
					return { x = position.x, y = position.y, z = position.z }
				end,
			},
			spawn_point_queries = spawn_point_queries,
			los_blocked = function(_physics_world, from, to)
				los_calls = los_calls + 1
				for i = 1, #walls do
					if crosses(from, to, walls[i][1], walls[i][2]) then
						return true
					end
				end
				return false
			end,
			physics_world_for = function()
				return {}
			end,
		})

		ext = make_bot_extension()
	end)

	after_each(function()
		for name, value in pairs(saved_globals) do
			_G[name] = value
		end
	end)

	describe("on_find_cover", function()
		local shooter
		local taking_cover_from
		-- The 5 m ring point due west, built the way the module builds it
		-- (0 + cos(pi) * 5, 0 + sin(pi) * 5); sin(pi) is not exactly 0.
		local WEST_5 = vec(-5, math.sin(math.pi) * 5, 0)

		before_each(function()
			shooter = add_minion("rifleman", vec(20), "shoot", bot)
			taking_cover_from = { [shooter] = bot }
		end)

		it("chooses a fallback spot that blocks the shooter when vanilla has no candidate", function()
			-- A wall west of the bot hides only points directly behind it.
			walls[1] = { vec(-4, -1), vec(-4, 1) }

			local num, positions = CoverSeeking.on_find_cover(vanilla_find(0, nil), ext, taking_cover_from, vec(0))

			assert.equals(1, num)
			assert.same(WEST_5, positions[1])
			local log = find_log("cover fallback chosen (reason=no_vanilla_candidate, blocked=1/1")
			assert.is_truthy(log)
			assert.equals("cover_seeking:fallback:bot1", log.key)
		end)

		it("keeps vanilla's spawn point when it is close and inside coherency", function()
			walls[1] = { vec(-4, -1), vec(-4, 1) }
			local vanilla_positions = { vec(-3, 2) }

			local num, positions =
				CoverSeeking.on_find_cover(vanilla_find(1, vanilla_positions), ext, taking_cover_from, vec(0))

			assert.equals(1, num)
			assert.equals(vanilla_positions, positions)
			assert.equals(0, los_calls)
			assert.is_nil(find_log("cover fallback chosen"))
			assert.is_truthy(find_log("cover kept vanilla spawn point"))
		end)

		it("replaces a vanilla spawn point outside coherency of the followed player", function()
			walls[1] = { vec(-4, -1), vec(-4, 1) }
			local far_point = vec(-14)
			assert.is_true(14 <= C.VANILLA_MAX_BOT_DISTANCE and 15 > C.COHERENCY_RADIUS)

			local num, positions =
				CoverSeeking.on_find_cover(vanilla_find(1, { far_point }), ext, taking_cover_from, vec(0))

			assert.equals(1, num)
			assert.same(WEST_5, positions[1])
			assert.is_truthy(find_log("reason=vanilla_out_of_coherency"))
		end)

		it("leaves vanilla's empty result when no nearby spot breaks line of sight", function()
			local num, positions = CoverSeeking.on_find_cover(vanilla_find(0, nil), ext, taking_cover_from, vec(0))

			assert.equals(0, num)
			assert.is_nil(positions)
			assert.is_true(los_calls > 0)
			assert.is_nil(find_log("cover fallback chosen"))
			local log = find_log("cover found no line-of-sight-breaking spot (reason=no_vanilla_candidate, shooters=1")
			assert.is_truthy(log)
			assert.equals("cover_seeking:no_spot:bot1", log.key)
		end)

		it("drops a rejected vanilla spawn point when no nearby spot breaks line of sight", function()
			local far_point = vec(-14)

			local num = CoverSeeking.on_find_cover(vanilla_find(1, { far_point }), ext, taking_cover_from, vec(0))

			-- Vanilla walks the bot to whatever this returns (bot_behavior_extension.lua:513-545).
			assert.equals(0, num, "the point rejected for leaving coherency must not come back")
			assert.is_truthy(find_log("cover found no line-of-sight-breaking spot (reason=vanilla_out_of_coherency"))

			num = CoverSeeking.on_find_cover(vanilla_find(1, { far_point }), ext, {}, vec(0))
			assert.equals(0, num, "no shooter in range keeps the rejection too")
		end)

		it("skips a fallback spot whose path failed before", function()
			walls[1] = { vec(-4, -1), vec(-4, 1) }
			-- Vanilla hash (bot_behavior_extension.lua:498-500).
			ext._cover_data.failed_cover_positions[WEST_5.x + WEST_5.y * 10000 + WEST_5.z * 0.0001] = true

			local num = CoverSeeking.on_find_cover(vanilla_find(0, nil), ext, taking_cover_from, vec(0))

			-- (-7.5, 0) is also hidden but 8.5 m from the leader, past coherency.
			assert.equals(0, num)
			assert.is_truthy(find_log("cover found no line-of-sight-breaking spot"))
		end)

		it(
			"searches its own spots without vanilla's spawn point query when the bot is off every spawn group",
			function()
				-- Transcribed from ../Darktide-Source-Code (1.14.3)
				-- scripts/extension_systems/behavior/bot_behavior_extension.lua:624-646.
				local function vanilla_find_cover(self, cover_from, self_position)
					local nav_spawn_points = self._nav_spawn_points
					if nav_spawn_points == nil then
						return 0, nil
					end
					local avoid_positions = {}
					for attacker_unit in pairs(cover_from) do
						avoid_positions[#avoid_positions + 1] = POSITION_LOOKUP[attacker_unit]
					end
					local nav_world = self._nav_world
					local group_index =
						spawn_point_queries.group_from_position(nav_world, nav_spawn_points, self_position)
					local occluded_positions = spawn_point_queries.occluded_positions_in_group(
						nav_world,
						nav_spawn_points,
						group_index,
						avoid_positions
					)

					return #occluded_positions, occluded_positions
				end
				spawn_group = nil
				walls[1] = { vec(-4, -1), vec(-4, 1) }

				local num, positions = CoverSeeking.on_find_cover(vanilla_find_cover, ext, taking_cover_from, vec(0))

				assert.equals(1, num)
				assert.same(WEST_5, positions[1])
				assert.is_truthy(find_log("cover fallback chosen (reason=no_spawn_group, blocked=1/1"))
			end
		)

		it("passes vanilla through untouched when disabled", function()
			enabled = false
			walls[1] = { vec(-4, -1), vec(-4, 1) }

			local num, positions = CoverSeeking.on_find_cover(vanilla_find(0, nil), ext, taking_cover_from, vec(0))

			assert.equals(0, num)
			assert.is_nil(positions)
			assert.equals(0, los_calls)
		end)
	end)

	describe("on_update_cover", function()
		local seen_threats
		local vanilla_update

		before_each(function()
			seen_threats = nil
			vanilla_update = function(self)
				seen_threats = threats_snapshot(self._cover_data.threats)
				return nil, nil
			end
		end)

		it("feeds shooting minions in range to vanilla and ignores the rest", function()
			local gunner = add_minion("gunner", vec(15), "shoot_spray_n_pray", bot)
			add_minion("brawler", vec(6), "melee_attack", bot)
			add_minion("far_rifleman", vec(45), "shoot", bot)

			CoverSeeking.on_update_cover(vanilla_update, ext, bot, vec(0), {})

			assert.same({ [gunner] = bot }, seen_threats)
		end)

		it("keeps a shooter between bursts, then drops it after the linger time", function()
			local action = "shoot"
			local gunner = add_minion("gunner", vec(15), nil, bot)
			extensions[gunner].behavior_system.running_action = function()
				return action, {}
			end

			CoverSeeking.on_update_cover(vanilla_update, ext, bot, vec(0), {})
			action = "move_to_combat_vector"
			now = now + 1
			CoverSeeking.on_update_cover(vanilla_update, ext, bot, vec(0), {})
			assert.same({ [gunner] = bot }, seen_threats)

			now = now + C.THREAT_LINGER_S
			CoverSeeking.on_update_cover(vanilla_update, ext, bot, vec(0), {})
			assert.same({}, seen_threats)
		end)

		it("withholds threats while an ally needs help", function()
			add_minion("gunner", vec(15), "shoot", bot)
			CoverSeeking.on_update_cover(vanilla_update, ext, bot, vec(0), {})

			ext._perception_component.target_ally_needs_aid = true
			ext._perception_component.target_ally_need_type = "knocked_down"
			now = now + 0.5
			CoverSeeking.on_update_cover(vanilla_update, ext, bot, vec(0), {})

			assert.same({}, seen_threats)
			local log = find_log("cover threats withheld (reason=ally_aid)")
			assert.is_truthy(log)
			assert.equals("cover_seeking:hold:ally_aid:bot1", log.key)
		end)

		it("withholds threats for the retry cooldown after a failed search", function()
			local gunner = add_minion("gunner", vec(15), "shoot", bot)
			local failing_update = function(self)
				seen_threats = threats_snapshot(self._cover_data.threats)
				-- Vanilla failure branch (bot_behavior_extension.lua:542-545).
				self._cover_data.fails = self._cover_data.fails + 1
				return nil, nil
			end

			CoverSeeking.on_update_cover(failing_update, ext, bot, vec(0), {})
			assert.same({ [gunner] = bot }, seen_threats)

			now = now + C.RETRY_COOLDOWN_S / 2
			CoverSeeking.on_update_cover(vanilla_update, ext, bot, vec(0), {})
			assert.same({}, seen_threats)

			now = now + C.RETRY_COOLDOWN_S
			CoverSeeking.on_update_cover(vanilla_update, ext, bot, vec(0), {})
			assert.same({ [gunner] = bot }, seen_threats)
		end)

		it("leaves threats empty when disabled", function()
			enabled = false
			add_minion("gunner", vec(15), "shoot", bot)

			CoverSeeking.on_update_cover(vanilla_update, ext, bot, vec(0), {})

			assert.same({}, seen_threats)
		end)
	end)
end)

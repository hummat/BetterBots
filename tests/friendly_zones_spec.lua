local test_helper = require("tests.test_helper")
local FriendlyZones = dofile("scripts/mods/BetterBots/friendly_zones.lua")

local C = FriendlyZones._CONSTANTS

describe("friendly_zones", function()
	local saved_vector3
	local saved_position_lookup
	local saved_script_unit
	local debug_logs
	local enabled
	local now
	local extensions
	local systems
	local zone_positions
	local zone_forwards
	local unit_data
	local nav_blocked
	local side
	local other_side
	local leader
	local bot_data
	local vanilla_follow
	local hold
	local pending_pickup
	local BotGroup
	local bot_group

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

	local function add_bot(label, follow)
		local unit = { label = label }
		POSITION_LOOKUP[unit] = follow
		vanilla_follow[unit] = follow
		-- BotGroup per-bot entry (bot_group.lua:96-119); components per bot_settings.lua:30-82.
		bot_data[unit] = {
			follow_position = nil,
			follow_unit = nil,
			pickup_orders = {},
			behavior_extension = {
				-- BotBehaviorExtension.hold_position (bot_behavior_extension.lua:1108).
				hold_position = function()
					return hold[unit]
				end,
			},
			perception_component = {
				target_enemy = nil,
				target_enemy_distance = math.huge,
				priority_target_enemy = nil,
				urgent_target_enemy = nil,
				target_ally_needs_aid = false,
				target_ally_need_type = nil,
			},
			pickup_component = {
				mule_pickup = nil,
				ammo_pickup = nil,
				needs_ammo = false,
				health_deployable = nil,
				needs_non_permanent_health = false,
			},
		}

		return unit, bot_data[unit]
	end

	-- PsykerForceFieldUnitExtension members (psyker_force_field_unit_extension.lua:36,
	-- 51-58, 333-350); is_expired set by force_field_system.lua:39.
	local function add_force_field(position, sphere, field_side, forward)
		local unit = { label = sphere and "dome" or "wall" }
		zone_positions[unit] = position
		zone_forwards[unit] = forward or vec(1)
		local extension = {
			__class_name = "PsykerForceFieldUnitExtension",
			side = field_side or side,
			is_expired = false,
			is_dead = function()
				return false
			end,
			remaining_duration = function()
				return 10
			end,
			is_sphere_shield = function()
				return sphere
			end,
		}
		systems.force_field_system._unit_to_extension_map[unit] = extension

		return unit, extension
	end

	-- SideRelationProximityExtension (side_relation_proximity_extension.lua:87-120,
	-- 169-185) with a job instance (proximity_broker_stimm_field.lua:169-213).
	local function add_proximity_zone(class_name, position, radius, opts)
		opts = opts or {}
		local unit = { label = class_name }
		zone_positions[unit] = position
		local job = { __class_name = class_name, _started = opts.started ~= false }
		local extension = {
			_relation_data = { allied = { proximity_check_params = { proximity_radius = radius } } },
			has_job = function()
				return true, job
			end,
			is_job_completed = function()
				return opts.completed == true
			end,
			is_job_canceled = function()
				return false
			end,
		}
		systems.proximity_system._unit_to_extension_map[unit] = extension
		-- SideSystem.side_by_unit (side_system.lua:21).
		systems.side_system.side_by_unit[unit] = opts.side or side

		return unit, extension
	end

	local function update(t)
		now = t
		bot_group:_update_move_targets(bot_data, 1, {}, side)
	end

	local function follow_of(data)
		return data.follow_position
	end

	before_each(function()
		saved_vector3 = rawget(_G, "Vector3")
		saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
		saved_script_unit = rawget(_G, "ScriptUnit")

		_G.Vector3 = function(x, y, z)
			return { x = x, y = y, z = z }
		end
		_G.POSITION_LOOKUP = {}
		extensions = {}
		_G.ScriptUnit = test_helper.make_script_unit_mock(extensions)

		debug_logs = {}
		enabled = true
		now = 0
		systems = {
			force_field_system = { _unit_to_extension_map = {} },
			proximity_system = { _unit_to_extension_map = {} },
			side_system = test_helper.make_side_system_double(),
		}
		zone_positions = {}
		zone_forwards = {}
		unit_data = {}
		nav_blocked = false
		side = { name = "heroes" }
		other_side = { name = "villains" }
		bot_data = {}
		vanilla_follow = {}
		hold = {}
		pending_pickup = {}

		leader = { label = "player1" }
		POSITION_LOOKUP[leader] = vec(0)

		-- Vanilla _update_move_targets assigns follow_position/follow_unit per bot
		-- (bot_group.lua:422-525, 953-998).
		BotGroup = {
			_update_move_targets = function(_self, data_by_unit)
				for unit, data in pairs(data_by_unit) do
					data.follow_position = vanilla_follow[unit]
					data.follow_unit = leader
				end
			end,
			-- bot_group.lua:350-361.
			has_pending_pickup_order = function(_self, unit)
				return pending_pickup[unit] == true
			end,
		}

		FriendlyZones.init({
			mod = {
				hook_safe = function(_, target, method_name, handler)
					local original = target[method_name]
					target[method_name] = function(...)
						local result = original(...)
						handler(...)
						return result
					end
				end,
			},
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
			nav_queries = {
				-- NavQueries.position_on_mesh (nav_queries.lua:7).
				position_on_mesh = function(_nav_world, position)
					return { x = position.x, y = position.y, z = position.z }
				end,
				-- NavQueries.ray_can_go (nav_queries.lua:91).
				ray_can_go = function()
					return not nav_blocked
				end,
			},
			extension_system = function(name)
				return systems[name]
			end,
			unit_position = function(unit)
				return zone_positions[unit]
			end,
			unit_forward = function(unit)
				return zone_forwards[unit]
			end,
			unit_get_data = function(unit, key)
				return unit_data[unit] and unit_data[unit][key]
			end,
		})
		FriendlyZones.install_bot_group_hooks(BotGroup)
		-- BotGroup._traverse_logic (bot_group.lua:20).
		bot_group = setmetatable({ _traverse_logic = {} }, { __index = BotGroup })
	end)

	after_each(function()
		_G.Vector3 = saved_vector3
		_G.POSITION_LOOKUP = saved_position_lookup
		_G.ScriptUnit = saved_script_unit
	end)

	it("moves an idle bot's follow point to the near edge of an active dome", function()
		local _, data = add_bot("bot1", vec(1))
		add_force_field(vec(8), true)

		update(0)

		local seek_radius = C.DOME_RADIUS - C.ZONE_EDGE_MARGIN
		assert.is_near(8 - seek_radius, follow_of(data).x, 1e-6)
		assert.is_truthy(find_log("zone follow entered dome"))
		assert.are.equal("zone_follow:dome:bot1", find_log("zone follow entered dome").key)
	end)

	it("picks the zone that needs the smaller shift", function()
		local _, data = add_bot("bot1", vec(1))
		add_force_field(vec(8), true)
		add_proximity_zone("ProximityBrokerStimmField", vec(-2.5), 3)

		update(0)

		assert.is_near(-1, follow_of(data).x, 1e-6)
		assert.is_truthy(find_log("zone follow entered stimm_field"))
		assert.is_nil(find_log("zone follow entered dome"))
	end)

	it("stands behind a Telekine Shield wall, away from its forward side", function()
		local _, data = add_bot("bot1", vec(0))
		add_force_field(vec(6), false, nil, vec(1))

		update(0)

		-- Centre 2 m behind the wall (x=4), seek radius 1.5 toward the follow point.
		assert.is_near(2.5, follow_of(data).x, 1e-6)
		assert.is_truthy(find_log("zone follow entered wall"))
	end)

	it("detects the Sisters banner by its unit marker and ignores other ProximityBuff units", function()
		local _, data = add_bot("bot1", vec(0))
		local banner = add_proximity_zone("ProximityBuff", vec(-7), nil)
		unit_data[banner] = { is_dauntless_banner = true }
		add_proximity_zone("ProximityBuff", vec(6), nil)

		update(0)

		assert.is_near(-3, follow_of(data).x, 1e-6)
		assert.is_truthy(find_log("zone follow entered banner"))
	end)

	it("seeks a zone on the bot's floor when another lies straight below its follow point", function()
		local _, data = add_bot("bot1", vec(1))
		assert.is_true(6 > C.ZONE_MAX_HEIGHT_DIFF)
		add_force_field(vec(1, 0, -6), true)
		add_force_field(vec(8), true)

		update(0)

		local seek_radius = C.DOME_RADIUS - C.ZONE_EDGE_MARGIN
		assert.is_near(8 - seek_radius, follow_of(data).x, 1e-6)
		assert.equals(0, follow_of(data).z)
	end)

	it("ignores zones beyond the leader bound, enemy-side zones, unstarted jobs and unreachable points", function()
		local _, data = add_bot("bot1", vec(1))
		add_force_field(vec(20), true)
		add_force_field(vec(-6), true, other_side)
		add_proximity_zone("ProximityAreaBuffDrone", vec(0, 9), 7.5, { started = false })
		add_proximity_zone("ProximityBrokerStimmField", vec(0, -6), 3, { completed = true })

		update(0)

		assert.are.same(vec(1), follow_of(data))
		assert.is_nil(find_log("zone follow entered"))

		systems.force_field_system._unit_to_extension_map = {}
		add_force_field(vec(8), true)
		nav_blocked = true
		update(1)

		assert.are.same(vec(1), follow_of(data))
		assert.is_nil(find_log("zone follow entered"))
	end)

	it("keeps the zone for a distant ranged target and releases it when an enemy closes in", function()
		local _, data = add_bot("bot1", vec(1))
		add_force_field(vec(8), true)
		update(0)
		assert.is_near(3.5, follow_of(data).x, 1e-6)

		data.perception_component.target_enemy = { label = "gunner" }
		data.perception_component.target_enemy_distance = 20
		update(0.1)
		assert.is_near(3.5, follow_of(data).x, 1e-6)

		data.perception_component.target_enemy_distance = C.COMBAT_RELEASE_DISTANCE - 1
		update(0.2)
		assert.are.same(vec(1), follow_of(data))
		local release = find_log("zone follow released dome (reason=combat)")
		assert.is_truthy(release)
		assert.are.equal("zone_follow:dome:bot1", release.key)

		data.perception_component.target_enemy = nil
		data.perception_component.target_enemy_distance = math.huge
		update(0.2 + C.REENTER_DELAY_S - 1)
		assert.are.same(vec(1), follow_of(data))

		update(0.2 + C.REENTER_DELAY_S + 0.1)
		assert.is_near(3.5, follow_of(data).x, 1e-6)
	end)

	it("does not move a bot that is heading to revive an ally", function()
		local _, data = add_bot("bot1", vec(1))
		add_force_field(vec(8), true)
		data.perception_component.target_ally_needs_aid = true
		data.perception_component.target_ally_need_type = "knocked_down"

		update(0)

		assert.are.same(vec(1), follow_of(data))
		assert.is_nil(find_log("zone follow entered"))
	end)

	it("still seeks the zone when the ally only needs a look", function()
		local _, data = add_bot("bot1", vec(1))
		add_force_field(vec(8), true)
		data.perception_component.target_ally_needs_aid = true
		data.perception_component.target_ally_need_type = "in_need_of_attention_look"

		update(0)

		assert.is_near(3.5, follow_of(data).x, 1e-6)
	end)

	it("releases a bot that gets a pickup order", function()
		local unit, data = add_bot("bot1", vec(1))
		add_force_field(vec(8), true)
		update(0)

		pending_pickup[unit] = true
		update(0.1)

		assert.are.same(vec(1), follow_of(data))
		assert.is_truthy(find_log("zone follow released dome (reason=pickup)"))
	end)

	it("releases the zone once it ends", function()
		local _, data = add_bot("bot1", vec(1))
		local dome = add_force_field(vec(8), true)
		update(0)
		assert.is_near(3.5, follow_of(data).x, 1e-6)

		systems.force_field_system._unit_to_extension_map[dome].is_expired = true
		update(C.ZONE_SCAN_INTERVAL_S + 0.01)

		assert.are.same(vec(1), follow_of(data))
		assert.is_truthy(find_log("zone follow released dome (reason=zone_ended)"))
	end)

	it("leaves the vanilla point alone when the toggle is off", function()
		local _, data = add_bot("bot1", vec(1))
		add_force_field(vec(8), true)
		enabled = false

		update(0)

		assert.are.same(vec(1), follow_of(data))
		assert.is_nil(find_log("zone follow entered"))
	end)

	describe("move override API", function()
		it("applies the highest priority unexpired override", function()
			local unit, data = add_bot("bot1", vec(1))
			enabled = false
			FriendlyZones.set_move_override(unit, vec(5, 5), "need_help", 20, 10)
			FriendlyZones.set_move_override(unit, vec(-5), "location", 5, nil)

			update(0)
			assert.are.same(vec(5, 5), follow_of(data))

			update(10)
			assert.are.same(vec(-5), follow_of(data))

			FriendlyZones.clear_move_override(unit, "location")
			update(11)
			assert.are.same(vec(1), follow_of(data))
		end)

		it("never overrides a player hold order", function()
			local unit, data = add_bot("bot1", vec(1))
			enabled = false
			hold[unit] = vec(2)
			FriendlyZones.set_move_override(unit, vec(5, 5), "need_help", 20, nil)

			update(0)

			assert.are.same(vec(1), follow_of(data))
			FriendlyZones.clear_move_override(unit, "need_help")
		end)
	end)
end)

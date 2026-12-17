local test_helper = require("tests.test_helper")
local MaterialPickup = dofile("scripts/mods/BetterBots/material_pickup.lua")

-- Material pickup group (small_metal_pickup.lua:5 and siblings).
local MATERIAL_GROUP_BY_NAME = {
	small_metal = "forge_material",
	large_metal = "forge_material",
	small_platinum = "forge_material",
	large_platinum = "forge_material",
	tome = "pocketable",
}

describe("material_pickup", function()
	local saved_vector3
	local saved_position_lookup
	local saved_script_unit
	local saved_blackboards
	local debug_logs
	local enabled
	local radius
	local require_tag
	local tagged
	local dead
	local world_pickups
	local broadphase_calls
	local extensions
	local bot_data
	local bot_group
	local side
	local human
	local bot_slots
	local hooked
	-- When set, main-path travel distance runs along +x.
	local travel_along_x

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

	local function add_bot(label, position, slot)
		local unit = { label = label }
		POSITION_LOOKUP[unit] = position
		BLACKBOARDS[unit] = {}
		bot_slots[unit] = slot
		extensions[unit] = {
			perception_system = test_helper.make_bot_perception_extension({ enemies = {} }),
		}
		-- BotGroup per-bot entry (bot_group.lua:96-119); components per bot_settings.lua:14-78.
		bot_data[unit] = {
			follow_position = nil,
			pickup_orders = {},
			behavior_component = { interaction_unit = nil },
			perception_component = { target_enemy = nil, target_enemy_distance = math.huge },
			pickup_component = { mule_pickup = nil, mule_pickup_distance = math.huge },
			character_state_component = { state_name = "walking" },
		}

		return unit, bot_data[unit]
	end

	local function add_pickup(pickup_type, position)
		local unit = { label = pickup_type .. "#" .. tostring(#world_pickups + 1), pickup_type = pickup_type }
		POSITION_LOOKUP[unit] = position
		world_pickups[#world_pickups + 1] = unit

		return unit
	end

	local function update(t)
		MaterialPickup.update_bot_group(bot_group, bot_data, side, t)
	end

	before_each(function()
		saved_vector3 = rawget(_G, "Vector3")
		saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
		saved_script_unit = rawget(_G, "ScriptUnit")
		saved_blackboards = rawget(_G, "BLACKBOARDS")

		_G.Vector3 = {
			distance_squared = function(a, b)
				local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
				return dx * dx + dy * dy + dz * dz
			end,
		}
		_G.POSITION_LOOKUP = {}
		_G.BLACKBOARDS = {}
		extensions = {}
		_G.ScriptUnit = test_helper.make_script_unit_mock(extensions)

		debug_logs = {}
		enabled = true
		radius = 20
		require_tag = false
		tagged = {}
		dead = {}
		world_pickups = {}
		broadphase_calls = 0
		bot_data = {}
		bot_slots = {}
		hooked = {}
		travel_along_x = false

		human = { label = "player1" }
		POSITION_LOOKUP[human] = vec(0)
		-- Side.valid_human_units (side.lua:36).
		side = { valid_human_units = { human } }
		-- BotGroup._broadphase_system (bot_group.lua:20) and BotGroup.data (bot_group.lua:125-129).
		bot_group = {
			_broadphase_system = { broadphase = {} },
			data = function()
				return bot_data
			end,
		}

		MaterialPickup.init({
			mod = {
				hook_safe = function(_, target, method_name, handler)
					local original = target[method_name]
					hooked[method_name] = true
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
				return 0
			end,
			bot_slot_for_unit = function(unit)
				return bot_slots[unit]
			end,
			is_enabled = function()
				return enabled
			end,
			is_host_singleplay = function()
				return true
			end,
			pickup_radius = function()
				return radius
			end,
			pickups_require_tag = function()
				return require_tag
			end,
			pickup_recently_tagged = function(unit)
				return tagged[unit] == true
			end,
			unit_get_data = function(unit, key)
				return unit[key]
			end,
			unit_is_alive = function(unit)
				return not dead[unit]
			end,
			broadphase_query = function(_broadphase, position, query_radius, results, categories)
				broadphase_calls = broadphase_calls + 1
				local count = 0
				for i = 1, #world_pickups do
					local unit = world_pickups[i]
					if
						not dead[unit]
						and MATERIAL_GROUP_BY_NAME[unit.pickup_type] == categories[1]
						and Vector3.distance_squared(position, POSITION_LOOKUP[unit]) <= query_radius * query_radius
					then
						count = count + 1
						results[count] = unit
					end
				end
				return count
			end,
			blackboard_write_component = function(blackboard, component_name)
				blackboard[component_name] = blackboard[component_name] or {}
				return blackboard[component_name]
			end,
			-- MainPathManager.travel_distance_from_position (main_path_manager.lua:274).
			travel_distance = function(position)
				return travel_along_x and position.x or nil
			end,
		})
	end)

	after_each(function()
		_G.Vector3 = saved_vector3
		_G.POSITION_LOOKUP = saved_position_lookup
		_G.ScriptUnit = saved_script_unit
		_G.BLACKBOARDS = saved_blackboards
	end)

	it("assigns a material to the nearest eligible bot through the mule slot", function()
		local near_bot, near_data = add_bot("bot1", vec(2), 1)
		local _, far_data = add_bot("bot2", vec(-8), 2)
		local pickup = add_pickup("small_metal", vec(4))

		update(10)

		assert.equals(pickup, near_data.pickup_component.mule_pickup)
		assert.equals(2, near_data.pickup_component.mule_pickup_distance)
		assert.is_nil(far_data.pickup_component.mule_pickup)
		assert.is_true(BLACKBOARDS[near_bot].follow.needs_destination_refresh)
		assert.is_not_nil(find_log("material pickup assigned small_metal to bot1 (dist=2.0"))
	end)

	it("assigns each pickup to at most one bot and each bot at most one pickup", function()
		local _, data_a = add_bot("bot1", vec(1), 1)
		local _, data_b = add_bot("bot2", vec(2), 2)
		local _, data_c = add_bot("bot3", vec(3), 3)
		local metal = add_pickup("large_metal", vec(1, 1))
		local platinum = add_pickup("small_platinum", vec(3, 1))

		update(10)

		local holders = {}
		for _, data in ipairs({ data_a, data_b, data_c }) do
			local unit = data.pickup_component.mule_pickup
			if unit then
				assert.is_nil(holders[unit])
				holders[unit] = true
			end
		end
		assert.equals(metal, data_a.pickup_component.mule_pickup)
		assert.equals(platinum, data_c.pickup_component.mule_pickup)
		assert.is_nil(data_b.pickup_component.mule_pickup)
	end)

	it("does not assign while enemies are near the bot", function()
		local bot, data = add_bot("bot1", vec(1), 1)
		extensions[bot].perception_system = test_helper.make_bot_perception_extension({ enemies = { {} } })
		add_pickup("small_metal", vec(3))

		update(10)

		assert.is_nil(data.pickup_component.mule_pickup)
	end)

	it("does not assign while the bot targets a close enemy", function()
		local _, data = add_bot("bot1", vec(1), 1)
		data.perception_component.target_enemy = { label = "enemy" }
		data.perception_component.target_enemy_distance = 6
		add_pickup("small_metal", vec(3))

		update(10)

		assert.is_nil(data.pickup_component.mule_pickup)
	end)

	it("does no scanning work while the toggle is off", function()
		enabled = false
		local _, data = add_bot("bot1", vec(1), 1)
		add_pickup("small_metal", vec(3))

		update(10)

		assert.is_nil(data.pickup_component.mule_pickup)
		assert.equals(0, broadphase_calls)
	end)

	it("ignores pickups beyond the search radius", function()
		radius = 5
		local _, data = add_bot("bot1", vec(-2), 1)
		add_pickup("small_metal", vec(8))

		update(10)

		assert.is_nil(data.pickup_component.mule_pickup)
	end)

	it("ignores pickups too far from every human", function()
		radius = 40
		local _, data = add_bot("bot1", vec(18), 1)
		add_pickup("small_metal", vec(20))

		update(10)

		assert.is_nil(data.pickup_component.mule_pickup)
	end)

	it("leaves materials the team has walked past but takes ones beside it", function()
		travel_along_x = true
		POSITION_LOOKUP[human] = vec(10)
		local _, data_a = add_bot("bot1", vec(8), 1)
		local _, data_b = add_bot("bot2", vec(9), 2)
		local passed = add_pickup("small_metal", vec(3))
		local beside = add_pickup("small_platinum", vec(7, 4))

		update(10)

		local taken = {}
		for _, data in ipairs({ data_a, data_b }) do
			local unit = data.pickup_component.mule_pickup
			if unit then
				taken[unit] = true
			end
		end
		assert.is_true(taken[beside], "a material 3 m behind the human lies beside the path")
		assert.is_nil(taken[passed], "a material 7 m behind the human has been walked past")
		assert.is_not_nil(find_log("material pickup skipped small_metal behind the team (7.0 m behind"))
	end)

	it("only scans materials near the bot's follow position, but takes a tagged one farther out", function()
		local bot, data = add_bot("bot1", vec(0), 1)
		data.follow_position = vec(0)
		local pickup = add_pickup("small_metal", vec(12))

		update(10)
		assert.is_nil(data.pickup_component.mule_pickup)

		assert.is_true((MaterialPickup.assign_tagged(bot, pickup)))
		assert.equals(pickup, data.pickup_component.mule_pickup)
	end)

	it("ignores non-material pickups", function()
		local _, data = add_bot("bot1", vec(1), 1)
		add_pickup("tome", vec(2))

		update(10)

		assert.is_nil(data.pickup_component.mule_pickup)
	end)

	it("never takes a bot whose mule slot is already in use", function()
		local _, data = add_bot("bot1", vec(1), 1)
		local tome = add_pickup("tome", vec(5))
		data.pickup_component.mule_pickup = tome
		add_pickup("small_metal", vec(2))

		update(10)

		assert.equals(tome, data.pickup_component.mule_pickup)
	end)

	it("skips untagged pickups when pickups require a tag", function()
		require_tag = true
		local _, data = add_bot("bot1", vec(1), 1)
		local pickup = add_pickup("small_metal", vec(2))

		update(10)
		assert.is_nil(data.pickup_component.mule_pickup)

		tagged[pickup] = true
		update(12)
		assert.equals(pickup, data.pickup_component.mule_pickup)
	end)

	it("throttles the scan", function()
		add_bot("bot1", vec(1), 1)

		update(10)
		update(10.5)
		assert.equals(1, broadphase_calls)

		update(11.6)
		assert.equals(2, broadphase_calls)
	end)

	it("clears the assignment when the pickup despawns", function()
		local _, data = add_bot("bot1", vec(1), 1)
		local pickup = add_pickup("small_metal", vec(2))
		update(10)
		data.behavior_component.interaction_unit = pickup

		dead[pickup] = true
		update(10.1)

		assert.is_nil(data.pickup_component.mule_pickup)
		assert.equals(math.huge, data.pickup_component.mule_pickup_distance)
		assert.is_nil(data.behavior_component.interaction_unit)
		assert.is_not_nil(find_log("material pickup cleared small_metal (reason=despawned)"))
	end)

	it("clears the assignment when the bot enters combat", function()
		local _, data = add_bot("bot1", vec(1), 1)
		add_pickup("small_metal", vec(2))
		update(10)

		data.perception_component.urgent_target_enemy = { label = "enemy" }
		update(10.1)

		assert.is_nil(data.pickup_component.mule_pickup)
		assert.is_not_nil(find_log("(reason=combat)"))
	end)

	it("clears the assignment when the toggle turns off", function()
		local _, data = add_bot("bot1", vec(1), 1)
		add_pickup("small_metal", vec(2))
		update(10)

		enabled = false
		update(10.1)

		assert.is_nil(data.pickup_component.mule_pickup)
		assert.is_not_nil(find_log("(reason=disabled)"))
	end)

	it("leaves a mule assignment that replaced its material untouched", function()
		local _, data = add_bot("bot1", vec(1), 1)
		local pickup = add_pickup("small_metal", vec(2))
		update(10)

		local tome = add_pickup("tome", vec(3))
		data.pickup_component.mule_pickup = tome
		dead[pickup] = true
		enabled = false
		update(10.1)

		assert.equals(tome, data.pickup_component.mule_pickup)
	end)

	it("gives up on a pickup the bot never reaches", function()
		local _, data = add_bot("bot1", vec(1), 1)
		add_pickup("small_metal", vec(2))
		update(10)

		update(31)

		assert.is_nil(data.pickup_component.mule_pickup)
		assert.is_not_nil(find_log("(reason=timeout)"))

		update(33)
		assert.is_nil(data.pickup_component.mule_pickup)
	end)

	it("logs a bot's material collection from register_material_collected", function()
		local bot = add_bot("bot1", vec(1), 1)
		local pickup = add_pickup("small_metal", vec(2))
		local PickupSystem = {
			register_material_collected = function() end,
		}
		MaterialPickup.install_pickup_system_hooks(PickupSystem)

		PickupSystem.register_material_collected({}, pickup, bot, "plasteel", "small")

		assert.is_true(hooked.register_material_collected)
		local entry = find_log("material pickup collected plasteel_small by bot1")
		assert.is_not_nil(entry)
		assert.is_truthy(entry.key:find("material_pickup_collected:plasteel_small:bot1", 1, true))
	end)

	it("does not log a human's material collection", function()
		local pickup = add_pickup("large_platinum", vec(2))

		MaterialPickup.on_material_collected(pickup, human, "diamantine", "large")

		assert.is_nil(find_log("material pickup collected"))
	end)

	it("frees the pickup for reassignment after collection", function()
		local bot, data = add_bot("bot1", vec(1), 1)
		local pickup = add_pickup("small_metal", vec(2))
		update(10)

		MaterialPickup.on_material_collected(pickup, bot, "plasteel", "small")
		data.pickup_component.mule_pickup = nil
		local second = add_pickup("small_metal", vec(3))
		dead[pickup] = true
		update(12)

		assert.equals(second, data.pickup_component.mule_pickup)
	end)

	describe("tagged route", function()
		it("assigns a tagged material beyond the search radius", function()
			radius = 5
			local bot, data = add_bot("bot1", vec(-10), 1)
			local pickup = add_pickup("small_metal", vec(4))
			update(10)
			assert.is_nil(data.pickup_component.mule_pickup)

			assert.is_true((MaterialPickup.can_assign_tagged(bot, pickup)))
			assert.is_true((MaterialPickup.assign_tagged(bot, pickup)))

			assert.equals(pickup, data.pickup_component.mule_pickup)
			assert.is_not_nil(find_log("material pickup assigned small_metal to bot1 (dist=14.0)"))
		end)

		it("rejects a bot in combat", function()
			local bot, data = add_bot("bot1", vec(1), 1)
			local pickup = add_pickup("small_metal", vec(2))
			data.perception_component.priority_target_enemy = { label = "enemy" }
			update(10)
			assert.is_nil(data.pickup_component.mule_pickup)

			local ok, reason = MaterialPickup.can_assign_tagged(bot, pickup)

			assert.is_false(ok)
			assert.equals("in_combat", reason)
		end)

		it("rejects while the toggle is off", function()
			local bot = add_bot("bot1", vec(1), 1)
			local pickup = add_pickup("small_metal", vec(2))
			update(10)
			enabled = false

			local ok, reason = MaterialPickup.can_assign_tagged(bot, pickup)

			assert.is_false(ok)
			assert.equals("material_pickup_disabled", reason)
		end)

		it("rejects a pickup another bot already holds", function()
			local _, data_a = add_bot("bot1", vec(1), 1)
			local bot_b = add_bot("bot2", vec(6), 2)
			local pickup = add_pickup("small_metal", vec(2))
			update(10)
			assert.equals(pickup, data_a.pickup_component.mule_pickup)

			local ok, reason = MaterialPickup.can_assign_tagged(bot_b, pickup)

			assert.is_false(ok)
			assert.equals("pickup_assigned", reason)
		end)
	end)
end)

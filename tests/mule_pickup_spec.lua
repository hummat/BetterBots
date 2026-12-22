local MulePickup = dofile("scripts/mods/BetterBots/mule_pickup.lua")

local function make_pickups()
	return {
		by_name = {
			tome = {
				name = "tome",
				inventory_slot_name = "slot_pocketable",
			},
			grimoire = {
				name = "grimoire",
				inventory_slot_name = "slot_pocketable",
			},
			medical_crate_pocketable = {
				name = "medical_crate_pocketable",
				inventory_slot_name = "slot_pocketable",
				slot_name = "slot_pocketable",
				bots_mule_pickup = true,
			},
			syringe_corruption_pocketable = {
				name = "syringe_corruption_pocketable",
				inventory_slot_name = "slot_pocketable_small",
				slot_name = "slot_pocketable_small",
				bots_mule_pickup = true,
			},
		},
	}
end

describe("mule_pickup", function()
	local pickups
	local enabled
	local debug_logs
	local fake_mod
	local live_bot_groups
	local saved_blackboard_preload
	local saved_blackboard_loaded
	local warnings
	local saved_managers
	local tome_enabled
	local saved_vector3
	local saved_position_lookup
	local policy_allow_pickup
	local policy_block_order
	local host_singleplay
	local host_type
	local has_line_of_sight
	local require_pickup_tag
	local tagged_pickups
	local init_deps
	local saved_physics_world_api

	local function find_debug_log(fragment)
		for i = 1, #debug_logs do
			if debug_logs[i].message:find(fragment, 1, true) then
				return debug_logs[i]
			end
		end

		return nil
	end

	setup(function()
		_G.math = _G.math or math
	end)

	before_each(function()
		saved_blackboard_preload = package.preload["scripts/extension_systems/blackboard/utilities/blackboard"]
		saved_blackboard_loaded = package.loaded["scripts/extension_systems/blackboard/utilities/blackboard"]
		saved_managers = rawget(_G, "Managers")
		saved_vector3 = rawget(_G, "Vector3")
		saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
		saved_physics_world_api = rawget(_G, "PhysicsWorld")
		package.loaded["scripts/extension_systems/blackboard/utilities/blackboard"] = nil
		package.preload["scripts/extension_systems/blackboard/utilities/blackboard"] = function()
			return {
				write_component = function(blackboard, component_name)
					blackboard[component_name] = blackboard[component_name] or {}
					return blackboard[component_name]
				end,
			}
		end
		_G.BLACKBOARDS = {}
		pickups = make_pickups()
		enabled = false
		tome_enabled = true
		debug_logs = {}
		warnings = {}
		live_bot_groups = nil
		policy_allow_pickup = nil
		policy_block_order = nil
		host_singleplay = true
		host_type = nil
		has_line_of_sight = nil
		require_pickup_tag = false
		tagged_pickups = {}
		fake_mod = {
			hook_require = function(_, _, callback)
				callback({
					pickup = function(bot_unit, pickup_unit, ordering_player)
						return {
							bot_unit = bot_unit,
							pickup_unit = pickup_unit,
							ordering_player = ordering_player,
						}
					end,
				})
			end,
			hook = function(_, target, method_name, handler)
				local original = target[method_name]
				target[method_name] = function(...)
					return handler(original, ...)
				end
				if method_name == "pickup" then
					fake_mod._hooked_order = target[method_name]
				end
			end,
			hook_safe = function(_, target, method_name, handler)
				local original = target[method_name]
				target[method_name] = function(...)
					local result = original(...)
					handler(...)
					return result
				end
			end,
			warning = function(_, message)
				warnings[#warnings + 1] = message
			end,
		}

		init_deps = {
			mod = fake_mod,
			debug_enabled = function()
				return true
			end,
			unit_label = tostring,
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = {
					key = key,
					message = message,
				}
			end,
			is_grimoire_pickup_enabled = function()
				return enabled
			end,
			is_tome_pickup_enabled = function()
				return tome_enabled
			end,
			should_allow_mule_pickup = function(...)
				if policy_allow_pickup then
					return policy_allow_pickup(...)
				end

				return true, nil
			end,
			should_block_pickup_order = function(...)
				if policy_block_order then
					return policy_block_order(...)
				end

				return false, nil
			end,
			pickups_require_tag = function()
				return require_pickup_tag
			end,
			pickup_recently_tagged = function(pickup_unit)
				return tagged_pickups[pickup_unit] == true
			end,
			is_host_singleplay = function()
				return host_singleplay
			end,
			has_line_of_sight = function(...)
				if has_line_of_sight then
					return has_line_of_sight(...)
				end

				return true
			end,
			get_live_bot_groups = function()
				return live_bot_groups
			end,
			pickups = pickups,
			unit_get_data = function(unit, key)
				if unit and unit.deleted then
					error("UnitReference is not valid")
				end
				return unit and unit[key]
			end,
			unit_is_alive = function(unit)
				return not (unit and unit.deleted)
			end,
		}
		MulePickup.init(init_deps)
	end)

	after_each(function()
		package.preload["scripts/extension_systems/blackboard/utilities/blackboard"] = saved_blackboard_preload
		package.loaded["scripts/extension_systems/blackboard/utilities/blackboard"] = saved_blackboard_loaded
		_G.BLACKBOARDS = nil
		_G.Managers = saved_managers
		_G.Vector3 = saved_vector3
		_G.POSITION_LOOKUP = saved_position_lookup
		_G.PhysicsWorld = saved_physics_world_api
	end)

	it("patches tome pickup metadata for vanilla mule flow", function()
		MulePickup.patch_pickups()

		assert.equals("slot_pocketable", pickups.by_name.tome.slot_name)
		assert.is_true(pickups.by_name.tome.bots_mule_pickup)
	end)

	it("keeps grimoire pickup disabled by default", function()
		MulePickup.patch_pickups()

		assert.equals("slot_pocketable", pickups.by_name.grimoire.slot_name)
		assert.is_false(pickups.by_name.grimoire.bots_mule_pickup)
	end)

	it("enables grimoire mule pickup when setting is on", function()
		enabled = true

		MulePickup.patch_pickups()

		assert.is_true(pickups.by_name.grimoire.bots_mule_pickup)
	end)

	it("re-patches tome and grimoire metadata across a toggle roundtrip", function()
		MulePickup.patch_pickups()
		assert.is_true(pickups.by_name.tome.bots_mule_pickup)
		assert.is_false(pickups.by_name.grimoire.bots_mule_pickup)

		tome_enabled = false
		enabled = true
		MulePickup.patch_pickups()
		assert.is_false(pickups.by_name.tome.bots_mule_pickup)
		assert.is_true(pickups.by_name.grimoire.bots_mule_pickup)

		tome_enabled = true
		enabled = false
		MulePickup.patch_pickups()
		assert.is_true(pickups.by_name.tome.bots_mule_pickup)
		assert.is_false(pickups.by_name.grimoire.bots_mule_pickup)
	end)

	it("clears live grimoire mule pickup when setting is off", function()
		local pickup_component = {
			mule_pickup = { pickup_type = "grimoire" },
			mule_pickup_distance = 4,
		}

		local changed = MulePickup.sanitize_mule_pickup(pickup_component, "bot_1")

		assert.is_true(changed)
		assert.is_nil(pickup_component.mule_pickup)
		assert.equals(math.huge, pickup_component.mule_pickup_distance)
		assert.is_truthy(find_debug_log("blocked grimoire mule pickup"))
	end)

	it("preserves non-grimoire mule pickup when setting is off", function()
		local pickup_component = {
			mule_pickup = { pickup_type = "tome" },
			mule_pickup_distance = 4,
		}

		local changed = MulePickup.sanitize_mule_pickup(pickup_component)

		assert.is_false(changed)
		assert.equals("tome", pickup_component.mule_pickup.pickup_type)
		assert.equals(4, pickup_component.mule_pickup_distance)
	end)

	it("clears live grimoire reservations and orders when setting is off", function()
		local grim_unit = { pickup_type = "grimoire" }
		local tome_unit = { pickup_type = "tome" }
		local pickup_component = {
			mule_pickup = grim_unit,
			mule_pickup_distance = 4,
		}
		local behavior_component = {
			interaction_unit = grim_unit,
			forced_pickup_unit = grim_unit,
		}
		local bot_data = {
			bot_1 = {
				pickup_component = pickup_component,
				pickup_orders = {
					slot_pocketable = {
						unit = grim_unit,
						pickup_name = "grimoire",
					},
				},
				behavior_component = behavior_component,
			},
		}

		live_bot_groups = {
			side_a = {
				_available_mule_pickups = {
					slot_pocketable = {
						[grim_unit] = 20,
						[tome_unit] = 20,
					},
				},
				data = function()
					return bot_data
				end,
			},
		}

		local changed = MulePickup.sync_live_bot_groups()

		assert.is_true(changed)
		assert.is_nil(live_bot_groups.side_a._available_mule_pickups.slot_pocketable[grim_unit])
		assert.equals(20, live_bot_groups.side_a._available_mule_pickups.slot_pocketable[tome_unit])
		assert.is_nil(pickup_component.mule_pickup)
		assert.equals(math.huge, pickup_component.mule_pickup_distance)
		assert.is_nil(bot_data.bot_1.pickup_orders.slot_pocketable)
		assert.is_nil(behavior_component.interaction_unit)
		assert.is_nil(behavior_component.forced_pickup_unit)
	end)

	it("refreshes bot destination when clearing a live grimoire pickup order", function()
		local grim_unit = { pickup_type = "grimoire" }
		local bot_unit = "bot_1"
		local bot_data = {
			[bot_unit] = {
				pickup_component = {},
				pickup_orders = {
					slot_pocketable = {
						unit = grim_unit,
						pickup_name = "grimoire",
					},
				},
				behavior_component = {},
			},
		}

		_G.BLACKBOARDS[bot_unit] = {
			follow = {
				needs_destination_refresh = false,
			},
		}
		live_bot_groups = {
			side_a = {
				data = function()
					return bot_data
				end,
			},
		}

		local changed = MulePickup.sync_live_bot_groups()

		assert.is_true(changed)
		assert.is_nil(bot_data[bot_unit].pickup_orders.slot_pocketable)
		assert.is_true(_G.BLACKBOARDS[bot_unit].follow.needs_destination_refresh)
	end)

	it("clears deleted pickup refs during live sync", function()
		local deleted_grim = { pickup_type = "grimoire", deleted = true }
		local bot_data = {
			bot_1 = {
				pickup_component = {},
				pickup_orders = {},
				behavior_component = {
					interaction_unit = deleted_grim,
					forced_pickup_unit = deleted_grim,
				},
			},
		}

		live_bot_groups = {
			side_a = {
				_available_mule_pickups = {
					slot_pocketable = {
						[deleted_grim] = 20,
					},
				},
				data = function()
					return bot_data
				end,
			},
		}

		local ok, changed = pcall(MulePickup.sync_live_bot_groups)

		assert.is_true(ok)
		assert.is_true(changed)
		assert.is_nil(live_bot_groups.side_a._available_mule_pickups.slot_pocketable[deleted_grim])
		assert.is_nil(bot_data.bot_1.behavior_component.interaction_unit)
		assert.is_nil(bot_data.bot_1.behavior_component.forced_pickup_unit)
		assert.is_truthy(find_debug_log("cleared stale mule pickup ref"))
	end)

	it("backfills missing mule pickup slot tables during live sync", function()
		live_bot_groups = {
			side_a = {
				_available_mule_pickups = {},
				data = function()
					return {}
				end,
			},
		}

		local changed = MulePickup.sync_live_bot_groups()

		assert.is_true(changed)
		assert.is_table(live_bot_groups.side_a._available_mule_pickups.slot_pocketable)
	end)

	it("backfills mule pickup slot tables after BotGroup init", function()
		local BotGroup = {
			init = function(self)
				self._available_mule_pickups = {}
			end,
			_update_mule_pickups = function() end,
		}
		local instance = {}

		MulePickup.install_bot_group_hooks(BotGroup)
		BotGroup.init(instance)

		assert.is_table(instance._available_mule_pickups.slot_pocketable)
	end)

	it("clears stale pickup orders before vanilla mule pickup update runs", function()
		local stale_tome = { pickup_type = "tome", deleted = true }
		local bot_unit = "bot_1"
		local bot_data = {
			[bot_unit] = {
				pickup_component = {},
				pickup_orders = {
					slot_pocketable = {
						unit = stale_tome,
						pickup_name = "tome",
					},
				},
				behavior_component = {},
			},
		}
		local BotGroup = {
			_available_mule_pickups = {
				slot_pocketable = {
					[stale_tome] = 20,
				},
			},
			data = function()
				return bot_data
			end,
			_update_mule_pickups = function(self)
				assert.is_nil(bot_data[bot_unit].pickup_orders.slot_pocketable)
				assert.is_nil(self._available_mule_pickups.slot_pocketable[stale_tome])
			end,
			init = function() end,
		}

		MulePickup.install_bot_group_hooks(BotGroup)
		BotGroup:_update_mule_pickups()

		assert.is_truthy(find_debug_log("cleared stale mule pickup ref (source=pickup_orders.slot_pocketable)"))
	end)

	it("clears stale small-pocketable orders before vanilla mule pickup update runs", function()
		local stale_stim = { pickup_type = "syringe_corruption_pocketable", deleted = true }
		local bot_unit = "bot_1"
		local bot_data = {
			[bot_unit] = {
				pickup_component = {},
				pickup_orders = {
					slot_pocketable_small = {
						unit = stale_stim,
						pickup_name = "syringe_corruption_pocketable",
					},
				},
				behavior_component = {},
			},
		}
		local BotGroup = {
			_available_mule_pickups = {
				slot_pocketable_small = {
					[stale_stim] = 20,
				},
			},
			data = function()
				return bot_data
			end,
			_update_mule_pickups = function(self)
				assert.is_nil(bot_data[bot_unit].pickup_orders.slot_pocketable_small)
				assert.is_nil(self._available_mule_pickups.slot_pocketable_small[stale_stim])
			end,
			init = function() end,
		}

		MulePickup.install_bot_group_hooks(BotGroup)
		BotGroup:_update_mule_pickups()

		assert.is_truthy(find_debug_log("cleared stale mule pickup ref (source=pickup_orders.slot_pocketable_small)"))
	end)

	it("restores ordered pickups every frame and searches for new ones at an interval", function()
		local ordered, tome = { pickup_type = "tome" }, { pickup_type = "tome" }
		local component = {}
		local data = { pickup_component = component, pickup_orders = {}, behavior_component = {} }
		local bot_data = { bot_1 = data }
		local los_checks = 0
		local vector3_before = rawget(_G, "Vector3")
		local positions_before = rawget(_G, "POSITION_LOOKUP")
		_G.Vector3 = {
			distance_squared = function(a, b)
				return (a - b) ^ 2
			end,
		}
		_G.POSITION_LOOKUP = { bot_1 = 0, [ordered] = 1, [tome] = 2 }
		init_deps.has_line_of_sight = function()
			los_checks = los_checks + 1
			return false
		end
		MulePickup.init(init_deps)

		local BotGroup = {
			_available_mule_pickups = { slot_pocketable = { [tome] = 20 } },
			data = function()
				return bot_data
			end,
			-- The engine clears an ordered mule pickup on every update (bot_group.lua).
			_update_mule_pickups = function()
				component.mule_pickup = nil
			end,
			init = function() end,
		}
		MulePickup.install_bot_group_hooks(BotGroup)

		local ok, err = pcall(function()
			BotGroup:_update_mule_pickups(bot_data, {}, 10)
			BotGroup:_update_mule_pickups(bot_data, {}, 10.1)
			assert.equals(1, los_checks, "one search per interval")
			BotGroup:_update_mule_pickups(bot_data, {}, 10.25)
			assert.equals(2, los_checks)

			data.pickup_orders.slot_pocketable = { unit = ordered, pickup_name = "tome" }
			BotGroup:_update_mule_pickups(bot_data, {}, 10.26)
			assert.equals(ordered, component.mule_pickup)
			BotGroup:_update_mule_pickups(bot_data, {}, 10.27)
			assert.equals(ordered, component.mule_pickup)
		end)
		_G.Vector3 = vector3_before
		_G.POSITION_LOOKUP = positions_before
		init_deps.has_line_of_sight = nil
		assert.is_true(ok, err)
	end)

	it("installs BotGroup hooks only once per shared class table", function()
		local hook_calls = {}
		local hook_safe_calls = {}
		local BotGroup = {
			init = function() end,
			_update_mule_pickups = function() end,
		}

		MulePickup.init({
			mod = {
				hook = function(_, target, method_name)
					hook_calls[#hook_calls + 1] = {
						target = target,
						method = method_name,
					}
				end,
				hook_safe = function(_, target, method_name)
					hook_safe_calls[#hook_safe_calls + 1] = {
						target = target,
						method = method_name,
					}
				end,
			},
			debug_enabled = function()
				return false
			end,
			unit_label = tostring,
			debug_log = function() end,
			is_grimoire_pickup_enabled = function()
				return enabled
			end,
			is_tome_pickup_enabled = function()
				return tome_enabled
			end,
			pickups = pickups,
			unit_get_data = function(unit, key)
				return unit and unit[key]
			end,
			unit_is_alive = function()
				return true
			end,
		})

		MulePickup.install_bot_group_hooks(BotGroup)
		MulePickup.install_bot_group_hooks(BotGroup)

		assert.equals(1, #hook_safe_calls)
		assert.equals(1, #hook_calls)
	end)

	it("assigns an available tome mule pickup even when vanilla leaves it unclaimed", function()
		local tome_unit = { pickup_type = "tome" }
		local bot_unit = "bot_1"
		local pickup_component = {
			mule_pickup = nil,
			mule_pickup_distance = math.huge,
		}
		local bot_data = {
			[bot_unit] = {
				pickup_component = pickup_component,
				pickup_orders = {},
				behavior_component = {},
				follow_position = { x = 0, y = 0, z = 0 },
			},
		}

		_G.Vector3 = {
			distance_squared = function(a, b)
				local dx = (a.x or 0) - (b.x or 0)
				local dy = (a.y or 0) - (b.y or 0)
				local dz = (a.z or 0) - (b.z or 0)

				return dx * dx + dy * dy + dz * dz
			end,
		}
		_G.POSITION_LOOKUP = {
			[bot_unit] = { x = 1, y = 0, z = 0 },
			[tome_unit] = { x = 2, y = 0, z = 0 },
		}
		_G.BLACKBOARDS[bot_unit] = {
			follow = {
				needs_destination_refresh = false,
			},
		}
		live_bot_groups = {
			side_a = {
				_available_mule_pickups = {
					slot_pocketable = {
						[tome_unit] = 20,
					},
				},
				data = function()
					return bot_data
				end,
			},
		}

		local changed = MulePickup.sync_live_bot_groups()

		assert.is_true(changed)
		assert.equals(tome_unit, pickup_component.mule_pickup)
		assert.equals(1, pickup_component.mule_pickup_distance)
		assert.is_true(_G.BLACKBOARDS[bot_unit].follow.needs_destination_refresh)
	end)

	it(
		"does not assign proactive mule pickups when strict pickup tags are required and the pickup is untagged",
		function()
			require_pickup_tag = true
			local tome_unit = { pickup_type = "tome" }
			local bot_unit = "bot_1"
			local pickup_component = {
				mule_pickup = nil,
				mule_pickup_distance = math.huge,
			}
			local bot_data = {
				[bot_unit] = {
					pickup_component = pickup_component,
					pickup_orders = {},
					behavior_component = {},
					follow_position = { x = 0, y = 0, z = 0 },
				},
			}

			_G.Vector3 = {
				distance_squared = function(a, b)
					local dx = (a.x or 0) - (b.x or 0)
					local dy = (a.y or 0) - (b.y or 0)
					local dz = (a.z or 0) - (b.z or 0)

					return dx * dx + dy * dy + dz * dz
				end,
			}
			_G.POSITION_LOOKUP = {
				[bot_unit] = { x = 1, y = 0, z = 0 },
				[tome_unit] = { x = 2, y = 0, z = 0 },
			}
			live_bot_groups = {
				side_a = {
					_available_mule_pickups = {
						slot_pocketable = {
							[tome_unit] = 20,
						},
					},
					data = function()
						return bot_data
					end,
				},
			}

			MulePickup.sync_live_bot_groups()

			assert.is_nil(pickup_component.mule_pickup)
			assert.equals(math.huge, pickup_component.mule_pickup_distance)
		end
	)

	it("assigns proactive mule pickups when strict pickup tags are required and the pickup is tagged", function()
		require_pickup_tag = true
		local tome_unit = { pickup_type = "tome" }
		tagged_pickups[tome_unit] = true
		local bot_unit = "bot_1"
		local pickup_component = {
			mule_pickup = nil,
			mule_pickup_distance = math.huge,
		}
		local bot_data = {
			[bot_unit] = {
				pickup_component = pickup_component,
				pickup_orders = {},
				behavior_component = {},
				follow_position = { x = 0, y = 0, z = 0 },
			},
		}

		_G.Vector3 = {
			distance_squared = function(a, b)
				local dx = (a.x or 0) - (b.x or 0)
				local dy = (a.y or 0) - (b.y or 0)
				local dz = (a.z or 0) - (b.z or 0)

				return dx * dx + dy * dy + dz * dz
			end,
		}
		_G.POSITION_LOOKUP = {
			[bot_unit] = { x = 1, y = 0, z = 0 },
			[tome_unit] = { x = 2, y = 0, z = 0 },
		}
		live_bot_groups = {
			side_a = {
				_available_mule_pickups = {
					slot_pocketable = {
						[tome_unit] = 20,
					},
				},
				data = function()
					return bot_data
				end,
			},
		}

		local changed = MulePickup.sync_live_bot_groups()

		assert.is_true(changed)
		assert.equals(tome_unit, pickup_component.mule_pickup)
		assert.equals(1, pickup_component.mule_pickup_distance)
	end)

	it("materializes explicit tome pickup orders when vanilla leaves mule state empty", function()
		local tome_unit = { pickup_type = "tome" }
		local bot_unit = "bot_1"
		local pickup_component = {
			mule_pickup = nil,
			mule_pickup_distance = math.huge,
		}
		local bot_data = {
			[bot_unit] = {
				pickup_component = pickup_component,
				pickup_orders = {
					slot_pocketable = {
						unit = tome_unit,
						pickup_name = "tome",
					},
				},
				behavior_component = {},
				follow_position = { x = 0, y = 0, z = 0 },
			},
		}

		_G.Vector3 = {
			distance_squared = function(a, b)
				local dx = (a.x or 0) - (b.x or 0)
				local dy = (a.y or 0) - (b.y or 0)
				local dz = (a.z or 0) - (b.z or 0)

				return dx * dx + dy * dy + dz * dz
			end,
		}
		_G.POSITION_LOOKUP = {
			[bot_unit] = { x = 1, y = 0, z = 0 },
			[tome_unit] = { x = 4, y = 0, z = 0 },
		}
		_G.BLACKBOARDS[bot_unit] = {
			follow = {
				needs_destination_refresh = false,
			},
		}
		live_bot_groups = {
			side_a = {
				_available_mule_pickups = {
					slot_pocketable = {},
				},
				data = function()
					return bot_data
				end,
			},
		}

		local changed = MulePickup.sync_live_bot_groups()

		assert.is_true(changed)
		assert.equals(tome_unit, pickup_component.mule_pickup)
		assert.equals(3, pickup_component.mule_pickup_distance)
		assert.is_true(_G.BLACKBOARDS[bot_unit].follow.needs_destination_refresh)
		assert.is_truthy(find_debug_log("assigned ordered mule pickup for tome"))
	end)

	it("does not assign proactive pocketables when policy rejects the pickup", function()
		pickups.by_name.medical_crate_pocketable = {
			name = "medical_crate_pocketable",
			inventory_slot_name = "slot_pocketable",
			slot_name = "slot_pocketable",
			bots_mule_pickup = true,
		}
		policy_allow_pickup = function()
			return false, "human_slot_open"
		end

		local medical_unit = { pickup_type = "medical_crate_pocketable" }
		local bot_unit = "bot_1"
		local pickup_component = {
			mule_pickup = nil,
			mule_pickup_distance = math.huge,
		}
		local bot_data = {
			[bot_unit] = {
				pickup_component = pickup_component,
				pickup_orders = {},
				behavior_component = {},
				follow_position = { x = 0, y = 0, z = 0 },
			},
		}

		_G.Vector3 = {
			distance_squared = function(a, b)
				local dx = (a.x or 0) - (b.x or 0)
				local dy = (a.y or 0) - (b.y or 0)
				local dz = (a.z or 0) - (b.z or 0)

				return dx * dx + dy * dy + dz * dz
			end,
		}
		_G.POSITION_LOOKUP = {
			[bot_unit] = { x = 1, y = 0, z = 0 },
			[medical_unit] = { x = 2, y = 0, z = 0 },
		}
		live_bot_groups = {
			side_a = {
				_available_mule_pickups = {
					slot_pocketable = {
						[medical_unit] = 20,
					},
					slot_pocketable_small = {},
				},
				data = function()
					return bot_data
				end,
			},
		}

		local changed = MulePickup.sync_live_bot_groups()

		assert.is_false(changed)
		assert.is_nil(pickup_component.mule_pickup)
		assert.equals(math.huge, pickup_component.mule_pickup_distance)
	end)

	it("does not assign proactive mule pickups without line of sight", function()
		local tome_unit = { pickup_type = "tome" }
		local bot_unit = "bot_1"
		local pickup_component = {
			mule_pickup = nil,
			mule_pickup_distance = math.huge,
		}
		local bot_data = {
			[bot_unit] = {
				pickup_component = pickup_component,
				pickup_orders = {},
				behavior_component = {},
				follow_position = { x = 0, y = 0, z = 0 },
			},
		}
		has_line_of_sight = function(unit, pickup_unit)
			assert.equals(bot_unit, unit)
			assert.equals(tome_unit, pickup_unit)
			return false
		end

		_G.Vector3 = {
			distance_squared = function(a, b)
				local dx = (a.x or 0) - (b.x or 0)
				local dy = (a.y or 0) - (b.y or 0)
				local dz = (a.z or 0) - (b.z or 0)

				return dx * dx + dy * dy + dz * dz
			end,
		}
		_G.POSITION_LOOKUP = {
			[bot_unit] = { x = 1, y = 0, z = 0 },
			[tome_unit] = { x = 2, y = 0, z = 0 },
		}
		live_bot_groups = {
			side_a = {
				_available_mule_pickups = {
					slot_pocketable = {
						[tome_unit] = 20,
					},
					slot_pocketable_small = {},
				},
				data = function()
					return bot_data
				end,
			},
		}

		local changed = MulePickup.sync_live_bot_groups()

		assert.is_false(changed)
		assert.is_nil(pickup_component.mule_pickup)
		assert.equals(math.huge, pickup_component.mule_pickup_distance)
	end)

	describe("default line of sight", function()
		local vector_mt = {}
		vector_mt.__index = vector_mt

		local function vec(x, y, z)
			return setmetatable({ x = x, y = y, z = z }, vector_mt)
		end

		vector_mt.__add = function(a, b)
			return vec(a.x + b.x, a.y + b.y, a.z + b.z)
		end
		vector_mt.__sub = function(a, b)
			return vec(a.x - b.x, a.y - b.y, a.z - b.z)
		end
		vector_mt.__mul = function(a, b)
			if type(a) == "number" then
				return vec(b.x * a, b.y * a, b.z * a)
			end

			return vec(a.x * b, a.y * b, a.z * b)
		end

		local function run_proactive_assignment(raycast, tome_position)
			local tome_unit = { pickup_type = "tome" }
			local bot_unit = "bot_1"
			local physics_world = { name = "physics_world" }
			local raycast_calls = 0
			local pickup_component = {
				mule_pickup = nil,
				mule_pickup_distance = math.huge,
			}
			local bot_data = {
				[bot_unit] = {
					pickup_component = pickup_component,
					pickup_orders = {},
					behavior_component = {},
					follow_position = vec(0, 0, 0),
				},
			}

			_G.Vector3 = {
				up = function()
					return vec(0, 0, 1)
				end,
				length = function(v)
					return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
				end,
				normalize = function(v)
					local length = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
					return vec(v.x / length, v.y / length, v.z / length)
				end,
				distance_squared = function(a, b)
					local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z

					return dx * dx + dy * dy + dz * dz
				end,
			}
			_G.PhysicsWorld = {
				raycast = function(world, ...)
					raycast_calls = raycast_calls + 1
					assert.equals(physics_world, world)

					return raycast(...)
				end,
			}
			_G.POSITION_LOOKUP = {
				[bot_unit] = vec(1, 0, 0),
				[tome_unit] = tome_position,
			}
			init_deps.has_line_of_sight = nil
			MulePickup.init(init_deps)
			MulePickup.set_physics_world(physics_world)
			live_bot_groups = {
				side_a = {
					_available_mule_pickups = {
						slot_pocketable = {
							[tome_unit] = 20,
						},
						slot_pocketable_small = {},
					},
					data = function()
						return bot_data
					end,
				},
			}

			local changed = MulePickup.sync_live_bot_groups()

			return changed, pickup_component, raycast_calls, tome_unit
		end

		it("rejects a proactive mule pickup when the raycast hits a static", function()
			local changed, pickup_component, raycast_calls = run_proactive_assignment(function()
				return true
			end, vec(4, 0, 0))

			assert.is_false(changed)
			assert.is_nil(pickup_component.mule_pickup)
			assert.equals(1, raycast_calls)
		end)

		it("assigns a proactive mule pickup when the raycast is clear", function()
			local changed, pickup_component, raycast_calls, tome_unit = run_proactive_assignment(function()
				return false
			end, vec(4, 0, 0))

			assert.is_true(changed)
			assert.equals(tome_unit, pickup_component.mule_pickup)
			assert.equals(1, raycast_calls)
		end)

		it("fails open when the raycast errors", function()
			local changed, pickup_component, raycast_calls, tome_unit = run_proactive_assignment(function()
				error("raycast failed")
			end, vec(4, 0, 0))

			assert.is_true(changed)
			assert.equals(tome_unit, pickup_component.mule_pickup)
			assert.equals(1, raycast_calls)
		end)

		it("does not raycast a pickup outside the mule pickup distance limit", function()
			local changed, pickup_component, raycast_calls = run_proactive_assignment(function()
				return false
			end, vec(25, 0, 0))

			assert.is_false(changed)
			assert.is_nil(pickup_component.mule_pickup)
			assert.equals(0, raycast_calls)
		end)
	end)

	it("clears live pocketable mule pickups when policy rejects them", function()
		pickups.by_name.medical_crate_pocketable = {
			name = "medical_crate_pocketable",
			inventory_slot_name = "slot_pocketable",
			slot_name = "slot_pocketable",
			bots_mule_pickup = true,
		}
		policy_allow_pickup = function()
			return false, "human_slot_open"
		end

		local medical_unit = { pickup_type = "medical_crate_pocketable" }
		local pickup_component = {
			mule_pickup = medical_unit,
			mule_pickup_distance = 4,
		}
		local bot_data = {
			bot_1 = {
				pickup_component = pickup_component,
				pickup_orders = {},
				behavior_component = {},
			},
		}

		live_bot_groups = {
			side_a = {
				_available_mule_pickups = {
					slot_pocketable = {
						[medical_unit] = 20,
					},
				},
				data = function()
					return bot_data
				end,
			},
		}

		local changed = MulePickup.sync_live_bot_groups()

		assert.is_true(changed)
		assert.is_nil(pickup_component.mule_pickup)
		assert.equals(math.huge, pickup_component.mule_pickup_distance)
	end)

	it("keeps explicit ordered pocketables during refresh even when a human slot is open", function()
		local stim_unit = { pickup_type = "syringe_power_boost_pocketable" }
		local bot_unit = "bot_1"
		local pickup_component = {
			mule_pickup = stim_unit,
			mule_pickup_distance = 4,
		}
		local bot_group = {
			_available_mule_pickups = {
				slot_pocketable_small = {},
			},
		}
		local data = {
			pickup_component = pickup_component,
			pickup_orders = {
				slot_pocketable_small = {
					unit = stim_unit,
					pickup_name = "syringe_power_boost_pocketable",
				},
			},
			behavior_component = {},
		}

		policy_allow_pickup = function(_unit, pickup_unit, _bot_group, bot_data)
			local order = bot_data and bot_data.pickup_orders and bot_data.pickup_orders.slot_pocketable_small
			if order and order.unit == pickup_unit then
				return true, nil
			end

			return false, "human_slot_open"
		end

		MulePickup.on_refresh_destination({
			_unit = bot_unit,
			_pickup_component = pickup_component,
			_behavior_component = {},
			_bot_group = bot_group,
			_group_extension = {
				bot_group_data = function()
					return data
				end,
			},
		})

		assert.equals(stim_unit, pickup_component.mule_pickup)
		assert.equals(4, pickup_component.mule_pickup_distance)
		assert.is_nil(find_debug_log("blocked pocketable mule pickup"))
	end)

	it("blocks pickup orders when policy rejects the requested pocketable", function()
		policy_block_order = function()
			return true, "unsupported_pocketable"
		end

		local blocked, reason = MulePickup.should_block_pickup_order({
			pickup_type = "medical_crate_pocketable",
		})

		assert.is_true(blocked)
		assert.equals("unsupported_pocketable", reason)
	end)

	it("installs the BotOrder pickup hook once per shared table", function()
		local hook_require_callbacks = {}
		local pickup_hook_count = 0
		fake_mod.hook_require = function(_, path, callback)
			hook_require_callbacks[path] = callback
		end
		fake_mod.hook = function(_, target, method_name, handler)
			if method_name == "pickup" then
				pickup_hook_count = pickup_hook_count + 1
			end
			local original = target[method_name]
			target[method_name] = function(...)
				return handler(original, ...)
			end
		end

		MulePickup.register_hooks()

		local callback = hook_require_callbacks["scripts/utilities/bot_order"]
		local BotOrder = {
			pickup = function()
				return "picked"
			end,
		}
		callback(BotOrder)
		callback(BotOrder)

		assert.equals(1, pickup_hook_count)
		assert.equals("picked", BotOrder.pickup("bot", "pickup", "player"))
	end)

	it("lets public-match BotOrder pickup calls reach vanilla without BetterBots policy", function()
		local hook_require_callbacks = {}
		fake_mod.hook_require = function(_, path, callback)
			hook_require_callbacks[path] = callback
		end
		fake_mod.hook = function(_, target, method_name, handler)
			local original = target[method_name]
			target[method_name] = function(...)
				return handler(original, ...)
			end
		end
		host_singleplay = false
		policy_block_order = function()
			error("BetterBots pickup policy should not run outside host_singleplay")
		end

		MulePickup.register_hooks()

		local callback = hook_require_callbacks["scripts/utilities/bot_order"]
		local BotOrder = {
			pickup = function(bot_unit, pickup_unit, ordering_player)
				return {
					bot_unit = bot_unit,
					pickup_unit = pickup_unit,
					ordering_player = ordering_player,
				}
			end,
		}
		callback(BotOrder)

		local result = BotOrder.pickup("bot", "pickup", "player")

		assert.same({
			bot_unit = "bot",
			pickup_unit = "pickup",
			ordering_player = "player",
		}, result)
	end)

	it(
		"applies BotOrder pickup policy in singleplayer host-type sessions when the game-mode host flag is false",
		function()
			local hook_require_callbacks = {}
			local policy_checked = false
			fake_mod.hook_require = function(_, path, callback)
				hook_require_callbacks[path] = callback
			end
			fake_mod.hook = function(_, target, method_name, handler)
				local original = target[method_name]
				target[method_name] = function(...)
					return handler(original, ...)
				end
			end
			host_singleplay = false
			host_type = "singleplay"
			_G.Managers = {
				multiplayer_session = {
					host_type = function()
						return host_type
					end,
				},
			}
			policy_block_order = function()
				policy_checked = true
				return false, nil
			end

			MulePickup.register_hooks()

			local callback = hook_require_callbacks["scripts/utilities/bot_order"]
			local BotOrder = {
				pickup = function(bot_unit, pickup_unit, ordering_player)
					return {
						bot_unit = bot_unit,
						pickup_unit = pickup_unit,
						ordering_player = ordering_player,
					}
				end,
			}
			callback(BotOrder)

			local result = BotOrder.pickup("bot", "pickup", "player")

			assert.is_true(policy_checked)
			assert.same({
				bot_unit = "bot",
				pickup_unit = "pickup",
				ordering_player = "player",
			}, result)
		end
	)

	it("logs actual tome pickup success after a successful pocketable interaction", function()
		local PocketableInteraction = {
			stop = function(_, world, interactor_unit, interaction_context, t, result, interactor_is_server)
				return {
					world = world,
					interactor_unit = interactor_unit,
					target_unit = interaction_context and interaction_context.target_unit or nil,
					t = t,
					result = result,
					interactor_is_server = interactor_is_server,
				}
			end,
		}

		MulePickup.init({
			mod = fake_mod,
			debug_enabled = function()
				return true
			end,
			unit_label = tostring,
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = {
					key = key,
					message = message,
				}
			end,
			bot_slot_for_unit = function(unit)
				return unit == "bot_3" and 3 or nil
			end,
			is_grimoire_pickup_enabled = function()
				return enabled
			end,
			is_tome_pickup_enabled = function()
				return tome_enabled
			end,
			get_live_bot_groups = function()
				return live_bot_groups
			end,
			pickups = pickups,
			unit_get_data = function(unit, key)
				return unit and unit[key]
			end,
			unit_is_alive = function()
				return true
			end,
		})
		MulePickup.install_interaction_hooks(PocketableInteraction)

		local target_unit = { pickup_type = "tome" }
		PocketableInteraction.stop(
			PocketableInteraction,
			"world",
			"bot_3",
			{ target_unit = target_unit },
			10,
			"success",
			true
		)

		assert.is_truthy(find_debug_log("mule pickup success: tome (bot=3)"))
	end)

	it("logs supported pocketable pickup success after a successful pocketable interaction", function()
		local PocketableInteraction = {
			stop = function(_, world, interactor_unit, interaction_context, t, result, interactor_is_server)
				return {
					world = world,
					interactor_unit = interactor_unit,
					target_unit = interaction_context and interaction_context.target_unit or nil,
					t = t,
					result = result,
					interactor_is_server = interactor_is_server,
				}
			end,
		}

		MulePickup.init({
			mod = fake_mod,
			debug_enabled = function()
				return true
			end,
			unit_label = tostring,
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = {
					key = key,
					message = message,
				}
			end,
			bot_slot_for_unit = function(unit)
				return unit == "bot_2" and 2 or nil
			end,
			is_grimoire_pickup_enabled = function()
				return enabled
			end,
			is_tome_pickup_enabled = function()
				return tome_enabled
			end,
			get_live_bot_groups = function()
				return live_bot_groups
			end,
			pickups = pickups,
			unit_get_data = function(unit, key)
				return unit and unit[key]
			end,
			unit_is_alive = function()
				return true
			end,
		})
		MulePickup.install_interaction_hooks(PocketableInteraction)

		local target_unit = { pickup_type = "syringe_corruption_pocketable" }
		PocketableInteraction.stop(
			PocketableInteraction,
			"world",
			"bot_2",
			{ target_unit = target_unit },
			10,
			"success",
			true
		)

		assert.is_truthy(find_debug_log("mule pickup success: syringe_corruption_pocketable (bot=2)"))
	end)

	it("installs PocketableInteraction hooks only once per shared class table", function()
		local hook_calls = 0
		local PocketableInteraction = {
			stop = function() end,
		}

		MulePickup.init({
			mod = {
				hook = function(_, target, method_name)
					if target == PocketableInteraction and method_name == "stop" then
						hook_calls = hook_calls + 1
					end
				end,
			},
			debug_enabled = function()
				return false
			end,
			unit_label = tostring,
			debug_log = function() end,
			is_grimoire_pickup_enabled = function()
				return enabled
			end,
			is_tome_pickup_enabled = function()
				return tome_enabled
			end,
			pickups = pickups,
			unit_get_data = function(unit, key)
				return unit and unit[key]
			end,
			unit_is_alive = function()
				return true
			end,
		})

		MulePickup.install_interaction_hooks(PocketableInteraction)
		MulePickup.install_interaction_hooks(PocketableInteraction)

		assert.equals(1, hook_calls)
	end)

	it("warns when the group system cannot be resolved", function()
		_G.Managers = {
			state = {
				extension = {
					system = function()
						error("group system unavailable")
					end,
				},
			},
		}

		MulePickup.init({
			mod = fake_mod,
			debug_enabled = function()
				return true
			end,
			unit_label = tostring,
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = {
					key = key,
					message = message,
				}
			end,
			is_grimoire_pickup_enabled = function()
				return enabled
			end,
			is_tome_pickup_enabled = function()
				return tome_enabled
			end,
			pickups = pickups,
			unit_get_data = function(unit, key)
				return unit and unit[key]
			end,
			unit_is_alive = function()
				return true
			end,
		})

		assert.equals(1, #warnings)
		assert.is_truthy(warnings[1]:find("group_system", 1, true))
	end)

	it("retries blackboard utility lookup after a failure and recovers destination refresh", function()
		local FreshMulePickup = dofile("scripts/mods/BetterBots/mule_pickup.lua")
		local grim_unit = { pickup_type = "grimoire" }
		local bot_unit = "bot_1"
		local bot_data = {
			[bot_unit] = {
				pickup_component = {},
				pickup_orders = {
					slot_pocketable = {
						unit = grim_unit,
						pickup_name = "grimoire",
					},
				},
				behavior_component = {},
			},
		}

		_G.BLACKBOARDS[bot_unit] = {
			follow = {
				needs_destination_refresh = false,
			},
		}
		live_bot_groups = {
			side_a = {
				data = function()
					return bot_data
				end,
			},
		}

		package.loaded["scripts/extension_systems/blackboard/utilities/blackboard"] = nil
		package.preload["scripts/extension_systems/blackboard/utilities/blackboard"] = function()
			error("blackboard unavailable")
		end

		FreshMulePickup.init({
			mod = fake_mod,
			debug_enabled = function()
				return true
			end,
			unit_label = tostring,
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = {
					key = key,
					message = message,
				}
			end,
			is_grimoire_pickup_enabled = function()
				return enabled
			end,
			is_tome_pickup_enabled = function()
				return tome_enabled
			end,
			get_live_bot_groups = function()
				return live_bot_groups
			end,
			pickups = pickups,
			unit_get_data = function(unit, key)
				if unit and unit.deleted then
					error("UnitReference is not valid")
				end
				return unit and unit[key]
			end,
			unit_is_alive = function(unit)
				return not (unit and unit.deleted)
			end,
		})

		assert.is_nil(bot_data[bot_unit].pickup_orders.slot_pocketable)
		assert.is_false(_G.BLACKBOARDS[bot_unit].follow.needs_destination_refresh)
		assert.equals(1, #warnings)
		assert.is_truthy(warnings[1]:find("blackboard utility", 1, true))

		bot_data[bot_unit].pickup_orders.slot_pocketable = {
			unit = grim_unit,
			pickup_name = "grimoire",
		}
		_G.BLACKBOARDS[bot_unit].follow.needs_destination_refresh = false
		package.loaded["scripts/extension_systems/blackboard/utilities/blackboard"] = nil
		package.preload["scripts/extension_systems/blackboard/utilities/blackboard"] = function()
			return {
				write_component = function(blackboard, component_name)
					blackboard[component_name] = blackboard[component_name] or {}
					return blackboard[component_name]
				end,
			}
		end

		local recovered = FreshMulePickup.sync_live_bot_groups()

		assert.is_true(recovered)
		assert.is_nil(bot_data[bot_unit].pickup_orders.slot_pocketable)
		assert.is_true(_G.BLACKBOARDS[bot_unit].follow.needs_destination_refresh)
		assert.equals(1, #warnings)
	end)

	it("blocks grimoire pickup orders when setting is off", function()
		local result

		MulePickup.register_hooks()

		result = fake_mod._hooked_order and fake_mod._hooked_order("bot", { pickup_type = "grimoire" }, "player")

		assert.is_nil(result)
		assert.is_truthy(find_debug_log("blocked grimoire pickup order"))
	end)

	it("allows grimoire pickup orders when setting is on", function()
		enabled = true

		MulePickup.register_hooks()

		local result = fake_mod._hooked_order("bot", { pickup_type = "grimoire" }, "player")

		assert.same({
			bot_unit = "bot",
			pickup_unit = { pickup_type = "grimoire" },
			ordering_player = "player",
		}, result)
	end)
end)

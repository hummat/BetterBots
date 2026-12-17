local HealingDeferral = dofile("scripts/mods/BetterBots/healing_deferral.lua")

describe("healing_deferral", function()
	describe("apply deferral", function()
		it("clears health station demand", function()
			local component = {
				needs_health = true,
				needs_health_queue_number = 3,
			}

			HealingDeferral.apply_health_station_deferral(component)

			assert.is_false(component.needs_health)
			assert.are.equal(0, component.needs_health_queue_number)
		end)

		it("clears med-crate assignment", function()
			local pickup_component = {
				health_deployable = {},
				health_deployable_distance = 12,
				health_deployable_valid_until = 99,
			}

			HealingDeferral.apply_health_deployable_deferral(pickup_component)

			assert.is_nil(pickup_component.health_deployable)
			assert.are.equal(math.huge, pickup_component.health_deployable_distance)
			assert.are.equal(-math.huge, pickup_component.health_deployable_valid_until)
		end)
	end)

	describe("install_bot_group_hooks", function()
		it("installs BotGroup deployable hooks only once per shared class table", function()
			local hook_safe_calls = 0
			local BotGroup = {
				_update_pickups_and_deployables_near_player = function() end,
			}

			HealingDeferral.init({
				mod = {
					hook_safe = function(_, target, method_name)
						if target == BotGroup and method_name == "_update_pickups_and_deployables_near_player" then
							hook_safe_calls = hook_safe_calls + 1
						end
					end,
				},
				health_module = {
					current_health_percent = function()
						return 1
					end,
				},
				fixed_time = function()
					return 0
				end,
			})

			HealingDeferral.install_bot_group_hooks(BotGroup)
			HealingDeferral.install_bot_group_hooks(BotGroup)

			assert.equals(1, hook_safe_calls)
		end)

		describe("medical crate permit", function()
			local hooked
			local logs
			local health_by_unit
			local positions
			local saved_script_unit

			local function init_with_crate_hook()
				hooked = nil
				logs = {}
				local BotGroup = {
					_update_pickups_and_deployables_near_player = function() end,
				}
				HealingDeferral.init({
					mod = {
						hook_safe = function(_, _target, _method, handler)
							hooked = handler
						end,
						get = function()
							return nil
						end,
					},
					debug_log = function(key, _t, message)
						logs[#logs + 1] = { key = key, message = message }
					end,
					debug_enabled = function()
						return true
					end,
					unit_label = function(unit)
						return unit.label
					end,
					fixed_time = function()
						return 0
					end,
					health_module = {
						current_health_percent = function(unit)
							return health_by_unit[unit]
						end,
					},
					position_lookup = positions,
					vector3 = {
						distance_squared = function(a, b)
							local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
							return dx * dx + dy * dy + dz * dz
						end,
					},
				})
				HealingDeferral.install_bot_group_hooks(BotGroup)
			end

			local function count_logs(fragment)
				local count = 0
				for i = 1, #logs do
					if logs[i].message:find(fragment, 1, true) then
						count = count + 1
					end
				end
				return count
			end

			before_each(function()
				saved_script_unit = rawget(_G, "ScriptUnit")
				_G.ScriptUnit = nil
				health_by_unit = {}
				positions = {}
			end)

			after_each(function()
				_G.ScriptUnit = saved_script_unit
			end)

			it("logs one permit and one reach line per bot and crate when humans are healthy", function()
				init_with_crate_hook()
				local bot = { label = "bot1" }
				local human = { label = "player1" }
				local crate = { label = "crate" }
				health_by_unit[bot] = 0.5
				health_by_unit[human] = 1
				positions[bot] = { x = 10, y = 0, z = 0 }
				positions[crate] = { x = 0, y = 0, z = 0 }
				local pickup_component = { health_deployable = crate, needs_non_permanent_health = true }
				local group = { _side = { valid_human_units = { human } } }
				local bot_data = { [bot] = { pickup_component = pickup_component } }

				hooked(group, bot_data)
				hooked(group, bot_data)

				assert.equals(crate, pickup_component.health_deployable)
				assert.equals(1, count_logs("medical crate permitted: bot=bot1 health=50%"))
				assert.equals(1, count_logs("needs_non_permanent_health=true"))
				assert.equals(0, count_logs("medical crate reached"))

				positions[bot] = { x = 2, y = 0, z = 0 }
				hooked(group, bot_data)
				hooked(group, bot_data)

				assert.equals(1, count_logs("medical crate permitted"))
				assert.equals(1, count_logs("medical crate reached: bot=bot1 distance=2.0m"))
			end)

			it("logs each crate once per bot while perception alternates between two crates", function()
				init_with_crate_hook()
				local bot = { label = "bot1" }
				local human = { label = "player1" }
				local placed_crate = { label = "placed_crate" }
				local carried_crate = { label = "carried_crate" }
				health_by_unit[bot] = 0.5
				health_by_unit[human] = 1
				positions[bot] = { x = 1, y = 0, z = 0 }
				positions[placed_crate] = { x = 0, y = 0, z = 0 }
				positions[carried_crate] = { x = 2, y = 0, z = 0 }
				local pickup_component = { needs_non_permanent_health = true }
				local group = { _side = { valid_human_units = { human } } }
				local bot_data = { [bot] = { pickup_component = pickup_component } }

				for _ = 1, 3 do
					pickup_component.health_deployable = placed_crate
					hooked(group, bot_data)
					pickup_component.health_deployable = carried_crate
					hooked(group, bot_data)
				end

				assert.equals(2, count_logs("medical crate permitted"))
				assert.equals(2, count_logs("medical crate reached"))
			end)

			it("defers without a permit line when a human is wounded", function()
				init_with_crate_hook()
				local bot = { label = "bot1" }
				local human = { label = "player1" }
				local crate = { label = "crate" }
				health_by_unit[bot] = 0.5
				health_by_unit[human] = 0.4
				positions[bot] = { x = 1, y = 0, z = 0 }
				positions[crate] = { x = 0, y = 0, z = 0 }
				local pickup_component = { health_deployable = crate, needs_non_permanent_health = true }

				hooked(
					{ _side = { valid_human_units = { human } } },
					{ [bot] = { pickup_component = pickup_component } }
				)

				assert.is_nil(pickup_component.health_deployable)
				assert.equals(0, count_logs("medical crate permitted"))
				assert.equals(1, count_logs("deferred medical crate to human player"))
			end)
		end)
	end)
end)

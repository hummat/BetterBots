local HealingDeferral = dofile("scripts/mods/BetterBots/healing_deferral.lua")
local test_helper = dofile("tests/test_helper.lua")

describe("healing_deferral", function()
	describe("install_behavior_ext_hooks", function()
		local update_health_stations_hook
		local saved_script_unit
		local debug_logs

		local function find_debug_log(pattern)
			for i = 1, #debug_logs do
				if string.find(debug_logs[i], pattern, 1, true) then
					return debug_logs[i]
				end
			end

			return nil
		end

		local function install_hook_fixture(opts)
			local station_unit = {}
			local martyrdom_units = opts.martyrdom_units or {}
			local station_units = opts.station_units or { station_unit }
			local interactor_extensions = opts.interactor_extensions or {}
			debug_logs = {}

			saved_script_unit = rawget(_G, "ScriptUnit")
			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if system_name == "health_station_system" then
						local is_station = false
						for i = 1, #station_units do
							if unit == station_units[i] then
								is_station = true
								break
							end
						end
						if not is_station then
							return nil
						end

						return {
							charge_amount = function()
								return opts.charge_amount
							end,
						}
					end

					if system_name == "interactor_system" then
						return interactor_extensions[unit]
					end

					if
						system_name == "talent_system"
						and ((unit == "bot1" and opts.bot_has_martyrdom) or martyrdom_units[unit])
					then
						return {
							talents = function()
								return {
									zealot_martyrdom = true,
								}
							end,
						}
					end

					return nil
				end,
			}
			local position_lookup
			local vector3
			if opts.position_lookup then
				position_lookup = opts.position_lookup
			elseif opts.bot_position or opts.station_position then
				position_lookup = {
					bot1 = opts.bot_position or { x = 0, y = 0, z = 0 },
					[station_unit] = opts.station_position or { x = 0, y = 0, z = 0 },
				}
			end
			if position_lookup then
				vector3 = {
					distance = function(a, b)
						local dx = a.x - b.x
						local dy = a.y - b.y
						local dz = a.z - b.z

						return math.sqrt(dx * dx + dy * dy + dz * dz)
					end,
					distance_squared = function(a, b)
						local dx = a.x - b.x
						local dy = a.y - b.y
						local dz = a.z - b.z

						return dx * dx + dy * dy + dz * dz
					end,
				}
			end

			HealingDeferral.init({
				mod = {
					get = function(_, setting_id)
						if setting_id == "healing_deferral_mode" then
							return opts.mode or "stations_and_deployables"
						end
						if setting_id == "healing_deferral_human_threshold" then
							return opts.human_threshold or 90
						end
						if setting_id == "healing_deferral_emergency_threshold" then
							return 25
						end
						if setting_id == "healing_deferral_require_station_tag" then
							return opts.require_station_tag == true
						end
					end,
					hook_safe = function(_, _, method_name, fn)
						if method_name == "_update_health_stations" then
							update_health_stations_hook = fn
						end
					end,
				},
				health_module = {
					current_health_percent = function(unit)
						if opts.bot_health_by_unit and opts.bot_health_by_unit[unit] then
							return opts.bot_health_by_unit[unit]
						end
						if unit == "bot1" then
							return opts.bot_health_pct
						end

						return opts.human_health_pct
					end,
					permanent_damage_taken_percent = function(unit)
						if unit == "bot1" then
							return opts.bot_permanent_damage_pct or 0
						end

						return 0
					end,
				},
				fixed_time = function()
					return 0
				end,
				unit_label = tostring,
				debug_log = function(_, _, message)
					debug_logs[#debug_logs + 1] = message
				end,
				debug_enabled = function()
					return opts.debug_enabled == true
				end,
				health_station_recently_tagged = opts.health_station_recently_tagged,
				position_lookup = position_lookup,
				vector3 = vector3,
			})

			HealingDeferral.install_behavior_ext_hooks({})

			return station_unit
		end

		after_each(function()
			_G.ScriptUnit = saved_script_unit
		end)

		it("promotes slight bot damage into health-station demand when humans are above reserve", function()
			local station_unit = install_hook_fixture({
				bot_health_pct = 0.95,
				human_health_pct = 0.95,
				charge_amount = 1,
			})
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_true(self._health_station_component.needs_health)
			assert.are.equal(1, self._health_station_component.needs_health_queue_number)
		end)

		local function leash_case(opts)
			local station = {}
			install_hook_fixture({
				mode = opts.mode,
				bot_health_pct = opts.bot_health_pct or 0.3,
				human_health_pct = 1,
				charge_amount = 4,
				station_units = { station },
				health_station_recently_tagged = opts.tagged and function(unit)
					return unit == station
				end or nil,
				position_lookup = {
					bot1 = { x = 1, y = 0, z = 0 },
					human1 = { x = 0, y = 0, z = 0 },
					[station] = opts.station_position,
				},
			})
			local self = {
				-- Vanilla already raised demand: the bot is badly hurt and the station is in its 20 m.
				_health_station_component = { needs_health = true, needs_health_queue_number = 1 },
				_perception_component = { target_level_unit = station },
				_side = { valid_human_units = { "human1" } },
				_follow_component = { needs_destination_refresh = false },
			}

			update_health_stations_hook(self, "bot1")

			return self
		end

		it("keeps bots off health stations no human stands near on the same floor", function()
			local cases = {
				{ name = "15 m away on the same floor", station_position = { x = 15, y = 0, z = 0 } },
				{ name = "a floor below the human", station_position = { x = 3, y = 0, z = -4 } },
				{ name = "15 m away, deferral off", station_position = { x = 15, y = 0, z = 0 }, mode = "off" },
			}

			for _, case in ipairs(cases) do
				local self = leash_case(case)

				assert.is_false(self._health_station_component.needs_health, case.name)
				assert.is_true(self._follow_component.needs_destination_refresh, case.name .. ": bot turns back")
			end
		end)

		it("still sends bots to a station next to a human or one a human tagged", function()
			local near = leash_case({ station_position = { x = 6, y = 0, z = 0.5 }, bot_health_pct = 0.95 })
			local tagged = leash_case({ station_position = { x = 15, y = 0, z = -4 }, tagged = true })

			assert.is_true(near._health_station_component.needs_health, "station 6 m from the human")
			assert.is_true(tagged._health_station_component.needs_health, "tagged station")
		end)

		it("promotes corruption-only damage into health-station demand when humans are above reserve", function()
			local station_unit = install_hook_fixture({
				bot_health_pct = 0.70,
				bot_permanent_damage_pct = 0.30,
				human_health_pct = 0.95,
				charge_amount = 4,
			})
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_true(self._health_station_component.needs_health)
			assert.are.equal(1, self._health_station_component.needs_health_queue_number)
		end)

		it("defers a healthier bot when the last station charge is needed by a worse bot", function()
			local station_unit = install_hook_fixture({
				bot_health_by_unit = {
					bot1 = 0.95,
					bot2 = 0.10,
					human1 = 0.95,
				},
				charge_amount = 1,
			})
			local self = {
				_health_station_component = {
					needs_health = true,
					needs_health_queue_number = 1,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
				_bot_group = {
					_bot_data = {
						bot1 = {},
						bot2 = {},
					},
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_false(self._health_station_component.needs_health)
			assert.are.equal(0, self._health_station_component.needs_health_queue_number)
		end)

		it("allows a healthier bot when spare station charges cover worse bots", function()
			local station_unit = install_hook_fixture({
				bot_health_by_unit = {
					bot1 = 0.95,
					bot2 = 0.10,
					human1 = 0.95,
				},
				charge_amount = 2,
			})
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
				_bot_group = {
					_bot_data = {
						bot1 = {},
						bot2 = {},
					},
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_true(self._health_station_component.needs_health)
			assert.are.equal(1, self._health_station_component.needs_health_queue_number)
		end)

		it("blocks bot health-station demand when ping-only mode is enabled and the station was not tagged", function()
			local station_unit = install_hook_fixture({
				bot_health_pct = 0.50,
				human_health_pct = 0.95,
				charge_amount = 2,
				require_station_tag = true,
				health_station_recently_tagged = function()
					return false
				end,
			})
			local self = {
				_health_station_component = {
					needs_health = true,
					needs_health_queue_number = 1,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_false(self._health_station_component.needs_health)
			assert.are.equal(0, self._health_station_component.needs_health_queue_number)
		end)

		it("allows normal health-station priority when ping-only mode is enabled and the station was tagged", function()
			local tagged_station
			local station_unit = install_hook_fixture({
				bot_health_pct = 0.50,
				human_health_pct = 0.95,
				charge_amount = 2,
				require_station_tag = true,
				health_station_recently_tagged = function(unit)
					return unit == tagged_station
				end,
			})
			tagged_station = station_unit
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_true(self._health_station_component.needs_health)
			assert.are.equal(1, self._health_station_component.needs_health_queue_number)
		end)

		it("refreshes destination when a tagged ping-only health station is allowed", function()
			local tagged_station
			local station_unit = install_hook_fixture({
				bot_health_pct = 0.50,
				human_health_pct = 0.95,
				charge_amount = 2,
				require_station_tag = true,
				health_station_recently_tagged = function(unit)
					return unit == tagged_station
				end,
			})
			tagged_station = station_unit
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_true(self._health_station_component.needs_health)
			assert.are.equal(1, self._health_station_component.needs_health_queue_number)
			assert.is_true(self._follow_component.needs_destination_refresh)
		end)

		it("keeps an explicit health-station tag after the tag window expires", function()
			local station_unit = install_hook_fixture({
				debug_enabled = true,
				bot_health_pct = 0.50,
				human_health_pct = 0.95,
				charge_amount = 2,
				require_station_tag = true,
				bot_position = {
					x = 0,
					y = 0,
					z = 0,
				},
				station_position = {
					x = 3,
					y = 4,
					z = 0,
				},
				health_station_recently_tagged = function()
					return false
				end,
			})
			local reserved, reason = HealingDeferral.reserve_tagged_health_station("bot1", station_unit)
			assert.is_true(reserved, reason)
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_perception_component = {
					target_level_unit = nil,
					target_level_unit_distance = math.huge,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_true(self._health_station_component.needs_health)
			assert.are.equal(1, self._health_station_component.needs_health_queue_number)
			assert.equals(station_unit, self._perception_component.target_level_unit)
			assert.are.equal(25, self._perception_component.target_level_unit_distance)
			assert.is_true(self._follow_component.needs_destination_refresh)
			assert.is_truthy(find_debug_log("health station permitted: explicit human smart-tag order"))
		end)

		it("opens the vanilla health-station condition when the assigned bot can already interact", function()
			local can_interact_args
			local bot_position = {
				x = 1,
				y = 2,
				z = 0,
			}
			local destination = {
				value = nil,
				store = function(self, value)
					self.value = value
				end,
			}
			local station_unit = install_hook_fixture({
				debug_enabled = true,
				bot_health_pct = 0.50,
				human_health_pct = 0.95,
				charge_amount = 2,
				require_station_tag = true,
				bot_position = bot_position,
				interactor_extensions = {
					bot1 = test_helper.make_interactor_extension({
						can_interact = function(_, target, interaction_type)
							can_interact_args = { target = target, interaction_type = interaction_type }
							return true
						end,
					}),
				},
				health_station_recently_tagged = function()
					return false
				end,
			})
			local reserved, reason = HealingDeferral.reserve_tagged_health_station("bot1", station_unit)
			assert.is_true(reserved, reason)
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_behavior_component = {
					interaction_unit = nil,
					target_level_unit_destination = destination,
				},
				_perception_component = {
					target_level_unit = nil,
					target_level_unit_distance = math.huge,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.same({ target = station_unit, interaction_type = "health_station" }, can_interact_args)
			assert.equals(station_unit, self._behavior_component.interaction_unit)
			assert.equals(bot_position, destination.value)
			assert.is_false(self._follow_component.needs_destination_refresh)
			assert.is_truthy(find_debug_log("health station interaction opened"))
		end)

		it("does not take over interaction_unit while a downed ally is the bot's aid target", function()
			local can_interact_calls = 0
			local bot_position = {
				x = 1,
				y = 2,
				z = 0,
			}
			local destination = {
				value = nil,
				store = function(self, value)
					self.value = value
				end,
			}
			local station_unit = install_hook_fixture({
				debug_enabled = true,
				bot_health_pct = 0.50,
				human_health_pct = 0.95,
				charge_amount = 2,
				require_station_tag = true,
				bot_position = bot_position,
				interactor_extensions = {
					bot1 = test_helper.make_interactor_extension({
						can_interact = function()
							can_interact_calls = can_interact_calls + 1
							return true
						end,
					}),
				},
				health_station_recently_tagged = function()
					return false
				end,
			})
			local reserved, reason = HealingDeferral.reserve_tagged_health_station("bot1", station_unit)
			assert.is_true(reserved, reason)
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_behavior_component = {
					interaction_unit = "human1",
					target_level_unit_destination = destination,
				},
				_perception_component = {
					target_ally = "human1",
					target_ally_needs_aid = true,
					target_ally_need_type = "knocked_down",
					target_level_unit = nil,
					target_level_unit_distance = math.huge,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.equals("human1", self._behavior_component.interaction_unit)
			assert.is_nil(destination.value)
			assert.equals(0, can_interact_calls)
			assert.is_truthy(find_debug_log("health station interaction skipped: ally needs aid (knocked_down)"))
			assert.is_nil(find_debug_log("health station interaction opened"))
		end)

		it(
			"keeps refreshing the health-station destination when can_interact is true but the bot is too far away",
			function()
				local can_interact_args
				local bot_position = {
					x = 0,
					y = 0,
					z = 0,
				}
				local original_destination = {
					x = 10,
					y = 20,
					z = 0,
				}
				local destination = {
					value = original_destination,
					store = function(self, value)
						self.value = value
					end,
				}
				local station_unit = install_hook_fixture({
					debug_enabled = true,
					bot_health_pct = 0.50,
					human_health_pct = 0.95,
					charge_amount = 2,
					require_station_tag = true,
					bot_position = bot_position,
					station_position = {
						x = 3,
						y = 0,
						z = 0,
					},
					interactor_extensions = {
						bot1 = test_helper.make_interactor_extension({
							max_interaction_distance = 2.5,
							can_interact = function(_, target, interaction_type)
								can_interact_args = { target = target, interaction_type = interaction_type }
								return true
							end,
						}),
					},
					health_station_recently_tagged = function()
						return false
					end,
				})
				local reserved, reason = HealingDeferral.reserve_tagged_health_station("bot1", station_unit)
				assert.is_true(reserved, reason)
				local self = {
					_health_station_component = {
						needs_health = false,
						needs_health_queue_number = 0,
					},
					_follow_component = {
						needs_destination_refresh = false,
					},
					_behavior_component = {
						interaction_unit = nil,
						target_level_unit_destination = destination,
					},
					_perception_component = {
						target_level_unit = nil,
						target_level_unit_distance = math.huge,
					},
					_side = {
						valid_human_units = { "human1" },
					},
				}

				update_health_stations_hook(self, "bot1")

				assert.same({ target = station_unit, interaction_type = "health_station" }, can_interact_args)
				assert.is_nil(self._behavior_component.interaction_unit)
				assert.equals(original_destination, destination.value)
				assert.is_true(self._follow_component.needs_destination_refresh)
				assert.is_truthy(find_debug_log("health station destination refresh requested from human smart-tag"))
				assert.is_nil(find_debug_log("health station interaction opened"))
			end
		)

		it("keeps refreshing the health-station destination when station position is unavailable", function()
			local bot_position = {
				x = 0,
				y = 0,
				z = 0,
			}
			local original_destination = {
				x = 10,
				y = 20,
				z = 0,
			}
			local destination = {
				value = original_destination,
				store = function(self, value)
					self.value = value
				end,
			}
			local station_unit = install_hook_fixture({
				debug_enabled = true,
				bot_health_pct = 0.50,
				human_health_pct = 0.95,
				charge_amount = 2,
				require_station_tag = true,
				position_lookup = {
					bot1 = bot_position,
				},
				interactor_extensions = {
					bot1 = test_helper.make_interactor_extension({
						can_interact = function()
							return true
						end,
					}),
				},
				health_station_recently_tagged = function()
					return false
				end,
			})
			local reserved, reason = HealingDeferral.reserve_tagged_health_station("bot1", station_unit)
			assert.is_true(reserved, reason)
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_behavior_component = {
					interaction_unit = nil,
					target_level_unit_destination = destination,
				},
				_perception_component = {
					target_level_unit = nil,
					target_level_unit_distance = math.huge,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_nil(self._behavior_component.interaction_unit)
			assert.equals(original_destination, destination.value)
			assert.is_true(self._follow_component.needs_destination_refresh)
			assert.is_truthy(find_debug_log("health station destination refresh requested from human smart-tag"))
			assert.is_nil(find_debug_log("health station interaction opened"))
		end)

		it("clears an explicit health-station tag when the bot becomes full", function()
			local bot_health_by_unit = {
				bot1 = 0.50,
			}
			local station_unit = install_hook_fixture({
				bot_health_by_unit = bot_health_by_unit,
				human_health_pct = 0.95,
				charge_amount = 2,
				require_station_tag = true,
				health_station_recently_tagged = function()
					return false
				end,
			})
			local reserved, reason = HealingDeferral.reserve_tagged_health_station("bot1", station_unit)
			assert.is_true(reserved, reason)
			bot_health_by_unit.bot1 = 1.0
			local self = {
				_health_station_component = {
					needs_health = true,
					needs_health_queue_number = 1,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_perception_component = {
					target_level_unit = nil,
					target_level_unit_distance = math.huge,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_false(self._health_station_component.needs_health)
			assert.are.equal(0, self._health_station_component.needs_health_queue_number)
			assert.is_false(self._follow_component.needs_destination_refresh)
			assert.is_nil(HealingDeferral.reserved_health_station("bot1"))
		end)

		it("logs human health reserve detail when a tagged station defers to a human", function()
			local tagged_station
			local station_unit = install_hook_fixture({
				debug_enabled = true,
				bot_health_pct = 0.50,
				human_health_pct = 0.80,
				human_threshold = 90,
				charge_amount = 2,
				require_station_tag = true,
				health_station_recently_tagged = function(unit)
					return unit == tagged_station
				end,
			})
			tagged_station = station_unit
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_false(self._health_station_component.needs_health)
			assert.is_truthy(find_debug_log("deferred health station to human player"))
			assert.is_truthy(find_debug_log("bot_health=50%"))
			assert.is_truthy(find_debug_log("lowest_human_health=80%"))
			assert.is_truthy(find_debug_log("threshold=90%"))
		end)

		it("does not let a tagged ping-only health station override Martyrdom preservation", function()
			local tagged_station
			local station_unit = install_hook_fixture({
				bot_health_pct = 0.50,
				human_health_pct = 0.50,
				charge_amount = 2,
				require_station_tag = true,
				bot_has_martyrdom = true,
				health_station_recently_tagged = function(unit)
					return unit == tagged_station
				end,
			})
			tagged_station = station_unit
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_false(self._health_station_component.needs_health)
			assert.are.equal(0, self._health_station_component.needs_health_queue_number)
			assert.is_false(self._follow_component.needs_destination_refresh)
		end)

		it("does not let a tagged ping-only health station make a full-health bot heal", function()
			local tagged_station
			local station_unit = install_hook_fixture({
				bot_health_pct = 1.0,
				human_health_pct = 0.95,
				charge_amount = 2,
				require_station_tag = true,
				health_station_recently_tagged = function(unit)
					return unit == tagged_station
				end,
			})
			tagged_station = station_unit
			local self = {
				_health_station_component = {
					needs_health = true,
					needs_health_queue_number = 1,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_false(self._health_station_component.needs_health)
			assert.are.equal(0, self._health_station_component.needs_health_queue_number)
			assert.is_false(self._follow_component.needs_destination_refresh)
		end)

		it("does not keep refreshing a tagged health station with no charges", function()
			local tagged_station
			local station_unit = install_hook_fixture({
				debug_enabled = true,
				bot_health_pct = 0.50,
				human_health_pct = 0.95,
				charge_amount = 0,
				require_station_tag = true,
				health_station_recently_tagged = function(unit)
					return unit == tagged_station
				end,
			})
			tagged_station = station_unit
			local self = {
				_health_station_component = {
					needs_health = true,
					needs_health_queue_number = 1,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_false(self._health_station_component.needs_health)
			assert.are.equal(0, self._health_station_component.needs_health_queue_number)
			assert.is_false(self._follow_component.needs_destination_refresh)
			assert.is_nil(find_debug_log("health station destination refresh requested from human smart-tag"))
		end)

		it("does not defer a tagged health station to a non-critical Martyrdom human", function()
			local tagged_station
			local station_unit = install_hook_fixture({
				bot_health_pct = 0.50,
				human_health_pct = 0.30,
				human_threshold = 90,
				charge_amount = 2,
				require_station_tag = true,
				martyrdom_units = {
					human1 = true,
				},
				health_station_recently_tagged = function(unit)
					return unit == tagged_station
				end,
			})
			tagged_station = station_unit
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_true(self._health_station_component.needs_health)
			assert.are.equal(1, self._health_station_component.needs_health_queue_number)
			assert.is_true(self._follow_component.needs_destination_refresh)
		end)

		it("still defers a tagged health station to a critical Martyrdom human", function()
			local tagged_station
			local station_unit = install_hook_fixture({
				bot_health_pct = 0.50,
				human_health_pct = 0.10,
				human_threshold = 90,
				charge_amount = 2,
				require_station_tag = true,
				martyrdom_units = {
					human1 = true,
				},
				health_station_recently_tagged = function(unit)
					return unit == tagged_station
				end,
			})
			tagged_station = station_unit
			local self = {
				_health_station_component = {
					needs_health = false,
					needs_health_queue_number = 0,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_perception_component = {
					target_level_unit = station_unit,
				},
				_side = {
					valid_human_units = { "human1" },
				},
			}

			update_health_stations_hook(self, "bot1")

			assert.is_false(self._health_station_component.needs_health)
			assert.are.equal(0, self._health_station_component.needs_health_queue_number)
			assert.is_false(self._follow_component.needs_destination_refresh)
		end)
	end)
end)

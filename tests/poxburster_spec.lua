local test_helper = require("tests.test_helper")

local Poxburster = dofile("scripts/mods/BetterBots/poxburster.lua")

local function distance(a, b)
	local dx = a.x - b.x
	local dy = a.y - b.y
	local dz = a.z - b.z

	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

describe("poxburster", function()
	describe("should_suppress_poxburster_positions", function()
		it("suppresses when the poxburster is near a human player", function()
			local should_suppress, reason = Poxburster.should_suppress_poxburster_positions(
				{ x = 20, y = 0, z = 0 },
				{ x = 0, y = 0, z = 0 },
				{
					{ x = 18, y = 0, z = 0 },
				},
				5,
				8,
				distance
			)

			assert.is_true(should_suppress)
			assert.are.equal("near_human_player", reason)
		end)

		it("does not suppress when bot and humans are both safely far", function()
			local should_suppress, reason = Poxburster.should_suppress_poxburster_positions(
				{ x = 20, y = 0, z = 0 },
				{ x = 0, y = 0, z = 0 },
				{
					{ x = 40, y = 0, z = 0 },
				},
				5,
				8,
				distance
			)

			assert.is_false(should_suppress)
			assert.is_nil(reason)
		end)

		it("still suppresses when the poxburster is too close to the bot", function()
			local should_suppress, reason = Poxburster.should_suppress_poxburster_positions(
				{ x = 3, y = 0, z = 0 },
				{ x = 0, y = 0, z = 0 },
				{
					{ x = 20, y = 0, z = 0 },
				},
				5,
				8,
				distance
			)

			assert.is_true(should_suppress)
			assert.are.equal("too_close_to_bot", reason)
		end)
	end)

	describe("logging", function()
		local saved_script_unit
		local saved_position_lookup
		local saved_vector3
		local captured_hook_safe
		local debug_logs

		before_each(function()
			saved_script_unit = rawget(_G, "ScriptUnit")
			saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
			saved_vector3 = rawget(_G, "Vector3")
			debug_logs = {}
			captured_hook_safe = nil

			_G.Vector3 = {
				distance = distance,
			}

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if system_name ~= "unit_data_system" then
						return nil
					end

					if unit == "poxburster" then
						return test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker_bomber" })
					end

					return nil
				end,
			}

			_G.POSITION_LOOKUP = {
				["poxburster"] = { x = 20, y = 0, z = 0 },
				["human"] = { x = 18, y = 0, z = 0 },
			}

			Poxburster.init({
				mod = {
					hook_safe = function(_self, _target, method_name, callback)
						assert.equals("_update_target_enemy", method_name)
						captured_hook_safe = callback
					end,
					hook = function() end,
				},
				debug_log = function(key, fixed_t, message, _interval, level)
					debug_logs[#debug_logs + 1] = {
						key = key,
						fixed_t = fixed_t,
						message = message,
						level = level,
					}
				end,
				debug_enabled = function()
					return true
				end,
				fixed_time = function()
					return 42
				end,
			})
		end)

		after_each(function()
			_G.ScriptUnit = saved_script_unit
			_G.POSITION_LOOKUP = saved_position_lookup
			_G.Vector3 = saved_vector3
		end)

		local function run_hook_with_target(slot_name)
			Poxburster.install_bot_perception_hooks({
				_update_target_enemy = function() end,
			})
			assert.is_not_nil(captured_hook_safe)

			local perception_component = {
				target_enemy_distance = 3,
				target_enemy_type = "special",
			}
			perception_component[slot_name] = "poxburster"

			captured_hook_safe(
				nil,
				"bot_unit",
				{ x = 0, y = 0, z = 0 },
				perception_component,
				nil,
				nil,
				{ valid_human_units = { "human" } }
			)

			return perception_component
		end

		it("logs suppression at debug level so it is visible in normal validation runs", function()
			local perception_component = run_hook_with_target("target_enemy")

			assert.is_nil(perception_component.target_enemy)
			assert.equals(math.huge, perception_component.target_enemy_distance)
			assert.equals("none", perception_component.target_enemy_type)
			assert.equals(1, #debug_logs)
			assert.equals("debug", debug_logs[1].level)
			assert.matches("suppressed poxburster target_enemy %(near_human_player%)", debug_logs[1].message)
		end)

		it("_should_defend seeds _bb_bot_unit on scratchpad", function()
			local captured_defend_hook
			Poxburster.init({
				mod = {
					hook_safe = function() end,
					hook = function(_self, _target, method_name, handler)
						if method_name == "_should_defend" then
							captured_defend_hook = handler
						end
					end,
				},
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 42
				end,
			})

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if system_name ~= "unit_data_system" then
						return nil
					end
					if unit == "poxburster" then
						return test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker_bomber" })
					end
					return nil
				end,
			}

			Poxburster.install_melee_hooks({})
			assert.is_not_nil(captured_defend_hook)

			local scratchpad = {}
			captured_defend_hook(function()
				return false
			end, nil, "bot_unit_A", "poxburster", scratchpad)

			assert.equals("bot_unit_A", scratchpad._bb_bot_unit)
		end)

		it("_should_defend passes through when vanilla already wants to defend", function()
			local captured_defend_hook
			Poxburster.init({
				mod = {
					hook_safe = function() end,
					hook = function(_self, _target, method_name, handler)
						if method_name == "_should_defend" then
							captured_defend_hook = handler
						end
					end,
				},
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 42
				end,
			})

			Poxburster.install_melee_hooks({})
			assert.is_not_nil(captured_defend_hook)

			local scratchpad = {}
			local result = captured_defend_hook(function()
				return true
			end, nil, "bot_unit_A", "horde_enemy", scratchpad)

			assert.is_true(result)
			assert.equals("bot_unit_A", scratchpad._bb_bot_unit)
		end)

		it("installs melee hooks only once per shared BtBotMeleeAction table", function()
			local hook_calls = {}
			Poxburster.init({
				mod = {
					hook_safe = function() end,
					hook = function(_self, target, method_name)
						hook_calls[#hook_calls + 1] = {
							target = target,
							method_name = method_name,
						}
					end,
				},
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 42
				end,
			})

			local BtBotMeleeAction = {}
			Poxburster.install_melee_hooks(BtBotMeleeAction)
			Poxburster.install_melee_hooks(BtBotMeleeAction)

			assert.equals(2, #hook_calls)
			assert.equals("_should_defend", hook_calls[1].method_name)
			assert.equals("_should_push", hook_calls[2].method_name)
		end)

		it("_should_defend composes BetterBots defend suppression without installing a second hook", function()
			local captured_defend_hook
			local suppress_args
			Poxburster.init({
				mod = {
					hook_safe = function() end,
					hook = function(_self, _target, method_name, handler)
						if method_name == "_should_defend" then
							captured_defend_hook = handler
						end
					end,
				},
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 42
				end,
				should_suppress_defend = function(self, unit, target_unit, scratchpad)
					suppress_args = {
						self = self,
						unit = unit,
						target_unit = target_unit,
						scratchpad = scratchpad,
					}

					return true
				end,
			})

			Poxburster.install_melee_hooks({})
			assert.is_not_nil(captured_defend_hook)

			local self_node = {}
			local scratchpad = {}
			local result = captured_defend_hook(function()
				return true
			end, self_node, "bot_unit_A", "crusher", scratchpad)

			assert.is_false(result)
			assert.equals("bot_unit_A", scratchpad._bb_bot_unit)
			assert.equals(self_node, suppress_args.self)
			assert.equals("bot_unit_A", suppress_args.unit)
			assert.equals("crusher", suppress_args.target_unit)
			assert.equals(scratchpad, suppress_args.scratchpad)
		end)

		it("_should_defend keeps melee defend suppression active when poxburster handling is disabled", function()
			local captured_defend_hook
			Poxburster.init({
				mod = {
					hook_safe = function() end,
					hook = function(_self, _target, method_name, handler)
						if method_name == "_should_defend" then
							captured_defend_hook = handler
						end
					end,
				},
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 42
				end,
				is_enabled = function()
					return false
				end,
				should_suppress_defend = function()
					return true
				end,
			})

			Poxburster.install_melee_hooks({})
			assert.is_not_nil(captured_defend_hook)

			local result = captured_defend_hook(function()
				return true
			end, nil, "bot_unit_A", "crusher", {})

			assert.is_false(result)
		end)

		it("_should_defend bypasses the defend gate for poxburster targets", function()
			local captured_defend_hook
			Poxburster.init({
				mod = {
					hook_safe = function() end,
					hook = function(_self, _target, method_name, handler)
						if method_name == "_should_defend" then
							captured_defend_hook = handler
						end
					end,
				},
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 42
				end,
			})

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if system_name ~= "unit_data_system" then
						return nil
					end
					if unit == "poxburster" then
						return test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker_bomber" })
					end
					return nil
				end,
			}

			Poxburster.install_melee_hooks({})
			assert.is_not_nil(captured_defend_hook)

			local result = captured_defend_hook(function()
				return false
			end, nil, "bot_unit_A", "poxburster", {})

			assert.is_true(result)
		end)

		it("_should_defend keeps vanilla false for non-poxburster targets", function()
			local captured_defend_hook
			Poxburster.init({
				mod = {
					hook_safe = function() end,
					hook = function(_self, _target, method_name, handler)
						if method_name == "_should_defend" then
							captured_defend_hook = handler
						end
					end,
				},
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 42
				end,
			})

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if system_name ~= "unit_data_system" then
						return nil
					end
					if unit == "horde_enemy" then
						return test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker" })
					end
					return nil
				end,
			}

			Poxburster.install_melee_hooks({})
			assert.is_not_nil(captured_defend_hook)

			local result = captured_defend_hook(function()
				return false
			end, nil, "bot_unit_A", "horde_enemy", {})

			assert.is_false(result)
		end)

		it("includes the acting bot in the poxburster push log key via _bb_bot_unit", function()
			local captured_push_hook
			local logged = {}

			Poxburster.init({
				mod = {
					hook_safe = function() end,
					hook = function(_self, _target, method_name, handler)
						if method_name == "_should_push" then
							captured_push_hook = handler
						end
					end,
				},
				debug_log = function(key, fixed_t, message, _interval, level)
					logged[#logged + 1] = {
						key = key,
						fixed_t = fixed_t,
						message = message,
						level = level,
					}
				end,
				debug_enabled = function()
					return true
				end,
				fixed_time = function()
					return 42
				end,
			})
			Poxburster.install_melee_hooks({})

			-- _bb_bot_unit is seeded by _should_defend; simulate that here
			local scratchpad = {
				_bb_bot_unit = "bot_unit",
				weapon_extension = {
					action_input_is_currently_valid = function()
						return true
					end,
				},
			}
			local defense_meta_data = {
				push_action_input = "push",
			}
			local target_breed = {
				name = "chaos_poxwalker_bomber",
			}

			local pushed, action_input = captured_push_hook(function()
				return false, nil, false
			end, nil, defense_meta_data, scratchpad, true, "poxburster", target_breed, 12.5)

			assert.is_true(pushed)
			assert.equals("push", action_input)
			assert.equals(1, #logged)
			assert.equals("poxburster_push:poxburster:" .. tostring(scratchpad._bb_bot_unit), logged[1].key)
		end)

		it("suppresses poxbursters from all secondary perception slots", function()
			local opportunity = run_hook_with_target("opportunity_target_enemy")
			local urgent = run_hook_with_target("urgent_target_enemy")
			local priority = run_hook_with_target("priority_target_enemy")

			assert.is_nil(opportunity.opportunity_target_enemy)
			assert.is_nil(urgent.urgent_target_enemy)
			assert.is_nil(priority.priority_target_enemy)
		end)
	end)

	describe("push range (#54)", function()
		local saved_script_unit
		local saved_position_lookup
		local saved_vector3

		before_each(function()
			saved_script_unit = rawget(_G, "ScriptUnit")
			saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
			saved_vector3 = rawget(_G, "Vector3")

			_G.Vector3 = { distance = distance }

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if system_name ~= "unit_data_system" then
						return nil
					end
					if unit == "poxburster" then
						return test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker_bomber" })
					end
					if unit == "horde_enemy" then
						return test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker" })
					end
					return nil
				end,
			}
		end)

		after_each(function()
			_G.ScriptUnit = saved_script_unit
			_G.POSITION_LOOKUP = saved_position_lookup
			_G.Vector3 = saved_vector3
		end)

		it("returns true when poxburster is within push distance", function()
			_G.POSITION_LOOKUP = { ["poxburster"] = { x = 2, y = 0, z = 0 } }
			assert.is_true(Poxburster.is_poxburster_in_push_range("poxburster", { x = 0, y = 0, z = 0 }))
		end)

		it("returns false when poxburster is outside push distance", function()
			_G.POSITION_LOOKUP = { ["poxburster"] = { x = 4, y = 0, z = 0 } }
			assert.is_false(Poxburster.is_poxburster_in_push_range("poxburster", { x = 0, y = 0, z = 0 }))
		end)

		it("returns false for non-poxburster enemies", function()
			_G.POSITION_LOOKUP = { ["horde_enemy"] = { x = 1, y = 0, z = 0 } }
			assert.is_false(Poxburster.is_poxburster_in_push_range("horde_enemy", { x = 0, y = 0, z = 0 }))
		end)

		it("returns false for nil unit", function()
			assert.is_false(Poxburster.is_poxburster_in_push_range(nil, { x = 0, y = 0, z = 0 }))
		end)

		it("returns false at exactly PUSH_DIST boundary", function()
			_G.POSITION_LOOKUP = {
				["poxburster"] = { x = Poxburster.POXBURSTER_PUSH_DIST, y = 0, z = 0 },
			}
			assert.is_false(Poxburster.is_poxburster_in_push_range("poxburster", { x = 0, y = 0, z = 0 }))
		end)

		describe("perception hook", function()
			local captured_hook_safe
			local debug_logs

			before_each(function()
				debug_logs = {}
				captured_hook_safe = nil

				Poxburster.init({
					mod = {
						hook_safe = function(_self, _target, _method_name, callback)
							captured_hook_safe = callback
						end,
						hook = function() end,
					},
					debug_log = function(key, _fixed_t, message, _interval, level)
						debug_logs[#debug_logs + 1] = { key = key, message = message, level = level }
					end,
					debug_enabled = function()
						return true
					end,
					fixed_time = function()
						return 42
					end,
				})

				Poxburster.install_bot_perception_hooks({
					_update_target_enemy = function() end,
				})
			end)

			it("does not suppress target_enemy when poxburster is in push range", function()
				_G.POSITION_LOOKUP = {
					["poxburster"] = { x = 2, y = 0, z = 0 },
					["human"] = { x = 50, y = 0, z = 0 },
				}

				local perception =
					{ target_enemy = "poxburster", target_enemy_distance = 2, target_enemy_type = "special" }
				captured_hook_safe(
					nil,
					"bot_unit",
					{ x = 0, y = 0, z = 0 },
					perception,
					nil,
					nil,
					{ valid_human_units = { "human" } }
				)

				assert.equals("poxburster", perception.target_enemy)
				assert.equals(2, perception.target_enemy_distance)
			end)

			it("still suppresses target_enemy when poxburster is in suppress range but outside push range", function()
				_G.POSITION_LOOKUP = {
					["poxburster"] = { x = 4, y = 0, z = 0 },
					["human"] = { x = 50, y = 0, z = 0 },
				}

				local perception =
					{ target_enemy = "poxburster", target_enemy_distance = 4, target_enemy_type = "special" }
				captured_hook_safe(
					nil,
					"bot_unit",
					{ x = 0, y = 0, z = 0 },
					perception,
					nil,
					nil,
					{ valid_human_units = { "human" } }
				)

				assert.is_nil(perception.target_enemy)
				assert.equals(math.huge, perception.target_enemy_distance)
			end)

			it("retargets the best non-poxburster enemy when suppressing the poxburster target", function()
				_G.POSITION_LOOKUP = {
					["poxburster"] = { x = 4, y = 0, z = 0 },
					["horde_enemy"] = { x = 6, y = 0, z = 0 },
					["human"] = { x = 50, y = 0, z = 0 },
				}

				local saved_managers = rawget(_G, "Managers")
				rawset(_G, "Managers", {
					time = {
						time = function(_self, timer_name)
							return timer_name == "gameplay" and 17 or nil
						end,
					},
				})

				local template_calls = {}
				local perception_extension = {
					_behavior_component = { melee_gestalt = "linesman", ranged_gestalt = "killshot" },
					_breed = { name = "human" },
					_threat_units = {},
					_bot_group = {},
					_target_selection_template = function(
						_unit,
						_unit_position,
						_side,
						perception_component,
						_behavior_component,
						_breed,
						target_units,
						t,
						_threat_units,
						_bot_group
					)
						local seen_units = {}
						for i = 1, #target_units do
							seen_units[i] = target_units[i]
						end
						template_calls[#template_calls + 1] = {
							current_target_enemy = perception_component.target_enemy,
							target_units = seen_units,
							t = t,
						}

						perception_component.target_enemy = target_units[1]
						perception_component.target_enemy_distance = 6
						perception_component.target_enemy_type = "melee"
						perception_component.target_enemy_reevaluation_t = t + 0.3
					end,
				}
				local perception =
					{ target_enemy = "poxburster", target_enemy_distance = 4, target_enemy_type = "ranged" }

				local ok, err = pcall(
					captured_hook_safe,
					perception_extension,
					"bot_unit",
					{ x = 0, y = 0, z = 0 },
					perception,
					nil,
					nil,
					{
						valid_human_units = { "human" },
						ai_target_units = { "poxburster", "horde_enemy" },
						aggroed_minion_target_units = { poxburster = true, horde_enemy = true },
					}
				)
				rawset(_G, "Managers", saved_managers)
				assert.is_true(ok, tostring(err))

				assert.equals("horde_enemy", perception.target_enemy)
				assert.equals(6, perception.target_enemy_distance)
				assert.equals("melee", perception.target_enemy_type)
				assert.equals(1, #template_calls)
				assert.is_nil(template_calls[1].current_target_enemy)
				assert.same({ "horde_enemy" }, template_calls[1].target_units)
				assert.equals(17, template_calls[1].t)

				local fallback_logged = false
				for i = 1, #debug_logs do
					if debug_logs[i].message:find("poxburster suppressed, retargeted melee", 1, true) then
						fallback_logged = true
					end
				end
				assert.is_true(fallback_logged)
			end)

			it("still suppresses secondary slots even when poxburster is in push range", function()
				_G.POSITION_LOOKUP = {
					["poxburster"] = { x = 2, y = 0, z = 0 },
					["human"] = { x = 50, y = 0, z = 0 },
				}

				local perception = {
					target_enemy = "poxburster",
					target_enemy_distance = 2,
					target_enemy_type = "special",
					opportunity_target_enemy = "poxburster",
					urgent_target_enemy = "poxburster",
					priority_target_enemy = "poxburster",
				}
				captured_hook_safe(
					nil,
					"bot_unit",
					{ x = 0, y = 0, z = 0 },
					perception,
					nil,
					nil,
					{ valid_human_units = { "human" } }
				)

				assert.equals("poxburster", perception.target_enemy)
				assert.is_nil(perception.opportunity_target_enemy)
				assert.is_nil(perception.urgent_target_enemy)
				assert.is_nil(perception.priority_target_enemy)
			end)
		end)
	end)
end)

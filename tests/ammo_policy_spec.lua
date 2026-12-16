local AmmoPolicy = dofile("scripts/mods/BetterBots/ammo_policy.lua")

describe("ammo_policy", function()
	local update_hook
	local captured_hook_require = {}
	local debug_logs
	local saved_unit
	local saved_script_unit
	local saved_position_lookup
	local saved_vector3
	local saved_blackboards

	before_each(function()
		update_hook = nil
		captured_hook_require = {}
		debug_logs = {}
		saved_unit = rawget(_G, "Unit")
		saved_script_unit = rawget(_G, "ScriptUnit")
		saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
		saved_vector3 = rawget(_G, "Vector3")
		saved_blackboards = rawget(_G, "BLACKBOARDS")
	end)

	after_each(function()
		_G.Unit = saved_unit
		_G.ScriptUnit = saved_script_unit
		_G.POSITION_LOOKUP = saved_position_lookup
		_G.Vector3 = saved_vector3
		_G.BLACKBOARDS = saved_blackboards
	end)

	local function install_module(overrides)
		AmmoPolicy.init({
			mod = {
				hook_safe = function(_, _, _, fn)
					update_hook = fn
				end,
				hook = function(_, target, method_name, handler)
					local original = target[method_name]
					target[method_name] = function(...)
						return handler(original, ...)
					end
				end,
				hook_require = function(_, path, callback)
					captured_hook_require[path] = callback
				end,
			},
			unit_label = tostring,
			debug_log = function(key, fixed_t, message)
				debug_logs[#debug_logs + 1] = {
					key = key,
					fixed_t = fixed_t,
					message = message,
				}
			end,
			debug_enabled = function()
				return overrides and overrides.debug_enabled or false
			end,
			fixed_time = overrides and overrides.fixed_time or function()
				return 100
			end,
			perf = nil,
			ammo_module = overrides and overrides.ammo_module,
			ability_extension = overrides and overrides.ability_extension,
			nearby_grenade_pickups = overrides and overrides.nearby_grenade_pickups,
			bot_slot_for_unit = overrides and overrides.bot_slot_for_unit,
			settings = overrides and overrides.settings,
			com_wheel = overrides and overrides.com_wheel,
			is_enabled = overrides and overrides.is_enabled,
			pickup_recently_tagged = overrides and overrides.pickup_recently_tagged,
			bot_group_for_unit = overrides and overrides.bot_group_for_unit,
			blackboard_write_component = overrides and overrides.blackboard_write_component,
		})
	end

	local function find_debug_log(pattern)
		for i = 1, #debug_logs do
			if string.find(debug_logs[i].message, pattern, 1, true) then
				return debug_logs[i]
			end
		end

		return nil
	end

	local function count_debug_logs(pattern)
		local count = 0

		for i = 1, #debug_logs do
			if string.find(debug_logs[i].message, pattern, 1, true) then
				count = count + 1
			end
		end

		return count
	end

	it("registers a BotBehaviorExtension _update_ammo hook", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.2
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})

		assert.is_function(update_hook)
	end)

	it("registers an AmmunitionInteraction stop hook for pickup success logging", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0
				end,
				uses_ammo = function()
					return true
				end,
			},
		})

		AmmoPolicy.register_hooks()

		assert.is_function(
			captured_hook_require["scripts/extension_systems/interaction/interactions/ammunition_interaction"]
		)
	end)

	it("registers a GrenadeInteraction stop hook for world grenade pickup success logging", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0
				end,
				uses_ammo = function()
					return true
				end,
			},
		})

		AmmoPolicy.register_hooks()

		assert.is_function(
			captured_hook_require["scripts/extension_systems/interaction/interactions/grenade_interaction"]
		)
	end)

	it("sets needs_ammo when bot is at threshold and all eligible humans are above reserve", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.20 or 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("sets needs_ammo when bot is slightly below full and all eligible humans are above reserve", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.99 or 0.95
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("defers ammo to human when bot is above threshold and human is below reserve", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.50 or 0.75
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = true },
		}

		update_hook(self, "bot1")

		assert.is_false(self._pickup_component.needs_ammo)
	end)

	it("defers ammo to a recent human request even when humans are above reserve", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.50 or 0.95
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
			com_wheel = {
				has_recent_ammo_request = function(human_units)
					return human_units and human_units[1] == "human1"
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = true },
		}

		update_hook(self, "bot1")

		assert.is_false(self._pickup_component.needs_ammo)
	end)

	it("logs when grenade charge state cannot resolve an ability extension", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 0.50
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function()
				return nil
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = {} },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_truthy(find_debug_log("grenade pickup skipped: no ability extension"))
	end)

	it("logs when _update_ammo runs without a pickup component", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 0.50
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = {} },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = nil,
		}

		update_hook(self, "bot1")

		assert.is_truthy(find_debug_log("ammo policy skipped: no pickup_component"))
	end)

	it("allows desperate bot to pick up even when human is below reserve", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.15 or 0.75
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("ignores humans whose loadouts do not use ammo", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.15 or 0.10
				end,
				uses_ammo = function(unit)
					return unit == "bot1"
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human_staff" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("preserves explicit ammo pickup orders", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.50 or 0.10
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return "pickup_unit"
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("blocks proactive ammo pickup when strict pickup tags are required and the pickup is untagged", function()
		local ammo_pickup = "ammo_pickup"
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.50 or 0.95
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				pickups_require_tag = function()
					return true
				end,
			},
			pickup_recently_tagged = function(unit)
				assert.equals(ammo_pickup, unit)
				return false
			end,
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = true,
				ammo_pickup = ammo_pickup,
			},
		}

		update_hook(self, "bot1")

		assert.is_false(self._pickup_component.needs_ammo)
		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.equals(math.huge, self._pickup_component.ammo_pickup_distance)
	end)

	it("allows proactive ammo pickup when strict pickup tags are required and the pickup is tagged", function()
		local ammo_pickup = "ammo_pickup"
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.50 or 0.95
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				pickups_require_tag = function()
					return true
				end,
			},
			pickup_recently_tagged = function(unit)
				assert.equals(ammo_pickup, unit)
				return true
			end,
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = ammo_pickup,
			},
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
		assert.equals(ammo_pickup, self._pickup_component.ammo_pickup)
	end)

	it("reuses human ammo scan for bots on the same side in the same frame", function()
		local human_uses_ammo_calls = 0
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.95
				end,
				uses_ammo = function(unit)
					if unit == "human1" then
						human_uses_ammo_calls = human_uses_ammo_calls + 1
					end
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local side = { valid_human_units = { "human1" } }
		local self_a = {
			_side = side,
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}
		local self_b = {
			_side = side,
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self_a, "bot1")
		update_hook(self_b, "bot2")

		assert.equals(1, human_uses_ammo_calls)
	end)

	it("allows bot to top off when all humans are above reserve", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.70 or 0.95
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("defers ammo pickups to human zealot knives even when their ranged ammo is full", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.60 or 1.0
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "human1" then
					return {
						get_current_grenade_ability_name = function()
							return "zealot_throwing_knives"
						end,
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 4
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 12
						end,
					}
				end

				if unit == "bot1" then
					return {
						get_current_grenade_ability_name = function()
							return "frag_grenade"
						end,
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
					}
				end
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_false(self._pickup_component.needs_ammo)
	end)

	it("treats no eligible humans as reserve guard satisfied", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.10 or 0.10
				end,
				uses_ammo = function(unit)
					return unit == "bot1"
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "staff_user" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("logs when bot defers ammo to human", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.50 or 0.75
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = true },
		}

		update_hook(self, "bot1")

		assert.is_false(self._pickup_component.needs_ammo)
		assert.is_truthy(find_debug_log("ammo pickup deferred to human"))
	end)

	it("logs when desperate bot picks up despite human reserve low", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.15 or 0.75
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
		assert.is_truthy(find_debug_log("ammo pickup permitted: bot desperate"))
	end)

	it("logs when all eligible humans allow ammo pickup", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.20 or 0.95
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
		assert.is_truthy(find_debug_log("ammo pickup permitted: all eligible humans above reserve"))
	end)

	it("does not keep requesting ammo when the bot is already full", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 1.05
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						get_current_grenade_ability_name = function()
							return "frag_grenade"
						end,
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
					}
				end
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = true },
		}

		update_hook(self, "bot1")

		assert.is_false(self._pickup_component.needs_ammo)
		assert.is_nil(find_debug_log("ammo pickup permitted: all eligible humans above reserve"))
	end)

	it("still allows ammo pickups for bot knife refills when ranged ammo is full", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 1.0 or 0.95
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						get_current_grenade_ability_name = function()
							return "zealot_throwing_knives"
						end,
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 4
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 12
						end,
					}
				end
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
		assert.is_truthy(find_debug_log("ammo pickup permitted: all eligible humans above reserve"))
	end)

	it("dedupes stable ammo pickup state logs until the state changes", function()
		local human_ammo_pct = 0.95
		local fixed_t = 100

		install_module({
			debug_enabled = true,
			fixed_time = function()
				return fixed_t
			end,
			ammo_module = {
				current_total_percentage = function(unit)
					if unit == "bot1" then
						return 0.50
					end

					return human_ammo_pct
				end,
				uses_ammo = function()
					return true
				end,
			},
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = { needs_ammo = false },
		}

		update_hook(self, "bot1")
		update_hook(self, "bot1")

		assert.equals(1, count_debug_logs("ammo pickup permitted: all eligible humans above reserve"))

		human_ammo_pct = 0.75
		fixed_t = 101
		update_hook(self, "bot1")
		update_hook(self, "bot1")

		assert.equals(1, count_debug_logs("ammo pickup deferred to human"))
	end)

	it("binds nearby grenade pickup when bot is empty and eligible humans are stocked", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 0
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function(_, unit)
				assert.equals("bot1", unit)
				return "small_grenade_pickup", 3
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = nil,
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.equals("small_grenade_pickup", self._pickup_component.ammo_pickup)
		assert.equals(3, self._pickup_component.ammo_pickup_distance)
		assert.equals(math.huge, self._pickup_component.ammo_pickup_valid_until)
		assert.is_true(self._pickup_component.needs_ammo)
		assert.equals("small_grenade_pickup", bot_group._bot_data.bot1.ammo_pickup_order_unit)
	end)

	it("does not bind a grenade pickup another bot already reserved", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 0
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function(_, unit)
				assert.equals("bot1", unit)
				return "small_grenade_pickup", 3
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = nil,
				},
				bot2 = {
					ammo_pickup_order_unit = "small_grenade_pickup",
					_bb_reserved_grenade_pickup = "small_grenade_pickup",
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup, "bot1 must not steal bot2's reserved pickup")
		assert.is_nil(bot_group._bot_data.bot1.ammo_pickup_order_unit)
	end)

	it("ignores a stale reservation marker whose pickup order was already cleared", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 2
						end,
						max_ability_charges = function()
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function(_, unit)
				assert.equals("bot1", unit)
				return "small_grenade_pickup", 3
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = nil,
				},
				bot2 = {
					-- Stale: marker left behind after the order was cleared
					-- (e.g. vanilla cleared the order, or the bot died).
					ammo_pickup_order_unit = nil,
					_bb_reserved_grenade_pickup = "small_grenade_pickup",
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.equals(
			"small_grenade_pickup",
			self._pickup_component.ammo_pickup,
			"a stale marker must not block the pickup forever"
		)
	end)

	it("reserves tagged grenade pickup orders for eligible grenade bots", function()
		local follow_component = {}
		local pickup_component = {
			needs_ammo = false,
			ammo_pickup = nil,
			ammo_pickup_distance = math.huge,
			ammo_pickup_valid_until = -math.huge,
		}
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = nil,
					pickup_component = pickup_component,
				},
			},
		}

		_G.Unit = {
			get_data = function(unit, field_name)
				if unit == "small_grenade_pickup" and field_name == "pickup_type" then
					return "small_grenade"
				end
			end,
		}
		_G.POSITION_LOOKUP = {
			bot1 = { x = 1, y = 0, z = 0 },
			small_grenade_pickup = { x = 4, y = 0, z = 0 },
		}
		_G.Vector3 = {
			distance = function(a, b)
				return math.abs(a.x - b.x)
			end,
		}

		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 1
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 0
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
					}
				end
			end,
			bot_group_for_unit = function(unit)
				assert.equals("bot1", unit)
				return bot_group
			end,
			blackboard_write_component = function(blackboard, component_name)
				assert.equals("follow", component_name)
				assert.same({ unit = "bot1" }, blackboard)
				return follow_component
			end,
		})
		_G.BLACKBOARDS = {
			bot1 = { unit = "bot1" },
		}

		local reserved, reason = AmmoPolicy.reserve_tagged_grenade_pickup("bot1", "small_grenade_pickup")

		assert.is_true(reserved)
		assert.is_nil(reason)
		assert.equals("small_grenade_pickup", pickup_component.ammo_pickup)
		assert.equals(3, pickup_component.ammo_pickup_distance)
		assert.equals(math.huge, pickup_component.ammo_pickup_valid_until)
		assert.is_true(pickup_component.needs_ammo)
		assert.equals("small_grenade_pickup", bot_group._bot_data.bot1.ammo_pickup_order_unit)
		assert.equals("small_grenade_pickup", bot_group._bot_data.bot1._bb_reserved_grenade_pickup)
		assert.is_true(bot_group._bot_data.bot1._bb_reserved_grenade_pickup_explicit)
		assert.is_true(follow_component.needs_destination_refresh)
	end)

	it("keeps explicit tagged grenade reservations despite strict tags and human reserve", function()
		local pickup_component = {
			needs_ammo = true,
			ammo_pickup = "small_grenade_pickup",
			ammo_pickup_distance = 99,
			ammo_pickup_valid_until = math.huge,
		}
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = "small_grenade_pickup",
					_bb_reserved_grenade_pickup = "small_grenade_pickup",
					_bb_reserved_grenade_pickup_explicit = true,
					pickup_component = pickup_component,
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}

		_G.Unit = {
			get_data = function(unit, field_name)
				if unit == "small_grenade_pickup" and field_name == "pickup_type" then
					return "small_grenade"
				end
			end,
		}
		_G.POSITION_LOOKUP = {
			bot1 = { x = 1, y = 0, z = 0 },
			small_grenade_pickup = { x = 4, y = 0, z = 0 },
		}
		_G.Vector3 = {
			distance = function(a, b)
				return math.abs(a.x - b.x)
			end,
		}

		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 1
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 2
						end,
					}
				end
			end,
			bot_slot_for_unit = function()
				return 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
				pickups_require_tag = function()
					return true
				end,
			},
			pickup_recently_tagged = function()
				return false
			end,
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = pickup_component,
		}

		update_hook(self, "bot1")

		assert.equals("small_grenade_pickup", pickup_component.ammo_pickup)
		assert.equals(3, pickup_component.ammo_pickup_distance)
		assert.equals(math.huge, pickup_component.ammo_pickup_valid_until)
		assert.is_true(pickup_component.needs_ammo)
		assert.equals("small_grenade_pickup", bot_group._bot_data.bot1.ammo_pickup_order_unit)
		assert.equals("small_grenade_pickup", bot_group._bot_data.bot1._bb_reserved_grenade_pickup)
		assert.is_true(bot_group._bot_data.bot1._bb_reserved_grenade_pickup_explicit)
		assert.is_truthy(find_debug_log("grenade pickup bound into ammo slot from human smart-tag"))
	end)

	it("does not transfer explicit grenade tag permission to a different nearby grenade", function()
		local pickup_component = {
			needs_ammo = true,
			ammo_pickup = "tagged_grenade_pickup",
			ammo_pickup_distance = 99,
			ammo_pickup_valid_until = math.huge,
		}
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = "tagged_grenade_pickup",
					_bb_reserved_grenade_pickup = "tagged_grenade_pickup",
					_bb_reserved_grenade_pickup_explicit = true,
					pickup_component = pickup_component,
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}

		_G.Unit = {
			get_data = function(unit, field_name)
				if
					field_name == "pickup_type"
					and (unit == "tagged_grenade_pickup" or unit == "untagged_grenade_pickup")
				then
					return "small_grenade"
				end
			end,
		}
		_G.POSITION_LOOKUP = {
			bot1 = { x = 1, y = 0, z = 0 },
			tagged_grenade_pickup = { x = 4, y = 0, z = 0 },
			untagged_grenade_pickup = { x = 2, y = 0, z = 0 },
		}
		_G.Vector3 = {
			distance = function(a, b)
				return math.abs(a.x - b.x)
			end,
		}

		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 1
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "untagged_grenade_pickup", 1
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
				pickups_require_tag = function()
					return true
				end,
			},
			pickup_recently_tagged = function()
				return false
			end,
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = pickup_component,
		}

		update_hook(self, "bot1")

		assert.equals("tagged_grenade_pickup", pickup_component.ammo_pickup)
		assert.equals(3, pickup_component.ammo_pickup_distance)
		assert.equals("tagged_grenade_pickup", bot_group._bot_data.bot1.ammo_pickup_order_unit)
		assert.equals("tagged_grenade_pickup", bot_group._bot_data.bot1._bb_reserved_grenade_pickup)
		assert.is_true(bot_group._bot_data.bot1._bb_reserved_grenade_pickup_explicit)
	end)

	it("blocks nearby grenade pickup when strict pickup tags are required and the pickup is untagged", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 0
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function(_, unit)
				assert.equals("bot1", unit)
				return "small_grenade_pickup", 3
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
				pickups_require_tag = function()
					return true
				end,
			},
			pickup_recently_tagged = function()
				return false
			end,
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = nil,
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = true,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.is_false(self._pickup_component.needs_ammo)
		assert.is_nil(bot_group._bot_data.bot1.ammo_pickup_order_unit)
	end)

	it("binds nearby grenade pickup when humans are above reserve and bot is not full", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 3
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function(_, unit)
				assert.equals("bot1", unit)
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 0.5
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.equals("small_grenade_pickup", self._pickup_component.ammo_pickup)
		assert.equals(2, self._pickup_component.ammo_pickup_distance)
		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("binds nearby grenade pickup when humans are above reserve and bot has spare charges", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 3
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function(_, unit)
				assert.equals("bot1", unit)
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 0.5
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.equals("small_grenade_pickup", self._pickup_component.ammo_pickup)
		assert.equals(2, self._pickup_component.ammo_pickup_distance)
		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("does not bind grenade pickup when bot is already full", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 3
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 3
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
						max_ability_charges = function(_, ability_type)
							assert.equals("grenade_ability", ability_type)
							return 1
						end,
					}
				end
			end,
			nearby_grenade_pickups = function(_, unit)
				assert.equals("bot1", unit)
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.equals(math.huge, self._pickup_component.ammo_pickup_distance)
		assert.equals(-math.huge, self._pickup_component.ammo_pickup_valid_until)
		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("defers grenade pickup to low-reserve human but preserves ammo decision", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.10 or 0.95
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = "small_clip_pickup",
				ammo_pickup_distance = 4,
				ammo_pickup_valid_until = 102,
			},
		}

		update_hook(self, "bot1")

		assert.equals("small_clip_pickup", self._pickup_component.ammo_pickup)
		assert.equals(4, self._pickup_component.ammo_pickup_distance)
		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("logs human grenade reserve detail when deferring grenade pickup", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 1
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.is_truthy(find_debug_log("grenade pickup deferred to human reserve"))
		assert.is_truthy(find_debug_log("lowest_human_grenades=0/2"))
		assert.is_truthy(find_debug_log("threshold=100%"))
	end)

	it("clears reserved grenade pickup when a human newly needs the refill", function()
		install_module({
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.10 or 0.95
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = "small_grenade_pickup",
					_bb_reserved_grenade_pickup = "small_grenade_pickup",
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = "small_grenade_pickup",
				ammo_pickup_distance = 2,
				ammo_pickup_valid_until = 102,
			},
		}

		update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.equals(math.huge, self._pickup_component.ammo_pickup_distance)
		assert.equals(-math.huge, self._pickup_component.ammo_pickup_valid_until)
		assert.is_true(self._pickup_component.needs_ammo)
		assert.is_nil(bot_group._bot_data.bot1.ammo_pickup_order_unit)
		assert.is_nil(bot_group._bot_data.bot1._bb_reserved_grenade_pickup)
	end)

	it("clears reserved grenade pickup when ammo policy is disabled at runtime", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			is_enabled = function()
				return false
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		_G.Unit = {
			get_data = function(unit, key)
				assert.equals("pickup_type", key)
				if unit == "small_grenade_pickup" then
					return "small_grenade"
				end
			end,
		}

		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = "small_grenade_pickup",
					_bb_reserved_grenade_pickup = "small_grenade_pickup",
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = true,
				ammo_pickup = "small_grenade_pickup",
				ammo_pickup_distance = 2,
				ammo_pickup_valid_until = 102,
			},
		}

		update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.equals(math.huge, self._pickup_component.ammo_pickup_distance)
		assert.equals(-math.huge, self._pickup_component.ammo_pickup_valid_until)
		assert.is_true(self._pickup_component.needs_ammo)
		assert.is_nil(bot_group._bot_data.bot1.ammo_pickup_order_unit)
		assert.is_nil(bot_group._bot_data.bot1._bb_reserved_grenade_pickup)
	end)

	it("ignores human blitzes that do not use grenade pickups when checking reserve", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						get_current_grenade_ability_name = function()
							return "frag_grenade"
						end,
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end
				if unit == "human1" then
					return {
						get_current_grenade_ability_name = function()
							return "adamant_whistle"
						end,
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.equals("small_grenade_pickup", self._pickup_component.ammo_pickup)
		assert.equals(2, self._pickup_component.ammo_pickup_distance)
		assert.equals(math.huge, self._pickup_component.ammo_pickup_valid_until)
		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("ignores grenade pickup for blitzes that do not use grenade pickups", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						get_current_grenade_ability_name = function()
							return "adamant_whistle"
						end,
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.is_true(self._pickup_component.needs_ammo)
		assert.is_truthy(find_debug_log("grenade pickup skipped: ability does not use grenade pickups"))
	end)

	it("dedups repeated grenade skip logs for abilities that do not use grenade pickups", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						get_current_grenade_ability_name = function()
							return "adamant_whistle"
						end,
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 2
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")
		update_hook(self, "bot1")

		assert.equals(1, count_debug_logs("grenade pickup skipped: ability does not use grenade pickups"))
	end)

	it("ignores grenade pickup for cooldown-only blitz users", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 0
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return nil
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("reuses an in-range reserved grenade pickup when broadphase stops returning it", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 1
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return nil
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = "small_grenade_pickup",
					_bb_reserved_grenade_pickup = "small_grenade_pickup",
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = "small_grenade_pickup",
				ammo_pickup_distance = 4,
				ammo_pickup_valid_until = math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.equals("small_grenade_pickup", self._pickup_component.ammo_pickup)
		assert.equals(4, self._pickup_component.ammo_pickup_distance)
		assert.equals(math.huge, self._pickup_component.ammo_pickup_valid_until)
		assert.equals("small_grenade_pickup", bot_group._bot_data.bot1.ammo_pickup_order_unit)
		assert.equals("small_grenade_pickup", bot_group._bot_data.bot1._bb_reserved_grenade_pickup)
	end)

	it("dedups repeated grenade reservation logs for the same pickup episode", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 1
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")
		update_hook(self, "bot1")

		assert.equals(1, count_debug_logs("grenade pickup permitted: all eligible humans above reserve"))
		assert.equals(1, count_debug_logs("grenade pickup bound into ammo slot"))
	end)

	it("releases a reserved grenade pickup once it leaves range", function()
		install_module({
			debug_enabled = true,
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 1
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return nil
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = "small_grenade_pickup",
					_bb_reserved_grenade_pickup = "small_grenade_pickup",
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = "small_grenade_pickup",
				ammo_pickup_distance = 20,
				ammo_pickup_valid_until = math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.equals(math.huge, self._pickup_component.ammo_pickup_distance)
		assert.equals(-math.huge, self._pickup_component.ammo_pickup_valid_until)
		assert.is_nil(bot_group._bot_data.bot1.ammo_pickup_order_unit)
		assert.is_nil(bot_group._bot_data.bot1._bb_reserved_grenade_pickup)
		assert.is_truthy(find_debug_log("released reserved grenade pickup after leaving range"))
	end)

	it("clears a reserved grenade pickup when the bot is already full", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 1
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end

				if unit == "human1" then
					return {
						remaining_ability_charges = function()
							return 1
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 2
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = "small_grenade_pickup",
					_bb_reserved_grenade_pickup = "small_grenade_pickup",
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = "small_grenade_pickup",
				ammo_pickup_distance = 2,
				ammo_pickup_valid_until = math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.equals(math.huge, self._pickup_component.ammo_pickup_distance)
		assert.equals(-math.huge, self._pickup_component.ammo_pickup_valid_until)
		assert.is_nil(bot_group._bot_data.bot1.ammo_pickup_order_unit)
		assert.is_nil(bot_group._bot_data.bot1._bb_reserved_grenade_pickup)
	end)

	it("drops stale BetterBots grenade reservation shadows when vanilla overwrote the order", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return nil
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local bot_group = {
			_bot_data = {
				bot1 = {
					ammo_pickup_order_unit = "different_pickup",
					_bb_reserved_grenade_pickup = "small_grenade_pickup",
				},
			},
			ammo_pickup_order_unit = function(self, unit)
				return self._bot_data[unit].ammo_pickup_order_unit
			end,
		}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = bot_group,
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = nil,
				ammo_pickup_distance = math.huge,
				ammo_pickup_valid_until = -math.huge,
			},
		}

		update_hook(self, "bot1")

		assert.equals("different_pickup", bot_group._bot_data.bot1.ammo_pickup_order_unit)
		assert.is_nil(bot_group._bot_data.bot1._bb_reserved_grenade_pickup)
	end)

	it("preserves explicit ammo pickup orders over grenade arbitration", function()
		install_module({
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit == "bot1" then
					return {
						remaining_ability_charges = function()
							return 0
						end,
						max_ability_charges = function()
							return 1
						end,
					}
				end
			end,
			nearby_grenade_pickups = function()
				return "small_grenade_pickup", 1
			end,
			settings = {
				bot_ranged_ammo_threshold = function()
					return 0.20
				end,
				human_ammo_reserve_threshold = function()
					return 0.80
				end,
				human_grenade_reserve_threshold = function()
					return 1.0
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return "explicit_pickup_order"
				end,
			},
			_pickup_component = {
				needs_ammo = false,
				ammo_pickup = "ordered_ammo_pickup",
				ammo_pickup_distance = 1,
				ammo_pickup_valid_until = 200,
			},
		}

		update_hook(self, "bot1")

		assert.equals("ordered_ammo_pickup", self._pickup_component.ammo_pickup)
		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("logs actual ammo pickup success after a successful interaction", function()
		local ammo_percentage = {
			bot1 = 0.10,
		}

		install_module({
			debug_enabled = true,
			bot_slot_for_unit = function(unit)
				return unit == "bot1" and 2 or nil
			end,
			ammo_module = {
				current_total_percentage = function(unit)
					return ammo_percentage[unit]
				end,
				uses_ammo = function()
					return true
				end,
			},
		})

		local AmmunitionInteraction = {
			stop = function(_self, _world, interactor_unit, _unit_data_component, _t, result, interactor_is_server)
				assert.equals("bot1", interactor_unit)
				assert.equals("success", result)
				assert.is_true(interactor_is_server)
				ammo_percentage[interactor_unit] = 0.55
			end,
		}
		_G.Unit = {
			get_data = function(unit, field)
				assert.equals("pickup_clip", unit)
				assert.equals("pickup_type", field)
				return "small_clip"
			end,
		}

		AmmoPolicy.install_interaction_hooks(AmmunitionInteraction)
		AmmunitionInteraction.stop({}, nil, "bot1", { target_unit = "pickup_clip" }, 100, "success", true)

		assert.is_truthy(find_debug_log("ammo pickup success: small_clip (bot=2, ammo=10%->55%)"))
	end)

	it("logs actual grenade pickup success from grenade interaction after a successful interaction", function()
		local grenade_charges = {
			bot1 = 0,
		}

		install_module({
			debug_enabled = true,
			bot_slot_for_unit = function(unit)
				return unit == "bot1" and 4 or nil
			end,
			ammo_module = {
				current_total_percentage = function()
					return 0.90
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit ~= "bot1" then
					return nil
				end

				return {
					remaining_ability_charges = function(_, ability_type)
						assert.equals("grenade_ability", ability_type)
						return grenade_charges[unit]
					end,
					max_ability_charges = function(_, ability_type)
						assert.equals("grenade_ability", ability_type)
						return 1
					end,
				}
			end,
		})

		local GrenadeInteraction = {
			stop = function(_self, _world, interactor_unit)
				grenade_charges[interactor_unit] = 1
			end,
		}
		_G.Unit = {
			get_data = function(unit, field)
				assert.equals("pickup_grenade", unit)
				assert.equals("pickup_type", field)
				return "small_grenade"
			end,
		}

		AmmoPolicy.install_interaction_hooks(GrenadeInteraction)
		GrenadeInteraction.stop({}, nil, "bot1", { target_unit = "pickup_grenade" }, 100, "success", true)

		assert.is_truthy(find_debug_log("grenade pickup success: small_grenade (bot=4, charges=0->1/1)"))
	end)

	it("marks a grenade refill from an ammo pickup apart from a world grenade pickup", function()
		local grenade_charges = { bot1 = 1 }

		install_module({
			debug_enabled = true,
			bot_slot_for_unit = function(unit)
				return unit == "bot1" and 3 or nil
			end,
			ammo_module = {
				current_total_percentage = function()
					return 1
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function(unit)
				if unit ~= "bot1" then
					return nil
				end

				return {
					get_current_grenade_ability_name = function()
						return "zealot_throwing_knives"
					end,
					remaining_ability_charges = function()
						return grenade_charges[unit]
					end,
					max_ability_charges = function()
						return 12
					end,
				}
			end,
		})

		-- ammunition_interaction.lua:73-82 restores grenade charges on the ammo pickup.
		local AmmunitionInteraction = {
			stop = function(_self, _world, interactor_unit)
				grenade_charges[interactor_unit] = 7
			end,
		}
		_G.Unit = {
			get_data = function()
				return "small_clip"
			end,
		}

		AmmoPolicy.install_interaction_hooks(AmmunitionInteraction)
		AmmunitionInteraction.stop({}, nil, "bot1", { target_unit = "pickup_clip" }, 100, "success", true)

		assert.is_truthy(
			find_debug_log(
				"grenade refill from ammo pickup: small_clip (bot=3, ability=zealot_throwing_knives, charges=1->7/12)"
			)
		)
		assert.equals(0, count_debug_logs("grenade pickup success"))
	end)

	it("is idempotent against repeated install_interaction_hooks calls on the same target", function()
		local ammo_percentage = { bot1 = 0.10 }

		install_module({
			debug_enabled = true,
			bot_slot_for_unit = function(unit)
				return unit == "bot1" and 2 or nil
			end,
			ammo_module = {
				current_total_percentage = function(unit)
					return ammo_percentage[unit] or 0
				end,
				uses_ammo = function()
					return true
				end,
			},
			ability_extension = function()
				return nil
			end,
		})

		local AmmunitionInteraction = {
			stop = function(_self, _world, interactor_unit)
				ammo_percentage[interactor_unit] = 0.55
			end,
		}
		_G.Unit = {
			get_data = function()
				return "small_clip"
			end,
		}

		AmmoPolicy.install_interaction_hooks(AmmunitionInteraction)
		AmmoPolicy.install_interaction_hooks(AmmunitionInteraction)
		AmmunitionInteraction.stop({}, nil, "bot1", { target_unit = "pickup_clip" }, 100, "success", true)

		assert.equals(1, count_debug_logs("ammo pickup success"))
	end)
end)

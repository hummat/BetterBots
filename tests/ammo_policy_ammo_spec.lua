local H = require("tests.ammo_policy_helper")
local S = H.state
local AmmoPolicy = H.AmmoPolicy
local reset = H.reset
local restore_globals = H.restore_globals
local install_module = H.install_module
local find_debug_log = H.find_debug_log
local count_debug_logs = H.count_debug_logs

describe("ammo_policy", function()
	before_each(function()
		reset()
	end)

	after_each(function()
		restore_globals()
	end)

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

		assert.is_function(S.update_hook)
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
			S.captured_hook_require["scripts/extension_systems/interaction/interactions/ammunition_interaction"]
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
			S.captured_hook_require["scripts/extension_systems/interaction/interactions/grenade_interaction"]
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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
	end)

	it("keeps its answer between checks but reacts to orders and new pickups at once", function()
		local now = 10
		local human_ammo = 0.95
		local order_unit
		install_module({
			fixed_time = function()
				return now
			end,
			ammo_module = {
				current_total_percentage = function(unit)
					return unit == "bot1" and 0.50 or human_ammo
				end,
				uses_ammo = function()
					return true
				end,
			},
		})

		AmmoPolicy.install_behavior_ext_hooks({})
		local pickup = {}
		local self = {
			_side = { valid_human_units = { "human1" } },
			_bot_group = {
				ammo_pickup_order_unit = function()
					return order_unit
				end,
			},
			_pickup_component = pickup,
		}
		-- The engine's _update_ammo runs first and overwrites needs_ammo.
		local function update(t)
			now = t
			pickup.needs_ammo = false
			S.update_hook(self, "bot1")
			return pickup.needs_ammo
		end

		assert.is_true(update(10))
		human_ammo = 0.10
		assert.is_true(update(10.1), "between checks the last answer is restored")
		assert.is_false(update(10.25), "the next check sees the human's low ammo")

		order_unit = "crate"
		assert.is_true(update(10.3), "an order takes effect at once")
		order_unit = nil
		assert.is_false(update(10.35), "so does its end")

		human_ammo = 0.95
		assert.is_false(update(10.4))
		pickup.ammo_pickup = "ammo_box"
		assert.is_true(update(10.45), "a new pickup is evaluated at once")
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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

		assert.is_true(self._pickup_component.needs_ammo)
		assert.equals(ammo_pickup, self._pickup_component.ammo_pickup)
	end)

	it("reuses human ammo scan for bots on the same side in the same frame", function()
		local human_uses_ammo_calls = 0
		install_module({
			fixed_time = function()
				return 100
			end,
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

		S.update_hook(self_a, "bot1")
		S.update_hook(self_b, "bot2")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")
		S.update_hook(self, "bot1")

		assert.equals(1, count_debug_logs("ammo pickup permitted: all eligible humans above reserve"))

		human_ammo_pct = 0.75
		fixed_t = 101
		S.update_hook(self, "bot1")
		S.update_hook(self, "bot1")

		assert.equals(1, count_debug_logs("ammo pickup deferred to human"))
	end)
end)

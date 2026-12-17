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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")
		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.is_true(self._pickup_component.needs_ammo)
	end)
end)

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")
		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

		assert.equals("ordered_ammo_pickup", self._pickup_component.ammo_pickup)
		assert.is_true(self._pickup_component.needs_ammo)
	end)
end)

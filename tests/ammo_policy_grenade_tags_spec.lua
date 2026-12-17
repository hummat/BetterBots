local H = require("tests.ammo_policy_helper")
local S = H.state
local AmmoPolicy = H.AmmoPolicy
local reset = H.reset
local restore_globals = H.restore_globals
local install_module = H.install_module
local find_debug_log = H.find_debug_log

describe("ammo_policy", function()
	before_each(function()
		reset()
	end)

	after_each(function()
		restore_globals()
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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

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

		S.update_hook(self, "bot1")

		assert.is_nil(self._pickup_component.ammo_pickup)
		assert.is_false(self._pickup_component.needs_ammo)
		assert.is_nil(bot_group._bot_data.bot1.ammo_pickup_order_unit)
	end)
end)

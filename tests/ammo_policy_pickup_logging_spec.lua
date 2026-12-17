local H = require("tests.ammo_policy_helper")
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

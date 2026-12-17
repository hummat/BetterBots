local H = require("tests.weapon_action_helper")
local test_helper = H.test_helper
local _extensions = H._extensions
local WeaponAction = H.WeaponAction
local vec = H.vec
local install_rotation_math_globals = H.install_rotation_math_globals
local restore_globals_after_each = H.restore_globals_after_each
local reset = H.reset
local make_hooking_mod = H.make_hooking_mod
local find_debug_log = H.find_debug_log

setup(H.install_globals)
teardown(H.restore_globals)

describe("weapon_action", function()
	before_each(function()
		reset()
	end)

	after_each(function()
		restore_globals_after_each()
	end)

	it("locks Voidblast charged aim to the first target while refreshing its target-root point", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_set_new_aim_target = function(_self, _t, target_unit, scratchpad)
				scratchpad.target_unit = target_unit
				scratchpad.target_breed = { name = "chaos_poxwalker" }
				scratchpad.aim_speed_yaw = 0
			end,
			_update_aim = function(self, unit, scratchpad, action_data, dt, t)
				local target_unit = scratchpad.perception_component.target_enemy
				if target_unit ~= scratchpad.target_unit then
					self:_set_new_aim_target(t, target_unit, scratchpad, action_data)
				end

				local _, _, wanted_rotation, _, aim_position = self:_aim_position(
					unit,
					scratchpad,
					action_data,
					dt,
					scratchpad.current_position,
					scratchpad.current_rotation,
					target_unit
				)

				scratchpad.last_wanted_rotation = wanted_rotation
				scratchpad.last_aim_position = aim_position

				return false, false
			end,
			_aim_position = function(
				self,
				self_unit,
				scratchpad,
				_action_data,
				_dt,
				current_position,
				current_rotation,
				target_unit
			)
				local wanted_rotation, aim_position = self:_wanted_aim_rotation(
					self_unit,
					target_unit,
					scratchpad.target_breed,
					current_position,
					nil,
					scratchpad.aim_at_node
				)

				return 0, 0, wanted_rotation, current_rotation, aim_position
			end,
			_wanted_aim_rotation = function(_self, _self_unit, target_unit)
				return { yaw = 0, pitch = 0 }, POSITION_LOOKUP[target_unit]
			end,
			_calculate_aim_speed = function(_self, _dt, current_yaw, current_pitch, wanted_yaw, wanted_pitch)
				return wanted_yaw - current_yaw, wanted_pitch - current_pitch
			end,
			_target_velocity = function(_self, target_unit)
				if target_unit == "target_a" then
					return vec(0, 4, 0)
				end

				return vec(0, 0, 0)
			end,
			_should_aim = function()
				return true
			end,
			_start_aiming = function() end,
			_stop_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
			},
			aim_speed_yaw = 0,
			charging_shot = true,
			current_position = vec(0, 0, 1.5),
			current_rotation = { yaw = 0, pitch = 0 },
			minimum_charge_time = 0.3,
			perception_component = {
				target_enemy = "target_a",
			},
			target_breed = { name = "chaos_poxwalker" },
		}

		install_rotation_math_globals()
		_G.POSITION_LOOKUP = {
			target_a = vec(0, 10, 0),
			target_b = vec(10, 0, 0),
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return nil
					end,
				}
			end

			return saved_require(path)
		end)

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_action = { template_name = "forcestaff_p1_m1" },
			}),
		}

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return false
			end,
			should_block_wield_input = function()
				return false
			end,
			should_block_weapon_action_input = function()
				return false
			end,
			observe_queued_weapon_action = function() end,
		})

		BtBotShootAction._update_aim(BtBotShootAction, bot_unit, scratchpad, {}, 1, 0)
		local first_aim_position = scratchpad.last_aim_position
		local first_wanted_rotation = scratchpad.last_wanted_rotation

		POSITION_LOOKUP.target_a = vec(0, 12, 0)
		scratchpad.perception_component.target_enemy = "target_b"
		BtBotShootAction._update_aim(BtBotShootAction, bot_unit, scratchpad, {}, 1, 0.1)
		local second_aim_position = scratchpad.last_aim_position
		local second_wanted_rotation = scratchpad.last_wanted_rotation

		rawset(_G, "require", saved_require)

		assert.equals("target_a", scratchpad.target_unit)
		assert.is_true(first_wanted_rotation.pitch < 0)
		assert.is_true(second_wanted_rotation.pitch < 0)
		assert.is_true(first_aim_position.y > 10)
		assert.equals(first_aim_position.x, second_aim_position.x)
		assert.is_true(second_aim_position.y > first_aim_position.y)
		assert.equals(first_aim_position.z, second_aim_position.z)
		assert.is_truthy(find_debug_log("voidblast anchor locked"))
		assert.is_truthy(find_debug_log("voidblast anchor held through retarget"))
	end)

	it("locks Voidblast aim-driven charge to the first target while refreshing its target-root point", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_set_new_aim_target = function(_self, _t, target_unit, scratchpad)
				scratchpad.target_unit = target_unit
				scratchpad.target_breed = { name = "chaos_poxwalker" }
				scratchpad.aim_speed_yaw = 0
			end,
			_update_aim = function(self, unit, scratchpad, action_data, dt, t)
				local target_unit = scratchpad.perception_component.target_enemy
				if target_unit ~= scratchpad.target_unit then
					self:_set_new_aim_target(t, target_unit, scratchpad, action_data)
				end

				local _, _, wanted_rotation, _, aim_position = self:_aim_position(
					unit,
					scratchpad,
					action_data,
					dt,
					scratchpad.current_position,
					scratchpad.current_rotation,
					target_unit
				)

				scratchpad.last_wanted_rotation = wanted_rotation
				scratchpad.last_aim_position = aim_position

				return false, false
			end,
			_aim_position = function(
				self,
				self_unit,
				scratchpad,
				_action_data,
				_dt,
				current_position,
				current_rotation,
				target_unit
			)
				local wanted_rotation, aim_position = self:_wanted_aim_rotation(
					self_unit,
					target_unit,
					scratchpad.target_breed,
					current_position,
					nil,
					scratchpad.aim_at_node
				)

				return 0, 0, wanted_rotation, current_rotation, aim_position
			end,
			_wanted_aim_rotation = function(_self, _self_unit, target_unit)
				return { yaw = 0, pitch = 0 }, POSITION_LOOKUP[target_unit]
			end,
			_calculate_aim_speed = function(_self, _dt, current_yaw, current_pitch, wanted_yaw, wanted_pitch)
				return wanted_yaw - current_yaw, wanted_pitch - current_pitch
			end,
			_target_velocity = function(_self, target_unit)
				if target_unit == "target_a" then
					return vec(0, 4, 0)
				end

				return vec(0, 0, 0)
			end,
			_should_aim = function()
				return true
			end,
			_start_aiming = function() end,
			_stop_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
			},
			aim_action_input = "charge",
			aim_speed_yaw = 0,
			aiming_shot = true,
			charging_shot = false,
			current_position = vec(0, 0, 1.5),
			current_rotation = { yaw = 0, pitch = 0 },
			minimum_charge_time = 0.3,
			perception_component = {
				target_enemy = "target_a",
			},
			target_breed = { name = "chaos_poxwalker" },
		}

		install_rotation_math_globals()
		_G.POSITION_LOOKUP = {
			target_a = vec(0, 10, 0),
			target_b = vec(10, 0, 0),
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return nil
					end,
				}
			end

			return saved_require(path)
		end)

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_action = {
					template_name = "forcestaff_p1_m1",
					current_action_name = "action_charge",
				},
			}),
		}

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return false
			end,
			should_block_wield_input = function()
				return false
			end,
			should_block_weapon_action_input = function()
				return false
			end,
			observe_queued_weapon_action = function() end,
		})

		BtBotShootAction._update_aim(BtBotShootAction, bot_unit, scratchpad, {}, 1, 0)
		local first_aim_position = scratchpad.last_aim_position
		local first_wanted_rotation = scratchpad.last_wanted_rotation

		POSITION_LOOKUP.target_a = vec(0, 12, 0)
		scratchpad.perception_component.target_enemy = "target_b"
		BtBotShootAction._update_aim(BtBotShootAction, bot_unit, scratchpad, {}, 1, 0.1)
		local second_aim_position = scratchpad.last_aim_position
		local second_wanted_rotation = scratchpad.last_wanted_rotation

		rawset(_G, "require", saved_require)

		assert.equals("target_a", scratchpad.target_unit)
		assert.is_true(first_wanted_rotation.pitch < 0)
		assert.is_true(second_wanted_rotation.pitch < 0)
		assert.is_true(first_aim_position.y > 10)
		assert.equals(first_aim_position.x, second_aim_position.x)
		assert.is_true(second_aim_position.y > first_aim_position.y)
		assert.equals(first_aim_position.z, second_aim_position.z)
		assert.is_truthy(find_debug_log("voidblast anchor locked"))
		assert.is_truthy(find_debug_log("voidblast anchor held through retarget"))
	end)

	it("leaves non-Voidblast charged retargeting on the vanilla path", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_set_new_aim_target = function(_self, _t, target_unit, scratchpad)
				scratchpad.target_unit = target_unit
			end,
			_update_aim = function(self, unit, scratchpad, action_data, dt, t)
				local target_unit = scratchpad.perception_component.target_enemy
				if target_unit ~= scratchpad.target_unit then
					self:_set_new_aim_target(t, target_unit, scratchpad, action_data)
				end

				local _, _, _, _, aim_position = self:_aim_position(
					unit,
					scratchpad,
					action_data,
					dt,
					scratchpad.current_position,
					scratchpad.current_rotation,
					target_unit
				)

				scratchpad.last_aim_position = aim_position

				return false, false
			end,
			_aim_position = function(
				self,
				self_unit,
				scratchpad,
				_action_data,
				_dt,
				current_position,
				current_rotation,
				target_unit
			)
				local wanted_rotation, aim_position = self:_wanted_aim_rotation(
					self_unit,
					target_unit,
					scratchpad.target_breed,
					current_position,
					nil,
					scratchpad.aim_at_node
				)

				return 0, 0, wanted_rotation, current_rotation, aim_position
			end,
			_wanted_aim_rotation = function(_self, _self_unit, target_unit)
				return { yaw = 0, pitch = 0 }, POSITION_LOOKUP[target_unit]
			end,
			_calculate_aim_speed = function(_self, _dt, current_yaw, current_pitch, wanted_yaw, wanted_pitch)
				return wanted_yaw - current_yaw, wanted_pitch - current_pitch
			end,
			_target_velocity = function()
				return vec(0, 4, 0)
			end,
			_should_aim = function()
				return true
			end,
			_start_aiming = function() end,
			_stop_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
			},
			aim_speed_yaw = 0,
			charging_shot = true,
			current_position = vec(0, 0, 1.5),
			current_rotation = { yaw = 0, pitch = 0 },
			minimum_charge_time = 0.3,
			perception_component = {
				target_enemy = "target_a",
			},
		}

		install_rotation_math_globals()
		_G.POSITION_LOOKUP = {
			target_a = vec(0, 10, 0),
			target_b = vec(10, 0, 0),
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return nil
					end,
				}
			end

			return saved_require(path)
		end)

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_action = { template_name = "forcestaff_p4_m1" },
			}),
		}

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return false
			end,
			should_block_wield_input = function()
				return false
			end,
			should_block_weapon_action_input = function()
				return false
			end,
			observe_queued_weapon_action = function() end,
		})

		BtBotShootAction._update_aim(BtBotShootAction, bot_unit, scratchpad, {}, 1, 0)
		scratchpad.perception_component.target_enemy = "target_b"
		BtBotShootAction._update_aim(BtBotShootAction, bot_unit, scratchpad, {}, 1, 0.1)
		local aim_position = scratchpad.last_aim_position

		rawset(_G, "require", saved_require)

		assert.equals("target_b", scratchpad.target_unit)
		assert.equals(POSITION_LOOKUP.target_b.x, aim_position.x)
		assert.equals(POSITION_LOOKUP.target_b.y, aim_position.y)
		assert.equals(POSITION_LOOKUP.target_b.z, aim_position.z)
		assert.is_nil(find_debug_log("voidblast anchor locked"))
		assert.is_nil(find_debug_log("voidblast anchor held through retarget"))
	end)

	it("does not lock Voidblast charge aim when ranged improvements are disabled", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_set_new_aim_target = function(_self, _t, target_unit, scratchpad)
				scratchpad.target_unit = target_unit
				scratchpad.target_breed = { name = "chaos_poxwalker" }
				scratchpad.aim_speed_yaw = 0
			end,
			_update_aim = function(self, unit, scratchpad, action_data, dt, t)
				local target_unit = scratchpad.perception_component.target_enemy
				if target_unit ~= scratchpad.target_unit then
					self:_set_new_aim_target(t, target_unit, scratchpad, action_data)
				end

				local _, _, _, _, aim_position = self:_aim_position(
					unit,
					scratchpad,
					action_data,
					dt,
					scratchpad.current_position,
					scratchpad.current_rotation,
					target_unit
				)

				scratchpad.last_aim_position = aim_position

				return false, false
			end,
			_aim_position = function(
				self,
				self_unit,
				scratchpad,
				_action_data,
				_dt,
				current_position,
				current_rotation,
				target_unit
			)
				local wanted_rotation, aim_position = self:_wanted_aim_rotation(
					self_unit,
					target_unit,
					scratchpad.target_breed,
					current_position,
					nil,
					scratchpad.aim_at_node
				)

				return 0, 0, wanted_rotation, current_rotation, aim_position
			end,
			_wanted_aim_rotation = function(_self, _self_unit, target_unit)
				return { yaw = 0, pitch = 0 }, POSITION_LOOKUP[target_unit]
			end,
			_should_aim = function()
				return true
			end,
			_start_aiming = function() end,
			_stop_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
			},
			aim_speed_yaw = 0,
			charging_shot = true,
			current_position = vec(0, 0, 1.5),
			current_rotation = { yaw = 0, pitch = 0 },
			minimum_charge_time = 0.3,
			perception_component = {
				target_enemy = "target_a",
			},
			target_breed = { name = "chaos_poxwalker" },
		}

		install_rotation_math_globals()
		_G.POSITION_LOOKUP = {
			target_a = vec(0, 10, 0),
			target_b = vec(10, 0, 0),
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
			is_enabled = function()
				return false
			end,
		})

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return nil
					end,
				}
			end

			return saved_require(path)
		end)

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_action = { template_name = "forcestaff_p1_m1" },
			}),
		}

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return false
			end,
			should_block_wield_input = function()
				return false
			end,
			should_block_weapon_action_input = function()
				return false
			end,
			observe_queued_weapon_action = function() end,
		})

		BtBotShootAction._update_aim(BtBotShootAction, bot_unit, scratchpad, {}, 1, 0)
		scratchpad.perception_component.target_enemy = "target_b"
		BtBotShootAction._update_aim(BtBotShootAction, bot_unit, scratchpad, {}, 1, 0.1)
		local aim_position = scratchpad.last_aim_position

		rawset(_G, "require", saved_require)

		assert.equals("target_b", scratchpad.target_unit)
		assert.equals(POSITION_LOOKUP.target_b.x, aim_position.x)
		assert.equals(POSITION_LOOKUP.target_b.y, aim_position.y)
		assert.equals(POSITION_LOOKUP.target_b.z, aim_position.z)
		assert.is_nil(find_debug_log("voidblast anchor locked"))
		assert.is_nil(find_debug_log("voidblast anchor held through retarget"))
	end)
end)

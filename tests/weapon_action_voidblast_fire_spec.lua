local H = require("tests.weapon_action_helper")
local test_helper = H.test_helper
local _extensions = H._extensions
local WeaponActionVoidblast = H.WeaponActionVoidblast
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

	it("forces Voidblast charged fire through trigger_explosion even without ADS aim state", function()
		local saved_require = require
		local queued_inputs = {}
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
			_fire = function(_self, scratchpad)
				scratchpad.charging_shot, scratchpad.charge_start_time, scratchpad.fired = false, nil, true

				local action_input_extension = scratchpad.action_input_extension
				local aiming_shot = scratchpad.aiming_shot
				local fire_action_input = scratchpad.fire_action_input
				local aim_fire_action_input = scratchpad.aim_fire_action_input
				local action_input = aiming_shot and aim_fire_action_input or fire_action_input

				action_input_extension:bot_queue_action_input("weapon_action", action_input, nil)
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
				bot_queue_action_input = function(_, component, input)
					queued_inputs[#queued_inputs + 1] = {
						component = component,
						input = input,
					}
				end,
			},
			aim_fire_action_input = "trigger_explosion",
			aiming_shot = false,
			charging_shot = true,
			fire_action_input = "shoot_pressed",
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

		BtBotShootAction._fire(BtBotShootAction, scratchpad, {}, nil, 0)
		rawset(_G, "require", saved_require)

		assert.equals(1, #queued_inputs)
		assert.equals("weapon_action", queued_inputs[1].component)
		assert.equals("trigger_explosion", queued_inputs[1].input)
		assert.is_truthy(find_debug_log("voidblast charged fire override"))
	end)

	it(
		"forces Voidblast charged fire through trigger_explosion when live metadata still exposes shoot_pressed",
		function()
			local saved_require = require
			local queued_inputs = {}
			local BtBotShootAction = {
				enter = function() end,
				_start_aiming = function() end,
				_may_fire = function()
					return true
				end,
				_fire = function(_self, scratchpad)
					scratchpad.charging_shot, scratchpad.charge_start_time, scratchpad.fired = false, nil, true

					local action_input_extension = scratchpad.action_input_extension
					local aiming_shot = scratchpad.aiming_shot
					local fire_action_input = scratchpad.fire_action_input
					local aim_fire_action_input = scratchpad.aim_fire_action_input
					local action_input = aiming_shot and aim_fire_action_input or fire_action_input

					action_input_extension:bot_queue_action_input("weapon_action", action_input, nil)
				end,
			}
			local bot_unit = "bot_1"
			local scratchpad = {
				action_input_extension = {
					_betterbots_player_unit = bot_unit,
					bot_queue_action_input = function(_, component, input)
						queued_inputs[#queued_inputs + 1] = {
							component = component,
							input = input,
						}
					end,
				},
				aim_fire_action_input = "shoot_pressed",
				aiming_shot = false,
				charging_shot = true,
				fire_action_input = "shoot_pressed",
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

			BtBotShootAction._fire(BtBotShootAction, scratchpad, {}, nil, 0)
			rawset(_G, "require", saved_require)

			assert.equals(1, #queued_inputs)
			assert.equals("weapon_action", queued_inputs[1].component)
			assert.equals("trigger_explosion", queued_inputs[1].input)
			assert.is_truthy(find_debug_log("voidblast charged fire override"))
		end
	)

	it("forces Voidblast charge-state fire through trigger_explosion on the live action_charge path", function()
		local saved_require = require
		local queued_inputs = {}
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
			_fire = function(_self, scratchpad)
				scratchpad.charging_shot, scratchpad.charge_start_time, scratchpad.fired = false, nil, true

				local action_input_extension = scratchpad.action_input_extension
				local aiming_shot = scratchpad.aiming_shot
				local fire_action_input = scratchpad.fire_action_input
				local aim_fire_action_input = scratchpad.aim_fire_action_input
				local action_input = aiming_shot and aim_fire_action_input or fire_action_input

				action_input_extension:bot_queue_action_input("weapon_action", action_input, nil)
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
				bot_queue_action_input = function(_, component, input)
					queued_inputs[#queued_inputs + 1] = {
						component = component,
						input = input,
					}
				end,
			},
			aim_action_input = "charge",
			aim_fire_action_input = "shoot_pressed",
			aiming_shot = false,
			charging_shot = false,
			fire_action_input = "shoot_pressed",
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

		BtBotShootAction._fire(BtBotShootAction, scratchpad, {}, nil, 0)
		rawset(_G, "require", saved_require)

		assert.equals(1, #queued_inputs)
		assert.equals("weapon_action", queued_inputs[1].component)
		assert.equals("trigger_explosion", queued_inputs[1].input)
		assert.is_truthy(find_debug_log("voidblast charged fire override"))
	end)

	it("passes _fire through unchanged for non-Voidblast templates", function()
		local saved_require = require
		local cases = {
			{
				template_name = "forcestaff_p4_m1",
				aim_fire_action_input = "shoot_charged",
				charging_shot = true,
			},
			{
				template_name = "autogun_p1_m1",
				aim_fire_action_input = "zoom_shoot",
				charging_shot = false,
			},
		}

		for index, case in ipairs(cases) do
			local queued_inputs = {}
			local BtBotShootAction = {
				enter = function() end,
				_start_aiming = function() end,
				_may_fire = function()
					return true
				end,
				_fire = function(_self, scratchpad)
					local action_input_extension = scratchpad.action_input_extension
					local aiming_shot = scratchpad.aiming_shot
					local fire_action_input = scratchpad.fire_action_input
					local aim_fire_action_input = scratchpad.aim_fire_action_input
					local action_input = aiming_shot and aim_fire_action_input or fire_action_input

					action_input_extension:bot_queue_action_input("weapon_action", action_input, nil)

					return "vanilla"
				end,
			}
			local bot_unit = "bot_" .. tostring(index)
			local scratchpad = {
				action_input_extension = {
					_betterbots_player_unit = bot_unit,
					bot_queue_action_input = function(_, component, input)
						queued_inputs[#queued_inputs + 1] = {
							component = component,
							input = input,
						}
					end,
				},
				aim_fire_action_input = case.aim_fire_action_input,
				aiming_shot = false,
				charging_shot = case.charging_shot,
				fire_action_input = "shoot_pressed",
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
					weapon_action = { template_name = case.template_name },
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

			local result = BtBotShootAction._fire(BtBotShootAction, scratchpad, {}, nil, 0)
			rawset(_G, "require", saved_require)

			assert.equals("vanilla", result, case.template_name)
			assert.equals(1, #queued_inputs, case.template_name)
			assert.equals("weapon_action", queued_inputs[1].component, case.template_name)
			assert.equals("shoot_pressed", queued_inputs[1].input, case.template_name)
			assert.equals(case.aim_fire_action_input, scratchpad.aim_fire_action_input, case.template_name)
			assert.is_false(scratchpad.aiming_shot, case.template_name)
			assert.is_nil(find_debug_log("voidblast charged fire override"), case.template_name)
		end
	end)

	it("restores _fire scratchpad state and rethrows the original Voidblast error", function()
		local saved_require = require
		local observed_aim_fire_action_input, observed_aiming_shot
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
			_fire = function(_self, scratchpad)
				observed_aim_fire_action_input = scratchpad.aim_fire_action_input
				observed_aiming_shot = scratchpad.aiming_shot
				error("boom")
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
			},
			aim_fire_action_input = "shoot_pressed",
			aiming_shot = false,
			charging_shot = true,
			fire_action_input = "shoot_pressed",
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

		local ok, err = pcall(function()
			BtBotShootAction._fire(BtBotShootAction, scratchpad, {}, nil, 0)
		end)
		rawset(_G, "require", saved_require)

		assert.is_false(ok)
		assert.is_nil(string.find(err, "scripts/mods/BetterBots/weapon_action.lua", 1, true))
		assert.matches("boom", err)
		assert.equals("trigger_explosion", observed_aim_fire_action_input)
		assert.is_true(observed_aiming_shot)
		assert.equals("shoot_pressed", scratchpad.aim_fire_action_input)
		assert.is_false(scratchpad.aiming_shot)
		assert.is_truthy(find_debug_log("voidblast charged fire override"))
	end)

	it("restores the forced Voidblast target and scratchpad context when _update_aim throws", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_update_aim = function()
				error("boom")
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
			charging_shot = true,
			current_position = vec(0, 0, 1.5),
			perception_component = {
				target_enemy = "target_b",
			},
			__bb_voidblast_anchor = {
				target_unit = "target_a",
				position = vec(0, 11.2, 0),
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

		local ok, err = pcall(function()
			BtBotShootAction._update_aim(BtBotShootAction, bot_unit, scratchpad, {}, 1, 0)
		end)
		rawset(_G, "require", saved_require)

		assert.is_false(ok)
		assert.is_nil(string.find(err, "scripts/mods/BetterBots/weapon_action.lua", 1, true))
		assert.matches("boom", err)
		assert.equals("target_b", scratchpad.perception_component.target_enemy)
		assert.truthy(find_debug_log("restored Voidblast locked target after vanilla _update_aim error"))

		local _, aim_position = BtBotShootAction._wanted_aim_rotation(
			BtBotShootAction,
			bot_unit,
			"target_b",
			nil,
			vec(0, 0, 1.5),
			nil,
			"j_head"
		)

		assert.equals(POSITION_LOOKUP.target_b.x, aim_position.x)
		assert.equals(POSITION_LOOKUP.target_b.y, aim_position.y)
		assert.equals(POSITION_LOOKUP.target_b.z, aim_position.z)
	end)

	it("drops a stale Voidblast anchor when target velocity lookup fails before retargeting vanilla aim", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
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
			_set_new_aim_target = function(_self, _t, target_unit, scratchpad)
				scratchpad.target_unit = target_unit
				scratchpad.target_breed = { name = "chaos_poxwalker" }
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
			_target_velocity = function(_self, target_unit)
				if target_unit == "target_a" then
					error("missing locomotion_system")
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
			charging_shot = true,
			current_position = vec(0, 0, 1.5),
			current_rotation = { yaw = 0, pitch = 0 },
			minimum_charge_time = 0.3,
			perception_component = {
				target_enemy = "target_b",
			},
			target_breed = { name = "chaos_poxwalker" },
			target_unit = "target_b",
			__bb_voidblast_anchor = {
				target_unit = "target_a",
				position = vec(0, 11.2, 0),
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
		rawset(_G, "require", saved_require)

		assert.equals("target_b", scratchpad.perception_component.target_enemy)
		assert.is_nil(scratchpad.__bb_voidblast_anchor)
		assert.equals(POSITION_LOOKUP.target_b.x, scratchpad.last_aim_position.x)
		assert.equals(POSITION_LOOKUP.target_b.y, scratchpad.last_aim_position.y)
		assert.equals(POSITION_LOOKUP.target_b.z, scratchpad.last_aim_position.z)
		assert.truthy(find_debug_log("voidblast aim fallback (reason=target_velocity_unavailable"))
	end)
end)

describe("weapon_action_voidblast charged fire cycle (#43)", function()
	local BOT = "voidblast_bot"
	local TARGET = "voidblast_target"
	local ALLY = "voidblast_ally"
	local logs
	local queued
	local consumed
	local enabled
	local saved_lookup, saved_vector3, saved_quaternion

	local function init_voidblast(opts)
		opts = opts or {}
		enabled = opts.enabled ~= false
		WeaponActionVoidblast.init({
			debug_log = function(key, _fixed_t, message)
				logs[#logs + 1] = { key = key, message = message }
			end,
			unit_label = tostring,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return 30
			end,
			scratchpad_player_unit = function(scratchpad)
				return scratchpad.action_input_extension._betterbots_player_unit
			end,
			current_weapon_action_template_name = function(unit)
				local ext = ScriptUnit.has_extension(unit, "unit_data_system")
				return ext and ext:read_component("weapon_action").template_name or nil
			end,
			is_charged_fire_enabled = function()
				return enabled
			end,
			min_charge = function()
				return 0.75
			end,
			warp_weapon_peril_threshold = function()
				return 0.99
			end,
		})
	end

	local function mount_staff(current_action_name, peril, charge_level)
		_extensions[BOT] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_action = { template_name = "forcestaff_p1_m1", current_action_name = current_action_name },
				warp_charge = { current_percentage = peril or 0 },
				action_module_charge = { charge_level = charge_level or 0 },
			}),
		}
	end

	-- Shoot-node scratchpad fields read by vanilla BtBotShootAction (bt_bot_shoot_action.lua:95-110).
	local function make_scratchpad(opts)
		opts = opts or {}
		return {
			aim_action_input = "charge",
			aim_fire_action_input = "trigger_explosion",
			fire_action_input = "shoot_pressed",
			aiming_shot = opts.aiming_shot,
			aim_done_t = 0,
			first_person_component = { position = vec(0, 0, 1.5) },
			perception_component = {
				target_enemy = TARGET,
				target_ally = opts.ally_needs_aid and ALLY or nil,
				target_ally_needs_aid = opts.ally_needs_aid == true,
			},
			action_input_extension = {
				_betterbots_player_unit = BOT,
				bot_queue_action_input = function(_, component, action_input)
					queued[#queued + 1] = component .. ":" .. action_input
					return #queued
				end,
				bot_queue_request_is_consumed = function(_, _component, request_id)
					return consumed[request_id] == true
				end,
			},
			weapon_extension = {
				action_input_is_currently_valid = function(_, _component, action_input)
					return action_input == "charge" and opts.charge_valid ~= false
				end,
			},
		}
	end

	local function find_log(pattern)
		for i = 1, #logs do
			if string.find(logs[i].message, pattern, 1, true) then
				return logs[i]
			end
		end
		return nil
	end

	before_each(function()
		logs, queued, consumed = {}, {}, {}
		saved_lookup = rawget(_G, "POSITION_LOOKUP")
		saved_vector3 = rawget(_G, "Vector3")
		saved_quaternion = rawget(_G, "Quaternion")
		install_rotation_math_globals()
		rawset(_G, "POSITION_LOOKUP", { [TARGET] = vec(10, 0, 0) })
		for unit in pairs(_extensions) do
			_extensions[unit] = nil
		end
		init_voidblast()
	end)

	after_each(function()
		rawset(_G, "POSITION_LOOKUP", saved_lookup)
		rawset(_G, "Vector3", saved_vector3)
		rawset(_G, "Quaternion", saved_quaternion)
	end)

	it("re-arms the charge after a blast leaves aiming_shot set with no action_charge", function()
		mount_staff("action_trigger_explosion")
		local scratchpad = make_scratchpad({ aiming_shot = true })

		assert.equals("rearm", WeaponActionVoidblast.update_charge_cycle(scratchpad, 5))
		assert.same({ "weapon_action:charge" }, queued)
		assert.equals(5, scratchpad.aim_done_t)
		assert.is_truthy(find_log("voidblast charge queued (start=rearm"))

		-- No second request until the engine consumes the first one.
		assert.equals("pending", WeaponActionVoidblast.update_charge_cycle(scratchpad, 5.1))
		assert.equals(1, #queued)

		consumed[1] = true
		mount_staff("action_charge")
		assert.equals("charging", WeaponActionVoidblast.update_charge_cycle(scratchpad, 5.2))
		assert.equals(1, #queued)
	end)

	it("starts a charge when vanilla declined aim for a target in blast range", function()
		mount_staff("none")
		local scratchpad = make_scratchpad({ aiming_shot = false })

		assert.equals("forced_start", WeaponActionVoidblast.update_charge_cycle(scratchpad, 2))
		assert.is_true(scratchpad.aiming_shot)
		assert.same({ "weapon_action:charge" }, queued)
	end)

	it("does not charge near the peril limit, out of range, for an ally in need, or while disabled", function()
		mount_staff("none", 0.6)
		local scratchpad = make_scratchpad({ aiming_shot = true })
		assert.equals("peril", WeaponActionVoidblast.update_charge_cycle(scratchpad, 1))
		-- An idle staff goes back to the primary bolt instead of an aim that cannot fire.
		assert.is_false(scratchpad.aiming_shot)

		mount_staff("none")
		rawset(_G, "POSITION_LOOKUP", { [TARGET] = vec(40, 0, 0) })
		assert.equals("beyond_ballistic_range", WeaponActionVoidblast.update_charge_cycle(make_scratchpad(), 1))

		rawset(_G, "POSITION_LOOKUP", { [TARGET] = vec(10, 0, 0) })
		assert.equals(
			"ally_needs_aid",
			WeaponActionVoidblast.update_charge_cycle(make_scratchpad({ ally_needs_aid = true }), 1)
		)

		assert.equals(
			"charge_not_valid",
			WeaponActionVoidblast.update_charge_cycle(make_scratchpad({ charge_valid = false }), 1)
		)

		init_voidblast({ enabled = false })
		assert.is_nil(WeaponActionVoidblast.update_charge_cycle(make_scratchpad({ aiming_shot = true }), 1))

		assert.same({}, queued)
	end)

	it("holds the blast until the charge reaches the minimum level", function()
		local scratchpad = make_scratchpad({ aiming_shot = true })

		mount_staff("action_charge", 0, 0.4)
		assert.is_true(WeaponActionVoidblast.should_hold_charge(scratchpad))

		mount_staff("action_charge", 0, 0.8)
		assert.is_false(WeaponActionVoidblast.should_hold_charge(scratchpad))
		assert.is_truthy(find_log("voidblast charge ready (level=0.80, min=0.75"))

		mount_staff("action_trigger_explosion", 0, 0.4)
		assert.is_false(WeaponActionVoidblast.should_hold_charge(scratchpad))
	end)

	it("pitches the anchor aim up along the position finder's ballistic arc", function()
		local rotation, reason = WeaponActionVoidblast.aim_rotation(vec(0, 0, 1.5), vec(10, 0, 0))
		assert.is_nil(reason)
		-- Low-angle solution for 10 m out, 1.5 m down at 15 m/s and g 9.82.
		assert.is_true(math.abs(rotation.pitch - 0.0692) < 0.002)

		local far_rotation, far_reason = WeaponActionVoidblast.aim_rotation(vec(0, 0, 1.5), vec(40, 0, 0))
		assert.is_nil(far_rotation)
		assert.equals("beyond_ballistic_range", far_reason)

		init_voidblast({ enabled = false })
		local straight = WeaponActionVoidblast.aim_rotation(vec(0, 0, 1.5), vec(10, 0, 0))
		assert.is_true(straight.pitch < 0)
	end)
end)

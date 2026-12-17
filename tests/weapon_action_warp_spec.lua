local H = require("tests.weapon_action_helper")
local S = H.state
local test_helper = H.test_helper
local _extensions = H._extensions
local WeaponActionLogging = H.WeaponActionLogging
local WeaponActionShoot = H.WeaponActionShoot
local WeaponActionVoidblast = H.WeaponActionVoidblast
local WeaponAction = H.WeaponAction
local restore_globals_after_each = H.restore_globals_after_each
local reset = H.reset
local make_hooking_mod = H.make_hooking_mod
local make_classname_duplicate_detecting_hooking_mod = H.make_classname_duplicate_detecting_hooking_mod
local find_debug_log = H.find_debug_log
local find_warning = H.find_warning

setup(H.install_globals)
teardown(H.restore_globals)

describe("weapon_action", function()
	before_each(function()
		reset()
	end)

	after_each(function()
		restore_globals_after_each()
	end)

	it("reinstalls bt_bot_shoot_action hooks after init resets the module-local guard", function()
		local saved_require = require
		local BtBotShootActionA = {
			__name = "BtBotShootAction",
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}
		local BtBotShootActionB = {
			__name = "BtBotShootAction",
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}

		reset({
			mod = make_classname_duplicate_detecting_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = {
					BtBotShootActionA,
				},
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

		reset({
			mod = make_classname_duplicate_detecting_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = {
					BtBotShootActionB,
				},
			}),
		})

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

		rawset(_G, "require", saved_require)
	end)

	it("warns when bt_bot_shoot_action hook_require resolves nil", function()
		reset({
			mod = {
				hook_require = function(_, _path, callback)
					callback(nil)
				end,
				hook = function() end,
				hook_safe = function() end,
				echo = function(_, message)
					S.echoes[#S.echoes + 1] = message
				end,
				warning = function(_, message)
					S.warnings[#S.warnings + 1] = message
				end,
			},
		})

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

		assert.is_truthy(find_warning("bt_bot_shoot_action hook_require resolved nil"))
	end)

	it("translates warp reload to vent before forwarding queued actions", function()
		local forwarded_action_input
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function(_self, _id, action_input, _raw_input)
				forwarded_action_input = action_input
				return 1
			end,
		}
		local bot_unit = "bot_1"

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "forcestaff_p2_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "forcestaff_p2_m1_charge" },
				warp_charge = { current_percentage = 0.5 },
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

		PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "reload", nil)

		assert.equals("vent", forwarded_action_input)
	end)

	it("bridges warp peril into Overheat.slot_percentage when config is missing", function()
		local unit = "bot_1"
		local Overheat = {
			slot_percentage = function()
				return 0
			end,
			configuration = function()
				return nil
			end,
		}

		reset({
			mod = make_hooking_mod({
				["scripts/utilities/overheat"] = Overheat,
			}),
		})

		_extensions[unit] = {
			visual_loadout_system = {},
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_tweak_templates = { warp_charge_template_name = "forcestaff_p2_m1_charge" },
				warp_charge = { current_percentage = 0.72 },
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

		assert.equals(0.72, Overheat.slot_percentage(unit, "slot_secondary", "venting"))
	end)

	it("falls back to the original Overheat.slot_percentage when config exists", function()
		local unit = "bot_1"
		local original_calls = 0
		local Overheat = {
			slot_percentage = function()
				original_calls = original_calls + 1
				return 0.41
			end,
			configuration = function()
				return {
					venting = true,
				}
			end,
		}

		reset({
			mod = make_hooking_mod({
				["scripts/utilities/overheat"] = Overheat,
			}),
		})

		_extensions[unit] = {
			visual_loadout_system = {},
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

		assert.equals(0.41, Overheat.slot_percentage(unit, "slot_secondary", "venting"))
		assert.equals(1, original_calls)
	end)

	it("is idempotent when the Overheat hook_require callback fires twice", function()
		local unit = "bot_1"
		local configuration_calls = 0
		local Overheat = {
			slot_percentage = function()
				return 0.41
			end,
			configuration = function()
				configuration_calls = configuration_calls + 1
				return { venting = true }
			end,
		}

		local double_fire_mod = {
			hook_require = function(_, path, callback)
				if path == "scripts/utilities/overheat" then
					callback(Overheat)
					callback(Overheat)
				end
			end,
			hook = function() end,
			hook_safe = function() end,
			echo = function() end,
			warning = function() end,
		}

		reset({ mod = double_fire_mod })
		_extensions[unit] = { visual_loadout_system = {} }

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

		Overheat.slot_percentage(unit, "slot_secondary", "venting")

		assert.equals(1, configuration_calls)
	end)

	it("re-wraps the pristine Overheat.slot_percentage after a hot reload (#116)", function()
		local unit = "bot_1"
		local configuration_calls = 0
		local Overheat = {
			slot_percentage = function()
				return 0.41
			end,
			configuration = function()
				configuration_calls = configuration_calls + 1
				return { venting = true }
			end,
		}

		local wrappers = setmetatable({}, { __mode = "k" })
		local function wrap_engine_field(target, key, make_wrapper)
			local original = target[key]
			while wrappers[original] ~= nil do
				original = wrappers[original]
			end
			if original == nil then
				return nil
			end

			local wrapper = make_wrapper(original)
			if type(wrapper) == "function" then
				target[key] = wrapper
				wrappers[wrapper] = original
			end

			return original
		end

		-- Each hot reload re-executes weapon_action.lua; the previous load's
		-- wrapper is still installed because DMF never restores directly
		-- replaced fields. The new load must take over (fresh deps) without
		-- stacking another Overheat layer on top of the old wrapper.
		local function load_and_install()
			local Reloaded = dofile("scripts/mods/BetterBots/weapon_action.lua")
			Reloaded.init({
				mod = make_hooking_mod({ ["scripts/utilities/overheat"] = Overheat }),
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 12
				end,
				wrap_engine_field = wrap_engine_field,
				weapon_action_logging = WeaponActionLogging,
				weapon_action_shoot = WeaponActionShoot,
				weapon_action_voidblast = WeaponActionVoidblast,
			})
			Reloaded.register_hooks({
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
		end

		load_and_install()
		local first_wrapper = Overheat.slot_percentage
		load_and_install()

		_extensions[unit] = { visual_loadout_system = {} }
		Overheat.slot_percentage(unit, "slot_secondary", "venting")

		assert.are_not.equals(first_wrapper, Overheat.slot_percentage)
		assert.equals(1, configuration_calls)
	end)

	it("blocks non-vent warp actions at critical peril", function()
		local forwarded_calls = 0
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function()
				forwarded_calls = forwarded_calls + 1
				return 1
			end,
		}
		local bot_unit = "bot_1"

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_tweak_templates = { warp_charge_template_name = "forcestaff_p2_m1_charge" },
				warp_charge = { current_percentage = 0.99 },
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

		local result = PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "shoot_pressed", nil)

		assert.is_nil(result)
		assert.equals(0, forwarded_calls)
		assert.is_truthy(find_debug_log("blocked shoot_pressed"))
	end)

	it("allows non-vent warp actions below the 99 percent peril guard", function()
		local forwarded_calls = 0
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function()
				forwarded_calls = forwarded_calls + 1
				return 1
			end,
		}
		local bot_unit = "bot_1"

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_tweak_templates = { warp_charge_template_name = "forcestaff_p2_m1_charge" },
				warp_charge = { current_percentage = 0.98 },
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

		local result = PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "shoot_pressed", nil)

		assert.equals(1, result)
		assert.equals(1, forwarded_calls)
		assert.is_falsy(find_debug_log("blocked shoot_pressed"))
	end)

	it("respects the configured warp peril threshold", function()
		local forwarded_calls = 0
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function()
				forwarded_calls = forwarded_calls + 1
				return 1
			end,
		}
		local bot_unit = "bot_1"

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
			warp_weapon_peril_threshold = function()
				return 0.98
			end,
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_tweak_templates = { warp_charge_template_name = "forcestaff_p2_m1_charge" },
				warp_charge = { current_percentage = 0.98 },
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

		local result = PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "shoot_pressed", nil)

		assert.is_nil(result)
		assert.equals(0, forwarded_calls)
		assert.is_truthy(find_debug_log("blocked shoot_pressed"))
	end)

	it("lets peril-free force sword melee inputs through at critical peril", function()
		local forwarded = {}
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function(_self, _id, action_input)
				forwarded[#forwarded + 1] = action_input
				return 1
			end,
		}
		local bot_unit = "bot_3"

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
		})

		-- forcesword_p1_m2 (psyker_dome) carries warp_charge_template = "forcesword_p1_m1"
		-- (forcesword_p1_m2.lua:1418). Block and sweeps have no charge template, so only
		-- special_action (action_activate_special, forcesword_p1_m2.lua:1359-1372) pays peril.
		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_tweak_templates = { warp_charge_template_name = "forcesword_p1_m1" },
				warp_charge = { current_percentage = 1 },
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

		local queue = function(action_input)
			return PlayerUnitActionInputExtension.bot_queue_action_input({
				_betterbots_player_unit = bot_unit,
			}, "weapon_action", action_input, nil)
		end

		for _, action_input in ipairs({ "block", "block_release", "start_attack", "light_attack", "heavy_attack" }) do
			assert.equals(1, queue(action_input), action_input)
		end
		assert.is_nil(queue("special_action"))

		assert.same({ "block", "block_release", "start_attack", "light_attack", "heavy_attack" }, forwarded)
		local blocked = find_debug_log("blocked special_action")
		assert.is_truthy(blocked)
		assert.equals("peril_block:special_action:bot_3", blocked.key)
		assert.is_truthy(blocked.message:find("bot_3", 1, true))
	end)

	it("labels the reload-to-vent translation with the bot and its peril", function()
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function()
				return 1
			end,
		}
		local bot_unit = "bot_2"

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_tweak_templates = { warp_charge_template_name = "forcestaff_p3_m1" },
				warp_charge = { current_percentage = 0.875 },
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

		PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "reload", nil)

		local translated = find_debug_log("translated reload -> vent")
		assert.is_truthy(translated)
		assert.equals("vent_translate:bot_2", translated.key)
		assert.equals("translated reload -> vent (warp weapon, bot=bot_2, peril=88%)", translated.message)
	end)

	it("passes active blitz sequence inputs above a low warp peril threshold", function()
		local forwarded = {}
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function(_self, _id, action_input)
				forwarded[#forwarded + 1] = action_input
				return 1
			end,
		}
		local bot_unit = "bot_1"
		local sequence_active = true

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
			warp_weapon_peril_threshold = function()
				return 0.5
			end,
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_tweak_templates = { warp_charge_template_name = "psyker_smite" },
				warp_charge = { current_percentage = 0.7 },
			}),
		}

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return false
			end,
			should_block_wield_input = function()
				if sequence_active then
					return true, "psyker_smite"
				end
				return false
			end,
			should_block_weapon_action_input = function(_unit, action_input)
				if sequence_active and action_input ~= "charge_power_sticky" then
					return true, "psyker_smite", "wait_aim"
				end
				return false
			end,
			observe_queued_weapon_action = function() end,
		})

		local result = PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "charge_power_sticky", nil)

		assert.equals(1, result)
		assert.same({ "charge_power_sticky" }, forwarded)
		assert.is_truthy(find_debug_log("passed sequence input charge_power_sticky above peril threshold"))
		assert.is_falsy(find_debug_log("blocked charge_power_sticky"))

		sequence_active = false
		result = PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "charge_power_sticky", nil)

		assert.is_nil(result)
		assert.same({ "charge_power_sticky" }, forwarded)
		assert.is_truthy(find_debug_log("blocked charge_power_sticky"))
	end)
end)

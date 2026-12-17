local H = require("tests.weapon_action_helper")
local S = H.state
local test_helper = H.test_helper
local _extensions = H._extensions
local WeaponAction = H.WeaponAction
local restore_globals_after_each = H.restore_globals_after_each
local reset = H.reset
local make_hooking_mod = H.make_hooking_mod
local make_duplicate_detecting_hooking_mod = H.make_duplicate_detecting_hooking_mod
local make_classname_duplicate_detecting_hooking_mod = H.make_classname_duplicate_detecting_hooking_mod
local make_dmf_like_hooking_mod = H.make_dmf_like_hooking_mod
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

	it("reports ADS confirmation through debug_log, not screen echo", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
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

		BtBotShootAction._start_aiming({}, 12, { ranged_gestalt = "burst" })

		assert.equals(0, #S.echoes, "ADS confirmation must not echo to screen")
		assert.is_truthy(find_debug_log("ADS confirmed"))
	end)

	it("restores fire_action_input when vanilla _may_fire raises mid-swap", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				error("vanilla may_fire exploded")
			end,
		}
		local scratchpad = {
			aiming_shot = true,
			fire_action_input = "shoot_pressed",
			aim_fire_action_input = "shoot_charged",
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

		local ok = pcall(BtBotShootAction._may_fire, {}, "bot_1", scratchpad, 100, 12)

		assert.is_false(ok, "error must still propagate")
		assert.equals("shoot_pressed", scratchpad.fire_action_input, "swap must be restored on error")
	end)

	it("logs a plasma _may_fire block reason when shoot selection never queues a shot", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return false
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
			},
			fire_action_input = "shoot_charge",
			aim_fire_action_input = "shoot_charge",
			obstructed = true,
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})
		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_action = { template_name = "plasmagun_p1_m1" },
			}),
		}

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

		assert.is_false(BtBotShootAction._may_fire({}, bot_unit, scratchpad, 100, 12))

		rawset(_G, "require", saved_require)

		assert.is_truthy(find_debug_log("plasma _may_fire blocked (reason=obstructed"))
	end)

	it("does not reinstall bt_bot_shoot_action hooks when hook_require callback runs twice", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}

		reset({
			mod = make_duplicate_detecting_hooking_mod({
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

	it("does not reinstall bt_bot_shoot_action hooks when hook_require resolves a fresh class table", function()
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
					BtBotShootActionB,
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

		rawset(_G, "require", saved_require)
	end)

	it("does not compete with weakspot aim for the same BtBotShootAction.enter hook slot", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_set_new_aim_target = function() end,
			_aim_position = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}
		local WeakspotAim = dofile("scripts/mods/BetterBots/weakspot_aim.lua")
		local mod = make_dmf_like_hooking_mod({
			["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
		})

		reset({
			mod = mod,
		})
		WeakspotAim.init({
			mod = mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			is_enabled = function()
				return true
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
			install_weakspot_aim = WeakspotAim.install_on_shoot_action,
		})

		rawset(_G, "require", saved_require)
	end)

	it("stores the shooter unit on the scratchpad in the BtBotShootAction.enter post-hook", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}
		local scratchpad = {}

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

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)

		rawset(_G, "require", saved_require)

		assert.equals("bot_1", scratchpad.__bb_weakspot_self_unit)
	end)
end)

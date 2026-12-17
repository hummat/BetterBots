local H = require("tests.weapon_action_helper")
local test_helper = H.test_helper
local _extensions = H._extensions
local WeaponAction = H.WeaponAction
local restore_globals_after_each = H.restore_globals_after_each
local reset = H.reset
local make_hooking_mod = H.make_hooking_mod
local find_debug_log = H.find_debug_log
local find_echo = H.find_echo

setup(H.install_globals)
teardown(H.restore_globals)

describe("weapon_action", function()
	before_each(function()
		reset()
	end)

	after_each(function()
		restore_globals_after_each()
	end)

	it("suppresses stale aim inputs when the live weapon no longer supports aiming", function()
		local saved_require = require
		local queued_calls = {}
		local BtBotShootAction = {
			enter = function() end,
			_should_aim = function()
				return true
			end,
			_start_aiming = function(_self, t, scratchpad)
				if not scratchpad.aiming_shot then
					scratchpad.aiming_shot = true
					scratchpad.aim_done_t = t + 0.2
					scratchpad.action_input_extension:bot_queue_action_input(
						"weapon_action",
						scratchpad.aim_action_input,
						nil
					)
				end
			end,
			_stop_aiming = function(_self, scratchpad)
				if scratchpad.aiming_shot then
					scratchpad.aiming_shot = false
					scratchpad.aim_done_t = 0
					scratchpad.action_input_extension:bot_queue_action_input(
						"weapon_action",
						scratchpad.unaim_action_input,
						nil
					)
				end
			end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			ranged_gestalt = "killshot",
			aim_action_input = "zoom",
			unaim_action_input = "zoom_release",
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
				_action_input_parsers = {
					weapon_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							chainaxe_p1_m2 = {
								start_attack = true,
								light_attack = true,
							},
						},
					},
				},
				bot_queue_action_input = function(_, id, action_input, raw_input)
					queued_calls[#queued_calls + 1] = {
						id = id,
						action_input = action_input,
						raw_input = raw_input,
					}
				end,
			},
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_action = { template_name = "chainaxe_p1_m2" },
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

		assert.is_false(BtBotShootAction._should_aim({}, 0, scratchpad, { gestalt_behaviors = {} }))

		BtBotShootAction._start_aiming({}, 0, scratchpad)
		scratchpad.aiming_shot = true
		scratchpad.aim_done_t = 1
		BtBotShootAction._stop_aiming({}, scratchpad)

		rawset(_G, "require", saved_require)

		assert.equals(0, #queued_calls)
		assert.is_false(scratchpad.aiming_shot)
		assert.equals(0, scratchpad.aim_done_t)
		assert.is_nil(find_echo("bot ADS confirmed"))
	end)

	it("does not queue plasma vent when stale ADS cleanup leaves no aim input", function()
		local saved_require = require
		local queued_calls = {}
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_stop_aiming = function(_self, scratchpad)
				if scratchpad.aiming_shot then
					scratchpad.aiming_shot = false
					scratchpad.aim_done_t = 0
					scratchpad.action_input_extension:bot_queue_action_input(
						"weapon_action",
						scratchpad.unaim_action_input,
						nil
					)
				end
			end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			aim_action_input = nil,
			unaim_action_input = "vent",
			aiming_shot = true,
			aim_done_t = 1,
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
				_action_input_parsers = {
					weapon_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							plasmagun_p1_m1 = {
								shoot_charge = true,
								vent = true,
							},
						},
					},
				},
				bot_queue_action_input = function(_, id, action_input, raw_input)
					queued_calls[#queued_calls + 1] = {
						id = id,
						action_input = action_input,
						raw_input = raw_input,
					}
				end,
			},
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

		BtBotShootAction._stop_aiming({}, scratchpad)

		rawset(_G, "require", saved_require)

		assert.equals(0, #queued_calls)
		assert.is_false(scratchpad.aiming_shot)
		assert.equals(0, scratchpad.aim_done_t)
		local log = find_debug_log("suppressed stale shoot unaim input vent for plasmagun_p1_m1")
		assert.is_truthy(log)
		assert.equals("stale_shoot_action:unaim:plasmagun_p1_m1:bot_1", log.key)
	end)

	it("preserves valid ADS unaim inputs for live aim-capable weapons", function()
		local saved_require = require
		local queued_calls = {}
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_stop_aiming = function(_self, scratchpad)
				if scratchpad.aiming_shot then
					scratchpad.aiming_shot = false
					scratchpad.aim_done_t = 0
					scratchpad.action_input_extension:bot_queue_action_input(
						"weapon_action",
						scratchpad.unaim_action_input,
						nil
					)
				end
			end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			aim_action_input = "zoom",
			unaim_action_input = "zoom_release",
			aiming_shot = true,
			aim_done_t = 1,
			action_input_extension = {
				_betterbots_player_unit = bot_unit,
				_action_input_parsers = {
					weapon_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							autogun_ads_test = {
								zoom = true,
								zoom_release = true,
								shoot = true,
							},
						},
					},
				},
				bot_queue_action_input = function(_, id, action_input, raw_input)
					queued_calls[#queued_calls + 1] = {
						id = id,
						action_input = action_input,
						raw_input = raw_input,
					}
				end,
			},
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				weapon_action = { template_name = "autogun_ads_test" },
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

		BtBotShootAction._stop_aiming({}, scratchpad)

		rawset(_G, "require", saved_require)

		assert.equals(1, #queued_calls)
		assert.equals("weapon_action", queued_calls[1].id)
		assert.equals("zoom_release", queued_calls[1].action_input)
		assert.is_false(scratchpad.aiming_shot)
		assert.equals(0, scratchpad.aim_done_t)
		assert.is_nil(find_debug_log("suppressed stale shoot unaim input zoom_release for autogun_ads_test"))
	end)

	it("redirects wield_slot to slot_combat_ability while lock is active", function()
		local wielded_slot
		local PlayerUnitVisualLoadout = {
			wield_slot = function(slot_to_wield)
				wielded_slot = slot_to_wield
				return slot_to_wield
			end,
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout"] = PlayerUnitVisualLoadout,
			}),
		})

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return true, "zealot_relic", "sequence", "slot_combat_ability"
			end,
			should_block_wield_input = function()
				return false
			end,
			should_block_weapon_action_input = function()
				return false
			end,
			observe_queued_weapon_action = function() end,
		})

		PlayerUnitVisualLoadout.wield_slot("slot_secondary", "bot_1", 0, false)

		assert.equals("slot_combat_ability", wielded_slot)
	end)

	it("allows forced slot_unarmed while a weapon switch lock is active", function()
		local wielded_slot
		local PlayerUnitVisualLoadout = {
			wield_slot = function(slot_to_wield)
				wielded_slot = slot_to_wield
				return slot_to_wield
			end,
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout"] = PlayerUnitVisualLoadout,
			}),
		})

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return true, "ogryn_grenade_friend_rock", "sequence", "slot_grenade_ability"
			end,
			should_block_wield_input = function()
				return false
			end,
			should_block_weapon_action_input = function()
				return false
			end,
			observe_queued_weapon_action = function() end,
		})

		PlayerUnitVisualLoadout.wield_slot("slot_unarmed", "bot_1", 0, false)

		assert.equals("slot_unarmed", wielded_slot)
	end)

	it("does not redirect wield_slot when the feature is disabled", function()
		local wielded_slot
		local PlayerUnitVisualLoadout = {
			wield_slot = function(slot_to_wield)
				wielded_slot = slot_to_wield
				return slot_to_wield
			end,
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout"] = PlayerUnitVisualLoadout,
			}),
			is_enabled = function()
				return false
			end,
		})

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return true, "zealot_relic", "sequence", "slot_combat_ability"
			end,
			should_block_wield_input = function()
				return false
			end,
			should_block_weapon_action_input = function()
				return false
			end,
			observe_queued_weapon_action = function() end,
		})

		PlayerUnitVisualLoadout.wield_slot("slot_secondary", "bot_1", 0, false)

		assert.equals("slot_secondary", wielded_slot, "disabled feature must not redirect wields")
	end)
end)

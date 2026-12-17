local H = require("tests.weapon_action_helper")
local S = H.state
local test_helper = H.test_helper
local _extensions = H._extensions
local _blackboards = H._blackboards
local WeaponAction = H.WeaponAction
local restore_globals_after_each = H.restore_globals_after_each
local reset = H.reset
local make_hooking_mod = H.make_hooking_mod
local find_debug_log = H.find_debug_log
local count_debug_logs = H.count_debug_logs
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

	it("detects normal ranged fire in the old ammo dead zone", function()
		local unit = "bot_1"
		local target = "poxwalker_1"

		_extensions[unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "bolter_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
		}
		_extensions[target] = {
			unit_data_system = test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker", tags = {} }),
		}
		_blackboards[unit] = {
			perception = {
				target_enemy = target,
			},
		}

		local info = WeaponAction.dead_zone_ranged_fire_context(unit, "shoot_pressed")

		assert.is_not_nil(info)
		assert.equals(0.35, info.ammo_pct)
		assert.equals("chaos_poxwalker", info.target_breed_name)
		assert.equals("bolter_p1_m1", info.weapon_template_name)
	end)

	it("ignores elite/special priority targets for dead-zone fire logging", function()
		local unit = "bot_1"
		local target = "gunner_1"

		_extensions[unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "bolter_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
		}
		_extensions[target] = {
			unit_data_system = test_helper.make_minion_unit_data_extension({
				name = "renegade_gunner",
				tags = { elite = true },
			}),
		}
		_blackboards[unit] = {
			perception = {
				target_enemy = target,
			},
		}

		assert.is_nil(WeaponAction.dead_zone_ranged_fire_context(unit, "shoot_pressed"))
	end)

	it("logs dead-zone ranged fire confirmations with target context", function()
		local unit = "bot_1"
		local target = "poxwalker_1"

		_extensions[unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "bolter_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
		}
		_extensions[target] = {
			unit_data_system = test_helper.make_minion_unit_data_extension({ name = "chaos_poxwalker", tags = {} }),
		}
		_blackboards[unit] = {
			perception = {
				target_enemy = target,
			},
		}

		local logged = WeaponAction.log_dead_zone_ranged_fire(unit, "shoot_pressed")

		assert.is_true(logged)
		assert.is_truthy(find_debug_log("ranged dead-zone override kept normal shot"))
	end)

	it("normalizes braced stream scratchpads to use brace release", function()
		local weapon_template = {
			action_inputs = {
				brace_pressed = { input_sequence = { { input = "action_two_hold", value = true } } },
				brace_release = { input_sequence = { { input = "action_two_hold", value = false } } },
				shoot_braced = { input_sequence = { { input = "action_one_hold", value = true } } },
			},
			actions = {
				action_brace = {
					start_input = "brace_pressed",
					allowed_chain_actions = {
						shoot_braced = { action_name = "action_shoot_braced" },
						brace_release = { action_name = "action_unbrace" },
					},
				},
				action_unbrace = { start_input = "brace_release", kind = "unaim" },
				action_shoot_braced = { start_input = "shoot_braced" },
			},
		}
		local scratchpad = {
			aim_fire_action_input = "shoot_braced",
			aim_fire_action_name = "action_shoot_braced",
			aim_action_input = "zoom",
			aim_action_name = "action_zoom",
			unaim_action_input = "unzoom",
			unaim_action_name = "action_unzoom",
		}

		local changed = WeaponAction._normalize_bt_shoot_scratchpad(weapon_template, scratchpad)

		assert.is_true(changed)
		assert.equals("brace_pressed", scratchpad.aim_action_input)
		assert.equals("action_brace", scratchpad.aim_action_name)
		assert.equals("brace_release", scratchpad.unaim_action_input)
		assert.equals("action_unbrace", scratchpad.unaim_action_name)
	end)

	it("clears stale zoom inputs when the current weapon has no aim chain", function()
		local weapon_template = {
			action_inputs = {
				shoot_pressed = { input_sequence = { { input = "action_one_pressed", value = true } } },
			},
			actions = {
				action_shoot = { start_input = "shoot_pressed" },
			},
		}
		local scratchpad = {
			aim_fire_action_input = "shoot_pressed",
			aim_action_input = "zoom",
			aim_action_name = "action_zoom",
			unaim_action_input = "unzoom",
			unaim_action_name = "action_unzoom",
		}

		local changed = WeaponAction._normalize_bt_shoot_scratchpad(weapon_template, scratchpad)

		assert.is_true(changed)
		assert.is_nil(scratchpad.aim_action_input)
		assert.is_nil(scratchpad.aim_action_name)
		assert.is_nil(scratchpad.unaim_action_input)
		assert.is_nil(scratchpad.unaim_action_name)
	end)

	it("normalizes plasma scratchpads away from vanilla shoot defaults", function()
		local weapon_template = {
			action_inputs = {
				shoot_charge = { input_sequence = { { input = "action_one_pressed", value = true } } },
				vent = { input_sequence = { { input = "weapon_extra_hold", value = true } } },
			},
			actions = {
				action_charge_direct = { start_input = "shoot_charge" },
			},
		}
		local scratchpad = {
			fire_action_input = "shoot",
			aim_fire_action_input = "zoom_shoot",
			aim_action_input = "zoom",
			unaim_action_input = "vent",
		}

		local changed = WeaponAction._normalize_bt_shoot_scratchpad(weapon_template, scratchpad)

		assert.is_true(changed)
		assert.equals("shoot_charge", scratchpad.fire_action_input)
		assert.equals("shoot_charge", scratchpad.aim_fire_action_input)
		assert.is_nil(scratchpad.aim_action_input)
		assert.is_nil(scratchpad.unaim_action_input)
	end)

	it("logs stream action confirmations for flamer and purgatus queue inputs", function()
		local logged_flamer = WeaponAction.log_stream_action(3, "flamer_p1_m1", "shoot_braced")
		local logged_purgatus = WeaponAction.log_stream_action(3, "forcestaff_p2_m1", "trigger_charge_flame")

		assert.is_true(logged_flamer)
		assert.is_true(logged_purgatus)
		assert.is_truthy(find_debug_log("stream action queued for flamer_p1_m1 via shoot_braced"))
		assert.is_truthy(find_debug_log("stream action queued for forcestaff_p2_m1 via trigger_charge_flame"))
	end)

	it("drops blocked foreign weapon actions before forwarding them", function()
		local forwarded_calls = 0
		local observed_action_input
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function()
				forwarded_calls = forwarded_calls + 1
				return 1
			end,
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
		})

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return false
			end,
			should_block_wield_input = function()
				return false
			end,
			should_block_weapon_action_input = function(_unit, action_input)
				if action_input == "charge_release" then
					return true, "psyker_smite", "wait_followup"
				end
				return false
			end,
			observe_queued_weapon_action = function(_unit, action_input)
				observed_action_input = action_input
			end,
		})

		local result = PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = "bot_1",
		}, "weapon_action", "charge_release", nil)

		assert.is_nil(result)
		assert.equals(0, forwarded_calls)
		assert.is_nil(observed_action_input)
		local log = find_debug_log("blocked foreign weapon action charge_release while keeping psyker_smite")
		assert.is_truthy(log)
		assert.equals("lock_weapon_action:psyker_smite:charge_release:bot_1", log.key)
	end)

	it("drops unsupported queued zoom inputs for the current template", function()
		local forwarded_calls = 0
		local observed_action_input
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
				weapon_action = { template_name = "plasmagun_p1_m1" },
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
			observe_queued_weapon_action = function(_unit, action_input)
				observed_action_input = action_input
			end,
		})

		local result = PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
			_action_input_parsers = {
				weapon_action = {
					_ACTION_INPUT_SEQUENCE_CONFIGS = {
						plasmagun_p1_m1 = {
							brace_pressed = true,
							shoot_charge = true,
						},
					},
				},
			},
		}, "weapon_action", "zoom", nil)

		assert.is_nil(result)
		assert.equals(0, forwarded_calls)
		assert.is_nil(observed_action_input)
		assert.is_truthy(find_debug_log("dropped unsupported queued weapon action zoom"))
	end)

	local function queue_reload_for(template_name, sequence_configs)
		local forwarded = {}
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function(_self, _id, action_input)
				forwarded[#forwarded + 1] = action_input
				return 7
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
				weapon_action = { template_name = template_name },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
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
			_action_input_parsers = {
				weapon_action = {
					_ACTION_INPUT_SEQUENCE_CONFIGS = {
						[template_name] = sequence_configs,
					},
				},
			},
		}, "weapon_action", "reload", nil)

		return result, forwarded
	end

	it("translates the vanilla reload request to reload_pressed for the Arbites shotpistol", function()
		-- shotpistol_shield_p1_m1 defines reload_pressed but no reload input, so the
		-- vanilla BtBotReloadAction request is dropped by the parser every frame.
		local result, forwarded = queue_reload_for("shotpistol_shield_p1_m1", {
			reload_pressed = true,
			block_reload_pressed = true,
			shoot_pressed = true,
		})

		assert.equals(7, result)
		assert.same({ "reload_pressed" }, forwarded)
		local log = find_debug_log("translated reload -> reload_pressed")
		assert.is_truthy(log)
		assert.equals("reload_translate:shotpistol_shield_p1_m1:bot_1", log.key)
	end)

	it("keeps the reload request for templates that define reload", function()
		local _, forwarded = queue_reload_for("autogun_p1_m1", {
			reload = true,
			shoot = true,
		})

		assert.same({ "reload" }, forwarded)
		assert.is_falsy(find_debug_log("translated reload -> reload_pressed"))
	end)

	it("labels blocked weapon switches with the bot unit", function()
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function()
				return 1
			end,
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
		})

		WeaponAction.register_hooks({
			should_lock_weapon_switch = function()
				return true, "zealot_relic", "sequence"
			end,
			should_block_wield_input = function()
				return true, "zealot_relic"
			end,
			should_block_weapon_action_input = function()
				return false
			end,
			observe_queued_weapon_action = function() end,
		})

		local result = PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = "bot_2",
		}, "weapon_action", "wield", "wield_1")

		assert.is_nil(result)
		local log = find_debug_log("blocked weapon switch while keeping zealot_relic")
		assert.is_truthy(log)
		assert.equals("lock_wield:zealot_relic:bot_2", log.key)
	end)

	it("logs weakspot aim selections when the head/spine table is active", function()
		local unit = "bot_1"
		local weapon_template = {
			attack_meta_data = {
				aim_at_node = { "j_head", "j_spine" },
			},
		}
		local scratchpad = {
			aim_at_node = "j_head",
		}

		_extensions[unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "lasgun_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
		}

		local logged = WeaponAction.log_weakspot_aim_selection(unit, weapon_template, scratchpad)

		assert.is_true(logged)
		assert.is_truthy(find_debug_log("weakspot aim selected j_head (weapon=lasgun_p1_m1, bot=3)"))
	end)

	it("does not log weakspot aim selections when weakspot aim is disabled", function()
		local unit = "bot_1"
		local weapon_template = {
			attack_meta_data = {
				aim_at_node = { "j_head", "j_spine" },
			},
		}
		local scratchpad = {
			aim_at_node = "j_head",
		}

		reset({
			is_weakspot_aim_enabled = function()
				return false
			end,
		})

		_extensions[unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "lasgun_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
		}

		local logged = WeaponAction.log_weakspot_aim_selection(unit, weapon_template, scratchpad)

		assert.is_false(logged)
		assert.is_falsy(find_debug_log("weakspot aim selected j_head (weapon=lasgun_p1_m1, bot=3)"))
	end)

	it("warns once when the ammo utility require keeps failing", function()
		local saved_require = require
		local unit = "bot_1"

		reset({
			no_ammo = true,
		})

		_extensions[unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "bolter_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
		}

		rawset(_G, "require", function(path)
			if path == "scripts/utilities/ammo" then
				error("boom")
			end

			return saved_require(path)
		end)

		WeaponAction.dead_zone_ranged_fire_context(unit, "shoot_pressed")
		WeaponAction.dead_zone_ranged_fire_context(unit, "shoot_pressed")

		rawset(_G, "require", saved_require)

		assert.equals(1, #S.warnings)
		assert.is_truthy(find_warning("ammo utility unavailable"))
	end)

	it("forwards queued stream actions to the observer hook", function()
		local observed_unit, observed_action_input
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function(_self, _id, _action_input, _raw_input)
				return 0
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
				weapon_action = { template_name = "flamer_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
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
			observe_queued_weapon_action = function(unit, action_input)
				observed_unit = unit
				observed_action_input = action_input
			end,
		})

		PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "shoot_braced", nil)

		assert.equals(bot_unit, observed_unit)
		assert.equals("shoot_braced", observed_action_input)
		assert.is_truthy(find_debug_log("stream action queued for flamer_p1_m1 via shoot_braced"))
	end)

	it("logs queued weapon action target context and refreshes per target", function()
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function()
				return 0
			end,
		}
		local bot_unit = "bot_1"
		local first_target = "gunner_1"
		local second_target = "shotgunner_1"

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "bolter_p1_m2" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
		}
		_extensions[first_target] = {
			unit_data_system = test_helper.make_minion_unit_data_extension({
				name = "renegade_gunner",
				tags = { special = true },
			}),
		}
		_extensions[second_target] = {
			unit_data_system = test_helper.make_minion_unit_data_extension({
				name = "renegade_shocktrooper",
				tags = { minion = true },
			}),
		}
		_blackboards[bot_unit] = {
			perception = {
				target_enemy = first_target,
			},
		}
		rawset(_G, "HEALTH_ALIVE", {
			[first_target] = true,
			[second_target] = false,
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
		})

		PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "shoot_pressed", nil)
		_blackboards[bot_unit].perception.target_enemy = second_target
		PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "shoot_pressed", nil)

		assert.is_truthy(find_debug_log("target=gunner_1 target_alive=alive target_breed=renegade_gunner"))
		assert.is_truthy(find_debug_log("target=shotgunner_1 target_alive=dead target_breed=renegade_shocktrooper"))
		assert.equals(2, count_debug_logs("bot weapon: bot=3"))
	end)

	it("applies weapon_action rewrites before forwarding queued inputs", function()
		local forwarded_id, forwarded_action_input, forwarded_raw_input
		local observed_action_input, observed_original_action_input
		local PlayerUnitActionInputExtension = {
			extensions_ready = function() end,
			bot_queue_action_input = function(_self, id, action_input, raw_input)
				forwarded_id = id
				forwarded_action_input = action_input
				forwarded_raw_input = raw_input
				return 0
			end,
		}
		local bot_unit = "bot_1"

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/action_input/player_unit_action_input_extension"] = PlayerUnitActionInputExtension,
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
			rewrite_weapon_action_input = function(unit, action_input, raw_input)
				assert.equals(bot_unit, unit)
				assert.equals("shoot_pressed", action_input)
				assert.equals("keep", raw_input)
				return "special_action", raw_input
			end,
			observe_queued_weapon_action = function(_unit, action_input, original_action_input)
				observed_action_input = action_input
				observed_original_action_input = original_action_input
			end,
		})

		PlayerUnitActionInputExtension.bot_queue_action_input({
			_betterbots_player_unit = bot_unit,
		}, "weapon_action", "shoot_pressed", "keep")

		assert.equals("weapon_action", forwarded_id)
		assert.equals("special_action", forwarded_action_input)
		assert.equals("keep", forwarded_raw_input)
		assert.equals("special_action", observed_action_input)
		assert.equals("shoot_pressed", observed_original_action_input)
	end)

	it("logs when shoot scratchpad normalization is skipped because bot extensions are missing", function()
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

		BtBotShootAction.enter({}, "bot_1", nil, nil, {})

		rawset(_G, "require", saved_require)

		assert.is_truthy(find_debug_log("shoot scratchpad normalization skipped"))
	end)
end)

local H = require("tests.weapon_action_helper")
local test_helper = H.test_helper
local _extensions = H._extensions
local WeaponActionShoot = H.WeaponActionShoot
local WeaponAction = H.WeaponAction
local restore_globals_after_each = H.restore_globals_after_each
local reset = H.reset
local make_hooking_mod = H.make_hooking_mod
local find_debug_log = H.find_debug_log
local count_debug_logs = H.count_debug_logs

setup(H.install_globals)
teardown(H.restore_globals)

describe("weapon_action", function()
	before_each(function()
		reset()
	end)

	after_each(function()
		restore_globals_after_each()
	end)

	-- #41 enemy-aware ADS and burst cadence, driven by the real family policy.
	local RangedMetaDataForAds = dofile("scripts/mods/BetterBots/ranged_meta_data.lua")
	-- Normalization keeps the scratchpad aim inputs only when the template defines them.
	local ZOOM_INPUTS = { zoom = {}, unzoom = {} }
	local LASGUN_P1 = {
		name = "lasgun_p1_m1",
		keywords = { "ranged", "lasgun", "p1", "lasweapon" },
		actions = {},
		action_inputs = ZOOM_INPUTS,
	}
	local AUTOGUN_P1 = {
		name = "autogun_p1_m1",
		keywords = { "ranged", "autogun", "p1" },
		actions = {},
		action_inputs = ZOOM_INPUTS,
	}
	local POXWALKER = { name = "chaos_poxwalker", tags = { horde = true, minion = true } }
	local GUNNER = { name = "renegade_gunner", tags = { elite = true, minion = true } }

	local function install_shoot_action_for(weapon_template, opts)
		opts = opts or {}
		local saved_require = require
		local calls = { start = 0, stop = 0 }
		local BtBotShootAction = {
			enter = function() end,
			_update_aim = function()
				return false, false
			end,
			_start_aiming = function(_self, _t, scratchpad)
				calls.start = calls.start + 1
				scratchpad.aiming_shot = true
			end,
			_stop_aiming = function(_self, scratchpad)
				calls.stop = calls.stop + 1
				scratchpad.aiming_shot = false
			end,
			_should_aim = function()
				return true
			end,
			_may_fire = function()
				return true
			end,
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
			ranged_ads_policy = RangedMetaDataForAds.ranged_ads_policy,
			is_ads_policy_enabled = opts.is_ads_policy_enabled,
			is_burst_fire_enabled = opts.is_burst_fire_enabled,
		})

		_extensions.bot_1 = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = weapon_template.name },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
			visual_loadout_system = {},
		}

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return weapon_template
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

		return BtBotShootAction, calls
	end

	local function make_ads_scratchpad(target_breed, distance)
		return {
			perception_component = {
				target_ally = nil,
				target_ally_needs_aid = false,
				target_ally_distance = 0,
				target_enemy_distance = distance,
			},
			ranged_gestalt = "killshot",
			target_unit = "enemy_1",
			target_breed = target_breed,
			aim_action_input = "zoom",
			unaim_action_input = "unzoom",
		}
	end

	local ADS_ACTION_DATA = { gestalt_behaviors = { killshot = { wants_aim = true } } }

	it("hip-fires a long gun at a nearby horde enemy and logs the reason", function()
		local BtBotShootAction = install_shoot_action_for(LASGUN_P1)
		local scratchpad = make_ads_scratchpad(POXWALKER, 5)

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)
		local should_aim = BtBotShootAction._should_aim({}, 0, scratchpad, ADS_ACTION_DATA)

		assert.is_false(should_aim)
		local log = find_debug_log("hipfire instead of ADS (reason=close_horde, family=lasgun_p1")
		assert.is_truthy(log)
		assert.equals("ads_hipfire:close_horde:bot_1", log.key)
	end)

	it("keeps ADS on a nearby elite with a long gun", function()
		local BtBotShootAction = install_shoot_action_for(LASGUN_P1)
		local scratchpad = make_ads_scratchpad(GUNNER, 5)

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)

		assert.is_true(BtBotShootAction._should_aim({}, 0, scratchpad, ADS_ACTION_DATA))
	end)

	it("keeps ADS on a horde enemy outside the long-gun hip-fire window", function()
		local BtBotShootAction = install_shoot_action_for(LASGUN_P1)
		local scratchpad = make_ads_scratchpad(POXWALKER, 10)

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)

		assert.is_true(BtBotShootAction._should_aim({}, 0, scratchpad, ADS_ACTION_DATA))
	end)

	it("keeps vanilla ADS when the weapon-aware ADS setting is off", function()
		local BtBotShootAction = install_shoot_action_for(LASGUN_P1, {
			is_ads_policy_enabled = function()
				return false
			end,
		})
		local scratchpad = make_ads_scratchpad(POXWALKER, 5)

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)

		assert.is_true(BtBotShootAction._should_aim({}, 0, scratchpad, ADS_ACTION_DATA))
	end)

	it("drops ADS when the locked horde target walks into hip-fire range", function()
		local BtBotShootAction, calls = install_shoot_action_for(LASGUN_P1)
		local scratchpad = make_ads_scratchpad(POXWALKER, 20)
		scratchpad.aiming_shot = true

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)
		BtBotShootAction._update_aim(BtBotShootAction, "bot_1", scratchpad, ADS_ACTION_DATA, 0.016, 1)
		assert.equals(0, calls.stop)

		scratchpad.perception_component.target_enemy_distance = 4
		BtBotShootAction._update_aim(BtBotShootAction, "bot_1", scratchpad, ADS_ACTION_DATA, 0.016, 1.2)
		assert.equals(0, calls.stop, "re-evaluation waits for its interval")

		BtBotShootAction._update_aim(BtBotShootAction, "bot_1", scratchpad, ADS_ACTION_DATA, 0.016, 1.6)
		assert.equals(1, calls.stop)
		assert.is_false(scratchpad.aiming_shot)
		local log = find_debug_log("ADS re-evaluated on the same target (now=hipfire")
		assert.is_truthy(log)
		assert.equals("ads_reevaluated:hipfire:bot_1", log.key)
	end)

	it("does not switch ADS while a shot is still queued", function()
		local BtBotShootAction, calls = install_shoot_action_for(LASGUN_P1)
		local scratchpad = make_ads_scratchpad(POXWALKER, 4)
		scratchpad.aiming_shot = true
		scratchpad.fire_input_request_id = 3

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)
		BtBotShootAction._update_aim(BtBotShootAction, "bot_1", scratchpad, ADS_ACTION_DATA, 0.016, 1)

		assert.equals(0, calls.stop)
		assert.is_true(scratchpad.aiming_shot)
	end)

	local function run_may_fire_sequence(BtBotShootAction, scratchpad, range_squared, times)
		local results = {}
		for i = 1, #times do
			results[i] = BtBotShootAction._may_fire({}, "bot_1", scratchpad, range_squared, times[i])
		end

		return results
	end

	it("pauses full-auto fire between bursts at range and resumes after the pause", function()
		local BtBotShootAction = install_shoot_action_for(AUTOGUN_P1)
		local scratchpad = make_ads_scratchpad(GUNNER, 20)

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)
		local results = run_may_fire_sequence(BtBotShootAction, scratchpad, 400, { 0, 0.3, 0.6, 0.9, 1.21 })

		assert.same({ true, true, false, false, true }, results)
		local log = find_debug_log("burst pause started (family=autogun_p1, target=renegade_gunner")
		assert.is_truthy(log)
		assert.equals("burst_pause:bot_1", log.key)
	end)

	it("pauses aimed full-auto fire between bursts at range", function()
		local BtBotShootAction = install_shoot_action_for(AUTOGUN_P1)
		local scratchpad = make_ads_scratchpad(GUNNER, 20)

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)
		-- Past the hip-fire window the bot aims, and _fire queues the aimed input
		-- (bt_bot_shoot_action.lua:620-623), so _may_fire runs through the #43 input swap.
		scratchpad.aiming_shot = true
		scratchpad.aim_done_t = 0
		scratchpad.fire_action_input = "shoot_pressed"
		scratchpad.aim_fire_action_input = "zoom_shoot"
		local results = run_may_fire_sequence(BtBotShootAction, scratchpad, 400, { 0, 0.3, 0.6, 0.9, 1.21 })

		assert.same({ true, true, false, false, true }, results, "aimed fire must burst like hip fire")
		assert.equals("shoot_pressed", scratchpad.fire_action_input, "the validation swap must be undone")
	end)

	it("keeps sustained fire inside the burst distance and on monsters", function()
		local BtBotShootAction = install_shoot_action_for(AUTOGUN_P1)
		local close_scratchpad = make_ads_scratchpad(GUNNER, 10)
		local monster_scratchpad =
			make_ads_scratchpad({ name = "chaos_beast_of_nurgle", tags = { monster = true } }, 20)

		BtBotShootAction.enter({}, "bot_1", nil, nil, close_scratchpad)
		BtBotShootAction.enter({}, "bot_1", nil, nil, monster_scratchpad)

		assert.same(
			{ true, true, true, true },
			run_may_fire_sequence(BtBotShootAction, close_scratchpad, 100, { 0, 0.3, 0.6, 0.9 })
		)
		assert.same(
			{ true, true, true, true },
			run_may_fire_sequence(BtBotShootAction, monster_scratchpad, 400, { 0, 0.3, 0.6, 0.9 })
		)
	end)

	it("keeps sustained fire at range when burst fire is turned off", function()
		local BtBotShootAction = install_shoot_action_for(AUTOGUN_P1, {
			is_burst_fire_enabled = function()
				return false
			end,
		})
		local scratchpad = make_ads_scratchpad(GUNNER, 20)

		BtBotShootAction.enter({}, "bot_1", nil, nil, scratchpad)

		assert.same(
			{ true, true, true, true },
			run_may_fire_sequence(BtBotShootAction, scratchpad, 400, { 0, 0.3, 0.6, 0.9 })
		)
	end)

	it("widens the hip-fire window while already hip-firing so ADS does not flicker", function()
		local policy = RangedMetaDataForAds.ranged_ads_policy(LASGUN_P1)

		assert.equals("close_horde", WeaponActionShoot.ads_hipfire_reason(policy, POXWALKER, 6.5 * 6.5, true))
		assert.is_nil(WeaponActionShoot.ads_hipfire_reason(policy, POXWALKER, 6.5 * 6.5, false))
		assert.is_nil(WeaponActionShoot.ads_hipfire_reason(policy, POXWALKER, 8 * 8, true))
	end)

	it("skips ADS for close-range hipfire families when the target is near", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_should_aim = function()
				return true
			end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			perception_component = {
				target_ally = nil,
				target_ally_needs_aid = false,
				target_ally_distance = 0,
				target_enemy_distance = 5,
			},
			ranged_gestalt = "killshot",
		}
		local action_data = {
			gestalt_behaviors = {
				killshot = { wants_aim = true },
			},
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "flamer_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
			visual_loadout_system = {},
		}

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return {
							name = "flamer_p1_m1",
							keywords = { "ranged", "flamer", "p1" },
							actions = {},
						}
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

		BtBotShootAction.enter({}, bot_unit, nil, nil, scratchpad)
		local should_aim = BtBotShootAction._should_aim({}, 0, scratchpad, action_data)

		rawset(_G, "require", saved_require)

		assert.is_false(should_aim)
	end)

	it("skips braced aim for close-range thumpers when the target is near", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_should_aim = function()
				return true
			end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			perception_component = {
				target_ally = nil,
				target_ally_needs_aid = false,
				target_ally_distance = 0,
				target_enemy_distance = 5,
			},
			ranged_gestalt = "killshot",
		}
		local action_data = {
			gestalt_behaviors = {
				killshot = { wants_aim = true },
			},
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
			ranged_ads_policy = function(weapon_template)
				local keywords = weapon_template and weapon_template.keywords or {}
				for i = 1, #keywords do
					if keywords[i] == "shotgun_grenade" then
						return {
							family = "shotgun_grenade",
							hipfire_distance_sq = 64,
						}
					end
				end

				return nil
			end,
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "ogryn_thumper_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
			visual_loadout_system = {},
		}

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return {
							name = "ogryn_thumper_p1_m1",
							keywords = { "ranged", "shotgun_grenade", "p1" },
							actions = {},
						}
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

		BtBotShootAction.enter({}, bot_unit, nil, nil, scratchpad)
		local should_aim = BtBotShootAction._should_aim({}, 0, scratchpad, action_data)

		rawset(_G, "require", saved_require)

		assert.is_false(should_aim)
	end)

	it("preserves ADS for close-range families once the target is outside the hipfire window", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_should_aim = function()
				return true
			end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			perception_component = {
				target_ally = nil,
				target_ally_needs_aid = false,
				target_ally_distance = 0,
				target_enemy_distance = 20,
			},
			ranged_gestalt = "killshot",
		}
		local action_data = {
			gestalt_behaviors = {
				killshot = { wants_aim = true },
			},
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "flamer_p1_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "none" },
			}),
			visual_loadout_system = {},
		}

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return {
							name = "flamer_p1_m1",
							keywords = { "ranged", "flamer", "p1" },
							actions = {},
						}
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

		BtBotShootAction.enter({}, bot_unit, nil, nil, scratchpad)
		local should_aim = BtBotShootAction._should_aim({}, 0, scratchpad, action_data)

		rawset(_G, "require", saved_require)

		assert.is_true(should_aim)
	end)

	it("preserves ADS for Purgatus inside the close-range hipfire window", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_should_aim = function()
				return true
			end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			perception_component = {
				target_ally = nil,
				target_ally_needs_aid = false,
				target_ally_distance = 0,
				target_enemy_distance = 5,
			},
			ranged_gestalt = "killshot",
		}
		local action_data = {
			gestalt_behaviors = {
				killshot = { wants_aim = true },
			},
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "forcestaff_p2_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "forcestaff_p2_m1_charge" },
			}),
			visual_loadout_system = {},
		}

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return {
							name = "forcestaff_p2_m1",
							keywords = { "ranged", "staff" },
							actions = {},
						}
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

		BtBotShootAction.enter({}, bot_unit, nil, nil, scratchpad)
		local should_aim = BtBotShootAction._should_aim({}, 0, scratchpad, action_data)

		rawset(_G, "require", saved_require)

		assert.is_true(should_aim)
	end)

	it("preserves ADS for forcestaff_p3_m1 inside the close-range ranged window", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_should_aim = function()
				return true
			end,
			_may_fire = function()
				return true
			end,
		}
		local bot_unit = "bot_1"
		local scratchpad = {
			perception_component = {
				target_ally = nil,
				target_ally_needs_aid = false,
				target_ally_distance = 0,
				target_enemy_distance = 5,
			},
			ranged_gestalt = "killshot",
		}
		local action_data = {
			gestalt_behaviors = {
				killshot = { wants_aim = true },
			},
		}

		reset({
			mod = make_hooking_mod({
				["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action"] = BtBotShootAction,
			}),
		})

		_extensions[bot_unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = { wielded_slot = "slot_secondary" },
				weapon_action = { template_name = "forcestaff_p3_m1" },
				weapon_tweak_templates = { warp_charge_template_name = "forcestaff_p3_m1_charge" },
			}),
			visual_loadout_system = {},
		}

		rawset(_G, "require", function(path)
			if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
				return {
					wielded_weapon_template = function()
						return {
							name = "forcestaff_p3_m1",
							keywords = { "ranged", "staff" },
							actions = {},
						}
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

		BtBotShootAction.enter({}, bot_unit, nil, nil, scratchpad)
		local should_aim = BtBotShootAction._should_aim({}, 0, scratchpad, action_data)

		rawset(_G, "require", saved_require)

		assert.is_true(should_aim)
	end)

	it("logs ADS confirmation on _start_aiming once per scratchpad", function()
		local saved_require = require
		local BtBotShootAction = {
			enter = function() end,
			_start_aiming = function() end,
			_may_fire = function()
				return true
			end,
		}
		local scratchpad = { ranged_gestalt = "killshot" }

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

		BtBotShootAction._start_aiming({}, 0, scratchpad)
		BtBotShootAction._start_aiming({}, 0, scratchpad)

		rawset(_G, "require", saved_require)

		assert.equals(1, count_debug_logs("bot ADS confirmed"))
	end)
end)

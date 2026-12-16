local test_helper = require("tests.test_helper")

local function load_module()
	local ok, module_or_err = pcall(dofile, "scripts/mods/BetterBots/pocketable_pickup.lua")
	return ok, module_or_err
end

describe("pocketable_pickup", function()
	local PocketablePickup
	local ok
	local debug_logs
	local queued_inputs
	local fixed_t
	local state_by_unit
	local build_context_result
	local unit
	local human_units
	local extension_map
	local inventory_component
	local carried_templates
	local visual_loadout_api
	local pickups
	local bot_health_pct
	local bot_corruption_pct
	local saved_script_unit
	local com_wheel
	local pocketables_enabled
	local broker_syringe_enabled
	local archetype
	local aim_calls
	local saved_globals
	local allied_units
	local spare_healing_enabled
	local mod_stub

	local function find_log(fragment)
		for i = 1, #debug_logs do
			if debug_logs[i].message:find(fragment, 1, true) then
				return debug_logs[i]
			end
		end

		return nil
	end

	local function init_module()
		ok, PocketablePickup = load_module()
		assert.is_true(ok, tostring(PocketablePickup))

		PocketablePickup.init({
			mod = mod_stub,
			unit_label = tostring,
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = {
					key = key,
					message = message,
				}
			end,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return fixed_t
			end,
			state_by_unit = state_by_unit,
			build_context = function()
				return build_context_result
			end,
			pickups = pickups,
			is_enabled = function()
				return pocketables_enabled
			end,
			is_broker_syringe_enabled = function()
				return broker_syringe_enabled
			end,
			human_units = function()
				return human_units
			end,
			script_unit_has_extension = function(target_unit, system_name)
				local exts = extension_map[target_unit]
				return exts and exts[system_name] or nil
			end,
			visual_loadout_api = visual_loadout_api,
			health_module = {
				current_health_percent = function(target_unit)
					if target_unit == unit then
						return bot_health_pct
					end

					return target_unit.health_pct
				end,
				permanent_damage_taken_percent = function(target_unit)
					if target_unit == unit then
						return bot_corruption_pct
					end

					return target_unit.corruption_pct or 0
				end,
			},
			ammo_module = {
				uses_ammo = function(target_unit)
					return target_unit.uses_ammo == true
				end,
				current_total_percentage = function(target_unit)
					return target_unit.ammo_pct
				end,
			},
			unit_get_data = function(target_unit, key)
				return target_unit and target_unit[key]
			end,
			com_wheel = com_wheel,
			allied_units = function()
				return allied_units
			end,
			is_spare_healing_enabled = function()
				return spare_healing_enabled
			end,
			ally_range = function()
				return 3
			end,
		})
	end

	before_each(function()
		saved_script_unit = rawget(_G, "ScriptUnit")
		saved_globals = {
			POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP"),
			Unit = rawget(_G, "Unit"),
			Quaternion = rawget(_G, "Quaternion"),
			Vector3 = rawget(_G, "Vector3"),
		}
		aim_calls = {}
		allied_units = nil
		spare_healing_enabled = false
		mod_stub = {}
		debug_logs = {}
		queued_inputs = {}
		fixed_t = 10
		state_by_unit = {}
		build_context_result = test_helper.make_context()
		unit = "bot_unit"
		human_units = {}
		pickups = {
			by_name = {
				ammo_cache_pocketable = {
					name = "ammo_cache_pocketable",
					inventory_slot_name = "slot_pocketable",
				},
				medical_crate_pocketable = {
					name = "medical_crate_pocketable",
					inventory_slot_name = "slot_pocketable",
				},
				syringe_power_boost_pocketable = {
					name = "syringe_power_boost_pocketable",
					inventory_slot_name = "slot_pocketable_small",
				},
				syringe_corruption_pocketable = {
					name = "syringe_corruption_pocketable",
					inventory_slot_name = "slot_pocketable_small",
				},
			},
		}
		bot_health_pct = 1
		bot_corruption_pct = 0
		com_wheel = nil
		pocketables_enabled = true
		broker_syringe_enabled = true
		archetype = "veteran"
		inventory_component = {
			wielded_slot = "slot_primary",
			slot_pocketable = "medical_item",
			slot_pocketable_small = "stim_item",
		}
		carried_templates = {
			slot_pocketable = {
				swap_pickup_name = "medical_crate_pocketable",
				give_pickup_name = "medical_crate_pocketable",
				action_inputs = {
					place = {},
				},
			},
			slot_pocketable_small = {
				swap_pickup_name = "syringe_power_boost_pocketable",
				give_pickup_name = "syringe_power_boost_pocketable",
				action_inputs = {
					use_self = {},
				},
			},
		}
		visual_loadout_api = {
			weapon_template_from_slot = function(_, slot_name)
				return carried_templates[slot_name]
			end,
		}
		extension_map = {
			[unit] = {
				action_input_system = test_helper.make_player_action_input_extension({
					bot_queue_action_input = function(_self, component, input_name, raw_input)
						-- Same guard as the bot_queue_action_input hook (weapon_action.lua).
						if
							component == "weapon_action"
							and input_name == "wield"
							and PocketablePickup.should_block_wield_input
							and PocketablePickup.should_block_wield_input(unit, raw_input)
						then
							return
						end
						queued_inputs[#queued_inputs + 1] = {
							component = component,
							input = input_name,
							raw_input = raw_input,
						}
					end,
				}),
				unit_data_system = test_helper.make_player_unit_data_extension({
					inventory = inventory_component,
				}, {
					archetype_name = function()
						return archetype
					end,
				}),
				visual_loadout_system = {},
				input_system = test_helper.make_player_input_extension({
					bot_unit_input = test_helper.make_bot_unit_input({
						set_aiming = function(_self, aiming, soft, use_rotation)
							aim_calls[#aim_calls + 1] = { "set_aiming", aiming, soft, use_rotation }
						end,
						set_aim_position = function(_self, position)
							aim_calls[#aim_calls + 1] = { "set_aim_position", position }
						end,
					}),
				}),
			},
		}
		-- Engine globals: POSITION_LOOKUP, Unit.local_rotation, Quaternion.forward and
		-- the Vector3(x, y, z) constructor (bot_unit_input.lua:159, :211, :406;
		-- aim_placement.lua:60). The forward is off-axis so a swapped x/y shows.
		_G.POSITION_LOOKUP = { [unit] = { x = 10, y = 20, z = 3 } }
		_G.Unit = {
			local_rotation = function(target_unit, index)
				assert(target_unit == unit and index == 1)
				return "bot_root_rotation"
			end,
		}
		_G.Quaternion = {
			forward = function(rotation)
				assert(rotation == "bot_root_rotation")
				return { x = 0.5, y = -1, z = 0 }
			end,
		}
		_G.Vector3 = function(x, y, z)
			return { x = x, y = y, z = z }
		end
		_G.ScriptUnit = test_helper.make_script_unit_mock(extension_map)
	end)

	after_each(function()
		_G.ScriptUnit = saved_script_unit
		for name, value in pairs(saved_globals) do
			rawset(_G, name, value)
		end
	end)

	it("loads", function()
		ok, PocketablePickup = load_module()
		assert.is_true(ok, tostring(PocketablePickup))
	end)

	it("patches supported pocketable pickup metadata into mule slots", function()
		init_module()

		PocketablePickup.patch_pickups()

		assert.is_true(pickups.by_name.ammo_cache_pocketable.bots_mule_pickup)
		assert.equals("slot_pocketable", pickups.by_name.ammo_cache_pocketable.slot_name)
		assert.is_true(pickups.by_name.medical_crate_pocketable.bots_mule_pickup)
		assert.is_true(pickups.by_name.syringe_corruption_pocketable.bots_mule_pickup)
		assert.equals("slot_pocketable_small", pickups.by_name.syringe_power_boost_pocketable.slot_name)
	end)

	it("leaves supported pocketables for humans when a matching slot is empty", function()
		init_module()
		inventory_component.slot_pocketable = "not_equipped"

		human_units = {
			{ inventory = { slot_pocketable = "not_equipped", slot_pocketable_small = "stim_item" } },
		}

		local allowed, reason =
			PocketablePickup.should_allow_mule_pickup(unit, { pickup_type = "medical_crate_pocketable" }, nil, nil)

		assert.is_false(allowed)
		assert.equals("human_slot_open", reason)
	end)

	it("allows ordered pocketables even when a human matching slot is empty", function()
		init_module()
		local pickup_unit = { pickup_type = "syringe_corruption_pocketable" }
		inventory_component.slot_pocketable_small = "not_equipped"

		human_units = {
			{ inventory = { slot_pocketable = "crate_item", slot_pocketable_small = "not_equipped" } },
		}

		local allowed, reason = PocketablePickup.should_allow_mule_pickup(unit, pickup_unit, nil, {
			pickup_orders = {
				slot_pocketable_small = {
					unit = pickup_unit,
				},
			},
		})

		assert.is_true(allowed)
		assert.is_nil(reason)
	end)

	it("allows corruption stim pickup when all human stim slots are occupied", function()
		init_module()
		inventory_component.slot_pocketable_small = "not_equipped"

		human_units = {
			{ inventory = { slot_pocketable_small = "stim_item" } },
			{ inventory = { slot_pocketable_small = "another_stim" } },
		}

		local allowed, reason =
			PocketablePickup.should_allow_mule_pickup(unit, { pickup_type = "syringe_corruption_pocketable" }, nil, nil)

		assert.is_true(allowed)
		assert.is_nil(reason)
	end)

	it("rejects supported pocketables when the bot matching slot is already occupied", function()
		init_module()

		human_units = {
			{ inventory = { slot_pocketable_small = "stim_item" } },
			{ inventory = { slot_pocketable_small = "another_stim" } },
		}

		local allowed, reason =
			PocketablePickup.should_allow_mule_pickup(unit, { pickup_type = "syringe_corruption_pocketable" }, nil, nil)

		assert.is_false(allowed)
		assert.equals("bot_slot_full", reason)
	end)

	it("reads bot inventory from unit_data_system without indexing engine userdata fields", function()
		local engine_unit = setmetatable({}, {
			__index = function()
				error("bad argument #1 to '__index' (Vector3 or Vector4 expected, got userdata)")
			end,
		})
		unit = engine_unit
		extension_map[unit] = extension_map.bot_unit
		extension_map.bot_unit = nil
		init_module()
		inventory_component.slot_pocketable_small = "not_equipped"

		human_units = {
			{ inventory = { slot_pocketable_small = "stim_item" } },
		}

		local ok_call, allowed, reason = pcall(
			PocketablePickup.should_allow_mule_pickup,
			unit,
			{ pickup_type = "syringe_corruption_pocketable" },
			nil,
			nil
		)

		assert.is_true(ok_call)
		assert.is_true(allowed)
		assert.is_nil(reason)
	end)

	it("does not block pickup orders for the supported corruption stim", function()
		init_module()

		local blocked, reason = PocketablePickup.should_block_pickup_order({
			pickup_type = "syringe_corruption_pocketable",
		})

		assert.is_false(blocked)
		assert.is_nil(reason)
	end)

	it("blocks unsupported pocketables on pickup order", function()
		init_module()

		local blocked, reason = PocketablePickup.should_block_pickup_order({
			pickup_type = "motion_detection_mine_shock_pocketable",
		})

		assert.is_true(blocked)
		assert.equals("unsupported_pocketable", reason)
	end)

	it("queues wield then self-use for a carried combat stim in high-threat combat", function()
		init_module()

		build_context_result = test_helper.make_context({
			num_nearby = 4,
			challenge_rating_sum = 8,
			target_is_elite_special = true,
		})

		PocketablePickup.try_queue(unit, { perception = {} })
		assert.same({
			component = "weapon_action",
			input = "wield",
			raw_input = "wield_4",
		}, queued_inputs[1])

		inventory_component.wielded_slot = "slot_pocketable_small"
		fixed_t = fixed_t + 0.1
		PocketablePickup.try_queue(unit, { perception = {} })

		assert.same({
			component = "weapon_action",
			input = "use_self",
		}, queued_inputs[2])
	end)

	describe("Hive Scum Cartel Special", function()
		local syringe_charges
		local syringe_ready
		local field_ready
		local field_missing_s
		local high_threat

		-- syringe_broker_pocketable.lua:24 names the pickup; it auto-uses once wielded and
		-- stays in the slot (:27, :32), so only the ability charge shows the use.
		local function setup_broker(opts)
			opts = opts or {}
			archetype = "broker"
			syringe_charges = 1
			syringe_ready = opts.syringe_ready ~= false
			field_ready = opts.field_ready == true
			field_missing_s = opts.field_missing_s or 60
			high_threat = test_helper.make_context({
				num_nearby = 4,
				challenge_rating_sum = 8,
				target_is_elite_special = true,
			})
			build_context_result = high_threat
			carried_templates.slot_pocketable_small = {
				swap_pickup_name = "syringe_broker_pocketable",
				give_pickup_name = "syringe_broker_pocketable",
				action_inputs = {
					use_self = {},
				},
			}
			extension_map[unit].ability_system = test_helper.make_player_ability_extension({
				can_use_by_type = function(ability_type)
					if ability_type == "pocketable_ability" then
						return syringe_ready
					end

					return field_ready
				end,
				remaining_ability_charges = function(_, ability_type)
					return ability_type == "pocketable_ability" and syringe_charges or 1
				end,
				overrides = {
					has_ability_type = function(_, ability_type)
						return ability_type == "pocketable_ability" and opts.has_syringe ~= false
					end,
					ability_name = function(_, ability_type)
						if ability_type == "combat_ability" then
							return opts.combat_ability or "broker_ability_stimm_field"
						end

						return "broker_ability_syringe"
					end,
					missing_ability_resource_until_next_charge = function()
						return field_missing_s
					end,
					max_regen_time_for_ability_charge = function()
						return 30
					end,
				},
			})
		end

		local function has_log(key)
			for i = 1, #debug_logs do
				if debug_logs[i].key == key then
					return true
				end
			end

			return false
		end

		local function tick(dt)
			fixed_t = fixed_t + (dt or 0)
			PocketablePickup.try_queue(unit, { perception = {} })
		end

		it("wields the Cartel Special under high threat and confirms the use by the charge drop", function()
			init_module()
			setup_broker()

			tick()
			assert.same({ component = "weapon_action", input = "wield", raw_input = "wield_4" }, queued_inputs[1])
			assert.is_true(has_log("broker_syringe:wield:bot_unit"))

			inventory_component.wielded_slot = "slot_pocketable_small"
			tick(0.1)
			assert.same({ component = "weapon_action", input = "use_self" }, queued_inputs[2])
			assert.is_true(has_log("broker_syringe:use:bot_unit"))

			tick(0.5)
			assert.is_false(has_log("broker_syringe:used:bot_unit"))

			syringe_charges = 0
			tick(0.5)
			assert.is_true(has_log("broker_syringe:used:bot_unit"))
			assert.is_nil(state_by_unit[unit].stage)
		end)

		-- The syringe is a conditional base talent: only a Stimm Lab pick grants it
		-- (broker_archetype.lua:72-90), and it equips the pocketable_ability.
		local function carried_logs()
			local found = {}
			for i = 1, #debug_logs do
				if debug_logs[i].key == "broker_syringe:carried:bot_unit" then
					found[#found + 1] = debug_logs[i].message
				end
			end

			return found
		end

		it("logs once at spawn that a Hive Scum bot carries the Cartel Special", function()
			init_module()
			setup_broker()

			tick()
			tick(5)

			local logs = carried_logs()
			assert.equals(1, #logs)
			assert.matches("carried=true", logs[1], 1, true)
			assert.matches("pocketable_ability=true", logs[1], 1, true)
		end)

		it("logs at spawn that a Hive Scum bot without a Stimm Lab pick carries no Cartel Special", function()
			init_module()
			setup_broker({ has_syringe = false })
			inventory_component.slot_pocketable_small = "not_equipped"

			tick()

			local logs = carried_logs()
			assert.equals(1, #logs)
			assert.matches("carried=false", logs[1], 1, true)
			assert.matches("pocketable_ability=false", logs[1], 1, true)
		end)

		it("skips the carried log for other archetypes", function()
			init_module()
			setup_broker()
			archetype = "veteran"

			tick()

			assert.equals(0, #carried_logs())
		end)

		it("counts a charge spent by the auto-use before the bot queued use_self", function()
			init_module()
			setup_broker()

			tick()
			inventory_component.wielded_slot = "slot_pocketable_small"
			syringe_charges = 0
			tick(0.1)
			tick(0.1)

			assert.is_true(has_log("broker_syringe:used:bot_unit"))
		end)

		it("does not wield the Cartel Special without a charge", function()
			init_module()
			setup_broker({ syringe_ready = false })

			tick()

			assert.equals(0, #queued_inputs)
		end)

		it("does not wield the Cartel Special outside high threat", function()
			init_module()
			setup_broker()
			build_context_result = test_helper.make_context({ num_nearby = 1 })

			tick()

			assert.equals(0, #queued_inputs)
		end)

		it("leaves the Cartel Special alone when its setting is off", function()
			broker_syringe_enabled = false
			init_module()
			setup_broker()

			tick()

			assert.equals(0, #queued_inputs)
		end)

		it("uses the Cartel Special with pocketable support turned off", function()
			pocketables_enabled = false
			init_module()
			setup_broker()

			tick()

			assert.same({ component = "weapon_action", input = "wield", raw_input = "wield_4" }, queued_inputs[1])
		end)

		it("holds the Cartel Special while Stimm Supply is ready to spend it", function()
			init_module()
			setup_broker({ field_ready = true })

			tick()

			assert.equals(0, #queued_inputs)
			assert.is_true(has_log("broker_syringe:hold_for_field:bot_unit"))
		end)

		it("holds the Cartel Special when Stimm Supply recharges before the syringe would", function()
			init_module()
			setup_broker({ field_missing_s = 10 })

			tick()

			assert.equals(0, #queued_inputs)
			assert.is_true(has_log("broker_syringe:hold_for_field:bot_unit"))
		end)

		it("uses the Cartel Special when Stimm Supply is far from ready", function()
			init_module()
			setup_broker({ field_missing_s = 60 })

			tick()

			assert.equals("wield", queued_inputs[1].input)
			assert.is_false(has_log("broker_syringe:hold_for_field:bot_unit"))
		end)

		it("ignores Stimm Supply timing for other Hive Scum combat abilities", function()
			init_module()
			setup_broker({ field_ready = true, combat_ability = "broker_ability_focus" })

			tick()

			assert.equals("wield", queued_inputs[1].input)
		end)

		it("times out when the charge never drops", function()
			init_module()
			setup_broker()

			tick()
			inventory_component.wielded_slot = "slot_pocketable_small"
			tick(0.1)
			tick(3.1)

			assert.is_true(has_log("broker_syringe:timeout:bot_unit"))
			assert.is_false(has_log("broker_syringe:used:bot_unit"))
		end)

		it("still deploys a carried medical crate while the Cartel Special is held", function()
			init_module()
			setup_broker()
			human_units = {
				{
					health_pct = 0.45,
					corruption_pct = 0.1,
					inventory = {
						slot_pocketable = "crate_item",
						slot_pocketable_small = "stim_item",
					},
				},
			}
			build_context_result = test_helper.make_context({
				num_nearby = 0,
				allies_in_coherency = 2,
			})

			tick()

			assert.same({ component = "weapon_action", input = "wield", raw_input = "wield_3" }, queued_inputs[1])
		end)
	end)

	it("resolves carried pocketables through the real visual-loadout extension API", function()
		visual_loadout_api = {}
		extension_map[unit].visual_loadout_system = {
			weapon_template_from_slot = function(_self, slot_name)
				return carried_templates[slot_name]
			end,
		}
		init_module()

		build_context_result = test_helper.make_context({
			num_nearby = 4,
			challenge_rating_sum = 8,
			target_is_elite_special = true,
		})

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.same({
			component = "weapon_action",
			input = "wield",
			raw_input = "wield_4",
		}, queued_inputs[1])
	end)

	it(
		"queues wield then self-use for a carried corruption stim when the bot needs relief and combat is calm",
		function()
			init_module()

			bot_corruption_pct = 0.20
			build_context_result = test_helper.make_context({
				num_nearby = 0,
				target_enemy = nil,
			})
			carried_templates.slot_pocketable_small = {
				swap_pickup_name = "syringe_corruption_pocketable",
				give_pickup_name = "syringe_corruption_pocketable",
				action_inputs = {
					use_self = {},
				},
			}

			PocketablePickup.try_queue(unit, { perception = {} })
			assert.same({
				component = "weapon_action",
				input = "wield",
				raw_input = "wield_4",
			}, queued_inputs[1])

			inventory_component.wielded_slot = "slot_pocketable_small"
			fixed_t = fixed_t + 0.1
			PocketablePickup.try_queue(unit, { perception = {} })

			assert.same({
				component = "weapon_action",
				input = "use_self",
			}, queued_inputs[2])
		end
	)

	it("does not self-use a carried corruption stim while the bot is healthy", function()
		init_module()

		build_context_result = test_helper.make_context({
			num_nearby = 0,
			target_enemy = nil,
		})
		carried_templates.slot_pocketable_small = {
			swap_pickup_name = "syringe_corruption_pocketable",
			give_pickup_name = "syringe_corruption_pocketable",
			action_inputs = {
				use_self = {},
			},
		}

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals(0, #queued_inputs)
	end)

	it("does not self-use a carried corruption stim on low HP with clean corruption", function()
		init_module()

		bot_health_pct = 0.45
		bot_corruption_pct = 0
		build_context_result = test_helper.make_context({
			num_nearby = 0,
			target_enemy = nil,
		})
		carried_templates.slot_pocketable_small = {
			swap_pickup_name = "syringe_corruption_pocketable",
			give_pickup_name = "syringe_corruption_pocketable",
			action_inputs = {
				use_self = {},
			},
		}

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals(0, #queued_inputs)
	end)

	it("holds a carried corruption stim while enemies are nearby even with heavy corruption", function()
		init_module()

		bot_corruption_pct = 0.30
		build_context_result = test_helper.make_context({
			num_nearby = 1,
			target_enemy = nil,
		})
		carried_templates.slot_pocketable_small = {
			swap_pickup_name = "syringe_corruption_pocketable",
			give_pickup_name = "syringe_corruption_pocketable",
			action_inputs = {
				use_self = {},
			},
		}

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals(0, #queued_inputs)
	end)

	it("aims at the floor ahead before placing a crate and releases the aim once placed", function()
		init_module()

		human_units = {
			{
				health_pct = 0.45,
				corruption_pct = 0.1,
				inventory = {
					slot_pocketable = "crate_item",
					slot_pocketable_small = "stim_item",
				},
			},
		}
		build_context_result = test_helper.make_context({
			num_nearby = 0,
			allies_in_coherency = 2,
		})
		inventory_component.slot_pocketable_small = "not_equipped"

		PocketablePickup.try_queue(unit, { perception = {} })
		assert.same({
			component = "weapon_action",
			input = "wield",
			raw_input = "wield_3",
		}, queued_inputs[1])
		assert.is_truthy(find_log("queued pocketable wield wield_3 for medical_crate_pocketable (reason=team_health)"))

		-- Placement reads the camera once at the action's start; a bot looking level
		-- with Ogryn eye height finds no floor (2026-12-12 log: eleven timeouts).
		inventory_component.wielded_slot = "slot_pocketable"
		fixed_t = fixed_t + 0.1
		PocketablePickup.try_queue(unit, { perception = {} })
		assert.equals(1, #queued_inputs, "no place before the aim")
		assert.same({
			{ "set_aiming", true, false, false },
			{ "set_aim_position", { x = 10.75, y = 18.5, z = 3 } },
		}, aim_calls, "hard aim at the floor 1.5 m ahead of the bot's feet")

		fixed_t = fixed_t + 0.1
		PocketablePickup.try_queue(unit, { perception = {} })
		assert.equals(1, #queued_inputs, "the camera is still turning")

		fixed_t = fixed_t + 0.15
		PocketablePickup.try_queue(unit, { perception = {} })
		assert.same({
			component = "weapon_action",
			input = "place",
			raw_input = nil,
		}, queued_inputs[2])
		assert.is_truthy(find_log("queued pocketable input place for medical_crate_pocketable (reason=team_health)"))

		inventory_component.slot_pocketable = "not_equipped"
		inventory_component.wielded_slot = "slot_primary"
		PocketablePickup.try_queue(unit, { perception = {} })
		assert.is_truthy(find_log("pocketable use completed"))
		assert.same({ "set_aiming", false, false, false }, aim_calls[#aim_calls], "aim released after the place")
		assert.equals(3, #aim_calls)
	end)

	it("identifies carried ammo crates from swap pickup name instead of deployed pickup name", function()
		init_module()

		human_units = {
			{
				health_pct = 1,
				uses_ammo = true,
				ammo_pct = 0.20,
				inventory = {
					slot_pocketable = "crate_item",
					slot_pocketable_small = "stim_item",
				},
			},
		}
		carried_templates.slot_pocketable = {
			pickup_name = "ammo_cache_deployable",
			swap_pickup_name = "ammo_cache_pocketable",
			give_pickup_name = "ammo_cache_pocketable",
			action_inputs = {
				place = {},
			},
		}
		build_context_result = test_helper.make_context({
			num_nearby = 0,
			allies_in_coherency = 2,
		})
		inventory_component.slot_pocketable_small = "not_equipped"

		PocketablePickup.try_queue(unit, { perception = {} })
		assert.same({
			component = "weapon_action",
			input = "wield",
			raw_input = "wield_3",
		}, queued_inputs[1])
	end)

	it("deploys a carried medical crate on explicit health request even below coherency minimum", function()
		com_wheel = {
			has_recent_health_request = function()
				return true
			end,
		}
		init_module()

		human_units = {
			{
				health_pct = 0.95,
				corruption_pct = 0,
				inventory = {
					slot_pocketable = "crate_item",
					slot_pocketable_small = "stim_item",
				},
			},
		}
		build_context_result = test_helper.make_context({
			num_nearby = 0,
			allies_in_coherency = 0,
			target_enemy = nil,
		})
		inventory_component.slot_pocketable_small = "not_equipped"
		inventory_component.wielded_slot = "slot_pocketable"

		PocketablePickup.try_queue(unit, { perception = {} })
		fixed_t = fixed_t + 0.25
		PocketablePickup.try_queue(unit, { perception = {} })

		assert.same({
			component = "weapon_action",
			input = "place",
			raw_input = nil,
		}, queued_inputs[1])
		assert.is_truthy(find_log("(reason=health_request)"))
	end)

	it("holds a carried medical crate on explicit health request while enemies are nearby", function()
		com_wheel = {
			has_recent_health_request = function()
				return true
			end,
		}
		init_module()

		human_units = {
			{
				health_pct = 0.95,
				corruption_pct = 0,
				inventory = {
					slot_pocketable = "crate_item",
					slot_pocketable_small = "stim_item",
				},
			},
		}
		build_context_result = test_helper.make_context({
			num_nearby = 4,
			allies_in_coherency = 0,
			target_enemy = "enemy_unit",
		})
		inventory_component.slot_pocketable_small = "not_equipped"
		inventory_component.wielded_slot = "slot_pocketable"

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals(0, #queued_inputs)
	end)

	it("deploys a carried ammo crate on explicit ammo request even below coherency minimum", function()
		com_wheel = {
			has_recent_ammo_request = function()
				return true
			end,
		}
		init_module()

		human_units = {
			{
				health_pct = 1,
				uses_ammo = true,
				ammo_pct = 0.95,
				inventory = {
					slot_pocketable = "crate_item",
					slot_pocketable_small = "stim_item",
				},
			},
		}
		carried_templates.slot_pocketable = {
			pickup_name = "ammo_cache_deployable",
			swap_pickup_name = "ammo_cache_pocketable",
			give_pickup_name = "ammo_cache_pocketable",
			action_inputs = {
				place = {},
			},
		}
		build_context_result = test_helper.make_context({
			num_nearby = 0,
			allies_in_coherency = 0,
			target_enemy = nil,
		})
		inventory_component.slot_pocketable_small = "not_equipped"
		inventory_component.wielded_slot = "slot_pocketable"

		PocketablePickup.try_queue(unit, { perception = {} })
		fixed_t = fixed_t + 0.25
		PocketablePickup.try_queue(unit, { perception = {} })

		assert.same({
			component = "weapon_action",
			input = "place",
			raw_input = nil,
		}, queued_inputs[1])
		assert.is_truthy(find_log("(reason=ammo_request)"))
	end)

	it("holds a carried ammo crate on explicit ammo request while enemies are nearby", function()
		com_wheel = {
			has_recent_ammo_request = function()
				return true
			end,
		}
		init_module()

		human_units = {
			{
				health_pct = 1,
				uses_ammo = true,
				ammo_pct = 0.95,
				inventory = {
					slot_pocketable = "crate_item",
					slot_pocketable_small = "stim_item",
				},
			},
		}
		carried_templates.slot_pocketable = {
			pickup_name = "ammo_cache_deployable",
			swap_pickup_name = "ammo_cache_pocketable",
			give_pickup_name = "ammo_cache_pocketable",
			action_inputs = {
				place = {},
			},
		}
		build_context_result = test_helper.make_context({
			num_nearby = 4,
			allies_in_coherency = 0,
			target_enemy = "enemy_unit",
		})
		inventory_component.slot_pocketable_small = "not_equipped"
		inventory_component.wielded_slot = "slot_pocketable"

		PocketablePickup.try_queue(unit, { perception = {} })

		assert.equals(0, #queued_inputs)
	end)

	it("does not report success when the carried slot empties without a confirmed use transition", function()
		init_module()

		build_context_result = test_helper.make_context({
			num_nearby = 4,
			challenge_rating_sum = 8,
			target_is_elite_special = true,
		})

		PocketablePickup.try_queue(unit, { perception = {} })
		inventory_component.wielded_slot = "slot_pocketable_small"
		fixed_t = fixed_t + 0.1
		PocketablePickup.try_queue(unit, { perception = {} })

		inventory_component.slot_pocketable_small = "not_equipped"
		PocketablePickup.try_queue(unit, { perception = {} })

		for i = 1, #debug_logs do
			assert.is_nil(string.find(debug_logs[i].message, "pocketable use completed", 1, true))
		end
	end)

	it("reports success after the carried slot empties and the bot unwields the pocketable", function()
		init_module()

		build_context_result = test_helper.make_context({
			num_nearby = 4,
			challenge_rating_sum = 8,
			target_is_elite_special = true,
		})

		PocketablePickup.try_queue(unit, { perception = {} })
		inventory_component.wielded_slot = "slot_pocketable_small"
		fixed_t = fixed_t + 0.1
		PocketablePickup.try_queue(unit, { perception = {} })

		inventory_component.slot_pocketable_small = "not_equipped"
		inventory_component.wielded_slot = "slot_primary"
		PocketablePickup.try_queue(unit, { perception = {} })

		assert.is_truthy(debug_logs[#debug_logs].message:find("pocketable use completed", 1, true))
	end)

	-- Static-source check. Every cooldown-form _reset_state(state, <expr>) call MUST be
	-- followed by `return` so the retry-delay actually defers the next attempt. Falling
	-- through leaves a stale state.next_try_t that silently suppresses wield-timeout
	-- monitoring on the following tick. See GitHub comment on pocketable_pickup.lua:510
	-- and the bug-catch-audit rule in CLAUDE.md.
	it("pairs every _reset_state cooldown call with a return", function()
		local path = "scripts/mods/BetterBots/pocketable_pickup.lua"
		local handle = assert(io.open(path, "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		local lines = {}
		for line in (source .. "\n"):gmatch("([^\n]*)\n") do
			lines[#lines + 1] = line
		end

		local function is_trivial(line)
			local trimmed = line:match("^%s*(.-)%s*$") or ""
			if trimmed == "" then
				return true
			end
			if trimmed:sub(1, 2) == "--" then
				return true
			end
			-- Block terminator; control falls through to the statement below.
			if trimmed == "end" then
				return true
			end
			return false
		end

		local function first_word(line)
			local trimmed = line:match("^%s*(.-)%s*$") or ""
			return trimmed:match("^(%w+)")
		end

		local violations = {}
		for i, line in ipairs(lines) do
			-- Two-arg form sets state.next_try_t. One-arg form (no comma) is the cancel
			-- path at line ~504 and handled by the surrounding block's explicit return.
			local is_declaration = line:find("function%s+_reset_state") ~= nil
			if not is_declaration and line:find("_reset_state%(state,") then
				local follower_idx
				for j = i + 1, #lines do
					if not is_trivial(lines[j]) then
						follower_idx = j
						break
					end
				end

				if not follower_idx or first_word(lines[follower_idx]) ~= "return" then
					violations[#violations + 1] = string.format(
						"line %d: `%s` is not followed by `return` (next statement at line %s: `%s`)",
						i,
						line:match("^%s*(.-)%s*$") or line,
						tostring(follower_idx),
						follower_idx and (lines[follower_idx]:match("^%s*(.-)%s*$") or lines[follower_idx]) or "<EOF>"
					)
				end
			end
		end

		assert.equals(
			0,
			#violations,
			"pocketable_pickup.lua has cooldown resets without a terminating return:\n  "
				.. table.concat(violations, "\n  ")
		)
	end)

	describe("ally syringe use and hand-over (#24)", function()
		local target_finder

		-- syringe_corruption_pocketable.lua:8-25: a player who is not disabled and below full health.
		local function validate_player_not_full(target_unit)
			return target_unit.disabled ~= true and (target_unit.health_pct or 1) < 1
		end

		-- pockatables_utils.lua:6-29: a human-controlled player with the slot empty.
		local function validate_slot_empty(slot_name)
			return function(target_unit)
				return target_unit.is_human == true and target_unit.inventory[slot_name] == "not_equipped"
			end
		end

		local function carry_corruption_syringe()
			carried_templates.slot_pocketable_small = {
				swap_pickup_name = "syringe_corruption_pocketable",
				give_pickup_name = "syringe_corruption_pocketable",
				action_inputs = {
					use_self = {},
					aim = {},
					use_ally = {},
					aim_release = {},
					aim_give = {},
					aim_give_release = {},
				},
				actions = {
					action_aim = { validate_target_func = validate_player_not_full },
					action_aim_give = { validate_target_func = validate_slot_empty("slot_pocketable_small") },
				},
			}
			-- Empty big slot: only the syringe decides.
			inventory_component.slot_pocketable = "not_equipped"
		end

		local function place(target_unit, x)
			POSITION_LOOKUP[target_unit] = { x = x, y = 20, z = 3 }
		end

		before_each(function()
			target_finder = {}
			extension_map[unit].unit_data_system = test_helper.make_player_unit_data_extension({
				inventory = inventory_component,
				action_module_target_finder = target_finder,
			}, {
				archetype_name = function()
					return archetype
				end,
			})
		end)

		it("injects the most wounded ally in reach, humans first, and confirms the use", function()
			carry_corruption_syringe()
			local wounded_bot = { health_pct = 0.45 }
			local human = { health_pct = 0.55, is_human = true }
			human_units = { human }
			allied_units = { unit, wounded_bot, human }
			place(wounded_bot, 11)
			place(human, 12)
			init_module()

			PocketablePickup.try_queue(unit, {})
			assert.same({ component = "weapon_action", input = "wield", raw_input = "wield_4" }, queued_inputs[1])
			assert.is_truthy(find_log("(reason=ally_heal)"))

			inventory_component.wielded_slot = "slot_pocketable_small"
			fixed_t = fixed_t + 0.1
			PocketablePickup.try_queue(unit, {})
			assert.same({ component = "weapon_action", input = "aim" }, queued_inputs[2])
			assert.equals(human, PocketablePickup.ally_seed_target(unit))

			-- ActionTargetAlly._find_target copied the seed into target_unit_1.
			target_finder.target_unit_1 = human
			fixed_t = fixed_t + 0.35
			PocketablePickup.try_queue(unit, {})
			assert.same({ component = "weapon_action", input = "use_ally" }, queued_inputs[3])
			assert.equals(human, PocketablePickup.ally_seed_target(unit))

			inventory_component.slot_pocketable_small = "not_equipped"
			inventory_component.wielded_slot = "slot_primary"
			fixed_t = fixed_t + 0.5
			PocketablePickup.try_queue(unit, {})
			assert.is_truthy(find_log("pocketable ally use completed: syringe_corruption_pocketable"))
			assert.is_nil(PocketablePickup.ally_seed_target(unit))
		end)

		it("holds the syringe when no ally in reach needs healing", function()
			carry_corruption_syringe()
			local healthy_human = { health_pct = 0.95, is_human = true }
			local far_wounded = { health_pct = 0.2 }
			human_units = { healthy_human }
			allied_units = { unit, healthy_human, far_wounded }
			place(healthy_human, 11)
			place(far_wounded, 30)
			init_module()

			PocketablePickup.try_queue(unit, {})

			assert.equals(0, #queued_inputs)
		end)

		it("keeps the syringe for a more wounded bot itself", function()
			carry_corruption_syringe()
			bot_health_pct = 0.3
			local ally = { health_pct = 0.5 }
			allied_units = { unit, ally }
			place(ally, 11)
			init_module()

			PocketablePickup.try_queue(unit, {})

			assert.is_nil(find_log("(reason=ally_heal)"))
		end)

		it("injects only a critically wounded ally while enemies are near", function()
			carry_corruption_syringe()
			build_context_result = test_helper.make_context({ num_nearby = 3 })
			local human = { health_pct = 0.5, is_human = true }
			human_units = { human }
			allied_units = { unit, human }
			place(human, 11)
			init_module()

			PocketablePickup.try_queue(unit, {})
			assert.equals(0, #queued_inputs)

			human.health_pct = 0.2
			PocketablePickup.try_queue(unit, {})
			assert.is_truthy(find_log("(reason=ally_heal)"))
		end)

		it("cancels the aim by wielding the primary when the target never registers", function()
			carry_corruption_syringe()
			inventory_component.wielded_slot = "slot_pocketable_small"
			local human = { health_pct = 0.4, is_human = true }
			human_units = { human }
			allied_units = { unit, human }
			place(human, 11)
			init_module()

			PocketablePickup.try_queue(unit, {})
			assert.same({ component = "weapon_action", input = "aim" }, queued_inputs[1])

			fixed_t = fixed_t + 2
			PocketablePickup.try_queue(unit, {})

			assert.same({ component = "weapon_action", input = "wield", raw_input = "wield_1" }, queued_inputs[2])
			assert.is_truthy(find_log("(target_timeout)"))
			assert.is_nil(PocketablePickup.ally_seed_target(unit))
		end)

		it("injects a hurt human who asked for health even above the need threshold", function()
			carry_corruption_syringe()
			inventory_component.wielded_slot = "slot_pocketable_small"
			local human = { health_pct = 0.9, is_human = true, inventory = { slot_pocketable_small = "stim_item" } }
			human_units = { human }
			place(human, 12)
			com_wheel = {
				has_recent_health_request = function(units)
					return units[1] == human
				end,
			}
			init_module()

			PocketablePickup.try_queue(unit, {})

			assert.same({ component = "weapon_action", input = "aim" }, queued_inputs[1])
			assert.is_truthy(find_log("(reason=health_request_ally)"))
		end)

		it("hands a medical crate to a nearby human who asked for health", function()
			carried_templates.slot_pocketable.action_inputs = { place = {}, aim_give = {}, aim_give_release = {} }
			carried_templates.slot_pocketable.actions = {
				action_aim_give = { validate_target_func = validate_slot_empty("slot_pocketable") },
			}
			inventory_component.slot_pocketable_small = "not_equipped"
			inventory_component.wielded_slot = "slot_pocketable"
			local human = { is_human = true, inventory = { slot_pocketable = "not_equipped" } }
			human_units = { human }
			place(human, 12)
			com_wheel = {
				has_recent_health_request = function(units)
					return units[1] == human
				end,
			}
			init_module()

			PocketablePickup.try_queue(unit, {})
			assert.same({ component = "weapon_action", input = "aim_give" }, queued_inputs[1])

			target_finder.target_unit_1 = human
			fixed_t = fixed_t + 0.35
			PocketablePickup.try_queue(unit, {})
			assert.same({ component = "weapon_action", input = "aim_give_release" }, queued_inputs[2])

			-- action_give moves the item into the human's slot (action_give_pocketable.lua:56-70).
			human.inventory.slot_pocketable = "medical_item"
			inventory_component.slot_pocketable = "not_equipped"
			inventory_component.wielded_slot = "slot_primary"
			fixed_t = fixed_t + 0.5
			PocketablePickup.try_queue(unit, {})

			assert.is_truthy(find_log("pocketable handed over: medical_crate_pocketable"))
			assert.is_truthy(find_log("target slot_pocketable=medical_item"))
		end)

		it("holds the BT's weapon switch while a hand-over runs", function()
			carried_templates.slot_pocketable.action_inputs = { place = {}, aim_give = {}, aim_give_release = {} }
			carried_templates.slot_pocketable.actions = {
				action_aim_give = { validate_target_func = validate_slot_empty("slot_pocketable") },
			}
			inventory_component.slot_pocketable_small = "not_equipped"
			inventory_component.wielded_slot = "slot_pocketable"
			local human = { is_human = true, inventory = { slot_pocketable = "not_equipped" } }
			human_units = { human }
			place(human, 12)
			com_wheel = {
				has_recent_health_request = function(units)
					return units[1] == human
				end,
			}
			init_module()
			local action_input_extension = extension_map[unit].action_input_system
			local function bt_switch_to_ranged()
				-- BtBotInventorySwitchAction.run (bt_bot_inventory_switch_action.lua:41-53).
				action_input_extension:bot_queue_action_input("weapon_action", "wield", "wield_2")
				return queued_inputs[#queued_inputs].raw_input == "wield_2"
			end

			PocketablePickup.try_queue(unit, {})
			assert.same({ component = "weapon_action", input = "aim_give" }, queued_inputs[1])
			assert.is_false(bt_switch_to_ranged(), "the BT must not switch away mid hand-over")

			fixed_t = fixed_t + 2
			assert.is_true(bt_switch_to_ranged(), "the hold ends at the sequence deadline")
		end)

		it("places the crate instead when the requesting human is out of reach", function()
			carried_templates.slot_pocketable.action_inputs = { place = {}, aim_give = {}, aim_give_release = {} }
			carried_templates.slot_pocketable.actions = {
				action_aim_give = { validate_target_func = validate_slot_empty("slot_pocketable") },
			}
			inventory_component.slot_pocketable_small = "not_equipped"
			local human = { is_human = true, inventory = { slot_pocketable = "not_equipped" } }
			human_units = { human }
			place(human, 40)
			com_wheel = {
				has_recent_health_request = function(units)
					return units[1] == human
				end,
			}
			init_module()

			PocketablePickup.try_queue(unit, {})

			assert.is_truthy(find_log("(reason=health_request)"))
			assert.is_nil(find_log("health_request_give"))
		end)

		it("seeds a bot's ActionTargetAlly target only while an aim runs and leaves humans alone", function()
			local hooked
			local hook_count = 0
			mod_stub = {
				hook = function(_, _target, method_name, handler)
					assert.equals("_find_target", method_name)
					hook_count = hook_count + 1
					hooked = handler
				end,
			}
			init_module()
			local ActionTargetAlly = {
				_find_target = function() end,
			}
			PocketablePickup.install_target_ally_hooks(ActionTargetAlly)
			PocketablePickup.install_target_ally_hooks(ActionTargetAlly)
			assert.equals(1, hook_count)

			local targeting_data = { unit = "stale" }
			local smart_targeting_extension = {
				targeting_data = function()
					return targeting_data
				end,
			}
			local seen
			local function find_target(action)
				seen = action._smart_targeting_extension:targeting_data().unit
			end
			local bot_action = {
				_player = {
					is_human_controlled = function()
						return false
					end,
				},
				_player_unit = unit,
				_smart_targeting_extension = smart_targeting_extension,
			}

			local ally = { health_pct = 0.4 }
			state_by_unit[unit] = { stage = "waiting_target", target_unit = ally }
			hooked(find_target, bot_action, 0.1)
			assert.equals(ally, seen)
			assert.equals("stale", targeting_data.unit)

			-- No own aim: another module's provider seeds (e.g. the Sisters syringe).
			state_by_unit[unit] = { stage = "waiting_wield", target_unit = ally }
			local other = {}
			PocketablePickup.register_ally_seed(function(bot_unit)
				return bot_unit == unit and other or nil
			end)
			hooked(find_target, bot_action, 0.1)
			assert.equals(other, seen)

			local human_action = {
				_player = {
					is_human_controlled = function()
						return true
					end,
				},
				_player_unit = "human_unit",
				_smart_targeting_extension = smart_targeting_extension,
			}
			hooked(find_target, human_action, 0.1)
			assert.equals("stale", seen)
		end)
	end)

	describe("healing pickup yield (#24)", function()
		it("leaves a healing pickup to a wounded human with an empty slot even with spares on", function()
			spare_healing_enabled = true
			init_module()
			inventory_component.slot_pocketable_small = "not_equipped"
			human_units = {
				{ health_pct = 0.4, inventory = { slot_pocketable_small = "not_equipped" } },
			}

			local allowed, reason = PocketablePickup.should_allow_mule_pickup(
				unit,
				{ pickup_type = "syringe_corruption_pocketable" },
				nil,
				nil
			)

			assert.is_false(allowed)
			assert.equals("human_needs_healing", reason)
		end)

		it("carries a spare healing pickup that healthy humans left only when opted in", function()
			init_module()
			inventory_component.slot_pocketable = "not_equipped"
			human_units = {
				{ health_pct = 1, inventory = { slot_pocketable = "not_equipped" } },
			}
			local pickup_unit = { pickup_type = "medical_crate_pocketable" }

			local allowed, reason = PocketablePickup.should_allow_mule_pickup(unit, pickup_unit, nil, nil)
			assert.is_false(allowed)
			assert.equals("human_slot_open", reason)

			spare_healing_enabled = true
			allowed, reason = PocketablePickup.should_allow_mule_pickup(unit, pickup_unit, nil, nil)
			assert.is_true(allowed)
			assert.is_nil(reason)
			assert.is_truthy(find_log("allowing spare healing pickup medical_crate_pocketable"))
		end)

		it("still leaves a combat stim to any human with an empty slot", function()
			spare_healing_enabled = true
			init_module()
			inventory_component.slot_pocketable_small = "not_equipped"
			human_units = {
				{ health_pct = 1, inventory = { slot_pocketable_small = "not_equipped" } },
			}

			local allowed, reason = PocketablePickup.should_allow_mule_pickup(
				unit,
				{ pickup_type = "syringe_power_boost_pocketable" },
				nil,
				nil
			)

			assert.is_false(allowed)
			assert.equals("human_slot_open", reason)
		end)
	end)
end)

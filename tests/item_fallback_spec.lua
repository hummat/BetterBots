local test_helper = require("tests.test_helper")

local ItemProfiles = dofile("scripts/mods/BetterBots/item_profiles.lua")
local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
local ItemFallback = dofile("scripts/mods/BetterBots/item_fallback.lua")

local _mock_time = 10
local _debug_logs = {}
local _events = {}
local _queued_inputs = {}
local _extensions = {}
local _fallback_state_by_unit = {}
local _last_charge_event_by_unit = {}
local _fallback_queue_dumped_by_key = {}
local _debug_enabled_result = true
local _item_enabled_result = true
local _heuristic_result = true
local _heuristic_rule = "zealot_relic_hazard"
local _inventory_component
local _combat_ability_component
local _interaction_component
local _weapon_action_component
local _weapon_templates
local _query_weapon_switch_lock
local _grenade_sequence_active

local unit = "bot_unit_1"

local mock_action_input_extension = test_helper.make_player_action_input_extension({
	bot_queue_action_input = function(_self, component, input_name, raw_input)
		_queued_inputs[#_queued_inputs + 1] = {
			component = component,
			input = input_name,
			raw_input = raw_input,
		}
	end,
})

local mock_ability_extension = test_helper.make_player_ability_extension({
	can_use_ability = function(_self, ability_type)
		return ability_type == "combat_ability"
	end,
})

local mock_unit_data_extension = {
	read_component = function(_self, component_name)
		if component_name == "inventory" then
			return _inventory_component
		end
		if component_name == "combat_ability" then
			return _combat_ability_component
		end
		if component_name == "interaction" then
			return _interaction_component
		end
		if component_name == "weapon_action" then
			return _weapon_action_component
		end
		return nil
	end,
}

local saved_script_unit = rawget(_G, "ScriptUnit")

local function reset()
	_G.ScriptUnit = {
		has_extension = function(u, system_name)
			local exts = _extensions[u]
			return exts and exts[system_name] or nil
		end,
		extension = function(u, system_name)
			local exts = _extensions[u]
			return exts and exts[system_name] or nil
		end,
	}

	_mock_time = 10
	_debug_logs = {}
	_events = {}
	_queued_inputs = {}
	_fallback_state_by_unit = {}
	_last_charge_event_by_unit = {}
	_fallback_queue_dumped_by_key = {}
	_debug_enabled_result = true
	_item_enabled_result = true
	_heuristic_result = true
	_heuristic_rule = "zealot_relic_hazard"
	_inventory_component = { wielded_slot = "slot_primary" }
	_combat_ability_component = { active = false }
	_interaction_component = { target_unit = nil }
	_weapon_action_component = { template_name = "dummy_primary" }
	_query_weapon_switch_lock = function()
		return false
	end
	_grenade_sequence_active = function()
		return false
	end
	_weapon_templates = {
		dummy_primary = {
			action_inputs = {
				wield = {},
			},
		},
		zealot_relic = {
			action_inputs = {
				channel = {},
				wield_previous = {},
			},
		},
	}

	package.loaded["scripts/settings/equipment/weapon_templates/weapon_templates"] = _weapon_templates

	_extensions[unit] = {
		action_input_system = mock_action_input_extension,
		unit_data_system = test_helper.make_player_unit_data_extension(nil, {
			read_component = mock_unit_data_extension.read_component,
		}),
	}

	ItemFallback.init({
		mod = {
			echo = function() end,
			dump = function() end,
		},
		unit_label = tostring,
		debug_log = function(key, fixed_t, message, _interval, level)
			_debug_logs[#_debug_logs + 1] = {
				key = key,
				fixed_t = fixed_t,
				message = message,
				level = level,
			}
		end,
		debug_enabled = function()
			return _debug_enabled_result
		end,
		fixed_time = function()
			return 42
		end,
		equipped_combat_ability_name = function()
			return "zealot_relic"
		end,
		fallback_state_by_unit = _fallback_state_by_unit,
		last_charge_event_by_unit = _last_charge_event_by_unit,
		fallback_queue_dumped_by_key = _fallback_queue_dumped_by_key,
		ITEM_WIELD_TIMEOUT_S = 2,
		ITEM_SEQUENCE_RETRY_S = 1,
		ITEM_CHARGE_CONFIRM_TIMEOUT_S = 1.5,
		ITEM_DEFAULT_START_DELAY_S = 0,
		event_log = {
			is_enabled = function()
				return true
			end,
			next_attempt_id = function()
				return 7
			end,
			emit = function(event)
				_events[#_events + 1] = event
			end,
		},
		bot_slot_for_unit = function()
			return 5
		end,
		item_profiles = ItemProfiles,
		combat_ability_identity = CombatAbilityIdentity,
	})

	ItemFallback.wire({
		build_context = function()
			return {
				num_nearby = 4,
				in_hazard = true,
			}
		end,
		context_snapshot = function(context)
			return context
		end,
		fallback_state_snapshot = function(state)
			return {
				item_stage = state.item_stage,
				item_profile_name = state.item_profile_name,
			}
		end,
		evaluate_item_heuristic = function()
			return _heuristic_result, _heuristic_rule
		end,
		is_item_ability_enabled = function()
			return _item_enabled_result
		end,
		query_weapon_switch_lock = function(unit_arg)
			return _query_weapon_switch_lock(unit_arg)
		end,
		is_grenade_sequence_active = function(unit_arg)
			return _grenade_sequence_active(unit_arg)
		end,
	})
end

local function find_log(pattern)
	for i = 1, #_debug_logs do
		if string.find(_debug_logs[i].message, pattern, 1, true) then
			return _debug_logs[i]
		end
	end

	return nil
end

local function make_item_ability(name)
	return {
		name = name,
		inventory_item_name = "content/items/weapons/player/" .. name,
	}
end

local function install_force_field_templates()
	_weapon_templates.psyker_force_field = {
		action_inputs = {
			aim_force_field = {},
			place_force_field = {},
			unwield_to_previous = {},
			instant_aim_force_field = {},
			instant_place_force_field = {},
		},
	}
end

describe("item_fallback", function()
	before_each(function()
		reset()
	end)

	after_each(function()
		package.loaded["scripts/settings/equipment/weapon_templates/weapon_templates"] = nil
		_G.ScriptUnit = saved_script_unit
	end)

	it("carries the heuristic rule into queued item logs and events", function()
		local state = {}
		local combat_ability = {
			name = "zealot_relic",
			inventory_item_name = "content/items/weapons/player/zealot_relic",
		}

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_wield", state.item_stage)
		assert.equals("zealot_relic_hazard", state.item_rule)
		assert.same({
			component = "weapon_action",
			input = "wield",
			raw_input = "combat_ability_pressed",
		}, _queued_inputs[1])

		_inventory_component.wielded_slot = "slot_combat_ability"
		_weapon_action_component.template_name = "zealot_relic"
		_mock_time = _mock_time + 0.1

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		assert.equals("channel", _queued_inputs[2].input)
		assert.is_not_nil(find_log("fallback item queued zealot_relic input=channel (rule=zealot_relic_hazard)"))

		local queued_event
		for i = 1, #_events do
			if _events[i].event == "queued" then
				queued_event = _events[i]
				break
			end
		end

		assert.is_not_nil(queued_event)
		assert.equals("zealot_relic_hazard", queued_event.rule)
		assert.equals(7, queued_event.attempt_id)
	end)

	it("includes the heuristic rule in charge confirmation logs", function()
		local state = {}
		local combat_ability = {
			name = "zealot_relic",
			inventory_item_name = "content/items/weapons/player/zealot_relic",
		}

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		_inventory_component.wielded_slot = "slot_combat_ability"
		_weapon_action_component.template_name = "zealot_relic"
		_mock_time = _mock_time + 0.1

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		_last_charge_event_by_unit[unit] = {
			ability_name = "zealot_relic",
			fixed_t = _mock_time + 0.1,
		}
		_mock_time = _mock_time + 0.2

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		assert.is_not_nil(
			find_log(
				"fallback item confirmed charge consume for zealot_relic (profile=channel, rule=zealot_relic_hazard)"
			)
		)
	end)

	it("locks active relic weapon switches outside interaction", function()
		_inventory_component.wielded_slot = "slot_combat_ability"
		_combat_ability_component.active = true

		local should_lock, ability_name, reason, slot_to_keep = ItemFallback.should_lock_weapon_switch(unit)

		assert.is_true(should_lock)
		assert.equals("zealot_relic", ability_name)
		assert.equals("active", reason)
		assert.equals("slot_combat_ability", slot_to_keep)
	end)

	it("does not lock active relic weapon switches while interaction is pending", function()
		_inventory_component.wielded_slot = "slot_combat_ability"
		_combat_ability_component.active = true
		_interaction_component.target_unit = "medicae_station"

		local should_lock = ItemFallback.should_lock_weapon_switch(unit)

		assert.is_false(should_lock)
	end)

	it("keeps the relic channel when the bot leaves a melee or shoot node", function()
		-- BtBotMeleeAction/BtBotShootAction leave calls stop_action("bot_left_node"), and
		-- ActionHandler ends the running action unconditionally: a channel ended at 2.40 of 3.67 s.
		_inventory_component.wielded_slot = "slot_combat_ability"
		_combat_ability_component.active = true
		local stops = {}
		local function stop(_, reason)
			stops[#stops + 1] = reason
		end
		local weapon_extension = { _unit = unit }

		ItemFallback.on_weapon_stop_action(stop, weapon_extension, "bot_left_node", {}, 10)
		assert.same({}, stops, "a BT node exit must not end the channel")

		ItemFallback.on_weapon_stop_action(stop, weapon_extension, "aborted", {}, 10)
		assert.same({ "aborted" }, stops, "other stop reasons still end it")

		_combat_ability_component.active = false
		_inventory_component.wielded_slot = "slot_primary"
		ItemFallback.on_weapon_stop_action(stop, weapon_extension, "bot_left_node", {}, 10)
		assert.same({ "aborted", "bot_left_node" }, stops, "without an item lock the vanilla stop runs")
	end)

	it("releases the relic sequence lock once the channel spent its charge", function()
		-- Darktide 1.13 shortened the channel to 3.67 s, inside the 5.6 s unwield wait. The
		-- engine's own action_end -> wield_previous must go through; redirecting it back to
		-- the relic re-channels and spends a second charge.
		local state = {}
		_fallback_state_by_unit[unit] = state
		local combat_ability = make_item_ability("zealot_relic")

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		_inventory_component.wielded_slot = "slot_combat_ability"
		_weapon_action_component.template_name = "zealot_relic"
		_mock_time = _mock_time + 0.1
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_unwield", state.item_stage)

		local locked_before_charge, _, reason = ItemFallback.should_lock_weapon_switch(unit)
		assert.is_true(locked_before_charge)
		assert.equals("sequence", reason)

		_last_charge_event_by_unit[unit] = { ability_name = "zealot_relic", fixed_t = _mock_time + 0.03 }
		_mock_time = _mock_time + 3.7
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_unwield", state.item_stage)

		assert.is_false(ItemFallback.should_lock_weapon_switch(unit))
	end)

	it("releases the force-field sequence lock in every stage once the charge is confirmed", function()
		_inventory_component.wielded_slot = "slot_combat_ability"
		local stages = {
			"waiting_wield",
			"waiting_start",
			"waiting_followup",
			"waiting_unwield",
			"waiting_charge_confirmation",
		}

		for i = 1, #stages do
			_last_charge_event_by_unit[unit] = nil
			_fallback_state_by_unit[unit] = {
				item_stage = stages[i],
				item_ability_name = "psyker_force_field",
				item_attempt_t = _mock_time,
				item_unwield_input = "unwield_to_previous",
			}

			local locked_before_charge, _, reason = ItemFallback.should_lock_weapon_switch(unit)
			assert.is_true(locked_before_charge, stages[i])
			assert.equals("sequence", reason)

			_last_charge_event_by_unit[unit] = { ability_name = "psyker_force_field", fixed_t = _mock_time + 0.05 }
			assert.is_false(ItemFallback.should_lock_weapon_switch(unit), stages[i])
		end
	end)

	it("runs the Stimm Supply press_release sequence and locks weapon switch until the charge is spent", function()
		-- broker_stimm_field.lua:81-136: ability_pressed wields, ability_released runs the 0.54 s
		-- place_deployable action that spends the charge, then deployable_placed chains the
		-- engine's own unwield_to_previous.
		local state = {}
		_fallback_state_by_unit[unit] = state
		local combat_ability = make_item_ability("broker_ability_stimm_field")
		_weapon_templates.broker_stimm_field = {
			action_inputs = {
				ability_pressed = {},
				ability_released = {},
				unwield_to_previous = {},
				wield = {},
			},
		}

		local function tick(dt)
			_mock_time = _mock_time + dt
			ItemFallback.try_queue_item(
				unit,
				mock_unit_data_extension,
				mock_ability_extension,
				state,
				_mock_time,
				combat_ability,
				{}
			)
		end

		tick(0)
		assert.same(
			{ component = "weapon_action", input = "wield", raw_input = "combat_ability_pressed" },
			_queued_inputs[1]
		)

		_inventory_component.wielded_slot = "slot_combat_ability"
		_weapon_action_component.template_name = "broker_stimm_field"
		tick(0.05)
		assert.equals("press_release", state.item_profile_name)
		assert.equals("ability_pressed", _queued_inputs[#_queued_inputs].input)
		assert.equals("waiting_followup", state.item_stage)

		local locked, locked_ability, reason = ItemFallback.should_lock_weapon_switch(unit)
		assert.is_true(locked)
		assert.equals("broker_ability_stimm_field", locked_ability)
		assert.equals("sequence", reason)

		tick(0.6)
		assert.equals("ability_released", _queued_inputs[#_queued_inputs].input)
		assert.equals("waiting_unwield", state.item_stage)
		assert.is_true(ItemFallback.should_lock_weapon_switch(unit))

		_last_charge_event_by_unit[unit] = { ability_name = "broker_ability_stimm_field", fixed_t = _mock_time + 0.3 }
		tick(0.3)
		assert.is_false(ItemFallback.should_lock_weapon_switch(unit))

		_inventory_component.wielded_slot = "slot_primary"
		_weapon_action_component.template_name = "dummy_primary"
		tick(0.05)
		assert.equals("waiting_charge_confirmation", state.item_stage)
		tick(0.01)
		assert.is_nil(state.item_stage)
		assert.equals(1, state.item_profile_index_by_key["broker_ability_stimm_field:broker_stimm_field"])
	end)

	describe("Chordclaw", function()
		-- cryptic_abilities.lua:142-155: the ability carries both an ability template and the
		-- transonic claw item.
		local function make_chordclaw()
			return {
				name = "cryptic_chordclaw",
				ability_template = "cryptic_chordclaw",
				inventory_item_name = "content/items/weapons/player/melee/transonic_claw_p1_m1",
			}
		end

		-- Mirrors the cryptic_transonic_claw.lua:41-117 action_inputs the profiles use.
		local function install_claw_template()
			_weapon_templates.cryptic_transonic_claw = {
				action_inputs = {
					instant_ability_use = {},
					lunge_aim_end = {},
					unwield_to_previous = {},
					wield = {},
				},
			}
		end

		local function make_tick(state, combat_ability)
			return function(dt)
				_mock_time = _mock_time + dt
				ItemFallback.try_queue_item(
					unit,
					mock_unit_data_extension,
					mock_ability_extension,
					state,
					_mock_time,
					combat_ability,
					{}
				)
			end
		end

		it("wields the claw, strikes with instant_ability_use and lets the claw exit on its own", function()
			-- action_wield chains instant_ability_use -> action_instant_use -> the activation that
			-- spends the charge (cryptic_transonic_claw.lua:355-369, :457-511); attack_chain_end
			-- then unwields to the previous slot.
			local state = {}
			_fallback_state_by_unit[unit] = state
			install_claw_template()
			local tick = make_tick(state, make_chordclaw())

			tick(0)
			assert.same(
				{ component = "weapon_action", input = "wield", raw_input = "combat_ability_pressed" },
				_queued_inputs[1]
			)

			_inventory_component.wielded_slot = "slot_combat_ability"
			_weapon_action_component.template_name = "cryptic_transonic_claw"
			tick(0.05)
			assert.equals("chordclaw_instant", state.item_profile_name)
			assert.equals("instant_ability_use", _queued_inputs[#_queued_inputs].input)
			assert.equals("waiting_unwield", state.item_stage)

			local locked, locked_ability, reason = ItemFallback.should_lock_weapon_switch(unit)
			assert.is_true(locked)
			assert.equals("cryptic_chordclaw", locked_ability)
			assert.equals("sequence", reason)

			_last_charge_event_by_unit[unit] = { ability_name = "cryptic_chordclaw", fixed_t = _mock_time + 0.1 }
			tick(0.1)
			assert.is_false(ItemFallback.should_lock_weapon_switch(unit))

			local queued_before_exit = #_queued_inputs
			_inventory_component.wielded_slot = "slot_primary"
			_weapon_action_component.template_name = "dummy_primary"
			tick(1.0)
			assert.equals("waiting_charge_confirmation", state.item_stage)
			assert.equals(queued_before_exit, #_queued_inputs)
			tick(0.01)
			assert.is_nil(state.item_stage)
		end)

		it("unwields a claw stuck in lunge aim and retries with lunge_aim_end", function()
			-- A missed instant window leaves action_lunge_aim running until lunge_aim_end
			-- (cryptic_transonic_claw.lua:371-409).
			local state = {}
			_fallback_state_by_unit[unit] = state
			install_claw_template()
			local tick = make_tick(state, make_chordclaw())

			tick(0)
			_inventory_component.wielded_slot = "slot_combat_ability"
			_weapon_action_component.template_name = "cryptic_transonic_claw"
			tick(0.05)
			assert.equals("chordclaw_instant", state.item_profile_name)

			tick(2.0)
			assert.equals("unwield_to_previous", _queued_inputs[#_queued_inputs].input)
			assert.equals("waiting_charge_confirmation", state.item_stage)

			_inventory_component.wielded_slot = "slot_primary"
			_weapon_action_component.template_name = "dummy_primary"
			tick(1.5)
			assert.is_nil(state.item_stage)

			tick(1.0)
			assert.equals("wield", _queued_inputs[#_queued_inputs].input)
			_inventory_component.wielded_slot = "slot_combat_ability"
			_weapon_action_component.template_name = "cryptic_transonic_claw"
			tick(0.05)
			assert.equals("chordclaw_charge", state.item_profile_name)
			assert.equals("waiting_start", state.item_stage)
			tick(0.25)
			assert.equals("lunge_aim_end", _queued_inputs[#_queued_inputs].input)
		end)
	end)

	describe("Sisters banner and buff drone", function()
		-- Mirrors the dauntless_banner.lua:96-173 / dauntless_area_buff_drone.lua:96-178
		-- action_inputs the place profiles use.
		local function install_place_template(name)
			_weapon_templates[name] = {
				action_inputs = {
					place_aim_start = {},
					place_aim_end = {},
					no_running_action_unwield_to_previous = {},
					unwield_to_previous = {},
				},
			}
		end

		for _, case in ipairs({
			{ name = "dauntless_banner", wield_s = 1.1 },
			{ name = "dauntless_buff_drone", wield_s = 0.3 },
		}) do
			it("places the " .. case.name .. " only after the wield chains into the aim dummy", function()
				local state = {}
				_fallback_state_by_unit[unit] = state
				install_place_template(case.name)
				local combat_ability = make_item_ability(case.name)
				local function tick(dt)
					_mock_time = _mock_time + dt
					ItemFallback.try_queue_item(
						unit,
						mock_unit_data_extension,
						mock_ability_extension,
						state,
						_mock_time,
						combat_ability,
						{}
					)
				end

				tick(0)
				_inventory_component.wielded_slot = "slot_combat_ability"
				_weapon_action_component.template_name = case.name
				tick(0.05)
				tick(case.wield_s)
				assert.equals(1, #_queued_inputs, "place_aim_end before the aim dummy is dropped")

				tick(0.25)
				assert.equals("place_aim_end", _queued_inputs[2].input)
				assert.is_true(ItemFallback.should_lock_weapon_switch(unit), "a switch would cancel the placement")

				_last_charge_event_by_unit[unit] = { ability_name = case.name, fixed_t = _mock_time + 0.1 }
				tick(0.3)
				_inventory_component.wielded_slot = "slot_primary"
				_weapon_action_component.template_name = "dummy_primary"
				tick(0.6)
				tick(0.01)
				assert.equals(2, #_queued_inputs, "the weapon unwields itself")
				assert.is_nil(state.item_stage)
			end)
		end

		it("sends bots down the remote-player placement path and leaves humans alone", function()
			-- action_place_predicted_unit.lua:63-77 projects through the player's camera unless
			-- the player is remote; bots have no viewport for it.
			local function place_unit(action)
				local player = action._player
				return player.remote and ("remote:" .. player:peer_id()) or "camera"
			end
			-- HumanPlayer/BotPlayer carry no remote field (human_player.lua:6-35).
			local function make_player(human)
				return {
					is_human_controlled = function()
						return human
					end,
					peer_id = function()
						return "peer_1"
					end,
				}
			end

			local bot_player = make_player(false)
			local bot_action = { _player = bot_player, _player_unit = unit }
			assert.equals("remote:peer_1", ItemFallback.on_place_predicted_unit(place_unit, bot_action, 1, 1))
			assert.equals(bot_player, bot_action._player, "the action keeps its real player afterwards")

			local human_action = { _player = make_player(true), _player_unit = "human_unit" }
			assert.equals("camera", ItemFallback.on_place_predicted_unit(place_unit, human_action, 1, 1))
		end)
	end)

	it("does not queue its own unwield after the engine exits a confirmed force-field cast", function()
		-- action_place_force_field has unwield_slot = true and total_time = 0.6
		-- (force_field_weapon_template_generator.lua:207-217); the engine wields the previous
		-- slot well inside the 1.6 s unwield wait.
		local state = {}
		_fallback_state_by_unit[unit] = state
		local combat_ability = make_item_ability("psyker_force_field")

		install_force_field_templates()
		_inventory_component.wielded_slot = "slot_combat_ability"
		_weapon_action_component.template_name = "psyker_force_field"

		local function tick(dt)
			_mock_time = _mock_time + dt
			ItemFallback.try_queue_item(
				unit,
				mock_unit_data_extension,
				mock_ability_extension,
				state,
				_mock_time,
				combat_ability,
				{}
			)
		end

		tick(0)
		tick(0.01)
		tick(0.1)
		assert.equals("waiting_followup", state.item_stage)
		tick(0.4)
		assert.equals("waiting_unwield", state.item_stage)
		assert.is_true(ItemFallback.should_lock_weapon_switch(unit))

		_last_charge_event_by_unit[unit] = { ability_name = "psyker_force_field", fixed_t = _mock_time + 0.05 }
		tick(0.1)
		assert.equals("waiting_unwield", state.item_stage)
		assert.is_false(ItemFallback.should_lock_weapon_switch(unit))

		_inventory_component.wielded_slot = "slot_primary"
		_weapon_action_component.template_name = "dummy_primary"
		tick(2)
		assert.equals("waiting_charge_confirmation", state.item_stage)
		for i = 1, #_queued_inputs do
			assert.not_equals("unwield_to_previous", _queued_inputs[i].input)
		end

		tick(0.01)
		assert.is_nil(state.item_stage)
		assert.equals(1, state.item_profile_index_by_key["psyker_force_field:psyker_force_field"])
	end)

	it("treats an engine exit before the followup as success once the charge is confirmed", function()
		local state = {}
		_fallback_state_by_unit[unit] = state
		local combat_ability = make_item_ability("psyker_force_field")

		install_force_field_templates()
		_inventory_component.wielded_slot = "slot_combat_ability"
		_weapon_action_component.template_name = "psyker_force_field"

		local function tick(dt)
			_mock_time = _mock_time + dt
			ItemFallback.try_queue_item(
				unit,
				mock_unit_data_extension,
				mock_ability_extension,
				state,
				_mock_time,
				combat_ability,
				{}
			)
		end

		tick(0)
		tick(0.01)
		tick(0.1)
		assert.equals("waiting_followup", state.item_stage)
		local queued_before_exit = #_queued_inputs

		_last_charge_event_by_unit[unit] = { ability_name = "psyker_force_field", fixed_t = _mock_time + 0.01 }
		_inventory_component.wielded_slot = "slot_primary"
		_weapon_action_component.template_name = "dummy_primary"
		tick(0.05)

		assert.equals("waiting_charge_confirmation", state.item_stage)
		assert.equals(queued_before_exit, #_queued_inputs)
		assert.equals(1, state.item_profile_index_by_key["psyker_force_field:psyker_force_field"])
		assert.is_not_nil(find_log("left combat-ability slot after charge consume"))

		tick(0.01)
		assert.is_nil(state.item_stage)
		assert.equals(1, state.item_profile_index_by_key["psyker_force_field:psyker_force_field"])
	end)

	it("schedule_retry resets active stage and keeps the earliest retry time", function()
		_fallback_state_by_unit[unit] = {
			item_stage = "waiting_start",
			item_ability_name = "zealot_relic",
			next_try_t = 12,
		}

		ItemFallback.schedule_retry(unit, _mock_time, 0.6)
		ItemFallback.schedule_retry(unit, _mock_time, 1.2)

		assert.is_nil(_fallback_state_by_unit[unit].item_stage)
		assert.equals(10.6, _fallback_state_by_unit[unit].next_try_t)
	end)

	it("does not lock sequence weapon switch while interaction is pending", function()
		_inventory_component.wielded_slot = "slot_combat_ability"
		_interaction_component.target_unit = "medicae_station"
		_fallback_state_by_unit[unit] = {
			item_stage = "waiting_unwield",
			item_ability_name = "psyker_force_field",
		}

		local should_lock = ItemFallback.should_lock_weapon_switch(unit)

		assert.is_false(should_lock)
	end)

	it("fast-retries when another locked slot blocks combat-ability wield", function()
		local state = {}
		local combat_ability = make_item_ability("zealot_relic")

		_query_weapon_switch_lock = function()
			return true, "veteran_frag_grenade", "sequence", "slot_grenade_ability"
		end

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		assert.is_nil(state.item_stage)
		assert.equals(10.35, state.next_try_t)
		assert.equals(0, #_queued_inputs)
		assert.is_not_nil(find_log("fallback item blocked zealot_relic (slot locked by veteran_frag_grenade sequence)"))
		assert.same({
			t = 10,
			event = "blocked",
			bot = 5,
			ability = "zealot_relic",
			rule = "zealot_relic_hazard",
			stage = nil,
			profile = nil,
			attempt_id = nil,
			reason = "slot_locked",
			blocked_by = "veteran_frag_grenade",
			lock_reason = "sequence",
			held_slot = "slot_grenade_ability",
		}, _events[1])
		assert.matches("fallback_item_slot_locked:zealot_relic:bot_unit_1", _debug_logs[1].key, 1, true)
	end)

	it("defers a new attempt while a grenade sequence holds the bot", function()
		-- Run 4 (2026-10-11): a relic wield queued during a knives throw was swallowed by the
		-- grenade's weapon-switch block and the relic attempt timed out.
		local state = {}
		local combat_ability = make_item_ability("zealot_relic")

		_grenade_sequence_active = function(unit_arg)
			return unit_arg == unit, "zealot_throwing_knives"
		end

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		assert.is_nil(state.item_stage)
		assert.equals(0, #_queued_inputs)
		assert.is_not_nil(
			find_log("fallback item blocked zealot_relic (grenade sequence active for zealot_throwing_knives)")
		)
	end)

	it("fast-retries when another locked slot blocks waiting_wield confirmation", function()
		local state = {
			item_stage = "waiting_wield",
			item_wield_deadline_t = 12,
			item_rule = "psyker_force_field_hazard",
		}
		local combat_ability = make_item_ability("psyker_force_field")

		_query_weapon_switch_lock = function()
			return true, "veteran_frag_grenade", "sequence", "slot_grenade_ability"
		end

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		assert.is_nil(state.item_stage)
		assert.equals(10.35, state.next_try_t)
		assert.same({
			t = 10,
			event = "blocked",
			bot = 5,
			ability = "psyker_force_field",
			rule = "psyker_force_field_hazard",
			stage = "waiting_wield",
			profile = nil,
			attempt_id = nil,
			reason = "slot_locked",
			blocked_by = "veteran_frag_grenade",
			lock_reason = "sequence",
			held_slot = "slot_grenade_ability",
		}, _events[1])
		assert.is_not_nil(
			find_log("fallback item blocked psyker_force_field (slot locked by veteran_frag_grenade sequence)")
		)
	end)

	it("retries and rotates when combat-ability wield is lost before followup", function()
		local state = {}
		local combat_ability = make_item_ability("psyker_force_field")

		install_force_field_templates()
		_inventory_component.wielded_slot = "slot_combat_ability"
		_weapon_action_component.template_name = "psyker_force_field"

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_wield", state.item_stage)

		_mock_time = _mock_time + 0.01
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_start", state.item_stage)

		_mock_time = _mock_time + 0.1
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_followup", state.item_stage)

		_inventory_component.wielded_slot = "slot_primary"
		_mock_time = _mock_time + 0.1
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		assert.is_nil(state.item_stage)
		assert.equals(_mock_time + 1, state.next_try_t)
		assert.equals(2, state.item_profile_index_by_key["psyker_force_field:psyker_force_field"])
	end)

	it("retries when combat-ability wield is lost before start", function()
		local state = {}
		local combat_ability = make_item_ability("psyker_force_field")

		install_force_field_templates()
		_inventory_component.wielded_slot = "slot_combat_ability"
		_weapon_action_component.template_name = "psyker_force_field"

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_wield", state.item_stage)

		_mock_time = _mock_time + 0.01
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_start", state.item_stage)

		_inventory_component.wielded_slot = "slot_primary"
		_mock_time = _mock_time + 0.01
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		assert.is_nil(state.item_stage)
		assert.equals(_mock_time + 1, state.next_try_t)
	end)

	it("rotates force-field profile after charge-confirm timeout and uses instant variant next", function()
		local state = {}
		local combat_ability = make_item_ability("psyker_force_field")

		install_force_field_templates()
		_inventory_component.wielded_slot = "slot_combat_ability"
		_weapon_action_component.template_name = "psyker_force_field"

		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_wield", state.item_stage)

		_mock_time = _mock_time + 0.01
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("force_field_regular", state.item_profile_name)
		assert.equals("waiting_start", state.item_stage)

		_mock_time = _mock_time + 0.1
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		_mock_time = _mock_time + 0.4
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		_mock_time = _mock_time + 1.7
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)

		assert.equals("waiting_charge_confirmation", state.item_stage)

		_mock_time = _mock_time + 2.3
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.is_nil(state.item_stage)
		assert.equals(2, state.item_profile_index_by_key["psyker_force_field:psyker_force_field"])

		_mock_time = state.next_try_t
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("waiting_wield", state.item_stage)

		_mock_time = _mock_time + 0.01
		ItemFallback.try_queue_item(
			unit,
			mock_unit_data_extension,
			mock_ability_extension,
			state,
			_mock_time,
			combat_ability,
			{}
		)
		assert.equals("force_field_instant", state.item_profile_name)
	end)

	describe("on_state_change_finish", function()
		local original_schedule_retry
		local scheduled

		before_each(function()
			original_schedule_retry = ItemFallback.schedule_retry
			scheduled = nil
			ItemFallback.schedule_retry = function(unit_arg, fixed_t_arg, window_arg)
				scheduled = {
					unit = unit_arg,
					fixed_t = fixed_t_arg,
					window = window_arg,
				}
			end
		end)

		after_each(function()
			ItemFallback.schedule_retry = original_schedule_retry
		end)

		it("chains original func then schedules retry when a bot combat ability state transition fails", function()
			local called_order = {}
			local orig_func = function()
				called_order[#called_order + 1] = "orig"
			end

			ItemFallback.schedule_retry = function(unit_arg, fixed_t_arg, window_arg)
				scheduled = {
					unit = unit_arg,
					fixed_t = fixed_t_arg,
					window = window_arg,
				}
				called_order[#called_order + 1] = "retry"
			end

			local self = {
				_ability_type = "combat_ability",
				_action_settings = { consume_ability_usage_cost = true },
				_player = {
					is_human_controlled = function()
						return false
					end,
				},
				_player_unit = "unit_stub",
				_wanted_state_name = "stunned",
				_character_sate_component = { state_name = "walking" },
			}

			ItemFallback.on_state_change_finish(orig_func, self, "interrupted", nil, 100, 0.1)

			assert.same({ "orig", "retry" }, called_order)
			assert.equals("unit_stub", scheduled.unit)
			assert.equals(42, scheduled.fixed_t)
			assert.equals(0.35, scheduled.window)
		end)

		it("does not schedule retry when human-controlled", function()
			local self = {
				_ability_type = "combat_ability",
				_action_settings = { consume_ability_usage_cost = true },
				_player = {
					is_human_controlled = function()
						return true
					end,
				},
				_player_unit = "unit_stub",
				_wanted_state_name = "stunned",
				_character_sate_component = { state_name = "walking" },
			}

			ItemFallback.on_state_change_finish(function() end, self, "interrupted", nil, 100, 0.1)

			assert.is_nil(scheduled)
		end)

		it("does not schedule retry when state transition succeeded", function()
			local self = {
				_ability_type = "combat_ability",
				_action_settings = { consume_ability_usage_cost = true },
				_player = {
					is_human_controlled = function()
						return false
					end,
				},
				_player_unit = "unit_stub",
				_wanted_state_name = "walking",
				_character_sate_component = { state_name = "walking" },
			}

			ItemFallback.on_state_change_finish(function() end, self, "finished", nil, 100, 0.1)

			assert.is_nil(scheduled)
		end)

		it("does not schedule retry for non-combat ability type", function()
			local self = {
				_ability_type = "grenade_ability",
				_action_settings = { consume_ability_usage_cost = true },
				_player = {
					is_human_controlled = function()
						return false
					end,
				},
				_player_unit = "unit_stub",
				_wanted_state_name = "stunned",
				_character_sate_component = { state_name = "walking" },
			}

			ItemFallback.on_state_change_finish(function() end, self, "interrupted", nil, 100, 0.1)

			assert.is_nil(scheduled)
		end)

		it("does not schedule retry when the action does not consume its usage cost", function()
			local self = {
				_ability_type = "combat_ability",
				_action_settings = { consume_ability_usage_cost = false },
				_player = {
					is_human_controlled = function()
						return false
					end,
				},
				_player_unit = "unit_stub",
				_wanted_state_name = "stunned",
				_character_sate_component = { state_name = "walking" },
			}

			ItemFallback.on_state_change_finish(function() end, self, "interrupted", nil, 100, 0.1)

			assert.is_nil(scheduled)
		end)
	end)
end)

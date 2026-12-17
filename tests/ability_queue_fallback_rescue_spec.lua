local H = require("tests.ability_queue_helper")
local S = H.state
local test_helper = H.test_helper
local SharedRules = H.SharedRules
local AbilityQueue = H.AbilityQueue
local make_perf_stub = H.make_perf_stub
local make_meta_data_stub = H.make_meta_data_stub
local restore_globals = H.restore_globals

describe("ability_queue", function()
	after_each(function()
		restore_globals()
	end)

	describe("template fallback fast paths", function()
		it("validates fallback rescue geometry before mutating aim", function()
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

			local queued_inputs = 0
			local call_order = {}
			local ally_pos = { x = 18, y = -4, z = 0 }
			local validated
			local bot_unit_input = test_helper.make_bot_unit_input({
				set_aiming = function()
					call_order[#call_order + 1] = "set_aiming"
				end,
				set_aim_position = function(_, position)
					call_order[#call_order + 1] = "set_aim_position"
					assert.same(ally_pos, position)
				end,
			})
			local input_extension = test_helper.make_player_input_extension({
				bot_unit_input = bot_unit_input,
			})
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
				action_input_is_currently_valid = function()
					return true
				end,
			})
			local action_input_extension = test_helper.make_player_action_input_extension({
				bot_queue_action_input = function()
					call_order[#call_order + 1] = "bot_queue_action_input"
					queued_inputs = queued_inputs + 1
				end,
				action_input_parsers = {
					combat_ability_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							ogryn_charge = {
								charge_pressed = {},
							},
						},
					},
				},
			})
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "ogryn_charge" },
			})

			_G.POSITION_LOOKUP = {
				ally_unit = ally_pos,
			}
			_G.ScriptUnit = {
				has_extension = function(_, system_name)
					if system_name == "unit_data_system" then
						return unit_data_extension
					end
					if system_name == "ability_system" then
						return ability_extension
					end
					if system_name == "action_input_system" then
						return action_input_extension
					end
					if system_name == "input_system" then
						return input_extension
					end
					return nil
				end,
				extension = function(_, system_name)
					if system_name == "ability_system" then
						return ability_extension
					end
					if system_name == "action_input_system" then
						return action_input_extension
					end
					return nil
				end,
			}
			rawset(_G, "require", function(path)
				if path == "scripts/settings/ability/ability_templates/ability_templates" then
					return {
						ogryn_charge = {
							ability_meta_data = {
								activation = { action_input = "charge_pressed" },
							},
						},
					}
				end
				if path == "scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions" then
					return {}
				end
				return S.saved_require(path)
			end)

			AbilityQueue.init({
				mod = { echo = function() end, dump = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 10
				end,
				equipped_combat_ability = function()
					return ability_extension, { name = "ogryn_charge" }
				end,
				equipped_combat_ability_name = function()
					return "ogryn_charge"
				end,
				is_suppressed = function()
					return false
				end,
				fallback_state_by_unit = {},
				fallback_queue_dumped_by_key = {},
				DEBUG_SKIP_RELIC_LOG_INTERVAL_S = 20,
				shared_rules = SharedRules,
			})
			AbilityQueue.wire({
				Heuristics = {
					resolve_decision = function()
						return true, "ogryn_charge_ally_aid", { num_nearby = 1 }
					end,
				},
				MetaData = make_meta_data_stub(),
				ItemFallback = {
					try_queue_item = function() end,
					reset_item_sequence_state = function() end,
				},
				Debug = {
					bot_slot_for_unit = function()
						return 1
					end,
					context_snapshot = function(context)
						return context
					end,
					fallback_state_snapshot = function(state)
						return state
					end,
				},
				EventLog = {
					is_enabled = function()
						return false
					end,
				},
				EngagementLeash = {
					is_movement_ability = function()
						return false
					end,
				},
				ChargeNavValidation = {
					should_validate = function(template_name)
						return template_name == "ogryn_charge"
					end,
					validate = function(unit, template_name, source, opts)
						call_order[#call_order + 1] = "validate"
						validated = {
							unit = unit,
							template_name = template_name,
							source = source,
							target_position = opts and opts.target_position or nil,
						}
						return true
					end,
				},
				TeamCooldown = {
					is_suppressed = function()
						return false
					end,
				},
				CombatAbilityIdentity = {
					resolve = function()
						return nil
					end,
				},
				HumanLikeness = {
					should_bypass_ability_jitter = function()
						return true
					end,
				},
				is_combat_template_enabled = function()
					return true
				end,
			})

			AbilityQueue.try_queue("bot_unit", {
				perception = {
					target_ally = "ally_unit",
				},
			})

			assert.equals(1, queued_inputs)
			assert.same({
				unit = "bot_unit",
				template_name = "ogryn_charge",
				source = "fallback",
				target_position = ally_pos,
			}, validated)
			assert.same({
				"validate",
				"set_aiming",
				"set_aim_position",
				"bot_queue_action_input",
			}, call_order)
		end)

		it("does not mutate rescue aim when fallback launch validation fails", function()
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

			local queued_inputs = 0
			local call_order = {}
			local ally_pos = { x = 18, y = -4, z = 0 }
			local bot_unit_input = test_helper.make_bot_unit_input({
				set_aiming = function()
					call_order[#call_order + 1] = "set_aiming"
				end,
				set_aim_position = function()
					call_order[#call_order + 1] = "set_aim_position"
				end,
			})
			local input_extension = test_helper.make_player_input_extension({
				bot_unit_input = bot_unit_input,
			})
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
				action_input_is_currently_valid = function()
					return true
				end,
			})
			local action_input_extension = test_helper.make_player_action_input_extension({
				bot_queue_action_input = function()
					call_order[#call_order + 1] = "bot_queue_action_input"
					queued_inputs = queued_inputs + 1
				end,
				action_input_parsers = {
					combat_ability_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							ogryn_charge = {
								charge_pressed = {},
							},
						},
					},
				},
			})
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "ogryn_charge" },
			})

			_G.POSITION_LOOKUP = {
				ally_unit = ally_pos,
			}
			_G.ScriptUnit = {
				has_extension = function(_, system_name)
					if system_name == "unit_data_system" then
						return unit_data_extension
					end
					if system_name == "ability_system" then
						return ability_extension
					end
					if system_name == "action_input_system" then
						return action_input_extension
					end
					if system_name == "input_system" then
						return input_extension
					end
					return nil
				end,
				extension = function(_, system_name)
					if system_name == "ability_system" then
						return ability_extension
					end
					if system_name == "action_input_system" then
						return action_input_extension
					end
					return nil
				end,
			}
			rawset(_G, "require", function(path)
				if path == "scripts/settings/ability/ability_templates/ability_templates" then
					return {
						ogryn_charge = {
							ability_meta_data = {
								activation = { action_input = "charge_pressed" },
							},
						},
					}
				end
				if path == "scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions" then
					return {}
				end
				return S.saved_require(path)
			end)

			AbilityQueue.init({
				mod = { echo = function() end, dump = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 10
				end,
				equipped_combat_ability = function()
					return ability_extension, { name = "ogryn_charge" }
				end,
				equipped_combat_ability_name = function()
					return "ogryn_charge"
				end,
				is_suppressed = function()
					return false
				end,
				fallback_state_by_unit = {},
				fallback_queue_dumped_by_key = {},
				DEBUG_SKIP_RELIC_LOG_INTERVAL_S = 20,
				shared_rules = SharedRules,
			})
			AbilityQueue.wire({
				Heuristics = {
					resolve_decision = function()
						return true, "ogryn_charge_ally_aid", { num_nearby = 1 }
					end,
				},
				MetaData = make_meta_data_stub(),
				ItemFallback = {
					try_queue_item = function() end,
					reset_item_sequence_state = function() end,
				},
				Debug = {
					bot_slot_for_unit = function()
						return 1
					end,
					context_snapshot = function(context)
						return context
					end,
					fallback_state_snapshot = function(state)
						return state
					end,
				},
				EventLog = {
					is_enabled = function()
						return false
					end,
				},
				EngagementLeash = {
					is_movement_ability = function()
						return false
					end,
				},
				ChargeNavValidation = {
					should_validate = function(template_name)
						return template_name == "ogryn_charge"
					end,
					validate = function(unit, template_name, source, opts)
						call_order[#call_order + 1] = "validate"
						assert.equals("bot_unit", unit)
						assert.equals("ogryn_charge", template_name)
						assert.equals("fallback", source)
						assert.same(ally_pos, opts and opts.target_position or nil)
						return false, "ray_blocked"
					end,
				},
				TeamCooldown = {
					is_suppressed = function()
						return false
					end,
				},
				CombatAbilityIdentity = {
					resolve = function()
						return nil
					end,
				},
				HumanLikeness = {
					should_bypass_ability_jitter = function()
						return true
					end,
				},
				is_combat_template_enabled = function()
					return true
				end,
			})

			AbilityQueue.try_queue("bot_unit", {
				perception = {
					target_ally = "ally_unit",
				},
			})

			assert.equals(0, queued_inputs)
			assert.same({ "validate" }, call_order)
		end)

		it("records breakdown buckets for the template fallback path", function()
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

			local perf = make_perf_stub()
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
				action_input_is_currently_valid = function()
					return true
				end,
			})
			local action_input_extension = test_helper.make_player_action_input_extension({
				bot_queue_action_input = function() end,
				action_input_parsers = {
					combat_ability_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							psyker_shout = {
								shout_pressed = {},
							},
						},
					},
				},
			})
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "psyker_shout" },
			})

			_G.ScriptUnit = {
				has_extension = function(_, system_name)
					if system_name == "unit_data_system" then
						return unit_data_extension
					end
					if system_name == "ability_system" then
						return ability_extension
					end
					if system_name == "action_input_system" then
						return action_input_extension
					end
					return nil
				end,
				extension = function(_, system_name)
					if system_name == "action_input_system" then
						return action_input_extension
					end
					return nil
				end,
			}
			rawset(_G, "require", function(path)
				if path == "scripts/settings/ability/ability_templates/ability_templates" then
					return {
						psyker_shout = {
							ability_meta_data = {
								activation = { action_input = "shout_pressed" },
							},
						},
					}
				end
				if path == "scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions" then
					return {}
				end
				return S.saved_require(path)
			end)

			AbilityQueue.init({
				mod = { echo = function() end, dump = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 10
				end,
				equipped_combat_ability = function()
					return ability_extension, { name = "psyker_shout" }
				end,
				equipped_combat_ability_name = function()
					return "psyker_shout"
				end,
				is_suppressed = function()
					return false
				end,
				fallback_state_by_unit = {},
				fallback_queue_dumped_by_key = {},
				DEBUG_SKIP_RELIC_LOG_INTERVAL_S = 20,
				shared_rules = SharedRules,
				perf = perf,
			})
			AbilityQueue.wire({
				Heuristics = {
					resolve_decision = function()
						return true, "test_rule", { num_nearby = 2 }
					end,
				},
				MetaData = make_meta_data_stub(),
				ItemFallback = {
					try_queue_item = function() end,
					reset_item_sequence_state = function() end,
				},
				Debug = {
					bot_slot_for_unit = function()
						return 1
					end,
					context_snapshot = function(context)
						return context
					end,
					fallback_state_snapshot = function(state)
						return state
					end,
				},
				EventLog = {
					is_enabled = function()
						return false
					end,
				},
				EngagementLeash = {
					is_movement_ability = function()
						return false
					end,
				},
				TeamCooldown = {
					is_suppressed = function()
						return false
					end,
				},
				CombatAbilityIdentity = {
					resolve = function()
						return nil
					end,
				},
				HumanLikeness = {
					should_bypass_ability_jitter = function()
						return true
					end,
				},
				is_combat_template_enabled = function()
					return true
				end,
			})

			AbilityQueue.try_queue("bot_unit", {})

			assert.same({
				ability_queue_template_setup = true,
				ability_queue_input_validation = true,
				ability_queue_decision = true,
				ability_queue_queue = true,
			}, {
				ability_queue_template_setup = perf.calls[1]
						and perf.calls[1].tag == "ability_queue.template_setup"
						and perf.calls[1].include_total == false
					or false,
				ability_queue_input_validation = perf.calls[2]
						and perf.calls[2].tag == "ability_queue.input_validation"
						and perf.calls[2].include_total == false
					or false,
				ability_queue_decision = perf.calls[3]
						and perf.calls[3].tag == "ability_queue.decision"
						and perf.calls[3].include_total == false
					or false,
				ability_queue_queue = perf.calls[4]
						and perf.calls[4].tag == "ability_queue.queue"
						and perf.calls[4].include_total == false
					or false,
			})
		end)

		it("records a separate breakdown bucket for delegated item fallback", function()
			S.saved_script_unit = _G.ScriptUnit

			local perf = make_perf_stub()
			local delegated = 0
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
			})
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "none" },
			})

			_G.ScriptUnit = {
				has_extension = function(_, system_name)
					if system_name == "unit_data_system" then
						return unit_data_extension
					end
					if system_name == "ability_system" then
						return ability_extension
					end
					return nil
				end,
			}

			AbilityQueue.init({
				mod = { echo = function() end, dump = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 10
				end,
				equipped_combat_ability = function()
					return ability_extension, { name = "zealot_relic" }
				end,
				equipped_combat_ability_name = function()
					return "zealot_relic"
				end,
				is_suppressed = function()
					return false
				end,
				fallback_state_by_unit = {},
				fallback_queue_dumped_by_key = {},
				DEBUG_SKIP_RELIC_LOG_INTERVAL_S = 20,
				shared_rules = SharedRules,
				perf = perf,
			})
			AbilityQueue.wire({
				Heuristics = {
					resolve_decision = function()
						error("should not reach heuristics")
					end,
				},
				MetaData = make_meta_data_stub(),
				ItemFallback = {
					try_queue_item = function()
						delegated = delegated + 1
					end,
					reset_item_sequence_state = function() end,
				},
				Debug = {
					bot_slot_for_unit = function()
						return 1
					end,
					context_snapshot = function(context)
						return context
					end,
					fallback_state_snapshot = function(state)
						return state
					end,
				},
				EventLog = {
					is_enabled = function()
						return false
					end,
				},
				EngagementLeash = {
					is_movement_ability = function()
						return false
					end,
				},
			})

			AbilityQueue.try_queue("bot_unit", {})

			assert.equals(1, delegated)
			assert.same({
				tag = "ability_queue.item_fallback",
				include_total = false,
			}, perf.calls[1])
		end)
	end)
end)

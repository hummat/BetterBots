local H = require("tests.ability_queue_helper")
local S = H.state
local test_helper = H.test_helper
local SharedRules = H.SharedRules
local AbilityQueue = H.AbilityQueue
local make_meta_data_stub = H.make_meta_data_stub
local restore_globals = H.restore_globals

describe("ability_queue", function()
	after_each(function()
		restore_globals()
	end)

	describe("template fallback fast paths", function()
		it("defers a new combat ability while a grenade sequence is active", function()
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

			local decision_calls = 0
			local queued_inputs = 0
			local debug_messages = {}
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
					queued_inputs = queued_inputs + 1
				end,
				action_input_parsers = {
					combat_ability_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							ogryn_gunlugger_stance = {
								stance_pressed = {},
							},
						},
					},
				},
			})
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "ogryn_gunlugger_stance" },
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
						ogryn_gunlugger_stance = {
							ability_meta_data = {
								activation = { action_input = "stance_pressed" },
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
				debug_log = function(_, _, message)
					debug_messages[#debug_messages + 1] = message
				end,
				debug_enabled = function()
					return true
				end,
				fixed_time = function()
					return 10
				end,
				equipped_combat_ability = function()
					return ability_extension, { name = "ogryn_ranged_stance" }
				end,
				equipped_combat_ability_name = function()
					return "ogryn_ranged_stance"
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
						decision_calls = decision_calls + 1
						return true, "ogryn_gunlugger_stance_close", { num_nearby = 3 }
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
				is_combat_template_enabled = function()
					return true
				end,
				is_grenade_sequence_active = function(unit)
					return unit == "bot_unit", "ogryn_grenade_friend_rock"
				end,
			})

			AbilityQueue.try_queue("bot_unit", {})

			assert.equals(0, decision_calls)
			assert.equals(0, queued_inputs)
			assert.equals(
				"fallback ability blocked: grenade sequence active for ogryn_grenade_friend_rock",
				debug_messages[1]
			)
		end)

		it("skips heuristic dispatch while combat ability is not usable", function()
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

			local decision_calls = 0
			local queued_inputs = 0
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function(_, ability_type)
					return ability_type ~= "combat_ability"
				end,
				action_input_is_currently_valid = function()
					return true
				end,
			})
			local action_input_extension = test_helper.make_player_action_input_extension({
				bot_queue_action_input = function()
					queued_inputs = queued_inputs + 1
				end,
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

			local state_by_unit = {}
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
				fallback_state_by_unit = state_by_unit,
				fallback_queue_dumped_by_key = {},
				DEBUG_SKIP_RELIC_LOG_INTERVAL_S = 20,
				shared_rules = SharedRules,
			})
			AbilityQueue.wire({
				Heuristics = {
					resolve_decision = function()
						decision_calls = decision_calls + 1
						return true, "test_rule", { num_nearby = 3 }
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
				is_combat_template_enabled = function()
					return true
				end,
			})

			AbilityQueue.try_queue("bot_unit", {})

			assert.equals(0, decision_calls)
			assert.equals(0, queued_inputs)
		end)

		it("fails closed instead of erroring when the action_input_system extension is missing", function()
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

			local queued_inputs = 0
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
				action_input_is_currently_valid = function()
					return true
				end,
				_equipped_abilities = {
					combat_ability = {
						name = "veteran_combat_ability_shout",
						ability_template_tweak_data = { class_tag = "squad_leader" },
					},
				},
			})
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "veteran_combat_ability" },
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
				extension = function(_, system_name)
					if system_name == "unit_data_system" then
						return unit_data_extension
					end
					if system_name == "ability_system" then
						return ability_extension
					end
					error("ScriptUnit.extension: unit has no " .. tostring(system_name))
				end,
			}
			rawset(_G, "require", function(path)
				if path == "scripts/settings/ability/ability_templates/ability_templates" then
					return {
						veteran_combat_ability = {
							ability_meta_data = {
								activation = { action_input = "combat_ability_pressed" },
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
					return ability_extension, ability_extension._equipped_abilities.combat_ability
				end,
				equipped_combat_ability_name = function()
					return "veteran_combat_ability_shout"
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
						return true, "veteran_voc_surrounded", { num_nearby = 3 }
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
					emit_decision = function() end,
					next_attempt_id = function()
						return 1
					end,
					emit = function() end,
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
					record = function() end,
				},
				CombatAbilityIdentity = {
					resolve = function()
						return { semantic_key = "veteran_combat_ability_shout" }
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

			AbilityQueue.try_queue("bot_unit", { perception = {} })

			assert.equals(0, queued_inputs)
		end)

		it("does not queue fallback input after a pre-queue suppression gate fires", function()
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

			local queued_inputs = 0
			local emitted_events = {}
			local recorded_team_key
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
				action_input_is_currently_valid = function()
					return true
				end,
				_equipped_abilities = {
					combat_ability = {
						name = "veteran_combat_ability_shout",
						ability_template_tweak_data = { class_tag = "squad_leader" },
					},
				},
			})
			local action_input_extension = test_helper.make_player_action_input_extension({
				bot_queue_action_input = function()
					queued_inputs = queued_inputs + 1
				end,
				action_input_parsers = {
					combat_ability_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							veteran_combat_ability = {
								combat_ability_pressed = {},
							},
						},
					},
				},
			})
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "veteran_combat_ability" },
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
						veteran_combat_ability = {
							ability_meta_data = {
								activation = { action_input = "combat_ability_pressed" },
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
					return ability_extension, ability_extension._equipped_abilities.combat_ability
				end,
				equipped_combat_ability_name = function()
					return "veteran_combat_ability_shout"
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
						return true, "veteran_voc_surrounded", { num_nearby = 3 }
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
						return true
					end,
					emit_decision = function() end,
					next_attempt_id = function()
						error("queued events must not allocate attempt ids after suppression")
					end,
					emit = function(event)
						emitted_events[#emitted_events + 1] = event
					end,
				},
				EngagementLeash = {
					is_movement_ability = function()
						return false
					end,
				},
				TeamCooldown = {
					is_suppressed = function(_unit, team_key)
						recorded_team_key = team_key
						return true, "team_cd:aoe_shout"
					end,
				},
				CombatAbilityIdentity = {
					resolve = function()
						return { semantic_key = "veteran_combat_ability_shout" }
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

			AbilityQueue.try_queue("bot_unit", { perception = {} })

			assert.equals("veteran_combat_ability_shout", recorded_team_key)
			assert.equals(0, queued_inputs)
			assert.same({}, emitted_events)
		end)

		it("cancels an active fallback hold instead of releasing during daemonhost suppression", function()
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

			local queued_inputs = 0
			local state_by_unit = {
				bot_unit = {
					active = true,
					hold_until = 10,
					wait_action_input = "combat_ability_released",
					wait_sent = false,
				},
			}
			local action_input_extension = test_helper.make_player_action_input_extension({
				bot_queue_action_input = function()
					queued_inputs = queued_inputs + 1
				end,
			})
			state_by_unit.bot_unit.action_input_extension = action_input_extension
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "veteran_combat_ability" },
			})

			_G.ScriptUnit = {
				has_extension = function(_, system_name)
					if system_name == "unit_data_system" then
						return unit_data_extension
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
						veteran_combat_ability = {
							ability_meta_data = {
								activation = { action_input = "combat_ability_pressed" },
								wait_action = { action_input = "combat_ability_released" },
							},
						},
					}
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
					return nil, { name = "veteran_combat_ability_shout" }
				end,
				equipped_combat_ability_name = function()
					return "veteran_combat_ability_shout"
				end,
				is_suppressed = function()
					return true, "daemonhost_nearby"
				end,
				fallback_state_by_unit = state_by_unit,
				fallback_queue_dumped_by_key = {},
				DEBUG_SKIP_RELIC_LOG_INTERVAL_S = 20,
				shared_rules = SharedRules,
			})
			AbilityQueue.wire({
				MetaData = make_meta_data_stub(),
				ItemFallback = {
					try_queue_item = function() end,
					reset_item_sequence_state = function() end,
				},
			})

			AbilityQueue.try_queue("bot_unit", {})

			assert.equals(0, queued_inputs)
			assert.is_nil(state_by_unit.bot_unit.active)
			assert.is_nil(state_by_unit.bot_unit.wait_action_input)
		end)

		it("logs the first movement-ability nav block but suppresses cached repeats", function()
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

			local queued_inputs = 0
			local validated
			local validate_calls = 0
			local emitted_events = {}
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
					queued_inputs = queued_inputs + 1
				end,
				action_input_parsers = {
					combat_ability_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							zealot_dash = {
								aim_pressed = {},
							},
						},
					},
				},
			})
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "zealot_dash" },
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
						zealot_dash = {
							ability_meta_data = {
								activation = { action_input = "aim_pressed" },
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
					return ability_extension, { name = "zealot_targeted_dash" }
				end,
				equipped_combat_ability_name = function()
					return "zealot_targeted_dash"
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
						return true, "zealot_dash_priority_target", { num_nearby = 2 }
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
						return true
					end,
					emit_decision = function() end,
					emit = function(event)
						emitted_events[#emitted_events + 1] = event
					end,
				},
				EngagementLeash = {
					is_movement_ability = function()
						return false
					end,
				},
				ChargeNavValidation = {
					should_validate = function(template_name)
						return template_name == "zealot_dash"
					end,
					should_emit_block_event = function(reason)
						return reason ~= "cached_ray_blocked"
					end,
					validate = function(unit, template_name, source)
						validate_calls = validate_calls + 1
						validated = {
							unit = unit,
							template_name = template_name,
							source = source,
						}
						return false, validate_calls == 1 and "ray_blocked" or "cached_ray_blocked"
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

			AbilityQueue.try_queue("bot_unit", { perception = {} })
			AbilityQueue.try_queue("bot_unit", { perception = {} })

			assert.equals(0, queued_inputs)
			assert.same({
				unit = "bot_unit",
				template_name = "zealot_dash",
				source = "fallback",
			}, validated)
			assert.equals(2, validate_calls)
			assert.same({
				{
					t = 10,
					event = "blocked",
					bot = 1,
					ability = "zealot_targeted_dash",
					template = "zealot_dash",
					source = "fallback",
					rule = "zealot_dash_priority_target",
					reason = "ray_blocked",
				},
			}, emitted_events)
		end)
	end)
end)

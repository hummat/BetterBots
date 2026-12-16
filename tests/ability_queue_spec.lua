local test_helper = require("tests.test_helper")

local SharedRules = dofile("scripts/mods/BetterBots/shared_rules.lua")
local AbilityQueue = dofile("scripts/mods/BetterBots/ability_queue.lua")
AbilityQueue.init({ shared_rules = SharedRules })

describe("ability_queue", function()
	local saved_script_unit = _G.ScriptUnit
	local saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
	local saved_require = require
	local function make_perf_stub()
		local calls = {}
		return {
			calls = calls,
			begin = function()
				return {}
			end,
			finish = function(tag, _start_clock, _elapsed_s, opts)
				calls[#calls + 1] = {
					tag = tag,
					include_total = not (opts and opts.include_total == false),
				}
			end,
		}
	end

	-- Mirrors meta_data.lua's exported surface (inject, resolve) for templates
	-- without a mod-owned override.
	local function make_meta_data_stub(inject)
		return {
			inject = inject or function() end,
			resolve = function(_template_name, ability_template)
				return ability_template and ability_template.ability_meta_data
			end,
		}
	end

	after_each(function()
		_G.ScriptUnit = saved_script_unit
		_G.POSITION_LOOKUP = saved_position_lookup
		rawset(_G, "require", saved_require)
	end)

	describe("_action_input_is_bot_queueable", function()
		it("accepts parser-level stance inputs even when action validation rejects them", function()
			local action_input_extension = test_helper.make_player_action_input_extension({
				action_input_parsers = {
					combat_ability_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							veteran_combat_ability = {
								stance_pressed = {
									buffer_time = 0.5,
								},
							},
						},
					},
				},
			})
			local ability_extension = test_helper.make_player_ability_extension({
				action_input_is_currently_valid = function()
					return false
				end,
			})

			assert.is_true(
				AbilityQueue._action_input_is_bot_queueable(
					action_input_extension,
					ability_extension,
					"combat_ability_action",
					"veteran_combat_ability",
					"stance_pressed",
					nil,
					0
				)
			)
		end)

		it("falls back to action validation for direct action inputs", function()
			local action_input_extension = test_helper.make_player_action_input_extension({
				action_input_parsers = {
					combat_ability_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							zealot_dash = {},
						},
					},
				},
			})
			local ability_extension = test_helper.make_player_ability_extension({
				action_input_is_currently_valid = function(_, component_name, action_input, used_input, fixed_t)
					return component_name == "combat_ability_action"
						and action_input == "aim_pressed"
						and used_input == nil
						and fixed_t == 0
				end,
			})

			assert.is_true(
				AbilityQueue._action_input_is_bot_queueable(
					action_input_extension,
					ability_extension,
					"combat_ability_action",
					"zealot_dash",
					"aim_pressed",
					nil,
					0
				)
			)
		end)

		it("rejects inputs that are unknown to both parser and action validation", function()
			local action_input_extension = test_helper.make_player_action_input_extension({
				action_input_parsers = {
					combat_ability_action = {
						_ACTION_INPUT_SEQUENCE_CONFIGS = {
							psyker_shout = {},
						},
					},
				},
			})
			local ability_extension = test_helper.make_player_ability_extension({
				action_input_is_currently_valid = function()
					return false
				end,
			})

			assert.is_false(
				AbilityQueue._action_input_is_bot_queueable(
					action_input_extension,
					ability_extension,
					"combat_ability_action",
					"psyker_shout",
					"missing_input",
					nil,
					0
				)
			)
		end)
	end)

	describe("template fallback fast paths", function()
		it("defers a new combat ability while a grenade sequence is active", function()
			saved_script_unit = _G.ScriptUnit
			saved_require = require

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
				return saved_require(path)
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
			saved_script_unit = _G.ScriptUnit
			saved_require = require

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
				return saved_require(path)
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
			saved_script_unit = _G.ScriptUnit
			saved_require = require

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
				return saved_require(path)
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
			saved_script_unit = _G.ScriptUnit
			saved_require = require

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
				return saved_require(path)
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
			saved_script_unit = _G.ScriptUnit
			saved_require = require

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
				return saved_require(path)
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
			saved_script_unit = _G.ScriptUnit
			saved_require = require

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
				return saved_require(path)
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

		it("validates fallback rescue geometry before mutating aim", function()
			saved_script_unit = _G.ScriptUnit
			saved_require = require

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
				return saved_require(path)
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
			saved_script_unit = _G.ScriptUnit
			saved_require = require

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
				return saved_require(path)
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
			saved_script_unit = _G.ScriptUnit
			saved_require = require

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
				return saved_require(path)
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
			saved_script_unit = _G.ScriptUnit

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

		describe("Precision Stance toggle guard", function()
			-- Queues cryptic_precision_stance with an always-true heuristic and returns the
			-- queued inputs, the heuristic call count and the debug log keys.
			-- opts.context is what Heuristics.build_context returns; opts.times lists the
			-- fixed_t of each tick (one tick at t=10 by default).
			local function run_stance_tick(combat_ability_active, opts)
				opts = opts or {}
				local current_t = 10
				saved_script_unit = _G.ScriptUnit
				saved_require = require

				local queued = {}
				local decision_calls = 0
				local log_keys = {}
				local ability_extension = test_helper.make_player_ability_extension({
					can_use_ability = function()
						return true
					end,
					action_input_is_currently_valid = function()
						return true
					end,
				})
				local action_input_extension = test_helper.make_player_action_input_extension({
					bot_queue_action_input = function(_, component_name, action_input)
						queued[#queued + 1] = component_name .. ":" .. action_input
					end,
					action_input_parsers = {
						combat_ability_action = {
							_ACTION_INPUT_SEQUENCE_CONFIGS = {
								cryptic_precision_stance = {
									stance_pressed = {},
								},
							},
						},
					},
				})
				-- combat_ability.active is the flag the toggle action reads
				-- (action_cryptic_precision_stance_toggle.lua:45).
				local unit_data_extension = test_helper.make_player_unit_data_extension({
					combat_ability_action = { template_name = "cryptic_precision_stance" },
					combat_ability = { active = combat_ability_active },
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
						-- cryptic_precision_stance.lua:40-42 ships stance_pressed as its bot input.
						return {
							cryptic_precision_stance = {
								ability_meta_data = {
									activation = { action_input = "stance_pressed" },
								},
							},
						}
					end
					if path == "scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions" then
						return {}
					end
					return saved_require(path)
				end)

				AbilityQueue.init({
					mod = { echo = function() end, dump = function() end },
					unit_label = tostring,
					debug_log = function(key)
						log_keys[#log_keys + 1] = key
					end,
					debug_enabled = function()
						return true
					end,
					fixed_time = function()
						return current_t
					end,
					equipped_combat_ability = function()
						return ability_extension, { name = "cryptic_precision_stance" }
					end,
					equipped_combat_ability_name = function()
						return "cryptic_precision_stance"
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
							return true, "test_rule", { num_nearby = 2 }
						end,
						build_context = function()
							return opts.context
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

				for _, t in ipairs(opts.times or { 10 }) do
					current_t = t
					AbilityQueue.try_queue("bot_unit", {})
				end

				return queued, decision_calls, log_keys
			end

			local function idle_context(ranged_count)
				return {
					num_nearby = 0,
					count_ranged_enemies = function()
						return ranged_count
					end,
				}
			end

			it("queues stance_pressed while the stance is off", function()
				local queued, decision_calls = run_stance_tick(false)

				assert.equals(1, decision_calls)
				assert.same({ "combat_ability_action:stance_pressed" }, queued)
			end)

			it("does not re-press an active stance, which would toggle it off", function()
				local queued, decision_calls, log_keys = run_stance_tick(true)

				assert.equals(0, decision_calls)
				assert.same({}, queued)
				assert.is_truthy(
					table.concat(log_keys, "\n"):find("stance_active:cryptic_precision_stance:bot_unit", 1, true)
				)
			end)

			it("toggles an active stance off once the fight has been over for the idle window", function()
				local queued, decision_calls, log_keys = run_stance_tick(true, {
					context = idle_context(0),
					times = { 10, 11, 13 },
				})

				assert.equals(0, decision_calls)
				assert.same({ "combat_ability_action:stance_pressed" }, queued)
				assert.is_truthy(table.concat(log_keys, "\n"):find("stance_toggle_off_idle:bot_unit", 1, true))
			end)

			it("keeps the stance through a short lull", function()
				local queued = run_stance_tick(true, {
					context = idle_context(0),
					times = { 10, 12 },
				})

				assert.same({}, queued)
			end)

			it("keeps the stance while the bot still has a target", function()
				local context = idle_context(0)
				context.target_enemy = "gunner"

				local queued = run_stance_tick(true, { context = context, times = { 10, 11, 13 } })

				assert.same({}, queued)
			end)

			it("keeps the stance while aggroed gunners stand within 30 m", function()
				local queued = run_stance_tick(true, {
					context = idle_context(2),
					times = { 10, 11, 13 },
				})

				assert.same({}, queued)
			end)
		end)

		it("routes the template-bearing Chordclaw to the item fallback", function()
			saved_script_unit = _G.ScriptUnit

			local delegated = 0
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
			})
			-- The Chordclaw ability equips template cryptic_chordclaw (cryptic_abilities.lua:142-145).
			local unit_data_extension = test_helper.make_player_unit_data_extension({
				combat_ability_action = { template_name = "cryptic_chordclaw" },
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
					return ability_extension, { name = "cryptic_chordclaw" }
				end,
				equipped_combat_ability_name = function()
					return "cryptic_chordclaw"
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
						error("should not reach template heuristics")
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
				},
				EventLog = {
					is_enabled = function()
						return false
					end,
				},
				is_item_driven_template = dofile("scripts/mods/BetterBots/combat_ability_identity.lua").is_item_driven_template,
				is_combat_template_enabled = function()
					return true
				end,
			})

			AbilityQueue.try_queue("bot_unit", {})

			assert.equals(1, delegated)
		end)

		describe("template-path skip log", function()
			local function run_skip_tick(template_name, equipped_name)
				saved_script_unit = _G.ScriptUnit

				local log_keys = {}
				local ability_extension = test_helper.make_player_ability_extension()
				local unit_data_extension = test_helper.make_player_unit_data_extension({
					combat_ability_action = { template_name = template_name },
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
					debug_log = function(key)
						log_keys[#log_keys + 1] = key
					end,
					debug_enabled = function()
						return true
					end,
					fixed_time = function()
						return 10
					end,
					equipped_combat_ability = function()
						if equipped_name then
							return ability_extension, { name = equipped_name }
						end
						return nil, nil
					end,
					equipped_combat_ability_name = function()
						return equipped_name or "unknown"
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
							error("should not reach template heuristics")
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
					},
					EventLog = {
						is_enabled = function()
							return false
						end,
					},
					is_item_driven_template = dofile("scripts/mods/BetterBots/combat_ability_identity.lua").is_item_driven_template,
					is_combat_template_enabled = function()
						return true
					end,
				})

				AbilityQueue.try_queue("bot_unit", {})

				return table.concat(log_keys, "\n")
			end

			it("stays silent when the item path owns a template-bearing ability", function()
				local logs = run_skip_tick("cryptic_chordclaw", "cryptic_chordclaw")

				assert.is_nil(logs:find("fallback_none:", 1, true))
			end)

			it("stays silent for an item ability without a template", function()
				-- Stimm Supply equips no ability template; its crate item carries the actions.
				local logs = run_skip_tick("none", "broker_ability_stimm_field")

				assert.is_nil(logs:find("fallback_none:", 1, true))
			end)

			it("still logs a skip when no combat ability is equipped to take the item path", function()
				local logs = run_skip_tick("none", nil)

				assert.is_truthy(logs:find("fallback_none:bot_unit", 1, true))
			end)
		end)

		it("injects ability templates once across repeated fallback ticks", function()
			saved_script_unit = _G.ScriptUnit
			saved_require = require

			local decision_calls = 0
			local inject_calls = 0
			local require_calls = 0
			local fixed_t = 10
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
					require_calls = require_calls + 1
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
				return saved_require(path)
			end)

			AbilityQueue.init({
				mod = { echo = function() end, dump = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return fixed_t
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
			})
			AbilityQueue.wire({
				Heuristics = {
					resolve_decision = function()
						decision_calls = decision_calls + 1
						return false, "test_rule", { num_nearby = 0 }
					end,
				},
				MetaData = make_meta_data_stub(function()
					inject_calls = inject_calls + 1
				end),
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
			fixed_t = 11
			AbilityQueue.try_queue("bot_unit", {})

			assert.equals(2, decision_calls)
			assert.equals(1, inject_calls)
			assert.equals(1, require_calls)
		end)
	end)

	describe("combat ability jitter", function()
		it("schedules delayed queueing for non-emergency rules", function()
			saved_script_unit = _G.ScriptUnit
			saved_require = require

			local queued_inputs = 0
			local fixed_t = 10
			local state_by_unit = {}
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
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
				action_input_is_currently_valid = function()
					return true
				end,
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
				end,
				extension = function(_, system_name)
					if system_name == "action_input_system" then
						return action_input_extension
					end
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
				return saved_require(path)
			end)

			AbilityQueue.init({
				mod = { echo = function() end, dump = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return fixed_t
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
						return true, "psyker_shout_mixed_pack", {}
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
						return false
					end,
					random_ability_jitter_delay = function()
						return 1.0
					end,
				},
				is_combat_template_enabled = function()
					return true
				end,
			})

			AbilityQueue.try_queue("bot_unit", {})
			assert.equals(0, queued_inputs)
			assert.equals(11, state_by_unit.bot_unit.pending_ready_t)

			fixed_t = 11
			AbilityQueue.try_queue("bot_unit", {})
			assert.equals(1, queued_inputs)
		end)

		it("clears pending jitter when heuristics reject on next tick", function()
			saved_script_unit = _G.ScriptUnit
			saved_require = require

			local queued_inputs = 0
			local fixed_t = 10
			local state_by_unit = {}
			local heuristics_approve = true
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
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
				action_input_is_currently_valid = function()
					return true
				end,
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
				end,
				extension = function(_, system_name)
					if system_name == "action_input_system" then
						return action_input_extension
					end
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
				return saved_require(path)
			end)

			AbilityQueue.init({
				mod = { echo = function() end, dump = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return fixed_t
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
						if heuristics_approve then
							return true, "psyker_shout_mixed_pack", {}
						else
							return false, nil, { num_nearby = 0 }
						end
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
						return false
					end,
					random_ability_jitter_delay = function()
						return 1.0
					end,
				},
				is_combat_template_enabled = function()
					return true
				end,
			})

			-- First tick: heuristics approve → jitter scheduled
			AbilityQueue.try_queue("bot_unit", {})
			assert.equals(0, queued_inputs)
			local first_pending_ready_t = state_by_unit.bot_unit.pending_ready_t
			assert.is_not_nil(first_pending_ready_t)

			-- Switch heuristics to reject
			heuristics_approve = false

			-- Advance past jitter delay
			fixed_t = 12

			-- Second tick: heuristics reject → should NOT queue AND should clear pending state
			AbilityQueue.try_queue("bot_unit", {})
			assert.equals(0, queued_inputs)
			assert.is_nil(state_by_unit.bot_unit.pending_ready_t)

			-- Switch heuristics back to approve
			heuristics_approve = true

			-- Third tick: should schedule NEW jitter (old pending was cleared)
			AbilityQueue.try_queue("bot_unit", {})
			assert.equals(0, queued_inputs)
			local new_pending_ready_t = state_by_unit.bot_unit.pending_ready_t
			assert.is_not_nil(new_pending_ready_t)
			assert.are_not.equals(first_pending_ready_t, new_pending_ready_t)
		end)
	end)

	describe("human-likeness jitter buckets", function()
		local function run_pending_jitter_rule(rule, delay)
			saved_script_unit = _G.ScriptUnit
			saved_require = require

			local fixed_t = 10
			local state_by_unit = {}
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
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
				action_input_is_currently_valid = function()
					return true
				end,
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
				end,
				extension = function(_, system_name)
					if system_name == "action_input_system" then
						return action_input_extension
					end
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
				return saved_require(path)
			end)

			AbilityQueue.init({
				mod = { echo = function() end, dump = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return fixed_t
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
						return true, rule, {}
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
						return false
					end,
					random_ability_jitter_delay = function(asked_rule)
						assert.equals(rule, asked_rule)
						return delay
					end,
				},
				is_combat_template_enabled = function()
					return true
				end,
			})

			AbilityQueue.try_queue("bot_unit", {})
			return state_by_unit.bot_unit.pending_ready_t
		end

		it("uses defensive jitter for defensive rules", function()
			assert.equals(10.2, run_pending_jitter_rule("veteran_voc_critical_toughness", 0.2))
		end)

		it("uses opportunistic jitter for opportunistic rules", function()
			assert.equals(10.8, run_pending_jitter_rule("ogryn_charge_priority_target", 0.8))
		end)
	end)

	describe("veteran activation through MetaData.resolve", function()
		local RealMetaData = dofile("scripts/mods/BetterBots/meta_data.lua")

		-- Drives one try_queue tick for a Veteran bot whose engine template still
		-- carries the vanilla stance_pressed metadata
		-- (ability_templates/veteran_combat_ability.lua:120-124).
		local function run_veteran_tick(opts)
			saved_script_unit = _G.ScriptUnit
			saved_require = require

			local queued = {}
			local decision_calls = 0
			local templates = {
				veteran_combat_ability = {
					ability_meta_data = {
						activation = { action_input = "stance_pressed" },
					},
				},
			}
			local ability_extension = test_helper.make_player_ability_extension({
				can_use_ability = function()
					return true
				end,
				-- Only combat_ability_pressed starts a Veteran ability action
				-- (veteran_combat_ability.lua:62,77); stance_pressed matches nothing.
				action_input_is_currently_valid = function(_, component_name, action_input)
					return component_name == "combat_ability_action" and action_input == "combat_ability_pressed"
				end,
			})
			local action_input_extension = test_helper.make_player_action_input_extension({
				bot_queue_action_input = function(_, component_name, action_input)
					queued[#queued + 1] = component_name .. ":" .. action_input
				end,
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
			}
			rawset(_G, "require", function(path)
				if path == "scripts/settings/ability/ability_templates/ability_templates" then
					return templates
				end
				if path == "scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions" then
					return {}
				end
				return saved_require(path)
			end)

			RealMetaData.init({
				patched_ability_templates = {},
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				META_PATCH_VERSION = "test",
			})
			AbilityQueue.init({
				mod = { echo = function() end, dump = function() end },
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				fixed_time = function()
					return 10
				end,
				equipped_combat_ability = function()
					return ability_extension, { name = "veteran_combat_ability_shout" }
				end,
				equipped_combat_ability_name = function()
					return "veteran_combat_ability_shout"
				end,
				is_suppressed = function()
					if opts.suppressed then
						return true, "daemonhost_nearby"
					end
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
						return opts.approve ~= false, "veteran_voc_test", { num_nearby = 3 }
					end,
				},
				MetaData = RealMetaData,
				ItemFallback = {
					try_queue_item = function()
						error("veteran must not take the item path")
					end,
					reset_item_sequence_state = function() end,
				},
				Debug = {
					bot_slot_for_unit = function()
						return 1
					end,
				},
				EventLog = {
					is_enabled = function()
						return false
					end,
				},
				is_combat_template_enabled = function(template_name)
					return template_name ~= "veteran_combat_ability" or opts.category_enabled ~= false
				end,
			})

			AbilityQueue.try_queue("bot_unit", { behavior = {}, perception = {} })

			return queued, decision_calls, templates
		end

		it("queues combat_ability_pressed for a Veteran when the heuristic approves", function()
			local queued, decision_calls, templates = run_veteran_tick({})

			assert.equals(1, decision_calls)
			assert.same({ "combat_ability_action:combat_ability_pressed" }, queued)
			assert.equals("stance_pressed", templates.veteran_combat_ability.ability_meta_data.activation.action_input)
		end)

		it("queues nothing for a Veteran when the heuristic holds", function()
			local queued = run_veteran_tick({ approve = false })

			assert.same({}, queued)
		end)

		it("queues nothing for a Veteran when its category setting is off", function()
			local queued, decision_calls = run_veteran_tick({ category_enabled = false })

			assert.equals(0, decision_calls)
			assert.same({}, queued)
		end)

		it("queues nothing for a Veteran while the bot is suppressed", function()
			local queued, decision_calls = run_veteran_tick({ suppressed = true })

			assert.equals(0, decision_calls)
			assert.same({}, queued)
		end)
	end)

	describe("item ability gates", function()
		local function run_item_tick(opts)
			saved_script_unit = _G.ScriptUnit

			local item_calls = 0
			local debug_messages = {}
			local state_by_unit = { bot_unit = opts.state or {} }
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
					return ability_extension, { name = "zealot_relic", inventory_item_name = "relic_item" }
				end,
				equipped_combat_ability_name = function()
					return "zealot_relic"
				end,
				is_suppressed = function()
					if opts.suppressed then
						return true, "daemonhost_nearby"
					end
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
						error("item path must not reach template heuristics")
					end,
				},
				MetaData = make_meta_data_stub(),
				ItemFallback = {
					try_queue_item = function()
						item_calls = item_calls + 1
					end,
					reset_item_sequence_state = function() end,
				},
				EventLog = {
					is_enabled = function()
						return false
					end,
				},
			})

			AbilityQueue.try_queue("bot_unit", {
				behavior = { current_interaction_unit = opts.interaction_unit },
			})

			return item_calls, debug_messages
		end

		local function has_message(messages, fragment)
			for i = 1, #messages do
				if string.find(messages[i], fragment, 1, true) then
					return true
				end
			end
			return false
		end

		it("does not start a new item attempt while the bot is interacting", function()
			local item_calls, messages = run_item_tick({ interaction_unit = "ally_unit" })

			assert.equals(0, item_calls)
			assert.is_true(has_message(messages, "fallback item blocked zealot_relic (bot is interacting)"))
		end)

		it("does not start a new item attempt while the bot is suppressed", function()
			local item_calls, messages = run_item_tick({ suppressed = true })

			assert.equals(0, item_calls)
			assert.is_true(has_message(messages, "fallback item suppressed zealot_relic (daemonhost_nearby)"))
		end)

		it("starts a new item attempt when neither gate applies", function()
			assert.equals(1, run_item_tick({}))
		end)

		it("keeps advancing an in-progress item sequence while interacting and suppressed", function()
			local item_calls = run_item_tick({
				interaction_unit = "ally_unit",
				suppressed = true,
				state = { item_stage = "waiting_unwield", item_ability_name = "zealot_relic" },
			})

			assert.equals(1, item_calls)
		end)
	end)
end)

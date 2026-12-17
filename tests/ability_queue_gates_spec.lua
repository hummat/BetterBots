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

	describe("veteran activation through MetaData.resolve", function()
		local RealMetaData = dofile("scripts/mods/BetterBots/meta_data.lua")

		-- Drives one try_queue tick for a Veteran bot whose engine template still
		-- carries the vanilla stance_pressed metadata
		-- (ability_templates/veteran_combat_ability.lua:120-124).
		local function run_veteran_tick(opts)
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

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
				return S.saved_require(path)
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
			S.saved_script_unit = _G.ScriptUnit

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

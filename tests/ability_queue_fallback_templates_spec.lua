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
		describe("Precision Stance toggle guard", function()
			-- Queues cryptic_precision_stance with an always-true heuristic and returns the
			-- queued inputs, the heuristic call count and the debug log keys.
			-- opts.context is what Heuristics.build_context returns; opts.times lists the
			-- fixed_t of each tick (one tick at t=10 by default).
			local function run_stance_tick(combat_ability_active, opts)
				opts = opts or {}
				local current_t = 10
				S.saved_script_unit = _G.ScriptUnit
				S.saved_require = require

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
					return S.saved_require(path)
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
			S.saved_script_unit = _G.ScriptUnit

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
				S.saved_script_unit = _G.ScriptUnit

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
			S.saved_script_unit = _G.ScriptUnit
			S.saved_require = require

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
end)

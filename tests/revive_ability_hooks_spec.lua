local H = require("tests.revive_ability_helper")
local S = H.state
local _ability_templates = H._ability_templates
local SharedRules = H.SharedRules
local CombatAbilityIdentity = H.CombatAbilityIdentity
local ReviveAbility = H.ReviveAbility
local make_unit = H.make_unit
local setup_unit = H.setup_unit
local make_blackboard = H.make_blackboard
local reset = H.reset

setup(H.install_globals)
teardown(H.restore_globals)

describe("revive_ability", function()
	before_each(function()
		reset()
	end)

	describe("register_hooks", function()
		local function make_hooking_mod()
			return {
				echo = function() end,
				hook = function(_, target, method, handler)
					S.hook_calls[#S.hook_calls + 1] = { target = target, method = method, handler = handler }
					local original = target[method]
					target[method] = function(self, ...)
						return handler(original, self, ...)
					end
				end,
				hook_safe = function(_, target, method, handler)
					S.hook_safe_calls[#S.hook_safe_calls + 1] = { target = target, method = method, handler = handler }
				end,
				hook_require = function(_, path, callback)
					S.hook_require_callbacks[path] = callback
				end,
			}
		end

		local function init_with_mod(fake_mod, opts)
			ReviveAbility.init({
				revive_priority = dofile("scripts/mods/BetterBots/revive_priority.lua"),
				mod = fake_mod,
				unit_label = tostring,
				debug_log = function(key, fixed_t, message)
					S.debug_logs[#S.debug_logs + 1] = { key = key, fixed_t = fixed_t, message = message }
				end,
				debug_enabled = function()
					return true
				end,
				fixed_time = function()
					return 100
				end,
				is_suppressed = function()
					return false
				end,
				equipped_combat_ability_name = function()
					return "test_ability"
				end,
				fallback_state_by_unit = S.fallback_state,
				perf = nil,
				shared_rules = SharedRules,
				combat_ability_identity = CombatAbilityIdentity,
			})
			ReviveAbility.wire({
				MetaData = { inject = function() end },
				EventLog = {
					is_enabled = function()
						return false
					end,
				},
				Debug = {
					bot_slot_for_unit = function()
						if opts and opts.bot_slot_for_unit then
							return opts.bot_slot_for_unit()
						end
						return 1
					end,
				},
				is_combat_template_enabled = function()
					return true
				end,
			})
		end

		it("wraps BtBotInteractAction.enter and runs pre-revive logic", function()
			local unit = make_unit("bot_1")
			local blackboard = make_blackboard()
			local fake_mod = make_hooking_mod()

			init_with_mod(fake_mod)
			setup_unit(unit, "ogryn_taunt_shout")
			_ability_templates.ogryn_taunt_shout = {
				ability_meta_data = {
					activation = { action_input = "shout_pressed", min_hold_time = 0.075 },
					wait_action = { action_input = "shout_released" },
				},
			}

			ReviveAbility.register_hooks()
			local interact_require =
				S.hook_require_callbacks["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_interact_action"]
			assert.is_not_nil(interact_require)

			local enter_called = 0
			local fake_action = {
				enter = function(_self, enter_unit, _breed, _blackboard, _scratchpad, action_data, _t)
					enter_called = enter_called + 1
					assert.equals(unit, enter_unit)
					assert.equals("revive", action_data.interaction_type)
					return "orig_enter"
				end,
			}
			interact_require(fake_action)

			local result = fake_action.enter(fake_action, unit, nil, blackboard, {}, { interaction_type = "revive" }, 0)
			assert.equals("orig_enter", result)
			assert.equals(1, enter_called)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("shout_pressed", S.recorded_inputs[1].input)
		end)

		it("does not register a BotBehaviorExtension hook_require via register_hooks", function()
			local fake_mod = make_hooking_mod()

			init_with_mod(fake_mod)

			ReviveAbility.register_hooks()

			assert.is_nil(S.hook_require_callbacks["scripts/extension_systems/behavior/bot_behavior_extension"])
			assert.is_function(ReviveAbility.on_refresh_destination)
		end)

		it("registers source-backed success hooks for every direct rescue interaction", function()
			local fake_mod = make_hooking_mod()
			init_with_mod(fake_mod)

			ReviveAbility.register_hooks()

			assert.is_function(
				S.hook_require_callbacks["scripts/extension_systems/interaction/interactions/revive_interaction"]
			)
			assert.is_function(
				S.hook_require_callbacks["scripts/extension_systems/interaction/interactions/remove_net_interaction"]
			)
			assert.is_function(
				S.hook_require_callbacks["scripts/extension_systems/interaction/interactions/pull_up_interaction"]
			)
			assert.is_function(
				S.hook_require_callbacks["scripts/extension_systems/interaction/interactions/rescue_interaction"]
			)
		end)

		it("is idempotent when the hook_require callback fires twice on the same BtBotInteractAction", function()
			local unit = make_unit("bot_1")
			local blackboard = make_blackboard()
			local fake_mod = make_hooking_mod()

			init_with_mod(fake_mod)
			setup_unit(unit, "ogryn_taunt_shout")
			_ability_templates.ogryn_taunt_shout = {
				ability_meta_data = {
					activation = { action_input = "shout_pressed", min_hold_time = 0.075 },
					wait_action = { action_input = "shout_released" },
				},
			}

			ReviveAbility.register_hooks()
			local interact_require =
				S.hook_require_callbacks["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_interact_action"]
			local fake_action = {
				enter = function()
					return "orig_enter"
				end,
			}

			interact_require(fake_action)
			interact_require(fake_action)

			fake_action.enter(fake_action, unit, nil, blackboard, {}, { interaction_type = "revive" }, 0)

			assert.equals(1, #S.recorded_inputs)
		end)

		it("re-wraps the pristine BtBotInteractAction.enter after a hot reload (#116)", function()
			local unit = make_unit("bot_1")
			local blackboard = make_blackboard()
			local wrappers = setmetatable({}, { __mode = "k" })
			local function wrap_engine_field(target, key, make_wrapper)
				local original = target[key]
				while wrappers[original] ~= nil do
					original = wrappers[original]
				end
				if original == nil then
					return nil
				end

				local wrapper = make_wrapper(original)
				if type(wrapper) == "function" then
					target[key] = wrapper
					wrappers[wrapper] = original
				end

				return original
			end

			setup_unit(unit, "ogryn_taunt_shout")
			_ability_templates.ogryn_taunt_shout = {
				ability_meta_data = {
					activation = { action_input = "shout_pressed", min_hold_time = 0.075 },
					wait_action = { action_input = "shout_released" },
				},
			}

			local fake_action = {
				enter = function()
					return "orig_enter"
				end,
			}

			-- BtBotInteractAction.enter is replaced outright, so DMF's
			-- hooks_unload leaves the previous load's wrapper installed. The
			-- new load must take it over without stacking a second pre-revive.
			local function load_and_install()
				local Reloaded = dofile("scripts/mods/BetterBots/revive_ability.lua")
				Reloaded.init({
					revive_priority = dofile("scripts/mods/BetterBots/revive_priority.lua"),
					mod = make_hooking_mod(),
					unit_label = tostring,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					fixed_time = function()
						return 100
					end,
					wrap_engine_field = wrap_engine_field,
					is_suppressed = function()
						return false
					end,
					equipped_combat_ability_name = function()
						return "test_ability"
					end,
					fallback_state_by_unit = S.fallback_state,
					shared_rules = SharedRules,
					combat_ability_identity = CombatAbilityIdentity,
				})
				Reloaded.wire({
					MetaData = { inject = function() end },
					EventLog = {
						is_enabled = function()
							return false
						end,
					},
					Debug = {
						bot_slot_for_unit = function()
							return 1
						end,
					},
					is_combat_template_enabled = function()
						return true
					end,
				})
				Reloaded.register_hooks()
				S.hook_require_callbacks["scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_interact_action"](
					fake_action
				)
			end

			load_and_install()
			local first_wrapper = fake_action.enter
			load_and_install()

			fake_action.enter(fake_action, unit, nil, blackboard, {}, { interaction_type = "revive" }, 0)

			assert.are_not.equals(first_wrapper, fake_action.enter)
			assert.equals(1, #S.recorded_inputs)
		end)

		it("logs successful rescue interactions from the interaction stop hook", function()
			local fake_mod = make_hooking_mod()
			local bot = make_unit("bot_1")
			local target = make_unit("human_1")
			init_with_mod(fake_mod)

			ReviveAbility.register_hooks()
			local revive_require =
				S.hook_require_callbacks["scripts/extension_systems/interaction/interactions/revive_interaction"]
			assert.is_not_nil(revive_require)

			local stop_called = 0
			local fake_interaction = {
				stop = function(_self, _world, interactor_unit, component, _t, result, is_server)
					stop_called = stop_called + 1
					assert.equals(bot, interactor_unit)
					assert.equals(target, component.target_unit)
					assert.equals("success", result)
					assert.is_true(is_server)
					return "orig_stop"
				end,
			}
			revive_require(fake_interaction)

			local result =
				fake_interaction.stop(fake_interaction, nil, bot, { target_unit = target }, 123, "success", true)

			assert.equals("orig_stop", result)
			assert.equals(1, stop_called)
			assert.equals(1, #S.hook_calls)
			assert.equals("stop", S.hook_calls[1].method)
			assert.equals(1, #S.debug_logs)
			assert.matches("rescue interaction succeeded", S.debug_logs[1].message)
			assert.matches("interaction=revive", S.debug_logs[1].message)
		end)

		it("does not log rescue success for cancelled interactions", function()
			local fake_mod = make_hooking_mod()
			local bot = make_unit("bot_1")
			local target = make_unit("human_1")
			init_with_mod(fake_mod)

			ReviveAbility.register_hooks()
			local revive_require =
				S.hook_require_callbacks["scripts/extension_systems/interaction/interactions/revive_interaction"]
			local fake_interaction = {
				stop = function()
					return "orig_stop"
				end,
			}
			revive_require(fake_interaction)

			local result = fake_interaction.stop(
				fake_interaction,
				nil,
				bot,
				{ target_unit = target },
				123,
				"interaction_cancelled",
				true
			)

			assert.equals("orig_stop", result)
			assert.equals(0, #S.debug_logs)
		end)

		it("does not log rescue success for human interactors", function()
			local fake_mod = make_hooking_mod()
			local human = make_unit("human_rescuer")
			local target = make_unit("human_1")
			init_with_mod(fake_mod, {
				bot_slot_for_unit = function()
					return nil
				end,
			})

			ReviveAbility.register_hooks()
			local revive_require =
				S.hook_require_callbacks["scripts/extension_systems/interaction/interactions/revive_interaction"]
			local fake_interaction = {
				stop = function()
					return "orig_stop"
				end,
			}
			revive_require(fake_interaction)

			local result =
				fake_interaction.stop(fake_interaction, nil, human, { target_unit = target }, 123, "success", true)

			assert.equals("orig_stop", result)
			assert.equals(0, #S.debug_logs)
		end)
	end)
end)

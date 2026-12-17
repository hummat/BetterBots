local H = require("tests.revive_ability_helper")
local S = H.state
local _ability_templates = H._ability_templates
local SharedRules = H.SharedRules
local CombatAbilityIdentity = H.CombatAbilityIdentity
local ReviveAbility = H.ReviveAbility
local make_unit = H.make_unit
local setup_unit = H.setup_unit
local make_blackboard = H.make_blackboard
local init_module = H.init_module
local reset = H.reset

setup(H.install_globals)
teardown(H.restore_globals)

describe("revive_ability", function()
	before_each(function()
		reset()
	end)

	it("loads without error", function()
		assert.is_table(ReviveAbility)
		assert.is_function(ReviveAbility.init)
		assert.is_function(ReviveAbility.wire)
		assert.is_function(ReviveAbility.try_pre_revive)
	end)

	it("patches priority shooting with vanilla aim speed metadata", function()
		assert.equals(S.bot_actions.shoot.aim_speed, S.bot_actions.shoot_priority_target.aim_speed)
	end)

	it("does not overwrite priority shooting aim speed when vanilla provides it", function()
		local vanilla_priority_aim_speed = { 8, 8, 10, 12, 12 }
		init_module({
			bot_actions = {
				shoot = {
					aim_speed = { 10, 10, 12, 20, 20 },
				},
				shoot_priority_target = {
					aim_speed = vanilla_priority_aim_speed,
				},
			},
		})

		assert.equals(vanilla_priority_aim_speed, S.bot_actions.shoot_priority_target.aim_speed)
	end)

	describe("try_pre_revive", function()
		local unit, blackboard

		before_each(function()
			S.debug_on = true
			unit = make_unit("bot_1")
			blackboard = make_blackboard()
		end)

		it("queues ability for revive interaction with enemies nearby", function()
			setup_unit(unit, "ogryn_taunt_shout")
			_ability_templates.ogryn_taunt_shout = {
				ability_meta_data = {
					activation = { action_input = "shout_pressed", min_hold_time = 0.075 },
					wait_action = { action_input = "shout_released" },
				},
			}
			local action_data = { interaction_type = "revive" }
			local result = ReviveAbility.try_pre_revive(unit, blackboard, action_data)
			assert.is_true(result)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("combat_ability_action", S.recorded_inputs[1].component)
			assert.equals("shout_pressed", S.recorded_inputs[1].input)
		end)

		it("sets up fallback state machine for hold+release", function()
			setup_unit(unit, "psyker_shout")
			_ability_templates.psyker_shout = {
				ability_meta_data = {
					activation = { action_input = "shout_pressed", min_hold_time = 0.075 },
					wait_action = { action_input = "shout_released" },
				},
			}
			local action_data = { interaction_type = "revive" }
			ReviveAbility.try_pre_revive(unit, blackboard, action_data)
			local state = S.fallback_state[unit]
			assert.is_not_nil(state)
			assert.is_true(state.active)
			assert.equals(100 + 0.075, state.hold_until)
			assert.equals("shout_released", state.wait_action_input)
			assert.is_false(state.wait_sent)
		end)

		it("queues stealth ability (zealot_invisibility)", function()
			setup_unit(unit, "zealot_invisibility")
			_ability_templates.zealot_invisibility = {
				ability_meta_data = {
					activation = { action_input = "stance_pressed" },
				},
			}
			local action_data = { interaction_type = "revive" }
			local result = ReviveAbility.try_pre_revive(unit, blackboard, action_data)
			assert.is_true(result)
			assert.equals("stance_pressed", S.recorded_inputs[1].input)
		end)

		it("queues veteran stealth ability", function()
			setup_unit(unit, "veteran_stealth_combat_ability")
			_ability_templates.veteran_stealth_combat_ability = {
				ability_meta_data = {
					activation = { action_input = "combat_ability_pressed", min_hold_time = 0.075 },
					wait_action = { action_input = "combat_ability_released" },
				},
			}
			local action_data = { interaction_type = "rescue" }
			local result = ReviveAbility.try_pre_revive(unit, blackboard, action_data)
			assert.is_true(result)
			assert.equals("combat_ability_pressed", S.recorded_inputs[1].input)
		end)

		it("queues veteran voice of command but not veteran stance", function()
			setup_unit(unit, "veteran_combat_ability", true, 1, nil, {
				combat_ability_name = "veteran_combat_ability_shout",
			})
			_ability_templates.veteran_combat_ability = {
				ability_meta_data = {
					activation = { action_input = "combat_ability_pressed", min_hold_time = 0.075 },
					wait_action = { action_input = "combat_ability_released" },
				},
			}
			local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
			assert.is_true(result)
			assert.equals("combat_ability_pressed", S.recorded_inputs[1].input)

			S.recorded_inputs = {}
			setup_unit(unit, "veteran_combat_ability", true, 1, nil, {
				combat_ability_name = "veteran_combat_ability_stance",
				combat_ability_tweak_data = { class_tag = "squad_leader" },
			})
			result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
			assert.is_false(result)
			assert.equals(0, #S.recorded_inputs)
		end)

		it("queues adamant stance during revive", function()
			setup_unit(unit, "adamant_stance")
			_ability_templates.adamant_stance = {
				ability_meta_data = {
					activation = { action_input = "stance_pressed" },
				},
			}
			local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
			assert.is_true(result)
			assert.equals("stance_pressed", S.recorded_inputs[1].input)
		end)

		it("resolves veteran activation input through MetaData.resolve", function()
			_ability_templates.veteran_combat_ability = {
				ability_meta_data = {
					activation = { action_input = "stance_pressed" },
				},
			}
			local resolved_meta_data = {
				activation = { action_input = "combat_ability_pressed", min_hold_time = 0.075 },
				wait_action = { action_input = "combat_ability_released" },
			}
			local resolved_names = {}
			init_module({
				meta_data = {
					inject = function() end,
					resolve = function(template_name, ability_template)
						resolved_names[#resolved_names + 1] = template_name
						if template_name == "veteran_combat_ability" then
							return resolved_meta_data
						end
						return ability_template.ability_meta_data
					end,
				},
			})
			setup_unit(unit, "veteran_combat_ability", true, 1, nil, {
				combat_ability_name = "veteran_combat_ability_shout",
			})

			local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })

			assert.is_true(result)
			assert.same({ "veteran_combat_ability" }, resolved_names)
			assert.equals(1, #S.recorded_inputs)
			assert.equals("combat_ability_pressed", S.recorded_inputs[1].input)
			assert.equals("combat_ability_released", S.fallback_state[unit].wait_action_input)
		end)

		it("falls back to the template ability_meta_data when MetaData.resolve is absent", function()
			_ability_templates.zealot_invisibility = {
				ability_meta_data = {
					activation = { action_input = "stance_pressed" },
				},
			}
			init_module({ meta_data = { inject = function() end } })
			setup_unit(unit, "zealot_invisibility")

			local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })

			assert.is_true(result)
			assert.equals("stance_pressed", S.recorded_inputs[1].input)
		end)

		describe("rejection guards", function()
			before_each(function()
				_ability_templates.ogryn_taunt_shout = {
					ability_meta_data = {
						activation = { action_input = "shout_pressed", min_hold_time = 0.075 },
						wait_action = { action_input = "shout_released" },
					},
				}
			end)

			it("rejects non-rescue interaction types", function()
				setup_unit(unit, "ogryn_taunt_shout")
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "health_station" })
				assert.is_false(result)
				assert.equals(0, #S.recorded_inputs)
			end)

			it("rejects nil action_data", function()
				setup_unit(unit, "ogryn_taunt_shout")
				local result = ReviveAbility.try_pre_revive(unit, blackboard, nil)
				assert.is_false(result)
			end)

			it("rejects when no enemies nearby", function()
				setup_unit(unit, "ogryn_taunt_shout", true, 1, 0)
				blackboard = make_blackboard()
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
				assert.is_false(result)
			end)

			it("rejects when suppressed", function()
				S.suppressed = true
				S.suppressed_reason = "dodging"
				setup_unit(unit, "ogryn_taunt_shout")
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
				assert.is_false(result)
			end)

			it("rejects while a grenade or blitz sequence is active", function()
				S.grenade_sequence_active = true
				setup_unit(unit, "ogryn_taunt_shout")
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
				assert.is_false(result)
				assert.equals(0, #S.recorded_inputs)
				assert.is_nil(S.fallback_state[unit])
			end)

			it("rejects while a combat ability activation is already active", function()
				local existing_state = { active = true, hold_until = 99, wait_action_input = "other_released" }
				S.fallback_state[unit] = existing_state
				setup_unit(unit, "ogryn_taunt_shout")
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
				assert.is_false(result)
				assert.equals(0, #S.recorded_inputs)
				assert.equals(99, existing_state.hold_until)
				assert.equals("other_released", existing_state.wait_action_input)
			end)

			it("rejects non-whitelisted ability (charge)", function()
				setup_unit(unit, "ogryn_charge")
				_ability_templates.ogryn_charge = {
					ability_meta_data = {
						activation = { action_input = "aim_pressed", min_hold_time = 0.01 },
						wait_action = { action_input = "aim_released" },
					},
				}
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
				assert.is_false(result)
			end)

			it("rejects non-whitelisted ability (stance)", function()
				setup_unit(unit, "veteran_combat_ability")
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
				assert.is_false(result)
			end)

			it("rejects when ability on cooldown", function()
				setup_unit(unit, "ogryn_taunt_shout", false)
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
				assert.is_false(result)
			end)

			it("rejects when no charges remaining", function()
				setup_unit(unit, "ogryn_taunt_shout", true, 0)
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
				assert.is_false(result)
			end)

			it("rejects when category disabled", function()
				S.combat_template_enabled = false
				setup_unit(unit, "ogryn_taunt_shout")
				local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
				assert.is_false(result)
			end)

			it("fires for all rescue interaction types", function()
				for _, itype in ipairs({ "revive", "rescue", "pull_up", "remove_net" }) do
					S.recorded_inputs = {}
					S.fallback_state = {}
					ReviveAbility.init({
						revive_priority = dofile("scripts/mods/BetterBots/revive_priority.lua"),
						mod = { echo = function() end, hook = function() end, hook_require = function() end },
						unit_label = tostring,
						debug_log = function() end,
						debug_enabled = function()
							return false
						end,
						fixed_time = function()
							return 100
						end,
						is_suppressed = function()
							return false
						end,
						equipped_combat_ability_name = function()
							return "test"
						end,
						fallback_state_by_unit = S.fallback_state,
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
								return 1
							end,
						},
						is_combat_template_enabled = function()
							return true
						end,
					})
					setup_unit(unit, "ogryn_taunt_shout")
					local result = ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = itype })
					assert.is_true(result, "expected true for interaction_type=" .. itype)
				end
			end)
		end)
	end)

	describe("logging", function()
		local unit, blackboard

		before_each(function()
			unit = make_unit("bot_1")
			blackboard = make_blackboard()
			init_module()
			setup_unit(unit, "adamant_shout")
			_ability_templates.adamant_shout = {
				ability_meta_data = {
					activation = { action_input = "shout_pressed", min_hold_time = 0.075 },
					wait_action = { action_input = "shout_released" },
				},
			}
		end)

		it("emits debug log with per-bot key", function()
			S.debug_on = true
			ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
			assert.is_true(#S.debug_logs > 0)
			local log = S.debug_logs[1]
			assert.truthy(string.find(log.key, "revive_ability:"))
			assert.truthy(string.find(log.key, "adamant_shout"))
			assert.truthy(string.find(log.key, tostring(unit)))
		end)

		it("does not emit debug log when debug disabled", function()
			S.debug_on = false
			ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "revive" })
			assert.equals(0, #S.debug_logs)
		end)

		it("logs the rescue interaction start with its target and need type", function()
			local hogtied_ally = make_unit("human_hogtied")
			S.debug_on = true

			ReviveAbility.try_pre_revive(unit, { behavior = { interaction_unit = hogtied_ally } }, {
				interaction_type = "rescue",
			})

			local log = S.debug_logs[1]
			assert.equals(
				"rescue_interaction_start:rescue:" .. tostring(hogtied_ally) .. ":" .. tostring(unit),
				log.key
			)
			assert.truthy(
				string.find(
					log.message,
					"rescue interaction started: target="
						.. tostring(hogtied_ally)
						.. " need_type=hogtied interaction=rescue",
					1,
					true
				)
			)
		end)

		it("does not log an interaction start for non-rescue interactions", function()
			S.debug_on = true

			ReviveAbility.try_pre_revive(unit, { behavior = { interaction_unit = make_unit("health_station") } }, {
				interaction_type = "health_station",
			})

			assert.equals(0, #S.debug_logs)
		end)

		it("emits event log with interaction type", function()
			ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "rescue" })
			assert.equals(1, #S.event_log_events)
			local evt = S.event_log_events[1]
			assert.equals("revive_ability", evt.event)
			assert.equals("adamant_shout", evt.template)
			assert.equals("rescue", evt.interaction)
			assert.equals(3, evt.enemies)
		end)

		it("emits event log without erroring when Debug lacks bot_slot_for_unit", function()
			ReviveAbility.wire({
				MetaData = { inject = function() end },
				EventLog = {
					is_enabled = function()
						return true
					end,
					emit = function(evt)
						S.event_log_events[#S.event_log_events + 1] = evt
					end,
				},
				Debug = {},
				is_combat_template_enabled = function()
					return true
				end,
			})

			ReviveAbility.try_pre_revive(unit, blackboard, { interaction_type = "rescue" })

			assert.equals(1, #S.event_log_events)
			assert.is_nil(S.event_log_events[1].bot)
		end)

		it("logs revive candidates before interact enter for defensive revive templates", function()
			setup_unit(unit, "veteran_combat_ability", true, 1, nil, {
				combat_ability_name = "veteran_combat_ability_shout",
			})
			local behavior_component = { interaction_unit = make_unit("downed_ally") }
			local perception_component = {
				target_ally = behavior_component.interaction_unit,
				target_ally_needs_aid = true,
				target_ally_need_type = "knocked_down",
			}

			S.debug_on = true
			ReviveAbility.log_revive_candidate(unit, behavior_component, perception_component)

			assert.is_true(#S.debug_logs > 0)
			local log = S.debug_logs[1]
			assert.truthy(string.find(log.key, "revive_candidate:"))
			assert.truthy(string.find(log.message, "veteran_combat_ability_shout"))
			assert.truthy(string.find(log.message, "knocked_down"))
		end)

		it("does not log revive candidates for non-defensive shared templates", function()
			setup_unit(unit, "veteran_combat_ability", true, 1, nil, {
				combat_ability_name = "veteran_combat_ability_stance",
				combat_ability_tweak_data = { class_tag = "squad_leader" },
			})
			local ally = make_unit("downed_ally")

			S.debug_on = true
			ReviveAbility.log_revive_candidate(unit, { interaction_unit = ally }, {
				target_ally = ally,
				target_ally_needs_aid = true,
				target_ally_need_type = "knocked_down",
			})

			assert.equals(0, #S.debug_logs)
		end)
	end)
end)

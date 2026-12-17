local H = require("tests.revive_ability_helper")
local S = H.state
local test_helper = H.test_helper
local ReviveAbility = H.ReviveAbility
local make_unit = H.make_unit
local setup_human_unit = H.setup_human_unit
local init_module = H.init_module
local reset = H.reset

setup(H.install_globals)
teardown(H.restore_globals)

describe("revive_ability", function()
	before_each(function()
		reset()
	end)

	describe("rescue priority", function()
		local function vec(x, y, z)
			return { x = x, y = y or 0, z = z or 0 }
		end

		local function make_priority_self(bot_unit, side, bot_data)
			local registered
			local aid_destination = {
				value = nil,
				store = function(self, value)
					self.value = value
				end,
				unbox = function(self)
					return self.value
				end,
			}
			local self = {
				_unit = bot_unit,
				_side = side,
				_behavior_component = {
					revive_with_urgent_target = false,
					interaction_unit = nil,
					target_ally_aid_destination = aid_destination,
				},
				_perception_component = {
					target_enemy = "priority_enemy",
					target_enemy_distance = 8,
					opportunity_target_enemy = "opportunity_enemy",
					priority_target_enemy = "priority_enemy",
					urgent_target_enemy = "urgent_enemy",
					target_ally = nil,
					target_ally_distance = math.huge,
					target_ally_needs_aid = false,
					target_ally_need_type = "n/a",
					force_aid = false,
				},
				_follow_component = {
					needs_destination_refresh = false,
				},
				_bot_group = {
					data = function()
						return bot_data or { [bot_unit] = {} }
					end,
					register_ally_needs_aid_priority = function(_, unit, target)
						registered = { unit = unit, target = target }
					end,
				},
			}

			return self, function()
				return registered
			end, aid_destination
		end

		before_each(function()
			init_module()
			for unit in pairs(_G.POSITION_LOOKUP) do
				_G.POSITION_LOOKUP[unit] = nil
			end
		end)

		it("assigns the nearest bot to a downed solo human and forces ally-aid path refresh", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			setup_human_unit(human, "knocked_down")
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(4)

			local self, registered = make_priority_self(bot, { valid_human_units = { human } })

			local applied = ReviveAbility.apply_human_revive_priority(self, bot)

			assert.is_true(applied)
			assert.equals(human, self._perception_component.target_ally)
			assert.equals("knocked_down", self._perception_component.target_ally_need_type)
			assert.is_true(self._perception_component.target_ally_needs_aid)
			assert.is_true(self._behavior_component.revive_with_urgent_target)
			assert.is_true(self._follow_component.needs_destination_refresh)
			assert.is_true(self._perception_component.force_aid)
			assert.is_nil(self._perception_component.target_enemy)
			assert.is_nil(self._perception_component.opportunity_target_enemy)
			assert.is_nil(self._perception_component.priority_target_enemy)
			assert.is_nil(self._perception_component.urgent_target_enemy)
			assert.equals(math.huge, self._perception_component.target_enemy_distance)
			assert.equals(bot, registered().unit)
			assert.equals(human, registered().target)
		end)

		it("opens the vanilla revive condition when the assigned rescuer can already interact", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			local can_interact_args
			setup_human_unit(human, "knocked_down")
			S.extensions[bot] = {
				interactor_system = test_helper.make_interactor_extension({
					can_interact = function(_, target, interaction_type)
						can_interact_args = { target = target, interaction_type = interaction_type }
						return true
					end,
				}),
			}
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(0.9)

			local self, _, aid_destination = make_priority_self(bot, { valid_human_units = { human } })

			local applied = ReviveAbility.apply_human_revive_priority(self, bot)

			assert.is_true(applied)
			assert.same({ target = human, interaction_type = "revive" }, can_interact_args)
			assert.equals(human, self._behavior_component.interaction_unit)
			assert.equals(_G.POSITION_LOOKUP[bot], aid_destination.value)
		end)

		it("does not open the vanilla revive condition outside interaction range", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			local can_interact_args
			setup_human_unit(human, "knocked_down")
			S.extensions[bot] = {
				interactor_system = test_helper.make_interactor_extension({
					max_interaction_distance = 2.5,
					can_interact = function(_, target, interaction_type)
						can_interact_args = { target = target, interaction_type = interaction_type }
						return true
					end,
				}),
			}
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(3)

			local self, _, aid_destination = make_priority_self(bot, { valid_human_units = { human } })

			local applied = ReviveAbility.apply_human_revive_priority(self, bot)

			assert.is_true(applied)
			assert.same({ target = human, interaction_type = "revive" }, can_interact_args)
			assert.is_nil(self._behavior_component.interaction_unit)
			assert.is_nil(aid_destination.value)
			assert.is_true(self._follow_component.needs_destination_refresh)
		end)

		it("does not assign a rescue target when the ally position is unavailable", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			setup_human_unit(human, "knocked_down")
			S.extensions[bot] = {
				interactor_system = test_helper.make_interactor_extension({
					max_interaction_distance = 2.5,
					can_interact = function()
						return true
					end,
				}),
			}
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = nil

			local self, _, aid_destination = make_priority_self(bot, { valid_human_units = { human } })

			local applied = ReviveAbility.apply_human_revive_priority(self, bot)

			assert.is_false(applied)
			assert.is_nil(self._perception_component.target_ally)
			assert.is_false(self._behavior_component.revive_with_urgent_target)
			assert.is_nil(self._behavior_component.interaction_unit)
			assert.is_nil(aid_destination.value)
			assert.is_false(self._follow_component.needs_destination_refresh)
		end)

		it("assigns the nearest bot to a netted solo human and forces remove-net path refresh", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			setup_human_unit(human, "walking", "netted")
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(4)

			local self, registered = make_priority_self(bot, { valid_human_units = { human } })

			local applied = ReviveAbility.apply_human_revive_priority(self, bot)

			assert.is_true(applied)
			assert.equals(human, self._perception_component.target_ally)
			assert.equals("netted", self._perception_component.target_ally_need_type)
			assert.is_true(self._perception_component.target_ally_needs_aid)
			assert.is_true(self._behavior_component.revive_with_urgent_target)
			assert.is_true(self._follow_component.needs_destination_refresh)
			assert.equals(bot, registered().unit)
			assert.equals(human, registered().target)
		end)

		it("assigns the nearest available bot to a netted bot ally", function()
			local rescuer = make_unit("bot_rescuer")
			local disabled_bot = make_unit("bot_netted")
			setup_human_unit(disabled_bot, "netted", "netted")
			_G.POSITION_LOOKUP[rescuer] = vec(0)
			_G.POSITION_LOOKUP[disabled_bot] = vec(3)

			local self, registered = make_priority_self(rescuer, {
				valid_human_units = {},
				valid_player_units = { rescuer, disabled_bot },
			}, {
				[rescuer] = {},
				[disabled_bot] = {},
			})

			local applied = ReviveAbility.apply_human_revive_priority(self, rescuer)

			assert.is_true(applied)
			assert.equals(disabled_bot, self._perception_component.target_ally)
			assert.equals("netted", self._perception_component.target_ally_need_type)
			assert.is_true(self._perception_component.target_ally_needs_aid)
			assert.is_true(self._behavior_component.revive_with_urgent_target)
			assert.is_true(self._follow_component.needs_destination_refresh)
			assert.equals(rescuer, registered().unit)
			assert.equals(disabled_bot, registered().target)
		end)

		describe("hogtied allies", function()
			local saved_extension_manager, saved_player_unit_spawn, saved_time_manager
			local players_by_unit, liquid_allows_assist, gameplay_t, path_status_by_ally

			local function make_player(is_human)
				return {
					is_human_controlled = function()
						return is_human
					end,
				}
			end

			-- Respawned players enter "hogtied" (respawn_beacon_extension.lua:120). SideSystem keeps
			-- them in player_units but leaves them out of the valid_* lists (side_system.lua:404-427).
			local function make_hogtied_ally(id, is_human, position)
				local ally = make_unit(id)
				setup_human_unit(ally, "hogtied")
				players_by_unit[ally] = make_player(is_human)
				_G.POSITION_LOOKUP[ally] = position
				return ally
			end

			local function make_rescuer(id, can_interact)
				local bot = make_unit(id)
				local calls = {}
				S.extensions[bot] = {
					interactor_system = test_helper.make_interactor_extension({
						can_interact = function(_, target, interaction_type)
							calls[#calls + 1] = { target = target, interaction_type = interaction_type }
							return can_interact ~= false
						end,
					}),
				}
				players_by_unit[bot] = make_player(false)
				_G.POSITION_LOOKUP[bot] = vec(0)
				return bot, calls
			end

			-- BotBehaviorExtension.ally_path_status (bot_behavior_extension.lua:975-979).
			local function make_rescuer_self(bot, side, bot_data)
				local self, registered, aid_destination = make_priority_self(bot, side, bot_data)
				self.ally_path_status = function(_, ally_unit)
					return path_status_by_ally[ally_unit]
				end
				return self, registered, aid_destination
			end

			before_each(function()
				players_by_unit = {}
				liquid_allows_assist = true
				gameplay_t = 50
				path_status_by_ally = {}
				S.debug_on = true

				local managers = _G.Managers
				saved_extension_manager = managers.state.extension
				saved_player_unit_spawn = managers.state.player_unit_spawn
				saved_time_manager = managers.time

				local liquid_area_system = test_helper.make_liquid_area_system_double({
					is_bots_allowed_to_assist_at_position = function()
						return liquid_allows_assist
					end,
				})
				managers.state.extension = {
					system = function(_, system_name)
						return system_name == "liquid_area_system" and liquid_area_system or nil
					end,
				}
				managers.state.player_unit_spawn = {
					owner = function(_, unit)
						return players_by_unit[unit]
					end,
				}
				managers.time = {
					time = function(_, clock_name)
						assert.equals("gameplay", clock_name)
						return gameplay_t
					end,
				}
			end)

			after_each(function()
				local managers = _G.Managers
				managers.state.extension = saved_extension_manager
				managers.state.player_unit_spawn = saved_player_unit_spawn
				managers.time = saved_time_manager
				S.debug_on = false
			end)

			it("rescues a hogtied human that is missing from valid_player_units", function()
				local bot, can_interact_calls = make_rescuer("bot_rescuer")
				local human = make_hogtied_ally("human_hogtied", true, vec(2))
				local self, registered, aid_destination = make_rescuer_self(bot, {
					valid_human_units = {},
					valid_player_units = { bot },
					player_units = { bot, human },
				})

				assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))

				local perception = self._perception_component
				assert.equals(human, perception.target_ally)
				assert.equals("hogtied", perception.target_ally_need_type)
				assert.is_true(perception.target_ally_needs_aid)
				assert.is_false(perception.force_aid)
				assert.is_false(self._behavior_component.revive_with_urgent_target)
				-- Not urgent: beacon guards stay targeted and no priority-aid registration.
				assert.equals("priority_enemy", perception.priority_target_enemy)
				assert.equals("urgent_enemy", perception.urgent_target_enemy)
				assert.is_nil(registered())
				assert.is_true(self._follow_component.needs_destination_refresh)
				assert.same({ target = human, interaction_type = "rescue" }, can_interact_calls[1])
				assert.equals(human, self._behavior_component.interaction_unit)
				assert.equals(_G.POSITION_LOOKUP[bot], aid_destination.value)
				assert.truthy(
					string.find(
						S.debug_logs[#S.debug_logs].message,
						"need_type=hogtied mode=non_urgent_interaction target_kind=human",
						1,
						true
					)
				)
				assert.truthy(string.find(S.debug_logs[#S.debug_logs].message, "cap=30", 1, true))
			end)

			it("rescues a hogtied bot ally", function()
				local bot = make_rescuer("bot_rescuer")
				local hogtied_bot = make_hogtied_ally("bot_hogtied", false, vec(6))
				local self = make_rescuer_self(bot, {
					valid_human_units = {},
					valid_player_units = { bot },
					player_units = { bot, hogtied_bot },
				}, {
					[bot] = {},
					[hogtied_bot] = {},
				})

				assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))

				assert.equals(hogtied_bot, self._perception_component.target_ally)
				assert.equals("hogtied", self._perception_component.target_ally_need_type)
				assert.is_nil(self._behavior_component.interaction_unit)
				assert.truthy(string.find(S.debug_logs[#S.debug_logs].message, "target_kind=bot", 1, true))
			end)

			it("skips a hogtied ally beyond the distance cap", function()
				local bot = make_rescuer("bot_rescuer")
				local human = make_hogtied_ally("human_hogtied", true, vec(31))
				local self = make_rescuer_self(bot, {
					valid_human_units = {},
					valid_player_units = { bot },
					player_units = { bot, human },
				})

				assert.is_false(ReviveAbility.apply_human_revive_priority(self, bot))

				assert.is_nil(self._perception_component.target_ally)
				assert.matches("hogtied rescue skipped", S.debug_logs[#S.debug_logs].message)
				assert.matches("reason=distance", S.debug_logs[#S.debug_logs].message)
			end)

			it("does not rescue hogtied allies when the distance cap is 0", function()
				init_module({ hogtied_rescue_distance = 0 })
				S.debug_on = true
				local bot = make_rescuer("bot_rescuer")
				local human = make_hogtied_ally("human_hogtied", true, vec(2))
				local self = make_rescuer_self(bot, {
					valid_human_units = {},
					valid_player_units = { bot },
					player_units = { bot, human },
				})

				assert.is_false(ReviveAbility.apply_human_revive_priority(self, bot))
				assert.is_nil(self._perception_component.target_ally)
			end)

			it("prefers a hogtied human over a closer downed bot", function()
				local bot = make_rescuer("bot_rescuer")
				local downed_bot = make_unit("bot_downed")
				setup_human_unit(downed_bot, "knocked_down")
				_G.POSITION_LOOKUP[downed_bot] = vec(2)
				local human = make_hogtied_ally("human_hogtied", true, vec(12))
				local self = make_rescuer_self(bot, {
					valid_human_units = {},
					valid_player_units = { bot, downed_bot },
					player_units = { bot, downed_bot, human },
				}, {
					[bot] = {},
					[downed_bot] = {},
				})

				assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))
				assert.equals(human, self._perception_component.target_ally)
				assert.equals("hogtied", self._perception_component.target_ally_need_type)
			end)

			it("prefers a downed human over a closer hogtied human", function()
				local bot = make_rescuer("bot_rescuer")
				local downed_human = make_unit("human_downed")
				setup_human_unit(downed_human, "knocked_down")
				_G.POSITION_LOOKUP[downed_human] = vec(12)
				local hogtied_human = make_hogtied_ally("human_hogtied", true, vec(2))
				local self = make_rescuer_self(bot, {
					valid_human_units = { downed_human },
					valid_player_units = { bot, downed_human },
					player_units = { bot, downed_human, hogtied_human },
				})

				assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))
				assert.equals(downed_human, self._perception_component.target_ally)
				assert.equals("knocked_down", self._perception_component.target_ally_need_type)
			end)

			it("prefers a downed bot over a closer hogtied bot", function()
				local bot = make_rescuer("bot_rescuer")
				local downed_bot = make_unit("bot_downed")
				setup_human_unit(downed_bot, "knocked_down")
				_G.POSITION_LOOKUP[downed_bot] = vec(12)
				local hogtied_bot = make_hogtied_ally("bot_hogtied", false, vec(2))
				local self = make_rescuer_self(bot, {
					valid_human_units = {},
					valid_player_units = { bot, downed_bot },
					player_units = { bot, downed_bot, hogtied_bot },
				}, {
					[bot] = {},
					[downed_bot] = {},
					[hogtied_bot] = {},
				})

				assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))
				assert.equals(downed_bot, self._perception_component.target_ally)
			end)

			it("waits out the vanilla retry window after a failed path to the hogtied ally", function()
				local bot = make_rescuer("bot_rescuer")
				local human = make_hogtied_ally("human_hogtied", true, vec(4))
				-- Within 5 m the retry window is 3 s (bot_perception_extension.lua:615-630).
				path_status_by_ally[human] = { failed = true, ignore_ally_from = 48 }
				local self = make_rescuer_self(bot, {
					valid_human_units = {},
					valid_player_units = { bot },
					player_units = { bot, human },
				})

				assert.is_false(ReviveAbility.apply_human_revive_priority(self, bot))
				assert.matches("reason=path_failed", S.debug_logs[#S.debug_logs].message)

				gameplay_t = 51.5
				assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))
				assert.equals(human, self._perception_component.target_ally)
			end)

			it("skips a hogtied ally the bot cannot interact with", function()
				local bot = make_rescuer("bot_rescuer", false)
				local human = make_hogtied_ally("human_hogtied", true, vec(4))
				local self = make_rescuer_self(bot, {
					valid_human_units = {},
					valid_player_units = { bot },
					player_units = { bot, human },
				})

				assert.is_false(ReviveAbility.apply_human_revive_priority(self, bot))
				assert.matches("reason=interaction_unavailable", S.debug_logs[#S.debug_logs].message)
			end)

			it("skips a hogtied ally inside a liquid area that forbids bot assistance", function()
				liquid_allows_assist = false
				local bot = make_rescuer("bot_rescuer")
				local human = make_hogtied_ally("human_hogtied", true, vec(4))
				local self = make_rescuer_self(bot, {
					valid_human_units = {},
					valid_player_units = { bot },
					player_units = { bot, human },
				})

				assert.is_false(ReviveAbility.apply_human_revive_priority(self, bot))
				assert.matches("reason=liquid", S.debug_logs[#S.debug_logs].message)
			end)

			it("leaves a hogtied ally to a nearer bot", function()
				local far_bot = make_rescuer("bot_far")
				local near_bot = make_unit("bot_near")
				_G.POSITION_LOOKUP[near_bot] = vec(9)
				local human = make_hogtied_ally("human_hogtied", true, vec(10))
				local self = make_rescuer_self(far_bot, {
					valid_human_units = {},
					valid_player_units = { far_bot, near_bot },
					player_units = { far_bot, near_bot, human },
				}, {
					[far_bot] = {},
					[near_bot] = {},
				})

				assert.is_false(ReviveAbility.apply_human_revive_priority(self, far_bot))
				assert.is_nil(self._perception_component.target_ally)
			end)
		end)

		it("prioritizes the disabler for pounced allies instead of forcing an unsupported interaction", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			local hound = make_unit("hound")
			setup_human_unit(human, "pounced", "pounced", hound)
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(4)
			_G.POSITION_LOOKUP[hound] = vec(4.5)
			S.debug_on = true

			local self, registered = make_priority_self(bot, { valid_human_units = { human } })

			local applied = ReviveAbility.apply_human_revive_priority(self, bot)

			assert.is_true(applied)
			assert.equals(human, self._perception_component.target_ally)
			assert.equals("pounced", self._perception_component.target_ally_need_type)
			assert.is_false(self._perception_component.target_ally_needs_aid)
			assert.equals(hound, self._perception_component.target_enemy)
			assert.equals(hound, self._perception_component.priority_target_enemy)
			assert.equals(hound, self._perception_component.urgent_target_enemy)
			assert.is_false(self._perception_component.force_aid)
			assert.truthy(
				string.find(S.debug_logs[1].message, "need_type=pounced mode=disabler target_kind=human", 1, true)
			)
			assert.is_nil(registered())
		end)

		it("logs when a disabler rescue clears the disabled ally state", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			local hound = make_unit("hound")
			local components = setup_human_unit(human, "pounced", "pounced", hound)
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(4)
			_G.POSITION_LOOKUP[hound] = vec(4.5)
			S.debug_on = true

			local self = make_priority_self(bot, { valid_human_units = { human } })

			assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))
			components.character_state.state_name = "walking"
			components.disabled_character_state.is_disabled = false
			components.disabled_character_state.disabling_type = "none"
			components.disabled_character_state.disabling_unit = nil
			assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))

			assert.matches("rescue disabled state cleared", S.debug_logs[#S.debug_logs].message)
			assert.matches("need_type=pounced", S.debug_logs[#S.debug_logs].message)
		end)

		it("prioritizes disablers for hard-disabled allies that cannot be interact-rescued", function()
			local cases = {
				{ disabling_type = "pounced", enemy = "hound" },
				{ disabling_type = "mutant_charged", enemy = "mutant" },
				{ disabling_type = "grabbed", enemy = "chaos_spawn" },
				{ disabling_type = "consumed", enemy = "beast_of_nurgle" },
				{ disabling_type = "warp_grabbed", enemy = "daemonhost" },
			}

			for i, case in ipairs(cases) do
				init_module()
				local bot = make_unit("bot_" .. i)
				local human = make_unit("human_" .. i)
				local disabler = make_unit(case.enemy .. "_" .. i)
				setup_human_unit(human, case.disabling_type, case.disabling_type, disabler)
				_G.POSITION_LOOKUP[bot] = vec(0)
				_G.POSITION_LOOKUP[human] = vec(4)
				_G.POSITION_LOOKUP[disabler] = vec(4.5)

				local self = make_priority_self(bot, { valid_human_units = { human } })

				assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot), case.disabling_type)
				assert.equals(human, self._perception_component.target_ally)
				assert.equals(case.disabling_type, self._perception_component.target_ally_need_type)
				assert.is_false(self._perception_component.target_ally_needs_aid)
				assert.is_false(self._behavior_component.revive_with_urgent_target)
				assert.equals(disabler, self._perception_component.target_enemy)
				assert.equals(disabler, self._perception_component.priority_target_enemy)
				assert.equals(disabler, self._perception_component.urgent_target_enemy)
			end
		end)

		it("prefers a disabled human over a closer disabled bot", function()
			local rescuer = make_unit("bot_rescuer")
			local disabled_bot = make_unit("bot_netted")
			local disabled_human = make_unit("human_netted")
			setup_human_unit(disabled_bot, "netted", "netted")
			setup_human_unit(disabled_human, "netted", "netted")
			_G.POSITION_LOOKUP[rescuer] = vec(0)
			_G.POSITION_LOOKUP[disabled_bot] = vec(2)
			_G.POSITION_LOOKUP[disabled_human] = vec(10)

			local self = make_priority_self(rescuer, {
				valid_human_units = { disabled_human },
				valid_player_units = { rescuer, disabled_bot, disabled_human },
			}, {
				[rescuer] = {},
				[disabled_bot] = {},
			})

			local applied = ReviveAbility.apply_human_revive_priority(self, rescuer)

			assert.is_true(applied)
			assert.equals(disabled_human, self._perception_component.target_ally)
			assert.equals("netted", self._perception_component.target_ally_need_type)
			assert.is_true(self._perception_component.target_ally_needs_aid)
		end)

		it("does not assign a disabled bot as the rescuer", function()
			local disabled_rescuer = make_unit("bot_disabled")
			local human = make_unit("human_downed")
			setup_human_unit(disabled_rescuer, "pounced", "pounced", make_unit("hound"))
			setup_human_unit(human, "knocked_down")
			_G.POSITION_LOOKUP[disabled_rescuer] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(4)

			local self = make_priority_self(disabled_rescuer, { valid_human_units = { human } })

			local applied = ReviveAbility.apply_human_revive_priority(self, disabled_rescuer)

			assert.is_false(applied)
			assert.is_nil(self._perception_component.target_ally)
			assert.is_false(self._behavior_component.revive_with_urgent_target)
		end)

		it("leaves non-nearest bots unassigned when multiple bots can reach the downed human", function()
			local far_bot = make_unit("bot_far")
			local near_bot = make_unit("bot_near")
			local human = make_unit("human_1")
			setup_human_unit(human, "knocked_down")
			_G.POSITION_LOOKUP[far_bot] = vec(0)
			_G.POSITION_LOOKUP[near_bot] = vec(8)
			_G.POSITION_LOOKUP[human] = vec(10)

			local self = make_priority_self(far_bot, { valid_human_units = { human } }, {
				[far_bot] = {},
				[near_bot] = {},
			})

			local applied = ReviveAbility.apply_human_revive_priority(self, far_bot)

			assert.is_false(applied)
			assert.is_nil(self._perception_component.target_ally)
			assert.is_false(self._behavior_component.revive_with_urgent_target)
		end)

		it("keeps the first assigned bot briefly even when another bot becomes slightly closer", function()
			local first_bot = make_unit("bot_first")
			local second_bot = make_unit("bot_second")
			local human = make_unit("human_1")
			setup_human_unit(human, "knocked_down")
			_G.POSITION_LOOKUP[first_bot] = vec(0)
			_G.POSITION_LOOKUP[second_bot] = vec(4)
			_G.POSITION_LOOKUP[human] = vec(1)

			local bot_data = {
				[first_bot] = {},
				[second_bot] = {},
			}
			local first_self = make_priority_self(first_bot, { valid_human_units = { human } }, bot_data)
			local second_self = make_priority_self(second_bot, { valid_human_units = { human } }, bot_data)

			assert.is_true(ReviveAbility.apply_human_revive_priority(first_self, first_bot))

			S.fixed_t = 101
			_G.POSITION_LOOKUP[first_bot] = vec(1.3)
			_G.POSITION_LOOKUP[second_bot] = vec(0.8)

			assert.is_false(ReviveAbility.apply_human_revive_priority(second_self, second_bot))
			assert.is_nil(second_self._perception_component.target_ally)
			assert.is_false(second_self._behavior_component.revive_with_urgent_target)
			assert.is_true(ReviveAbility.apply_human_revive_priority(first_self, first_bot))
			assert.equals(human, first_self._perception_component.target_ally)
		end)

		it("allows a closer bot to take over after the revive owner lease expires", function()
			local first_bot = make_unit("bot_first")
			local second_bot = make_unit("bot_second")
			local human = make_unit("human_1")
			setup_human_unit(human, "knocked_down")
			_G.POSITION_LOOKUP[first_bot] = vec(0)
			_G.POSITION_LOOKUP[second_bot] = vec(4)
			_G.POSITION_LOOKUP[human] = vec(1)

			local bot_data = {
				[first_bot] = {},
				[second_bot] = {},
			}
			local first_self = make_priority_self(first_bot, { valid_human_units = { human } }, bot_data)
			local second_self = make_priority_self(second_bot, { valid_human_units = { human } }, bot_data)

			assert.is_true(ReviveAbility.apply_human_revive_priority(first_self, first_bot))

			S.fixed_t = 105
			_G.POSITION_LOOKUP[first_bot] = vec(5)
			_G.POSITION_LOOKUP[second_bot] = vec(1.2)

			assert.is_true(ReviveAbility.apply_human_revive_priority(second_self, second_bot))
			assert.equals(human, second_self._perception_component.target_ally)
			assert.is_true(second_self._behavior_component.revive_with_urgent_target)
		end)

		it("releases the current owner when another bot becomes much closer", function()
			local first_bot = make_unit("bot_first")
			local second_bot = make_unit("bot_second")
			local human = make_unit("human_1")
			setup_human_unit(human, "knocked_down")
			_G.POSITION_LOOKUP[first_bot] = vec(0)
			_G.POSITION_LOOKUP[second_bot] = vec(8)
			_G.POSITION_LOOKUP[human] = vec(1)

			local bot_data = {
				[first_bot] = {},
				[second_bot] = {},
			}
			local first_self = make_priority_self(first_bot, { valid_human_units = { human } }, bot_data)
			local second_self = make_priority_self(second_bot, { valid_human_units = { human } }, bot_data)

			assert.is_true(ReviveAbility.apply_human_revive_priority(first_self, first_bot))

			S.fixed_t = 101
			_G.POSITION_LOOKUP[first_bot] = vec(8)
			_G.POSITION_LOOKUP[second_bot] = vec(1.2)

			assert.is_true(ReviveAbility.apply_human_revive_priority(first_self, first_bot))
			assert.is_nil(first_self._perception_component.target_ally)
			assert.is_false(first_self._behavior_component.revive_with_urgent_target)
			assert.is_true(ReviveAbility.apply_human_revive_priority(second_self, second_bot))
			assert.equals(human, second_self._perception_component.target_ally)
			assert.is_true(second_self._behavior_component.revive_with_urgent_target)
			assert.is_false(ReviveAbility.apply_human_revive_priority(first_self, first_bot))
			assert.is_nil(first_self._perception_component.target_ally)
			assert.is_false(first_self._behavior_component.revive_with_urgent_target)
		end)

		it("keeps reviving a downed bot when a downed human is covered by a nearer bot", function()
			local bot_a = make_unit("bot_a")
			local bot_b = make_unit("bot_b")
			local downed_bot = make_unit("bot_downed")
			local human = make_unit("human_1")
			setup_human_unit(downed_bot, "knocked_down")
			local human_components = setup_human_unit(human, "walking")
			_G.POSITION_LOOKUP[bot_a] = vec(0)
			_G.POSITION_LOOKUP[downed_bot] = vec(2)
			_G.POSITION_LOOKUP[bot_b] = vec(9)
			_G.POSITION_LOOKUP[human] = vec(10)
			S.debug_on = true

			local side = {
				valid_human_units = { human },
				valid_player_units = { bot_a, bot_b, downed_bot, human },
			}
			local bot_data = {
				[bot_a] = {},
				[bot_b] = {},
				[downed_bot] = {},
			}
			local a_self = make_priority_self(bot_a, side, bot_data)
			local b_self = make_priority_self(bot_b, side, bot_data)

			assert.is_true(ReviveAbility.apply_human_revive_priority(a_self, bot_a))
			assert.equals(downed_bot, a_self._perception_component.target_ally)
			-- The engine points interaction_unit at target_ally on destination refresh
			-- (bot_behavior_extension.lua:686).
			a_self._behavior_component.interaction_unit = downed_bot

			S.fixed_t = 101
			human_components.character_state.state_name = "knocked_down"

			assert.is_true(ReviveAbility.apply_human_revive_priority(a_self, bot_a))
			assert.equals(downed_bot, a_self._perception_component.target_ally)
			assert.equals(downed_bot, a_self._behavior_component.interaction_unit)
			assert.is_true(a_self._perception_component.target_ally_needs_aid)

			assert.is_true(ReviveAbility.apply_human_revive_priority(b_self, bot_b))
			assert.equals(human, b_self._perception_component.target_ally)

			local covered_logged = false
			for i = 1, #S.debug_logs do
				if S.debug_logs[i].key == "rescue_candidate_covered:" .. tostring(human) .. ":" .. tostring(bot_a) then
					covered_logged = true
				end
			end
			assert.is_true(covered_logged)
		end)

		it("still prioritizes a downed human over bot or enemy targets when another human is active", function()
			local bot = make_unit("bot_1")
			local downed_human = make_unit("human_downed")
			local active_human = make_unit("human_active")
			setup_human_unit(downed_human, "knocked_down")
			setup_human_unit(active_human, "walking")
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[downed_human] = vec(5)
			_G.POSITION_LOOKUP[active_human] = vec(1)

			local self = make_priority_self(bot, { valid_human_units = { active_human, downed_human } })

			local applied = ReviveAbility.apply_human_revive_priority(self, bot)

			assert.is_true(applied)
			assert.equals(downed_human, self._perception_component.target_ally)
			assert.is_true(self._behavior_component.revive_with_urgent_target)
		end)

		it("logs priority assignments with bot and human discriminators", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			setup_human_unit(human, "knocked_down")
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(4)
			S.debug_on = true

			local self = make_priority_self(bot, { valid_human_units = { human } })

			assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))

			assert.equals(1, #S.debug_logs)
			assert.equals("human_revive_priority:" .. tostring(bot) .. ":" .. tostring(human), S.debug_logs[1].key)
			assert.truthy(string.find(S.debug_logs[1].message, "[bot=1]", 1, true))
			assert.truthy(string.find(S.debug_logs[1].message, "target=" .. tostring(human), 1, true))
		end)

		it("cleans up its forced target when the human is no longer knocked down", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			setup_human_unit(human, "knocked_down")
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(4)

			local self = make_priority_self(bot, { valid_human_units = { human } })
			assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))
			self._behavior_component.interaction_unit = human

			setup_human_unit(human, "walking")
			local cleared = ReviveAbility.apply_human_revive_priority(self, bot)

			assert.is_true(cleared)
			assert.is_nil(self._perception_component.target_ally)
			assert.equals("n/a", self._perception_component.target_ally_need_type)
			assert.is_false(self._perception_component.target_ally_needs_aid)
			assert.is_false(self._perception_component.force_aid)
			assert.is_false(self._behavior_component.revive_with_urgent_target)
			assert.is_nil(self._behavior_component.interaction_unit)
			assert.is_true(self._follow_component.needs_destination_refresh)
		end)

		it("cleans up its forced target when the setting is disabled", function()
			local bot = make_unit("bot_1")
			local human = make_unit("human_1")
			setup_human_unit(human, "knocked_down")
			_G.POSITION_LOOKUP[bot] = vec(0)
			_G.POSITION_LOOKUP[human] = vec(4)

			local self = make_priority_self(bot, { valid_human_units = { human } })
			assert.is_true(ReviveAbility.apply_human_revive_priority(self, bot))

			init_module({ disabled_features = { human_revive_priority = true } })
			local cleared = ReviveAbility.apply_human_revive_priority(self, bot)

			assert.is_true(cleared)
			assert.is_nil(self._perception_component.target_ally)
			assert.is_false(self._behavior_component.revive_with_urgent_target)
		end)
	end)
end)

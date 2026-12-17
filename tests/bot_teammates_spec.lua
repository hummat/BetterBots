local test_helper = require("tests.test_helper")
local MissionBuffsEngine = require("tests.mission_buffs_engine")

local PLAYER_UNIT_STATUS_PATH = "scripts/utilities/attack/player_unit_status"

-- PlayerUnitStatus.is_dead_for_mission_failure (player_unit_status.lua:78-81, 120-124).
local MISSION_FAILURE_DEAD_STATES = { dead = true, hogtied = true }
local PlayerUnitStatus = {
	is_dead_for_mission_failure = function(character_state_component)
		return MISSION_FAILURE_DEAD_STATES[character_state_component.state_name]
	end,
}

-- mission_objective_zone_capture_extension.lua:7-12
local PROGRESSION_PER_PLAYER_AMOUNT = { 0.4, 0.6, 0.8, 1 }

-- HumanPlayer members (human_player.lua); BotPlayer inherits them and reports not human-controlled
-- with a nil account id (bot_player.lua, player_manager.lua:292-298).
local PlayerMethods = {}
PlayerMethods.__index = PlayerMethods

function PlayerMethods:unique_id()
	return self._unique_id
end

function PlayerMethods:peer_id()
	return self._peer_id
end

function PlayerMethods:local_player_id()
	return self._local_player_id
end

function PlayerMethods:account_id()
	return self._account_id
end

function PlayerMethods:is_human_controlled()
	return self._human
end

function PlayerMethods:archetype_name()
	return self._archetype_name
end

function PlayerMethods:slot()
	return self._slot
end

function PlayerMethods:unit_is_alive()
	return ALIVE[self.player_unit] == true
end

local function make_capture_extension_class()
	local MissionObjectiveZoneCaptureExtension = {}

	-- mission_objective_zone_capture_extension.lua:340-376
	MissionObjectiveZoneCaptureExtension.players_inside_status = function(self)
		local players_in_zone = 0
		local total_players = 0
		local player_manager = Managers.player
		local players = player_manager:players()

		for _, player in pairs(players) do
			local valid_player = player:is_human_controlled()
			local player_unit = player.player_unit

			if valid_player and player_unit and ALIVE[player_unit] then
				local player_position = POSITION_LOOKUP[player_unit]
				local dead = false
				local unit_data_extension = ScriptUnit.has_extension(player_unit, "unit_data_system")

				if unit_data_extension then
					local character_state_component = unit_data_extension:read_component("character_state")

					if PlayerUnitStatus.is_dead_for_mission_failure(character_state_component) then
						dead = true
					end
				end

				if not dead then
					if self:point_in_zone(player_position) then
						players_in_zone = players_in_zone + 1
					end

					total_players = total_players + 1
				end
			end
		end

		local num_players_needed = self._required_number_of_players

		if self._require_half_playes then
			num_players_needed = math.max(num_players_needed, math.ceil(total_players / 2))
		end

		return num_players_needed <= players_in_zone, players_in_zone, num_players_needed
	end

	-- The zone volume test (mission_objective_zone_capture_extension.lua:378) reduced to a flag.
	MissionObjectiveZoneCaptureExtension.point_in_zone = function(_, position)
		return position.inside == true
	end

	return MissionObjectiveZoneCaptureExtension
end

describe("bot_teammates", function()
	local BotTeammates
	local saved_globals
	local saved_player_unit_status
	local debug_logs
	local zones_enabled
	local boons_enabled
	local host_singleplay
	local extensions
	local players
	local next_unit_id
	local alive_units

	local function make_mod()
		return {
			hook = function(_, target, method_name, handler)
				local original = target[method_name]
				assert(original, "hooked missing method " .. method_name)
				target[method_name] = function(...)
					return handler(original, ...)
				end
			end,
		}
	end

	local function add_player(opts)
		next_unit_id = next_unit_id + 1
		local unit = { label = opts.label }
		local applied = {}
		local next_index = 0

		alive_units[unit] = true
		POSITION_LOOKUP[unit] = { inside = opts.inside == true }
		extensions[unit] = {
			unit_data_system = test_helper.make_player_unit_data_extension({
				character_state = { state_name = opts.state_name or "walking" },
			}),
			buff_system = test_helper.make_player_buff_extension({
				overrides = {
					add_externally_controlled_buff = function(_, template_name)
						next_index = next_index + 1
						applied[next_index] = template_name
						return nil, next_index, nil
					end,
					remove_externally_controlled_buff = function(_, local_index)
						applied[local_index] = nil
					end,
				},
			}),
		}

		local player = setmetatable({
			player_unit = unit,
			_unique_id = "unique_" .. next_unit_id,
			_peer_id = MissionBuffsEngine.HOST_PEER_ID,
			_local_player_id = next_unit_id,
			_account_id = opts.human and ("account_" .. next_unit_id) or nil,
			_human = opts.human == true,
			_archetype_name = opts.archetype_name or "veteran",
			_slot = opts.slot,
			applied = applied,
		}, PlayerMethods)
		players[#players + 1] = player

		return player
	end

	local function applied_buffs(player)
		local names = {}
		for _, buff_name in pairs(player.applied) do
			names[#names + 1] = buff_name
		end
		table.sort(names)

		return names
	end

	local function count_buffs(player, predicate)
		local count = 0
		for _, buff_name in pairs(player.applied) do
			if predicate(buff_name) then
				count = count + 1
			end
		end

		return count
	end

	local function is_family_buff(buff_name)
		local data = MissionBuffsEngine.HordesBuffsData[buff_name]
		return data ~= nil and data.is_family_buff == true
	end

	local function is_legendary_buff(buff_name)
		return buff_name:find("^legendary_") ~= nil
	end

	local function find_logs(key)
		local found = {}
		for i = 1, #debug_logs do
			if debug_logs[i].key == key then
				found[#found + 1] = debug_logs[i]
			end
		end

		return found
	end

	before_each(function()
		saved_globals = {
			Managers = rawget(_G, "Managers"),
			ALIVE = rawget(_G, "ALIVE"),
			POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP"),
			ScriptUnit = rawget(_G, "ScriptUnit"),
		}
		saved_player_unit_status = package.loaded[PLAYER_UNIT_STATUS_PATH]
		package.loaded[PLAYER_UNIT_STATUS_PATH] = PlayerUnitStatus

		extensions = {}
		players = {}
		next_unit_id = 0
		debug_logs = {}
		zones_enabled = true
		boons_enabled = true
		host_singleplay = true

		alive_units = {}
		_G.ALIVE = alive_units
		_G.POSITION_LOOKUP = {}
		_G.ScriptUnit = test_helper.make_script_unit_mock(extensions)
		-- PlayerManager.players/human_players/bot_players/local_player (player_manager.lua).
		_G.Managers = {
			player = {
				players = function()
					return players
				end,
				human_players = function()
					local humans = {}
					for i = 1, #players do
						if players[i]:is_human_controlled() then
							humans[#humans + 1] = players[i]
						end
					end
					return humans
				end,
				bot_players = function()
					local bots = {}
					for i = 1, #players do
						if not players[i]:is_human_controlled() then
							bots[#bots + 1] = players[i]
						end
					end
					return bots
				end,
				local_player = function(_, local_player_id)
					assert(local_player_id == 1)
					return players[1]
				end,
			},
		}

		math.randomseed(7)
		BotTeammates = dofile("scripts/mods/BetterBots/bot_teammates.lua")
		BotTeammates.init({
			mod = make_mod(),
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = { key = key, message = message }
			end,
			debug_enabled = function()
				return true
			end,
			unit_label = function(unit)
				return unit and unit.label or "nil"
			end,
			fixed_time = function()
				return 0
			end,
			capture_zones_enabled = function()
				return zones_enabled
			end,
			mortis_boons_enabled = function()
				return boons_enabled
			end,
			is_host_singleplay = function()
				return host_singleplay
			end,
		})
	end)

	after_each(function()
		for name, value in pairs(saved_globals) do
			rawset(_G, name, value)
		end
		package.loaded[PLAYER_UNIT_STATUS_PATH] = saved_player_unit_status
	end)

	describe("capture zones", function()
		local Extension
		local zone

		before_each(function()
			Extension = make_capture_extension_class()
			BotTeammates.install_capture_extension_hooks(Extension)
			zone = setmetatable({
				_objective_name = "objective_test",
				_required_number_of_players = 1,
				_require_half_playes = false,
			}, { __index = Extension })
		end)

		it("counts bots in the zone toward the capture speed", function()
			add_player({ label = "human", human = true, inside = true })
			add_player({ label = "bot2", slot = 2, inside = true })
			add_player({ label = "bot3", slot = 3, inside = true })
			add_player({ label = "bot4", slot = 4, inside = false })

			local fulfilled, players_in_zone, num_players_needed = zone:players_inside_status()

			assert.is_true(fulfilled)
			assert.equals(3, players_in_zone)
			assert.equals(1, num_players_needed)
			assert.equals(0.8, PROGRESSION_PER_PLAYER_AMOUNT[players_in_zone])
		end)

		it("holds a zone that needs half the team with only bots inside", function()
			zone._require_half_playes = true
			add_player({ label = "human", human = true, inside = false })
			add_player({ label = "bot2", slot = 2, inside = true })
			add_player({ label = "bot3", slot = 3, inside = true })
			add_player({ label = "bot4", slot = 4, inside = true, state_name = "dead" })

			local fulfilled, players_in_zone, num_players_needed = zone:players_inside_status()

			-- three living players, so half the team is two
			assert.equals(2, num_players_needed)
			assert.equals(2, players_in_zone)
			assert.is_true(fulfilled)
		end)

		it("caps a fifth player at the last speed step but keeps the real count for the requirement", function()
			zone._require_half_playes = true
			zone._required_number_of_players = 5
			add_player({ label = "human", human = true, inside = true })
			for slot = 2, 5 do
				add_player({ label = "bot" .. slot, slot = slot, inside = true })
			end

			local fulfilled, players_in_zone, num_players_needed = zone:players_inside_status()

			assert.is_true(fulfilled)
			assert.equals(5, num_players_needed)
			assert.equals(4, players_in_zone)
			assert.is_not_nil(PROGRESSION_PER_PLAYER_AMOUNT[players_in_zone])
		end)

		it("logs each new count once while bots are in the zone", function()
			add_player({ label = "human", human = true, inside = true })
			add_player({ label = "bot2", slot = 2, inside = true })

			zone:players_inside_status()
			zone:players_inside_status()

			local logs = find_logs("bot_capture_zone:objective_test:2")
			assert.equals(1, #logs)
			assert.truthy(logs[1].message:find("1 bots", 1, true))
		end)

		it("leaves vanilla counting when the toggle is off or the session is not a local solo host", function()
			add_player({ label = "human", human = true, inside = true })
			add_player({ label = "bot2", slot = 2, inside = true })

			zones_enabled = false
			local _, off_count = zone:players_inside_status()
			assert.equals(1, off_count)

			zones_enabled = true
			host_singleplay = false
			local _, remote_count = zone:players_inside_status()
			assert.equals(1, remote_count)
			assert.equals(0, #debug_logs)
		end)
	end)

	describe("mortis trials boons", function()
		local engine
		local manager
		local handler
		local game_mode
		local ui

		local function players_data()
			return handler._persistent_data._persistent_data.players_data
		end

		local function bot_data(bot)
			return players_data()["bb_bot_" .. bot:unique_id()]
		end

		local function spawn(player)
			-- game_mode_survival.lua:893 triggers mission_buffs_event_player_spawned for every player.
			manager:_manage_player_spawn(player, false)
		end

		before_each(function()
			engine = MissionBuffsEngine.build()
			BotTeammates.install_horde_manager_hooks(engine.HordeMissionBuffsManager)
			BotTeammates.install_selector_hooks(engine.MissionBuffsSelector)
			BotTeammates.install_handler_hooks(engine.MissionBuffsHandler)

			-- GameModeSurvival members the mission buffs code calls (game_mode_survival.lua).
			game_mode = {
				last_wave_completed = 0,
				wave_one_events = {},
				get_last_wave_completed = function(self)
					return self.last_wave_completed
				end,
				get_islands_completed = function()
					return 0
				end,
				can_start_wave_one = function(self)
					self.wave_one_events[#self.wave_one_events + 1] = "start"
				end,
				wait_for_players_to_choose_family = function(self)
					self.wave_one_events[#self.wave_one_events + 1] = "wait"
				end,
			}
			-- MissionBuffsUIManager members the host branches call (mission_buffs_ui_manager.lua).
			ui = {
				choices = {},
				notifications = {},
				queue_choice_selection_ui = function(self, is_buff_family_choice, options)
					self.choices[#self.choices + 1] =
						{ is_buff_family_choice = is_buff_family_choice, options = options }
				end,
				queue_buff_received_notification_ui = function(self, buff_name)
					self.notifications[#self.notifications + 1] = buff_name
				end,
				current_choice_resolved = function() end,
			}

			manager = engine.HordeMissionBuffsManager:new(true, game_mode, ui)
			handler = manager._mission_buffs_handler
		end)

		local function start_with_bots()
			local human = add_player({ label = "human", human = true })
			local bots = {
				add_player({ label = "bot2", slot = 2, archetype_name = "zealot" }),
				add_player({ label = "bot3", slot = 3, archetype_name = "psyker" }),
				add_player({ label = "bot4", slot = 4, archetype_name = "ogryn" }),
			}

			for i = 1, #players do
				spawn(players[i])
			end

			-- flow_callbacks.lua:3593 -> HordeMissionBuffsManager._request_buff_family_choice
			manager:_request_buff_family_choice(3)

			return human, bots
		end

		it("gives every bot its own family and family buff while the human keeps the only choice UI", function()
			local human, bots = start_with_bots()

			assert.equals(1, #ui.choices)
			assert.is_true(ui.choices[1].is_buff_family_choice)

			manager:_notify_server_buff_choice(1)

			local human_family = handler:get_buff_family_selected_by_player(human)
			assert.is_not_nil(human_family)
			assert.equals(human_family, manager._local_player_active_buff_family)
			assert.equals(1, count_buffs(human, is_family_buff))
			assert.same(
				applied_buffs(human),
				(function()
					local names = {}
					for i = 1, #ui.notifications do
						names[i] = ui.notifications[i]
					end
					table.sort(names)
					return names
				end)()
			)

			for i = 1, #bots do
				local data = bot_data(bots[i])
				assert.is_not_nil(data, "missing data for " .. bots[i].player_unit.label)
				assert.is_not_nil(data.buff_family_chosen)
				assert.is_nil(data.current_choice)
				assert.equals(1, count_buffs(bots[i], is_family_buff))
				assert.equals(1, data.num_family_buffs_received)
			end

			local num_entries = 0
			for _ in pairs(players_data()) do
				num_entries = num_entries + 1
			end
			assert.equals(4, num_entries)
			assert.same({ "wait", "start" }, game_mode.wave_one_events)
		end)

		it("resolves each bot's legendary choice at random from the bot's own pool", function()
			local human, bots = start_with_bots()
			manager:_notify_server_buff_choice(1)
			game_mode.last_wave_completed = 3

			-- game_mode_survival.lua:706 -> HordeMissionBuffsManager._request_legendary_buff_choice
			manager:_request_legendary_buff_choice(3)

			assert.equals(2, #ui.choices)
			assert.is_false(ui.choices[2].is_buff_family_choice)
			assert.equals(0, count_buffs(human, is_legendary_buff))

			for i = 1, #bots do
				assert.equals(1, count_buffs(bots[i], is_legendary_buff))
				assert.is_nil(bot_data(bots[i]).current_choice)
			end

			-- the human picks from a full choice: the bots drew from their own pools
			manager:_notify_server_buff_choice(2)
			assert.equals(1, count_buffs(human, is_legendary_buff))
		end)

		it("catches a late bot up through its queued choices after its family pick", function()
			local human = add_player({ label = "human", human = true })
			spawn(human)
			manager:_request_buff_family_choice(3)
			manager:_notify_server_buff_choice(1)
			game_mode.last_wave_completed = 6
			local events_before = #game_mode.wave_one_events

			local bot = add_player({ label = "bot2", slot = 2 })
			spawn(bot)

			-- waves 3 and 6 grant legendary choices; waves 1, 2, 4 and 5 plus the start grant family buffs
			-- (hordes_mode_settings.lua:12-25, horde_mission_buffs_manager.lua:271-291)
			assert.equals(2, count_buffs(bot, is_legendary_buff))
			assert.equals(5, count_buffs(bot, is_family_buff))
			assert.is_nil(bot_data(bot).current_choice)
			assert.equals(0, #bot_data(bot).choices_queue)
			assert.equals(1, #ui.choices)
			assert.equals(events_before, #game_mode.wave_one_events)
		end)

		it("gives buffs for everyone and the spawn immunity to bots, and removes them again", function()
			local _, bots = start_with_bots()
			manager:_notify_server_buff_choice(1)

			handler:give_buff_to_all("legendary_5")
			-- game_mode_survival.lua:895-897
			manager:give_player_silent_buff_not_saved_to_player_data(
				bots[1],
				"hordes_buff_damage_immunity_after_game_end"
			)

			for i = 1, #bots do
				assert.equals(
					1,
					count_buffs(bots[i], function(name)
						return name == "legendary_5"
					end)
				)
			end
			assert.equals(
				1,
				count_buffs(bots[1], function(name)
					return name == "hordes_buff_damage_immunity_after_game_end"
				end)
			)
			assert.is_nil(bot_data(bots[1]).buffs_received.hordes_buff_damage_immunity_after_game_end)

			handler:remove_buff_from_all("legendary_5")

			for i = 1, #bots do
				assert.equals(
					0,
					count_buffs(bots[i], function(name)
						return name == "legendary_5"
					end)
				)
				assert.is_nil(bot_data(bots[i]).buffs_received.legendary_5)
			end
		end)

		it("logs each bot's family and each new buff once", function()
			local _, bots = start_with_bots()
			manager:_notify_server_buff_choice(1)
			handler:give_buff_to_all("legendary_5")
			handler:give_buff_to_all("legendary_5")

			assert.equals(1, #find_logs("bot_mortis_boons:family:bot2"))
			assert.equals(1, #find_logs("bot_mortis_boons:buff:bot2:legendary_5"))
			assert.truthy(
				find_logs("bot_mortis_boons:family:bot2")[1].message:find(bot_data(bots[1]).buff_family_chosen, 1, true)
			)
		end)

		it("leaves bots out when the toggle is off", function()
			boons_enabled = false
			local human, bots = start_with_bots()
			manager:_notify_server_buff_choice(1)
			handler:give_buff_to_all("legendary_5")
			manager:give_player_silent_buff_not_saved_to_player_data(
				bots[1],
				"hordes_buff_damage_immunity_after_game_end"
			)

			assert.is_not_nil(players_data()[human:account_id()])
			for i = 1, #bots do
				assert.is_nil(bot_data(bots[i]))
				assert.same({}, applied_buffs(bots[i]))
			end
			assert.same({ "wait", "start" }, game_mode.wave_one_events)
		end)

		it("leaves the coop mission buffs manager alone", function()
			local bot = add_player({ label = "bot2", slot = 2 })
			local coop_manager = engine.MissionBuffsManager:new(true, game_mode)

			coop_manager._mission_buffs_handler:give_buff_to_player(bot, "legendary_5")

			assert.same({}, applied_buffs(bot))
			assert.equals(0, #coop_manager.notifications)
		end)
	end)
end)

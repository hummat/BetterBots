-- Transcription of the Mortis Trials mission buffs classes for bot_teammates_spec.lua.
-- Source: Darktide-Source-Code 185d23f0 (1.14.3), scripts/managers/mission_buffs/:
--   mission_buffs_persistent_data.lua, mission_buffs_handler.lua, mission_buffs_selector.lua,
--   horde_mission_buffs_manager.lua.
-- Method bodies are copied with their Log calls dropped and otherwise verbatim, except where a
-- comment says otherwise: network RPCs, backend
-- fetches and event registration are left out, and the composed-choice helpers (no callers in
-- 1.14.3) are reduced to the lookup player_selected_buff_choice performs. Game data tables are
-- small stand-ins with the engine's shapes. M.build() returns fresh class tables so hooks installed
-- by one test never leak into the next. The shared stand-ins live in mission_buffs_stubs.lua and
-- the persistent-data and selector transcriptions in mission_buffs_persistent_data.lua and
-- mission_buffs_selector.lua.
local M = {}

local Stubs = require("tests.mission_buffs_stubs")
local build_persistent_data = require("tests.mission_buffs_persistent_data")
local build_selector = require("tests.mission_buffs_selector")

local table = Stubs.table
local FixedFrame = Stubs.FixedFrame
local NetworkLookup = Stubs.NetworkLookup
local Network = Stubs.Network
local DEDICATED_SERVER = Stubs.DEDICATED_SERVER
local HordesModeSettings = Stubs.HordesModeSettings
local HordesBuffsData = Stubs.HordesBuffsData
local class = Stubs.class

M.HOST_PEER_ID = Stubs.HOST_PEER_ID
M.HordesBuffsData = HordesBuffsData
M.AllowedBuffs = Stubs.AllowedBuffs

local function build_handler(MissionBuffsPersistentData)
	local MissionBuffsHandler = class("MissionBuffsHandler")

	-- mission_buffs_handler.lua:7-11
	MissionBuffsHandler.init = function(self, mission_buffs_manager, game_mode, _is_server)
		self._game_mode = game_mode
		self._mission_buffs_manager = mission_buffs_manager
		self._persistent_data = MissionBuffsPersistentData:new()
	end

	-- :22-72: plain delegation to the persistent data
	MissionBuffsHandler.does_player_have_existing_data = function(self, player)
		return self._persistent_data:does_player_have_existing_data(player)
	end

	MissionBuffsHandler.does_player_have_legendary_buffs_pool = function(self, player)
		return self._persistent_data:does_player_have_legendary_buffs_pool(player)
	end

	MissionBuffsHandler.check_player_buff_family_state = function(self, player)
		return self._persistent_data:check_player_buff_family_state(player)
	end

	MissionBuffsHandler.get_buff_family_selected_by_player = function(self, player)
		return self._persistent_data:get_buff_family_selected_by_player(player)
	end

	MissionBuffsHandler.get_num_buffs_given_to_player = function(self, player)
		return self._persistent_data:get_num_buffs_given_to_player(player)
	end

	MissionBuffsHandler.get_num_legendary_buff_choices_pending_for_player = function(self, player)
		return self._persistent_data:get_num_legendary_buff_choices_pending_for_player(player)
	end

	MissionBuffsHandler.does_player_have_buff_saved = function(self, player, buff_name)
		return self._persistent_data:does_player_have_buff_saved(player, buff_name)
	end

	MissionBuffsHandler.save_buff_family_choice_for_player = function(self, player, family_name_choices)
		self._persistent_data:add_choice_for_player(player, family_name_choices, true)
	end

	MissionBuffsHandler.save_buff_choice_for_player = function(
		self,
		player,
		buff_name_choices,
		optional_choice_settings
	)
		self._persistent_data:add_choice_for_player(player, buff_name_choices, false, optional_choice_settings)
	end

	MissionBuffsHandler.restore_unselected_legendary_buffs_to_player_pool = function(
		self,
		player,
		buff_options,
		chosen_option_index
	)
		self._persistent_data:restore_unselected_legendary_buffs_to_player_pool(
			player,
			buff_options,
			chosen_option_index
		)
	end

	MissionBuffsHandler.try_resolve_current_choice_for_player = function(self, player, choice_index)
		return self._persistent_data:try_resolve_current_choice_for_player(player, choice_index)
	end

	MissionBuffsHandler.try_start_new_choice_for_player = function(self, player)
		return self._persistent_data:try_start_new_choice_for_player(player)
	end

	MissionBuffsHandler.get_current_choice_for_player = function(self, player)
		return self._persistent_data:get_current_choice_for_player(player)
	end

	-- :74-86
	MissionBuffsHandler.restore_buffs_given_to_player = function(self, player)
		local buffs_to_restore = self._persistent_data:get_buffs_given_to_player(player)

		for buff_name, buff_data in pairs(buffs_to_restore) do
			table.clear_array(buff_data.buff_indexes, #buff_data.buff_indexes)

			local num_stacks = buff_data.stacks

			for _ = 1, num_stacks do
				self:give_buff_to_player(player, buff_name, true, true)
			end
		end
	end

	-- :88-94
	MissionBuffsHandler.give_buff_to_all = function(self, buff_name)
		local players = Managers.player:human_players()

		for _, player in pairs(players) do
			self:give_buff_to_player(player, buff_name)
		end
	end

	-- :96-130
	MissionBuffsHandler.give_buff_to_player = function(
		self,
		player,
		buff_name,
		skip_notification,
		skip_saving_buff_in_player_data
	)
		local player_unit = player.player_unit
		local is_human = player:is_human_controlled()

		if is_human then
			local save_to_player_data = not skip_saving_buff_in_player_data

			if save_to_player_data then
				self._persistent_data:save_buff_for_player(player, buff_name)
			end

			if not skip_notification then
				self._mission_buffs_manager:notify_buff_given_to_player(player, buff_name)
			end

			local buff_extension = ScriptUnit.has_extension(player_unit, "buff_system")

			if ALIVE[player_unit] and buff_extension then
				local current_time = FixedFrame.get_latest_fixed_time()
				local _, buff_index, _ = buff_extension:add_externally_controlled_buff(buff_name, current_time)

				if buff_index ~= nil then
					if save_to_player_data then
						self._persistent_data:save_buff_index_for_player(player, buff_name, buff_index)
					end
				end
			end
		end
	end

	-- :132-138
	MissionBuffsHandler.remove_buff_from_all = function(self, buff_name)
		local players = Managers.player:human_players()

		for _, player in pairs(players) do
			self:remove_buff_from_player(player, buff_name)
		end
	end

	-- :140-176
	MissionBuffsHandler.remove_buff_from_player = function(
		self,
		player,
		buff_name,
		skip_notification,
		skip_updating_player_data
	)
		local player_unit = player.player_unit
		local is_human = player:is_human_controlled()

		if not is_human then
			return
		end

		local buff_extension = ScriptUnit.has_extension(player_unit, "buff_system")

		if not ALIVE[player_unit] or not buff_extension then
			return
		end

		local buff_index = self._persistent_data:pop_buff_index_for_player(player, buff_name)

		if buff_index == nil then
			return
		end

		buff_extension:remove_externally_controlled_buff(buff_index)

		local update_player_data = not skip_updating_player_data

		if update_player_data then
			self._persistent_data:remove_buff_for_player(player, buff_name)
		end

		if not skip_notification then
			self._mission_buffs_manager:notify_buff_removed_from_player(player, buff_name)
		end
	end

	-- :178-188
	MissionBuffsHandler.set_legendary_buffs_available_for_player = function(
		self,
		player,
		legendary_buffs,
		buffs_in_pool_already_given_to_player
	)
		self._persistent_data:set_legendary_buffs_available_for_player(
			player,
			legendary_buffs,
			buffs_in_pool_already_given_to_player
		)
	end

	MissionBuffsHandler.get_legendary_buffs_available_for_player = function(self, player)
		return self._persistent_data:get_legendary_buffs_available_for_player(player)
	end

	MissionBuffsHandler.buff_family_choice_initiated = function(self)
		self._persistent_data:buff_family_choice_initiated()
	end

	-- :190-195
	MissionBuffsHandler.set_buff_family_for_player = function(
		self,
		player,
		family_name,
		priotity_family_buffs,
		family_buffs,
		from_choice
	)
		local buffs_to_exclude = self._mission_buffs_manager:get_buffs_to_exclude()

		self._persistent_data:set_buff_family_for_player(
			player,
			family_name,
			priotity_family_buffs,
			family_buffs,
			buffs_to_exclude
		)
		self._mission_buffs_manager:_notify_buff_family_given_to_player(player, family_name, from_choice)
	end

	-- :197-205
	MissionBuffsHandler.check_if_all_players_chosen_family = function(self)
		local all_players_have_chosen_family = self._persistent_data:have_all_players_chosen_family()

		if all_players_have_chosen_family then
			self._game_mode:can_start_wave_one()
		else
			self._game_mode:wait_for_players_to_choose_family()
		end
	end

	-- :207-227
	MissionBuffsHandler.does_player_have_family_selected = function(self, player)
		return self._persistent_data:does_player_have_family_selected(player)
	end

	MissionBuffsHandler.get_family_buffs_available_for_player = function(self, player)
		local priority_buffs_available = self._persistent_data:get_player_priority_family_buffs_available(player)
		local family_buffs_available = self._persistent_data:get_player_family_buffs_available(player)

		return priority_buffs_available, family_buffs_available
	end

	MissionBuffsHandler.get_family_buff_pools_for_player = function(self, player)
		local priority_buffs_available = self._persistent_data:get_player_priority_family_buffs_available(player)
		local family_buffs_available = self._persistent_data:get_player_family_buffs_available(player)

		return priority_buffs_available, family_buffs_available
	end

	MissionBuffsHandler.log_player_data = function(self, player)
		self._persistent_data:log_player_data(player)
	end

	return MissionBuffsHandler
end
local function build_horde_manager(MissionBuffsHandler, MissionBuffsSelector)
	local HordeMissionBuffsManager = class("HordeMissionBuffsManager")

	-- horde_mission_buffs_manager.lua:83-104, without events, RPCs and the backend fetch: the
	-- backend answer (:137-141) arrives at once with no weights and no excluded buffs.
	HordeMissionBuffsManager.init = function(self, is_server, game_mode, ui_manager)
		self._is_server = is_server
		self._game_mode = game_mode
		self._mission_buffs_handler = MissionBuffsHandler:new(self, game_mode, is_server)
		self._mission_buffs_selector = MissionBuffsSelector:new(self, self._mission_buffs_handler, nil, is_server)
		self._players_needing_data_initialization = {}
		self._backend_buffs_to_exclude = {}
		self._backend_weighted_randomization = { buff_family_weights = {} }
		self._mission_buffs_ui_manager = ui_manager
	end

	-- :198-216
	HordeMissionBuffsManager.check_if_all_players_chosen_family = function(self)
		self._mission_buffs_handler:check_if_all_players_chosen_family()
	end

	HordeMissionBuffsManager.get_buffs_to_exclude = function(self)
		return self._backend_buffs_to_exclude
	end

	HordeMissionBuffsManager.get_weighted_randomization_data = function(self)
		return self._backend_weighted_randomization
	end

	-- :222-224
	HordeMissionBuffsManager.give_player_silent_buff_not_saved_to_player_data = function(self, player, buff_name)
		self._mission_buffs_handler:give_buff_to_player(player, buff_name, true, true)
	end

	-- :238-269
	HordeMissionBuffsManager.check_catchup_for_new_player = function(self, player, override_waves_completed_num)
		local does_player_have_family_selected = self._mission_buffs_handler:does_player_have_family_selected(player)

		if not does_player_have_family_selected then
			return
		end

		local waves_completed = self._game_mode.get_last_wave_completed and self._game_mode:get_last_wave_completed()
			or 0

		waves_completed = override_waves_completed_num or waves_completed

		local missing_legendary_buffs, missing_family_buffs =
			self:_get_catchup_buff_counts_for_player(player, waves_completed)
		local wave_num
		local num_choices = 3
		local legendary_buff_waves = HordesModeSettings.give_legendary_buffs_at_waves

		for i = 1, missing_legendary_buffs do
			wave_num = legendary_buff_waves[i]

			self._mission_buffs_selector:create_legendary_buff_choice_for_player(player, wave_num, num_choices)
		end

		self._mission_buffs_selector:try_start_new_buff_choice_for_player(player)

		local skip_notification = true

		for _ = 1, missing_family_buffs do
			self._mission_buffs_selector:give_family_buff_to_player(player, skip_notification)
		end
	end

	-- :271-291
	HordeMissionBuffsManager._get_catchup_buff_counts_for_player = function(self, player, waves_completed)
		local islands_completed = self._game_mode:get_islands_completed()
		local extra_legendary_buffs_needed = islands_completed * HordesModeSettings.num_legendary_buffs_per_island
		local extra_family_buffs_needed = islands_completed * (HordesModeSettings.num_family_buffs_per_island + 1)
		local num_family_buffs_received, num_legendary_buffs_received =
			self._mission_buffs_handler:get_num_buffs_given_to_player(player)
		local num_queued_legendary_buffs_choices =
			self._mission_buffs_handler:get_num_legendary_buff_choices_pending_for_player(player)
		local target_num_legendary_buffs =
			self._get_num_buffs_for_waves_completed(waves_completed, HordesModeSettings.give_legendary_buffs_at_waves)

		target_num_legendary_buffs = target_num_legendary_buffs + extra_legendary_buffs_needed

		local target_num_family_buffs = self._get_num_buffs_for_waves_completed(
			waves_completed,
			HordesModeSettings.give_family_buffs_at_waves
		) + 1

		target_num_family_buffs = target_num_family_buffs + extra_family_buffs_needed

		local missing_legendary_buffs = target_num_legendary_buffs
			- num_legendary_buffs_received
			- num_queued_legendary_buffs_choices
		local missing_family_buffs = target_num_family_buffs - num_family_buffs_received

		return missing_legendary_buffs, missing_family_buffs
	end

	-- :293-303
	HordeMissionBuffsManager._get_num_buffs_for_waves_completed = function(waves_completed, waves_list)
		local num_legendary_buffs = 0

		for i = 1, #waves_list do
			if waves_completed >= waves_list[i] then
				num_legendary_buffs = num_legendary_buffs + 1
			end
		end

		return num_legendary_buffs
	end

	-- :315-360
	HordeMissionBuffsManager._manage_player_spawn = function(self, player, _is_respawn)
		local is_human = player:is_human_controlled()

		if not is_human or not self:_is_server_or_host() then
			return
		end

		local buffs_to_exclude_received_from_backend = self._backend_buffs_to_exclude ~= nil
		local player_account_id = player:account_id()

		if
			not buffs_to_exclude_received_from_backend
			and not self._players_needing_data_initialization[player_account_id]
		then
			self._players_needing_data_initialization[player_account_id] = player

			return
		end

		local mission_buffs_handler = self._mission_buffs_handler
		local mission_buffs_selector = self._mission_buffs_selector
		local player_has_existing_data = mission_buffs_handler:does_player_have_existing_data(player)
		local player_has_legendary_buffs_pool = mission_buffs_handler:does_player_have_legendary_buffs_pool(player)

		if not player_has_legendary_buffs_pool then
			mission_buffs_selector:init_legendary_buffs_pool_for_player(player, self._backend_buffs_to_exclude)
		end

		if player_has_existing_data then
			mission_buffs_handler:restore_buffs_given_to_player(player)
		end

		local player_needs_buff_family, player_has_existing_family_choice_pending =
			mission_buffs_handler:check_player_buff_family_state(player)

		if player_needs_buff_family then
			if player_has_existing_family_choice_pending then
				mission_buffs_selector:try_start_new_buff_choice_for_player(player)
			else
				mission_buffs_selector:create_buff_family_choice_for_player(player, 3)
			end
		elseif player_has_existing_data then
			mission_buffs_selector:try_start_new_buff_choice_for_player(player)
		end

		local wave_number = self._game_mode.get_last_wave_completed and self._game_mode:get_last_wave_completed() or 0

		self:check_catchup_for_new_player(player, wave_number)
		mission_buffs_handler:log_player_data(player)
	end

	-- :370-390
	HordeMissionBuffsManager._request_buff_family_choice = function(self, num_choices)
		self._mission_buffs_handler:buff_family_choice_initiated()
		self._mission_buffs_selector:create_buff_family_choice_for_all(num_choices, self._backend_buffs_to_exclude)
	end

	-- :392-402
	HordeMissionBuffsManager._request_family_buff_for_all = function(self)
		self._mission_buffs_selector:give_family_buff_to_all()
	end

	-- :404-414
	HordeMissionBuffsManager._request_legendary_buff_choice = function(self, wave_num, num_choices)
		self._mission_buffs_selector:create_legendary_buff_choice_for_all(wave_num, num_choices)
	end

	-- :467-493, host branch; the client branch sends an RPC the test never reaches.
	HordeMissionBuffsManager.notify_buff_given_to_player = function(self, player, buff_name)
		local is_player_hosting_client = self._is_hosting_player(player)
		local wave_num = self._game_mode.get_last_wave_completed and self._game_mode:get_last_wave_completed() or 0

		if DEDICATED_SERVER or not is_player_hosting_client then
			error("mission_buffs_engine: client notification RPC is not transcribed")
		elseif self:_is_hosting_client() and is_player_hosting_client then
			local buff_family_source_id
			local is_family_buff = HordesBuffsData[buff_name].is_family_buff

			if is_family_buff and self._local_player_active_buff_family then
				buff_family_source_id = "hordes_family_" .. self._local_player_active_buff_family
			end

			self._mission_buffs_ui_manager:queue_buff_received_notification_ui(
				buff_name,
				buff_family_source_id,
				wave_num
			)
		end
	end

	-- :495-504
	HordeMissionBuffsManager._notify_buff_family_given_to_player = function(self, player, buff_family_name)
		local _ = NetworkLookup.hordes_build_families[buff_family_name]
		local is_player_hosting_client = self._is_hosting_player(player)

		if DEDICATED_SERVER or not is_player_hosting_client then
			error("mission_buffs_engine: client family RPC is not transcribed")
		elseif self:_is_hosting_client() and is_player_hosting_client then
			self._local_player_active_buff_family = buff_family_name
		end
	end

	-- :506-512
	HordeMissionBuffsManager._add_externally_controlled_buff_to_player = function(self, player, buff_name)
		if not self:_is_server_or_host() then
			return
		end

		self._mission_buffs_handler:give_buff_to_player(player, buff_name, true)
	end

	-- :522-532
	HordeMissionBuffsManager.notify_buff_removed_from_player = function(self, player, buff_name)
		local is_player_hosting_client = self._is_hosting_player(player)
		local wave_num = self._game_mode.get_last_wave_completed and self._game_mode:get_last_wave_completed() or 0

		if DEDICATED_SERVER or not is_player_hosting_client then
			return
		elseif self:_is_hosting_client() and is_player_hosting_client then
			self._mission_buffs_ui_manager:queue_buff_received_notification_ui(buff_name, nil, wave_num)
		end
	end

	-- :534-552, host branch
	HordeMissionBuffsManager.send_choice_options_to_player = function(self, player, current_choice)
		local is_player_hosting_client = self._is_hosting_player(player)
		local is_buff_family_choice = current_choice.is_buff_family_choice
		local options = current_choice.options
		local wave_num = self._game_mode.get_last_wave_completed and self._game_mode:get_last_wave_completed() or 0

		if DEDICATED_SERVER or not is_player_hosting_client then
			error("mission_buffs_engine: client choice RPC is not transcribed")
		elseif self:_is_hosting_client() and is_player_hosting_client then
			self._mission_buffs_ui_manager:queue_choice_selection_ui(is_buff_family_choice, options, wave_num)
		end
	end

	-- :554-567, host branch
	HordeMissionBuffsManager._notify_server_buff_choice = function(self, choice_index)
		self._mission_buffs_ui_manager:current_choice_resolved()

		if self:_is_hosting_client() then
			local local_player = Managers.player:local_player(1)

			self._mission_buffs_selector:player_selected_buff_choice(local_player, choice_index)
			self._mission_buffs_selector:try_start_new_buff_choice_for_player(local_player)
		end
	end

	-- :573-586
	HordeMissionBuffsManager._is_server_or_host = function(self)
		return self._is_server
	end

	HordeMissionBuffsManager._is_hosting_client = function(self)
		return not DEDICATED_SERVER and self._is_server
	end

	HordeMissionBuffsManager._is_hosting_player = function(player)
		local peer_id = player:peer_id()
		local local_peer_id = Network.peer_id()

		return peer_id == local_peer_id
	end

	return HordeMissionBuffsManager
end

-- Coop missions build the base manager (game_mode_coop_complete_objective.lua:29); its handler is
-- the same class. Only the members the handler calls are stood in.
local function build_base_manager(MissionBuffsHandler)
	local MissionBuffsManager = class("MissionBuffsManager")

	MissionBuffsManager.init = function(self, is_server, game_mode)
		self._is_server = is_server
		self._game_mode = game_mode
		self._mission_buffs_handler = MissionBuffsHandler:new(self, game_mode, is_server)
		self.notifications = {}
	end

	MissionBuffsManager.notify_buff_given_to_player = function(self, player, buff_name)
		self.notifications[#self.notifications + 1] = { player = player, buff_name = buff_name }
	end

	return MissionBuffsManager
end

function M.build()
	local MissionBuffsPersistentData = build_persistent_data()
	local MissionBuffsHandler = build_handler(MissionBuffsPersistentData)
	local MissionBuffsSelector = build_selector()
	local HordeMissionBuffsManager = build_horde_manager(MissionBuffsHandler, MissionBuffsSelector)
	local MissionBuffsManager = build_base_manager(MissionBuffsHandler)

	return {
		MissionBuffsHandler = MissionBuffsHandler,
		MissionBuffsSelector = MissionBuffsSelector,
		HordeMissionBuffsManager = HordeMissionBuffsManager,
		MissionBuffsManager = MissionBuffsManager,
	}
end

return M

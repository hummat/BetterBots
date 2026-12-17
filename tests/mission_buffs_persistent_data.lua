-- MissionBuffsPersistentData transcription for mission_buffs_engine.lua
-- (mission_buffs_persistent_data.lua at 1.14.3; see mission_buffs_engine.lua for the rules).

local Stubs = require("tests.mission_buffs_stubs")

local Log = Stubs.Log
local math = Stubs.math
local table = Stubs.table
local HordesBuffsData = Stubs.HordesBuffsData
local class = Stubs.class

local function build_persistent_data()
	local MissionBuffsPersistentData = class("MissionBuffsPersistentData")

	-- mission_buffs_persistent_data.lua:6-11
	MissionBuffsPersistentData.init = function(self)
		self._persistent_data = {
			should_have_buff_family_selected = false,
			players_data = {},
		}
	end

	-- :17-35
	MissionBuffsPersistentData.init_player_data = function(self, player)
		local persistent_data = self._persistent_data
		local players_data = persistent_data.players_data
		local player_account_id = player:account_id()

		players_data[player_account_id] = {
			buff_family_chosen = nil,
			current_choice = nil,
			num_family_buffs_received = 0,
			account_id = player_account_id,
			archetype_based_data = {},
			priority_family_buffs_available = {},
			family_buffs_available = {},
			buffs_received = {},
			choices_queue = {},
		}

		return players_data[player_account_id]
	end

	-- :37-43
	MissionBuffsPersistentData.does_player_have_existing_data = function(self, player)
		local persistent_data = self._persistent_data
		local players_data = persistent_data.players_data
		local player_account_id = player:account_id()

		return players_data[player_account_id] ~= nil
	end

	-- :45-55
	MissionBuffsPersistentData.does_player_have_legendary_buffs_pool = function(self, player)
		local player_data = self:_get_player_data(player)

		if player_data == nil then
			return false
		end

		local archetype_based_data = self:_get_or_create_player_archetype_data(player)

		return archetype_based_data.legendary_buffs_initialized or false
	end

	-- :57-70
	MissionBuffsPersistentData.check_player_buff_family_state = function(self, player)
		local persistent_data = self._persistent_data
		local should_have_family_selected = persistent_data.should_have_buff_family_selected
		local player_data = self:_get_player_data(player)

		if player_data == nil then
			return should_have_family_selected, false
		end

		local has_family_choice_pending = player_data.current_choice
				and player_data.current_choice.is_buff_family_choice
			or false
		local needs_buff_family = should_have_family_selected and player_data.buff_family_chosen == nil

		return needs_buff_family, has_family_choice_pending
	end

	-- :72-76
	MissionBuffsPersistentData.get_buff_family_selected_by_player = function(self, player)
		local player_data = self:_get_player_data(player)

		return player_data and player_data.buff_family_chosen or nil
	end

	-- :78-82
	MissionBuffsPersistentData.get_buffs_given_to_player = function(self, player)
		local player_data = self:_get_or_create_player_data(player)

		return player_data.buffs_received
	end

	-- :84-96
	MissionBuffsPersistentData.get_num_buffs_given_to_player = function(self, player)
		local target_player_data = self:_get_player_data(player)

		if not target_player_data then
			return 0, 0
		end

		local num_family_buffs_received = target_player_data.num_family_buffs_received
		local archetype_based_data = self:_get_or_create_player_archetype_data(player)
		local num_legendary_buffs_received = archetype_based_data.num_legendary_buffs_received

		return num_family_buffs_received, num_legendary_buffs_received
	end

	-- :98-116
	MissionBuffsPersistentData.get_num_legendary_buff_choices_pending_for_player = function(self, player)
		local target_player_data = self:_get_player_data(player)

		if not target_player_data then
			return 0
		end

		local current_choice = target_player_data.current_choice
		local pending_legendary_choices = current_choice and not current_choice.is_buff_family_choice and 1 or 0
		local queued_choices = target_player_data.choices_queue

		for _, choice in ipairs(queued_choices) do
			local is_legendary_choice = not choice.is_buff_family_choice

			pending_legendary_choices = pending_legendary_choices + (is_legendary_choice and 1 or 0)
		end

		return pending_legendary_choices
	end

	-- :118-124
	MissionBuffsPersistentData._get_player_data = function(self, player)
		local persistent_data = self._persistent_data
		local players_data = persistent_data.players_data
		local player_account_id = player:account_id()

		return players_data[player_account_id]
	end

	-- :126-132
	MissionBuffsPersistentData._get_or_create_player_data = function(self, player)
		local persistent_data = self._persistent_data
		local players_data = persistent_data.players_data
		local player_account_id = player:account_id()

		return players_data[player_account_id] ~= nil and players_data[player_account_id]
			or self:init_player_data(player)
	end

	-- :134-148
	MissionBuffsPersistentData._get_or_create_player_archetype_data = function(self, player)
		local player_data = self:_get_or_create_player_data(player)
		local player_archetype_name = player:archetype_name()
		local archetype_based_data = player_data.archetype_based_data

		if not archetype_based_data[player_archetype_name] then
			archetype_based_data[player_archetype_name] = {
				legendary_buffs_initialized = false,
				num_legendary_buffs_received = 0,
				legendary_buffs_available = {},
			}
		end

		return archetype_based_data[player_archetype_name]
	end

	-- :150-178
	MissionBuffsPersistentData._add_buff_to_player_data = function(self, player, buff_name)
		local target_player_data = self:_get_or_create_player_data(player)
		local player_buffs = target_player_data.buffs_received
		local existing_buff_data = player_buffs[buff_name]

		if not existing_buff_data then
			player_buffs[buff_name] = {
				stacks = 1,
				buff_name = buff_name,
				buff_indexes = {},
			}

			local horde_data = HordesBuffsData[buff_name]

			if not horde_data then
				return
			end

			local is_family_buff = horde_data.is_family_buff

			if is_family_buff then
				target_player_data.num_family_buffs_received = target_player_data.num_family_buffs_received + 1
			else
				local archetype_based_data = self:_get_or_create_player_archetype_data(player)

				archetype_based_data.num_legendary_buffs_received = archetype_based_data.num_legendary_buffs_received
					+ 1
			end
		else
			existing_buff_data.stacks = existing_buff_data.stacks + 1
		end
	end

	-- :182-190
	MissionBuffsPersistentData._add_buff_index_to_player_data = function(self, player, buff_name, buff_index)
		local target_player_data = self:_get_or_create_player_data(player)
		local player_buffs = target_player_data.buffs_received
		local target_buff = player_buffs[buff_name]

		if target_buff then
			table.insert(target_buff.buff_indexes, buff_index)
		end
	end

	-- :192-235
	MissionBuffsPersistentData._remove_buff_from_player_data = function(self, player, buff_name)
		local target_player_data = self:_get_player_data(player)

		if not target_player_data then
			return false
		end

		local player_buffs = target_player_data.buffs_received
		local existing_buff_data = player_buffs[buff_name]

		if not existing_buff_data then
			Log.warning(
				"MissionBuffsPersistentData",
				"Tried to remove buff %s that is not registered for player",
				buff_name
			)

			return false
		end

		local new_stacks = existing_buff_data.stacks - 1

		if new_stacks > 0 then
			existing_buff_data.stacks = new_stacks

			return true
		end

		player_buffs[buff_name] = nil

		local horde_data = HordesBuffsData[buff_name]

		if not horde_data then
			return true
		end

		local is_family_buff = horde_data.is_family_buff

		if is_family_buff then
			target_player_data.num_family_buffs_received = math.max(0, target_player_data.num_family_buffs_received - 1)
		else
			local archetype_based_data = self:_get_or_create_player_archetype_data(player)

			archetype_based_data.num_legendary_buffs_received =
				math.max(0, archetype_based_data.num_legendary_buffs_received - 1)
		end

		return true
	end

	-- :237-251
	MissionBuffsPersistentData._pop_buff_index_from_player_data = function(self, player, buff_name)
		local target_player_data = self:_get_player_data(player)

		if not target_player_data then
			return nil
		end

		local target_buff = target_player_data.buffs_received[buff_name]

		if not target_buff or #target_buff.buff_indexes == 0 then
			return nil
		end

		return table.remove(target_buff.buff_indexes)
	end

	-- :253-269, without the Log.info loop
	MissionBuffsPersistentData.set_legendary_buffs_available_for_player = function(
		self,
		player,
		legendary_buffs,
		buffs_in_pool_already_given_to_player
	)
		local archetype_based_data = self:_get_or_create_player_archetype_data(player)

		archetype_based_data.legendary_buffs_available = legendary_buffs
		archetype_based_data.legendary_buffs_initialized = true
		archetype_based_data.num_legendary_buffs_received = buffs_in_pool_already_given_to_player
				and #buffs_in_pool_already_given_to_player
			or 0
	end

	-- :271-275
	MissionBuffsPersistentData.get_legendary_buffs_available_for_player = function(self, player)
		local archetype_based_data = self:_get_or_create_player_archetype_data(player)

		return archetype_based_data.legendary_buffs_available
	end

	-- :277-279
	MissionBuffsPersistentData.buff_family_choice_initiated = function(self)
		self._persistent_data.should_have_buff_family_selected = true
	end

	-- :281-301
	MissionBuffsPersistentData.set_buff_family_for_player = function(
		self,
		player,
		buff_family_name,
		priority_family_buffs,
		family_buffs,
		buffs_to_exclude
	)
		local target_player_data = self:_get_or_create_player_data(player)

		target_player_data.buff_family_chosen = buff_family_name

		for _, buff_name in ipairs(priority_family_buffs) do
			if not buffs_to_exclude[buff_name] then
				table.insert(target_player_data.priority_family_buffs_available, buff_name)
			end
		end

		for _, buff_name in ipairs(family_buffs) do
			if not buffs_to_exclude[buff_name] then
				table.insert(target_player_data.family_buffs_available, buff_name)
			end
		end
	end

	-- :303-307
	MissionBuffsPersistentData.does_player_have_family_selected = function(self, player)
		local player_data = self:_get_player_data(player)

		return player_data and player_data.buff_family_chosen ~= nil
	end

	-- :309-322
	MissionBuffsPersistentData.have_all_players_chosen_family = function(self)
		local players = Managers.player:human_players()

		for _, player in pairs(players) do
			local is_alive = player:unit_is_alive()
			local needs_buff_family, _ = self:check_player_buff_family_state(player)

			if is_alive and needs_buff_family then
				return false
			end
		end

		return true
	end

	-- :324-334
	MissionBuffsPersistentData.get_player_priority_family_buffs_available = function(self, player)
		local target_player_data = self:_get_or_create_player_data(player)

		return target_player_data.priority_family_buffs_available
	end

	MissionBuffsPersistentData.get_player_family_buffs_available = function(self, player)
		local target_player_data = self:_get_or_create_player_data(player)

		return target_player_data.family_buffs_available
	end

	-- :336-350
	MissionBuffsPersistentData.save_buff_for_player = function(self, player, buff_name)
		self:_add_buff_to_player_data(player, buff_name)
	end

	MissionBuffsPersistentData.save_buff_index_for_player = function(self, player, buff_name, buff_index)
		self:_add_buff_index_to_player_data(player, buff_name, buff_index)
	end

	MissionBuffsPersistentData.remove_buff_for_player = function(self, player, buff_name)
		return self:_remove_buff_from_player_data(player, buff_name)
	end

	MissionBuffsPersistentData.pop_buff_index_for_player = function(self, player, buff_name)
		return self:_pop_buff_index_from_player_data(player, buff_name)
	end

	-- :360-370
	MissionBuffsPersistentData.does_player_have_buff_saved = function(self, player, buff_name)
		local target_player_data = self:_get_player_data(player)

		if not target_player_data then
			return false
		end

		local player_buffs = target_player_data.buffs_received

		return player_buffs[buff_name] ~= nil
	end

	-- :372-376
	MissionBuffsPersistentData.get_current_choice_for_player = function(self, player)
		local target_player_data = self:_get_or_create_player_data(player)

		return target_player_data.current_choice
	end

	-- :378-388
	MissionBuffsPersistentData.add_choice_for_player = function(
		self,
		player,
		options,
		is_buff_family_choice,
		optional_choice_settings
	)
		local target_player_data = self:_get_or_create_player_data(player)
		local choice_settings = optional_choice_settings or {}
		local new_choice = {
			is_buff_family_choice = is_buff_family_choice and true or false,
			skip_automatic_restore = choice_settings.skip_automatic_restore and true or false,
			options = options,
		}

		table.insert(target_player_data.choices_queue, new_choice)
	end

	-- :390-411
	MissionBuffsPersistentData.try_start_new_choice_for_player = function(self, player)
		local target_player_data = self:_get_or_create_player_data(player)
		local current_choice = target_player_data.current_choice

		if current_choice then
			return current_choice
		end

		local choices_queue = target_player_data.choices_queue
		local choices_in_queue = #choices_queue

		if choices_in_queue == 0 then
			return false
		end

		local next_choice = choices_queue[1]

		table.remove(choices_queue, 1)

		target_player_data.current_choice = next_choice

		return next_choice
	end

	-- :414-437
	MissionBuffsPersistentData.try_resolve_current_choice_for_player = function(self, player, choice_index)
		local target_player_data = self:_get_or_create_player_data(player)
		local has_active_choice = target_player_data.current_choice ~= nil

		if not has_active_choice then
			return false, false
		end

		local current_choice = target_player_data.current_choice
		local choice_options = current_choice.options
		local num_choices = #choice_options
		local clamped_index = math.clamp(choice_index, 1, num_choices)
		local selected_choice_name = choice_options[clamped_index]
		local is_buff_family_choice = current_choice.is_buff_family_choice
		local skip_automatic_restore = current_choice.skip_automatic_restore

		if not is_buff_family_choice and not skip_automatic_restore then
			self:restore_unselected_legendary_buffs_to_player_pool(player, choice_options, clamped_index)
		end

		target_player_data.current_choice = nil

		return selected_choice_name, is_buff_family_choice
	end

	-- :439-455
	MissionBuffsPersistentData.restore_unselected_legendary_buffs_to_player_pool = function(
		self,
		player,
		buff_options,
		chosen_option_index
	)
		for i = 1, #buff_options do
			if i ~= chosen_option_index then
				local buff_name = buff_options[i]
				local buff_data = HordesBuffsData[buff_name]
				local buff_filter_category = buff_data and buff_data.filter_category
				local archetype_based_data = self:_get_or_create_player_archetype_data(player)
				local target_pool = buff_filter_category
					and archetype_based_data.legendary_buffs_available[buff_filter_category]

				if target_pool then
					table.insert(target_pool, buff_name)
				end
			end
		end
	end

	-- :457-513 only logs; it reads the same keys.
	MissionBuffsPersistentData.log_player_data = function(self, player)
		player:account_id()
		player:peer_id()
		self:_get_player_data(player)
	end

	return MissionBuffsPersistentData
end

return build_persistent_data

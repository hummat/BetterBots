-- Transcription of the Mortis Trials mission buffs classes for bot_teammates_spec.lua.
-- Source: Darktide-Source-Code 185d23f0 (1.14.3), scripts/managers/mission_buffs/:
--   mission_buffs_persistent_data.lua, mission_buffs_handler.lua, mission_buffs_selector.lua,
--   horde_mission_buffs_manager.lua.
-- Method bodies are copied with their Log calls dropped and otherwise verbatim, except where a
-- comment says otherwise: network RPCs, backend
-- fetches and event registration are left out, and the composed-choice helpers (no callers in
-- 1.14.3) are reduced to the lookup player_selected_buff_choice performs. Game data tables are
-- small stand-ins with the engine's shapes. M.build() returns fresh class tables so hooks installed
-- by one test never leak into the next.
local M = {}

local NUM_OPTIONS_PER_CHOICE = 3
local MAX_AUTO_GRANTED_CHOICES_PER_PASS = 16
local HOST_PEER_ID = "host_peer"

M.HOST_PEER_ID = HOST_PEER_ID

local function log_noop(...)
	return ...
end

local Log = {
	info = log_noop,
	warning = log_noop,
	error = log_noop,
	exception = log_noop,
}

-- Engine extensions to the standard libraries (scripts/foundation/utilities/{math,table}.lua).
local math = setmetatable({
	clamp = function(value, min, max)
		if value < min then
			return min
		elseif value > max then
			return max
		end

		return value
	end,
}, { __index = _G.math })

local table = setmetatable({
	clear = function(t)
		for key in pairs(t) do
			t[key] = nil
		end
	end,
	clear_array = function(t, n)
		for i = 1, n do
			t[i] = nil
		end
	end,
	shallow_copy = function(t)
		local copy = {}
		for key, value in pairs(t) do
			copy[key] = value
		end

		return copy
	end,
	swap_delete = function(t, index)
		local size = #t
		t[index] = t[size]
		t[size] = nil
	end,
}, { __index = _G.table })

local FixedFrame = {
	get_latest_fixed_time = function()
		return 0
	end,
}

local NetworkLookup = {
	buff_templates = setmetatable({}, {
		__index = function(_, key)
			return key
		end,
	}),
	hordes_build_families = setmetatable({}, {
		__index = function(_, key)
			return key
		end,
	}),
}

local Network = {
	peer_id = function()
		return HOST_PEER_ID
	end,
}

local DEDICATED_SERVER = false

-- mission_buffs_settings.lua:5-25
local MissionBuffsSettings = {
	filtering_categories = { regular = "regular", jackpot = "jackpot", ability = "ability", grenade = "grenade" },
	filtering_categories_pick_rate_per_wave = {
		wave_3 = { ability = 5, grenade = 3, jackpot = 1, regular = 1 },
		wave_6 = { ability = 3, grenade = 3, jackpot = 3, regular = 3 },
		wave_9 = { ability = 5, grenade = 5, jackpot = 2, regular = 0 },
	},
}
local filtering_categories = MissionBuffsSettings.filtering_categories
local filtering_categories_pick_rate_per_wave = MissionBuffsSettings.filtering_categories_pick_rate_per_wave

-- hordes_mode_settings.lua:3-25
local HordesModeSettings = {
	num_family_buffs_per_island = 7,
	num_legendary_buffs_per_island = 3,
	give_legendary_buffs_at_waves = { 3, 6, 9 },
	give_family_buffs_at_waves = { 1, 2, 4, 5, 7, 8, 10 },
}

-- Stand-ins for mission_buffs_allowed_buffs.lua and hordes_buffs_data.lua.
local FAMILY_NAMES = { "family_a", "family_b", "family_c", "family_d" }
local AllowedBuffs = {
	available_family_builds = FAMILY_NAMES,
	buff_families = {},
	legendary_buffs = { generic = {} },
}
local HordesBuffsData = {}

for _, family_name in ipairs(FAMILY_NAMES) do
	local priority_buff = family_name .. "_priority"
	local buffs = {}

	HordesBuffsData[priority_buff] = { is_family_buff = true }

	for i = 1, 10 do
		local buff_name = family_name .. "_" .. i

		buffs[i] = buff_name
		HordesBuffsData[buff_name] = { is_family_buff = true }
	end

	AllowedBuffs.buff_families[family_name] = { priority_buffs = { priority_buff }, buffs = buffs }
end

for i = 1, 12 do
	local buff_name = "legendary_" .. i

	AllowedBuffs.legendary_buffs.generic[i] = buff_name
	HordesBuffsData[buff_name] = {
		filter_category = i % 2 == 0 and filtering_categories.jackpot or filtering_categories.regular,
	}
end

M.HordesBuffsData = HordesBuffsData
M.AllowedBuffs = AllowedBuffs

-- class.lua:58-105, without the CLASSES registry so every build gets new tables.
local function class(class_name, super)
	local class_table = {
		super = super,
		__class_name = class_name,
	}
	class_table.__index = class_table

	class_table.new = function(_, ...)
		local object = {}

		setmetatable(object, class_table)

		if object.init then
			return object, object:init(...)
		end

		return object
	end

	if super then
		for k, v in pairs(super) do
			if k ~= "__index" and k ~= "__class_name" and k ~= "super" and k ~= "new" then
				class_table[k] = v
			end
		end
	end

	return class_table
end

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

local function build_selector()
	local MissionBuffsSelector = class("MissionBuffsSelector")

	-- mission_buffs_selector.lua:39-50, without RPC registration
	MissionBuffsSelector.init = function(self, mission_buffs_manager, mission_buffs_handler, _delegate, is_server)
		self._is_server = is_server
		self._mission_buffs_manager = mission_buffs_manager
		self._mission_buffs_handler = mission_buffs_handler
		self._composed_choices_by_player = {}
		self._reserved_basic_buffs_by_player = {}
		self._is_starting_choice_for_player = {}
	end

	-- :85-91
	MissionBuffsSelector.give_family_buff_to_all = function(self, skip_notification)
		local players = Managers.player:human_players()

		for _, player in pairs(players) do
			self:give_family_buff_to_player(player, skip_notification)
		end
	end

	-- :93-113
	MissionBuffsSelector.give_family_buff_to_player = function(self, player, skip_notification)
		local is_human = player:is_human_controlled()

		if not is_human then
			return
		end

		local mission_buffs_handler = self._mission_buffs_handler
		local player_has_family_selected = mission_buffs_handler:does_player_have_family_selected(player)

		if not player_has_family_selected then
			return
		end

		local buff_name = self:_get_random_family_buff_for_player(player)

		if buff_name then
			mission_buffs_handler:give_buff_to_player(player, buff_name, skip_notification, nil)
		end
	end

	-- :116-120
	MissionBuffsSelector._get_random_family_buff_for_player = function(self, player)
		local random_buff_name = self:_pop_family_buff_from_players_pool(player)

		return random_buff_name
	end

	-- :126-148
	MissionBuffsSelector.init_legendary_buffs_pool_for_player = function(self, player, buffs_to_exclude)
		local valid_categorized_buffs = {}

		for _, filtering_category in pairs(filtering_categories) do
			valid_categorized_buffs[filtering_category] = {}
		end

		local valid_buffs, buffs_in_pool_already_given_to_player =
			self:_get_valid_legendary_buffs_for_player_setup(player)

		for _, buff_name in ipairs(valid_buffs) do
			if not buffs_to_exclude[buff_name] then
				local buff_data = HordesBuffsData[buff_name]
				local buff_filtering_category = buff_data.filter_category
				local target_pool = valid_categorized_buffs[buff_filtering_category]

				table.insert(target_pool, buff_name)
			end
		end

		self._mission_buffs_handler:set_legendary_buffs_available_for_player(
			player,
			valid_categorized_buffs,
			buffs_in_pool_already_given_to_player
		)
	end

	-- :150-166
	MissionBuffsSelector._filter_and_append_buffs = function(self, player, dest, buffs_to_append, filtered_out_buffs)
		local dest_size = #dest
		local source_size = #buffs_to_append

		for i = 1, source_size do
			local buff_name = buffs_to_append[i]
			local buff_already_given = self._mission_buffs_handler:does_player_have_buff_saved(player, buff_name)

			if not buff_already_given then
				dest_size = dest_size + 1
				dest[dest_size] = buff_name
			else
				table.insert(filtered_out_buffs, buff_name)
			end
		end
	end

	-- :168-181; the class-specific branches after the ability-extension check are left out: the
	-- test units carry no ability_system extension, so the engine returns here too.
	MissionBuffsSelector._get_valid_legendary_buffs_for_player_setup = function(self, player)
		local legendary_buffs = AllowedBuffs.legendary_buffs
		local valid_buffs = {}
		local buffs_in_pool_already_given_to_player = {}

		self:_filter_and_append_buffs(
			player,
			valid_buffs,
			legendary_buffs.generic,
			buffs_in_pool_already_given_to_player
		)

		local player_unit = player.player_unit
		local player_ability_extension = ScriptUnit.has_extension(player_unit, "ability_system")

		if not player_ability_extension then
			return valid_buffs
		end

		error("mission_buffs_engine: class-specific legendary pools are not transcribed")
	end

	-- :220-277
	MissionBuffsSelector._pop_legendary_buff_from_players_pool = function(self, player, wave_num)
		local target_wave = "wave_" .. (wave_num or 3)
		local categories_available = {}
		local legendary_buffs_available = self._mission_buffs_handler:get_legendary_buffs_available_for_player(player)
		local total_weight = 0

		for category, buffs_available in pairs(legendary_buffs_available) do
			local target_wave_pick_rates = filtering_categories_pick_rate_per_wave[target_wave]
			local category_weight = target_wave_pick_rates and target_wave_pick_rates[category] or 1

			if #buffs_available > 0 and category_weight > 0 then
				total_weight = total_weight + category_weight

				local category_data = {
					name = category,
					weight = category_weight,
				}

				table.insert(categories_available, category_data)
			end
		end

		if total_weight == 0 then
			return nil
		end

		local random_num = math.random(1, total_weight)
		local picked_category

		for _, category_data in ipairs(categories_available) do
			local category_weight = category_data.weight

			if random_num <= category_weight then
				picked_category = category_data.name

				break
			else
				random_num = random_num - category_weight
			end
		end

		local buffs_in_picked_category = legendary_buffs_available[picked_category]

		return self._get_random_buff_and_remove_from_pool(buffs_in_picked_category)
	end

	-- :279-288
	MissionBuffsSelector._get_random_buff_and_remove_from_pool = function(buffs_pool)
		local available_buffs = buffs_pool
		local num_buffs = #available_buffs
		local target_index = math.random(num_buffs)
		local target_buff_name = available_buffs[target_index]

		table.swap_delete(available_buffs, target_index)

		return target_buff_name
	end

	-- :290-304
	MissionBuffsSelector._fill_with_random_items_from_pool = function(items_pool, num_items, results)
		local items_pool_clone = table.shallow_copy(items_pool)
		local num_available_items = #items_pool_clone
		local num_items_left = num_items

		while num_items_left > 0 and num_available_items > 0 do
			local random_index = math.random(num_available_items)

			table.insert(results, items_pool_clone[random_index])
			table.remove(items_pool_clone, random_index)

			num_items_left = num_items_left - 1
			num_available_items = #items_pool_clone
		end
	end

	-- :306-353
	MissionBuffsSelector._fill_with_random_items_from_weighted_pool = function(
		items_pool,
		items_pool_weights,
		num_items,
		results
	)
		local total_weight = 0
		local weighted_pool_data = {}

		for _, item_name in pairs(items_pool) do
			local item_weight = items_pool_weights[item_name] or 1

			if item_weight > 0 then
				total_weight = total_weight + item_weight

				local data = {
					name = item_name,
					weight = item_weight,
				}

				table.insert(weighted_pool_data, data)
			end
		end

		local num_available_items = #weighted_pool_data
		local num_items_left = num_items

		while num_items_left > 0 and num_available_items > 0 do
			local random_num = math.random(1, total_weight)

			for i = 1, #weighted_pool_data do
				local weighted_item_data = weighted_pool_data[i]
				local item_weight = weighted_item_data.weight

				if random_num <= item_weight then
					table.insert(results, weighted_item_data.name)
					table.remove(weighted_pool_data, i)

					num_available_items = num_available_items - 1
					num_items_left = num_items_left - 1
					total_weight = total_weight - item_weight

					break
				else
					random_num = random_num - item_weight
				end
			end
		end
	end

	-- :355-365
	MissionBuffsSelector.create_buff_family_choice_for_all = function(self, num_choices)
		local players = Managers.player:human_players()

		for _, player in pairs(players) do
			local player_has_family_selected = self._mission_buffs_handler:does_player_have_family_selected(player)

			if not player_has_family_selected then
				self:create_buff_family_choice_for_player(player, num_choices)
			end
		end
	end

	-- :367-387
	MissionBuffsSelector.create_buff_family_choice_for_player = function(self, player, num_choices)
		local is_human = player:is_human_controlled()

		if not is_human then
			return
		end

		local family_buffs_pool = AllowedBuffs.available_family_builds
		local buff_families_name_options = {}
		local weighted_randomization_data = self._mission_buffs_manager:get_weighted_randomization_data()

		self._fill_with_random_items_from_weighted_pool(
			family_buffs_pool,
			weighted_randomization_data.buff_family_weights,
			NUM_OPTIONS_PER_CHOICE,
			buff_families_name_options
		)

		if num_choices > #buff_families_name_options then
			self._fill_with_random_items_from_pool(
				family_buffs_pool,
				NUM_OPTIONS_PER_CHOICE,
				buff_families_name_options
			)
		end

		self._mission_buffs_handler:save_buff_family_choice_for_player(player, buff_families_name_options)
		self:try_start_new_buff_choice_for_player(player)
		self._mission_buffs_handler:check_if_all_players_chosen_family()
	end

	-- :389-425
	MissionBuffsSelector.create_legendary_buff_choice_for_player = function(self, player, wave_num, num_choices)
		local is_human = player:is_human_controlled()

		if not is_human then
			return
		end

		local target_num_choices = num_choices or NUM_OPTIONS_PER_CHOICE
		local buff_choices = {}

		for _ = 1, target_num_choices do
			local buff_name = self:_pop_legendary_buff_from_players_pool(player, wave_num)

			if buff_name then
				table.insert(buff_choices, buff_name)
			end
		end

		local num_drawn = #buff_choices

		if num_drawn == 0 then
			return
		elseif num_drawn < target_num_choices then
			self._mission_buffs_handler:restore_unselected_legendary_buffs_to_player_pool(player, buff_choices, nil)

			return
		end

		self._mission_buffs_handler:save_buff_choice_for_player(player, buff_choices)
	end

	-- :427-434
	MissionBuffsSelector.create_legendary_buff_choice_for_all = function(self, wave_num, num_choices)
		local players = Managers.player:human_players()

		for _, player in pairs(players) do
			self:create_legendary_buff_choice_for_player(player, wave_num, num_choices)
			self:try_start_new_buff_choice_for_player(player)
		end
	end

	-- :629-649 reduced: no composed choices exist without create_composed_* callers.
	MissionBuffsSelector._resolve_composed_choice = function(self, player)
		local player_key = self._get_player_key(player)
		local player_choices = self._composed_choices_by_player[player_key]

		if not player_choices then
			return false
		end

		error("mission_buffs_engine: composed choices are not transcribed")
	end

	-- :676-682
	MissionBuffsSelector._get_player_key = function(player)
		if player.unique_id then
			return player:unique_id()
		end

		return string.format("%s_%s", player:peer_id(), player:local_player_id())
	end

	-- :708-735
	MissionBuffsSelector._pop_family_buff_from_players_pool = function(self, player)
		local mission_buffs_handler = self._mission_buffs_handler
		local player_has_family_selected = mission_buffs_handler:does_player_have_family_selected(player)

		if not player_has_family_selected then
			return nil
		end

		local priority_buffs_available, family_buffs_available =
			mission_buffs_handler:get_family_buffs_available_for_player(player)
		local use_priority_pool = #priority_buffs_available > 0
		local target_buff_pool = use_priority_pool and priority_buffs_available or family_buffs_available
		local num_buffs = #target_buff_pool

		if num_buffs <= 0 then
			return nil
		end

		local random_buff_index = math.random(num_buffs)
		local random_buff_name = target_buff_pool[random_buff_index]

		table.remove(target_buff_pool, random_buff_index)

		return random_buff_name, {
			is_priority_buff = use_priority_pool,
		}
	end

	-- :870-888
	MissionBuffsSelector.player_selected_buff_choice = function(self, player, choice_index)
		local selected_choice_name, is_buff_family_choice =
			self._mission_buffs_handler:try_resolve_current_choice_for_player(player, choice_index)

		if not selected_choice_name then
			return
		end

		if is_buff_family_choice then
			self:set_buff_family_for_player(player, selected_choice_name, true)
			self:give_family_buff_to_player(player)
			self._mission_buffs_manager:check_catchup_for_new_player(player)
			self._mission_buffs_handler:check_if_all_players_chosen_family()
		else
			self:_resolve_composed_choice(player, selected_choice_name)
			self._mission_buffs_handler:give_buff_to_player(player, selected_choice_name, true)
		end
	end

	-- :890-896
	MissionBuffsSelector.set_buff_family_for_player = function(self, player, buff_family_name, from_choice)
		local family_build = AllowedBuffs.buff_families[buff_family_name]

		self._mission_buffs_handler:set_buff_family_for_player(
			player,
			buff_family_name,
			family_build.priority_buffs,
			family_build.buffs,
			from_choice
		)
	end

	-- :898-938
	MissionBuffsSelector.try_start_new_buff_choice_for_player = function(self, player)
		local player_key = self._get_player_key(player)

		if self._is_starting_choice_for_player[player_key] then
			return
		end

		self._is_starting_choice_for_player[player_key] = true

		for _ = 1, MAX_AUTO_GRANTED_CHOICES_PER_PASS do
			local new_choice = self._mission_buffs_handler:try_start_new_choice_for_player(player)

			if not new_choice then
				self._is_starting_choice_for_player[player_key] = nil

				return
			end

			local num_options = #new_choice.options

			if num_options ~= 1 then
				self._mission_buffs_manager:send_choice_options_to_player(player, new_choice)

				self._is_starting_choice_for_player[player_key] = nil

				return
			end

			local was_granted = self:_auto_grant_single_option_choice(player)

			if not was_granted then
				self._is_starting_choice_for_player[player_key] = nil

				return
			end
		end

		self._is_starting_choice_for_player[player_key] = nil
	end

	-- :940-967
	MissionBuffsSelector._auto_grant_single_option_choice = function(self, player)
		local selected_choice_name, is_buff_family_choice =
			self._mission_buffs_handler:try_resolve_current_choice_for_player(player, 1)

		if not selected_choice_name then
			return false
		end

		if is_buff_family_choice then
			local from_choice = false

			self:set_buff_family_for_player(player, selected_choice_name, from_choice)
			self:give_family_buff_to_player(player)
			self._mission_buffs_manager:check_catchup_for_new_player(player)
			self._mission_buffs_handler:check_if_all_players_chosen_family()
		else
			self:_resolve_composed_choice(player, selected_choice_name)

			local skip_notification = false

			self._mission_buffs_handler:give_buff_to_player(player, selected_choice_name, skip_notification)
		end

		return true
	end

	return MissionBuffsSelector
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

-- MissionBuffsSelector transcription for mission_buffs_engine.lua
-- (mission_buffs_selector.lua at 1.14.3; see mission_buffs_engine.lua for the rules).

local Stubs = require("tests.mission_buffs_stubs")

local NUM_OPTIONS_PER_CHOICE = Stubs.NUM_OPTIONS_PER_CHOICE
local MAX_AUTO_GRANTED_CHOICES_PER_PASS = Stubs.MAX_AUTO_GRANTED_CHOICES_PER_PASS
local math = Stubs.math
local table = Stubs.table
local filtering_categories = Stubs.filtering_categories
local filtering_categories_pick_rate_per_wave = Stubs.filtering_categories_pick_rate_per_wave
local AllowedBuffs = Stubs.AllowedBuffs
local HordesBuffsData = Stubs.HordesBuffsData
local class = Stubs.class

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

return build_selector

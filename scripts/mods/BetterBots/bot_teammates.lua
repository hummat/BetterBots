-- Bots count as teammates where the game only counts humans.
--
-- Capture zones (`enable_bot_capture_zones`): MissionObjectiveZoneCaptureExtension.players_inside_status
-- counts only `player:is_human_controlled()` players, both in the zone and in the total that
-- `require_half_playes` halves (mission_objective_zone_capture_extension.lua:340-376). The timer speed
-- comes from PROGRESSION_PER_PLAYER_AMOUNT[players_in_zone] (:7-12, :304), so a solo human holds a
-- zone at 0.4 speed. The hook below reimplements the body with every non-dead player and caps the
-- returned in-zone count at the table's length, 4: _progress_active indexes the table with it, and a
-- fifth player (Tertium 5 adds a fourth bot) would pass nil to math.min. The fulfil check keeps the
-- real count. Both callers read the hooked method: _update_server (:234-259) and, for the HUD counter,
-- MissionObjectiveZoneSystem.players_inside_status (mission_objective_zone_system.lua:303-310).
-- scripts/patch-check.sh pins the vanilla body, since this reimplements it.
--
-- Mortis Trials boons (`enable_bot_mortis_boons`): the horde mission buffs code skips bots at every
-- per-player entry point and loops human_players() (horde_mission_buffs_manager.lua:315-320,
-- mission_buffs_selector.lua:85-113, 355-434, mission_buffs_handler.lua:88-176). Its persistent data is
-- keyed by player:account_id() (mission_buffs_persistent_data.lua:19-34, 120-131), which is nil for
-- bots (player_manager.lua:292-298, scripts/bot/bot_synchronizer_host.lua:49). Each bot therefore runs through the
-- game's own code as a proxy: a table whose `account_id` returns a key of its own and whose
-- `is_human_controlled` returns true, every other field falling through to the bot. No code on these
-- paths writes fields onto the player, and buffs land in the bot unit's own buff extension.
-- Notifications and choice UI for proxies are skipped: bots share the host peer, so the host's
-- branches (horde_mission_buffs_manager.lua:467-552) would show the bot's boons on the human's screen
-- and overwrite the human's active family. A bot's choice resolves at once with a random option, the
-- pick the game makes when a human lets the choice time out. Coop missions keep the base
-- MissionBuffsManager (game_mode_coop_complete_objective.lua:29) and stay vanilla.
local M = {}

local _mod

local function _hook_require_now(path, callback)
	local hook_require_now = _mod and _mod.hook_require_now
	if hook_require_now then
		return hook_require_now(_mod, path, callback, 4)
	end

	if _mod and _mod.warning and _mod._raw_hook_require then
		_mod:warning("BetterBots: hook_require_now_missing for " .. tostring(path))
	end
	return _mod["hook_require"](_mod, path, callback)
end

local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _capture_zones_enabled
local _mortis_boons_enabled
local _is_host_singleplay
local _random = math.random

local CAPTURE_EXTENSION_PATH =
	"scripts/extension_systems/mission_objective_zone/mission_objective_zone_capture_extension"
local PLAYER_UNIT_STATUS_PATH = "scripts/utilities/attack/player_unit_status"
local HORDE_MANAGER_PATH = "scripts/managers/mission_buffs/horde_mission_buffs_manager"
local SELECTOR_PATH = "scripts/managers/mission_buffs/mission_buffs_selector"
local HANDLER_PATH = "scripts/managers/mission_buffs/mission_buffs_handler"
local SENTINEL = "__bb_bot_teammates_installed"

-- #PROGRESSION_PER_PLAYER_AMOUNT (mission_objective_zone_capture_extension.lua:7-12).
local MAX_COUNTED_PLAYERS_IN_ZONE = 4
-- class() stores the class name on the class table (class.lua:66-70); instances read it through
-- their metatable. Only the survival game mode builds this manager (game_mode_survival.lua:468).
local HORDE_MANAGER_CLASS_NAME = "HordeMissionBuffsManager"
-- Choices a bot resolves in one pass. A pass resolves the family, the catch-up legendary choices
-- and whatever they queue; Mortis Trials hands out 3 legendary choices per island
-- (hordes_mode_settings.lua:5,12-16).
local MAX_BOT_CHOICES_PER_PASS = 32
local PROXY_BOT_FIELD = "__bb_mission_buffs_bot"

local _player_unit_status
-- bot -> proxy. Both weak: the proxy refers to the bot, and LuaJIT has no ephemerons, so a weak-key
-- table alone would keep every bot alive. A collected proxy is rebuilt with the same keys.
local _proxy_by_bot = setmetatable({}, { __mode = "kv" })
-- bot -> choice the selector tried to send to the bot's proxy
local _pending_choice_by_bot = setmetatable({}, { __mode = "k" })
-- bot -> true while its choices resolve
local _resolving_bot = setmetatable({}, { __mode = "k" })
-- Depth of proxied bot calls; the wave-one gate check is skipped inside them.
local _bot_scope_depth = 0
-- handler -> { [log key] = true }: one log per bot and event for each mission's handler
local _logged_by_handler = setmetatable({}, { __mode = "k" })
-- capture extension -> last in-zone count logged with bots in it
local _logged_zone_count = setmetatable({}, { __mode = "k" })

local function _debug_on()
	return _debug_enabled ~= nil and _debug_enabled()
end

local function _now()
	return _fixed_time and _fixed_time() or 0
end

local function _host_ok()
	if not _is_host_singleplay then
		return false
	end

	local ok, result = pcall(_is_host_singleplay)

	return ok and result == true
end

local function _capture_zones_active()
	return _capture_zones_enabled ~= nil and _capture_zones_enabled() == true and _host_ok()
end

local function _mortis_boons_active()
	return _mortis_boons_enabled ~= nil and _mortis_boons_enabled() == true and _host_ok()
end

-- Capture zones --------------------------------------------------------------

local function _log_zone_count(zone, players_in_zone, bots_in_zone, num_players_needed)
	if _logged_zone_count[zone] == players_in_zone then
		return
	end

	_logged_zone_count[zone] = players_in_zone

	local objective_name = tostring(zone._objective_name)
	_debug_log(
		"bot_capture_zone:" .. objective_name .. ":" .. players_in_zone,
		_now(),
		string.format(
			"capture zone %s counts %d players (%d bots, needed %d)",
			objective_name,
			players_in_zone,
			bots_in_zone,
			num_players_needed
		)
	)
end

-- MissionObjectiveZoneCaptureExtension.players_inside_status (mission_objective_zone_capture_extension.lua:340-376)
-- with the human filter dropped. Returns (fulfilled, players_in_zone, num_players_needed).
local function _players_inside_status(func, self)
	if not _capture_zones_active() then
		return func(self)
	end

	local players_in_zone = 0
	local bots_in_zone = 0
	local total_players = 0
	local players = Managers.player:players()

	for _, player in pairs(players) do
		local player_unit = player.player_unit

		if player_unit and ALIVE[player_unit] then
			local dead = false
			local unit_data_extension = ScriptUnit.has_extension(player_unit, "unit_data_system")

			if unit_data_extension then
				local character_state_component = unit_data_extension:read_component("character_state")

				if _player_unit_status.is_dead_for_mission_failure(character_state_component) then
					dead = true
				end
			end

			if not dead then
				if self:point_in_zone(POSITION_LOOKUP[player_unit]) then
					players_in_zone = players_in_zone + 1

					if not player:is_human_controlled() then
						bots_in_zone = bots_in_zone + 1
					end
				end

				total_players = total_players + 1
			end
		end
	end

	local num_players_needed = self._required_number_of_players

	if self._require_half_playes then
		num_players_needed = math.max(num_players_needed, math.ceil(total_players / 2))
	end

	if bots_in_zone > 0 and _debug_on() then
		_log_zone_count(self, players_in_zone, bots_in_zone, num_players_needed)
	end

	return num_players_needed <= players_in_zone,
		math.min(players_in_zone, MAX_COUNTED_PLAYERS_IN_ZONE),
		num_players_needed
end

-- Mortis Trials boons ----------------------------------------------------------

local function _bot_of(player)
	return type(player) == "table" and rawget(player, PROXY_BOT_FIELD) or nil
end

local function _is_raw_bot(player)
	return player ~= nil and _bot_of(player) == nil and not player:is_human_controlled()
end

local function _proxy_for(bot)
	local proxy = _proxy_by_bot[bot]
	if proxy then
		return proxy
	end

	local account_id = "bb_bot_" .. tostring(bot:unique_id())

	proxy = setmetatable({
		[PROXY_BOT_FIELD] = bot,
		account_id = function()
			return account_id
		end,
		is_human_controlled = function()
			return true
		end,
	}, { __index = bot })
	_proxy_by_bot[bot] = proxy

	return proxy
end

local function _is_horde_manager(manager)
	return manager ~= nil and manager.__class_name == HORDE_MANAGER_CLASS_NAME
end

local function _bot_label(bot)
	local unit = bot.player_unit
	if unit then
		return _unit_label(unit)
	end

	return "bot" .. tostring(bot:slot())
end

local function _log_once(handler, key, message)
	local logged = _logged_by_handler[handler]
	if not logged then
		logged = {}
		_logged_by_handler[handler] = logged
	end

	if logged[key] then
		return
	end

	logged[key] = true
	_debug_log(key, _now(), message)
end

local function _leave_bot_scope(ok, ...)
	_bot_scope_depth = _bot_scope_depth - 1
	if not ok then
		error((...), 0)
	end

	return ...
end

local function _in_bot_scope(func, ...)
	_bot_scope_depth = _bot_scope_depth + 1

	return _leave_bot_scope(pcall(func, ...))
end

local function _bot_proxies()
	local proxies = {}
	local bots = Managers.player:bot_players()

	for _, bot in pairs(bots) do
		proxies[#proxies + 1] = _proxy_for(bot)
	end

	return proxies
end

-- Mirrors the RPC answer path (mission_buffs_selector.lua:969-981): pick, then start the next choice.
local function _resolve_bot_choices(func, selector, proxy, bot)
	func(selector, proxy)

	for _ = 1, MAX_BOT_CHOICES_PER_PASS do
		local choice = _pending_choice_by_bot[bot]
		if not choice then
			break
		end

		_pending_choice_by_bot[bot] = nil

		local options = choice.options
		local num_options = options and #options or 0
		if num_options < 1 then
			break
		end

		local index = _random(num_options)
		selector:player_selected_buff_choice(proxy, index)

		if choice.is_buff_family_choice and _debug_on() then
			local label = _bot_label(bot)
			_log_once(
				selector._mission_buffs_handler,
				"bot_mortis_boons:family:" .. label,
				string.format("mortis boons: %s chose family %s", label, tostring(options[index]))
			)
		end

		func(selector, proxy)
	end

	_pending_choice_by_bot[bot] = nil
end

-- MissionBuffsSelector.try_start_new_buff_choice_for_player (mission_buffs_selector.lua:898-938).
-- A nested call while the bot's choices resolve only queues; the outer loop picks it up.
local function _try_start_new_buff_choice(func, self, player)
	local bot = _bot_of(player)
	if not bot or _resolving_bot[bot] then
		return func(self, player)
	end

	_resolving_bot[bot] = true
	local ok, err = pcall(_in_bot_scope, _resolve_bot_choices, func, self, player, bot)
	_resolving_bot[bot] = nil

	if not ok then
		error(err, 0)
	end
end

function M.install_capture_extension_hooks(MissionObjectiveZoneCaptureExtension)
	if not MissionObjectiveZoneCaptureExtension or rawget(MissionObjectiveZoneCaptureExtension, SENTINEL) == M then
		return
	end

	_player_unit_status = require(PLAYER_UNIT_STATUS_PATH)
	_mod:hook(MissionObjectiveZoneCaptureExtension, "players_inside_status", _players_inside_status)
	MissionObjectiveZoneCaptureExtension[SENTINEL] = M
end

function M.install_horde_manager_hooks(HordeMissionBuffsManager)
	if not HordeMissionBuffsManager or rawget(HordeMissionBuffsManager, SENTINEL) == M then
		return
	end

	-- horde_mission_buffs_manager.lua:315-360; fired for every spawned player (game_mode_survival.lua:893).
	_mod:hook(HordeMissionBuffsManager, "_manage_player_spawn", function(func, self, player, is_respawn)
		if _bot_of(player) then
			return _in_bot_scope(func, self, player, is_respawn)
		end

		if _is_raw_bot(player) and _mortis_boons_active() then
			return _in_bot_scope(func, self, _proxy_for(player), is_respawn)
		end

		return func(self, player, is_respawn)
	end)

	-- horde_mission_buffs_manager.lua:534-552: a bot's choice is answered by the selector hook.
	_mod:hook(HordeMissionBuffsManager, "send_choice_options_to_player", function(func, self, player, current_choice)
		local bot = _bot_of(player)
		if bot then
			_pending_choice_by_bot[bot] = current_choice
			return
		end

		return func(self, player, current_choice)
	end)

	-- horde_mission_buffs_manager.lua:467-532: host-peer notifications queue the human's UI.
	_mod:hook(HordeMissionBuffsManager, "notify_buff_given_to_player", function(func, self, player, ...)
		if _bot_of(player) then
			return
		end

		return func(self, player, ...)
	end)
	_mod:hook(HordeMissionBuffsManager, "_notify_buff_family_given_to_player", function(func, self, player, ...)
		if _bot_of(player) then
			return
		end

		return func(self, player, ...)
	end)
	_mod:hook(HordeMissionBuffsManager, "notify_buff_removed_from_player", function(func, self, player, ...)
		if _bot_of(player) then
			return
		end

		return func(self, player, ...)
	end)

	HordeMissionBuffsManager[SENTINEL] = M
end

function M.install_selector_hooks(MissionBuffsSelector)
	if not MissionBuffsSelector or rawget(MissionBuffsSelector, SENTINEL) == M then
		return
	end

	-- The *_for_all loops walk human_players() (mission_buffs_selector.lua:85-91, 355-365, 427-434);
	-- each bot pass repeats the loop body for the bots.
	_mod:hook(MissionBuffsSelector, "give_family_buff_to_all", function(func, self, skip_notification)
		func(self, skip_notification)

		if not (_is_horde_manager(self._mission_buffs_manager) and _mortis_boons_active()) then
			return
		end

		local proxies = _bot_proxies()
		for i = 1, #proxies do
			_in_bot_scope(self.give_family_buff_to_player, self, proxies[i], skip_notification)
		end
	end)

	_mod:hook(MissionBuffsSelector, "create_buff_family_choice_for_all", function(func, self, num_choices, ...)
		func(self, num_choices, ...)

		if not (_is_horde_manager(self._mission_buffs_manager) and _mortis_boons_active()) then
			return
		end

		local handler = self._mission_buffs_handler
		local proxies = _bot_proxies()
		for i = 1, #proxies do
			local proxy = proxies[i]

			if not handler:does_player_have_family_selected(proxy) then
				_in_bot_scope(self.create_buff_family_choice_for_player, self, proxy, num_choices)
			end
		end
	end)

	_mod:hook(MissionBuffsSelector, "create_legendary_buff_choice_for_all", function(func, self, wave_num, num_choices)
		func(self, wave_num, num_choices)

		if not (_is_horde_manager(self._mission_buffs_manager) and _mortis_boons_active()) then
			return
		end

		local proxies = _bot_proxies()
		for i = 1, #proxies do
			local proxy = proxies[i]

			_in_bot_scope(self.create_legendary_buff_choice_for_player, self, proxy, wave_num, num_choices)
			self:try_start_new_buff_choice_for_player(proxy)
		end
	end)

	_mod:hook(MissionBuffsSelector, "try_start_new_buff_choice_for_player", _try_start_new_buff_choice)

	MissionBuffsSelector[SENTINEL] = M
end

function M.install_handler_hooks(MissionBuffsHandler)
	if not MissionBuffsHandler or rawget(MissionBuffsHandler, SENTINEL) == M then
		return
	end

	-- mission_buffs_handler.lua:96-130. Raw bots arrive through the spawn immunity buff
	-- (game_mode_survival.lua:895-897) and mutator buffs (mutator_player_buff.lua:8-14,
	-- horde_mission_buffs_manager.lua:506-512).
	_mod:hook(
		MissionBuffsHandler,
		"give_buff_to_player",
		function(func, self, player, buff_name, skip_notification, skip_saving_buff_in_player_data)
			local bot = _bot_of(player)

			if not bot and _is_raw_bot(player) and _is_horde_manager(self._mission_buffs_manager) then
				if _mortis_boons_active() then
					bot = player
					player = _proxy_for(bot)
				end
			end

			if not bot then
				return func(self, player, buff_name, skip_notification, skip_saving_buff_in_player_data)
			end

			_in_bot_scope(func, self, player, buff_name, skip_notification, skip_saving_buff_in_player_data)

			if _debug_on() and ALIVE[bot.player_unit] then
				local label = _bot_label(bot)
				_log_once(
					self,
					"bot_mortis_boons:buff:" .. label .. ":" .. tostring(buff_name),
					string.format("mortis boons: %s got %s", label, tostring(buff_name))
				)
			end
		end
	)

	-- mission_buffs_handler.lua:140-176
	_mod:hook(MissionBuffsHandler, "remove_buff_from_player", function(func, self, player, ...)
		if _is_raw_bot(player) and _is_horde_manager(self._mission_buffs_manager) and _mortis_boons_active() then
			return _in_bot_scope(func, self, _proxy_for(player), ...)
		end

		return func(self, player, ...)
	end)

	-- mission_buffs_handler.lua:88-94, 132-138
	_mod:hook(MissionBuffsHandler, "give_buff_to_all", function(func, self, buff_name)
		func(self, buff_name)

		if not (_is_horde_manager(self._mission_buffs_manager) and _mortis_boons_active()) then
			return
		end

		local proxies = _bot_proxies()
		for i = 1, #proxies do
			self:give_buff_to_player(proxies[i], buff_name)
		end
	end)
	_mod:hook(MissionBuffsHandler, "remove_buff_from_all", function(func, self, buff_name)
		func(self, buff_name)

		if not (_is_horde_manager(self._mission_buffs_manager) and _mortis_boons_active()) then
			return
		end

		local proxies = _bot_proxies()
		for i = 1, #proxies do
			_in_bot_scope(self.remove_buff_from_player, self, proxies[i], buff_name)
		end
	end)

	-- mission_buffs_handler.lua:197-205 fires a level event that gates wave one on the humans'
	-- family choice (game_mode_survival.lua:805-815). Bot choices cannot change its answer
	-- (have_all_players_chosen_family loops humans, mission_buffs_persistent_data.lua:309-322),
	-- so bot passes do not fire it again.
	_mod:hook(MissionBuffsHandler, "check_if_all_players_chosen_family", function(func, self)
		if _bot_scope_depth > 0 then
			return
		end

		return func(self)
	end)

	MissionBuffsHandler[SENTINEL] = M
end

function M.register_hooks()
	_hook_require_now(CAPTURE_EXTENSION_PATH, M.install_capture_extension_hooks)
	_hook_require_now(HORDE_MANAGER_PATH, M.install_horde_manager_hooks)
	_hook_require_now(SELECTOR_PATH, M.install_selector_hooks)
	_hook_require_now(HANDLER_PATH, M.install_handler_hooks)
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_capture_zones_enabled = deps.capture_zones_enabled
	_mortis_boons_enabled = deps.mortis_boons_enabled
	_is_host_singleplay = deps.is_host_singleplay

	_proxy_by_bot = setmetatable({}, { __mode = "kv" })
	_pending_choice_by_bot = setmetatable({}, { __mode = "k" })
	_resolving_bot = setmetatable({}, { __mode = "k" })
	_bot_scope_depth = 0
	_logged_by_handler = setmetatable({}, { __mode = "k" })
	_logged_zone_count = setmetatable({}, { __mode = "k" })
end

return M

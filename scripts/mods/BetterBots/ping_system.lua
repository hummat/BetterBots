-- luacheck: globals Unit ScriptUnit Managers
-- Bot pinging of elites and specials
local M = {}

local _mod
local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _bot_slot_for_unit
local _bot_targeting
local _is_daemonhost_avoidance_enabled
local _has_recent_companion_target
local _commands_companion
local _tagger_faces_target
local _daemonhost_breed_names
local _is_non_aggroed_daemonhost

local PING_FAILURE_BACKOFF_S = 2.0
local DISTANCE_ESCALATION_RATIO = 0.5
local _last_ping_failure_t_by_bot = setmetatable({}, { __mode = "k" })
local _last_tagged_by_bot = setmetatable({}, { __mode = "k" })
local _last_skip_log_key_by_bot = setmetatable({}, { __mode = "k" })
local _missing_los_method_warned = false
local _smart_tag_system_warned = false
local _ping_call_failed_warned = false
local DAEMONHOST_BREED_NAMES = {
	chaos_daemonhost = true,
	chaos_mutator_daemonhost = true,
}

-- Fallback; overwritten from bot_targeting.PERCEPTION_SLOTS in init().
local PING_SLOTS = { "priority_target_enemy", "opportunity_target_enemy", "urgent_target_enemy", "target_enemy" }

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_bot_slot_for_unit = deps.bot_slot_for_unit
	_bot_targeting = deps.bot_targeting
	_is_daemonhost_avoidance_enabled = deps.is_daemonhost_avoidance_enabled
	_has_recent_companion_target = deps.has_recent_companion_target
	_commands_companion = deps.commands_companion
	_tagger_faces_target = deps.tagger_faces_target
	local shared_rules = deps.shared_rules
	_daemonhost_breed_names = shared_rules and shared_rules.DAEMONHOST_BREED_NAMES or DAEMONHOST_BREED_NAMES
	_is_non_aggroed_daemonhost = shared_rules and shared_rules.is_non_aggroed_daemonhost or nil
	if _bot_targeting and _bot_targeting.PERCEPTION_SLOTS then
		PING_SLOTS = _bot_targeting.PERCEPTION_SLOTS
	end
	_smart_tag_system_warned = false
end

local function _is_elite_special_monster(unit)
	if _bot_targeting then
		return _bot_targeting.is_elite_special_monster(unit)
	end
	-- Fallback when bot_targeting not wired (e.g., in tests)
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local breed = unit_data_extension and unit_data_extension:breed()
	if not breed or not breed.tags then
		return false
	end
	return not not (breed.tags.elite or breed.tags.special or breed.tags.monster)
end

local function _is_dormant_daemonhost(target_unit)
	local dh_avoidance = not _is_daemonhost_avoidance_enabled or _is_daemonhost_avoidance_enabled()
	if not (dh_avoidance and target_unit) then
		return false
	end

	local unit_data_extension = ScriptUnit.has_extension(target_unit, "unit_data_system")
	local breed = unit_data_extension and unit_data_extension:breed()
	if not (breed and _daemonhost_breed_names and _daemonhost_breed_names[breed.name]) then
		return false
	end

	if _is_non_aggroed_daemonhost then
		return _is_non_aggroed_daemonhost(target_unit)
	end

	local target_bb = BLACKBOARDS and BLACKBOARDS[target_unit]
	local target_perception = target_bb and target_bb.perception
	return not (target_perception and target_perception.aggro_state == "aggroed")
end

local function _distance_sq_between_units(unit, target_unit)
	local unit_position = POSITION_LOOKUP and POSITION_LOOKUP[unit] or nil
	local target_position = POSITION_LOOKUP and POSITION_LOOKUP[target_unit] or nil
	local distance_squared = Vector3 and Vector3.distance_squared or nil

	if not (unit_position and target_position and distance_squared) then
		return nil
	end

	return distance_squared(unit_position, target_position)
end

local function _is_in_any_ping_slot(perception, target_unit)
	if not (perception and target_unit) then
		return false
	end

	for i = 1, #PING_SLOTS do
		if perception[PING_SLOTS[i]] == target_unit then
			return true
		end
	end

	return false
end

local function _target_name(target_unit)
	if _bot_targeting then
		return _bot_targeting.target_name(target_unit)
	end
	local unit_data_ext = target_unit and ScriptUnit.has_extension(target_unit, "unit_data_system")
	local breed = unit_data_ext and unit_data_ext:breed()
	return breed and breed.name or tostring(target_unit)
end

local function _has_focus_target_talent(unit)
	if not (unit and ScriptUnit and ScriptUnit.has_extension) then
		return false
	end

	local talent_extension = ScriptUnit.has_extension(unit, "talent_system")
	if not (talent_extension and talent_extension.talents) then
		return false
	end

	local talents = talent_extension:talents()
	return talents and talents.veteran_improved_tag ~= nil or false
end

local function _log_skip_once(unit, fixed_t, reason, target_unit)
	if not _debug_enabled() then
		return
	end

	local bot_slot = _bot_slot_for_unit and _bot_slot_for_unit(unit) or "unknown"
	local skip_key
	local message

	if target_unit then
		local target_name = _target_name(target_unit)
		skip_key = reason .. ":" .. target_name
		message = string.format("bot %s skipped ping for %s (reason: %s)", tostring(bot_slot), target_name, reason)
	else
		skip_key = reason
		message = string.format("bot %s skipped pinging (reason: %s)", tostring(bot_slot), reason)
	end

	if _last_skip_log_key_by_bot[unit] == skip_key then
		return
	end

	_last_skip_log_key_by_bot[unit] = skip_key
	_debug_log("ping_system_skip:" .. skip_key, fixed_t, message)
end

local function _should_hold_last_tag(unit, perception, candidate_unit, candidate_distance_sq)
	local last_tag = _last_tagged_by_bot[unit]
	if not (last_tag and last_tag.target and Unit.alive(last_tag.target)) then
		return false
	end

	local target_extension = ScriptUnit.has_extension(last_tag.target, "smart_tag_system")
	local ids = target_extension and target_extension:tag_ids()
	local still_tagged = false
	for i = 1, ids and #ids or 0 do
		if ids[i] == last_tag.id then
			still_tagged = true
			break
		end
	end
	local still_perceived = _is_in_any_ping_slot(perception, last_tag.target)

	if not still_tagged then
		return false
	end

	if not still_perceived then
		return false
	end

	if
		candidate_unit
		and candidate_unit ~= last_tag.target
		and candidate_distance_sq
		and last_tag.distance_sq
		and candidate_distance_sq < last_tag.distance_sq * DISTANCE_ESCALATION_RATIO
	then
		return false
	end

	return true
end

function M.update(unit, blackboard)
	if not _fixed_time then
		return
	end
	local fixed_t = _fixed_time()
	local last_failure_t = _last_ping_failure_t_by_bot[unit]
	if last_failure_t and fixed_t - last_failure_t < PING_FAILURE_BACKOFF_S then
		_log_skip_once(unit, fixed_t, "failure_backoff")
		return
	end

	local perception = blackboard and blackboard.perception
	if not perception then
		return
	end

	-- Bots whose companion takes tag orders leave elites to companion_tag.lua.
	local defer_to_companion_tag = _commands_companion(unit)

	local target_unit
	local reason
	local target_distance_sq
	local target_tag_extension

	for i = 1, #PING_SLOTS do
		local slot_name = PING_SLOTS[i]
		local candidate = perception[slot_name]
		if candidate and Unit.alive(candidate) and _is_elite_special_monster(candidate) then
			if _is_dormant_daemonhost(candidate) then
				_log_skip_once(unit, fixed_t, "dormant_daemonhost", candidate)
				goto continue
			end

			if defer_to_companion_tag then
				_log_skip_once(unit, fixed_t, "companion_tag", candidate)
				return
			end

			if _has_recent_companion_target and _has_recent_companion_target(candidate, fixed_t) then
				_log_skip_once(unit, fixed_t, "recent_companion_tag", candidate)
				goto continue
			end

			-- Candidate found, check if valid for pinging
			local target_extension = ScriptUnit.has_extension(candidate, "smart_tag_system")
			local already_tagged = target_extension and #target_extension:tag_ids() > 0
			local focus_target_override = already_tagged and _has_focus_target_talent(unit)

			if target_extension and already_tagged and not focus_target_override then
				_log_skip_once(unit, fixed_t, "already_tagged", candidate)
			elseif target_extension and (not already_tagged or focus_target_override) then
				-- Check LOS via enemy's perception (BotPerceptionExtension has no has_line_of_sight).
				-- This asks "can the enemy see the bot?" — asymmetric (ignores bot facing), but
				-- wall occlusion is symmetric and perception slots already filter awareness.
				local has_los = true
				local target_perception_extension = ScriptUnit.has_extension(candidate, "perception_system")
				if target_perception_extension then
					if target_perception_extension.has_line_of_sight then
						has_los = target_perception_extension:has_line_of_sight(unit)
					elseif not _missing_los_method_warned then
						_missing_los_method_warned = true
						if _mod then
							_mod:warning("BetterBots: perception_system missing has_line_of_sight method")
						end
					end
				end

				-- The server drops a breed tag whose tagger does not face it (flat dot < 0.75 at
				-- >= 3 m, smart_tag_system.lua:62-104, :271-273) without raising, which used to
				-- cost the bot a PING_FAILURE_BACKOFF_S lockout per miss. Try the next slot instead.
				if has_los and _tagger_faces_target and not _tagger_faces_target(unit, candidate) then
					_log_skip_once(unit, fixed_t, "not_facing", candidate)
				elseif has_los then
					target_unit = candidate
					reason = focus_target_override and (slot_name .. "_focus_target_override") or slot_name
					target_distance_sq = _distance_sq_between_units(unit, candidate)
					target_tag_extension = target_extension
					break
				else
					_log_skip_once(unit, fixed_t, "no_los", candidate)
				end
			end
		end

		::continue::
	end

	if not target_unit then
		return
	end

	if _should_hold_last_tag(unit, perception, target_unit, target_distance_sq) then
		_log_skip_once(unit, fixed_t, "hold_last_tag", target_unit)
		return
	end

	-- Robust guard for Managers.state.extension (matching sprint.lua:25 pattern)
	local extension_manager = Managers and Managers.state and Managers.state.extension
	if not extension_manager then
		return
	end

	local ok, smart_tag_system = pcall(extension_manager.system, extension_manager, "smart_tag_system")
	if not ok or not smart_tag_system then
		if not _smart_tag_system_warned and _mod and _mod.warning then
			_smart_tag_system_warned = true
			_mod:warning("BetterBots: failed to get smart_tag_system for bot pinging")
		end
		return
	end

	-- Use the contextual tag logic (which naturally resolves to "enemy_over_here")
	-- Wrap in pcall to prevent crash loops if the engine call fails.
	local ids = target_tag_extension:tag_ids()
	-- The server appends increasing IDs and removes old tags in place.
	local previous_id = ids[#ids] or 0
	local success, err = pcall(smart_tag_system.set_contextual_unit_tag, smart_tag_system, unit, target_unit)
	-- set_tag can return normally without creating anything. The engine mutates
	-- the target's ID list in place, including same-count replacements.
	local new_tag_id
	if success then
		ids = target_tag_extension:tag_ids()
		for i = #ids, 1, -1 do
			local id = ids[i]
			if id <= previous_id then
				break
			end
			local tag = smart_tag_system:tag_by_id(id)
			if tag and tag:tagger_unit() == unit then
				new_tag_id = id
				break
			end
		end
	end
	local rejected = success and not new_tag_id

	if success and not rejected then
		_last_tagged_by_bot[unit] = {
			id = new_tag_id,
			target = target_unit,
			distance_sq = target_distance_sq,
		}
		_last_ping_failure_t_by_bot[unit] = nil
		_last_skip_log_key_by_bot[unit] = nil
	else
		_last_ping_failure_t_by_bot[unit] = fixed_t
		if not success and not _ping_call_failed_warned and _mod and _mod.warning then
			_ping_call_failed_warned = true
			_mod:warning("BetterBots: bot ping call failed (" .. tostring(err) .. "). Pinging may be impaired.")
		end
	end

	if _debug_enabled() then
		local bot_slot = _bot_slot_for_unit and _bot_slot_for_unit(unit) or "unknown"
		local target_name = _target_name(target_unit)

		if success and not rejected then
			_debug_log(
				"ping_system:" .. _unit_label(unit),
				fixed_t,
				string.format("bot %s pinged %s (reason: %s)", tostring(bot_slot), target_name, reason)
			)
		elseif rejected then
			_debug_log(
				"ping_system_rejected:" .. _unit_label(unit),
				fixed_t,
				string.format(
					"bot %s ping for %s rejected by engine (no tag created, reason: %s)",
					tostring(bot_slot),
					target_name,
					reason
				)
			)
		else
			_debug_log(
				"ping_system_fail:" .. _unit_label(unit),
				fixed_t,
				string.format("bot %s ping fail for %s: %s", tostring(bot_slot), target_name, tostring(err))
			)
		end
	end
end

return M

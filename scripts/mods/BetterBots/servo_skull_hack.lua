-- luacheck: globals ScriptUnit Managers POSITION_LOOKUP BLACKBOARDS
-- Skitarii servo-skull hacking of decoding objectives (#114).
-- The base servo-skull talent spawns the hacking skull (rule cryptic_servo_skull_hack,
-- cryptic_talents.lua:568-626; spawn_companions_from_talent.lua:14-41). A double tag by the
-- skull's owner on an interactable `decoding` device resolves to hacking_over_here_companion
-- (cryptic_double_tag_settings.lua:5-37), whose server start validates and sends the skull
-- (cryptic_double_tag_templates.lua:12-71; companion_servo_skull_ability.lua:423-477). The
-- skull's BT then flies to the device and runs the automatic minigame
-- (bt_hack_decode_action.lua:71-148).
--
-- Bots place that double tag themselves: set_contextual_unit_tag(bot, device, true), or, when
-- a human has single-tagged the device (hacking_over_here), trigger_tag_interaction on that
-- tag, which replaces it (can_override.allowed_other_tags, cryptic_double_tag_templates.lua:17-24;
-- smart_tag_system.lua:363-378). A device holds one tag (SmartTagExtension.can_add_tag,
-- smart_tag_extension.lua:325-346), so a fresh set_tag next to a human tag would be dropped.
--
-- Charges: hacking costs CompanionServoSkullSettings.ability_charges.hacking = 0
-- (companion_servo_skull_settings.lua:15-19) and the validator compares remaining grenade
-- charges against that 0 (companion_servo_skull_ability.lua:437-445), so a hack never competes
-- with the base order for a charge. The base order's skull buff is wasted while the skull
-- hacks; heuristics_grenade holds the order then (context.companion_hacking).
local M = {}

local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _is_enabled
local _is_host_singleplay
local _servo_skull_ability

local SERVO_SKULL_ABILITY_PATH = "scripts/utilities/companion/companion_servo_skull_ability"
-- special_rules_settings.lua:5 builds special_rules with table.enum, so each value is its name.
local RULE_HACK = "cryptic_servo_skull_hack"
local HUMAN_TAG_TEMPLATE = "hacking_over_here"
local HACK_TAG_TEMPLATE = "hacking_over_here_companion"
-- hacking_over_here_companion.lifetime (cryptic_double_tag_templates.lua:16). Its update retries
-- the start until then (:44-66), so a placed tag may still start the hack late.
local TAG_LIFETIME_S = 10
-- Autonomous reach without a human tag. The skull flies at max_speed 10
-- (bt_hack_decode_action.lua:57); 25 m keeps it near its owner's fight.
local AUTONOMOUS_RANGE = 25
local AUTONOMOUS_RANGE_SQ = AUTONOMOUS_RANGE * AUTONOMOUS_RANGE
local SCAN_INTERVAL_S = 0.5
local RETRY_COOLDOWN_S = 2
-- The decoder synchronizer resumes decoding after the minigame completes
-- (decoder_synchronizer_extension.lua:200-233); give it a moment before reading the outcome.
local OUTCOME_SETTLE_S = 1

local _state_by_unit = setmetatable({}, { __mode = "k" })

local function _log(key, unit, fixed_t, message)
	_debug_log("servo_skull_hack:" .. key .. ":" .. _unit_label(unit), fixed_t, message)
end

local function _skull_ability()
	if not _servo_skull_ability then
		_servo_skull_ability = require(SERVO_SKULL_ABILITY_PATH)
	end

	return _servo_skull_ability
end

local function _hack_skull(unit)
	local spawner_extension = ScriptUnit.has_extension(unit, "companion_spawner_system")

	return spawner_extension and spawner_extension:spawned_unit_lookup(RULE_HACK) or nil
end

-- whistle.current_hack_target (companion_servo_skull_blackboard_component_templates.lua:23-26),
-- written by start_hacking_ability and cleared by finish_hacking_ability
-- (companion_servo_skull_ability.lua:423-435, :479-490).
local function _hack_target(skull_unit)
	local blackboard = skull_unit and BLACKBOARDS and BLACKBOARDS[skull_unit]
	local whistle = blackboard and blackboard.whistle

	return whistle and whistle.current_hack_target or nil
end

local function _is_human(unit)
	local player_unit_spawn = Managers.state.player_unit_spawn
	local player = player_unit_spawn and player_unit_spawn:owner(unit)

	return player ~= nil and player:is_human_controlled()
end

-- Returns block_reason, human_tag_id for the device's tags.
local function _tag_state(smart_tag_system, device)
	local ids = smart_tag_system:unit_tag_ids(device)
	local human_tag_id
	for i = 1, ids and #ids or 0 do
		local tag = smart_tag_system:tag_by_id(ids[i])
		local template = tag and tag:template()
		local name = template and template.name
		if name == HACK_TAG_TEMPLATE then
			return "claimed_tag", nil
		end
		if name == HUMAN_TAG_TEMPLATE then
			local tagger_unit = tag:tagger_unit()
			if tagger_unit and _is_human(tagger_unit) then
				human_tag_id = ids[i]
			end
		end
	end

	return nil, human_tag_id
end

-- Another player's skull already flying to or hacking the device, or a human player at it.
-- A human inside the decoding interaction or its minigame already fails can_interact
-- (interactee_extension.lua:137-177; decoder_device_extension.lua:295-305); a human whose
-- interactor has the device as its chosen target (interactor_extension.lua:201-224) is about
-- to start it.
local function _player_block_reason(unit, player_units, device)
	for i = 1, #player_units do
		local player_unit = player_units[i]
		if player_unit ~= unit then
			if _hack_target(_hack_skull(player_unit)) == device then
				return "claimed_skull"
			end
			if _is_human(player_unit) then
				local unit_data_extension = ScriptUnit.has_extension(player_unit, "unit_data_system")
				local interaction = unit_data_extension and unit_data_extension:read_component("interaction")
				if interaction and interaction.target_unit == device then
					return "human_decoding"
				end
			end
		end
	end

	return nil
end

local function _distance_sq(a, b)
	local dx = a.x - b.x
	local dy = a.y - b.y
	local dz = a.z - b.z

	return dx * dx + dy * dy + dz * dz
end

local function _reset(state, next_scan_t)
	state.device = nil
	state.stage = nil
	state.source = nil
	state.deadline_t = nil
	state.ended_t = nil
	state.next_scan_t = next_scan_t
end

local function _log_hold(unit, state, fixed_t, device, reason)
	if not _debug_enabled() then
		return
	end

	local hold_key = reason .. ":" .. _unit_label(device)
	if state.last_hold == hold_key then
		return
	end
	state.last_hold = hold_key
	_log("hold:" .. reason, unit, fixed_t, "servo-skull hack held on " .. _unit_label(device) .. " (" .. reason .. ")")
end

-- Picks the device to hack: a human-tagged device first, then the nearest one in range.
-- Returns device, human_tag_id, distance or nil.
local function _choose_device(unit, state, skull_unit, fixed_t)
	local extension_manager = Managers.state.extension
	local decoder_system = extension_manager:system("decoder_device_system")
	local smart_tag_system = extension_manager:system("smart_tag_system")
	local side_system = extension_manager:system("side_system")
	local side = side_system and side_system.side_by_unit[unit]
	local player_units = side and side.valid_player_units
	local bot_position = POSITION_LOOKUP[unit]
	local ability_extension = ScriptUnit.has_extension(unit, "ability_system")
	if not (decoder_system and smart_tag_system and player_units and bot_position and ability_extension) then
		return nil
	end

	local validate = _skull_ability().validate_target_func_hacking_ability
	local best_device, best_tag_id, best_distance_sq
	for device, decoder_extension in pairs(decoder_system:unit_to_extension_map()) do
		-- Placed, decoding, stalled and no minigame running: the only state in which the
		-- decoding interaction is allowed (decoder_device_extension.lua:295-305).
		local device_position = decoder_extension:wait_for_restart() and POSITION_LOOKUP[device]
		if device_position then
			local block_reason, human_tag_id = _tag_state(smart_tag_system, device)
			block_reason = block_reason or _player_block_reason(unit, player_units, device)
			local distance_sq = _distance_sq(bot_position, device_position)
			if block_reason then
				_log_hold(unit, state, fixed_t, device, block_reason)
			elseif human_tag_id or distance_sq <= AUTONOMOUS_RANGE_SQ then
				-- Charges, skull alive and following, device interactable
				-- (companion_servo_skull_ability.lua:437-477).
				if not validate(device, ability_extension, skull_unit) then
					_log_hold(unit, state, fixed_t, device, "engine_rejects")
				elseif
					not best_device
					or (human_tag_id and not best_tag_id)
					or ((human_tag_id ~= nil) == (best_tag_id ~= nil) and distance_sq < best_distance_sq)
				then
					best_device, best_tag_id, best_distance_sq = device, human_tag_id, distance_sq
				end
			end
		end
	end

	return best_device, best_tag_id, best_distance_sq and math.sqrt(best_distance_sq) or nil
end

local function _try_start(unit, state, skull_unit, fixed_t)
	local device, human_tag_id, distance = _choose_device(unit, state, skull_unit, fixed_t)
	if not device then
		return
	end

	local smart_tag_system = Managers.state.extension:system("smart_tag_system")
	if human_tag_id then
		smart_tag_system:trigger_tag_interaction(human_tag_id, unit, device, true)
	else
		smart_tag_system:set_contextual_unit_tag(unit, device, true)
	end

	state.device = device
	state.stage = "pending"
	state.source = human_tag_id and "human_tag" or "autonomous"
	state.deadline_t = fixed_t + TAG_LIFETIME_S
	state.last_hold = nil

	if _debug_enabled() then
		_log(
			"order:" .. state.source,
			unit,
			fixed_t,
			string.format(
				"servo-skull hack ordered on %s (source=%s, dist=%.1f)",
				_unit_label(device),
				state.source,
				distance or -1
			)
		)
	end
end

local function _update_active(unit, state, skull_unit, fixed_t)
	local device = state.device
	local hack_target = _hack_target(skull_unit)

	if state.stage == "pending" then
		if hack_target == device then
			state.stage = "hacking"
			if _debug_enabled() then
				_log(
					"start",
					unit,
					fixed_t,
					"servo-skull hack started on " .. _unit_label(device) .. " (source=" .. state.source .. ")"
				)
			end
		elseif fixed_t >= state.deadline_t then
			if _debug_enabled() then
				_log("no_start", unit, fixed_t, "servo-skull hack tag on " .. _unit_label(device) .. " never started")
			end
			_reset(state, fixed_t + RETRY_COOLDOWN_S)
		end
		return
	end

	if hack_target == device then
		return
	end

	if not state.ended_t then
		state.ended_t = fixed_t
		return
	end
	if fixed_t < state.ended_t + OUTCOME_SETTLE_S then
		return
	end

	if _debug_enabled() then
		local decoder_extension = ScriptUnit.has_extension(device, "decoder_device_system")
		local outcome
		if not decoder_extension then
			outcome = "device_gone"
		elseif decoder_extension:is_finished() then
			outcome = "decode_finished"
		elseif not decoder_extension:decoding_interrupted() then
			outcome = "decode_resumed"
		else
			outcome = "device_still_stalled"
		end
		_log(
			"end:" .. outcome,
			unit,
			fixed_t,
			"servo-skull hack ended on " .. _unit_label(device) .. " (" .. outcome .. ")"
		)
	end
	_reset(state, fixed_t + SCAN_INTERVAL_S)
end

function M.update(unit)
	local state = _state_by_unit[unit]
	if not state then
		state = {}
		_state_by_unit[unit] = state
	end

	local fixed_t = _fixed_time()
	local skull_unit = _hack_skull(unit)

	if state.device then
		_update_active(unit, state, skull_unit, fixed_t)
		return
	end

	if not skull_unit then
		return
	end
	if state.next_scan_t and fixed_t < state.next_scan_t then
		return
	end
	state.next_scan_t = fixed_t + SCAN_INTERVAL_S

	if not _is_enabled() then
		return
	end
	if _is_host_singleplay and not _is_host_singleplay() then
		return
	end

	_try_start(unit, state, skull_unit, fixed_t)
end

function M.init(deps)
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_is_enabled = deps.is_enabled
	_is_host_singleplay = deps.is_host_singleplay
	_servo_skull_ability = nil
	_state_by_unit = setmetatable({}, { __mode = "k" })
end

return M

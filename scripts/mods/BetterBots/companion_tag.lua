-- luacheck: globals Unit ScriptUnit Managers
-- Arbites Cyber-Mastiff companion-command smart tag (#49).
-- Places "enemy_companion_target" tags on high-priority enemies so the
-- dog uses them as its override target (unit_threat_adamant marker).
-- Opt-in (enable_servo_skull_tag): Skitarii bots place servo_skull_enemy_companion_target
-- the same way, so the hacking skull focuses the target.
local M = {}

local _mod
local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time
local _bot_slot_for_unit
local _bot_targeting
local _is_daemonhost_avoidance_enabled
local _is_servo_skull_tag_enabled
local _daemonhost_breed_names
local _is_non_aggroed_daemonhost
local _servo_skull_ability

local TAG_FAILURE_BACKOFF_S = 2.0
local MIN_TAG_HOLD_S = 2.0
-- enemy_companion_target is the Arbites dog order
-- (settings/smart_tag/double_tag/adamant_double_tag_templates.lua:20-79). A Skitarii
-- servo-skull is also a live companion, but its order is
-- servo_skull_enemy_companion_target (cryptic_double_tag_settings.lua:4-38).
local TAG_ARCHETYPE = "adamant"
local TAG_TEMPLATE = "enemy_companion_target"
-- The Skitarii template's start sends the skull found by spawned_unit_lookup(cryptic_servo_skull_hack)
-- (cryptic_double_tag_templates.lua:74-152), which only the base servo-skull talent spawns
-- (spawn_companions_from_talent.lua:14-41).
local SKULL_TAG_ARCHETYPE = "cryptic"
local SKULL_TAG_TEMPLATE = "servo_skull_enemy_companion_target"
local SKULL_RULE_HACK = "cryptic_servo_skull_hack"
local SKULL_RULE_IMPROVED_TAGGING = "cryptic_servo_skull_improved_tagging"
-- servo_skull_shooting_tagging.minimum_capacitance (talent_settings_cryptic.lua:60-65): the
-- shooting validator refuses the tag below this combat-ability charge
-- (companion_servo_skull_ability.lua:536-543), with or without improved tagging.
local SKULL_TAG_MIN_COMBAT_CHARGE = 0.25
local SERVO_SKULL_ABILITY_PATH = "scripts/utilities/companion/companion_servo_skull_ability"
-- Engine view-check constants, extension_systems/smart_tag/smart_tag_system.lua:30-31.
local VIEW_CHECK_MIN_DISTANCE = 3
local VIEW_CHECK_MIN_DOT = 0.75
-- Fallback; overwritten from bot_targeting.PERCEPTION_SLOTS in init().
local TAG_SLOTS = { "priority_target_enemy", "opportunity_target_enemy", "urgent_target_enemy", "target_enemy" }
local _last_tag_failure_t_by_bot = setmetatable({}, { __mode = "k" })
local _last_tagged_target_by_bot = setmetatable({}, { __mode = "k" })
local _last_skip_log_key_by_bot = setmetatable({}, { __mode = "k" })
local _recent_command_target_until = setmetatable({}, { __mode = "k" })
local _smart_tag_system_warned = false
local _tag_call_failed_warned = false
local _missing_los_method_warned = false
local DAEMONHOST_BREED_NAMES = {
	chaos_daemonhost = true,
	chaos_mutator_daemonhost = true,
}

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_bot_slot_for_unit = deps.bot_slot_for_unit
	_bot_targeting = deps.bot_targeting
	_is_daemonhost_avoidance_enabled = deps.is_daemonhost_avoidance_enabled
	_is_servo_skull_tag_enabled = deps.is_servo_skull_tag_enabled
	_servo_skull_ability = nil
	local shared_rules = deps.shared_rules
	_daemonhost_breed_names = shared_rules and shared_rules.DAEMONHOST_BREED_NAMES or DAEMONHOST_BREED_NAMES
	_is_non_aggroed_daemonhost = shared_rules and shared_rules.is_non_aggroed_daemonhost or nil
	if _bot_targeting and _bot_targeting.PERCEPTION_SLOTS then
		TAG_SLOTS = _bot_targeting.PERCEPTION_SLOTS
	end
	_smart_tag_system_warned = false
	_tag_call_failed_warned = false
	_missing_los_method_warned = false
	_recent_command_target_until = setmetatable({}, { __mode = "k" })
end

local function _is_elite_special_monster(unit)
	if _bot_targeting then
		return _bot_targeting.is_elite_special_monster(unit)
	end
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local breed = unit_data_extension and unit_data_extension:breed()
	if not breed or not breed.tags then
		return false
	end
	return not not (breed.tags.elite or breed.tags.special or breed.tags.monster)
end

local function _target_name(target_unit)
	if _bot_targeting then
		return _bot_targeting.target_name(target_unit)
	end
	local unit_data_ext = target_unit and ScriptUnit.has_extension(target_unit, "unit_data_system")
	local breed = unit_data_ext and unit_data_ext:breed()
	return breed and breed.name or tostring(target_unit)
end

local function _has_live_companion(companion_ext)
	if not (companion_ext and companion_ext:should_have_companion()) then
		return false
	end

	local companion_units = companion_ext.companion_units and companion_ext:companion_units() or nil
	if not companion_units then
		return false
	end

	for i = 1, #companion_units do
		if Unit.alive(companion_units[i]) then
			return true
		end
	end

	return false
end

local function _skull_ability()
	if not _servo_skull_ability then
		_servo_skull_ability = require(SERVO_SKULL_ABILITY_PATH)
	end

	return _servo_skull_ability
end

-- Skitarii: the hacking skull must be alive and the bot must hold the 0.25 combat charge the
-- shooting validator demands (companion_servo_skull_ability.lua:520-543). Returns skull_unit or nil.
local function _servo_skull_tag_skull(unit, companion_ext)
	local skull_unit = companion_ext:spawned_unit_lookup(SKULL_RULE_HACK)
	if not (skull_unit and Unit.alive(skull_unit)) then
		return nil
	end

	local ability_extension = ScriptUnit.has_extension(unit, "ability_system")
	if
		not (
			ability_extension
			and ability_extension:has_enough_ability_charge_percentage("combat_ability", SKULL_TAG_MIN_COMBAT_CHARGE)
		)
	then
		return nil
	end

	return skull_unit
end

-- True when the bot has a live companion that takes its archetype's companion tag.
-- Further returns: the archetype name when a live companion is rejected by archetype, the
-- tag template to place, and (Skitarii) the hacking skull unit.
-- PlayerUnitDataExtension.archetype_name (player_unit_data_extension.lua:815-820).
local function _companion_command_state(unit)
	local companion_ext = ScriptUnit.has_extension(unit, "companion_spawner_system")
	if not _has_live_companion(companion_ext) then
		return false, nil
	end

	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local archetype_name = unit_data_extension and unit_data_extension:archetype_name()
	if archetype_name == SKULL_TAG_ARCHETYPE and _is_servo_skull_tag_enabled and _is_servo_skull_tag_enabled() then
		local skull_unit = _servo_skull_tag_skull(unit, companion_ext)
		if not skull_unit then
			return false, nil
		end

		return true, nil, SKULL_TAG_TEMPLATE, skull_unit
	end
	if archetype_name ~= TAG_ARCHETYPE then
		return false, archetype_name
	end

	return true, nil, TAG_TEMPLATE, nil
end

-- Ping system defers its normal ping to this module only for bots it commands.
function M.commands_companion(unit)
	return (_companion_command_state(unit))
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

local function _log_skip_once(unit, fixed_t, reason, target_unit)
	if not _debug_enabled() then
		return
	end

	local bot_slot = _bot_slot_for_unit and _bot_slot_for_unit(unit) or "unknown"
	local target_name = _target_name(target_unit)
	local skip_key = reason .. ":" .. target_name
	local throttle_key = skip_key .. ":" .. _unit_label(unit)

	if _last_skip_log_key_by_bot[unit] == skip_key then
		return
	end

	_last_skip_log_key_by_bot[unit] = skip_key
	_debug_log(
		"companion_tag_skip:" .. throttle_key,
		fixed_t,
		string.format("bot %s skipped companion tag for %s (reason: %s)", tostring(bot_slot), target_name, reason)
	)
end

local function _mark_recent_command_target(target_unit, fixed_t)
	if target_unit then
		_recent_command_target_until[target_unit] = fixed_t + MIN_TAG_HOLD_S
	end
end

function M.is_recent_command_target(target_unit, fixed_t)
	if not target_unit then
		return false
	end

	local hold_until_t = _recent_command_target_until[target_unit]
	return hold_until_t ~= nil and fixed_t <= hold_until_t
end

local function _has_line_of_sight_to_candidate(unit, target_unit)
	local target_perception_extension = ScriptUnit.has_extension(target_unit, "perception_system")
	if not target_perception_extension then
		return true
	end

	if target_perception_extension.has_line_of_sight then
		return target_perception_extension:has_line_of_sight(unit)
	end

	if not _missing_los_method_warned and _mod and _mod.warning then
		_missing_los_method_warned = true
		_mod:warning("BetterBots: perception_system missing has_line_of_sight method for companion tagging")
	end

	return true
end

-- Check if target already has a companion-command tag of this template from any bot.
-- Engine API: tag:template() returns a table with .name field.
local function _has_companion_tag(smart_tag_system, target_unit, template_name)
	local ids = smart_tag_system:unit_tag_ids(target_unit)
	for i = 1, ids and #ids or 0 do
		local tag = smart_tag_system:tag_by_id(ids[i])
		if tag and tag:template().name == template_name then
			return true
		end
	end
	return false
end

local function _command_companion(system, unit, target)
	local ids = system:unit_tag_ids(target)
	for i = 1, ids and #ids or 0 do
		if system:trigger_tag_interaction(ids[i], unit, target, true) then
			return
		end
	end
	system:set_contextual_unit_tag(unit, target, true)
end

-- Mirrors the flat facing test of _tagger_is_looking_at_target
-- (extension_systems/smart_tag/smart_tag_system.lua:62-104). The server's set_tag drops a
-- breed tag that fails it without raising (:270-272), and replace_tag cancels the existing
-- tag before calling set_tag (:284-288), so a failing tag would delete a human's tag and
-- leave nothing in its place. Missing data passes, as it does in the engine.
local function _tagger_faces_target(unit, target_unit)
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local first_person_component = unit_data_extension and unit_data_extension:read_component("first_person")
	if not first_person_component then
		return true
	end

	if Unit.get_data(target_unit, "smart_tag_target_type") ~= "breed" then
		return true
	end

	local to_target = Vector3.flat(Unit.world_position(target_unit, 1) - Unit.world_position(unit, 1))
	if Vector3.length(to_target) < VIEW_CHECK_MIN_DISTANCE then
		return true
	end

	local forward = Vector3.flat(Quaternion.forward(first_person_component.rotation))
	if Vector3.length(forward) < 0.001 then
		return true
	end

	return Vector3.dot(Vector3.normalize(forward), Vector3.normalize(to_target)) >= VIEW_CHECK_MIN_DOT
end

local function _slot_index_for_target(perception, target_unit)
	if not (perception and target_unit) then
		return nil
	end

	for i = 1, #TAG_SLOTS do
		if perception[TAG_SLOTS[i]] == target_unit then
			return i
		end
	end

	return nil
end

local function _current_tag_hold_state(unit, perception, smart_tag_system, template_name)
	local last_tagged = _last_tagged_target_by_bot[unit]
	if not (last_tagged and last_tagged.target and Unit.alive(last_tagged.target)) then
		return nil
	end

	if not _has_companion_tag(smart_tag_system, last_tagged.target, template_name) then
		return nil
	end

	local slot_index = _slot_index_for_target(perception, last_tagged.target)
	if not slot_index then
		return nil
	end

	return {
		target = last_tagged.target,
		tagged_t = last_tagged.tagged_t or 0,
		slot_index = slot_index,
	}
end

function M.update(unit, blackboard)
	if not _fixed_time then
		return
	end

	-- Guard: an Arbites bot with a live companion unit, or a Skitarii bot with a live hacking
	-- skull and enable_servo_skull_tag on. Other companion owners are skipped: the dog order
	-- would misfire for them.
	local commands_companion, rejected_archetype, template_name, skull_unit = _companion_command_state(unit)
	if not commands_companion then
		if rejected_archetype ~= nil and _debug_enabled() then
			_debug_log(
				"companion_tag:wrong_archetype:" .. _unit_label(unit),
				_fixed_time(),
				"companion tag skipped for archetype " .. tostring(rejected_archetype)
			)
		end
		return
	end

	local fixed_t = _fixed_time()

	-- Backoff after previous failure
	local last_failure_t = _last_tag_failure_t_by_bot[unit]
	if last_failure_t and fixed_t - last_failure_t < TAG_FAILURE_BACKOFF_S then
		return
	end

	local perception = blackboard and blackboard.perception
	if not perception then
		return
	end

	-- Get smart_tag_system
	local extension_manager = Managers and Managers.state and Managers.state.extension
	if not extension_manager then
		return
	end

	local ok, smart_tag_system = pcall(extension_manager.system, extension_manager, "smart_tag_system")
	if not ok or not smart_tag_system then
		if not _smart_tag_system_warned and _mod and _mod.warning then
			_smart_tag_system_warned = true
			_mod:warning("BetterBots: failed to get smart_tag_system for companion tagging")
		end
		return
	end

	local current_tag = _current_tag_hold_state(unit, perception, smart_tag_system, template_name)
	local hold_active = current_tag and fixed_t - current_tag.tagged_t < MIN_TAG_HOLD_S or false
	local held_target = current_tag and current_tag.target or nil
	local held_slot_index = current_tag and current_tag.slot_index or nil

	if hold_active and held_target then
		_mark_recent_command_target(held_target, fixed_t)
	end

	-- Find highest-priority taggable target not already companion-tagged
	local target_unit
	local reason
	local hold_reason

	for i = 1, #TAG_SLOTS do
		local slot_name = TAG_SLOTS[i]
		local candidate = perception[slot_name]
		if candidate and Unit.alive(candidate) and _is_elite_special_monster(candidate) then
			if _is_dormant_daemonhost(candidate) then
				_log_skip_once(unit, fixed_t, "dormant_daemonhost", candidate)
				goto continue
			end

			if not _has_line_of_sight_to_candidate(unit, candidate) then
				_log_skip_once(unit, fixed_t, "no_los", candidate)
				goto continue
			end

			if hold_active and held_target and candidate == held_target then
				hold_reason = slot_name
				break
			end

			if not _has_companion_tag(smart_tag_system, candidate, template_name) then
				if hold_active and held_slot_index and i >= held_slot_index then
					goto continue
				end

				target_unit = candidate
				reason = slot_name
				break
			end
		end

		::continue::
	end

	if hold_active and not target_unit then
		if _debug_enabled() then
			_debug_log(
				"companion_tag_hold:" .. _unit_label(unit),
				fixed_t,
				"holding existing companion tag on "
					.. _target_name(held_target)
					.. " (reason: "
					.. tostring(hold_reason)
					.. ")"
			)
		end
		return
	end

	if not target_unit then
		return
	end

	-- Don't re-tag if we already tagged this target and it's still alive
	local last_tagged = _last_tagged_target_by_bot[unit]
	if
		last_tagged
		and last_tagged.target == target_unit
		and _has_companion_tag(smart_tag_system, target_unit, template_name)
	then
		if _debug_enabled() then
			_debug_log(
				"companion_tag_hold:" .. _unit_label(unit),
				fixed_t,
				"holding existing companion tag on " .. _target_name(target_unit)
			)
		end
		return
	end

	-- The Skitarii tag stays up even when its start refuses the target
	-- (cryptic_double_tag_templates.lua:91-123), so check the engine validator first.
	local ability_extension = skull_unit and ScriptUnit.has_extension(unit, "ability_system")
	if
		skull_unit
		and not _skull_ability().validate_target_func_shooting_ability(target_unit, ability_extension, skull_unit)
	then
		_last_tag_failure_t_by_bot[unit] = fixed_t
		_log_skip_once(unit, fixed_t, "servo_skull_rejects", target_unit)
		return
	end

	if not _tagger_faces_target(unit, target_unit) then
		_last_tag_failure_t_by_bot[unit] = fixed_t
		if _debug_enabled() then
			_debug_log(
				"companion_tag_not_facing:" .. _unit_label(unit),
				fixed_t,
				"bot "
					.. tostring(_bot_slot_for_unit and _bot_slot_for_unit(unit) or "unknown")
					.. " deferred companion tag on "
					.. _target_name(target_unit)
					.. " (not facing target; engine would reject)"
			)
		end
		return
	end

	-- Match the HUD's double tap: try every ID until handled, then fall back
	-- to the target's contextual template if no interaction consumed it.
	local success, err = pcall(_command_companion, smart_tag_system, unit, target_unit)

	-- A clean return is not acceptance: set_tag can still drop the tag after the facing test
	-- (aim sweep, smart_tag_system.lua:37-60), and trigger_tag_interaction replies to or
	-- cancels the tag instead of replacing it when the tag has no tagger or no overriding
	-- template resolves (:341-377). The candidate had no companion tag before the call.
	local rejected = success and not _has_companion_tag(smart_tag_system, target_unit, template_name)

	if success and not rejected then
		_last_tagged_target_by_bot[unit] = {
			target = target_unit,
			tagged_t = fixed_t,
		}
		_mark_recent_command_target(target_unit, fixed_t)
		_last_tag_failure_t_by_bot[unit] = nil
		_last_skip_log_key_by_bot[unit] = nil
	else
		_last_tag_failure_t_by_bot[unit] = fixed_t
		if not success and not _tag_call_failed_warned and _mod and _mod.warning then
			_tag_call_failed_warned = true
			_mod:warning("BetterBots: companion tag call failed (" .. tostring(err) .. ")")
		end
	end

	if _debug_enabled() then
		local bot_slot = _bot_slot_for_unit and _bot_slot_for_unit(unit) or "unknown"
		local target_name = _target_name(target_unit)

		if success and not rejected and skull_unit then
			-- start_shooting_ability writes whistle.current_target and, with improved tagging,
			-- spends combat charge (companion_servo_skull_ability.lua:492-518).
			local skull_bb = BLACKBOARDS and BLACKBOARDS[skull_unit]
			local skull_target = skull_bb and skull_bb.whistle and skull_bb.whistle.current_target
			local talent_extension = ScriptUnit.has_extension(unit, "talent_system")
			local improved_tagging = talent_extension ~= nil
				and talent_extension:has_special_rule(SKULL_RULE_IMPROVED_TAGGING)
			_debug_log(
				"companion_tag:servo_skull:" .. _unit_label(unit),
				fixed_t,
				string.format(
					"bot %s servo-skull-tagged %s (reason: %s, skull_on_target=%s, improved_tagging=%s)",
					tostring(bot_slot),
					target_name,
					reason,
					tostring(skull_target == target_unit),
					tostring(improved_tagging)
				)
			)
		elseif success and not rejected then
			_debug_log(
				"companion_tag:" .. _unit_label(unit),
				fixed_t,
				string.format("bot %s companion-tagged %s (reason: %s)", tostring(bot_slot), target_name, reason)
			)
		elseif rejected then
			_debug_log(
				"companion_tag_rejected:" .. _unit_label(unit),
				fixed_t,
				string.format(
					"bot %s companion tag for %s rejected by engine (no tag created, reason: %s)",
					tostring(bot_slot),
					target_name,
					reason
				)
			)
		else
			_debug_log(
				"companion_tag_fail:" .. _unit_label(unit),
				fixed_t,
				string.format("bot %s companion tag fail for %s: %s", tostring(bot_slot), target_name, tostring(err))
			)
		end
	end
end

-- ping_system.lua runs the same facing gate before its own tags.
M.tagger_faces_target = _tagger_faces_target

return M

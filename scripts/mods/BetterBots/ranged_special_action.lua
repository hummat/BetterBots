-- Ranged weapon-special support for verified shotgun loaders, the Stakethrower bless, rippergun
-- bayonets, and Ogryn bashes.
-- Keeps policy separate from weapon_action.lua so queue rewriting stays a seam.

local _mod
local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time = function()
	return 0
end
local _bot_slot_for_unit
local _armored_type
local _super_armor_type
local _is_enabled
local _rippergun_bayonet_distance
local _ranged_bash_distance
local _is_extended_enabled
local _armor
local _shared_rules

local _armed_state_by_unit = setmetatable({}, { __mode = "k" })

local RIPPERGUN_BAYONET_MAX_DISTANCE = 3
local RANGED_BASH_MAX_DISTANCE = 3

local SUPPORTED_SHOTGUN_TEMPLATES = {
	shotgun_p1_m1 = true,
	shotgun_p1_m2 = true,
	shotgun_p1_m3 = true,
	shotgun_p4_m1 = true,
	shotgun_p4_m2 = true,
}

-- Faith cost of each ranged bless. crossbow_p1_m1 action_bless arms a blessed bolt
-- (`special_active`) that the next shot spends; its condition wants faith, a loaded clip and no
-- bolt already armed (crossbow_p1_m1.lua:33, :579-658; disable_special_on_shoot :228).
local SUPPORTED_BLESS_TEMPLATES = {
	crossbow_p1_m1 = 15,
}

local SUPPORTED_RIPPERGUN_TEMPLATES = {
	ogryn_rippergun_p1_m1 = true,
	ogryn_rippergun_p1_m2 = true,
	ogryn_rippergun_p1_m3 = true,
}

local SUPPORTED_RANGED_BASH_TEMPLATES = {
	autogun_p2_m1 = "special_action",
	autogun_p2_m2 = "special_action",
	autogun_p2_m3 = "special_action",
	bolter_p1_m1 = "special_action",
	bolter_p1_m2 = "special_action",
	boltpistol_p1_m1 = "special_action",
	boltpistol_p1_m2 = "special_action",
	dual_autopistols_p1_m1 = "weapon_special",
	flamer_p1_m1 = "special_action",
	laspistol_p1_m1 = "special_action_push",
	laspistol_p1_m3 = "special_action_push",
	ogryn_heavystubber_p1_m1 = "stab",
	ogryn_heavystubber_p1_m2 = "stab",
	ogryn_heavystubber_p1_m3 = "stab",
	ogryn_thumper_p1_m1 = "bash",
	stubrevolver_p1_m1 = "special_action_pistol_whip",
	stubrevolver_p1_m2 = "special_action_pistol_whip",
}

-- #33 extended ranged specials, gated by enable_extended_weapon_specials.
-- `input` starts the special from a shoot action (each validated live through
-- action_input_is_currently_valid before the rewrite). Hold specials start a
-- math.huge or long windup that only a follow-up input releases; vanilla keeps
-- trying to fire while it runs (the windup chains shoot after 0.275 s), and that
-- fire request becomes `followup`.
--   galvanic_rifle_p1_m1 action_bash sweep (galvanic_rifle_p1_m1.lua:547)
--   meltagun_p1_m1 action_push push (meltagun_p1_m1.lua:669)
--   ogryn_thumper_p1_m2/m3 action_bash sweep via `bash` (shoot chains bash at 0.1)
--   phosphor_pistol_p1_m1 action_pistol_whip sweep (phosphor_pistol_p1_m1.lua:501)
--   lasgun_p2_m1/m2 action_stab_start -> special_action_light 0.1 (lasgun_p2_m1.lua:848)
--   lasgun_p2_m3 action_slash_start -> special_action_heavy 0.25 (lasgun_p2_m3.lua:857)
--   autogun_p3_m1/m2/m3 action_bash_start -> special_action_light 0 (autogun_p3_m1.lua:510)
--   shotgun_p2_m1/m3 action_bash_start -> special_action_light 0 (shotgun_p2_m1.lua:638)
--   shotpistol_shield_p1_m1 action_bash_start -> special_action_light 0 (shotpistol_shield_p1_m1.lua:971)
--   arc_rifle_p1_m1 action_bash_start -> special_action_light 0.25 (arc_rifle_p1_m1.lua:617)
-- policy "priority": elites, specials, monsters, captains, bosses and armor.
-- policy "shove": any close target except monsters and bosses, which pushes do
-- not stagger (bt_bot_melee_action.lua:493-499 treats them as unpushable).
local function _hold_special(family, windup_action, followup)
	return {
		family = family,
		input = "special_action_hold",
		windup_action = windup_action,
		followup = followup,
		policy = "priority",
	}
end

local EXTENDED_RANGED_SPECIALS = {
	galvanic_rifle_p1_m1 = { family = "stock_bash", input = "special_action", policy = "priority" },
	meltagun_p1_m1 = { family = "shove", input = "special_action", policy = "shove" },
	ogryn_thumper_p1_m2 = { family = "stock_bash", input = "bash", policy = "priority" },
	ogryn_thumper_p1_m3 = { family = "stock_bash", input = "bash", policy = "priority" },
	phosphor_pistol_p1_m1 = { family = "pistol_whip", input = "special_action_pistol_whip", policy = "priority" },
	lasgun_p2_m1 = _hold_special("bayonet", "action_stab_start", "special_action_light"),
	lasgun_p2_m2 = _hold_special("bayonet", "action_stab_start", "special_action_light"),
	lasgun_p2_m3 = _hold_special("bayonet", "action_slash_start", "special_action_heavy"),
	autogun_p3_m1 = _hold_special("stock_bash", "action_bash_start", "special_action_light"),
	autogun_p3_m2 = _hold_special("stock_bash", "action_bash_start", "special_action_light"),
	autogun_p3_m3 = _hold_special("stock_bash", "action_bash_start", "special_action_light"),
	shotgun_p2_m1 = _hold_special("stock_bash", "action_bash_start", "special_action_light"),
	shotgun_p2_m3 = _hold_special("stock_bash", "action_bash_start", "special_action_light"),
	shotpistol_shield_p1_m1 = _hold_special("shield_bash", "action_bash_start", "special_action_light"),
	arc_rifle_p1_m1 = _hold_special("stock_bash", "action_bash_start", "special_action_light"),
}

local FIRE_ACTION_INPUTS = {
	shoot = true,
	shoot_braced = true,
	shoot_pressed = true,
	zoom_shoot = true,
}

local CLEAR_ACTION_INPUTS = {
	reload = true,
	wield = true,
	vent = true,
	zoom = true,
	zoom_release = true,
}

local M = {}

local function _armor_api()
	if _armor then
		return _armor
	end

	local global_armor = rawget(_G, "Armor")
	if global_armor then
		_armor = global_armor
		return _armor
	end

	local ok, armor = pcall(require, "scripts/utilities/attack/armor")
	if ok then
		_armor = armor
	elseif _mod and _mod.warning then
		_mod:warning("BetterBots: ranged_special_action failed to load scripts/utilities/attack/armor")
	end

	return _armor
end

local function _unit_data_extension(unit)
	return unit and ScriptUnit.has_extension(unit, "unit_data_system") or nil
end

local function _current_weapon_template_name(unit)
	local unit_data_extension = _unit_data_extension(unit)
	local weapon_action_component = unit_data_extension and unit_data_extension:read_component("weapon_action") or nil

	return weapon_action_component and weapon_action_component.template_name or nil
end

local function _current_wielded_slot_component(unit)
	local unit_data_extension = _unit_data_extension(unit)
	if not unit_data_extension then
		return nil
	end

	local inventory_component = unit_data_extension:read_component("inventory")
	local wielded_slot = inventory_component and inventory_component.wielded_slot or nil
	if not wielded_slot then
		return nil
	end

	return unit_data_extension:read_component(wielded_slot)
end

local function _current_target_enemy(unit)
	local blackboard = BLACKBOARDS and BLACKBOARDS[unit]
	local perception = blackboard and blackboard.perception

	return perception and perception.target_enemy or nil
end

local function _current_target_distance(unit)
	local blackboard = BLACKBOARDS and BLACKBOARDS[unit]
	local perception = blackboard and blackboard.perception
	local target_distance = perception and perception.target_enemy_distance or nil

	if type(target_distance) == "number" then
		return target_distance
	end

	return nil
end

local function _current_target_breed(unit)
	local target_unit = _current_target_enemy(unit)
	local target_unit_data_extension = target_unit and ScriptUnit.has_extension(target_unit, "unit_data_system")

	if not target_unit_data_extension or not target_unit_data_extension.breed then
		return nil
	end

	return target_unit_data_extension:breed()
end

local function _current_target_armor(unit, target_breed)
	local armor = _armor_api()
	local target_unit = _current_target_enemy(unit)

	if not armor or not target_unit or not target_breed then
		return nil
	end

	return armor.armor_type(target_unit, target_breed)
end

local function _is_armored_bucket(target_armor)
	return (_armored_type ~= nil and target_armor == _armored_type)
		or (_super_armor_type ~= nil and target_armor == _super_armor_type)
end

local function _should_arm_special(target_breed, target_armor)
	local tags = target_breed and target_breed.tags or nil

	if not target_breed then
		return false
	end

	if target_breed.is_boss then
		return true
	end

	if tags and (tags.monster or tags.captain or tags.special or tags.elite) then
		return true
	end

	return _is_armored_bucket(target_armor)
end

local function _should_use_rippergun_bayonet(target_breed, target_armor, target_distance)
	local max_distance = _rippergun_bayonet_distance and _rippergun_bayonet_distance() or RIPPERGUN_BAYONET_MAX_DISTANCE
	if type(max_distance) ~= "number" or max_distance <= 0 then
		return false
	end

	if type(target_distance) ~= "number" or target_distance > max_distance then
		return false
	end

	return _should_arm_special(target_breed, target_armor)
end

local function _should_use_ranged_bash(target_breed, target_armor, target_distance)
	local max_distance = _ranged_bash_distance and _ranged_bash_distance() or RANGED_BASH_MAX_DISTANCE
	if type(max_distance) ~= "number" or max_distance <= 0 then
		return false
	end

	if type(target_distance) ~= "number" or target_distance > max_distance then
		return false
	end

	return _should_arm_special(target_breed, target_armor)
end

local function _bot_slot(unit)
	return _bot_slot_for_unit and _bot_slot_for_unit(unit) or "?"
end

local function _is_shove_target(target_breed)
	if not target_breed or target_breed.is_boss then
		return false
	end

	local tags = target_breed.tags
	return not (tags and tags.monster)
end

local function _should_use_extended_special(spec, target_breed, target_armor, target_distance)
	local max_distance = _ranged_bash_distance and _ranged_bash_distance() or RANGED_BASH_MAX_DISTANCE
	if type(max_distance) ~= "number" or max_distance <= 0 then
		return false
	end

	if type(target_distance) ~= "number" or target_distance > max_distance then
		return false
	end

	if spec.policy == "shove" then
		return _is_shove_target(target_breed)
	end

	return _should_arm_special(target_breed, target_armor)
end

local function _current_weapon_action_name(unit)
	local unit_data_extension = _unit_data_extension(unit)
	local weapon_action_component = unit_data_extension and unit_data_extension:read_component("weapon_action") or nil

	return weapon_action_component and weapon_action_component.current_action_name or nil
end

local function _input_is_valid(unit, action_input)
	local weapon_extension = ScriptUnit.has_extension(unit, "weapon_system")

	return weapon_extension ~= nil
		and weapon_extension:action_input_is_currently_valid("weapon_action", action_input, nil, _fixed_time())
end

local function _rewrite_extended_special(unit, template_name)
	local spec = EXTENDED_RANGED_SPECIALS[template_name]
	if not spec or not (_is_extended_enabled and _is_extended_enabled()) then
		return nil
	end

	if spec.windup_action and _current_weapon_action_name(unit) == spec.windup_action then
		return _input_is_valid(unit, spec.followup) and spec.followup or nil
	end

	local target_breed = _current_target_breed(unit)
	local target_armor = _current_target_armor(unit, target_breed)
	local target_distance = _current_target_distance(unit)
	if not _should_use_extended_special(spec, target_breed, target_armor, target_distance) then
		return nil
	end

	return _input_is_valid(unit, spec.input) and spec.input or nil
end

local function _log_extended_special(unit, template_name, spec, stage, fire_input)
	if not (_debug_enabled and _debug_enabled()) then
		return
	end

	local target_breed = _current_target_breed(unit)
	local label = _unit_label(unit)
	_debug_log(
		"ranged_special:" .. spec.family .. ":" .. stage .. ":" .. label,
		_fixed_time(),
		"ranged special "
			.. stage
			.. " (family="
			.. spec.family
			.. ", weapon="
			.. tostring(template_name)
			.. ", target="
			.. tostring(target_breed and target_breed.name or "unknown")
			.. ", bot="
			.. tostring(_bot_slot(unit))
			.. ", fire_input="
			.. tostring(fire_input)
			.. ")"
	)
end

local function _log_arm(unit, template_name, target_breed_name, fire_input)
	if not (_debug_enabled and _debug_enabled()) then
		return
	end

	_debug_log(
		"shotgun_special_arm:" .. _unit_label(unit) .. ":" .. tostring(template_name),
		_fixed_time(),
		"armed shotgun special for "
			.. tostring(template_name)
			.. " target="
			.. tostring(target_breed_name)
			.. " (bot="
			.. tostring(_bot_slot(unit))
			.. ", fire_input="
			.. tostring(fire_input)
			.. ")"
	)
end

local function _log_spend(unit, template_name, target_breed_name, fire_input)
	if not (_debug_enabled and _debug_enabled()) then
		return
	end

	_debug_log(
		"shotgun_special_spend:" .. _unit_label(unit) .. ":" .. tostring(template_name),
		_fixed_time(),
		"spent shotgun special for "
			.. tostring(template_name)
			.. " target="
			.. tostring(target_breed_name)
			.. " (bot="
			.. tostring(_bot_slot(unit))
			.. ", fire_input="
			.. tostring(fire_input)
			.. ")"
	)
end

local function _log_bless(unit, template_name, target_breed_name, fire_input)
	if not (_debug_enabled and _debug_enabled()) then
		return
	end

	local _, faith, reserve, consumption = _shared_rules.faith_after_cost_keeps_reserve(
		ScriptUnit.has_extension(unit, "ability_system"),
		SUPPORTED_BLESS_TEMPLATES[template_name]
	)

	_debug_log(
		"ranged_bless:" .. _unit_label(unit) .. ":" .. tostring(template_name),
		_fixed_time(),
		string.format(
			"queued bless for %s target=%s (bot=%s, fire_input=%s, faith=%.0f, cost=%.0f, reserve=%.0f)",
			tostring(template_name),
			tostring(target_breed_name),
			tostring(_bot_slot(unit)),
			tostring(fire_input),
			faith,
			consumption,
			reserve
		)
	)
end

local function _log_bayonet(unit, template_name, target_breed_name, fire_input)
	if not (_debug_enabled and _debug_enabled()) then
		return
	end

	_debug_log(
		"rippergun_bayonet:" .. _unit_label(unit) .. ":" .. tostring(template_name),
		_fixed_time(),
		"queued rippergun bayonet for "
			.. tostring(template_name)
			.. " target="
			.. tostring(target_breed_name)
			.. " (bot="
			.. tostring(_bot_slot(unit))
			.. ", fire_input="
			.. tostring(fire_input)
			.. ")"
	)
end

local function _log_ranged_bash(unit, template_name, target_breed_name, fire_input)
	if not (_debug_enabled and _debug_enabled()) then
		return
	end

	_debug_log(
		"ranged_bash:" .. _unit_label(unit) .. ":" .. tostring(template_name),
		_fixed_time(),
		"queued ranged bash for "
			.. tostring(template_name)
			.. " target="
			.. tostring(target_breed_name)
			.. " (bot="
			.. tostring(_bot_slot(unit))
			.. ", fire_input="
			.. tostring(fire_input)
			.. ")"
	)
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time or function()
		return 0
	end
	_bot_slot_for_unit = deps.bot_slot_for_unit
	_armored_type = deps.ARMOR_TYPE_ARMORED
	_super_armor_type = deps.ARMOR_TYPE_SUPER_ARMOR
	_is_enabled = deps.is_enabled
	_rippergun_bayonet_distance = deps.rippergun_bayonet_distance
	_ranged_bash_distance = deps.ranged_bash_distance
	_is_extended_enabled = deps.is_extended_specials_enabled
	_shared_rules = deps.shared_rules
	_armor = nil
	_armed_state_by_unit = setmetatable({}, { __mode = "k" })
end

function M.rewrite_weapon_action_input(unit, action_input, raw_input)
	if (_is_enabled and not _is_enabled()) or not FIRE_ACTION_INPUTS[action_input] then
		return action_input, raw_input
	end

	local template_name = _current_weapon_template_name(unit)
	if SUPPORTED_SHOTGUN_TEMPLATES[template_name] then
		local existing_state = _armed_state_by_unit[unit]
		if existing_state and existing_state.template_name == template_name then
			return action_input, raw_input
		end

		local inventory_slot_component = _current_wielded_slot_component(unit)
		if inventory_slot_component and inventory_slot_component.special_active then
			return action_input, raw_input
		end

		local target_breed = _current_target_breed(unit)
		local target_armor = _current_target_armor(unit, target_breed)
		if not _should_arm_special(target_breed, target_armor) then
			return action_input, raw_input
		end

		return "special_action", raw_input
	end

	local bless_cost = SUPPORTED_BLESS_TEMPLATES[template_name]
	if bless_cost then
		local existing_state = _armed_state_by_unit[unit]
		if existing_state and existing_state.template_name == template_name then
			return action_input, raw_input
		end

		local inventory_slot_component = _current_wielded_slot_component(unit)
		if not inventory_slot_component or inventory_slot_component.special_active then
			return action_input, raw_input
		end

		local target_breed = _current_target_breed(unit)
		local target_armor = _current_target_armor(unit, target_breed)
		if not _should_arm_special(target_breed, target_armor) then
			return action_input, raw_input
		end

		-- The engine condition covers the clip, the armed bolt and the bare cost. Aimed shots can
		-- bless too: action_zoom has no special_action chain (crossbow_p1_m1.lua:496-505), but the
		-- bot queues an aimed shot only once its hip input is valid (bt_bot_shoot_action.lua:605-610),
		-- which is after action_zoom or action_shoot_zoomed ends, and with no running action the bless
		-- starts through the start-action path (action_handler.lua:1135-1140).
		local weapon_extension = ScriptUnit.has_extension(unit, "weapon_system")
		if
			not weapon_extension:action_input_is_currently_valid("weapon_action", "special_action", nil, _fixed_time())
		then
			return action_input, raw_input
		end

		if
			not _shared_rules.faith_after_cost_keeps_reserve(
				ScriptUnit.has_extension(unit, "ability_system"),
				bless_cost
			)
		then
			return action_input, raw_input
		end

		return "special_action", raw_input
	end

	if SUPPORTED_RIPPERGUN_TEMPLATES[template_name] then
		local target_breed = _current_target_breed(unit)
		local target_armor = _current_target_armor(unit, target_breed)
		local target_distance = _current_target_distance(unit)
		if _should_use_rippergun_bayonet(target_breed, target_armor, target_distance) then
			return "stab", raw_input
		end
	end

	local ranged_bash_input = SUPPORTED_RANGED_BASH_TEMPLATES[template_name]
	if ranged_bash_input then
		local target_breed = _current_target_breed(unit)
		local target_armor = _current_target_armor(unit, target_breed)
		local target_distance = _current_target_distance(unit)
		if _should_use_ranged_bash(target_breed, target_armor, target_distance) then
			return ranged_bash_input, raw_input
		end
	end

	local extended_input = _rewrite_extended_special(unit, template_name)
	if extended_input then
		return extended_input, raw_input
	end

	return action_input, raw_input
end

function M.observe_queued_weapon_action(unit, action_input, original_action_input)
	if (_is_enabled and not _is_enabled()) or not unit then
		return
	end

	local template_name = _current_weapon_template_name(unit)
	local active_state = _armed_state_by_unit[unit]

	if active_state and active_state.template_name ~= template_name then
		_armed_state_by_unit[unit] = nil
		active_state = nil
	end

	local is_shotgun = SUPPORTED_SHOTGUN_TEMPLATES[template_name]
	if is_shotgun or SUPPORTED_BLESS_TEMPLATES[template_name] then
		if action_input == "special_action" and FIRE_ACTION_INPUTS[original_action_input] then
			local target_breed = _current_target_breed(unit)
			local target_breed_name = target_breed and target_breed.name or "unknown"

			_armed_state_by_unit[unit] = {
				template_name = template_name,
				target_breed_name = target_breed_name,
				fire_input = original_action_input,
			}
			if is_shotgun then
				_log_arm(unit, template_name, target_breed_name, original_action_input)
			else
				_log_bless(unit, template_name, target_breed_name, original_action_input)
			end
			return
		end

		if active_state and FIRE_ACTION_INPUTS[action_input] then
			_armed_state_by_unit[unit] = nil
			if is_shotgun then
				local target_breed = _current_target_breed(unit)
				local target_breed_name = target_breed and target_breed.name
					or active_state.target_breed_name
					or "unknown"

				_log_spend(unit, template_name, target_breed_name, action_input)
			end
			return
		end

		if CLEAR_ACTION_INPUTS[action_input] then
			_armed_state_by_unit[unit] = nil
		end
		return
	end

	if
		SUPPORTED_RIPPERGUN_TEMPLATES[template_name]
		and action_input == "stab"
		and FIRE_ACTION_INPUTS[original_action_input]
	then
		local target_breed = _current_target_breed(unit)
		local target_breed_name = target_breed and target_breed.name or "unknown"

		_log_bayonet(unit, template_name, target_breed_name, original_action_input)
		return
	end

	local ranged_bash_input = SUPPORTED_RANGED_BASH_TEMPLATES[template_name]
	if ranged_bash_input and action_input == ranged_bash_input and FIRE_ACTION_INPUTS[original_action_input] then
		local target_breed = _current_target_breed(unit)
		local target_breed_name = target_breed and target_breed.name or "unknown"

		_log_ranged_bash(unit, template_name, target_breed_name, original_action_input)
		return
	end

	local spec = EXTENDED_RANGED_SPECIALS[template_name]
	if spec and FIRE_ACTION_INPUTS[original_action_input] then
		if action_input == spec.input then
			_log_extended_special(
				unit,
				template_name,
				spec,
				spec.followup and "windup" or "queued",
				original_action_input
			)
		elseif spec.followup and action_input == spec.followup then
			_log_extended_special(unit, template_name, spec, "released", original_action_input)
		end
	end
end

return M

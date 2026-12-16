-- Central combat ability identity resolver.
-- Keep engine template identity separate from equipped/semantic ability identity.
local M = {}

-- Optional deps for unknown-template diagnostics (C3). Wired via M.init({...}).
-- The resolver stays functional without init; warnings simply no-op.
local _mod
local _debug_log
local _debug_enabled
local _unknown_template_warned = {}
local _unresolved_veteran_warned = false

function M.init(deps)
	deps = deps or {}
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	-- Reset dedup caches on (re)init so hot-reload restores first-occurrence visibility.
	_unknown_template_warned = {}
	_unresolved_veteran_warned = false
end

local VETERAN_CLASS_TAG_TO_SEMANTIC_KEY = {
	base = "veteran_combat_ability_stance",
	ranger = "veteran_combat_ability_stance",
	squad_leader = "veteran_combat_ability_shout",
}

-- Keyed by semantic key: the ability template name, or the veteran split key.
local CATEGORY_SETTING_BY_SEMANTIC_KEY = {
	veteran_combat_ability_stance = "enable_stances",
	veteran_combat_ability_shout = "enable_shouts",
	psyker_overcharge_stance = "enable_stances",
	ogryn_gunlugger_stance = "enable_stances",
	adamant_stance = "enable_stances",
	broker_focus = "enable_stances",
	broker_punk_rage = "enable_stances",
	cryptic_precision_stance = "enable_stances",
	zealot_dash = "enable_charges",
	ogryn_charge = "enable_charges",
	adamant_charge = "enable_charges",
	psyker_shout = "enable_shouts",
	ogryn_taunt_shout = "enable_shouts",
	adamant_shout = "enable_shouts",
	cryptic_discharge_base = "enable_shouts",
	cryptic_discharge = "enable_shouts",
	veteran_stealth_combat_ability = "enable_stealth",
	zealot_invisibility = "enable_stealth",
}

local REVIVE_DEFENSIVE_BY_SEMANTIC_KEY = {
	ogryn_taunt_shout = true,
	psyker_shout = true,
	adamant_shout = true,
	adamant_stance = true,
	zealot_invisibility = true,
	veteran_stealth_combat_ability = true,
	veteran_combat_ability_shout = true,
	cryptic_discharge_base = true,
	cryptic_discharge = true,
}

-- Keyed by semantic key: the ability template name, or the veteran split key.
local TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY = {
	ogryn_taunt_shout = "taunt",
	adamant_shout = "taunt",
	psyker_shout = "aoe_shout",
	veteran_combat_ability_shout = "aoe_shout",
	cryptic_discharge_base = "aoe_shout",
	cryptic_discharge = "aoe_shout",
	zealot_dash = "dash",
	ogryn_charge = "dash",
	adamant_charge = "dash",
}

-- Templates gated outside the category map: Chordclaw has an ability template but runs
-- through the item fallback under its own enable_chordclaw toggle (settings.lua).
local ITEM_DRIVEN_TEMPLATES = {
	cryptic_chordclaw = true,
	-- Sisters syringe: its template action spends nothing (dauntless_syringe_ability.lua:51-62);
	-- the item's action_use_syringe does (dauntless_syringe.lua:790-866). #123.
	dauntless_syringe_ability = true,
}

local function _combat_ability(ability_extension)
	local equipped = ability_extension and ability_extension._equipped_abilities
	return equipped and equipped.combat_ability or nil
end

local function _veteran_class_tag_from_ability_name(ability_name)
	if not ability_name then
		return nil
	end

	if string.find(ability_name, "shout", 1, true) then
		return "squad_leader"
	end
	if string.find(ability_name, "stance", 1, true) then
		return "ranger"
	end

	return nil
end

local function _resolve_veteran_semantic_key(ability_name, class_tag)
	local name_class_tag = _veteran_class_tag_from_ability_name(ability_name)
	local normalized_class_tag = name_class_tag or class_tag
	local source = "unknown"
	if normalized_class_tag then
		source = (class_tag and class_tag == normalized_class_tag) and "class_tag" or "ability_name"
	end
	return VETERAN_CLASS_TAG_TO_SEMANTIC_KEY[normalized_class_tag], normalized_class_tag, source
end

local function _is_known_template(template_name)
	if not template_name then
		return true
	end
	-- Engine sentinel: action_handler initializes `template_name = "none"`
	-- to mean "no active ability template" (see action_handler.lua and
	-- ability_template.lua in the decompiled source). Treat it as a known
	-- no-ability state so resolve() doesn't warn for an expected value.
	if template_name == "none" then
		return true
	end
	if template_name == "veteran_combat_ability" then
		return true
	end
	if CATEGORY_SETTING_BY_SEMANTIC_KEY[template_name] then
		return true
	end
	if TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY[template_name] then
		return true
	end
	if REVIVE_DEFENSIVE_BY_SEMANTIC_KEY[template_name] then
		return true
	end
	if ITEM_DRIVEN_TEMPLATES[template_name] then
		return true
	end
	return false
end

local function _warn_unknown_template(template_name)
	if not template_name then
		return
	end
	if _unknown_template_warned[template_name] then
		return
	end

	if _debug_log and _debug_enabled and _debug_enabled() then
		_unknown_template_warned[template_name] = true
		_debug_log(
			"unknown_combat_template:" .. template_name,
			0,
			"combat_ability_identity: unknown template_name '"
				.. template_name
				.. "' — returning passthrough identity (category_setting_id/team_cooldown_category"
				.. "/is_revive_defensive will be nil/false)",
			0,
			"info"
		)
	end
end

local function _warn_unresolved_veteran(class_tag, ability_name)
	if _unresolved_veteran_warned then
		return
	end
	_unresolved_veteran_warned = true

	local message = "BetterBots: veteran combat ability could not be resolved to shout/stance (class_tag="
		.. tostring(class_tag)
		.. ", ability_name="
		.. tostring(ability_name)
		.. "). Defaulting to stance gating."

	if _mod and _mod.warning then
		_mod:warning(message)
	elseif _debug_log then
		_debug_log("unresolved_veteran_combat_ability", 0, message, 0, "info")
	end
end

function M.resolve(_unit, ability_extension, ability_component)
	local template_name = ability_component and ability_component.template_name or nil
	local combat_ability = _combat_ability(ability_extension)
	local ability_name = combat_ability and combat_ability.name or nil
	local tweak_data = combat_ability and combat_ability.ability_template_tweak_data
	local class_tag = tweak_data and tweak_data.class_tag or nil
	local class_tag_source = class_tag and "class_tag" or nil
	local semantic_key = template_name

	if template_name == "veteran_combat_ability" then
		semantic_key, class_tag, class_tag_source = _resolve_veteran_semantic_key(ability_name, class_tag)
	elseif not _is_known_template(template_name) then
		_warn_unknown_template(template_name)
	end

	if not semantic_key then
		semantic_key = template_name or ability_name
	end

	local unresolved = false
	if template_name == "veteran_combat_ability" and (class_tag_source == nil or class_tag_source == "unknown") then
		unresolved = true
		_warn_unresolved_veteran(class_tag, ability_name)
	end

	return {
		template_name = template_name,
		ability_name = ability_name,
		semantic_key = semantic_key,
		class_tag = class_tag,
		class_tag_source = class_tag_source or "unknown",
		unresolved = unresolved,
	}
end

function M.effective_name(identity)
	if not identity then
		return "unknown"
	end

	return identity.semantic_key or identity.ability_name or identity.template_name or "unknown"
end

function M.category_setting_id(identity)
	if
		identity
		and identity.template_name == "veteran_combat_ability"
		and not CATEGORY_SETTING_BY_SEMANTIC_KEY[identity.semantic_key]
	then
		return "enable_stances"
	end

	return identity and CATEGORY_SETTING_BY_SEMANTIC_KEY[identity.semantic_key] or nil
end

function M.is_revive_defensive(identity)
	return identity and REVIVE_DEFENSIVE_BY_SEMANTIC_KEY[identity.semantic_key] == true or false
end

function M.team_cooldown_category(identity_or_key)
	local semantic_key = type(identity_or_key) == "table" and identity_or_key.semantic_key or identity_or_key
	return TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY[semantic_key]
end

-- Template-bearing combat abilities whose charge is spent only by their item's weapon
-- actions, so ability_queue routes them to the item fallback instead of the template path.
function M.is_item_driven_template(template_name)
	return ITEM_DRIVEN_TEMPLATES[template_name] == true
end

return M

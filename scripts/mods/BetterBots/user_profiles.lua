-- user_profiles.lua — user-authored bot profiles (#84).
-- Reads betterbots_profiles.json from %APPDATA%/Fatshark/Darktide/ (./dump/ when APPDATA is
-- unavailable, as skill_history.lua does), checks every profile against its archetype, the
-- archetype's talent trees and the weapon template registry, and turns each valid one into a
-- template shaped like a bot_profile_templates.lua entry. bot_profiles.lua resolves these the
-- same way as the built-in ones; BetterBots_data.lua lists them in the bot slot dropdowns
-- under the value "user_<id>". Invalid profiles are skipped with a warning; /bb_profiles
-- lists the loaded profiles and every error.
--
-- File format (version 1):
-- {
--   "version": 1,
--   "profiles": [ {
--     "id": "squad_leader",                 -- letters, digits, underscores
--     "name": "Squad Leader",               -- optional, shown in the dropdown
--     "class": "veteran",                   -- archetype or class name (arbites, hive_scum, ...)
--     "base": "veteran",                    -- optional built-in template for looks, voice, gestalts
--     "gender": "male", "voice": "...",     -- optional, default from the base
--     "weapons": {
--       "melee": { "id": "content/items/weapons/player/melee/...",
--                  "blessings": [ "content/items/traits/..." ], "perks": [ "content/items/perks/..." ] },
--       "ranged": "content/items/weapons/player/ranged/..."
--     },
--     "talents": [ "talent_name", ... ],    -- or { "talent_name": tier }
--     "talent_slots": { "talent_name": "slot_grenade_ability" },  -- Sisters ability choices
--     "curios": [ { "id": "content/items/gadgets/...", "traits": [...], "perks": [...] } ],
--     "cosmetics": { "slot_gear_head": "content/items/characters/..." }
--   } ]
-- }
-- Blessing, perk and trait entries are an item id or { "id": ..., "rarity": 1-4 } (default 4,
-- as every built-in template). Omitted curios keep the base template's; [] means none.
local M = {}

local PROFILES_FILE = "betterbots_profiles.json"
local DUMP_DIR = "./dump/"
local FILE_VERSION = 1
local KEY_PREFIX = "user_"
local MAX_ID_LENGTH = 40
local MAX_NAME_LENGTH = 60
-- Built-in templates give every blessing and perk rarity 4 (bot_profile_templates.lua _trait_override).
local DEFAULT_RARITY = 4
local MAX_RARITY = 4
-- slot_attachment_1..3, the slots bot_profiles.lua fills from `curios`.
local MAX_CURIOS = 3

local ARCHETYPES_PATH = "scripts/settings/archetype/archetypes"
local WEAPON_TEMPLATES_PATH = "scripts/settings/equipment/weapon_templates/weapon_templates"
-- Loadout slot names. The package synchronizer keeps an entry only for these
-- (player_package_aliases.lua:30-40) and errors on an item in any other slot
-- (package_synchronizer_client.lua:161-162, 199, 239).
local ITEM_SLOTS_PATH = "scripts/settings/item/item_slot_settings"
-- Archetype fields naming the main and the specialization (Hive Scum Stimm Lab) talent tree.
local LAYOUT_PATH_FIELDS = { "talent_layout_file_path", "specialization_talent_layout_file_path" }

-- Archetype names (settings/archetype/archetype_settings.lua:3-12) and the class names
-- players know them by.
local CLASS_ARCHETYPES = {
	veteran = "veteran",
	zealot = "zealot",
	psyker = "psyker",
	ogryn = "ogryn",
	adamant = "adamant",
	arbites = "adamant",
	broker = "broker",
	hive_scum = "broker",
	cryptic = "cryptic",
	skitarii = "cryptic",
	dauntless = "dauntless",
	sister_novitiate = "dauntless",
	sisters = "dauntless",
}

local WEAPON_SLOTS = {
	{ field = "melee", slot = "slot_primary", prefix = "content/items/weapons/player/melee/" },
	{ field = "ranged", slot = "slot_secondary", prefix = "content/items/weapons/player/ranged/" },
}
-- Loadout slots the weapons and curios fields own; cosmetics cannot set them.
local RESERVED_COSMETIC_SLOTS = {
	slot_primary = true,
	slot_secondary = true,
	slot_attachment_1 = true,
	slot_attachment_2 = true,
	slot_attachment_3 = true,
}
local ABILITY_SLOTS = { slot_combat_ability = true, slot_grenade_ability = true }

local PROFILE_FIELDS = {
	id = true,
	name = true,
	class = true,
	base = true,
	gender = true,
	voice = true,
	weapons = true,
	talents = true,
	talent_slots = true,
	curios = true,
	cosmetics = true,
	source = true,
	notes = true,
}
local WEAPON_FIELDS = { id = true, name = true, blessings = true, perks = true }
local CURIO_FIELDS = { id = true, name = true, traits = true, perks = true }

local _mod
local _debug_log
local _debug_enabled
local _io
local _os
local _json_decode
local _require
local _profile_templates

local _dir
local _state
-- Item catalog problems found when a bot spawns, keyed by profile key, for /bb_profiles.
local _runtime_errors = {}

local function _sorted_keys(map)
	local keys = {}
	for key in pairs(map) do
		keys[#keys + 1] = key
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return keys
end

local function _copy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in pairs(value) do
		copy[key] = _copy(inner)
	end
	return copy
end

local function _starts_with(text, prefix)
	return type(text) == "string" and text:sub(1, #prefix) == prefix and #text > #prefix
end

-- JSON arrays decode to sequences, objects to string keys.
local function _is_list(value)
	return type(value) == "table" and (next(value) == nil or value[1] ~= nil)
end

local function _try_require(path)
	local ok, module = pcall(_require, path)
	if ok and type(module) == "table" then
		return module
	end
	return nil
end

local function _storage_dir()
	if _dir then
		return _dir
	end

	local appdata = _os and _os.getenv and _os.getenv("APPDATA")
	if appdata and appdata ~= "" then
		_dir = appdata:gsub("[/\\]+$", "") .. "/Fatshark/Darktide/"
	else
		_dir = DUMP_DIR
	end

	return _dir
end

function M.file_path()
	return _storage_dir() .. PROFILES_FILE
end

local function _check_fields(value, allowed, label, errors)
	for _, key in ipairs(_sorted_keys(value)) do
		if not allowed[key] then
			errors[#errors + 1] = label .. 'unknown field "' .. tostring(key) .. '"'
		end
	end
end

-- Array of item ids or { id, rarity } objects -> override entries as built-in templates hold them.
local function _parse_overrides(list, label, prefix, errors)
	local entries = {}
	if list == nil then
		return entries
	end
	if not _is_list(list) then
		errors[#errors + 1] = label .. " must be a list of item ids"
		return entries
	end

	for index, entry in ipairs(list) do
		local id, rarity = entry, DEFAULT_RARITY
		if type(entry) == "table" then
			id = entry.id
			rarity = entry.rarity == nil and DEFAULT_RARITY or entry.rarity
		end
		local entry_label = label .. "[" .. index .. "]"
		if not _starts_with(id, prefix) then
			errors[#errors + 1] = entry_label .. " must be an item id starting with " .. prefix
		elseif type(rarity) ~= "number" or rarity < 1 or rarity > MAX_RARITY or rarity % 1 ~= 0 then
			errors[#errors + 1] = entry_label .. " rarity must be a whole number from 1 to " .. MAX_RARITY
		else
			entries[#entries + 1] = { id = id, rarity = rarity, value = 1 }
		end
	end

	return entries
end

local function _parse_weapon(raw, spec, engine, errors)
	local label = "weapons." .. spec.field
	local weapon = type(raw) == "string" and { id = raw } or raw
	if type(weapon) ~= "table" then
		errors[#errors + 1] = label .. " is required (an item id or { id, blessings, perks })"
		return nil
	end
	_check_fields(weapon, WEAPON_FIELDS, label .. ": ", errors)

	local id = weapon.id
	if not _starts_with(id, spec.prefix) then
		errors[#errors + 1] = label .. ".id must be an item id starting with " .. spec.prefix
		return nil
	end
	-- A weapon item id ends in its template name (bot_profiles.lua reads base_stats the same way).
	local template_name = id:match("([^/]+)$")
	if not template_name then
		errors[#errors + 1] = label .. ".id must end in a weapon name"
		return nil
	end
	if engine.weapon_templates and not engine.weapon_templates[template_name] then
		errors[#errors + 1] = label .. ': "' .. template_name .. '" is not a weapon template'
	end

	return {
		id = id,
		overrides = {
			traits = _parse_overrides(weapon.blessings, label .. ".blessings", "content/items/traits/", errors),
			perks = _parse_overrides(weapon.perks, label .. ".perks", "content/items/perks/", errors),
		},
	}
end

local function _parse_curios(raw, errors)
	if not _is_list(raw) then
		errors[#errors + 1] = "curios must be a list"
		return nil
	end
	if #raw > MAX_CURIOS then
		errors[#errors + 1] = "curios has " .. #raw .. " entries, bots carry " .. MAX_CURIOS
	end

	local curios = {}
	for index = 1, math.min(#raw, MAX_CURIOS) do
		local curio = raw[index]
		local label = "curios[" .. index .. "]"
		if type(curio) ~= "table" then
			errors[#errors + 1] = label .. " must be an object with an id"
		else
			_check_fields(curio, CURIO_FIELDS, label .. ": ", errors)
			if not _starts_with(curio.id, "content/items/gadgets/") then
				errors[#errors + 1] = label .. ".id must be an item id starting with content/items/gadgets/"
			else
				curios[#curios + 1] = {
					name = type(curio.name) == "string" and curio.name or curio.id,
					master_item_id = curio.id,
					traits = _parse_overrides(curio.traits, label .. ".traits", "content/items/traits/", errors),
					perks = _parse_overrides(curio.perks, label .. ".perks", "content/items/perks/", errors),
				}
			end
		end
	end

	return curios
end

local function _parse_cosmetics(raw, item_slots, errors)
	if raw == nil then
		return {}
	end
	if type(raw) ~= "table" then
		errors[#errors + 1] = "cosmetics must be an object of slot name to item id"
		return {}
	end

	local cosmetics = {}
	for _, slot_name in ipairs(_sorted_keys(raw)) do
		local item_id = raw[slot_name]
		if
			type(slot_name) ~= "string"
			or not _starts_with(slot_name, "slot_")
			or (item_slots and not item_slots[slot_name])
		then
			errors[#errors + 1] = 'cosmetics: "' .. tostring(slot_name) .. '" is not a loadout slot name'
		elseif RESERVED_COSMETIC_SLOTS[slot_name] then
			errors[#errors + 1] = "cosmetics." .. slot_name .. " belongs to weapons or curios"
		elseif not _starts_with(item_id, "content/items/") then
			errors[#errors + 1] = "cosmetics." .. slot_name .. " must be an item id starting with content/items/"
		else
			cosmetics[slot_name] = item_id
		end
	end

	return cosmetics
end

-- Talent names map to tier 1; an object form gives explicit tiers.
local function _parse_talents(raw, errors)
	if type(raw) ~= "table" or next(raw) == nil then
		errors[#errors + 1] = "talents must be a non-empty list of talent names"
		return nil
	end

	local talents = {}
	if raw[1] ~= nil then
		for index, name in ipairs(raw) do
			if type(name) ~= "string" or name == "" then
				errors[#errors + 1] = "talents[" .. index .. "] must be a talent name"
			elseif talents[name] then
				errors[#errors + 1] = 'talent "' .. name .. '" is listed twice'
			else
				talents[name] = 1
			end
		end
	else
		for _, name in ipairs(_sorted_keys(raw)) do
			local tier = raw[name]
			if type(tier) ~= "number" or tier < 1 or tier % 1 ~= 0 then
				errors[#errors + 1] = 'talent "' .. tostring(name) .. '" tier must be a whole number of at least 1'
			else
				talents[name] = tier
			end
		end
	end

	return talents
end

local function _parse_talent_slots(raw, talents, errors)
	if raw == nil then
		return nil
	end
	if type(raw) ~= "table" then
		errors[#errors + 1] = "talent_slots must be an object of talent name to ability slot"
		return nil
	end

	local slots = {}
	for _, name in ipairs(_sorted_keys(raw)) do
		local slot = raw[name]
		if not ABILITY_SLOTS[slot] then
			errors[#errors + 1] = "talent_slots."
				.. tostring(name)
				.. " must be slot_combat_ability or slot_grenade_ability"
		elseif not (talents and talents[name]) then
			errors[#errors + 1] = 'talent_slots names "' .. tostring(name) .. '", which talents does not list'
		else
			slots[name] = slot
		end
	end

	return slots
end

local function _layout(engine, path)
	local layout = engine.layouts[path]
	if layout == nil then
		layout = _try_require(path)
		layout = layout and type(layout.nodes) == "table" and layout or false
		engine.layouts[path] = layout
	end
	return layout or nil
end

-- The checks scripts/profile_template_check.lua runs on the built-in templates: picks must
-- connect to the start node through chosen parents, take at most one node per exclusive group
-- and fit the tree's points (talent_points, or node_points where a tree sets only that,
-- dauntless_tree.lua:9).
local function _check_tree(chosen, layout, errors)
	local start_widget
	for _, node in ipairs(layout.nodes) do
		if node.type == "start" then
			start_widget = node.widget_name
		end
	end

	local reached = { [start_widget or ""] = true }
	local progressed = true
	while progressed do
		progressed = false
		for widget, pick in pairs(chosen) do
			if not reached[widget] then
				for _, parent in ipairs(pick.node.parents or {}) do
					if reached[parent] then
						reached[widget] = true
						progressed = true
						break
					end
				end
			end
		end
	end

	local cost, groups = 0, {}
	for _, widget in ipairs(_sorted_keys(chosen)) do
		local pick = chosen[widget]
		local node = pick.node
		cost = cost + (node.cost or 0) * pick.tier
		if not reached[widget] then
			errors[#errors + 1] = 'talent "' .. node.talent .. '" is not connected to the start of the tree'
		end
		local group = node.requirements and node.requirements.exclusive_group
		if group then
			if groups[group] then
				errors[#errors + 1] = 'talents "' .. groups[group] .. '" and "' .. node.talent .. '" exclude each other'
			else
				groups[group] = node.talent
			end
		end
	end

	local budget = layout.talent_points or layout.node_points
	if budget and cost > budget then
		errors[#errors + 1] = "talents cost " .. cost .. " points, " .. tostring(layout.name) .. " has " .. budget
	end
end

-- Returns false when a talent tree is not loadable yet, so the caller defers the check.
local function _check_talents(class_label, talents, talent_slots, archetype, engine, errors, deferred)
	local trees = {}
	for _, field in ipairs(LAYOUT_PATH_FIELDS) do
		local path = archetype[field]
		if path then
			local layout = _layout(engine, path)
			if not layout then
				deferred["talent tree " .. path] = true
				return false
			end
			local by_talent = {}
			for _, node in ipairs(layout.nodes) do
				if node.talent and not by_talent[node.talent] then
					by_talent[node.talent] = node
				end
			end
			trees[#trees + 1] = { layout = layout, by_talent = by_talent, chosen = {} }
		end
	end

	local known = archetype.talents
	local node_by_talent = {}
	for _, name in ipairs(_sorted_keys(talents)) do
		local node, tree
		for _, candidate in ipairs(trees) do
			node = candidate.by_talent[name]
			if node then
				tree = candidate
				break
			end
		end
		if known and not known[name] then
			errors[#errors + 1] = 'talent "' .. name .. '" does not exist for ' .. class_label
		elseif not node then
			-- The engine applies any defined talent by name (character_sheet.lua:322-330), but a
			-- talent off the tree is one no player character can pick.
			errors[#errors + 1] = 'talent "' .. name .. '" is not on the ' .. class_label .. " talent tree"
		elseif talents[name] > (node.max_points or 1) then
			errors[#errors + 1] = 'talent "'
				.. name
				.. '" tier '
				.. talents[name]
				.. " is above its "
				.. tostring(node.max_points or 1)
				.. " points"
		else
			tree.chosen[node.widget_name] = { node = node, tier = talents[name] }
			node_by_talent[name] = node
		end
	end

	for _, tree in ipairs(trees) do
		_check_tree(tree.chosen, tree.layout, errors)
	end

	-- A Sisters ability_choice node fills one of its choices' slots (talent_layout_parser.lua:286-298),
	-- its own target_slot unless talent_slots names another; one pick per slot
	-- (talent_builder_view.lua:392-427).
	local slot_owner = {}
	for _, name in ipairs(_sorted_keys(node_by_talent)) do
		local node = node_by_talent[name]
		local wanted = talent_slots and talent_slots[name]
		if node.choices then
			local slot = wanted or node.target_slot
			local offered = false
			for _, choice in ipairs(node.choices) do
				offered = offered or choice.target_slot == slot
			end
			if not offered then
				errors[#errors + 1] = 'talent "' .. name .. '" cannot fill ' .. tostring(slot)
			elseif slot_owner[slot] then
				errors[#errors + 1] = 'talents "' .. slot_owner[slot] .. '" and "' .. name .. '" both fill ' .. slot
			else
				slot_owner[slot] = name
			end
		elseif wanted then
			errors[#errors + 1] = 'talent_slots names "' .. name .. '", which is not an ability choice talent'
		end
	end

	return true
end

-- The built-in template a profile takes looks, voice, gestalts, companion and default curios
-- from: the named base, else the class's own template (key == archetype) or the first one by
-- name, preferring one of the requested gender.
local function _default_base(archetype_name, gender)
	local templates = _profile_templates and _profile_templates.DEFAULT_PROFILE_TEMPLATES or {}
	local best_key
	local function rank(key)
		local template = templates[key]
		return (gender and template.gender == gender and 0 or 2) + (key == archetype_name and 0 or 1)
	end
	for _, key in ipairs(_sorted_keys(templates)) do
		if templates[key].archetype == archetype_name and (not best_key or rank(key) < rank(best_key)) then
			best_key = key
		end
	end
	return best_key, best_key and templates[best_key]
end

local function _validate_profile(entry, index, seen_ids, engine, deferred)
	local errors = {}
	local label = "#" .. index

	if type(entry) ~= "table" then
		return nil, label, { "profile must be an object" }
	end

	local id = entry.id
	if type(id) ~= "string" or not id:match("^[%w_]+$") or #id > MAX_ID_LENGTH then
		errors[#errors + 1] = "id must be 1-" .. MAX_ID_LENGTH .. " letters, digits or underscores"
	else
		label = '"' .. id .. '"'
		if seen_ids[id] then
			errors[#errors + 1] = "id is used by an earlier profile"
		end
		seen_ids[id] = true
	end
	_check_fields(entry, PROFILE_FIELDS, "", errors)

	local name = entry.name == nil and id or entry.name
	if type(name) ~= "string" or name == "" or #name > MAX_NAME_LENGTH then
		errors[#errors + 1] = "name must be text of 1-" .. MAX_NAME_LENGTH .. " characters"
	end

	local archetype_name = type(entry.class) == "string" and CLASS_ARCHETYPES[entry.class:lower()] or nil
	if not archetype_name then
		errors[#errors + 1] = 'class "' .. tostring(entry.class) .. '" is not a Darktide class'
		return nil, label, errors
	end
	local archetype = engine.archetypes and engine.archetypes[archetype_name]
	if engine.archetypes and not archetype then
		errors[#errors + 1] = 'class "' .. entry.class .. '" is not in this game version'
		return nil, label, errors
	end

	local gender = entry.gender
	if gender ~= nil and gender ~= "male" and gender ~= "female" then
		errors[#errors + 1] = 'gender must be "male" or "female"'
		gender = nil
	end
	if gender and archetype and type(archetype.genders) == "table" then
		local allowed = false
		for _, archetype_gender in ipairs(archetype.genders) do
			allowed = allowed or archetype_gender == gender
		end
		if not allowed then
			errors[#errors + 1] = archetype_name .. " has no " .. gender .. " characters"
		end
	end
	if entry.voice ~= nil and (type(entry.voice) ~= "string" or entry.voice == "") then
		errors[#errors + 1] = "voice must be a voice name"
	end

	local templates = _profile_templates and _profile_templates.DEFAULT_PROFILE_TEMPLATES or {}
	local base_key, base
	if entry.base ~= nil then
		base_key = entry.base
		base = type(base_key) == "string" and templates[base_key] or nil
		if not base then
			errors[#errors + 1] = 'base "' .. tostring(base_key) .. '" is not a built-in bot profile'
		elseif base.archetype ~= archetype_name then
			errors[#errors + 1] = 'base "'
				.. base_key
				.. '" is a '
				.. tostring(base.archetype)
				.. ", not "
				.. archetype_name
			base = nil
		end
	else
		base_key, base = _default_base(archetype_name, gender)
		if not base then
			errors[#errors + 1] = "no built-in " .. archetype_name .. " profile to take looks from"
		end
	end
	-- Voice and body cosmetics are gendered; the base's would not match.
	if base and gender and gender ~= base.gender and (entry.voice == nil or entry.cosmetics == nil) then
		errors[#errors + 1] = "gender "
			.. gender
			.. " needs voice and cosmetics, base "
			.. tostring(base_key)
			.. " is "
			.. tostring(base.gender)
	end

	local weapons = entry.weapons
	local parsed_weapons = {}
	if type(weapons) ~= "table" then
		errors[#errors + 1] = "weapons is required (melee and ranged)"
	else
		_check_fields(weapons, { melee = true, ranged = true }, "weapons: ", errors)
		for _, spec in ipairs(WEAPON_SLOTS) do
			parsed_weapons[spec.slot] = _parse_weapon(weapons[spec.field], spec, engine, errors)
		end
	end
	if not engine.weapon_templates then
		deferred["weapon templates"] = true
	end

	local talents = _parse_talents(entry.talents, errors)
	local talent_slots = _parse_talent_slots(entry.talent_slots, talents, errors)
	if talents and archetype then
		_check_talents(archetype_name, talents, talent_slots, archetype, engine, errors, deferred)
	end

	local curios = entry.curios ~= nil and _parse_curios(entry.curios, errors) or nil
	local cosmetics = _parse_cosmetics(entry.cosmetics, engine.item_slots, errors)
	if not engine.item_slots then
		deferred["item slots"] = true
	end

	local primary, secondary = parsed_weapons.slot_primary, parsed_weapons.slot_secondary
	-- Every missing part has added an error; the second half only narrows types.
	if #errors > 0 or not (base and primary and secondary) then
		return nil, label, errors
	end

	local cosmetic_overrides = _copy(base.cosmetic_overrides) or {}
	for slot_name, item_id in pairs(cosmetics) do
		cosmetic_overrides[slot_name] = item_id
	end

	local key = KEY_PREFIX .. id
	return {
		key = key,
		name = name,
		archetype = archetype_name,
		base = base_key,
		template = {
			archetype = archetype_name,
			current_level = base.current_level,
			gender = gender or base.gender,
			selected_voice = entry.voice or base.selected_voice,
			loadout = {
				slot_primary = primary.id,
				slot_secondary = secondary.id,
			},
			cosmetic_overrides = cosmetic_overrides,
			bot_gestalts = _copy(base.bot_gestalts),
			companion = _copy(base.companion),
			voice_effects = _copy(base.voice_effects),
			weapon_overrides = {
				slot_primary = primary.overrides,
				slot_secondary = secondary.overrides,
			},
			curios = curios or _copy(base.curios),
			talents = talents,
			talent_slots = talent_slots,
			display_name = name,
			user_key = key,
		},
	},
		label,
		nil
end

local function _warn(message)
	if _mod and _mod.warning then
		_mod:warning("BetterBots: " .. message)
	end
end

local function _new_state(path)
	return {
		path = path,
		file_found = false,
		file_error = nil,
		profiles = {},
		by_key = {},
		skipped = {},
		deferred = {},
	}
end

-- Reads and validates the profile file. Safe to call again (/bb_profiles reload).
function M.load()
	local path = M.file_path()
	local state = _new_state(path)
	_state = state
	for key in pairs(_runtime_errors) do
		_runtime_errors[key] = nil
	end

	if not (_io and _io.open and _json_decode) then
		state.file_error = "file reading is unavailable"
		return state
	end

	local file = _io.open(path, "r")
	if not file then
		return state
	end
	state.file_found = true
	local content, read_err = file:read("*a")
	file:close()
	if not content then
		state.file_error = "cannot read the file (" .. tostring(read_err) .. ")"
		_warn("custom bot profiles: " .. state.file_error .. " at " .. path)
		return state
	end

	-- Windows editors may save a UTF-8 byte order mark, which JSON decoders reject.
	local ok, document = pcall(_json_decode, (content:gsub("^\239\187\191", "")))
	if not ok then
		state.file_error = "not valid JSON (" .. tostring(document) .. ")"
	elseif type(document) ~= "table" or not _is_list(document.profiles) then
		state.file_error = 'no "profiles" list'
	elseif document.version ~= FILE_VERSION then
		state.file_error = "version must be " .. FILE_VERSION .. ", found " .. tostring(document.version)
	end
	if state.file_error then
		_warn("custom bot profiles: " .. path .. " is " .. state.file_error)
		return state
	end

	local engine = {
		archetypes = _try_require(ARCHETYPES_PATH),
		weapon_templates = _try_require(WEAPON_TEMPLATES_PATH),
		item_slots = _try_require(ITEM_SLOTS_PATH),
		layouts = {},
	}
	if not engine.archetypes then
		state.deferred.archetypes = true
	end

	local seen_ids = {}
	for index, entry in ipairs(document.profiles) do
		-- Input the checks did not foresee skips that profile instead of stopping BetterBots' startup.
		local checked, profile, label, errors = pcall(_validate_profile, entry, index, seen_ids, engine, state.deferred)
		if not checked then
			profile, label, errors = nil, "#" .. index, { "could not be checked (" .. tostring(profile) .. ")" }
		end
		if profile then
			state.profiles[#state.profiles + 1] = profile
			state.by_key[profile.key] = profile
		else
			state.skipped[#state.skipped + 1] = { label = label, errors = errors }
			_warn(
				"skipped custom bot profile "
					.. label
					.. ": "
					.. tostring(errors and errors[1])
					.. (#errors > 1 and (" (+" .. (#errors - 1) .. " more, see /bb_profiles)") or "")
			)
		end
	end

	if _debug_enabled and _debug_enabled() then
		local deferred = _sorted_keys(state.deferred)
		_debug_log(
			"user_profiles:loaded",
			0,
			"loaded "
				.. #state.profiles
				.. " custom bot profiles from "
				.. path
				.. " ("
				.. #state.skipped
				.. " skipped"
				.. (#deferred > 0 and (", checks pending: " .. table.concat(deferred, ", ")) or "")
				.. ")",
			nil,
			"info"
		)
	end

	return state
end

local function _current_state()
	return _state or M.load()
end

-- Dropdown entries in file order: { value = "user_<id>", name = display name }.
function M.dropdown_options()
	local options = {}
	for _, profile in ipairs(_current_state().profiles) do
		options[#options + 1] = { value = profile.key, name = profile.name }
	end
	return options
end

function M.is_user_key(key)
	return type(key) == "string" and key:sub(1, #KEY_PREFIX) == KEY_PREFIX
end

-- The template for a "user_<id>" slot value, or nil. Checks that needed engine modules the
-- first load could not reach run again here, so a profile that fails them is never used.
function M.template(key)
	local state = _current_state()
	if
		next(state.deferred) ~= nil
		and not state.engine_retried
		and _try_require(ARCHETYPES_PATH)
		and _try_require(WEAPON_TEMPLATES_PATH)
		and _try_require(ITEM_SLOTS_PATH)
	then
		state = M.load()
		-- Once per load: a tree that stays unloadable must not reread the file on every spawn.
		state.engine_retried = true
	end
	local profile = state.by_key[key]
	return profile and profile.template or nil
end

local function _item_allows(list, value)
	if type(list) ~= "table" or next(list) == nil then
		return true
	end
	for _, entry in ipairs(list) do
		if entry == value then
			return true
		end
	end
	return false
end

-- Checks a user template against the item catalog, which only exists at runtime. Weapons and
-- curios must be in it and weapons must allow the archetype and breed, the test character
-- creation applies (character_create.lua:1882-1886). Returns errors that stop the profile and
-- notes for cosmetics MasterItems.get_item_or_fallback would replace.
function M.catalog_errors(template, item_definitions, archetype)
	local errors, notes = {}, {}
	for _, slot_name in ipairs({ "slot_primary", "slot_secondary" }) do
		local item_id = template.loadout[slot_name]
		local item = rawget(item_definitions, item_id)
		if item == nil then
			errors[#errors + 1] = slot_name .. " " .. item_id .. " is not in the item catalog"
		elseif not _item_allows(item.archetypes, archetype.name) then
			errors[#errors + 1] = slot_name .. " " .. item_id .. " is not a " .. tostring(archetype.name) .. " weapon"
		elseif not _item_allows(item.breeds, archetype.breed) then
			errors[#errors + 1] = slot_name .. " " .. item_id .. " is not usable by " .. tostring(archetype.breed)
		end
	end
	for index, curio in ipairs(template.curios or {}) do
		if rawget(item_definitions, curio.master_item_id) == nil then
			errors[#errors + 1] = "curio "
				.. index
				.. " "
				.. tostring(curio.master_item_id)
				.. " is not in the item catalog"
		end
	end
	for _, slot_name in ipairs(_sorted_keys(template.cosmetic_overrides or {})) do
		local item_id = template.cosmetic_overrides[slot_name]
		if rawget(item_definitions, item_id) == nil then
			notes[#notes + 1] = slot_name .. " " .. item_id .. " is not in the item catalog, the game uses a default"
		end
	end
	return errors, notes
end

function M.record_runtime_errors(key, errors)
	_runtime_errors[key] = errors
end

-- Chat lines for /bb_profiles.
function M.report_lines()
	local state = _current_state()
	local lines = { "BetterBots custom profiles: " .. state.path }
	if state.file_error then
		lines[#lines + 1] = "  file error: " .. state.file_error
	elseif not state.file_found then
		lines[#lines + 1] = "  no profile file; create it to add custom bots"
	end

	for _, profile in ipairs(state.profiles) do
		lines[#lines + 1] = "  loaded "
			.. profile.name
			.. " ("
			.. profile.key
			.. ", "
			.. profile.archetype
			.. ", looks from "
			.. tostring(profile.base)
			.. ")"
		for _, message in ipairs(_runtime_errors[profile.key] or {}) do
			lines[#lines + 1] = "    spawn error: " .. message
		end
	end
	for _, skipped in ipairs(state.skipped) do
		lines[#lines + 1] = "  skipped " .. skipped.label .. ":"
		for _, message in ipairs(skipped.errors) do
			lines[#lines + 1] = "    " .. message
		end
	end
	local deferred = _sorted_keys(state.deferred)
	if #deferred > 0 then
		lines[#lines + 1] = "  checks run when a bot spawns: " .. table.concat(deferred, ", ")
	end
	if #state.profiles == 0 and #state.skipped == 0 and state.file_found and not state.file_error then
		lines[#lines + 1] = "  the file has no profiles"
	end

	return lines
end

M.KEY_PREFIX = KEY_PREFIX

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_io = deps.io
	_os = deps.os
	_json_decode = deps.json_decode
	_require = deps.require or require
	_profile_templates = deps.profile_templates

	_dir = nil
	_state = nil
	for key in pairs(_runtime_errors) do
		_runtime_errors[key] = nil
	end
end

return M

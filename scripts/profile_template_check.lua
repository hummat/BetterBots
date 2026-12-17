-- Checks every template in bot_profile_templates.lua (and the per-archetype modules it
-- assembles) against the decompiled source and,
-- when given one, the game's item catalog. The game accepts each of these mistakes
-- without an error, so a template that outlives a game patch keeps spawning weaker bots:
-- * talents: the engine applies any talent defined for the archetype by name, on the
--   tree or not (character_sheet.lua:322-330); picks must be on the tree, reachable,
--   one per exclusive group and within the talent points.
-- * abilities: the combat ability and blitz a template ends up with must be ones
--   BetterBots has rules for (heuristics_*.lua). A Sisters Novitiate ability_choice pick
--   must name one of its node's slots in the template's `talent_slots`, one pick per slot.
-- * weapons: each loadout weapon must still be a registered weapon template.
-- * talent references: every talent BetterBots keys behavior on (`_has_talent`, `talents.x
--   ~= nil`) must be one a build can have, a node on an archetype's tree or a base talent.
--   A talent the tree dropped stays defined in *_talents.lua, so its branch goes dead
--   without an error.
-- * item ids (catalog only): every item id in the templates and in outfit_tiers.lua must
--   be in the backend item catalog, which the decompiled source lacks. MasterItems drops
--   unknown ids.
-- Run by scripts/patch-check.sh, and against the newest source by the Engine drift
-- workflow; `make profile-item-check` adds the catalog Darktide caches locally:
--   lua scripts/profile_template_check.lua <repo_root> <decompile_root> [<item_catalog.json>]
-- Prints one "ERROR: ..." line per problem and exits 1 when there are any.

local M = {}

local TEMPLATES_FILE = "scripts/mods/BetterBots/bot_profile_templates.lua"
local OUTFIT_TIERS_FILE = "scripts/mods/BetterBots/outfit_tiers.lua"
local MODULES_DIR = "scripts/mods/BetterBots"
local HEURISTICS_FILE = "scripts/mods/BetterBots/heuristics_%s.lua"
local ARCHETYPE_FILE = "scripts/settings/archetype/archetypes/%s_archetype.lua"
local TALENTS_FILE = "scripts/settings/ability/archetype_talents/talents/%s_talents.lua"
local ABILITIES_FILE = "scripts/settings/ability/player_abilities/abilities/%s_abilities.lua"
local WEAPON_REGISTRY_FILE = "scripts/settings/equipment/weapon_templates/weapon_templates.lua"

-- The modules heuristics.lua merges its rule tables from.
M.HEURISTICS_MODULES =
	{ "veteran", "zealot", "psyker", "ogryn", "arbites", "hive_scum", "skitarii", "sisters", "grenade" }

-- heuristics.lua sends this template to the Veteran module, which picks stance or shout
-- rules from the ability's class_tag.
local DISPATCHED_TEMPLATES = { veteran_combat_ability = true }

local ABILITY_KINDS = { "combat ability", "blitz" }
local SLOT_BY_ABILITY_KIND = { ["combat ability"] = "slot_combat_ability", blitz = "slot_grenade_ability" }
local ABILITY_KIND_BY_SLOT = { slot_combat_ability = "combat ability", slot_grenade_ability = "blitz" }
local ABILITY_KIND_BY_NODE_TYPE = {
	ability = "combat ability",
	ability_modifier = "combat ability",
	tactical = "blitz",
	tactical_modifier = "blitz",
}

local function read_file(path)
	local handle = io.open(path, "r")
	if not handle then
		return nil
	end
	local source = handle:read("*a")
	handle:close()
	return (source:gsub("^\239\187\191", ""))
end

local function sorted_keys(map)
	local keys = {}
	for key in pairs(map) do
		keys[#keys + 1] = key
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return keys
end

local function append(into, from)
	for _, message in ipairs(from) do
		into[#into + 1] = message
	end
end

-- Layout files are plain `return { ... }` data (talent_builder_view/layouts/*_tree.lua).
local function load_layout(decompile_root, layout_path)
	local source = read_file(decompile_root .. "/" .. layout_path .. ".lua")
	if not source then
		return nil, "missing layout " .. layout_path .. ".lua"
	end
	local chunk, err = load(source, "@" .. layout_path, "t", {})
	if not chunk then
		return nil, "cannot parse " .. layout_path .. ".lua: " .. tostring(err)
	end
	local ok, layout = pcall(chunk)
	if not ok or type(layout) ~= "table" or type(layout.nodes) ~= "table" then
		return nil, "cannot load " .. layout_path .. ".lua: " .. tostring(layout)
	end
	return layout
end

-- Stands in for every module an ability file requires: indexing, calls and arithmetic
-- yield placeholders or zero, enough for the files to build their tables.
local function placeholder()
	local meta = {}
	local value = setmetatable({}, meta)
	meta.__index = function()
		return placeholder()
	end
	meta.__call = meta.__index
	for _, operator in ipairs({ "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm" }) do
		meta[operator] = function()
			return 0
		end
	end
	return value
end

local function deep_copy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, entry in pairs(value) do
		copy[key] = deep_copy(entry)
	end
	return copy
end

-- Ability files are small data modules (`local abilities = {...}`, `table.clone` variants),
-- so they run in a sandbox; the result maps PlayerAbilities names to definitions.
local function load_abilities(decompile_root, archetype)
	local path = string.format(ABILITIES_FILE, archetype)
	local source = read_file(decompile_root .. "/" .. path)
	if not source then
		return nil, "missing " .. path
	end
	local env = setmetatable({
		require = placeholder,
		table = setmetatable({ clone = deep_copy }, { __index = table }),
	}, { __index = _G })
	local chunk, err = load(source, "@" .. path, "t", env)
	if not chunk then
		return nil, "cannot parse " .. path .. ": " .. tostring(err)
	end
	local ok, abilities = pcall(chunk)
	if not ok or type(abilities) ~= "table" then
		return nil, "cannot load " .. path .. ": " .. tostring(abilities)
	end
	return abilities
end

-- Talent files are code with many dependencies, so the granted ability is read as text:
-- the talent's block, then the PlayerAbilities entry in its player_ability table.
local function granted_ability(talents_source, talent_name)
	local block = talents_source:match("\n%s*" .. talent_name .. " = (%b{})")
	local player_ability = block and block:match("player_ability = (%b{})")
	return player_ability and player_ability:match("[^%w_]ability = PlayerAbilities%.([%w_]+)")
end

-- Reads the archetype file once: layout paths, the base talents that fill the combat
-- ability and blitz slots when no pick grants one, and every talent a build can have.
local function load_archetype(decompile_root, archetype_name)
	local entry = {}
	local source = read_file(decompile_root .. "/" .. string.format(ARCHETYPE_FILE, archetype_name)) or ""
	local layout_path = source:match('\n%s*talent_layout_file_path%s*=%s*"([^"]+)"')
	if not layout_path then
		entry.err = "no talent_layout_file_path for archetype " .. tostring(archetype_name)
		return entry
	end

	entry.main, entry.err = load_layout(decompile_root, layout_path)
	local special_path = source:match('\n%s*specialization_talent_layout_file_path%s*=%s*"([^"]+)"')
	if entry.main and special_path then
		entry.special, entry.err = load_layout(decompile_root, special_path)
	end
	if entry.err then
		return entry
	end

	entry.base_talents = {}
	for kind, slot in pairs(SLOT_BY_ABILITY_KIND) do
		entry.base_talents[kind] = source:match('([%w_]+) = {%s*target_slot = "' .. slot .. '"')
	end

	-- Keys nested in a base talent's table (tier, target_slot) land here too; they name
	-- no talent, so they never hide a stale one.
	entry.talent_names = {}
	for _, layout in ipairs({ entry.main, entry.special }) do
		for _, node in ipairs(layout.nodes or {}) do
			if node.talent then
				entry.talent_names[node.talent] = true
			end
		end
	end
	for key in (source:match("base_talents = (%b{})") or ""):gmatch("([%w_]+)%s*=") do
		entry.talent_names[key] = true
	end

	local talents_path = string.format(TALENTS_FILE, archetype_name)
	entry.talents_source = read_file(decompile_root .. "/" .. talents_path)
	if not entry.talents_source then
		entry.err = "missing " .. talents_path
		return entry
	end
	entry.abilities, entry.err = load_abilities(decompile_root, archetype_name)
	return entry
end

local function merge_keys(into, map)
	for key in pairs(map or {}) do
		into[key] = true
	end
end

local function load_rules(repo_root)
	local rules = { template = {}, item = {}, grenade = {} }
	for _, suffix in ipairs(M.HEURISTICS_MODULES) do
		local path = string.format(HEURISTICS_FILE, suffix)
		local ok, module = pcall(dofile, repo_root .. "/" .. path)
		if not ok or type(module) ~= "table" then
			return nil, "cannot load " .. path .. ": " .. tostring(module)
		end
		merge_keys(rules.template, module.template_heuristics)
		merge_keys(rules.item, module.item_heuristics)
		merge_keys(rules.grenade, module.grenade_heuristics)
	end
	return rules
end

-- Combat abilities match on their template (stances, shouts, charges) or, for item
-- abilities such as the relic or the drone, on their own name; blitzes on their name.
local function has_rules(kind, ability_name, ability, rules)
	if kind == "blitz" then
		return rules.grenade[ability_name] == true
	end
	local template = ability.ability_template
	return rules.item[ability_name] == true
		or template ~= nil and (rules.template[template] == true or DISPATCHED_TEMPLATES[template] == true)
end

-- Checks the picks that fall in one layout: the nodes must connect to the start node
-- through chosen parents, at most one node per exclusive group, and the costs must fit
-- the layout's budget.
-- dauntless_tree.lua (1.14.1) sets node_points only; bot_profiles.lua and
-- player_adaptation.lua fall back to it the same way.
local function layout_budget(layout)
	return layout.talent_points or layout.node_points
end

local function check_layout(name, chosen, layout, errors)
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
		for widget, node in pairs(chosen) do
			if not reached[widget] then
				for _, parent in ipairs(node.parents or {}) do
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
	for _, widget in ipairs(sorted_keys(chosen)) do
		local node = chosen[widget]
		cost = cost + (node.cost or 0)
		if not reached[widget] then
			errors[#errors + 1] = name .. ": talent " .. node.talent .. " is unreachable from the start node"
		end
		local group = node.requirements and node.requirements.exclusive_group
		if group then
			if groups[group] then
				errors[#errors + 1] = name
					.. ": talents "
					.. groups[group]
					.. " and "
					.. node.talent
					.. " share exclusive group "
					.. group
			else
				groups[group] = node.talent
			end
		end
	end

	local budget = layout_budget(layout)
	if budget and cost > budget then
		errors[#errors + 1] = name .. ": talents cost " .. cost .. " points, " .. layout.name .. " has " .. budget
	end

	return cost
end

local function nodes_by_talent(layout)
	local by_talent = {}
	for _, node in ipairs(layout and layout.nodes or {}) do
		if node.talent and not by_talent[node.talent] then
			by_talent[node.talent] = node
		end
	end
	return by_talent
end

-- Checks one template's talents against its archetype's main tree and, for talents
-- found only there, the specialization tree (Hive Scum stimm lab). Every name must be
-- a node of one of them; each tree is then checked on its own with check_layout.
-- Returns errors, main-tree cost, and specialization cost (nil without picks there).
function M.check_template(name, talents, layout, specialization_layout)
	local errors = {}
	local main_nodes, special_nodes = nodes_by_talent(layout), nodes_by_talent(specialization_layout)
	local chosen_main, chosen_special = {}, {}
	local has_special = false

	for _, talent_name in ipairs(sorted_keys(talents)) do
		local node = main_nodes[talent_name]
		if node then
			chosen_main[node.widget_name] = node
		elseif special_nodes[talent_name] then
			node = special_nodes[talent_name]
			chosen_special[node.widget_name] = node
			has_special = true
		else
			errors[#errors + 1] = name .. ": talent " .. talent_name .. " is not in " .. layout.name
		end
	end

	local cost = check_layout(name, chosen_main, layout, errors)
	local special_cost = has_special and check_layout(name, chosen_special, specialization_layout, errors) or nil

	return errors, cost, special_cost
end

-- The slot an ability_choice pick (Sisters Novitiate) fills: the template names one of
-- the node's choices in `talent_slots`, and the talent builder lets one ability take each
-- slot (talent_builder_view.lua:392-427). Returns the ability kind, or nil after an error.
local function choice_kind(name, talent_name, node, talent_slots, slot_owner, errors)
	local slot = talent_slots[talent_name]
	local offered = false
	for _, choice in ipairs(node.choices) do
		offered = offered or choice.target_slot == slot
	end
	if not offered then
		errors[#errors + 1] = name
			.. ": ability choice "
			.. talent_name
			.. " needs a talent_slots entry naming one of its slots (has "
			.. tostring(slot)
			.. ")"
		return nil
	end
	if slot_owner[slot] then
		errors[#errors + 1] = name
			.. ": ability choices "
			.. slot_owner[slot]
			.. " and "
			.. talent_name
			.. " both take "
			.. slot
		return nil
	end
	slot_owner[slot] = talent_name
	return ABILITY_KIND_BY_SLOT[slot]
end

-- Checks the combat ability and blitz a template ends up with. Ability and blitz picks
-- that grant a PlayerAbilities entry (including improved variants on modifier nodes)
-- replace the slot's base talent; picks that only buff the ability, such as Shredder Frag
-- Grenade or Brain Rupture, leave the archetype's base ability in place. `archetype`
-- holds main, talents_source, abilities and base_talents as load_archetype builds them.
function M.check_abilities(name, talents, archetype, rules, talent_slots)
	local errors, granted_by_pick, slot_owner = {}, {}, {}
	talent_slots = talent_slots or {}

	local function check(kind, talent_name, ability_name)
		local ability = archetype.abilities[ability_name]
		if not ability then
			errors[#errors + 1] = name
				.. ": talent "
				.. talent_name
				.. " grants "
				.. ability_name
				.. ", which is not a PlayerAbilities entry"
		elseif not has_rules(kind, ability_name, ability, rules) then
			errors[#errors + 1] = name
				.. ": "
				.. kind
				.. " "
				.. ability_name
				.. " (talent "
				.. talent_name
				.. ", template "
				.. tostring(ability.ability_template)
				.. ") has no BetterBots rules"
		end
	end

	local nodes = nodes_by_talent(archetype.main)
	for _, talent_name in ipairs(sorted_keys(talents)) do
		local node = nodes[talent_name]
		local kind = node and ABILITY_KIND_BY_NODE_TYPE[node.type]
		if node and node.choices then
			kind = choice_kind(name, talent_name, node, talent_slots, slot_owner, errors)
		end
		local ability_name = kind and granted_ability(archetype.talents_source, talent_name)
		if kind and ability_name then
			granted_by_pick[kind] = true
			check(kind, talent_name, ability_name)
		end
	end
	for _, talent_name in ipairs(sorted_keys(talent_slots)) do
		local node = talents[talent_name] and nodes[talent_name]
		if not (node and node.choices) then
			errors[#errors + 1] = name
				.. ": talent_slots names "
				.. talent_name
				.. ", which is no picked ability choice"
		end
	end

	for _, kind in ipairs(ABILITY_KINDS) do
		if not granted_by_pick[kind] then
			local talent_name = archetype.base_talents[kind]
			local ability_name = talent_name and granted_ability(archetype.talents_source, talent_name)
			if ability_name then
				check(kind, talent_name, ability_name)
			else
				errors[#errors + 1] = name .. ": no pick or base talent grants a " .. kind
			end
		end
	end

	return errors
end

-- weapon_templates.lua registers every template by its quoted name, and a weapon item
-- id ends in its template name.
function M.check_weapons(name, loadout, registry_source)
	local errors = {}
	for _, slot in ipairs(sorted_keys(loadout or {})) do
		local template = loadout[slot]:match("^content/items/weapons/player/[%w_]+/([%w_]+)$")
		if template and not registry_source:find('"' .. template .. '"', 1, true) then
			errors[#errors + 1] = name
				.. ": "
				.. slot
				.. " weapon "
				.. template
				.. " is not a registered weapon template"
		end
	end
	return errors
end

local function split_arguments(text)
	local arguments = {}
	for argument in (text .. ","):gmatch("%s*([^,]-)%s*,") do
		arguments[#arguments + 1] = argument
	end
	return arguments
end

-- `local function name(a, b)` or `function name(a, b)` -> name, { "a", "b" }.
local function function_header(line)
	local name, parameters = line:match("^%s*local%s+function%s+([%w_]+)%s*%(([^)]*)%)")
	if not name then
		name, parameters = line:match("^%s*function%s+([%w_]+)%s*%(([^)]*)%)")
	end
	if name then
		return name, split_arguments(parameters)
	end
	return nil
end

-- Calls `helper(...)` on a line, as argument lists; `%f` keeps `x_has_talent(` from matching.
local function helper_calls(line, helper)
	local calls = {}
	for argument_text in line:gmatch("%f[%w_]" .. helper .. "%(([^()]*)%)") do
		calls[#calls + 1] = split_arguments(argument_text)
	end
	return calls
end

local function sorted_helpers(forwarders)
	local helpers = {}
	for helper in pairs(forwarders) do
		helpers[#helpers + 1] = helper
	end
	table.sort(helpers)
	return helpers
end

-- Helpers that pass one of their parameters on to a talent lookup (`talents[param]` or a
-- call of another such helper), mapped to that parameter's position. `_has_talent` is the
-- convention; modules also wrap it (`_talent_rule(context, talent_name)` adds a setting gate).
local function talent_forwarders(lines)
	local forwarders = { _has_talent = 2 }
	local changed = true
	while changed do
		changed = false
		local current_name, current_parameters
		for _, line in ipairs(lines) do
			local name, parameters = function_header(line)
			if name then
				current_name, current_parameters = name, parameters
			elseif current_name and not forwarders[current_name] then
				for index, parameter in ipairs(current_parameters) do
					local forwards = line:find("talents%[%s*" .. parameter .. "%s*%]") ~= nil
					for _, helper in ipairs(sorted_helpers(forwarders)) do
						for _, arguments in ipairs(helper_calls(line, helper)) do
							forwards = forwards or arguments[forwarders[helper]] == parameter
						end
					end
					if forwards then
						forwarders[current_name] = index
						changed = true
						break
					end
				end
			end
		end
	end
	return forwarders
end

-- The talent names a module keys behavior on: the talent argument of `_has_talent(ctx, ...)`
-- and of every helper that forwards it to a lookup (`talent_forwarders`), as a string literal
-- or a `local NAME = "name"` constant of the same file, plus `talents.name ~= nil` and
-- `talents["name"]` lookups. Returns { name, line } references and the helper arguments it
-- cannot resolve to a name; a helper's own parameter passed on inside it is not a reference.
function M.talent_references(source)
	local lines = {}
	for line in (source .. "\n"):gmatch("([^\n]*)\n") do
		lines[#lines + 1] = line
	end
	local forwarders = talent_forwarders(lines)
	local helpers = sorted_helpers(forwarders)
	local constants, references, unresolved = {}, {}, {}
	local current_name, current_parameters
	for line_number, line in ipairs(lines) do
		local constant, value = line:match('^local ([%w_]+) = "([%w_]+)"')
		if constant then
			constants[constant] = value
		end
		local header_name, header_parameters = function_header(line)
		if header_name then
			current_name, current_parameters = header_name, header_parameters
		else
			local own_parameters = {}
			if current_name and forwarders[current_name] then
				for _, parameter in ipairs(current_parameters) do
					own_parameters[parameter] = true
				end
			end
			for _, helper in ipairs(helpers) do
				for _, arguments in ipairs(helper_calls(line, helper)) do
					local argument = arguments[forwarders[helper]]
					if argument then
						local talent = argument:match("^[\"']([%w_]+)[\"']$") or constants[argument]
						if talent then
							references[#references + 1] = { name = talent, line = line_number }
						elseif not own_parameters[argument] then
							unresolved[#unresolved + 1] = { argument = argument, line = line_number }
						end
					end
				end
			end
		end
		for name in line:gmatch("talents%.([%w_]+)%s*~=%s*nil") do
			references[#references + 1] = { name = name, line = line_number }
		end
		for name in line:gmatch('talents%[%s*"([%w_]+)"%s*%]') do
			references[#references + 1] = { name = name, line = line_number }
		end
	end
	return references, unresolved
end

function M.check_talent_references(label, source, known_talents)
	local errors = {}
	local references, unresolved = M.talent_references(source)
	for _, reference in ipairs(references) do
		if not known_talents[reference.name] then
			errors[#errors + 1] = string.format(
				"%s:%d: talent %s is on no talent tree and is no archetype base talent",
				label,
				reference.line,
				reference.name
			)
		end
	end
	for _, entry in ipairs(unresolved) do
		errors[#errors + 1] =
			string.format("%s:%d: cannot resolve the talent name %s", label, entry.line, entry.argument)
	end
	return errors
end

local function module_files(repo_root)
	local files = {}
	local listing = assert(io.popen('ls "' .. repo_root .. "/" .. MODULES_DIR .. '"'))
	for file in listing:lines() do
		if file:match("%.lua$") then
			files[#files + 1] = file
		end
	end
	listing:close()
	table.sort(files)
	return files
end

local function collect_item_ids(value, path, into)
	if type(value) == "string" then
		if value:find("^content/items/") then
			into[#into + 1] = { path = path, id = value }
		end
	elseif type(value) == "table" then
		for _, key in ipairs(sorted_keys(value)) do
			collect_item_ids(value[key], path .. "." .. tostring(key), into)
		end
	end
end

-- Checks every "content/items/..." string in `data` against the catalog's ids; messages
-- name the key path under `root_name`. Returns errors and the number of ids checked.
function M.check_item_ids(root_name, data, catalog_ids)
	local errors, found = {}, {}
	collect_item_ids(data, root_name, found)
	for _, entry in ipairs(found) do
		if not catalog_ids[entry.id] then
			errors[#errors + 1] = entry.path .. ": " .. entry.id .. " is not in the item catalog"
		end
	end
	return errors, #found
end

-- The catalog export is JSON with item ids as the keys of its `items` object.
local function load_catalog(path)
	local text = read_file(path)
	if not text then
		return nil, "missing item catalog " .. path
	end
	local ids, count = {}, 0
	for id in text:gmatch('"(content/items/[^"]+)"%s*:%s*{') do
		ids[id] = true
		count = count + 1
	end
	if count == 0 then
		return nil, "no item ids in " .. path
	end
	return { ids = ids, version = text:match('"catalog_version"%s*:%s*"([^"]+)"') or "?" }
end

function M.run(repo_root, decompile_root, catalog_path)
	local errors, summaries = {}, {}
	local templates = dofile(repo_root .. "/" .. TEMPLATES_FILE).load(function(filename)
		return dofile(repo_root .. "/" .. MODULES_DIR .. "/" .. filename .. ".lua")
	end).DEFAULT_PROFILE_TEMPLATES

	local rules, rules_err = load_rules(repo_root)
	local registry = read_file(decompile_root .. "/" .. WEAPON_REGISTRY_FILE)
	local catalog, catalog_err
	if catalog_path then
		catalog, catalog_err = load_catalog(catalog_path)
	end
	if not rules then
		errors[#errors + 1] = rules_err
	end
	if not registry then
		errors[#errors + 1] = "missing " .. WEAPON_REGISTRY_FILE
	end
	if catalog_err then
		errors[#errors + 1] = catalog_err
	end
	if #errors > 0 then
		return errors, summaries
	end

	local archetypes = {}
	for _, name in ipairs(sorted_keys(templates)) do
		local template = templates[name]
		local archetype_name = template.archetype
		archetypes[archetype_name] = archetypes[archetype_name] or load_archetype(decompile_root, archetype_name)

		local archetype = archetypes[archetype_name]
		if archetype.err then
			errors[#errors + 1] = name .. ": " .. archetype.err
		else
			local talents = template.talents or {}
			local template_errors, cost, special_cost =
				M.check_template(name, talents, archetype.main, archetype.special)
			append(errors, template_errors)
			append(errors, M.check_abilities(name, talents, archetype, rules, template.talent_slots))
			append(errors, M.check_weapons(name, template.loadout, registry))

			local summary = name .. " " .. cost .. "/" .. tostring(layout_budget(archetype.main))
			if special_cost then
				summary = summary .. " + " .. special_cost .. "/" .. tostring(layout_budget(archetype.special))
			end
			summaries[#summaries + 1] = summary
		end
	end

	local known_talents = {}
	for _, archetype in pairs(archetypes) do
		merge_keys(known_talents, archetype.talent_names)
	end
	for _, file in ipairs(module_files(repo_root)) do
		local source = read_file(repo_root .. "/" .. MODULES_DIR .. "/" .. file) or ""
		append(errors, M.check_talent_references(file, source, known_talents))
	end

	if catalog then
		local outfit_tiers = dofile(repo_root .. "/" .. OUTFIT_TIERS_FILE)
		local template_errors, template_count = M.check_item_ids("templates", templates, catalog.ids)
		local outfit_errors, outfit_count =
			M.check_item_ids("outfit_tiers", { TIERS = outfit_tiers.TIERS, BODY = outfit_tiers.BODY }, catalog.ids)
		append(errors, template_errors)
		append(errors, outfit_errors)
		summaries[#summaries + 1] = (template_count + outfit_count) .. " item ids in catalog " .. catalog.version
	end

	return errors, summaries
end

if arg and arg[0] and arg[0]:match("profile_template_check%.lua$") then
	local repo_root, decompile_root, catalog_path = arg[1], arg[2], arg[3]
	if not (repo_root and decompile_root) then
		io.stderr:write(
			"usage: lua scripts/profile_template_check.lua <repo_root> <decompile_root> [<item_catalog.json>]\n"
		)
		os.exit(2)
	end
	local errors, summaries = M.run(repo_root, decompile_root, catalog_path)
	for _, message in ipairs(errors) do
		print("ERROR: profile templates: " .. message)
	end
	if #errors > 0 then
		os.exit(1)
	end
	print("  ok:  profile templates match the source (" .. table.concat(summaries, ", ") .. ")")
end

return M

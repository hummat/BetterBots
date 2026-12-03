-- Checks every talent in bot_profile_templates.lua against the decompiled talent tree
-- layouts. The engine applies any talent defined for the archetype by name, on the tree
-- or not (character_sheet.lua:322-330), so a template that outlives a tree rework keeps
-- spawning bots with off-tree nodes and no error. Run by scripts/patch-check.sh:
--   lua scripts/profile_talent_check.lua <repo_root> <decompile_root>
-- Prints one "ERROR: ..." line per problem and exits 1 when there are any.

local M = {}

local TEMPLATES_FILE = "scripts/mods/BetterBots/bot_profile_templates.lua"
local ARCHETYPE_FILE = "scripts/settings/archetype/archetypes/%s_archetype.lua"
local LAYOUT_FIELDS = { "talent_layout_file_path", "specialization_talent_layout_file_path" }

local function read_file(path)
	local handle = io.open(path, "r")
	if not handle then
		return nil
	end
	local source = handle:read("*a")
	handle:close()
	return (source:gsub("^\239\187\191", ""))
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

local function archetype_layout_paths(decompile_root, archetype)
	local source = read_file(decompile_root .. "/" .. string.format(ARCHETYPE_FILE, archetype))
	if not source then
		return nil
	end
	local paths = {}
	for _, field in ipairs(LAYOUT_FIELDS) do
		paths[field] = source:match("\n%s*" .. field .. '%s*=%s*"([^"]+)"')
	end
	return paths
end

local function sorted_keys(map)
	local keys = {}
	for key in pairs(map) do
		keys[#keys + 1] = key
	end
	table.sort(keys)
	return keys
end

-- Checks the picks that fall in one layout: the nodes must connect to the start node
-- through chosen parents, at most one node per exclusive group, and the costs must fit
-- the layout's talent_points.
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

	local budget = layout.talent_points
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

function M.run(repo_root, decompile_root)
	local errors, summaries = {}, {}
	local templates_module = dofile(repo_root .. "/" .. TEMPLATES_FILE)
	local templates = templates_module.DEFAULT_PROFILE_TEMPLATES or {}
	local layouts = {}

	for _, name in ipairs(sorted_keys(templates)) do
		local template = templates[name]
		local archetype = template.archetype
		if not layouts[archetype] then
			local paths = archetype_layout_paths(decompile_root, archetype)
			local entry = {}
			if not (paths and paths.talent_layout_file_path) then
				entry.err = "no talent_layout_file_path for archetype " .. tostring(archetype)
			else
				entry.main, entry.err = load_layout(decompile_root, paths.talent_layout_file_path)
				if entry.main and paths.specialization_talent_layout_file_path then
					local special, special_err =
						load_layout(decompile_root, paths.specialization_talent_layout_file_path)
					entry.special = special
					entry.err = special_err
				end
			end
			layouts[archetype] = entry
		end

		local entry = layouts[archetype]
		if entry.err then
			errors[#errors + 1] = name .. ": " .. entry.err
		else
			local template_errors, cost, special_cost =
				M.check_template(name, template.talents or {}, entry.main, entry.special)
			for _, message in ipairs(template_errors) do
				errors[#errors + 1] = message
			end
			local summary = name .. " " .. cost .. "/" .. tostring(entry.main.talent_points)
			if special_cost then
				summary = summary .. " + " .. special_cost .. "/" .. tostring(entry.special.talent_points)
			end
			summaries[#summaries + 1] = summary
		end
	end

	return errors, summaries
end

if arg and arg[0] and arg[0]:match("profile_talent_check%.lua$") then
	local repo_root, decompile_root = arg[1], arg[2]
	if not (repo_root and decompile_root) then
		io.stderr:write("usage: lua scripts/profile_talent_check.lua <repo_root> <decompile_root>\n")
		os.exit(2)
	end
	local errors, summaries = M.run(repo_root, decompile_root)
	for _, message in ipairs(errors) do
		print("ERROR: profile talents: " .. message)
	end
	if #errors > 0 then
		os.exit(1)
	end
	print("  ok:  profile talents match the tree layouts (" .. table.concat(summaries, ", ") .. ")")
end

return M

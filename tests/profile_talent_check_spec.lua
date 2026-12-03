local ProfileTalentCheck = dofile("scripts/profile_talent_check.lua")

-- start -> a -> b, start -> c; b and c share exclusive group "keystone".
local function layout()
	return {
		name = "test_tree",
		talent_points = 3,
		nodes = {
			{ widget_name = "n_start", type = "start", cost = 0, parents = {} },
			{ widget_name = "n_a", talent = "test_a", type = "default", cost = 1, parents = { "n_start" } },
			{
				widget_name = "n_b",
				talent = "test_b",
				type = "keystone",
				cost = 1,
				parents = { "n_a" },
				requirements = { exclusive_group = "keystone" },
			},
			{
				widget_name = "n_c",
				talent = "test_c",
				type = "keystone",
				cost = 1,
				parents = { "n_start" },
				requirements = { exclusive_group = "keystone" },
			},
			{ widget_name = "n_d", talent = "test_d", type = "default", cost = 3, parents = { "n_c" } },
		},
	}
end

local function write_file(root, relative, content)
	local path = root .. "/" .. relative
	assert(os.execute("mkdir -p '" .. path:match("^(.*)/[^/]+$") .. "'"))
	local handle = assert(io.open(path, "w"))
	handle:write(content)
	handle:close()
end

local function make_root()
	local root = os.tmpname()
	os.remove(root)
	assert(os.execute("mkdir -p '" .. root .. "'"))
	return root
end

describe("profile_talent_check", function()
	it("accepts a reachable build within budget", function()
		local errors, cost = ProfileTalentCheck.check_template("t", { test_a = 1, test_b = 1 }, layout())
		assert.same({}, errors)
		assert.equals(2, cost)
	end)

	it("flags a talent the tree no longer has", function()
		local errors = ProfileTalentCheck.check_template("t", { test_a = 1, base_stat_removed_in_rework = 1 }, layout())
		assert.same({ "t: talent base_stat_removed_in_rework is not in test_tree" }, errors)
	end)

	it("flags a node whose path to the start node is not chosen", function()
		local errors = ProfileTalentCheck.check_template("t", { test_b = 1 }, layout())
		assert.same({ "t: talent test_b is unreachable from the start node" }, errors)
	end)

	it("flags two picks from one exclusive group", function()
		local errors = ProfileTalentCheck.check_template("t", { test_a = 1, test_b = 1, test_c = 1 }, layout())
		assert.same({ "t: talents test_b and test_c share exclusive group keystone" }, errors)
	end)

	it("flags builds over the tree's talent points", function()
		local errors = ProfileTalentCheck.check_template("t", { test_c = 1, test_d = 1 }, layout())
		assert.same({ "t: talents cost 4 points, test_tree has 3" }, errors)
	end)

	-- Stimm-lab shape: start -> s_1 -> s_2, budget 3.
	local function special_layout()
		return {
			name = "test_special",
			talent_points = 3,
			nodes = {
				{ widget_name = "s_start", talent = "test_activation", type = "start", cost = 0, parents = {} },
				{ widget_name = "s_1", talent = "test_stimm_1", cost = 1, parents = { "s_start" } },
				{ widget_name = "s_2", talent = "test_stimm_2", cost = 2, parents = { "s_1" } },
			},
		}
	end

	it("checks specialization talents against their own tree and budget", function()
		local errors, cost, special_cost = ProfileTalentCheck.check_template(
			"t",
			{ test_c = 1, test_d = 1, test_stimm_1 = 1, test_stimm_2 = 1 },
			layout(),
			special_layout()
		)
		assert.same({ "t: talents cost 4 points, test_tree has 3" }, errors)
		assert.equals(4, cost)
		assert.equals(3, special_cost)
	end)

	it("flags a specialization talent whose parent is not chosen", function()
		local errors =
			ProfileTalentCheck.check_template("t", { test_a = 1, test_stimm_2 = 1 }, layout(), special_layout())
		assert.same({ "t: talent test_stimm_2 is unreachable from the start node" }, errors)
	end)

	it("reads the templates and the archetype's layout from the source checkouts", function()
		local repo_root, decompile_root = make_root(), make_root()
		write_file(
			repo_root,
			"scripts/mods/BetterBots/bot_profile_templates.lua",
			"return { DEFAULT_PROFILE_TEMPLATES = { test_build = { archetype = 'test', "
				.. "talents = { test_a = 1, stale_talent = 1 } } } }"
		)
		write_file(
			decompile_root,
			"scripts/settings/archetype/archetypes/test_archetype.lua",
			'local archetype = {\n\ttalent_layout_file_path = "scripts/ui/test_tree",\n}\nreturn archetype\n'
		)
		write_file(
			decompile_root,
			"scripts/ui/test_tree.lua",
			"\239\187\191return { name = 'test_tree', talent_points = 30, nodes = { "
				.. "{ widget_name = 's', type = 'start', cost = 0, parents = {} }, "
				.. "{ widget_name = 'a', talent = 'test_a', cost = 1, parents = { 's' } } } }"
		)

		local errors = ProfileTalentCheck.run(repo_root, decompile_root)

		os.execute("rm -rf '" .. repo_root .. "' '" .. decompile_root .. "'")
		assert.same({ "test_build: talent stale_talent is not in test_tree" }, errors)
	end)
end)

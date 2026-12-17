local ProfileTemplateCheck = dofile("scripts/profile_template_check.lua")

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

-- Talent definitions in the decompiled layout: a stance on the ability node, a blitz
-- node that only buffs the grenade, and the archetype's base grenade.
local TALENTS_SOURCE = [[
local archetype_talents = {
	archetype = "test",
	talents = {
		test_stance_talent = {
			player_ability = {
				ability = PlayerAbilities.test_stance,
			},
		},
		test_grenade_buff = {
			passive = {
				buff_template_name = "test_grenade_buff",
			},
		},
		test_base_grenade = {
			player_ability = {
				ability = PlayerAbilities.test_grenade,
			},
		},
	},
}
]]

local function ability_archetype(stance_template)
	return {
		main = {
			name = "test_tree",
			nodes = {
				{ widget_name = "s", type = "start", parents = {} },
				{ widget_name = "a", talent = "test_stance_talent", type = "ability", parents = { "s" } },
				{ widget_name = "t", talent = "test_grenade_buff", type = "tactical", parents = { "s" } },
			},
		},
		talents_source = TALENTS_SOURCE,
		abilities = { test_stance = { ability_template = stance_template }, test_grenade = {} },
		base_talents = { ["combat ability"] = "test_base_stance", blitz = "test_base_grenade" },
	}
end

-- Sisters Novitiate shape: every ability node offers both slots
-- (dauntless_tree.lua:41-262), and the template names the one each pick takes.
local function choice_archetype()
	local archetype = ability_archetype("test_stance_template")
	local choices = { { target_slot = "slot_combat_ability" }, { target_slot = "slot_grenade_ability" } }
	archetype.main.nodes = {
		{ widget_name = "s", type = "start", parents = {} },
		{ widget_name = "a", talent = "test_stance_talent", type = "ability_choice", choices = choices },
		{ widget_name = "g", talent = "test_base_grenade", type = "ability_choice", choices = choices },
	}
	return archetype
end

local CHOICE_PICKS = { test_stance_talent = 1, test_base_grenade = 1 }
local CHOICE_RULES = { template = { test_stance_template = true }, item = {}, grenade = { test_grenade = true } }

local PICKS = { test_stance_talent = 1, test_grenade_buff = 1 }

describe("profile_template_check", function()
	it("accepts a reachable build within budget", function()
		local errors, cost = ProfileTemplateCheck.check_template("t", { test_a = 1, test_b = 1 }, layout())
		assert.same({}, errors)
		assert.equals(2, cost)
	end)

	it("flags a talent the tree no longer has", function()
		local errors =
			ProfileTemplateCheck.check_template("t", { test_a = 1, base_stat_removed_in_rework = 1 }, layout())
		assert.same({ "t: talent base_stat_removed_in_rework is not in test_tree" }, errors)
	end)

	it("flags a node whose path to the start node is not chosen", function()
		local errors = ProfileTemplateCheck.check_template("t", { test_b = 1 }, layout())
		assert.same({ "t: talent test_b is unreachable from the start node" }, errors)
	end)

	it("flags two picks from one exclusive group", function()
		local errors = ProfileTemplateCheck.check_template("t", { test_a = 1, test_b = 1, test_c = 1 }, layout())
		assert.same({ "t: talents test_b and test_c share exclusive group keystone" }, errors)
	end)

	it("flags builds over the tree's talent points", function()
		-- dauntless_tree.lua (1.14.1) carries only node_points.
		local node_points_only = layout()
		node_points_only.talent_points = nil
		node_points_only.node_points = 3
		for _, tree in ipairs({ layout(), node_points_only }) do
			local errors = ProfileTemplateCheck.check_template("t", { test_c = 1, test_d = 1 }, tree)
			assert.same({ "t: talents cost 4 points, test_tree has 3" }, errors)
		end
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
		local errors, cost, special_cost = ProfileTemplateCheck.check_template(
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
			ProfileTemplateCheck.check_template("t", { test_a = 1, test_stimm_2 = 1 }, layout(), special_layout())
		assert.same({ "t: talent test_stimm_2 is unreachable from the start node" }, errors)
	end)

	it("accepts the picked ability and the base blitz a buff-only pick keeps", function()
		local rules = { template = { test_stance_template = true }, item = {}, grenade = { test_grenade = true } }
		assert.same(
			{},
			ProfileTemplateCheck.check_abilities("t", PICKS, ability_archetype("test_stance_template"), rules)
		)
	end)

	it("flags picked and base abilities BetterBots has no rules for", function()
		-- A patch moved the stance to a new template, and the base grenade lost its rules.
		local rules = { template = { test_stance_template = true }, item = {}, grenade = {} }
		local errors = ProfileTemplateCheck.check_abilities("t", PICKS, ability_archetype("test_stance_v2"), rules)
		assert.same({
			"t: combat ability test_stance (talent test_stance_talent, template test_stance_v2) has no BetterBots rules",
			"t: blitz test_grenade (talent test_base_grenade, template nil) has no BetterBots rules",
		}, errors)
	end)

	it("checks each ability choice against the rules of the slot it takes", function()
		local slots = { test_stance_talent = "slot_combat_ability", test_base_grenade = "slot_grenade_ability" }
		assert.same(
			{},
			ProfileTemplateCheck.check_abilities("t", CHOICE_PICKS, choice_archetype(), CHOICE_RULES, slots)
		)

		slots = { test_stance_talent = "slot_grenade_ability", test_base_grenade = "slot_combat_ability" }
		assert.same({
			"t: combat ability test_grenade (talent test_base_grenade, template nil) has no BetterBots rules",
			"t: blitz test_stance (talent test_stance_talent, template test_stance_template) has no BetterBots rules",
		}, ProfileTemplateCheck.check_abilities("t", CHOICE_PICKS, choice_archetype(), CHOICE_RULES, slots))
	end)

	it("flags ability choices without one slot each and stray talent_slots entries", function()
		local errors = ProfileTemplateCheck.check_abilities("t", CHOICE_PICKS, choice_archetype(), CHOICE_RULES, {
			test_stance_talent = "slot_primary",
			test_grenade_buff = "slot_grenade_ability",
		})
		assert.same({
			"t: ability choice test_base_grenade needs a talent_slots entry naming one of its slots (has nil)",
			"t: ability choice test_stance_talent needs a talent_slots entry naming one of its slots (has slot_primary)",
			"t: talent_slots names test_grenade_buff, which is no picked ability choice",
			"t: no pick or base talent grants a combat ability",
		}, errors)

		errors = ProfileTemplateCheck.check_abilities("t", CHOICE_PICKS, choice_archetype(), CHOICE_RULES, {
			test_stance_talent = "slot_combat_ability",
			test_base_grenade = "slot_combat_ability",
		})
		assert.same({
			"t: combat ability test_grenade (talent test_base_grenade, template nil) has no BetterBots rules",
			"t: ability choices test_base_grenade and test_stance_talent both take slot_combat_ability",
		}, errors)
	end)

	it("flags a loadout weapon the registry no longer lists", function()
		local errors = ProfileTemplateCheck.check_weapons("t", {
			slot_primary = "content/items/weapons/player/melee/powersword_p1_m2",
			slot_secondary = "content/items/weapons/player/ranged/plasmagun_p1_m1",
		}, 'local template_names = {\n\t"powersword_p1_m2",\n}\n')
		assert.same({ "t: slot_secondary weapon plasmagun_p1_m1 is not a registered weapon template" }, errors)
	end)

	it("flags item ids the catalog lacks, with their key path", function()
		local weapon = "content/items/weapons/player/melee/powersword_p1_m2"
		local blessing = "content/items/traits/bespoke_powersword_p1/removed_blessing"
		local errors, count = ProfileTemplateCheck.check_item_ids("templates", {
			veteran = {
				loadout = { slot_primary = weapon },
				weapon_overrides = { slot_primary = { traits = { { id = blessing, rarity = 4 } } } },
			},
		}, { [weapon] = true })
		assert.same({
			"templates.veteran.weapon_overrides.slot_primary.traits.1.id: "
				.. blessing
				.. " is not in the item catalog",
		}, errors)
		assert.equals(2, count)
	end)

	it("flags talents BetterBots keys behavior on that no build can have", function()
		local source = table.concat({
			'local DURATION_TALENT = "test_base_dash"',
			"local function _has_talent(context, talent_name)",
			"\treturn context.talents[talent_name] ~= nil",
			"end",
			'local a = _has_talent(context, "test_a") or _has_talent(context, "gone_talent")',
			"local b = _has_talent(context, DURATION_TALENT)",
			"local c = talents and talents.removed_keystone ~= nil",
			"local d = _has_talent(context, name)",
		}, "\n")
		local errors = ProfileTemplateCheck.check_talent_references("m.lua", source, {
			test_a = true,
			test_base_dash = true,
		})
		assert.same({
			"m.lua:5: talent gone_talent is on no talent tree and is no archetype base talent",
			"m.lua:7: talent removed_keystone is on no talent tree and is no archetype base talent",
			"m.lua:8: cannot resolve the talent name name",
		}, errors)
	end)

	it("checks talent names passed through module helpers that forward them to a talent lookup", function()
		local source = table.concat({
			'local CARAPACE = "test_carapace"',
			"local function _talent_rule(context, talent_name)",
			"\tif not _enabled() then",
			"\t\treturn false",
			"\tend",
			"\treturn context.talents[talent_name] ~= nil",
			"end",
			"local function _gated(context, talent_name)",
			"\treturn _has_talent(context, talent_name)",
			"end",
			'local a = _talent_rule(context, CARAPACE) and _talent_rule(context, "typo_talent")',
			'local b = _gated(context, "test_a") and not my_has_talent(context, "not_a_lookup")',
			"local c = _gated(context, other_name)",
		}, "\n")
		local errors = ProfileTemplateCheck.check_talent_references("m.lua", source, {
			test_a = true,
			test_carapace = true,
		})
		assert.same({
			"m.lua:11: talent typo_talent is on no talent tree and is no archetype base talent",
			"m.lua:13: cannot resolve the talent name other_name",
		}, errors, "a talent name only reaches the lookup through a helper, so the helper call must be checked")
	end)

	it("reads templates, rules, source files and catalog from their checkouts", function()
		local repo_root, decompile_root, catalog_root = make_root(), make_root(), make_root()
		write_file(
			repo_root,
			"scripts/mods/BetterBots/bot_profile_templates.lua",
			"local M = { DEFAULT_PROFILE_TEMPLATES = { test_build = { archetype = 'test', "
				.. "loadout = { slot_primary = 'content/items/weapons/player/melee/gone_p1_m1' }, "
				.. "talents = { test_a = 1, stale_talent = 1 } } } } "
				.. "function M.load() return M end return M"
		)
		for _, suffix in ipairs(ProfileTemplateCheck.HEURISTICS_MODULES) do
			write_file(repo_root, "scripts/mods/BetterBots/heuristics_" .. suffix .. ".lua", "return {}")
		end
		write_file(
			repo_root,
			"scripts/mods/BetterBots/heuristics_ogryn.lua",
			"return { f = function(context) return _has_talent(context, 'test_a') "
				.. 'or _has_talent(context, "test_base_grenade") or _has_talent(context, "stale_rule_talent") end }'
		)
		write_file(
			repo_root,
			"scripts/mods/BetterBots/heuristics_grenade.lua",
			"return { grenade_heuristics = { test_grenade = function() end } }"
		)
		write_file(
			repo_root,
			"scripts/mods/BetterBots/outfit_tiers.lua",
			"return { TIERS = { test = { starter = { default = { slot_gear_head = "
				.. "'content/items/characters/player/human/gear_head/gone_head' } } } }, BODY = {} }"
		)
		write_file(
			decompile_root,
			"scripts/settings/archetype/archetypes/test_archetype.lua",
			'local archetype = {\n\ttalent_layout_file_path = "scripts/ui/test_tree",\n\tbase_talents = {\n'
				.. '\t\ttest_base_dash = {\n\t\t\ttarget_slot = "slot_combat_ability",\n\t\t\ttier = 1,\n\t\t},\n'
				.. '\t\ttest_base_grenade = {\n\t\t\ttarget_slot = "slot_grenade_ability",\n\t\t\ttier = 1,\n\t\t},\n'
				.. "\t},\n}\nreturn archetype\n"
		)
		write_file(
			decompile_root,
			"scripts/ui/test_tree.lua",
			"\239\187\191return { name = 'test_tree', talent_points = 30, nodes = { "
				.. "{ widget_name = 's', type = 'start', cost = 0, parents = {} }, "
				.. "{ widget_name = 'a', talent = 'test_a', cost = 1, parents = { 's' } } } }"
		)
		write_file(
			decompile_root,
			"scripts/settings/ability/archetype_talents/talents/test_talents.lua",
			[[
local talents = {
	talents = {
		test_base_dash = {
			player_ability = {
				ability = PlayerAbilities.test_dash,
			},
		},
		test_base_grenade = {
			player_ability = {
				ability = PlayerAbilities.test_grenade,
			},
		},
	},
}
]]
		)
		-- Ability files require settings modules, do arithmetic on them and clone tables.
		write_file(
			decompile_root,
			"scripts/settings/ability/player_abilities/abilities/test_abilities.lua",
			'local TalentSettings = require("scripts/settings/talent/talent_settings")\n'
				.. 'local base = { ability_template = "test_dash_template", cooldown = TalentSettings.test.cooldown * 2 }\n'
				.. "local abilities = { test_grenade = {} }\n"
				.. "abilities.test_dash = table.clone(base)\nreturn abilities\n"
		)
		write_file(
			decompile_root,
			"scripts/settings/equipment/weapon_templates/weapon_templates.lua",
			'local template_names = {\n\t"kept_p1_m1",\n}\n'
		)
		write_file(
			catalog_root,
			"catalog.json",
			'{"catalog_version":"1","items":{"content/items/weapons/player/melee/gone_p1_m1":{"name":"x"}}}\n'
		)

		local errors = ProfileTemplateCheck.run(repo_root, decompile_root, catalog_root .. "/catalog.json")

		os.execute("rm -rf '" .. repo_root .. "' '" .. decompile_root .. "' '" .. catalog_root .. "'")
		assert.same({
			"test_build: talent stale_talent is not in test_tree",
			"test_build: combat ability test_dash (talent test_base_dash, template test_dash_template) has no BetterBots rules",
			"test_build: slot_primary weapon gone_p1_m1 is not a registered weapon template",
			"heuristics_ogryn.lua:1: talent stale_rule_talent is on no talent tree and is no archetype base talent",
			"outfit_tiers.TIERS.test.starter.default.slot_gear_head: "
				.. "content/items/characters/player/human/gear_head/gone_head is not in the item catalog",
		}, errors)
	end)
end)

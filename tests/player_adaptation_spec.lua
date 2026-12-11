-- player_adaptation_spec.lua — player snapshot, weapon power mapping and talent pruning (#122)

local PlayerAdaptation = dofile("scripts/mods/BetterBots/player_adaptation.lua")
local ProfileTemplateCheck = dofile("scripts/profile_template_check.lua")

-- Item instance shapes: base_stats / baseItemLevel / item_type (utilities/items.lua:661-700),
-- traits and perks as { id, rarity, value } (items.lua:1682-1724).
local function weapon_item(stat_value, traits, perks)
	local base_stats = {}
	for i = 1, 5 do
		base_stats[i] = { name = "stat_" .. i, value = stat_value }
	end
	return {
		item_type = "WEAPON_MELEE",
		base_stats = base_stats,
		traits = traits or {},
		perks = perks or {},
	}
end

local function human_profile()
	return {
		current_level = 12,
		talent_points = 12,
		archetype = { name = "zealot" },
		loadout = {
			slot_primary = weapon_item(0.6, { { id = "trait_a", rarity = 2, value = 1 } }, {
				{ id = "perk_a", rarity = 1, value = 1 },
				{ id = "perk_b", rarity = 3, value = 1 },
			}),
			slot_secondary = {
				item_type = "WEAPON_RANGED",
				baseItemLevel = 260,
				traits = {},
				perks = { { id = "perk_c", rarity = 2, value = 1 } },
			},
			slot_attachment_2 = {
				item_type = "GADGET",
				baseItemLevel = 60,
				traits = { { id = "gadget_trait", rarity = 1, value = 0.17 } },
				perks = {
					{ id = "gadget_perk_a", rarity = 2, value = 0.1 },
					{ id = "gadget_perk_b", rarity = 4, value = 0.1 },
				},
			},
		},
	}
end

-- Synthetic tree in the talent_builder_view/layouts/*_tree.lua shape:
--
--            S (start)
--          /   \
--         A     B
--        / \   / \
--       C   \ /   E
--   (ability) I    |
--       |         F (aura, exclusive with G)
--       D (ability_modifier)
--       |
--       H (keystone)
local function node(widget, talent, node_type, parents, y, group)
	return {
		widget_name = widget,
		talent = talent,
		type = node_type,
		cost = node_type == "start" and 0 or 1,
		max_points = 1,
		parents = parents,
		y = y,
		requirements = {
			all_parents_chosen = false,
			children_unlock_points = node_type == "start" and 0 or 1,
			min_points_spent = 0,
			exclusive_group = group,
		},
	}
end

local LAYOUT = {
	name = "test_tree",
	talent_points = 30,
	node_points = 30,
	nodes = {
		node("node_s", "t_start", "start", {}, 0),
		node("node_a", "t_a", "default", { "node_s" }, 100),
		node("node_b", "t_b", "default", { "node_s" }, 100),
		node("node_c", "t_c", "ability", { "node_a" }, 200),
		node("node_i", "t_i", "default", { "node_a", "node_b" }, 200),
		node("node_e", "t_e", "default", { "node_b" }, 200),
		node("node_d", "t_d", "ability_modifier", { "node_c" }, 300),
		node("node_f", "t_f", "aura", { "node_e" }, 300, "aura_1"),
		node("node_g", "t_g", "aura", { "node_e" }, 300, "aura_1"),
		node("node_h", "t_h", "keystone", { "node_d" }, 400),
	},
}

local BUILD = { t_a = 1, t_b = 1, t_c = 1, t_d = 1, t_e = 1, t_f = 1, t_h = 1, t_i = 1 }

local function sorted_names(map)
	local names = {}
	for name in pairs(map) do
		names[#names + 1] = name
	end
	table.sort(names)
	return names
end

local function cost_of(talents)
	local cost = 0
	for _, n in ipairs(LAYOUT.nodes) do
		if talents[n.talent] then
			cost = cost + n.cost
		end
	end
	return cost
end

describe("player_adaptation", function()
	describe("weapon power", function()
		it("inverts the bot power formula for every Omnissiah step", function()
			for power = 0, 500, 10 do
				-- bot_profiles: total_stat_points = power / 10 * 6 + 80, baseItemLevel rounds it.
				local rating = math.floor(power / 10 * 6 + 80 + 0.5)
				assert.equals(power, PlayerAdaptation.power_from_stats_rating(rating))
			end
		end)

		it("floors like Items.expertise_level and clamps to 0..500", function()
			assert.equals(360, PlayerAdaptation.power_from_stats_rating(300))
			assert.equals(0, PlayerAdaptation.power_from_stats_rating(50))
			assert.equals(500, PlayerAdaptation.power_from_stats_rating(500))
			assert.is_nil(PlayerAdaptation.power_from_stats_rating(nil))
		end)

		it("reads base_stats first and baseItemLevel otherwise", function()
			assert.equals(360, PlayerAdaptation.weapon_power(weapon_item(0.6)))
			assert.equals(300, PlayerAdaptation.weapon_power({ item_type = "WEAPON_RANGED", baseItemLevel = 260 }))
			assert.is_nil(PlayerAdaptation.weapon_power({ item_type = "WEAPON_RANGED" }))
		end)
	end)

	describe("snapshot", function()
		it("parses level, talent points and per-slot gear from a human profile", function()
			local snapshot = PlayerAdaptation.snapshot_from_profile(human_profile())

			assert.equals(12, snapshot.level)
			assert.equals(12, snapshot.talent_points)
			assert.equals("zealot", snapshot.archetype_name)
			assert.same({
				power = 360,
				traits = { count = 1, max_rank = 2 },
				perks = { count = 2, max_rank = 3 },
			}, snapshot.slots.slot_primary)
			assert.same({
				power = 300,
				traits = { count = 0 },
				perks = { count = 1, max_rank = 2 },
			}, snapshot.slots.slot_secondary)
			assert.is_nil(snapshot.slots.slot_attachment_1)
			assert.same({
				traits = { count = 1, max_rank = 1 },
				perks = { count = 2, max_rank = 4 },
			}, snapshot.slots.slot_attachment_2)
		end)

		it("falls back to the level when talent points are missing or zero", function()
			local profile = human_profile()
			profile.talent_points = nil
			assert.equals(12, PlayerAdaptation.snapshot_from_profile(profile).talent_points)
			profile.talent_points = 0
			assert.equals(12, PlayerAdaptation.snapshot_from_profile(profile).talent_points)
		end)

		it("returns nil without a level", function()
			local profile = human_profile()
			profile.current_level = nil
			assert.is_nil(PlayerAdaptation.snapshot_from_profile(profile))
			assert.is_nil(PlayerAdaptation.snapshot_from_profile(nil))
		end)

		it("reads the local player through PlayerManager.local_player(1):profile()", function()
			local saved_managers = rawget(_G, "Managers")
			local requested_ids = {}
			local profile = human_profile()
			-- PlayerManager.local_player (player_manager.lua:490), HumanPlayer.profile
			-- (human_player.lua:127-129).
			local player = {
				profile = function()
					return profile
				end,
			}
			rawset(_G, "Managers", {
				player = {
					local_player = function(_, local_player_id)
						requested_ids[#requested_ids + 1] = local_player_id
						return player
					end,
				},
			})

			local ok, err = pcall(function()
				assert.equals(12, PlayerAdaptation.snapshot().level)
				assert.same({ 1 }, requested_ids)

				profile = nil
				assert.is_nil(PlayerAdaptation.snapshot())
			end)

			rawset(_G, "Managers", saved_managers)
			assert.is_true(ok, err)
		end)
	end)

	describe("gear caps", function()
		local snapshot = PlayerAdaptation.snapshot_from_profile(human_profile())

		it("takes weapon power from the same slot only", function()
			assert.equals(360, PlayerAdaptation.weapon_power_for_slot(snapshot, "slot_primary"))
			assert.equals(300, PlayerAdaptation.weapon_power_for_slot(snapshot, "slot_secondary"))

			local one_weapon = PlayerAdaptation.snapshot_from_profile(human_profile())
			one_weapon.slots.slot_secondary = nil
			assert.is_nil(PlayerAdaptation.weapon_power_for_slot(one_weapon, "slot_secondary"))
		end)

		it("caps a slot at what the player's same slot carries", function()
			assert.same({
				traits = { count = 1, max_rank = 1 },
				perks = { count = 2, max_rank = 4 },
			}, PlayerAdaptation.override_caps_for_slot(snapshot, "slot_attachment_2"))
		end)

		it("returns no caps for a slot the player leaves empty", function()
			assert.is_nil(PlayerAdaptation.override_caps_for_slot(snapshot, "slot_attachment_1"))
			assert.is_nil(PlayerAdaptation.override_caps_for_slot(snapshot, "slot_attachment_3"))
		end)

		it("keeps template order and clamps ranks", function()
			local entries = {
				{ id = "first", rarity = 4, value = 1 },
				{ id = "second", rarity = 1, value = 1 },
				{ id = "third", rarity = 4, value = 1 },
			}
			assert.same({
				{ id = "first", rarity = 2, value = 1 },
				{ id = "second", rarity = 1, value = 1 },
			}, PlayerAdaptation.trim_entries(entries, { count = 2, max_rank = 2 }))
			assert.equals(4, entries[1].rarity, "template entries stay untouched")
		end)
	end)

	describe("prune_talents", function()
		it("returns the build unchanged when it fits the budget", function()
			local kept, info = PlayerAdaptation.prune_talents(LAYOUT, BUILD, 30)
			assert.same(BUILD, kept)
			assert.equals(8, info.kept)
			assert.equals(8, info.total)
			assert.equals(8, info.cost)
		end)

		-- Sisters Novitiate ability nodes are ability_choice nodes (dauntless_tree.lua:41-262).
		for _, ability_type in ipairs({ "ability", "ability_choice" }) do
			it("drops the farthest unprotected picks first and keeps " .. ability_type .. " and aura paths", function()
				local layout = { name = LAYOUT.name, talent_points = 30, node_points = 30, nodes = {} }
				for i, n in ipairs(LAYOUT.nodes) do
					layout.nodes[i] = n.widget_name == "node_c"
							and node("node_c", "t_c", ability_type, { "node_a" }, 200)
						or n
				end
				local kept, info = PlayerAdaptation.prune_talents(layout, BUILD, 5)
				assert.same({ "t_a", "t_b", "t_c", "t_e", "t_f" }, sorted_names(kept))
				assert.same({ "t_h", "t_d", "t_i" }, info.removed)
				assert.equals(5, info.cost)
			end)
		end

		it("gives up the deepest protected node once both paths no longer fit", function()
			local kept = PlayerAdaptation.prune_talents(LAYOUT, BUILD, 3)
			assert.same({ "t_a", "t_b", "t_c" }, sorted_names(kept))

			kept = PlayerAdaptation.prune_talents(LAYOUT, BUILD, 2)
			assert.same({ "t_a", "t_c" }, sorted_names(kept))
		end)

		it("leaves a valid build for every budget", function()
			for budget = 0, 8 do
				local kept, info = PlayerAdaptation.prune_talents(LAYOUT, BUILD, budget)
				local errors = ProfileTemplateCheck.check_template("budget_" .. budget, kept, LAYOUT)
				assert.same({}, errors, "budget " .. budget)
				assert.is_true(cost_of(kept) <= budget, "budget " .. budget)
				assert.equals(cost_of(kept), info.cost)
			end
		end)

		it("is deterministic across input orders", function()
			local reversed = {}
			local names = sorted_names(BUILD)
			for i = #names, 1, -1 do
				reversed[names[i]] = BUILD[names[i]]
			end
			for budget = 0, 8 do
				local a = PlayerAdaptation.prune_talents(LAYOUT, BUILD, budget)
				local b = PlayerAdaptation.prune_talents(LAYOUT, reversed, budget)
				assert.same(sorted_names(a), sorted_names(b))
			end
		end)

		it("drops picks with no path to the start node before anything else", function()
			local build = { t_a = 1, t_c = 1, t_g_child = 1 }
			local layout = { name = "orphan_tree", talent_points = 30, nodes = {} }
			for i, n in ipairs(LAYOUT.nodes) do
				layout.nodes[i] = n
			end
			layout.nodes[#layout.nodes + 1] = node("node_orphan", "t_g_child", "default", { "node_g" }, 50)

			local kept, info = PlayerAdaptation.prune_talents(layout, build, 2)
			assert.same({ "t_a", "t_c" }, sorted_names(kept))
			assert.same({ "t_g_child" }, info.removed)
		end)

		it("passes talents from other trees through", function()
			local build = { t_a = 1, t_c = 1, t_e = 1, stimm_talent = 1 }
			local kept, info = PlayerAdaptation.prune_talents(LAYOUT, build, 1)
			assert.equals(1, kept.stimm_talent)
			assert.equals(1, kept.t_a)
			assert.is_nil(kept.t_c)
			assert.equals(3, info.total)
		end)

		it("keeps every parent of an all_parents_chosen node while the node stays", function()
			local layout = {
				name = "all_parents_tree",
				talent_points = 30,
				nodes = {
					node("node_s", "t_start", "start", {}, 0),
					node("node_a", "t_a", "default", { "node_s" }, 100),
					node("node_b", "t_b", "default", { "node_s" }, 100),
					node("node_j", "t_j", "aura", { "node_a", "node_b" }, 200),
					node("node_k", "t_k", "default", { "node_s" }, 100),
				},
			}
			layout.nodes[4].requirements.all_parents_chosen = true

			local kept = PlayerAdaptation.prune_talents(layout, { t_a = 1, t_b = 1, t_j = 1, t_k = 1 }, 3)
			assert.same({ "t_a", "t_b", "t_j" }, sorted_names(kept))
		end)
	end)
end)

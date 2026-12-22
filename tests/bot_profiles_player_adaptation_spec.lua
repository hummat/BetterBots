-- bot_profiles: player adaptation (#122). Fixtures live in bot_profiles_helper.lua.
local H = require("tests.bot_profiles_helper")
local engine_profile_parser = H.engine_profile_parser
local fake_archetype = H.fake_archetype
local mock_mod = H.mock_mod
local BotProfiles = H.BotProfiles
local all_expected_curio_defs = H.all_expected_curio_defs
local S = H.state

describe("bot_profiles", function()
	before_each(function()
		S.mock_settings = {}
		S.debug_logs = {}
		S.echo_messages = {}
		S.debug_enabled_result = false
		BotProfiles.reset()
	end)

	describe("player adaptation (#122)", function()
		local LAYOUT_PATH = "test/adapt_tree"
		local PRIMARY_ID = "content/items/weapons/player/melee/chainsword_p1_m1"
		local SECONDARY_ID = "content/items/weapons/player/ranged/autopistol_p1_m1"
		local CURIO_ID = "content/items/gadgets/defensive_gadget_11"

		-- talent_builder_view/layouts/*_tree.lua shape: start -> A -> C (ability), start -> E -> F (aura).
		local function layout_node(widget, talent, node_type, parents, y)
			return {
				widget_name = widget,
				talent = talent,
				type = node_type,
				cost = node_type == "start" and 0 or 1,
				max_points = 1,
				parents = parents,
				y = y,
				requirements = { all_parents_chosen = false, min_points_spent = 0 },
			}
		end
		local ADAPT_LAYOUT = {
			name = "adapt_tree",
			talent_points = 30,
			node_points = 30,
			nodes = {
				layout_node("node_s", "adapt_start", "start", {}, 0),
				layout_node("node_a", "adapt_a", "default", { "node_s" }, 100),
				layout_node("node_c", "adapt_c", "ability", { "node_a" }, 200),
				layout_node("node_e", "adapt_e", "default", { "node_s" }, 100),
				layout_node("node_f", "adapt_f", "aura", { "node_e" }, 300),
			},
		}
		ADAPT_LAYOUT.nodes[3].target_slot = "slot_combat_ability"

		local function entries(prefix, count)
			local list = {}
			for i = 1, count do
				list[i] = { id = prefix .. i, rarity = 4 }
			end
			return list
		end

		local TEMPLATES = {
			DEFAULT_PROFILE_TEMPLATES = {
				adapt_test = {
					archetype = "zealot",
					current_level = 30,
					gender = "male",
					selected_voice = "zealot_male_a",
					loadout = { slot_primary = PRIMARY_ID, slot_secondary = SECONDARY_ID },
					bot_gestalts = { melee = "linesman", ranged = "killshot" },
					talents = { adapt_a = 1, adapt_c = 1, adapt_e = 1, adapt_f = 1 },
					weapon_overrides = {
						slot_primary = { traits = entries("primary_trait_", 2), perks = entries("primary_perk_", 2) },
						slot_secondary = {
							traits = entries("secondary_trait_", 2),
							perks = entries("secondary_perk_", 2),
						},
					},
					curios = {
						{
							name = "curio",
							master_item_id = CURIO_ID,
							traits = entries("curio_trait_", 1),
							perks = entries("curio_perk_", 2),
						},
					},
					cosmetic_overrides = {
						slot_gear_head = "endgame_head",
						slot_gear_upperbody = "endgame_upperbody",
						slot_body_arms = "template_arms",
					},
				},
			},
		}
		-- The same build on a DLC class, for the random slot gate.
		local dlc_template = {}
		for key, value in pairs(TEMPLATES.DEFAULT_PROFILE_TEMPLATES.adapt_test) do
			dlc_template[key] = value
		end
		dlc_template.archetype = "cryptic"
		TEMPLATES.DEFAULT_PROFILE_TEMPLATES.adapt_test_dlc = dlc_template

		-- A level 3 human with a power 360 primary (1 blessing rank 2, 2 perks up to rank 3),
		-- a power 300 secondary (no blessing, 1 perk rank 2) and no curios. Item shapes from
		-- utilities/items.lua:661-700 and 1682-1724.
		local function low_level_human()
			local base_stats = {}
			for i = 1, 5 do
				base_stats[i] = { name = "stat_" .. i, value = 0.6 }
			end
			return {
				current_level = 3,
				talent_points = 3,
				archetype = { name = "veteran" },
				loadout = {
					slot_primary = {
						item_type = "WEAPON_MELEE",
						base_stats = base_stats,
						traits = { { id = "h_trait", rarity = 2, value = 1 } },
						perks = {
							{ id = "h_perk_1", rarity = 1, value = 1 },
							{ id = "h_perk_2", rarity = 3, value = 1 },
						},
					},
					slot_secondary = {
						item_type = "WEAPON_RANGED",
						baseItemLevel = 260,
						traits = {},
						perks = { { id = "h_perk_3", rarity = 2, value = 1 } },
					},
				},
			}
		end

		-- Resolves slot 1 to adapt_test and returns the swapped profile plus the overrides each
		-- get_item_instance call received, keyed by slot.
		local function resolve(opts)
			local saved_require = require
			local saved_managers = rawget(_G, "Managers")
			local result = { instances = {}, outfit_calls = {}, local_player_calls = 0 }

			local ok, err = pcall(function()
				local zealot = fake_archetype("zealot", "human")
				zealot.talent_layout_file_path = LAYOUT_PATH
				-- cryptic_archetype.lua:26 breed, :45 requires_dlc.
				local cryptic = fake_archetype("cryptic", "cryptic")
				cryptic.talent_layout_file_path = LAYOUT_PATH
				cryptic.requires_dlc = "cryptic"
				local fake_archetypes = { zealot = zealot, cryptic = cryptic }
				local definitions = all_expected_curio_defs()
				for _, overrides in pairs(TEMPLATES.DEFAULT_PROFILE_TEMPLATES.adapt_test.weapon_overrides) do
					for _, entry in ipairs(overrides.traits) do
						definitions[entry.id] = { id = entry.id }
					end
					for _, entry in ipairs(overrides.perks) do
						definitions[entry.id] = { id = entry.id }
					end
				end

				rawset(_G, "require", function(modname)
					if modname == "scripts/backend/master_items" then
						return {
							get_cached = function()
								return definitions
							end,
							get_item_or_fallback = function(item_id)
								return { name = item_id }
							end,
							get_item_instance = function(gear)
								result.instances[gear.slots[1]] = gear.masterDataInstance.overrides
								return { name = gear.masterDataInstance.id }
							end,
						}
					end
					if modname == "scripts/utilities/local_profile_backend_parser" then
						return engine_profile_parser
					end
					if modname == "scripts/settings/archetype/archetypes" then
						return fake_archetypes
					end
					if modname == "scripts/settings/equipment/weapon_templates/weapon_templates" then
						local five_stats = { s1 = {}, s2 = {}, s3 = {}, s4 = {}, s5 = {} }
						return {
							chainsword_p1_m1 = { base_stats = five_stats },
							autopistol_p1_m1 = { base_stats = five_stats },
						}
					end
					if modname == LAYOUT_PATH then
						return ADAPT_LAYOUT
					end
					return saved_require(modname)
				end)

				local human = opts.human
				-- PlayerManager.local_player (player_manager.lua:490), HumanPlayer.profile
				-- (human_player.lua:127-129).
				rawset(_G, "Managers", {
					player = {
						local_player = function()
							result.local_player_calls = result.local_player_calls + 1
							return {
								profile = function()
									return human
								end,
							}
						end,
					},
				})

				local deps = {
					mod = mock_mod,
					debug_log = function(key, fixed_t, message, interval, level)
						S.debug_logs[#S.debug_logs + 1] =
							{ key = key, fixed_t = fixed_t, message = message, interval = interval, level = level }
					end,
					debug_enabled = function()
						return S.debug_enabled_result
					end,
					profile_templates = TEMPLATES,
				}
				if not opts.without_adaptation_deps then
					local progression = opts.progression or {}
					deps.player_adaptation = dofile("scripts/mods/BetterBots/player_adaptation.lua")
					deps.bot_progression = function()
						return {
							level = progression.level or "max",
							fixed_level = progression.fixed_level,
							outfit = progression.outfit or "endgame",
							gear = progression.gear or "auto",
						}
					end
					-- outfit_tiers.lua contract: overrides_for and body_overrides_for
					-- (archetype, gender, tier) -> table|nil; tier_for_level(level|nil) -> tier.
					deps.outfit_tiers = {
						tier_for_level = function(level)
							return level and level < 10 and "starter" or "endgame"
						end,
						overrides_for = function(archetype_name, gender, tier)
							result.outfit_calls[#result.outfit_calls + 1] = { archetype_name, gender, tier }
							return tier == "starter"
									and { slot_gear_head = "starter_head", slot_gear_upperbody = "starter_upperbody" }
								or nil
						end,
						body_overrides_for = function(_, _, tier)
							return tier == "starter" and { slot_body_arms = "starter_arms" } or nil
						end,
					}
				end

				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init(deps)
				Profiles.reset()
				S.mock_settings.bot_slot_1_profile = opts.slot or "adapt_test"

				local profile, swapped = Profiles.resolve_profile({ archetype = "veteran", loadout = {}, talents = {} })
				assert.is_true(swapped)
				result.profile = profile
			end)

			rawset(_G, "require", saved_require)
			rawset(_G, "Managers", saved_managers)
			assert.is_true(ok, err)
			return result
		end

		local function ids(list)
			local out = {}
			for i, entry in ipairs(list) do
				out[i] = entry.id .. "@" .. tostring(entry.rarity)
			end
			return out
		end

		it("leaves the resolved profile unchanged with every adaptation off", function()
			local baseline = resolve({ human = low_level_human(), without_adaptation_deps = true })
			local off = resolve({ human = low_level_human() })

			assert.same(baseline.profile, off.profile)
			assert.same(baseline.instances, off.instances)
			assert.equals(0, off.local_player_calls, "the player is not read while adaptation is off")
			assert.equals(30, off.profile.current_level)
			assert.equals(30, off.profile.talent_points)
		end)

		it("keeps level 30 builds and outfits for a level 30 player", function()
			local human = low_level_human()
			human.current_level = 30
			human.talent_points = 30
			local baseline = resolve({ human = human })
			local adapted = resolve({ human = human, progression = { level = "match", outfit = "level" } })

			assert.same(baseline.profile, adapted.profile)
		end)

		it("takes the player's level and prunes talents to its points", function()
			S.debug_enabled_result = true
			local result = resolve({ human = low_level_human(), progression = { level = "match" } })
			local profile = result.profile

			assert.equals(3, profile.current_level)
			assert.equals(3, profile.talent_points)
			-- Aura and ability are both protected; the deeper/lower one (aura, y = 300) goes first.
			assert.is_nil(profile.talents.adapt_f)
			assert.is_nil(profile.selected_nodes.node_f)
			assert.same(
				{ tier = 1, target_slot = "slot_combat_ability", node_name = "node_c" },
				profile.talents.adapt_c
			)
			assert.is_truthy(profile.talents.adapt_a)
			assert.is_truthy(profile.talents.adapt_e)

			local line
			for _, entry in ipairs(S.debug_logs) do
				if entry.key == "bot_profiles:adapted:adapt_test" then
					line = entry
				end
			end
			assert.is_truthy(line, "one adaptation line per resolved template")
			assert.equals("info", line.level)
			assert.equals(
				"adapted adapt_test to bot level 3 (player): talents kept 3/4 (points 3), outfit tier endgame",
				line.message
			)
		end)

		it("puts bots of a level 30 player at a fixed level in the matching outfit", function()
			S.debug_enabled_result = true
			local human = low_level_human()
			human.current_level = 30
			human.talent_points = 30
			local result =
				resolve({ human = human, progression = { level = "fixed", fixed_level = 2, outfit = "level" } })
			local profile = result.profile

			assert.equals(0, result.local_player_calls, "a fixed level does not depend on the player")
			assert.equals(2, profile.current_level)
			assert.equals(2, profile.talent_points)
			assert.is_truthy(profile.talents.adapt_a)
			assert.is_truthy(profile.talents.adapt_c)
			assert.is_nil(profile.talents.adapt_e)
			assert.is_nil(profile.talents.adapt_f)
			assert.equals("starter_head", profile.loadout.slot_gear_head.name)
			local message
			for _, entry in ipairs(S.debug_logs) do
				message = entry.key == "bot_profiles:adapted:adapt_test" and entry.message or message
			end
			assert.equals(
				"adapted adapt_test to bot level 2 (fixed): talents kept 2/4 (points 2), outfit tier starter",
				message
			)
		end)

		it("dresses full-level bots in a chosen outfit tier", function()
			local result = resolve({ human = low_level_human(), progression = { outfit = "starter" } })

			assert.equals(30, result.profile.current_level)
			assert.equals("starter_head", result.profile.loadout.slot_gear_head.name)
		end)

		it("caps blessings and perks on low and medium gear only", function()
			local cases = {
				low = { level = 200, traits = { "primary_trait_1@2" }, curio_perks = { "curio_perk_1@2" } },
				medium = {
					level = 290,
					traits = { "primary_trait_1@3", "primary_trait_2@3" },
					curio_perks = { "curio_perk_1@3", "curio_perk_2@3" },
				},
				high = {
					level = 350,
					traits = { "primary_trait_1@4", "primary_trait_2@4" },
					curio_perks = { "curio_perk_1@4", "curio_perk_2@4" },
				},
			}
			for gear, expected in pairs(cases) do
				local result = resolve({ human = low_level_human(), progression = { gear = gear } })
				-- power / 10 * 6 + 80
				assert.equals(expected.level, result.instances.slot_primary.baseItemLevel, gear)
				assert.same(expected.traits, ids(result.instances.slot_primary.traits), gear)
				assert.same(expected.curio_perks, ids(result.instances.slot_attachment_1.perks), gear)
			end
		end)

		it("player gear sets weapon power and trims blessings and perks to the player's slots", function()
			S.debug_enabled_result = true
			local result = resolve({ human = low_level_human(), progression = { gear = "match" } })
			local primary = result.instances.slot_primary
			local secondary = result.instances.slot_secondary
			local curio = result.instances.slot_attachment_1

			-- power 360 -> 360 / 10 * 6 + 80 = 296; power 300 -> 260.
			assert.equals(296, primary.baseItemLevel)
			assert.equals(260, secondary.baseItemLevel)
			assert.same({ "primary_trait_1@2" }, ids(primary.traits))
			assert.same({ "primary_perk_1@3", "primary_perk_2@3" }, ids(primary.perks))
			assert.same({}, ids(secondary.traits))
			assert.same({ "secondary_perk_1@2" }, ids(secondary.perks))
			-- The player's curio slot is empty, so the bot's curio keeps the template's.
			assert.same({ "curio_trait_1@4" }, ids(curio.traits))
			assert.same({ "curio_perk_1@4", "curio_perk_2@4" }, ids(curio.perks))
			assert.equals(30, result.profile.current_level, "player gear alone keeps the level")

			local line
			for _, entry in ipairs(S.debug_logs) do
				if entry.key == "bot_profiles:adapted:adapt_test" then
					line = entry
				end
			end
			assert.is_truthy(line)
			assert.equals(
				"adapted adapt_test to bot level max: weapon power 360/300, traits/perks kept 7/11, outfit tier endgame",
				line.message
			)
		end)

		it("player gear falls back to the difficulty's power for an empty player slot", function()
			local human = low_level_human()
			human.loadout.slot_secondary = nil
			local result = resolve({ human = human, progression = { gear = "match" } })
			local secondary = result.instances.slot_secondary

			-- No difficulty manager here: malice, power 380 -> 380 / 10 * 6 + 80 = 308; the primary
			-- still follows the player.
			assert.equals(308, secondary.baseItemLevel)
			assert.equals(296, result.instances.slot_primary.baseItemLevel)
			assert.same({ "secondary_trait_1@4", "secondary_trait_2@4" }, ids(secondary.traits))
			assert.same({ "secondary_perk_1@4", "secondary_perk_2@4" }, ids(secondary.perks))
		end)

		it("swaps gear and body slots to the player's level tier", function()
			local result = resolve({ human = low_level_human(), progression = { level = "match", outfit = "level" } })
			local loadout = result.profile.loadout

			assert.same({ { "zealot", "male", "starter" } }, result.outfit_calls)
			assert.equals("starter_head", loadout.slot_gear_head.name)
			assert.equals("starter_upperbody", loadout.slot_gear_upperbody.name)
			assert.equals("starter_arms", loadout.slot_body_arms.name)
		end)

		it("keeps the template outfit when the tier has no overrides", function()
			local human = low_level_human()
			human.current_level = 25
			local result = resolve({ human = human, progression = { level = "match", outfit = "level" } })

			assert.equals("endgame_head", result.profile.loadout.slot_gear_head.name)
			assert.equals("template_arms", result.profile.loadout.slot_body_arms.name)
		end)

		it("draws DLC classes for random slots only from the endgame outfit tier", function()
			math.randomseed(7)
			local function drawn_classes(level, progression)
				local human = low_level_human()
				human.current_level = level
				local seen = {}
				for _ = 1, 16 do
					local result = resolve({ human = human, progression = progression, slot = "random" })
					seen[result.profile.archetype.name] = true
				end
				return seen
			end
			local matched = { level = "match", outfit = "level" }
			local fixed = { level = "fixed", fixed_level = 5, outfit = "level" }

			assert.same({ zealot = true }, drawn_classes(3, matched), "a starter-tier player gets no DLC class")
			assert.same({ zealot = true }, drawn_classes(30, fixed), "nor do bots fixed at a starter level")
			assert.is_true(drawn_classes(30, matched).cryptic, "an endgame-tier player can get the DLC class")
			assert.is_true(drawn_classes(3, {}).cryptic, "curated outfits keep the DLC class in the pool")
		end)

		it("resolves unadapted when the local player has no profile", function()
			S.debug_enabled_result = true
			local result = resolve({ human = nil, progression = { level = "match", outfit = "level" } })

			assert.equals(30, result.profile.current_level)
			assert.equals(30, result.profile.talent_points)
			assert.is_truthy(result.profile.talents.adapt_f)
			local misses = 0
			for _, entry in ipairs(S.debug_logs) do
				if entry.key == "bot_profiles:adapt_no_player" then
					misses = misses + 1
				end
			end
			assert.equals(1, misses)
		end)
	end)
end)

-- bot_profiles: the overwrite guard across every class: weapon overrides, base talents, the Cartel
-- Special recharge and the vanilla fallback. Fixtures live in bot_profiles_helper.lua.
local H = require("tests.bot_profiles_helper")
local engine_profile_parser = H.engine_profile_parser
local fake_archetype = H.fake_archetype
local mock_mod = H.mock_mod
local BotProfiles = H.BotProfiles
local BotProfileTemplates = H.BotProfileTemplates
local BROKER_STIMM_TALENTS = H.BROKER_STIMM_TALENTS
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

	describe("profile overwrite guard (#65)", function()
		it("resolves authored weapon overrides for every shipped class", function()
			-- Parametrized follow-up to the zealot end-to-end test above. Guards
			-- against per-class trait/perk ID drift in the non-zealot archetypes
			-- by driving a full resolve_profile() for each class and asserting
			-- the synthesized gear carries the expected content path + non-empty
			-- override lists back out through MasterItems.get_item_instance.
			local class_expectations = {
				veteran = {
					primary = "content/items/weapons/player/melee/powersword_p1_m2",
					secondary = "content/items/weapons/player/ranged/plasmagun_p1_m1",
					primary_template = "powersword_p1_m2",
					secondary_template = "plasmagun_p1_m1",
				},
				zealot = {
					primary = "content/items/weapons/player/melee/chainsword_2h_p1_m2",
					secondary = "content/items/weapons/player/ranged/boltpistol_p1_m1",
					primary_template = "chainsword_2h_p1_m2",
					secondary_template = "boltpistol_p1_m1",
				},
				zealot_chorus = {
					primary = "content/items/weapons/player/melee/powersword_2h_p1_m1",
					secondary = "content/items/weapons/player/ranged/flamer_p1_m1",
					primary_template = "powersword_2h_p1_m1",
					secondary_template = "flamer_p1_m1",
				},
				psyker = {
					primary = "content/items/weapons/player/melee/forcesword_2h_p1_m1",
					secondary = "content/items/weapons/player/ranged/forcestaff_p3_m1",
					primary_template = "forcesword_2h_p1_m1",
					secondary_template = "forcestaff_p3_m1",
				},
				ogryn = {
					primary = "content/items/weapons/player/melee/ogryn_pickaxe_2h_p1_m1",
					secondary = "content/items/weapons/player/ranged/ogryn_rippergun_p1_m2",
					primary_template = "ogryn_pickaxe_2h_p1_m1",
					secondary_template = "ogryn_rippergun_p1_m2",
				},
				ogryn_gunlugger = {
					primary = "content/items/weapons/player/melee/ogryn_club_p2_m3",
					secondary = "content/items/weapons/player/ranged/ogryn_heavystubber_p1_m3",
					primary_template = "ogryn_club_p2_m3",
					secondary_template = "ogryn_heavystubber_p1_m3",
				},
				psyker_dome = {
					primary = "content/items/weapons/player/melee/forcesword_p1_m2",
					secondary = "content/items/weapons/player/ranged/forcestaff_p2_m1",
					primary_template = "forcesword_p1_m2",
					secondary_template = "forcestaff_p2_m1",
				},
				psyker_shriek = {
					primary = "content/items/weapons/player/melee/forcesword_2h_p1_m2",
					secondary = "content/items/weapons/player/ranged/forcestaff_p3_m1",
					primary_template = "forcesword_2h_p1_m2",
					secondary_template = "forcestaff_p3_m1",
				},
				adamant_charge = {
					primary = "content/items/weapons/player/melee/powermaul_p2_m1",
					secondary = "content/items/weapons/player/ranged/shotgun_p4_m1",
					primary_template = "powermaul_p2_m1",
					secondary_template = "shotgun_p4_m1",
				},
				adamant_stance = {
					primary = "content/items/weapons/player/melee/powermaul_p2_m1",
					secondary = "content/items/weapons/player/ranged/shotgun_p4_m1",
					primary_template = "powermaul_p2_m1",
					secondary_template = "shotgun_p4_m1",
				},
				-- A slot saved with the retired Nuncio-Aquila template gets the stance build.
				adamant_drone = {
					template = "adamant_stance",
					primary = "content/items/weapons/player/melee/powermaul_p2_m1",
					secondary = "content/items/weapons/player/ranged/shotgun_p4_m1",
					primary_template = "powermaul_p2_m1",
					secondary_template = "shotgun_p4_m1",
				},
				broker_rage = {
					primary = "content/items/weapons/player/melee/saw_p1_m1",
					secondary = "content/items/weapons/player/ranged/dual_stubpistols_p1_m1",
					primary_template = "saw_p1_m1",
					secondary_template = "dual_stubpistols_p1_m1",
				},
				broker_stimm = {
					primary = "content/items/weapons/player/melee/saw_p1_m1",
					secondary = "content/items/weapons/player/ranged/needlepistol_p1_m2",
					primary_template = "saw_p1_m1",
					secondary_template = "needlepistol_p1_m2",
				},
				cryptic_discharge = {
					primary = "content/items/weapons/player/melee/powermaul_p3_m1",
					secondary = "content/items/weapons/player/ranged/arc_rifle_p1_m1",
					primary_template = "powermaul_p3_m1",
					secondary_template = "arc_rifle_p1_m1",
				},
				cryptic_chordclaw = {
					primary = "content/items/weapons/player/melee/transonic_sword_transonic_knife_p1_m1",
					secondary = "content/items/weapons/player/ranged/phosphor_pistol_p1_m1",
					primary_template = "transonic_sword_transonic_knife_p1_m1",
					secondary_template = "phosphor_pistol_p1_m1",
				},
				dauntless_banner = {
					primary = "content/items/weapons/player/melee/maul_2h_p1_m1",
					secondary = "content/items/weapons/player/ranged/meltagun_p1_m1",
					primary_template = "maul_2h_p1_m1",
					secondary_template = "meltagun_p1_m1",
				},
				dauntless_prayer = {
					primary = "content/items/weapons/player/melee/combataxe_p2_m3",
					secondary = "content/items/weapons/player/ranged/crossbow_p1_m1",
					primary_template = "combataxe_p2_m3",
					secondary_template = "crossbow_p1_m1",
				},
			}

			for class_name, expected in pairs(class_expectations) do
				local saved_require = require
				local seen_gears = {}

				local ok, err = pcall(function()
					local fake_master_items = {
						get_cached = function()
							return all_expected_curio_defs()
						end,
						get_item_or_fallback = function(item_id)
							return { name = item_id, source = "fallback" }
						end,
						get_item_instance = function(gear)
							local slot_name = gear.slots and gear.slots[1]
							seen_gears[slot_name] = gear
							return {
								name = gear.masterDataInstance.id,
								source = "instance",
							}
						end,
					}

					local fake_archetypes = {
						veteran = fake_archetype("veteran", "human"),
						zealot = fake_archetype("zealot", "human"),
						psyker = fake_archetype("psyker", "human"),
						ogryn = fake_archetype("ogryn", "ogryn"),
						-- companion_breed as in adamant_archetype.lua:28.
						adamant = (function()
							local archetype = fake_archetype("adamant", "human")
							archetype.companion_breed = "companion_dog"
							return archetype
						end)(),
						broker = fake_archetype("broker", "human"),
						-- companion_breed as in cryptic_archetype.lua:30.
						cryptic = (function()
							local archetype = fake_archetype("cryptic", "human")
							archetype.companion_breed = "companion_servo_skull"
							return archetype
						end)(),
						dauntless = fake_archetype("dauntless", "human"),
					}

					local fake_weapon_templates = {
						[expected.primary_template] = { base_stats = { damage_stat = {} } },
						[expected.secondary_template] = { base_stats = { damage_stat = {} } },
					}

					rawset(_G, "require", function(modname)
						if modname == "scripts/backend/master_items" then
							return fake_master_items
						end
						if modname == "scripts/utilities/local_profile_backend_parser" then
							return engine_profile_parser
						end
						if modname == "scripts/settings/archetype/archetypes" then
							return fake_archetypes
						end
						if modname == "scripts/settings/equipment/weapon_templates/weapon_templates" then
							return fake_weapon_templates
						end
						return saved_require(modname)
					end)

					local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
					Profiles.init({
						mod = mock_mod,
						debug_log = function() end,
						debug_enabled = function()
							return false
						end,
						profile_templates = BotProfileTemplates,
					})
					Profiles.reset()

					S.mock_settings.bot_slot_1_profile = class_name
					S.mock_settings.bot_weapon_quality = "max"

					local profile = {
						archetype = "veteran",
						loadout = {
							slot_primary = "bot_combatsword_linesman_p1",
							slot_secondary = "bot_lasgun_killshot",
						},
						visual_loadout = {},
						loadout_item_ids = {},
						loadout_item_data = {},
						talents = {},
						bot_gestalts = { melee = "linesman", ranged = "killshot" },
					}

					local resolved, swapped = Profiles.resolve_profile(profile)

					assert.is_true(swapped, class_name .. " must swap")
					assert.equals(
						expected.primary,
						seen_gears.slot_primary.masterDataInstance.id,
						class_name .. " primary id mismatch"
					)
					assert.equals(
						expected.secondary,
						seen_gears.slot_secondary.masterDataInstance.id,
						class_name .. " secondary id mismatch"
					)
					-- Deep-compare the synthesized overrides against the shipped template
					-- so that a trait/perk ID typo in any class (or a drift away from
					-- the rarity/value schema) fails this spec instead of sailing
					-- through a bare #>0 check.
					local template = BotProfiles._get_profiles()[expected.template or class_name]
					local function extract_ids(entries)
						local ids = {}
						for i = 1, #(entries or {}) do
							ids[i] = entries[i].id
						end
						return ids
					end
					assert.same(
						extract_ids(template.weapon_overrides.slot_primary.traits),
						extract_ids(seen_gears.slot_primary.masterDataInstance.overrides.traits),
						class_name .. " primary traits must match authored IDs"
					)
					assert.same(
						extract_ids(template.weapon_overrides.slot_primary.perks),
						extract_ids(seen_gears.slot_primary.masterDataInstance.overrides.perks),
						class_name .. " primary perks must match authored IDs"
					)
					assert.same(
						extract_ids(template.weapon_overrides.slot_secondary.traits),
						extract_ids(seen_gears.slot_secondary.masterDataInstance.overrides.traits),
						class_name .. " secondary traits must match authored IDs"
					)
					assert.same(
						extract_ids(template.weapon_overrides.slot_secondary.perks),
						extract_ids(seen_gears.slot_secondary.masterDataInstance.overrides.perks),
						class_name .. " secondary perks must match authored IDs"
					)
					assert.equals("instance", resolved.loadout.slot_primary.source)
					assert.equals("instance", resolved.loadout.slot_secondary.source)
					-- Vanilla bot profiles carry no companion slots or name. Without them the
					-- dog falls back to empty_companion_gear_full (fallback_items.lua:30), which
					-- renders nothing, and its nameplate reads "<Missing Name>"
					-- (world_marker_template_nameplate_companion.lua:155).
					if fake_archetypes[template.archetype].companion_breed then
						local gear_full = resolved.visual_loadout.slot_companion_gear_full
						assert.is_truthy(gear_full, class_name .. " needs companion gear or its companion is invisible")
						assert.is_nil(
							gear_full.name:find("/empty_", 1, true),
							class_name .. " companion gear must not be the empty fallback"
						)
						-- Only the dog has body slots; the base-game cryptic bots set the
						-- servo skull's skin slot to nil (ingame_bot_profiles.lua:1186).
						if fake_archetypes[template.archetype].companion_breed == "companion_dog" then
							assert.is_truthy(
								resolved.visual_loadout.slot_companion_body_skin_color,
								class_name .. " needs a companion skin color"
							)
						end
						local companion_name = resolved.companion and resolved.companion.name
						assert.is_truthy(
							companion_name and companion_name ~= "",
							class_name .. " companion needs a name for its nameplate"
						)
					end
				end)

				rawset(_G, "require", saved_require)
				assert.is_true(ok, class_name .. ": " .. tostring(err))
			end
		end)

		it("keeps base talent slot semantics and isolates runtime talents for preset bots", function()
			local saved_require = require
			local layout_path = "scripts/ui/views/talent_builder_view/layouts/zealot_tree"

			local ok, err = pcall(function()
				local zealot = fake_archetype("zealot", "human")
				zealot.talent_layout_file_path = layout_path
				-- Shape of scripts/settings/archetype/archetypes/zealot_archetype.lua base_talents.
				zealot.base_talents = {
					zealot_dash = { target_slot = "slot_combat_ability", tier = 1 },
					zealot_shock_grenade = { target_slot = "slot_grenade_ability", tier = 1 },
					zealot_more_toughness_on_melee = { tier = 1 },
				}
				local fake_archetypes = { zealot = zealot }
				local fake_layout = {
					nodes = {
						{
							widget_name = "node_blitz",
							talent = "zealot_improved_stun_grenade",
							target_slot = "slot_grenade_ability",
						},
						{ widget_name = "node_keystone", talent = "zealot_martyrdom" },
					},
				}

				rawset(_G, "require", function(modname)
					if modname == "scripts/backend/master_items" then
						return {
							get_cached = function()
								return all_expected_curio_defs()
							end,
							get_item_or_fallback = function(item_id)
								return { name = item_id }
							end,
							get_item_instance = function(gear)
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
						return {
							chainsword_2h_p1_m2 = { base_stats = { damage_stat = {} } },
							boltpistol_p1_m1 = { base_stats = { damage_stat = {} } },
						}
					end
					if modname == layout_path then
						return fake_layout
					end
					return saved_require(modname)
				end)

				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = mock_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.reset()
				S.mock_settings.bot_slot_1_profile = "zealot"
				S.mock_settings.bot_slot_2_profile = "zealot"

				local first = Profiles.resolve_profile({
					archetype = "veteran",
					loadout = {},
					talents = {},
					runtime_talents = { veteran_stance = { tier = 1 } },
				})
				local second = Profiles.resolve_profile({ archetype = "veteran", loadout = {}, talents = {} })
				local talents = first.talents

				assert.same({
					tier = 1,
					target_slot = "slot_grenade_ability",
					node_name = "node_blitz",
				}, talents.zealot_improved_stun_grenade)
				assert.same({ tier = 1, node_name = "node_keystone" }, talents.zealot_martyrdom)
				-- The template's blitz claims slot_grenade_ability, so the base blitz stays out;
				-- nothing claims the combat-ability slot, so the base ability is added.
				assert.is_nil(talents.zealot_shock_grenade)
				assert.same({ tier = 1, target_slot = "slot_combat_ability" }, talents.zealot_dash)
				assert.same({ tier = 1 }, talents.zealot_more_toughness_on_melee)
				assert.is_false(
					first.talents.zealot_martyrdom == second.talents.zealot_martyrdom,
					"same-class bots must not share talent entries"
				)
				assert.same({}, first.runtime_talents)
				assert.same({}, second.runtime_talents)
				assert.is_false(first.runtime_talents == second.runtime_talents)
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		-- Each build names the slot of every ability pick. The prayer build has no blitz pick, so
		-- the empty blitz keeps its faith pool.
		for _, case in ipairs({
			{
				template = "dauntless_banner",
				weapons = { "maul_2h_p1_m1", "meltagun_p1_m1" },
				picks = {
					dauntless_ability_banner = { node = "node_banner", slot = "slot_combat_ability", choice = 1 },
					dauntless_ability_holy_grenade = {
						node = "node_holy_grenade",
						slot = "slot_grenade_ability",
						choice = 2,
					},
				},
				pools = {},
			},
			{
				template = "dauntless_prayer",
				weapons = { "combataxe_p2_m3", "crossbow_p1_m1" },
				picks = {
					dauntless_ability_prayer = { node = "node_prayer", slot = "slot_combat_ability", choice = 1 },
				},
				pools = { dauntless_dummy_grenade_ability_pool = "slot_grenade_ability" },
			},
		}) do
			it("puts each " .. case.template .. " ability pick in the slot its template names", function()
				local saved_require = require
				local layout_path = "scripts/ui/views/talent_builder_view/layouts/dauntless_tree"

				local ok, err = pcall(function()
					local dauntless = fake_archetype("dauntless", "human")
					dauntless.talent_layout_file_path = layout_path
					-- Shape of dauntless_archetype.lua:65-83 base_talents.
					dauntless.base_talents = {
						dauntless_aura_base_02 = { tier = 1 },
						dauntless_dummy_combat_ability_pool = { target_slot = "slot_combat_ability", tier = 1 },
						dauntless_dummy_grenade_ability_pool = { target_slot = "slot_grenade_ability", tier = 1 },
					}
					-- ability_choice nodes as in dauntless_tree.lua (prayer :122, banner :159, holy
					-- grenade :197): the node default is the combat slot, choice 2 is the blitz slot.
					local function ability_choice_node(widget_name, talent)
						return {
							widget_name = widget_name,
							talent = talent,
							type = "ability_choice",
							target_slot = "slot_combat_ability",
							choices = {
								{ target_slot = "slot_combat_ability" },
								{ target_slot = "slot_grenade_ability" },
							},
						}
					end
					local fake_layout = {
						node_points = 30,
						nodes = {
							ability_choice_node("node_prayer", "dauntless_ability_prayer"),
							ability_choice_node("node_banner", "dauntless_ability_banner"),
							ability_choice_node("node_holy_grenade", "dauntless_ability_holy_grenade"),
						},
					}
					local weapon_templates = {}
					for _, weapon in ipairs(case.weapons) do
						weapon_templates[weapon] = { base_stats = { damage_stat = {} } }
					end

					rawset(_G, "require", function(modname)
						if modname == "scripts/backend/master_items" then
							return {
								get_cached = function()
									return all_expected_curio_defs()
								end,
								get_item_or_fallback = function(item_id)
									return { name = item_id }
								end,
								get_item_instance = function(gear)
									return { name = gear.masterDataInstance.id }
								end,
							}
						end
						if modname == "scripts/utilities/local_profile_backend_parser" then
							return engine_profile_parser
						end
						if modname == "scripts/settings/archetype/archetypes" then
							return { dauntless = dauntless }
						end
						if modname == "scripts/settings/equipment/weapon_templates/weapon_templates" then
							return weapon_templates
						end
						if modname == layout_path then
							return fake_layout
						end
						return saved_require(modname)
					end)

					local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
					Profiles.init({
						mod = mock_mod,
						debug_log = function() end,
						debug_enabled = function()
							return false
						end,
						profile_templates = BotProfileTemplates,
					})
					Profiles.reset()
					S.mock_settings.bot_slot_1_profile = case.template

					local resolved = Profiles.resolve_profile({ archetype = "veteran", loadout = {}, talents = {} })

					for talent, pick in pairs(case.picks) do
						assert.same(
							{ tier = 1, target_slot = pick.slot, node_name = pick.node },
							resolved.talents[talent],
							talent
						)
						-- TalentLayoutParser reads the pick back from selected_nodes[widget].choice
						-- (talent_layout_parser.lua:286-298); 0 means the node's own target_slot.
						assert.same({ tier = 1, choice = pick.choice }, resolved.selected_nodes[pick.node], talent)
					end
					-- A slot the template leaves empty keeps its faith pool; a claimed one loses it.
					for _, pool in ipairs({
						"dauntless_dummy_combat_ability_pool",
						"dauntless_dummy_grenade_ability_pool",
					}) do
						local slot = case.pools[pool]
						if slot then
							assert.same({ tier = 1, target_slot = slot }, resolved.talents[pool], pool)
						else
							assert.is_nil(resolved.talents[pool], pool)
						end
					end
					assert.same({ tier = 1 }, resolved.talents.dauntless_aura_base_02)
				end)

				rawset(_G, "require", saved_require)
				assert.is_true(ok, err)
			end)
		end

		it("gives Hive Scum bots the Cartel Special recharge their Stimm Lab points earn", function()
			local saved_require = require
			local main_path = "scripts/ui/views/talent_builder_view/layouts/broker_tree"
			local stimm_path = "scripts/ui/views/broker_stimm_builder_view/layouts/broker_stimm_tree"

			-- TalentLayoutParser.profile_specialization_node_points_spent and the
			-- broker_ability_syringe resource_cost_per_charge_lerp_func, transcribed from
			-- the Darktide 1.14 engine (scripts/patch-check.sh pins both contracts).
			local function syringe_recharge(profile, stimm_layout)
				local used_points, max_points = 0, profile.expertise_points
				for _, node in ipairs(stimm_layout.nodes) do
					local selection_data = profile.selected_nodes[node.widget_name]
					if selection_data then
						used_points = used_points + selection_data.tier * node.cost
					end
				end
				local min, max = 15, 75
				if used_points <= 0 then
					min = 0
				end
				local viscosity = math.min(math.max((used_points - 1) / (max_points - 1), 0), 1)
				return math.ceil(min + (max - min) * viscosity), used_points
			end

			local ok, err = pcall(function()
				local template = BotProfileTemplates.DEFAULT_PROFILE_TEMPLATES.broker_stimm
				local main_layout = { node_points = 30, nodes = {} }
				-- Real stimm tree shape: a free start node, then paid nodes
				-- (broker_stimm_tree.lua:7-60).
				local stimm_layout = {
					node_points = 30,
					nodes = {
						{ widget_name = "node_stimm_start", talent = "broker_stimm_activation_talent", cost = 0 },
					},
				}
				for talent_name in pairs(template.talents) do
					if BROKER_STIMM_TALENTS[talent_name] then
						stimm_layout.nodes[#stimm_layout.nodes + 1] =
							{ widget_name = "node_" .. talent_name, talent = talent_name, cost = 2 }
					else
						main_layout.nodes[#main_layout.nodes + 1] =
							{ widget_name = "node_" .. talent_name, talent = talent_name, cost = 1 }
					end
				end

				local broker = fake_archetype("broker", "human")
				broker.talent_layout_file_path = main_path
				broker.specialization_talent_layout_file_path = stimm_path
				local fake_archetypes = { broker = broker }

				rawset(_G, "require", function(modname)
					if modname == "scripts/backend/master_items" then
						return {
							get_cached = function()
								return all_expected_curio_defs()
							end,
							get_item_or_fallback = function(item_id)
								return { name = item_id }
							end,
							get_item_instance = function(gear)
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
						return {
							saw_p1_m1 = { base_stats = { damage_stat = {} } },
							needlepistol_p1_m2 = { base_stats = { damage_stat = {} } },
						}
					end
					if modname == main_path then
						return main_layout
					end
					if modname == stimm_path then
						return stimm_layout
					end
					return saved_require(modname)
				end)

				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = mock_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.reset()
				S.mock_settings.bot_slot_1_profile = "broker_stimm"

				local vanilla = { archetype = "veteran", loadout = {}, talents = {}, selected_nodes = {} }
				local resolved = Profiles.resolve_profile(vanilla)
				local recharge, used_points = syringe_recharge(resolved, stimm_layout)

				assert.equals(30, resolved.expertise_points)
				assert.equals(30, resolved.talent_points)
				assert.same({ tier = 1, choice = 0 }, resolved.selected_nodes["node_broker_stimm_combat_1"])
				assert.equals(2 * (#stimm_layout.nodes - 1), used_points)
				assert.is_true(recharge < 75, "Stimm Lab points must shorten the Cartel Special recharge")
				-- The same picks a human would make give the same recharge as the engine lerp.
				local expected_viscosity = (used_points - 1) / 29
				assert.equals(math.ceil(15 + 60 * expected_viscosity), recharge)
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		it("returns the vanilla profile when MasterItems.get_item_instance returns nil for any weapon slot", function()
			local saved_require = require
			local warnings = {}

			local ok, err = pcall(function()
				local fake_master_items = {
					get_cached = function()
						return all_expected_curio_defs()
					end,
					get_item_or_fallback = function(item_id)
						return { name = item_id, source = "fallback" }
					end,
					get_item_instance = function(gear)
						local slot_name = gear.slots and gear.slots[1]
						-- Simulate engine returning nil for secondary (e.g. item definition shifted in a patch)
						if slot_name == "slot_secondary" then
							return nil
						end
						return { name = gear.masterDataInstance.id, source = "instance" }
					end,
				}

				local fake_archetypes = { zealot = fake_archetype("zealot", "human") }

				rawset(_G, "require", function(modname)
					if modname == "scripts/backend/master_items" then
						return fake_master_items
					end
					if modname == "scripts/utilities/local_profile_backend_parser" then
						return engine_profile_parser
					end
					if modname == "scripts/settings/archetype/archetypes" then
						return fake_archetypes
					end
					if modname == "scripts/settings/equipment/weapon_templates/weapon_templates" then
						return {
							thunderhammer_2h_p1_m1 = { base_stats = { damage_stat = {} } },
							bolter_p1_m1 = { base_stats = { damage_stat = {} } },
						}
					end
					return saved_require(modname)
				end)

				local warn_mod = {
					get = mock_mod.get,
					hook = mock_mod.hook,
					echo = mock_mod.echo,
					warning = function(_self, msg)
						warnings[#warnings + 1] = msg
					end,
				}

				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = warn_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.reset()

				S.mock_settings.bot_slot_1_profile = "zealot"
				S.mock_settings.bot_weapon_quality = "max"

				local vanilla = {
					archetype = "veteran",
					loadout = {
						slot_primary = "bot_combatsword_linesman_p1",
						slot_secondary = "bot_lasgun_killshot",
					},
					visual_loadout = {},
					loadout_item_ids = {},
					loadout_item_data = {},
					talents = {},
					bot_gestalts = { melee = "linesman", ranged = "killshot" },
				}
				local returned, swapped = Profiles.resolve_profile(vanilla)

				assert.is_false(swapped, "must not swap when a weapon slot fails to resolve")
				assert.equals(vanilla, returned, "must return the caller's vanilla profile untouched")
				assert.equals("veteran", returned.archetype, "vanilla archetype must be preserved")

				local saw_warning = false
				for i = 1, #warnings do
					if
						warnings[i]:find("failed to resolve", 1, true)
						and warnings[i]:find("slot_secondary", 1, true)
						and warnings[i]:find("zealot", 1, true)
					then
						saw_warning = true
						break
					end
				end
				assert.is_true(
					saw_warning,
					"must warn unconditionally when weapon resolution fails; got: ["
						.. table.concat(warnings, " | ")
						.. "]"
				)
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)
	end)
end)

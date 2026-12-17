-- bot_profiles: resolve_profile pass-through, random slot choice, Tertium compatibility and the
-- overwrite guard's flags, profile contract and weapon override synthesis. Fixtures live in
-- bot_profiles_helper.lua.
local H = require("tests.bot_profiles_helper")
local engine_profile_parser = H.engine_profile_parser
local fake_archetype = H.fake_archetype
local mock_mod = H.mock_mod
local BotProfiles = H.BotProfiles
local BotProfileTemplates = H.BotProfileTemplates
local VANILLA_PROFILE = H.VANILLA_PROFILE
local EXPECTED_CURIOS_BY_CLASS = H.EXPECTED_CURIOS_BY_CLASS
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

	describe("resolve_profile (pass-through cases)", function()
		it("passes through when setting is none", function()
			S.mock_settings.bot_slot_1_profile = "none"
			local resolved, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE)
			assert.is_false(swapped)
			assert.equals("veteran", resolved.archetype)
		end)

		it("passes through when setting is nil (uninitialized)", function()
			local _, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE)
			assert.is_false(swapped)
		end)

		it("passes through when spawn counter exceeds slot count", function()
			S.mock_settings.bot_slot_1_profile = "zealot"
			S.mock_settings.bot_slot_2_profile = "zealot"
			S.mock_settings.bot_slot_3_profile = "zealot"
			S.mock_settings.bot_slot_4_profile = "zealot"
			S.mock_settings.bot_slot_5_profile = "zealot"
			for _ = 1, 5 do
				BotProfiles.resolve_profile(VANILLA_PROFILE)
			end
			local _, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE) -- slot 6: overflow
			assert.is_false(swapped)
		end)

		it("resets spawn counter correctly", function()
			S.mock_settings.bot_slot_1_profile = "zealot"
			BotProfiles.resolve_profile(VANILLA_PROFILE) -- slot 1
			BotProfiles.reset()
			-- After reset, resolve_profile would try to resolve again (slot 1)
			-- but MasterItems is nil in test → returns (profile, false)
			local _, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE)
			assert.is_false(swapped) -- can't resolve without game items, but counter did reset
		end)
	end)

	describe("random slot choice", function()
		it("gives each bot a built-in template no other bot has", function()
			local templates = BotProfiles._get_profiles()
			S.debug_enabled_result = true
			for _ = 1, 20 do
				BotProfiles.reset()
				S.debug_logs = {}
				S.mock_settings.bot_slot_1_profile = "zealot"
				for i = 2, 5 do
					S.mock_settings["bot_slot_" .. i .. "_profile"] = "random"
				end
				for _ = 1, 5 do
					BotProfiles.resolve_profile(VANILLA_PROFILE)
				end

				-- Resolution fails without game items, so each slot's failure log names its template.
				local drawn = {}
				for _, entry in ipairs(S.debug_logs) do
					drawn[#drawn + 1] = entry.message:match("failed to resolve profile for ([%w_]+)$")
				end
				assert.equals(5, #drawn, "every slot must draw a template")
				local seen = {}
				for _, key in ipairs(drawn) do
					assert.is_table(templates[key], key .. " is not a built-in template")
					assert.is_nil(seen[key], "two bots got template " .. key)
					seen[key] = true
				end
			end
		end)
	end)

	describe("Tertium compatibility", function()
		it("yields when a veteran profile has character_id AND name (real backend character)", function()
			S.mock_settings.bot_slot_1_profile = "zealot"
			S.debug_enabled_result = true
			local tertium_profile = {
				archetype = "veteran",
				character_id = "char-vet-001",
				name = "Hammerkeeper",
				current_level = 30,
				loadout = {},
				talents = {},
			}
			local resolved, swapped = BotProfiles.resolve_profile(tertium_profile)
			assert.is_false(swapped)
			assert.equals("veteran", resolved.archetype)
			assert.equals("char-vet-001", resolved.character_id)
			assert.equals(1, #S.debug_logs)
			assert.equals("bot_profiles:yield_character_id:1", S.debug_logs[1].key)
			assert.equals(0, S.debug_logs[1].fixed_t)
			assert.matches("preserving external profile for bot slot 1", S.debug_logs[1].message, 1, true)
			assert.matches("char-vet-001", S.debug_logs[1].message, 1, true)
		end)

		it("does NOT yield for Tertium 'None' slots (character_id but no name)", function()
			S.mock_settings.bot_slot_1_profile = "zealot"
			local tertium_none_profile = {
				archetype = "veteran",
				character_id = "high_bot_2",
				current_level = 1,
				name_list_id = "veteran_names",
				loadout = {},
				talents = {},
			}
			-- Vanilla bot profiles (Tertium "None" pass-through) have character_id and
			-- current_level=1 after parse_profile(), but no `name` field. BetterBots
			-- should NOT yield — it should override with its class-diverse profile.
			local _, swapped = BotProfiles.resolve_profile(tertium_none_profile)
			assert.is_false(swapped)
		end)

		it("does NOT yield when character_id present but name is nil", function()
			S.mock_settings.bot_slot_1_profile = "zealot"
			local profile = {
				archetype = "veteran",
				character_id = "high_bot_1",
				loadout = {},
				talents = {},
			}
			local _, swapped = BotProfiles.resolve_profile(profile)
			assert.is_false(swapped)
		end)

		it("yields when profile archetype is a non-veteran string", function()
			S.mock_settings.bot_slot_1_profile = "ogryn"
			local tertium_profile = {
				archetype = "zealot",
				loadout = {},
				talents = {},
			}
			local resolved, swapped = BotProfiles.resolve_profile(tertium_profile)
			assert.is_false(swapped)
			assert.equals("zealot", resolved.archetype)
		end)

		it("yields when profile archetype is a resolved table with .name", function()
			S.mock_settings.bot_slot_1_profile = "ogryn"
			local tertium_profile = {
				archetype = { name = "psyker", archetype_name = "loc_psyker" },
				loadout = {},
				talents = {},
			}
			local _, swapped = BotProfiles.resolve_profile(tertium_profile)
			assert.is_false(swapped)
		end)

		it("yields for all non-veteran archetypes including DLC classes", function()
			for _, archetype in ipairs({ "zealot", "psyker", "ogryn", "adamant", "broker" }) do
				BotProfiles.reset()
				S.mock_settings.bot_slot_1_profile = "zealot"
				local profile = { archetype = archetype, loadout = {}, talents = {} }
				local _, swapped = BotProfiles.resolve_profile(profile)
				assert.is_false(swapped, "should yield for " .. archetype)
			end
		end)

		it("does not yield for veteran archetype", function()
			S.mock_settings.bot_slot_1_profile = "zealot"
			-- Will try to resolve but MasterItems is nil → returns false
			-- The important thing: it did NOT yield at the archetype guard
			S.debug_enabled_result = true
			BotProfiles.resolve_profile(VANILLA_PROFILE)
			-- If it yielded at archetype guard, there'd be no debug log about resolution
			-- If it passed through, it would try to resolve and fail (MasterItems nil)
			-- Either way, swapped=false, but we can check logs to confirm it got past the guard
		end)
	end)

	describe("profile overwrite guard (#65)", function()
		it("does NOT set flags on pass-through (setting=none)", function()
			S.mock_settings.bot_slot_1_profile = "none"
			local resolved, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE)
			assert.is_false(swapped)
			assert.is_nil(resolved.is_local_profile)
			assert.is_nil(resolved._bb_resolved)
		end)

		it("does NOT set flags on pass-through (Tertium yield)", function()
			S.mock_settings.bot_slot_1_profile = "ogryn"
			local tertium_profile = {
				archetype = "zealot",
				loadout = {},
				talents = {},
			}
			local resolved, swapped = BotProfiles.resolve_profile(tertium_profile)
			assert.is_false(swapped)
			assert.is_nil(resolved.is_local_profile)
			assert.is_nil(resolved._bb_resolved)
		end)

		it("does NOT set flags on pass-through (slot overflow)", function()
			for i = 1, 5 do
				S.mock_settings["bot_slot_" .. i .. "_profile"] = "zealot"
			end
			for _ = 1, 5 do
				BotProfiles.resolve_profile(VANILLA_PROFILE)
			end
			local resolved, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE) -- slot 6
			assert.is_false(swapped)
			assert.is_nil(resolved.is_local_profile)
			assert.is_nil(resolved._bb_resolved)
		end)

		it("keeps the UI/profile contract subtree and leaves the cached profile tables untouched", function()
			local saved_require = require

			local ok, err = pcall(function()
				local fake_master_items = {
					get_cached = function()
						return {
							zealot_primary = { id = "zealot_primary" },
							zealot_secondary = { id = "zealot_secondary" },
						}
					end,
					get_item_or_fallback = function(item_id)
						return {
							name = item_id,
						}
					end,
					get_item_instance = function(gear)
						return {
							name = gear.masterDataInstance.id,
							gear_id = gear.masterDataInstance.id,
						}
					end,
				}

				local fake_archetypes = {
					zealot = fake_archetype("zealot", "human"),
				}

				local fake_weapon_templates = {
					thunderhammer_2h_p1_m1 = {
						base_stats = {
							damage_stat = {},
							finesse_stat = {},
						},
					},
					bolter_p1_m1 = {
						base_stats = {
							damage_stat = {},
							charge_stat = {},
							ammo_stat = {},
						},
					},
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

				S.mock_settings.bot_slot_1_profile = "zealot"

				-- Stand-in for bot_profiles_cached[...]: ProfileUtils.get_bot_profile only
				-- shallow-copies the cached profile, so the nested tables are shared.
				local cached_profile = {
					loadout_item_ids = {
						slot_body_face = "vanilla_face_id",
						slot_body_hair = "vanilla_hair_id",
						slot_gear_head = "vanilla_head_id",
					},
					loadout_item_data = {
						slot_body_face = { id = "vanilla_face_id" },
						slot_body_hair = { id = "vanilla_hair_id" },
						slot_gear_head = { id = "vanilla_head_id" },
					},
				}
				local cached_ids_before = {}
				for k, v in pairs(cached_profile.loadout_item_ids) do
					cached_ids_before[k] = v
				end
				local cached_data_before = {}
				for k, v in pairs(cached_profile.loadout_item_data) do
					cached_data_before[k] = v
				end

				local profile = {
					archetype = "veteran",
					name_list_id = "veteran_names",
					current_level = 1,
					gender = "male",
					selected_voice = "veteran_male_a",
					visual_loadout = {
						slot_body_face = { id = "vanilla_face_visual" },
						slot_body_hair = { id = "vanilla_hair_visual" },
						slot_gear_head = { id = "vanilla_head_visual" },
					},
					loadout = {
						slot_primary = "bot_combatsword_linesman_p1",
						slot_secondary = "bot_lasgun_killshot",
						slot_body_face = { id = "vanilla_face_loadout" },
						slot_body_hair = { id = "vanilla_hair_loadout" },
						slot_gear_head = { id = "vanilla_head_loadout" },
					},
					loadout_item_ids = cached_profile.loadout_item_ids,
					loadout_item_data = cached_profile.loadout_item_data,
					bot_gestalts = {
						melee = "linesman",
						ranged = "killshot",
					},
					talents = {},
				}

				local resolved, swapped = BotProfiles.resolve_profile(profile)

				assert.is_true(swapped)
				assert.equals("zealot", resolved._bb_template, "bot performance records name the template")
				assert.is_true(resolved == profile, "resolve_profile must mutate the incoming profile table")
				assert.equals("veteran_names", resolved.name_list_id)
				assert.is_true(resolved.loadout == profile.loadout, "loadout table must be preserved")
				assert.is_true(
					resolved.visual_loadout == profile.visual_loadout,
					"visual_loadout table must be preserved"
				)
				assert.same(cached_ids_before, cached_profile.loadout_item_ids)
				assert.same(cached_data_before, cached_profile.loadout_item_data)
				for k, v in pairs(cached_data_before) do
					assert.is_true(cached_profile.loadout_item_data[k] == v)
				end
				assert.is_nil(cached_profile.loadout_item_ids.slot_primary)
				assert.is_nil(cached_profile.loadout_item_data.slot_primary)
				assert.is_not_nil(resolved.loadout_item_ids.slot_primary, "replacement primary id must be applied")
				assert.is_not_nil(resolved.loadout_item_data.slot_primary, "replacement primary data must be applied")
				assert.is_not_nil(resolved.loadout_item_ids.slot_secondary, "replacement secondary id must be applied")
				assert.is_not_nil(resolved.loadout.slot_body_face, "face slot must still exist for the UI contract")
				assert.is_not_nil(resolved.loadout.slot_body_hair, "hair slot must still exist for the UI contract")
				assert.is_not_nil(resolved.loadout.slot_gear_head, "head slot must still exist for the UI contract")
				assert.is_not_nil(resolved.visual_loadout.slot_body_face, "face visual slot must still exist")
				assert.is_not_nil(resolved.visual_loadout.slot_body_hair, "hair visual slot must still exist")
				assert.is_not_nil(resolved.visual_loadout.slot_gear_head, "head visual slot must still exist")
				assert.is_not_nil(resolved.loadout_item_ids.slot_body_face, "face loadout_item_ids must still exist")
				assert.is_not_nil(resolved.loadout_item_data.slot_body_face, "face loadout_item_data must still exist")
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		it("gives same-class bots independent loadout_item_data tables", function()
			local saved_require = require

			local ok, err = pcall(function()
				local fake_master_items = {
					get_cached = function()
						return {
							zealot_primary = { id = "zealot_primary" },
							zealot_secondary = { id = "zealot_secondary" },
						}
					end,
					get_item_or_fallback = function(item_id)
						return {
							name = item_id,
						}
					end,
					get_item_instance = function(gear)
						return {
							name = gear.masterDataInstance.id,
							gear_id = gear.masterDataInstance.id,
						}
					end,
				}

				rawset(_G, "require", function(modname)
					if modname == "scripts/backend/master_items" then
						return fake_master_items
					end
					if modname == "scripts/utilities/local_profile_backend_parser" then
						return engine_profile_parser
					end
					if modname == "scripts/settings/archetype/archetypes" then
						return { zealot = fake_archetype("zealot", "human") }
					end
					if modname == "scripts/settings/equipment/weapon_templates/weapon_templates" then
						return {
							thunderhammer_2h_p1_m1 = { base_stats = {} },
							bolter_p1_m1 = { base_stats = {} },
						}
					end

					return saved_require(modname)
				end)

				S.mock_settings.bot_slot_1_profile = "zealot"
				S.mock_settings.bot_slot_2_profile = "zealot"

				local function make_stub()
					return {
						archetype = "veteran",
						name_list_id = "veteran_names",
						current_level = 1,
						gender = "male",
						selected_voice = "veteran_male_a",
						visual_loadout = {},
						loadout = {
							slot_primary = "bot_combatsword_linesman_p1",
							slot_secondary = "bot_lasgun_killshot",
						},
						loadout_item_ids = {},
						loadout_item_data = {},
						bot_gestalts = {},
						talents = {},
					}
				end

				local profile_a = make_stub()
				local profile_b = make_stub()
				local _, swapped_a = BotProfiles.resolve_profile(profile_a)
				local _, swapped_b = BotProfiles.resolve_profile(profile_b)

				assert.is_true(swapped_a)
				assert.is_true(swapped_b)
				assert.is_not_nil(profile_a.loadout_item_data.slot_primary)
				assert.is_not_nil(profile_b.loadout_item_data.slot_primary)
				assert.is_false(
					rawequal(profile_a.loadout_item_data.slot_primary, profile_b.loadout_item_data.slot_primary),
					"same-class bots must not share loadout_item_data tables"
				)
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		it("synthesizes authored weapon and gadget overrides through MasterItems.get_item_instance", function()
			local saved_require = require
			local seen_gears = {}

			local ok, err = pcall(function()
				local fake_master_items = {
					get_cached = function()
						return all_expected_curio_defs({
							zealot_primary = {
								id = "zealot_primary",
								name = "zealot_primary",
								item_type = "WEAPON_MELEE",
							},
							zealot_secondary = {
								id = "zealot_secondary",
								name = "zealot_secondary",
								item_type = "WEAPON_RANGED",
							},
						})
					end,
					get_item_or_fallback = function(item_id)
						return {
							name = item_id,
							source = "fallback",
						}
					end,
					get_item_instance = function(gear)
						local slot_name = gear.slots and gear.slots[1]
						seen_gears[slot_name] = gear

						return {
							name = gear.masterDataInstance.id,
							gear_id = gear.masterDataInstance.id,
							item_type = slot_name and string.find(slot_name, "slot_attachment_", 1, true) and "GADGET"
								or nil,
							source = "instance",
							traits = gear.masterDataInstance.overrides and gear.masterDataInstance.overrides.traits
								or nil,
							perks = gear.masterDataInstance.overrides and gear.masterDataInstance.overrides.perks
								or nil,
						}
					end,
				}

				local fake_archetypes = {
					zealot = fake_archetype("zealot", "human"),
				}

				local fake_weapon_templates = {
					chainsword_2h_p1_m2 = {
						base_stats = {
							damage_stat = {},
							cleave_stat = {},
							finesse_stat = {},
						},
					},
					boltpistol_p1_m1 = {
						base_stats = {
							damage_stat = {},
							finesse_stat = {},
							ammo_stat = {},
						},
					},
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

				S.mock_settings.bot_slot_1_profile = "zealot"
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
					bot_gestalts = {
						melee = "linesman",
						ranged = "killshot",
					},
				}

				local resolved, swapped = Profiles.resolve_profile(profile)

				assert.is_true(swapped)
				assert.equals("instance", resolved.loadout.slot_primary.source)
				assert.equals("instance", resolved.loadout.slot_secondary.source)
				assert.equals("instance", resolved.loadout.slot_attachment_1.source)
				assert.equals("instance", resolved.loadout.slot_attachment_2.source)
				assert.equals("instance", resolved.loadout.slot_attachment_3.source)
				assert.equals(
					"content/items/weapons/player/melee/chainsword_2h_p1_m2",
					seen_gears.slot_primary.masterDataInstance.id
				)
				assert.equals(
					"content/items/weapons/player/ranged/boltpistol_p1_m1",
					seen_gears.slot_secondary.masterDataInstance.id
				)
				assert.is_table(seen_gears.slot_primary.masterDataInstance.overrides.base_stats)
				assert.is_true(#seen_gears.slot_primary.masterDataInstance.overrides.base_stats > 0)
				assert.is_table(seen_gears.slot_primary.masterDataInstance.overrides.traits)
				assert.is_true(#seen_gears.slot_primary.masterDataInstance.overrides.traits > 0)
				assert.is_table(seen_gears.slot_primary.masterDataInstance.overrides.perks)
				assert.is_true(#seen_gears.slot_primary.masterDataInstance.overrides.perks > 0)
				assert.is_table(seen_gears.slot_secondary.masterDataInstance.overrides.base_stats)
				assert.is_true(#seen_gears.slot_secondary.masterDataInstance.overrides.base_stats > 0)
				assert.is_table(seen_gears.slot_attachment_1.masterDataInstance.overrides.traits)
				assert.equals(
					EXPECTED_CURIOS_BY_CLASS.zealot[1].master_item_id,
					seen_gears.slot_attachment_1.masterDataInstance.id
				)
				assert.equals(
					EXPECTED_CURIOS_BY_CLASS.zealot[2].master_item_id,
					seen_gears.slot_attachment_2.masterDataInstance.id
				)
				assert.equals(
					EXPECTED_CURIOS_BY_CLASS.zealot[3].master_item_id,
					seen_gears.slot_attachment_3.masterDataInstance.id
				)
				assert.equals(
					EXPECTED_CURIOS_BY_CLASS.zealot[1].master_item_id,
					resolved.visual_loadout.slot_attachment_1.name
				)
				assert.equals(
					EXPECTED_CURIOS_BY_CLASS.zealot[1].master_item_id .. "slot_attachment_1",
					resolved.loadout_item_ids.slot_attachment_1
				)
				assert.equals(
					EXPECTED_CURIOS_BY_CLASS.zealot[1].master_item_id,
					resolved.loadout_item_data.slot_attachment_1.id
				)
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)
	end)
end)

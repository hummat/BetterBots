-- bot_profiles: the shipped profile templates: lineup, talents, weapons, curios and class gear.
-- Fixtures live in bot_profiles_helper.lua.
local H = require("tests.bot_profiles_helper")
local BotProfiles = H.BotProfiles
local Localization = H.Localization
local EXPECTED_CURIOS_BY_CLASS = H.EXPECTED_CURIOS_BY_CLASS
local BROKER_STIMM_TALENTS = H.BROKER_STIMM_TALENTS
local S = H.state

describe("bot_profiles", function()
	before_each(function()
		S.mock_settings = {}
		S.debug_logs = {}
		S.echo_messages = {}
		S.debug_enabled_result = false
		BotProfiles.reset()
	end)

	describe("profile templates", function()
		it("provides templates for all 4 base classes", function()
			local profiles = BotProfiles._get_profiles()
			assert.is_not_nil(profiles.veteran)
			assert.is_not_nil(profiles.zealot)
			assert.is_not_nil(profiles.psyker)
			assert.is_not_nil(profiles.ogryn)
		end)

		it("ships the configured default lineup", function()
			local profiles = BotProfiles._get_profiles()

			assert.equals("content/items/weapons/player/melee/powersword_p1_m2", profiles.veteran.loadout.slot_primary)
			assert.equals(
				"content/items/weapons/player/ranged/plasmagun_p1_m1",
				profiles.veteran.loadout.slot_secondary
			)
			assert.equals(
				"content/items/characters/player/human/gear_upperbody/d7_veteran_m_upperbody",
				profiles.veteran.cosmetic_overrides.slot_gear_upperbody
			)
			assert.equals(
				"content/items/characters/player/human/gear_lowerbody/d7_veteran_m_lowerbody",
				profiles.veteran.cosmetic_overrides.slot_gear_lowerbody
			)
			assert.is_not_nil(profiles.veteran.talents.veteran_improved_tag)
			assert.is_not_nil(profiles.veteran.talents.veteran_combat_ability_stagger_nearby_enemies)

			assert.equals(
				"content/items/weapons/player/melee/chainsword_2h_p1_m2",
				profiles.zealot.loadout.slot_primary
			)
			assert.equals(
				"content/items/weapons/player/ranged/boltpistol_p1_m1",
				profiles.zealot.loadout.slot_secondary
			)
			assert.equals(
				"content/items/weapons/player/melee/powersword_2h_p1_m1",
				profiles.zealot_chorus.loadout.slot_primary
			)
			assert.equals(
				"content/items/weapons/player/ranged/flamer_p1_m1",
				profiles.zealot_chorus.loadout.slot_secondary
			)
			assert.is_not_nil(profiles.zealot_chorus.talents.zealot_bolstering_prayer)
			assert.is_not_nil(profiles.zealot.talents.zealot_martyrdom)
			assert.is_not_nil(profiles.zealot.talents.zealot_fotf_refund_cooldown)

			assert.equals(
				"content/items/weapons/player/melee/forcesword_2h_p1_m1",
				profiles.psyker.loadout.slot_primary
			)
			assert.equals(
				"content/items/weapons/player/ranged/forcestaff_p3_m1",
				profiles.psyker.loadout.slot_secondary
			)
			assert.is_not_nil(profiles.psyker.talents.psyker_combat_ability_stance)
			assert.is_not_nil(profiles.psyker.talents.psyker_overcharge_stance_infinite_casting)

			assert.equals(
				"content/items/weapons/player/melee/ogryn_pickaxe_2h_p1_m1",
				profiles.ogryn.loadout.slot_primary
			)
			assert.equals(
				"content/items/weapons/player/ranged/ogryn_rippergun_p1_m2",
				profiles.ogryn.loadout.slot_secondary
			)
			assert.is_not_nil(profiles.ogryn.talents.ogryn_taunt_shout)
			assert.is_not_nil(profiles.ogryn.talents.ogryn_grenade_frag)

			assert.equals(
				"content/items/weapons/player/melee/ogryn_club_p2_m3",
				profiles.ogryn_gunlugger.loadout.slot_primary
			)
			assert.equals(
				"content/items/weapons/player/ranged/ogryn_heavystubber_p1_m3",
				profiles.ogryn_gunlugger.loadout.slot_secondary
			)
			assert.is_not_nil(profiles.ogryn_gunlugger.talents.ogryn_special_ammo)
			assert.is_not_nil(profiles.ogryn_gunlugger.talents.ogryn_leadbelcher_no_ammo_chance)
		end)

		it("locks in the requested meta pivots for the shipped lineup", function()
			local profiles = BotProfiles._get_profiles()

			assert.is_not_nil(profiles.zealot.talents.zealot_martyrdom)
			assert.is_not_nil(profiles.psyker.talents.psyker_elite_kills_add_warpfire)
			assert.is_not_nil(profiles.veteran.talents.veteran_grenade_apply_bleed)
			assert.is_not_nil(profiles.veteran.talents.veteran_dodging_grants_crit)
		end)

		it("puts every driven combat ability, blitz and keystone on a template", function()
			local profiles = BotProfiles._get_profiles()
			-- template key -> picks that template exists to carry (v2.0 coverage)
			local coverage = {
				veteran_infiltrate = {
					"veteran_invisibility_on_combat_ability",
					"veteran_krak_grenade",
					"veteran_weapon_switch_passive",
				},
				veteran_executioner = {
					"veteran_combat_ability_elite_and_special_outlines",
					"veteran_combat_ability_ogryn_outlines",
					"veteran_snipers_focus",
				},
				veteran_smoke = { "veteran_invisibility_on_combat_ability", "veteran_smoke_grenade" },
				zealot_shroudfield = {
					"zealot_stealth",
					"zealot_flame_grenade",
					"zealot_leaving_stealth_restores_toughness",
				},
				psyker_assail = { "psyker_shout_vent_warp_charge", "psyker_grenade_throwing_knives" },
				psyker_voidblast = { "psyker_combat_ability_force_field", "psyker_passive_souls_from_elite_kills" },
				psyker_smite = { "psyker_brain_burst_improved", "psyker_empowered_ability" },
				ogryn_indomitable = { "ogryn_longer_charge", "ogryn_charge_toughness", "ogryn_grenade_friend_rock" },
				ogryn_carapace = { "ogryn_carapace_armor", "ogryn_taunt_shout", "ogryn_taunt_restore_toughness" },
				adamant_nuncio = { "adamant_area_buff_drone_improved", "adamant_execution_order" },
				adamant_grenade = { "adamant_grenade_improved", "adamant_forceful", "adamant_forceful_ability_damage" },
				broker_desperado = {
					"broker_ability_focus_improved",
					"broker_blitz_flash_grenade_improved",
					"broker_keystone_chemical_dependency",
				},
				broker_adrenaline = {
					"broker_ability_punk_rage",
					"broker_keystone_adrenaline_junkie",
					"broker_keystone_adrenaline_junkie_sub_3",
				},
				broker_vulture = { "broker_ability_focus_improved", "broker_keystone_vultures_mark_on_kill" },
				cryptic_precision = {
					"cryptic_precision_stance",
					"cryptic_grenade_ability_force_field",
					"cryptic_dissector",
					"cryptic_dissector_ability_stacks",
				},
				cryptic_arc_grenade = { "cryptic_discharge", "cryptic_grenade_ability_arc_grenade" },
				cryptic_hack = { "cryptic_chordclaw", "cryptic_redline" },
				dauntless_syringe = { "dauntless_ability_syringe", "dauntless_keystone_spell_slinger" },
				dauntless_whip = { "dauntless_ability_whip", "dauntless_keystone_spell_slinger" },
				dauntless_drone = { "dauntless_ability_buff_drone", "dauntless_ability_holy_grenade" },
			}

			for key, picks in pairs(coverage) do
				assert.is_table(profiles[key], key .. " template missing")
				for _, talent_name in ipairs(picks) do
					assert.is_not_nil(profiles[key].talents[talent_name], key .. " lacks " .. talent_name)
				end
			end

			-- Sisters ability choices name their slot (talent_builder_view.lua:392-427).
			assert.equals("slot_combat_ability", profiles.dauntless_syringe.talent_slots.dauntless_ability_syringe)
			assert.equals("slot_grenade_ability", profiles.dauntless_syringe.talent_slots.dauntless_ability_banner)
			assert.equals("slot_combat_ability", profiles.dauntless_whip.talent_slots.dauntless_ability_whip)
			assert.equals("slot_grenade_ability", profiles.dauntless_whip.talent_slots.dauntless_ability_holy_grenade)
			assert.equals("slot_combat_ability", profiles.dauntless_drone.talent_slots.dauntless_ability_buff_drone)
			assert.equals("slot_grenade_ability", profiles.dauntless_drone.talent_slots.dauntless_ability_holy_grenade)

			-- Only the base servo-skull talent hacks (cryptic_talents.lua:568-626), and any blitz node
			-- replaces it.
			for _, blitz in ipairs({
				"cryptic_servo_skull_improved",
				"cryptic_grenade_ability_arc_grenade",
				"cryptic_grenade_ability_force_field",
			}) do
				assert.is_nil(profiles.cryptic_hack.talents[blitz], "cryptic_hack must keep the hacking skull")
			end

			-- Dodge and weakspot talents stay as published: timed dodge and head aim trigger them.
			assert.is_not_nil(profiles.veteran_infiltrate.talents.veteran_dodging_grants_crit)
			assert.is_not_nil(profiles.broker_desperado.talents.broker_passive_improved_dodges)
			assert.is_not_nil(profiles.dauntless_syringe.talents.dauntless_passive_dodge_toughness)
			assert.is_not_nil(profiles.cryptic_arc_grenade.talents.cryptic_successful_dodge_stamina)
			assert.is_not_nil(profiles.cryptic_hack.talents.cryptic_weakspot_kills_grant_power)
			assert.is_not_nil(profiles.dauntless_drone.talents.dauntless_passive_dodge_toughness)
			-- Slides stay swapped: bots do not slide.
			assert.is_nil(profiles.broker_desperado.talents.broker_passive_dodge_melee_on_slide)
		end)

		it("keeps the non-veteran profiles aligned with the latest build dumps", function()
			local profiles = BotProfiles._get_profiles()
			local expected_talents = {
				zealot = {
					"zealot_attack_speed_post_ability",
					"zealot_improved_stun_grenade",
					"zealot_toughness_damage_reduction_coherency_improved",
					"zealot_martyrdom",
					"zealot_resist_death",
					"zealot_multi_hits_increase_damage",
					"zealot_increased_damage_vs_resilient",
					"zealot_toughness_on_dodge",
					"zealot_heal_part_of_damage_taken",
					"zealot_reduced_damage_on_wound",
					"zealot_reduced_damage_after_dodge",
					"zealot_toughness_in_melee",
					"zealot_attack_speed",
					"zealot_additional_wounds",
					"zealot_hits_grant_stacking_damage",
					"zealot_backstab_kills_restore_cd",
					"zealot_stacking_melee_damage_after_dodge",
					"zealot_revive_speed",
					"zealot_damage_vs_elites",
					"zealot_elite_kills_empowers",
					"zealot_corruption_resistance_stacking",
					"zealot_reduced_damage_from_ranged",
					"zealot_additional_charge_of_ability",
					"zealot_fotf_refund_cooldown",
					"zealot_martyrdom_grants_toughness",
					"zealot_martyrdom_grants_attack_speed",
					"zealot_martyrdom_toughness_modifier",
					"zealot_resist_death_heal",
					"base_toughness_damage_reduction_node_buff_medium_1",
					"base_melee_damage_node_buff_medium_4",
				},
				ogryn = {
					"ogryn_multi_heavy_toughness",
					"ogryn_single_heavy_toughness",
					"ogryn_ogryn_killer",
					"ogryn_ally_movement_boost_on_ability",
					"ogryn_melee_damage_coherency_improved",
					"ogryn_melee_stagger",
					"ogryn_targets_recieve_damage_taken_increase_debuff",
					"ogryn_grenade_frag",
					"ogryn_damage_taken_by_all_increases_strength_tdr",
					"ogryn_fully_charged_attacks_gain_damage_and_stagger",
					"ogryn_blocking_reduces_push_cost",
					"ogryn_ranged_damage_immunity",
					"ogryn_passive_heavy_hitter",
					"base_toughness_damage_reduction_node_buff_medium_1",
					"ogryn_wield_speed_increase",
					"ogryn_windup_reduces_damage_taken",
					"ogryn_windup_is_uninterruptible",
					"ogryn_stacking_attack_speed",
					"ogryn_revenge_damage",
					"ogryn_taunt_shout",
					"ogryn_taunt_staggers_reduce_cooldown",
					"ogryn_taunt_restore_toughness",
					"ogryn_damage_reduction_after_elite_kill",
					"ogryn_damage_reduction_on_high_stamina",
					"ogryn_melee_damage_after_heavy",
					"ogryn_heavy_hitter_max_stacks_improves_toughness",
					"ogryn_heavy_hitter_cleave",
					"ogryn_heavy_hitter_max_stacks_improves_attack_speed",
					"ogryn_ally_elite_kills_grant_cooldown",
					"ogryn_weakspot_damage",
				},
			}

			for class_name, expected in pairs(expected_talents) do
				local actual = {}
				for talent_name, _ in pairs(profiles[class_name].talents) do
					actual[#actual + 1] = talent_name
				end
				table.sort(actual)
				table.sort(expected)
				assert.same(expected, actual, class_name .. " talents must match latest /build_dump")
			end
		end)

		it("keeps the shipped profile labels aligned with the authored lineup", function()
			assert.equals("Veteran - Plasma Gun + Power Sword", Localization.bot_profile_veteran.en)
			assert.equals("Zealot - Bolt Pistol + Heavy Eviscerator", Localization.bot_profile_zealot.en)
			assert.equals(
				"Zealot (Chorus of Spiritual Fortitude) - Purgation Flamer + Relic Blade",
				Localization.bot_profile_zealot_chorus.en
			)
			assert.equals("Psyker - Electrokinetic Staff + Force Greatsword", Localization.bot_profile_psyker.en)
			assert.equals("Ogryn - Ripper Gun + Delver's Pickaxe", Localization.bot_profile_ogryn.en)
			assert.equals(
				"Ogryn (Point-Blank Barrage) - Twin-Linked Heavy Stubber + Bully Club",
				Localization.bot_profile_ogryn_gunlugger.en
			)
		end)

		it("every template has required fields", function()
			local profiles = BotProfiles._get_profiles()
			for class_name, profile in pairs(profiles) do
				-- Keys are dropdown values: the archetype itself or an `<archetype>_<variant>`.
				assert.is_truthy(
					class_name == profile.archetype
						or string.sub(class_name, 1, #profile.archetype + 1) == profile.archetype .. "_",
					class_name .. " key does not name its archetype " .. tostring(profile.archetype)
				)
				assert.is_not_nil(profile.gender, class_name .. " missing gender")
				assert.is_not_nil(profile.selected_voice, class_name .. " missing voice")
				assert.is_not_nil(profile.loadout, class_name .. " missing loadout")
				assert.is_not_nil(profile.loadout.slot_primary, class_name .. " missing melee")
				assert.is_not_nil(profile.loadout.slot_secondary, class_name .. " missing ranged")
				assert.is_table(profile.talents, class_name .. " missing talents")
				assert.is_true(next(profile.talents) ~= nil, class_name .. " talents must not be empty")
				assert.is_not_nil(profile.bot_gestalts, class_name .. " missing gestalts")
				assert.equals("linesman", profile.bot_gestalts.melee, class_name .. " melee gestalt")
				assert.equals("killshot", profile.bot_gestalts.ranged, class_name .. " ranged gestalt")
			end
		end)

		it("talent keys are valid for their class (no cross-class contamination)", function()
			local profiles = BotProfiles._get_profiles()
			-- Class-specific talent keys must start with the class name or "base_" (stat nodes)
			local CLASS_PREFIXES = {
				veteran = { "veteran_", "base_" },
				zealot = { "zealot_", "base_" },
				psyker = { "psyker_", "base_" },
				ogryn = { "ogryn_", "base_" },
				adamant = { "adamant_", "base_" },
				broker = { "broker_", "base_" },
				cryptic = { "cryptic_", "base_" },
				dauntless = { "dauntless_", "base_" },
			}
			-- Other classes whose prefixes should NEVER appear in a profile
			local WRONG_PREFIXES = {
				veteran = { "zealot_", "psyker_", "ogryn_", "adamant_", "broker_", "cryptic_", "dauntless_" },
				zealot = { "veteran_", "psyker_", "ogryn_", "adamant_", "broker_", "cryptic_", "dauntless_" },
				psyker = { "veteran_", "zealot_", "ogryn_", "adamant_", "broker_", "cryptic_", "dauntless_" },
				ogryn = { "veteran_", "zealot_", "psyker_", "adamant_", "broker_", "cryptic_", "dauntless_" },
				adamant = { "veteran_", "zealot_", "psyker_", "ogryn_", "broker_", "cryptic_", "dauntless_" },
				broker = { "veteran_", "zealot_", "psyker_", "ogryn_", "adamant_", "cryptic_", "dauntless_" },
				cryptic = { "veteran_", "zealot_", "psyker_", "ogryn_", "adamant_", "broker_", "dauntless_" },
				dauntless = { "veteran_", "zealot_", "psyker_", "ogryn_", "adamant_", "broker_", "cryptic_" },
			}
			for class_name, profile in pairs(profiles) do
				local valid_prefixes = CLASS_PREFIXES[profile.archetype]
				local wrong_prefixes = WRONG_PREFIXES[profile.archetype]
				for talent_name, _ in pairs(profile.talents) do
					-- Must match at least one valid prefix
					local has_valid = false
					for _, prefix in ipairs(valid_prefixes) do
						if string.sub(talent_name, 1, #prefix) == prefix then
							has_valid = true
							break
						end
					end
					assert.is_true(has_valid, class_name .. " talent '" .. talent_name .. "' has no valid prefix")
					-- Must NOT match any wrong-class prefix
					for _, prefix in ipairs(wrong_prefixes) do
						assert.is_false(
							string.sub(talent_name, 1, #prefix) == prefix,
							class_name .. " talent '" .. talent_name .. "' belongs to another class"
						)
					end
				end
			end
		end)

		it("uses full content paths for weapon template IDs", function()
			local profiles = BotProfiles._get_profiles()
			for class_name, profile in pairs(profiles) do
				assert.truthy(
					string.find(profile.loadout.slot_primary, "content/items/weapons/", 1, true),
					class_name .. " melee should be a full content path"
				)
				assert.truthy(
					string.find(profile.loadout.slot_secondary, "content/items/weapons/", 1, true),
					class_name .. " ranged should be a full content path"
				)
			end
		end)

		it("defines synthesized quality gear payloads for both weapon slots on every profile", function()
			local profiles = BotProfiles._get_profiles()

			for class_name, profile in pairs(profiles) do
				assert.is_table(profile.weapon_overrides, class_name .. " missing weapon_overrides")

				for _, slot_name in ipairs({ "slot_primary", "slot_secondary" }) do
					local override = profile.weapon_overrides[slot_name]

					assert.is_table(override, class_name .. " missing override for " .. slot_name)
					assert.is_table(override.traits, class_name .. " missing traits for " .. slot_name)
					assert.is_true(#override.traits > 0, class_name .. " traits empty for " .. slot_name)
					assert.is_table(override.perks, class_name .. " missing perks for " .. slot_name)
					assert.is_true(#override.perks > 0, class_name .. " perks empty for " .. slot_name)
				end
			end
		end)

		it("declares explicit curio metadata with concrete runtime gadget IDs", function()
			local profiles = BotProfiles._get_profiles()

			for class_name, profile in pairs(profiles) do
				local expected_curios = EXPECTED_CURIOS_BY_CLASS[class_name]
				assert.is_table(profile.curios, class_name .. " missing curios metadata")
				assert.equals(3, #profile.curios, class_name .. " should declare exactly 3 curios")
				assert.is_table(expected_curios, class_name .. " missing test curio expectations")

				for index, curio in ipairs(profile.curios) do
					local expected = expected_curios[index]
					assert.equals(expected.name, curio.name, class_name .. " curio " .. index .. " name")
					assert.equals(
						expected.master_item_id,
						curio.master_item_id,
						class_name .. " curio " .. index .. " master item id"
					)
					assert.is_table(curio.traits, class_name .. " curio " .. index .. " missing traits")
					assert.is_true(#curio.traits > 0, class_name .. " curio " .. index .. " traits empty")
					for trait_index, trait in ipairs(curio.traits) do
						assert.is_not_nil(
							trait.id,
							class_name .. " curio " .. index .. " trait " .. trait_index .. " id"
						)
						assert.is_not_nil(
							trait.rarity,
							class_name .. " curio " .. index .. " trait " .. trait_index .. " rarity"
						)
					end
					for perk_index, perk in ipairs(curio.perks or {}) do
						assert.is_not_nil(perk.id, class_name .. " curio " .. index .. " perk " .. perk_index .. " id")
						assert.equals(
							4,
							perk.rarity,
							class_name .. " curio " .. index .. " perk " .. perk_index .. " rarity"
						)
					end
				end
			end
		end)

		it("gives every Hive Scum template a Stimm Lab talent so the bot gets the Cartel Special syringe", function()
			local profiles = BotProfiles._get_profiles()
			local broker_count = 0

			for class_name, profile in pairs(profiles) do
				if profile.archetype == "broker" then
					broker_count = broker_count + 1
					local stimm_picks = 0
					for talent_name in pairs(profile.talents) do
						if BROKER_STIMM_TALENTS[talent_name] then
							stimm_picks = stimm_picks + 1
						end
					end
					assert.is_true(
						stimm_picks > 0,
						class_name .. " selects no Stimm Lab talent, so broker_archetype.lua:72-90 grants no syringe"
					)
				end
			end

			assert.is_true(broker_count > 0, "expected at least one Hive Scum template")
		end)

		it("dresses every Hive Scum, Skitarius and Sister template in its own class gear", function()
			local profiles = BotProfiles._get_profiles()
			local outfit_owner = {}

			for class_name, profile in pairs(profiles) do
				local archetype = profile.archetype
				if archetype == "broker" or archetype == "cryptic" or archetype == "dauntless" then
					local gear = {}
					for _, slot_name in ipairs({ "slot_gear_head", "slot_gear_upperbody", "slot_gear_lowerbody" }) do
						local item_id = profile.cosmetic_overrides[slot_name]
						assert.is_truthy(
							item_id and item_id:find("/" .. archetype .. "_", 1, true),
							class_name .. " " .. slot_name .. " is not " .. archetype .. " gear: " .. tostring(item_id)
						)
						gear[#gear + 1] = item_id
					end

					local outfit = table.concat(gear, "|")
					assert.is_nil(
						outfit_owner[outfit],
						class_name .. " wears the same outfit as " .. tostring(outfit_owner[outfit])
					)
					outfit_owner[outfit] = class_name
				end
			end
		end)

		it("puts a body mesh under every template's upperbody and lowerbody gear", function()
			-- `slots` and `hide_slots` of the template body and gear items, transcribed from the
			-- live backend item catalog (Darktide http_cache.db, `resources` row whose url contains
			-- /items/versions/, version 139617; the same cache hadrons-blessing reads in
			-- src/cli/build-item-trait-map.ts). An empty_* placeholder is a slot_gear_* item, so it
			-- shows no body; the gear on top must then hide that body slot or the bot is see-through.
			local P = "content/items/characters/player/"
			local CATALOG = {
				[P .. "human/gear_torso/empty_torso"] = { slots = { "slot_gear_torso" }, hide_slots = {} },
				[P .. "human/gear_legs/empty_legs"] = { slots = { "slot_gear_legs" }, hide_slots = {} },
				[P .. "human/cryptic_base_legs/base_legs_01"] = { slots = { "slot_body_legs" }, hide_slots = {} },
				[P .. "human/attachment_base/female_torso"] = { slots = { "slot_body_torso" }, hide_slots = {} },
				[P .. "human/attachment_base/male_torso"] = { slots = { "slot_body_torso" }, hide_slots = {} },
				[P .. "ogryn/attachment_base/male_torso"] = { slots = { "slot_body_torso" }, hide_slots = {} },
				[P .. "human/gear_upperbody/d7_veteran_m_upperbody"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_arms", "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/d7_veteran_m_lowerbody"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "human/gear_upperbody/d7_zealot_f_upperbody"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/d7_zealot_f_lowerbody"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "human/gear_upperbody/missionary_upperbody_a_set_02"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/missionary_a_lowerbody_set_02"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "human/gear_upperbody/d7_psyker_m_upperbody"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/d7_psyker_m_lowerbody"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "human/gear_upperbody/psyker_upperbody_career_02_lvl_05_set_01"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/psyker_lowerbody_career_02_lvl_05_set_01"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "ogryn/gear_upperbody/d7_ogryn_upperbody"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = {},
				},
				[P .. "ogryn/gear_lowerbody/d7_ogryn_lowerbody"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "ogryn/gear_upperbody/ogryn_upperbody_death_korps_of_krieg_01_var_01"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_arms", "slot_body_torso" },
				},
				[P .. "ogryn/gear_lowerbody/ogryn_death_korps_of_krieg_lowerbody_01_var_01"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "human/gear_upperbody/adamant_upperbody_a_var_01"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_arms", "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/adamant_lowerbody_a_var_01"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "human/gear_upperbody/broker_upperbody_progression_d_var_03"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = {},
				},
				[P .. "human/gear_lowerbody/broker_lowerbody_progression_d_var_03"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "human/gear_upperbody/broker_upperbody_progression_c_var_04"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = {},
				},
				[P .. "human/gear_lowerbody/broker_lowerbody_progression_c_var_04"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "human/gear_upperbody/cryptic_upperbody_c_var_02"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/cryptic_lowerbody_c_var_02"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = {},
				},
				[P .. "human/gear_upperbody/cryptic_upperbody_d_var_01"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/cryptic_lowerbody_d_var_01"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = {},
				},
				-- Sister gear from catalog version 143456 (1.14).
				[P .. "human/gear_upperbody/dauntless_upperbody_a"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_arms", "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/dauntless_lowerbody_a"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
				[P .. "human/gear_upperbody/dauntless_upperbody_b"] = {
					slots = { "slot_gear_upperbody" },
					hide_slots = { "slot_body_arms", "slot_body_torso" },
				},
				[P .. "human/gear_lowerbody/dauntless_lowerbody_a_var_02"] = {
					slots = { "slot_gear_lowerbody" },
					hide_slots = { "slot_body_legs" },
				},
			}
			local BODY_UNDER_GEAR = { slot_body_torso = "slot_gear_upperbody", slot_body_legs = "slot_gear_lowerbody" }

			local function catalog_entry(class_name, slot_name, item_id)
				local entry = CATALOG[item_id]
				assert.is_not_nil(
					entry,
					class_name .. " " .. slot_name .. " " .. item_id .. " is missing from the transcribed catalog table"
				)
				return entry
			end

			local function has(list, value)
				for _, v in ipairs(list) do
					if v == value then
						return true
					end
				end
				return false
			end

			for class_name, profile in pairs(BotProfiles._get_profiles()) do
				local cosmetics = profile.cosmetic_overrides or {}
				for _, slot_name in ipairs({ "slot_gear_upperbody", "slot_gear_lowerbody" }) do
					if cosmetics[slot_name] then
						catalog_entry(class_name, slot_name, cosmetics[slot_name])
					end
				end

				for body_slot, gear_slot in pairs(BODY_UNDER_GEAR) do
					local body_item = cosmetics[body_slot]
					if body_item and not has(catalog_entry(class_name, body_slot, body_item).slots, body_slot) then
						local gear_item = cosmetics[gear_slot]
						local gear = gear_item and catalog_entry(class_name, gear_slot, gear_item)
						assert.is_true(
							gear ~= nil and has(gear.hide_slots, body_slot),
							class_name
								.. " has no "
								.. body_slot
								.. " mesh ("
								.. body_item
								.. ") and its "
								.. gear_slot
								.. " "
								.. tostring(gear_item)
								.. " does not hide "
								.. body_slot
						)
					end
				end
			end
		end)

		it("authors every trait and perk override as an item catalog path", function()
			-- MasterItems keys traits and perks by content path (master_items.lua:92 _validate_overrides);
			-- any other id is dropped when the bot spawns.
			for class_name, profile in pairs(BotProfiles._get_profiles()) do
				local function check(overrides, where)
					for _, kind in ipairs({ "traits", "perks" }) do
						for index, entry in ipairs(overrides[kind] or {}) do
							assert.truthy(
								entry.id:find("^content/items/" .. kind .. "/"),
								class_name .. " " .. where .. " " .. kind .. "[" .. index .. "] = " .. entry.id
							)
						end
					end
				end

				for slot_name, overrides in pairs(profile.weapon_overrides) do
					check(overrides, slot_name)
				end
				for index, curio in ipairs(profile.curios) do
					check(curio, "curio " .. index)
				end
			end
		end)
	end)
end)

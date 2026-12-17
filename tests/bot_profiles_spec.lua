-- bot_profiles_spec.lua — tests for default bot profiles module (#45)

-- Stub `require` for game modules that aren't available in the test environment.
-- Returns nil for game-only modules so resolve_profile gracefully fails without crashing.
local _original_require = require

-- Mirrors the 1.14 engine's slot-aware base talent merge for archetypes. The
-- local parser no longer runs this merge; ProfileUtils does for backend profiles.
local function engine_base_talents(archetype, selected_talents)
	local out_talents = {}
	local conditional_talents = {}

	for talent_name, talent_data in pairs(archetype.base_talents) do
		out_talents[talent_name] = talent_data
		conditional_talents[talent_name] = { tier = talent_data.tier, target_slot = talent_data.target_slot }
	end

	if archetype.conditional_base_talents then
		for talent_name, selection_data in pairs(selected_talents or {}) do
			conditional_talents[talent_name] = selection_data
		end
		for talent_name, talent_data in pairs(archetype.conditional_base_talents) do
			local result = archetype.conditional_base_talent_funcs[talent_name](conditional_talents)
			if result then
				out_talents[talent_name] = type(result) == "table" and result or talent_data
			end
		end
	end

	return out_talents
end

local function add_archetype_base_talents(profile, talents)
	local has_target_slot = {}
	for _, talent_data in pairs(talents) do
		local target_slot = talent_data.target_slot
		if target_slot then
			has_target_slot[target_slot] = true
		end
	end

	for talent_name, base_talent_data in pairs(engine_base_talents(profile.archetype, talents)) do
		local target_slot = base_talent_data.target_slot
		if not (target_slot and has_target_slot[target_slot]) then
			local talent_data = talents[talent_name] or { tier = 0 }
			talent_data.tier = talent_data.tier + base_talent_data.tier
			talent_data.target_slot = base_talent_data.target_slot
			talents[talent_name] = talent_data
		end
	end
end

local engine_profile_parser = {
	parse_profile = function(profile, character_id)
		profile.character_id = character_id
		profile.selected_nodes = profile.selected_nodes or {}
		profile.talent_points = profile.talent_points or 0
		profile.expertise_points = profile.expertise_points or 0
		profile.talents = profile.talents or {}
		profile.runtime_talents = profile.runtime_talents or {}
	end,
}

rawset(_G, "require", function(modname)
	if modname == "scripts/utilities/player_talents/player_talents" then
		return { add_archetype_base_talents = add_archetype_base_talents }
	end
	if
		modname == "scripts/backend/master_items"
		or modname == "scripts/utilities/local_profile_backend_parser"
		or modname == "scripts/settings/archetype/archetypes"
	then
		return nil
	end
	return _original_require(modname)
end)

-- Real archetypes always carry base_talents (scripts/settings/archetype/archetypes/*.lua).
local function fake_archetype(name, breed)
	return { name = name, breed = breed, base_talents = {} }
end

local _mock_settings = {}
local _debug_logs = {}
local _echo_messages = {}
local _debug_enabled_result = false

local mock_mod = {
	get = function(_self, setting_id)
		return _mock_settings[setting_id]
	end,
	hook = function() end,
	echo = function(_self, msg)
		_echo_messages[#_echo_messages + 1] = msg
	end,
}

local BotProfiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
local BotProfileTemplates = dofile("scripts/mods/BetterBots/bot_profile_templates.lua").load(function(filename)
	return dofile("scripts/mods/BetterBots/" .. filename .. ".lua")
end)
local Localization = dofile("scripts/mods/BetterBots/BetterBots_localization.lua")

BotProfiles.init({
	mod = mock_mod,
	debug_log = function(key, fixed_t, message, interval, level)
		_debug_logs[#_debug_logs + 1] = {
			key = key,
			fixed_t = fixed_t,
			message = message,
			interval = interval,
			level = level,
		}
	end,
	debug_enabled = function()
		return _debug_enabled_result
	end,
	profile_templates = BotProfileTemplates,
})

local VANILLA_PROFILE = {
	archetype = "veteran",
	current_level = 1,
	gender = "male",
	selected_voice = "veteran_male_a",
	loadout = {
		slot_primary = "bot_combatsword_linesman_p1",
		slot_secondary = "bot_lasgun_killshot",
		slot_gear_head = "some_helmet",
	},
	bot_gestalts = {
		melee = "linesman",
		ranged = "killshot",
	},
	talents = {},
}

local EXPECTED_CURIO_NAME = "Blessed Bullet (Reliquary)"
local EXPECTED_CURIO_MASTER_ITEM_ID = "content/items/gadgets/defensive_gadget_11"
local EXPECTED_CURIOS_BY_CLASS = {
	veteran = {
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	},
	zealot = {
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	},
	psyker = {
		{ name = "Herald's Seal (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_14" },
		{ name = "Mechanicus Icon Illustrious (Casket)", master_item_id = "content/items/gadgets/defensive_gadget_18" },
		{ name = "Guardian of the Lost (Casket)", master_item_id = "content/items/gadgets/defensive_gadget_19" },
	},
	ogryn = {
		{ name = "Laurel of the Righteous (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_15" },
		{ name = "Laurel of the Just (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_16" },
		{ name = "Herald's Seal (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_14" },
	},
	adamant_charge = {
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	},
	adamant_stance = {
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	},
	broker_rage = {
		{
			name = "Gilded Inquisitorial Rosette (Reliquary)",
			master_item_id = "content/items/gadgets/defensive_gadget_10",
		},
		{ name = "Scrap of Scripture (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_8" },
		{ name = "Laurel of the Righteous (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_15" },
	},
}
EXPECTED_CURIOS_BY_CLASS.psyker_dome = EXPECTED_CURIOS_BY_CLASS.psyker
EXPECTED_CURIOS_BY_CLASS.psyker_shriek = EXPECTED_CURIOS_BY_CLASS.psyker
for _, class_name in ipairs({
	"zealot_chorus",
	"broker_stimm",
	"cryptic_discharge",
	"cryptic_chordclaw",
	"ogryn_gunlugger",
	"dauntless_banner",
	"dauntless_prayer",
	"veteran_infiltrate",
	"veteran_executioner",
	"veteran_smoke",
	"zealot_shroudfield",
	"psyker_assail",
	"psyker_voidblast",
	"psyker_smite",
	"ogryn_indomitable",
	"ogryn_carapace",
	"adamant_grenade",
	"broker_desperado",
	"broker_adrenaline",
	"broker_vulture",
	"dauntless_syringe",
	"dauntless_whip",
	"cryptic_arc_grenade",
	"cryptic_hack",
	"dauntless_drone",
}) do
	EXPECTED_CURIOS_BY_CLASS[class_name] = EXPECTED_CURIOS_BY_CLASS.adamant_charge
end
EXPECTED_CURIOS_BY_CLASS.adamant_nuncio = {
	{
		name = "Gilded Inquisitorial Rosette (Reliquary)",
		master_item_id = "content/items/gadgets/defensive_gadget_10",
	},
	{ name = "Scrap of Scripture (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_8" },
	{
		name = "Gilded Inquisitorial Rosette (Reliquary)",
		master_item_id = "content/items/gadgets/defensive_gadget_10",
	},
}
EXPECTED_CURIOS_BY_CLASS.cryptic_precision = {
	{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	{ name = "Gilded Mandible (Caged)", master_item_id = "content/items/gadgets/defensive_gadget_4" },
}

-- Keys of TalentSettings.broker_stimm, transcribed from the _generate_stimm_talent calls in
-- ../Darktide-Source-Code scripts/settings/talent/talent_settings_broker.lua:499-769 (1.13.4).
-- broker_archetype.lua:72-90 grants the Cartel Special syringe only when the profile selects
-- one of these; scripts/profile_template_check.lua checks template picks against the live tree.
local BROKER_STIMM_TALENTS = {
	broker_stimm_celerity_1 = true,
	broker_stimm_celerity_2 = true,
	broker_stimm_celerity_3 = true,
	broker_stimm_celerity_4 = true,
	broker_stimm_celerity_5a = true,
	broker_stimm_celerity_5b = true,
	broker_stimm_celerity_5c = true,
	broker_stimm_combat_1 = true,
	broker_stimm_combat_2 = true,
	broker_stimm_combat_3 = true,
	broker_stimm_combat_4a = true,
	broker_stimm_combat_5a = true,
	broker_stimm_combat_4b = true,
	broker_stimm_combat_5b = true,
	broker_stimm_combat_4c = true,
	broker_stimm_combat_5c = true,
	broker_stimm_durability_1 = true,
	broker_stimm_durability_2 = true,
	broker_stimm_durability_3 = true,
	broker_stimm_durability_4 = true,
	broker_stimm_durability_5a = true,
	broker_stimm_durability_5b = true,
	broker_stimm_concentration_1 = true,
	broker_stimm_concentration_2 = true,
	broker_stimm_concentration_3 = true,
	broker_stimm_concentration_4 = true,
	broker_stimm_concentration_5a = true,
	broker_stimm_concentration_5b = true,
	broker_stimm_concentration_5c = true,
}

local function all_expected_curio_defs(extra)
	local defs = extra or {}

	for _, curios in pairs(EXPECTED_CURIOS_BY_CLASS) do
		for _, curio in ipairs(curios) do
			defs[curio.master_item_id] = defs[curio.master_item_id]
				or {
					id = curio.master_item_id,
					name = curio.master_item_id,
					item_type = "GADGET",
				}
		end
	end

	return defs
end

describe("bot_profiles", function()
	before_each(function()
		_mock_settings = {}
		_debug_logs = {}
		_echo_messages = {}
		_debug_enabled_result = false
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

	describe("resolve_profile (pass-through cases)", function()
		it("passes through when setting is none", function()
			_mock_settings.bot_slot_1_profile = "none"
			local resolved, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE)
			assert.is_false(swapped)
			assert.equals("veteran", resolved.archetype)
		end)

		it("passes through when setting is nil (uninitialized)", function()
			local _, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE)
			assert.is_false(swapped)
		end)

		it("passes through when spawn counter exceeds slot count", function()
			_mock_settings.bot_slot_1_profile = "zealot"
			_mock_settings.bot_slot_2_profile = "zealot"
			_mock_settings.bot_slot_3_profile = "zealot"
			_mock_settings.bot_slot_4_profile = "zealot"
			_mock_settings.bot_slot_5_profile = "zealot"
			for _ = 1, 5 do
				BotProfiles.resolve_profile(VANILLA_PROFILE)
			end
			local _, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE) -- slot 6: overflow
			assert.is_false(swapped)
		end)

		it("resets spawn counter correctly", function()
			_mock_settings.bot_slot_1_profile = "zealot"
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
			_debug_enabled_result = true
			for _ = 1, 20 do
				BotProfiles.reset()
				_debug_logs = {}
				_mock_settings.bot_slot_1_profile = "zealot"
				for i = 2, 5 do
					_mock_settings["bot_slot_" .. i .. "_profile"] = "random"
				end
				for _ = 1, 5 do
					BotProfiles.resolve_profile(VANILLA_PROFILE)
				end

				-- Resolution fails without game items, so each slot's failure log names its template.
				local drawn = {}
				for _, entry in ipairs(_debug_logs) do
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
			_mock_settings.bot_slot_1_profile = "zealot"
			_debug_enabled_result = true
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
			assert.equals(1, #_debug_logs)
			assert.equals("bot_profiles:yield_character_id:1", _debug_logs[1].key)
			assert.equals(0, _debug_logs[1].fixed_t)
			assert.matches("preserving external profile for bot slot 1", _debug_logs[1].message, 1, true)
			assert.matches("char-vet-001", _debug_logs[1].message, 1, true)
		end)

		it("does NOT yield for Tertium 'None' slots (character_id but no name)", function()
			_mock_settings.bot_slot_1_profile = "zealot"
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
			_mock_settings.bot_slot_1_profile = "zealot"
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
			_mock_settings.bot_slot_1_profile = "ogryn"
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
			_mock_settings.bot_slot_1_profile = "ogryn"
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
				_mock_settings.bot_slot_1_profile = "zealot"
				local profile = { archetype = archetype, loadout = {}, talents = {} }
				local _, swapped = BotProfiles.resolve_profile(profile)
				assert.is_false(swapped, "should yield for " .. archetype)
			end
		end)

		it("does not yield for veteran archetype", function()
			_mock_settings.bot_slot_1_profile = "zealot"
			-- Will try to resolve but MasterItems is nil → returns false
			-- The important thing: it did NOT yield at the archetype guard
			_debug_enabled_result = true
			BotProfiles.resolve_profile(VANILLA_PROFILE)
			-- If it yielded at archetype guard, there'd be no debug log about resolution
			-- If it passed through, it would try to resolve and fail (MasterItems nil)
			-- Either way, swapped=false, but we can check logs to confirm it got past the guard
		end)
	end)

	describe("profile overwrite guard (#65)", function()
		it("does NOT set flags on pass-through (setting=none)", function()
			_mock_settings.bot_slot_1_profile = "none"
			local resolved, swapped = BotProfiles.resolve_profile(VANILLA_PROFILE)
			assert.is_false(swapped)
			assert.is_nil(resolved.is_local_profile)
			assert.is_nil(resolved._bb_resolved)
		end)

		it("does NOT set flags on pass-through (Tertium yield)", function()
			_mock_settings.bot_slot_1_profile = "ogryn"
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
				_mock_settings["bot_slot_" .. i .. "_profile"] = "zealot"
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

				_mock_settings.bot_slot_1_profile = "zealot"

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

				_mock_settings.bot_slot_1_profile = "zealot"
				_mock_settings.bot_slot_2_profile = "zealot"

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

				_mock_settings.bot_slot_1_profile = "zealot"
				_mock_settings.bot_weapon_quality = "max"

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

					_mock_settings.bot_slot_1_profile = class_name
					_mock_settings.bot_weapon_quality = "max"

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
				_mock_settings.bot_slot_1_profile = "zealot"
				_mock_settings.bot_slot_2_profile = "zealot"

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
					_mock_settings.bot_slot_1_profile = case.template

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
				_mock_settings.bot_slot_1_profile = "broker_stimm"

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

				_mock_settings.bot_slot_1_profile = "zealot"
				_mock_settings.bot_weapon_quality = "max"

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

		it("warns about each trait or perk id the item catalog lacks", function()
			-- MasterItems._validate_overrides drops unknown override ids silently, so a misspelled
			-- blessing would ship a bot without it.
			local saved_require = require
			local warnings = {}
			local template = BotProfileTemplates.DEFAULT_PROFILE_TEMPLATES.zealot
			local missing_id = template.weapon_overrides.slot_primary.traits[1].id

			local ok, err = pcall(function()
				local catalog = all_expected_curio_defs()
				local function add_ids(overrides)
					for _, kind in ipairs({ "traits", "perks" }) do
						for _, entry in ipairs(overrides[kind] or {}) do
							catalog[entry.id] = { id = entry.id }
						end
					end
				end
				for _, overrides in pairs(template.weapon_overrides) do
					add_ids(overrides)
				end
				for _, curio in ipairs(template.curios) do
					add_ids(curio)
				end
				catalog[missing_id] = nil

				local fake_master_items = {
					get_cached = function()
						return catalog
					end,
					get_item_or_fallback = function(item_id)
						return { name = item_id, source = "fallback" }
					end,
					get_item_instance = function(gear)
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

				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = {
						get = mock_mod.get,
						hook = mock_mod.hook,
						echo = mock_mod.echo,
						warning = function(_self, msg)
							warnings[#warnings + 1] = msg
						end,
					},
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.reset()

				_mock_settings.bot_slot_1_profile = "zealot"
				_mock_settings.bot_weapon_quality = "max"

				local _, swapped = Profiles.resolve_profile({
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
				})

				assert.is_true(swapped, "a dropped blessing must not block the profile swap")
				local catalog_warnings = {}
				for _, message in ipairs(warnings) do
					if message:find("item catalog", 1, true) then
						catalog_warnings[#catalog_warnings + 1] = message
					end
				end
				assert.equals(
					1,
					#catalog_warnings,
					"one warning for the one missing id; got: [" .. table.concat(warnings, " | ") .. "]"
				)
				assert.truthy(catalog_warnings[1]:find(missing_id, 1, true), catalog_warnings[1])
				assert.truthy(catalog_warnings[1]:find("slot_primary", 1, true), catalog_warnings[1])
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		it("still swaps and warns when the weapon_templates engine module is unavailable", function()
			-- Guards against Fatshark renaming the weapon_templates content path:
			-- a failing require must not throw through the add_bot hook.
			local saved_require = require
			local warnings = {}

			local ok, err = pcall(function()
				local seen_gears = {}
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
						error("weapon_templates path changed in patch X.Y")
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

				_mock_settings.bot_slot_1_profile = "zealot"
				_mock_settings.bot_weapon_quality = "max"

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
				local resolved, swapped = Profiles.resolve_profile(vanilla)

				assert.is_true(swapped, "must still swap weapons when weapon_templates is unavailable")
				assert.equals("instance", resolved.loadout.slot_primary.source)
				assert.equals("instance", resolved.loadout.slot_secondary.source)
				-- base_stats fallback: empty array (the loop didn't execute), not nil.
				assert.is_table(seen_gears.slot_primary.masterDataInstance.overrides.base_stats)
				assert.equals(0, #seen_gears.slot_primary.masterDataInstance.overrides.base_stats)

				local saw_warning = false
				for i = 1, #warnings do
					if warnings[i]:find("weapon_templates engine module unavailable", 1, true) then
						saw_warning = true
						break
					end
				end
				assert.is_true(
					saw_warning,
					"must warn once when the weapon_templates require fails; got: ["
						.. table.concat(warnings, " | ")
						.. "]"
				)
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		it("skips a curio slot whose master_item_id is missing and warns about it", function()
			local saved_require = require
			local warnings = {}

			local ok, err = pcall(function()
				local seen_gears = {}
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

				-- Rewrite one shipped curio's master_item_id to nil before resolution.
				local profiles_table = Profiles._get_profiles()
				profiles_table.zealot.curios[2].master_item_id = nil

				_mock_settings.bot_slot_1_profile = "zealot"
				_mock_settings.bot_weapon_quality = "max"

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
				local resolved, swapped = Profiles.resolve_profile(vanilla)

				assert.is_true(swapped, "weapon resolution still succeeds; curio is skipped, not fatal")
				assert.is_nil(seen_gears.slot_attachment_2, "attachment_2 must not go through get_item_instance")
				assert.equals("instance", resolved.loadout.slot_attachment_1.source)
				assert.equals("instance", resolved.loadout.slot_attachment_3.source)

				local saw_warning = false
				for i = 1, #warnings do
					if
						warnings[i]:find("skipping runtime curio", 1, true)
						and warnings[i]:find("slot_attachment_2", 1, true)
						and warnings[i]:find("zealot", 1, true)
					then
						saw_warning = true
						break
					end
				end
				assert.is_true(
					saw_warning,
					"must warn unconditionally when a curio master_item_id is missing; got: ["
						.. table.concat(warnings, " | ")
						.. "]"
				)
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		describe("set_profile hook", function()
			it("register_hooks registers BotPlayer.set_profile hook", function()
				local hooked_targets = {}
				local hook_mod = {
					get = function(_self, setting_id)
						return _mock_settings[setting_id]
					end,
					hook = function(_self, target, method, _handler)
						hooked_targets[#hooked_targets + 1] = { target = target, method = method }
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()

				local found_add_bot = false
				local found_set_profile = false
				for _, h in ipairs(hooked_targets) do
					if h.target == "BotSynchronizerHost" and h.method == "add_bot" then
						found_add_bot = true
					end
					if h.target == "BotPlayer" and h.method == "set_profile" then
						found_set_profile = true
					end
				end
				assert.is_true(found_add_bot, "must hook BotSynchronizerHost.add_bot")
				assert.is_true(found_set_profile, "must hook BotPlayer.set_profile")
			end)

			it("blocks set_profile when existing profile has _bb_resolved within time window", function()
				local set_profile_handler
				local debug_logs = {}
				local echo_messages = {}
				local hook_mod = {
					get = function(_self, setting_id)
						return _mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if target == "BotPlayer" and method == "set_profile" then
							set_profile_handler = handler
						end
					end,
					echo = function(_self, msg)
						echo_messages[#echo_messages + 1] = msg
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function(key, fixed_t, message, interval, level)
						debug_logs[#debug_logs + 1] = {
							key = key,
							fixed_t = fixed_t,
							message = message,
							interval = interval,
							level = level,
						}
					end,
					debug_enabled = function()
						return true
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()
				assert.is_not_nil(set_profile_handler, "handler must be captured")

				-- Simulate a recent resolve: set timestamp to now
				Profiles._set_last_resolve_t(os.clock())

				local original_called = false
				local original_func = function(_self, _profile)
					original_called = true
				end
				local bot_self = {
					_profile = { _bb_resolved = true, archetype = "zealot" },
				}
				local new_profile = { archetype = "zealot", _from_network = true }

				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_false(original_called, "should block overwrite for _bb_resolved profile within window")
				assert.is_nil(bot_self._profile._bb_resolved, "sentinel consumed after block")
				-- Warning echo must be emitted (unconditional, production-visible)
				assert.equals(1, #echo_messages)
				assert.matches("BetterBots WARNING", echo_messages[1], 1, true)
				assert.matches("blocked network-sync profile overwrite", echo_messages[1], 1, true)
				-- Debug log also emitted (debug_enabled=true)
				assert.equals(1, #debug_logs)
				assert.equals("bot_profiles:set_profile_blocked", debug_logs[1].key)
				assert.equals(0, debug_logs[1].fixed_t)
				assert.is_nil(debug_logs[1].interval)
				assert.equals("info", debug_logs[1].level)
				assert.equals("blocked lossy network-sync profile overwrite", debug_logs[1].message)

				-- Second call should pass through (sentinel consumed)
				original_called = false
				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_true(original_called, "should allow subsequent updates after sentinel consumed")
				assert.equals(2, #debug_logs)
				assert.equals("bot_profiles:set_profile_passthrough", debug_logs[2].key)
				assert.equals(0, debug_logs[2].fixed_t)
				assert.is_nil(debug_logs[2].interval)
				assert.equals("debug", debug_logs[2].level)
				assert.equals("allowed profile update (no _bb_resolved sentinel)", debug_logs[2].message)
			end)

			it("does NOT block set_profile when time window has expired", function()
				local set_profile_handler
				local echo_messages = {}
				local hook_mod = {
					get = function(_self, setting_id)
						return _mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if target == "BotPlayer" and method == "set_profile" then
							set_profile_handler = handler
						end
					end,
					echo = function(_self, msg)
						echo_messages[#echo_messages + 1] = msg
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()
				assert.is_not_nil(set_profile_handler, "handler must be captured")

				-- Simulate an expired window: set timestamp to 10 s in the past
				Profiles._set_last_resolve_t(os.clock() - 10)

				local original_called = false
				local original_func = function(_self, _profile)
					original_called = true
				end
				local bot_self = {
					_profile = { _bb_resolved = true, archetype = "zealot" },
				}
				local new_profile = { archetype = "zealot" }

				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_true(original_called, "should allow update after time window expires")
				-- No warning echo — window expired, not blocked
				assert.equals(0, #echo_messages)
				-- Sentinel untouched (hook passed through without consuming it)
				assert.is_true(bot_self._profile._bb_resolved, "sentinel untouched when window expired")
			end)

			it("allows set_profile when existing profile is NOT _bb_resolved", function()
				local set_profile_handler
				local debug_logs = {}
				local hook_mod = {
					get = function(_self, setting_id)
						return _mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if target == "BotPlayer" and method == "set_profile" then
							set_profile_handler = handler
						end
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function(key, fixed_t, message, interval, level)
						debug_logs[#debug_logs + 1] = {
							key = key,
							fixed_t = fixed_t,
							message = message,
							interval = interval,
							level = level,
						}
					end,
					debug_enabled = function()
						return true
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()

				local original_called = false
				local original_func = function(_self, _profile)
					original_called = true
				end
				local bot_self = {
					_profile = { archetype = "veteran" },
				}
				local new_profile = { archetype = "veteran" }

				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_true(original_called, "should allow overwrite for vanilla profile")
				assert.equals(1, #debug_logs)
				assert.equals("bot_profiles:set_profile_passthrough", debug_logs[1].key)
				assert.equals(0, debug_logs[1].fixed_t)
				assert.is_nil(debug_logs[1].interval)
				assert.equals("debug", debug_logs[1].level)
				assert.equals("allowed profile update (no _bb_resolved sentinel)", debug_logs[1].message)
			end)

			it("allows set_profile when no existing profile (first assignment)", function()
				local set_profile_handler
				local hook_mod = {
					get = function(_self, setting_id)
						return _mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if target == "BotPlayer" and method == "set_profile" then
							set_profile_handler = handler
						end
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()

				local original_called = false
				local original_func = function(_self, _profile)
					original_called = true
				end
				local bot_self = { _profile = nil }
				local new_profile = { archetype = "zealot" }

				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_true(original_called, "should allow first profile assignment")
			end)
		end)

		describe("bot name fallback", function()
			local PLACEHOLDER = "<bot_character_name>"
			local SKITARIUS_PATTERN = "^%a+%-%a+ %d+$"

			-- Transcribed from ../Darktide-Source-Code scripts/utilities/profile_utils.lua:727-741
			-- with BotSettings.bot_names cut to one name per gender
			-- (settings/bot/bot_settings.lua:87-221 only lists `human`).
			local function engine_profile_utils()
				local bot_names = {
					human = { female = { "Erith" }, male = { "Ackor" } },
				}
				return {
					bot_character_name = function(profile)
						local archetype = profile.archetype
						local breed = archetype.breed
						local gender = profile.gender
						local breed_name_list = bot_names[breed]
						local gender_name_list = breed_name_list and breed_name_list[gender]

						if not gender_name_list or #gender_name_list == 0 then
							return "<bot_character_name>"
						end

						return gender_name_list[math.random(1, #gender_name_list)]
					end,
				}
			end

			local function install(debug_logs)
				local ProfileUtils = engine_profile_utils()
				local mod = {
					get = function(_self, setting_id)
						return _mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if type(target) == "table" then
							local original = target[method]
							target[method] = function(...)
								return handler(original, ...)
							end
						end
					end,
					hook_require = function(_self, path, callback)
						if path == "scripts/utilities/profile_utils" then
							callback(ProfileUtils)
						end
					end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = mod,
					debug_log = function(key, fixed_t, message, interval, level)
						debug_logs[#debug_logs + 1] = {
							key = key,
							fixed_t = fixed_t,
							message = message,
							interval = interval,
							level = level,
						}
					end,
					debug_enabled = function()
						return true
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()
				return ProfileUtils
			end

			it("gives Skitarius bots a designation instead of the base-game placeholder", function()
				local debug_logs = {}
				local ProfileUtils = install(debug_logs)
				local profile = { archetype = { name = "cryptic", breed = "cryptic" }, gender = "male" }

				local first = ProfileUtils.bot_character_name(profile)
				local second = ProfileUtils.bot_character_name(profile)

				assert.are_not.equal(PLACEHOLDER, first)
				assert.matches(SKITARIUS_PATTERN, first)
				assert.matches(SKITARIUS_PATTERN, second)
				assert.are_not.equal(first, second, "two Skitarius bots in one mission must not share a name")
				assert.equals(2, #debug_logs)
				assert.equals("bot_profiles:fallback_name:" .. first, debug_logs[1].key)
				assert.equals("info", debug_logs[1].level)
			end)

			it("names Ogryn bots, which the base game also leaves on the placeholder", function()
				local ProfileUtils = install({})
				local name = ProfileUtils.bot_character_name({
					archetype = { name = "ogryn", breed = "ogryn" },
					gender = "male",
				})

				assert.are_not.equal(PLACEHOLDER, name)
				assert.matches("^%a+$", name)
			end)

			it("keeps the base-game name for breeds the base game names", function()
				local debug_logs = {}
				local ProfileUtils = install(debug_logs)
				local name = ProfileUtils.bot_character_name({
					archetype = { name = "broker", breed = "human" },
					gender = "female",
				})

				assert.equals("Erith", name)
				assert.equals(0, #debug_logs)
			end)

			it("does not repeat a Skitarius name until every designation is used", function()
				local ProfileUtils = install({})
				local profile = { archetype = { name = "cryptic", breed = "cryptic" }, gender = "male" }
				local seen = {}

				for _ = 1, 16 do
					local name = ProfileUtils.bot_character_name(profile)
					assert.is_nil(seen[name], "repeated " .. name .. " before the list ran out")
					seen[name] = true
				end
			end)
		end)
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
				local fake_archetypes = { zealot = zealot }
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
						_debug_logs[#_debug_logs + 1] =
							{ key = key, fixed_t = fixed_t, message = message, interval = interval, level = level }
					end,
					debug_enabled = function()
						return _debug_enabled_result
					end,
					profile_templates = TEMPLATES,
				}
				if not opts.without_adaptation_deps then
					local features = opts.features or {}
					deps.player_adaptation = dofile("scripts/mods/BetterBots/player_adaptation.lua")
					deps.is_feature_enabled = function(name)
						return features[name] == true
					end
					-- outfit_tiers.lua contract: overrides_for(archetype, gender, level) -> table|nil, tier;
					-- body_overrides_for(archetype, gender, tier) -> table|nil.
					deps.outfit_tiers = {
						overrides_for = function(archetype_name, gender, level)
							result.outfit_calls[#result.outfit_calls + 1] = { archetype_name, gender, level }
							if level < 10 then
								return { slot_gear_head = "starter_head", slot_gear_upperbody = "starter_upperbody" },
									"starter"
							end
							return nil, "endgame"
						end,
						body_overrides_for = function(_, _, tier)
							return tier == "starter" and { slot_body_arms = "starter_arms" } or nil
						end,
					}
				end

				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init(deps)
				Profiles.reset()
				_mock_settings.bot_slot_1_profile = "adapt_test"
				_mock_settings.bot_weapon_quality = opts.quality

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
			local off = resolve({ human = low_level_human(), features = {}, quality = "auto" })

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
			local baseline = resolve({ human = human, features = {} })
			local adapted = resolve({
				human = human,
				features = { adapt_player_level = true, adapt_player_outfit = true },
			})

			assert.same(baseline.profile, adapted.profile)
		end)

		it("takes the player's level and prunes talents to its points", function()
			_debug_enabled_result = true
			local result = resolve({ human = low_level_human(), features = { adapt_player_level = true } })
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
			for _, entry in ipairs(_debug_logs) do
				if entry.key == "bot_profiles:adapted:adapt_test" then
					line = entry
				end
			end
			assert.is_truthy(line, "one adaptation line per resolved template")
			assert.equals("info", line.level)
			assert.equals("adapted adapt_test to player level 3: talents kept 3/4 (points 3)", line.message)
		end)

		it("player gear sets weapon power and trims blessings and perks to the player's slots", function()
			_debug_enabled_result = true
			local result = resolve({ human = low_level_human(), features = { adapt_player_gear = true } })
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
			for _, entry in ipairs(_debug_logs) do
				if entry.key == "bot_profiles:adapted:adapt_test" then
					line = entry
				end
			end
			assert.is_truthy(line)
			assert.equals(
				"adapted adapt_test to player level 3: weapon power 360/300, traits/perks kept 7/11",
				line.message
			)
		end)

		it("player gear falls back to the bot_weapon_quality power for an empty player slot", function()
			local human = low_level_human()
			human.loadout.slot_secondary = nil
			local result = resolve({ human = human, features = { adapt_player_gear = true }, quality = "high" })
			local secondary = result.instances.slot_secondary

			-- high = power 450 -> 450 / 10 * 6 + 80 = 350; the primary still follows the player.
			assert.equals(350, secondary.baseItemLevel)
			assert.equals(296, result.instances.slot_primary.baseItemLevel)
			assert.same({ "secondary_trait_1@4", "secondary_trait_2@4" }, ids(secondary.traits))
			assert.same({ "secondary_perk_1@4", "secondary_perk_2@4" }, ids(secondary.perks))
		end)

		it("swaps gear and body slots to the player's level tier", function()
			local result = resolve({ human = low_level_human(), features = { adapt_player_outfit = true } })
			local loadout = result.profile.loadout

			assert.same({ { "zealot", "male", 3 } }, result.outfit_calls)
			assert.equals("starter_head", loadout.slot_gear_head.name)
			assert.equals("starter_upperbody", loadout.slot_gear_upperbody.name)
			assert.equals("starter_arms", loadout.slot_body_arms.name)
		end)

		it("keeps the template outfit when the tier has no overrides", function()
			local human = low_level_human()
			human.current_level = 25
			local result = resolve({ human = human, features = { adapt_player_outfit = true } })

			assert.equals("endgame_head", result.profile.loadout.slot_gear_head.name)
			assert.equals("template_arms", result.profile.loadout.slot_body_arms.name)
		end)

		it("resolves unadapted when the local player has no profile", function()
			_debug_enabled_result = true
			local result = resolve({ human = nil, features = { adapt_player_level = true } })

			assert.equals(30, result.profile.current_level)
			assert.equals(30, result.profile.talent_points)
			assert.is_truthy(result.profile.talents.adapt_f)
			local misses = 0
			for _, entry in ipairs(_debug_logs) do
				if entry.key == "bot_profiles:adapt_no_player" then
					misses = misses + 1
				end
			end
			assert.equals(1, misses)
		end)
	end)
end)

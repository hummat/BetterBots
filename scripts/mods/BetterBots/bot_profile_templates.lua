-- Authored bot loadout and talent templates.
-- Runtime item resolution and profile overwrite hooks live in bot_profiles.lua.
local M = {}

-- Verified via 2026-04-22 live /curio_dump in Mourningstar: the current
-- attachment-slot Blessed Bullet base item is the Reliquary gadget variant.
local BLESSED_BULLET_GADGET_ID = "content/items/gadgets/defensive_gadget_11"
local BLESSED_BULLET_DISPLAY_NAME = "Blessed Bullet (Reliquary)"

local function _trait_id(family, effect_name)
	return "content/items/traits/bespoke_" .. family .. "/" .. effect_name
end

local function _perk_id(category, perk_name)
	return "content/items/perks/" .. category .. "/" .. perk_name
end

local function _dog_item(kind, name)
	return "content/items/characters/companion/companion_dog/" .. kind .. "/" .. name
end

local function _trait_override(id)
	return {
		id = id,
		rarity = 4,
		value = 1,
	}
end

local function _perk_override(id)
	return {
		id = id,
		rarity = 4,
		value = 1,
	}
end

local function _curio_entry(name, master_item_id, traits, perks)
	return {
		name = name,
		master_item_id = master_item_id,
		traits = traits,
		perks = perks,
	}
end

local function _default_curio_entry()
	return _curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
		_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
	}, {
		_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
		_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
		_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
	})
end

-- Raw profile templates — archetype as string, loadout as template ID strings.
-- These get resolved to full item objects at hook time via MasterItems.
--
-- Current shipped lineup:
--   veteran:        Voice of Command + Focus Target + power sword + plasma gun
--   zealot:         Redoubled Zeal + Martyrdom + thunder hammer + boltgun
--   psyker:         Scrier's Gaze + Disrupt Destiny + force greatsword + recon lasgun
--   ogryn:          Loyal Protector + Heavy Hitter + latrine shovel + kickback
--   psyker_dome:    the psyker build with Telekine Dome in place of Scrier's Gaze
--   adamant_charge: Break the Line + whistle + Execution Order + shield maul + combat shotgun
--   adamant_drone:  Nuncio-Aquila + shock mine + Execution Order + shield maul + combat shotgun
-- Template keys are slot dropdown values; `archetype` names the class. The two
-- Arbites builds follow hadrons-blessing builds 38 and 37, with the combat shotgun
-- in place of build 37's shotpistol. Trait and perk paths are item ids from the
-- game's item catalog, which can differ from the trait template name (High Voltage
-- is `damage_bonus_vs_electrocuded`); MasterItems drops unknown ids, and
-- bot_profiles warns about each one.
-- All talent keys verified against the decompiled tree layouts at 1.13.4; the
-- engine applies any defined talent by name, on the tree or not
-- (character_sheet.lua:322-330), so `make patch-check` checks keys, budget and
-- reachability against the layouts (scripts/profile_talent_check.lua).
-- Mapping: see docs/knowledge/talent-system.md for entity ID → engine key rules.
M.DEFAULT_PROFILE_TEMPLATES = {
	veteran = {
		archetype = "veteran",
		current_level = 30,
		gender = "male",
		selected_voice = "veteran_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powersword_p1_m2",
			slot_secondary = "content/items/weapons/player/ranged/plasmagun_p1_m1",
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/gear_arms/empty_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_01",
			slot_body_face = "content/items/characters/player/human/faces/male_middle_eastern_face_01",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/empty_face_tattoo",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_caucasian_01",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_gear_head = "content/items/characters/player/human/gear_head/d7_veteran_m_headgear",
			slot_gear_lowerbody = "content/items/characters/player/human/gear_lowerbody/d7_veteran_m_lowerbody",
			slot_gear_upperbody = "content/items/characters/player/human/gear_upperbody/d7_veteran_m_upperbody",
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("powersword_p1", "extended_activation_duration_on_chained_attacks")),
					_trait_override(_trait_id("powersword_p1", "increase_power_on_kill")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("plasmagun_p1", "crit_chance_scaled_on_heat")),
					_trait_override(_trait_id("plasmagun_p1", "reduced_overheat_on_critical_strike")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
				},
			},
		},
		curios = {
			_default_curio_entry(),
			_default_curio_entry(),
			_default_curio_entry(),
		},
		-- Veteran now mirrors the requested Voice of Command + Focus Target plasma
		-- build instead of the earlier validation-first lasgun fallback.
		talents = {
			-- Combat ability, blitz, aura, keystone
			veteran_combat_ability_stagger_nearby_enemies = 1,
			veteran_krak_grenade = 1,
			veteran_aura_gain_ammo_on_elite_kill_improved = 1,
			veteran_improved_tag = 1,
			-- Class talents
			veteran_all_kills_replenish_toughness = 1,
			veteran_aura_elite_kills_restore_grenade = 1,
			veteran_crits_apply_rending = 1,
			veteran_increase_damage_after_sprinting = 1,
			veteran_increased_melee_crit_chance_and_melee_finesse = 1,
			veteran_extra_grenade = 1,
			veteran_dodging_grants_crit = 1,
			veteran_kill_grants_damage_to_other_slot = 1,
			veteran_attack_speed = 1,
			veteran_reduced_toughness_damage_in_coherency = 1,
			veteran_tdr_on_high_toughness = 1,
			veteran_increase_damage_vs_elites = 1,
			veteran_better_deployables = 1,
			veteran_replenish_toughness_outside_melee = 1,
			veteran_improved_grenades = 1,
			veteran_replenish_grenades = 1,
			veteran_elite_kills_reduce_cooldown = 1,
			veteran_big_game_hunter = 1,
			veteran_reduce_swap_time = 1,
			-- Keystone/ability modifiers
			veteran_combat_ability_increase_and_restore_toughness_to_coherency = 1,
			veteran_improved_tag_more_damage = 1,
			veteran_improved_tag_dead_coherency_bonus = 1,
			veteran_rending_bonus = 1,
			-- Stat nodes (names verified against veteran_tree.lua at 1.13.4). The 1.13.0
			-- rework dropped the low_5/medium_1 toughness, low_2 stamina and high_1 melee
			-- nodes; rending_bonus links big_game_hunter to Focus Target in their place,
			-- and the build was already one point over the 30-point budget.
			base_toughness_node_buff_medium_2 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_melee_damage_node_buff_high_2 = 1,
		},
	},
	-- Cosmetics sourced from Darktide Seven (misc_bot_profiles.lua) and tutorial bots.
	-- Each non-veteran class gets full body/gear overrides so the bot looks correct.
	zealot = {
		archetype = "zealot",
		current_level = 30,
		gender = "female",
		selected_voice = "zealot_female_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/thunderhammer_2h_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/bolter_p1_m1",
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/female_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_02",
			slot_body_face = "content/items/characters/player/human/faces/female_asian_face_02",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/female_facial_hair_base",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/empty_face_tattoo",
			slot_body_hair = "content/items/characters/player/human/hair/hair_short_bobcut_a",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_02",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_asian_01",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/attachment_base/female_torso",
			slot_gear_head = "content/items/characters/player/human/gear_head/empty_headgear",
			slot_gear_lowerbody = "content/items/characters/player/human/gear_lowerbody/d7_zealot_f_lowerbody",
			slot_gear_upperbody = "content/items/characters/player/human/gear_upperbody/d7_zealot_f_upperbody",
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("thunderhammer_2h_p1", "increase_power_on_kill")),
					_trait_override(_trait_id("thunderhammer_2h_p1", "power_bonus_based_on_charge_time")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("bolter_p1", "bleed_on_ranged_hit")),
					_trait_override(_trait_id("bolter_p1", "armor_rend_on_projectile_hit")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_super_armor_damage")),
				},
			},
		},
		curios = {
			_curio_entry("Redeemer's Gilded Hand (Caged)", "content/items/gadgets/defensive_gadget_6", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_health_segment", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry("Laurel of the Just (Reliquary)", "content/items/gadgets/defensive_gadget_16", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_health_segment", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
			_curio_entry("Guardian Gloriana (Casket)", "content/items/gadgets/defensive_gadget_22", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
		},
		-- Dumped 2026-05-02 from Liz: Redoubled Zeal, Martyrdom,
		-- thunder hammer, and boltgun.
		talents = {
			-- Blitz, aura, keystone, and dumped path nodes
			zealot_flame_grenade = 1,
			zealot_toughness_damage_reduction_coherency_improved = 1,
			zealot_martyrdom = 1,
			-- Class talents
			zealot_resist_death = 1,
			zealot_multi_hits_increase_damage = 1,
			zealot_increased_damage_vs_resilient = 1,
			zealot_hits_grant_stacking_damage = 1,
			zealot_crits_reduce_toughness_damage = 1,
			zealot_toughness_on_dodge = 1,
			zealot_toughness_on_heavy_kills = 1,
			zealot_increased_crit_and_weakspot_damage_after_dodge = 1,
			zealot_attack_speed_post_ability = 1,
			zealot_additional_charge_of_ability = 1,
			zealot_reduced_damage_after_dodge = 1,
			zealot_attack_speed = 1,
			zealot_restore_stealth_cd_on_damage = 1,
			zealot_additional_wounds = 1,
			zealot_martyrdom_grants_toughness = 1,
			zealot_martyrdom_grants_attack_speed = 1,
			zealot_resist_death_heal = 1,
			zealot_fotf_refund_cooldown = 1,
			zealot_uninterruptible_no_slow_heavies = 1,
			zealot_martyrdom_toughness_modifier = 1,
			zealot_revive_speed = 1,
			zealot_damage_vs_elites = 1,
			zealot_offensive_vs_many = 1,
			-- 1.13.0 renamed resist_death_healing to resist_death_heal (same display name,
			-- zealot_talents.lua:3346) and dropped the medium_2 toughness node;
			-- elite_kills_empowers now links hits_grant_stacking_damage to revive_speed.
			zealot_elite_kills_empowers = 1,
			-- Stat nodes (names verified against zealot_tree.lua at 1.13.4)
			base_melee_damage_node_buff_medium_1 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_melee_damage_node_buff_medium_4 = 1,
		},
	},
	psyker = {
		archetype = "psyker",
		current_level = 30,
		gender = "male",
		selected_voice = "psyker_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/forcesword_2h_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/lasgun_p3_m3",
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_psyker_02",
			slot_body_face = "content/items/characters/player/human/faces/male_african_face_01",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_psyker_05",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_african_02",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_gear_head = "content/items/characters/player/human/gear_head/d7_psyker_m_headgear",
			slot_gear_lowerbody = "content/items/characters/player/human/gear_lowerbody/d7_psyker_m_lowerbody",
			slot_gear_upperbody = "content/items/characters/player/human/gear_upperbody/d7_psyker_m_upperbody",
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("forcesword_2h_p1", "dodge_grants_crit_chance")),
					_trait_override(_trait_id("forcesword_2h_p1", "warp_charge_power_bonus")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("lasgun_p3", "burninating_on_crit")),
					_trait_override(_trait_id("lasgun_p3", "consecutive_hits_increases_close_damage")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_crit_chance")),
				},
			},
		},
		curios = {
			_curio_entry("Herald's Seal (Reliquary)", "content/items/gadgets/defensive_gadget_14", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry("Mechanicus Icon Illustrious (Casket)", "content/items/gadgets/defensive_gadget_18", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry("Guardian of the Lost (Casket)", "content/items/gadgets/defensive_gadget_19", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
		},
		-- Dumped 2026-05-02 from Leto: Scrier's Gaze, Brain Burst,
		-- Disrupt Destiny, force greatsword, and recon lasgun.
		talents = {
			-- Combat ability, aura, keystone, and dumped path nodes
			psyker_combat_ability_stance = 1,
			psyker_aura_crit_chance_aura = 1,
			psyker_new_mark_passive = 1,
			-- Class talents
			psyker_toughness_on_vent = 1,
			psyker_toughness_on_melee = 1,
			psyker_crits_regen_toughness_movement_speed = 1,
			psyker_elite_kills_add_warpfire = 1,
			psyker_crits_empower_next_attack = 1,
			psyker_smite_on_hit = 1,
			psyker_brain_burst_improved = 1,
			psyker_overcharge_weakspot_kill_bonuses = 1,
			psyker_overcharge_increased_movement_speed = 1,
			psyker_2_tier_3_name_2 = 1,
			psyker_warp_charge_reduces_toughness_damage_taken = 1,
			psyker_improved_dodge = 1,
			psyker_damage_based_on_warp_charge = 1,
			psyker_block_costs_warp_charge = 1,
			psyker_mark_increased_max_stacks = 1,
			psyker_mark_weakspot_kills = 1,
			psyker_melee_attack_speed = 1,
			psyker_cleave_from_peril = 1,
			psyker_damage_vs_ogryns_and_monsters = 1,
			psyker_stat_mix = 1,
			-- The 1.13.0 psyker tree keeps three stat nodes; these four class talents fill
			-- the points of the dropped melee damage, stamina, movement and crit nodes.
			psyker_kills_stack_other_weapon_damage = 1,
			psyker_guaranteed_crit_on_multiple_weakspot_hits = 1,
			psyker_toughness_on_warp_kill = 1,
			psyker_damage_resistance_stun_immunity = 1,
			-- Stat nodes (names verified against psyker_tree.lua at 1.13.4)
			base_toughness_node_buff_medium_5 = 1,
			base_toughness_node_buff_medium_4 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	},
	psyker_dome = {
		archetype = "psyker",
		current_level = 30,
		gender = "male",
		selected_voice = "psyker_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/forcesword_2h_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/lasgun_p3_m3",
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_psyker_02",
			slot_body_face = "content/items/characters/player/human/faces/male_african_face_01",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_psyker_05",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_african_02",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_gear_head = "content/items/characters/player/human/gear_head/d7_psyker_m_headgear",
			slot_gear_lowerbody = "content/items/characters/player/human/gear_lowerbody/d7_psyker_m_lowerbody",
			slot_gear_upperbody = "content/items/characters/player/human/gear_upperbody/d7_psyker_m_upperbody",
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("forcesword_2h_p1", "dodge_grants_crit_chance")),
					_trait_override(_trait_id("forcesword_2h_p1", "warp_charge_power_bonus")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("lasgun_p3", "burninating_on_crit")),
					_trait_override(_trait_id("lasgun_p3", "consecutive_hits_increases_close_damage")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_crit_chance")),
				},
			},
		},
		curios = {
			_curio_entry("Herald's Seal (Reliquary)", "content/items/gadgets/defensive_gadget_14", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry("Mechanicus Icon Illustrious (Casket)", "content/items/gadgets/defensive_gadget_18", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry("Guardian of the Lost (Casket)", "content/items/gadgets/defensive_gadget_19", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
		},
		-- The psyker build with Telekine Dome (force field + Sphere Shield + Boost
		-- Allies in Sphere) in place of Scrier's Gaze and its two modifiers.
		talents = {
			-- Combat ability, aura, keystone, and dumped path nodes
			psyker_combat_ability_force_field = 1,
			psyker_sphere_shield = 1,
			psyker_boost_allies_in_sphere = 1,
			psyker_aura_crit_chance_aura = 1,
			psyker_new_mark_passive = 1,
			-- Class talents
			psyker_toughness_on_vent = 1,
			psyker_toughness_on_melee = 1,
			psyker_crits_regen_toughness_movement_speed = 1,
			psyker_elite_kills_add_warpfire = 1,
			psyker_crits_empower_next_attack = 1,
			psyker_smite_on_hit = 1,
			psyker_brain_burst_improved = 1,
			psyker_2_tier_3_name_2 = 1,
			psyker_warp_charge_reduces_toughness_damage_taken = 1,
			psyker_improved_dodge = 1,
			psyker_damage_based_on_warp_charge = 1,
			psyker_block_costs_warp_charge = 1,
			psyker_mark_increased_max_stacks = 1,
			psyker_mark_weakspot_kills = 1,
			psyker_melee_attack_speed = 1,
			psyker_cleave_from_peril = 1,
			psyker_damage_vs_ogryns_and_monsters = 1,
			psyker_stat_mix = 1,
			-- Same substitutes as the psyker template for the dropped stat nodes.
			psyker_kills_stack_other_weapon_damage = 1,
			psyker_guaranteed_crit_on_multiple_weakspot_hits = 1,
			psyker_toughness_on_warp_kill = 1,
			psyker_damage_resistance_stun_immunity = 1,
			-- Stat nodes (names verified against psyker_tree.lua at 1.13.4)
			base_toughness_node_buff_medium_5 = 1,
			base_toughness_node_buff_medium_4 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	},
	ogryn = {
		archetype = "ogryn",
		current_level = 30,
		gender = "male",
		selected_voice = "ogryn_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/ogryn_club_p1_m3",
			slot_secondary = "content/items/weapons/player/ranged/ogryn_thumper_p1_m1",
		},
		-- Dumped 2026-05-02 from Sumsi: Loyal Protector, Heavy Hitter,
		-- latrine shovel, and kickback.
		-- Trait IDs: internal mechanic names from decompiled weapon_traits_bespoke_*.lua.
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("ogryn_club_p1", "power_bonus_based_on_charge_time")),
					_trait_override(_trait_id("ogryn_club_p1", "infinite_melee_cleave_on_weakspot_kill")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("thumper_p1", "allow_hipfire_while_sprinting")),
					_trait_override(_trait_id("thumper_p1", "power_bonus_on_continuous_fire")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
				},
			},
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/ogryn/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_green_02",
			slot_body_face = "content/items/characters/player/ogryn/attachment_base/male_face_caucasian_02",
			slot_body_face_hair = "content/items/characters/player/ogryn/face_hair/ogryn_facial_hair_b_eyebrows",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/ogryn/face_tattoo/face_tattoo_ogryn_01",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_brown_01",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_caucasian_02",
			slot_body_tattoo = "content/items/characters/player/ogryn/body_tattoo/body_tattoo_ogryn_03",
			slot_body_torso = "content/items/characters/player/ogryn/attachment_base/male_torso",
			slot_gear_head = "content/items/characters/player/human/gear_head/empty_headgear",
			slot_gear_lowerbody = "content/items/characters/player/ogryn/gear_lowerbody/d7_ogryn_lowerbody",
			slot_gear_upperbody = "content/items/characters/player/ogryn/gear_upperbody/d7_ogryn_upperbody",
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		curios = {
			_curio_entry("Laurel of the Righteous (Reliquary)", "content/items/gadgets/defensive_gadget_15", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry("Laurel of the Just (Reliquary)", "content/items/gadgets/defensive_gadget_16", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
			_curio_entry("Herald's Seal (Reliquary)", "content/items/gadgets/defensive_gadget_14", {
				{ id = "content/items/traits/gadget_inate_trait/trait_inate_gadget_health", rarity = 3 },
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
		},
		-- Dumped 2026-05-02 from Sumsi: taunt, frag bomb, Heavy Hitter,
		-- latrine shovel, and kickback.
		talents = {
			-- Combat ability, blitz, aura, keystone
			ogryn_taunt_shout = 1,
			ogryn_grenade_frag = 1,
			ogryn_melee_damage_coherency_improved = 1,
			ogryn_passive_heavy_hitter = 1,
			-- Class talents
			ogryn_multi_heavy_toughness = 1,
			ogryn_single_heavy_toughness = 1,
			ogryn_ogryn_killer = 1,
			ogryn_melee_stagger = 1,
			ogryn_targets_recieve_damage_taken_increase_debuff = 1,
			ogryn_fully_charged_attacks_gain_damage_and_stagger = 1,
			ogryn_heavy_bleeds = 1,
			ogryn_nearby_bleeds_reduce_damage_taken = 1,
			ogryn_windup_reduces_damage_taken = 1,
			ogryn_windup_is_uninterruptible = 1,
			ogryn_revenge_damage = 1,
			ogryn_taunt_damage_taken_increase = 1,
			ogryn_taunt_restore_toughness = 1,
			ogryn_damage_reduction_on_high_stamina = 1,
			ogryn_melee_damage_after_heavy = 1,
			ogryn_heavy_hitter_tdr = 1,
			ogryn_ally_elite_kills_grant_cooldown = 1,
			ogryn_weakspot_damage = 1,
			-- Keystone/ability modifiers
			ogryn_heavy_hitter_max_stacks_improves_attack_speed = 1,
			ogryn_heavy_hitter_stagger = 1,
			-- The 1.13.0 ogryn tree keeps one stat node. These class talents replace the
			-- dropped ones: damage_reduction_after_elite_kill (TDR low_5) links the stat
			-- node to taunt_shout, stacking_attack_speed (melee damage medium_2) links the
			-- aura to Heavy Hitter, rending_on_elite_kills replaces armor pen, and
			-- melee_attacks_give_mtdr and increased_coherency_toughness the toughness nodes.
			ogryn_damage_reduction_after_elite_kill = 1,
			ogryn_stacking_attack_speed = 1,
			ogryn_rending_on_elite_kills = 1,
			ogryn_melee_attacks_give_mtdr = 1,
			ogryn_increased_coherency_toughness = 1,
			-- Stat nodes (names verified against ogryn_tree.lua at 1.13.4)
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	},
	adamant_charge = {
		archetype = "adamant",
		current_level = 30,
		gender = "male",
		selected_voice = "adamant_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powermaul_shield_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/shotgun_p1_m2",
		},
		-- Body from the base-game bot_adamant_ma profile, gear from crimes_adamant.lua. Base-game
		-- bot profiles carry no companion slots, and the empty fallback dog renders nothing.
		companion = { name = "Warrant" },
		cosmetic_overrides = {
			slot_companion_body_coat_pattern = _dog_item("body_coat_patterns", "dog_coat_spots_01"),
			slot_companion_body_fur_color = _dog_item("body_fur_colors", "dog_fur_color_black_01"),
			slot_companion_body_skin_color = _dog_item("body_skin_colors", "dog_skin_color_dark_01"),
			slot_companion_gear_full = _dog_item("gear_full", "companion_dog_set_03_var_01"),
			slot_body_arms = "content/items/characters/player/human/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_green_01",
			slot_body_face = "content/items/characters/player/human/faces/male_caucasian_face_01",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/facial_hair_b_mustache_sideburns",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/scar_face_23",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_05",
			slot_body_hair = "content/items/characters/player/human/hair/hair_short_c_02",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_blonde_02",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_caucasian_01",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/body_tattoo_04",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_gear_head = "content/items/characters/player/human/gear_head/adamant_headgear_01_var_01",
			slot_gear_lowerbody = "content/items/characters/player/human/gear_lowerbody/adamant_lowerbody_a_var_01",
			slot_gear_upperbody = "content/items/characters/player/human/gear_upperbody/adamant_upperbody_a_var_01",
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("powermaul_shield_p1", "damage_bonus_vs_electrocuded")),
					_trait_override(_trait_id("powermaul_shield_p1", "armor_penetration_against_staggered")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_elite_enemy_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("shotgun_p1", "power_bonus_on_hitting_single_enemy_with_all")),
					_trait_override(_trait_id("shotgun_p1", "crit_chance_on_hitting_multiple_with_one_shot")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
				},
			},
		},
		curios = {
			_default_curio_entry(),
			_default_curio_entry(),
			_default_curio_entry(),
		},
		-- hadrons-blessing build 38 (Allrounder massive CC): Break the Line without the
		-- longer-distance modifier, which the charge nav check does not model.
		talents = {
			-- Combat ability, blitz, aura, keystone
			adamant_charge = 1,
			adamant_whistle = 1,
			adamant_companion_coherency = 1,
			adamant_execution_order = 1,
			-- Class talents
			adamant_close_kills_restore_toughness = 1,
			adamant_staggers_replenish_toughness = 1,
			adamant_dog_attacks_electrocute = 1,
			adamant_stamina_spent_replenish_toughness = 1,
			adamant_limit_dmg_taken_from_hits = 1,
			adamant_armor = 1,
			adamant_dog_pounces_bleed_nearby = 1,
			adamant_damage_reduction_after_elite_kill = 1,
			adamant_staggers_reduce_damage_taken = 1,
			adamant_plasteel_plates = 1,
			adamant_dodge_grants_damage = 1,
			adamant_elite_special_kills_offensive_boost = 1,
			adamant_heavy_attacks_increase_damage = 1,
			adamant_crit_chance_on_kill = 1,
			adamant_dodge_improvement = 1,
			adamant_monster_hunter = 1,
			adamant_first_melee_hit_increased_damage = 1,
			adamant_stacking_damage = 1,
			adamant_melee_weakspot_hits_count_as_stagger = 1,
			adamant_staggering_enemies_take_more_damage = 1,
			-- Ability and keystone modifiers
			adamant_charge_toughness = 1,
			adamant_charge_cooldown_reduction = 1,
			adamant_execution_order_crit = 1,
			adamant_execution_order_cdr = 1,
			-- Stat nodes (names verified against adamant_tree.lua)
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_impact_node_buff_medium_1 = 1,
		},
	},
	adamant_drone = {
		archetype = "adamant",
		current_level = 30,
		gender = "male",
		selected_voice = "adamant_male_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powermaul_shield_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/shotgun_p1_m2",
		},
		-- Body from the base-game bot_adamant_mb profile, gear from crimes_adamant.lua.
		companion = { name = "Verdict" },
		cosmetic_overrides = {
			slot_companion_body_coat_pattern = _dog_item("body_coat_patterns", "dog_coat_dark_top_01"),
			slot_companion_body_fur_color = _dog_item("body_fur_colors", "dog_fur_color_brown_01"),
			slot_companion_body_skin_color = _dog_item("body_skin_colors", "dog_skin_color_tan_01"),
			slot_companion_gear_full = _dog_item("gear_full", "companion_dog_set_03_var_01"),
			slot_body_arms = "content/items/characters/player/human/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_02_blind_left",
			slot_body_face = "content/items/characters/player/human/faces/male_african_face_02",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/facial_hair_c_goattee_mustache",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/scar_face_28",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_09",
			slot_body_hair = "content/items/characters/player/human/hair/hair_short_modular_a_03",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_african_02",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/body_tattoo_10",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_gear_head = "content/items/characters/player/human/gear_head/adamant_headgear_01_var_01",
			slot_gear_lowerbody = "content/items/characters/player/human/gear_lowerbody/adamant_lowerbody_a_var_01",
			slot_gear_upperbody = "content/items/characters/player/human/gear_upperbody/adamant_upperbody_a_var_01",
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("powermaul_shield_p1", "damage_bonus_vs_electrocuded")),
					_trait_override(_trait_id("powermaul_shield_p1", "toughness_recovery_on_chained_attacks")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("shotgun_p1", "power_bonus_on_hitting_single_enemy_with_all")),
					_trait_override(_trait_id("shotgun_p1", "increase_close_damage_on_close_kill")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
				},
			},
		},
		curios = {
			_default_curio_entry(),
			_default_curio_entry(),
			_default_curio_entry(),
		},
		-- hadrons-blessing build 37 (Nuncio-Aquila Arbites).
		talents = {
			-- Combat ability, blitz, aura, keystones
			adamant_area_buff_drone_improved = 1,
			adamant_shock_mine = 1,
			adamant_companion_coherency = 1,
			adamant_execution_order = 1,
			adamant_companion_focus_elite = 1,
			-- Class talents
			adamant_toughness_regen_near_companion = 1,
			adamant_damage_after_reloading = 1,
			adamant_close_kills_restore_toughness = 1,
			adamant_staggers_replenish_toughness = 1,
			adamant_stamina_spent_replenish_toughness = 1,
			adamant_armor = 1,
			adamant_ammo_belt = 1,
			adamant_hitting_multiple_gives_tdr = 1,
			adamant_damage_reduction_after_elite_kill = 1,
			adamant_staggers_reduce_damage_taken = 1,
			adamant_plasteel_plates = 1,
			adamant_dodge_grants_damage = 1,
			adamant_shield_plates = 1,
			adamant_crit_chance_on_kill = 1,
			adamant_stacking_damage = 1,
			adamant_staggered_enemies_deal_less_damage = 1,
			adamant_melee_weakspot_hits_count_as_stagger = 1,
			adamant_staggering_enemies_take_more_damage = 1,
			-- Ability and keystone modifiers
			adamant_drone_buff_talent = 1,
			adamant_drone_debuff_talent = 1,
			adamant_execution_order_cdr = 1,
			adamant_execution_order_rending = 1,
			adamant_execution_order_permastack = 1,
			-- Stat nodes (names verified against adamant_tree.lua)
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_cleave_node_buff_medium_1 = 1,
		},
	},
}

return M

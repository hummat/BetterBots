-- Authored Psyker bot templates (archetype `psyker`): psyker, psyker_dome, psyker_shriek,
-- psyker_assail, psyker_voidblast, psyker_smite. bot_profile_templates.lua documents the rules
-- every template follows, passes in the item-id helpers and assembles DEFAULT_PROFILE_TEMPLATES.
return function(h)
	local _trait_id = h.trait_id
	local _perk_id = h.perk_id
	local _human_item = h.human_item
	local _trait_override = h.trait_override
	local _perk_override = h.perk_override
	local _curio_entry = h.curio_entry
	local BLESSED_BULLET_GADGET_ID = h.BLESSED_BULLET_GADGET_ID
	local BLESSED_BULLET_DISPLAY_NAME = h.BLESSED_BULLET_DISPLAY_NAME
	local T = {}

	T.psyker = {
		archetype = "psyker",
		current_level = 30,
		gender = "male",
		selected_voice = "psyker_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/forcesword_2h_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/forcestaff_p3_m1",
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
					_trait_override(_trait_id("forcesword_2h_p1", "warp_burninating_on_crit")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("forcestaff_p3", "faster_charge_on_chained_secondary_attacks")),
					_trait_override(_trait_id("forcestaff_p3", "increased_crit_chance_scaled_on_peril")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
				},
			},
		},
		curios = {
			_curio_entry("Herald's Seal (Reliquary)", "content/items/gadgets/defensive_gadget_14", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry("Mechanicus Icon Illustrious (Casket)", "content/items/gadgets/defensive_gadget_18", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry("Guardian of the Lost (Casket)", "content/items/gadgets/defensive_gadget_19", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
		},
		-- Games Lantern "[Newcomer friendly] Unlimited Power" by IVCrusader, modified 2026-12-02 (1.13):
		-- https://darktide.gameslantern.com/builds/a14bf189-63ac-4392-a9a7-6249ed926a7f/newcomer-friendly-unlimited-power
		-- Blaze Force Greatsword, Electrokinetic Force Staff (Warp Flurry, Warp Nexus), perks and curios as
		-- published. Warp Unbound stays: without it Scrier's Gaze ends at 100% peril with only 1.5s of explosion
		-- protection (psyker_buff_templates.lua:1137-1140, 1161-1167). Blessings (Riposte, Blazing Spirit)
		-- and talents as published; no bot swaps. Riposte procs on on_successful_dodge with the sword
		-- wielded (base_weapon_trait_buff_templates.lua:2455-2467, dodge.lua:210) and Anticipation adds
		-- dodge linger and an extra dodge (psyker_buff_templates.lua:3075-3082); the bot dodges the swings
		-- it cannot block (timed_dodge.lua:151-198).
		talents = {
			-- Combat ability, blitz, aura, keystone
			psyker_combat_ability_stance = 1,
			psyker_grenade_chain_lightning = 1,
			psyker_aura_damage_vs_elites = 1,
			psyker_empowered_ability = 1,
			-- Class talents
			psyker_toughness_on_warp_kill = 1,
			psyker_toughness_on_vent = 1,
			psyker_elite_kills_add_warpfire = 1,
			psyker_chance_to_vent_on_kill = 1,
			psyker_spread_warpfire_on_kill = 1,
			psyker_warp_charge_reduces_toughness_damage_taken = 1,
			psyker_improved_dodge = 1,
			psyker_increased_vent_speed = 1,
			psyker_damage_based_on_warp_charge = 1,
			psyker_warp_glass_cannon = 1,
			psyker_force_staff_bonus = 1,
			psyker_force_staff_quick_attack_bonus = 1,
			psyker_damage_to_peril_conversion = 1,
			psyker_damage_resistance_stun_immunity = 1,
			psyker_increased_warp_damage = 1,
			psyker_increased_blitz_damage = 1,
			-- Ability, blitz and keystone modifiers
			psyker_overcharge_increased_movement_speed = 1,
			psyker_2_tier_3_name_2 = 1,
			psyker_overcharge_reduced_warp_charge = 1,
			psyker_overcharge_stance_infinite_casting = 1,
			psyker_chain_lightning_improved_target_buff = 1,
			psyker_empowered_ability_on_elite_kills = 1,
			psyker_empowered_grenades_increased_max_stacks = 1,
			-- Stat nodes (names verified against psyker_tree.lua at 1.13.4)
			base_toughness_node_buff_medium_5 = 1,
			base_toughness_node_buff_medium_4 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}
	T.psyker_dome = {
		archetype = "psyker",
		current_level = 30,
		gender = "male",
		selected_voice = "psyker_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/forcesword_p1_m2",
			slot_secondary = "content/items/weapons/player/ranged/forcestaff_p2_m1",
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
					_trait_override(_trait_id("forcesword_p1", "can_block_ranged")),
					_trait_override(_trait_id("forcesword_p1", "stacking_rending_on_weakspot")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_stamina")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("forcestaff_p2", "power_bonus_on_continuous_fire")),
					_trait_override(_trait_id("forcestaff_p2", "increased_crit_chance_scaled_on_peril")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_crit_chance")),
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
				},
			},
		},
		curios = {
			_curio_entry("Herald's Seal (Reliquary)", "content/items/gadgets/defensive_gadget_14", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_reduced_block_cost")),
			}),
			_curio_entry("Mechanicus Icon Illustrious (Casket)", "content/items/gadgets/defensive_gadget_18", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_reduced_block_cost")),
			}),
			_curio_entry("Guardian of the Lost (Casket)", "content/items/gadgets/defensive_gadget_19", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_reduced_block_cost")),
			}),
		},
		-- Games Lantern "Novice's Havoc 40 build: All-rounder" by krjpnovice, modified 2026-10-05 (1.13):
		-- https://darktide.gameslantern.com/builds/9eb0384d-c297-4273-9596-d41d7f8f56eb/novices-havoc-40-build-all-rounder
		-- Talents, Blaze Force Sword (Deflector, Uncanny Strike), Inferno Force Staff (Blaze Away, Warp Nexus),
		-- perks and curios as published; no bot swaps. Uncanny Strike rends on weakspot hits
		-- (base_weapon_trait_buff_templates.lua:668-683), which the bot's head-aimed swings land
		-- (weakspot_aim.lua:482-493). Anticipation is the only path from Psykinetic's Aura to Empathic
		-- Evasion and adds linger and an extra dodge to the bot's timed dodges
		-- (psyker_buff_templates.lua:3075-3082, timed_dodge.lua:151-198); Empathic Evasion is a passive on crit.
		talents = {
			-- Combat ability, blitz, aura, keystone
			psyker_combat_ability_force_field = 1,
			psyker_brain_burst_improved = 1,
			psyker_cooldown_aura_improved = 1,
			psyker_passive_souls_from_elite_kills = 1,
			-- Class talents
			psyker_toughness_on_warp_kill = 1,
			psyker_crits_regen_toughness_movement_speed = 1,
			psyker_elite_kills_add_warpfire = 1,
			psyker_crits_empower_next_attack = 1,
			psyker_spread_warpfire_on_kill = 1,
			psyker_warp_charge_reduces_toughness_damage_taken = 1,
			psyker_dodge_after_crits = 1,
			psyker_improved_dodge = 1,
			psyker_increased_vent_speed = 1,
			psyker_damage_based_on_warp_charge = 1,
			psyker_block_costs_warp_charge = 1,
			psyker_killing_enemy_with_warpfire_boosts = 1,
			psyker_warp_glass_cannon = 1,
			psyker_warp_attacks_rending = 1,
			psyker_damage_to_peril_conversion = 1,
			psyker_damage_vs_ogryns_and_monsters = 1,
			psyker_increased_warp_damage = 1,
			-- Ability, blitz and keystone modifiers
			psyker_2_tier_3_name_2 = 1,
			psyker_boost_allies_in_sphere = 1,
			psyker_sphere_shield = 1,
			psyker_smite_on_hit = 1,
			psyker_warpfire_generate_souls = 1,
			psyker_increased_max_souls = 1,
			-- Stat nodes (names verified against psyker_tree.lua at 1.13.4)
			base_toughness_node_buff_medium_5 = 1,
			base_toughness_node_buff_medium_4 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}
	T.psyker_shriek = {
		archetype = "psyker",
		current_level = 30,
		gender = "female",
		selected_voice = "psyker_female_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/forcesword_2h_p1_m2",
			slot_secondary = "content/items/weapons/player/ranged/forcestaff_p3_m1",
		},
		-- Body from the base-game darktide_seven_07 female psyker with a different face, eyes and tattoo.
		-- Gear is the psyker career 02 level 5 set 01 head, upperbody and lowerbody; the upperbody hides
		-- slot_body_torso and the lowerbody hides slot_body_legs (catalog hide_slots).
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/female_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_psyker_01",
			slot_body_face = "content/items/characters/player/human/faces/female_caucasian_face_03",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_psyker_02",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_pale_01",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_gear_head = _human_item("gear_head", "psyker_career_02_lvl_05_headgear_set_01"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "psyker_lowerbody_career_02_lvl_05_set_01"),
			slot_gear_upperbody = _human_item("gear_upperbody", "psyker_upperbody_career_02_lvl_05_set_01"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("forcesword_2h_p1", "chained_hits_increases_crit_chance")),
					_trait_override(_trait_id("forcesword_2h_p1", "chained_hits_increases_cleave")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_disgustingly_resilient_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_unarmored_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("forcestaff_p3", "increased_crit_chance_scaled_on_peril")),
					_trait_override(_trait_id("forcestaff_p3", "faster_charge_on_chained_secondary_attacks")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
				},
			},
		},
		curios = {
			_curio_entry("Herald's Seal (Reliquary)", "content/items/gadgets/defensive_gadget_14", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
			_curio_entry("Mechanicus Icon Illustrious (Casket)", "content/items/gadgets/defensive_gadget_18", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
			_curio_entry("Guardian of the Lost (Casket)", "content/items/gadgets/defensive_gadget_19", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
		},
		-- Games Lantern "Electro Shriek! Big Damage! Psyker's squishy? Just DELETE Everything!" by Mizumelon,
		-- modified 2026-12-01 (1.13):
		-- luacheck: push ignore 631
		-- https://darktide.gameslantern.com/builds/9ff2a0e7-4008-4f0d-a00c-25b16773c9e0/electro-shriek-big-damage-psykers-squishy-just-delete-everything
		-- luacheck: pop
		-- Blaze Force Greatsword (Shred, Wrath), Electrokinetic Force Staff (Warp Nexus, Warp Flurry), perks and
		-- curios as published; no bot swaps. Anticipation adds dodge linger and an extra dodge
		-- (psyker_buff_templates.lua:3075-3082) to the bot's timed dodges (timed_dodge.lua:151-198).
		talents = {
			-- Combat ability, blitz, aura, keystone
			psyker_shout_vent_warp_charge = 1,
			psyker_brain_burst_improved = 1,
			psyker_cooldown_aura_improved = 1,
			psyker_passive_souls_from_elite_kills = 1,
			-- Class talents
			psyker_toughness_on_vent = 1,
			psyker_crits_regen_toughness_movement_speed = 1,
			psyker_elite_kills_add_warpfire = 1,
			psyker_crits_empower_next_attack = 1,
			psyker_spread_warpfire_on_kill = 1,
			psyker_warp_charge_reduces_toughness_damage_taken = 1,
			psyker_improved_dodge = 1,
			psyker_increased_vent_speed = 1,
			psyker_damage_based_on_warp_charge = 1,
			psyker_killing_enemy_with_warpfire_boosts = 1,
			psyker_warp_glass_cannon = 1,
			psyker_warp_attacks_rending = 1,
			psyker_damage_resistance_stun_immunity = 1,
			psyker_damage_vs_ogryns_and_monsters = 1,
			psyker_increased_warp_damage = 1,
			psyker_weapon_attacks_peril_equilibrium = 1,
			psyker_increased_blitz_damage = 1,
			-- Ability, blitz and keystone modifiers
			psyker_shout_reduces_warp_charge_generation = 1,
			psyker_warpfire_on_shout = 1,
			psyker_2_tier_3_name_2 = 1,
			psyker_smite_on_hit = 1,
			psyker_aura_souls_on_kill = 1,
			psyker_increased_max_souls = 1,
			-- Stat nodes (names verified against psyker_tree.lua at 1.13.4)
			base_toughness_node_buff_medium_5 = 1,
			base_toughness_node_buff_medium_4 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}
	T.psyker_assail = {
		archetype = "psyker",
		current_level = 30,
		gender = "male",
		selected_voice = "psyker_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/combatsword_p3_m2",
			slot_secondary = "content/items/weapons/player/ranged/forcestaff_p4_m1",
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
					-- Thrust and Uncanny Strike
					_trait_override(_trait_id("combatsword_p3", "power_bonus_based_on_charge_time")),
					_trait_override(_trait_id("combatsword_p3", "stacking_rending_on_weakspot")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Warp Nexus and Surge
					_trait_override(_trait_id("forcestaff_p4", "increased_crit_chance_scaled_on_peril")),
					_trait_override(_trait_id("forcestaff_p4", "double_shot_on_crit")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_crit_chance")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
		},
		-- Games Lantern "Karen Mode Psyker Havoc 40" by ScottZi115, published 2025-12-06, GL patch
		-- "Depths of the Damned":
		-- https://darktide.gameslantern.com/builds/a086e693-6c42-4ed3-9ff1-d86aa21cf4dd/karen-mode-psyker-havoc-40
		-- Maccabian Mk IV Duelling Sword (Thrust, Uncanny Strike), Equinox Mk IV Voidstrike Force Staff
		-- (Warp Nexus, Surge), perks and curios as published.
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: Just a Dream, base_toughness_damage_reduction_node_buff_medium_1, base_toughness_node_buff_medium_5,
		-- Focused Warp, base_toughness_node_buff_medium_4.
		talents = {
			-- Combat ability, blitz, aura, keystone
			psyker_shout_vent_warp_charge = 1,
			psyker_grenade_throwing_knives = 1,
			psyker_cooldown_aura_improved = 1,
			psyker_passive_souls_from_elite_kills = 1,
			-- Class talents
			psyker_toughness_on_warp_kill = 1,
			psyker_crits_regen_toughness_movement_speed = 1,
			psyker_elite_kills_add_warpfire = 1,
			psyker_crits_empower_next_attack = 1,
			psyker_spread_warpfire_on_kill = 1,
			psyker_warp_charge_reduces_toughness_damage_taken = 1,
			psyker_increased_vent_speed = 1,
			psyker_damage_based_on_warp_charge = 1,
			psyker_killing_enemy_with_warpfire_boosts = 1,
			psyker_warp_glass_cannon = 1,
			psyker_warp_attacks_rending = 1,
			psyker_damage_vs_ogryns_and_monsters = 1,
			psyker_damage_to_peril_conversion = 1,
			psyker_increased_warp_damage = 1,
			-- Ability, blitz and keystone modifiers
			psyker_throwing_knives_piercing = 1,
			psyker_shout_reduces_warp_charge_generation = 1,
			psyker_warpfire_on_shout = 1,
			psyker_throwing_knives_cast_speed = 1,
			psyker_2_tier_3_name_2 = 1,
			psyker_warpfire_generate_souls = 1,
			psyker_increased_max_souls = 1,
			-- Stat nodes
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_toughness_node_buff_medium_5 = 1,
			base_toughness_node_buff_medium_4 = 1,
		},
	}
	T.psyker_voidblast = {
		archetype = "psyker",
		current_level = 30,
		gender = "male",
		selected_voice = "psyker_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/forcesword_p1_m2",
			slot_secondary = "content/items/weapons/player/ranged/forcestaff_p1_m1",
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
					-- Deflector and Uncanny Strike
					_trait_override(_trait_id("forcesword_p1", "can_block_ranged")),
					_trait_override(_trait_id("forcesword_p1", "stacking_rending_on_weakspot")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
					_perk_override(_perk_id("melee_common", "wield_reduce_block_cost")),
				},
			},
			slot_secondary = {
				traits = {
					-- Rending Shockwave and Warp Flurry
					_trait_override(_trait_id("forcestaff_p1", "rend_armor_on_aoe_charge")),
					_trait_override(_trait_id("forcestaff_p1", "faster_charge_on_chained_secondary_attacks")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_elite_enemy_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
		},
		-- Games Lantern "Meta Trauma/Voidblast Havoc 40" by casualfield, published 2025-06-11, GL patch
		-- "Skitarii Class":
		-- https://darktide.gameslantern.com/builds/9f21ed19-ead6-4688-8595-57a0ac6e0761/meta-traumavoidblast-havoc-40
		-- Deimos Mk IV Blaze Force Sword (Deflector, Uncanny Strike), Equinox Mk III Voidblast Force
		-- Staff (Rending Shockwave, Warp Flurry), perks and curios as published.
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: Immaterial Focus, Peril Equilibrium, base_toughness_damage_reduction_node_buff_medium_1,
		-- base_toughness_node_buff_medium_5, Focused Warp, base_toughness_node_buff_medium_4.
		talents = {
			-- Combat ability, blitz, aura, keystone
			psyker_combat_ability_force_field = 1,
			psyker_brain_burst_improved = 1,
			psyker_cooldown_aura_improved = 1,
			psyker_passive_souls_from_elite_kills = 1,
			-- Class talents
			psyker_toughness_on_warp_kill = 1,
			psyker_toughness_on_vent = 1,
			psyker_elite_kills_add_warpfire = 1,
			psyker_chance_to_vent_on_kill = 1,
			psyker_warp_charge_reduces_toughness_damage_taken = 1,
			psyker_damage_based_on_warp_charge = 1,
			psyker_coherency_aura_size_increase = 1,
			psyker_warp_attacks_rending = 1,
			psyker_damage_resistance_stun_immunity = 1,
			psyker_weapon_attacks_peril_equilibrium = 1,
			psyker_increased_warp_damage = 1,
			-- Ability, blitz and keystone modifiers
			psyker_smite_on_hit = 1,
			psyker_2_tier_3_name_2 = 1,
			psyker_boost_allies_in_sphere = 1,
			psyker_sphere_shield = 1,
			psyker_aura_souls_on_kill = 1,
			psyker_increased_max_souls = 1,
			-- Stat nodes
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_toughness_node_buff_medium_5 = 1,
			base_toughness_node_buff_medium_4 = 1,
		},
	}
	T.psyker_smite = {
		archetype = "psyker",
		current_level = 30,
		gender = "female",
		selected_voice = "psyker_female_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/combatsword_p2_m1",
			slot_secondary = "content/items/weapons/player/ranged/autopistol_p1_m1",
		},
		-- Body from the base-game darktide_seven_07 female psyker with a different face, eyes and tattoo.
		-- Gear is the psyker career 02 level 5 set 01 head, upperbody and lowerbody; the upperbody hides
		-- slot_body_torso and the lowerbody hides slot_body_legs (catalog hide_slots).
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/female_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_psyker_01",
			slot_body_face = "content/items/characters/player/human/faces/female_caucasian_face_03",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_psyker_02",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_pale_01",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_gear_head = _human_item("gear_head", "psyker_career_02_lvl_05_headgear_set_01"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "psyker_lowerbody_career_02_lvl_05_set_01"),
			slot_gear_upperbody = _human_item("gear_upperbody", "psyker_upperbody_career_02_lvl_05_set_01"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Deathblow and Headtaker
					_trait_override(_trait_id("combatsword_p2", "infinite_melee_cleave_on_weakspot_kill")),
					_trait_override(_trait_id("combatsword_p2", "increase_power_on_hit")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Cavalcade and Inspiring Barrage
					_trait_override(_trait_id("autopistol_p1", "stacking_crit_bonus_on_continuous_fire")),
					_trait_override(_trait_id("autopistol_p1", "toughness_on_continuous_fire")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
			}),
		},
		-- Games Lantern "EP Brain Burst Gun Psyker" by dopeslinker, published 2026-01-13:
		-- https://darktide.gameslantern.com/builds/a0d305e9-3fb2-4179-b298-3b170bfdba76/ep-brain-burst-gun-psyker
		-- Turtolsky Mk VI Heavy Sword (Deathblow, Headtaker), Ius Mk IV Shredder Autopistol (Cavalcade,
		-- Inspiring Barrage), perks and curios as published.
		-- No bot swaps. Precognition adds Scrier's Gaze time on weakspot kills (psyker_buff_templates.lua:1087-1089,
		-- :1128-1130), which the bot's head-aimed swings and autopistol shots land (weakspot_aim.lua:482-493,
		-- ranged_meta_data.lua:636-660).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: Peril Equilibrium, Anticipation, base_toughness_damage_reduction_node_buff_medium_1,
		-- base_toughness_node_buff_medium_5, base_toughness_node_buff_medium_4.
		talents = {
			-- Combat ability, blitz, aura, keystone
			psyker_combat_ability_stance = 1,
			psyker_brain_burst_improved = 1,
			psyker_aura_damage_vs_elites = 1,
			psyker_empowered_ability = 1,
			-- Class talents
			psyker_crits_empower_next_attack = 1,
			psyker_kills_stack_other_weapon_damage = 1,
			psyker_warp_charge_reduces_toughness_damage_taken = 1,
			psyker_damage_based_on_warp_charge = 1,
			psyker_block_costs_warp_charge = 1,
			psyker_melee_attack_speed = 1,
			psyker_melee_weaving = 1,
			psyker_toughness_on_melee = 1,
			psyker_damage_resistance_stun_immunity = 1,
			psyker_damage_vs_ogryns_and_monsters = 1,
			psyker_stat_mix = 1,
			psyker_weapon_attacks_peril_equilibrium = 1,
			psyker_improved_dodge = 1,
			psyker_dodge_after_crits = 1,
			-- Ability, blitz and keystone modifiers
			psyker_smite_on_hit = 1,
			psyker_ability_increase_brain_burst_speed = 1,
			psyker_overcharge_weakspot_kill_bonuses = 1,
			psyker_2_tier_3_name_2 = 1,
			psyker_empowered_ability_on_elite_kills = 1,
			psyker_empowered_grenades_increased_max_stacks = 1,
			psyker_overcharge_stance_infinite_casting = 1,
			-- Stat nodes
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_toughness_node_buff_medium_5 = 1,
			base_toughness_node_buff_medium_4 = 1,
		},
	}

	return T
end

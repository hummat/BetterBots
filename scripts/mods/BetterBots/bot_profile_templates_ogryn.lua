-- Authored Ogryn bot templates (archetype `ogryn`): ogryn, ogryn_gunlugger, ogryn_indomitable,
-- ogryn_carapace. bot_profile_templates.lua documents the rules every template follows, passes in
-- the item-id helpers and assembles DEFAULT_PROFILE_TEMPLATES.
return function(h)
	local _trait_id = h.trait_id
	local _perk_id = h.perk_id
	local _player_item = h.player_item
	local _trait_override = h.trait_override
	local _perk_override = h.perk_override
	local _curio_entry = h.curio_entry
	local BLESSED_BULLET_GADGET_ID = h.BLESSED_BULLET_GADGET_ID
	local BLESSED_BULLET_DISPLAY_NAME = h.BLESSED_BULLET_DISPLAY_NAME
	local T = {}

	T.ogryn = {
		archetype = "ogryn",
		current_level = 30,
		gender = "male",
		selected_voice = "ogryn_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/ogryn_pickaxe_2h_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/ogryn_rippergun_p1_m2",
		},
		-- Body and gear from the base-game darktide_seven_02 bot (misc_bot_profiles.lua:38-64)
		-- with the b eyebrows: D7 upper and lower body, no helmet.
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
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Thrust and Headtaker. The catalog files the 2h pickaxe blessings under
					-- bespoke_ogryn_pickaxe_p1; Thrust is the windup_increases_power trait.
					_trait_override(_trait_id("ogryn_pickaxe_p1", "power_bonus_based_on_charge_time")),
					_trait_override(_trait_id("ogryn_pickaxe_p1", "increase_power_on_hit")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Blaze Away and Inspiring Barrage
					_trait_override(_trait_id("rippergun_p1", "power_bonus_on_continuous_fire")),
					_trait_override(_trait_id("rippergun_p1", "toughness_on_continuous_fire")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_unarmored_damage")),
				},
			},
		},
		curios = {
			_curio_entry("Laurel of the Righteous (Reliquary)", "content/items/gadgets/defensive_gadget_15", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry("Laurel of the Just (Reliquary)", "content/items/gadgets/defensive_gadget_16", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry("Herald's Seal (Reliquary)", "content/items/gadgets/defensive_gadget_14", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
		},
		-- Games Lantern "BONKtide Havoc 40 by NRGaa" by Nrgaa, modified 2026-10-09 (1.13):
		-- https://darktide.gameslantern.com/builds/9db0be3e-de16-4f01-909c-bac073ae5dec/bonktide-havoc-40-by-nrgaa
		-- Branx pickaxe (Thrust, Headtaker), Ripper Gun Mk V (Blaze Away, Inspiring Barrage), perks and
		-- curios as published. No bot swaps.
		-- Strike True stays as the only path to Bonebreaker's Aura (ogryn_tree.lua).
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
			ogryn_blocking_reduces_push_cost = 1,
			ogryn_windup_reduces_damage_taken = 1,
			ogryn_windup_is_uninterruptible = 1,
			ogryn_revenge_damage = 1,
			ogryn_ally_elite_kills_grant_cooldown = 1,
			ogryn_ally_movement_boost_on_ability = 1,
			ogryn_damage_taken_by_all_increases_strength_tdr = 1,
			ogryn_ranged_damage_immunity = 1,
			ogryn_damage_reduction_on_high_stamina = 1,
			ogryn_stacking_attack_speed = 1,
			ogryn_melee_damage_after_heavy = 1,
			ogryn_damage_reduction_after_elite_kill = 1,
			ogryn_wield_speed_increase = 1,
			ogryn_weakspot_damage = 1,
			-- Ability, blitz and keystone modifiers
			ogryn_taunt_restore_toughness = 1,
			ogryn_taunt_staggers_reduce_cooldown = 1,
			ogryn_heavy_hitter_max_stacks_improves_attack_speed = 1,
			ogryn_heavy_hitter_max_stacks_improves_toughness = 1,
			ogryn_heavy_hitter_cleave = 1,
			-- Stat nodes
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}
	T.ogryn_gunlugger = {
		archetype = "ogryn",
		current_level = 30,
		gender = "male",
		selected_voice = "ogryn_c",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/ogryn_club_p2_m3",
			slot_secondary = "content/items/weapons/player/ranged/ogryn_heavystubber_p1_m3",
		},
		-- Body with the african_01 face and the third Ogryn voice. Gear is the Death Korps of Krieg
		-- Ogryn set: helmet a_var_01, upper and lower body 01_var_01. Both body pieces hide the
		-- body mesh they cover (catalog hide_slots), and the torso stays as the base under the coat.
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/ogryn/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_01",
			slot_body_face = "content/items/characters/player/ogryn/attachment_base/male_face_african_01",
			slot_body_face_hair = "content/items/characters/player/ogryn/face_hair/ogryn_facial_hair_a_goattee_mustache",
			slot_body_face_scar = "content/items/characters/player/ogryn/face_scars/ogryn_scar_face_03",
			slot_body_face_tattoo = "content/items/characters/player/ogryn/face_tattoo/face_tattoo_ogryn_05",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_african_02",
			slot_body_tattoo = "content/items/characters/player/ogryn/body_tattoo/body_tattoo_ogryn_05",
			slot_body_torso = "content/items/characters/player/ogryn/attachment_base/male_torso",
			slot_gear_head = _player_item("ogryn/gear_head", "ogryn_death_korps_of_krieg_headgear_a_var_01"),
			slot_gear_lowerbody = _player_item(
				"ogryn/gear_lowerbody",
				"ogryn_death_korps_of_krieg_lowerbody_01_var_01"
			),
			slot_gear_upperbody = _player_item(
				"ogryn/gear_upperbody",
				"ogryn_upperbody_death_korps_of_krieg_01_var_01"
			),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Confident Strike and Skullcrusher
					_trait_override(_trait_id("ogryn_club_p2", "toughness_recovery_on_chained_attacks")),
					_trait_override(_trait_id("ogryn_club_p2", "staggered_targets_receive_increased_damage_debuff")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Overwhelming Fire (consecutive_hits_increases_ranged_power) and Charmed Reload
					-- (ammo_from_reserve_on_crit); the catalog item ids differ from the trait names.
					_trait_override(_trait_id("ogryn_heavystubber_p1", "power_bonus_on_chained_hits_on_single_target")),
					_trait_override(_trait_id("ogryn_heavystubber_p1", "ammo_refill_from_reserve_on_crit")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_crit_chance")),
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_snipers")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
		},
		-- Games Lantern "UNIVERSAL SCREEN MULCH - DotD" by Vittsul, modified 2026-10-14 (1.13):
		-- https://darktide.gameslantern.com/builds/9f0508fd-71f3-4fae-bb6d-c67eb86c0e23/universal-screen-mulch-dotd
		-- Bully Club (Confident Strike, Skullcrusher), Twin-Linked Heavy Stubber (Overwhelming Fire,
		-- Charmed Reload), talents, perks and curios as published; no bot swaps. Steady Grip and
		-- Mobile Emplacement also apply while shooting (ogryn_buff_templates.lua:574-601, 2268-2304),
		-- and Concentrate while zoomed, which BB holds while firing the stubber (sustained_fire.lua).
		talents = {
			-- Combat ability, blitz, aura, keystone
			ogryn_special_ammo = 1,
			ogryn_box_explodes = 1,
			ogryn_damage_vs_suppressed_coherency = 1,
			ogryn_leadbelcher_no_ammo_chance = 1,
			-- Class talents
			ogryn_multi_heavy_toughness = 1,
			ogryn_toughness_while_bracing = 1,
			ogryn_more_hits_more_damage = 1,
			ogryn_ogryn_killer = 1,
			ogryn_reloading_grants_damage = 1,
			ogryn_increased_ammo_reserve = 1,
			ogryn_bracing_reduces_damage_taken = 1,
			ogryn_ally_elite_kills_grant_cooldown = 1,
			ogryn_ally_movement_boost_on_ability = 1,
			ogryn_toughness_on_low_health = 1,
			ogryn_kills_grant_crit_chance = 1,
			ogryn_movement_speed_after_ranged_kills = 1,
			ogryn_ranged_damage_immunity = 1,
			ogryn_explosions_burn = 1,
			ogryn_crit_damage_increase = 1,
			ogryn_stacking_attack_speed = 1,
			ogryn_drain_stamina_for_handling = 1,
			ogryn_reload_speed_on_empty = 1,
			ogryn_wield_speed_increase = 1,
			ogryn_free_reload_after_ability = 1,
			-- Ability, blitz and keystone modifiers
			ogryn_special_ammo_fire_shots = 1,
			ogryn_ranged_stance_toughness_regen = 1,
			ogryn_leadbelcher_cooldown_reduction = 1,
			ogryn_leadbelcher_crits = 1,
			ogryn_blo_wield_speed = 1,
			-- Stat nodes
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}
	T.ogryn_indomitable = {
		archetype = "ogryn",
		current_level = 30,
		gender = "male",
		selected_voice = "ogryn_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/ogryn_combatblade_p1_m3",
			slot_secondary = "content/items/weapons/player/ranged/ogryn_rippergun_p1_m3",
		},
		-- Body and gear from the base-game darktide_seven_02 bot (misc_bot_profiles.lua:38-64)
		-- with the b eyebrows: D7 upper and lower body, no helmet.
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
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Tenderiser and Slaughterer
					_trait_override(
						_trait_id("ogryn_combatblade_p1", "increased_power_on_weapon_special_follow_up_hits")
					),
					_trait_override(_trait_id("ogryn_combatblade_p1", "increase_power_on_kill")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Can Opener and Blaze Away
					_trait_override(_trait_id("rippergun_p1", "armor_rending_bayonette")),
					_trait_override(_trait_id("rippergun_p1", "power_bonus_on_continuous_fire")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_reduced_sprint_cost")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_reduced_sprint_cost")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
		},
		-- Games Lantern "Speedy Stabby Rippy" by Negis, published 2024-02-07 and updated since, GL patch
		-- "Depths of the Damned":
		-- https://darktide.gameslantern.com/builds/9b4778ce-4fd3-46c8-8e4b-001dcfd91090/speedy-stabby-rippy
		-- Krourk Mk IV Cleaver (Tenderiser, Slaughterer), Foe-Rend Mk VI Ripper Gun (Can Opener, Blaze
		-- Away), perks and curios as published.
		-- Strike True adds melee weakspot power (ogryn_buff_templates.lua:3123-3129), which the bot's
		-- head-aimed swings use (weakspot_aim.lua:482-493).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: Big Boom, Reloaded and Ready, base_toughness_damage_reduction_node_buff_medium_1, Pacemaker.
		talents = {
			-- Combat ability, blitz, aura, keystone
			ogryn_longer_charge = 1,
			ogryn_grenade_friend_rock = 1,
			ogryn_melee_damage_coherency_improved = 1,
			ogryn_passive_heavy_hitter = 1,
			-- Class talents
			ogryn_multi_heavy_toughness = 1,
			ogryn_single_heavy_toughness = 1,
			ogryn_ogryn_killer = 1,
			ogryn_targets_recieve_damage_taken_increase_debuff = 1,
			ogryn_heavy_bleeds = 1,
			ogryn_nearby_bleeds_reduce_damage_taken = 1,
			ogryn_ally_elite_kills_grant_cooldown = 1,
			ogryn_kills_grant_crit_chance = 1,
			ogryn_movement_speed_after_ranged_kills = 1,
			ogryn_damage_taken_by_all_increases_strength_tdr = 1,
			ogryn_damage_reduction_on_high_stamina = 1,
			ogryn_stacking_attack_speed = 1,
			ogryn_damage_reduction_after_elite_kill = 1,
			ogryn_wield_speed_increase = 1,
			ogryn_weakspot_damage = 1,
			ogryn_increase_explosion_radius = 1,
			ogryn_reloading_grants_damage = 1,
			ogryn_multi_hits_grant_reload_speed = 1,
			-- Ability, blitz and keystone modifiers
			ogryn_heavy_hitter_max_stacks_improves_attack_speed = 1,
			ogryn_charge_toughness = 1,
			ogryn_replenish_rock_on_miss = 1,
			ogryn_heavy_hitter_tdr = 1,
			-- Stat nodes
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}
	T.ogryn_carapace = {
		archetype = "ogryn",
		current_level = 30,
		gender = "male",
		selected_voice = "ogryn_c",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/ogryn_powermaul_slabshield_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/ogryn_gauntlet_p1_m1",
		},
		-- Body with the african_01 face and the third Ogryn voice. Gear is the Death Korps of Krieg
		-- Ogryn set: helmet a_var_01, upper and lower body 01_var_01. Both body pieces hide the
		-- body mesh they cover (catalog hide_slots), and the torso stays as the base under the coat.
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/ogryn/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_01",
			slot_body_face = "content/items/characters/player/ogryn/attachment_base/male_face_african_01",
			slot_body_face_hair = "content/items/characters/player/ogryn/face_hair/ogryn_facial_hair_a_goattee_mustache",
			slot_body_face_scar = "content/items/characters/player/ogryn/face_scars/ogryn_scar_face_03",
			slot_body_face_tattoo = "content/items/characters/player/ogryn/face_tattoo/face_tattoo_ogryn_05",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_african_02",
			slot_body_tattoo = "content/items/characters/player/ogryn/body_tattoo/body_tattoo_ogryn_05",
			slot_body_torso = "content/items/characters/player/ogryn/attachment_base/male_torso",
			slot_gear_head = _player_item("ogryn/gear_head", "ogryn_death_korps_of_krieg_headgear_a_var_01"),
			slot_gear_lowerbody = _player_item(
				"ogryn/gear_lowerbody",
				"ogryn_death_korps_of_krieg_lowerbody_01_var_01"
			),
			slot_gear_upperbody = _player_item(
				"ogryn/gear_upperbody",
				"ogryn_upperbody_death_korps_of_krieg_01_var_01"
			),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Skullcrusher and Last Guard
					_trait_override(
						_trait_id("ogryn_slabshield_p1", "staggered_targets_receive_increased_damage_debuff")
					),
					_trait_override(_trait_id("ogryn_slabshield_p1", "block_break_pushes")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Pinpointing target and Disruptive
					_trait_override(_trait_id("ogryn_gauntlet_p1", "power_bonus_based_on_charge_time")),
					_trait_override(_trait_id("ogryn_gauntlet_p1", "melee_power_after_ranged_explosion")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_special_enemy_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
		},
		-- Games Lantern "Hamdol's Shield Ogryn for New Havoc 40" by Hamdolsun, published 2025-03-31, GL
		-- patch "Skitarii Class":
		-- https://darktide.gameslantern.com/builds/9e901716-32fb-4f36-a5ee-1085fe835356/hamdols-shield-ogryn-for-new-havoc-40
		-- Orox Mk II & Mk III Battle Maul & Slab Shield (Skullcrusher, Last Guard), Blastoom Mk III
		-- Grenadier Gauntlet (Pinpointing target, Disruptive), perks and curios as published.
		-- Strike True adds melee weakspot power (ogryn_buff_templates.lua:3123-3129), which the bot's
		-- head-aimed swings use (weakspot_aim.lua:482-493).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: base_toughness_damage_reduction_node_buff_medium_1, Pumped Up.
		talents = {
			-- Combat ability, blitz, aura, keystone
			ogryn_taunt_shout = 1,
			ogryn_grenade_frag = 1,
			ogryn_toughness_regen_aura = 1,
			ogryn_carapace_armor = 1,
			-- Class talents
			ogryn_multi_heavy_toughness = 1,
			ogryn_single_heavy_toughness = 1,
			ogryn_toughness_while_bracing = 1,
			ogryn_ogryn_killer = 1,
			ogryn_melee_stagger = 1,
			ogryn_targets_recieve_damage_taken_increase_debuff = 1,
			ogryn_heavy_bleeds = 1,
			ogryn_windup_reduces_damage_taken = 1,
			ogryn_nearby_bleeds_reduce_damage_taken = 1,
			ogryn_ally_elite_kills_grant_cooldown = 1,
			ogryn_windup_is_uninterruptible = 1,
			ogryn_revenge_damage = 1,
			ogryn_blocking_reduces_push_cost = 1,
			ogryn_blocking_ranged_taunts = 1,
			ogryn_damage_taken_by_all_increases_strength_tdr = 1,
			ogryn_pushing_applies_brittleness = 1,
			ogryn_stacking_attack_speed = 1,
			ogryn_damage_reduction_after_elite_kill = 1,
			ogryn_weakspot_damage = 1,
			ogryn_damage_reduction_on_high_stamina = 1,
			-- Ability, blitz and keystone modifiers
			ogryn_taunt_staggers_reduce_cooldown = 1,
			ogryn_taunt_restore_toughness = 1,
			-- Stat nodes
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}

	return T
end

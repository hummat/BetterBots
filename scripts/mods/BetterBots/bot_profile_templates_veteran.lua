-- Authored Veteran bot templates (archetype `veteran`): veteran, veteran_infiltrate,
-- veteran_executioner, veteran_smoke. bot_profile_templates.lua documents the rules every template
-- follows, passes in the item-id helpers and assembles DEFAULT_PROFILE_TEMPLATES.
return function(h)
	local _trait_id = h.trait_id
	local _perk_id = h.perk_id
	local _trait_override = h.trait_override
	local _perk_override = h.perk_override
	local _curio_entry = h.curio_entry
	local BLESSED_BULLET_GADGET_ID = h.BLESSED_BULLET_GADGET_ID
	local BLESSED_BULLET_DISPLAY_NAME = h.BLESSED_BULLET_DISPLAY_NAME
	local T = {}

	T.veteran = {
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
					_trait_override(_trait_id("powersword_p1", "infinite_melee_cleave_on_weakspot_kill")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_elite_enemy_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("plasmagun_p1", "power_bonus_scaled_on_heat")),
					_trait_override(_trait_id("plasmagun_p1", "crit_chance_scaled_on_heat")),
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
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
		},
		-- Games Lantern "Veteran: Squad Leader" by seventhcodex, updated for Depths of the Damned (1.13):
		-- https://darktide.gameslantern.com/builds/9a565016-bd70-4fe0-8c82-1080bc73412e/veteran-squad-leader
		-- Power Sword (Power Cycler, Brutal Momentum), Plasma Gun (Rising Heat, Gets Hot!), perks, curios
		-- and picks as published; no bot swaps. Brutal Momentum adds melee weakspot damage and infinite
		-- cleave on head hits (base_weapon_trait_buff_templates.lua:428-439), which the bot's head-aimed
		-- swings land (weakspot_aim.lua:482-493). Reciprocity procs on on_successful_dodge
		-- (veteran_buff_templates.lua:2571-2580, dodge.lua:210), which the bot's timed dodges of
		-- swings it cannot block produce (timed_dodge.lua:151-198).
		talents = {
			-- Combat ability, blitz, aura, keystone
			veteran_combat_ability_stagger_nearby_enemies = 1,
			veteran_grenade_apply_bleed = 1,
			veteran_aura_gain_ammo_on_elite_kill_improved = 1,
			veteran_improved_tag = 1,
			-- Class talents
			veteran_aura_elite_kills_restore_grenade = 1,
			veteran_faster_reload_on_non_empty_clips = 1,
			veteran_crits_apply_rending = 1,
			veteran_all_kills_replenish_toughness = 1,
			veteran_increase_damage_after_sprinting = 1,
			veteran_increased_melee_crit_chance_and_melee_finesse = 1,
			veteran_increased_weakspot_damage = 1,
			veteran_kill_grants_damage_to_other_slot = 1,
			veteran_attack_speed = 1,
			veteran_replenish_toughness_outside_melee = 1,
			veteran_improved_grenades = 1,
			veteran_allies_in_coherency_share_toughness_gain = 1,
			veteran_replenish_grenades = 1,
			veteran_better_deployables = 1,
			veteran_increase_damage_vs_elites = 1,
			veteran_elite_kills_reduce_cooldown = 1,
			veteran_elite_kills_replenish_toughness = 1,
			veteran_reduced_toughness_damage_in_coherency = 1,
			veteran_increased_damage_based_on_range = 1,
			veteran_big_game_hunter = 1,
			veteran_tdr_on_high_toughness = 1,
			veteran_dodging_grants_crit = 1,
			-- Ability and keystone modifiers
			veteran_combat_ability_increase_and_restore_toughness_to_coherency = 1,
			veteran_improved_tag_dead_coherency_bonus = 1,
			-- Stat nodes (names verified against veteran_tree.lua at 1.13.4)
			base_toughness_node_buff_medium_2 = 1,
			base_melee_damage_node_buff_high_2 = 1,
		},
	}
	T.veteran_infiltrate = {
		archetype = "veteran",
		current_level = 30,
		gender = "male",
		selected_voice = "veteran_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powersword_p1_m2",
			slot_secondary = "content/items/weapons/player/ranged/shotgun_p1_m2",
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
					-- Power Cycler and Slaughterer
					_trait_override(_trait_id("powersword_p1", "extended_activation_duration_on_chained_attacks")),
					_trait_override(_trait_id("powersword_p1", "increase_power_on_kill")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Full Bore and Man-Stopper
					_trait_override(_trait_id("shotgun_p1", "power_bonus_on_hitting_single_enemy_with_all")),
					_trait_override(_trait_id("shotgun_p1", "cleave_on_crit")),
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
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
		},
		-- Games Lantern "havoc stealth" by metro, published 2025-11-18, GL patch "Skitarii Class":
		-- https://darktide.gameslantern.com/builds/a0625399-acb6-4d61-8fcf-08ccb50a9fed/havoc-stealth
		-- Achlys Mk VI Power Sword (Power Cycler, Slaughterer), Agripinaa Mk VII Combat Shotgun (Full
		-- Bore, Man-Stopper), perks and curios as published.
		-- No bot swaps. Reciprocity procs on on_successful_dodge (veteran_buff_templates.lua:2571-2580,
		-- dodge.lua:210), which the bot's timed dodges produce (timed_dodge.lua:151-198).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: base_toughness_node_buff_medium_2, base_melee_damage_node_buff_high_2.
		talents = {
			-- Combat ability, blitz, aura, keystone
			veteran_invisibility_on_combat_ability = 1,
			veteran_krak_grenade = 1,
			veteran_aura_gain_ammo_on_elite_kill_improved = 1,
			veteran_weapon_switch_passive = 1,
			-- Class talents
			veteran_aura_elite_kills_restore_grenade = 1,
			veteran_crits_apply_rending = 1,
			veteran_increase_damage_after_sprinting = 1,
			veteran_increased_melee_crit_chance_and_melee_finesse = 1,
			veteran_kill_grants_damage_to_other_slot = 1,
			veteran_attack_speed = 1,
			veteran_replenish_toughness_outside_melee = 1,
			veteran_better_deployables = 1,
			veteran_elite_kills_replenish_toughness = 1,
			veteran_reduced_toughness_damage_in_coherency = 1,
			veteran_increased_damage_based_on_range = 1,
			veteran_tdr_on_high_toughness = 1,
			veteran_reduce_swap_time = 1,
			veteran_dodging_grants_crit = 1,
			-- Ability, blitz and keystone modifiers
			veteran_extra_grenade = 1,
			veteran_reduced_threat_after_combat_ability = 1,
			veteran_improved_grenades = 1,
			veteran_replenish_grenades = 1,
			veteran_elite_kills_reduce_cooldown = 1,
			veteran_combat_ability_extra_charge = 1,
			veteran_weapon_switch_replenish_toughness = 1,
			veteran_weapon_switch_replenish_ammo = 1,
			-- Stat nodes
			base_toughness_node_buff_medium_2 = 1,
			base_melee_damage_node_buff_high_2 = 1,
		},
	}
	T.veteran_executioner = {
		archetype = "veteran",
		current_level = 30,
		gender = "male",
		selected_voice = "veteran_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/combatsword_p1_m3",
			slot_secondary = "content/items/weapons/player/ranged/lasgun_p1_m3",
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
					-- Wrath and Skullcrusher
					_trait_override(_trait_id("combatsword_p1", "chained_hits_increases_cleave")),
					_trait_override(_trait_id("combatsword_p1", "staggered_targets_receive_increased_damage_debuff")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Deadly Accurate and Headhunter
					_trait_override(_trait_id("lasgun_p1", "crit_weakspot_finesse")),
					_trait_override(_trait_id("lasgun_p1", "stacking_crit_chance_on_weakspot")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_crit_chance")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_reduced_sprint_cost")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_reduced_sprint_cost")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_reduced_sprint_cost")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
		},
		-- Games Lantern "Veteran Sharpshooter in 2026" by Alexandria38, published 2026-02-25, GL patch
		-- "Skitarii Class":
		-- https://darktide.gameslantern.com/builds/a1297069-4ca7-4b84-a8b0-f78378bdc91e/veteran-sharpshooter-in-2026
		-- Catachan Mk VII "Devil's Claw" Sword (Wrath, Skullcrusher), Kantrael Mk IX Infantry Lasgun
		-- (Deadly Accurate, Headhunter), perks and curios as published.
		-- No bot swaps. Marksman (weakspot power after the combat ability,
		-- veteran_buff_templates.lua:1986-2011, :2045-2056) and Precision Strikes stay: BetterBots aims the
		-- lasgun at head or spine (ranged_meta_data.lua:636-660).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: base_toughness_damage_reduction_node_buff_medium_1, Tactical Awareness,
		-- base_toughness_node_buff_medium_2.
		talents = {
			-- Combat ability, blitz, aura, keystone
			veteran_combat_ability_elite_and_special_outlines = 1,
			veteran_grenade_apply_bleed = 1,
			veteran_aura_gain_ammo_on_elite_kill_improved = 1,
			veteran_snipers_focus = 1,
			-- Class talents
			veteran_aura_elite_kills_restore_grenade = 1,
			veteran_hits_cause_bleed = 1,
			veteran_replenish_toughness_outside_melee = 1,
			veteran_bonus_crit_chance_on_ammo = 1,
			veteran_ranged_power_out_of_melee = 1,
			veteran_no_ammo_consumption_on_lasweapon_crit = 1,
			veteran_better_deployables = 1,
			veteran_increase_damage_vs_elites = 1,
			veteran_elite_kills_replenish_toughness = 1,
			veteran_reduced_toughness_damage_in_coherency = 1,
			veteran_increased_damage_based_on_range = 1,
			veteran_ads_drain_stamina = 1,
			veteran_ammo_increase = 1,
			veteran_tdr_on_high_toughness = 1,
			veteran_increased_ranged_cleave = 1,
			veteran_increased_weakspot_damage = 1,
			-- Ability, blitz and keystone modifiers
			veteran_extra_grenade = 1,
			veteran_replenish_grenades = 1,
			veteran_increased_weakspot_power_after_combat_ability = 1,
			veteran_combat_ability_ogryn_outlines = 1,
			veteran_snipers_focus_toughness_bonus = 1,
			veteran_snipers_focus_increased_stacks = 1,
			veteran_elite_kills_reduce_cooldown = 1,
			-- Stat nodes
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_toughness_node_buff_medium_2 = 1,
		},
	}
	T.veteran_smoke = {
		archetype = "veteran",
		current_level = 30,
		gender = "male",
		selected_voice = "veteran_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/combatknife_p1_m2",
			slot_secondary = "content/items/weapons/player/ranged/lasgun_p2_m1",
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
					-- Mercy Killer and Uncanny Strike
					_trait_override(_trait_id("combatknife_p1", "increased_weakspot_damage_against_bleeding")),
					_trait_override(_trait_id("combatknife_p1", "stacking_rending_on_weakspot")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_crit_chance")),
				},
			},
			slot_secondary = {
				traits = {
					-- Armourbane and Surgical
					_trait_override(_trait_id("lasgun_p2", "rend_armor_on_charged_shots")),
					_trait_override(_trait_id("lasgun_p2", "crit_chance_based_on_aim_time")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
			}),
		},
		-- Games Lantern "Expedition Smoke/Stealth Vet" by Dizzy, published 2026-03-17, GL patch "Skitarii
		-- Class":
		-- https://darktide.gameslantern.com/builds/a152d63f-19f9-470c-a6cb-983a4c0c3410/expedition-smokestealth-vet
		-- Catachan Mk VI Combat Blade (Mercy Killer, Uncanny Strike), Lucius MK IIIa Helbore Lasgun
		-- (Armourbane, Surgical), perks and curios as published.
		-- No bot swaps: BetterBots aims the Helbore at head or spine, so Precision Strikes procs
		-- (ranged_meta_data.lua:636-660).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: Kill Zone, base_toughness_node_buff_medium_2, base_melee_damage_node_buff_high_2.
		talents = {
			-- Combat ability, blitz, aura, keystone
			veteran_invisibility_on_combat_ability = 1,
			veteran_smoke_grenade = 1,
			veteran_movement_speed_coherency = 1,
			veteran_snipers_focus = 1,
			-- Class talents
			veteran_aura_elite_kills_restore_grenade = 1,
			veteran_all_kills_replenish_toughness = 1,
			veteran_hits_cause_bleed = 1,
			veteran_replenish_toughness_outside_melee = 1,
			veteran_no_ammo_consumption_on_lasweapon_crit = 1,
			veteran_better_deployables = 1,
			veteran_increase_damage_vs_elites = 1,
			veteran_elite_kills_replenish_toughness = 1,
			veteran_reduced_toughness_damage_in_coherency = 1,
			veteran_increased_damage_based_on_range = 1,
			veteran_big_game_hunter = 1,
			veteran_ammo_increase = 1,
			veteran_tdr_on_high_toughness = 1,
			veteran_ranged_power_out_of_melee = 1,
			veteran_increased_weakspot_damage = 1,
			-- Ability, blitz and keystone modifiers
			veteran_reduced_threat_after_combat_ability = 1,
			veteran_improved_grenades = 1,
			veteran_replenish_grenades = 1,
			veteran_elite_kills_reduce_cooldown = 1,
			veteran_combat_ability_extra_charge = 1,
			veteran_snipers_focus_increased_stacks = 1,
			-- Stat nodes
			base_toughness_node_buff_medium_2 = 1,
			base_melee_damage_node_buff_high_2 = 1,
		},
	}

	return T
end

-- Authored Hive Scum bot templates (archetype `broker`): broker_rage, broker_stimm,
-- broker_desperado, broker_adrenaline, broker_vulture. bot_profile_templates.lua documents the
-- rules every template follows, passes in the item-id helpers and assembles
-- DEFAULT_PROFILE_TEMPLATES.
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

	T.broker_rage = {
		archetype = "broker",
		current_level = 30,
		gender = "female",
		selected_voice = "broker_female_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/saw_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/dual_stubpistols_p1_m1",
		},
		-- Body from the base-game bot_broker_fb profile. Gear is the Hive Scum Iron Riders set:
		-- Spiked Kettle Helm, Cartel Proud and Reinforced Combat Trews.
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/female_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_02_blind_left",
			slot_body_face = "content/items/characters/player/human/faces/female_african_face_04",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/female_facial_hair_a",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/scar_face_22",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_04",
			slot_body_hair = "content/items/characters/player/human/hair/hair_short_c_02",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_gray_03",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_african_02",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			-- Cartel Proud does not hide slot_body_torso (catalog hide_slots = []), so the bot
			-- needs a real torso under the straps; empty_torso is a slot_gear_torso placeholder.
			slot_body_torso = "content/items/characters/player/human/attachment_base/female_torso",
			slot_gear_head = _human_item("gear_head", "broker_headgear_10_var_03"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "broker_lowerbody_progression_d_var_03"),
			slot_gear_upperbody = _human_item("gear_upperbody", "broker_upperbody_progression_d_var_03"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("saw_p1", "chained_hits_increases_power")),
					_trait_override(_trait_id("saw_p1", "hit_mass_consumption_reduction_on_kill")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("dual_stubpistols_p1", "stacking_power_bonus_on_staggering_enemies")),
					_trait_override(_trait_id("dual_stubpistols_p1", "allow_hipfire_while_sprinting")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
				},
			},
		},
		curios = {
			_curio_entry("Gilded Inquisitorial Rosette (Reliquary)", "content/items/gadgets/defensive_gadget_10", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
			_curio_entry("Scrap of Scripture (Reliquary)", "content/items/gadgets/defensive_gadget_8", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry("Laurel of the Righteous (Reliquary)", "content/items/gadgets/defensive_gadget_15", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
		},
		-- Games Lantern "Reginald's Melee Build (v2 update)" by Reginald, modified 2026-09-29 (1.13):
		-- https://darktide.gameslantern.com/builds/a07c16c1-4370-4657-9f6b-33e714ca67c5/reginalds-melee-build-v2-update
		-- Bone Saw (Decimator, Shock & Awe), Dual Stub Pistols (Pinning Fire, Run 'n' Gun), talents, perks,
		-- curios and Stimm Lab picks as published; no bot swaps. Float Like a Butterfly procs on
		-- on_successful_dodge or on_perfect_block (broker_buff_templates.lua:1054-1070, dodge.lua:210),
		-- Nimble adds dodge speed and linger (:1104-1111) and Jittery speeds dodge recovery at high stamina
		-- (:1803-1825); the bot dodges the swings it cannot block (timed_dodge.lua:151-198).
		-- Any Stimm Lab talent also grants the cartel syringe (broker_archetype.lua:72-90).
		talents = {
			-- Combat ability, blitz, aura, keystone
			broker_ability_punk_rage = 1,
			broker_blitz_tox_grenade = 1,
			broker_coherency_anarchist = 1,
			broker_keystone_chemical_dependency = 1,
			-- Class talents
			broker_passive_restore_toughness_on_weakspot_kill = 1,
			broker_passive_stamina_grants_atk_speed = 1,
			broker_passive_replenish_toughness_on_ranged_toughness_damage = 1,
			broker_passive_dr_damage_tradeoff_on_stamina = 1,
			broker_passive_melee_cleave_on_melee_kill = 1,
			broker_passive_stimm_cd_on_kill = 1,
			broker_passive_increased_blitz_ammo = 1,
			broker_passive_melee_attacks_apply_toxin = 1,
			broker_passive_melee_crit_instakill = 1,
			broker_passive_damage_vs_elites_monsters = 1,
			broker_passive_stimm_cleanse_on_kill = 1,
			broker_passive_stun_immunity_on_toughness_broken = 1,
			broker_passive_low_ammo_regen = 1,
			broker_passive_first_target_damage = 1,
			broker_passive_toxin_spread_on_kills = 1,
			broker_passive_ninja_grants_crit_chance = 1,
			broker_passive_improved_dodges = 1,
			broker_passive_improved_dodges_at_full_stamina = 1,
			-- Ability, blitz and keystone modifiers
			broker_keystone_chemical_dependency_sub_1 = 1,
			broker_keystone_chemical_dependency_sub_2 = 1,
			broker_ability_punk_rage_sub_2 = 1,
			broker_ability_punk_rage_sub_4 = 1,
			-- Stat nodes
			base_toughness_node_buff_medium_1 = 1,
			base_crit_chance_node_buff_low_1 = 1,
			base_melee_damage_node_buff_medium_1 = 1,
			base_toxin_power_boost_1 = 1,
			-- Stimm Lab (broker_stimm_tree.lua)
			broker_stimm_combat_1 = 1,
			broker_stimm_combat_2 = 1,
			broker_stimm_combat_3 = 1,
			broker_stimm_combat_4b = 1,
			broker_stimm_combat_5b = 1,
			broker_stimm_concentration_1 = 1,
			broker_stimm_concentration_2 = 1,
			broker_stimm_concentration_3 = 1,
			broker_stimm_celerity_1 = 1,
			broker_stimm_celerity_2 = 1,
		},
	}
	T.broker_stimm = {
		archetype = "broker",
		current_level = 30,
		gender = "male",
		selected_voice = "broker_male_c",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/saw_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/needlepistol_p1_m2",
		},
		-- Body from the base-game bot_broker_mc profile. Gear is the Hive Scum Water Cartel set:
		-- Spark Mask, Cartel Thug and Studded Combat Trews.
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_01_blind_left",
			slot_body_face = "content/items/characters/player/human/faces/male_south_american_face_02",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/facial_hair_a_goattee",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/scar_face_25",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_01",
			slot_body_hair = "content/items/characters/player/human/hair/hair_short_buzzcut_c",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_hispanic_01",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/body_tattoo_10",
			-- Cartel Thug does not hide slot_body_torso (catalog hide_slots = []); see broker_rage.
			slot_body_torso = "content/items/characters/player/human/attachment_base/male_torso",
			slot_gear_head = _human_item("gear_head", "broker_headgear_09_var_04"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "broker_lowerbody_progression_c_var_04"),
			slot_gear_upperbody = _human_item("gear_upperbody", "broker_upperbody_progression_c_var_04"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("saw_p1", "chained_hits_increases_power")),
					_trait_override(_trait_id("saw_p1", "hit_mass_consumption_reduction_on_kill")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("needlepistol_p1", "allow_hipfire_while_sprinting")),
					_trait_override(_trait_id("needlepistol_p1", "increased_sprint_speed")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_super_armor_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
		},
		-- Games Lantern "The Chemist (v5)" by Reginald, modified 2026-09-26:
		-- https://darktide.gameslantern.com/builds/a0aaf6c0-6b02-4472-b679-1a93866ad0a2/the-chemist-v5
		-- Bone Saw (Decimator, Shock & Awe), Needle Pistol Mk II (Run 'n' Gun, Stripped Down), perks,
		-- curios and Stimm Lab picks as published; no bot swaps. Float Like a Butterfly procs on
		-- on_successful_dodge or on_perfect_block (broker_buff_templates.lua:1054-1070, dodge.lua:210),
		-- Nimble adds dodge speed and linger (:1104-1111) and Jittery speeds dodge recovery at high stamina
		-- (:1803-1825); the bot dodges the swings it cannot block (timed_dodge.lua:151-198).
		-- The Stimm Lab picks grant the cartel syringe (broker_archetype.lua:72-90); a Stimm Supply
		-- field spends its charge to carry those picks (proximity_broker_stimm_field.lua:87-104).
		talents = {
			-- Combat ability, blitz, aura, keystone
			broker_ability_stimm_field = 1,
			broker_blitz_missile_launcher = 1,
			broker_coherency_anarchist = 1,
			broker_keystone_chemical_dependency = 1,
			-- Class talents
			broker_passive_restore_toughness_on_weakspot_kill = 1,
			broker_passive_stamina_grants_atk_speed = 1,
			broker_passive_replenish_toughness_on_ranged_toughness_damage = 1,
			broker_passive_dr_damage_tradeoff_on_stamina = 1,
			broker_passive_melee_cleave_on_melee_kill = 1,
			broker_passive_stimm_cd_on_kill = 1,
			broker_passive_increased_blitz_ammo = 1,
			broker_passive_melee_attacks_apply_toxin = 1,
			broker_passive_melee_crit_instakill = 1,
			broker_passive_damage_vs_elites_monsters = 1,
			broker_passive_stimm_cleanse_on_kill = 1,
			broker_passive_stun_immunity_on_toughness_broken = 1,
			broker_passive_low_ammo_regen = 1,
			broker_passive_toxin_infected_enemies_take_increased_damage = 1,
			broker_passive_toxin_spread_on_kills = 1,
			broker_passive_ninja_grants_crit_chance = 1,
			broker_passive_improved_dodges = 1,
			broker_passive_improved_dodges_at_full_stamina = 1,
			-- Ability, blitz and keystone modifiers
			broker_keystone_chemical_dependency_sub_1 = 1,
			broker_keystone_chemical_dependency_sub_2 = 1,
			broker_ability_stimm_field_sub_1 = 1,
			broker_ability_stimm_field_sub_2 = 1,
			-- Stat nodes
			base_toughness_node_buff_medium_1 = 1,
			base_crit_chance_node_buff_low_1 = 1,
			base_melee_damage_node_buff_medium_1 = 1,
			base_toxin_power_boost_1 = 1,
			-- Stimm Lab (broker_stimm_tree.lua)
			broker_stimm_combat_1 = 1,
			broker_stimm_combat_2 = 1,
			broker_stimm_combat_3 = 1,
			broker_stimm_combat_4b = 1,
			broker_stimm_combat_5b = 1,
			broker_stimm_concentration_1 = 1,
			broker_stimm_concentration_2 = 1,
			broker_stimm_concentration_3 = 1,
			broker_stimm_celerity_1 = 1,
			broker_stimm_celerity_2 = 1,
		},
	}
	T.broker_desperado = {
		archetype = "broker",
		current_level = 30,
		gender = "female",
		selected_voice = "broker_female_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/chainaxe_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/shotgun_p2_m1",
		},
		-- Body from the base-game bot_broker_fb profile. Gear is the Hive Scum Iron Riders set:
		-- Spiked Kettle Helm, Cartel Proud and Reinforced Combat Trews.
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/female_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_02_blind_left",
			slot_body_face = "content/items/characters/player/human/faces/female_african_face_04",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/female_facial_hair_a",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/scar_face_22",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_04",
			slot_body_hair = "content/items/characters/player/human/hair/hair_short_c_02",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_gray_03",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_african_02",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			-- Cartel Proud does not hide slot_body_torso (catalog hide_slots = []), so the bot
			-- needs a real torso under the straps; empty_torso is a slot_gear_torso placeholder.
			slot_body_torso = "content/items/characters/player/human/attachment_base/female_torso",
			-- Helmet colour variant, so this outfit differs from broker_rage's.
			slot_gear_head = _human_item("gear_head", "broker_headgear_10_var_01"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "broker_lowerbody_progression_d_var_03"),
			slot_gear_upperbody = _human_item("gear_upperbody", "broker_upperbody_progression_d_var_03"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Headtaker and Thunderous
					_trait_override(_trait_id("chainaxe_p1", "increase_power_on_hit")),
					_trait_override(_trait_id("chainaxe_p1", "targets_receive_rending_debuff")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Deathspitter and Speedload
					_trait_override(_trait_id("shotgun_p2", "increase_power_on_close_kill")),
					_trait_override(_trait_id("shotgun_p2", "reload_speed_on_slide")),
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
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
		},
		-- Games Lantern "Doom Slayer (Double Barrel Build) [Beyond the Hive Updated]" by jayalriik,
		-- published 2025-12-08, GL patch "Skitarii Class":
		-- luacheck: push ignore 631
		-- https://darktide.gameslantern.com/builds/a08b994f-57de-4493-bf96-cca84ad32aac/doom-slayer-double-barrel-build-beyond-the-hive-updated
		-- luacheck: pop
		-- Orestes Mk IV Assault Chainaxe (Headtaker, Thunderous), Crucis Mk XI Double-Barrelled Shotgun
		-- (Deathspitter, Speedload), perks and curios as published.
		-- Stimm Lab picks as published; any Stimm Lab talent grants the cartel syringe
		-- (broker_archetype.lua:72-90).
		-- Bot swap (replacement keeps the tree linked), a slide talent; bots do not slide:
		--   Slippery Customer (melee dodge while sliding) -> Swift Endurance
		-- Nimble (dodge speed and linger, broker_buff_templates.lua:1104-1111) and Jittery (dodge recovery
		-- at high stamina, :1803-1825) improve the bot's timed dodges (timed_dodge.lua:151-198). Moving
		-- Target adds an extra dodge with the gun wielded (:1004-1021); the double-barrel has no block
		-- input, so the bot dodges swings with it in hand.
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: base_melee_damage_node_buff_medium_1, base_crit_chance_node_buff_low_1, base_toxin_power_boost_1,
		-- base_toughness_node_buff_medium_1.
		talents = {
			-- Combat ability, blitz, aura, keystone
			broker_ability_focus_improved = 1,
			broker_blitz_flash_grenade_improved = 1,
			broker_aura_gunslinger_improved = 1,
			broker_keystone_chemical_dependency = 1,
			-- Class talents
			broker_passive_close_ranged_damage = 1,
			broker_passive_restore_toughness_on_close_ranged_kill = 1,
			broker_passive_reload_speed_on_close_kill = 1,
			broker_passive_damage_on_reload = 1,
			broker_passive_reduced_toughness_damage_during_reload = 1,
			broker_passive_replenish_toughness_on_ranged_toughness_damage = 1,
			broker_passive_dr_damage_tradeoff_on_stamina = 1,
			broker_passive_stimm_cd_on_kill = 1,
			broker_passive_increased_blitz_ammo = 1,
			broker_passive_blitz_inflicts_toxin = 1,
			broker_passive_extended_mag = 1,
			broker_passive_damage_vs_elites_monsters = 1,
			broker_passive_stimm_increased_duration = 1,
			broker_passive_stun_immunity_on_toughness_broken = 1,
			broker_passive_low_ammo_regen = 1,
			broker_passive_increased_ranged_dodges = 1,
			broker_passive_improved_dodges = 1,
			broker_passive_stamina_grants_atk_speed = 1,
			broker_passive_improved_dodges_at_full_stamina = 1,
			-- Ability, blitz and keystone modifiers
			broker_keystone_chemical_dependency_sub_2 = 1,
			broker_ability_focus_sub_3 = 1,
			broker_ability_focus_sub_2 = 1,
			-- Stat nodes
			base_melee_damage_node_buff_medium_1 = 1,
			base_crit_chance_node_buff_low_1 = 1,
			base_toxin_power_boost_1 = 1,
			base_toughness_node_buff_medium_1 = 1,
			-- Stimm Lab
			broker_stimm_combat_1 = 1,
			broker_stimm_combat_2 = 1,
			broker_stimm_combat_3 = 1,
			broker_stimm_combat_4b = 1,
			broker_stimm_combat_5b = 1,
			broker_stimm_concentration_1 = 1,
			broker_stimm_concentration_2 = 1,
			broker_stimm_concentration_3 = 1,
		},
	}
	T.broker_adrenaline = {
		archetype = "broker",
		current_level = 30,
		gender = "male",
		selected_voice = "broker_male_c",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/combatsword_p1_m3",
			slot_secondary = "content/items/weapons/player/ranged/needlepistol_p1_m1",
		},
		-- Body from the base-game bot_broker_mc profile. Gear is the Hive Scum Water Cartel set:
		-- Spark Mask, Cartel Thug and Studded Combat Trews.
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_01_blind_left",
			slot_body_face = "content/items/characters/player/human/faces/male_south_american_face_02",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/facial_hair_a_goattee",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/scar_face_25",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_01",
			slot_body_hair = "content/items/characters/player/human/hair/hair_short_buzzcut_c",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_black_01",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_hispanic_01",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/body_tattoo_10",
			-- Cartel Thug does not hide slot_body_torso (catalog hide_slots = []); see broker_rage.
			slot_body_torso = "content/items/characters/player/human/attachment_base/male_torso",
			-- Helmet colour variant, so this outfit differs from broker_stimm's.
			slot_gear_head = _human_item("gear_head", "broker_headgear_09_var_03"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "broker_lowerbody_progression_c_var_04"),
			slot_gear_upperbody = _human_item("gear_upperbody", "broker_upperbody_progression_c_var_04"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Rampage and Shred
					_trait_override(_trait_id("combatsword_p1", "increased_melee_damage_on_multiple_hits")),
					_trait_override(_trait_id("combatsword_p1", "chained_hits_increases_crit_chance")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_crit_chance")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Run 'n' Gun and Stripped Down
					_trait_override(_trait_id("needlepistol_p1", "allow_hipfire_while_sprinting")),
					_trait_override(_trait_id("needlepistol_p1", "increased_sprint_speed")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_super_armor_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
		},
		-- Games Lantern "Stim Melee" by merphistopheles, published 2026-03-27, GL patch "Skitarii Class":
		-- https://darktide.gameslantern.com/builds/a16639e7-7fd4-4e8b-921b-f1547e7aef25/stim-melee
		-- Catachan Mk VII "Devil's Claw" Sword (Rampage, Shred), Branx MkVI Needle Pistol (Run 'n' Gun,
		-- Stripped Down), perks and curios as published.
		-- Stimm Lab picks as published; any Stimm Lab talent grants the cartel syringe
		-- (broker_archetype.lua:72-90).
		-- No bot swaps. Float Like a Butterfly procs on on_successful_dodge or on_perfect_block
		-- (broker_buff_templates.lua:1054-1070, dodge.lua:210) and Jittery speeds dodge recovery at high
		-- stamina (:1803-1825); the bot dodges the swings it cannot block (timed_dodge.lua:151-198). The
		-- Sweet Spot adds weakspot damage (:1862-1868), which the bot's head-aimed swings and needle pistol
		-- shots land (weakspot_aim.lua:482-493, ranged_meta_data.lua:636-660).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: base_melee_damage_node_buff_medium_1, base_crit_chance_node_buff_low_1,
		-- base_toughness_node_buff_medium_1.
		talents = {
			-- Combat ability, blitz, aura, keystone
			broker_ability_punk_rage = 1,
			broker_blitz_tox_grenade = 1,
			broker_coherency_melee_damage = 1,
			broker_keystone_adrenaline_junkie = 1,
			-- Class talents
			broker_passive_first_target_damage = 1,
			broker_passive_ninja_grants_crit_chance = 1,
			broker_passive_stamina_grants_atk_speed = 1,
			broker_passive_replenish_toughness_on_ranged_toughness_damage = 1,
			broker_passive_dr_damage_tradeoff_on_stamina = 1,
			broker_passive_melee_cleave_on_melee_kill = 1,
			broker_passive_cleave_on_cleave = 1,
			broker_passive_melee_damage_carry_over = 1,
			broker_passive_stimm_cd_on_kill = 1,
			broker_passive_melee_crit_instakill = 1,
			broker_passive_damage_vs_elites_monsters = 1,
			broker_passive_stimm_increased_duration = 1,
			broker_passive_stun_immunity_on_toughness_broken = 1,
			broker_passive_crit_grants_damage = 1,
			broker_passive_restore_toughness_on_weakspot_kill = 1,
			broker_passive_improved_dodges_at_full_stamina = 1,
			broker_passive_increased_weakspot_damage = 1,
			-- Ability, blitz and keystone modifiers
			broker_keystone_adrenaline_junkie_sub_3 = 1,
			broker_keystone_adrenaline_junkie_sub_5 = 1,
			broker_keystone_adrenaline_junkie_sub_4 = 1,
			broker_ability_punk_rage_sub_2 = 1,
			broker_ability_punk_rage_sub_1 = 1,
			broker_ability_punk_rage_sub_4 = 1,
			-- Stat nodes
			base_melee_damage_node_buff_medium_1 = 1,
			base_crit_chance_node_buff_low_1 = 1,
			base_toughness_node_buff_medium_1 = 1,
			-- Stimm Lab
			broker_stimm_combat_1 = 1,
			broker_stimm_combat_4a = 1,
			broker_stimm_combat_2 = 1,
			broker_stimm_combat_3 = 1,
			broker_stimm_combat_5a = 1,
			broker_stimm_celerity_1 = 1,
			broker_stimm_celerity_2 = 1,
			broker_stimm_celerity_3 = 1,
			broker_stimm_celerity_4 = 1,
			broker_stimm_celerity_5a = 1,
		},
	}
	T.broker_vulture = {
		archetype = "broker",
		current_level = 30,
		gender = "female",
		selected_voice = "broker_female_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/dual_shivs_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/dual_stubpistols_p1_m1",
		},
		-- Body from the base-game bot_broker_fb profile. Gear is the Hive Scum Iron Riders set:
		-- Spiked Kettle Helm, Cartel Proud and Reinforced Combat Trews.
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/female_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_brown_02_blind_left",
			slot_body_face = "content/items/characters/player/human/faces/female_african_face_04",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/female_facial_hair_a",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/scar_face_22",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_04",
			slot_body_hair = "content/items/characters/player/human/hair/hair_short_c_02",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_gray_03",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_african_02",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			-- Cartel Proud does not hide slot_body_torso (catalog hide_slots = []), so the bot
			-- needs a real torso under the straps; empty_torso is a slot_gear_torso placeholder.
			slot_body_torso = "content/items/characters/player/human/attachment_base/female_torso",
			-- Helmet colour variant, so this outfit differs from broker_rage's.
			slot_gear_head = _human_item("gear_head", "broker_headgear_10_var_02"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "broker_lowerbody_progression_d_var_03"),
			slot_gear_upperbody = _human_item("gear_upperbody", "broker_upperbody_progression_d_var_03"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Uncanny Strike and Precognition
					_trait_override(_trait_id("dual_shivs_p1", "stacking_rending_on_weakspot")),
					_trait_override(_trait_id("dual_shivs_p1", "dodge_grants_finesse_damage")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_stamina")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Speedload and Run 'n' Gun
					_trait_override(_trait_id("dual_stubpistols_p1", "reload_speed_on_slide")),
					_trait_override(_trait_id("dual_stubpistols_p1", "allow_hipfire_while_sprinting")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_crit_chance")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
		},
		-- Games Lantern "Crackhead John Wick build" by Sanloms, published 2025-11-28, GL patch "Sister
		-- Novitiate Class":
		-- https://darktide.gameslantern.com/builds/a077be66-a1c9-4623-aa8c-3ce4af979bbd/crackhead-john-wick-build
		-- Improvised Mk I Shivs (Uncanny Strike, Precognition), Branx MkVIII Dual Stub Pistols
		-- (Speedload, Run 'n' Gun), perks and curios as published.
		-- Stimm Lab picks as published; any Stimm Lab talent grants the cartel syringe
		-- (broker_archetype.lua:72-90).
		-- No bot swaps. Float Like a Butterfly procs on on_successful_dodge or on_perfect_block
		-- (broker_buff_templates.lua:1054-1070, dodge.lua:210), Nimble adds dodge speed and linger
		-- (:1104-1111) and Jittery speeds dodge recovery at high stamina (:1803-1825); the bot dodges the
		-- swings it cannot block (timed_dodge.lua:151-198).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: base_melee_damage_node_buff_medium_1, base_toughness_node_buff_medium_1,
		-- base_crit_chance_node_buff_low_1.
		talents = {
			-- Combat ability, blitz, aura, keystone
			broker_ability_focus_improved = 1,
			broker_blitz_missile_launcher = 1,
			broker_aura_gunslinger_improved = 1,
			broker_keystone_vultures_mark_on_kill = 1,
			-- Class talents
			broker_passive_reduce_swap_time = 1,
			broker_passive_close_ranged_damage = 1,
			broker_passive_restore_toughness_on_close_ranged_kill = 1,
			broker_passive_reload_speed_on_close_kill = 1,
			broker_passive_stamina_grants_atk_speed = 1,
			broker_passive_damage_on_reload = 1,
			broker_passive_replenish_toughness_on_ranged_toughness_damage = 1,
			broker_passive_dr_damage_tradeoff_on_stamina = 1,
			broker_passive_melee_cleave_on_melee_kill = 1,
			broker_passive_stimm_cd_on_kill = 1,
			broker_passive_damage_vs_elites_monsters = 1,
			broker_passive_stimm_increased_duration = 1,
			broker_passive_stun_immunity_on_toughness_broken = 1,
			broker_passive_low_ammo_regen = 1,
			broker_passive_knockback_on_taking_melee_damage = 1,
			broker_passive_restore_toughness_on_weakspot_kill = 1,
			broker_passive_ninja_grants_crit_chance = 1,
			broker_passive_improved_dodges = 1,
			broker_passive_improved_dodges_at_full_stamina = 1,
			broker_passive_increased_weakspot_damage = 1,
			-- Ability, blitz and keystone modifiers
			broker_keystone_vultures_mark_dodge_on_ranged_crit = 1,
			broker_ability_focus_sub_3 = 1,
			broker_ability_focus_sub_2 = 1,
			-- Stat nodes
			base_melee_damage_node_buff_medium_1 = 1,
			base_toughness_node_buff_medium_1 = 1,
			base_crit_chance_node_buff_low_1 = 1,
			-- Stimm Lab
			broker_stimm_combat_1 = 1,
			broker_stimm_combat_2 = 1,
			broker_stimm_combat_3 = 1,
			broker_stimm_combat_4b = 1,
			broker_stimm_combat_5b = 1,
			broker_stimm_durability_1 = 1,
			broker_stimm_celerity_1 = 1,
		},
	}

	return T
end

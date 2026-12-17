-- Authored Skitarii bot templates (archetype `cryptic`): cryptic_discharge, cryptic_chordclaw,
-- cryptic_precision, cryptic_arc_grenade, cryptic_hack. bot_profile_templates.lua documents the
-- rules every template follows, passes in the item-id helpers and assembles
-- DEFAULT_PROFILE_TEMPLATES.
return function(h)
	local _trait_id = h.trait_id
	local _perk_id = h.perk_id
	local _servo_skull_item = h.servo_skull_item
	local _player_item = h.player_item
	local _human_item = h.human_item
	local _trait_override = h.trait_override
	local _perk_override = h.perk_override
	local _curio_entry = h.curio_entry
	local BLESSED_BULLET_GADGET_ID = h.BLESSED_BULLET_GADGET_ID
	local BLESSED_BULLET_DISPLAY_NAME = h.BLESSED_BULLET_DISPLAY_NAME
	local T = {}

	T.cryptic_discharge = {
		archetype = "cryptic",
		current_level = 30,
		gender = "male",
		selected_voice = "cryptic_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powermaul_p3_m1",
			slot_secondary = "content/items/weapons/player/ranged/arc_rifle_p1_m1",
		},
		-- Body from the base-game bot_cryptic_a profile. Gear is the Skitarius Ryza set: Vanguard Helm,
		-- Omicron Carapace and Undersuit, Voltaic Pack, VX-754 Alpha skull. The skull's nameplate reads
		-- profile.companion.name (world_marker_template_nameplate_companion.lua:155), and dialogue applies the
		-- voice_effects filter to cryptic voices (dialogue_extension.lua:185-186, 312-318).
		companion = { name = "Theta-3" },
		voice_effects = {
			vox_effect_01 = 35,
			vox_effect_02 = 60,
			vox_effect_03 = 20,
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/cryptic_base_arms/base_arms_01",
			slot_body_eye_color = "content/items/characters/player/lens_primary_colors/lens_primary_color_blue_01",
			slot_body_eye_color_secondary = "content/items/characters/player/lens_secondary_colors/lens_secondary_color_blue_01",
			slot_body_face = "content/items/characters/player/human/faces/empty_face",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_makeup = "content/items/characters/player/human/face_makeup/empty_face_makeup",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/empty_face_tattoo",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_empty",
			slot_body_legs = "content/items/characters/player/human/cryptic_base_legs/base_legs_01",
			slot_body_skin_color = "content/items/characters/player/metal_primary_colors/cryptic_metal_primary_color_steel_01",
			slot_body_skin_color_secondary = _player_item(
				"metal_secondary_colors",
				"cryptic_metal_secondary_color_brass_01"
			),
			slot_body_skin_discoloration = _player_item("metal_oxidation_level", "cryptic_metal_oxidation_level_01"),
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_companion_gear_full = _servo_skull_item("gear_full", "cryptic_servo_skull_scanning_var_02"),
			slot_gear_extra_cosmetic = _human_item("backpacks", "cryptic_backpack_b_var_01"),
			slot_gear_head = _human_item("gear_head", "cryptic_headgear_06_var_02"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "cryptic_lowerbody_c_var_02"),
			slot_gear_material_override_decal = _human_item(
				"gear_material_override_decal",
				"empty_material_override_decal"
			),
			slot_gear_upperbody = _human_item("gear_upperbody", "cryptic_upperbody_c_var_02"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("powermaul_p3", "enhanced_arc_jumps_angle")),
					_trait_override(_trait_id("powermaul_p3", "damage_vs_stagger")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("arc_rifle_p1", "enhanced_arc_jumps_angle")),
					_trait_override(_trait_id("arc_rifle_p1", "consecutive_hits_increases_close_damage")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
		},
		-- Games Lantern "META Voltaic Mauler" by Wolfnacht, modified 2026-09-30 (1.13):
		-- https://darktide.gameslantern.com/builds/a2118fdf-ca77-4118-b1da-50a382e9c59f/meta-voltaic-mauler
		-- Arc Maul (Enhanced Voltaic Arcs, Execution), Arc Rifle (Enhanced Voltaic Arcs, Dumdum), perks
		-- and curios as published; no bot swaps. Sureshot Cogitator Sync (weakspot damage,
		-- cryptic_buff_templates.lua:2231-2237), Reactor Coil Recharge (weakspot kills, :2007-2027) and
		-- Servo Core Recharge Engine (:2130-2143) fire on the head hits of the bot's head-aimed maul swings
		-- and arc rifle shots (weakspot_aim.lua:482-493, ranged_meta_data.lua:636-660); the arc rifle fires
		-- hit scans that resolve weakspots (arc_rifle_p1_m1.lua:311, :351; hit_scan.lua:218).
		talents = {
			-- Combat ability, blitz, aura, keystone
			cryptic_discharge = 1,
			cryptic_servo_skull_improved = 1,
			cryptic_aura_weapon_improved = 1,
			cryptic_overload_keystone = 1,
			-- Class talents
			cryptic_crits_grant_tdr = 1,
			cryptic_electrocution_toughness = 1,
			cryptic_stacking_tdr = 1,
			cryptic_damage_vs_electrocuted_scaling_on_charge = 1,
			cryptic_toughness_per_charge = 1,
			cryptic_hybrid_damage = 1,
			cryptic_melee_attacks_give_melee_attack_speed = 1,
			cryptic_auto_reload = 1,
			cryptic_electrocution_applies_brittleness = 1,
			cryptic_ammo_reserve = 1,
			cryptic_stacking_melee_damage = 1,
			cryptic_stun_dr_power = 1,
			cryptic_damage_on_ability = 1,
			cryptic_weakspot_kills_restore_toughness = 1,
			cryptic_tdr_based_on_charge = 1,
			cryptic_ranged_stacking_toughness = 1,
			cryptic_strength_on_charge_gain = 1,
			cryptic_ranged_kills_tdr = 1,
			cryptic_weakspot_kills_grant_power = 1,
			cryptic_weakspot_damage = 1,
			-- Ability, blitz and keystone modifiers
			cryptic_overload_keystone_permastack = 1,
			cryptic_discharge_attack_speed_increase = 1,
			cryptic_discharge_toughness = 1,
			cryptic_increased_passive_cooldown_regen = 1,
			cryptic_servo_skull_inject_ally = 1,
			cryptic_overload_keystone_abilities = 1,
		},
	}
	T.cryptic_chordclaw = {
		archetype = "cryptic",
		current_level = 30,
		gender = "male",
		selected_voice = "cryptic_c",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/transonic_sword_transonic_knife_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/phosphor_pistol_p1_m1",
		},
		-- Body from the base-game bot_cryptic_a profile with red lenses and iron/copper plating. Gear is the
		-- Skitarius Mars set: Alpha Primus Helm, Omega Carapace and Undersuit, Vanguard Pack Alpha, Dorian GH-9
		-- skull. The skull's nameplate reads profile.companion.name
		-- (world_marker_template_nameplate_companion.lua:155), and dialogue applies the
		-- voice_effects filter to cryptic voices (dialogue_extension.lua:185-186, 312-318).
		companion = { name = "Sigma-12" },
		voice_effects = {
			vox_effect_01 = 15,
			vox_effect_02 = 80,
			vox_effect_03 = 65,
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/cryptic_base_arms/base_arms_01",
			slot_body_eye_color = _player_item("lens_primary_colors", "lens_primary_color_red_01"),
			slot_body_eye_color_secondary = _player_item("lens_secondary_colors", "lens_secondary_color_red_01"),
			slot_body_face = "content/items/characters/player/human/faces/empty_face",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_makeup = "content/items/characters/player/human/face_makeup/empty_face_makeup",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/empty_face_tattoo",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_empty",
			slot_body_legs = "content/items/characters/player/human/cryptic_base_legs/base_legs_01",
			slot_body_skin_color = _player_item("metal_primary_colors", "cryptic_metal_primary_color_iron_01"),
			slot_body_skin_color_secondary = _player_item(
				"metal_secondary_colors",
				"cryptic_metal_secondary_color_copper_01"
			),
			slot_body_skin_discoloration = _player_item("metal_oxidation_level", "cryptic_metal_oxidation_level_02"),
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_companion_gear_full = _servo_skull_item("gear_full", "cryptic_servo_skull_scanning_var_03"),
			slot_gear_extra_cosmetic = _human_item("backpacks", "cryptic_backpack_f_var_01"),
			slot_gear_head = _human_item("gear_head", "cryptic_headgear_04_var_01"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "cryptic_lowerbody_d_var_01"),
			slot_gear_material_override_decal = _human_item(
				"gear_material_override_decal",
				"empty_material_override_decal"
			),
			slot_gear_upperbody = _human_item("gear_upperbody", "cryptic_upperbody_d_var_01"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("transonic_sword_transonic_knife_p1", "dodge_grants_crit_chance")),
					_trait_override(
						_trait_id("transonic_sword_transonic_knife_p1", "chained_hits_increases_crit_chance")
					),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("phosphor_pistol_p1", "cleave_on_crit")),
					_trait_override(_trait_id("phosphor_pistol_p1", "crit_chance_based_on_aim_time")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
		},
		-- Games Lantern "The Alpha Primus (v5)" by Reginald, modified 2026-09-29 (1.13):
		-- https://darktide.gameslantern.com/builds/a212115b-2592-4d29-917b-1e9354aeaef9/the-alpha-primus-v5
		-- Paired Transonic Blades (Riposte, Shred), Phosphor Blast Pistol (Man-Stopper, Surgical), perks and
		-- curios as published. Bot swap follows Wolfnacht's CHUDCLAW (modified 2026-10-18), the same skeleton
		-- without skull orders:
		-- https://darktide.gameslantern.com/builds/a211a234-8612-430d-b331-3c4cf03b0e8b/chudclaw
		--   Noospheric Command (manual skull attack orders) -> Surge-Extension
		-- Surgical adds 10% crit per 0.325 s aimed since aiming started or the last shot
		-- (base_weapon_trait_buff_templates.lua:2771-2813, weapon_traits_bespoke_phosphor_pistol_p1.lua:393-398).
		-- The bot aims past 4 m (ranged_meta_data.lua RANGED_ADS_POLICIES.phosphor_pistol), holds the aim between
		-- shots (bt_bot_shoot_action.lua:142-172) and refires once the 0.5 s chain allows
		-- (phosphor_pistol_p1_m1.lua:313-316), so each aimed follow-up shot carries one step.
		-- Riposte procs on on_successful_dodge with the blades wielded (base_weapon_trait_buff_templates.lua:
		-- 2468-2480, dodge.lua:210), which the bot's timed dodges produce (timed_dodge.lua:151-198).
		-- Sureshot Cogitator Sync (cryptic_buff_templates.lua:2231-2237), Reactor Coil Recharge (:2007-2027)
		-- and Servo Core Recharge Engine (:2130-2143) fire on the head hits of the bot's head-aimed swings and
		-- phosphor pistol hit scans (weakspot_aim.lua:482-493, ranged_meta_data.lua:636-660,
		-- phosphor_pistol_p1_m1.lua:193, :264; hit_scan.lua:218).
		talents = {
			-- Combat ability, blitz, aura, keystone
			cryptic_chordclaw = 1,
			cryptic_servo_skull_improved = 1,
			cryptic_aura_weapon_improved = 1,
			cryptic_redline = 1,
			-- Class talents
			cryptic_crits_grant_tdr = 1,
			cryptic_stamina_increases_damage = 1,
			cryptic_stacking_tdr = 1,
			cryptic_toughness_per_charge = 1,
			cryptic_crit_chance_based_on_charge = 1,
			cryptic_better_heavies = 1,
			cryptic_melee_attacks_give_melee_attack_speed = 1,
			cryptic_melee_crits_electrocute_first = 1,
			cryptic_coherency_toughness_on_ability = 1,
			cryptic_stacking_melee_damage = 1,
			cryptic_stun_dr_power = 1,
			cryptic_weakspot_kills_restore_toughness = 1,
			cryptic_tdr_based_on_charge = 1,
			cryptic_ally_coherency_defenses = 1,
			cryptic_strength_on_charge_gain = 1,
			cryptic_weakspot_damage = 1,
			cryptic_weakspot_kills_grant_power = 1,
			-- Ability, blitz and keystone modifiers
			cryptic_flamethrower = 1,
			cryptic_chordclaw_horizontal_swipe = 1,
			cryptic_redline_strength = 1,
			cryptic_redline_extra_max_stacks = 1,
			cryptic_crits_grant_power = 1,
			cryptic_increased_passive_cooldown_regen = 1,
			cryptic_servo_skull_inject_ally = 1,
			cryptic_chordclaw_consecutive_bonus = 1,
			cryptic_redline_toughness = 1,
		},
	}
	T.cryptic_precision = {
		archetype = "cryptic",
		current_level = 30,
		gender = "male",
		selected_voice = "cryptic_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powersword_p2_m2",
			slot_secondary = "content/items/weapons/player/ranged/plasmagun_p1_m1",
		},
		-- Body from the base-game bot_cryptic_a profile. Gear is the Skitarius Ryza set: Vanguard Helm,
		-- Omicron Carapace and Undersuit, Voltaic Pack, VX-754 Alpha skull. The skull's nameplate reads
		-- profile.companion.name (world_marker_template_nameplate_companion.lua:155), and dialogue applies the
		-- voice_effects filter to cryptic voices (dialogue_extension.lua:185-186, 312-318).
		companion = { name = "Kappa-7" },
		voice_effects = {
			vox_effect_01 = 35,
			vox_effect_02 = 60,
			vox_effect_03 = 20,
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/cryptic_base_arms/base_arms_01",
			slot_body_eye_color = "content/items/characters/player/lens_primary_colors/lens_primary_color_blue_01",
			slot_body_eye_color_secondary = "content/items/characters/player/lens_secondary_colors/lens_secondary_color_blue_01",
			slot_body_face = "content/items/characters/player/human/faces/empty_face",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_makeup = "content/items/characters/player/human/face_makeup/empty_face_makeup",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/empty_face_tattoo",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_empty",
			slot_body_legs = "content/items/characters/player/human/cryptic_base_legs/base_legs_01",
			slot_body_skin_color = "content/items/characters/player/metal_primary_colors/cryptic_metal_primary_color_steel_01",
			slot_body_skin_color_secondary = _player_item(
				"metal_secondary_colors",
				"cryptic_metal_secondary_color_brass_01"
			),
			slot_body_skin_discoloration = _player_item("metal_oxidation_level", "cryptic_metal_oxidation_level_01"),
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_companion_gear_full = _servo_skull_item("gear_full", "cryptic_servo_skull_scanning_var_02"),
			slot_gear_extra_cosmetic = _human_item("backpacks", "cryptic_backpack_b_var_01"),
			-- Helmet colour variant, so this outfit differs from cryptic_discharge's.
			slot_gear_head = _human_item("gear_head", "cryptic_headgear_06_var_03"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "cryptic_lowerbody_c_var_02"),
			slot_gear_material_override_decal = _human_item(
				"gear_material_override_decal",
				"empty_material_override_decal"
			),
			slot_gear_upperbody = _human_item("gear_upperbody", "cryptic_upperbody_c_var_02"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Cranial Grounding and Wrath
					_trait_override(
						_trait_id("powersword_p2", "chained_weakspot_hits_increase_finesse_and_reduce_overheat")
					),
					_trait_override(_trait_id("powersword_p2", "chained_hits_increases_cleave")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Blaze Away and Gets Hot!
					_trait_override(_trait_id("plasmagun_p1", "power_bonus_on_continuous_fire")),
					_trait_override(_trait_id("plasmagun_p1", "crit_chance_scaled_on_heat")),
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
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry("Gilded Mandible (Caged)", "content/items/gadgets/defensive_gadget_4", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
		},
		-- Games Lantern "The Sunfire Fusilier - Plasma Build" by Migstar117, published 2026-08-11, GL
		-- patch "Sister Novitiate Class":
		-- https://darktide.gameslantern.com/builds/a279dc19-7337-4250-bca9-7f8898ed7def/the-sunfire-fusilier-plasma-build
		-- Lawbringer Mk IIb Power Falchion (Cranial Grounding, Wrath), M35 Magnacore Mk II Plasma Gun
		-- (Blaze Away, Gets Hot!), perks and curios as published.
		-- No bot swaps. Servo Core Recharge Engine procs on weakspot kills (cryptic_buff_templates.lua:2130-2143),
		-- which the bot's head-aimed swings and plasma shots land (weakspot_aim.lua:482-493,
		-- ranged_meta_data.lua:636-660).
		talents = {
			-- Combat ability, blitz, aura, keystone
			cryptic_precision_stance = 1,
			cryptic_grenade_ability_force_field = 1,
			cryptic_aura_weapon_improved = 1,
			cryptic_dissector = 1,
			-- Class talents
			cryptic_crits_grant_tdr = 1,
			cryptic_dr_on_toughness_break = 1,
			cryptic_stamina_increases_damage = 1,
			cryptic_stacking_tdr = 1,
			cryptic_elite_kills_damage = 1,
			cryptic_toughness_per_charge = 1,
			cryptic_crit_chance_based_on_charge = 1,
			cryptic_melee_attacks_give_melee_attack_speed = 1,
			cryptic_auto_reload = 1,
			cryptic_ranged_vs_bfg = 1,
			cryptic_ammo_reserve = 1,
			cryptic_passive_ammo_replenishment = 1,
			cryptic_stacking_melee_damage = 1,
			cryptic_stun_dr_power = 1,
			cryptic_damage_on_ability = 1,
			cryptic_weakspot_kills_restore_toughness = 1,
			cryptic_ranged_kills_tdr = 1,
			cryptic_weakspot_damage = 1,
			cryptic_weakspot_kills_grant_power = 1,
			-- Ability, blitz and keystone modifiers
			cryptic_precision_stance_toughness_suppression = 1,
			cryptic_dissector_crit_attack_speed = 1,
			cryptic_dissector_max_stacks = 1,
			cryptic_dissector_ability_stacks = 1,
			cryptic_force_field_duration_increase = 1,
			cryptic_precision_stance_crit_cleave = 1,
			cryptic_precision_stance_damage_on_elite_kill = 1,
		},
	}
	T.cryptic_arc_grenade = {
		archetype = "cryptic",
		current_level = 30,
		gender = "male",
		selected_voice = "cryptic_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powermaul_p3_m1",
			slot_secondary = "content/items/weapons/player/ranged/galvanic_rifle_p1_m1",
		},
		-- Body from the base-game bot_cryptic_a profile with red lenses. Gear mixes the two sets above
		-- (Alpha Primus Helm, Omicron Carapace and Undersuit, Voltaic Pack, VX-754 Alpha skull), so the
		-- outfit differs from the other Skitarius templates.
		companion = { name = "Iota-5" },
		voice_effects = {
			vox_effect_01 = 50,
			vox_effect_02 = 40,
			vox_effect_03 = 35,
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/cryptic_base_arms/base_arms_01",
			slot_body_eye_color = _player_item("lens_primary_colors", "lens_primary_color_red_01"),
			slot_body_eye_color_secondary = _player_item("lens_secondary_colors", "lens_secondary_color_red_01"),
			slot_body_face = "content/items/characters/player/human/faces/empty_face",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_makeup = "content/items/characters/player/human/face_makeup/empty_face_makeup",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/empty_face_tattoo",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_empty",
			slot_body_legs = "content/items/characters/player/human/cryptic_base_legs/base_legs_01",
			slot_body_skin_color = "content/items/characters/player/metal_primary_colors/cryptic_metal_primary_color_steel_01",
			slot_body_skin_color_secondary = _player_item(
				"metal_secondary_colors",
				"cryptic_metal_secondary_color_brass_01"
			),
			slot_body_skin_discoloration = _player_item("metal_oxidation_level", "cryptic_metal_oxidation_level_01"),
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_companion_gear_full = _servo_skull_item("gear_full", "cryptic_servo_skull_scanning_var_02"),
			slot_gear_extra_cosmetic = _human_item("backpacks", "cryptic_backpack_b_var_01"),
			slot_gear_head = _human_item("gear_head", "cryptic_headgear_04_var_01"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "cryptic_lowerbody_c_var_02"),
			slot_gear_material_override_decal = _human_item(
				"gear_material_override_decal",
				"empty_material_override_decal"
			),
			slot_gear_upperbody = _human_item("gear_upperbody", "cryptic_upperbody_c_var_02"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- All or Nothing and Enhanced Voltaic Arcs
					_trait_override(_trait_id("powermaul_p3", "power_bonus_scaled_on_stamina")),
					_trait_override(_trait_id("powermaul_p3", "enhanced_arc_jumps_angle")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Trickshooter and Opening Salvo
					_trait_override(_trait_id("galvanic_rifle_p1", "power_bonus_on_chained_weakspot_hits")),
					_trait_override(_trait_id("galvanic_rifle_p1", "power_bonus_on_first_shot")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
		},
		-- Games Lantern "Arc Maul" by ZDO, published 2026-08-06 (1.12.3):
		-- https://darktide.gameslantern.com/builds/a270bd22-09ab-4f09-a794-dc43fd8b4ca3/arc-maul
		-- Branx Mk III Arc Maul (All or Nothing, Enhanced Voltaic Arcs), Branx Mk CV Galvanic Rifle
		-- (Trickshooter, Opening Salvo), perks and curios as published.
		-- No bot swaps. Evasive Servo Recovery procs on on_successful_dodge (cryptic_buff_templates.lua:2422-2431,
		-- dodge.lua:210), which the bot's timed dodges produce (timed_dodge.lua:151-198). The weakspot talents
		-- fire on the head hits of the bot's head-aimed swings and Galvanic Rifle shots (weakspot_aim.lua:482-493,
		-- ranged_meta_data.lua:636-660).
		talents = {
			-- Combat ability, blitz, aura, keystone
			cryptic_discharge = 1,
			cryptic_grenade_ability_arc_grenade = 1,
			cryptic_aura_weapon_improved = 1,
			cryptic_dissector = 1,
			-- Class talents
			cryptic_crits_grant_tdr = 1,
			cryptic_dr_on_toughness_break = 1,
			cryptic_successful_dodge_stamina = 1,
			cryptic_stamina_increases_damage = 1,
			cryptic_electrocution_toughness = 1,
			cryptic_weakspot_damage = 1,
			cryptic_stacking_tdr = 1,
			cryptic_damage_vs_electrocuted_scaling_on_charge = 1,
			cryptic_toughness_per_charge = 1,
			cryptic_crit_chance_based_on_charge = 1,
			cryptic_afflicted_increased_damage = 1,
			cryptic_elite_kills_toughness = 1,
			cryptic_melee_attacks_give_melee_attack_speed = 1,
			cryptic_auto_reload = 1,
			cryptic_electrocution_applies_brittleness = 1,
			cryptic_ammo_reserve = 1,
			cryptic_stacking_melee_damage = 1,
			cryptic_stun_dr_power = 1,
			cryptic_damage_on_ability = 1,
			cryptic_weakspot_kills_restore_toughness = 1,
			-- Ability, blitz and keystone modifiers
			cryptic_discharge_toughness = 1,
			cryptic_dissector_crit_attack_speed = 1,
			cryptic_crits_grant_power = 1,
			cryptic_weakspot_kills_grant_power = 1,
			cryptic_dissector_ability_stacks = 1,
			cryptic_dissector_power = 1,
		},
	}
	T.cryptic_hack = {
		archetype = "cryptic",
		current_level = 30,
		gender = "male",
		selected_voice = "cryptic_d",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/combatsword_p1_m3",
			slot_secondary = "content/items/weapons/player/ranged/phosphor_pistol_p1_m1",
		},
		-- Body from the base-game bot_cryptic_a profile with iron/copper plating. Gear mixes the two sets
		-- above (Vanguard Helm, Omega Carapace and Undersuit, Vanguard Pack Alpha, Dorian GH-9 skull), so
		-- the outfit differs from the other Skitarius templates.
		companion = { name = "Mu-19" },
		voice_effects = {
			vox_effect_01 = 25,
			vox_effect_02 = 70,
			vox_effect_03 = 45,
		},
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/cryptic_base_arms/base_arms_01",
			slot_body_eye_color = "content/items/characters/player/lens_primary_colors/lens_primary_color_blue_01",
			slot_body_eye_color_secondary = "content/items/characters/player/lens_secondary_colors/lens_secondary_color_blue_01",
			slot_body_face = "content/items/characters/player/human/faces/empty_face",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/empty_face_hair",
			slot_body_face_makeup = "content/items/characters/player/human/face_makeup/empty_face_makeup",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/empty_face_scar",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/empty_face_tattoo",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_empty",
			slot_body_legs = "content/items/characters/player/human/cryptic_base_legs/base_legs_01",
			slot_body_skin_color = _player_item("metal_primary_colors", "cryptic_metal_primary_color_iron_01"),
			slot_body_skin_color_secondary = _player_item(
				"metal_secondary_colors",
				"cryptic_metal_secondary_color_copper_01"
			),
			slot_body_skin_discoloration = _player_item("metal_oxidation_level", "cryptic_metal_oxidation_level_02"),
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/gear_torso/empty_torso",
			slot_companion_gear_full = _servo_skull_item("gear_full", "cryptic_servo_skull_scanning_var_03"),
			slot_gear_extra_cosmetic = _human_item("backpacks", "cryptic_backpack_f_var_01"),
			slot_gear_head = _human_item("gear_head", "cryptic_headgear_06_var_02"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "cryptic_lowerbody_d_var_01"),
			slot_gear_material_override_decal = _human_item(
				"gear_material_override_decal",
				"empty_material_override_decal"
			),
			slot_gear_upperbody = _human_item("gear_upperbody", "cryptic_upperbody_d_var_01"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Shred and Skullcrusher
					_trait_override(_trait_id("combatsword_p1", "chained_hits_increases_crit_chance")),
					_trait_override(_trait_id("combatsword_p1", "staggered_targets_receive_increased_damage_debuff")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Man-Stopper and Surgical
					_trait_override(_trait_id("phosphor_pistol_p1", "cleave_on_crit")),
					_trait_override(_trait_id("phosphor_pistol_p1", "crit_chance_based_on_aim_time")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
		},
		-- Games Lantern "Dual Claw Skitarius" by Effigy, published 2026-06-20, updated 2026-11 (1.13.4):
		-- https://darktide.gameslantern.com/builds/a211edca-e2f1-4c0a-b22b-aad6bc6862f4/dual-claw-skitarius
		-- Catachan Mk VII "Devil's Claw" Sword (Shred, Skullcrusher), Branx Mk XI Phosphor Blast Pistol
		-- (Man-Stopper, Surgical), perks and curios as published. The build takes no blitz node, so the
		-- bot keeps the base servo-skull talent, the only one whose skull hacks decoding devices
		-- (cryptic_talents.lua:568-626 special rule cryptic_servo_skull_hack; servo_skull_hack.lua).
		-- hadrons-blessing flags the missing blitz node as BOT:ABILITY_MISSING.
		-- No bot swaps. Evasive Servo Recovery procs on on_successful_dodge (cryptic_buff_templates.lua:2422-2431,
		-- dodge.lua:210), which the bot's timed dodges produce (timed_dodge.lua:151-198). Sureshot Cogitator
		-- Sync (:2231-2237) and Reactor Coil Recharge (:2007-2027) fire on the head hits of the bot's
		-- head-aimed swings and phosphor pistol hit scans
		-- (weakspot_aim.lua:482-493, ranged_meta_data.lua:636-660, phosphor_pistol_p1_m1.lua:193, :264;
		-- hit_scan.lua:218).
		talents = {
			-- Combat ability, blitz, aura, keystone
			cryptic_chordclaw = 1,
			cryptic_aura_weapon_improved = 1,
			cryptic_redline = 1,
			-- Class talents
			cryptic_crits_grant_tdr = 1,
			cryptic_successful_dodge_stamina = 1,
			cryptic_stamina_increases_damage = 1,
			cryptic_weakspot_damage = 1,
			cryptic_weakspot_kills_grant_power = 1,
			cryptic_pushing_grants_cleave = 1,
			cryptic_stacking_tdr = 1,
			cryptic_toughness_per_charge = 1,
			cryptic_crit_chance_based_on_charge = 1,
			cryptic_better_heavies = 1,
			cryptic_melee_attacks_give_melee_attack_speed = 1,
			cryptic_melee_crits_electrocute_first = 1,
			cryptic_coherency_toughness_on_ability = 1,
			cryptic_stacking_melee_damage = 1,
			cryptic_stun_dr_power = 1,
			cryptic_damage_on_ability = 1,
			cryptic_cleave_and_impact = 1,
			cryptic_tdr_based_on_charge = 1,
			cryptic_ally_coherency_defenses = 1,
			cryptic_strength_on_charge_gain = 1,
			-- Ability, blitz and keystone modifiers
			cryptic_chordclaw_horizontal_swipe = 1,
			cryptic_redline_strength = 1,
			cryptic_redline_rending = 1,
			cryptic_redline_extra_max_stacks = 1,
			cryptic_crits_grant_power = 1,
			cryptic_increased_passive_cooldown_regen = 1,
			cryptic_chordclaw_capacitance_restoration = 1,
		},
	}

	return T
end

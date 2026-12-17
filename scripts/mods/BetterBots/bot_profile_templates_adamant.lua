-- Authored Arbites bot templates (archetype `adamant`): adamant_charge, adamant_stance,
-- adamant_nuncio, adamant_grenade. bot_profile_templates.lua documents the rules every template
-- follows, passes in the item-id helpers and assembles DEFAULT_PROFILE_TEMPLATES.
return function(h)
	local _trait_id = h.trait_id
	local _perk_id = h.perk_id
	local _dog_item = h.dog_item
	local _trait_override = h.trait_override
	local _perk_override = h.perk_override
	local _curio_entry = h.curio_entry
	local BLESSED_BULLET_GADGET_ID = h.BLESSED_BULLET_GADGET_ID
	local BLESSED_BULLET_DISPLAY_NAME = h.BLESSED_BULLET_DISPLAY_NAME
	local T = {}

	T.adamant_charge = {
		archetype = "adamant",
		current_level = 30,
		gender = "male",
		selected_voice = "adamant_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powermaul_p2_m1",
			slot_secondary = "content/items/weapons/player/ranged/shotgun_p4_m1",
		},
		-- Body from the base-game bot_adamant_ma profile, gear from crimes_adamant.lua. Lone Wolf
		-- keeps the dog from spawning (companion_spawner_extension.lua:326); the companion name
		-- and dog cosmetics stay so every adamant template resolves the same companion slots.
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
					_trait_override(_trait_id("powermaul_p2", "damage_bonus_vs_electrocuded")),
					_trait_override(_trait_id("powermaul_p2", "power_bonus_on_same_enemy_attacks")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("shotgun_p4", "increase_power_on_close_kill")),
					_trait_override(_trait_id("shotgun_p4", "crit_chance_on_hitting_multiple_with_one_shot")),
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
		-- Games Lantern "Arby's OP Melee Meta Havoc-40" by B-To-The-Ryan, live patch 1.13, 153 likes:
		-- https://darktide.gameslantern.com/builds/9f6108ec-d547-448f-b847-38fc0e21ccce/arbys-op-melee-meta-havoc-40
		-- Arbites Shock Maul (High Voltage, Relentless Strikes), Exterminator Mk III (Deathspitter,
		-- Scattershot), talents, perks and curios as published; no bot swaps. Soulguilt Scan and
		-- Concussive proc on weakspot hits (adamant_buff_templates.lua:3565-3575, :1974-1989), which the
		-- bot's head-aimed maul swings land (weakspot_aim.lua:482-493). Arbites Revelatum procs on
		-- on_successful_dodge (:3547-3564, dodge.lua:210) and Street Smarts adds linger and an extra dodge
		-- (:3158-3165); the bot dodges the swings it cannot block (timed_dodge.lua:151-198).
		talents = {
			-- Combat ability, blitz, aura, keystones
			adamant_charge = 1,
			adamant_shock_mine = 1,
			adamant_damage_vs_staggered_aura = 1,
			adamant_forceful = 1,
			adamant_disable_companion = 1,
			-- Class talents
			adamant_multiple_hits_attack_speed = 1,
			adamant_close_kills_restore_toughness = 1,
			adamant_staggers_replenish_toughness = 1,
			adamant_stamina_spent_replenish_toughness = 1,
			adamant_armor = 1,
			adamant_hitting_multiple_gives_tdr = 1,
			adamant_staggers_reduce_damage_taken = 1,
			adamant_plasteel_plates = 1,
			adamant_cleave_after_push = 1,
			adamant_stacking_damage = 1,
			adamant_dodge_grants_damage = 1,
			adamant_crit_chance_on_kill = 1,
			adamant_stacking_weakspot_strength = 1,
			adamant_dodge_improvement = 1,
			adamant_monster_hunter = 1,
			adamant_first_melee_hit_increased_damage = 1,
			adamant_melee_weakspot_hits_count_as_stagger = 1,
			adamant_staggering_enemies_take_more_damage = 1,
			-- Ability and keystone modifiers
			adamant_charge_toughness = 1,
			adamant_charge_cooldown_reduction = 1,
			adamant_forceful_toughness_regen_per_stack = 1,
			adamant_forceful_offensive = 1,
			adamant_forceful_ability_damage = 1,
			-- Stat nodes (names verified against adamant_tree.lua)
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_impact_node_buff_medium_1 = 1,
		},
	}
	T.adamant_stance = {
		archetype = "adamant",
		current_level = 30,
		gender = "male",
		selected_voice = "adamant_male_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powermaul_p2_m1",
			slot_secondary = "content/items/weapons/player/ranged/shotgun_p4_m1",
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
					_trait_override(_trait_id("powermaul_p2", "damage_vs_stagger")),
					_trait_override(_trait_id("powermaul_p2", "damage_bonus_vs_electrocuded")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("shotgun_p4", "increase_power_on_close_kill")),
					_trait_override(_trait_id("shotgun_p4", "damage_vs_stagger")),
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
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
		},
		-- Games Lantern "BUSTED - Havoc 40" by charname, live patch 1.13, 78 likes:
		-- https://darktide.gameslantern.com/builds/9f510b13-dfcc-4e7e-9850-7b868f140477/busted-havoc-40
		-- Arbites Shock Maul (Execution, High Voltage), Exterminator Mk III (Deathspitter, Execution),
		-- talents, perks and curios as published; no bot swaps. Soulguilt Scan and Concussive proc on
		-- weakspot hits (adamant_buff_templates.lua:3565-3575, :1974-1989), which the bot's head-aimed maul
		-- swings land (weakspot_aim.lua:482-493). Arbites Revelatum procs on on_successful_dodge
		-- (:3547-3564, dodge.lua:210) and Street Smarts adds linger and an extra dodge (:3158-3165); the bot
		-- dodges the swings it cannot block (timed_dodge.lua:151-198).
		talents = {
			-- Combat ability, blitz, aura, keystones
			adamant_stance = 1,
			adamant_whistle = 1,
			adamant_companion_coherency = 1,
			adamant_execution_order = 1,
			adamant_companion_focus_ranged = 1,
			-- Class talents
			adamant_close_kills_restore_toughness = 1,
			adamant_staggers_replenish_toughness = 1,
			adamant_dog_attacks_electrocute = 1,
			adamant_stamina_spent_replenish_toughness = 1,
			adamant_limit_dmg_taken_from_hits = 1,
			adamant_armor = 1,
			adamant_damage_reduction_after_elite_kill = 1,
			adamant_staggers_reduce_damage_taken = 1,
			adamant_plasteel_plates = 1,
			adamant_dodge_grants_damage = 1,
			adamant_crit_chance_on_kill = 1,
			adamant_stacking_weakspot_strength = 1,
			adamant_elite_special_kills_offensive_boost = 1,
			adamant_heavy_attacks_increase_damage = 1,
			adamant_dodge_improvement = 1,
			adamant_monster_hunter = 1,
			adamant_first_melee_hit_increased_damage = 1,
			adamant_stacking_damage = 1,
			adamant_melee_weakspot_hits_count_as_stagger = 1,
			adamant_pinning_dog_kills_buff_allies = 1,
			-- Ability and keystone modifiers
			adamant_stance_elite_kills_stack_damage = 1,
			adamant_execution_order_cdr = 1,
			adamant_execution_order_permastack = 1,
			-- Stat nodes (names verified against adamant_tree.lua)
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_cleave_node_buff_medium_1 = 1,
		},
	}
	T.adamant_nuncio = {
		archetype = "adamant",
		current_level = 30,
		gender = "male",
		selected_voice = "adamant_male_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powermaul_shield_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/shotpistol_shield_p1_m1",
		},
		-- Body from the base-game bot_adamant_mb profile, gear from crimes_adamant.lua.
		companion = { name = "Mandate" },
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
					-- High Voltage and Confident Strike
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
					-- Full Bore and Fire Frenzy
					_trait_override(_trait_id("shotpistol_shield_p1", "power_bonus_on_hitting_single_enemy_with_all")),
					_trait_override(_trait_id("shotpistol_shield_p1", "increase_close_damage_on_close_kill")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
				},
			},
		},
		curios = {
			_curio_entry("Gilded Inquisitorial Rosette (Reliquary)", "content/items/gadgets/defensive_gadget_10", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
			}),
			_curio_entry("Scrap of Scripture (Reliquary)", "content/items/gadgets/defensive_gadget_8", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
			}),
			_curio_entry("Gilded Inquisitorial Rosette (Reliquary)", "content/items/gadgets/defensive_gadget_10", {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
			}),
		},
		-- Games Lantern "[EXECUTION ORDER] Nuncio-Aquila Arbites" by fatherlyfigure, published
		-- 2025-06-21, GL patch "Skitarii Class":
		-- https://darktide.gameslantern.com/builds/9f35c673-7c83-4bd1-9d77-a25d7b19984d/execution-order-nuncio-aquila-arbites
		-- Branx Mk VI Shock Maul and Suppression Shield (High Voltage, Confident Strike), Judgement Mk IV
		-- Subductor Shotpistol and Riot Shield (Full Bore, Fire Frenzy), perks and curios as published.
		-- Arbites Revelatum procs on on_successful_dodge (adamant_buff_templates.lua:3547-3564, dodge.lua:210),
		-- which the bot's timed dodges produce (timed_dodge.lua:151-198); Concussive procs on melee weakspot
		-- hits (:1974-1989), which its head-aimed swings land (weakspot_aim.lua:482-493).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: base_cleave_node_buff_medium_1, base_toughness_damage_reduction_node_buff_medium_1.
		talents = {
			-- Combat ability, blitz, aura, keystone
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
			-- Ability, blitz and keystone modifiers
			adamant_drone_buff_talent = 1,
			adamant_drone_debuff_talent = 1,
			adamant_execution_order_cdr = 1,
			adamant_execution_order_rending = 1,
			adamant_execution_order_permastack = 1,
			-- Stat nodes
			base_cleave_node_buff_medium_1 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}
	T.adamant_grenade = {
		archetype = "adamant",
		current_level = 30,
		gender = "male",
		selected_voice = "adamant_male_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powermaul_2h_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/boltpistol_p1_m1",
		},
		-- Body from the base-game bot_adamant_ma profile, gear from crimes_adamant.lua. Lone Wolf
		-- keeps the dog from spawning (companion_spawner_extension.lua:326); the companion name
		-- and dog cosmetics stay so every adamant template resolves the same companion slots.
		companion = { name = "Edict" },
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
					-- Skullcrusher and Slaughterer
					_trait_override(_trait_id("powermaul_2h_p1", "staggered_targets_receive_increased_damage_debuff")),
					_trait_override(_trait_id("powermaul_2h_p1", "increase_power_on_kill")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Puncture and Surgical
					_trait_override(_trait_id("boltpistol_p1", "bleed_on_ranged_hit")),
					_trait_override(_trait_id("boltpistol_p1", "crit_chance_based_on_aim_time")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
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
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
		},
		-- Games Lantern "H40 - Crusher BTL + Forceful" by Arthiio0, published 2025-06-20 and updated
		-- since, GL patch "Depths of the Damned":
		-- https://darktide.gameslantern.com/builds/9f3381c6-8cc1-4cdf-a124-65eb0b9fd71e/h40-crusher-btl-forceful
		-- Indignatus Mk IVe Crusher (Skullcrusher, Slaughterer), Godwyn-Branx Mk IV Bolt Pistol
		-- (Puncture, Surgical), perks and curios as published.
		-- No bot swaps. Arbites Revelatum procs on on_successful_dodge (adamant_buff_templates.lua:3547-3564,
		-- dodge.lua:210), which the bot's timed dodges produce (timed_dodge.lua:151-198); Concussive and
		-- Soulguilt Scan proc on weakspot hits (:1974-1989, :3565-3575), which its head-aimed swings and bolt
		-- pistol shots land (weakspot_aim.lua:482-493, ranged_meta_data.lua:636-660).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: base_impact_node_buff_medium_1, base_toughness_damage_reduction_node_buff_medium_1.
		talents = {
			-- Combat ability, blitz, aura, keystone
			adamant_charge = 1,
			adamant_grenade_improved = 1,
			adamant_damage_vs_staggered_aura = 1,
			adamant_forceful = 1,
			adamant_disable_companion = 1,
			-- Class talents
			adamant_multiple_hits_attack_speed = 1,
			adamant_close_kills_restore_toughness = 1,
			adamant_staggers_replenish_toughness = 1,
			adamant_stamina_spent_replenish_toughness = 1,
			adamant_armor = 1,
			adamant_hitting_multiple_gives_tdr = 1,
			adamant_staggers_reduce_damage_taken = 1,
			adamant_plasteel_plates = 1,
			adamant_dodge_grants_damage = 1,
			adamant_cleave_after_push = 1,
			adamant_heavy_attacks_increase_damage = 1,
			adamant_melee_attacks_on_staggered_rend = 1,
			adamant_crit_chance_on_kill = 1,
			adamant_first_melee_hit_increased_damage = 1,
			adamant_stacking_damage = 1,
			adamant_melee_weakspot_hits_count_as_stagger = 1,
			adamant_staggering_enemies_take_more_damage = 1,
			adamant_stacking_weakspot_strength = 1,
			-- Ability, blitz and keystone modifiers
			adamant_forceful_toughness_regen_per_stack = 1,
			adamant_forceful_stun_immune_and_block_all = 1,
			adamant_forceful_offensive = 1,
			adamant_forceful_ability_damage = 1,
			adamant_charge_toughness = 1,
			-- Stat nodes
			base_impact_node_buff_medium_1 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}

	return T
end

-- Authored Sisters Novitiate bot templates (archetype `dauntless`): dauntless_banner,
-- dauntless_prayer, dauntless_syringe, dauntless_whip, dauntless_drone. bot_profile_templates.lua
-- documents the rules every template follows, passes in the item-id helpers and assembles
-- DEFAULT_PROFILE_TEMPLATES.
return function(h)
	local _trait_id = h.trait_id
	local _perk_id = h.perk_id
	local _player_item = h.player_item
	local _human_item = h.human_item
	local _trait_override = h.trait_override
	local _perk_override = h.perk_override
	local _curio_entry = h.curio_entry
	local BLESSED_BULLET_GADGET_ID = h.BLESSED_BULLET_GADGET_ID
	local BLESSED_BULLET_DISPLAY_NAME = h.BLESSED_BULLET_DISPLAY_NAME
	local T = {}

	-- Sisters Novitiate (archetype `dauntless`). Each ability is an ability_choice node with a
	-- combat and a blitz choice (dauntless_tree.lua); `talent_slots` names the slot of each pick
	-- (bot_profiles.lua _node_choice; profile_template_check.lua requires an entry per pick).
	-- Both slots spend one faith pool (docs/classes/sisters.md). Body slots are the base-game
	-- bot_dauntless_a ones (ingame_bot_profiles.lua:1400-1411); face and hair from
	-- character_creator_presets_dauntless.lua; gear is the default Sister set.
	T.dauntless_banner = {
		archetype = "dauntless",
		current_level = 30,
		gender = "female",
		selected_voice = "dauntless_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/maul_2h_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/meltagun_p1_m1",
		},
		cosmetic_overrides = {
			slot_body_arms = _human_item("attachment_base", "female_arms"),
			slot_body_eye_color = _player_item("eye_colors", "eye_color_blue_01"),
			slot_body_face = _human_item("faces", "female_dauntless_face_01"),
			slot_body_face_hair = _human_item("face_hair", "empty_face_hair"),
			slot_body_face_scar = _human_item("face_scars", "empty_face_scar"),
			slot_body_face_tattoo = _human_item("face_tattoo", "face_tattoo_dauntless_01"),
			slot_body_hair = _human_item("hair", "hair_dauntless_01"),
			slot_body_hair_color = _player_item("hair_colors", "hair_color_black_01"),
			slot_body_hair_color_secondary = _player_item("hair_secondary_colors", "hair_secondary_color_blonde_02"),
			slot_body_legs = _human_item("gear_legs", "empty_legs"),
			slot_body_skin_color = _player_item("skin_colors", "skin_color_african_01"),
			slot_body_tattoo = _human_item("body_tattoo", "empty_body_tattoo"),
			slot_body_torso = _human_item("gear_torso", "empty_torso"),
			slot_gear_head = _human_item("gear_head", "dauntless_headgear_01"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "dauntless_lowerbody_a"),
			slot_gear_upperbody = _human_item("gear_upperbody", "dauntless_upperbody_a"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("maul_2h_p1", "melee_armor_rending_from_dot_burning")),
					_trait_override(_trait_id("maul_2h_p1", "damage_vs_stagger")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("meltagun_p1", "power_bonus_on_chained_hits_on_single_target")),
					_trait_override(_trait_id("meltagun_p1", "count_as_dodge_vs_ranged_on_weakspot")),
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
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
		},
		talent_slots = {
			dauntless_ability_banner = "slot_combat_ability",
			dauntless_ability_holy_grenade = "slot_grenade_ability",
		},
		-- Games Lantern "SISTER FLAMEBEARER" by Wolfnacht, published 2026-11-30 (1.14):
		-- https://darktide.gameslantern.com/builds/a35a28c7-105f-474b-b006-6348fae3e053/sister-flamebearer
		-- Mace of the Righteous (Burning Persecution, Execution), Meltagun (Overwhelming Fire, Ghost),
		-- perks and curios as published; no bot swaps. Unburdened procs on on_successful_dodge
		-- (dauntless_buff_templates.lua:5759-5773, dodge.lua:210), which the bot's timed dodges produce
		-- (timed_dodge.lua:151-198). Punishing Shot procs on weakspot kills of any attack (:5221-5239), which
		-- the bot's head-aimed mace swings land (weakspot_aim.lua:482-493).
		-- Holy grenades (35 faith) and the banner (100) share the pool; nothing reserves faith yet.
		talents = {
			-- Combat ability (banner), blitz (holy grenade), keystone
			dauntless_ability_banner = 1,
			dauntless_ability_holy_grenade = 1,
			dauntless_keystone_radiance = 1,
			-- Class talents
			dauntless_passive_toughness_on_hit = 1,
			dauntless_passive_toughness_share = 1,
			dauntless_passive_sanctification_melee_hits = 1,
			dauntless_passive_spent_stamina_replenish_toughness = 1,
			dauntless_passive_toughness_boost = 1,
			dauntless_passive_weakspot_toughness = 1,
			dauntless_passive_aoe_push_and_attack_speed_on_resource_consumption = 1,
			dauntless_passive_melee_kills_increase_ability_resource_restored = 1,
			dauntless_passive_melee_hits_give_impact = 1,
			dauntless_passive_attack_speed_based_on_faith = 1,
			dauntless_passive_heavy_attacks_increases_heavy_attacks_damage = 1,
			dauntless_passive_windup_is_uninterruptible = 1,
			dauntless_passive_dodge_toughness = 1,
			dauntless_passive_melee_faith_scaling = 1,
			dauntless_passive_damage_vs_close_targets = 1,
			dauntless_passive_stun_immunity = 1,
			dauntless_passive_melee_hits_dmg = 1,
			dauntless_passive_block_unblockables_with_ability_resource = 1,
			dauntless_passive_wound_bonus = 1,
			dauntless_passive_sanctification_defense = 1,
			dauntless_passive_sanctification_toughness_damage_taken = 1,
			-- Ability and keystone modifiers
			dauntless_ability_holy_grenade_smoke = 1,
			dauntless_ability_banner_vs_monsters = 1,
			dauntless_keystone_radiance_damage_vs_burn_holy = 1,
			dauntless_keystone_radiance_linger = 1,
			dauntless_keystone_radiance_stamina_toughness_on_kill = 1,
			dauntless_keystone_radiance_burn = 1,
		},
	}
	T.dauntless_prayer = {
		archetype = "dauntless",
		current_level = 30,
		gender = "female",
		selected_voice = "dauntless_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/combataxe_p2_m3",
			slot_secondary = "content/items/weapons/player/ranged/crossbow_p1_m1",
		},
		cosmetic_overrides = {
			slot_body_arms = _human_item("attachment_base", "female_arms"),
			slot_body_eye_color = _player_item("eye_colors", "eye_color_brown_01"),
			slot_body_face = _human_item("faces", "female_dauntless_face_02"),
			slot_body_face_hair = _human_item("face_hair", "empty_face_hair"),
			slot_body_face_scar = _human_item("face_scars", "empty_face_scar"),
			slot_body_face_tattoo = _human_item("face_tattoo", "face_tattoo_dauntless_02"),
			slot_body_hair = _human_item("hair", "hair_dauntless_02"),
			slot_body_hair_color = _player_item("hair_colors", "hair_color_blonde_01"),
			slot_body_hair_color_secondary = _player_item("hair_secondary_colors", "hair_secondary_color_brown_02"),
			slot_body_legs = _human_item("gear_legs", "empty_legs"),
			slot_body_skin_color = _player_item("skin_colors", "skin_color_asian_01"),
			slot_body_tattoo = _human_item("body_tattoo", "empty_body_tattoo"),
			slot_body_torso = _human_item("gear_torso", "empty_torso"),
			slot_gear_head = _human_item("gear_head", "dauntless_headgear_06"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "dauntless_lowerbody_a_var_02"),
			slot_gear_upperbody = _human_item("gear_upperbody", "dauntless_upperbody_b"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("combataxe_p2", "infinite_melee_cleave_on_weakspot_kill")),
					_trait_override(_trait_id("combataxe_p2", "increase_power_on_hit")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("crossbow_p1", "crit_chance_based_on_aim_time")),
					_trait_override(_trait_id("crossbow_p1", "bleed_on_ranged_hit")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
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
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
		},
		talent_slots = {
			dauntless_ability_prayer = "slot_combat_ability",
		},
		-- Games Lantern "Pray on the Weak" by epiccole, published 2026-12-05 (1.14):
		-- https://darktide.gameslantern.com/builds/a3635318-ad88-4aa3-81f0-35b25c01c159/pray-on-the-weak
		-- Tactical Axe (Brutal Momentum, Headtaker), Stakethrower (Surgical, Puncture), perks and
		-- curios as published. The blitz slot stays empty, which Catechism of Austerity rewards
		-- (dauntless_buff_templates.lua:2385-2393). No bot swaps. Unburdened procs on on_successful_dodge
		-- (:5759-5773, dodge.lua:210), which the bot's timed dodges produce (timed_dodge.lua:151-198).
		talents = {
			-- Combat ability (prayer), keystone
			dauntless_ability_prayer = 1,
			dauntless_keystone_auto_chastise = 1,
			-- Class talents
			dauntless_passive_toughness_on_hit = 1,
			dauntless_keystone_increased_ability_resource = 1,
			dauntless_passive_sanctification_melee_hits = 1,
			dauntless_passive_toughness_boost = 1,
			dauntless_passive_melee_kills_increase_ability_resource_restored = 1,
			dauntless_passive_melee_hits_give_impact = 1,
			dauntless_keystone_increased_ability_resource_regen_health_scaling = 1,
			dauntless_passive_attack_speed_based_on_faith = 1,
			dauntless_passive_dodge_toughness = 1,
			dauntless_passive_melee_faith_scaling = 1,
			dauntless_passive_ally_ranged_on_ability = 1,
			dauntless_passive_damage_vs_close_targets = 1,
			dauntless_passive_ranged_specials_and_elite_kills_give_tdr = 1,
			dauntless_passive_monster_faith = 1,
			dauntless_passive_stun_immunity = 1,
			dauntless_passive_reduced_damage_taken_based_on_current_ability_resource = 1,
			dauntless_passive_resist_death = 1,
			dauntless_passive_melee_hits_dmg = 1,
			dauntless_passive_sanctification_toughness = 1,
			dauntless_passive_sanctification_toughness_damage_taken = 1,
			dauntless_passive_cleave_ranged_reload = 1,
			dauntless_passive_melee_kills_reload_ammo = 1,
			-- Ability and keystone modifiers
			dauntless_ability_empowering_prayer = 1,
			dauntless_ability_prayer_bubble = 1,
			dauntless_keystone_auto_chastise_faith_gen = 1,
			dauntless_keystone_auto_chastise_abilities = 1,
			dauntless_keystone_auto_chastise_toughness = 1,
			dauntless_keystone_auto_chastise_no_abilities = 1,
		},
	}
	T.dauntless_syringe = {
		archetype = "dauntless",
		current_level = 30,
		gender = "female",
		selected_voice = "dauntless_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/maul_2h_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/crossbow_p1_m1",
		},
		cosmetic_overrides = {
			slot_body_arms = _human_item("attachment_base", "female_arms"),
			slot_body_eye_color = _player_item("eye_colors", "eye_color_blue_01"),
			slot_body_face = _human_item("faces", "female_dauntless_face_01"),
			slot_body_face_hair = _human_item("face_hair", "empty_face_hair"),
			slot_body_face_scar = _human_item("face_scars", "empty_face_scar"),
			slot_body_face_tattoo = _human_item("face_tattoo", "face_tattoo_dauntless_01"),
			slot_body_hair = _human_item("hair", "hair_dauntless_01"),
			slot_body_hair_color = _player_item("hair_colors", "hair_color_black_01"),
			slot_body_hair_color_secondary = _player_item("hair_secondary_colors", "hair_secondary_color_blonde_02"),
			slot_body_legs = _human_item("gear_legs", "empty_legs"),
			slot_body_skin_color = _player_item("skin_colors", "skin_color_african_01"),
			slot_body_tattoo = _human_item("body_tattoo", "empty_body_tattoo"),
			slot_body_torso = _human_item("gear_torso", "empty_torso"),
			-- Helmet colour variant, so this outfit differs from dauntless_banner's.
			slot_gear_head = _human_item("gear_head", "dauntless_headgear_01_var_01"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "dauntless_lowerbody_a"),
			slot_gear_upperbody = _human_item("gear_upperbody", "dauntless_upperbody_a"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Unstoppable Force and Hammerblow
					_trait_override(_trait_id("maul_2h_p1", "pass_past_armor_on_heavy_attack")),
					_trait_override(_trait_id("maul_2h_p1", "stacking_increase_impact_on_hit")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Puncture and Surgical
					_trait_override(_trait_id("crossbow_p1", "bleed_on_ranged_hit")),
					_trait_override(_trait_id("crossbow_p1", "crit_chance_based_on_aim_time")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_super_armor_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
		},
		talent_slots = {
			dauntless_ability_syringe = "slot_combat_ability",
			dauntless_ability_banner = "slot_grenade_ability",
		},
		-- Games Lantern "The Immortality Provider" by Randomkils666, published 2026-12-06 (1.14):
		-- https://darktide.gameslantern.com/builds/a3657543-5051-4738-853f-1d4dc0a5b0b7/the-immortality-provider
		-- Sanctified MkII Mace of the Righteous (Unstoppable Force, Hammerblow), Banisher MkVII
		-- Stakethrower (Puncture, Surgical), perks and curios as published.
		-- No bot swaps. Unburdened procs on on_successful_dodge (dauntless_buff_templates.lua:5759-5773,
		-- dodge.lua:210), which the bot's timed dodges produce (timed_dodge.lua:151-198).
		talents = {
			-- Combat ability, blitz, aura, keystone
			dauntless_ability_syringe = 1,
			dauntless_ability_banner = 1,
			dauntless_keystone_spell_slinger = 1,
			-- Class talents
			dauntless_passive_toughness_share = 1,
			dauntless_keystone_increased_ability_resource = 1,
			dauntless_passive_allies_get_toughness_replenishment_and_corruption_resistance = 1,
			dauntless_passive_sanctification_melee_hits = 1,
			dauntless_passive_unkillable_revive = 1,
			dauntless_passive_toughness_boost = 1,
			dauntless_passive_coherency_radius_increase = 1,
			dauntless_passive_melee_hits_give_impact = 1,
			dauntless_keystone_increased_ability_resource_regen_health_scaling = 1,
			dauntless_passive_ally_ranged_on_ability = 1,
			dauntless_passive_stacking_block_cost_reduction = 1,
			dauntless_passive_damage_vs_close_targets = 1,
			dauntless_passive_ranged_specials_and_elite_kills_give_tdr = 1,
			dauntless_passive_monster_faith = 1,
			dauntless_passive_stun_immunity = 1,
			dauntless_passive_resist_death = 1,
			dauntless_passive_sanctification_toughness = 1,
			dauntless_passive_melee_kills_reload_ammo = 1,
			dauntless_passive_toughness_sharing = 1,
			dauntless_passive_dodge_toughness = 1,
			-- Ability, blitz and keystone modifiers
			dauntless_keystone_spell_slinger_extra_ability_resource = 1,
			dauntless_keystone_spell_slinger_lingering_modes = 1,
			dauntless_ability_syringe_dash = 1,
			dauntless_ability_syringe_group_heal = 1,
			dauntless_ability_banner_vs_monsters = 1,
			dauntless_ability_banner_faith_return = 1,
			dauntless_keystone_spell_slinger_shout_on_trigger = 1,
		},
	}
	T.dauntless_whip = {
		archetype = "dauntless",
		current_level = 30,
		gender = "female",
		selected_voice = "dauntless_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/chainsword_2h_p2_m1",
			slot_secondary = "content/items/weapons/player/ranged/crossbow_p1_m1",
		},
		cosmetic_overrides = {
			slot_body_arms = _human_item("attachment_base", "female_arms"),
			slot_body_eye_color = _player_item("eye_colors", "eye_color_brown_01"),
			slot_body_face = _human_item("faces", "female_dauntless_face_02"),
			slot_body_face_hair = _human_item("face_hair", "empty_face_hair"),
			slot_body_face_scar = _human_item("face_scars", "empty_face_scar"),
			slot_body_face_tattoo = _human_item("face_tattoo", "face_tattoo_dauntless_02"),
			slot_body_hair = _human_item("hair", "hair_dauntless_02"),
			slot_body_hair_color = _player_item("hair_colors", "hair_color_blonde_01"),
			slot_body_hair_color_secondary = _player_item("hair_secondary_colors", "hair_secondary_color_brown_02"),
			slot_body_legs = _human_item("gear_legs", "empty_legs"),
			slot_body_skin_color = _player_item("skin_colors", "skin_color_asian_01"),
			slot_body_tattoo = _human_item("body_tattoo", "empty_body_tattoo"),
			slot_body_torso = _human_item("gear_torso", "empty_torso"),
			-- Helmet colour variant, so this outfit differs from dauntless_prayer's.
			slot_gear_head = _human_item("gear_head", "dauntless_headgear_06_var_01"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "dauntless_lowerbody_a_var_02"),
			slot_gear_upperbody = _human_item("gear_upperbody", "dauntless_upperbody_b"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Rampage and Shred
					_trait_override(_trait_id("chainsword_2h_p2", "increased_melee_damage_on_multiple_hits")),
					_trait_override(_trait_id("chainsword_2h_p2", "chained_hits_increases_crit_chance")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Blaze Away and Puncture
					_trait_override(_trait_id("crossbow_p1", "power_bonus_on_continuous_fire")),
					_trait_override(_trait_id("crossbow_p1", "bleed_on_ranged_hit")),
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
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_stamina"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
		},
		talent_slots = {
			dauntless_ability_whip = "slot_combat_ability",
			dauntless_ability_holy_grenade = "slot_grenade_ability",
		},
		-- Games Lantern "Sister Exactor" by jeficus, published 2026-12-07 (1.14):
		-- https://darktide.gameslantern.com/builds/a366f26e-eebf-480c-99a5-ef3d2e08961a/sister-exactor
		-- Gloriana MkIII Penitent Eviscerator (Rampage, Shred), Banisher MkVII Stakethrower (Blaze Away,
		-- Puncture), perks and curios as published.
		talents = {
			-- Combat ability, blitz, aura, keystone
			dauntless_ability_holy_grenade = 1,
			dauntless_ability_whip = 1,
			dauntless_keystone_spell_slinger = 1,
			-- Class talents
			dauntless_passive_toughness_on_hit = 1,
			dauntless_keystone_increased_ability_resource = 1,
			dauntless_passive_spent_stamina_replenish_toughness = 1,
			dauntless_passive_toughness_boost = 1,
			dauntless_passive_elite_and_special_ranged_kills_increase_ability_resource_restored = 1,
			dauntless_passive_melee_kills_increase_ability_resource_restored = 1,
			dauntless_passive_damage_on_melee_multi_hit = 1,
			dauntless_passive_attack_speed_based_on_faith = 1,
			dauntless_passive_heavy_attacks_increases_heavy_attacks_damage = 1,
			dauntless_passive_windup_is_uninterruptible = 1,
			dauntless_passive_strength_on_ability_used = 1,
			dauntless_passive_melee_faith_scaling = 1,
			dauntless_passive_ally_ranged_on_ability = 1,
			dauntless_passive_damage_vs_close_targets = 1,
			dauntless_passive_ranged_specials_and_elite_kills_give_tdr = 1,
			dauntless_passive_monster_faith = 1,
			dauntless_passive_ranged_damage_on_elites_monsters_captains = 1,
			dauntless_passive_melee_hits_dmg = 1,
			dauntless_passive_sanctification_toughness = 1,
			-- Ability, blitz and keystone modifiers
			dauntless_keystone_spell_slinger_extra_ability_resource = 1,
			dauntless_keystone_spell_slinger_improved_attack_mode = 1,
			dauntless_keystone_spell_slinger_lingering_modes = 1,
			dauntless_keystone_spell_slinger_tranquility_mode = 1,
			dauntless_ability_holy_grenade_cleanse = 1,
			dauntless_ability_holy_grenade_condemning = 1,
			dauntless_ability_holy_grenade_smoke = 1,
			dauntless_keystone_spell_slinger_shout_on_trigger = 1,
		},
	}
	T.dauntless_drone = {
		archetype = "dauntless",
		current_level = 30,
		gender = "female",
		selected_voice = "dauntless_c",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/chainsword_2h_p2_m1",
			slot_secondary = "content/items/weapons/player/ranged/crossbow_p1_m1",
		},
		-- Face and hair from preset_3 (character_creator_presets_dauntless.lua:40-56). Gear mixes the
		-- banner and prayer outfits, so this one differs from both.
		cosmetic_overrides = {
			slot_body_arms = _human_item("attachment_base", "female_arms"),
			slot_body_eye_color = _player_item("eye_colors", "eye_color_green_01"),
			slot_body_face = _human_item("faces", "female_dauntless_face_03"),
			slot_body_face_hair = _human_item("face_hair", "empty_face_hair"),
			slot_body_face_scar = _human_item("face_scars", "empty_face_scar"),
			slot_body_face_tattoo = _human_item("face_tattoo", "face_tattoo_dauntless_03"),
			slot_body_hair = _human_item("hair", "hair_dauntless_03"),
			slot_body_hair_color = _player_item("hair_colors", "hair_color_brown_01"),
			slot_body_hair_color_secondary = _player_item("hair_secondary_colors", "hair_secondary_color_gray_02"),
			slot_body_legs = _human_item("gear_legs", "empty_legs"),
			slot_body_skin_color = _player_item("skin_colors", "skin_color_caucasian_01"),
			slot_body_tattoo = _human_item("body_tattoo", "empty_body_tattoo"),
			slot_body_torso = _human_item("gear_torso", "empty_torso"),
			slot_gear_head = _human_item("gear_head", "dauntless_headgear_01"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "dauntless_lowerbody_a_var_02"),
			slot_gear_upperbody = _human_item("gear_upperbody", "dauntless_upperbody_b"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					-- Rampage and Savage Sweep
					_trait_override(_trait_id("chainsword_2h_p2", "increased_melee_damage_on_multiple_hits")),
					_trait_override(_trait_id("chainsword_2h_p2", "increased_attack_cleave_on_multiple_hits")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_berserker_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Blaze Away and Surgical
					_trait_override(_trait_id("crossbow_p1", "power_bonus_on_continuous_fire")),
					_trait_override(_trait_id("crossbow_p1", "crit_chance_based_on_aim_time")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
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
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
			}),
		},
		talent_slots = {
			dauntless_ability_buff_drone = "slot_combat_ability",
			dauntless_ability_holy_grenade = "slot_grenade_ability",
		},
		-- Games Lantern "Unyielding Saint" by ShapeshifterOS, published 2026-12-04 (1.14):
		-- https://darktide.gameslantern.com/builds/a362259d-b396-498d-9e23-e90329495549/unyielding-saint
		-- Gloriana MkIII Penitent Eviscerator (Rampage, Savage Sweep), Banisher MkVII Stakethrower
		-- (Blaze Away, Surgical), perks and curios as published.
		-- No bot swaps. Unburdened procs on on_successful_dodge (dauntless_buff_templates.lua:5759-5773,
		-- dodge.lua:210), which the bot's timed dodges produce (timed_dodge.lua:151-198). Press the Advantage
		-- procs on melee weakspot hits (:3773-3796), which the bot's head-aimed swings land
		-- (weakspot_aim.lua:482-493).
		talents = {
			-- Combat ability, blitz, aura, keystone
			dauntless_ability_buff_drone = 1,
			dauntless_ability_holy_grenade = 1,
			dauntless_keystone_spell_slinger = 1,
			-- Class talents
			dauntless_passive_toughness_on_hit = 1,
			dauntless_passive_toughness_share = 1,
			dauntless_keystone_increased_ability_resource = 1,
			dauntless_passive_allies_get_toughness_replenishment_and_corruption_resistance = 1,
			dauntless_passive_aoe_push_and_attack_speed_on_resource_consumption = 1,
			dauntless_passive_melee_kills_increase_ability_resource_restored = 1,
			dauntless_passive_damage_on_melee_multi_hit = 1,
			dauntless_keystone_increased_ability_resource_regen_health_scaling = 1,
			dauntless_passive_heavy_attacks_increases_heavy_attacks_damage = 1,
			dauntless_passive_windup_is_uninterruptible = 1,
			dauntless_passive_dodge_toughness = 1,
			dauntless_passive_melee_faith_scaling = 1,
			dauntless_passive_ally_ranged_on_ability = 1,
			dauntless_passive_ranged_specials_and_elite_kills_give_tdr = 1,
			dauntless_passive_monster_faith = 1,
			dauntless_passive_suppression_immune = 1,
			dauntless_passive_stun_immunity = 1,
			dauntless_passive_rending_on_weakspot_hit = 1,
			dauntless_passive_melee_hits_dmg = 1,
			dauntless_passive_sanctification_toughness = 1,
			dauntless_passive_ranged_defense_while_sprinting = 1,
			dauntless_passive_toughness_sharing = 1,
			-- Ability, blitz and keystone modifiers
			dauntless_keystone_spell_slinger_extra_ability_resource = 1,
			dauntless_keystone_spell_slinger_lingering_modes = 1,
			dauntless_ability_holy_grenade_smoke = 1,
			dauntless_ability_buff_drone_brittleness = 1,
			dauntless_keystone_spell_slinger_shout_on_trigger = 1,
		},
	}

	return T
end

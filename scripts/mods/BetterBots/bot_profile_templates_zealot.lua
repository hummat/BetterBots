-- Authored Zealot bot templates (archetype `zealot`): zealot, zealot_chorus, zealot_shroudfield.
-- bot_profile_templates.lua documents the rules every template follows, passes in the item-id
-- helpers and assembles DEFAULT_PROFILE_TEMPLATES.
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

	T.zealot = {
		archetype = "zealot",
		current_level = 30,
		gender = "female",
		selected_voice = "zealot_female_a",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/chainsword_2h_p1_m2",
			slot_secondary = "content/items/weapons/player/ranged/boltpistol_p1_m1",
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
					_trait_override(_trait_id("chainsword_2h_p1", "increased_attack_cleave_on_multiple_hits")),
					_trait_override(_trait_id("chainsword_2h_p1", "increased_melee_damage_on_multiple_hits")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("boltpistol_p1", "close_explosion")),
					_trait_override(_trait_id("boltpistol_p1", "bleed_on_ranged_hit")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_berserker_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health_segment"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_corruption_resistance")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health_segment"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_revive_speed")),
			}),
		},
		-- Games Lantern "Holy Gains - Havoc 40" by charname, modified 2026-11-29 (1.13):
		-- https://darktide.gameslantern.com/builds/9d2b5a53-1975-4850-8041-0bc911ac4efc/holy-gains-havoc-40
		-- Tigrus Mk XV Heavy Eviscerator (Wrath, Rampage), Godwyn-Branx Mk IV Bolt Pistol (Lethal
		-- Proximity, Puncture), talents, perks and curios as published; no bot swaps. Second Wind, Good
		-- Balance and Riposte proc on on_successful_dodge (zealot_buff_templates.lua:499-512, :4425-4441,
		-- :2145-2166; dodge.lua:210), which the bot's timed dodges produce (timed_dodge.lua:151-198).
		-- Pious Cut Throat procs on a melee backstab or weakspot hit (zealot_buff_templates.lua:4058-4086),
		-- which the bot's head-aimed swings land (weakspot_aim.lua:482-493).
		talents = {
			-- Combat ability, blitz, aura, keystone
			zealot_attack_speed_post_ability = 1,
			zealot_improved_stun_grenade = 1,
			zealot_toughness_damage_reduction_coherency_improved = 1,
			zealot_martyrdom = 1,
			-- Class talents
			zealot_resist_death = 1,
			zealot_multi_hits_increase_damage = 1,
			zealot_increased_damage_vs_resilient = 1,
			zealot_toughness_on_dodge = 1,
			zealot_heal_part_of_damage_taken = 1,
			zealot_reduced_damage_on_wound = 1,
			zealot_reduced_damage_after_dodge = 1,
			zealot_toughness_in_melee = 1,
			zealot_attack_speed = 1,
			zealot_additional_wounds = 1,
			zealot_hits_grant_stacking_damage = 1,
			zealot_backstab_kills_restore_cd = 1,
			zealot_stacking_melee_damage_after_dodge = 1,
			zealot_revive_speed = 1,
			zealot_damage_vs_elites = 1,
			zealot_elite_kills_empowers = 1,
			zealot_corruption_resistance_stacking = 1,
			zealot_reduced_damage_from_ranged = 1,
			-- Ability, blitz and keystone modifiers
			zealot_additional_charge_of_ability = 1,
			zealot_fotf_refund_cooldown = 1,
			zealot_martyrdom_grants_toughness = 1,
			zealot_martyrdom_grants_attack_speed = 1,
			zealot_martyrdom_toughness_modifier = 1,
			zealot_resist_death_heal = 1,
			-- Stat nodes
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_melee_damage_node_buff_medium_4 = 1,
		},
	}
	T.zealot_chorus = {
		archetype = "zealot",
		current_level = 30,
		gender = "male",
		selected_voice = "zealot_male_b",
		loadout = {
			slot_primary = "content/items/weapons/player/melee/powersword_2h_p1_m1",
			slot_secondary = "content/items/weapons/player/ranged/flamer_p1_m1",
		},
		-- Body from the base-game darktide_seven_06 zealot bot (misc_bot_profiles.lua:146-171) with its
		-- book backpack. Gear is the Missionary set: upperbody set 02 hides slot_body_torso and
		-- lowerbody set 02 hides slot_body_legs (catalog hide_slots), over male_torso and empty_legs.
		cosmetic_overrides = {
			slot_body_arms = "content/items/characters/player/human/attachment_base/male_arms",
			slot_body_eye_color = "content/items/characters/player/eye_colors/eye_color_blue_02",
			slot_body_face = "content/items/characters/player/human/faces/male_caucasian_face_01",
			slot_body_face_hair = "content/items/characters/player/human/face_hair/facial_hair_a_goattee_sideburns",
			slot_body_face_scar = "content/items/characters/player/human/face_scars/scar_face_05",
			slot_body_face_tattoo = "content/items/characters/player/human/face_tattoo/face_tattoo_zealot_01",
			slot_body_hair = "content/items/characters/player/human/hair/empty_hair",
			slot_body_hair_color = "content/items/characters/player/hair_colors/hair_color_brown_01",
			slot_body_legs = "content/items/characters/player/human/gear_legs/empty_legs",
			slot_body_skin_color = "content/items/characters/player/skin_colors/skin_color_caucasian_01",
			slot_body_tattoo = "content/items/characters/player/human/body_tattoo/empty_body_tattoo",
			slot_body_torso = "content/items/characters/player/human/attachment_base/male_torso",
			slot_gear_extra_cosmetic = _human_item("backpacks", "backpack_book_a"),
			slot_gear_head = _human_item("gear_head", "missionary_a_headgear_set_03"),
			slot_gear_lowerbody = _human_item("gear_lowerbody", "missionary_a_lowerbody_set_02"),
			slot_gear_upperbody = _human_item("gear_upperbody", "missionary_upperbody_a_set_02"),
		},
		bot_gestalts = {
			melee = "linesman",
			ranged = "killshot",
		},
		weapon_overrides = {
			slot_primary = {
				traits = {
					_trait_override(_trait_id("powersword_2h_p1", "reduce_fixed_overheat_amount")),
					_trait_override(
						_trait_id("powersword_2h_p1", "chained_weakspot_hits_increase_finesse_and_reduce_overheat")
					),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_elite_enemy_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("flamer_p1", "power_bonus_on_continuous_fire")),
					_trait_override(_trait_id("flamer_p1", "armor_rending_from_dot_burning")),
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
				_perk_override(_perk_id("gadget_common", "trait_gadget_reduced_block_cost")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_toughness"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_cooldown")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_stamina_regeneration")),
			}),
		},
		-- Games Lantern "SPICY'S META HAVOC 40 ZEALOT" by randomspicy, modified 2026-10-27 (1.13):
		-- https://darktide.gameslantern.com/builds/9ede2ba5-850b-41d0-9325-4f42cddf9836/spicys-meta-havoc-40-zealot
		-- Munitorum Mk X Relic Blade (Heatsink, Cranial Grounding), Artemia Mk III Purgation Flamer (Blaze
		-- Away, Penetrating Flame), perks and curios as published. Bot swap, a backstab talent bots do not
		-- set up:
		--   Backstabber (backstab damage) -> Disdain
		-- Cranial Grounding stacks on first-target melee weakspot hits
		-- (weapon_traits_bespoke_powersword_2h_p1_buff_templates.lua:148-171) and Hubris procs on weakspot
		-- kills (zealot_buff_templates.lua:2108-2128); the bot keeps one head-or-spine pick per target, so
		-- its head-aimed swings chain (weakspot_aim.lua:482-493). Second Wind, Duellist and Good Balance proc
		-- on on_successful_dodge (zealot_buff_templates.lua:499-512, :4347-4367, :4425-4441; dodge.lua:210),
		-- which the bot's timed dodges produce (timed_dodge.lua:151-198).
		talents = {
			-- Combat ability, blitz, aura, keystone
			zealot_bolstering_prayer = 1,
			zealot_throwing_knives = 1,
			zealot_corruption_healing_coherency_improved = 1,
			zealot_fanatic_rage = 1,
			-- Class talents
			zealot_resist_death = 1,
			zealot_crits_apply_bleed = 1,
			zealot_multi_hits_increase_damage = 1,
			zealot_increased_damage_vs_resilient = 1,
			zealot_increase_ranged_close_damage = 1,
			zealot_crits_reduce_toughness_damage = 1,
			zealot_toughness_on_dodge = 1,
			zealot_heal_part_of_damage_taken = 1,
			zealot_increased_crit_and_weakspot_damage_after_dodge = 1,
			zealot_reduced_damage_after_dodge = 1,
			zealot_attack_speed = 1,
			zealot_hits_grant_stacking_damage = 1,
			zealot_crits_grant_cd = 1,
			zealot_revive_speed = 1,
			zealot_damage_vs_elites = 1,
			zealot_weakspot_damage_reduction = 1,
			zealot_elite_kills_empowers = 1,
			zealot_reduced_damage_from_ranged = 1,
			-- Ability, blitz and keystone modifiers
			zealot_channel_grants_damage = 1,
			zealot_fanatic_rage_toughness_on_max = 1,
			zealot_fanatic_rage_improved = 1,
			zealot_shared_fanatic_rage = 1,
			zealot_resist_death_heal = 1,
			-- Stat nodes
			base_melee_damage_node_buff_medium_1 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
			base_melee_damage_node_buff_medium_4 = 1,
		},
	}
	T.zealot_shroudfield = {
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
					-- Thrust and Slaughterer
					_trait_override(_trait_id("thunderhammer_2h_p1", "power_bonus_based_on_charge_time")),
					_trait_override(_trait_id("thunderhammer_2h_p1", "increase_power_on_kill")),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
				},
			},
			slot_secondary = {
				traits = {
					-- Pinning Fire and Shattering Impact
					_trait_override(_trait_id("bolter_p1", "stacking_power_bonus_on_staggering_enemies")),
					_trait_override(_trait_id("bolter_p1", "armor_rend_on_projectile_hit")),
				},
				perks = {
					_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
					_perk_override(_perk_id("ranged_common", "wield_increase_super_armor_damage")),
				},
			},
		},
		curios = {
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health_segment"),
			}, {
				_perk_override(_perk_id("gadget_common", "trait_gadget_health_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_toughness_increase")),
				_perk_override(_perk_id("gadget_common", "trait_gadget_dr_vs_gunners")),
			}),
			_curio_entry(BLESSED_BULLET_DISPLAY_NAME, BLESSED_BULLET_GADGET_ID, {
				_trait_override("content/items/traits/gadget_inate_trait/trait_inate_gadget_health_segment"),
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
		-- Games Lantern "Go Go Gadget Daemonhost Impregnator" by Harelike abhuman, published 2025-05-25
		-- and updated since, GL patch "Sister Novitiate Class":
		-- luacheck: push ignore 631
		-- https://darktide.gameslantern.com/builds/9eff0d65-4131-41e5-b6f9-c47996588c14/go-go-gadget-daemonhost-impregnator-kneecap-remover
		-- luacheck: pop
		-- Crucis Mk II Thunder Hammer (Thrust, Slaughterer), Locke Mk IIb Spearhead Boltgun (Pinning
		-- Fire, Shattering Impact), perks and curios as published.
		-- Bot swaps (replacement keeps the tree linked):
		--   Time to Kill (backstab talent, bots do not flank) -> Disdain
		-- Backstabber stays: dropping it unlinks later published picks. Duellist and Good Balance proc on
		-- on_successful_dodge (zealot_buff_templates.lua:4347-4367, :4425-4441; dodge.lua:210), which the
		-- bot's timed dodges produce (timed_dodge.lua:151-198).
		-- The hadrons-blessing scrape names stat nodes by kind only and omits path nodes; placed to link the published
		-- picks: Faithful Frenzy, Prime Target, base_melee_damage_node_buff_medium_4,
		-- base_toughness_damage_reduction_node_buff_medium_1.
		talents = {
			-- Combat ability, blitz, aura, keystone
			zealot_stealth = 1,
			zealot_flame_grenade = 1,
			zealot_corruption_healing_coherency_improved = 1,
			zealot_martyrdom = 1,
			zealot_resist_death = 1,
			-- Class talents
			zealot_backstab_damage = 1,
			zealot_increased_damage_vs_resilient = 1,
			zealot_toughness_on_heavy_kills = 1,
			zealot_increased_crit_and_weakspot_damage_after_dodge = 1,
			zealot_damage_boosts_movement = 1,
			zealot_reduced_damage_after_dodge = 1,
			zealot_additional_wounds = 1,
			zealot_uninterruptible_no_slow_heavies = 1,
			zealot_damage_vs_nonthreat = 1,
			zealot_revive_speed = 1,
			zealot_damage_vs_elites = 1,
			zealot_offensive_vs_many = 1,
			zealot_attack_speed = 1,
			zealot_elite_kills_empowers = 1,
			zealot_weakspot_damage_reduction = 1,
			zealot_multi_hits_increase_damage = 1,
			-- Ability, blitz and keystone modifiers
			zealot_resist_death_heal = 1,
			zealot_increased_duration = 1,
			zealot_leaving_stealth_restores_toughness = 1,
			zealot_restore_stealth_cd_on_damage = 1,
			zealot_martyrdom_grants_toughness = 1,
			zealot_martyrdom_grants_attack_speed = 1,
			zealot_stealth_cooldown_regeneration = 1,
			-- Stat nodes
			base_melee_damage_node_buff_medium_4 = 1,
			base_toughness_damage_reduction_node_buff_medium_1 = 1,
		},
	}

	return T
end

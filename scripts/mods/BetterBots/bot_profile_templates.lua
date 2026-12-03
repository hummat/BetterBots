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

local function _servo_skull_item(kind, name)
	return "content/items/characters/companion/companion_servo_skull/" .. kind .. "/" .. name
end

local function _player_item(kind, name)
	return "content/items/characters/player/" .. kind .. "/" .. name
end

local function _human_item(kind, name)
	return "content/items/characters/player/human/" .. kind .. "/" .. name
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
--   broker_rage:    Rampage! + Chem Grenade + Anarchist + Chemical Dependency + bone saw + dual stub pistols
--   broker_stimm:   Stimm Supply + Boom Bringer + Anarchist + Chemical Dependency + bone saw + needle pistol
--   cryptic_discharge: Voltaic Emitter + Artificer skull + Foe-Render + Power Overload + arc maul + arc rifle
--   cryptic_chordclaw: Chordclaw Strike + Artificer skull + Foe-Render + Redline + transonic blades + phosphor pistol
-- Template keys are slot dropdown values; `archetype` names the class. The two
-- Arbites builds follow hadrons-blessing builds 38 and 37, with the combat shotgun
-- in place of build 37's shotpistol. The Hive Scum and Skitarius builds follow the
-- Games Lantern builds cited in each entry. Trait and perk paths are item ids from the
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
	broker_rage = {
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
		-- Bone Saw (Decimator, Shock & Awe), Dual Stub Pistols (Pinning Fire, Run 'n' Gun), perks, curios
		-- and Stimm Lab picks as published. Bot swaps, dodge talents a bot cannot time:
		--   Float Like a Butterfly (crit on Perfect Block / Dodge) -> Toxic Renewal
		--   Nimble (dodge speed and linger) -> Toxin Mania
		--   Jittery (dodge recovery) -> Cheap Shots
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
			broker_passive_knockback_on_taking_melee_damage = 1,
			broker_passive_toxin_spread_on_kills = 1,
			broker_passive_replenish_toughness_while_toxined_enemies_in_proximity = 1,
			broker_passive_damage_after_toxined_enemies = 1,
			broker_passive_damage_vs_heavy_staggered = 1,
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
		},
	},
	broker_stimm = {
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
		-- curios and Stimm Lab picks as published. Bot swaps, dodge talents a bot cannot time:
		--   Float Like a Butterfly (crit on Perfect Block / Dodge) -> Toxic Renewal
		--   Nimble (dodge speed and linger) -> Toxin Mania
		--   Jittery (dodge recovery) -> Cheap Shots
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
			broker_passive_replenish_toughness_while_toxined_enemies_in_proximity = 1,
			broker_passive_damage_after_toxined_enemies = 1,
			broker_passive_damage_vs_heavy_staggered = 1,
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
	},
	cryptic_discharge = {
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
		-- and curios as published. Bot swaps, weakspot talents (bots only aim at weakspots for a few breeds):
		--   Sureshot Cogitator Sync (weakspot damage) -> Weakness Analysis Doctrine
		--   Reactor Coil Recharge (weakspot kills) -> Binary Ballistics Protocol, which also links the
		--   start node to the Ammo-Cell Augury / Power Overload branch that Reactor Coil Recharge linked.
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
			cryptic_elite_kills_toughness = 1,
			cryptic_afflicted_increased_damage = 1,
			-- Ability, blitz and keystone modifiers
			cryptic_overload_keystone_permastack = 1,
			cryptic_discharge_attack_speed_increase = 1,
			cryptic_discharge_toughness = 1,
			cryptic_increased_passive_cooldown_regen = 1,
			cryptic_servo_skull_inject_ally = 1,
			cryptic_overload_keystone_abilities = 1,
		},
	},
	cryptic_chordclaw = {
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
					_trait_override(
						_trait_id("transonic_sword_transonic_knife_p1", "chained_hits_increases_crit_chance")
					),
					_trait_override(
						_trait_id("transonic_sword_transonic_knife_p1", "elite_kills_grants_stackable_power")
					),
				},
				perks = {
					_perk_override(_perk_id("melee_common", "wield_increase_super_armor_damage")),
					_perk_override(_perk_id("melee_common", "wield_increase_resistant_damage")),
				},
			},
			slot_secondary = {
				traits = {
					_trait_override(_trait_id("phosphor_pistol_p1", "burninating_on_crit")),
					_trait_override(_trait_id("phosphor_pistol_p1", "crit_chance_based_on_ammo_left")),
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
		-- Paired Transonic Blades, Phosphor Blast Pistol, perks and curios as published. Bot swaps follow
		-- Wolfnacht's CHUDCLAW (modified 2026-10-18), the same skeleton without dodge, aim and skull orders:
		-- https://darktide.gameslantern.com/builds/a211a234-8612-430d-b331-3c4cf03b0e8b/chudclaw
		--   Riposte (crit on Dodge) -> Superiority; Shred kept
		--   Man-Stopper + Surgical (crit while aiming) -> Infernus + Crucian Roulette
		--   Noospheric Command (manual skull attack orders) -> Surge-Extension
		--   Sureshot Cogitator Sync (weakspot damage) -> Weakness Analysis Doctrine
		--   Reactor Coil Recharge (weakspot kills) -> Shockline Breach Protocol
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
			cryptic_afflicted_increased_damage = 1,
			cryptic_pushing_grants_cleave = 1,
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
	},
}

return M

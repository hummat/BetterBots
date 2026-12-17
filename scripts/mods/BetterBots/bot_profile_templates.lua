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

-- Raw profile templates — archetype as string, loadout as template ID strings.
-- These get resolved to full item objects at hook time via MasterItems.
--
-- Current shipped lineup:
--   veteran:        Voice of Command + Shredder Frag + Focus Target + power sword + plasma gun
--   veteran_infiltrate: Infiltrate + Krak + Survivalist + Weapons Specialist + power sword + combat shotgun
--   veteran_executioner: Executioner's Stance + Shredder Frag + Marksman's Focus + Devil's Claw sword + lasgun
--   veteran_smoke:  Infiltrate + Smoke Grenade + Close and Kill + Marksman's Focus + combat blade + helbore
--   zealot:         Fury of the Faithful + Redoubled Zeal + Stunstorm + Martyrdom + heavy eviscerator + bolt pistol
--   zealot_chorus:  Chorus of Spiritual Fortitude + Blades of Faith + Blazing Piety + relic blade + purgation flamer
--   zealot_shroudfield: Shroudfield + Immolation Grenade + Martyrdom + thunder hammer + spearhead boltgun
--   psyker:         Scrier's Gaze + Warp Unbound + Smite + Empowered Psionics + force greatsword + electrokinetic staff
--   psyker_dome:    Telekine Dome + Brain Rupture + Warp Siphon + force sword + inferno staff
--   psyker_shriek:  Venting Shriek + Brain Rupture + Warp Siphon + force greatsword + electrokinetic staff
--   psyker_assail:  Venting Shriek + Assail + Warp Siphon + duelling sword + voidstrike staff
--   psyker_voidblast: Telekine Shield + Brain Rupture + Warp Siphon + force sword + voidblast staff
--   psyker_smite:   Scrier's Gaze + Brain Rupture + Empowered Psionics + heavy sword + shredder autopistol
--   ogryn:          Loyal Protector + Heavy Hitter + Delver's pickaxe + ripper gun
--   ogryn_gunlugger: Point-Blank Barrage + Burst Limiter Override + bully club + heavy stubber
--   ogryn_indomitable: Indomitable + Big Friendly Rock + Heavy Hitter + cleaver + ripper gun
--   ogryn_carapace: Loyal Protector + Frag Bomb + Feel No Pain + battle maul & slab shield + grenadier gauntlet
--   adamant_charge: Break the Line + shock mine + Forceful + Lone Wolf + Arbites shock maul + Exterminator shotgun
--   adamant_stance: Castigator's Stance + whistle + Execution Order + Arbites shock maul + Exterminator shotgun
--   adamant_nuncio: Nuncio-Aquila (improved) + shock mine + Execution Order + shock maul & shield + shotpistol & shield
--   adamant_grenade: Break the Line + Arbites Grenade + Forceful + Lone Wolf + crusher + bolt pistol
--   broker_rage:    Rampage! + Chem Grenade + Anarchist + Chemical Dependency + bone saw + dual stub pistols
--   broker_stimm:   Stimm Supply + Boom Bringer + Anarchist + Chemical Dependency + bone saw + needle pistol
--   broker_desperado: Enhanced Desperado + Blackout + Chemical Dependency + assault chainaxe + double-barrel shotgun
--   broker_adrenaline: Rampage! + Chem Grenade + Adrenaline Frenzy + Devil's Claw sword + needle pistol
--   broker_vulture: Enhanced Desperado + Boom Bringer + Vulture's Mark + shivs + dual stub pistols
--   cryptic_discharge: Voltaic Emitter + Artificer skull + Foe-Render + Power Overload + arc maul + arc rifle
--   cryptic_chordclaw: Chordclaw Strike + Artificer skull + Foe-Render + Redline + transonic blades + phosphor pistol
--   cryptic_precision: Advanced Combat Doctrines + force field + Flensing Protocols + power falchion + plasma gun
--   cryptic_arc_grenade: Voltaic Emitter + Arc Grenades + Foe-Render + Flensing Protocols + arc maul + galvanic rifle
--   cryptic_hack:   Chordclaw Strike + base (hacking) skull + Foe-Render + Redline + claw sword + phosphor pistol
--   dauntless_banner: Icon of Purity + holy grenade + God-Emperor's Beacon + Mace of the Righteous + meltagun
--   dauntless_prayer: Shield of Aversion + Auto-Chastise + tactical axe + stakethrower
--   dauntless_syringe: Chirurgeon's Tools + Icon of Purity + Sainted Reliquae + mace + stakethrower
--   dauntless_whip: Neural Whip + holy grenade + Sainted Reliquae + penitent eviscerator + stakethrower
--   dauntless_drone: Auto-Broadcaster + holy grenade + Sainted Reliquae + penitent eviscerator + stakethrower
-- Template keys are slot dropdown values; `archetype` names the class. A saved
-- `adamant_drone` slot (the retired Nuncio-Aquila build) resolves to `adamant_stance`
-- (bot_profiles.lua). Every entry follows the published Games Lantern build it cites, taken
-- from hadrons-blessing's data/builds (AGENTS.md, "Built-in templates"). Trait and perk
-- paths are item ids from the game's item catalog, which can differ from the trait template
-- name (High Voltage is `damage_bonus_vs_electrocuded`); MasterItems drops unknown ids, and
-- bot_profiles warns about each one. `make profile-item-check` checks every item id
-- here against the catalog the game caches.
-- All talent keys verified against the decompiled tree layouts at 1.13.4 (Sisters at 1.14.1;
-- cryptic_arc_grenade, cryptic_hack and dauntless_drone at 1.14.3); the
-- engine applies any defined talent by name, on the tree or not
-- (character_sheet.lua:322-330), so `make patch-check` checks keys, budget and
-- reachability against the layouts, the resulting combat ability and blitz against
-- BetterBots' heuristics, and the weapons against the weapon template registry
-- (scripts/profile_template_check.lua).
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
	},
	veteran_infiltrate = {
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
	},
	veteran_executioner = {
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
	},
	veteran_smoke = {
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
	},
	-- Cosmetics sourced from Darktide Seven (misc_bot_profiles.lua) and tutorial bots.
	-- Each non-veteran class gets full body/gear overrides so the bot looks correct.
	zealot = {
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
	},
	zealot_chorus = {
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
	},
	zealot_shroudfield = {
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
	},
	psyker = {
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
	},
	psyker_dome = {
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
	},
	psyker_shriek = {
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
	},
	psyker_assail = {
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
	},
	psyker_voidblast = {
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
	},
	psyker_smite = {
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
	},
	ogryn = {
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
	},
	ogryn_gunlugger = {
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
	},
	ogryn_indomitable = {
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
	},
	ogryn_carapace = {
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
	},
	adamant_charge = {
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
	},
	adamant_stance = {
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
	},
	adamant_nuncio = {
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
	},
	adamant_grenade = {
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
	},
	broker_desperado = {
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
	},
	broker_adrenaline = {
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
	},
	broker_vulture = {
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
	},
	cryptic_precision = {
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
	},
	cryptic_arc_grenade = {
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
	},
	cryptic_hack = {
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
	},
	-- Sisters Novitiate (archetype `dauntless`). Each ability is an ability_choice node with a
	-- combat and a blitz choice (dauntless_tree.lua); `talent_slots` names the slot of each pick
	-- (bot_profiles.lua _node_choice; profile_template_check.lua requires an entry per pick).
	-- Both slots spend one faith pool (docs/classes/sisters.md). Body slots are the base-game
	-- bot_dauntless_a ones (ingame_bot_profiles.lua:1400-1411); face and hair from
	-- character_creator_presets_dauntless.lua; gear is the default Sister set.
	dauntless_banner = {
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
	},
	dauntless_prayer = {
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
	},
	dauntless_syringe = {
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
	},
	dauntless_whip = {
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
	},
	dauntless_drone = {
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
	},
}

return M

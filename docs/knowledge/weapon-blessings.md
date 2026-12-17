# Weapon Blessings Catalog (v1.14.3)

Source: decompiled `scripts/settings/equipment/weapon_traits/weapon_traits_bespoke_<file>.lua` (template names, T1–T4 values) and `scripts/settings/buff/weapon_traits_buff_templates/` (buff logic). Verified 2026-03-09 against 1.10.7; re-verified 2026-12-16 against 1.14.3 (`185d23f04`). `file:line` below = `weapon_traits_bespoke_<file>.lua:line`.
All values are the raw multipliers (0.1 = 10%). Tiers: T1/T2/T3/T4.

## File-to-Weapon Mapping

| File | Weapon | Class |
|------|--------|-------|
| plasmagun_p1 | M35 Magnacore Mk II Plasma Gun | Veteran |
| powersword_p1 | Achlys Mk VI Power Sword | Veteran/Zealot |
| combatsword_p1 | Maccabian Mk IV Duelling Sword | Veteran/Zealot |
| flamer_p1 | Artemia Mk III Purgation Flamer | Zealot |
| forcesword_p1 | Deimos Mk IV Blaze Force Sword | Psyker |
| forcestaff_p1 | Voidblast Staff | Psyker |
| forcestaff_p2 | Inferno/Purgatus Staff | Psyker |
| forcestaff_p3 | Surge Staff (chain lightning) | Psyker |
| forcestaff_p4 | Equinox Mk III Voidblast Staff | Psyker |
| ogryn_pickaxe_2h_p1 | Delver's Pickaxe | Ogryn |
| ogryn_club_p1 | Bully Club | Ogryn |
| ogryn_heavystubber_p1 | Heavy Stubber | Ogryn |
| ogryn_thumper_p1 | Rumbler | Ogryn |
| powermaul_p1 | Shock Maul & Shield | Arbites |
| powermaul_p2 | Shock Maul (2H) | Arbites |
| shotgun_p1 | Exterminator Shotgun | Arbites |
| dual_shivs_p1 | Improvised Shivs | Hive Scum |
| dual_stubpistols_p1 | Dual Stub Pistols | Hive Scum |
| stubrevolver_p1 | Zarona Stub Revolver | Vet/Zealot/Scum |
| boltpistol_p1 | Godwyn-Branx Bolt Pistol | Zealot/Arbites |
| combatknife_p1 | Catachan Combat Blade | Vet/Zealot/Scum |

### Families added 1.12.0 — 1.14.0

Added in the commit that first created the bespoke trait file (`git log --diff-filter=A`). Display names omitted: they live in item/localization data, not the decompiled scripts.

| File | Version | Commit |
|------|---------|--------|
| arc_rifle_p1, galvanic_rifle_p1, phosphor_pistol_p1, powermaul_p3, powersword_p3, transonic_sword_transonic_knife_p1 | 1.12.0 | `dee7681bb` |
| ogryn_hammer_2h_p1, ogryn_thumper_p3, shotgun_p3 | 1.13.0 | `419fe18d4` |
| chainsword_2h_p2, combatsword_p4, combatsword_shield_p1, crossbow_p1, flamer_pistol_p1, maul_2h_p1, meltagun_p1 | 1.14.0 | `293af811c` |

Trait files modified since 1.11.6 (values not re-diffed row by row): combataxe_p1/p3, combatsword_p1, crowbar_p1, flamer_p1, forcestaff_p2, forcesword_2h_p1, ogryn_combatblade_p1, ogryn_rippergun_p1, plasmagun_p1, powermaul_2h_p1, powermaul_p1/p2, powermaul_shield_p1, powersword_2h_p1/p2, saw_p1, thunderhammer_2h_p1, transonic_knife_p1, transonic_sword_p1. Every row verified below still matches 1.14.3.

## Cross-Weapon Blessing Patterns

Blessings that appear on multiple weapons (key for understanding the system):

| Blessing | Weapons | T4 Value |
|----------|---------|----------|
| `hipfire_while_sprinting` (Run 'n' Gun) | revolver, bolt pistol, rumbler, dual stubs, staffs p1–p4; also shotgun_p4, needlepistol, flamer_pistol, thumper_p3, shotpistol_shield | -30% spread, near dmg +6/9/12/15% |
| `suppression_on_close_kill` | shotgun p1/p4, revolver, bolt pistol, dual stubs, stubber (`heavystubber_p1_` prefix, `ogryn_heavystubber_p1:392`), rumbler, staffs p2/p3, rippergun, crossbow | 15/20/25/30 suppression |
| `dodge_grants_critical_strike_chance` | force sword (1h + 2h), combat blade, shivs, dual stubs, needlepistol, transonic | +12.5/15/17.5/20% crit for 2s |
| `stacking_rending_on_weakspot` (Uncanny Strike) | force sword p1, combat blade: 2/4/6/8 stacks; shivs: 1/2/3/4 | stacks of shared `rending_debuff` (2.5% rending each, 5s, max 16; `weapon_buff_templates.lua:385-395`) → T4 ≈ +20% (sword/blade), +10% (shivs) per weakspot hit |
| `rending_on_backstab` | combat blade, shivs | +70/80/90/100% backstab rending |
| `bleed_on_crit` | shivs 5/6/7/8; shotgun p1/p4, rippergun 3/4/5/6; combat blade | bleed stacks |
| `targets_receive_rending_debuff` | plasma, pickaxe, bully club p1/p2, shock maul p2/p3, powermaul_2h; power sword p1 has the `_on_weapon_special_attacks` variant; rippergun has `_on_weapon_special` at 10/12/14/16 | 1/2/3/4 stacks (`rending_debuff`) |
| `increase_power_on_kill` | power sword, force sword, pickaxe, powermaul_2h | +5/6/7/8%/stack |
| `windup_increases_power` (Thrust) | power sword p1, power sword 2h, pickaxe, bully club p1/p2, shock maul p1 (`powermaul_p1:371`; not on p2) | +5/10/15/20%/stack while holding heavy |
| `power_bonus_on_continuous_fire` (Blaze Away) | plasma, flamer, stubber, rumbler, inferno staff, rippergun, arc rifle, crossbow | +5/6/7/8%/stack (5 stacks) |

## Per-Weapon Key Blessings (Meta Picks Only)

### Plasma Gun
| Blessing | T4 | Notes |
|----------|-----|-------|
| Rising Heat (`crit_chance_scaled_on_heat`) | +10% crit / +10% crit dmg | Scales with heat |
| Gets Hot! (`reduced_overheat_on_critical_strike`) | 60% less heat on crit | Synergizes with Rising Heat |
| Blaze Away (`power_bonus_on_continuous_fire`) | +8%/stack (5 stacks) | Sustained fire |
| Charge Crit (`charge_level_increases_critical_strike_chance`) | +5%/stack (2/3/4/5%, `plasmagun_p1:390`) | Charged shots |
| `toughness_on_elite_kills` | 25% (17.5/20/22.5/25, `:11`) | Sustain |
| `reduced_overheat_on_continuous_fire` | heat ×0.9 (0.96/0.94/0.92/0.9, `:343`) | Sustained fire |

### Power Sword
| Blessing | T4 | Notes |
|----------|-----|-------|
| Slaughterer (`increased_melee_damage_on_multiple_hits`) | +36% power | After cleaving |
| Cycler (`extended_activation_duration_on_chained_attacks`) | +10% impact, +2 extra hits | Extends activation |
| Headtaker (`infinite_melee_cleave_on_weakspot_kill`) | +15% weakspot, infinite cleave | Elite killer |
| Thrust (`windup_increases_power`) | +20%/stack | Heavy charge power |

### Duelling Sword (combatsword_p1)
| Blessing | T4 | Notes |
|----------|-----|-------|
| Uncanny Strike (`stacking_rending_on_weakspot`) | — | NOT on this weapon! See force sword/blade |
| Riposte (`staggered_targets_receive_increased_damage_debuff`) | 4 stacks | Damage debuff on staggered |
| Shred (`increased_melee_damage_on_multiple_hits`) | +36% power | Same as power sword |
| Headtaker (`infinite_melee_cleave_on_crit`) | +80% cleave | On crit |

### Purgation Flamer
| Blessing | T4 | Notes |
|----------|-----|-------|
| Blaze Away (`power_bonus_on_continuous_fire`) | +8%/stack | Core sustained damage |
| Penetrating Flame (`burned_targets_receive_rending_debuff`) | 4 rending stacks | On burning targets |
| Charmed Reload (`faster_reload_on_empty_clip`) | +36% reload speed | After emptying tank |
| Soulfire (`chance_to_explode_elites_on_kill`) | 20% proc chance | Elite explosions |

### Blaze Force Sword
| Blessing | T4 | Notes |
|----------|-----|-------|
| Blazing Spirit (`warp_charge_power_bonus`) | +5%/warp charge (max 20%) | Core damage scaling |
| Uncanny Strike (`stacking_rending_on_weakspot`) | 8 `rending_debuff` stacks per weakspot hit (≈ +20% rending) | Armor penetration (`forcesword_p1:139`) |
| Riposte (`can_block_ranged`) | -30% block cost | Enables ranged blocking |
| Shred (`increase_power_on_kill`) | +8%/stack | Kill momentum |

### Pickaxe
| Blessing | T4 | Notes |
|----------|-----|-------|
| Haymaker (`power_bonus_on_first_attack`) | +60%, 3.5s CD | Huge first-strike |
| Thunderous (`windup_increases_power`) | +20%/stack | Heavy charge power |
| Headtaker (`increase_power_on_kill`) | +8%/stack | Kill stacking |

### Shivs
| Blessing | T4 | Notes |
|----------|-----|-------|
| Uncanny Strike (`stacking_rending_on_weakspot`) | 4 `rending_debuff` stacks per weakspot hit (≈ +10%, half the blade) | Armor pen |
| Precognition (`dodge_grants_critical_strike_chance`) | +20% crit for 2s | Dodge-crit loop |
| Lacerate (`bleed_on_non_weakspot_hit`) | 4 bleed stacks | Body-hit bleed |
| Flesh Tearer (`increased_weakspot_damage_against_bleeding`) | +60% weakspot vs bleeding | Bleed synergy |

### Dual Stub Pistols
| Blessing | T4 | Notes |
|----------|-----|-------|
| Run 'n' Gun (`hipfire_while_sprinting`) | -30% spread, +15% near dmg | Sprint fire |
| Speedload (`reload_speed_on_slide`) | +10%/stack | Slide reload |
| Flanking Fire (`allow_flanking_and_increased_damage_when_flanking`) | +40% flanking dmg | Positional damage |

### Stub Revolver
| Blessing | T4 | Notes |
|----------|-----|-------|
| Hand-Cannon (`rending_on_crit`) | +60% rending on crit | Armor penetration |
| Surgical (`crit_chance_based_on_aim_time`) | +10%/stack, 0.3s/stack | ADS crit buildup |
| Gloryhunter (`toughness_on_elite_kills`) | 30% toughness on elite kill | Sustain |

### Bolt Pistol
| Blessing | T4 | Notes |
|----------|-----|-------|
| Puncture (`rending_on_crit`) | +60% crit rending | Same as revolver |
| Lethal Proximity (`crit_weakspot_finesse`) | +100% crit weakspot | Massive headshot bonus |
| Pinning Fire (`stagger_bonus_damage`) | +20% vs staggered | Stagger synergy |
| `bleed_on_ranged` | 4 bleed stacks (1/2/3/4, `boltpistol_p1:349`) | |
| `crit_chance_bonus_on_melee_kills` | +20% ranged crit, 3.5s (`:10`) | Melee-kill → shot crit |

## Bot Template Weapons (`bot_profile_templates_*.lua`)

Built-in profiles reference blessings by item id `content/items/traits/bespoke_<file>/<effect>`. Item definitions are not in the decompiled scripts, so the item-id → trait-template mapping is unverified; names below are trait templates. Example mismatch: profiles name `elite_kills_grants_stackable_power` for transonic; the template is `..._stackable_melee_power` (`transonic_sword_transonic_knife_p1:164`).

| Profile weapons | Notable blessings (T4, `file:line`) |
|---|---|
| powersword_p1 + plasmagun_p1 | see tables above; power sword also `chained_hits_increases_melee_cleave` +50% hit mass (`:10`), `pass_past_armor_on_weapon_special` +20% heavy dmg (`:296`) |
| chainsword_2h_p1 + boltpistol_p1 | `guaranteed_melee_crit_on_activated_kill` 4/6/8/10 (`chainsword_2h_p1:10`), `bleed_on_activated_hit` 3–6 (`:53`), `increased_melee_damage_on_multiple_hits` +36% (`:201`), `increased_attack_cleave_on_multiple_hits` 1.4–2.0 (`:266`) |
| powersword_2h_p1 + flamer_p1 | `power_bonus_scaled_on_heat` 4% (`powersword_2h_p1:11`), `windup_increases_power` (`:293`), `infinite_melee_cleave_on_crit` 0.8 (`:343`); flamer `ammo_from_reserve_on_crit` 5 (`flamer_p1:279`), `negate_stagger_reduction_with_primary_on_burning` (`:182`), `power_scales_with_clip_percentage` 5% (`:138`) |
| forcesword_2h_p1 + forcestaff_p3 | `warp_charge_power_bonus` 5% (`forcesword_2h_p1:53`), `can_block_ranged` (`:93`), `warp_burninating_on_crit` 4 stacks/proc, max 12 (`:136`), `wind_slash_crits` 15s CD (`:205`); staff `warp_charge_critical_strike_chance_bonus` 5% (`forcestaff_p3:126`), `double_shot_on_crit` 5% (`:311`), `vents_warpcharge_on_weakspot_hits` 10% (`:355`), `increased_max_jumps` +1 flat (`:272`) |
| forcesword_p1 + forcestaff_p2 | see Blaze Force Sword; `dodge_grants_finesse_bonus` 60% (`forcesword_p1:269`), `elite_kills_grants_stackable_power` 12.5% (`:373`); staff `burned_targets_receive_rending_debuff` 4 (`forcestaff_p2:273`), Blaze Away (`:382`) |
| ogryn_pickaxe_2h_p1 + ogryn_rippergun_p1 | see Pickaxe; rippergun `targets_receive_rending_debuff_on_weapon_special` 16 stacks (`:156`), `stacking_crit_bonus_on_continuous_fire` 5% (`:226`), Blaze Away (`:313`), `bleed_on_crit` 6 (`:361`) |
| ogryn_club_p2 + ogryn_heavystubber_p1 | `targets_receive_rending_debuff` 4 (`ogryn_club_p2:99`), `staggered_targets_receive_increased_damage_debuff` 4 (`:256`), `increased_crit_chance_on_staggered_weapon_special_hit` 20% (`:367`); stubber `increased_suppression_on_continuous_fire` (`:96`), `consecutive_hits_increases_ranged_power` (`:280`) |
| powermaul_p2 + shotgun_p4 | maul `staggered_targets_receive_increased_damage_debuff` (`:41`), `damage_bonus_vs_electrocuted` (`:203`), `targets_receive_rending_debuff` (`:414`); shotgun `power_bonus_on_hitting_single_enemy_with_all` (`:220`), `bleed_on_crit` (`:270`), `crit_chance_on_hitting_multiple_with_one_shot` (`:309`) — values read on shotgun_p1 only (20%, 6, 12%) |
| saw_p1 + dual_stubpistols_p1 / needlepistol_p1 | saw `chained_hits_increases_power` (`:10`), `bleed_on_crit` (`:305`), `increased_weakspot_damage_against_toxin_status` (`:383`); dual stubs `followup_shots_ranged_damage` 20% (`:166`), `stacking_power_bonus_on_staggering_enemies` 5% ×5 (`:277`), `count_as_dodge_vs_ranged_on_close_kill` 1.0s (`:475`); needlepistol `target_hit_mass_reduction_on_weakspot_hits` (`:72`), `chained_weakspot_hits_increases_crit_chance` (`:359`) |
| powermaul_p3 + arc_rifle_p1 (1.12.0) | maul `staggering_hits_has_chance_to_stun` (`:218`), `targets_receive_rending_debuff` (`:271`), `enhanced_arc_jumps_angle` (`:372`), `arc_has_killing_blow_chance` (`:446`); rifle Blaze Away (`:60`), `stacking_crit_bonus_on_continuous_fire` (`:108`), `enhanced_arc_jumps_angle` (`:368`) |
| transonic_sword_transonic_knife_p1 + phosphor_pistol_p1 (1.12.0) | `dodge_grants_critical_strike_chance` (`:60`), `elite_kills_grants_stackable_melee_power` (`:164`), `rending_on_multiple_hits` (`:388`); pistol `rending_on_crit` (`:81`), `burninating_on_crit` (`:121`), `chance_to_explode_elites_on_kill` (`:473`) |
| maul_2h_p1 + meltagun_p1 (1.14.0) | `burned_melee_targets_receive_rending_debuff` (`:199`), `pass_past_armor_on_heavy_attack` (`:355`), `hit_mass_reduction_in_special_smoke` (`:395`); melta `chance_to_explode_elites_on_kill` (`:51`), `consecutive_hits_increases_ranged_power` (`:182`), `count_as_dodge_vs_ranged_on_weakspot` (`:328`) |
| combataxe_p2 + crossbow_p1 (1.14.0) | axe `guaranteed_melee_crit_after_crit_weakspot_kill` (`:320`), `weakspot_hit_resets_dodge_count` (`:427`); crossbow `crit_chance_based_on_aim_time` (`:10`), `bleed_on_ranged` (`:151`), Blaze Away (`:230`), `chained_weakspot_hits_increases_crit_chance` (`:309`) |

Rows without a value list template names only; read the file for T1–T4.

## Blessing Tier Value Scaling Pattern

Most blessings follow predictable T1→T4 scaling:
- Percentage buffs: typically T1 = ~70% of T4, linear steps
- Stack counts: 1/2/3/4 (rending debuffs, Lacerate). Exceptions: Uncanny Strike on sword/blade 2/4/6/8, rippergun special rending 10/12/14/16, `bleed_on_crit` 3–6 or 5–8, `guaranteed_melee_crit_on_activated_kill` 4/6/8/10
- Proc chances: 14%/16%/18%/20%
- Duration/cooldown: small increments (0.5s steps typically)

T4 is usually worth it — the T3→T4 step usually equals T1→T2. Exceptions with flat values: Haymaker bonus 0.6 at every tier (only the 5/4.5/4/3.5s cooldown scales), `crit_chance_based_on_aim_time` 0.1/stack (only stack duration scales), Surge staff `increased_max_jumps` +1.

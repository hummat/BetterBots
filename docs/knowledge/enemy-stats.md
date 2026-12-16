# Enemy Stats Reference (v1.14.3)

Source: `scripts/settings/difficulty/minion_difficulty_settings.lua` (health `:221-361`, hit_mass `:363-527`, power_level `:529-719`), `scripts/settings/difficulty/danger_settings.lua`, `scripts/managers/difficulty/difficulty_manager.lua`, breed files `scripts/settings/breed/breeds/**`. Re-verified 2026-12-16 against 1.14.3 (`185d23f04`); previous check 1.11.6.

## Difficulty Levels

Source: `danger_settings.lua:3-87`.

| Index | Name | Challenge | Resistance | Is Auric | Unlock |
|-------|------|-----------|------------|----------|--------|
| 1 | Uprising | 2 | 2 | no | 1 |
| 2 | Malice | 3 | 3 | no | 3 |
| 3 | Heresy | 4 | 4 | no | 9 |
| 4 | Damnation | 5 | 4 | no | 15 |
| 5 | Auric | 5 | 5 | yes | 30 |

**Tables are indexed by challenge, not danger index.** `get_minion_max_health` and `get_minion_attack_power_level` read `t[min(#t, challenge)]` (`difficulty_manager.lua:38-55`, same for `get_table_entry_by_challenge` `:62-66`). So Uprising reads entry 2, Damnation and Auric both read entry 5. Entry 1 is challenge 1 (no danger level uses it). Entry 6 (damage/hit-mass tables only) is reached when mutators raise challenge to 6 (`mutator_add_challenge`, `mutator_modify_challenge_resistance_scale_six_one` in `scripts/settings/mutator/templates/mutator_modify_pacing_templates.lua:257-262,532-556`; Havoc). `get_difficulty` (+1 on Auric, `:74-83`) is a separate index for `get_table_entry_by_difficulty` users.

## Health Scaling Multipliers

Source: `minion_difficulty_settings.lua:18-76`. Health tables have 5 entries, so challenge 6 reuses entry 5.

| Category | c1 (unused) | Uprising c2 | Malice c3 | Heresy c4 | Damnation/Auric c5 |
|----------|----------|--------|--------|-----------|-------|
| Horde | ×1 | ×1.25 | ×1.5 | ×2 | ×2.5 |
| Roamer | ×1 | ×1.25 | ×1.5 | ×2 | ×2.5 |
| Special | ×0.85 | ×1 | ×1.25 | ×1.5 | ×2 |
| Elite | ×0.75 | ×1 | ×1.25 | ×1.5 | ×2 |
| Monster | ×1 | ×1.25 | ×1.5 | ×2 | ×3 |

## Enemy HP by Breed (c1 base → Heresy c4 → Damnation/Auric c5)

Armor: breed `armor_type` (`:65-83` of each breed file); parenthesised zones are `hitzone_armor_override`. Explicit tables (not step helpers) noted as such.

### Horde
| Breed | Armor | Base | Heresy | Damn/Auric |
|-------|-------|------|------|-------|
| chaos_poxwalker | DR | 150 | 300 | 375 |
| chaos_newly_infected | unarmored | 120 | 240 | 300 |
| chaos_lesser_mutated_poxwalker | DR | 160 | 320 | 400 |
| chaos_mutated_poxwalker | DR | 180 | 360 | 450 |
| chaos_armored_infected | armored (legs/lower arms/head=unarmored) | 250 | 500 | 625 |

### Roamer
| Breed | Armor | Base | Heresy | Damn/Auric |
|-------|-------|------|------|-------|
| cultist_melee | unarmored (head=armored) | 275 | 550 | 688 |
| cultist_assault | unarmored | 200 | 400 | 500 |
| cultist_ritualist | unarmored | 1000 | 2000 | 2500 |
| cultist_vanguard (1.12.0) | unarmored (head=armored, shield=super_armor) | 350 | 1000 | 1450 (explicit) |
| renegade_melee | armored (head/upper legs=unarmored) | 250 | 650 | 815 (explicit) |
| renegade_vanguard (1.12.0) | armored (shield=super_armor, upper legs=unarmored) | 450 | 1250 | 1675 (explicit) |
| renegade_rifleman | armored (upper legs/arms=unarmored) | 150 | 400 | 500 (explicit) |
| renegade_assault | armored (legs/arms=unarmored) | 180 | 500 | 625 (explicit) |
| renegade_gunner | armored (upper legs=unarmored) | 450 | 1275 | 1700 (explicit) |
| renegade_berzerker | armored (torso/center_mass=super_armor) | 850 | 1875 | 2500 (explicit) |

### Special
| Breed | Armor | Base | Heresy | Damn/Auric |
|-------|-------|------|------|-------|
| chaos_hound | DR | 700 | 1050 | 1400 |
| chaos_armored_hound (1.11.0) | armored (lower limbs/tail=DR, head=super_armor) | 1100 | 1650 | 2200 |
| chaos_poxwalker_bomber | DR | 700 | 1050 | 1400 |
| chaos_poxwalker_spewer (1.14.0) | DR | 800 | 1200 | 1600 |
| renegade_netgunner | berserker | 450 | 675 | 900 |
| cultist_mutant | berserker | 2000 | 3000 | 4000 |
| cultist_flamer/renegade_flamer | berserker | 700 | 1050 | 1400 |
| cultist_grenadier | unarmored | 500 | 750 | 1000 |
| renegade_grenadier | armored (head/lower arms=unarmored) | 375 | 562.5 | 750 |
| renegade_sniper | unarmored | 250 | 375 | 500 |

### Elite
| Breed | Armor | Base | Heresy | Damn/Auric |
|-------|-------|------|------|-------|
| chaos_ogryn_gunner (Reaper) | **resistant** (shoulderguard/lower arms=super_armor, torso=armored) | 2000 | 3000 | 4000 |
| chaos_ogryn_bulwark | resistant (shield/arms/lower legs=super_armor) | 2400 | 3600 | 4800 |
| chaos_ogryn_executor (Crusher) | **super_armor** | 1350 | 4875 | 6500 (explicit) |
| renegade_executor (Mauler) | **armored** (head=super_armor) | 1250 | 2775 | 3700 (explicit) |
| renegade_plasma_gunner | **armored** (upper limbs=unarmored, head=super_armor) | 900 | 1350 | 1800 |
| renegade_radio_operator | armored (head/upper legs=unarmored) | 1000 | 1500 | 2000 |
| cultist_berzerker | berserker | 1000 | 1500 | 2000 |
| cultist_shocktrooper | armored (head/most limbs=unarmored) | 500 | 750 | 1000 |
| cultist_gunner | armored (head/limbs=unarmored) | 700 | 1050 | 1400 |
| renegade_shocktrooper | armored (arms/upper legs=unarmored) | 350 | 1125 | 1500 (explicit) |

### Boss/Monster
| Breed | Armor | Base | Heresy | Damn/Auric |
|-------|-------|------|------|-------|
| chaos_plague_ogryn | resistant | 20000 | 40000 | 60000 |
| chaos_ogryn_houndmaster (1.11.0) | resistant (head/left arm/canister=super_armor, legs=armored) | 22000 | 44000 | 66000 |
| chaos_beast_of_nurgle | resistant | 17500 | 35000 | 52500 |
| chaos_spawn | resistant | 15750 | 31500 | 47250 |
| chaos_daemonhost | resistant | 16000 | 32000 | 40000 (roamer steps) |
| chaos_daemonhost_torment (1.13.0) | resistant | 50000 | 107500 | 131067 (explicit) |
| renegade_twin_captain / _two | armored (toughness=void_shield; head=super_armor, most limbs=unarmored) | 24000 | 48000 | 72000 |
| renegade_wizard (1.13.0, Spillway boss) | armored (head/lower arms=DR; toughness=void_shield) | 45000 | 100000 | 150000 (explicit) |
| cultist_captain | **armored** (toughness=void_shield) | 14000 | 40000 | 50000 (explicit) |
| renegade_captain | **armored** (toughness=void_shield) | 16000 | 40000 | 50000 (explicit) |

(DR = disgustingly_resilient. All armor types source-verified at 1.14.3.) Mutator-only variants: `chaos_hound_mutator` 150 (special), `cultist_mutant_mutator` 1000 (special), `renegade_flamer_mutator` 700, `chaos_mutator_daemonhost` 16000 (roamer), `chaos_mutator_ritualist` 1000 (roamer), `nurgle_flies` 1000 (roamer).

### 1.11.0 additions — environment and expedition-only

| Breed | Role | Base | Notes |
|-------|------|------|-------|
| sand_vortex | living prop / hazard | `_roamer_health_steps(1000)` | `is_untargetable = true`, `challenge_rating = 30`, chaos faction — bots skip via the engine's `_is_valid_target` filter |
| attack_valkyrie | flying enemy (expedition) | `_roamer_health_steps(1000)` | `flying = true`, `airbound = true`, `faction_name = "imperium"` (hostile despite the faction string — engine targets via side relations, not faction), `fly_fast_speed = 40`. Only present in expedition mode maps. |

The Valkyrie sits in `side.ai_target_units` (master list) but not in `side.ai_ground_target_units` (since 1.11.0), because its `navigation_extension:move_medium()` is not `"ground"`. The bot's forced-priority broadphase ignores it; the scoring loop still picks it up.

## Hit Mass (Cleave Weight) — Key Values

Source: `minion_difficulty_settings.lua:363-527`. Ranges are 6-entry per-challenge tables (last entry = challenge 6).

| Category | Examples | Hit Mass |
|----------|----------|----------|
| Light horde | poxwalker, newly_infected, mutated poxwalkers | 1.0–1.5 |
| Heavy horde | armored_infected | 1.5–2.5 |
| Roamer | rifleman, renegade/cultist assault | 1.5–2.5 |
| Roamer melee | cultist_melee / ritualist 2.5–3, renegade_melee 3.5–4 | 2.5–4 |
| Specials | flamers, grenadiers, sniper 2; netgunner 3; hound 4; bomber 5; spewer 2.5 | 2–5 |
| Cultist elite | cultist_berzerker, cultist_gunner, cultist_shocktrooper; plasma gunner | 4.0 |
| Renegade elite | gunner, radio_operator 5–8; shocktrooper 5–6 | 5.0–8.0 |
| Vanguards (1.12.0) | cultist_vanguard 8, renegade_vanguard 12 | 8.0–12.0 |
| Berzerker/Executor/Mutant | renegade_berzerker, renegade_executor, cultist_mutant | 10.0 |
| Ogryn elite | bulwark, gunner, executor | 12.5 |
| Monster/Captain | plague ogryn, BoN, spawn, daemonhosts (incl. torment), houndmaster, cultist/renegade captain | 20.0 |
| Twin captains, renegade_wizard | renegade_twin_captain(_two), renegade_wizard | 4.0 |
| Armored Hound (1.11.0) | chaos_armored_hound | 8.0 |

## Cleave Budget Reference

| Preset | Attack Budget | Impact Budget |
|--------|--------------|---------------|
| no_cleave | 0.001 | 0.001 |
| single_cleave | 1–2 | 1–2 |
| double_cleave | 2–4 | 2–4 |
| light_cleave | 3–6 | 3–6 |
| medium_cleave | 4–9 | 4–9 |
| large_cleave | 5.5–10.5 | 5.5–10.5 |
| big_cleave | 8.5–12.5 | 8.5–12.5 |
| single_plus_cleave | 1–3 | 1–3 |
| double_plus_cleave | 2–5 | 2–5 |
| fold_cleave | 2.5 | 2.5 |

Source: `scripts/settings/damage/damage_profile_settings.lua:309-405`.

## Enemy Damage Output (Power Level by Difficulty)

Source: `minion_difficulty_settings.lua:78-144` (step helpers), `:529-719`. Indexed by challenge (see above).

| Source | c1 | Uprising c2 | Malice c3 | Heresy c4 | Damn/Auric c5 | c6 (mutator) |
|--------|----|----------|--------|--------|------|-------|
| Horde melee (`horde_default_melee`) | 300 | 400 | 600 | 800 | 1200 | 1600 |
| Renegade melee (`renegade_default_melee`) | 300 | 300 | 450 | 600 | 900 | 1050 |
| Berzerker melee | 400 | 600 | 800 | 1000 | 1200 | 1400 |
| Mauler (`renegade_executor_melee`) | 375 | 600 | 750 | 900 | 1200 | 1500 |
| Crusher (`chaos_ogryn_executor_melee`) | 500 | 800 | 1000 | 1200 | 1600 | 2000 |
| Ogryn melee (`chaos_ogryn_default_melee`) | 625 | 1000 | 1250 | 1500 | 2000 | 2500 |
| Reaper shot (`chaos_ogryn_default_ranged`) | 240 | 400 | 480 | 640 | 800 | 1120 |
| Renegade shot | 206 | 344 | 413 | 550 | 688 | 963 |
| Gunner / radio op shot | 244 | 406 | 488 | 650 | 813 | 1138 |
| Plasma gunner (650 since 1.12.0, was 550) | 488 | 813 | 975 | 1300 | 1625 | 2275 |
| Sniper | 125 | 175 | 200 | 300 | 350 | 600 |
| Bomber explosion / spewer | 200 | 250 | 300 | 350 | 400 | 500 |
| Daemonhost | 350 | 600 | 800 | 1000 | 1250 | 1600 |
| Plague ogryn / houndmaster melee | 250 | 400 | 600 | 700 | 800 | 1200 |

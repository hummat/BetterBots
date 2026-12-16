# Darktide Damage System (v1.14.3)

Source: decompiled Lua, re-verified 2026-12-16 against 1.14.3 (`Darktide-Source-Code` commit `185d23f04`). Previous checks: 1.10.7 (2026-03-09), 1.11.x spot check (2026-05-17).
Outgoing damage: `scripts/utilities/attack/damage_calculation.lua` (`DamageCalculation.calculate`, lines 46-133). Damage taken / toughness: `scripts/utilities/attack/damage_taken_calculation.lua`. Application: `scripts/utilities/attack/damage.lua`. Call sites: `scripts/utilities/attack/attack.lua:362` (calculate), `:526` (calculate_attack_result).

## Pipeline Summary (15 stages, in execution order)

Paths below are relative to `scripts/utilities/attack/` unless given in full.

1. **Armor type resolve**: minion with toughness left and a `toughness_armor_type` uses it instead of `armor_type` (`armor.lua:57-60`). `armor_penetrating` converts armored→unarmored, super_armor→armored for the ADM lookup only (`damage_profile.lua:16-19,102-106`).
2. **Power Level → Base Damage**: `base = 20 × scaled_PL × power_multiplier / 10000` (`damage_calculation.lua:235-244`, `power_level.lua:21-23`). `damage_output` is `{min=0, max=20}` for every armor type; no clamp on the result. `power_multiplier` comes from `power_distribution[attack]` (default 100) or, for ranged with dropoff, `lerp(near, far, √dropoff)` (`damage_profile.lua:419`). Non-ranged multipliers in (0,2) are scaled ×250 (attack) / ×50 (impact) (`damage_profile.lua:441-443`). `scaled_PL` = PL (diff ratio 10/10 = 1 above 200) × additive PL buff modifier (`power_level`, `melee_`/`ranged_`/`weakspot_`/`melee_heavy_power_level_modifier`, vs aggroed elites/monsters) (`power_level.lua:25-63,65-90`). Optional `target_settings.power_level_multiplier` scales PL first (`damage_calculation.lua:56-61`).
3. **Buff Multiplier Stack**: `buff_damage = base × (damage_stat_buffs × damage_taken_stat_buffs − 1) + melee_damage_bonus` (`damage_calculation.lua:651`). `damage_stat_buffs` = 1 + ~60 additive `(x − 1)` terms (damage, melee/ranged, vs elites/specials/horde/ogryn/monsters/captains, vs staggered/burning/bleeding/electrocuted, crit-chance-to-damage conversion, companion terms, `damage_profile.stat_buffs`, …), then × `damage_multiplier` (companion_damage_multiplier, smite_damage_multiplier) (`damage_calculation.lua:248-618`). Target side: `(damage_taken_modifier + melee_damage_taken_modifier − 1) × Π damage_taken_*_multiplier` (ranged/melee/ogryn/monster/captain/burning/warp/non-warp/toxic gas/hex source/per-breed) (`damage_calculation.lua:620-654`).
4. **Armor Damage Modifier (ADM)**: per armor type scalar from `target_settings` → `damage_profile` → `PowerLevelSettings.default_armor_damage_modifier` (`damage_profile.lua:191-203`). Ranged profiles with `armor_damage_modifier_ranged` lerp near/far **linearly** by dropoff (`damage_profile.lua:190`), with optional charged variants lerped by `charge_level`. Crits add `crit_mod` (default 0) and floor at 0.25 (`damage_profile.lua:214-229`).
5. **Rending**: see below (`damage_calculation.lua:66,72-90`). `damage = (base + buff) × rended_ADM`.
6. **Finesse Boost**: weakspot or crit (`damage_calculation.lua:92-98`). See below.
7. **Positional**: `backstab_damage` (+ profile `backstab_bonus`) and `flanking_damage`, each `damage × (mult − 1)`, added (`damage_calculation.lua:100-103,903-917`).
8. **Hitzone Multiplier**: breed `hitzone_damage_multiplier[attack_type][zone]` falling back to `.default[zone]`; skipped by `ignore_hitzone_multiplier` or `ignore_hitzone_multipliers_breed_tags` (`damage_calculation.lua:105-108,850-887`).
9. **DoT Multiplier**: breed `dot_damage_multiplier[damage_type]` (`damage_calculation.lua:109,889-901`).
10. **Armor-Type Stat Buffs**: `unarmored_damage`, `armored_damage`, `resistant_damage`, `berserker_damage`, `super_armor_damage`, `disgustingly_resilient_damage`; attacker then target stat buffs, multiplicative (`damage_calculation.lua:110-111,208-222`). Then profile `armor_stat_buffs_damage[armor_type]` names an extra attacker stat buff (`:113-118`).
11. **Diminishing Returns**: only if breed sets `diminishing_returns_damage`: `damage × easeInCubic(health%)` (`damage_calculation.lua:120,826-834`).
12. **Damage Brackets**: targets with keyword `saints_grudge_boss_damage_brackets` get per-hit damage compressed by fraction-of-max-health brackets (first 5% full, then ×0.8/0.6/0.4/0.25/0.1/0.02) (`damage_calculation.lua:121,836-850`, `damage_brackets.lua`, `scripts/settings/damage/damage_bracket_settings.lua`).
13. **Damage Efficiency**: UI/hit-type classification. `push` if profile `is_push` or ADM = 0 on non-super-armor; `negated` on shield hit with damage ≤ 0, on armored/super_armor with ADM ≤ 0.1 and no rending, and always on void_shield; `full` if ADM > 0.6; else `reduced` (`damage_calculation.lua:123-124`, `scripts/settings/damage/attack_settings.lua:29-37`).
14. **Force Field Short-Circuit**: target with `force_field_system` returns base damage only, efficiency full (`damage_calculation.lua:125-129`).
15. **Damage taken + application**: shield → toughness → ability-resource absorption → golden health → health (`damage_taken_calculation.lua:78-145`), then resist_death/unkillable clamps to 1 HP left and attacker `leech` heals `damage × leech` (`damage.lua:128-152`).

## Default Armor Damage Modifiers (attack power type)

Source: `scripts/settings/damage/power_level_settings.lua:93-114` (impact column for comparison). Breed armor: `armor_type =` in `scripts/settings/breed/breeds/**`.

| Armor | ADM attack | ADM impact | Enemies |
|-------|-----|-----|---------|
| unarmored | 1.0 | 1.0 | renegade sniper, cultist melee/assault/vanguard/grenadier, newly infected |
| armored | 0.5 | 0.5 | all scab infantry (melee, rifleman, assault, gunner, shocktrooper, berzerker, executor, vanguard, grenadier, plasma gunner, radio op), cultist gunner/shocktrooper, captains, armored hound/infected |
| resistant | 1.0 | 1.0 | bulwark, reaper (chaos_ogryn_gunner), ogryn houndmaster, chaos spawn, plague ogryn, beast of nurgle, daemonhost |
| berserker | 0.75 | 0.75 | mutant, dreg rager (cultist_berzerker), flamers, netgunner |
| super_armor | 0.0 | 0.5 | crusher (chaos_ogryn_executor) |
| disgustingly_resilient | 0.8 | 0.8 | poxwalker variants, bomber, spewer, chaos hound |
| void_shield | 0.8 | 0.8 | captain/twin/wizard void-shield toughness (`toughness_armor_type`); efficiency always "negated" |

## Rending Mechanics

Source: `damage_calculation.lua:66-90` (application), `:668-702` (`_rending_multiplier`), `scripts/settings/damage/armor_settings.lua:8-19`.

- `R = Σ(18 multipliers) − 18`, capped at 1 (no lower clamp). Sources: attacker `rending_multiplier`, target `rending_multiplier` (brittleness), backstab ×2 (attacker/target), flanking ×2, crit ×2 + `ranged_critical_strike_rending_multiplier`, vs staggered + melee vs staggered, vs electrocuted, vs burning, melee, melee heavy, ranged, warp attacks, close range (< 12.5 m).
- `R ×= rending_armor_type_multiplier`: 1 for armored/super_armor/resistant/berserker, 0 otherwise (unarmored, disgustingly_resilient, void_shield get no rending).
- Rended ADM:
  - ADM ≥ 1: `ADM + R × 0.25`
  - `1 − ADM < R`: `1 + (R − (1 − ADM)) × 0.25` (overdamage past 1.0 at 25%)
  - else: `ADM + R`
- `rending_damage = damage × (rended_ADM − ADM)`; feeds finesse and damage efficiency.
- Rending also doubles stagger strength contribution (`rending_stagger_strength_modifier = 2`, `scripts/settings/damage/stagger_settings.lua:105`).

## Finesse Boost (Weakspot/Crit)

Source: `damage_calculation.lua:713-824`, `scripts/settings/damage/power_level_settings.lua:123-194`, `scripts/settings/damage/weakspot_settings.lua`.

- Weakspot boost: `target_settings.finesse_boost[armor]` or default 0.5 (all armor). If damage after rending is 0, uses `finesse_boost_no_base_damage` instead (default armored 0.5, super_armor 0.25, void_shield 0.5, others 0). Presets: ninjafencer 0.75 all; smiter 0.1 (0.5 vs armored/DR/void_shield).
- Weakspot type modifier: headshot/weakspot/explosive_backpack ×1, `protected` −0.5, `protected_weakspot` ×0.25, `shield` → 0.
- Crit boost: `target_settings.crit_boost` or `damage_profile.crit_boost` or 0.5. Profiles can opt out with `no_finesse_boost` / `no_crit_boost`.
- `amount = min(weakspot + crit, 1)` → `curve({0,0.3,0.6,0.8,1}, amount) × boost_curve_multiplier_finesse` (default 0.5). Defaults: weakspot or crit alone = +30%, both = +50%.
- `finesse = max(rending_damage, damage, 0.2 × base_boost_damage) × curve_mult`. `base_boost_damage` is unbuffed base (armor converted via `boost_damage_armor_conversion`) + melee damage buffs (`:704-711`).
- Then × additive finesse buff multiplier: weakspot (`weakspot_damage`, ranged/melee weakspot, target `weakspot_damage_taken`, vs staggered/bleeding/toxin), crit (`critical_strike_damage` + melee/ranged), `critical_strike_weakspot_damage`, `finesse_modifier_bonus` + melee/ranged, `finesse_close_range_modifier` (ranged < 12.5 m).
- Crit ADM bonus (`crit_mod`): default 0 (`scripts/settings/damage/damage_profile_settings.lua:9`). Presets: `base_crit_mod` +0.5 (resistant +1), `finesse_crit_mod` +0.5 (resistant +2.35), `axe_crit_mod` +0.3 vs armored/resistant/super_armor, `saw_crit_mod` +0.15 (super +0.05), `transonic_crit_mod` +0.15 (super +0.075) (`damage_profile_settings.lua:176-306`).
- Minimum crit ADM: 0.25 (`damage_profile_settings.lua:10`); crits do at least 25% ADM even vs super_armor.

## Toughness Damage Absorption

Source: `damage_taken_calculation.lua:236-342` (player), `scripts/settings/toughness/archetype_toughness_templates.lua`, `scripts/settings/toughness/weapon_toughness_templates.lua`, `scripts/utilities/toughness/toughness_depleted.lua`.

Toughness damage ≠ raw damage. Formula (`:254-283`):
```
mod = state_modifier + profile.toughness_multiplier × weapon.toughness_damage_modifier − 1
mod ×= Π toughness_damage_taken_multiplier (+melee/ranged) × Σ toughness_damage_taken_modifier (+melee/ranged)
toughness_damage = clamp(damage × mod, 0, max_toughness)
melee: toughness_damage ×= profile.melee_toughness_multiplier × weapon.melee_damage_modifier
```
- Max toughness: `(template.max + toughness) × toughness_bonus + toughness_bonus_flat`. Base max: vet 120, psyker 75, zealot 125, ogryn 125, adamant 80, cryptic 100, broker 100, dauntless 125.
- State modifiers (dodging / sliding / sprinting): vet 1/0.5/1, psyker 0.5/0.5/1, zealot 0.5/0.5/0.5, ogryn 1/1/1, adamant 0.5/0.5/1, cryptic 0.5/0.5/1, broker 1/0.5/1, dauntless 0.5/0.5/1.
- Weapon templates: `auspex` toughness ×0.5, melee ×0.25, depleted → `block`; `luggable` melee ×0.25, depleted → `block`.
- Melee bleedthrough ALWAYS active (`:290-314`): `bleedthrough = lerp(damage, 0, min(toughness% × toughness_factor_spillover_modifier, 1) × melee_spillover_modifier)` (archetypes set no spillover modifier → 1; bolstered/yellow toughness forces factor 1).
- Ranged/other (`:315-335`): nothing reaches health until toughness breaks; on break, `spill_over` passes `damage − remaining_toughness` (overrides: `block` 0, `all_damage_spill_over`, `half_damage_spill_over`).
- After toughness: `damage_taken_percentage_absorbed_by_<ability>_resource` buffs drain ability resource at 0.5 per damage (`:179-226`), then golden health, then health.

## Key Constants

| Setting | Value | Source |
|---------|-------|--------|
| Default power level | 500 | `power_level_settings.lua:9` |
| Power level range / min cap | 0–10000 / 200 | `power_level_settings.lua:7-10` |
| Damage output per PL fraction | 0–20 | `power_level_settings.lua:21-54` |
| Default attack / impact power distribution | 100 / 5 | `power_level_settings.lua:115-118` |
| Default crit/weakspot boost | 0.5 each | `power_level_settings.lua:142-151,182` |
| Default boost curve multiplier | 0.5 | `power_level_settings.lua:183` |
| Finesse min damage multiplier | 0.2 | `power_level_settings.lua:194` |
| Min crit ADM | 0.25 | `damage_profile_settings.lua:10` |
| Overdamage rending multiplier | 0.25 | `armor_settings.lua:8-13` |
| Close / far range threshold | 12.5 m / 30 m | `damage_settings.lua:18-25` |
| Max stagger count bonus | 2.5× (`clamp((1+count)/1.5, 1, 2.5)`) | `stagger_calculation.lua:83` |
| Bleed | 16 stacks, tick 0.5 s, duration 1.5 s, PL = smoothstep(stacks/16) × 500 | `scripts/settings/buff/weapon_buff_templates.lua:253-280` |
| Rending stagger modifier | 2× | `stagger_settings.lua:105` |

## Breakpoint Methodology

To check if weapon X can kill enemy Y in N hits at difficulty D:
1. Get weapon's `power_distribution.attack` → base damage
2. Apply all relevant buff multipliers (talents + blessings + perks); they scale base before armor
3. Apply ADM for enemy's armor type (crit: + `crit_mod`, floor 0.25)
4. Apply rending if any (from blessings/talents/crit)
5. Apply finesse if weakspot/crit
6. Apply hitzone multiplier and armor-type stat buffs
7. Compare total per-hit damage to enemy HP at difficulty D
8. `hits_to_kill = ceil(enemy_hp / damage_per_hit)`

Critical breakpoints players optimize:
- One-shot Ragers (renegade_berzerker) on Damnation
- Two-hit Crushers (chaos_ogryn_executor, super_armor) on Auric
- One-shot specials (hound, bomber, netgunner) at range
- Horde cleave efficiency (damage × targets per swing)

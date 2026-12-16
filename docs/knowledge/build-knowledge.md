# Build Optimization Knowledge (v1.14.3)

Source: decompiled source + web research, compiled 2026-03-09. Game values re-verified against
Darktide 1.14.3 (`Darktide-Source-Code` commit `185d23f04`); paths under `scripts/`. Meta, tier
list and community sections are web research, not source.
Full meta builds: `../classes/meta-builds-research.md`. Per-class talent values: `class-talents.md`.

## Class Base Stats

| Archetype | HP | Toughness | Base stamina (+weapon) | Wounds (Damn) | Dodge TDR | Base crit |
|-----------|----|-----------|------------------------|---------------|-----------|-----------|
| veteran | 150 | 120 | 2 | 2 | 1.0 (none) | 10% |
| zealot | 200 | 125 | 3 | 2 | 0.5 | 5% |
| psyker | 150 | 75 | 1 | 2 | 0.5 | 10% |
| ogryn | 300 | 125 | 4 | 3 | 1.0 (none) | 2.5% |
| adamant | 200 | 80 | 3 | 2 | 0.5 | 7.5% |
| broker | 150 | 100 | 3 | 2 | 1.0 (none) | 10% |
| cryptic | 150 | 100 | 3 | 2 | 0.5 | 7.5% |
| dauntless | 200 | 125 | 2 | 2 | 0.5 | 5% |

Sources:
- HP and base crit: `settings/archetype/archetypes/<a>_archetype.lua` (`health`, `base_critical_strike_chance`).
- Toughness `max` and the dodging modifier: `settings/toughness/archetype_toughness_templates.lua:11-159`. Zealot also takes ×0.5 while sprinting; Ogryn takes ×1 while sliding (`:60`, `:79`).
- Stamina: `settings/stamina/archetype_stamina_templates.lua:5-62`. Weapon stamina adds on top and varies by weapon.
- Wounds by difficulty, from lowest to Damnation: 4/3/3/2/2 for every class except Ogryn, which has 5/4/4/3/3 (`settings/difficulty/player_difficulty_settings.lua:5`). Sisters' `dauntless_aura_global_effect` gives human players +1 wound.
- Dodge `base_distance`: 2.5m default, zealot and broker 2.5m with speed curves built on 2.75m, psyker/adamant/cryptic 2m, ogryn 3m (`settings/dodge/archetype_dodge_templates.lua`). Sisters use the default template (`dauntless_archetype.lua:60`).

## Coherency — Critical for Survivability

- Radius: 8m, stickiness 20m/2s (`settings/player_character/player_character_constants.lua:909-912`). Daisy-chains.
  - `coherency_radius_modifier` scales both the radius and the stickiness limit (`extension_systems/coherency/unit_coherency_extension.lua:148-173`).
  - `coherency_aura_lingers` removes the stickiness limit.
- `coherency_toughness_regen` is a stepped buff (`settings/buff/player_buff_templates.lua:198-234`). Each step is one more unit in coherency, self included:
  - alone ×0
  - 1 ally ×0.5
  - 2 allies ×0.75
  - 3 allies ×1.0 (5 toughness/s)
  - up to ×2.0 at 8 stacks
- **0 allies = 0 toughness regen.**
- Coherency regen runs only when no enemy occupies a melee slot on you (`num_occupied_slots == 0`), unless a buff sets `in_combat_toughness_coherency_regen_rate_multiplier` above 1 (Skitarii regen aura) (`extension_systems/toughness/player_unit_toughness_extension.lua:126-147`).
- Base regen is 5/s moving or still; the delay is 3s.
- Melee kill recovery: 5% max toughness for all classes (`archetype_toughness_templates.lua`, `recovery_percentages`).
- Zealot's coherency talent sets `toughness_min_stack_override = 2` (`talent_settings_zealot.lua:281`, read at `player_buff_templates.lua:244`), so a solo Zealot still regenerates as if one ally were present.

## Talent System Architecture

- DAG tree, 30 points.
- Nodes per class in 1.14.3: veteran 77, zealot 83, psyker 82, ogryn 87, adamant 87, broker 80, cryptic 98, dauntless 102.
- Node types: `start`, `default`, `stat`, `ability`, `ability_modifier`, `tactical`, `tactical_modifier`, `aura`, `keystone`, `keystone_modifier`. Sisters use `ability_choice` and `ability_choice_modifier` instead of ability/tactical/aura nodes.
- `base_talents` are merged into every profile by `PlayerTalents.add_archetype_base_talents`. A base talent is skipped when a selected talent claims its `target_slot` (`utilities/player_talents/player_talents.lua:79-110`). Details: `talent-system.md`.
- Passive buffs are added with `buff_extension:add_externally_controlled_buff()`. Coherency buffs go through `coherency_system:add_external_buff()` (`extension_systems/talent/player_unit_talent_extension.lua:174`, `:188`).

## Key Talent Values (build-relevant)

### Veteran
- Volley Fire: 30s CD, 6s (9s with Big Game Hunter). Base +15% ranged and +15% weakspot; +25%/+25% with the outlines talent.
- Ammo aura: an elite/special kill gives coherency 0.25% ammo (0.5% improved), 5s CD (`talent_settings_veteran.lua:106-107`).
- ADS-drain crit: +25% crit chance, costs 0.33 stamina/s (`:178`).
- Sniper's Focus: 10 stacks (15 improved), 5s.
- Focus Target: the tagged enemy takes ×1.05 damage per stack, max 4 (6 with talent).
- Clip size +25%. Ammo reserve +25%.

### Zealot
- Chastise: 30s CD, 7m dash, +50% toughness. The first melee hit within 3s gets +25% damage, +100% melee crit and +100% rending.
- Martyrdom, per missing segment (max 5): +10% melee damage, +7.5% TDR, +6% melee attack speed.
- Dodge damage stacking: +5% per stack, max 3, 8s.
- Hit stacking: +4% per hit, max 5, 5s. Kill stacking (+10%) is not in the 1.14.3 tree.
- Stealth CDR: monster 50%, ogryn 30%, other 15%.
- Sprint: +10% speed, −10% cost.

### Psyker
- Venting Shriek: 30s CD, 30m, 500 PL. Smite is a peril-driven blitz with no cooldown.
- Scrier's Gaze: 25s CD, +1% per stack, max 30.
- Glass cannon: toughness replenish ×0.7, warp charge ×0.6.

### Ogryn
- Tank passives (base): −20% damage taken, −25% TDR.
- Attack speed stacking: +2.5% per stack, 5 stacks, 5s (`talent_settings_ogryn.lua:70-74`).
- Block power stacking (+10% impact, 8 stacks) has no 1.14.3 tree node.

### Arbites / Hive Scum / Skitarii / Sisters
- Arbites Stance: 50s, ×0.3 damage taken, +20% power. Charge: 20s.
- Rampage: +35% melee power, ×0.75 damage taken, no exhaust (`use_exhaust = false`).
- Skitarii: all combat abilities spend shared "Power" charges (25s each, 3 base).
- Sisters: no cooldowns. All six abilities spend faith (100 max, 1/s) from one pool, and either slot can hold any of them.

## Perk System (Universal, T1→T4)

| Perk | T1 | T4 |
|------|----|----|
| Armor-type damage (+unarmored/armored/etc.) | +10% | +25% |
| Crit chance | +2% | +5% |
| Crit damage | +4% | +10% |
| Weakspot damage | +4% | +10% |
| Flat damage | +1% | +4% |
| Damage vs elites/hordes/specials | +4% | +10% |
| Stamina | +1 | +2 |
| Reload speed (ranged) | +5% | +10% |
| Block cost reduction (melee) | -5% | -20% |

## Current Meta (Havoc 40, March 2026)

### Tier list
S: Hive Scum (mobility, DPS, ranged immunity), Psyker (versatile, dome shield)
A: Veteran (team support), Ogryn (taunt, boss damage)
B: Arbites (stagger/tank, selfish)
C: Zealot (contested by Hive Scum for melee slot)

### Standard comp
1. Veteran — Voice of Command, Plasma Gun (sniper + ammo gen)
2. Zealot — Chorus, Relic Blade/Duelling Sword + Flamer (frontline + team toughness)
3. Psyker — Telekine Shield (Dome), Inferno Staff (support + horde clear)
4. Ogryn — Loyal Protector (Taunt), Pickaxe + Heavy Stubber (tank + boss)

### Key balance changes (2025-2026)
- March 2025: Full Ogryn rework (+14 talents), Psyker buffs
- Sept 2025: Vet/Zealot/Psyker tree reworks, Power Falchion, Scab Plasma Gunner
- Dec 2025: Hive Scum launch
- Feb 2026: Stimm Lab rework, talent adjustments (1.10.7)
- 1.12: Skitarii (`cryptic`) class DLC. 1.14: Sisters (`dauntless`) class DLC. Current game version: 1.14.3.

## Community Resources

- **Build planner**: GamesLantern Build Editor
- **Breakpoint calc**: Wartide breakpoint calculator
- **Survivability calc**: Desmos calculator (community-made)
- **Datamined stats**: Steam enemy stats guide, curio/stimm mechanics guide
- **YouTube optimizers**: Reginald, Mister E., Ryken XIV, cashcrop_, Hank
- **Steam class guides**: Ogrynomicon, Psyker's Atheneum (8 comprehensive guides)
- **Community hubs**: Official Discord (~130k), r/DarkTide, Fatshark Forums

## Curio Meta (Universal)

- 3× Blessed Bullet (Combat Ability Regen > Toughness Regen Speed > Gunner DR)
- Defense always trumps offense at Havoc/Auric
- Toughness regen speed stacks multiplicatively with coherency modifier

## Weapon Damage Profile Pattern

Each weapon attack has:
- `power_distribution.attack` — base power budget (e.g., lasgun killshot: 50–350 depending on mark)
- `armor_damage_modifier` — per armor type, often near/far lerp for ranged
- `cleave_distribution` — hit mass budget (single_cleave through big_cleave)
- `crit_boost` — additional crit ADM bonus
- Mark variants override power_distribution and select armor mods

Example breakpoint check: Kantrael MG XIIa headshot vs Damnation Rifleman (400 HP):
- Power: 175–350, ADM unarmored: ~0.8, finesse boost (headshot): ~0.5
- Approximate: 20 base × (buff stack) × 0.8 ADM × (1 + finesse) — needs full calc with actual buff values

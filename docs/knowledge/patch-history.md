# Darktide Balance Patch History (Mar 2025 — Dec 2026)

Source: official patch notes + community analysis, compiled 2026-03-09, extended 2026-05-17 with 1.11.0–1.11.6 and 2026-12-16 with 1.11.7–1.14.3 from the decompiled source (`git -C Darktide-Source-Code log` / `git diff` between version commits).

## Patch Timeline

| Patch | Version | Date | Type |
|-------|---------|------|------|
| Nightmares & Visions | 1.7.x | Mar 2025 | Ogryn rework |
| Battle for Tertium | 1.8.0 | Jun 2025 | Arbites DLC, weapon balance |
| Hotfix #73 | 1.8.5 | Aug 2025 | Hot Shot blessing fix |
| Bound by Duty | 1.9.0 | Sep 2025 | Class rebalance, enemy HP |
| Hotfix #78-80 | 1.9.2-1.9.4 | Sep-Oct 2025 | Plasma Gunner nerfs, talent tuning |
| No Man's Land | 1.10.0 | Dec 2025 | Hive Scum DLC |
| Hotfix #83 | 1.10.2 | Dec 2025 | Boom Bringer buff |
| Patch 1.10.6 | 1.10.6 | Feb 2026 | Stimm rework, Rampage exhaust disabled |
| Patch 1.10.7 | 1.10.7 | Feb 2026 | Far range damage fix |
| Warband | 1.11.0 | Mar 2026 | New enemies (Chaos Ogryn Houndmaster, Armored Hound), profile validator, all-class rebalance |
| Hotfix 1.11.1 | 1.11.1 | Mar 2026 | Stability |
| Patch 1.11.2 | 1.11.2 | Mar 2026 | Scripts + content fixes |
| Patch 1.11.3 | 1.11.3 | Mar 2026 | Veteran/Zealot tuning |
| Patch 1.11.4 | 1.11.4 | Apr 2026 | Adamant/Broker keystone tuning |
| Patch 1.11.5 | 1.11.5 | Apr 2026 | Buff template refactor (proc_buff → server_only_proc_buff) |
| Patch 1.11.6 | 1.11.6 | May 2026 | Skulls and Guns live event |
| Patch 1.11.7 | 1.11.7 | May 2026 | Weapon extension fix + dev params only (`8262534fe`) |
| Skitarii DLC | 1.12.0 | Jun 2026 | Cryptic (Skitarii) class, Vanguard enemies, new weapons, smart-tag settings rework (`dee7681bb`) |
| Patches 1.12.1–1.12.5 | 1.12.x | Jun — Aug 2026 | Fixes; ability-extension and archetype tuning (`c49f2e0b5` … `0f0cb4599`) |
| 1.13.0 | 1.13.0 | Sep 2026 | Ability resource model, talent format, toughness rebase, bot projectile targeting, Spillway wizard + torment daemonhost (`419fe18d4`) |
| Patches 1.13.1–1.13.4 | 1.13.x | Oct 2026 | Fixes (`7e662fcda` … `e46b8926c`) |
| Sisters DLC | 1.14.0 | Dec 2026 | Dauntless (Sisters Novitiate) class, smart-tag ID API, spewer enemy, golden health, damage brackets (`293af811c`) |
| Patches 1.14.1–1.14.3 | 1.14.x | Dec 2026 | Fixes: Brain Burst charge, Sisters buffs, crossbow, health extension (`53cc427fa`, `7c1725139`, `185d23f04`) |

## Critical Changes Affecting Build Optimization

### Enemy HP Increases (Bound by Duty 1.9.0)
Many breakpoints broke with this patch:
| Enemy | Damn HP old → new | Auric old → new |
|-------|-------------------|-----------------|
| Crusher | 3600 → 6500 | — |
| Scab Rager | 2000 → 2500 | — |
| Scab Mauler | 3000 → 3700 | — |
| Scab Gunner | 1200 → 1700 | — |
| Scab Shooter | 375 → 500 | — |
| Scab Stalker | 450 → 625 | — |
| Captains | 35-40k → 40-50k | — |

### Class Base Stat Changes
| Class | Stat | Old | New | Patch |
|-------|------|-----|-----|-------|
| Ogryn | Toughness | 50 | 75 | N&V Mar 2025 |
| Ogryn | Stamina regen | 1/s | 1.5/s | BbD Sep 2025 |
| Zealot | Toughness | 70 | 100 | BbD Sep 2025 |
| Arbites | Toughness | 100 | 80 | BbD Sep 2025 |
| Veteran | Stamina regen delay | 1s | 0.75s | BbD Sep 2025 |

### Keystone Changes
- Heavy Hitter: 5% dmg × 5 stacks → 3% × 8 stacks (24% max, was 25%, but now includes TDR + cleave + stagger)
- Martyrdom: 8% × 7 stacks → 10% × 5 stacks (50% max, was 56%)
- Execution Order: 15% → 10% damage
- Feel No Pain: toughness regen 2.5% → 3%; TDR 2.5% → 3%
- Burst Limiter Override: proc 8% → 15%

### Key Talent Nerfs
- Chorus bonus toughness: 20 → 15 per pulse (total 100 → 75)
- Dome CD: 40s → 45s
- Covering Fire: range 5 → 8m but damage 20% → 15%
- Loyal Protector CD: 45s → 50s
- Castigator's Stance CD: 45s → 50s

### Key Talent Buffs
- Shroudfield backstab: 100% → 150%
- Krak Grenade: 2 → 3 charges, fuse 2s → 1s
- Infiltrate: Surprise Attack now baseline
- Exec Stance: new 10% toughness/s regen
- Weapon Specialist ranged duration: 5s → 10s
- Ogryn Lucky Streak crit damage: 50% → 75%
- Ogryn Simple Minded corruption resist: 30% → 40%

### Hive Scum Balance (1.10.0–1.10.6)
- Rampage exhaust: **REMOVED** in 1.10.6 — no longer penalizes after ability ends
- Boom Bringer: 2 → 3 ammo, far range damage 900 → 1300
- Chem Grenade duration: 20s → 15s
- Nimble dodge bonus: +25% multiplicative → +0.15s flat
- Stimm durability track: toughness regen → toughness replenishment

### Weapon Balance Highlights
- Combat Shotguns: +20-25% damage, +15-30% ammo reserves (1.8.0)
- Helbore Lasguns: ADM buffs across board (+10-25% vs multiple armor types)
- Devil's Claw Swords: Light damage +50%, heavy unyielding ADM 0.75 → 1.25
- Ogryn Bully Clubs: light +23%, heavy +25% damage
- Heavy Eviscerators: Maniac ADM 0.5 → 0.9, Carapace ADM 0.1 → 0.25
- Shock Mauls: light +15%, heavy +14% damage, better dodges
- Relic Blade Overload impact: 25 → 62 (inner), 15 → 35 (outer)

### Scab Plasma Gunner (1.9.0–1.9.3)
- Introduced in BbD with 950 HP, 650 power, 0.5s aim, 1.5s shoot CD
- Nerfed in 1.9.2: HP 950→900, power 650→550, aim 0.5→0.75s, shoot 1.5→2.4s, wall pen removed
- Adjusted in 1.9.3: shoot 2.4→2.0s, dodge window 0.7→0.6s

### Pacing Fix (Nightmares & Visions)
- Coordinated strikes at Damnation/Auric: 90% → 30% occurrence rate
- This was a major difficulty reduction — fewer simultaneous special/elite spawns

## Known Gaps
- Hotfixes #74-77: stability only, no balance
- Some undocumented/"stealth" changes reported by community but not verified with datamined values
- Blessing tier-by-tier changes beyond Ceaseless Barrage not fully documented
- 1.11.1–1.11.5 patch descriptions in the timeline table are inferred from script diffs, not official patch notes — only 1.11.0 (Warband) and 1.11.6 (Skulls and Guns event live) have firm public labels
- 1.11.7–1.14.3 entries are script-diff only; "Skitarii DLC" / "Sisters DLC" are descriptive labels, not official patch names

## Warband and after (1.11.0 — 1.11.6, Mar — May 2026)

Cutoff for the detailed entries below: decompiled commit `0f4a44b` (1.11.6, May 11 2026). All 1.11.x changes are sourced from the script diff between `f63d836` (1.11.3) and HEAD plus broader 1.11.0 baseline diffs against 1.10.7.

### New enemies and props (1.11.0)

| Breed | HP | Notable fields | Where |
|-------|----|-----------------|-------|
| `chaos_ogryn_houndmaster` | 22 000 | `is_boss = true`, `challenge_rating = 8`, `smite_stagger_immunity = true`; summons chaos hounds | `scripts/settings/breed/breeds/chaos/chaos_ogryn_houndmaster_breed.lua` |
| `chaos_armored_hound` | `_special_health_steps(1100)` | armor `resistant`, hit-mass 8, `stagger_resistance = 2`, `can_be_used_for_all_factions = true` | `scripts/settings/breed/breeds/chaos/chaos_armored_hound_breed.lua` |
| `chaos_plague_ogryn` (variant) | matches plague ogryn baseline | new breed file alongside existing plague ogryn — variant rather than wholly new | `scripts/settings/breed/breeds/chaos/chaos_plague_ogryn_breed.lua` |
| `sand_vortex` | `_roamer_health_steps(1000)` | `breed_type = living_prop`, `is_untargetable = true`, `challenge_rating = 30`, chaos faction | `scripts/settings/breed/breeds/sand_vortex_breed.lua` |
| `attack_valkyrie` | `_roamer_health_steps(1000)` | `flying = true`, `airbound = true`, `faction_name = "imperium"` (hostile despite faction string), `fly_fast_speed = 40`, `challenge_rating = 30` — expedition-specific | `scripts/settings/breed/breeds/valkyrie/attack_valkyrie_breed.lua` |

Side effects on existing entries: Poxwalker Bomber `hit_mass = 2.5 → 5` in `minion_difficulty_settings.lua`.

### Profile validation (1.11.0)

`scripts/extension_systems/unit_templates.lua` (lines 334 and 1037) and `scripts/utilities/profile_utils.lua:_convert_profile_from_lookups_to_data` now gate `TalentLayoutParser.validate_talent_layouts(...)` on `not profile.is_local_profile`. The validator strips talents that can't traverse back to a start node in the tree layout. This combined with `ProfileSynchronizerClient.set_profile` overwriting BotPlayer profiles caused the #65 P0 crash; the fix is `is_local_profile = true` on resolved bot profiles plus a one-shot `set_profile` hook. See `docs/bot/profiles-spawning.md` section 9.4.

### Veteran rebalance (1.11.0 + 1.11.3)

- Volley Fire / Executioner's Stance: duration **5s → 6s**; with Big Game Hunter, **8s → 9s** (`talent_settings_veteran.lua:74-75`).
- Voice of Command cooldown **30s → 40s** (`talent_settings_veteran.lua:189`). Revive-talent variant scales accordingly.
- Infiltrate cooldown **45s → 40s** (`talent_settings_veteran.lua:7`).
- Grenade replenishment: single 60s timer replaced with per-grenade-type timers — Krak 90s, Frag 60s, Smoke 60s, with a 75s global fallback (`talent_settings_veteran.lua:136`, fields `krak_time`, `frag_time`, `smoke_time`, `grenade_replenishment_cooldown`).
- Several Veteran `proc_buff` templates reclassified to `server_only_proc_buff` (1.11.5). BetterBots is host-side in Solo Play so the change is transparent; mods that read these buff states on dedicated-server clients lose authoritative access.

### Zealot rebalance (1.11.0)

- `zealot_stealth_cooldown_regeneration` implementation moved from a `passive` buff template to a `special_rule` (`zealot_invisibility_refund_cooldown`).
- `on_dodge_block_cost_multiplier` **0.75 → 0.5**.
- Several keystone proc events tightened — Fervent Fury proc chain refactored into `specific_check_proc_funcs` / `specific_proc_func` split with a new `on_bleeding_minion_death` event.

### Hive Scum (Broker) rebalance (1.11.0 + 1.11.4)

`broker_talents.lua` is the largest single 1.11.x diff (+563 lines).

- Adrenaline Junkie keystone: base stack grant changed from `on_hit` to `on_kill`. The on-hit proc is kept as a sub-proc rather than the primary trigger.
- New passive nodes: `broker_passive_increased_dodges` (+1 consecutive dodge), `broker_passive_longer_dodges` (+50% dodge distance), `broker_passive_replenish_toughness_while_toxined_enemies_in_proximity` (15m, 0.2s check, +1%/s toughness per tick, tracks up to 10 enemies).
- Flash grenade max charges **3 → 2 (default)** and **5 → 2 (improved)** — both variants now identical at 2 charges (`talent_settings_broker.lua:200,204`).
- Rampage Exhaust template was never deleted in 1.10.6 as the older entry above claims — `broker_punk_rage_exhaustion` still exists in `broker_buff_templates.lua:745` and `talent_settings_broker.lua:143-169`. The actual change is `use_exhaust = false` (1.10.6+), which disables it without removing the data.

### Arbites (Adamant) rebalance (1.11.4)

Companion keystone retuning across `talent_settings_adamant.lua`:

- damage `0.25 → 0.20`
- damage_taken_multiplier `0.20 → 0.30`
- damage_talent_damage `0.05 → 0.075`
- damage_talent_duration `10s → 12s`
- damage_talent_stacks `10 → 6`
- coherency toughness `0.10 → 0.075`
- keystone max_stacks `30 → 20`
- weapon swap stacks `15 → 1`
- new tuning fields: CDR `33%/12s`, crit_chance `10%`, ranged power level modifier, toughness_damage_taken_multiplier `0.8`

### Ogryn (1.11.x)

- `ShoutAbilityImplementation` module renamed to `ShoutAbility`. Both `action_ogryn_shout.lua` and `action_adamant_shout.lua` were touched. No BetterBots hook surfaces reference the old name (verified `rg ShoutAbilityImplementation` in `scripts/mods/BetterBots/`), so this is a doc-only concern.

### Havoc corruption fallback (1.11.x)

`havoc_buff_templates.lua` now exposes `CORRUPTION_FALLBACK_RANKS_PER_CHALLENGE = {5, 10, 15, 20, 25}`. When the Havoc extension is absent, the Corruption mutator scales by difficulty rank instead of Havoc rank — letting Corruption work outside Havoc mode.

### Skulls and Guns live event (1.11.6)

New coherency-driven team buff system: `scripts/settings/buff/live_event_buff_templates/live_event_skulls_guns_buff_templates.lua`. Placing a Skull in the world grants stacking buffs per additional player in coherency range:

- +12.5% damage per extra player (multiplicative)
- +5% toughness damage reduction per extra player
- +5% attack speed per extra player
- +10% movement speed per extra player

Max 5 stacks, smoothed by a 2.5s decay rate. Bots benefit from the buff if a player places a Skull near them; BetterBots has no module that picks up Skulls itself.

### Net effect on BetterBots heuristics

None of the above breaks the mod at runtime. Heuristics read live ability state via `combat_ability:remaining_cooldown()` and similar, so the numeric drift above only matters for human-facing tuning thresholds. The only soft gotcha is the new Chaos Ogryn Houndmaster — bots engage it generically via `is_boss`, but there is no "kill the summoner first" tactic; reports of bots ignoring summoned hounds in favour of the boss are expected.

## Skitarii, resource model, Sisters (1.11.7 — 1.14.3, May — Dec 2026)

Commits: 1.11.7 `8262534fe`, 1.12.0 `dee7681bb`, 1.12.5 `0f0cb4599`, 1.13.0 `419fe18d4`, 1.13.4 `e46b8926c`, 1.14.0 `293af811c`, 1.14.2 `7c1725139`, 1.14.3 `185d23f04`.

### 1.12.0 — Skitarii (`dee7681bb`)

- New archetype `cryptic` (Skitarii): `scripts/settings/archetype/archetypes/cryptic_archetype.lua`, `cryptic_breed.lua`, `cryptic_abilities.lua` (servo-skull order, discharge, precision stance, chordclaw, force field, arc grenade), toughness 100, dodge/slide 0.5 (`archetype_toughness_templates.lua:110-129`). Companion `companion_servo_skull_breed.lua`.
- New enemies: `cultist_vanguard` (350 → 1450 HP, unarmored, shield super_armor, hit-mass 8) and `renegade_vanguard` (450 → 1675 HP, armored, hit-mass 12) (`minion_difficulty_settings.lua:292-298,348-354`).
- Renegade plasma gunner shot power `_step_dmg_ranged(550)` → `650` (`minion_difficulty_settings.lua:578`).
- New weapon families (bespoke traits): arc rifle, galvanic rifle, phosphor pistol, power maul p3, power sword p3, transonic sword + knife (`scripts/settings/equipment/weapon_traits/weapon_traits_bespoke_*.lua`).
- `smart_tag_settings.lua` +177 lines, `smart_tag_system.lua` / `smart_tag_extension.lua` reworked; `player_unit_ability_extension.lua` +230.

### 1.13.0 (`419fe18d4`)

- **Ability resource model.** Abilities gained `resource_cost_per_charge` / `resource_regen_per_second`; `PlayerUnitAbilityExtension.use_ability_charge` replaced by `consume_ability_usage_cost` (`player_unit_ability_extension.lua`, 1282-line diff). `ability_type` removed from ability definitions: the slot now comes from the talent node's `target_slot`. Curio/talent stats moved from `ability_cooldown_modifier` to `combat_ability_resource_regen_modifier` (curio perk itself only in 1.14.0).
- **Talent format.** Profile talents are `{ tier, target_slot, node_name }` records built by `TalentLayoutParser.selected_talents_from_selected_nodes` (`scripts/ui/views/talent_builder_view/utilities/talent_layout_parser.lua:115-150`). Old `name = tier` profiles crash the parser (`player_talents.lua:42`); BetterBots fixed in v1.2.4 (#118). See `talent-system.md`.
- **Toughness rebase** (`archetype_toughness_templates.lua`): veteran 100 → 120, zealot 100 → 125, ogryn 75 → 125.
- **Damage taken:** `damage_taken_percentage_absorbed_by_<ability>_resource` absorption step after toughness (`damage_taken_calculation.lua:181-226`); breed `dot_damage_multiplier` (`damage_calculation.lua:889-901`).
- **Bots:** `BotPerceptionExtension._update_incoming_projectile` lets bots target incoming enemy projectiles (`bot_group:incoming_projectile_for`, random 2–30 m target range, melee ≤ 2.5 m) (`bot_perception_extension.lua`, `scripts/extension_systems/group/bot_group.lua` +167). `bt_bot_shoot_action` / `bt_bot_melee_action` fall back to unit position when the aim node is missing. `bot_settings.lua` gains `bot_names` and the `incoming_projectile` blackboard fields.
- New enemies: `renegade_wizard` (Spillway boss, 45 000 → 150 000 HP, armored + void-shield toughness) and `chaos_daemonhost_torment` (50 000 → 131 067 HP) (`minion_difficulty_settings.lua:249-255,270-276`).
- New weapon families: ogryn 2h hammer, ogryn thumper p3, shotgun p3. Double-tag templates for adamant/cryptic (`scripts/settings/smart_tag/double_tag/`).

### 1.14.0 — Sisters (`293af811c`)

- New archetype `dauntless` (Sisters Novitiate): `dauntless_archetype.lua`, `dauntless_abilities.lua` (prayer, banner, buff drone, holy grenade, syringe, whip), toughness 125, dodge/slide 0.5 (`archetype_toughness_templates.lua:149-167`). Ability choice nodes use `target_slot` to put one ability in either slot (`dauntless_tree.lua:47-63`).
- **Smart-tag ID API.** `SmartTagSystem.unit_tag` replaced by `unit_tag_ids(unit)` (array or nil) + `tag_by_id(id)`; a unit can carry several tags (`smart_tag_system.lua`, `smart_tag.lua` +37). Tag data can be nil. Broke BetterBots target scoring; fixed in v1.5.1.
- `BotPerceptionExtension.set_perception_disabled` / `is_perception_disabled`: when set, target selection sees no enemies and no threats (`bot_perception_extension.lua`).
- Damage pipeline: 18th rending source `rending_vs_burning_multiplier`; profile `armor_stat_buffs_damage`; `_apply_damage_brackets_to_damage` for `saints_grudge_boss_damage_brackets` targets; new attacker/target terms (ranged vs elites/ogryn/captains/monsters, damage vs psyker, captain / burning-attacker / hex-source taken multipliers, prop explosions, `first_target_heavy_melee_damage_modifier`, `close_range_*_damage_modifier`, `weapon_special_damage`) (`damage_calculation.lua`). Golden health layer between ability-resource absorption and health (`damage_taken_calculation.lua:114-121`). See `damage-system.md`.
- New enemy `chaos_poxwalker_spewer` (800 special steps, DR, hit-mass 2.5, power 200–500).
- Curio Combat Ability Regen perk now `combat_ability_resource_regen_modifier` +1–4% (`gadget_traits_common.lua:716-748`).
- New weapon families: chainsword 2h p2, combat sword p4, sword + shield, crossbow, flamer pistol, 2h maul, meltagun.

### 1.14.1 — 1.14.3

- 1.14.2 (`7c1725139`): `action_smite_targeting.lua` passes `time_in_action` again, so Brain Burst waits out its charge (BetterBots `psyker.md`).
- 1.14.3 (`185d23f04`): `dauntless_buff_templates.lua`, `player_unit_health_extension.lua` (+74), `crossbow_p1_m1.lua`, `combatsword_damage_profile_templates.lua`, Spillway wizard shockwave; no bot BT or damage-pipeline changes.

### Net effect on BetterBots (1.12 — 1.14)

Three changes broke the mod at runtime and are fixed: the 1.13 talent format (v1.2.4, #118), `use_ability_charge` → `consume_ability_usage_cost`, and the 1.14 smart-tag ID API (v1.5.1). Cryptic and dauntless need their own ability heuristics (#113, #123). Vanilla bots now shoot incoming projectiles on their own since 1.13.

# Psyker (Psykinetic)

> **Last updated:** 2026-12-11 | **Source version:** Darktide v1.14.2 (decompiled, `Darktide-Source-Code` `7c1725139`)

## Overview

The Psyker is Darktide's "mage" archetype. Health: 150. Base crit chance: 10% (`psyker_archetype.lua:23`). The class revolves around the **Peril of the Warp** (warp charge) mechanic: using warp-powered abilities and weapons generates Peril, and hitting 100% causes a warp explosion that knocks the Psyker down. Managing Peril is the class's central tension -- powerful abilities cost Peril, and venting Peril costs health.

Since 1.14.0, combat abilities have no `cooldown` field. Each ability spends `resource_cost_per_charge` per use and refills at `resource_regen_per_second`; the effective recharge time is cost / regen. All Psyker abilities use `usage_cost_type = "charges"` (`psyker_abilities.lua`).

The Psyker has access to three combat abilities (F key), three blitz abilities (grenade slot), three auras, and three keystones, chosen via the talent tree. The three tree paths roughly correspond to:

- **Left path (Biomancer / Warp Siphon)**: Soulblaze/Warpfire focus, Souls mechanic, Venting Shriek combat ability
- **Middle path (Protectorate / Empowered Psionics)**: Chain Lightning blitz, Telekine Shield combat ability, empowered blitz procs
- **Right path (Gunslinger / Disrupt Destiny)**: Crit-focused, Scrier's Gaze combat ability, weapon cycling, mark mechanic

Archetype file: `scripts/settings/archetype/archetypes/psyker_archetype.lua`
Talent settings: `scripts/settings/talent/talent_settings_psyker.lua`
Talent definitions: `scripts/settings/ability/archetype_talents/talents/psyker_talents.lua`
Player abilities: `scripts/settings/ability/player_abilities/abilities/psyker_abilities.lua`

---

## Peril of the Warp (Warp Charge System)

Source: `scripts/settings/warp_charge/archetype_warp_charge_templates.lua`

| Parameter | Value |
|---|---|
| Auto-vent delay | 3s (after last warp action) |
| Auto-vent duration | 12s (time to fully auto-vent) |
| Low threshold | 30% |
| High threshold | 50% |
| Critical threshold | 97% |
| Extreme / Explode threshold | 97% |
| Manual vent duration | 2.9s (full vent) |
| Manual vent interval | 0.25s |
| Vent self-damage | 0-8 power level (scales with Peril) |

**Decay rate multipliers** (applied during auto-vent; higher = faster decay):
- Low (<30%): 1.0x
- High (30-50%): 0.9x
- Critical (>97%): 0.7x

**Bot usage notes**: Bots must manage Peril proactively. At >80% Peril, a bot should stop using warp abilities and either vent manually or wait for auto-vent. At >97% the bot risks explosion. Venting deals self-damage, so it should be avoided when health is critically low.

---

## Combat Abilities (F Key)

The Psyker's base combat ability is **Venting Shriek**. Two alternatives can be selected in the talent tree: **Scrier's Gaze** (right path) and **Telekine Shield** (middle path).

### 1. Venting Shriek (Psyonic Discharge)

**Internal names**: `psyker_discharge_shout` (base), `psyker_discharge_shout_improved` (with vent talent)
**Ability template**: `psyker_shout` (`scripts/settings/ability/ability_templates/psyker_shout.lua`)
**Ability group**: `psyker_shout`
**Ability type**: `combat_ability`
**Talent key**: `psyker_combat_ability_shout` (base talent, always available)

| Parameter | Value |
|---|---|
| Cost / regen | 30 per charge at 1 per second, 30s recharge (`psyker_abilities.lua:6-17`, cost from `talent_settings_psyker.lua:164`) |
| Max charges | 1 |
| Power level | 500 |
| Shout range | 30m |
| Shout shape | Cone (in front of Psyker) |
| Warp charge vent (base) | 10% |
| Warp charge vent (improved) | 50% |

**Input actions** (`psyker_shout.lua` uses `input_alias`; `wielded_input_pressed` / `wielded_input_hold` resolve to `combat_ability_pressed` / `combat_ability_hold` for the combat ability slot, `settings/player_character/player_character_constants.lua:709-725`):
- `wielded_input_pressed` -> `shout_pressed` (start aim phase)
- `wielded_input_hold` release -> `shout_released` (fire the shout)
- Can be block-cancelled with `action_two_pressed` while holding

**Action sequence**: Press F -> aim phase (hold) -> release F -> shout fires. Minimum hold time: 0.075s. The shout hits both enemies and allies in a cone. Animation: `ability_shout`, total time 0.75s, uninterruptible. Spends the charge at start (`consume_ability_usage_cost`, `consume_usage_cost_at_start`).

**Template note for BetterBots**: Vanilla `psyker_shout` has no `ability_meta_data`. BetterBots injects bot metadata at load time (`shout_pressed` + `shout_released`) to enable BT activation.

**What it does**: Knocks down enemies in a cone in front of the Psyker. Applies the `psyker_biomancer_shout` damage profile. Vents 10% Peril (base) or 50% Peril (with `psyker_shout_vent_warp_charge` talent).

**Key modifying talents**:
- `psyker_shout_vent_warp_charge`: Increases vent to 50%, swaps to `psyker_discharge_shout_improved`
- `psyker_shout_reduces_warp_charge_generation`: Each enemy hit gives -1% Peril generation for 5s, up to 25 stacks (`psyker_buff_templates.lua` `psyker_shout_warp_generation_reduction`)
- `psyker_shout_damage_per_warp_charge`: Shout deals damage scaled by current Peril (defined in `psyker_talents.lua`, not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_discharge_damage_debuff`: Hit enemies take 10% more damage for 8s, deal 10% less damage
- `psyker_warpfire_on_shout`: Applies Soulblaze/Warpfire stacks to hit enemies (1 to max, scaled by Peril)
- `psyker_warpfire_generate_souls`: Warpfire kills can grant Souls (Warp Siphon keystone modifier)
- Warp Siphon souls: the keystone grants `psyker_restore_cooldown_per_soul`; using the combat ability spends all held Souls and restores 7.5% of a charge per Soul (`psyker_buff_templates.lua:293` `_souls_proc_func`). The separate talent `psyker_souls_restore_cooldown_on_ability` is not a node in `psyker_tree.lua` at 1.14.2.
- `psyker_ability_increase_brain_burst_speed`: For 10s after using ability, Brain Burst charges 75% faster and costs 50% less Peril

**Bot usage notes**: Venting Shriek is the most bot-friendly combat ability. Use when:
- Surrounded by enemies (knockdown provides breathing room)
- Peril is high and needs venting (especially with improved vent talent)
- Groups of enemies in front (cone AoE)
- Before boss/elite engagement to apply damage debuff (if talented)
- On cooldown, do not hold in reserve too long -- 30s recharge is relatively short

### 2. Scrier's Gaze (Overcharge Stance)

**Internal name**: `psyker_overcharge_stance`
**Ability template**: `psyker_overcharge_stance` (`scripts/settings/ability/ability_templates/psyker_overcharge_stance.lua`)
**Ability group**: `psyker_overcharge_stance`
**Ability type**: `combat_ability`
**Talent key**: `psyker_combat_ability_stance`

| Parameter | Value |
|---|---|
| Cost / regen | 25 per charge at 1 per second, 25s recharge (`psyker_abilities.lua:70-95`) |
| Max charges | 1 |
| Post-stance buff duration | 10s |
| Venting on activation | 50% Peril |
| Base damage bonus | 10% |
| Weakspot damage bonus | +10% |
| Damage per stack | 1% (1 stack per second in stance) |
| Finesse damage per stack | 1% (with `psyker_overcharge_weakspot_kill_bonuses`) |
| Max stacks | 30 |
| Crit chance bonus | 20% |
| Cooloff duration | 1.5s |

**Input actions**:
- `wielded_input_pressed` (combat ability slot) -> `stance_pressed` (instant activation)
- Buffer time: 0.5s

**Action sequence**: Single press of F. Animation: `ability_overcharge`, total time 1.0s, uninterruptible. Spends the charge at start. Activates the `psyker_overcharge_stance` buff. Vents 50% Peril on activation.

**What it does**: Enters an empowered stance that grants +10% damage, +20% crit chance, and +10% weakspot damage. While active, Peril continually builds and kills slow the build-up (`on_kill` proc). Reaching 100% Peril ends the stance (`early_out_percentage = 1`). The stance gains 1 stack per second (+1% damage each, max 30); on stop the stacks carry into `psyker_overcharge_stance_damage`, which lasts 10s, plus a 1.5s cool-off (`psyker_buff_templates.lua:1036`). Resource regen is paused while the stance buff is active (`pause_resource_regen_settings`, `psyker_abilities.lua:84-94`).

**Special rule**: `psyker_overcharge_stance_quell_peril` -- allows quelling Peril during stance.

**Key modifying talents**:
- `psyker_overcharge_reduced_warp_charge`: -20% Peril generation and +30% vent speed during stance (`warp_charge_amount` 0.8, vent speed 0.7)
- `psyker_overcharge_stance_infinite_casting`: When the stance ends, adds 11.5s (10s + 1.5s cool-off) of `psychic_fortress`, so warp actions at 100% Peril do not explode (`psyker_buff_templates.lua:1223`)
- `psyker_overcharge_reduced_toughness_damage_taken`: Now a passive of `psyker_combat_ability_stance` itself; not a separate node in `psyker_tree.lua` at 1.14.2
- `psyker_overcharge_increased_movement_speed`: +20% movement speed during stance
- `psyker_overcharge_weakspot_kill_bonuses`: Stacks also add +1% finesse damage each, weakspot kills add 1 bonus stack and a +10% finesse buff (max 25 stacks) while the stance is active (`psyker_buff_templates.lua:1284`)

**Bot usage notes**: Scrier's Gaze is harder for bots to use optimally, but BetterBots now has a first build-aware pass on top of the simple stance activation:
- Base stance rule is still threat-window driven: fire on clear elite/monster pressure or real combat density, not on cooldown into empty space
- `psyker_new_mark_passive` / `psyker_overcharge_weakspot_kill_bonuses` builds lower the threat/density gates so aggressive Disrupt Destiny / weakspot-kill variants spend stance earlier
- `psyker_overcharge_reduced_warp_charge` widens the acceptable upper Peril window, and `psyker_overcharge_stance_infinite_casting` widens it further
- Bot still needs to monitor Peril during stance and let the existing overcharge guard stop warp-weapon attacks near critical Peril
- 25s recharge is the shortest of the three combat abilities, so liberal use on valid combat windows is correct

### 3. Telekine Shield / Dome

**Internal names**: `psyker_force_field` (wall), `psyker_force_field_improved` (wall + reduced CD), `psyker_force_field_dome` (sphere)
**Ability group**: `psyker_shield`
**Ability type**: `combat_ability`
**Talent key**: `psyker_combat_ability_force_field`

| Parameter | Value |
|---|---|
| Cost / regen (wall) | 40 per charge at 1 per second, 40s recharge (`talent_settings_psyker.lua:268`, read by `psyker_abilities.lua:35`) |
| Cost / regen (wall, with extra charge talent) | 40 per charge at 1 per second, 2 charges (`cooldown_reduced = 40`, `talent_settings_psyker.lua:269`; `psyker_abilities.lua:50`) |
| Cost / regen (dome) | 60 per charge at 1 per second, 60s recharge (`cooldown_sphere`, `talent_settings_psyker.lua:270`; `psyker_abilities.lua:65`) |
| Max charges (base) | 1 |
| Duration (wall) | 17.5s |
| Duration (dome) | 25s |
| Sphere health | 20 |
| Toughness for allies inside | 10% per tick |
| Toughness damage reduction | 50% |
| Toughness DR duration (after leaving) | 5s |
| Damage cooldown (per hit absorbed) | 0.33s |

**Input actions**: This is an **item-based ability** -- it wields `content/items/weapons/player/psyker_shield` (or `psyker_shield_dome`). No `ability_template` field. Activation is through the inventory/wield system rather than action inputs.

**What it does**: Deploys a psychic shield (wall in front, or dome around the Psyker depending on talent). Blocks enemy ranged attacks while allies can shoot through it. Allies inside get toughness regeneration and toughness damage reduction.

**Key modifying talents**:
- `psyker_shield_extra_charge`: +1 charge; each charge costs 40 at 1 per second (`psyker_talents.lua:1902-1928`)
- `psyker_sphere_shield`: Shield becomes a dome centered on Psyker (25s duration, 60s recharge; `psyker_talents.lua:1929-1956`)
- `psyker_boost_allies_in_sphere`: Allies inside gain 50% toughness DR, 10% toughness on use, buff for 5s after leaving
- `psyker_boost_allies_passing_through_force_field`: Allies passing through gain movement speed and toughness DR for 6s (defined in `psyker_talents.lua`, not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_shield_stun_passive`: 20% chance to stun enemies passing through (100% for specials)

**Bot usage notes**: Telekine Shield is the hardest ability for bots. It requires:
- Positional awareness (deploying wall facing the right direction)
- It is item-based (no `ability_template`, wielded like a weapon) making it **Tier 3 difficulty for bot implementation**
- Dome variant is somewhat simpler (centered on self, no aiming needed)
- Best deployed when team is under heavy ranged fire or holding a chokepoint
- Long recharge (40s wall, 60s dome) means mistimed deployment is costly

---

## Blitz Abilities (Grenade Slot)

The Psyker's base blitz is **Brain Burst**. Two alternatives: **Assail (Throwing Knives)** and **Chain Lightning**.

### 1. Brain Burst

**In-game name**: Brain Burst. Note: the internal weapon name is `psyker_smite`, but "Smite" is not the in-game display name -- it is only the internal identifier.
**Internal name**: `psyker_smite`
**Ability type**: `grenade_ability`
**Talent key**: `psyker_grenade_smite` (base talent)
**Inventory item**: `content/items/weapons/player/psyker_smite`

| Parameter | Value |
|---|---|
| Max charges | 0 (`only_uses_charges`, costs Peril; `psyker_abilities.lua:96-106`) |
| Resource regen | None (Peril-gated) |

**What it does**: Wield the Brain Burst ability -- target an enemy and charge up a psychic attack that deals massive single-target damage. Effective for killing elites and specials at range. High Peril cost per use.

**Key modifying talents**:
- `psyker_brain_burst_improved`: Upgraded version called **Brain Rupture** in-game (internal: `psyker_brain_burst_improved`; formerly: just "improved Brain Burst"). +50% Brain Burst damage (`smite_damage_multiplier = 1.5`, `psyker_buff_templates.lua:524`).
- `psyker_smite_on_hit`: All attacks have a chance to auto-trigger Brain Burst on the target (100% chance vs specials/elites, 12s cooldown)
- `psyker_ability_increase_brain_burst_speed`: After combat ability, Brain Burst charges 75% faster and costs 50% less Peril for 10s
- `psyker_empowered_ability` (keystone): Empowered Brain Burst costs 0% Peril, has increased attack speed and damage

1.14.2 fixed Brain Burst firing without waiting out its charge time and Kinetic Resonance not speeding the charge: `action_smite_targeting.lua` now passes `time_in_action` to the charge module.

**Bot usage notes**: Brain Burst is the most straightforward blitz for bots, but it still needs selective use because the charge is long and stationary.
- Item-based ability (wielded like weapon), so it requires wield/aim/fire sequence
- Use against elites, specials, and bosses (high single-target damage)
- Bot must track Peril -- each use adds significant Peril
- Do not use when Peril is above ~80%
- BetterBots now seeds Brain Burst precision targeting from the bot perception priority slots instead of inheriting the generic current target
- BetterBots now blocks Brain Burst under close melee pressure on non-hard targets and keeps it biased toward super-armor / monsters / explicit priority enemies at range
- When `psyker_smite_on_hit` is equipped, BetterBots de-prioritizes manual Brain Burst on ordinary elites/specials that the proc already covers, but still keeps manual casts live for bombers, super-armor, monsters, and explicit long-range priority targets
- **Tier 3 for bot implementation** (item-based, no `ability_template`)

### 2. Assail (Throwing Knives)

**Internal name**: `psyker_throwing_knives`
**Ability type**: `grenade_ability`
**Talent key**: `psyker_grenade_throwing_knives`
**Inventory item**: `content/items/weapons/player/psyker_throwing_knives`

| Parameter | Value |
|---|---|
| Max charges | 10 |
| Resource (per knife) | 3 per charge at 1 per second, 3s per knife (`psyker_abilities.lua:118-130`) |
| Can be wielded when depleted | Yes |

**Input actions**:
- `shoot` -> `action_rapid_right` (basic throw)
- `zoom` -> `zoom_shoot` (aimed/homing variant)

**What it does**: Throws homing psychic daggers that track enemies. Self-regenerating ammo (10 charges, 3s per charge). Less effective vs Carapace armor. The knives home in on targets near the crosshair.

**Key modifying talents**:
- `psyker_throwing_knives_piercing`: Knives pierce through enemies
- `psyker_throwing_knives_cast_speed`: Increased throw speed and +30% knife regen (`grenade_ability_resource_regen_modifier`, `psyker_buff_templates.lua:531`)
- `psyker_throwing_knives_combat_ability_recharge`: Using combat ability restores 5 knife charges (defined in `psyker_talents.lua`, not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_empowered_ability` (keystone): Empowered Assail costs 0 ammo, uses a piercing damage profile

**Special rule**: `disable_grenade_pickups` -- cannot pick up grenades. Since 1.14 all three Psyker blitz talents carry it (`psyker_talents.lua:170-171`, `193-194`, `215-216`).

**Bot usage notes**: Assail is moderately bot-friendly.
- Item-based (wielded), same Tier 3 challenge as Brain Burst
- Homing behavior makes aiming less critical
- BetterBots now splits between a rapid `shoot` burst that dumps the current shard reserve into crowd softening once the bot commits, a single fast `shoot` fallback when neither the burst nor aimed path is justified, and the aimed `zoom -> zoom_shoot` homing chain for special / precision-target picks
- Finite charges (10) require charge management
- Use against specials first; crowd-softening is now a secondary path, not the default Assail behavior
- Good for softening groups before melee engagement
- Still generates Peril despite using charges rather than grenade pickups, and the crowd-burst stop line now follows the shared configurable warp peril threshold

### 3. Chain Lightning

**In-game name**: Smite. The internal weapon is `psyker_chain_lightning`; Brain Burst's internal name is `psyker_smite`.
**Internal name**: `psyker_chain_lightning`
**Ability type**: `grenade_ability`
**Talent key**: `psyker_grenade_chain_lightning`
**Inventory item**: `content/items/weapons/player/psyker_chain_lightning`

| Parameter | Value |
|---|---|
| Max charges | 0 (unlimited, costs Peril) |
| Cooldown | None (Peril-gated) |
| Default power level | 500 |
| Stun interval | 0.3-0.8s |
| On-hit proc chance | 15% |

**What it does**: Wield Chain Lightning weapon. Left-click for a quick lightning attack; right-click + hold to charge a more powerful chain lightning that jumps between enemies. Excellent crowd control -- stunlocks groups of enemies. Empowered versions deal +200% damage and have increased jump speed.

**Key modifying talents**:
- `psyker_increased_chain_lightning_size`: +1 max jumps for chain lightning spread
- `psyker_chain_lightning_improved_target_buff`: Targets hit take increased damage from all sources
- `psyker_empowered_grenades_increased_max_stacks`: Can store up to 3 empowered charges
- `psyker_chain_lightning_heavy_attacks`: Heavy melee attacks electrocute enemies
- `psyker_empowered_ability` (keystone): Empowered Chain Lightning has +200% damage and faster jump speed

**Passive buffs included with this blitz**:
- `psyker_kills_during_smite_tracking`
- `psyker_increased_chain_lightning_size`

**Bot usage notes**: Chain Lightning is the best crowd-control blitz.
- Item-based (wielded), Tier 3 implementation
- Use charged (right-click) for maximum crowd control
- Stunlocks groups of enemies -- excellent for protecting teammates
- Costs Peril, so same Peril management concerns as Brain Burst
- Best used when team is being overwhelmed by hordes
- Quick attack (left-click) good for single targets or quick stuns

---

## Auras

Three aura choices, mutually exclusive (all share `identifier = "psyker_aura"`). The base aura is **Seer's Presence** (ability cooldown reduction).

### 1. Seer's Presence (Ability Cooldown Reduction)

**Internal name**: `psyker_aura_ability_cooldown`
**Buff template**: `psyker_aura_ability_cooldown`
**Base talent**: Yes (in `base_talents`)

| Parameter | Value |
|---|---|
| Combat ability cost per use | -7.5% (`combat_ability_resource_cost_per_use_modifier`, `psyker_buff_templates.lua:2621`) |

**What it does**: All allies in coherency spend 7.5% less combat ability resource per use, which shortens their effective recharge by the same share.

**Improved version** (`psyker_cooldown_aura_improved`, the aura node in `psyker_tree.lua`): Increases to -10%. Uses `psyker_aura_ability_cooldown_improved` buff. Priority 2 (overrides base).

### 2. Kinetic Presence (Damage vs Elites)

**Internal name**: `psyker_aura_damage_vs_elites`
**Buff template**: `psyker_aura_damage_vs_elites`
**Talent**: `psyker_aura_damage_vs_elites`

| Parameter | Value |
|---|---|
| Damage vs elites | +10% (`damage_vs_elites = 0.1`, `talent_settings_psyker.lua:177`; source wins over web reports of +7.5%) |

**What it does**: All allies in coherency deal 10% more damage to elites and specials.

### 3. Prescience (Crit Chance) (internal: `psyker_aura_crit_chance_aura`; formerly: Gunslinger Aura)

**Internal name**: `psyker_aura_crit_chance_aura`
**Buff template**: `psyker_aura_crit_chance_aura`
**Talent**: `psyker_aura_crit_chance_aura`

**What it does**: Allies in coherency gain +5% critical strike chance (`psyker_buff_templates.lua:1355`).

**Bot usage notes**: Auras are passive and always active. No bot action needed. The choice affects team composition -- for bots, Kinetic Presence (+10% damage vs elites) is the most universally useful.

---

## Keystones

Three keystones, mutually exclusive (`exclusive_group = "keystone"`). In `psyker_tree.lua`, Warp Siphon sits at (680, 2120), Disrupt Destiny at (1400, 2120) and Empowered Psionics at (1040, 2360).

### 1. Warp Siphon (Souls)

**Internal name**: `psyker_passive_souls_from_elite_kills`
**Icon**: `psyker_keystone_warp_syphon`

**What it does**: Killing elites or specials grants "Souls" (stacks). Each Soul:
- Restores 7.5% of a combat ability charge when the ability is used (all held Souls are spent)
- Increases damage by 4% per Soul (at 6 max Souls = 24% damage)
- Souls last 25 seconds, base max 4 (upgradeable to 6)

**Modifier talents** (keystone_modifier nodes in `psyker_tree.lua`):
- `psyker_increased_max_souls`: Max Souls increased to 6
- `psyker_reduced_warp_charge_cost_and_venting_speed`: Reduced Peril generation per Soul (8% per Soul at 6 Souls = 48%)
- `psyker_toughness_on_soul`: Toughness on gaining a Soul
- `psyker_warpfire_generate_souls`: Warpfire kills can grant Souls
- `psyker_aura_souls_on_kill`: Coherency kills have 4% chance to grant a Soul
- The +4% damage per Soul is part of the keystone; `psyker_souls_increase_damage` is not a node in `psyker_tree.lua` at 1.14.2. `psyker_spread_warpfire_on_kill` (Warpfire deaths spread 4 stacks) is a regular node at (965, 1535).

**Bot usage notes**: Warp Siphon is passive -- bot just needs to kill enemies to gain Souls. The Soul-based cooldown reduction incentivizes using combat ability (Venting Shriek) frequently to consume Souls. Works well for bot builds focused on ability cycling.

### 2. Empowered Psionics

**Internal name**: `psyker_empowered_ability`
**Icon**: `psyker_keystone_empowered_psyche`

**What it does**: Kills have a chance to "empower" the next blitz ability:
- **Empowered Brain Burst**: 0% Peril cost, increased attack speed, increased damage
- **Empowered Chain Lightning**: +200% damage, faster chain jump speed
- **Empowered Assail**: 0 ammo cost, uses piercing damage profile
- Base proc chance: 10% on any kill (`empowered_chain_lightning_chance`, `talent_settings_psyker.lua:312`)

**Modifier talents**:
- `psyker_empowered_grenades_increased_max_stacks`: Can store up to 3 empowered charges
- `psyker_empowered_grenades_passive_improved`: Tooltip raises the proc chance to 15%. At 1.14.2 the improved buff clones the base passive and adds an `on_hit` proc entry, while the base passive only rolls on kill (`psyker_buff_templates.lua:2380`); whether the increase applies in game is unverified.
- `psyker_empowered_ability_on_elite_kills`: Elite kills guarantee empowered proc
- `psyker_empowered_chain_lightnings_replenish_toughness_to_allies`: Empowered blitz restores 20% toughness to allies in coherency

**Bot usage notes**: Also partially passive (procs stack automatically). Bot should:
- Prioritize using blitz when empowered charges are available (free/enhanced abilities)
- Track empowered state and use blitz immediately when available
- Pairs well with Chain Lightning for crowd control or Brain Burst for elite deletion

### 3. Disrupt Destiny (Mark Enemies)

**Internal name**: `psyker_new_mark_passive`
**Icon**: `psyker_keystone_unnatural_talent`

**What it does**: Automatically marks nearby enemies. Killing marked enemies grants:
- Toughness regeneration
- Movement speed buff
- Stacking damage, crit damage, and weakspot damage bonuses

**Modifier talents**:
- `psyker_mark_increased_range`: Increased mark detection range (not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_mark_increased_max_stacks`: More bonus stacks from marked kills
- `psyker_mark_increased_duration`: Longer duration on damage bonuses
- `psyker_mark_increased_mark_targets`: Mark more targets simultaneously (not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_mark_kills_can_vent`: Marked kills can vent Peril
- `psyker_mark_weakspot_kills`: Weakspot kills on marked enemies grant extra stacks

**Bot usage notes**: Disrupt Destiny is fully passive -- marks appear automatically, bonuses trigger on kills. The bot gains value just by killing marked targets (no active decision needed). Works well for weapon-focused bot builds.

---

## Talent Tree Summary

### Shared / Universal Nodes (Top of Tree)

**Toughness regeneration** (first row, pick one):
- `psyker_toughness_on_warp_kill`: 7.5% toughness on warp kills
- `psyker_toughness_on_vent`: 4% toughness per 10% Peril vented (also 4% on warp generation)
- `psyker_toughness_on_melee`: 15% toughness over 3s on melee hit, 2.5% instant
- `psyker_crits_regen_toughness_movement_speed`: Crits restore toughness and movement speed (first-row node at (1115, 455))
- `psyker_warp_charge_generation_generates_toughness`: 2.5% toughness per 10% Peril generated (not a node in `psyker_tree.lua` at 1.14.2)

**Blitz selection** (pick one):
- `psyker_grenade_smite` (Brain Burst) -- base, always available
- `psyker_grenade_throwing_knives` (Assail) -- right path (x=1310)
- `psyker_grenade_chain_lightning` (Chain Lightning, in-game Smite) -- middle path (x=1040); Brain Rupture is the left node (x=770)

**Blitz modifiers**:
- `psyker_brain_burst_improved`: +damage to Brain Burst (upgrades to Brain Rupture)
- `psyker_throwing_knives_piercing`: Knives pierce enemies
- `psyker_throwing_knives_cast_speed`: Faster throw, +30% knife regen
- `psyker_throwing_knives_combat_ability_recharge`: Combat ability restores 5 knives (not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_chain_lightning_improved_target_buff`: Targets hit take more damage
- `psyker_increased_chain_lightning_size`: +1 chain lightning jumps
- `psyker_smite_on_hit`: Attacks randomly trigger Brain Burst on target (12s CD)

**Aura selection** (pick one):
- `psyker_aura_ability_cooldown` (Seer's Presence) -- base
- `psyker_aura_damage_vs_elites` (Kinetic Presence)
- `psyker_aura_crit_chance_aura` (Prescience)

### Left Path (Biomancer / Soulblaze Focus)

Key talents:
- `psyker_chance_to_vent_on_kill`: 10% chance on kill to reduce Peril by 10%
- `psyker_damage_based_on_warp_charge`: Up to +20% damage based on current Peril
- `psyker_block_costs_warp_charge`: Blocking costs Peril instead of stamina (25% rate)
- `psyker_warp_charge_reduces_toughness_damage_taken`: Reduced toughness damage based on Peril (10-33%)
- `psyker_elite_kills_add_warpfire`: Elite/special kills apply 2 Soulblaze stacks to enemies within 4m (`talent_settings_psyker.lua:217`)
- `psyker_venting_improvements`: Venting no longer slows movement, reloading doesn't slow, +5% movement speed
- `psyker_aura_souls_on_kill`: Coherency kills have 4% chance to grant a Soul
- `psyker_2_tier_3_name_2` (Psykinetic's Aura, ability_modifier node in the middle column at (1055, 1145)): the Psyker's own elite or special kills grant `psyker_cooldown_buff`, which restores 0.5 combat ability resource per second for 3s (1.5s total). The 1.14 rework removed the allies-in-coherency trigger (`psyker_buff_templates.lua:1662`, `1693`).
- `psyker_2_tier_3_name_3`: Brain Burst-damaged enemies take 25% more damage for 5s (not a node in `psyker_tree.lua` at 1.14.2)

### Middle Path (Protectorate / Support)

Key talents:
- `psyker_increased_vent_speed`: +30% venting speed
- `psyker_aura_toughness_on_ally_knocked_down`: Fully restore toughness to allies when any ally goes down (not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_boost_allies_in_sphere`: Shield allies get 50% toughness DR, 10% toughness
- `psyker_boost_allies_passing_through_force_field`: Allies passing through shield get movement speed + toughness DR for 6s (not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_shield_stun_passive`: 20% chance to stun enemies passing through shield (100% for specials)
- `psyker_shield_extra_charge`: +1 shield charge, 40 per charge at 1 per second
- `psyker_sphere_shield`: Shield becomes a dome centered on Psyker (25s duration, 60s recharge)

### Right Path (Gunslinger / Crit Focus)

Key talents:
- `psyker_guaranteed_crit_on_multiple_weakspot_hits`: Multiple weakspot hits guarantee next crit
- `psyker_kills_stack_other_weapon_damage`: Kills with one weapon type buff the other (cycling bonus)
- `psyker_crits_empower_next_attack`: Crits grant stacking damage buff
- `psyker_dodge_after_crits`: Crits grant bonus dodge
- `psyker_crits_regen_toughness_movement_speed`: Crits restore 10% toughness + 5% movement speed (3 stacks, 4s)
- `psyker_improved_dodge`: Better dodge distance and extra consecutive dodges
- `psyker_coherency_aura_size_increase`: Increased coherency radius

### Flexible / Mixed Talents (Available from multiple paths)

- `psyker_melee_attack_speed`: +10% melee attack speed
- `psyker_cleave_from_peril`: Up to +100% cleave based on Peril
- `psyker_blocking_soulblaze`: Push applies 1 Soulblaze stack (not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_melee_weaving`: Melee hits vent 10% Peril, reduce warp generation by 20% for 4s
- `psyker_warp_attacks_rending`: Warp attacks gain 20% Rending above 75% Peril
- `psyker_warp_glass_cannon`: Reduced Peril generation (-40%), but reduced toughness regen (-30%)
- `psyker_soulblaze_reduces_damage_taken`: Applying Soulblaze reduces toughness damage taken (not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_ranged_crits_vent`: Ranged crits vent 4% Peril (removed from `psyker_tree.lua` in 1.14)
- `psyker_reload_speed_warp_charge`: +30% reload speed while Peril is at or below 80%; reloading adds up to 15% Peril (`talent_settings_psyker.lua:78`)
- `psyker_alternative_peril_explosion`: Peril explosions no longer knock you down, +100% explosion damage, +25% explosion radius
- `psyker_damage_to_peril_conversion`: Convert 25% of health damage to Peril instead
- `psyker_damage_resistance_stun_immunity`: 90% damage resistance + stun immunity for 4s on Peril explosion
- `psyker_stat_mix`: +2 stamina, -80% Peril decay speed, +25% toughness regen
- `psyker_damage_vs_ogryns_and_monsters`: +20% damage vs Ogryn-class and Monsters
- `psyker_force_staff_bonus`: Force Staff secondary buffs primary damage and vice versa
- `psyker_force_staff_quick_attack_bonus`: Force Staff left clicks increase warp damage taken on target
- `psyker_force_staff_wield_speed`: Up to 50% faster Force Staff wield speed based on Peril (not a node in `psyker_tree.lua` at 1.14.2)
- `psyker_chain_lightning_heavy_attacks`: Heavy melee attacks electrocute enemies
- `psyker_increased_blitz_damage` (new in 1.14): +20% blitz damage
- `psyker_increased_warp_damage` (new in 1.14): +15% warp damage
- `psyker_weapon_attacks_peril_equilibrium` (new in 1.14): Non-warp weapon hits add 2% Peril while Peril is below 75%

---

## Practical Usage (from Community Guides, unverified unless cited)

### When to Use Combat Abilities

**Venting Shriek**:
- Use at 85%+ Peril to safely vent while dealing damage
- Use when overwhelmed in melee (knockdown + vent combo)
- With Soulblaze talents, 6 stacks are sufficient to kill most ranged enemies
- Goes through walls and cover -- use for enemies behind obstacles
- Best paired with Soulblaze-focused builds

**Scrier's Gaze**:
- Activate before boss fights or elite-dense segments
- Works best with ranged weapon builds (gun Psyker) where Peril generation is lower
- Use the vent-on-activation (50%) to reset Peril before a damage window
- Avoid with Force Staff builds (competing Peril generation)

**Telekine Shield**:
- Deploy when team is under sustained ranged fire
- Hold chokepoints -- allies shoot through, enemies can't
- Dome variant for mobile protection during objectives
- Deploy early in ranged engagements, not as a panic button (long cooldown)

### When to Use Blitz Abilities

**Brain Burst**:
- Priority targets: Snipers > Trappers > other Specials > Elites > Monsters
- One of the best single-target damage abilities in the game
- Effective boss killer, but high Peril cost
- Keep 2-3 Brain Bursts worth of Peril headroom

**Chain Lightning**:
- Use charged (right-click) for maximum stunlock and spread
- Best when team is being swarmed or during horde events
- Stunlocks allow allies to dispatch enemies safely
- Use quick (left-click) for single-target stuns on specials

**Assail**:
- Use liberally due to self-regenerating charges (10 charges, 3s each)
- Homing behavior makes it forgiving for aim
- Less effective vs Carapace armor -- switch to melee for armored targets
- Good for softening approaching groups before melee

### Peril Management Tips

- Auto-vent kicks in after 3s of inactivity -- plan pauses in warp ability use
- Manual venting deals self-damage -- avoid when health is low
- Non-warp melee attacks do not generate Peril (use melee to let Peril decay), except with `psyker_weapon_attacks_peril_equilibrium`
- `psyker_melee_weaving` talent vents 10% Peril per melee hit
- At 97%+ Peril, one more warp action causes explosion (1000ms reaction window, unverified)
- With `psyker_alternative_peril_explosion`, explosions are survivable but still costly

### Positioning / Priority Tips

- Psyker is squishy (150 HP, lowest alongside Veteran)
- Stay in coherency range for aura benefits and toughness regen
- Use range advantage -- Brain Burst and Chain Lightning work at distance
- In melee, rely on dodge (Psyker gets improved dodge talent)
- Target priority for blitz: Disablers > Ranged specials > Elites > Hordes
- Keep line-of-sight for Brain Burst targeting
- Telekine Shield is most effective at chokepoints and doorways

---

## Summary: Bot Implementation Priority

| Ability | Type | Input Pattern | Difficulty | Notes |
|---|---|---|---|---|
| Venting Shriek | Combat (shout) | shout_pressed -> hold -> shout_released | **Tier 2** (has `ability_template`, missing `ability_meta_data` in vanilla; injected by BetterBots) | Best F-ability for bots |
| Scrier's Gaze | Combat (stance) | stance_pressed (instant) | **Tier 1** (has `ability_template` + `ability_meta_data`) | Simple activation |
| Telekine Shield | Combat (item) | Wield item | **Tier 3** (item-based, no `ability_template`) | Needs separate wield logic |
| Brain Burst | Blitz (item) | Wield + aim + hold | **Tier 3** (item-based) | Needs targeting + charge logic |
| Assail | Blitz (item) | Wield + throw | **Tier 3** (item-based) | Homing helps, but still item wield |
| Chain Lightning | Blitz (item) | Wield + click/hold | **Tier 3** (item-based) | Best CC, needs charge logic |
| Auras | Passive | None | **N/A** | Always active, no action needed |
| Keystones | Passive | None | **N/A** | Passive procs, no action needed |

---

*Sources: Decompiled Darktide source (v1.14.2, `Darktide-Source-Code` `7c1725139`), community guides from [Gamer Guides](https://www.gamerguides.com/warhammer-40000-darktide/guide/classes/psyker), [Darktide GameSlantern](https://darktide.gameslantern.com/builds/psyker), [Steam Community Guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3094028505), [Fatshark Forums](https://forums.fatsharkgames.com/t/psyker-talent-tree-assessment-discussion/100668), [Hotfix 1.14.2 notes](https://forums.fatsharkgames.com/t/hotfix-1-14-2-patch-notes/128826)*

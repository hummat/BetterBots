# Zealot (Preacher) -- Class Ability Reference

> Last updated: 2026-12-11
> Generated from decompiled source and community guides. Sources: checked against 1.14.2 (`Darktide-Source-Code` `7c1725139`).
> For BetterBots mod development. All internal IDs and values traced to source files.

## Overview

The Zealot (Preacher) is a melee-focused class with high mobility, self-sustain through toughness replenishment, and a signature death-defying passive. Base stats: 200 HP, base crit chance 5%, breed `human`.

- **Archetype file**: `scripts/settings/archetype/archetypes/zealot_archetype.lua`
- **Abilities file**: `scripts/settings/ability/player_abilities/abilities/zealot_abilities.lua`
- **Talents file**: `scripts/settings/ability/archetype_talents/talents/zealot_talents.lua`
- **Buff templates**: `scripts/settings/buff/archetype_buff_templates/zealot_buff_templates.lua`
- **Talent settings (numbers)**: `scripts/settings/talent/talent_settings_zealot.lua`

### Base Talents (unlocked by default)

From `zealot_archetype.lua:59-74` (each entry is a table with `tier`; the two abilities also carry `target_slot`):
```lua
base_talents = {
    zealot_dash = { target_slot = "slot_combat_ability", tier = 1 },          -- Chastise the Wicked (combat ability)
    zealot_shock_grenade = { target_slot = "slot_grenade_ability", tier = 1 }, -- Stun Grenade (blitz)
    zealot_toughness_damage_coherency = { tier = 1 },  -- Aura: The Emperor's Will
    zealot_more_toughness_on_melee = { tier = 1 },     -- Blood Redemption: +75% toughness from melee kills
}
```

---

## Combat Abilities (F key)

The Zealot has **three** mutually exclusive combat ability variants, selected via talent tree.

### 1. Fury of the Faithful (Targeted Dash, internal: Chastise the Wicked)

| Field | Value |
|---|---|
| Internal talent name | `zealot_dash` |
| Player ability ID | `zealot_targeted_dash` |
| Ability template | `zealot_dash` (file: `ability_templates/zealot_dash.lua`) |
| Slot | `slot_combat_ability` (base talent `target_slot`; the `ability_type` field was removed in 1.14.0) |
| Ability group | `zealot_dash` |
| Cost / regen | **30 resource per charge at 1/s, so 30s** (`resource_cost_per_charge = talent_settings_2.combat_ability.cooldown`, `resource_regen_per_second = 1`, `zealot_abilities.lua:7-21`) |
| Max charges | 1 |
| Lunge template | `zealot_dash` (file: `lunge/zealot_lunge_templates.lua`) |
| In-game name | `Fury of the Faithful` (current UI), historically `Chastise the Wicked` |

**Input actions** (two-step charge pattern, `zealot_dash.lua:8-36`). The template uses the slot-generic aliases `wielded_input_pressed` / `wielded_input_hold`, which resolve to the combat-ability inputs for this slot (`action_input_parser.lua:108-143`):
```
aim_pressed:  combat_ability_pressed = true   (buffer 0.2s)
aim_released: combat_ability_hold = false      (buffer 0.1s, time_window = inf)
block_cancel: action_two_pressed while holding (buffer 0)
```

**Action sequence**:
1. `action_aim` (kind: `targeted_dash_aim`) -- hold to aim at target
2. `action_state_change` (kind: `character_state_change`) -- releases lunge, consumes the charge (`consume_ability_usage_cost = true`, `zealot_dash.lua:74`)

**What it does**:
- Dashes toward targeted enemy (distance: **7m**, target acquisition: **21m**)
- Deals `zealot_dash_impact` damage to enemies in **3m radius** during lunge
- Restores **50% Toughness** (`restore_toughness = 0.5` in the lunge template)
- Grants **+25% melee damage**, **100% melee crit chance** and **100% melee rending** to the next melee hit: `zealot_dash_buff` lasts 3s and ends on the first non-push melee hit (`zealot_buff_templates.lua:1227-1329`)
- Stops on `super_armor`, `void_shield` and `resistant` armor types (`zealot_lunge_templates.lua:93-97`)
- Grants `no_toughness_damage_buff` during dash (0.13s delay)
- Speed curve 8 -> 6 -> 10 -> 11 -> 12 -> 12 -> 11 -> 10 m/s over ~0.55s (`zealot_lunge_templates.lua:14-99`)

**Bot usage notes**: This is a charge/dash ability. The bot needs to:
1. Press `combat_ability_pressed` to begin aiming
2. Hold briefly (minimum 0.075s hold time)
3. Release `combat_ability_hold` to execute the lunge

Vanilla `zealot_dash` has no `ability_meta_data`. BetterBots injects `activation.action_input = "aim_pressed"` with `min_hold_time = 0.075`, `wait_action = "aim_released"` and `end_condition.done_when_arriving_at_destination` (`scripts/mods/BetterBots/meta_data.lua:16-27`).

Best used: closing distance to elites/specials, toughness recovery when low, engaging priority targets. The guaranteed crit + rending on first hit makes it ideal for opening on armored elites. Do NOT use into Crushers (`super_armor`), void shields, or `resistant` enemies (Bulwark, Reaper, Plague Ogryn, Ogryn houndmaster, Beast of Nurgle, Daemonhost), as the dash stops on contact. Maulers are `armored` and do not stop it.

#### Talent Variant: Improved Dash (Attack Speed)
| Field | Value |
|---|---|
| Talent name | `zealot_attack_speed_post_ability` |
| Player ability | `zealot_targeted_dash_improved` |
| Cost / regen | 30 resource at 1/s (30s) |
| Max charges | 1 |

Adds: After lunge ends, grants **+20% attack speed** for **10s** (`talent_settings_2.combat_ability_2`; the buff's own duration is `active_duration + 1` = 11s, `zealot_buff_templates.lua:4125`).

#### Talent Variant: Double Dash
| Field | Value |
|---|---|
| Talent name | `zealot_additional_charge_of_ability` |
| Player ability | `zealot_targeted_dash_improved_double` |
| Cost / regen | 30 resource per charge at 1/s (30s per charge) |
| Max charges | **2** |

Same as improved dash but with 2 charges.

#### Cooldown Modifiers
These restore ability resource for whichever combat ability is equipped. `zealot_crits_grant_cd`, `zealot_backstab_kills_restore_cd` and `zealot_restore_stealth_cd_on_damage` share the `cdr_1` exclusive group (`zealot_tree.lua`).
- **Melee crits restore resource** (`zealot_crits_grant_cd`): a melee crit adds `zealot_crits_cooldown_buff`, which restores 1 resource per second for 3.25s (`zealot_buff_templates.lua:3969-4057`)
- **Backstab/weakspot hits restore resource** (`zealot_backstab_kills_restore_cd`): backstab or weakspot melee hits restore 0.75 resource per second for 2s (`zealot_combat_ability_weakspot_backstab_hit_cooldown`, `zealot_buff_templates.lua:4058-4124`). The 10% backstab-kill refund appears only as a tooltip format value.
- **Elite kills after a dash** (`zealot_fotf_refund_cooldown`): after a dash, the first elite or special kill within 5s restores 20% of a charge (`zealot_buff_templates.lua:2821-2856`)
- **Martyrdom CDR** (`zealot_martyrdom_cdr`): +0.1 resource per second per missing segment; defined in `zealot_talents.lua` but not in the 1.14.2 tree

---

### 2. Stealth / Shroudfield (Invisibility)

| Field | Value |
|---|---|
| Internal talent name | `zealot_stealth` |
| Player ability ID | `zealot_invisibility` |
| Ability template | `zealot_invisibility` (file: `ability_templates/zealot_invisibility.lua`) |
| Slot | `slot_combat_ability` |
| Ability group | `zealot_invisibility` |
| Cost / regen | **30 resource at 1/s, so 30s** (`zealot_abilities.lua:56-85`) |
| Max charges | 1 |

**Input actions** (single-press stance pattern):
```
stance_pressed: wielded_input_pressed -> combat_ability_pressed   (buffer 0.5s)
```

**Action sequence**:
1. `action_stance_change` (kind: `stance_change`) -- instant activation, consumes the charge (`consume_ability_usage_cost = true`)

This is a **stance ability** -- single press, instant activation. Much simpler for bot implementation than the dash.

**Template note for BetterBots**: Vanilla `zealot_invisibility` has no `ability_meta_data`. BetterBots injects `activation.action_input = "stance_pressed"` so bots can enter this ability path.

**What it does** (from buff `zealot_invisibility`):
- Grants **3s** of stealth (invisible keyword)
- **+20% movement speed**
- **+100% critical strike chance**
- **+150% finesse damage bonus**
- **+150% backstab damage**
- **+150% flanking damage**
- **+100% melee rending**
- Allows backstabbing and flanking while active
- Breaks on: shooting, hitting enemies, reviving, rescuing, pulling up, removing nets, throwing grenades or knives
- Exception: bleeding, burning, frag grenade, plasma, and electrocution damage types do NOT break stealth via `on_hit`
- 0.5s exit grace period (non-damaging actions within 0.5s of activation don't break stealth)

**Bot usage notes**: Single press of `combat_ability_pressed`. Ideal for:
- Repositioning behind an elite for a massive backstab
- Emergency escape from being surrounded
- Setting up a heavy attack on a high-value target before breaking stealth
- The bot should attack immediately after activation to maximize the damage buffs

#### Talent Variant: Increased Duration
| Field | Value |
|---|---|
| Talent name | `zealot_increased_duration` |
| Player ability | `zealot_invisibility_improved` |
| Buff | `zealot_invisibility_increased_duration` |
| Duration | **5s** (from `talent_settings.zealot_increased_duration.duration = 5`) |

Also grants on stealth end: -75% threat weight and +50% backstab damage for 5s.

#### Talent Variant: Increased Damage / Longer Cooldown
| Field | Value |
|---|---|
| Talent name | `zealot_stealth_more_cd_more_damage` |
| Buff | `zealot_increase_ability_cooldown_increase_bonus` |

Increases cooldown (flat reduction is negative = increase), but adds extra finesse and backstab damage during stealth. Also adds perfect block timing bonus. Not in the 1.14.2 tree.

#### Related Talents
- **Leaving stealth restores toughness** (`zealot_leaving_stealth_restores_toughness`): 50% toughness when stealth starts, then 30% damage reduction (`damage_taken_multiplier = 0.7`) for 8s when stealth ends (`zealot_buff_templates.lua:439-453`)
- **Stealth cooldown on kills** (`zealot_stealth_cooldown_regeneration`, implemented via special rule `zealot_invisibility_refund_cooldown`): during Shroudfield, kills restore 50% of a charge for monsters, 30% for ogryns, 15% for other enemies
- **Missing health restores resource** (`zealot_restore_stealth_cd_on_damage`, buff `zealot_cooldown_based_on_health`): once per second, restores up to 0.5 resource, scaled by missing health and reaching the full 0.5 at 25% health or below (`zealot_buff_templates.lua:2506-2543`). Applies to any combat ability.

---

### 3. Chorus of Spiritual Fortitude (internal: `zealot_bolstering_prayer`; formerly: Bolstering Prayer) (Relic / Channel)

| Field | Value |
|---|---|
| Internal talent name | `zealot_bolstering_prayer` |
| Player ability ID | `zealot_relic` |
| Slot | `slot_combat_ability` |
| Ability group | `bolstering_prayer` |
| Cost / regen | **60 resource at 1/s, so 60s** (`zealot_abilities.lua:35-55`) |
| Max charges | 1 |
| Inventory item | `content/items/weapons/player/preacher_relic` |

**IMPORTANT**: This is an **item-based ability** -- there is NO `ability_template` field. The relic is wielded as an inventory item in `slot_combat_ability`. The channel pauses resource regen at start (`action_zealot_channel.lua:129`); regen resumes when the channel finishes (`:452`) or once the relic is no longer wielded (`pause_resource_regen_settings`, `zealot_abilities.lua:47-54`).

**Input actions**: Wielding the relic runs `action_wield` (0.5s), which auto-chains into `channel`; the channel's end queues `wield_previous` (`zealot_relic.lua:L93-L158`). Relic inputs are `channel`, `wield_previous` and `exit_ability` (all `wielded_input_pressed`), plus `cancel_channeling` = `action_two_pressed` (buffer 0.2s, `zealot_relic.lua:43-51`).

**What it does** (`zealot_relic.lua:112-150`, `extension_systems/weapon/actions/action_zealot_channel.lua`):
- Spends the charge at channel start (`action_zealot_channel.lua:118`)
- **Channel duration**: 3.67s after a 0.5s `action_wield` that auto-chains into it (`zealot_relic.lua:L99,L126`; 5.5s before 1.13.0)
- **Uninterruptible**: yes (`uninterruptible = true`): damage cannot interrupt it. `stop_input = "cancel_channeling"` (block) ends it early; BetterBots never sends it
- **Ticks**: every 0.8s, the first at channel start, about 5 per channel. Each tick, every unit in coherency with the Zealot (the Zealot included) gets `bolstering_prayer_resist_death` (1.5s `unkillable` + `stun_immune`, `zealot_buff_templates.lua:148-157`), a 20% toughness replenish, and one `zealot_channel_toughness_bonus` stack (`action_zealot_channel.lua:176-192`)
- **Continuous toughness**: units in coherency also replenish 25% toughness per second during the channel (`team_toughness = 0.25`, `action_zealot_channel.lua:145-155`). The tooltip's 45% per pulse is 20% + 25%
- **Bonus toughness**: `zealot_channel_toughness_bonus` gives **+15 flat max toughness** per stack (up to 5 stacks = +75, 10s duration)
- **Stagger and suppression** (base ability, see Talent Modifiers): the first tick suppresses every aggroed suppressible minion with line of sight and staggers enemies within 10m (`radius = 10`, +0.1m per second of channel); later ticks only reach enemies within 8m (`DamageSettings.in_melee_range`) (`action_zealot_channel.lua:217-269,348-402`)
- **Forced stagger**: enemies within 4m (`force_stagger_radius = 4`) get a 2s blinding stagger (`force_stagger_duration = 2`) each tick; bosses only on the first and odd ticks (`action_zealot_channel.lua:315-335,404-436`)
- Corruption healing only with the Mortis Trials buff `hordes_buff_zealot_channel_heals_corruption` (`action_zealot_channel.lua:66,194`)

**Bot usage notes**: Vanilla bots cannot use it. The `template_name` stays `"none"` because there's no `ability_template`, so `conditions.can_activate_ability` returns false before it reaches `_can_activate_zealot_relic` (`bt_bot_conditions.lua:70-80,93-94`). BetterBots wields the relic and queues `channel` through its item path (`scripts/mods/BetterBots/item_profiles.lua:146`); the wield auto-chains the channel and the channel's end returns to the previous weapon, so no hold input or manual switch back is needed. Best used when the team is low on toughness or a pack is about to reach it.

#### Talent Modifiers
- **Staggers enemies**: part of the base ability. `zealot_bolstering_prayer` grants special rule `zealot_channel_staggers` itself (`zealot_talents.lua:153-162`); the separate `zealot_channel_staggers` talent is not in the 1.14.2 tree
- **Grants damage buff** (`zealot_channel_grants_damage`): each tick adds a `zealot_channel_damage` stack to units in coherency, +6% damage per stack, up to 5 stacks (30%), 10s
- **Grants toughness DR** (`zealot_channel_grants_toughness_damage_reduction`): each tick adds 8% toughness damage reduction per stack, up to 5 stacks (40%), 10s
- The two modifiers share the `prayer_1` exclusive group (`zealot_tree.lua:631,655`)

---

## Blitz (Grenade Abilities)

Three mutually exclusive grenade types.

### 1. Stun Grenade (Default)

| Field | Value |
|---|---|
| Internal talent name | `zealot_shock_grenade` |
| Player ability ID | `zealot_shock_grenade` |
| Slot | `slot_grenade_ability` |
| Inventory item | `content/items/weapons/player/grenade_shock` |
| Max charges | **3** (`talent_settings_2.grenade.max_charges`) |
| Stat buff for extra | `extra_max_amount_of_grenades` |

**What it does**: Throws a shock grenade. The explosion (radius 8m, `settings/damage/explosion_templates/player_grenade_explosion_templates.lua:68-103`) applies the `shock_grenade_interval` electrocution, which staggers enemies repeatedly, and suppresses within 15m with `instant_aggro`.

**Bot usage notes**: Standard grenade throw via `grenade_ability_pressed`. Use against dense packs, especially to interrupt dangerous elite/special pressure or to create space when the fight starts collapsing.

#### Talent Modifier
- **Stunstorm Grenade** (internal: `zealot_improved_stun_grenade`; formerly: Improved Stun Grenade): +50% explosion radius (`explosion_radius_modifier_shock = 0.5`, so 12m)

### 2. Immolation Grenade (internal: `zealot_flame_grenade`; formerly: Flame Grenade)

| Field | Value |
|---|---|
| Internal talent name | `zealot_flame_grenade` |
| Player ability ID | `zealot_fire_grenade` |
| Slot | `slot_grenade_ability` |
| Inventory item | `content/items/weapons/player/grenade_fire` |
| Stat buff for extra | `extra_max_amount_of_grenades` |
| Max charges | **3** (`talent_settings_3.grenade.max_charges`) |

**What it does**: Throws a fire grenade that creates a burning area (liquid_area_fire_burning damage profile). Deals damage over time to enemies in the area.

**Bot usage notes**: Best thrown at chokepoints or dense groups. Creates area denial. Bots should avoid throwing at their own feet and should not rapidly stack a second control grenade into the same short window.

### 3. Blades of Faith (internal: `zealot_throwing_knives`; formerly: Throwing Knives)

| Field | Value |
|---|---|
| Internal talent name | `zealot_throwing_knives` |
| Player ability ID | `zealot_throwing_knives` |
| Slot | `slot_grenade_ability` |
| Inventory item | `inventory_item_reference = "content/items/weapons/player/zealot_throwing_knives"` (`zealot_abilities.lua:106-120`) |
| Stat buff for extra | `extra_max_amount_of_grenades` |
| Max charges | **12** |
| Refill | 1 knife per elite or special melee kill; ammo pickups |

**Special rules applied**:
- `disable_grenade_pickups` -- cannot pick up grenade boxes
- `ammo_pickups_refills_grenades` -- ammo pickups restore knives
- `zealot_throwing_knives` -- enables knife-specific mechanics

**What it does**: Fast-throwing single-target projectiles. Replenished by elite and special melee kills (1 per kill, `CheckProcFunctions.on_elite_or_special_melee_kill`, `zealot_buff_templates.lua:3897-3938`). Uses `zealot_throwing_knives` damage profile (585 attack power; no damage against `super_armor`, x0.5 against `resistant`, `zealot_damage_profile_templates.lua:256-301`). Since 1.14.0 the throw runs through `BaseTemplateSettings.actions.grenade_ability_zealot_throwing_knives` (`base_template_settings.lua:163`).

**Bot usage notes**: High-frequency use ability. Bots should throw at specials/elites at range, then kill elites or specials in melee to replenish. Unlike grenades, these are meant to be used frequently.

#### Talent Modifier
- **Bleed generates knives** (`zealot_bleed_generates_throwing_knife`): not in the 1.14.2 tree, and its buff `zealot_throwing_knife_on_bleed_kill` has an empty body (`zealot_buff_templates.lua:3939-3968`)

---

## Auras (Coherency Buffs)

The base aura plus three aura nodes in the `aura` exclusive group (`zealot_tree.lua:463,518,1453`).

### 1. The Emperor's Will (Default)

| Field | Value |
|---|---|
| Talent name | `zealot_toughness_damage_coherency` |
| Coherency buff | `zealot_coherency_toughness_damage_resistance` |
| Coherency ID | `zelot_maniac_coherency_aura` |

**Effect**: Allies in coherency take **7.5% less toughness damage** (`toughness_damage_taken_multiplier = 0.925`).

#### Improved Variant — Benediction
- Talent: `zealot_toughness_damage_reduction_coherency_improved`
- Buff: `zealot_coherency_toughness_damage_resistance_improved`
- Effect: **15% toughness damage reduction** (`multiplier = 0.85`)

### 2. Beacon of Purity (internal: `zealot_corruption_healing_coherency`; formerly: Cleansing Prayer) (Corruption Healing)

| Field | Value |
|---|---|
| Talent name | `zealot_corruption_healing_coherency` |
| Coherency buff | `zealot_preacher_coherency_corruption_healing` |
| Type | `interval_buff` |
| Interval | **1s** |

**Effect**: Allies in coherency heal **0.5 corruption** per second. This base talent is not in the 1.14.2 tree; only the improved node is.

#### Improved Variant (Beacon of Purity)
- Talent: `zealot_corruption_healing_coherency_improved`
- Buff: `zealot_preacher_coherency_corruption_healing_improved`
- Effect: **1.5 corruption** healed per second

### 3. Stamina Cost Reduction

| Field | Value |
|---|---|
| Talent name | `zealot_stamina_cost_multiplier_aura` |
| Coherency buff | `zealot_stamina_cost_multiplier_aura` |

**Effect**: Allies in coherency have **15% reduced stamina cost** (`stamina_cost_multiplier = 0.85`) and **0.15s shorter stamina regeneration delay** (`stamina_regeneration_delay = -0.15`).

### 4. Loner (internal: `zealot_always_in_coherency`; formerly: Lone Wolf) (Always in Coherency)

| Field | Value |
|---|---|
| Talent name | `zealot_always_in_coherency` |
| Coherency buff | `zealot_always_in_coherency_buff` |

**Effect**: Always count as in at least **2 coherency** (even when solo). Improved variant (`zealot_always_in_coherency_improved`) counts as 3. Neither is in the 1.14.2 tree.

**Bot usage notes**: Auras are passive -- no bot action needed. However, bots should try to stay in coherency range of the player to benefit from and provide aura effects.

---

## Passives

### Martyrdom

| Field | Value |
|---|---|
| Talent name | `zealot_martyrdom` |
| Buff | `zealot_martyrdom_base` |

**Effect**: For each missing health segment (wound), gain **+10% melee damage**. Max 5 stacks.
- Toughness variant (talent: `zealot_martyrdom_grants_toughness`, buff: `zealot_martyrdom_toughness`): -7.5% toughness damage taken per missing segment
- Attack speed variant (`zealot_martyrdom_grants_attack_speed`): +6% attack speed per missing segment
- Toughness replenish variant (`zealot_martyrdom_toughness_modifier`): +5% toughness replenish per missing segment
- CDR variant (`zealot_martyrdom_cdr`): +0.1 resource per second per missing segment; not in the 1.14.2 tree

### Until Death (Resist Death)

| Field | Value |
|---|---|
| Buff | `zealot_resist_death` |
| Active duration | **8s** (Unkillable window; `talent_settings_zealot.lua:335-338`) |
| Cooldown | **120s** (2 minutes) |
| Trigger | `on_damage_taken` that would kill |

**Effect**: When you would die, instead become Unkillable (`proc_keywords = { unkillable }`, `zealot_buff_templates.lua:3467-3484`) for 8s. 120s internal cooldown. Shows `resist_death` keyword while off cooldown (via `off_cooldown_keywords`). Note: `stun_immune` is NOT on this buff -- it exists on the separate `bolstering_prayer_resist_death` buff.

Since 1.13.0 it is a keystone node (`zealot_tree.lua:67`). It is outside the `keystone` exclusive group, so it can be taken together with Martyrdom, Blazing Piety or Inexorable Judgement.

#### Keystone Modifiers
- **Holy Revenant** (`zealot_resist_death_heal`, buff `zealot_resist_death_leech`): while Unkillable, heals 0.7% of damage dealt (x3 for melee), up to 25% max health; the proc also staggers nearby enemies (special rule `zealot_resist_death_staggers`)
- **Zealous Pilgrim** (`zealot_resist_death_ability`): any combat ability use grants `zealot_resist_death_temp` (4s Unkillable; Shroudfield at stealth end, Chorus when the channel ends, `action_zealot_channel.lua:480`), plus +10% damage and +10% attack speed while Unkillable. Shares the `resist_death_1` exclusive group with Holy Revenant
- **Fire and Fury** (`zealot_resist_death_fire`): while Unkillable, hits apply burn (3 stacks melee, 1 ranged, max 12)
- **Risen** (`zealot_resist_death_golden_toughness`): while Unkillable, +5 bonus toughness per second, up to 8 stacks (+40), 5s
- Buffs at `zealot_buff_templates.lua:4846-5160`. The old leech variant (`zealot_resist_death_healing`, buff `zealot_resist_death_improved_with_leech`) and the instant-charge talent (`zealot_until_death_ability_cooldown`) are not in the 1.14.2 tree.

### Melee Attack Speed

| Field | Value |
|---|---|
| Talent name | `zealot_attack_speed` |
| Buff | `zealot_increased_melee_attack_speed` |

**Effect**: +10% melee attack speed and +5% movement speed (passive, always active; `zealot_buff_templates.lua:1379-1386`).

### Increased Damage vs Disgustingly Resilient

| Field | Value |
|---|---|
| Talent name | `zealot_increased_damage_vs_resilient` |
| Buff | `zealot_preacher_damage_vs_disgusting` |

**Effect**: +20% damage vs Disgusting and Resistant enemies.

### Reduced Corruption Damage

| Field | Value |
|---|---|
| Buff | `zealot_preacher_reduce_corruption_damage` |

**Effect**: 50% reduced corruption taken (`corruption_taken_multiplier = 0.5`).

---

## Keystones

Four keystone nodes at 1.14.2: Martyrdom, Blazing Piety and Inexorable Judgement (exclusive group `keystone`), plus Until Death (see Passives > Until Death).

### 1. Martyrdom (zealot_2 tree)

See Passives > Martyrdom above. The core keystone for the Maniac (zealot_2) path. Damage scales with missing health.

### 2. Blazing Piety (internal: `zealot_fanatic_rage`; formerly: Fanatic Rage) (zealot_3 tree -- Preacher)

| Field | Value |
|---|---|
| Talent name | `zealot_fanatic_rage` |
| Buff | `zealot_fanatic_rage` |
| Type | `proc_buff` with talent resource |
| Max resource | **25 stacks** |
| Decay | Stacks decay after **8s** |
| Range | **25m** (enemies dying within range grant stacks) |

**Effect**: Enemies dying near you grant Fury stacks; the base talent also grants stacks on your crits (special rule `zealot_preacher_crits_grants_stack`). Reaching max starts `zealot_fanatic_rage_buff` for 8s (**+15% crit chance**); stacks reset to 0 when it ends.

#### Talent Modifiers
- **Improved crit** (`zealot_fanatic_rage_improved`): additional +10% crit chance at max
- **Crits grant stacks** (`zealot_fanatic_rage_stacks_on_crit`): not in the 1.14.2 tree; the base talent already carries the crit rule
- **Toughness on max** (`zealot_fanatic_rage_toughness_on_max`): 50% toughness restore on reaching max, then 2% per second while at max, plus **25% toughness damage reduction** at max
- **Shared rage** (`zealot_shared_fanatic_rage`): allies in coherency gain 10% crit from your rage

### 3. Inexorable Judgement (internal: `zealot_quickness_passive`; formerly: Quickness) (zealot_3 tree -- Preacher)

| Field | Value |
|---|---|
| Talent name | `zealot_quickness_passive` |
| Buff | `zealot_quickness_passive` (parent) + `zealot_quickness_counter` (child) |
| Max stacks | **20** |
| Active duration | **6s** (base), **10s** (increased) |

**Effect**: Moving builds Momentum stacks (1 per 5m moved, doubled while sprinting). On hit, all stacks are consumed and grant per-stack bonuses for 6s:
- +1% melee attack speed per stack
- +1% ranged attack speed per stack
- +1% damage per stack
- +0.5% dodge speed per stack
- +0.5% dodge distance per stack
- -1% dodge cooldown per stack

Consuming stacks has no cooldown; the `t + 8` timer in `on_stacks_removed_func` only gates an achievement stat.

#### Talent Modifiers
- **Dodge stacks** (`zealot_quickness_passive_dodge_stacks`): successful dodges grant 3 stacks
- **Toughness per stack** (`zealot_quickness_toughness_per_stack`): replenish 2% toughness per stack consumed; not in the 1.14.2 tree
- **Momentum toughness** (`zealot_momentum_toughness_replenish`): 0.5% toughness regen per stack per second while active
- **Increased duration** (special rule `zealot_quickness_increased_duration`): active buff lasts 10s instead of 6s

---

## Toughness Talents

| Talent | Buff | Effect |
|---|---|---|
| Blood Redemption (base talent `zealot_more_toughness_on_melee`) | `zealot_increased_toughness_recovery_from_kills`, `toughness_melee_replenish = 0.75` | +75% toughness from melee kills |
| Toughness DR after crit (`zealot_crits_reduce_toughness_damage`) | `toughness_damage_taken_multiplier = 0.6` | 40% toughness DR for 4s after a crit |
| Toughness on heavy kills | `zealot_toughness_on_heavy_kills` | 10% toughness per heavy attack kill |
| Toughness while shooting | `zealot_toughness_while_shooting` | 10% toughness per second while shooting the ranged weapon (and 0.5s after); replaced `zealot_toughness_on_ranged_kill` (4% per ranged kill), which is not in the 1.14.2 tree |
| Toughness on dodge | `zealot_toughness_on_dodge` | 15% toughness per successful dodge (0.5s cooldown) |
| Toughness in melee range | `zealot_toughness_in_melee` | 2.5% toughness per second plus 1% per extra enemy within 5m, max 7.5%; monsters and captains count as 6 enemies |
| Toughness to the targeted ally | `zealot_melee_kills_restore_toughness_to_target` | Melee kill of an enemy targeting an ally: 7.5% toughness to that ally, 5% to self |

---

## Talent Tree Summary

The Zealot talent tree has three main paths, each centered on a different playstyle:

### Left Path: Infiltrator / Assassin (zealot_1 / Pious Stabber)
- **Combat ability**: Stealth / Shroudfield
- **Aura**: Loner (always in coherency); not in the 1.14.2 tree
- **Focus**: Backstab damage, flanking, dodge synergies, finesse damage
- **Key talents**: `zealot_backstab_damage`, `zealot_increased_crit_and_weakspot_damage_after_dodge`, `zealot_more_damage_when_low_on_stamina`

### Center Path: Maniac / Berserker (zealot_2)
- **Combat ability**: Fury of the Faithful (dash; internal/template naming still references Chastise the Wicked)
- **Keystone**: Martyrdom
- **Aura**: The Emperor's Will (toughness DR)
- **Focus**: Attack speed, bleed, crit chains, melee damage stacking
- **Key talents**: `zealot_crits_apply_bleed`, `zealot_martyrdom_grants_attack_speed`, `zealot_hits_grant_stacking_damage`
- **Blitz**: Stun Grenade or Blades of Faith

### Right Path: Preacher / Support (zealot_3)
- **Combat ability**: Chorus of Spiritual Fortitude (relic channel)
- **Keystones**: Blazing Piety, Inexorable Judgement
- **Aura**: Beacon of Purity (corruption healing)
- **Focus**: Team support, impact/cleave, damage vs elites, toughness management
- **Key talents**: `zealot_fanatic_rage`, `zealot_quickness_passive`, `zealot_multi_hits_increase_damage`, `zealot_shared_fanatic_rage`
- **Blitz**: Immolation Grenade

### Cross-Path Talents (available to multiple builds)
- `zealot_elite_kills_empowers`: +10% damage, 15% toughness on elite kills
- `zealot_uninterruptible_no_slow_heavies`: uninterruptible heavy attacks
- `zealot_damage_vs_elites`: +15% damage vs elites
- `zealot_revive_speed`: +25% revive speed, 10% move speed, 15% toughness DR for 5s
- `zealot_sprint_improvements`: +10% sprint speed, -10% sprint cost, slowdown immunity after 1s

---

## Practical Usage (Community Guides)

### When to use Fury of the Faithful (Dash)
- **Engage**: Close distance to specials (trappers, snipers, flamers) for quick kills
- **Toughness recovery**: Use when toughness is depleted for 50% instant restore
- **Elite burst**: The guaranteed crit + rending makes the first hit post-dash devastating against armored targets
- **Escape**: Can dash through enemies to break out of encirclement
- **Combo**: Prep a heavy attack before dashing for maximum first-hit damage
- **Do NOT dash into**: Crushers (super armor), void shields, and `resistant` enemies such as Bulwarks and Plague Ogryns -- the dash stops on these

### When to use Stealth (Shroudfield)
- **Assassination**: Activate, reposition behind a Crusher/Mauler, deliver a massive backstab
- **Emergency**: Pop when surrounded to shed aggro and reposition
- **Revive**: Stealth DOES break on revive (`on_revive` is a registered proc event in the buff). Do not use stealth to revive.
- **Duration management**: Attack quickly after activating -- the buffs are massive but brief (3-5s)
- **Caution**: Throwing grenades WILL break stealth

### When to use Chorus of Spiritual Fortitude (Relic)
- **Team heal**: Use during safe moments when team toughness is depleted
- **Pre-engagement**: Channel briefly before a known dangerous encounter
- **Stagger utility**: The base channel staggers and suppresses, so it can be used defensively when surrounded
- **Channel lock**: Channeling locks you into the relic weapon for about 3.7s; damage cannot interrupt it, and coherent allies (and you) are Unkillable during it

### When to use grenades
- **Stun grenade**: Interrupt dangerous enemy attacks, crowd control dense packs, stagger mutants mid-charge
- **Immolation Grenade**: Area denial at chokepoints, soften hordes before engagement
- **Blades of Faith**: Use constantly on specials at range; the 12-charge pool and melee-kill refill means these should be used aggressively and often

---

## Bot Implementation Priority

| Ability | Pattern | Complexity | Priority |
|---|---|---|---|
| Stealth (Shroudfield) | `stance_pressed` (single press) | Low | Tier 2 (metadata injection) |
| Fury of the Faithful (Chastise the Wicked) | `aim_pressed` -> hold -> `aim_released` | Medium | Tier 2 |
| Blades of Faith | Item-based grenade | Medium | Tier 3 (grenade path, `scripts/mods/BetterBots/heuristics_grenade.lua`) |
| Stun/Immolation Grenade | Item-based grenade | Medium | Tier 3 (grenade path, `scripts/mods/BetterBots/heuristics_grenade.lua`) |
| Chorus of Spiritual Fortitude | Item-based, channel, no `ability_template` | High | Tier 3 (item path, `scripts/mods/BetterBots/item_profiles.lua`) |

### Key Source References

| File | Content |
|---|---|
| `ability_templates/zealot_dash.lua` | Dash action inputs and action hierarchy |
| `ability_templates/zealot_invisibility.lua` | Stealth action inputs (single press) |
| `player_abilities/abilities/zealot_abilities.lua` | All ability definitions with resource costs, regen and charges |
| `archetype_talents/talents/zealot_talents.lua` | Full talent tree with all talent nodes |
| `buff/archetype_buff_templates/zealot_buff_templates.lua` | All buff implementations |
| `talent/talent_settings_zealot.lua` | Numeric values for all talent parameters |
| `lunge/zealot_lunge_templates.lua` | Dash lunge speed curves and damage settings |

### Sources (Community)
- [Steam Guide: Zealot Talents & Mechanics [1.14.x]](https://steamcommunity.com/sharedfiles/filedetails/?id=3088553235)
- [Darktide Zealot Class Overview](https://darktide.gameslantern.com/classes)
- [Tips For Playing A Zealot](https://www.thegamer.com/warhammer-40000-darktide-zealot-preacher-class-guide/)
- [Zealot: Preacher Wiki](https://warhammer-40k-darktide.fandom.com/wiki/Zealot:_Preacher)
- [Fatshark Dev Blog: Talent Trees Deep Dive](https://www.playdarktide.com/news/dev-blog-talent-trees-deep-dive)
- [SteamDB Hotfix #35 (shows dual naming `Chastise the Wicked` / `Fury of the Faithful`)](https://steamdb.info/patchnotes/13937298/)

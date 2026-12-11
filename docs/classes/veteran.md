# Veteran (Sharpshooter)

> Sources: checked against Darktide 1.14.2 (`Darktide-Source-Code` `7c1725139`, decompiled source at `../Darktide-Source-Code/`)
> Last updated: 2026-12-11

## Overview

The Veteran is a ranged-damage-focused class with 150 HP and Veteran-tier toughness. Base
critical strike chance is 10%. The class excels at eliminating elites, specials, and bosses
at range. The talent tree has three clear "lanes" corresponding to the three combat ability
variants, but zig-zagging between lanes is encouraged by the layout.

**Archetype file:** `scripts/settings/archetype/archetypes/veteran_archetype.lua`

**Base talents (always active)** (`veteran_archetype.lua:59-83`):
- `veteran_aura_gain_ammo_on_elite_kill` (**Survivalist** aura; formerly: Scavenger)
- `veteran_combat_ability_stance` (Volley Fire, base combat ability, `target_slot = "slot_combat_ability"`)
- `veteran_cover_peeking` (Cover Peeking)
- `veteran_frag_grenade` (**Shredder Frag Grenade**; formerly: Frag Grenade; `target_slot = "slot_grenade_ability"`)
- `veteran_supression_immunity` (Suppression Immunity)
- `veteran_base_ranged_damage` (Guardsman: +25% ranged damage; `talent_settings_veteran.lua:64-66`, `veteran_buff_templates.lua:2119-2128`)
- `veteran_survivalist_passive` (Sharpshooter: elite or special kills restore 1% ammo to you, 5s cooldown; `talent_settings_veteran.lua:67-70`, `veteran_buff_templates.lua:3510-3536`)

---

## Combat Ability (F key)

All three variants share the same underlying template structure. The ability uses a
press-hold-release input pattern: `combat_ability_pressed` -> optional hold (aim phase) ->
`combat_ability_released` (execute). There is also a `block_cancel` to abort. Since 1.14.0 the
raw inputs are aliases (`input_alias = "wielded_input_pressed"` / `"wielded_input_hold"`,
`veteran_combat_ability.lua:8-38`) that `ActionInputParser.set_active_slot` maps to the active
slot's wield inputs (`action_input_parser.lua:108-143`); the action input names are unchanged.

**Template files:**
- `scripts/settings/ability/ability_templates/veteran_combat_ability.lua`
- `scripts/settings/ability/ability_templates/veteran_stealth_combat_ability.lua`

**Action logic:** `scripts/extension_systems/ability/actions/action_veteran_combat_ability.lua`

**`ability_meta_data` (for bot activation):**
```lua
ability_meta_data = {
    activation = {
        action_input = "stance_pressed",
    },
}
```

Both templates ship with `action_input = "stance_pressed"` in `ability_meta_data`, but their
actual action graph is `combat_ability_pressed` -> `combat_ability_released` (hold/release).
BetterBots keeps its own metadata for both templates (`scripts/mods/BetterBots/meta_data.lua:81-106`):
`combat_ability_pressed` with `min_hold_time = 0.075` and `wait_action = combat_ability_released`.
It does not write this onto the engine template, which would make the vanilla BT branch live.

### Variant 1: Volley Fire / Executioner's Stance (Ranger path)

**Volley Fire** is the base combat ability. **Executioner's Stance** (internal: `veteran_combat_ability_elite_and_special_outlines`) is its augmented talent upgrade that adds enemy outlines, improved damage bonuses, toughness regen, and kill-based duration extension.

| Field | Value |
|---|---|
| Internal name | `veteran_combat_ability_stance` (base) / `veteran_combat_ability_stance_improved` (augmented) |
| Ability group | `volley_fire_stance` |
| Ability template | `veteran_combat_ability` |
| Slot | `slot_combat_ability` (1.14.0 removed the `ability_type` field from ability definitions) |
| Class tag | `ranger` |
| Recharge | `resource_cost_per_charge = 30` (`veteran_2.combat_ability.cooldown`) at `resource_regen_per_second = 1`: 30s per charge (`veteran_abilities.lua:12,16`; `talent_settings_veteran.lua:79`) |
| Max charges | 1 |
| Required weapon | `ranged` (must have ranged weapon) |
| Duration | 6s (base Volley Fire), 9s with The Bigger They Are... (`veteran_combat_ability_ogryn_outlines`; `talent_settings_veteran.lua:81-82`) |

**What it does:**
- Enters Ranged Stance, instantly equipping the ranged weapon
- Applies `veteran_combat_ability_stance_master` buff (or `_increased_duration` variant)
- Grants keyword `veteran_combat_ability_stance` which activates conditional stat buffs
- Base Volley Fire stats (always active during stance via `veteran_combat_ability_increased_ranged_and_weakspot_damage_base`):
  - +15% Ranged Damage
  - +15% Ranged Weakspot Damage
  - +50% Ranged Impact Modifier
- Executioner's Stance stats (with outlines talent, `..._outlines` buff stacks on top of the base buff and adds the difference; `veteran_buff_templates.lua:295-338`):
  - +25% Ranged Damage total (base +15% plus 10%)
  - +25% Ranged Weakspot Damage total
  - +100% Ranged Impact Modifier total
  - Replenishes 10% toughness/s while active
  - FOV multiplied by 0.85 (slight zoom)
  - Recoil -24%, Spread -38%, Sway x0.4
  - FOV, recoil, spread and sway sit on `veteran_combat_ability_stance_master` (`veteran_buff_templates.lua:86-218`), so base Volley Fire gets them too, along with `stun_immune`, `slowdown_immune`, `suppression_immune` and `uninterruptible`
  - Killing an outline-eligible enemy re-adds the stance buff, refreshing it to full duration; only the outlines talent grants the special rule `veteran_combat_ability_outlined_kills_extends_duration` that enables this (`veteran_talents.lua:287-349`; `veteran_buff_templates.lua:145-168`)
  - Outline eligibility is a breed check (`_can_show_outline`, `veteran_buff_templates.lua:372-403`); the visible outline is only drawn for a local human player, so bots still get the kill refresh

**Key talents that modify it:**
| Talent | Internal ID | Effect |
|---|---|---|
| Volley Fire (base) | `veteran_combat_ability_stance` | Base combat ability: +15% ranged damage/weakspot |
| Executioner's Stance (augmented) | `veteran_combat_ability_elite_and_special_outlines` | Upgrades Volley Fire to +25%/25%, outlines elites/specials, outlined kills refresh duration, 10% toughness/s |
| The Bigger They Are... (loc key `loc_talent_ranger_volley_fire_big_game_hunter`) | `veteran_combat_ability_ogryn_outlines` | Also outlines ogryn, monster and captain enemies and makes the stance last 9s (`action_veteran_combat_ability.lua:178-186`). The tooltip shows +25% damage vs Ogryn/Monsters, but the buff `veteran_combat_ability_increased_damage_vs_ogryn_and_monsters` has an empty `conditional_stat_buffs` (`veteran_buff_templates.lua:339-354`) |
| Ranged Roamer Outlines | `veteran_combat_ability_ranged_roamer_outlines` | Outlines ranged enemies too (breeds with `volley_fire_target`) |
| Coherency Outlines | `veteran_combat_ability_coherency_outlines` | Shares outlines to allies in coherency for 5s |
| Reloads Weapon | `veteran_combat_ability_reloads_secondary_weapon` | Ability instantly reloads ranged weapon (defined, not in `veteran_tree.lua`) |
| Extra Charge | `veteran_combat_ability_extra_charge` | +1 ability charge, +33% cost per charge (`combat_ability_resource_cost_per_use_modifier = 0.33`, `veteran_buff_templates.lua:355-363`): about 40s per charge for the stance |

**Bot usage notes:**
- Activate when multiple elites/specials are visible at medium-long range
- Should be used proactively before engaging high-threat targets, not as panic button
- Best when bot has clear line of sight and ranged weapon equipped
- Bot must have ranged weapon wielded (or ability auto-equips it)
- Duration of 6s (9s with The Bigger They Are...) means bot should already be in a shooting position
- 30s recharge is short, so relatively spammable

### Variant 2: Infiltrate (Shock Trooper path)

| Field | Value |
|---|---|
| Internal name | `veteran_combat_ability_stealth` |
| Ability group | `veteran_stealth` |
| Ability template | `veteran_stealth_combat_ability` |
| Slot | `slot_combat_ability` |
| Class tag | `shock_trooper` |
| Recharge | `resource_cost_per_charge = 40` (`veteran_1.combat_ability.cooldown`) at 1 per second: 40s (`veteran_abilities.lua:65-71`; `talent_settings_veteran.lua:7`) |
| Max charges | 1 |
| Required weapon | `nil` (any weapon) |

**What it does:**
- Triggers `on_combat_ability` proc event -> adds `veteran_invisibility` buff
- Invisibility buff: 8s duration, `keywords.invisible`, +25% movement speed (`veteran_buff_templates.lua:1115-1274`)
- Always adds `veteran_damage_bonus_leaving_invisibility` on stealth start: +30% damage during stealth and for 8s after (`veteran_buff_templates.lua:1080-1092`, `1235`)
- Staggers and suppresses enemies within 9m when stealth ends (`stagger_range = in_melee_range + 1`, `DamageSettings.in_melee_range = 8`)
- Recovering full toughness on activation (server-side `Toughness.recover_max_toughness`)
- Plays `ability_cloak` animation (no shout, no stance)
- Stealth breaks on: shooting, hitting, a grenade throw action (`action_throw_grenade`), reviving, rescuing, pulling up, removing a net. Damage of type bleeding, burning, `grenade_frag` or plasma never breaks it; with the `can_attack_during_invisibility` keyword no damage type does. Non-damaging procs within 0.5s of activation are ignored.
- Does NOT abort sprint, does NOT prevent sprint

**Key talents that modify it:**
| Talent | Internal ID | Effect |
|---|---|---|
| Infiltrate (base) | `veteran_invisibility_on_combat_ability` | Grants stealth + movement speed on combat ability |
| Damage Leaving Stealth | `veteran_damage_bonus_leaving_invisibility` | +30% damage for 8s after stealth ends; base Infiltrate already adds this buff, the talent entry is not in `veteran_tree.lua` |
| Toughness Leaving Stealth | `veteran_toughness_bonus_leaving_invisibility` | 50% toughness damage reduction for 10s after stealth ends |
| Reduced Threat | `veteran_reduced_threat_after_combat_ability` | -90% threat for 10s after stealth ends |
| Close Damage Bonus | `veteran_increased_close_damage_after_combat_ability` | +15% close damage (`damage_near`) for 10s after ability use |
| Weakspot Power Bonus | `veteran_increased_weakspot_power_after_combat_ability` | +20% weakspot power for 10s after ability use |

**Bot usage notes:**
- Use as escape when surrounded or about to go down (toughness recovery + stealth)
- Use to reposition safely when pinned by ranged enemies
- Use to reach downed allies for revives safely
- Bot should NOT attack during stealth unless truly necessary (breaks it)
- 40s recharge ties Voice of Command for the longest of the three variants -- save for emergencies
- After stealth ends, the bot gets damage bonuses, so follow-up attacks are important
- Ideal trigger condition: toughness < 30% OR ally is downed and needs revive

### Variant 3: Voice of Command (Squad Leader path)

| Field | Value |
|---|---|
| Internal name | `veteran_combat_ability_shout` |
| Ability group | `voice_of_command` |
| Ability template | `veteran_combat_ability` |
| Slot | `slot_combat_ability` |
| Class tag | `squad_leader` |
| Recharge | `resource_cost_per_charge = 40` (`veteran_3.combat_ability.cooldown`) at 1 per second: 40s (`veteran_abilities.lua:72-77`; `talent_settings_veteran.lua:197`) |
| Max charges | 1 |
| Required weapon | `nil` (any weapon) |
| Shout radius | 9m (`veteran_3.combat_ability.radius`) |

**What it does:**
- Executes `ShoutAbilityImplementation.execute()` -- an AoE shout
- Uses `veteran_shout` shout target template:
  - **Enemies:** Applies `force_stagger_type_if_not_staggered = "heavy"` (2.5s duration), power level 500, uses `shout_stagger_veteran` damage profile. The forced heavy stagger skips already-staggered enemies (`shout_target_templates.lua:51-66`).
  - **Allies:** Can revive knocked-down allies (if talent taken)
- Recovers ALL toughness (`Toughness.recover_max_toughness`)
- Plays `ability_shout` animation
- Sets `combat_ability_component.active = true`

**Key talents that modify it:**
| Talent | Internal ID | Effect |
|---|---|---|
| Voice of Command (base) | `veteran_combat_ability_stagger_nearby_enemies` | Stagger enemies within 9m, restore toughness |
| Revive Allies | `veteran_combat_ability_revive_nearby_allies` | Shout revives downed allies in range, but radius -33% (about 6m) and cost +50% (60 at 1/s: 60s) (`veteran_buff_templates.lua:2490-2498`) |
| Toughness to Coherency | `veteran_combat_ability_increase_and_restore_toughness_to_coherency` | Grants +75 flat toughness to allies in coherency for 10s (`veteran_buff_templates.lua:2307-2316`) |
| Damage to Coherency | `veteran_combat_ability_melee_and_ranged_damage_to_coherency` | Grants melee and ranged damage buff to coherency allies (defined, not in `veteran_tree.lua`) |
| Extra Charge | `veteran_combat_ability_extra_charge` | +1 ability charge, +33% cost per charge (about 53s per charge) |
| Elite Kill CDR | `veteran_elite_kills_reduce_cooldown` | Each kill of a `special`-tagged enemy (`CheckProcFunctions.on_special_kill`; elites do not count despite the name) starts a 3s buff that restores 1 ability resource per second, about 3s of recharge per kill; the buff refreshes and does not stack (`veteran_buff_templates.lua:2129-2184`; `talent_settings_veteran.lua:54-57`). The 6s in the dev name (`veteran_3.passive_1.cooldown_reduction`) is unused. |

**Bot usage notes:**
- Use when surrounded by melee enemies (stagger buys 2.5s breathing room)
- Use when toughness is critically low (instant full recovery)
- Use when allies are downed and within 9m (revive talent)
- 40s recharge: still aggressive use; elite-kill CDR only adds about 3s per special kill
- Most team-friendly ability -- buffs coherency allies
- Ideal trigger: multiple enemies within 9m AND toughness < 50%, OR ally downed within range

---

## Blitz (Grenade)

All veteran grenades are item-based abilities with `inventory_item_name`, `only_uses_charges = true`
and `usage_cost_type = "charges"` (`veteran_abilities.lua:25-54`), NOT an `ability_template`. This means they
have no `ability_template` field and `template_name` stays `"none"` -- they are unreachable
via the standard BT ability activation path. BetterBots throws them through its own state machine
(`scripts/mods/BetterBots/grenade_fallback.lua`).

**Abilities file:** `scripts/settings/ability/player_abilities/abilities/veteran_abilities.lua`

### Shredder Frag Grenade (Default; formerly: Frag Grenade)

| Field | Value |
|---|---|
| Internal name | `veteran_frag_grenade` |
| Slot | `slot_grenade_ability` (charges only, no regen without talents) |
| Inventory item | `content/items/weapons/player/grenade_frag` |
| Max charges | 3 (`veteran_2.grenade.max_charges`) |
| Stat buff | `extra_max_amount_of_grenades` |

**What it does:**
- Fragmentation grenade with bleed -- AoE explosion dealing damage in radius
- Good horde clear and stagger
- Base 3 charges

**Key talents:**
| Talent | Internal ID | Effect |
|---|---|---|
| Extra Grenade | `veteran_extra_grenade` | +1 grenade, plus 20% chance to throw an extra grenade (`veteran_extra_grenade_throw_chance`) |
| Improved Grenades | `veteran_improved_grenades` | +25% frag damage, +25% explosion radius |
| Grenade Apply Bleed | `veteran_grenade_apply_bleed` | Frag applies 6 stacks of bleed |
| Replenish Grenades | `veteran_replenish_grenades` | Regenerate 1 frag or smoke every 60s, 1 krak every 90s (`talent_settings_veteran.lua:141-147`) |
| Increased Explosion Radius | `veteran_increased_explosion_radius` | +22.5% explosion radius (defined, not in `veteran_tree.lua`) |
| Extra Throw Chance | `veteran_extra_grenade_throw_chance` | 20% chance to throw an extra grenade; in the tree only as part of Extra Grenade |

**Bot usage notes:**
- Throw into dense hordes for maximum value
- Also worth committing into clustered elite/special pressure at safe range; the main value is the blast's control and team breathing room, with bleed acting as upside rather than the defining use case
- Good for creating space when team is being overwhelmed
- With `veteran_grenade_apply_bleed`, also worth throwing into dense elite packs at range
- 3 charges means bot can be moderately generous with usage

### Smoke Grenade

| Field | Value |
|---|---|
| Internal name | `veteran_smoke_grenade` |
| Slot | `slot_grenade_ability` |
| Inventory item | `content/items/weapons/player/grenade_smoke` |
| Max charges | 3 (`veteran_1.grenade.max_charges`) |

**What it does:**
- Creates smoke cloud that blocks line of sight
- Enemies in smoke cannot target players accurately
- Cloud lasts 15s, 4.5m inner / 5.5m outer radius, `block_line_of_sight = true` (`player_projectile_templates.lua:736-757`)

**Key talents:** Same grenade-modifying talents apply. Improved Grenades gives +100% smoke duration.

**Bot usage notes:**
- Throw to block line of sight from ranged enemies (gunners, shooters, snipers)
- Use to cover revives of downed allies
- Most complex to use correctly -- poorly placed smoke is useless or harmful
- Bot AI should target ranged enemy clusters, not melee enemies
- BetterBots throws it from `_grenade_smoke` (`scripts/mods/BetterBots/heuristics_grenade.lua:688-704`): ally aid or ranged pressure on low toughness, with a 6-10s reuse block. It holds against a pure melee crowd, since smoke only blocks the line of sight enemies need to detect a target

### Krak Grenade

| Field | Value |
|---|---|
| Internal name | `veteran_krak_grenade` |
| Slot | `slot_grenade_ability` |
| Inventory item | `content/items/weapons/player/grenade_krak` |
| Max charges | 3 (`veteran_3.grenade.max_charges`) |

**What it does:**
- Anti-armor grenade, focused single-target damage
- Extremely effective against Crushers, Bulwarks, Maulers, and monsters
- Damage profile: `close_krak_grenade`

**Key talents:** Improved Grenades gives +75% krak damage (`krak_damage = 0.75`, `veteran_buff_templates.lua:1294-1303`).
`veteran_3.mixed_2.krak_damage = 0.5` still exists in `talent_settings_veteran.lua:231-233`, but no talent or buff reads it.

**Bot usage notes:**
- Throw at high-armor targets: Crushers, Bulwarks, Maulers, Plague Ogryns
- Best single-target grenade -- save for dangerous elites
- Can delete groups of armored enemies if clustered
- Bot should prioritize monsters and Ogryn-type enemies

---

## Aura

Veterans have a coherency-based aura system. Only one aura can be active (all share the
`veteran_aura` identifier with different priorities).

### Survivalist (Default; internal: `veteran_aura_gain_ammo_on_elite_kill`; formerly: Scavenger)

| Field | Value |
|---|---|
| Internal name | `veteran_aura_gain_ammo_on_elite_kill` |
| Buff template | `veteran_aura_gain_ammo_on_elite_kill` |
| Priority | 1 |

**What it does:**
- Elite or special kills by you replenish 0.25% ammo to you and allies in coherency (`talent_settings_veteran.lua:106`). The proc returns early unless the aura owner is the killer (`veteran_buff_templates.lua:1485-1538`), so ally kills do not count.
- 5s cooldown between procs

### Survivalist (Improved)

| Field | Value |
|---|---|
| Internal name | `veteran_aura_gain_ammo_on_elite_kill_improved` |
| Buff template | `veteran_aura_gain_ammo_on_elite_kill_improved` |
| Priority | 2 (replaces base) |

**What it does:**
- Same as base but increases to 0.5% ammo replenishment (`talent_settings_veteran.lua:107`)

### Fire Team (internal: `veteran_increased_damage_coherency`; formerly: Close Order Drill)

Note: Close Order Drill is a separate passive talent, not this aura.

| Field | Value |
|---|---|
| Internal name | `veteran_increased_damage_coherency` |
| Buff template | `veteran_damage_coherency` |
| Priority | 2 |

**What it does:**
- Allies in coherency gain +7.5% damage (`veteran_buff_templates.lua:827-844`)

### Close and Kill (internal: `veteran_movement_speed_coherency`; formerly: Double Time)

| Field | Value |
|---|---|
| Internal name | `veteran_movement_speed_coherency` |
| Buff template | `veteran_movement_speed_coherency` |
| Priority | 2 |

**What it does:**
- Allies in coherency gain +7.5% movement speed (`veteran_buff_templates.lua:875-892`)

---

## Keystones

The Veteran has three keystone talent paths. Each fundamentally changes playstyle.

### 1. Marksman's Focus (internal: `veteran_snipers_focus`)

| Field | Value |
|---|---|
| Internal name | `veteran_snipers_focus` |
| Buff template | `veteran_snipers_focus` |

**What it does:**
- Gain stacks (up to 10, or 15 with talent) that grant +7.5% ranged finesse (`ranged_finesse_modifier_bonus`) and +1% reload speed per stack (`veteran_buff_templates.lua:2784-2862`)
- 3 stacks per ranged weakspot kill; a weakspot hit that does not kill only refreshes the duration (`veteran_buff_templates.lua:2736-2779`)
- Stacks last 5s without refresh (`veteran_snipers_focus.duration`)
- Rewards precision shooting at range

**Modifier talents:**
| Talent | Internal ID | Effect |
|---|---|---|
| Rending Bonus | `veteran_snipers_focus_rending_bonus` | At 10 stacks, gain rending multiplier |
| Toughness Bonus | `veteran_snipers_focus_toughness_bonus` | +4% toughness replenish per stack, +10% stamina |
| Stacks on Still | `veteran_snipers_focus_stacks_on_still` | Gain 1 stack per 0.75s while standing still (defined, not in `veteran_tree.lua`) |
| Increased Stacks | `veteran_snipers_focus_increased_stacks` | Max stacks increased from 10 to 15 |

**Bot usage notes:**
- Bot must prioritize headshots / weakspot hits to maintain stacks
- Weakspot kills are the only stack source in the 1.14.2 tree
- Rewards staying at range and aiming carefully

### 2. Weapons Specialist

| Field | Value |
|---|---|
| Internal name | `veteran_weapon_switch_passive` |
| Buff template | `veteran_weapon_switch_passive_buff` |

**What it does:**
- Switching weapons grants stacking buffs:
  - Ranged: melee kills add up to 10 stacks; on wielding the ranged weapon each stack gives +2% attack speed and +2% reload speed for 10s, plus +33% crit until the first shot
  - Melee: one ranged kill adds 1 stack; on wielding melee it gives +15% attack speed and dodge for 10s
- Stacks are spent on the swap (`veteran_buff_templates.lua:2893-3191`)
- Encourages frequent weapon swapping

**Modifier talents:**
| Talent | Internal ID | Effect |
|---|---|---|
| Replenish Stamina | `veteran_weapon_switch_replenish_stamina` | Weapon switch replenishes 20% stamina, grants stamina cost reduction |
| Replenish Ammo | `veteran_weapon_switch_replenish_ammo` | Wielding the ranged weapon moves 33% x (stacks / 10) of the missing clip from reserve into the clip |
| Reload Speed | `veteran_weapon_switch_reload_speed` | Bonus reload speed after switching (defined, not in `veteran_tree.lua`) |
| Stamina Reduction | `veteran_weapon_switch_stamina_reduction` | Stamina cost reduction after switching to melee (defined, not in `veteran_tree.lua`) |
| Replenish Toughness | `veteran_weapon_switch_replenish_toughness` | Weapon switch replenishes 20% toughness (3s cooldown) |

**Bot usage notes:**
- Bot needs to switch weapons frequently to maintain stacks
- More complex to implement -- requires deliberate swap cadence
- Works well with builds that alternate melee/ranged frequently

### 3. Focus Target!

| Field | Value |
|---|---|
| Internal name | `veteran_improved_tag` |
| Buff template | `veteran_improved_tag` |

**What it does:**
- Tagging an enemy applies a debuff: +5% damage taken per stack, up to 4 stacks (6 with talent)
- Stack applied every 1.5s while target remains tagged; the tag lasts 25s, and only `enemy_over_here_veteran` tags placed by the Veteran count (`veteran_buff_templates.lua:3193-3485`)
- Whole team benefits from the damage increase on tagged target

**Modifier talents:**
| Talent | Internal ID | Effect |
|---|---|---|
| Dead Bonus | `veteran_improved_tag_dead_bonus` | Tagged enemies dying grants 5% toughness and 5% stamina |
| Coherency Bonus | `veteran_improved_tag_dead_coherency_bonus` | Tagged enemy deaths grant damage buff to coherency allies |
| More Damage | `veteran_improved_tag_more_damage` | Max stacks on tagged target 4 -> 6 |

**Bot usage notes:**
- Bot should tag elites and specials immediately on spotting them
- Team-wide damage amplifier -- especially strong in coordinated play
- Simple to implement: just tag priority targets

---

## Talent Tree Summary

### Passive / Utility Nodes

| Talent | Internal ID | Effect |
|---|---|---|
| Suppression Immunity | `veteran_supression_immunity` | Cannot be suppressed |
| Increased Weakspot Damage | `veteran_increased_weakspot_damage` | +30% weakspot damage |
| Cover Peeking | `veteran_cover_peeking` | Can peek from cover |
| Increased Ammo Reserve | `veteran_ammo_increase` | +25% ammo reserve (`veteran_buff_templates.lua:1056`); `veteran_2.passive_2.ammo_reserve_capacity = 0.4` is unused |
| Clip Size | `veteran_clip_size` | +25% clip size |
| Reduced Swap Time | `veteran_reduce_swap_time` | +50% wield speed (`veteran_buff_templates.lua:946`) |
| Reduced Sprint Cost | `veteran_reduce_sprinting_cost` | Reduced stamina cost for sprinting (defined, not in `veteran_tree.lua`) |

### Offensive Nodes

| Talent | Internal ID | Effect |
|---|---|---|
| Increased Damage at Range | `veteran_increased_damage_based_on_range` | +10-25% ranged damage scaling with distance |
| Increased Suppression | `veteran_increase_suppression` | Bonus suppression dealt |
| Increased Elite Damage | `veteran_increase_damage_vs_elites` | Bonus damage vs elites |
| Increased Crit Chance | `veteran_increase_crit_chance` | Bonus crit chance (defined, not in `veteran_tree.lua`) |
| Damage After Sprinting | `veteran_increase_damage_after_sprinting` | Sprinting grants damage stacks |
| Big Game Hunter | `veteran_big_game_hunter` | +20% damage vs Ogryn/Monsters (`veteran_buff_templates.lua:812-818`) |
| ADS Drain Stamina | `veteran_ads_drain_stamina` | ADS drains 0.33 stamina/s but grants +25% crit and sway reduction (`talent_settings_veteran.lua:173-180`) |
| Crits Apply Rending | `veteran_crits_apply_rending` | Critical hits apply rending debuff |
| Consecutive Hits Rending | `veteran_continous_hits_apply_rending` | Consecutive hits apply stacking rending |
| Kills Grant Other Slot Damage | `veteran_kill_grants_damage_to_other_slot` | Melee kills buff ranged and vice versa |
| Grenade Bleed | `veteran_grenade_apply_bleed` | Frag grenades apply 6 stacks of bleed |
| Reload Speed on Elite Kill | `veteran_reload_speed_on_elite_kill` | +30% reload speed after elite kill |
| Hits Cause Bleed | `veteran_hits_cause_bleed` | Attacks apply bleed stacks |
| Bonus Crit on Low Ammo | `veteran_bonus_crit_chance_on_ammo` | Bonus crit when ammo below threshold |
| Las Weapon Crit No Ammo | `veteran_no_ammo_consumption_on_lasweapon_crit` | Las weapon crits cost no ammo |
| Flanking Damage | `veteran_increased_damage_when_flanking` | Bonus damage when flanking |
| Ranged Power Out of Melee | `veteran_ranged_power_out_of_melee` | Ranged damage bonus when no enemies in melee range (8s cooldown) |
| Melee Crit + Finesse | `veteran_increased_melee_crit_chance_and_melee_finesse` | Increased melee crit chance and finesse |
| Ally Kills Damage Buff | `veteran_ally_kills_increase_damage` | 2.5% chance ally kills grant +20% damage/impact/suppression for 8s |

### Defensive Nodes

| Talent | Internal ID | Effect |
|---|---|---|
| Toughness on Elite Kill | `veteran_elite_kills_replenish_toughness` | 10% instant + 20% over 10s toughness on elite kill |
| All Kills Toughness | `veteran_all_kills_replenish_toughness` | Bonus toughness on any kill |
| Weakspot Kill Toughness | `veteran_replenish_toughness_on_weakspot_kill` | 15% toughness + stacking TDR on ranged weakspot kills |
| Toughness Regen Out of Melee | `veteran_replenish_toughness_outside_melee` | 5% toughness every 5s when not in melee |
| TDR per Ally in Coherency | `veteran_reduced_toughness_damage_in_coherency` | Up to 33% TDR based on allies nearby |
| TDR on High Toughness | `veteran_tdr_on_high_toughness` | 50% TDR while above 75% toughness (`veteran_buff_templates.lua:2660-2683`) |
| Block Break / Toughness Break | `veteran_block_break_gives_tdr` | Block break gives TDR, toughness break gives block cost reduction (defined, not in `veteran_tree.lua`) |
| Reduced Threat When Still | `veteran_reduced_threat_when_still` | -90% threat generation while stationary (defined, not in `veteran_tree.lua`) |
| Dodging Grants Stamina | `veteran_dodging_grants_stamina` | Dodging ranged attacks grants +30% stamina and +5% movement speed (`talent_settings_veteran.lua:151-154`) |
| Dodging Grants Crit | `veteran_dodging_grants_crit` | Dodging attacks grants stacking crit chance |
| Movement Speed on Toughness Broken | `veteran_movement_speed_on_toughness_broken` | Movement speed buff when toughness breaks (defined, not in `veteran_tree.lua`) |

### Support / Cooperative Nodes

| Talent | Internal ID | Effect |
|---|---|---|
| Elite Kill CDR | `veteran_elite_kills_reduce_cooldown` | Special kills restore 1 ability resource per second for 3s (see Voice of Command) |
| Better Deployables | `veteran_better_deployables` | Ammo crates replenish grenades, healing crates heal corruption |
| Movement Speed Towards Downed | `veteran_movement_speed_towards_downed` | +20% move speed toward disabled allies, revived allies get DR |
| Share Toughness Gain | `veteran_allies_in_coherency_share_toughness_gain` | Allies in coherency get 20% of your toughness gains |
| Coherency Radius Increase | `veteran_coherency_aura_size_increase` | Increased coherency aura radius (defined, not in `veteran_tree.lua`) |
| Replenish Ally Toughness on Kill | `veteran_replenish_toughness_and_boost_allies` | Ranged kills near allies restore their toughness + damage buff |
| Elite Kills Restore Grenade | `veteran_aura_elite_kills_restore_grenade` | 5% chance elite kills restore grenade to coherency |

---

## Practical Usage (from community guides)

### When to Use Combat Ability

**Volley Fire / Executioner's Stance:**
- Activate when you spot a cluster of elites/specials at range
- Use to burst down high-priority targets (Ragers, Gunners, Snipers)
- Pair with a high-DPS semi-auto weapon (Infantry Lasgun MkIX is popular)
- Killing outlined enemies refreshes the stance to full duration (6s, 9s with The Bigger They Are...) -- chain kills to extend
- 30s recharge allows aggressive usage

**Infiltrate (Stealth):**
- Use as an escape when surrounded or about to go down
- Use to reposition when pinned by ranged enemies
- Use to safely revive downed teammates
- Use to do hacking objectives uninterrupted
- Do NOT attack during stealth unless you have `can_attack_during_invisibility`
- After leaving stealth, enemies near you get suppressed -- follow up with attacks
- 40s recharge, the same as Voice of Command -- reserve for emergencies or high-value plays

**Voice of Command (Shout):**
- Use when surrounded by melee enemies for instant breathing room (2.5s heavy stagger)
- Use when toughness is critically low (instant full recovery)
- Use to revive downed allies within 9m (if revive talent is taken)
- 40s recharge (60s with revive talent) -- use aggressively
- The stagger does NOT affect already-staggered enemies
- With Duty and Honour, gives allies in coherency +75 toughness for 10s -- use when team is grouped

### When to Use Grenades

**Shredder Frag Grenade:**
- Throw into dense hordes for maximum AoE damage and stagger
- With bleed talent, useful for softening elite packs
- 3 charges -- use moderately

**Krak Grenade:**
- Save for Crushers, Bulwarks, Maulers, and Plague Ogryns
- Can delete groups of armored enemies if they are clustered
- Highest single-target damage of all veteran grenades

**Smoke Grenade:**
- Throw between your team and ranged enemies (gunners/snipers)
- Use to cover revives of downed allies
- NEVER throw on your own melee position -- blocks your own vision
- Most difficult to use correctly; poorly placed smoke is harmful

### Positioning and Priority Tips

- Veterans are most effective at medium-to-long range
- Prioritize killing specials (Trappers, Mutants, Hounds) first, then elites
- Stay behind melee classes (Ogryn, Zealot) when possible
- Maintain coherency range for aura benefits
- For Marksman's Focus builds: find a vantage point and aim for headshots
- For Weapon Specialist builds: alternate melee/ranged regularly
- For Focus Target! builds: tag priority targets immediately and let the team focus them

---

## Implementation Notes for BotAbilities Mod

### Activation Pattern
Vanilla metadata points to `stance_pressed`, but template action inputs are
`combat_ability_pressed`/`combat_ability_released`. BetterBots resolves mod-owned metadata overrides
(`scripts/mods/BetterBots/meta_data.lua:81-106`) so bot validity checks and queueing use the actual
press/release path, without patching the engine template.

### Grenade Challenge
Veteran grenades are item-based (`inventory_item_name` based, no `ability_template`).
The `template_name` remains `"none"`, making them unreachable via the standard BT
`use_ability` node. BetterBots handles them in its own grenade state machine
(`scripts/mods/BetterBots/grenade_fallback.lua`), which wields the grenade slot, aims and throws,
with per-grenade heuristics in `scripts/mods/BetterBots/heuristics_grenade.lua:851-859`.

### Class Tag Detection
The `ability_template_tweak_data.class_tag` field determines which variant is active:
- `"base"` or `"ranger"` = Volley Fire / Executioner's Stance
- `"shock_trooper"` = Infiltrate
- `"squad_leader"` = Voice of Command

The bot should check this tag to determine appropriate usage heuristics.

### Key Differences Between Variants for Bot Logic
| Aspect | Exec. Stance | Infiltrate | Voice of Command |
|---|---|---|---|
| Requires ranged weapon | Yes | No | No |
| Stagger enemies | No | On exit | On activation |
| Recovers toughness | Via buff over time | Full on activation | Full on activation |
| Team support | Outlines (visual only) | None | Stagger + buffs + revive |
| Defensive use | Low | High | High |
| Offensive use | High | Medium | Low |
| Recharge (cost / regen) | 30s | 40s | 40s |

### Source References
- Ability templates: `scripts/settings/ability/ability_templates/veteran_combat_ability.lua`
- Stealth template: `scripts/settings/ability/ability_templates/veteran_stealth_combat_ability.lua`
- Player abilities: `scripts/settings/ability/player_abilities/abilities/veteran_abilities.lua`
- Talent definitions: `scripts/settings/ability/archetype_talents/talents/veteran_talents.lua`
- Talent settings (values): `scripts/settings/talent/talent_settings_veteran.lua`
- Buff templates: `scripts/settings/buff/archetype_buff_templates/veteran_buff_templates.lua`
- Action logic: `scripts/extension_systems/ability/actions/action_veteran_combat_ability.lua`
- Shout targets: `scripts/settings/ability/shout_target_templates.lua`
- Archetype: `scripts/settings/archetype/archetypes/veteran_archetype.lua`

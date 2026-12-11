# Arbites (Internal Codename: `adamant`)

> Last updated: 2026-12-11
>
> Reference document for mod development. All internal names, values, and mechanics
> checked against decompiled source 1.14.2 (`Darktide-Source-Code` `7c1725139`). Community usage notes from web guides.
>
> 1.14.0 replaced ability cooldowns with a resource model: each ability has `resource_cost_per_charge`
> and `resource_regen_per_second` (`settings/ability/player_abilities/abilities/adamant_abilities.lua`).
> Every Arbites ability regenerates 1 resource per second, so the recharge time equals the cost.
> Cooldown reduction effects now call `restore_ability_resource` with a flat resource amount.
> 1.14.0 also dropped the `ability_type` field from abilities; the slot comes from the talent tree node's `target_slot`.

## Overview

The Arbites (Arbitrator) is a DLC class (`requires_dlc = "adamant"`) added post-launch.
Breed: `human`. Companion breed: `companion_dog` (Cyber-Mastiff).

**Base stats:**
- Health: 200
- Toughness: 80 (regen delay 3s)
- Base crit chance: 7.5%

**Base talents (always active):**
- `adamant_area_buff_drone` (Nuncio-Aquila drone)
- `adamant_command_dog_with_tag` (Mastiff target command; renamed from `adamant_command_tog_with_tag`)
- `adamant_companion_aura` (companion coherency aura)
- `adamant_companion_damage_per_level` (mastiff scales with level)
- `adamant_grenade` (Arbites Grenades)

The Arbites is a frontline enforcer with a unique Cyber-Mastiff companion. Community guides name
three tree paths: **Investigator** (target marking / execution), **Exterminator** (companion +
kill synergy), **Subjugator** (stagger / control / tanking) (unverified; the layout file has no path names).

---

## Combat Ability (F Key)

The Arbites has **three** mutually-exclusive combat ability choices in the talent tree
(`exclusive_group = "ability_1"`): **Nuncio-Aquila** (`adamant_area_buff_drone_improved`; formerly: Nuncio-Aquila Improved),
**Break the Line** (`adamant_charge`), and **Castigator's Stance** (`adamant_stance`).

The base Nuncio-Aquila (`adamant_area_buff_drone`) is always active as a base talent. Taking the
upgraded node (`adamant_area_buff_drone_improved`) enhances it; taking Charge or Stance provides an alternative combat ability.

> **Note:** `adamant_shout` and `adamant_shout_improved` exist in ability/talent data but do NOT
> appear in the talent tree layout (`adamant_tree.lua`). They may be cut content or reserved for
> future use. Documented below for completeness.

### 1. Shout (Base) -- `adamant_shout`

| Field | Value |
|-------|-------|
| Template | `adamant_shout` (ability), `adamant_shout` (shout target) |
| Slot | none (no tree node) |
| Input actions | `shout_pressed` (`wielded_input_pressed`, which resolves to `combat_ability_pressed`) -> hold -> `shout_released` (`wielded_input_hold` = false) |
| Activation pattern | Hold-and-release shout (like Ogryn taunt). Can cancel with `block_cancel` (RMB while holding). |
| Action kind | `adamant_shout` (cone AoE) |
| Resource | cost **60**, regen 1/s (60s recharge), 1 charge (`adamant_abilities.lua:11,18`) |
| Range | 6m (near), 12m (far/cone forward) |
| Shape | Cone (`shout_dot = 0.75`) |
| Effects | Cone stagger (shout target `adamant_shout`: light stagger 2.5s, power 1000) and applies `adamant_whistle_electrocution` (`settings/ability/shout_target_templates.lua:8-19`). Refills own toughness to 100% (`toughness_replenish_percent = 1`). |
| Animation | `ability_shout`, 0.75s total |
| `ability_meta_data` | **None** -- no pre-defined bot activation metadata |

**Bot usage notes:** Shout-pattern ability with hold/release. Needs injected metadata with both `shout_pressed`/`shout_released` inputs. Good for emergency CC + toughness recovery. Bot should use when surrounded or toughness is low.

### 2. Shout Improved -- `adamant_shout_improved`

| Field | Value |
|-------|-------|
| Template | `adamant_shout` (same ability template), `adamant_shout_improved` (shout target) |
| Slot | none (no tree node) |
| Input actions | Same as base shout |
| Resource | cost **60**, regen 1/s (60s recharge), 1 charge (`adamant_abilities.lua:27,34`) |
| Range | 6m (near), **16m** (far/cone forward -- larger range) |
| Additional effects | Same stagger + toughness refill for self. **Also restores 30% toughness to allies** in range. Does NOT apply electrocution (unlike base shout). |

**Bot usage notes:** Strictly better for team support. Same activation pattern. Bot should prioritize using this when allies are nearby and low on toughness.

### 3. Charge -- `adamant_charge`

| Field | Value |
|-------|-------|
| Template | `adamant_charge` (ability), `adamant_charge` (lunge) |
| Slot | `slot_combat_ability` (`adamant_tree.lua:299`) |
| Input actions | `aim_pressed` (`wielded_input_pressed` = `combat_ability_pressed`) -> hold to aim direction -> `aim_released` (`wielded_input_hold` = false) |
| Activation pattern | Directional dash aim, then lunge on release. Can cancel with `block_cancel`. |
| Action kind | `directional_dash_aim` -> `character_state_change` (lunging) |
| Resource | cost **20**, regen 1/s (20s recharge), 1 charge (`adamant_abilities.lua:43,49`) |
| Distance | 3.75m base (7.5m with `adamant_charge_longer_distance` talent) |
| Speed | Ramps 8 -> 13 m/s over 0.2s |
| Effects | Disables minion collision during charge. Deals `adamant_charge_impact` damage in 1m radius. Stops on elites/specials/monsters/captains. On finish: directional shout with heavy stagger (2.5s). Post-charge buff: +25% damage, +50% impact for **6s**. During lunge: counts as blocking (melee + ranged) + dodge vs chaos hound pounce + dodge vs netgunner. |
| Lunge template | `adamant_charge` -- `slot_to_wield = "slot_primary"`, `disable_weapon_actions = true` |
| `ability_meta_data` | **None** -- needs injected metadata |

**Key modifying talents:**
- `adamant_charge_cooldown_reduction`: Each charge-impact hit restores 0.5 resource (1 per elite/special/monster hit), max 5 per charge (`adamant_buff_templates.lua:127-165`)
- `adamant_charge_toughness`: 20% toughness per elite hit during charge (max 100%), 15% stamina per elite (max 75%)
- `adamant_charge_longer_distance`: Increases distance to 7.5m total

**Bot usage notes:** Short-cooldown gap-closer. Two-step aim+release pattern like zealot dash. Bot should use to close distance to priority targets or escape danger. The blocking-during-charge makes it good for traversing dangerous ground.

### 4. Stance (Castigator's Stance) -- `adamant_stance`

| Field | Value |
|-------|-------|
| Template | `adamant_stance` |
| Slot | `slot_combat_ability` (`adamant_tree.lua:358`) |
| Input actions | `stance_pressed` (`wielded_input_pressed` = `combat_ability_pressed`) -- single press, instant activation |
| Activation pattern | **Single press** -- Tier 1, simplest pattern |
| Action kind | `stance_change` |
| Resource | cost **50**, regen 1/s (50s recharge), 1 charge (`adamant_abilities.lua:58,61`) |
| Duration | **10s** (+ 2s linger for damage reduction) |
| Effects | **Refills toughness to 100%** on activation. +15% movement speed, removes ADS/weapon action movement penalty, +20% strength (`power_level_modifier = 0.2`), **-70% damage taken** (`damage_taken_multiplier = 0.3`), disables sprint (`no_sprint` keyword). On expiry: 2s lingering DR at the same 70% reduction. |
| `ability_meta_data` | **Yes** -- has `activation.action_input = "stance_pressed"`. Bots can use this natively. |
| Buff applied | `adamant_hunt_stance` (proc buff, duration-based; procs `on_kill` since 1.14) |

**Key modifying talents:**
- `adamant_stance_dog_bloodlust`: During stance, companion gets +75% damage
- `adamant_stance_damage`: tooltip node showing the stance's +20% damage; it carries no buff or special rule of its own (the +20% is in the base `adamant_hunt_stance` buff) and is not in the 1.14.2 tree
- `adamant_stance_elite_kills_stack_damage`: Elite/special kills during stance grant +7.5% damage stacks (max 6, 12s duration)
- `adamant_stance_ranged_kills_transfer_ammo`: Ranged kills during stance move ceil(10% of max clip) from reserve to clip (1.5s ICD; special rule `adamant_stance_ammo_from_reserve`)

**Bot usage notes:** This is the easiest ability for bots -- single-press activation with pre-existing `ability_meta_data`. Massive 70% DR plus full toughness refill makes it ideal as a defensive panic button. Bot should activate when taking heavy damage or before engaging a dangerous pack. The `no_sprint` keyword means bot will walk during stance -- factor this into movement logic. Note: internal identifiers still use `adamant_stance`/`adamant_hunt_stance`.

---

## Blitz / Grenade Ability

The Arbites has **three** mutually-exclusive blitz choices in the talent tree
(`exclusive_group = "blitz_1"`): **Remote Detonation** (`adamant_whistle`), **Arbites Grenade**
(improved variant, `adamant_grenade_improved`), and **Voltaic Shock Mine** (`adamant_shock_mine`).

The base Arbites Grenade (`adamant_grenade`) is always active as a base talent. Remote Detonation is
`incompatible_talent = "adamant_disable_companion"` (cannot be used with Lone Wolf).

### 1. Arbites Grenade (internal: `adamant_grenade`; formerly: Frag Grenade)

| Field | Value |
|-------|-------|
| Slot | `slot_grenade_ability` (base talent, `adamant_archetype.lua:60-78`) |
| Inventory item | `content/items/weapons/player/grenade_adamant` |
| Max charges | **3** (`only_uses_charges`, no regen; refilled by grenade pickups) |
| No ability_template | Item-based (thrown grenade). No `ability_template` field. |

**Bot usage notes:** Standard thrown grenade, same pattern as other classes. Item-based, no ability template -- must be used through inventory/grenade system. Tier 3 complexity for bot integration. Note: displayed as "Arbites Grenade" in-game despite internal `adamant_grenade` ID.

### 2. Arbites Grenade — Improved Variant (internal: `adamant_grenade_improved`; formerly: Frag Grenade Improved)

| Field | Value |
|-------|-------|
| Same as base but | **4 charges** instead of 3 |

Modifying talents:
- `adamant_grenade_increased_radius`: +50% explosion radius (not in the 1.14.2 tree)
- `adamant_grenade_increased_damage`: +50% frag damage (not in the 1.14.2 tree)

### 3. Remote Detonation (internal: `adamant_whistle`; formerly: Whistle)

| Field | Value |
|-------|-------|
| Template | `adamant_whistle` |
| Slot | `slot_grenade_ability` (`adamant_tree.lua:193`) |
| Input actions | `aim_pressed` (`grenade_ability_pressed`) -> hold to aim -> `aim_released` (`grenade_ability_hold` = false); still raw grenade inputs in 1.14.2 |
| Activation pattern | Hold-aim-release targeting. |
| Action kind | `shout_aim` -> `order_companion` |
| Resource | cost **50** per charge, regen 1/s (50s per charge) (`adamant_abilities.lua:107,114`) |
| Max charges | **2** |
| Smart targeting | `SmartTargetingTemplates.default_melee` |
| Effects | Commands the Cyber-Mastiff. At 0.3s, a shout at the mastiff's position (radius 5m, shout target `adamant_shout`: light stagger 2.5s, power 1000, applies `adamant_whistle_electrocution`) plus explosion `adamant_whistle_explosion` (radius 4m, close radius 2m, power 500) (`extension_systems/ability/actions/action_order_companion.lua:48-76`, `settings/damage/explosion_templates/player_grenade_explosion_templates.lua:420-431`). Needs a companion unit. Disables grenade pickups (`disable_grenade_pickups` special rule). |
| Charge replenishment | Charges regenerate through the resource model; the `adamant_whistle_replenishment` buff tracks the timer for the HUD (`adamant_buff_templates.lua:249-343`) |

**Bot usage notes:** This replaces grenades entirely. Uses `grenade_ability_pressed/hold` input -- different from combat ability. The `order_companion` action kind is unique to Arbites. Bot should use it when the mastiff is already in a high-value cluster: 5+ enemies, 3+ elites/specials, or any monster inside the 5m effect radius. A lone elite or special is not enough. Requires companion to be alive. Incompatible with Lone Wolf talent.

### 4. Voltaic Shock Mine (internal: `adamant_shock_mine`; formerly: Shock Mine)

| Field | Value |
|-------|-------|
| Slot | `slot_grenade_ability` (`adamant_tree.lua:387`) |
| Inventory item | `content/items/weapons/player/mine_shock` |
| Max charges | **2** (`only_uses_charges`, no regen) |
| Duration | 15s (mine persists) |
| Range | 3m trigger radius |

**Bot usage notes:** Deployable mine, item-based. Difficult for bot to use effectively -- requires positional awareness of choke points.

---

## Nuncio-Aquila (Area Buff Drone) -- `adamant_area_buff_drone`

The Nuncio-Aquila is a **base talent** (always active) AND a selectable **combat ability** in the
talent tree (`exclusive_group = "ability_1"`). The base version is always present; the tree offers
`adamant_area_buff_drone_improved` as one of three combat ability choices.

| Field | Value |
|-------|-------|
| Slot | `slot_combat_ability` (base talent, `adamant_archetype.lua:60-78`) |
| Inventory item | `content/items/weapons/player/drone_area_buff` |
| Resource | cost **60**, regen 1/s (60s recharge) (`adamant_abilities.lua:76,78`) |
| Max charges | 1 |
| Duration | **20s** |
| Range | 7.5m |
| Base effects | +15% damage taken by enemies in zone, +5% toughness regen/sec for allies |
| `can_be_previously_wielded_to` | false |
| `can_be_wielded_when_depleted` | false |

**Key modifying talents:**
- `adamant_area_buff_drone_improved` (in-game: Nuncio-Aquila; formerly: Nuncio-Aquila Improved): Adds suppression immunity, slowdown immunity, stun immunity, +30% suppression dealt, +30% impact, -25% recoil, toughness regen increased to 7.5%/sec (`adamant_buff_templates.lua:426-450`)
- `adamant_drone_buff_talent`: Allies in zone get -30% TDR, +30% revive speed, +10% attack speed
- `adamant_drone_debuff_talent`: Enemies in zone get -25% melee attack speed, -25% melee damage

**Bot usage notes:** Deployable zone, item-based (no `ability_template`). A quick tap deploy (`action_instant_release_drone`, `follow_owner = true`) makes the drone follow its owner since 1.13; an aimed placement stays where it lands (`settings/equipment/weapon_templates/combat_abilities/adamant_area_buff_drone.lua:15`). Bot should deploy it at the team's hold position during horde defense or near objectives. Long recharge makes timing important. Tier 3 for bot integration (item-based, no ability template).

---

## Aura (Coherency)

The Arbites has a unique coherency mechanic: the Cyber-Mastiff can count toward coherency.

### Base Aura -- `adamant_companion_aura`

The default aura. Makes the companion count toward coherency via `adamant_dog_counts_towards_coherency` special rule. Its buff is `adamant_companion_aura_base`, without the TDR of Part of the Squad.

### Aura Choices (talent row):

| Talent | Buff | Effect |
|--------|------|--------|
| `adamant_wield_speed_aura` | none | +10% wield speed in coherency (talent setting: `coherency.adamant_wield_speed_aura.wield_speed = 0.1`). No buff template of that name exists, and the talent is not in the 1.14.2 tree. |
| `adamant_reload_speed_aura` (**Ruthless Efficiency**) | `adamant_reload_speed_aura` | +12.5% reload speed in coherency |
| `adamant_damage_vs_staggered_aura` (**Breaking Dissent**) | `adamant_damage_vs_staggered_aura` | +10% damage vs staggered in coherency |
| `adamant_companion_coherency` (**Part of the Squad**) | `adamant_companion_aura` | Companion counts for coherency + allies get -7.5% TDR in coherency. Incompatible with Lone Wolf. |

Note: `adamant_reload_speed_aura` and `adamant_damage_vs_staggered_aura` replace the companion coherency with an `adamant_no_companion_coherency` buff (no-op), so the companion no longer counts for coherency. The 1.14.2 aura group (`aura_1`) is Part of the Squad, Ruthless Efficiency and Breaking Dissent.

---

## Keystones

> **Note:** **Lone Wolf** (`adamant_disable_companion`) is a node of type `keystone` with no
> exclusive group (`adamant_tree.lua:860-885`), so it stacks with one of the three main keystones
> (`keystone_1`: Execution Order, Terminus Warrant, Forceful). The companion keystones
> **Go Get 'Em!** (`adamant_companion_focus_ranged`) and **Unleashed Brutality**
> (`adamant_companion_focus_elite`) form group `dog_1` and are incompatible with Lone Wolf.

### 0. Lone Wolf (Keystone) -- `adamant_disable_companion`

A keystone talent that **disables the companion entirely** in exchange for:
- +20% damage
- +15% TDR
- +10% attack speed
- +1 grenade charge
- Blitz recharges over time (45s grenade / 90s mine; the 60s whistle value is unused because Remote Detonation is incompatible with Lone Wolf) (`adamant_buff_templates.lua:2145-2167, 2175+`)

### 1. Forceful -- `adamant_forceful`

**Core mechanic:** Own staggering hits (first target only; companion hits do not count) and blocked attacks grant stacks (max 10, 5s duration). Taking unblocked damage removes one stack. Each stack gives:
- +5% impact
- +2.5% damage reduction

At max stacks, conditional bonuses apply based on sub-talents.

**Sub-talents:**
| Talent | Effect |
|--------|--------|
| `adamant_forceful_toughness_regen_per_stack` | +0.5% toughness per second per stack |
| `adamant_forceful_stun_immune_and_block_all` | At max stacks: stun and slowdown immune; unblockable attacks can be blocked only with a perfect block (3s linger) |
| `adamant_forceful_ranged` | Per-stack conditional: +2.5% ranged attack speed, +2% reload speed (at 10 stacks: +25%/+20%). Not in the 1.14.2 tree. |
| `adamant_forceful_ability_damage` | Using the combat ability converts current stacks into strength stacks (+2.5% power each, 12s) and ends the Forceful stacks |
| `adamant_forceful_stagger_on_low_high` | Dropping to 0 stacks or reaching 10: stagger explosion (power 750). 5s ICD each |
| `adamant_forceful_offensive` | At max stacks: +10% attack speed, +50% cleave, lingering 3s after leaving max |

**Bot usage notes:** Passive keystone, no special activation needed. Stacks build naturally from the Arbites' frontline playstyle (blocking + staggering). Bot benefits automatically.

### 2. Stance Dance (internal: `adamant_stance_dance`) -- not in the 1.14.2 tree

> **Note:** `adamant_stance_dance` and its sub-talents (`_elite_kills`, `_reload_speed`, `_cleave`,
> `_weakspots`) still exist in talent data but have no node in `adamant_tree.lua`. The in-game
> weapon-swap keystone is **Terminus Warrant** (`adamant_terminus_warrant`, section 3).

**Bot usage notes:** Not selectable; ignore.

### 3. Terminus Warrant (internal: `adamant_terminus_warrant`) -- Weapon Swap Keystone

**Core mechanic:** Ranged hits build melee stacks (1 per target per shot, 3 on a weakspot); melee hits build ranged stacks. Max 20 of each (`adamant_buff_templates.lua:1585-1960`).

Swapping to melee with stacks starts a 12s buff:
- +10% melee power
- 20% TDR (toughness damage taken x0.8)

Swapping to ranged with stacks starts a 12s buff:
- +10% ranged power
- +50% suppression dealt
- +50% ranged hit mass modifier

Each buff ends when the player swaps back.

**Sub-talents** (`keystone_modifiers` in the tree):
| Talent | Effect |
|--------|--------|
| `adamant_terminus_warrant_cdr` (Obstinate) | Swapping with 20 stacks: combat ability regains 0.33 resource per second for 12s (about 4s of recharge) |
| `adamant_terminus_warrant_support` (Terminal Decree) | On swap, coherency allies gain 1% toughness per stack (max 20%) |
| `adamant_terminus_warrant_improved_combined` (Writ of Judgement) | Swapping with 20 stacks: +10% melee and ranged attack speed, +10% crit chance for 12s |

`adamant_terminus_warrant_upgrade`, `_ranged`, `_melee` and `_improved` exist in talent data but are not in the 1.14.2 tree.

**Bot usage notes:** Benefits from weapon swapping after building stacks with the other weapon. Bot would need custom swap logic to use this keystone well.

### 4. Execution Order (internal: `adamant_execution_order`) — Mark & Execute Keystone

> **Note:** "Exterminator" is a community branch name, not a keystone. The keystone is
> **Execution Order** (`adamant_execution_order`, `adamant_tree.lua:95`). The older
> `adamant_exterminator` marking talent and its sub-talents (`_toughness`, `_boss_damage`,
> `_ability_cooldown`, `_stack_during_activation`, `_stamina_ammo`) exist in talent data
> but are not in the 1.14.2 tree.

**Execution Order keystone** (`adamant_execution_order`, `adamant_buff_templates.lua:823-1098`): Each update it scans within 40m for enemies in front of the player (dot > 0.5) and in line of sight. Monsters, captains and cultist captains are marked immediately; elites and specials are marked at most one every 3s. It takes the first valid unit, not the nearest. Killing a marked target grants:
- +15% toughness (instant)
- +10% damage for 8s
- +10% attack speed for 8s
- +150% companion damage for 8s

**Execution Order sub-talents:**
| Talent | Effect |
|--------|--------|
| `adamant_execution_order_crit` | +10% crit chance, +25% crit damage for 8s |
| `adamant_execution_order_rending` | +10% rending for 8s |
| `adamant_execution_order_cdr` (Malocator) | Marked kill: combat ability regains 0.5 resource per second for 8s (+50% regen, about 4s of recharge per proc) |
| `adamant_execution_order_permastack` | Permanent stacks (max 30): +1% damage vs monsters, +1% monster DR per stack |
| `adamant_execution_order_monster_debuff` | Companion hits on monsters debuff them: they deal -25% melee damage. Not in the 1.14.2 tree. |
| `adamant_execution_order_ally_toughness` | Own marked kills restore 10% toughness to coherency allies. Not in the 1.14.2 tree. |

**Bot usage notes:** Execution Order is the strongest keystone for Cyber-Mastiff builds. The marking is automatic. Bot just needs to kill marked targets; the companion pouncing on a marked target also grants the companion buff. The +150% companion damage is additive and massive.

---

## Talent Tree Summary (Grouped by Function)

### Toughness Recovery
| Talent | Effect |
|--------|--------|
| `adamant_close_kills_restore_toughness` | Close-range kills: +5% toughness |
| `adamant_staggers_replenish_toughness` (Force of Will) | Staggering melee hit: +7.5% toughness (first target only) |
| `adamant_elite_special_kills_replenish_toughness` | Elite/special kills: +10% instant + 2.5%/s for 4s |
| `adamant_dog_kills_replenish_toughness` | Companion kills: +5%/s for 5s (25% total). Not in the 1.14.2 tree. |
| `adamant_toughness_regen_near_companion` | 5%/s toughness when within 8m of companion |
| `adamant_restore_toughness_to_allies_on_combat_ability` | Combat ability restores 20% toughness to allies. Not in the 1.14.2 tree. |

### Damage / Offense
| Talent | Effect |
|--------|--------|
| `adamant_elite_special_kills_offensive_boost` | Elite/special kills: +10% damage, +10% move speed for 4s |
| `adamant_damage_after_reloading` | After reload: +15% ranged damage for 5s |
| `adamant_multiple_hits_attack_speed` | 3+ hits: +10% melee attack speed for 3s |
| `adamant_heavy_attacks_increase_damage` | Heavy attacks: +15% damage for 5s |
| `adamant_increased_damage_vs_horde` | +20% damage vs horde enemies. Not in the 1.14.2 tree. |
| `adamant_crit_chance_on_kill` | +2% crit chance on kill, 10s, max 8 stacks |
| `adamant_crits_rend` | Crits apply +20% rending |
| `adamant_melee_attacks_on_staggered_rend` | Melee vs staggered: +15% rending |
| `adamant_cleave_after_push` | After push: +75% cleave for 5s |
| `adamant_wield_speed_on_melee_kill` | Melee kills: +5% wield speed per stack, max 5, 8s. Not in the 1.14.2 tree. |

### Defense / Survivability
| Talent | Effect |
|--------|--------|
| `adamant_staggers_reduce_damage_taken` | Stagger grants DR stacks: 3% per stack, max 5, 8s |
| `adamant_perfect_block_damage_boost` | Perfect block: +15% damage, +15% attack speed, -15% block cost, 8s |
| `adamant_damage_reduction_after_elite_kill` | Elite kill: 25% DR for 5s |
| `adamant_limit_dmg_taken_from_hits` | Cap damage per hit at 50 |
| `adamant_shield_plates` | Blocking an attack restores 15% toughness over 3s; a perfect block instead restores 10% instantly (1s ICD) |
| `adamant_hitting_multiple_gives_tdr` | 3+ enemies hit: 20% TDR for 5s |

### Equipment Passive Nodes
| Talent | Effect |
|--------|--------|
| `adamant_armor` | +25 max toughness |
| `adamant_plasteel_plates` | +25 max toughness |
| `adamant_mag_strips` | +25% wield speed (not in the 1.14.2 tree) |
| `adamant_verispex` | +25m tag range (not in the 1.14.2 tree) |
| `adamant_ammo_belt` | +25% ammo reserve |
| `adamant_rebreather` | -20% corruption, -75% toxic gas damage |
| `adamant_riot_pads` | 5 stacks of hit immunity, 5s cooldown (not in the 1.14.2 tree) |
| `adamant_gutter_forged` | +15% TDR, -10% movement speed (not in the 1.14.2 tree) |
| `adamant_no_movement_penalty` | -50% weapon movement penalty (not in the 1.14.2 tree) |

### Companion (Cyber-Mastiff)
| Talent | Effect |
|--------|--------|
| `adamant_dog_attacks_electrocute` | Dog attacks electrocute for 5s |
| `adamant_dog_pounces_bleed_nearby` | Dog pounces apply 6 bleed stacks to nearby |
| `adamant_dog_applies_brittleness` | Dog applies 6 brittleness stacks |
| `adamant_dog_damage_after_ability` (Kill Order) | +50% companion damage for 12s after combat ability |
| `adamant_companion_focus_melee` | Companion focuses melee targets, +25% damage (not in the 1.14.2 tree) |
| `adamant_companion_focus_ranged` (Go Get 'Em!) | Keystone (`dog_1`): companion focuses ranged targets, +50% damage |
| `adamant_companion_focus_elite` (Unleashed Brutality) | Keystone (`dog_1`): companion focuses elites and specials, +25% damage |

---

## Practical Usage (from Community Guides)

### When to Use Combat Ability

- **Nuncio-Aquila**: Deploy at hold positions. The damage amp zone benefits the whole team. The upgraded variant provides suppression immunity -- critical for ranged play. 60s recharge means you should save it for key holdouts.
- **Charge**: With only a 20s recharge, use aggressively. Good for closing distance to specials, repositioning, or escaping. The blocking-during-charge makes it safe. Post-charge damage buff (+25%) encourages using it offensively before a fight.
- **Castigator's Stance**: The 70% damage reduction + full toughness refill makes this a powerful defensive tool. Best used when holding a position or tanking a boss. The `no_sprint` keyword means you commit to standing your ground. Pair with companion damage talents for synergy.

### When to Use Blitz

- **Arbites Grenades**: Standard use against dense packs. 3-4 charges means you can be liberal.
- **Remote Detonation**: Best blitz for Cyber-Mastiff builds. Direct the dog to priority targets. The electric discharge provides AoE stagger. Use on specials, elites, or to interrupt dangerous enemies. Incompatible with Lone Wolf.
- **Voltaic Shock Mine**: Place at choke points or flanking routes. Niche but effective in defense missions.

### Positioning / Priority Tips

- The Arbites excels at frontline control. Shield weapons + companion create a strong defensive line.
- Execution Order is the strongest keystone for overall builds -- the +150% companion damage is additive (not multiplicative), making it by far the highest single-node damage value.
- "Lone Wolf" (disable companion) is surprisingly strong -- +20% damage, +15% TDR, +10% attack speed with self-replenishing grenades.
- Toughness recovery is the Arbites' bread and butter. "Up Close" (close kills restore toughness) and "Force of Will" (stagger replenishes toughness) are near-universal picks.
- The Arbites Shotpistol's secondary fire (shield brace) allows shooting while blocking -- unique weapon synergy for defensive play (unverified).

### Sources

- [Darktide Arbites Class Overview](https://darktide.gameslantern.com/classes/arbites)
- [Full Arbites Guide](https://darktide.gameslantern.com/user/nrgaa/guide/full-arbites-guide)
- [Best Arbites Build - PC Gamer](https://www.pcgamer.com/games/fps/warhammer-40k-darktide-arbites-build-best/)
- [Fatshark Dev Blog: Arbites Talent Tree](https://www.playdarktide.com/news/dev-blog-arbites-talent-tree)
- [Arbites Builds Database](https://darktide.gameslantern.com/builds/arbites)

---

## Key Source Files

| File | Contents |
|------|----------|
| `scripts/settings/archetype/archetypes/adamant_archetype.lua` | Archetype definition, base stats, base talents |
| `scripts/settings/ability/player_abilities/abilities/adamant_abilities.lua` | All ability definitions (resource cost and regen, charges) |
| `scripts/settings/ability/ability_templates/adamant_charge.lua` | Charge ability template (inputs, actions) |
| `scripts/settings/ability/ability_templates/adamant_shout.lua` | Shout ability template (inputs, actions) |
| `scripts/settings/ability/ability_templates/adamant_stance.lua` | Stance ability template (inputs, actions, **has ability_meta_data**) |
| `scripts/settings/ability/ability_templates/adamant_whistle.lua` | Remote Detonation / companion command template |
| `scripts/settings/talent/talent_settings_adamant.lua` | All numerical values (ability costs under the `cooldown` key, percentages, durations) |
| `scripts/settings/ability/archetype_talents/talents/adamant_talents.lua` | Full talent tree definitions |
| `scripts/settings/buff/archetype_buff_templates/adamant_buff_templates.lua` | All buff implementations |
| `scripts/settings/lunge/adamant_lunge_templates.lua` | Charge lunge physics/behavior |
| `scripts/settings/ability/shout_target_templates.lua` | Shout target configs (stagger, damage, ally effects) |
| `scripts/ui/views/talent_builder_view/layouts/adamant_tree.lua` | Talent tree layout (node positions, exclusive groups, parent/child links) |
| `scripts/extension_systems/ability/actions/action_order_companion.lua` | Remote Detonation effect (shout + explosion at the companion) |

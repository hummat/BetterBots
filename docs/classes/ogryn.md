# Ogryn (Skullbreaker) - Class Ability Reference

> Last updated: 2026-12-11
> Source: Decompiled Darktide v1.14.2 (`Darktide-Source-Code` `7c1725139`) + community guides.
> Purpose: Complete ability mapping for BetterBots mod development.

## Overview

The Ogryn is the melee frontline tank class. Base health 300, base crit chance 2.5%. Innate passive
`ogryn_base_tank_passive` grants 25% toughness damage reduction, 20% health damage reduction, and
immunity to movement-slowing effects (static_movement_reduction_multiplier = 0). Uninterruptible
while reviving allies (`ogryn_helping_hand`). Innate dodge-stagger (`ogryn_dodge_stagger`).

**Archetype base talents** (always active, `ogryn_archetype.lua:58-82`):
- `ogryn_base_tank_passive` -- Tough Skin
- `ogryn_charge` -- Indomitable (default combat ability; internal name "Bull Rush")
- `ogryn_dodge_stagger` -- stagger nearby enemies on dodge
- `ogryn_grenade_box` -- Big Box of Hurt (default blitz)
- `ogryn_helping_hand` -- uninterruptible revives
- `ogryn_melee_damage_coherency` -- aura: +7.5% melee damage in coherency
- `ogryn_coherency_radius_increase` -- +50% coherency radius (base talent since 1.14.0; it was a tree node before; `ogryn_talents.lua:1309-1325`, `talent_settings_ogryn.lua:335`)

---

## Combat Ability (F key)

The Ogryn has **three** mutually exclusive combat ability paths selected via the talent tree. All
go into `slot_combat_ability`. Since 1.14.0 the templates carry no `ability_type` field and their
inputs use the aliases `wielded_input_pressed` / `wielded_input_hold`, which the action input parser
maps to `combat_ability_pressed` / `combat_ability_hold` while that slot is active
(`action_input_parser.lua:133-141`, `player_character_constants.lua:709-725`).

**Recharge model (1.14.0+):** player abilities have no `cooldown` field. Each charge costs
`resource_cost_per_charge` from a pool of `max_charges * resource_cost_per_charge` that refills at
`resource_regen_per_second` (`player_unit_ability_extension.lua:1403-1429`). Every Ogryn combat
ability regenerates 1 per second, so the recharge time equals the cost in seconds.

### 1. Indomitable (Charge path) -- `ogryn_charge`

> **Note:** Internal/decompiled name is "Bull Rush" (`ogryn_charge`). Live UI uses "Indomitable".

**Template:** `ogryn_charge` (ability template), `ogryn_charge` (lunge template)
**Ability group:** `ogryn_charge`
**Input actions:**
- `aim_pressed`: `wielded_input_pressed` (= `combat_ability_pressed`, buffer 0.2s) -- begin aiming direction
- `aim_released`: `wielded_input_hold = false` -- release to charge
- `block_cancel`: `action_two_pressed` while holding `wielded_input_hold` -- cancel

**Activation pattern:** Two-step: press F to aim direction, release F (or it auto-releases after
hold) to lunge forward. This is a **charge/dash** type -- not instant.

**Action sequence:**
1. `action_aim` (kind: `directional_dash_aim`) -- player aims charge direction
2. `action_state_change` (kind: `character_state_change`, state: `lunging`) -- executes the charge

**Cost:** 25 per charge at 1 per second, so 25s to recharge (`talent_settings_ogryn.lua:287`, `ogryn_2.combat_ability.cooldown`, read as `resource_cost_per_charge` by `ogryn_abilities.lua:18`)
**Max charges:** 1
**Distance:** 12m (base)
**Charge radius:** 2m hit detection

**Lunge properties:**
- `allow_steering = true`, `sensitivity_modifier = 5`
- `disable_minion_collision = true` -- passes through enemies
- Speed ramp: 0→0s, 4→0.2s, 6→0.3s, 8→0.4s, 10→0.5s (5-step acceleration)
- Stops on: super_armor, void_shield, resistant armor types
- On finish: creates explosion (ExplosionTemplates.ogryn_charge_impact)
- `is_dodging = true` -- grants dodge frames during charge
- `slot_to_wield = "slot_unarmed"` -- switches to unarmed during charge

**Passive buffs granted by default Bull Rush talent:**
- `ogryn_base_lunge_toughness_and_damage_resistance`: While lunging, +50% heavy melee damage, 25% damage reduction
- `ogryn_charge_speed_on_lunge`: On lunge end, grants +25% movement speed and +25% melee attack speed for 5s

**Talent modifier variants:**

| Talent | Mechanism | Changes | Cost |
|--------|-----------|---------|------|
| `ogryn_charge_applies_bleed` | **Pulverise** (buff `ogryn_charge_bleed`, no ability swap) | Applies 5 bleed stacks to hit enemies during lunge | 25 (base) |
| `ogryn_longer_charge` | Augmented **Indomitable** (swaps to `ogryn_charge_increased_distance`) | Distance 24m, only monsters stop the charge (ignores super_armor/resistant), extended timing anim | 25 (`talent_settings_ogryn.lua:386`) |
| `ogryn_charge_toughness` | **Stomping Boots** (buff `ogryn_bull_rush_hits_replenish_toughness`, no ability swap) | Restores 10% toughness per enemy hit during charge | 25 (base) |
| `ogryn_charge_trample` | **Trample** (buff `ogryn_charge_trample`, no ability swap) | Each enemy hit during charge grants +2.5% damage buff (stacks to 20, 10s duration, refreshes) | N/A |

> **Note:** `ogryn_charge_bleed`, `ogryn_charge_cooldown_reduction`, and `ogryn_charge_damage` exist
> as player abilities in `ogryn_abilities.lua` with their own lunge templates, but no talent in the
> tree references them. They appear to be orphaned/deprecated ability variants. The actual bleed and
> toughness mechanics are implemented entirely through passive buff templates.

**Bot usage notes:**
- Charge is a directional lunge with a two-step input (aim then release). Bots need to inject both
  `combat_ability_pressed` and then release `combat_ability_hold`.
- Best used to close distance to ranged threats, rescue downed allies, or escape hordes.
- The charge passes through enemies -- ideal for reaching backline specials.
- Stops on super armor by default -- bot should avoid charging directly at Crushers/Maulers unless
  the `ogryn_longer_charge` talent is equipped.
- After charge, the 5s speed/attack buff window is the ideal melee burst window.

---

### 2. Loyal Protector (Taunt Shout) -- `ogryn_taunt_shout`

**Template:** `ogryn_taunt_shout`
**Ability group:** `ogryn_taunt_shout`
**Input actions:**
- `shout_pressed`: `wielded_input_pressed` (= `combat_ability_pressed`, buffer 0.2s)
- `shout_released`: `wielded_input_hold = false`
- `block_cancel`: `action_two_pressed` while holding `wielded_input_hold`

**Activation pattern:** Two-step hold-release shout, similar to charge but with shout mechanics.
Press F to begin aiming, release to shout. Minimum hold time 0.075s.

**Action sequence:**
1. `action_aim` (kind: `shout_aim`, radius: 12m) -- shows AoE indicator
2. `action_shout` (kind: `ogryn_shout`) -- executes the shout

**Cost:** 50 per charge at 1 per second, so 50s to recharge (`ogryn_abilities.lua:103-106`)
**Max charges:** 1
**Radius:** 12m
**Total shout animation:** 0.75s, uninterruptible

**Shout target template** (`ogryn_shout`):
- Applies `taunted` buff to enemies (forces them to target the Ogryn)
- `force_stagger_type = "light"`, `force_stagger_duration = 1`
- `power_level = 500`
- `buff_ignored_breeds` (not taunted): chaos_daemonhost, chaos_mutator_daemonhost, chaos_mutator_ritualist (`shout_target_templates.lua:78-82`)
- `ignored_breeds` (not hit): chaos_mutator_daemonhost, chaos_mutator_ritualist (`:83-86`; daemonhost CAN be hit/staggered, just not taunted)
- Monsters do get the `taunted` buff, but their target selection only multiplies the taunter's score by 2 (`minion_target_selection_weights.lua:5-13`, `:98-106`, `:109-118`; `chaos_plague_ogryn_target_selection_template.lua:44-46`), so a monster can still switch targets. Other enemies lock onto the taunter (`minion_target_selection.lua:231-234`), and taunted ranged users switch to melee range (`combat_range_user_behavior_extension.lua:169-172`)
- With `ogryn_taunt_damage_taken_increase` talent: also applies `ogryn_taunt_increased_damage_taken_buff` (+20% damage taken, 15s)

**Repeat taunt buff** (`ogryn_repeat_taunt`):
- Duration 6s, pulses taunt again at 3s and at buff expiry (3 total pulses including initial)
- Each pulse re-applies taunt to enemies in radius

**Key modifying talents:**
- `ogryn_taunt_damage_taken_increase`: Taunted enemies take +20% damage from all sources
- `ogryn_taunt_staggers_reduce_cooldown` (Go Again!): each melee or push stagger hit restores 1.5% of one charge's cost, 0.75 of 50 (`ogryn_buff_templates.lua:425-457`, `player_unit_ability_extension.lua:1152-1174`, 0.1s internal CD)
- `ogryn_taunt_radius_increase`: +50% shout radius modifier (talent exists but is not in the 1.14.2 tree)
- `ogryn_taunt_restore_toughness` (No Pain!): on taunt, instantly restore 10% toughness, then 0.5% per second for each enemy the shout hit (up to 20) over 3.25s (`ogryn_buff_templates.lua:3340-3376`, `talent_settings_ogryn.lua:150-155`). The base taunt restores no toughness: `action_shout` sets `refill_toughness = false` (`ogryn_taunt_shout.lua:78`), and `action_ogryn_shout.lua:76-78` checks only that flag
- `ogryn_blocking_ranged_taunts`: Blocking or pushing enemies applies `taunted_short` to them

**Bot usage notes:**
- Shout pattern requires `combat_ability_pressed` then release of `combat_ability_hold`.
- Best used when surrounded by multiple enemies, especially to draw aggro off allies.
- The repeat pulses at 3s and 6s mean taunted enemies stay locked onto the Ogryn.
- Ideal triggers: allies downed, high enemy density, elites targeting squishier teammates.
- The 50s recharge is long -- bots should not waste it on isolated trash mobs.

---

### 3. Point-Blank Barrage (Gunlugger Stance / Barrage) -- talent `ogryn_special_ammo`, ability `ogryn_ranged_stance`

**Template:** `ogryn_gunlugger_stance`
**Ability group:** `ogryn_gunlugger_stance`
**Input actions:**
- `stance_pressed`: `wielded_input_pressed` (= `combat_ability_pressed`, buffer 0.5s) -- single press activation

**Activation pattern:** **Instant single-press** -- this is a stance ability. Press F once.
Has `ability_meta_data.activation.action_input = "stance_pressed"`.

**Action:** `action_stance_change`
- kind: `stance_change`
- `auto_wield_slot = "slot_secondary"` -- auto-switches to ranged weapon
- `reload_secondary = true` -- reloads the ranged weapon
- `stop_current_action = true`, `uninterruptible = true`
- `target_enemies = true` -- faces nearest enemy on activation
- `total_time = 0` -- instant activation
- `required_weapon_type = "ranged"` -- requires ranged weapon (set on player ability, not template)

**Cost:** 60 per charge at 1 per second, so 60s to recharge (`talent_settings_ogryn.lua:198`, read by `ogryn_abilities.lua:94`)
**Max charges:** 1
**Stance duration:** 12s (`talent_settings_ogryn.lua:199`, `ogryn_buff_templates.lua:1820-1827`)

**Buff applied** (`ogryn_ranged_stance`):
- `unique_buff_id = "ogryn_ranged_stance"`
- `+25% ranged attack speed`
- `+65% reload speed`
- Keyword: `ogryn_combat_ability_stance`
- On expiry, 50% of the ammo spent during the stance returns to reserve (`ogryn_buff_templates.lua:1894-1898`, `ammo_return = 0.5`)

**Conditionally added sub-buffs** (based on talent special rules):
- `ogryn_ranged_stance_no_movement_penalty_buff`: 50% reduced braced/weapon-action movement penalty, +15% close-range damage while the ranged weapon is wielded. Its special rule `ogryn_combat_no_movement_penalty` comes with the base `ogryn_special_ammo` talent (`ogryn_talents.lua:352-355`), so every Barrage gets it
- `ogryn_ranged_stance_fire_shots`: each ranged hit on a minion applies 4 burn (`flamer_assault`) stacks, up to 16 on a target (with `ogryn_special_ammo_fire_shots` talent; `ogryn_buff_templates.lua:2357-2410`)
- `ogryn_ranged_stance_armor_pierce`: +15% rending, +15% ranged damage (with `ogryn_special_ammo_armor_pen` talent)
- `ogryn_ranged_stance_toughness_regen`: 2.5% toughness per shot, 15% on reload (with `ogryn_ranged_stance_toughness_regen` talent)

**Key modifying talents:**

| Talent | Effect |
|--------|--------|
| `ogryn_special_ammo_fire_shots` | Ranged hits apply 4 burn stacks per hit (max 16 on a target) |
| `ogryn_special_ammo_armor_pen` | +15% rending + 15% ranged damage during stance |
| `ogryn_special_ammo_movement` | 50% reduced braced/weapon-action move penalty, +15% close-range damage. Not in the 1.14.2 tree; the base talent already grants the same special rule |
| `ogryn_ranged_stance_toughness_regen` | 2.5% toughness per shot, 15% on reload |

**Bot usage notes:**
- Simplest to implement for bots -- single `combat_ability_pressed` input.
- Already has `ability_meta_data` defined in the template (unlike charge/taunt).
- Auto-switches to ranged weapon and reloads -- bot should be prepared to shoot immediately after.
- 60s recharge is the longest of all three -- use strategically against dense groups or armored targets.
- Requires ranged weapon equipped to use (`required_weapon_type = "ranged"`).
- BetterBots now has a first build-aware pass here: Fire Shots variants spend stance on medium-range crowd pressure, Armor Pen variants spend it on hard ranged targets, movement variants allow closer-range commitment before blocking, and toughness-regen variants use it as a low-toughness ranged sustain button. The movement branch keys on `ogryn_special_ammo_movement` (`heuristics_ogryn.lua:174`), which no 1.14.2 tree build can pick, so it does not fire.

---

## Blitz (Grenade Ability)

All Ogryn blitz abilities go into `slot_grenade_ability`. They are **item-based** -- no
`ability_template` field, activation is via inventory item equip/throw. Box and frag use charges
only (`only_uses_charges = true`); Rock regenerates. Stat buff for extra charges:
`extra_max_amount_of_grenades`.

### 1. Big Box of Hurt -- `ogryn_grenade_box` (Default)

**Item:** `content/items/weapons/player/grenade_box_ogryn`
**Max charges:** 3
**Type:** Thrown box of explosives, impact detonation.

### 2. Big Box of Hurt (Cluster) -- `ogryn_grenade_box_cluster`

**Item:** `content/items/weapons/player/grenade_box_ogryn_cluster`
**Max charges:** 3
**Type:** Cluster variant -- on impact the box releases 6 frag grenades with 0.4-0.8s fuses (`player_projectile_templates.lua:981-1003`).
**Talent:** `ogryn_box_explodes` -- replaces standard box with cluster variant.

### 3. Demolition Frag Grenade -- `ogryn_grenade_frag`

**Item:** `content/items/weapons/player/grenade_ogryn_frag`
**Max charges:** 1
**Type:** Standard frag grenade with larger blast radius.
**Talent:** `ogryn_grenade_frag` -- replaces box with frag grenade.

### 4. Big Friendly Rock (B.F. Rock) -- `ogryn_grenade_friend_rock`

**Item:** `content/items/weapons/player/grenade_ogryn_friend_rock`
**Max charges:** 4
**Cost:** 45 per charge at 1 per second, so one rock every 45s (`ogryn_abilities.lua:144-154`)
**Type:** Thrown rock, direct impact damage. Regenerates instead of using ammo pickups.
**Talent:** `ogryn_grenade_friend_rock` -- replaces box with rock, disables grenade pickups.
**Special:** `ogryn_replenish_rock_on_miss` talent: if the rock hits no enemy or hits a weakspot, one charge is refunded at once; 5s cooldown (`ogryn_buff_templates.lua:2601-2650`).

**Grenade-modifying talents:**
- `ogryn_big_box_of_hurt_more_bombs`: +3 max grenade charges (for box variants)
- `ogryn_box_bleed`: Box hits apply 2 bleed stacks (not in the 1.14.2 tree)
- `ogryn_explosions_burn`: Explosions apply 1 burn stack (2 on close targets, max 8)
- `ogryn_frag_bomb_bleed`: Frag grenade applies 12 bleed stacks (not in the 1.14.2 tree)
- `ogryn_increase_explosion_radius`: +27.5% explosion radius (`ogryn_buff_templates.lua:745-752`)

**Bot usage notes:**
- Grenades are item-based (`inventory_item_name`), not template-based. No `ability_template` field.
- `template_name` resolves to `"none"`, so the vanilla BT ability path cannot throw them.
- BetterBots throws them through its own state machine: wield the grenade slot, aim, throw, unwield (`scripts/mods/BetterBots/grenade_fallback.lua:1-7`).
- B.F. Rock has self-regenerating charges -- safer for bots to spam.
- Standard box is also worth throwing into clustered elite/special pressure at safe range; it is not just a pure horde-clearing consumable.
- Frag grenade has only 1 charge -- bots should reserve it for monsters or genuinely high-challenge mixed packs, not ordinary horde clear.

---

## Aura (Coherency)

The Ogryn has **four** mutually exclusive aura options:

### 1. Intimidating Presence (Default) -- `ogryn_melee_damage_coherency`

**Buff:** `ogryn_coherency_increased_melee_damage`
**Effect:** +7.5% melee damage to allies in coherency
**Coherency priority:** 1

### 2. Intimidating Presence (Improved) -- `ogryn_melee_damage_coherency_improved`

**Buff:** `ogryn_melee_damage_coherency_improved`
**Effect:** +10% melee damage to allies in coherency
**Coherency priority:** 2

### 3. Damage vs Suppressed -- `ogryn_damage_vs_suppressed_coherency`

**Buff:** `ogryn_aura_increased_damage_vs_suppressed`
**Effect:** +20% damage vs suppressed enemies to allies in coherency; also grants Ogryn +25% suppression
**Coherency priority:** 2

### 4. Toughness Regen Aura -- `ogryn_toughness_regen_aura`

**Buff:** `ogryn_toughness_regen_aura`
**Effect:** +20% toughness regeneration rate to allies in coherency
**Coherency priority:** 2

---

## Keystones

### 1. Heavy Hitter -- `ogryn_passive_heavy_hitter`

**Buff:** `ogryn_passive_heavy_hitter` (parent tracker)
**Mechanic:** Heavy attacks grant stacking damage buff (`ogryn_heavy_hitter_damage_effect`):
- +3% melee damage per stack, max 8 stacks
- Heavy attacks grant 2 stacks, light attacks grant 1 (base)
- Duration refreshes on stack

**Modifier talents:**
- `ogryn_heavy_hitter_light_attacks_refresh`: Light attacks refresh duration (not in the 1.14.2 tree)
- `ogryn_heavy_hitter_max_stacks_improves_attack_speed`: At max stacks, gain +10% attack speed (`ogryn_buff_templates.lua:323-333`)
- `ogryn_heavy_hitter_max_stacks_improves_toughness`: toughness melee replenish scales with stacks, up to +120% (0.15 x 8) at max stacks (`ogryn_buff_templates.lua:267-280`, `talent_settings_ogryn.lua:101-109`)
- `ogryn_heavy_hitter_tdr`: Each stack grants +1.25% toughness damage reduction
- `ogryn_heavy_hitter_cleave`: Each stack grants +12.5% cleave
- `ogryn_heavy_hitter_stagger`: Each stack grants +7.5% stagger

### 2. Feel No Pain (Carapace Armor) -- `ogryn_carapace_armor`

**Buff:** `ogryn_carapace_armor_parent` (parent), `ogryn_carapace_armor_child` (stacks)
**Mechanic:** Gain stacks (max 10) that each grant 3% toughness damage reduction and 3% toughness
regeneration. Stacks are consumed when taking damage (`ogryn_buff_templates.lua:584-703`).

**Modifier talents:**
- `ogryn_carapace_armor_add_stack_on_push`: Pushing restores a stack
- `ogryn_carapace_armor_trigger_on_zero_stacks`: When stacks drop to 5 or fewer, explode (stagger) and restore 50% toughness; then a 30s cooldown buff (`ogryn_buff_templates.lua:707-744`)
- `ogryn_carapace_armor_more_toughness`: +2.5% more toughness regen per stack

### 3. Leadbelcher -- `ogryn_leadbelcher_no_ammo_chance`

**Buff:** `ogryn_leadbelcher_aura_tracking_buff` + `ogryn_blo_new_passive`
**Mechanic:** 15% chance not to consume ammo on ranged shots. Ranged kills grant `ogryn_blo_stacking_buff`:
- +2% ranged damage per stack
- Max 10 stacks, 10s duration (refreshes on new stack)

**Modifier talents:**
- `ogryn_leadbelcher_cooldown_reduction`: Leadbelcher procs restore 1 ability resource per second for 2.5s, doubling the base 1/s regen (`ogryn_buff_templates.lua:1975-2011`, `talent_settings_ogryn.lua:263-266`)
- `ogryn_leadbelcher_trigger_chance_increase`: Increase proc chance to 12% (net 27%) (not in the 1.14.2 tree)
- `ogryn_leadbelcher_crits`: Leadbelcher shots are always critical hits
- `ogryn_blo_wield_speed`: Leadbelcher stacks also grant lerped ranged attack speed (up to +15% at max stacks, via `ogryn_blo_fire_rate` buff)
- `ogryn_blo_melee`: each melee kill (once per sweep) adds a stack of +10% Leadbelcher chance (max 10); all stacks are consumed on the next ammo use (`ogryn_buff_templates.lua:3493-3542`)
- `ogryn_blo_ally_ranged_buffs`: Leadbelcher procs grant allies +15% ranged damage for 8s

---

## Talent Tree Summary

### Innate / Base Row
| Talent | Internal ID | Effect |
|--------|-------------|--------|
| Tough Skin | `ogryn_base_tank_passive` | 25% toughness DR, 20% health DR, no movement slow |
| Helping Hand | `ogryn_helping_hand` | Uninterruptible revives |
| Dodge Stagger | `ogryn_dodge_stagger` | Stagger nearby enemies on dodge |
| Intimidating Presence | `ogryn_melee_damage_coherency` | Aura: +7.5% melee damage |
| Coherency Radius | `ogryn_coherency_radius_increase` | +50% coherency radius (base since 1.14.0) |

### Combat Ability Row (choose one)
| Talent | Internal ID | Effect |
|--------|-------------|--------|
| Indomitable | `ogryn_charge` | Charge forward, cost 25 at 1/s (25s), +25% speed/attack speed for 5s after |
| Loyal Protector | `ogryn_taunt_shout` | AoE taunt in 12m, cost 50 at 1/s (50s), 3 pulses over 6s |
| Point-Blank Barrage | `ogryn_special_ammo` | Ranged stance, cost 60 at 1/s (60s), 12s duration, +25% attack speed, +65% reload |

### Blitz Row (choose one)
| Talent | Internal ID | Effect |
|--------|-------------|--------|
| Big Box of Hurt | `ogryn_grenade_box` | 3 charges, impact explosive |
| Big Box of Hurt (Cluster) | `ogryn_box_explodes` | 3 charges, splits into sub-explosions |
| B.F. Rock | `ogryn_grenade_friend_rock` | 4 charges, one regenerates every 45s, direct impact |
| Demolition Frag | `ogryn_grenade_frag` | 1 charge, large AoE frag |

### Passive / Keystone Row (choose one)
| Talent | Internal ID | Effect |
|--------|-------------|--------|
| Heavy Hitter | `ogryn_passive_heavy_hitter` | Stacking melee damage on heavy attacks |
| Feel No Pain | `ogryn_carapace_armor` | Ablative toughness armor stacks |
| Leadbelcher | `ogryn_leadbelcher_no_ammo_chance` | 15% free ammo + ranged damage stacks |

### Combat Ability Modifiers (Tier 6)

**Indomitable modifiers:**
| Talent | Internal ID | Effect |
|--------|-------------|--------|
| Pulverise | `ogryn_charge_applies_bleed` | Hit enemies take 5 bleed stacks |
| Augmented Indomitable | `ogryn_longer_charge` | 24m distance, only monsters stop you |
| Stomping Boots | `ogryn_charge_toughness` | +10% toughness per enemy hit |
| Trample | `ogryn_charge_trample` | +2.5% damage per enemy hit (stacks 20, 10s) |

**Barrage modifiers:**
| Talent | Internal ID | Effect |
|--------|-------------|--------|
| Fire Shots | `ogryn_special_ammo_fire_shots` | Ranged hits apply 4 burn stacks (max 16 on a target) |
| Armor Pierce | `ogryn_special_ammo_armor_pen` | +15% rending, +15% ranged damage |
| No Movement Penalty | `ogryn_special_ammo_movement` | 50% reduced braced/weapon move penalty, +15% close damage (not in the 1.14.2 tree; built into the base talent) |
| Toughness Regen | `ogryn_ranged_stance_toughness_regen` | 2.5% toughness/shot, 15% on reload |

**Taunt modifiers:**
| Talent | Internal ID | Effect |
|--------|-------------|--------|
| Damage Taken Increase | `ogryn_taunt_damage_taken_increase` | Taunted enemies take +20% damage |
| Stagger CD Reduction | `ogryn_taunt_staggers_reduce_cooldown` | Each melee/push stagger hit restores 1.5% of the charge cost (0.75s) |
| Radius Increase | `ogryn_taunt_radius_increase` | +50% shout radius (not in the 1.14.2 tree) |
| Toughness Restore | `ogryn_taunt_restore_toughness` | 10% instant + 0.5%/s per enemy hit by the shout (max 20) over 3.25s |

### Notable General Talents
| Talent | Internal ID | Effect |
|--------|-------------|--------|
| Ogryn Killer | `ogryn_ogryn_killer` | +30% dmg vs Ogryns, 30% DR from Ogryns |
| Heavy Bleeds | `ogryn_heavy_bleeds` | Heavy attacks apply bleed (1 light / 4 heavy stacks) |
| Block All Attacks | `ogryn_block_all_attacks` | Perfect blocks stop all attack types, +20% melee damage for 5s (consumed on next melee sweep) |
| Blocking Taunts | `ogryn_blocking_ranged_taunts` | Blocking/pushing applies short taunt |
| Pushing Brittleness | `ogryn_pushing_applies_brittleness` | Pushes apply 4 brittleness stacks |
| Stagger Cleave | `ogryn_stagger_cleave_on_third` | Every 3rd attack: +25% cleave, +25% stagger (not in the 1.14.2 tree) |
| Ally Movement on Ability | `ogryn_ally_movement_boost_on_ability` | Any combat ability use gives allies +20% move speed for 6s (procs on `on_combat_ability`, `ogryn_buff_templates.lua:1276`) |
| Damage Taken Increases Strength | `ogryn_damage_taken_by_all_increases_strength_tdr` | Per hit: +2% power per stack, 5 stacks, 10s; 15% TDR only at 5 stacks (`ogryn_buff_templates.lua:3657-3719`) |
| Protect Allies | `ogryn_protect_allies` | On ally toughness break: +10% power, 25% TDR, +25% revive speed, 10s (20s CD) |
| Free Reload After Ability | `ogryn_free_reload_after_ability` | Name says the next reload is free, but the passive is `ogryn_passive_ammo_replenishment`: 1% ammo to all slots every 15s (`ogryn_talents.lua:2748`, `ogryn_buff_templates.lua:3814-3828`) |

---

## Practical Usage (from community guides)

### When to use Indomitable (charge)
- Close distance to ranged specials (Trappers, Gunners, Snipers) that threaten the team
- Reach and rescue downed allies through a horde
- Escape being surrounded -- the charge grants dodge frames and passes through enemies (`ogryn_lunge_templates.lua:20-22`)
- Open a fight with charge for the 5s attack/move speed buff before engaging melee
- With Longer Charge talent: use as a long-range repositioning tool (24m)
- Avoid charging into super armor (Crushers) unless running Longer Charge: the base charge stops on super armor, void shields and resistant targets (`ogryn_lunge_templates.lua:80-83`)

### When to use Loyal Protector (Taunt)
- When allies are under heavy pressure from melee elites
- Against mixed hordes with ranged enemies -- taunt pulls all aggro
- Before a revive attempt to ensure enemies target you instead
- The 3-pulse repeat means you can taunt, then focus on reviving for the next 6s
- Pair with Blocking Taunts talent for sustained aggro control between cooldowns
- Save for emergencies -- the 50s recharge is unforgiving

### When to use Point-Blank Barrage (Ranged Stance)
- Against dense ranged enemy formations (Scab Shooters)
- When armored targets appear and the Ogryn has a good ranged weapon
- The auto-reload on activation means timing doesn't need to account for reload state
- Fire Shots variant is best for hordes, Armor Pierce for elites
- The 60s recharge means this is roughly once-per-encounter
- Movement variant can justify slightly closer activation windows because the stance reduces the usual braced movement penalty
- Toughness Regen variant can be used as a ranged sustain tool instead of waiting only for a pure damage spike
- On expiry, half the ammo spent during the stance comes back (`ogryn_buff_templates.lua:1894-1898`), so emptying the magazine inside the window is not wasteful

### Grenade usage priorities
- **B.F. Rock**: Spam freely on specials and elites -- one charge regenerates every 45s
- **Big Box of Hurt**: Use on dense packs. Save at least 1 charge for emergencies
- **Frag Grenade**: Single charge -- save for Monster or dense elite pack
- **Cluster Box**: Best overall AoE value, use against mixed groups

### General positioning tips for bots
- Ogryn should be **front-line** -- large hitbox absorbs fire that would hit smaller classes
- Stay in coherency for aura benefits (+50% coherency radius is a base talent since 1.14.0)
- Prioritize engaging the largest/most dangerous enemy (elites, specials) first
- When low on toughness, use heavy attacks to proc Heavy Hitter stacks and melee toughness regen

---

## Technical Notes for BetterBots Implementation

### Ability activation patterns

| Ability | Pattern | Inputs | Has `ability_meta_data`? |
|---------|---------|--------|--------------------------|
| Bull Rush | Two-step charge | `aim_pressed` (`combat_ability_pressed`) -> hold -> `aim_released` (`combat_ability_hold = false`) | **No** -- BetterBots injects it (`scripts/mods/BetterBots/meta_data.lua:28-48`) |
| Loyal Protector (taunt) | Two-step shout | `shout_pressed` (`combat_ability_pressed`) -> hold -> `shout_released` (`combat_ability_hold = false`) | **No** -- BetterBots injects it (`scripts/mods/BetterBots/meta_data.lua:28-48`) |
| Point-Blank Barrage | Single-press stance | `combat_ability_pressed` | **Yes** -- has `ability_meta_data.activation` |
| Grenades | Item-based | Equip grenade item -> aim -> throw | **N/A** -- no `ability_template` at all |

### Implementation status
All four paths are implemented in BetterBots:
1. **Point-Blank Barrage**: template `ability_meta_data`, single-press activation; gated by `scripts/mods/BetterBots/heuristics_ogryn.lua`.
2. **Indomitable (charge path)**: injected metadata with `aim_pressed` and `aim_released`.
3. **Loyal Protector (taunt path)**: injected metadata with `shout_pressed` and `shout_released`. No directional targeting needed (AoE around self).
4. **Grenades**: item-slot state machine in `scripts/mods/BetterBots/grenade_fallback.lua`, gated by `scripts/mods/BetterBots/heuristics_grenade.lua`.

### Key source files
- Ability templates: `scripts/settings/ability/ability_templates/ogryn_charge.lua`, `ogryn_gunlugger_stance.lua`, `ogryn_taunt_shout.lua`
- Player abilities: `scripts/settings/ability/player_abilities/abilities/ogryn_abilities.lua`
- Lunge templates: `scripts/settings/lunge/ogryn_lunge_templates.lua`
- Buff templates: `scripts/settings/buff/archetype_buff_templates/ogryn_buff_templates.lua`
- Talent definitions: `scripts/settings/ability/archetype_talents/talents/ogryn_talents.lua`
- Talent settings (values): `scripts/settings/talent/talent_settings_ogryn.lua`
- Shout targets: `scripts/settings/ability/shout_target_templates.lua`
- Archetype data: `scripts/settings/archetype/archetypes/ogryn_archetype.lua`

Sources:
- [Ogryn Builds Database - Darktide WH40k](https://darktide.gameslantern.com/builds/ogryn)
- [The Ogrynomicon - Steam Community Guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3044646170)
- [Havoc 40 Ogryn Shield Tank Build](https://darktide.gameslantern.com/builds/a006d28e-3024-4c8b-b73f-b57383335a8a/dec-2025-havoc-40-ogryn-shield-tank-build-for-the-liluns)

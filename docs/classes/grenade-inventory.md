# Grenade & Blitz Inventory

> Source version: Darktide v1.11.6 (decompiled source at `../Darktide-Source-Code/`)
> Last updated: 2026-05-17

## Summary

19 total grenade/blitz weapon templates exist across all classes — 18 live in the `grenades/` directory (including the expedition-only `expeditions_big_grenade`), and `broker_missile_launcher` sits in the missile-launcher inventory tree instead. **All lack an `ability_template` field** (except `adamant_whistle`), meaning none can be activated through the standard `bt_bot_conditions.can_activate_ability` BT path. All require an item-based fallback approach (wield -> use -> unwield), similar to Tier 3 combat abilities.

Darktide 1.13 (Skitarii DLC) adds `arc_grenade` to the standard generator family and four Skitarii blitzes that are ability templates on `grenade_ability_action`, not grenade weapon templates (see "Skitarii ability-template blitzes" below).

The BT node `activate_grenade_ability` exists at priority 9 with component `grenade_ability_action`, but it relies on `ability_meta_data` lookup via `ability_template` -- a field none of these templates define.

**Source directory:** `../Darktide-Source-Code/scripts/settings/equipment/weapon_templates/grenades/`

**Ballistic aim status:** BetterBots grenade fallback now mirrors vanilla `Trajectory.angle_to_hit_moving_target(...)` solving for supported gravity-affected manual-physics projectile families. Covered: standard grenades, handleless grenades, Ogryn grenade throws, and zealot throwing knives. Excluded: `broker_missile` (near-flat), psyker knives (true-flight), whistle, smite, chain lightning, and mines. The old “all knives unaffected” note was wrong for zealot knives.

---

## Template Inventory

### Standard Grenades (10 + 1 expedition-only)

Generated via `grenade_weapon_template_generator`. Default wield time ~1.5s. All use the same input pattern: `aim_hold` (`action_one_pressed`) -> hold -> `aim_released` (`action_one_hold` release). Action kind: `throw_grenade`.

| Template name | File | Class |
|---|---|---|
| `adamant_grenade` | `adamant_grenade.lua` | Arbites |
| `fire_grenade` | `fire_grenade.lua` | Zealot |
| `frag_grenade` | `frag_grenade.lua` | Veteran |
| `ogryn_grenade_box` | `ogryn_grenade_box.lua` | Ogryn |
| `ogryn_grenade_box_cluster` | `ogryn_grenade_box_cluster.lua` | Ogryn |
| `ogryn_grenade_frag` | `ogryn_grenade_frag.lua` | Ogryn |
| `ogryn_grenade_friend_rock` | `ogryn_grenade_friend_rock.lua` | Ogryn |
| `smoke_grenade` | `smoke_grenade.lua` | Veteran |
| `tox_grenade` | `tox_grenade.lua` | Hive Scum (via `broker_tox_grenade`) |
| `arc_grenade` | `arc_grenade.lua` | Skitarii (`cryptic`) |
| `expeditions_big_grenade` | `expeditions_big_grenade.lua` | Expedition mode only — gated on `game_mode:in_safe_zone()`, not in standard mission rotation |

**Input sequence:**
1. `action_one_pressed` -- begins aim/hold (`aim_hold` action)
2. Release `action_one_hold` -- triggers `aim_released`, throws grenade

### Handleless Grenades (3)

Generated via `grenade_handleless_weapon_template_generator`. Faster wield time (~0.3s vs 1.5s for standard). Same throw input pattern as standard grenades. Action kind: `throw_grenade`.

| Template name | File | Class |
|---|---|---|
| `quick_flash_grenade` | `quick_flash_grenade.lua` | Hive Scum |
| `shock_grenade` | `shock_grenade.lua` | Zealot (via `zealot_shock_grenade`) |
| `krak_grenade` | `krak_grenade.lua` | Veteran |

### Mine (1)

Place-down mechanic instead of throw. Uses `action_one_pressed` to place.

| Template name | File | Class |
|---|---|---|
| `shock_mine` | `shock_mine.lua` | Arbites (via `adamant_shock_mine`) |

### Class-Specific Blitz Abilities (6)

Each has a unique action hierarchy and input pattern. These are the most complex to support.

| Template name | File | Class | Input pattern | Action kind | Notes |
|---|---|---|---|---|---|
| `adamant_whistle` | `adamant_whistle.lua` | Arbites | `aim_pressed` -> `aim_released` | `ability_target_finder` | Only blitz with an `ability_template` field reference in related code |
| `psyker_chain_lightning` | `psyker_chain_lightning.lua` | Psyker | Custom chain | `chain_lightning` | Warp charge gated |
| `psyker_smite` | `psyker_smite.lua` | Psyker | Custom chain | `smite_targeting` | Warp charge gated, channeled |
| `psyker_throwing_knives` | `psyker_throwing_knives.lua` | Psyker | `shoot` (`action_one_pressed`) | `spawn_projectile` | Multiple charges |
| `broker_missile_launcher` | `missile_launcher` (inventory item) | Hive Scum | Custom | `spawn_projectile` | Boom Bringer — burst damage at range |
| `zealot_throwing_knives` | `zealot_throwing_knives.lua` | Zealot | `throw_pressed` (`grenade_ability_pressed`) | `spawn_projectile` | Multiple charges |

**Psyker blitz notes:** `psyker_chain_lightning` and `psyker_smite` have custom action hierarchies with warp charge costs. Activation requires checking `warp_charge.current_percentage` via `unit_data_extension:read_component("warp_charge")` to avoid self-damage from overcharge.

### Skitarii ability-template blitzes (DLC 1.13)

These have no grenade weapon template: the grenade slot holds an ability template that the
`grenade_ability_action` component runs from the current weapon. Both are a single
`aim_pressed` (`grenade_ability_pressed`) press that spends the charge at the start of the
action (`consume_usage_cost_at_start = true`), so there is no release input.

| Ability | Template file | Action kind | BetterBots |
|---|---|---|---|
| `cryptic_force_field` | `cryptic_force_field.lua:8-36` | `activate_force_shield` (8 s; 12 s with `cryptic_force_field_duration_increase`) | One-press component profile; heuristic `cryptic_force_field` |
| `cryptic_servo_skull_order_base` | `cryptic_servo_skull_order_base.lua:10-38` | `CompanionServoSkullAbility.start_order_ability_base` buffs the hacking skull | One-press component profile; needs a live skull; `enable_servo_skull_order` toggle |
| `cryptic_servo_skull_order` | `cryptic_servo_skull_order.lua:11-95` | `servo_skull_order_target_finder` hold (`aim_pressed` → `aim_released`), then `start_order_ability` sends the inject skull to a disabled ally or the flamer skull to a ground position | `servo_skull_order.lua` (not the fallback, which holds it as `cryptic_servo_skull_order_dedicated_path`); `enable_servo_skull_order` toggle |
| `cryptic_servo_skull_order_base_inactive` | `cryptic_abilities.lua:212` (`max_charges = 0`) | Passive placeholder | Held (`cryptic_servo_skull_order_inactive_passive`) |

`grenade_fallback` queues the press, enters `wait_unwield`, and completes when the charge
event arrives (or after the 3 s timeout).

Servo-skull hacking (#114, `servo_skull_hack.lua`, `enable_servo_skull_hack`) sends the base hacking
skull to stalled decoding devices through a companion double tag at 0 charge cost. While the skull
hacks, `cryptic_servo_skull_order_base` holds (`cryptic_servo_skull_order_block_hacking`). See
`docs/classes/skitarii-tactics.md`.

---

## Grenade Tactics (#80)

`scripts/mods/BetterBots/grenade_tactics.lua`, setting `enable_grenade_tactics` (default on). A layer on top of
the per-template heuristic in `heuristics_grenade.lua`: `plan` picks where the throw lands, `decide` can hold a
throw the heuristic allowed, and `revalidate` re-checks a queued throw before release.

| Family | Templates | Commit policy | Placement |
|---|---|---|---|
| `direct_impact` | krak, friend rock, ogryn box, zealot and psyker knives, `psyker_smite`, `broker_missile_launcher` | `track_target` | The heuristic's target (`direct`) |
| `aoe_lethal` | frag, fire, tox, box cluster, ogryn frag, `adamant_grenade(_improved)`, `arc_grenade` | `cluster` | Densest enemy cluster within 25m, anchor at least 4m from the bot, LOS checked on up to 3 anchors (`cluster`) |
| `aoe_control` | smoke, shock, flash (both), `psyker_chain_lightning` | `pressure` | Enemy nearest a downed, aided or interacting ally within 8m of that ally (`ally_zone`), else the densest cluster; smoke weights ranged enemies (`cluster`) |
| `placeable` | `adamant_shock_mine` | `zone` | `ally_defense` / `self_feet` / `choke_path` (see `docs/classes/arbites-tactics.md`) |
| `companion` | `adamant_whistle`, `cryptic_servo_skull_order_base` | `companion` | The live companion |
| `self_cast` | `cryptic_force_field` | `pressure` | The bot |

Cluster scoring radius per template (default 4m): frag 5, fire 3, tox 4, box cluster 5, ogryn frag 6, adamant 5, arc 5, smoke 5, shock 4, flash 3.5, chain lightning 4. A committed spatial throw claims its point for other bots (default 5s; frag 4, fire 10, tox 10, smoke 15s); mines are remembered for 15s.

**Holds in `decide`** (log `grenade tactics held <template>: <detail>`):
- `grenade_tactics_block_team_overlap`: no unclaimed anchor is left and the target sits in another bot's claim. Needs `enable_grenade_team_stagger` (default on).
- `grenade_tactics_block_mine_overlap`: a live mine within 6m of the placement point.
- `grenade_tactics_block_reserve`: the conservative preset keeps 1 charge for the spatial families (`aoe_lethal`, `aoe_control`, `placeable`) when max charges exceed the reserve. Opportunities `defensive_breathing_room`, `boss_or_elite_punish` and `interrupt_special` are exempt.
- Emergencies (ally aid, protect interactor, `ally_zone`, `ally_defense`) skip all three holds.

Each throw is tagged with an opportunity derived from its rule name: `companion_retask`, `companion_detonate`, `defensive_breathing_room`, `boss_or_elite_punish`, `interrupt_special`, `hold_point_denial`, `priority_pick` or `horde_clear`. A whistle rule `grenade_whistle_retask` logs `grenade tactics whistle retask: dog left on companion tag (#49) toward <unit>, whistle charge held`.

`revalidate` keeps or drops a queued throw by commit policy: the tracked target is still alive (`intent_target_alive`), a cluster still holds at least half its members (`cluster_holds` / `cluster_dispersed`), a zone placement stands, the companion is still there (`companion_assumption_lost`), or the pressure remains (`pressure_remains` / `pressure_gone`). When the aim target is lost, `replacement_target` retargets (`burst_retarget`, `reanchored`, `target_lost`).

`grenade_tactics.plan` also feeds `grenade_monster_alive` for the Boom Bringer reserve rule regardless of the toggle.

---

## BT Integration

The bot behavior tree has an `activate_grenade_ability` node at **priority 9** (below combat ability at priority 8). The node uses:

- **Component:** `grenade_ability_action`
- **Condition:** `bt_bot_conditions.can_activate_ability` (same gate as combat abilities)
- **Action node:** `bt_bot_activate_ability_action` (same as combat abilities)

The condition checks for `ability_meta_data` on the ability template, which requires an `ability_template` field on the weapon template to resolve. Since none of the 18 grenade templates define this field, the condition always returns `false` for grenades.

---

## Implementation Approaches

Two paths exist for bot grenade support:

### Path A: Inject `ability_template` + metadata

Inject a synthetic `ability_template` field and matching `ability_meta_data` into each grenade weapon template at load time. This would let the existing BT path (`can_activate_ability` -> `bt_bot_activate_ability_action`) handle activation.

- **Pro:** Reuses existing BT infrastructure.
- **Con:** Grenade templates were never designed to have `ability_template`. The field resolution path may have assumptions that break. Psyker blitz abilities have complex action hierarchies that may not map cleanly to `ability_meta_data.activation`.

### Path B: Extend item fallback with grenade profiles

Extend `item_fallback.lua` (or a new `grenade_fallback.lua`) with per-template sequence profiles: wield grenade item -> execute input sequence -> unwield.

- **Pro:** Full control over timing and input sequencing per template. Handles the variety of action kinds (throw, place, channel, target-find).
- **Con:** More code to maintain. Bypasses the BT ability node entirely.

### Recommended approach

Path B is more robust given the diversity of input patterns (throw vs place vs channel vs target-find). Standard and handleless grenades could share a single `throw` profile. Mines, whistle, and psyker blitz each need dedicated profiles. This mirrors the Tier 3 item-ability fallback pattern already proven for `zealot_relic`, `force_field`, and `drone`.

---

## Related

- Issue #4 -- Blitz/grenade support
- `docs/bot/input-system.md` -- Action input queuing and item wield sequences
- `docs/bot/combat-actions.md` -- BT action node lifecycles
- `docs/classes/*.md` -- Per-class ability references (grenade sections)

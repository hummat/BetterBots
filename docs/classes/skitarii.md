# Skitarii (internal archetype `cryptic`)

> Last updated: 2026-12-11 | Source: Darktide decompiled v1.14.2 (`Darktide-Source-Code` `7c1725139`). Paths below are relative to `scripts/` in that repo unless they start with `scripts/mods/BetterBots/`.

Class DLC added in Darktide 1.12.0. The engine name is `cryptic` everywhere: archetype, talents, ability templates, buffs and bot profiles. Tactical guidance per ability: `docs/classes/skitarii-tactics.md`. Tracking issue: #113. Servo-skull objective hacking (#114) is in `servo_skull_hack.lua`, setting `enable_servo_skull_hack` (default on); see `docs/classes/skitarii-tactics.md`.

Validated in game on 2026-12-03 (three autopilot runs, `docs/dev/validation-tracker.md` runs `2026-12-03-tower-autopilot-dlc-classes` and `-3`): Voltaic Emitter (`cryptic_discharge`, 8 and 12 casts), Precision Stance (5/5 on a temporary template; every cast a testing-preset override), Chordclaw Strike (18/18, 16/16, 10/10), the flamer servo-skull order (`cryptic_servo_skull_order`, 1 and 4 orders aimed, released and consumed) and the base skull order (4 consumed). Not yet seen in game: the inject-ally order (no ally went down), Arc Grenade and Force Field. The other mappings below are derived from source.

## Archetype

| Property | Value | Source |
|---|---|---|
| Health | 150 | `settings/archetype/archetypes/cryptic_archetype.lua:36` |
| Toughness | 100, regen delay 3 s | `settings/toughness/archetype_toughness_templates.lua:110-113` |
| Companion breed | `companion_servo_skull` | `cryptic_archetype.lua:31` |
| `num_companions` | 0: the skull is spawned only by talents | `cryptic_archetype.lua:42`, `:56` |
| Base blitz | `cryptic_servo_skull_order` talent → `slot_grenade_ability` | `cryptic_archetype.lua:64-65` |
| Base combat ability | `cryptic_discharge_base` → `slot_combat_ability` | `cryptic_archetype.lua:68-69` |
| Base passives | `cryptic_passive_cooldown_regen`, `cryptic_coherency_regen_aura` | `cryptic_archetype.lua:72`, `:75` |

A selected talent with the same `target_slot` replaces the base talent (`utilities/player_talents/player_talents.lua:79-110`).

Combat-ability resource model: every combat ability has `resource_cost_per_charge = COMBAT_ABILITY_COOLDOWN = 1 / 0.02 = 50` and `resource_regen_per_second = 1` (`settings/talent/talent_settings_cryptic.lua:3-4`; `settings/ability/player_abilities/abilities/cryptic_abilities.lua:67-157`). 1.14.0 removed the separate `cooldown` field. One charge therefore recharges in 50 / 1 = 50 s, for all four combat abilities. Charges are `floor(resource / cost)` (`extension_systems/ability/player_unit_ability_extension.lua:920-927`).

Combat-ability charges also refill on kills: 0.02 charge per kill and 0.04 per elite or special kill (`talent_settings_cryptic.lua:19-22`; buff `cryptic_ability_recharge`, `settings/buff/archetype_buff_templates/cryptic_buff_templates.lua:297-343`). Kills during Precision Stance do not refill (`cryptic_buff_templates.lua:319-321`).

### Vanilla bots

Vanilla ships `bot_cryptic_a`..`bot_cryptic_d` (`settings/bot_profiles/ingame_bot_profiles.lua:1195`, `:1244`, `:1293`, `:1342`). All four have `talents = {}` (`:1242`, `:1291`, `:1340`, `:1389`), a power sword (`powersword_p3_m1`) and a galvanic rifle (`galvanic_rifle_p1_m1`) (`:1230-1231`). An untalented Skitarii bot therefore runs the base kit: Discharge (base) and the base servo-skull order with the hacking skull.

The vanilla bot behavior tree only casts `zealot_relic` and `veteran_combat_ability` (`extension_systems/behavior/nodes/generated/bt_bot_selector_node.lua:555`, `:604`, `:699`, `:748`). Every Skitarii ability needs BetterBots.

---

## Combat abilities (`slot_combat_ability`)

### 1. Discharge, base (`cryptic_discharge_base`)

| | |
|---|---|
| Ability | `settings/ability/player_abilities/abilities/cryptic_abilities.lua:67-87`: `max_charges` 3, `min_charges_usage_cost` 1, `max_charges_usage_cost` 3, `resource_cost_per_charge` = `discharge_ability.cooldown` (50) with `resource_regen_per_second` 1, so 50 s per charge; stat buff `ability_extra_charges` |
| Template | `settings/ability/ability_templates/cryptic_discharge_base.lua` |
| Input | `ability_pressed` = `wielded_input_pressed`, buffer 0.5 (`:5-15`). Single press, no hold, no release. `wielded_input_*` aliases resolve to `combat_ability_*` for the combat component (`extension_systems/action_input/action_input_parser.lua:108-143`; `settings/player_character/player_character_constants.lua:709-725`) |
| Action | `action_activate`: kind `cryptic_discharge`, `base_ability = true`, consumes at start, `total_time` 1, uninterruptible, `block_weapon_actions = false` (`:23-39`) |
| Metadata | Present: `activation.action_input = "ability_pressed"` (`:42-46`) |
| Charges spent | All current charges, capped at 3: `get_num_ability_charges_to_use` clamps current charges to [min, max] (`extension_systems/ability/player_unit_ability_extension.lua:1574-1599`). One press at 2.7 charges spends 2. |
| Cancellation | None: uninterruptible, consumed at start (`extension_systems/weapon/actions/action_ability_base.lua:25-44`) |

Effect (`extension_systems/ability/actions/action_cryptic_discharge.lua:35-131`):
- Sets `combat_ability.active = true` (`:69`) and procs `on_combat_ability` (`:74-80`).
- Explosion radius by charges spent (`:92-95`): 1 charge → `cryptic_discharge_aoe_electrocution_base` radius 6, 2 → `_base_two` radius 9, 3 → `_base_three` radius 12 (`settings/damage/explosion_templates/player_explosion_templates.lua:255-269`, `:389-400`).
- The explosion deals no damage itself: the attack and impact armor modifiers are all 0 (`settings/damage/damage_profiles/archetypes/cryptic_damage_profile_templates.lua:551-595`). Its value is the on-hit buff `cryptic_discharge_shock`, an electrocution with `duration = stun_duration_base` (2 s) and damage ticks every 0.3-0.8 s (`settings/buff/weapon_buff_templates.lua:2924-2989`; `talent_settings_cryptic.lua:69-97`). The electrocution explosions pass `ignore_cover = true` (`action_cryptic_discharge.lua:95`, `:99`; `utilities/attack/explosion.lua:57`).
- Hordes keyword `cryptic_discharge_ability_always_full_charges_bonus` forces the 3-charge effect (`action_cryptic_discharge.lua:88-89`). It is Hordes-mode only (`settings/buff/hordes_buffs/hordes_legendary_buff_templates/hordes_legendary_cryptic_buff_templates.lua:13-40`).

Talent: `cryptic_discharge_base` (`settings/ability/archetype_talents/talents/cryptic_talents.lua:57-103`). The base talent also adds buff `cryptic_ability_recharge`.

### 2. Discharge, upgraded (`cryptic_discharge`)

Same ability numbers (`cryptic_abilities.lua:88-108`) and same template shape without `base_ability` (`settings/ability/ability_templates/cryptic_discharge.lua:23-38`). Metadata `ability_pressed` is present (`:41-45`). Talent `cryptic_discharge` (`cryptic_talents.lua:104-160`; tree `ui/views/talent_builder_view/layouts/cryptic_tree.lua:1717-1718`).

Effect (`action_cryptic_discharge.lua:96-130`):
- Always uses the 12 m `cryptic_discharge_aoe_electrocution` explosion (`player_explosion_templates.lua:401-404`).
- At ≥2 charges spent it adds a `weapon_malfunction` explosion with radius 30 (`action_cryptic_discharge.lua:121-123`; `player_explosion_templates.lua:270-280`). Its proc applies `MinionState.apply_weapon_malfunction` to hit enemies (`cryptic_buff_templates.lua:772-800`): an anti-gunner effect. This explosion is created without `ignore_cover` (`action_cryptic_discharge.lua:123`), so cover blocks it.
- At 3 charges it adds the `cryptic_discharge_weapon_shock_effect` buff for 15 s: non-killing melee and ranged hits electrocute (`action_cryptic_discharge.lua:125-129`; `cryptic_buff_templates.lua:801-839`).

| Modifier talent | Effect | Source |
|---|---|---|
| `cryptic_discharge_attack_speed_increase` | +0.05 attack speed per charge spent, max 0.15, 15 s | `cryptic_talents.lua:161-193`; `action_cryptic_discharge.lua:101-105`; `cryptic_buff_templates.lua:840-859` |
| `cryptic_discharge_toughness` | 0.25 toughness per charge on use, then 0.01 per hit | `cryptic_talents.lua:194-220`; `action_cryptic_discharge.lua:107-111`; `cryptic_buff_templates.lua:860-874` |
| `cryptic_discharge_generates_arcs` | Arcs to enemies in front (12 m, dot > 0.5), 1 per charge, max 5 | `cryptic_talents.lua:221-239`; `action_cryptic_discharge.lua:113-115`, `:137-187` |

### 3. Precision Stance (`cryptic_precision_stance`)

| | |
|---|---|
| Ability | `cryptic_abilities.lua:109-132`: `max_charges` 3, `resource_cost_per_charge` 50 with `resource_regen_per_second` 1 (50 s per charge), `resource_cost_per_second_while_active = 1` equal to the regen, so net regen is 0 while active (`:118-119`; `player_unit_ability_extension.lua:899-901`, `:1462-1483`), `min_charges_percent_usage_cost = 0.25` (`:131`). Tweak data: `auto_wield_slot = "slot_secondary"`, `buff_to_add = "cryptic_precision_stance_one_charge"` (`:122-125`) |
| Template | `settings/ability/ability_templates/cryptic_precision_stance.lua` |
| Input | `stance_pressed` = `wielded_input_pressed`, buffer 0.5 (`:5-15`). Single press. |
| Action | `action_stance_change`: kind `cryptic_precision_stance_toggle`, consumes at start, `total_time` 0.5 (`:23-36`) |
| Metadata | Present: `activation.action_input = "stance_pressed"` (`:39-43`) |
| **Toggle** | A second press while `combat_ability.active` sets it false, removes the buff and returns without spending anything (`extension_systems/ability/actions/action_cryptic_precision_stance_toggle.lua:34-44`). **Re-queuing the ability cancels the stance.** |
| `can_use_ability` | No `ability_locked_while_active`, so the gate does not stop a re-press. The charge check uses `min_charges_usage_cost or 1`, so it needs ≥1 full charge (`player_unit_ability_extension.lua:654-660`, `:672-678`). |

Activation (`action_cryptic_precision_stance_toggle.lua:46-91`):
- Sets `active` (`:46`) and auto-wields `slot_secondary` (`:50-58`).
- Activation cost is floored to ≥1 charge-percent unit (`:60-62`).
- The tweak data has no `charge_based_buffs_to_add`, so the buff is always `cryptic_precision_stance_one_charge` (`:64-74`, `:84`). Its two- and three-charge clones (`cryptic_buff_templates.lua:568-571`) are unreachable at 1.14.2.
- The 3-charge ammo refund in the buff's stop function (`cryptic_buff_templates.lua:438-442`) never fires for the same reason [INFERENCE: depends on the one-charge buff not tracking ≥3 charges].

Buff `cryptic_precision_stance_one_charge` (`cryptic_buff_templates.lua:359-567`):
- Keywords `cryptic_precision_stance` and `enable_auto_aim`. Spread -0.9 and recoil -0.6 (`:370-377`; `talent_settings_cryptic.lua:98-132`). Weakspot +0.25 (`talent_settings_cryptic.lua:98-132`).
- Drain: 0.1 charge/s, paused while reloading (`:499-513`); 0.01 charge per shot (`:485-493`). Activation costs 0.25.
- **Ends when the resource reaches 0 or when the wielded slot is not `slot_secondary`** (`:515-523`). A bot that switches to melee ends the stance.

| Modifier talent | Effect | Source |
|---|---|---|
| `cryptic_precision_stance_toughness_suppression` | Clears suppression on activation; 0.1 toughness/s while active | `cryptic_talents.lua:318-336`; toggle `:89-91`; buff `:525-529`; settings `:107-109` |
| `cryptic_precision_stance_fire_rate_increased` | +0.15 fire rate, +0.3 after 4 s | `cryptic_talents.lua:337-371`; settings `:110-114` |
| `cryptic_precision_stance_reload_speed_delayed` (base talent buff) | +0.25 reload speed, lingers 5 s | `cryptic_talents.lua:253-255`, `:372-403`; settings `:115-119` |
| `cryptic_precision_stance_damage_on_elite_kill` | +0.05 damage per elite kill, 5 stacks, 10 s | `cryptic_talents.lua:404-431`; settings `:120-124` |
| `cryptic_precision_stance_crit_cleave` | 0.15 → 0.3 crit, 0.3 → 0.6 cleave after 4 s | `cryptic_talents.lua:432-472`; settings `:125-131` |

Talent `cryptic_precision_stance` (`cryptic_talents.lua:240-317`; tree `cryptic_tree.lua:1748-1749`).

### 4. Chordclaw (`cryptic_chordclaw`)

| | |
|---|---|
| Ability | `cryptic_abilities.lua:133-157`: `ability_locked_while_active = true` (`:135`), `can_be_previously_wielded_to = false`, `can_be_wielded_when_depleted = false`, `inventory_item_name = "content/items/weapons/player/melee/transonic_claw_p1_m1"` (`:145`), usage cost 1 (min/max 1), `max_charges` 3, `resource_cost_per_charge` 50 with `resource_regen_per_second` 1 (50 s per charge) |
| Ability template | `settings/ability/ability_templates/cryptic_chordclaw.lua`: `aim_pressed` (wielded pressed, buffer 0), `aim_released` (`wielded_input_hold = false`, window `math.huge`), `block_cancel` (`action_two_pressed`) (`:7-37`). `action_charge`: kind `cryptic_chordclaw_charge`, `minimum_hold_time` 0.075, `stop_input` block_cancel, chain `aim_released` → `action_activate` (`:54-84`). `action_activate`: kind `cryptic_chordclaw`, `total_time` `math.huge`, **no** `consume_ability_usage_cost` (`:85-95`) |
| Metadata | **Absent** |
| Weapon | `settings/equipment/weapon_templates/combat_abilities/cryptic_transonic_claw.lua` |

The ability template alone does nothing for a bot:
- `ActionCrypticChordclawCharge` wields `slot_combat_ability` only when the player carries a luggable (`extension_systems/ability/actions/action_cryptic_chordclaw_charge.lua:17-28`).
- `ActionCrypticChordclaw.start` returns unless `slot_combat_ability` is already wielded. It only drops the luggable and plays voice lines, and never spends a charge (`action_cryptic_chordclaw.lua:23-45`).

For a human, the same F press drives both the ability component and the claw's `wield` input, because both are bound to the `combat_ability_*` raw inputs (`player_character_constants.lua:709-725`).

Claw weapon chain (`cryptic_transonic_claw.lua`):
- Inputs (`:41-116`): `instant_ability_use` = hold released, buffer 0.1 (`:46-55`); `lunge_aim_end` = hold released, buffer 0.6 (`:56-65`); `cancel` = `action_two_pressed` (`:86-95`); `wield` (`:96-104`).
- `action_wield`, 0.21 s (`:331-370`):
  - `instant_ability_use` → `action_instant_use` (the tap path);
  - `action_end` → `lunge_aim_start` → `action_lunge_aim` (the hold path, chain_time 0.2);
  - `cancel` → `action_lunge_aim_cancel` (0.22 s, unwield to previous, no charge spent; `:410-456`).
- `action_lunge_aim`: charge template, `stop_input = "lunge_aim_end"`, `total_time = math.huge`. Chain `lunge_aim_end` → `action_lunge_aim_transition_from_charge` (`:371-409`, clones `:1007-1040`).
- `action_instant_use`: 0.1 s, uninterruptible; on `action_end` it auto-chains into `action_lunge_aim_transition_from_instant` (`:457-487`).
- The transition is kind `cryptic_chordclaw_activation`, 0.1 s. It branches `can_do_lunge` → lunge, else `lunge_attack_start` (`:488-511`).
- The instant path's attack dummy picks big stab, chained stab or horizontal swipe by talent (`:553-581`). The charge path's dummy always picks big stab (`:1028-1039`). Each attack ends in `attack_chain_end` → `action_unwield_to_previous` (`:639-642`).

`can_do_lunge` requires special rule `allow_dash` (`settings/equipment/weapon_action_handler_data.lua:713-722`). No Skitarii talent grants it at 1.14.2 (only a Sisters talent does, `settings/ability/archetype_talents/talents/dauntless_talents.lua:673-676`), so the dash branch (zealot_dash lunge, `cryptic_transonic_claw.lua:512-552`) is dormant. The claw always attacks in place. Without the quick-stab or horizontal-swipe rule the default attack is big stab (`weapon_action_handler_data.lua:774-788`).

Charge and buff (`extension_systems/weapon/actions/action_cryptic_chordclaw_activation.lua:25-65`):
- The weapon activation action spends the charge (`:36`).
- With `cryptic_chordclaw_gives_chordclaw_damage_on_use` it adds the consecutive bonus (`:38-42`).
- It adds buff `cryptic_chordclaw` and sets `combat_ability.active = true` (`:50-64`).
- Rule `cryptic_chordclaw_gives_melee_attacks_speed_and_toughness` (`:44-48`) reads a nonexistent `three_charge_bonus` setting and no talent grants it, so it is dormant.

Buff `cryptic_chordclaw` (`cryptic_buff_templates.lua:875-938`):
- 10 s; keywords `cryptic_chordclaw` and `stun_immune`; +0.3 melee damage, rending ×0.5.
- Hordes keyword: 1 charge back per melee kill (`:889-898`).
- `stop_func` clears `active` (`:923-925`). The buff exits as soon as `slot_combat_ability` is no longer wielded (`:926-937`).

| Modifier talent | Effect | Source |
|---|---|---|
| `cryptic_chordclaw_quick_stab_combo` | Chained stab attack | `cryptic_talents.lua:493-511` |
| `cryptic_chordclaw_horizontal_swipe` | Horizontal swipe attack | `cryptic_talents.lua:512-521` |
| `cryptic_chordclaw_capacitance_restoration` | Claw kill restores 0.25 charge over 5 s | `cryptic_talents.lua:522-544`; `cryptic_buff_templates.lua:939-975`; settings `:154-157` |
| `cryptic_chordclaw_consecutive_bonus` | +0.2 claw damage per use, 3 stacks, 5 s | `cryptic_talents.lua:545-567`; `cryptic_buff_templates.lua:976-992`; settings `:158-162` |

Talent `cryptic_chordclaw` (`cryptic_talents.lua:473-492`; tree `cryptic_tree.lua:241-242`). Catalog: `transonic_claw_p1_m1` has weapon template `cryptic_transonic_claw` (live `http_cache.db` items catalog).

---

## Blitz (`slot_grenade_ability`)

### 5. Servo-skull order, base (`cryptic_servo_skull_order_base`)

| | |
|---|---|
| Ability | `cryptic_abilities.lua:33-66`: `max_charges` 1, `resource_cost_per_charge` = `servo_skull_shooting_base.cooldown` (16) with `resource_regen_per_second` 1, so 16 s per charge. Regen is paused while the skull carries the order buff (`pause_resource_regen_settings`, `:51-65`; `extension_systems/weapon/actions/action_ability_base.lua:41-43`) |
| Template | `settings/ability/ability_templates/cryptic_servo_skull_order_base.lua`: `aim_pressed` with raw `input = "grenade_ability_pressed"`, buffer 0.2 (`:10-20`). `action_companion_start_ability` consumes at start, `total_time` 0.1, `ability_function = "start_order_ability_base"` (`:27-39`). Single press, no aim, no item. |
| Metadata | n/a (grenade component; BetterBots drives blitzes through `grenade_fallback.lua`) |
| Effect | Adds `cryptic_servo_skull_temporary_buff` (8 s, skull shoot cooldown ×0.5, +0.25 damage) to the hacking skull, plus a player dummy buff (`utilities/companion/companion_servo_skull_ability.lua:18-37`; `cryptic_buff_templates.lua:1057-1069`; `talent_settings_cryptic.lua:50-59`). The charge is spent even with no live skull [INFERENCE from the consume-at-start flag, `cryptic_servo_skull_order_base.lua:27-39`]. |

Base talent `cryptic_servo_skull_order` grants this ability with rules `cryptic_servo_skull_hack` and grenade-pickup disable (`cryptic_talents.lua:568-626`). The rule spawns the shooting hacking skull (`utilities/spawn_companions_from_talent.lua:14-41`). The skull shoots on its own; the order is a fire-rate and damage boost.

### 6. Servo-skull order, inactive (`cryptic_servo_skull_order_base_inactive`)

Granted by `cryptic_servo_skull_improved` (`cryptic_talents.lua:627-666`; tree `cryptic_tree.lua:1682-1683`). The ability is a clone with `max_charges = 0` and `ability_template = nil` (`cryptic_abilities.lua:196-198`). The skull instead gets the order buff permanently (`spawn_companions_from_talent.lua:29-40`). That branch sits inside the `cryptic_servo_skull_hack` check (`:16`), and the improved talent carries only `cryptic_servo_skull_improved` and `hack_to_allow_grenades` (`cryptic_talents.lua:652-661`) (unverified: how an improved build keeps the hacking skull).

`can_use_ability` returns true for `max_charges <= 0` (`player_unit_ability_extension.lua:650-652`). Without an explicit hold, BetterBots' grenade fallback would reach profile resolution and log `grenade_unsupported` on each evaluation (`scripts/mods/BetterBots/grenade_fallback.lua:603`, `:630`, `:673-684`); `heuristics_grenade.lua:838-840` holds it first.

### 7. Servo-skull order, full (`cryptic_servo_skull_order`: flamethrower / inject ally)

| | |
|---|---|
| Ability | `cryptic_abilities.lua:15-32`: `max_charges` 3, `only_uses_charges`, stat buff `extra_max_amount_of_grenades`, item `content/items/weapons/player/cryptic_servo_skull_order` (catalog weapon template `cryptic_servo_skull_order_point`) |
| Template | `settings/ability/ability_templates/cryptic_servo_skull_order.lua`. `aim_pressed` raw `grenade_ability_pressed`, buffer 0.2 (`:12-20`); `aim_released` = `grenade_ability_hold` false, buffer 0.1 (`:21-30`); `block_cancel` (`:31-40`). `action_aim`: kind `servo_skull_order_target_finder`, `minimum_hold_time` 0.1, multi-targeting, smart targeting `target_servo_skull_target`, chain `aim_released` → `action_companion_start_ability` (`:58-85`). The start action has `consume_ability_usage_cost = false`, 0.1 s, `start_order_ability` (`:86-95`). |
| Target | Flamethrower: a valid ground position, a skull in `following` state, and enough charges (`companion_servo_skull_ability.lua:266-292`). The charge is spent in `start_flamethrower_ability` unless the keyword `..._uses_no_charge` is present (`:229-264`). Inject ally: a validated ally target (`:39-79`). The target finder ends when the grenade slot is unwielded (`extension_systems/ability/actions/action_servo_skull_order_target_finder.lua:12-30`). |
| Weapon | `settings/equipment/weapon_templates/grenades/cryptic_servo_skull_order_point.lua`: wield 0.25 → aim; order 0.6 → unwield (`:129-180`, `:204-242`) |
| Talents | `cryptic_flamethrower` (`cryptic_talents.lua:667-707`, passive `servo_skull_extra_grenade` +2 charges, `talent_settings_cryptic.lua:66-68`); `cryptic_servo_skull_inject_ally` modifier (`:708-776`). Tree `cryptic_tree.lua:217-218`, `:1629-1630`. Spawned skull variants: `spawn_companions_from_talent.lua:43-63`. |
| Inject target | Only a knocked-down, netted or hogtied ally that is not ledge hanging and not already being assisted (`companion_servo_skull_ability.lua:328-389`; `utilities/attack/player_unit_status.lua:34-39`), within 25 m (`companion_servo_skull_settings.lua:21`; `smart_targeting_templates.lua:562-590`). The skull then force-assists the ally (`extension_systems/behavior/nodes/actions/bt_inject_syringe.lua:44-57`, `:192-215`). |
| BetterBots | Driven by `servo_skull_order.lua` (#113) on `grenade_ability_action` without a slot wield; the grenade fallback holds the template (`cryptic_servo_skull_order_dedicated_path`). Inject: the smart-targeting hook seeds the chosen ally. Flamer: the bot aims the pitch whose 5-step cast (`multi_targeting_action_module.lua:52-61`; `weapon/actions/utilities/ballistic_raycast.lua:9-38`) lands on the enemy. Rules in `skitarii-tactics.md`. Setting `enable_servo_skull_order`. |

### 8. Force field (`cryptic_force_field`)

| | |
|---|---|
| Ability | `cryptic_abilities.lua:158-181`: `inventory_item_reference = "content/items/generic/cryptic_force_field"` (a generic item with no weapon template in the catalog), tweak `buff_to_add = "cryptic_grenade_ability_force_field_active"`, `resource_cost_per_charge` 75 with `resource_regen_per_second` 1 (75 s per charge), `max_charges` 3 |
| Template | `settings/ability/ability_templates/cryptic_force_field.lua`: `aim_pressed` raw `grenade_ability_pressed`, buffer 0.1 (`:8-18`). `action_activate`: consumes at start, kind `activate_force_shield`, total = duration 8 s (`:26-40`); `action_activate_increased_duration`, 12 s, with the duration talent (`:41-55`). Single press, no aim, no slot wield. |
| Effect | Spawns a personal shield around the player and explodes on start (radius = `force_field.range` 5, `player_explosion_templates.lua:281-301`) (`extension_systems/ability/actions/action_activate_force_shield.lua:49-84`). With the talent it explodes again at half time (`:62-64`, `:86-95`). On finish it explodes and optionally leaves fire liquid (`:103-141`). Cancelled if warp-grabbed or consumed (`:97-100`). |
| Buff | `cryptic_grenade_ability_force_field_active`: `suppression_immune`, `count_as_dodge_vs_ranged`; with the talent, health damage per hit is capped at 50 (`cryptic_buff_templates.lua:1244-1287`) |
| Dormant | `_consume_ability_usage_cost` would draw combat capacitance when empty via `action_settings.capacitance_cost_when_empty`, which the template never sets (`action_activate_force_shield.lua:26-28`, `:35-47`) |
| Talents | `cryptic_grenade_ability_force_field` (`cryptic_talents.lua:777-827`, rule `disable_companion` `:819-826`: **no skull**); duration 8 → 12 s (`:828-851`); damage limit (`:852-871`); arcs (`:872-887`); capacitance restore 0.025/attack, max 0.75 (`:888-915`); +1 charge (`cryptic_buff_templates.lua:1288-1294`; `talent_settings_cryptic.lua:182-184`). Tree `cryptic_tree.lua:187-188`. |

### 9. Arc grenade (`arc_grenade`)

| | |
|---|---|
| Ability | `cryptic_abilities.lua:182-193`: `inventory_item_name = "content/items/weapons/player/grenade_arc"`, `only_uses_charges`, `max_charges` = 3 |
| Weapon | `settings/equipment/weapon_templates/grenades/arc_grenade.lua:5` uses `grenade_weapon_template_generator("grenade_ability")`, the same generator as frag, Arbites and tox grenades; wield 0.5 s (`:10`). Standard `aim_hold` → `aim_released` throw. |
| Explosion | Radius 10, chain-lightning arcs with `max_targets` 4 (`settings/damage/explosion_templates/player_grenade_explosion_templates.lua:484-512`, `:13-20`; `talent_settings_cryptic.lua:185-193`). Arc targets go first to Crushers, armored hounds, Ragers and Maulers, then other elites, then the rest (`:545-557`). |
| Talents | `cryptic_grenade_ability_arc_grenade` (`cryptic_talents.lua:916-956`, rules `disable_companion` and `hack_to_allow_grenades` `:942-951`: **no skull**); arc weapon malfunction (`:957-979`); brittleness (`:980-1010`). Tree `cryptic_tree.lua:1653-1654`. |

---

## Servo-skull companion

- Spawned by `SpawnCompanionsFromTalent.cryptic_spawn_companions_from_talent`, after the archetype companion loop (`extension_systems/companion_spawner/companion_spawner_extension.lua:131-146`; `utilities/spawn_companions_from_talent.lua:10-64`).
- `should_have_companion` is true while `companion_breed` is set and the `disable_companion` rule is absent (`companion_spawner_extension.lua:315-333`). Force field and arc grenade builds carry `disable_companion` and have no skull.
- Player double-tag on an enemy resolves to `servo_skull_enemy_companion_target` for Skitarii (`settings/smart_tag/double_tag/cryptic_double_tag_settings.lua:4-38`). That tag sets the skull's whistle target (`settings/smart_tag/double_tag/cryptic_double_tag_templates.lua:74-152`; `companion_servo_skull_ability.lua:492-520`).
- With `cryptic_servo_skull_improved_tagging` (`cryptic_talents.lua:23-31`) the tag consumes up to 0.25 combat-ability charge. Validation requires a following skull and ≥0.25 combat charge, and rejects non-aggroed daemonhosts (`companion_servo_skull_ability.lua:522-571`; `talent_settings_cryptic.lua:60-65`).
- The Arbites template `enemy_companion_target` only barks a dog effect on companions that have a companion-tag manager (`adamant_double_tag_templates.lua:25-84`).

---

## BetterBots mapping and classification

### Current routing

| Variant | Path today | Code | Result today |
|---|---|---|---|
| `cryptic_discharge_base`, `cryptic_discharge` | Template path: native metadata resolves. Category `enable_shouts`, team cooldown `aoe_shout`, revive-defensive. Dedicated charge-banking heuristic. | `meta_data.lua:144-151`; `combat_ability_identity.lua`; `team_cooldown.lua`; `heuristics_skitarii.lua:166-218`; charges from `heuristics_context.lua:625-630` | Banks for 3 charges outside emergencies and ally-interaction cover; the upgraded version also fires its malfunction at ≥2 charges against ranged groups; keystone rules for Overload, Dissector and Redline (#38) |
| `cryptic_precision_stance` | Template path, category `enable_stances`. Dedicated heuristic; unconditional queue guard while `combat_ability.active`; ranged target-type retention while active | `ability_queue.lua:330-385`; `heuristics_skitarii.lua:220-251`; `target_type_hysteresis.lua:867-924` | Fires against ranged targets (counting aggroed ranged enemies within 30 m); not re-pressed while running (logged `stance_active`) except the idle toggle-off after 3 s with no target and no enemy within 30 m (logged `stance_toggle_off_idle`); the bot keeps its ranged slot unless an enemy is inside the immediate-melee-pressure distance |
| `cryptic_chordclaw` | Item path despite its template (`ITEM_DRIVEN_TEMPLATES`): `wield` → `instant_ability_use`, rotating to `lunge_aim_end`; gated by `enable_chordclaw` | `combat_ability_identity.lua:76-80`; `ability_queue.lua:113-118`; `item_fallback.lua:494`; `item_profiles.lua:19-23`, `:90-111`, `:152`; `heuristics_skitarii.lua:253-285` | Strikes elites, specials and monsters within 3 m, or in a low-toughness melee emergency; sequence weapon-switch lock until the charge is spent |
| `cryptic_servo_skull_order_base` | `grenade_fallback.lua`: one-press `grenade_ability_action` profile, completes on the charge event; gated by `enable_servo_skull_order` | `grenade_profiles.lua:71-82`; `heuristics_grenade.lua:919-942`; `settings.lua:76`, `:102` | Fires when the hacking skull is alive and not hacking, and `num_nearby >= 2`, an elite/special is targeted, or a monster is targeted |
| `cryptic_servo_skull_order_base_inactive` | Explicit hold heuristic | `heuristics_grenade.lua:952-954` | Held as `cryptic_servo_skull_order_inactive_passive`; no `grenade_unsupported` noise |
| `cryptic_servo_skull_order` | `servo_skull_order.lua`: `aim_pressed` / `aim_released` on `grenade_ability_action`; ally seeded through `smart_targeting.lua`, flamer pitch from a cast replay; the grenade fallback holds it (`cryptic_servo_skull_order_dedicated_path`); gated by `enable_servo_skull_order` | `servo_skull_order.lua`; `smart_targeting.lua` `seed_target_unit`; `heuristics_grenade.lua:944-946`; `settings.lua:77`, `:102` | Sends the inject skull to the nearest knocked-down, netted or hogtied ally within 25 m; otherwise, with `cryptic_flamethrower`, the flamer skull at a horde (5+), elite/special or monster 3-11 m away, keeping one charge for an inject |
| `cryptic_force_field` | `grenade_fallback.lua`: one-press `grenade_ability_action` profile | `grenade_profiles.lua:71-78`; `heuristics_grenade.lua:886-917` | Fires on ranged pressure, low toughness when surrounded, or to cover an interacting ally; blocked while the previous shield (8 s / 12 s) is still up |
| `arc_grenade` | `grenade_fallback.lua`: standard aim/throw profile | `grenade_profiles.lua:69-70`; `heuristics_grenade.lua:863-884` | Fires into hordes (6+) or at 2+ elites; blocked in melee range |
| Companion tag | `companion_tag.lua` places the Arbites `enemy_companion_target` order only for `adamant` bots (`companion_tag.lua:25`, `:106-125`, update guard `:290-308`); `ping_system.lua` asks the same check before deferring a ping | `update_dispatcher.lua:98`; `bootstrap.lua:790` wires `commands_companion` into `PingSystem.init` | With the skull tag off, Skitarii bots with a live skull skip the companion tag (logged `companion_tag:wrong_archetype`) and normal-ping instead; with opt-in `enable_servo_skull_tag` (default off, needs `enable_pinging`) they double-tag elites, specials and monsters with `servo_skull_enemy_companion_target` (logged `servo-skull-tagged`) |

### Classification

| Variant | Class | What it needs |
|---|---|---|
| `cryptic_discharge_base` | supported | Native metadata, charge-banking heuristic, `enable_shouts`, `aoe_shout` team cooldown, revive-defensive. Done. |
| `cryptic_discharge` | supported | Same, plus the ≥2-charge anti-ranged malfunction rule. Done. |
| `cryptic_precision_stance` | supported | Native metadata, active guard (bug fix), dedicated heuristic and ranged target-type retention while active. Done. Validated in game 2026-12-03 (5/5, re-press guard held 8 times); no shipped template. |
| `cryptic_chordclaw` | supported | Template-bearing ability routed to `ItemFallback`: `wield` (raw `combat_ability_pressed`) → `instant_ability_use`, fallback `lunge_aim_end`, sequence weapon-switch lock until the charge event. Done. |
| `cryptic_servo_skull_order_base` | supported | Grenade component profile `{component = "grenade_ability_action", aim_input = "aim_pressed"}` and a heuristic that requires a live skull. Done. Validated in game 2026-12-03 (4 consumed). |
| `cryptic_servo_skull_order_base_inactive` | intentionally-unsupported | No template and no charges; its effect is a permanent passive skull buff. Explicit hold heuristic. Done. |
| `cryptic_servo_skull_order` (flamethrower / inject ally) | supported | Dedicated module: hold/release on `grenade_ability_action`, ally seeding, flamer pitch solver, release only after the engine's target components confirm, charge-event completion. A low-toughness ally that is still standing cannot be targeted (engine validator). Flamer validated in game 2026-12-03 (5 orders, engine landing error 0.0-0.1 m; a `too_close` cancel left no aim stuck); inject ally not yet seen in game. |
| `cryptic_force_field` | supported | Grenade component profile (single `aim_pressed`, consumed at start) and a defensive heuristic. Done. |
| `arc_grenade` | supported | Standard generator throw profile (`DEFAULT_THROW_DELAY_S`) and a horde/elite heuristic. Done. |

## Dormant / Hordes-only content at 1.14.2

- `allow_dash` (claw dash branch): no Skitarii talent grants it (`weapon_action_handler_data.lua:713-722`).
- `cryptic_chordclaw_gives_melee_attacks_speed_and_toughness`: setting is missing (`action_cryptic_chordclaw_activation.lua:44-48`).
- Precision Stance charge-scaled buffs and the ≥3-charge ammo refund: tweak table not set (`action_cryptic_precision_stance_toggle.lua:64-74`).
- Force field `capacitance_cost_when_empty`: not set on the action (`action_activate_force_shield.lua:26-28`).
- Hordes-only keywords: always-full discharge, elite-hit stance extension, claw kill restores charge (`hordes_legendary_cryptic_buff_templates.lua:13-40`; `action_cryptic_discharge.lua:88-89`; `cryptic_buff_templates.lua:476-483`, `:889-898`).

## Sources (decompiled, `7c1725139`)

- `settings/archetype/archetypes/cryptic_archetype.lua`
- `settings/ability/player_abilities/abilities/cryptic_abilities.lua`
- `settings/ability/ability_templates/cryptic_{discharge_base,discharge,precision_stance,chordclaw,force_field,servo_skull_order_base,servo_skull_order}.lua`
- `settings/ability/archetype_talents/talents/cryptic_talents.lua`
- `settings/talent/talent_settings_cryptic.lua`
- `settings/buff/archetype_buff_templates/cryptic_buff_templates.lua`
- `settings/buff/weapon_buff_templates.lua`
- `settings/equipment/weapon_templates/combat_abilities/cryptic_transonic_claw.lua`
- `settings/equipment/weapon_templates/grenades/{arc_grenade,cryptic_servo_skull_order_point}.lua`
- `settings/equipment/weapon_action_handler_data.lua`
- `extension_systems/ability/actions/action_cryptic_{discharge,precision_stance_toggle,chordclaw,chordclaw_charge}.lua`
- `extension_systems/ability/actions/action_activate_force_shield.lua`
- `extension_systems/ability/actions/action_servo_skull_order_target_finder.lua`
- `extension_systems/weapon/actions/action_cryptic_chordclaw_activation.lua`
- `extension_systems/ability/player_unit_ability_extension.lua`
- `extension_systems/companion_spawner/companion_spawner_extension.lua`
- `utilities/spawn_companions_from_talent.lua`
- `utilities/companion/companion_servo_skull_ability.lua`
- `settings/damage/explosion_templates/player_explosion_templates.lua`
- `settings/damage/explosion_templates/player_grenade_explosion_templates.lua`
- `settings/damage/damage_profiles/archetypes/cryptic_damage_profile_templates.lua`
- `settings/smart_tag/double_tag/cryptic_double_tag_{settings,templates}.lua`
- `settings/bot_profiles/ingame_bot_profiles.lua`
- `ui/views/talent_builder_view/layouts/cryptic_tree.lua`

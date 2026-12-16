# Hive Scum (Internal: `broker`)

> Last updated: 2026-12-11 | Source: Darktide decompiled v1.14.2 (`Darktide-Source-Code` `7c1725139`). Paths below are relative to `scripts/` in that repo unless they start with `scripts/mods/BetterBots/`.

## Overview

The Hive Scum is a DLC class (released December 2, 2025) built around high mobility, close-range aggression, and chemical enhancement. Internal archetype name is `broker`. Base stats: 150 HP, 100 Toughness (5/s regen, 3s delay), 10% base crit chance, 3 base stamina (`settings/archetype/archetypes/broker_archetype.lua:25`, `:33`; `settings/toughness/archetype_toughness_templates.lua:130-148`; `settings/stamina/archetype_stamina_templates.lua:47-48`). Toughness recovery on melee kill: 5%. Toughness damage is halved while sliding.

The class has three playstyle paths: **Gunslinger** (ranged-focused), **Ruffian** (melee/mobility-focused), and **Chemist/Anarchist** (toxin/stimm-focused). A unique secondary system, the **Stimm Lab**, allows customizing the Cartel Special stimm with stat buffs.

Base talents with no talent picks (`settings/archetype/archetypes/broker_archetype.lua:62-80`): Desperado (`broker_ability_focus`) in `slot_combat_ability`, Blinder (`broker_blitz_flash_grenade`) in `slot_grenade_ability`, Gunslinger aura, plus `broker_passive_improved_sprint_dodge` and `broker_stimm_description_talent`. The vanilla in-game bot profiles `bot_broker_ma`..`bot_broker_fc` ship `talents = {}` (`settings/bot_profiles/ingame_bot_profiles.lua:997-1194`, e.g. line 1028), so an untalented Hive Scum bot runs exactly Desperado + Blinder and has no Cartel Special.

### 1.13 and 1.14 engine changes that touch every Hive Scum ability

Diffed against 1.11.6 (`0f4a44bc2`) for 1.13 and against 1.13.4 (`e46b8926c`) for 1.14:
- Ability definitions dropped `ability_type`. Charges are now a resource: `usage_cost_type = "charges"`, `resource_regen_per_second = 1`, `resource_cost_per_charge = <cooldown>` (`settings/ability/player_abilities/abilities/broker_abilities.lua:12-18`, `:40-46`, `:68-75`, `:98-101`, `:138-163`). One resource unit is one second of recharge.
- 1.14.0 removed the leftover `cooldown` field (and the Cartel Special's `cooldown_lerp_func`) and renamed `pause_cooldown_settings` to `pause_resource_regen_settings` (`broker_abilities.lua:22`, `:50`, `:79`, `:105`, `:167`). Recharge time is `resource_cost_per_charge / resource_regen_per_second`; every Hive Scum ability regenerates 1 per second. The talent settings still call the cost `cooldown` (`talent_settings_broker.lua:121`, `:143`, `:174`).
- Template actions renamed `use_ability_charge` / `use_charge_at_start` to `consume_ability_usage_cost` / `consume_usage_cost_at_start` (`settings/ability/ability_templates/broker_focus.lua:32-33`, `broker_punk_rage.lua:33-34`, `settings/equipment/weapon_templates/combat_abilities/broker_stimm_field.lua:107`). BetterBots hooks the new `PlayerUnitAbilityExtension.consume_ability_usage_cost` (installed at `scripts/mods/BetterBots/BetterBots.lua:826-849`; handler `scripts/mods/BetterBots/charge_tracker.lua:31-36`).
- `stance_pressed` (both stances) and the Stimm Field `ability_pressed` now read `input_alias = "wielded_input_pressed"` instead of `combat_ability_pressed`. Bots queue action inputs by name with `bot_queue_action_input`, so the alias does not matter to them; the action input names are unchanged.
- Per-template `combat_ability` / `grenade_ability` chain inputs and per-template `action_unwield` are gone. Slots switch through the shared `wield` input with the slot's pressed input as raw input (`settings/equipment/weapon_templates/base_template_settings.lua:97-133`, `:341-376`; `settings/player_character/player_character_constants.lua:709-742`).
- Blinder moved from `inventory_item_name` to `inventory_item_reference` and throws from the current weapon (see Blitz below).
- Rampage melee power dropped from +50% to +35% (`settings/talent/talent_settings_broker.lua:161`).

---

## Combat Ability (F key)

Three mutually exclusive combat abilities in `slot_combat_ability`.

### 1. Desperado (internal: `broker_ability_focus`; formerly: Enhanced Desperado)

| Field | Value | Source |
|---|---|---|
| Ability names | `broker_ability_focus` / `broker_ability_focus_improved` | `broker_abilities.lua:7-62` |
| Template | `broker_focus` (both variants) | `broker_abilities.lua:9`, `:37` |
| Buff applied | `broker_focus_stance` / `broker_focus_stance_improved` | `broker_abilities.lua:15`, `:43`; `settings/buff/archetype_buff_templates/broker_buff_templates.lua:310`, `:454` |
| Action input | `stance_pressed` (buffer 0.5 s), hierarchy `transition = "stay"` | `broker_focus.lua:8-24` |
| Action | `action_stance_change`, `kind = "stance_change"`, `total_time = 1`, `uninterruptible`, `stop_current_action = true` | `broker_focus.lua:26-50` |
| Cost | charge consumed at action start | `broker_focus.lua:32-33` |
| `ability_meta_data` | Yes, vanilla: `activation.action_input = "stance_pressed"` | `broker_focus.lua:53-57` |
| Recharge | cost 45 per charge at 1 per second (45 s); regen paused while `broker_focus_stance` is active | `talent_settings_broker.lua:121`; `broker_abilities.lua:12`, `:18`, `:22-33` |
| Charges | 1 | `talent_settings_broker.lua:131` |
| Duration | 10 s. With Enhanced Desperado only, each close-range ranged kill pushes the end back by 1 s, never past a full 10 s remaining; the gain per kill is divided by 5 for each 20 s since activation | `talent_settings_broker.lua:125-129`; `broker_buff_templates.lua:234-258`, `:318` |
| Required weapon | Ranged in `slot_primary` or `slot_secondary`, enforced by `can_use_ability` | `broker_abilities.lua:11`; `extension_systems/ability/player_unit_ability_extension.lua:682-692` |
| Auto-wield | `slot_secondary` | `broker_focus.lua:30` |

**What it does:**
- Refills toughness on activation (`refill_toughness = true`, `broker_focus.lua:36`)
- Grants **suppression immunity** and **counts as dodge vs ranged** (`broker_buff_templates.lua:345-349`)
- Free ammo: moves clip to reserve, fills clip to max, reloads don't consume ammo during stance
- +20% sprint movement speed, 0% sprint stamina cost (`talent_settings_broker.lua:139-140`; `broker_buff_templates.lua:324-327`)
- FOV widens (1.1x multiplier, lerps back over duration)

**Improved variant, Enhanced Desperado** (`broker_ability_focus_improved`): Adds enemy outlines within close range, highlighting targets. Its special rule `broker_focus_improved` gates every kill effect of the stance: the duration extension above, the `sub_2` damage stacks and the `sub_3` refund (`broker_buff_templates.lua:246-249`, `:389`).

**Talent modifiers (sub-nodes):**
- `broker_ability_focus_noclip`: Disables minion collision during sprint and dodge while in Focus (`broker_buff_templates.lua:350-356`)
- `broker_ability_focus_sub_2`: +15% ranged rending during Focus; with Enhanced Desperado, close-range ranged kills grant stacking ranged damage (+3% per stack, 5 stacks, 3 s; `broker_buff_templates.lua:456-469`)
- `broker_ability_focus_sub_3`: With Enhanced Desperado, close-range kills restore recharge (0.5 s base, 1 s for elites and specials, max 5 s total; `talent_settings_broker.lua:122-124`; `broker_buff_templates.lua:280-302`)

**BetterBots path (1.14.2):** Tier 1. `ability_queue.lua` resolves the vanilla `ability_meta_data` through `meta_data.lua` `resolve()` (`scripts/mods/BetterBots/meta_data.lua:144-151`; no override, `META_DATA_OVERRIDES` covers only Veteran at `:87-106`) and queues `stance_pressed` on `combat_ability_action` (`scripts/mods/BetterBots/ability_queue.lua:539`). Heuristic: `_can_activate_broker_focus` (`scripts/mods/BetterBots/heuristics_hive_scum.lua:28-43`) with per-preset thresholds `BROKER_FOCUS_THRESHOLDS` (`:6-11`), registered under template key `broker_focus` (`:85-92`) and merged by the dispatcher (`scripts/mods/BetterBots/heuristics.lua:491`, `:499`, lookup `:223-229`). Category gate: `enable_stances` (`scripts/mods/BetterBots/settings.lua:15-23`; `scripts/mods/BetterBots/combat_ability_identity.lua:36`). Input name, template name and charge semantics match 1.14.2. Validated in game 2026-12-03: 9/9 activations consumed a charge (`docs/dev/validation-tracker.md`, run `2026-12-03-tower-autopilot-dlc-classes`). Since v2.0 the `broker_desperado` and `broker_vulture` templates carry Desperado (`broker_ability_focus_improved`).

---

### 2. Rampage! (internal: `broker_ability_punk_rage`; formerly: Rampage)

| Field | Value | Source |
|---|---|---|
| Ability name | `broker_ability_punk_rage` | `broker_abilities.lua:63-91` |
| Template | `broker_punk_rage` (not `broker_rage`) | `broker_abilities.lua:65` |
| Buff applied | `broker_punk_rage_stance` | `broker_abilities.lua:72`; `broker_buff_templates.lua:550` |
| Action input | `stance_pressed` (buffer 0.5 s), hierarchy `transition = "stay"` | `broker_punk_rage.lua:8-24` |
| Action | `action_stance_change`, `kind = "stance_change"`, `total_time = 1`, `uninterruptible` | `broker_punk_rage.lua:26-43` |
| Cost | charge consumed at action start | `broker_punk_rage.lua:33-34` |
| `ability_meta_data` | Yes, vanilla: `activation.action_input = "stance_pressed"` | `broker_punk_rage.lua:46-50` |
| Recharge | cost 30 per charge at 1 per second (30 s); regen paused while `broker_punk_rage_stance` is active | `talent_settings_broker.lua:143`; `broker_abilities.lua:68`, `:75`, `:79-90` |
| Charges | 1 | `talent_settings_broker.lua:149` |
| Duration | 10 s. Each melee hit pushes the end back by 0.3 s, never past a full 10 s remaining; the gain per hit is halved for each 20 s since activation | `talent_settings_broker.lua:154-157`; `broker_buff_templates.lua:234-244`, `:561`, `:674-692` |
| Required weapon | `"melee"` (declared; `can_use_ability` only enforces `"ranged"`) | `broker_abilities.lua:67`; `player_unit_ability_extension.lua:682-692` |
| Auto-wield | `slot_primary` | `broker_punk_rage.lua:31` |

**What it does:**
- Refills toughness on activation (`broker_punk_rage.lua:37`)
- Grants **stun immunity** and **slowdown immunity** (`broker_buff_templates.lua:598-602`)
- +35% melee power level (was +50% before 1.13), +20% melee attack speed, 25% damage reduction (`talent_settings_broker.lua:153`, `:160-161`; `broker_buff_templates.lua:577-581`)
- Exhaustion after Rage is disabled (`use_exhaust = false`, `talent_settings_broker.lua:168`)
- FOV effect (1.1x multiplier) and screen rage visual effect

**Talent modifiers (sub-nodes):**
- `broker_ability_punk_rage_sub_1`: After 50% of Rage duration, heavy attacks gain +25% melee rending (`talent_settings_broker.lua:152`, `:165`)
- `broker_ability_punk_rage_sub_2`: +50% cleave (hit mass), plus ramping melee power (+2.5% per second, stacking)
- `broker_ability_punk_rage_sub_3`: On activation and again when Rage ends (`use_exhaust = false`), shout in 4.5m radius that heavy-staggers enemies not already staggered (2.5 s) and reduces enemy melee attack speed by 50% for 5s (`talent_settings_broker.lua:147-148`, `:163`; `broker_buff_templates.lua:479-532`, `:632-636`, `:711-719`; `settings/ability/shout_target_templates.lua:35-50`)
- `broker_ability_punk_rage_sub_4`: Hitting elites, specials, monsters or captains (since 1.14 also `cultist_captain`) extends duration by 1s instead of 0.3s, and the per-hit halving starts after 30s instead of 20s (`talent_settings_broker.lua:166-167`; `broker_buff_templates.lua:681-688`)

**BetterBots path (1.14.2):** Tier 1, same queue path as Desperado. Heuristic: `_can_activate_broker_rage` (`heuristics_hive_scum.lua:45-66`) with per-preset thresholds `BROKER_RAGE_THRESHOLDS` (`:13-18`), registered under template key `broker_punk_rage` (`:87`, `:91`). Category gate: `enable_stances` (`settings.lua:21`; `combat_ability_identity.lua:37`). Rule names keep the short `broker_rage_*` prefix; only the template key matters for dispatch. Matches 1.14.2. Validated in game 2026-12-03: 9/9 and 8 activations in two runs.

---

### 3. Stimm Supply (internal: `broker_ability_stimm_field`; formerly: Stimm Field)

| Field | Value | Source |
|---|---|---|
| Ability name | `broker_ability_stimm_field` | `broker_abilities.lua:92-131` |
| Template | None: no `ability_template`, so `combat_ability_action.template_name` stays `"none"` | `broker_abilities.lua:92-101`; `player_unit_ability_extension.lua:278-302` |
| Item | `content/items/weapons/player/broker_stimm_field_crate` → weapon template `broker_stimm_field` (backend catalog) | `broker_abilities.lua:97` |
| Deployable | `broker_stimm_field_crate` → proximity job `ProximityBrokerStimmField` | `settings/equipment/weapon_templates/combat_abilities/broker_stimm_field.lua:119`; `settings/deployables/templates/broker_stimm_field_crate.lua` |
| Buff applied | `syringe_broker_buff_stimm_field` | `talent_settings_broker.lua:171` |
| Recharge | cost 60 per charge at 1 per second (60 s); regen paused while the owner's `ProximityBrokerStimmField` job exists | `talent_settings_broker.lua:174`; `broker_abilities.lua:98`, `:101`, `:105-130` |
| Charges | 1; `can_be_wielded_when_depleted = false` | `talent_settings_broker.lua:182`; `broker_abilities.lua:95` |
| Field | 3 m radius, 20 s lifetime, 50% corruption heal per 0.25 s tick | `talent_settings_broker.lua:175`, `:180-183` |
| Ability group | `broker_stimm_field` | `broker_abilities.lua:93` |

**Weapon template action chain** (`broker_stimm_field.lua`):
- Inputs: `ability_pressed` (buffer 0.2 s, `:12-20`), `ability_released` (`dont_queue`, `:21-25`), `unwield_to_previous` (`dont_queue`, `:26-30`), `wield` (`:31-39`), plus base inputs (`:42`).
- Hierarchy: `ability_pressed` → {`wield`, `ability_released`}; `ability_released` → {`wield`, `unwield_to_previous`} (`:44-79`).
- `action_wield`: `start_input = "ability_pressed"`, `total_time = 0`, auto-chains `ability_released` on `action_end` (`:81-101`).
- `action_release`: `kind = "place_deployable"`, `place_time = 0.54`, `try_until_placed`, `consume_ability_usage_cost`, `pause_ability_cooldown`, places 2 m ahead with `force_place`; auto-chains `unwield_to_previous` on `deployable_placed`; `wield` chain still allowed (`:102-136`).

**What it does:**
- Deploys a proximity field that heals corruption for allies inside
- When deployed, it spends the owner's Cartel Special charge (if the owner has `pocketable_ability`) to add the Stimm Lab buffs to the field; with no charge left it skips them. If the owner instead carries a pickup stimm in `slot_pocketable_small`, the field adds that stimm's `_stimm_field` buff and unequips the stimm (`extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field.lua:63-103`; `talent_settings_broker.lua:172-173`)
- Since 1.14 the field and the owner's own syringe no longer stack: a unit holding both `syringe_broker_buff` and `syringe_broker_buff_stimm_field`, or several overlapping fields, gets each Stimm Lab stat once at the higher tier (`broker_buff_templates.lua:4212-4261`)

**Talent modifiers (sub-nodes):**
- `broker_ability_stimm_field_sub_1`: Reduced field lifetime to 5s, but 15s linger effect on allies who leave (`talent_settings_broker.lua:187-188`)
- `broker_ability_stimm_field_sub_2`: Field applies Chem Toxin stacks to enemies inside (special rule `broker_stimm_field_explode`, `broker_talents.lua:566-569`)
- `broker_ability_stimm_field_sub_3`: When the Cartel Special regains a charge, or a syringe enters `slot_pocketable_small`, Stimm Supply's charge is fully restored (`broker_buff_templates.lua:3821-3862`)

**BetterBots path (1.14.2):** Tier 3 item fallback. `ability_queue.lua` sees `template_name == "none"` and hands off to `item_fallback.lua` (`scripts/mods/BetterBots/ability_queue.lua:118-185`). The fallback wields `slot_combat_ability` with `wield` + raw `combat_ability_pressed` (`scripts/mods/BetterBots/item_fallback.lua:24-28`), then runs the `press_release` profile (`ability_pressed` → `ability_released` after 0.6 s → `unwield_to_previous` after 0.7 s; `scripts/mods/BetterBots/item_profiles.lua:41-49`), pinned by `ITEM_PROFILE_ORDER_BY_ABILITY.broker_ability_stimm_field` (`item_profiles.lua:151`). Heuristic: `_can_activate_stimm_field` (`heuristics_hive_scum.lua:68-82`) with per-preset thresholds `STIMM_FIELD_THRESHOLDS` (`:21-26`), item keys `:93-98`; dispatcher `heuristics.lua:348-359`. Gate: `enable_deployables` (`settings.lua:52-61`). Input names match 1.14.2. The ability is in `LOCK_WEAPON_SWITCH_DURING_ITEM_SEQUENCE` (`item_profiles.lua:9-30`), like force field and drone, so a BT weapon switch or `bot_left_node` stop cannot cancel `action_release` inside its 0.54 s place window; the lock releases once the charge is confirmed, leaving the engine's own `deployable_placed` → `unwield_to_previous` exit free. Validated in game 2026-12-03: 10/10 and 12/12 casts queued and consumed in two runs, all through testing-preset overrides of `stimm_hold`; the balanced-preset rule has not fired in game yet. The vanilla teardown crash with a lingering field is guarded unconditionally by `airlock_guard.lua` (`docs/dev/known-issues.md` item 4).

---

## Cartel Special Stimm (Pocketable Ability)

| Field | Value | Source |
|---|---|---|
| Ability name | `broker_ability_syringe` (talent `broker_syringe`) | `broker_abilities.lua:132-179`; `broker_talents.lua:586-595` |
| Ability type / slot | `pocketable_ability` in `slot_pocketable_small` (the definition no longer carries `ability_type`; the slot comes from the talent) | `broker_archetype.lua:80-85`; `player_character_constants.lua:778` |
| Granted when | At least one Stimm Lab node is selected | `broker_archetype.lua:86-98` |
| Item | `content/items/pocketable/syringe_broker_pocketable` → template `syringe_broker_pocketable` | `broker_abilities.lua:137`; `settings/equipment/weapon_templates/pocketables/syringe_broker_pocketable.lua` |
| Recharge | resource cost 15 (min) to 75 (max) per charge at 1 per second, lerped by Stimm Lab points spent; 0 with no points | `broker_abilities.lua:139`, `:142-163` |
| Charges | 1 | `broker_abilities.lua:138` |
| Buff applied | `syringe_broker_buff`; regen paused while it is active | `syringe_broker_pocketable.lua:6`; `broker_abilities.lua:167-178`; `broker_buff_templates.lua:4082` |
| Use | `auto_use = true`: `use_self` fires on wield without a press; `action_use_self` `use_time = 0.8`, `total_time = 1.9`, consumes the ability charge, item stays in the slot (`consume_on_use = false`) | `syringe_broker_pocketable.lua:27-33`; `settings/equipment/weapon_templates/weapon_template_generators/syringe_pocketable_weapon_template_generator.lua:15-23`, `:153-198` |

**What it does:**
- Personal stimm injection with customizable effects via the Stimm Lab talent tree
- Recharge scales via `resource_cost_per_charge_lerp_func` (was `cooldown_lerp_func` before 1.14): lerps between 15 s and 75 s based on (points_spent - 1) / (max_points - 1)

**Stimm Lab categories:**
- **Celerity** (5 main tiers + 2 branches at tier 5): Attack speed (+4% per tier), wield speed (+25% tiers 1-2), stamina cost reduction (tiers 2-4: -15%/-15%/-20%), stun/slowdown immunity at tier 5a. Branches: 5b = +30% reload speed/-50% recoil, 5c = +10% move speed/+10% dodge distance/+10% dodge speed/-10% dodge cooldown
- **Combat** (3 shared tiers + 3 branches of 2 tiers each): Power level (+4% per tier, all nodes). Branch A: tiers 4a/5a add finesse (+10%/+25%). Branch B: tiers 4b/5b add rending (+5%/+10%). Branch C: tiers 4c/5c add crit chance (+5%/+10%)
- **Durability** (4 main tiers + 2 branches at tier 5): Toughness restore on use (6.25% per tier), +5% toughness replenish per tier, 4% damage reduction per tier. Branches: 5a = +30% toughness replenish, 5b = 5% toughness over time per second
- **Concentration** (5 main tiers + 2 branches at tier 5): Combat ability cooldown regen (+6.25% tiers 1-4, +25% at tier 5a; stat renamed `combat_ability_resource_regen_modifier` in 1.13, `talent_settings_broker.lua:733-757`). Branches: 5b = cooldown on melee kills, 5c = cooldown on ranged kills

**BetterBots path (1.14.2):** `pocketable_pickup.lua`, behind `enable_broker_syringe` (default on, independent of `enable_pocketable_support`). The syringe is kept out of the map-stimm table, so the mule/pickup patches never claim it. When the carried `slot_pocketable_small` template's pickup is `syringe_broker_pocketable`, `can_use_ability("pocketable_ability")` holds and threat is high (same `_stim_threat_high` bar as the map combat stims), the bot queues `wield` with raw `wield_4`, then `use_self`. Success is the `pocketable_ability` charge dropping below its pre-wield snapshot, since the item stays in the slot; otherwise the attempt times out after 3 s. If the bot owns Stimm Supply and the field is ready, or will recharge before the syringe would (`missing_ability_resource_until_next_charge("combat_ability")` below `max_regen_time_for_ability_charge("pocketable_ability")`, `extension_systems/ability/player_unit_ability_extension.lua:1339`, `:1379`), the bot holds the syringe so the field can spend the charge for its Stimm Lab buffs. Each carried slot is decided separately, so a held syringe never blocks a crate in `slot_pocketable`. Log keys: `broker_syringe:<wield|use|used|timeout|wield_timeout|hold_for_field|carried>:<unit>`; `carried` is a one-shot spawn check of whether the bot holds the syringe. The recharge lerps on Stimm Lab points read from `profile.selected_nodes` against `profile.expertise_points` (`broker_abilities.lua:142-163`; `ui/views/talent_builder_view/utilities/talent_layout_parser.lua:829-852`). A bot profile parsed by `LocalProfileBackendParser` gets `selected_nodes = {}` and `expertise_points = 0` (defaults since 1.14; before that both were missing; `utilities/local_profile_backend_parser.lua:22-27`), so `(0 - 1) / (0 - 1)` clamps a BetterBots template bot's lerp to the full 75 s. BetterBots templates now fill both fields from their talent list (`scripts/mods/BetterBots/bot_profiles.lua:205-297`, `:744-749`, commit 044d3f4), so the recharge scales with the template's Stimm Lab points: the 2026-12-03 run 3 logged `Stimm Lab points 24/30, Cartel Special recharge 63 s` for `broker_stimm`. Stimm Supply's 60 s recharge (`talent_settings_broker.lua:174`) is below that 63 s, so a `broker_stimm` bot always holds the syringe for the field (4 holds, no self-use in run 3). `charge_tracker.lua` still ignores `pocketable_ability` cost events (`scripts/mods/BetterBots/charge_tracker.lua:34-36`). Self-use validated in game 2026-12-03 (before 044d3f4): a `broker_rage` bot carried the syringe from spawn and used it 3 times from 5 attempts; one use was cut off by Rampage! and one wield timed out, with the retry consuming.

---

## Blitz (Grenade)

Three mutually exclusive blitz options in `slot_grenade_ability`. All use `only_uses_charges = true` and `stat_buff = "extra_max_amount_of_grenades"` (`broker_abilities.lua:180-229`). None has an `ability_template`; BetterBots drives all three through `grenade_fallback.lua`.

### 1. Blinder / Blackout (internal: `broker_flash_grenade`; formerly: Flash Grenade)

| Field | Value | Source |
|---|---|---|
| Ability names | `broker_flash_grenade` / `broker_flash_grenade_improved` | `broker_abilities.lua:180-209` |
| Item | `content/items/weapons/player/grenade_quick_flash` via `inventory_item_reference` (backend catalog: empty `weapon_template`) | `broker_abilities.lua:183`, `:198` |
| Charges | 3 (default) / 5 (improved); unchanged since 1.11.6 | `talent_settings_broker.lua:192-197` |
| Recharge | 1 charge per 20 close-range kills (`broker_passive_blitz_charge_on_kill`, `check_proc_func = on_close_kill`); only this blitz keeps the passive | `talent_settings_broker.lua:195-196`; `broker_buff_templates.lua:1664-1674`; `broker_talents.lua:626-635` |
| Special rule | `quick_flash_grenade` | `broker_talents.lua:618-625` |

**Engine path (1.13, unchanged at 1.14.2):** The item is never equipped into the slot, because `_equip_ability` only equips `inventory_item_name` (`player_unit_ability_extension.lua:264-276`). The throw is the shared base action `grenade_ability_quick_flash_grenade` (`base_template_settings.lua:223-283`): `start_input = "wield"`, `kind = "spawn_projectile"`, `fire_time = 0.25`, `total_time = 0.55`, `consume_ability_usage_cost`. Its condition accepts the `wield` input only when the raw input is the grenade slot's pressed input (`grenade_ability_pressed`, `player_character_constants.lua:726-742`). Every weapon's `wield` chain offers it (`base_template_settings.lua:341-363`). While the rule is active, `action_unwield` refuses `grenade_ability_pressed`, so the slot never wields (`base_template_settings.lua:119-122`). The throw fires along the current aim from the current weapon.

**What it does:**
- Quick-throw flash grenade that staggers/blinds enemies

**BetterBots path (1.14.2):** `grenade_fallback.lua` queues `wield` + raw `grenade_ability_pressed` (`scripts/mods/BetterBots/grenade_fallback.lua:866-876`; `scripts/mods/BetterBots/grenade_runtime.lua:28`). The wield stage completes the attempt when a charge is consumed while the slot never changed (`grenade_fallback.lua:159-200`). Profile `broker_flash_grenade(_improved) = { auto_unwield = true }` (`scripts/mods/BetterBots/grenade_profiles.lua:44-53`) declares no aim/release chain, matching the quick throw from the current weapon (`settings/equipment/weapon_templates/base_template_settings.lua:121`, `:223-253`, `:360`). Heuristic: `_grenade_disruption_nonexplosive` with `BROKER_FLASH_DISRUPTION_OPTS` (`scripts/mods/BetterBots/heuristics_grenade.lua:842-848`, `:895-900`). Gate: `enable_grenades`. Projectile lookup reads `inventory_item_reference` (`scripts/mods/BetterBots/grenade_aim.lua:223-226`). Validated in game 2026-12-03: 5 throws consumed a charge.

### 2. Chem Grenade (internal: `broker_tox_grenade`; formerly: Tox Grenade)

| Field | Value | Source |
|---|---|---|
| Ability name | `broker_tox_grenade` | `broker_abilities.lua:210-219` |
| Item | `content/items/weapons/player/grenade_tox` → weapon template `tox_grenade` (backend catalog) | `broker_abilities.lua:211` |
| Charges | 2 (no kill recharge: the talent clears the flash passive) | `talent_settings_broker.lua:198-201`; `broker_talents.lua:705-711` |
| Max toxin stacks | 6 | `talent_settings_broker.lua:200` |
| Cloud duration | 15 s | `broker_talents.lua:678-681` |

**Engine path:** Standard `grenade_weapon_template_generator("grenade_ability")` (`settings/equipment/weapon_templates/grenades/tox_grenade.lua:6`): `aim_hold` (buffer 1.6 s) → `aim_released` throw (`weapon_template_generators/grenade_weapon_template_generator.lua:13-30`). Tox overrides `action_wield` chains: `aim_hold` from 0.5 s, `short_hand_aim_hold` from 0.2 s (`tox_grenade.lua:12-22`).

**What it does:**
- Creates a toxic area that applies Chem Toxin stacks (damage over time) to enemies
- Synergizes with Chemist talent path

**BetterBots path (1.14.2):** Default aim/throw profile `broker_tox_grenade = DEFAULT_THROW_DELAY_S` (0.3 s; `grenade_profiles.lua:54`): wield → `aim_hold` after 0.15 s → `aim_released`. `aim_hold`'s 1.6 s buffer covers the 0.5 s chain gate. Heuristic: `_grenade_denial(..., "grenade_tox", 6, 3.0, {...})` (`heuristics_grenade.lua:901-909`). Matches 1.14.2. Validated in game 2026-12-03: 2 and 3 throws consumed in two runs.

### 3. Boom Bringer (internal: `broker_missile_launcher`; formerly: Missile Launcher)

| Field | Value | Source |
|---|---|---|
| Ability name | `broker_missile_launcher` | `broker_abilities.lua:220-229` |
| Item | `content/items/weapons/player/ranged/missile_launcher` → weapon template `missile_launcher` | `broker_abilities.lua:221` |
| Charges | 2 (no kill recharge) | `talent_settings_broker.lua:202-204`; `broker_talents.lua:736-742` |
| Explosion | radius 7 m, close radius 4 m, `broadphase_explosion_filter` = `heroes`, `villains`, `destructibles` | `settings/damage/explosion_templates/player_grenade_explosion_templates.lua:189-206` |

**Engine path** (`settings/equipment/weapon_templates/missile_launchers/missile_launcher.lua`): `action_wield` 0.5 s with only the `wield` chain (`:180-210`). `shoot_charge` (buffer 0.5 s, `:32-40`) starts `action_charge_direct` (`charge_template = "missile_launcher"`: 0.5 s; `:218-280`; `settings/equipment/weapon_handling_templates/weapon_charge_templates.lua:98-103`). At full charge it auto-chains `charged_enough` → `action_shoot_hip_blast` (backblast knockback, `:344-371`) → `shoot_charge_released` → `action_shoot_hip` (`:373-431`) → `unwield_to_previous` after 1.45 s (`:421-429`). Only `shoot_cancel` stops the charge, so a bot does not need to hold a release (`utilities/action/action_handler.lua:1047-1056`).

**What it does:**
- Fires a missile for high single-target/AoE damage
- Special rule: `broker_missile_launcher`

**BetterBots path (1.14.2):** Profile `{ aim_input = "shoot_charge", auto_unwield = true }` (`grenade_profiles.lua:65-68`): wield → `shoot_charge` after 0.15 s → wait for the engine's own unwield (`grenade_fallback.lua:329-346`; 3 s timeout, `:37`). Aim uses the flat path (`grenade_aim.lua:34-41`). Heuristic: `_grenade_priority_target(..., "grenade_missile", { min_distance = 8 })` with a per-preset distance offset of ±1 m (`heuristics_grenade.lua:27-31`, `:910-912`). Input names match 1.14.2. The full chain takes about 0.35 + 0.5 + 0.2 + 1.45 ≈ 2.5 s of the 3 s unwield timeout.

**Charge confirmation.** Boom Bringer is a grenade-ability weapon (`missile_launcher.lua:30`): the shot spends the grenade charge as ammunition through `ActionShoot._spend_ammunition` → `_set_current_ammo` → `set_ability_charges("grenade_ability", ...)` (`extension_systems/weapon/actions/action_shoot.lua:490`, `:580`, `:1261-1265`), never through `consume_ability_usage_cost`. BetterBots therefore also hooks `ActionShootProjectile._set_current_ammo` (installed at `scripts/mods/BetterBots/BetterBots.lua:856-865`; handler `scripts/mods/BetterBots/charge_tracker.lua:126-144`) and records a grenade charge event when the charges drop, so the `grenade charge consumed for broker_missile_launcher` line appears. The hook targets the subclass table because `class()` copies base methods into subclasses at definition (`foundation/utilities/class.lua:100-106`). The first 2026-12-03 run, on a build before this hook (added in e9eaede), fired three missiles (slot returned about 2.2 s after each `shoot_charge`) without that log line, which used up the `broker_stimm` bot's 3 charges: 2 base (`talent_settings_broker.lua:202-204`) plus 1 from `broker_passive_increased_blitz_ammo` (`broker_talents.lua:1895-1917`; `broker_buff_templates.lua:2302-2308`). Boom Bringer then has no recharge of its own (`broker_abilities.lua:220-229`; `broker_talents.lua:736-742`). Run 3 with the hook logged 3 `grenade charge consumed for broker_missile_launcher` lines.

---

## BetterBots coverage summary (1.14.2)

| Ability | Engine shape | BetterBots path | Gate | Status |
|---|---|---|---|---|
| Desperado | `broker_focus`, `stance_pressed`, vanilla metadata | Tier 1 `ability_queue.lua` + `heuristics_hive_scum.lua` | `enable_stances` | Validated 2026-12-03 (9/9); no shipped template |
| Rampage! | `broker_punk_rage`, `stance_pressed`, vanilla metadata | Tier 1 `ability_queue.lua` + `heuristics_hive_scum.lua` | `enable_stances` | Validated 2026-12-03 (9/9, 8) |
| Stimm Supply | item `broker_stimm_field`, `ability_pressed` → place | Tier 3 `item_fallback.lua` `press_release` + sequence lock | `enable_deployables` | Validated 2026-12-03 (10/10, 12/12, 5/5), testing preset only |
| Cartel Special | `pocketable_ability`, `syringe_broker_pocketable`, auto `use_self` | `pocketable_pickup.lua` `wield_4` → `use_self`, charge-drop confirm, holds for Stimm Supply | `enable_broker_syringe` | Validated 2026-12-03: 3 self-uses from 5 attempts (`broker_rage` bot); Stimm Lab-scaled recharge confirmed (63 s at 24/30 points, `broker_stimm`) |
| Blinder | base quick-throw on `wield` + `grenade_ability_pressed` | `grenade_fallback.lua` quick-throw completion, `auto_unwield` profile | `enable_grenades` | Validated 2026-12-03 (5) |
| Chem Grenade | `tox_grenade` aim/throw | `grenade_fallback.lua` default profile | `enable_grenades` | Validated 2026-12-03 (2, 3) |
| Boom Bringer | `missile_launcher` charge → auto shoot → auto unwield | `grenade_fallback.lua` `shoot_charge` profile; charge via `ActionShootProjectile._set_current_ammo` hook | `enable_grenades` | Validated 2026-12-03: fired 3/3, and 3 charge-consumed lines after e9eaede |

---

## Aura (Coherency)

Three mutually exclusive aura choices.

### 1. Gunslinger Aura (Default)

| Field | Value |
|---|---|
| Internal name | `broker_aura_gunslinger` / `broker_aura_gunslinger_improved` |
| Buff template | `broker_aura_gunslinger` |
| Coherency ID | `broker_gunslinger_coherency_aura` |

**What it does:**
- When Hive Scum picks up ammo, shares 5% (base) / 10% (improved) of the pickup to allies in coherency
- Proc event: `on_ammo_pickup`

### 2. Ruffian Aura

| Field | Value |
|---|---|
| Internal name | `broker_coherency_melee_damage` |
| Buff template | `broker_coherency_melee_damage` |
| Coherency ID | `broker_ruffian_coherency_aura` |

**What it does:**
- +10% melee damage to allies in coherency

### 3. Anarchist Aura

| Field | Value |
|---|---|
| Internal name | `broker_coherency_anarchist` |
| Buff template | `broker_coherency_critical_chance` |
| Coherency ID | `broker_anarchist_coherency_aura` |

**What it does:**
- +5% critical strike chance to allies in coherency

---

## Keystones

### 1. Vulture's Mark

| Field | Value |
|---|---|
| Internal name | `broker_keystone_vultures_mark_on_kill` |
| Buff template | `vultures_mark` (stacking buff) |

**What it does:**
- Killing elites/specials with ranged weapons grants a stack of Vulture's Mark (8s duration, refreshes on new stack)
- Max 3 stacks, each granting: +5% ranged damage, +5% ranged crit chance, +5% movement speed
- At max stacks: additional elite/special ranged kills restore 15% toughness to all allies in coherency

**Talent modifiers:**
- `broker_keystone_vultures_mark_increased_duration`: Stack duration increased to 12s
- `broker_keystone_vultures_mark_aoe_stagger`: Ranged elite/special kills trigger AoE stagger explosion at player position
- `broker_keystone_vultures_mark_dodge_on_ranged_crit`: Ranged crits grant a 1s dodge buff

### 2. Chemical Dependency

| Field | Value |
|---|---|
| Internal name | `broker_keystone_chemical_dependency` |
| Buff template | `broker_keystone_chemical_dependency` / `broker_keystone_chemical_dependency_stack` |

**What it does:**
- Using a stimm (Cartel Special or pickup) grants a stack of Chemical Dependency
- Max 3 stacks, 90s duration each. Per stack: +10% combat ability cooldown regen, +5% crit chance, 5% toughness damage reduction
- Reaching max stacks grants 50% toughness (sub_2)

**Talent modifiers:**
- Sub 1: Adds crit chance counting per stack
- Sub 2: +50% toughness on reaching max stacks
- Sub 3: Reduced duration (60s) but max stacks increased to 4

### 3. Adrenaline Junkie

| Field | Value |
|---|---|
| Internal name | `broker_keystone_adrenaline_junkie` |
| Buff template | `broker_keystone_adrenaline_junkie` / `broker_keystone_adrenaline_junkie_stack` / `broker_keystone_adrenaline_junkie_proc` |

**What it does:**
- Melee hits grant Adrenaline stacks (1 per hit, +1 bonus on crit)
- Stacks last 2s each, max 30 stacks, refreshing on new stacks
- At 30 stacks: all stacks consumed, gain **Adrenaline Frenzy** for 10s (+25% melee damage, +10% melee attack speed)
- Reaching Frenzy again during active Frenzy refreshes duration

**Talent modifiers:**
- Sub 1: No regular hit grants; instead, weakspot hits grant 3 stacks (0 regular + 1 base + 2 additional)
- Sub 2: Only procs on melee kills (not hits), but grants +4 stacks per kill (+10 additional for elite kills)
- Sub 3: Frenzy duration extended to 20s
- Sub 4: Adrenaline stack duration extended to 4s (easier to maintain)
- Sub 5: During Frenzy, restore 5% toughness per second

---

## Talent Tree Summary

### Passive Talents (ability-affecting)

**Damage / Offense:**
- `broker_passive_first_target_damage`: +15% damage to first target hit
- `broker_passive_close_ranged_damage`: +25% ranged damage within 12.5m, +10% within 30m
- `broker_passive_close_ranged_finesse_damage`: +25% finesse damage at close range
- `broker_passive_finesse_damage`: +15% finesse damage
- `broker_passive_increased_weakspot_damage`: +25% weakspot damage
- `broker_passive_strength_vs_aggroed`: +10% power level vs enemies targeting you
- `broker_passive_repeated_melee_hits_increases_damage`: After 2 consecutive melee hits on same target, +25% damage
- `broker_passive_ramping_backstabs`: Backstabs grant +10% melee power (stacks 5x)
- `broker_passive_damage_on_reload`: Reloading grants damage buff based on ammo spent (2% base + 2% per 10% ammo stage, 7s)
- `broker_passive_close_range_damage_on_dodge`: +15% close-range damage for 3s after dodging
- `broker_passive_close_range_damage_on_slide`: +15% close-range damage while sliding
- `broker_passive_melee_damage_carry_over`: 25% of overkill melee damage carries to next target (1s window)
- `broker_passive_cleave_on_cleave`: +50% hit mass on attacks hitting 3+ targets
- `broker_passive_melee_cleave_on_melee_kill`: Melee kills grant stacking cleave bonus
- `broker_passive_damage_vs_elites_monsters`: Bonus damage vs elites and monsters

**Crit Chance:**
- `broker_passive_ninja_grants_crit_chance`: Dodging grants +20% crit chance for 3s
- `broker_passive_parries_grant_crit_chance`: Parrying grants +20% crit chance for 2s
- `broker_passive_backstabs_grant_crit_chance`: Backstabs grant +20% crit chance for 2s
- `broker_passive_reload_on_crit`: Ranged crits replenish 15% ammo
- `broker_passive_crit_to_damage`: Crit chance is converted into damage
- `broker_passive_melee_crit_instakill`: Melee crit instakill on enemies below a health-by-damage threshold

**Toughness / Survivability:**
- `broker_passive_restore_toughness_on_close_ranged_kill`: +8% toughness on close-range ranged kill, +15% for elites
- `broker_passive_restore_toughness_on_weakspot_kill`: +4% default, +8% weakspot, +12% crit kill
- `broker_passive_reduced_toughness_damage_during_reload`: -25% toughness damage taken for 4s while reloading
- `broker_passive_replenish_toughness_on_ranged_toughness_damage`: Restoring 30% toughness over 3s when taking ranged toughness damage
- `broker_passive_stun_immunity_on_toughness_broken`: On toughness break, gain stun immunity for 6s and restore 50% toughness (10s cooldown)
- `broker_passive_push_on_damage_taken`: Taking damage reduces push cost, grants +50% impact, +10% damage reduction per stack (stacks 3x)
- `broker_passive_punk_grit`: +10% ranged damage, 10% toughness damage reduction
- `broker_passive_stamina_on_successful_dodge`: +10% stamina on successful dodge
- `broker_passive_damage_vs_heavy_staggered`: Bonus damage vs staggered/medium-staggered enemies

**Mobility:**
- `broker_passive_improved_dodges`: +25% dodge speed, +0.15s dodge linger time
- `broker_passive_dodge_melee_on_slide`: Sliding dodges melee attacks
- `broker_passive_extra_consecutive_dodges`: +1 extra consecutive dodge
- `broker_passive_improved_sprint_dodge`: Sprint dodge angle threshold reduced by 15 degrees
- `broker_passive_improved_dodges_at_full_stamina`: At 75%+ stamina, -40% dodge cooldown
- `broker_passive_sprinting_reduces_threat`: Sprinting reduces enemy threat weight (stacks 4x)
- `broker_passive_increased_ranged_dodges`: +1 extra consecutive dodge while wielding ranged weapon
- `broker_passive_heavy_attack_dash`: On melee hit, next sprint heavy attack leaps forward with extra damage/impact

**Weapon Handling:**
- `broker_passive_reduce_swap_time`: +40% wield speed, -10% recoil, -30% spread
- `broker_passive_extended_mag`: +15% clip size
- `broker_passive_reload_speed_on_close_kill`: +30% reload speed for 8s after close-range kill
- `broker_passive_stamina_grants_atk_speed`: +2% attack speed per stamina point (stacks 15x)
- `broker_passive_crit_kill_at_close_range_reload`: Close-range critical kills instantly reload ranged weapon
- `broker_passive_hollowtip_bullets`: Revolvers have higher stagger; human-sized enemies may be sent flying
- `broker_passive_low_ammo_regen`: Ammo regen when below ammo threshold

**Toxin:**
- `broker_passive_melee_attacks_apply_toxin`: Melee attacks apply 1 stack of Chem Toxin
- `broker_passive_weakspot_on_x_hit`: Every 6th hit counts as weakspot
- `broker_passive_close_range_rending`: +15% rending at close range
- `broker_passive_stun_on_max_toxin_stacks`: Enemies stunned at max toxin stacks (3s)
- `broker_passive_reduced_damage_by_toxined`: Toxined enemies deal -15% damage (-30% for monsters)
- `broker_passive_damage_after_toxined_enemies`: +5% damage per toxin stack on nearby enemies (max +15%, 12.5m)
- `broker_passive_toughness_on_toxined_kill`: +5% toughness on killing a toxined enemy within close range (`toughness_replenish = 0.05`)
- `broker_passive_increased_toxin_damage`: +10% toxin DoT damage
- `broker_passive_blitz_inflicts_toxin`: Blitz attacks inflict Chem Toxin stacks (amount varies by grenade type)
- `broker_passive_blitz_charge_on_kill`: Regain 1 grenade charge per 20 close-range kills (Blinder only; Chem Grenade and Boom Bringer clear it, `broker_talents.lua:705-711`, `:736-742`)
- `broker_passive_increased_blitz_ammo`: +1 extra grenade charge

**Stimm:**
- `broker_passive_stimm_increased_duration`: +5s to Cartel Special duration
- `broker_passive_stimm_cleanse_on_kill`: Kills during stimm cleanse 1% corruption (up to 50% threshold)
- `broker_passive_stimm_cd_on_kill`: Kills restore 0.5 s of Cartel Special recharge (1 s for toxined targets). Before 1.13 the values were 0.01/0.02; 1.13 moved cooldowns to a seconds-based resource (`talent_settings_broker.lua:431-434`; `broker_abilities.lua:139-163`)
- `broker_passive_dr_damage_tradeoff_on_stamina`: Scales with stamina -- at full stamina: up to -20% damage taken; at zero stamina: up to +20% melee damage
- `broker_passive_ammo_on_backstab`: Backstabs restore 1% ammo (5s cooldown)
- `broker_passive_increased_aura_size`: +75% coherency radius

---

## Ability Template Summary for Bot Implementation

| Ability | Template / weapon template | Kind | Bot-queued inputs (1.14.2) | `ability_meta_data` | Bot Tier |
|---|---|---|---|---|---|
| Desperado | `broker_focus` | `stance_change` | `stance_pressed` on `combat_ability_action` | Yes, vanilla (`stance_pressed`) | Tier 1 |
| Rampage! | `broker_punk_rage` | `stance_change` | `stance_pressed` on `combat_ability_action` | Yes, vanilla (`stance_pressed`) | Tier 1 |
| Stimm Supply | none / `broker_stimm_field` | `place_deployable` | `wield` (raw `combat_ability_pressed`) → `ability_pressed` → `ability_released` → `unwield_to_previous` | No | Tier 3 |
| Cartel Special | none / `syringe_broker_pocketable` | `use_syringe` | `wield` (raw `wield_4`) → `use_self` (auto-use fires on wield) | No | `pocketable_pickup.lua` |
| Blinder / Blackout | none / none (base action `grenade_ability_quick_flash_grenade`) | `spawn_projectile` | `wield` (raw `grenade_ability_pressed`) | No | Tier 3 |
| Chem Grenade | none / `tox_grenade` | aim + throw | `wield` (raw `grenade_ability_pressed`) → `aim_hold` → `aim_released` | No | Tier 3 |
| Boom Bringer | none / `missile_launcher` | `charge_ammo` → `shoot_projectile` | `wield` (raw `grenade_ability_pressed`) → `shoot_charge` | No | Tier 3 |

---

## Practical Usage (from community guides)

### When to use Desperado
- Activate before engaging a group of ranged specials/elites at close-mid range
- Use for the toughness refill when shields are low
- The free ammo allows sustained fire without conservation
- Sprint through enemies with noclip talent to reposition
- Best paired with Vulture's Mark keystone for ranged elite hunting

### When to use Rampage!
- Activate when surrounded by melee enemies or engaging a horde
- Use the instant toughness refill as an emergency defensive tool
- The stun/slowdown immunity allows uninterrupted melee combos
- With Sub 3 (shout), activation disrupts nearby enemy attacks -- use when being swarmed
- Extend duration by continuously hitting enemies; elites give more extension with Sub 4

### When to use grenades/blitz
- Blinder grenades: crowd control tool, throw into dense groups before engaging
- Chem Grenades: area denial at chokepoints and synergy with Chemist talents
- Boom Bringer: save for monsters, bosses, or tightly packed elite groups

### Positioning/priority tips
- Hive Scum excels at close range (12.5m) where many damage bonuses activate
- Dodge-heavy playstyle -- many talents reward successful dodges
- The class has 100 toughness and 150 HP and relies on dodging rather than mitigation, so ability timing is critical for survivability
- Stimm usage should be proactive (before fights), not reactive
- In team play, stay in coherency for aura benefits but play aggressively at the front

---

## Source Files

| File | Path |
|---|---|
| Archetype definition | `scripts/settings/archetype/archetypes/broker_archetype.lua` |
| Ability templates | `scripts/settings/ability/ability_templates/broker_focus.lua` |
| | `scripts/settings/ability/ability_templates/broker_punk_rage.lua` |
| Player abilities | `scripts/settings/ability/player_abilities/abilities/broker_abilities.lua` |
| Talent settings | `scripts/settings/talent/talent_settings_broker.lua` |
| Talent definitions | `scripts/settings/ability/archetype_talents/talents/broker_talents.lua` |
| Buff templates | `scripts/settings/buff/archetype_buff_templates/broker_buff_templates.lua` |
| Toughness template | `scripts/settings/toughness/archetype_toughness_templates.lua` |
| Stamina template | `scripts/settings/stamina/archetype_stamina_templates.lua` |
| Stimm Supply weapon template | `scripts/settings/equipment/weapon_templates/combat_abilities/broker_stimm_field.lua` |
| Stimm Supply proximity job | `scripts/extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field.lua` |
| Cartel Special weapon template | `scripts/settings/equipment/weapon_templates/pocketables/syringe_broker_pocketable.lua` |
| Blinder quick-throw action | `scripts/settings/equipment/weapon_templates/base_template_settings.lua` (`grenade_ability_quick_flash_grenade`) |
| Chem Grenade weapon template | `scripts/settings/equipment/weapon_templates/grenades/tox_grenade.lua` |
| Boom Bringer weapon template | `scripts/settings/equipment/weapon_templates/missile_launchers/missile_launcher.lua` |

---

## Community Sources

- [Steam Community: Hive Scum Talents & Mechanics [1.13.x]](https://steamcommunity.com/sharedfiles/filedetails/?id=3586590987)
- [Fatshark Dev Blog: Hive Scum Class Design & Talents](https://www.playdarktide.com/news/dev-blog-hive-scum-class-design-talents)
- [PCGamer: Best Hive Scum Build](https://www.pcgamer.com/games/fps/warhammer-40k-darktide-hive-scum-build-best/)
- [Games Lantern: Complete Hive Scum Operative Guide](https://darktide.gameslantern.com/user/br1ckst0n/guide/the-complete-hive-scum-operative-guide)
- [Games Lantern: Hive Scum Class Overview](https://darktide.gameslantern.com/classes/hive-scum)
- [Steam Community: Hive Scum Builds (Auric+)](https://steamcommunity.com/sharedfiles/filedetails/?id=3667251410)

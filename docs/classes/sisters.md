# Sisters Novitiate (internal archetype `dauntless`)

> Last updated: 2026-12-11 | Source: Darktide decompiled v1.14.2 (`Darktide-Source-Code` `7c1725139`). Paths below are relative to `scripts/` in that repo unless they start with `scripts/mods/BetterBots/`. Among the files cited here, 1.14.2 changed only `dauntless_buff_templates.lua`: the `dauntless_passive_stacking_block_cost_reduction` start_func now sets its stack fields before the server check (`:5010-5012`). No cited line moved.

Class DLC added in Darktide 1.14. The engine name is `dauntless` everywhere: archetype, talents, abilities, buffs and bot profiles. Tactical guidance per ability: `docs/classes/sisters-tactics.md`. Tracking issue: #123.

Nothing in this file has been validated in game. BetterBots drives the prayer, banner, buff drone, syringe and whip in either slot and the holy grenade in the blitz slot (#123, not yet run in game). Mappings come from source. In-game names are community names (Fatshark launch notes and guides, see Sources) unless a source line is given.

## Archetype

| Property | Value | Source |
|---|---|---|
| Health | 200, knocked-down health 1000 | `settings/archetype/archetypes/dauntless_archetype.lua:36`, `:38` |
| Max golden health | 100 | `dauntless_archetype.lua:40` |
| Toughness | 125, regen delay 3 s, 5/s | `settings/toughness/archetype_toughness_templates.lua:149-157` |
| Stamina | 2, regen 1/s after 0.75 s | `settings/stamina/archetype_stamina_templates.lua:61-67` |
| Base crit chance | 0.05 | `dauntless_archetype.lua:27` |
| Companion | none | `dauntless_archetype.lua` (`companion_breed` nil) |
| DLC | `requires_dlc = "dauntless"`, female only | `dauntless_archetype.lua` |
| Base talents | `dauntless_aura_base_02`, `dauntless_iconic_faith`, `dauntless_iconic_holy_debuff`, `dauntless_dummy_combat_ability_pool` (`slot_combat_ability`), `dauntless_dummy_grenade_ability_pool` (`slot_grenade_ability`) | `dauntless_archetype.lua:65-83` |

The two dummy pools (`dauntless_dummy_ability_resource_pool`, cost 0, max 100, regen 1/s; `settings/ability/player_abilities/abilities/dauntless_abilities.lua:8-24`) only hold the faith bar. An untalented Sister has no usable combat ability and no blitz. The unused locals `BASE_COMBAT_ABILITY = "dauntless_ability_prayer"` and `BASE_GRENADE_ABILITY = "dauntless_ability_holy_grenade"` (`dauntless_archetype.lua:11-12`) are not referenced by `base_talents`.

A selected talent with the same `target_slot` replaces the base talent for that slot (`utilities/player_talents/player_talents.lua:79-110`).

Aura `dauntless_aura_base_02` heals recently taken damage in coherency (`settings/ability/archetype_talents/talents/dauntless_talents.lua:1025-1067`; buff `dauntless_aura_heal_recent_damage`, `settings/buff/archetype_buff_templates/dauntless_buff_templates.lua:1180`; values `settings/talent/talent_settings_dauntless.lua:18-30`). There are no aura nodes in the tree.

### Vanilla bots

Vanilla ships `bot_dauntless_a`..`bot_dauntless_d` (`settings/bot_profiles/ingame_bot_profiles.lua:1391-1490`). Each has `talents = {}` (`:1422` for `_a`), the bot combat axe `bot_combataxe_linesman` and the bot lasgun `bot_lasgun_killshot` (`:1415-1416`). Bot spawning has no DLC ownership check. An untalented Sister bot therefore spawns with only the dummy pools and casts nothing.

The vanilla bot behavior tree reads `ability_meta_data` from the ability template and returns early without it (`extension_systems/behavior/nodes/generated/bt_bot_selector_node.lua:523-540`, `:667-684`). It only special-cases `zealot_relic` and `veteran_combat_ability` (`:555`, `:604`, `:699`, `:748`). Five Sister abilities have no ability template at all, and `dauntless_syringe_ability` has no `ability_meta_data`. Every Sister ability needs BetterBots.

---

## Ability-choice slots and the faith pool

### One tree node, two possible slots

The six abilities are `ability_choice` nodes, children of the start node (`ui/views/talent_builder_view/layouts/dauntless_tree.lua`: whip `:49`, buff drone `:86`, prayer `:122`, banner `:159`, holy grenade `:197`, syringe `:235`). Each node has `choices = { { target_slot = "slot_combat_ability" }, { target_slot = "slot_grenade_ability" } }` and a default `target_slot = "slot_combat_ability"` (for example `:195-212`).

The talent builder locks a choice whose slot is already taken by another selected node (`ui/views/talent_builder_view/talent_builder_view.lua:375-427`). A build therefore holds exactly two of the six abilities, one per slot. The same ability cannot fill both slots, since it is one node.

The chosen slot is stored per node as `choice` (1-based index into `choices`, 0 for the node default). `TalentLayoutParser` turns it into `talent_data.target_slot` (`ui/views/talent_builder_view/utilities/talent_layout_parser.lua:115-153`, `:273-340`). `CharacterSheet` reads `target_slot` to decide whether a `player_ability` talent becomes the combat ability or the blitz (`utilities/character_sheet.lua:401-440`, `:549-563`). A talent with an unknown slot hits `Log.error("CharacterSheet", "Unhandled target slot %q", ...)` (`:439`).

`scripts/mods/BetterBots/bot_profiles.lua:216-297` already resolves this for templates: `_node_choice` picks the `choices` index for the slot named in a template's `talent_slots` table, and falls back to the node default (combat slot) when no slot is named. Two abilities without `talent_slots` entries would both claim the combat slot.

### Shared faith pool

All six abilities use `usage_cost_type = "resource"`, `resource_pool_override = "combat_ability"`, `max_resource` 100 and 1 faith/s regen (`dauntless_abilities.lua:25-151`; `talent_settings_dauntless.lua:14-17`).

| Ability | Faith cost | Source |
|---|---|---|
| Prayer | 65 | `talent_settings_dauntless.lua:36` |
| Buff drone | 50 | `:65` |
| Holy grenade | 35 | `:93-104` |
| Syringe | 75 | `:154-169` |
| Whip | 20 | `:105-153` |
| Banner | 100 | `:171` |

- The ability type of an action is the slot it runs from (`extension_systems/weapon/actions/action_base.lua:52-63`). An ability in the grenade slot is charged as `grenade_ability`, which `get_target_ability_resource_pool` redirects to the `combat_ability` pool (`extension_systems/ability/player_unit_ability_extension.lua:1444-1460`).
- Cost per use reads per-slot stat buffs `<ability_type>_resource_cost_per_use_modifier` (`player_unit_ability_extension.lua:1485-1522`, `:1514-1519`). Cost modifiers follow the slot, not the ability.
- `can_use_ability` compares the cost with the pool remaining (`:628-695`, resource branch `:661-670`).
- Resource abilities have no charges. `max_ability_charges` returns 0 when the ability does not use charges (`:768-805`, `:782-786`), so `remaining_ability_charges` is always 0 for both Sister slots (`:746-758`).
- `can_wield` allows the slot only when `can_use_ability` passes or the ability sets `can_be_wielded_when_depleted` (`:565-587`). Only the syringe sets it (`dauntless_abilities.lua:113`).
- Max faith rises by 50 with `keystone_increased_ability_resource` or the Sainted Reliquae modifier `extra_ability_resource` (`talent_settings_dauntless.lua:231-233`, `:338-340`). Regen modifiers: `:341-356`, banner faith return `:208-211`.

### Inputs per slot

Wield raw inputs: `combat_ability_pressed` for `slot_combat_ability` and `grenade_ability_pressed` for `slot_grenade_ability` (`settings/player_character/player_character_constants.lua:709-742`). The base `wield` action input accepts every slot's pressed input (`:937-973`; `settings/equipment/weapon_templates/base_template_settings.lua:97-105`), and the slot comes from the raw input (`extension_systems/visual_loadout/utilities/player_unit_visual_loadout.lua:211-288`).

Inside an ability template, `wielded_input_pressed` / `_hold` / `_released` resolve to the inputs of the slot that is wielded (`extension_systems/action_input/action_input_parser.lua:108-143`). The same weapon template works from either slot.

Bot requests skip input sequences: `bot_queue_action_input(action_input, raw_input)` (`action_input_parser.lua:363-390`). `_update_bot_action_input_requests` only needs the action input name to exist in the current template (`:722-753`). An unknown name logs "Could not find matching input_sequence for queued action_input" and is dropped.

---

## Abilities

### 1. Prayer, "Shield of Aversion" (`dauntless_prayer`)

| | |
|---|---|
| Ability | `dauntless_abilities.lua:25-44`: item `content/items/weapons/player/dauntless_beads`, cost 65 |
| Talent | `dauntless_ability_prayer` (`dauntless_talents.lua:50-86`), node `dauntless_tree.lua:122` |
| Weapon | `settings/equipment/weapon_templates/combat_abilities/dauntless_prayer.lua`. Inputs `channel` (`wielded_input_pressed`), `wield_previous`, base `wield` (`:8-23`) |
| Chain | `action_wield` (0 s) chains `channel` → `action_pray` and auto-queues `channel` on end (`:51-69`). `action_pray` (kind `dauntless_prayer`, 1 s, uninterruptible, consumed at start) auto-queues `wield_previous` → `action_unwield_to_previous` (`:70-114`) |
| Bot input | Wield only. `action_pray` has `start_input = "ability_pressed"`, which is not in this template's `action_inputs`, so it is reachable only through the wield chain |
| Targets | Self, plus every other player within 12.5 m whose flat direction has dot ≥ -0.1 with the caster's flat look direction (`extension_systems/weapon/actions/action_dauntless_prayer.lua:94-137`; radius `RANGE.CLOSE`, `talent_settings_dauntless.lua:9`, `:34`, `:37`; `settings/damage/damage_settings.lua:18`, `:22`). That covers the front half plus about 6° |
| Buff | `dauntless_prayer`: 5 s, damage taken ×0.25, keywords `unkillable` and `undisableable`, re-cast refreshes duration (`dauntless_buff_templates.lua:259-340`) |
| Side effects | Sets `combat_ability.active` for 1 s from either slot (`action_dauntless_prayer.lua:30`, `:152`). Fires `on_combat_ability` (`:139-146`) |

Modifiers in the tree:
- `dauntless_ability_empowering_prayer` (`:2338`): +20% move speed, stun and suppression immunity for 10 s, explosion on cast and refresh (`dauntless_buff_templates.lua:355-378`; `talent_settings_dauntless.lua:58-61`).
- `dauntless_ability_prayer_bubble` (`:2362`): restores 1% faith per absorbed hit, up to 30% per prayer (`talent_settings_dauntless.lua:45-48`; `dauntless_buff_templates.lua:281`, `:294`) (per-hit trigger unverified; kuli's guide counts each hit a protected player takes or blocks).
- `dauntless_ability_prayer_holy` (`:2479`): melee and ranged hits apply holy stacks for 10 s (`dauntless_buff_templates.lua:379-400`; `talent_settings_dauntless.lua:49-52`).

Talents `dauntless_ability_prayer_automatic` and `dauntless_ability_prayer_healing` exist (`dauntless_talents.lua:124-143`, `:204-239`) but have no tree node.

The `undisableable` keyword frees an ally already pounced by a pox hound, grabbed by a mutant or swallowed by a Beast of Nurgle. Each of those behaviors checks `PlayerUnitStatus.is_disableable` while it holds the player and lets go once the check fails (`utilities/attack/player_unit_status.lua:300-308`; `extension_systems/behavior/nodes/actions/bt_chaos_hound_target_pounced_action.lua:123-128`, `:169`; `bt_mutant_charger_charge_action.lua:144-152`; `generated/bt_chaos_beast_of_nurgle_selector_node.lua:194`). The trapper checks it only when the net hits (`bt_shoot_net_action.lua:323`), so the prayer stops new nets and leaves an existing net in place. This confirms the community claim.

### 2. Banner, "Icon of Purity" (`dauntless_banner`)

| | |
|---|---|
| Ability | `dauntless_abilities.lua:45-66`: item `content/items/weapons/player/dauntless_banner`, cost 100, `can_be_previously_wielded_to = false`, `can_be_wielded_when_depleted = false` |
| Talent | `dauntless_ability_banner` (`dauntless_talents.lua:374-408`), node `dauntless_tree.lua:159` |
| Weapon | `settings/equipment/weapon_templates/combat_abilities/dauntless_banner.lua`. Inputs `place_aim_start` (no sequence), `place_aim_end` (`wielded_input_hold` false), `unwield_to_previous`, `no_running_action_unwield_to_previous`, `cancel` (`action_two_pressed`) (`:11-44`) |
| Chain | `action_wield` (1.1 s) auto-queues `place_aim_start` → `action_place_aim` (dummy, infinite, uninterruptible) (`:100-180`). `place_aim_end` → `action_place` (`:181-248`), which auto-queues `unwield_to_previous` |
| Bot input | Wield, then queue `place_aim_end` once `action_place_aim` runs |
| Placement | Kind `place_predicted_unit`, spawn at 0.3 s, total 5 s, `stick_to_static_geometry`, `max_lean_angle` 0.5; replaces the owner's previous banner (`destroy_other_units_on_place_identifier = "is_dauntless_banner"`) (`dauntless_banner.lua:181-248`). Cost consumed on placement |
| Unit | 30 s life (`talent_settings_dauntless.lua:175`) |
| Effect | Every 1.2 s each player in line of sight of the banner gains 10 toughness. A player already at full toughness instead gains a stack of +10 max toughness (`dauntless_banner_toughness_bonus`, max 10 stacks, 1.4 s refreshed on stack) (`extension_systems/dauntless_banner/dauntless_banner_system.lua:62-106`; `dauntless_buff_templates.lua:158-169`; `talent_settings_dauntless.lua:188-195`) |
| Line of sight | Raycast from `p_banner` to `j_spine` / `j_head`, players only (`talent_settings_dauntless.lua:176-186`; `extension_systems/unit_templates/dauntless_banner_unit_template.lua:116-136`). The check walks the side's unit list with no radius (`utilities/proximity.lua:79-160`) |

`ActionPlacePredictedUnit` (`extension_systems/weapon/actions/action_place_predicted_unit.lua`):
- Places at the first-person unit of the wielded slot (`:18-116`), with lean clamping at `:27-40`.
- With `stick_to_static_geometry` it raycasts 3 m down from 1 m above the box bottom and gives up without static geometry (`:42-59`).
- It retries every fixed frame from `spawn_at_time` until placement succeeds, then sets `unwield_slot` (`:163-179`). Nothing is consumed if placement never succeeds (`:195-199`).
- Non-remote players get a camera FOV correction (`:63-77`). Bots carry viewport name `"player"..local_player_id` (`bot/bot_synchronizer_host.lua:47-49`) but have no viewport of their own, so `Managers.state.camera:camera(viewport_name)` has no camera to return (inference; not seen in game). BetterBots hands bots the remote path for this call (`scripts/mods/BetterBots/item_fallback.lua:336-362`). Only the banner and buff drone use this action kind; crates and the Stimm Field use `place_deployable` (`settings/equipment/weapon_templates/pocketables/medical_crate_pocketable.lua:23`, `combat_abilities/broker_stimm_field.lua:108`).

Modifiers in the tree:
- `dauntless_ability_banner_shout` (`:2290`): radius-5 shout on placement adding 5 toughness stacks (`talent_settings_dauntless.lua:196-202`; `dauntless_banner.lua:181-248`; `action_place_predicted_unit.lua:267-287`).
- `dauntless_ability_banner_vs_monsters` (`:2266`): monsters and captains in line of sight take ×1.15 damage, ×1.3 within 10 m (`dauntless_banner_unit_template.lua:56-68`, `:88-115`; `dauntless_buff_templates.lua:211-258`; `talent_settings_dauntless.lua:203-207`).
- `dauntless_ability_banner_faith_return` (`:2314`): while the banner stands, any player taking damage gives the banner owner +50% faith regen for 12 s (`extension_systems/dauntless_banner/dauntless_banner_extension.lua:20-36`, `:76-86`; `dauntless_buff_templates.lua:170-210`; `talent_settings_dauntless.lua:208-211`).

`dauntless_ability_banner_network` (`dauntless_talents.lua:409-428`) has no tree node; with its rule a new banner extends existing ones (`action_place_predicted_unit.lua:212-216`, `:239-265`).

Community claims: allies need line of sight, distance does not matter; overflow toughness reaches +100. Both match source. kuli's guide adds that the bonus toughness from two Sisters' banners does not stack (unverified).

### 3. Buff drone, "Auto-Broadcaster" (`dauntless_buff_drone`)

The engine calls it a buff drone. The base drone gives allies no buff; it staggers enemies.

| | |
|---|---|
| Ability | `dauntless_abilities.lua:67-88`: item `content/items/weapons/player/dauntless_drone_area_buff`, cost 50 |
| Talent | `dauntless_ability_buff_drone` (`dauntless_talents.lua:240-273`), node `dauntless_tree.lua:86` |
| Weapon | `settings/equipment/weapon_templates/combat_abilities/dauntless_area_buff_drone.lua`. Same inputs as the banner (`:11-44`) |
| Chain | `action_wield` (0.3 s) auto-queues `place_aim_start` → `action_place_aim` (dummy) (`:100-186`). `place_aim_end` → `action_place` (`:187-257`) |
| Bot input | Wield, then queue `place_aim_end` |
| Placement | Kind `place_predicted_unit`, thrown at `exit_speed` 4 with inherited velocity, spawn at 0.6 s, total 0.7 s (`:187-257`). Projectile `dauntless_area_buff_drone` deploys at the landing point (`settings/projectile/player_projectile_templates.lua:1364-1380`). Throw direction follows the first-person rotation |
| Area | Broadphase sphere of radius 6.25 m centred 6.25 m in front of the drone, kept to ±3 m sideways (`utilities/proximity.lua:29-58`; `talent_settings_dauntless.lua:72-76`). A lane 6 m wide and 12.5 m long in the drone's facing |
| Pulses | 8 charges, one pulse every 2 s, travelling 0.75 s; lifetime 10 s (`talent_settings_dauntless.lua:62-71`). Charges are spent only while an enemy is in the lane; idle time adds to lifetime, and the drone ends once charges reach 0 (`extension_systems/proximity/side_relation_gameplay_logic/proximity_dauntless_area_buff_drone.lua:171-216`) (lifetime reading is an inference) |
| Damage | Profile `dauntless_buff_drone`: no damage, impact power 35, `stagger_category = "flamer"`, push force 500 (`settings/damage/damage_profiles/archetypes/dauntless_damage_profile_templates.lua:18-60`). Power scales from 0.25 at the drone to 1 at the far edge (`proximity_dauntless_area_buff_drone.lua:338-347`) |

Modifiers in the tree:
- `dauntless_ability_buff_drone_holy` (`:2217`): 2 holy stacks per pulse (`proximity_dauntless_area_buff_drone.lua:378-384`; `talent_settings_dauntless.lua:67`).
- `dauntless_ability_buff_drone_suppression` (`:2192`) or `_brittleness` (`:2241`), exclusive group `buff_drone_1`. Suppression is 15 at 12.5 m with instant aggro per pulse (`proximity_dauntless_area_buff_drone.lua:354-361`; `talent_settings_dauntless.lua:86-91`). Brittleness adds 4 rending stacks to elites (`proximity_dauntless_area_buff_drone.lua:386-392`; `talent_settings_dauntless.lua:68`).

`dauntless_ability_buff_drone_improved_life_time` (25 s; `dauntless_talents.lua:274-297`) has no tree node.

Several drones can stand at once: the drone template has no `destroy_other_units_on_place_identifier`, which the banner sets (`dauntless_banner.lua:185`). Fatshark's designer notes say the same and suggest covering a corridor or doorway before a horde arrives.

Community claims (kuli's guide, unverified): pulses do not stagger bulwarks, crushers, ragers, mutants, monsters or captains. Players report the placement distance as unreliable.

### 4. Holy grenade, "Sanctification Grenade" (`dauntless_holy_grenade`)

| | |
|---|---|
| Ability | `dauntless_abilities.lua:89-108`: item `content/items/weapons/player/grenade_holy`, cost 35 |
| Talent | `dauntless_ability_holy_grenade` (`dauntless_talents.lua:526-560`), node `dauntless_tree.lua:197` |
| Weapon | `settings/equipment/weapon_templates/grenades/holy_grenade.lua:5` uses `grenade_weapon_template_generator("grenade_ability")`, the frag generator. Wield chains `aim_hold` / `short_hand_aim_hold` at 0.8 s (`:10-17`) |
| Inputs | `aim_hold` = `action_one_pressed`, `aim_released` = `action_one_hold` false, `short_hand_aim_hold` = `action_two_hold` (`settings/equipment/weapon_templates/weapon_template_generators/grenade_weapon_template_generator.lua:12-160`). These raw inputs do not depend on the slot |
| Throw | `action_aim` (min hold 0.3 s) → `action_throw_grenade` (spawn 0.22 s, total 0.67 s, consumed on throw, auto unwield) (`grenade_weapon_template_generator.lua:298-364`) |
| Projectile | `holy_grenade`: fuse 1.7 s, impact fuse 0.45 s (`player_projectile_templates.lua:1314-1363`) |
| Explosion | `dauntless_holy_grenade`: radius 6, close radius 1.5, clears fire liquid (`settings/damage/explosion_templates/player_grenade_explosion_templates.lua:616-655`) |
| Cloud | 15 s, radius 6 (`talent_settings_dauntless.lua:93-104`). Enemies inside gain 1 holy stack per 0.5 s up to 10 (`settings/buff/weapon_buff_templates.lua:3206-3251`) |

The catalog item `grenade_holy` lists only `slot_grenade_ability`, while the tree offers both slots. Whether the item equips in the combat slot is unverified.

Modifiers in the tree:
- `dauntless_ability_holy_grenade_cleanse` (`:2072`): heals 25 corruption over 20 s (`talent_settings_dauntless.lua:93-104`).
- `dauntless_ability_holy_grenade_smoke` (`:2120`): the cloud blocks line of sight and gives players inside `concealed` (`weapon_buff_templates.lua:3216-3229`, `:3252-3265`). kuli's guide reports the concealment without this modifier (community, unverified; the cloud buff gates it on the special rule, `:3220-3229`).
- `dauntless_ability_holy_grenade_condemning` (`:2096`): damage +1, stagger +0.75 (`talent_settings_dauntless.lua:93-104`).

Holy stacks attack at power level 2.5% of the target's current health, capped at 200; stacks extend the duration (`weapon_buff_templates.lua:3125-3205`, `:3197-3199`). This confirms the community claim. Damage per tick falls as the target loses health, so the cloud does most against fresh, high-health enemies (Fatshark designer notes). Community claim (kuli's guide, unverified): the explosion does not stagger crushers, mutants, pack masters, monsters or captains.

### 5. Syringe, "Chirurgeon's Tools" (`dauntless_syringe`)

| | |
|---|---|
| Ability | `dauntless_abilities.lua:109-131`: item `content/items/weapons/player/dauntless_syringe_p1_m1`, ability template `dauntless_syringe_ability`, cost 75, `can_be_wielded_when_depleted = true` |
| Talent | `dauntless_ability_syringe` (`dauntless_talents.lua:625-659`), node `dauntless_tree.lua:235` |
| Ability template | `settings/ability/ability_templates/dauntless_syringe_ability.lua`: inputs `aim_pressed` (`wielded_input_pressed`), `aim_released`, `block_cancel` (`:5-35`); `action_activate` kind `dauntless_syringe`, not consumed (`:51-62`). No `ability_meta_data` |
| Activation | `extension_systems/ability/actions/action_dauntless_syringe.lua:19-42` acts while either ability slot is wielded, drops carried luggables, and sets `combat_ability.active = true` from the grenade slot too (`:41`) |
| Weapon chain | `settings/equipment/weapon_templates/combat_abilities/dauntless_syringe.lua`. `action_wield` (0.21 s) → auto `select_aim` → `action_select_aim` → auto `aim_start_lunge` with `allow_dash`, else `aim_start_close` → `action_aim_close` / `action_aim_lunge` (kind `target_ally`, infinite) (`:502-539`, `:602-703`) |
| Bot input | Wield, wait for an ally target, then queue `select_lunge_or_use` (`action_one_pressed`). That runs `action_select_lunge_or_use` (0.1 s), which auto-queues `lunge_start` (target ≥ 3 m and `allow_dash`), `use_close`, or `select_aim` with no valid target (`:704-750`) |
| Use | `action_use_syringe`: consumed, 0.4 s, revives a downed ally, then `attack_chain_end` → unwield (`:790-866`). Push on `attack_push` (`action_two_pressed`) (`:540-601`) |
| Targeting | Smart targeting `dauntless_syringe_target_ally_close` (0.5-3 m) / `_lunge` (1-21 m), precision target `filter_player_unit`, `max_angle` 0.1° (`settings/equipment/smart_targeting_templates.lua:540-561`). Validation `weapon_action_handler_data.lua:554-570`, `:723-760` |
| Effect | 100 golden health to the ally, 0.25 self heal (`talent_settings_dauntless.lua:154-169`) |

On a knocked-down, netted, ledge-hanging or hogtied ally the use forces the assist and grants half the golden health (`dauntless_syringe.lua:43-56`; `utilities/attack/player_unit_status.lua:34-39`; `talent_settings_dauntless.lua:159`). It is the only Sister ability that frees a netted ally. kuli's guide gives the forced assist a fixed 1.5 s (community, unverified).

Modifiers in the tree:
- `dauntless_ability_syringe_dash` (`:2000`): grants `allow_dash`, lunge range 21 m (`dauntless_talents.lua:660-679`; `settings/lunge/dauntless_lunge_templates.lua:31-55`).
- `dauntless_ability_syringe_group_heal` (`:2024`): heals radius 5 at 0.25.
- `dauntless_ability_syringe_cleanse` (`:2048`): removes 40 corruption over 8 s (`talent_settings_dauntless.lua:154-169`).

### 6. Whip, "Neural Whip" (`dauntless_whip`)

| | |
|---|---|
| Ability | `dauntless_abilities.lua:132-151`: item `content/items/weapons/player/dauntless_whip`, cost 20 per lash |
| Talent | `dauntless_ability_whip` (`dauntless_talents.lua:736-754`), node `dauntless_tree.lua:49` |
| Weapon | `settings/equipment/weapon_templates/combat_abilities/dauntless_whip.lua`. Inputs `wield`, `unwield_to_previous`, `ability_pressed` (`wielded_input_hold` true), `ability_released`, `cancel` (`:85-129`) |
| Chain | `action_wield` (0.1 s) auto-queues `ability_pressed` (`:156-191`) → `action_aim_left` (dummy) → `action_whip_left` after 0.4 s (`:200-307`). The lash (kind `dauntless_whip`, consumed at start, 0.75 s) unwields at the end; another `ability_pressed` after 0.36 s chains the other side for another 20 faith (`:308-459`) |
| Bot input | Wield gives one lash. Each extra lash needs a queued `ability_pressed` |
| Hit area | Enemies in front within the shout range (dot 0.55, 0.95 with focused attacks), or very close (`extension_systems/weapon/actions/action_dauntless_whip.lua:289-360`; `talent_settings_dauntless.lua:105-153`). Damage falls off with distance (`action_dauntless_whip.lua:187-212`) |
| Damage | Profile `dauntless_whip`: attack and impact power 75, ignores shields and stagger reduction, stagger duration ×1.5 (`dauntless_damage_profile_templates.lua:61-80`) |
| Electrocution | `dauntless_whip_electrocution` 2 s on enemies within 10 m (`action_dauntless_whip.lua:224-230`; `weapon_buff_templates.lua:3055-3075`) |
| Allies | Hit only with `dauntless_ability_whip_allies` (`action_dauntless_whip.lua:72`, `:145`, `:363-400`) |

Modifiers in the tree: `whip_replenish_toughness` (`:2144`, 5% toughness per hit, max 25%), `whip_allies` (`:2168`), and the exclusive pair `whip_focused_attacks` (`:2563`) / `whip_holy_debuff` (`:2588`) in group `whip_1`. `whip_upgraded`, `whip_brittleness` and `whip_climbing_return` exist without tree nodes (`dauntless_talents.lua:755-781`, `:846-865`, `:890-914`).

Power falls from full at 0.15 of the range to a quarter at 6.25 m (`action_dauntless_whip.lua:197-202`; `total_distance = RANGE.CLOSE / 2`, `talent_settings_dauntless.lua:109`), which confirms the community claim. Community claims (kuli's guide, unverified): the lash staggers everything except mutants, monsters and captains; `whip_focused_attacks` and `whip_holy_debuff` replace the electrocution with bleed or holy stacks.

---

## Keystones

Exclusive group `keystones`: Sainted Reliquae `dauntless_keystone_spell_slinger` (`dauntless_tree.lua:1002`), God-Emperor's Beacon `dauntless_keystone_radiance` (`:1334`), Auto-Chastise `dauntless_keystone_auto_chastise` (`:1364`). The talents `inferno` and `magic_shield` (`dauntless_talents.lua:1649-1839`) have no tree node.

- Sainted Reliquae switches mode on `on_ability_used`: a combat-slot ability enters attack mode (+10% power), a grenade-slot ability enters defense mode (toughness damage ×0.85, stamina and toughness regen up). With the tranquility modifier a repeat from the same slot enters tranquility (+15% faith regen) (`dauntless_buff_templates.lua:1455-1551`; `talent_settings_dauntless.lua:215-242`). The `extra_ability_resource` modifier adds 50 max faith (`:231-233`). This keystone reads the slot, so the slot choice changes its effect.
- God-Emperor's Beacon gains stacks on hit and on block, up to 25. Spending at least 15 faith with 25 stacks triggers an 8 m explosion and consumes them (`dauntless_buff_templates.lua:1881-1990`; `talent_settings_dauntless.lua:243-296`).
- Auto-Chastise: 12 stacks (20 with `no_abilities`), +1% power and +0.5% move speed per stack, 25% damage absorption into faith (`talent_settings_dauntless.lua:357-384`; `dauntless_talents.lua:1945-2172`) (stack trigger unverified; community guides tie it to melee kills). Faith regen drops to ×0 while the ranged slot is wielded (`dauntless_buff_templates.lua:2219-2244`).

## Weapons

Sister-equippable player weapons in the local item catalog (`../darktide-devkit/tools/item_catalog.py export`, catalog 143456, filtered on `archetypes` containing `dauntless`). Sister-only families, with community names where a guide gives one:

| Item id | Community name |
|---|---|
| `melee/chainsword_2h_p2_m1` | Penitent Eviscerator |
| `melee/combatsword_shield_p1_m1`, `_m2` | Blade and Shield |
| `melee/combatsword_p4_m1`, `_m2` | Novitiate Blade (kuli's guide) |
| `melee/maul_2h_p1_m1` | Mace of the Righteous (Games Lantern) |
| `melee/blessed_shield_p1_m1`, `_m2` | (no weapon template in the catalog) |
| `ranged/crossbow_p1_m1` | Stakethrower |
| `ranged/flamer_pistol_p1_m1` | Purgatus Hand Flamer |
| `ranged/meltagun_p1_m1` | Meltagun (shared with one other archetype) |

Shared families the Sister can also equip: `chainaxe_p1`, `chainsword_p1`, `chainsword_2h_p1`, `combataxe_p1`/`_p2`, `combatsword_p2`, `powermaul_p1`, `powermaul_2h_p1`, `autogun_p1`-`_p3`, `autopistol_p1`, `flamer_p1_m1`, `shotgun_p1`/`_p2`/`_p3`, `stubrevolver_p1`.

`flamer_pistol_p1_m1` carries the keywords `ranged`, `flamer_pistol`, `p1` and no `flamer` keyword (`settings/equipment/weapon_templates/flamer_pistols/flamer_pistol_p1_m1.lua:828-832`). BetterBots' flamer close-range policy keys on `flamer` (`scripts/mods/BetterBots/ranged_meta_data.lua:388-389`) and does not cover it. `flamer_p1_m1` is already supported.

Three Sister weapon specials spend faith from the ability pool: Stakethrower 15, Novitiate Blade and Blade and Shield 20 (`settings/equipment/weapon_templates/crossbows/crossbow_p1_m1.lua:33`, `:594`, `:653-654`; `combat_swords/combatsword_p4_m1.lua:33`; `combat_sword_shields/combatsword_shield_p1_m1.lua:33`, `_m2.lua:32`). Only `combatsword_p4_m1` blesses; `combatsword_p4_m2`'s special is a sweep stab with no faith cost (`combat_swords/combatsword_p4_m2.lua:1287-1376`).

| Special | Action | What it does |
|---|---|---|
| Novitiate Blade `combatsword_p4_m1` | `action_special_bless`, kind `block`, `special_action` | 2 s uninterruptible with a movement slow; adds `melee_power_bonus_on_bless` for 40 s at 1.2 s, when the faith is paid. Valid only while that buff is down and the pool holds the cost (`combatsword_p4_m1.lua:1456-1532`) |
| Blade and Shield `combatsword_shield_p1_m1`, `_m2` | `action_bless`, kind `block`, `special_action` | Same shape; adds `block_cost_reduction_on_bless` for 40 s at 1.65 s (`combatsword_shield_p1_m1.lua:1394-1463`; `_m2.lua:1310-1379`) |
| Stakethrower `crossbow_p1_m1` | `action_bless`, kind `activate_special`, `special_action` | Arms a blessed bolt (`special_active`, 0.8 s) that the next shot spends (`disable_special_on_shoot`), and drops the zoom (`stop_alternate_fire`). Valid only with a loaded clip, no armed bolt and the cost in the pool; chained from wield, reload and both shots but not from `action_zoom`, and with no action running it starts directly (`crossbow_p1_m1.lua:205-223`, `:228`, `:496-505`, `:579-658`; `action_handler.lua:1135-1140`) |

BetterBots uses all three (rules in `sisters-tactics.md`, "Weapon blesses"): the blades through the melee special prelude (`scripts/mods/BetterBots/melee_attack_choice.lua`, family `sister_bless`), the Stakethrower through the ranged fire rewrite (`ranged_special_action.lua`). Both keep the faith reserve in `shared_rules.lua`.

The bot templates carry `maul_2h_p1_m1` and `meltagun_p1_m1` (`dauntless_banner`), `combataxe_p2_m3` and `crossbow_p1_m1` (`dauntless_prayer`). No run has shown how bots fire the meltagun: `shoot_pressed` starts a short charge (`hold_combo`) that chains into the beam once charged (`settings/equipment/weapon_templates/melta_guns/meltagun_p1_m1.lua:220-302`).

---

## BetterBots mapping and classification

### Current routing

| Variant | Path | Code | Status |
|---|---|---|---|
| Prayer, combat slot | Item fallback, profile `channel`: wield with `combat_ability_pressed`; the template chains the cast. Weapon-switch lock until the pray action spends the faith. Category `enable_shouts` | `scripts/mods/BetterBots/item_profiles.lua:24-29`, `:153-155`; `settings.lua:63-67` | Not run in game |
| Banner, buff drone, combat slot | Item fallback, profiles `place_banner` / `place_drone`: wield, then `place_aim_end` 1.3 s / 0.5 s later; no unwield input, the placement unwields. Category `enable_deployables` | `item_profiles.lua:112-133`, `:156-157`; `settings.lua:51-61` | Not run in game |
| Prayer, banner, buff drone, blitz slot | Grenade fallback with `grenade_ability_pressed`: prayer `auto_unwield`; banner and drone `aim_input = "place_aim_end"` after `aim_delay` 1.3 s / 0.5 s. Category `enable_grenades` | `grenade_profiles.lua:87-102`; `grenade_fallback.lua:219`, `:777` | Not run in game |
| Holy grenade, blitz slot | Grenade fallback, standard throw (`aim_hold`, then `aim_released`). Category `enable_grenades` | `grenade_profiles.lua:83-86` | Not run in game |
| Syringe, either slot | Item profile `syringe_use`: wield, `select_lunge_or_use` 0.4 s later, `unwield_to_previous` after 3 s if no target took it. Blitz profile `dauntless_syringe` with `no_enemy_aim` (skips the enemy aim and pre-flight). The ally is seeded into `ActionTargetAlly` through `PocketablePickup.register_ally_seed` (`sisters_abilities.syringe_seed_target`). `dauntless_syringe_ability` is in `ITEM_DRIVEN_TEMPLATES`. Setting `enable_dauntless_syringe` | `item_profiles.lua:152-165`; `grenade_profiles.lua:105-114`; `sisters_abilities.lua`; `combat_ability_identity.lua` | Specs written (`tests/sisters_abilities_spec.lua`, `tests/heuristics_sisters_spec.lua`), not run in game |
| Whip, either slot | Item profile `whip_lash`: wield, `ability_pressed` after 0.05 s, follow-up `ability_pressed` at 0.85 s for the second lash, gated by `sisters_abilities.should_block_weapon_action_input` (`whip_second_lash`). Blitz profile `dauntless_whip` (second press as follow-up). The weapon-switch lock holds during the whip's aim and lash actions (`LOCK_WEAPON_SWITCH_DURING_ACTION`). Setting `enable_dauntless_whip` | `item_profiles.lua:41-48`, `:166-180`; `grenade_profiles.lua:115-125` | Specs written, not run in game |
| Rules | One rule per ability for both slots; the holy grenade rule covers the blitz slot. Every rule is wrapped by the cross-slot faith reserve (`enable_dauntless_faith_reserve`). A build with one ability pick keeps the faith-pool placeholder `dauntless_dummy_ability_resource_pool` in the blitz slot, which holds (`dauntless_empty_slot`) | `heuristics_sisters.lua:169-445`; `shared_rules.lua:98-140`; `heuristics_grenade.lua:766-786` | Unit-tested |
| Faith HUD sound | `ActionBase._consume_ability_usage_cost` plays the host's "faith still ready" HUD sound (`play_hud_faith_ability_ready`) for any Sister that spends faith, bots included (`action_base.lua:166-175`). BetterBots hooks `UIManager.play_2d_sound` and drops that event when the spender is a bot (flag set in the `consume_ability_usage_cost` hook_safe). Bug fix, no setting; debug log `sisters suppressed bot faith HUD sound` (30 s interval) | `sisters_abilities.lua:316-358` | Specs written, not run in game |
| Placement | Bots take the remote-player path in `_place_unit` | `item_fallback.lua:336-362` | Unit-tested |
| Weapon blesses | Novitiate Blade and Blade and Shield: `special_action` prelude before the chosen melee attack, then `start_attack` at the bless's chain time (1.225 s / 1.7 s). Category `enable_melee_improvements`. Stakethrower: a shot at a priority target, hip or aimed, is rewritten into `special_action`; the next shot spends the bolt. Category `enable_ranged_improvements` | `melee_attack_choice.lua` (family `sister_bless`); `ranged_special_action.lua` (`SUPPORTED_BLESS_TEMPLATES`); `shared_rules.lua` (`faith_after_cost_keeps_reserve`) | Unit-tested, not run in game |
| Holy grenade in the combat slot | No profile and no rule (templates put it in the blitz slot) | | Unsupported |
| Talent slots | `talent_slots` in a template picks the `ability_choice` slot; a pick it leaves out takes the combat slot | `bot_profiles.lua:219-285` | Unit-tested; templates `dauntless_banner` (banner + holy grenade), `dauntless_prayer` (prayer, empty blitz), `dauntless_syringe` (syringe + banner), `dauntless_whip` (holy grenade + whip) |

### Classification

| Variant | Class | What it needs |
|---|---|---|
| `dauntless_prayer` | implemented, not validated | Wield-only profile in either slot. Rules: self emergency, low health, revive cover, protect a rescue, team emergency, monster, crowd pressure (`sisters-tactics.md`) |
| `dauntless_banner` | implemented, not validated | Placement after the wield; places at the bot's first-person position, no aim at the floor. Rules: monster, horde with allies in coherency, low team toughness, revive cover |
| `dauntless_buff_drone` | implemented, not validated | Placement after the wield; throws along the bot's facing, no aim at the enemy lane. Rules: horde, protect a rescue, peel |
| `dauntless_holy_grenade` | implemented in the blitz slot, not validated | Standard generator throw. Rule: horde of 5 with challenge 2.5 (preset offsets), blocked beyond 20 m, with no enemy within 5 m, inside 4 m and while its 15 s cloud is up; faith reserve applies. Combat slot unsupported |
| `dauntless_syringe` | implemented, not validated | Ally seed for the 0.1° precision target, wield, `select_lunge_or_use`. Rules: revive, heal, cleanse (talent), block with no ally in reach (3 m, 21 m with `syringe_dash`) |
| `dauntless_whip` | implemented, not validated | Wield profile with a gated second lash. Rules: frontal crowd, priority stagger, peel, replenish toughness (talent) |
| Faith pool | implemented, not validated | Context carries faith, max and per-slot costs. Cross-slot reserve by value tier (banner, prayer > drone, syringe > holy grenade, whip): a lower tier spends only faith that leaves the other slot's cost, or from a full pool. Weapon blesses keep their own reserve: they spend only faith above the dearer slot's cost |

## Dormant content at 1.14.2

- Talents without tree nodes: `dauntless_ability_prayer_automatic`, `_prayer_healing`, `_buff_drone_improved_life_time`, `_banner_network`, `_whip_upgraded`, `_whip_brittleness`, `_whip_climbing_return` (`dauntless_talents.lua` ranges above).
- Keystones without tree nodes: `inferno`, `magic_shield` (`dauntless_talents.lua:1649-1839`).
- `BASE_COMBAT_ABILITY` / `BASE_GRENADE_ABILITY` locals (`dauntless_archetype.lua:11-12`).
- The prayer template's conditional states read `combat_ability_charges_left` / `no_combat_ability_charges_left`, which use charges and the hardcoded `combat_ability` type (`dauntless_prayer.lua:120-133`; `settings/equipment/weapon_action_handler_data.lua:581-594`). With 0 charges the first branch never fires.

## Sources (decompiled, `7c1725139`)

- `settings/archetype/archetypes/dauntless_archetype.lua`
- `settings/ability/player_abilities/abilities/dauntless_abilities.lua`
- `settings/ability/ability_templates/dauntless_syringe_ability.lua`
- `settings/ability/archetype_talents/talents/dauntless_talents.lua`
- `settings/talent/talent_settings_dauntless.lua`
- `settings/buff/archetype_buff_templates/dauntless_buff_templates.lua`
- `settings/buff/weapon_buff_templates.lua`
- `settings/equipment/weapon_templates/combat_abilities/dauntless_{prayer,banner,area_buff_drone,syringe,whip}.lua`
- `settings/equipment/weapon_templates/grenades/holy_grenade.lua`
- `settings/equipment/smart_targeting_templates.lua`
- `settings/damage/damage_profiles/archetypes/dauntless_damage_profile_templates.lua`
- `extension_systems/ability/player_unit_ability_extension.lua`
- `extension_systems/weapon/actions/action_{dauntless_prayer,dauntless_whip,place_predicted_unit}.lua`
- `extension_systems/ability/actions/action_dauntless_syringe.lua`
- `extension_systems/dauntless_banner/dauntless_banner_{system,extension}.lua`
- `extension_systems/proximity/side_relation_gameplay_logic/proximity_dauntless_area_buff_drone.lua`
- `extension_systems/unit_templates/dauntless_{banner,buff_drone}_unit_template.lua`
- `ui/views/talent_builder_view/layouts/dauntless_tree.lua`
- `ui/views/talent_builder_view/talent_builder_view.lua`
- `ui/views/talent_builder_view/utilities/talent_layout_parser.lua`
- `utilities/attack/player_unit_status.lua`; minion disable behaviors under `extension_systems/behavior/nodes/`

Community sources:
- kuli, "[1.14.x] Sister Novitiate Talents & Mechanics" (Steam guide, updated 2026-12-10): https://steamcommunity.com/sharedfiles/filedetails/?id=3822266664
- Fatshark, "Feature Highlight: Sisters Novitiate Talents and Acts of Faith": https://www.playdarktide.com/news/feature-highlight-sisters-novitiate-talents-and-acts-of-faith
- Fatshark launch notes: https://forums.fatsharkgames.com/t/fire-faith-and-fury-the-sisters-novitiate-are-out-now/128440
- https://cixgaming.com/articles/darktide-sisters-novitiate-acts-of-faith/
- https://gamersuniverse.eu/en/darktide-acts-of-faith-sisters-novitiate-guide
- https://worldeka.com/darktide-sisters-novitiate-talent-tree-guide-all-acts-of-faith-keystones-and-best-builds-patch-1-14/

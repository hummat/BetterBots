# Mock API Audit

This file tracks the engine API surface that BetterBots tests are allowed to mock.

Scope:

- `ScriptUnit.has_extension()` / `ScriptUnit.extension()` doubles
- manager-system doubles returned from `Managers.state.extension:system(...)`
- private engine fields only where BetterBots production code reads those exact fields

Source of truth:

- decompiled source in `../Darktide-Source-Code/`
- in-game dumps only if decompiled source is ambiguous

Current status:

- Current test surface audited against decompiled source
- No current mock requires an in-game dump to disambiguate behavior
- `make patch-check` enforces the builder allowlists: every member allowed by `_apply_audited_overrides(...)` in `tests/test_helper.lua` must exist on the engine class mapped in `BUILDER_CLASSES` (`scripts/engine_api_check.lua`), inherited members included. Line numbers in the tables below are historical evidence, not the enforced contract.

## Audited extension surfaces

| Surface | Real class/system | BetterBots-tested API | Decompiled proof | Notes |
|---|---|---|---|---|
| `unit_data_system` (player) | `PlayerUnitDataExtension` | `read_component()`, `archetype_name()`, `breed()`, `breed_name()`, `is_companion()`, `is_resimulating` | `scripts/extension_systems/unit_data/player_unit_data_extension.lua:547`, `:815`, `:783`, `:787`, `:794`, private field initialized at `:163` and toggled at `:1210`/`:1214` | `is_resimulating` is a private field, not a method; tests may only mock it because production smart-targeting reads that exact field. `archetype_name()` reads `self._archetype.name` (`:815-820`) |
| `unit_data_system` (minion) | `MinionUnitDataExtension` | `breed()`, `faction_name()`, `is_companion()`, `breed_name()`, `breed_size_variation()` | `scripts/extension_systems/unit_data/minion_unit_data_extension.lua:110`, `:114`, `:118`, `:124`, `:167` | Minions do **not** expose `read_component()` |
| `locomotion_system` (player) | `PlayerUnitLocomotionExtension` | `current_velocity()` | `scripts/extension_systems/locomotion/player_unit_locomotion_extension.lua:1187` | |
| `locomotion_system` (minion) | `MinionLocomotionExtension` | `current_velocity()` | `scripts/extension_systems/locomotion/minion_locomotion_extension.lua:134` | |
| `ability_system` | `PlayerUnitAbilityExtension` | `can_use_ability()`, `action_input_is_currently_valid()`, `remaining_ability_charges()`, `max_ability_charges()`, `get_current_grenade_ability_name()`, `ability_name()`, `missing_ability_resource_until_next_charge()`, `max_regen_time_for_ability_charge()`, `has_ability_type()`, `_equipped_abilities` | `scripts/extension_systems/ability/player_unit_ability_extension.lua:613`, `:655`, `:750`, `:772`, `:896`, `:903`; at 1.13.4 `has_ability_type` `:684`, `missing_ability_resource_until_next_charge` `:1262`, `max_regen_time_for_ability_charge` `:1302`; `_equipped_abilities` initialized at `:62` | `_equipped_abilities` is private but BetterBots reads it directly. Both 1.13 resource members return seconds of cooldown for `resource_regen_per_second = 1` abilities (Hive Scum Cartel Special hold rule). `has_ability_type("pocketable_ability")` backs the one-shot `broker_syringe:carried` log |
| `action_input_system` | `PlayerUnitActionInputExtension` | `bot_queue_action_input()`, `_action_input_parsers` | `scripts/extension_systems/action_input/player_unit_action_input_extension.lua:204`, `_action_input_parsers` initialized at `:9` | `_action_input_parsers` is private but BetterBots reads it directly |
| `input_system` | `PlayerUnitInputExtension` | `bot_unit_input()` | `scripts/extension_systems/input/player_unit_input_extension.lua:46` | Used by grenade fallback aim control |
| `perception_system` (bot) | `BotPerceptionExtension` | `enemies_in_proximity()` | `scripts/extension_systems/perception/bot_perception_extension.lua:94` | |
| `perception_system` (minion) | `MinionPerceptionExtension` | `has_line_of_sight()` | `scripts/extension_systems/perception/minion_perception_extension.lua:181` | |
| `smart_tag_system` via `ScriptUnit.has_extension(unit, ...)` | `SmartTagExtension` | `tag_ids()` | `scripts/extension_systems/smart_tag/smart_tag_extension.lua:295` | Returns the live array of active IDs (empty for an untagged unit) |
| `smart_tag_system` via `Managers.state.extension:system(...)` | `SmartTagSystem` | `set_tag()`, `set_contextual_unit_tag()`, `trigger_tag_interaction()`, `unit_tag_ids()`, `tag_by_id()` | `scripts/extension_systems/smart_tag/smart_tag_system.lua:232`, `:336`, `:363`, `:482`, `:508` | `unit_tag_ids(unit)` returns the extension's array, or nil if the unit has no extension |
| `smart_tag` from `SmartTagSystem:tag_by_id(id)` | `SmartTag` | `template()`, `tagger_player()`, `tagger_unit()`, `target_unit()` | `scripts/extension_systems/smart_tag/smart_tag.lua` | Resolve each ID separately: one target can carry tags from multiple players |
| `companion_spawner_system` | `CompanionSpawnerExtension` | `companion_units()`, `should_have_companion()`, `spawned_unit_lookup()` | `scripts/extension_systems/companion_spawner/companion_spawner_extension.lua:295`, `:315`, `:339` | No `companion_unit()` method exists. Skitarii skulls register here too (`scripts/extension_systems/unit_templates/minion_companion_servo_skull_unit_template.lua:133`, `:220`). `spawned_unit_lookup(special_rule)` returns the skull spawned for one variant rule (`utilities/spawn_companions_from_talent.lua:10-64`); `servo_skull_order.lua` uses it for the inject and flamer skulls |
| `coherency_system` | `UnitCoherencyExtension` | `current_radius()` | `scripts/extension_systems/coherency/unit_coherency_extension.lua:148` | |
| `talent_system` (player) | `PlayerUnitTalentExtension` | `has_special_rule()`, `talents()` | `scripts/extension_systems/talent/player_unit_talent_extension.lua:94`, `:90` | `talents()` returns `{ [name] = tier }` flat table |
| `talent_system` (husk) | `PlayerHuskTalentExtension` | `has_special_rule()` | `scripts/extension_systems/talent/player_husk_talent_extension.lua:99` | Husk does not expose `talents()`; do not mock it there |
| `buff_system` | `PlayerUnitBuffExtension` (via `BuffExtensionBase`) | `current_stacks()`, `remove_externally_controlled_buff_with_linger()`, `_buffs` | `scripts/extension_systems/buff/buff_extension_base.lua:565`, `scripts/extension_systems/buff/buff_extension_interface.lua:8`; at 1.13.4 `remove_externally_controlled_buff_with_linger` `scripts/extension_systems/buff/player_unit_buff_extension.lua:566`; at 1.14.2 `_buffs` initialized `buff_extension_base.lua:74`, appended `:538` | Returns 0 for absent stacking buffs. The linger removal is only mocked to drive the vanilla `ProximityBrokerStimmField._make_linger` body in `tests/airlock_guard_spec.lua`. `_buffs` is private (array of buff instances); `target_selection.lua` reads it to find the bot's own `adamant_execution_order` buff, since no public accessor returns a buff instance |
| `behavior_system` | `BotBehaviorExtension` + `AiBrain` | `_brain`, `_brain._blackboard` | `scripts/extension_systems/behavior/bot_behavior_extension.lua:83`, `:1048`; `scripts/extension_systems/behavior/ai_brain.lua:8` | Private fields, but production sprint code reads them directly |

## Audited manager-system doubles

| Surface | Real class/system | BetterBots-tested API | Decompiled proof | Notes |
|---|---|---|---|---|
| `side_system` | `SideSystem` | `side_by_unit`, `sides()`, `get_side_from_name()` | `scripts/extension_systems/side/side_system.lua:21`, `:130`, `:142` | Sprint, heuristics, and hazard tests. `relation_side_names()` / `relation_units()` belong to `Side` (`side.lua`), so tests put them on the side tables inside `side_by_unit`, never on the system double |
| `liquid_area_system` | `LiquidAreaSystem` | `find_liquid_areas_in_position()`, `is_position_in_liquid()` | `scripts/extension_systems/liquid_area/liquid_area_system.lua:176`, `:162` | Hazard detection tests |
| `group_system` | `GroupSystem` | `_is_server`, `_bot_groups`, `bot_groups_from_sides()` | `scripts/extension_systems/group/group_system.lua:37`, `:53`, `:217` | `_bot_groups` only initialized when `_is_server == true`; nil on dedicated-server clients |

## Audited engine object fields

| Object | Real class | Field/method | Decompiled proof | Server-only? | Notes |
|---|---|---|---|---|---|
| `Side` | `Side` | `valid_human_units` | `scripts/extension_systems/side/side.lua:36` | Init: both. Populated: both | |
| `Side` | `Side` | `valid_player_units` | `scripts/extension_systems/side/side.lua:38` | Init: both. Populated: both | |
| `Side` | `Side` | `ai_target_units` | `scripts/extension_systems/side/side.lua:47` | Init: both (`{}`). **Populated: server-only** (`_update_enemy_frame_tables` inside `_is_server` gate, `:486`) | Always empty on dedicated-server clients — not a crash but silent misbehavior |
| `Side` | `Side` | ~~`valid_bot_units`~~ | **DOES NOT EXIST** | N/A | Former `healing_deferral.lua` test double bug, fixed 2026-05-03. `doc-check` now rejects this field in source and specs. |
| `BotGroup` | `BotGroup` | `_bot_data` | `scripts/extension_systems/group/bot_group.lua:35` | Server-only (BotGroup instances only created server-side) | Dict keyed by unit |
| `BotGroup` | `BotGroup` | `_side` | `scripts/extension_systems/group/bot_group.lua:34` | Server-only | |
| `BotGroup` | `BotGroup` | `_broadphase_system` | `scripts/extension_systems/group/bot_group.lua:17` | Server-only | |
| `BotGroup` | `BotGroup` | `_available_mule_pickups` | `scripts/extension_systems/group/bot_group.lua:32` | Server-only | |
| `GroupSystem` | `GroupSystem` | `_bot_groups` | `scripts/extension_systems/group/group_system.lua:53` | **Yes** — only set inside `if is_server then` | Nil on dedicated-server clients; guard before access |
| `GroupSystem` | `GroupSystem` | `_is_server` | Inherited from `ExtensionSystemBase` | Both | |
| `NavMeshManager` | `NavMeshManager` | `nav_world()`, `client_traverse_logic()` | `scripts/managers/nav_mesh/nav_mesh_manager.lua:589`, `:579`; `_traverse_logic` built only in `if not is_server then` at `:78-83` | **`client_traverse_logic()` is client-only**: nil on the server, which includes every SoloPlay host | `GwNavQueries.raycast` raises a `bad argument` error on an explicit nil traverse logic (froze a SoloPlay run); server code uses the 3-argument form (`bt_shoot_liquid_beam_action.lua:598`). The scenario harness spec's raycast double enforces this |
| `PlayerUnitWeaponExtension` | `PlayerUnitWeaponExtension` | `_unit` | `scripts/extension_systems/weapon/player_unit_weapon_extension.lua:37` | Both | Read by the `stop_action` hook (`item_fallback.on_weapon_stop_action`); the item fallback spec's double exposes only this field |
| `PlayerUnitBuffExtension` (any `class()` object) | `class()` instances after `delete()` | `__deleted` | `scripts/foundation/utilities/class.lua:86-95` | Both | `delete()` sets `__deleted = true` and swaps in `destroyed_mt`, whose `__index` raises `Cannot access property ... on destroyed object` (`:5-11`). `rawget(obj, "__deleted")` is the only safe liveness read. Used by the Stimm Field teardown guard (`airlock_guard.lua`); `tests/airlock_guard_spec.lua` destroys its double the same way |
| `ActionShoot` (inherited by `ActionShootProjectile`) | `ActionShoot` | `_is_grenade_ability_weapon`, `_ability_extension`, `_set_current_ammo()` | `scripts/extension_systems/weapon/actions/action_shoot.lua:123`, `:124`, `:1206-1218`; subclass `action_shoot_projectile.lua:9` | Both | Read by `charge_tracker.handle_grenade_weapon_ammo`; `tests/charge_tracker_spec.lua` builds the action double with only these fields, and its ability double adds the real `remaining_ability_charges()` (`player_unit_ability_extension.lua:710`) |
| `grenade_ability_action` component | `player_unit_data_component_config.lua` | `current_action_name`, `start_t` | `scripts/extension_systems/unit_data/player_unit_data_component_config.lua:839`, `:842` | Both | `servo_skull_order.lua` reads `start_t` to wait out `action_aim`'s 0.1 s `minimum_hold_time` before `block_cancel` (`action_handler.lua:1019-1026`); `tests/servo_skull_order_spec.lua` sets `start_t` to the fixed frame the double's action starts |
| Buff instance in `BuffExtensionBase._buffs` | `Buff` (and subclasses `ProcBuff`, `ServerOnlyProcBuff`) | `template()`, `template_data()` | `scripts/extension_systems/buff/buffs/buff.lua:670`, `:919`; `ServerOnlyProcBuff` inherits both (`server_only_proc_buff.lua:5`, `proc_buff.lua:9`) | Both (the `adamant_execution_order` buff itself is server-only, so present on a Solo Play host) | `target_selection.lua` reads `template().name` and the Execution Order `template_data().targets` mark table (`adamant_buff_templates.lua:1003`, `:951`); `tests/target_selection_spec.lua` builds instance doubles with only these two methods |

## Audited engine globals and managers

Native engine APIs have no Lua definition in the decompiled source, so the proof is a vanilla call site
that shows the argument and return order.

| Global | Mocked API | Decompiled proof | Notes |
|---|---|---|---|
| `GwNavQueries` | `raycast(nav_world, from, to, traverse_logic)` returns `success, position` | `scripts/extension_systems/group/bot_group.lua:814-824` | On failure `position` is the navmesh boundary hit. Charge-nav wall check |
| `PhysicsWorld` | `raycast(physics_world, from, direction, length, "closest", ...)` returns `hit, position, distance, normal, actor` | `scripts/extension_systems/behavior/nodes/actions/bt_chaos_hound_leap_action.lua:315` | Charge-nav wall check, mule pickup line of sight |
| `World`, `Unit` | `World.physics_world(Unit.world(unit))` | `scripts/extension_systems/character_state_machine/character_states/utilities/hang_ledge.lua:126-127` | Charge-nav wall check |
| `Managers.state.difficulty` | `get_challenge()` | `scripts/managers/difficulty/difficulty_manager.lua:68` | Created in `gameplay_init_step_managers.lua`; nil outside a mission. Human timing `auto` profile |
| `CompanionServoSkullAbility` (`scripts/utilities/companion/companion_servo_skull_ability`, stubbed through `package.loaded`) | `validate_target_func_inject_ally_ability(target_unit, ability_extension, companion_unit)` and `validate_target_func_flamethrower_ability(position_valid, ability_extension, companion_unit)`, each returning a boolean | `scripts/utilities/companion/companion_servo_skull_ability.lua:328-389`, `:266-292` | Lua module, not a native API. `servo_skull_order.lua` calls the engine validators directly; `tests/servo_skull_order_spec.lua` replaces them with per-ally and per-skull booleans |
| `Quaternion`, `Vector3` | `Quaternion(axis, angle)`, `Quaternion.look(direction, up)`, `Quaternion.multiply(a, b)`, `Vector3(x, y, z)`, `Vector3.up()`, `Vector3.right()` | `scripts/extension_systems/weapon/actions/utilities/ballistic_raycast.lua:17`; `scripts/extension_systems/input/bot_unit_input.lua:170-200` | `tests/servo_skull_order_spec.lua` records the look direction and the right-axis pitch of the flamer aim rotation instead of doing quaternion math |
| `ProfileUtils` (`scripts/utilities/profile_utils`) | `bot_character_name(profile)` returns a name from `BotSettings.bot_names[profile.archetype.breed][profile.gender]` or `"<bot_character_name>"` | `scripts/utilities/profile_utils.lua:727-741`; called from `scripts/loading/profile_synchronizer_host.lua:217` | `tests/bot_profiles_spec.lua` transcribes the function with a one-name `human` list. Plain Lua module, so it is hooked through `hook_require`, not a class name |
| `LocalProfileBackendParser` and `PlayerTalents` | `parse_profile(profile, character_id)` preserves selected nodes and point budgets and initializes `runtime_talents`; `add_archetype_base_talents(profile, talents)` merges base talents for unclaimed slots | `scripts/utilities/local_profile_backend_parser.lua:22-35`, `scripts/utilities/player_talents/player_talents.lua:79-110` | `tests/bot_profiles_spec.lua` mirrors both calls. The Stimm Lab spec reads selection tiers as `TalentLayoutParser.profile_specialization_node_points_spent` does (`talent_layout_parser.lua:829-852`) |
| `Managers.state.player_unit_spawn` | `owner(unit)` returns the owning `Player`; the double's player carries `remote` and `is_human_controlled()` | `scripts/managers/player/player_unit_spawn_manager.lua:297`; `HumanPlayer.is_human_controlled` `scripts/managers/player/human_player.lua:94`, `BotPlayer` `bot_player.lua:25`; `remote` read at `scripts/settings/fx/effect_templates/companion_servo_skull_aim_on_ground_effect.lua:23-24` | `tests/vfx_suppression_spec.lua` transcribes the decal template's `start()` ownership lines and checks the bot-owner wrap |
| `MinionSpawnManager` (`scripts/managers/minion/minion_spawn_manager`) | `spawn_minion(self, breed_name, position, rotation, side_id, optional_param_table)` returns the spawned unit; `replacement_breed(self, breed_name)` returns the swapped breed name or nil | `scripts/managers/minion/minion_spawn_manager.lua:121-247`, swap at `:122-126`; `replacement_breed` `:36` | `tests/skill_adaptation_spec.lua` double fills `BLACKBOARDS[unit]` on spawn, as the real spawn does through the blackboard extension. Skill tracking reads the final breed through `replacement_breed`, never the argument |
| `BLACKBOARDS` | Global table keyed by unit, value is the unit's blackboard; the kill's `_attack_table.target_blackboard` is the same table | `scripts/global_tables.lua:5`; filled at `scripts/extension_systems/blackboard/blackboard_extension.lua:10`; `target_blackboard` at `scripts/utilities/attack/attack.lua:801`, `:847` | Special clear time matches spawn to kill through this table. The spec saves and restores the global around each test |
| `StatsManager.record_private` (`scripts/managers/stats/stats_manager`) | `record_private(self, stat_name, player, ...)` with the argument lists after `player`: `hook_ranged_attack_concluded` (`hit_minion, hit_weakspot, killing_blow, last_round_in_clip`), `hook_sweep_finished` (`num_hit_enemies, num_killed_enemies, combo_count, hit_weakspot, is_heavy`), `hook_dodged_attack` (`breed_name, attack_type, dodge_type, ...`), `hook_blocked_damage` (`weapon_template_name, damage_absorbed`), `hook_toughness_broken` (none), `hook_damage_taken` (`damage_dealt, attack_type, attacker_breed`), `hook_kill` (`_attack_table`) | `scripts/managers/stats/stats_manager.lua:1033`; callers `action_shoot.lua:1179`, `action_sweep.lua:963`, `dodge.lua:224`, `hit_scan.lua:193`, `attack.lua:857`, `:881`, `:897`, `player_unit_toughness_extension.lua:498`; attack types `attack_settings.lua:20` | Lua method, not a native API. `tests/skill_adaptation_spec.lua` calls the hooked function with these argument lists for the human player and for a bot player |
| `Mods.lua.os` (DMF's copy of the Lua `os` library, `mods/dmf/scripts/mods/dmf/modules/debug/table_dump.lua:15`) | `execute(command)` returns the command's exit status | No Lua definition; in-game probe 2026-12-05: `start "" "<copy of the report>"` returned 0 under Proton and made a desktop-portal `OpenFile` call | `tests/skill_report_spec.lua` records the command and returns a chosen status. `Application.open_url_in_browser` is not mocked: in the same probe it made no portal call for a `file://` URL while an https URL opened, so a double that "opens" local files would hide the bug the report command had |

## Rules

- Add new shared builders to `tests/test_helper.lua` before spreading a new extension family across specs.
- If production code reads a private engine field, the audit must record the exact file and line where that field exists.
- If decompiled source does not prove a method/field exists, do not mock it. Get an in-game dump first.
- Player inventory belongs behind `unit_data_system:read_component("inventory")`; do not mock or read a direct `unit.inventory` field on player/bot units. Lua `Unit` userdata can throw on arbitrary `__index` reads.
- When mocking engine systems that have server-only initialization (e.g. `GroupSystem._bot_groups`), test both server and non-server paths if production code can reach both.
- Audited shared builders in `tests/test_helper.lua` must reject unknown override keys at construction time. If a test needs a newly verified method, update this audit file and the builder allowlist in the same change.
- `scripts/doc-check.sh` hard-fails on ad-hoc raw table literals for the audited `ScriptUnit` extension families above and for audited `Managers.state.extension:system(...)` doubles. Extend that check when a new audited family is added.

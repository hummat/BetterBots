# Research & Reference Data

Detailed findings from decompiled source analysis, API research, and implementation investigations.
MEMORY.md has brief summaries — this file has the full details.
Engine facts re-verified against Darktide 1.14.3 (`Darktide-Source-Code` commit `185d23f04`); paths under `scripts/`.
Dated sections below are historical findings; their BetterBots status may have moved on.

## Ability template patterns (from decompiled source)
Source: top-level `action_inputs` in `settings/ability/ability_templates/*.lua` (1.14.3).
- Stance abilities: single `stance_pressed` input, instant activation. Tier 1.
  - `adamant_stance`, `broker_focus`, `broker_punk_rage`, `cryptic_precision_stance`, `ogryn_gunlugger_stance`, `psyker_overcharge_stance`, `zealot_invisibility`.
- Single-press `ability_pressed`: `cryptic_discharge`, `cryptic_discharge_base`. Single `aim_pressed`: `cryptic_force_field`, `cryptic_servo_skull_order_base`.
- Charge/dash/aimed abilities: two-step `aim_pressed` → hold → `aim_released` (+ `block_cancel`). Tier 2.
  - `adamant_charge`, `adamant_whistle` (no cancel), `cryptic_chordclaw`, `cryptic_servo_skull_order`, `dauntless_syringe_ability`, `ogryn_charge`, `zealot_dash`.
- Shout abilities: `shout_pressed`/`shout_released` (+ `block_cancel`). Tier 2.
  - `adamant_shout`, `ogryn_taunt_shout`, `psyker_shout`.
- Veteran templates use `combat_ability_pressed`/`combat_ability_released` (+ `block_cancel`).
  - `veteran_combat_ability`, `veteran_stealth_combat_ability`.
- Item-based abilities: no `ability_template` field → Tier 3 fallback.
  - `zealot_relic`, `psyker_force_field*`, `adamant_area_buff_drone`, `broker_ability_stimm_field`.
  - Sisters prayer, banner, buff drone, holy grenade and whip. All Sisters abilities spend faith (`usage_cost_type = "resource"`, `player_abilities/abilities/dauntless_abilities.lua`).
- Grenades/blitz: mostly no `ability_template`, handled by the grenade fallback. Exceptions are `adamant_whistle`, `cryptic_force_field` and the `cryptic_servo_skull_order*` templates.

## Bot system docs (added 2026-03-05)
- `docs/bot/behavior-tree.md` — 14-node priority hierarchy, all conditions, blackboard
- `docs/bot/combat-actions.md` — action node lifecycles, utility scoring curves
- `docs/bot/perception-targeting.md` — dual scoring, gestalt weights, 5m broadphase
- `docs/bot/navigation.md` — GwNav, 9-level destination priority, teleport at 40m
- `docs/bot/input-system.md` — two-pathway architecture, ActionInputParser ring buffer
- `docs/bot/profiles-spawning.md` — all vanilla bots = veteran, zero talents, tiered weapons
- Key finding: `enemies_in_proximity()` is too coarse for ability triggers — perception exposes challenge_rating, breed, distance, LoS, health/toughness
- **Perception inconsistency**: `target_enemy`/`target_enemy_type` (BT single-target) can disagree with `challenge_rating_sum`/type counts (broadphase scan). Trust aggregates for heuristic tuning, use single-target only for boolean checks (`target_is_monster`, `target_is_super_armor`). Documented in `docs/dev/known-issues.md`.

## Tactics docs (added 2026-03-05)
- 6 files: `docs/classes/{veteran,zealot,psyker,ogryn,arbites,hive-scum}-tactics.md`
- Community-sourced USE WHEN / DON'T USE / PROPOSED BOT RULES per ability with confidence levels
- Key design findings for #2 implementation:
  - Not a uniform threat-score model — each class needs different signals
  - Psyker: Peril-budget-gated (access via `unit_data_extension:read_component("warp_charge").current_percentage`)
  - Hive Scum: toughness-reactive (both stances activate at < 40% toughness)
  - Ogryn Taunt: ally health awareness (only if Ogryn can survive aggro)
  - Veteran: Voice of Command vs Executioner's Stance share template, need `class_tag` detection
  - Cooldown length matters: 20s (Arbites Charge) = liberal, 60s (Point-Blank Barrage, `talent_settings_ogryn.lua:198`, unchanged in 1.14.3) = conservative

## Stage 1 research findings (2026-03-06)
- `docs/classes/grenade-inventory.md` — 19 grenade/blitz templates mapped. ALL lack `ability_template` (except `adamant_whistle`). Need item-based fallback. (1.14.3 adds Skitarii `cryptic_force_field` and `cryptic_servo_skull_order*`, which have templates, plus Sisters' faith-cost items.)
- `docs/classes/character-state-api.md` — full state detection reference. Key: `movement_state.is_dodging`, `lunge_character_state.is_lunging/.is_aiming`, `character_state.state_name`
- Tier 3 root cause: mod's `followup_delay` too short vs actual action durations (drone: 0.24s vs 1.9s needed). Fix values known.
- Stance cancellation (#12): Tier 1 stances have NO release input, `transition="stay"` is one-way. Need template injection or `stop_action()`.
- Revive protection (#20): DONE — `blackboard.behavior.current_interaction_unit ~= nil` blocks ability during any interaction.
- Ability suppression (#11): DONE — `_is_suppressed(unit)` checks dodging, falling, lunging, jumping, ladder, moving platform. Guards placed AFTER "keep running" fast path so in-progress abilities complete.
- Scrier's Gaze fix (#27): DONE — blocks warp weapon attacks at the configurable `warp_weapon_peril_threshold` (default `≥99%`) via `bot_queue_action_input`. Root cause: explosion only on additional peril generation at 100%, not from stance itself.
- Bot venting (#30): NEW — bots can't actively vent warp weapons. BT has vent node but sends wrong action_input ("reload" vs "vent"). Approach: piggyback on existing BT, translate reload→vent in hook.
- 7 issues implementation-ready: #6, #8-T1, #10, #13, #15, #18, #21

## Bot healing architecture (3 independent subsystems)
- **Health stations**: `bot_behavior_extension._update_health_stations()` — has queue system comparing bot vs human damage. Already fairly human-favoring (`bot_dmg < human_dmg * 2` = defer when human has >50% of bot's damage).
- **Deployed med-crates**: `BotGroup._update_pickups_and_deployables_near_player()` → `health_deployable` field. NO human-priority check. 10-15m scan range, `deployable_type == "medical_crate"`.
- **Pocketable pickups** (carried med-kits/wound cures): `BotGroup._update_mule_pickups()` → `mule_pickup` field. NO human-priority check. Bot carries item in inventory slot.
- `_update_health_deployables()` is a RED HERRING — only sets boolean `needs_non_permanent_health`, doesn't scan for pickups.
- Med-kit vs wound cure: different slots (`slot_pocketable` vs `slot_pocketable_small`), different heal types (`heal_types.medkit` = green only, `heal_types.blessing_syringe` = corruption + green).

## Talent detection API
- `talent_extension:talents()` (`extension_systems/talent/player_unit_talent_extension.lua:86`) returns `{ talent_name = tier, ... }`. It is empty for vanilla bots.
- `talent_extension:has_special_rule("rule_name")` (`:96`) checks the special rules computed from talents.
- Martyrdom keystone: the talent ID is `zealot_martyrdom` (`zealot_talents.lua:928`) and the buff is `zealot_martyrdom_base` (`zealot_buff_templates.lua:1331`). `zealot_martyrdom_grants_ally_power_bonus` is a modifier talent, not the base keystone.
- Vanilla bots always have `talents = {}`. Talents exist only on BetterBots' built-in profiles or with Tertium 5/6.

## API gotchas
- `Health.damage_taken_percent()` does NOT exist. Use `1 - Health.current_health_percent(unit)` (`utilities/health.lua:43`). Only `Health.permanent_damage_taken_percent` exists (`:91`).
- `buff_extension:has_buff_name()` does NOT exist. Use `buff_extension:current_stacks("buff_name") > 0` (`extension_systems/buff/buff_extension_base.lua:659`). Related: `has_buff_using_buff_template` (`:818`), `has_keyword` (`:954`).
- `ScriptUnit.extension(unit, system)` in the 1.14.3 Lua source returns nil on a miss: `Entities[unit][system_name]`, no assert (`foundation/utilities/script_unit.lua:49-54`). `ScriptUnit.has_extension` is the same lookup through `_local_extension` (`:61`). The old note that `.extension()` throws does not match this source. Engine code calls `.extension()` and dereferences the result, so a missing extension still errors at the first method call. Rule: in mod code use `has_extension` + nil check unless you have a structural guarantee the extension exists.
- **`fassert` throws in the 1.14.3 source.** `_fassert` (`foundation/utilities/error.lua:37-45`) returns on a truthy condition and otherwise calls `error(error_message)`. `fassert`, `debug_fassert` and `release_fassert` all route to it (`:47-52`); `ferror` also throws (`:54-58`). An earlier revision of this note called `fassert` a no-op, citing `error.lua:41`; that is stale. For BetterBots guards that must fire, still prefer an explicit `if not cond then error(msg) end` so the guard doesn't depend on engine globals.
- **`warp_charge` component is zero-initialized on every player unit, not just psykers.** `PlayerUnitTalentExtension._init_components` (`scripts/extension_systems/talent/player_unit_talent_extension.lua:43-51`) writes `warp_charge.current_percentage = 0` on every player without an archetype guard. Calling `unit_data_extension:read_component("warp_charge").current_percentage` on a veteran/zealot/ogryn/arbites bot returns exactly `0`, not `nil`. Any gate of the form `peril_pct ~= nil` therefore treats every non-psyker bot as "psyker with 0 peril". Use `peril_pct ~= nil and peril_pct > 0` for "has meaningful peril", or filter by archetype if you actually need "is a psyker". The grenade-fallback idle hold log gate is the canonical post-fix example.
- **Minion vs Player extension class split — runtime guard pattern.** `unit_data_system` and `locomotion_system` return different classes for player units vs minion units (full table in `docs/dev/debugging.md` and `docs/dev/mock-api-audit.md`). When the same code path can receive both — for example `_target_velocity` resolving the current target's velocity — duck-type the method before calling:

```lua
local ext = ScriptUnit.has_extension(unit, "unit_data_system")
if ext and ext.read_component then
    -- Player path: read warp_charge, character_state, etc.
else
    -- Minion path: use breed() / faction_name() / locomotion_system fallback
end
```

  Discovered 2026-04-12 when `read_component("locomotion")` on a minion's `unit_data_system` extension produced 15k errors per session (`grenade_fallback.lua` target velocity lookup). The mock-api-audit and `make doc-check` enforcement catch this in tests; the runtime guard catches it in production.
- **In-mission minion spawn API** (useful for scenario harnesses, e.g. `#100`, and for ad-hoc debug commands that need a specific enemy composition):

  ```lua
  Managers.state.minion_spawn:spawn_minion(breed_name, position, rotation, side_id, spawn_params)
  ```

  Verified call sites in the `creature_spawner` mod (`creature_spawner.lua:481, 568`). `breed_name` is a string from `scripts/settings/breed/breeds/...`; `side_id = 2` for enemies in standard missions. The fifth argument is `optional_param_table`, used as the spawn temp data or replaced by `request_param_table()` (`scripts/managers/minion/minion_spawn_manager.lua:129-136`). `minion_spawn_manager.lua` never reads `ignore_sp_budget` in 1.14.3, so that flag does nothing at this call. Hook after `GameplayStateRun.on_enter` rather than at mod load — `Managers.state.minion_spawn` is not initialized until mission state loads. Not applicable in training grounds (uses `shooting_range_scenarios` instead, no bots there). `creature_spawner` can be referenced for usage patterns but is not a required dependency.

## Performance
- Current overhead is negligible — mod reads engine-cached data, no new scans/raycasts/pathfinding
- `build_context` (heaviest function) cached per unit per fixed_t, runs once per bot per frame
- Heuristics are pure arithmetic — sub-microsecond
- Full analysis + growth risk matrix documented in `docs/dev/architecture.md` "Performance analysis" section
- **Watch list for perf-sensitive issues**: #13 (navmesh queries — gate behind heuristic, cache negatives), #22 (utility scoring — keep context cache), #23 (melee selection — cache weapon template reads), hook count (consolidate if >10 per-frame hooks)

## Log analysis patterns
- **DO** grep for: `fallback queued`, `fallback held`, `fallback blocked`, `charge consumed`, `fallback item`
- **DO NOT** grep for: `decision:`, `activate.*true`, `-> true`. These patterns don't exist in the log format
- Combat activity filter: `rg "BetterBots DEBUG:" <log> | grep -v "nearby=0\|patch\|logging\|loaded\|metadata\|GameplayState\|condition"`
- Activations only: `rg "fallback queued|charge consumed" <log>`
- See `docs/dev/debugging.md` for full grep recipes and log pattern reference

# Known Issues and Risks

## Current post-release validation gates

The v1.2.3 forced `slot_unarmed` release (`released weapon lock for forced slot_unarmed during <ability>`) has unit coverage only; no run has hit it. The other v1.2.3 gates are closed: the 2026-07-25 AirGPU runs confirmed the stance/grenade half, v1.3.0 removed the BT-enter gate together with the `BtBotActivateAbilityAction.enter` hook, and v1.3.0, v1.5.0 and v1.5.1 cold-booted cleanly with BetterBots first and last. See `docs/dev/validation-tracker.md`.

## High severity

1. **Open, not reproduced: native crash after an Ogryn bot taunted a Crusher (v2.3.0).** Nexus report of 2026-12-29, game 1.14.0-b842021, Havoc 19 on a Carnival level, Ogryn bot on the Feel No Pain preset (`ogryn_carapace`). The `/bb_log` report shows `Access violation (0xc0000005)` in engine build `a15a99db...`, `accessing address 0000000000000000 from 0000000000000000`: the game jumped to a null address. It has no Lua stack, and v2.3.0's `/bb_log` left out the engine's `<<Callstack>>`, so the cause is unknown. The taunt is what the player saw last; nothing yet ties it or BetterBots to the crash. No crash log on the tower has this address pair. The reporter's Nexus account is closed, so expect no full log. Next check: an autopilot run with `ogryn_carapace` against Crushers. `/bb_log` now copies the callstack, so another report should show which engine module was running.

1. ~~Game crashes when a bot fights on its way to a hogtied ally~~ **Fixed in v2.3.0; guard validated in game on 2026-12-28 (run `2026-12-28-tower-autopilot-hogtied-segment-guard`).** Nexus report (DragonKnightLancer1337): `bt_bot_melee_action.lua:686: attempt to compare number with nil`. Since v2.0.0 bots go and rescue hogtied allies (#112). Vanilla's melee engage check compares the bot's main-path segment with that of the ally it aids and does not handle a missing one, and hogtied allies have none, because the engine tracks segments only for `valid_player_units`. The rescue makes them aid targets, which vanilla perception never does. The engagement leash hook now hides the follow unit from that check when a segment is missing. The report has no log, so the trigger is inferred from the source: this is the only comparison near that line whose right side can be nil (shipped line numbers differ from the decompiled ones, where it is line 702). In v2.0.0 to v2.2.0, setting "Rescue hogtied allies within (m)" to 0 avoids it.

1. ~~Bots crash Darktide 1.14 when they score an enemy~~ **Fixed in v1.5.1; validated in run `2026-12-08-tower-114-compat`.** Nexus report (THEphoenix0): the game crashed on meeting an enemy after the 1.14 update. 1.14 replaced `SmartTagSystem:unit_tag()` with `unit_tag_ids()` and `tag_by_id()`, and BetterBots' target scoring still called the old method. Target scoring, pinging, smart-tag orders and companion tags now read each tag on a unit by ID. The engine API audit missed it because target scoring fetches the smart-tag system from the extension manager instead of `ScriptUnit`; the audit now checks those calls too.

1. ~~Item abilities and item grenades/blitzes never fire on Darktide 1.13~~ **Fixed in v1.2.4 (#118); validated in five AirGPU runs on 1.13.2 (2026-10-11).** Nexus report (DiomedeBro): Zealot Chorus stopped working after 1.13. 1.13.0 removed the per-weapon-template `combat_ability` / `grenade_ability` action inputs BetterBots queued to enter the item slot; the engine drops unknown queued inputs with only an info line, so the relic, force field, drone, and every item grenade/blitz silently stopped. 1.13.0 also replaced `use_ability_charge` with `consume_ability_usage_cost`, which left the charge hook (fallback completion, team cooldown, consumed events) dead and `/bb_state` calling removed cooldown methods. The fix queues the shared `wield` input with raw input `combat_ability_pressed` / `grenade_ability_pressed`, lets that request through BetterBots' own wield blocker, moves the charge hook, completes quick-throw blitzes (Zealot knives, Broker flash) that fire without a slot switch, and reads `inventory_item_reference` for their projectile aim. `make patch-check` now verifies every literal queued input against the decompiled templates. The reported 1.13.0 Mourningstar crash is not explained by this and remains open pending a log; none of the five runs crashed there.

1. ~~Zealot relic bot spends both charges back to back on Darktide 1.13~~ **Fixed in v1.2.4 (#118); unit-tested only.** Found in the 2026-10-11 AirGPU runs. 1.13 shortened `action_zealot_channel` from 5.5 s to 3.67 s, which ends the channel before the `channel` item profile's 5.6 s unwield delay. BetterBots' sequence lock still held `slot_combat_ability`, so it redirected the engine's `wield_previous` back to the relic, and the relic template re-channels on wield while a charge remains. The lock now releases once the charge is confirmed spent, for item profiles without an unwield input. Runs 3 to 5 had only one-charge relic bots, so the re-channel itself was never reached again in game; they show the relic bot returning to its weapon after each channel with no redirect.

1. ~~Built-in bot profiles fail to load on Darktide 1.13~~ **Fixed in v1.2.4 (#118); validated in AirGPU run 3.** Found in the 2026-10-11 AirGPU runs: `profile parse failed for zealot: ... player_talents.lua:42: attempt to index local 'talent_data' (a number value)`, so bots kept their vanilla loadout. 1.13 stores each profile talent as `{ tier, target_slot, node_name }`; the templates still list `name = tier`. `bot_profiles.lua` now builds the table from the archetype talent tree, the way `TalentLayoutParser` does for player characters, and gives each bot its own copy.

1. ~~Item abilities time out when the bot starts a grenade or blitz in the same moment~~ **Fixed in v1.2.4; validated in AirGPU run 5.** Found in the 2026-10-11 AirGPU run 4: a Zealot bot queued the relic wield in the same frame as a knives throw, then again 0.2 s into the next throw, and both relic attempts ended in `wield timeout`. The grenade's weapon-switch block swallowed the relic's slot switch. The `grenade sequence active` gate only covered template abilities, and the grenade side's `combat ability active` gate missed the item until `slot_combat_ability` was actually wielded. New item attempts now wait while a grenade sequence runs (`fallback item blocked <ability> (grenade sequence active for <grenade>)`), and grenades wait while an item is in `waiting_wield` (`grenade blocked: combat ability active`).

1. ~~BetterBots runs unhooked after a DMF hot reload, then bots crash in vanilla melee attack selection~~ **Fixed in v1.2.4 (#116); re-hooking validated in AirGPU run 4 (2026-10-11), string-metadata crash path unit-tested only.** Reported crash: `bt_bot_melee_action.lua:347: attempt to perform arithmetic on local 'attack_range' (a nil value)` with `attack_meta_data = "action_unzoom"`. Two independent defects. First, `dmf.hooks_unload()` restores every engine function on `Ctrl+Shift+R`, but BetterBots' hook-install sentinels were booleans written onto the persistent engine class tables, so every installer short-circuited and the reloaded mod never re-hooked anything. Sentinels now store the current load's identity (module table `M`, `LOAD_TOKEN` in `BetterBots.lua`), and the four modules that wrap engine fields outright — which DMF never restores — install through a persistent wrapper registry that unwraps the previous load's wrapper (and only ours, so a foreign mod's wrapper stays in the chain); `human_likeness.lua` uses the matching snapshot registry for the plain `BotSettings` values it patches. Second, vanilla `BtBotMeleeAction._choose_attack` scores every `pairs` entry of `weapon_template.attack_meta_data`, so a plain string field (`unaim_action_name = "action_unzoom"`, shipped by `bot_lasgun_killshot`) either wins and crashes `_calculate_melee_range` on `max_range`, or — once the bot is outnumbered — crashes the scoring loop itself on `arc > 1`. BetterBots now hands vanilla only scoreable entries and normalizes the result. In run 4, `Ctrl+Shift+R` re-installed the melee hooks and the `consume_ability_usage_cost` hook with zero rehook warnings; no bot carried a `bot_lasgun_killshot` weapon, so the string entries never reached vanilla scoring in game.

1. ~~Ogryn animation-event crashes when grenade use overlaps a combat ability or disruptive state~~ **Fixed for v1.2.3; in-game validation pending.** Two Nexus logs showed invalid events on Ogryn grenade state machines: `airtime_bwd` after a Poxburster catapulted a Rock-using bot, and `mid_reload_finished` when Gunlugger stance overlapped the grenade slot. BetterBots kept the grenade slot locked while the engine tried to force `slot_unarmed` or enter the combat ability, so the next event reached the wrong animation state machine. The fix releases the lock for forced unarmed transitions and prevents combat abilities and grenade sequences from entering the same input-parser window. The grenade lock also yields to active interactions, including the four templates that wield `slot_device`. As a final guard, `animation_guard.lua` hooks the host's `AuthoritativePlayerUnitAnimationExtension` for bots only. A failed `Unit.animation_event` call in `anim_event` or `anim_event_1p` produces a one-shot warning instead of ending the session. `anim_event_with_variable_floats` and `anim_event_with_variable_floats_1p` carry weapon and ability anims through `ActionBase.trigger_anim_event`, including Gunlugger's `mid_reload_finished`. They check `Unit.has_animation_event` on the third-person or first-person unit first, so a missing event is skipped with the same one-shot warning before any variable is written. `anim_event_with_variable_float` only handles a missing variable, by falling back to the guarded `anim_event`. A missing event there, the `_int` and `_float_1p` writers, human players, and errors outside the `Unit.animation_event` call are not covered and still raise.

1. ~~Pocketable pickup safe-hook spam after Darktide 1.12.1~~ **Fixed in v1.2.2**. Nexus reports by skullsridge and MFL87 showed `[MOD][BetterBots][ERROR] (safe_hook): ...:110: bad argument #1 to '__index' (Vector3 or Vector4 expected, got userdata)`. Full callstacks pointed to `pocketable_pickup.lua:110` in `_inventory_component`, called every bot update through `try_queue`. The fix removes the direct `unit.inventory` read on engine userdata and uses the unit-data inventory component path instead. The 2026-06-27 airgpu validation log has zero old safe-hook signatures and `pocketable_pickup` ran `28584` times without reproducing the crash.

1. ~~DMF `hook_require` clobbering~~ **Fixed in v0.9.1** (#67). The melee hooks now install through one consolidated `bt_bot_melee_action` hook, restoring both melee light bias and poxburster push behavior. `#54` and `#74` validated in the 2026-04-11 live run (full push chain at 16:33:12), so the related follow-ups are also closed.

2. ~~Veteran bots replaced by wrong class~~ **Validated and closed** (#68). Run `0` (`console-2026-04-07-15.36.11-a46f7c58-38a2-401c-aefc-1e4e4dfcc9f5.log`) logged preserved external profiles with real `character_id` values for bot slots 1-4, confirming BetterBots yielded to Tertium/SoloPlay profiles instead of overwriting them.

3. ~~Exception-unsafe shared state mutation~~ **Fixed in v0.9.1** (#73). Shared-state mutations now restore on error paths. Keep an eye out for a real vanilla throw repro, but this is no longer an active known issue.

4. ~~Non-veteran bot profiles crash on Darktide 1.11.0 (Warband)~~ **Fixed** (#65). Root cause: `ProfileSynchronizerClient` overwrites the BotPlayer's profile with a JSON-reconstructed version that loses weapon overrides and has talents stripped by `validate_talent_layouts` (new in 1.11). Fix: tag resolved profiles with `is_local_profile = true` (bypasses `unit_templates.lua` validation) and `_bb_resolved = true`, hook `BotPlayer.set_profile` to block the lossy overwrite.

2. ~~DMF toggle safety is incomplete.~~ **Fixed in v0.8.0** (#57): `is_togglable = false`. The mod mutates global singletons (`AbilityTemplates`, `bt_bot_conditions`, `Overheat`, breed data) — DMF's `disable_all_hooks()` cannot revert these. Restart to disable.

2. ~~Bots stop shooting at 50% reserve ammo (#51).~~ **Fixed in v0.7.1**: threshold lowered to 20%. Validated: 270 permitted shots with lowered gate in standard-profile mission.

3. ~~Heavy attack overuse in horde (#52).~~ **Fixed in v0.7.1**: `melee_attack_choice.lua` biases lights into unarmored hordes. Validated: 0 heavies vs unarmored across 2 sessions.

4. ~~Precision blitz targeting (#61).~~ **Fixed in v0.7.1**: charge-lock + pre-flight target check + aim control. Validated: 87 queued → 92 consumed, 0 blind throws, both aimed and fast paths active.

5. ~~Grenade aim direction (#62).~~ **Fixed in v0.7.1**: `_set_bot_aim` drives aim for all throws, pre-flight gate prevents entry without target. Validated: 55 aimed releases all with real targets.

## Medium severity

1. ~~Tier 3 item fallback timing mismatch.~~ **Fixed** (#3): Wield_slot hook redirects to `slot_combat_ability` instead of blocking (prevents cancel loop). Followup delays shortened to 0.35s (aim actions chain immediately). Coherency self-exclusion fixes dead `allies_in_coherency == 0` guards. Validated 8/8 consumes (5 drone, 1 shield, 2 relic).

2. ~~Stance cancellation complexity (#12).~~ **Closed.** Stances have no release input (`transition = "stay"`). Early cancellation would require template injection or `stop_action()` + buff cleanup — decided not to pursue.

3. ~~Mastiff-pinned target fixation~~ **Validated and closed** (#69). Run `0` logged both melee and ranged `friendly companion pin -100` penalties against pinned enemies, confirming bots now de-prioritize already-controlled mastiff targets.

4. ~~Arbites whistle ignores mastiff position~~ **Closed** (#70). Remote Detonation requires a live companion with known position before queuing; missing companion position now logs `grenade_whistle_block_companion_position_missing`, and dog-centered pressure approves detonation only for 5+ enemies, 3+ elites/specials, or any monster in the 5m effect radius.

5. ~~Ogryn grenade mid-horde~~ **Validated and closed** (#71). Committed grenade swaps now block when the current target is inside 4m, and single-target throw heuristics also block under crowd pressure. Crowd-control and area-denial grenades are still allowed in dense fights.

6. ~~Ammo threshold dead band~~ **Validated and closed** (#72). Opportunistic ranged fire and ammo pickup onset now share one configurable threshold, and bots only claim ammo when eligible human ammo users are above the configured reserve.

7. ~~BT preemption during revive.~~ **Done** (#20). Ability activation could interrupt an in-progress revive when `can_revive` dropped for a frame. `ability_queue.lua` now skips template and item activations while `blackboard.behavior.current_interaction_unit ~= nil` (`:169`, `:405`).

4. Item fallback is heuristic, not data-driven.
   - Item templates are matched by known action-input shapes (`channel`, `instant_aim_force_field`, etc.).
   - New or changed templates can fail with `fallback item blocked ... unsupported weapon template`.
   - In the latest run, psyker force-field showed mixed behavior after reload (`aim_force_field`/`place_force_field` queued, but no later `charge consumed` line).

5. Per-career heuristics: 27 `_can_activate_*` functions (17 combat + 10 item) across 8 classes. See the `AGENTS.md` tier table for which are validated in game; the Sisters Syringe and Whip (#123) and the v2.0 talent-aware rules (#38) were seen in the 2026-12-16 runs, except the relic channel abort.
   - Production presets shipped in v0.8.0 (#6): per-template threshold tables for aggressive/balanced/conservative, with testing profile for validation. The "testing" preset uses intentionally lenient thresholds; production presets are calibrated per-heuristic.
   - Item heuristics added (#3): zealot_relic, psyker_force_field (3 variants), adamant_area_buff_drone, broker_ability_stimm_field. Replace coarse `enemies_in_proximity > 0` gate with per-ability rules using coherency, toughness, corruption, and ally state.
   - Meta builds research (`docs/classes/meta-builds-research.md`) shows Combat Ability Regeneration is a universal curio perk across all classes — players optimize for maximum ability uptime, suggesting current thresholds may be too conservative even for the "Balanced" preset.
   - Use `/bb_decide` to inspect live decisions during play.

6. ~~Psyker Scrier's Gaze causes warp overcharge explosions.~~ **Fixed** (#27): Warp weapon attacks are blocked at the configurable `warp_weapon_peril_threshold` (default `≥99%`) via `bot_queue_action_input`. Vent/reload inputs pass through. Root cause: stance itself doesn't explode — explosions only happen when additional peril is generated (warp weapon attacks) while at 100%.

7. Structured event log (JSONL) working directory.
   - Darktide's CWD is `binaries/`, so `./dump/` resolves to `<game-root>/binaries/dump/`.
   - `bb-log events` expects `EVENTS_DIR=./dump` relative to CWD — run from `binaries/` or adjust the path.
   - Hot-reload (`Ctrl+Shift+R`) resets module state; load-time recovery re-enables logging if bots are alive, but unflushed buffer from before reload is lost.

8. Debug log noise reduced — idle-state decisions now invisible.
   - `decision -> false`, `fallback held (nearby=0)`, and `bt gate evaluated` are suppressed.
   - Idle hold counts in `bb-log summary` will show 0 for new runs.
   - See `docs/dev/logging.md` for details and how to re-enable.

9. ~~Respawned/hogtied allies are not selected for rescue.~~ **Fixed in v2.0 (#112); validated in runs A and F of 2026-12-16** (scenario `hogtie_ally`). Darktide keeps hogtied units in `side.player_units` but drops them from `side.valid_player_units`, which vanilla perception and the BetterBots selector read. `revive_priority.lua` (split out of `revive_ability.lua`) now scans `player_units` for hogtied allies within `hogtied_rescue_distance` (default 30 m, 0 = off) with liquid, path and `can_interact(ally, "rescue")` gates, and assigns them as non-urgent rescues after disabled allies. The `enable_human_revive_priority_description` text still says it treats "captured allies as urgent", which no longer matches the hogtied path.

10. v2.0 limits and open validation (runs A to G of 2026-12-16 in `validation-tracker.md` showed the rest of v2.0):
   - Not seen in game: the relic channel abort (#38), the opt-in spare healing pickup (#24), the Sisters faith reserve (#123) and the shotpistol shield reload translation (#43).
   - Cover seeking (`enable_cover_seeking`) and zone seeking (`enable_zone_seeking`) are opt-in. Vanilla cover is dead in 1.14.3 (`cover_data.threats` is never written), so with the toggle off bots take no cover at all. In run C cover seeking ran, but every outcome was `cover found no line-of-sight-breaking spot (reason=vanilla_too_far)`. A played mission on 2026-12-16 (`console-2026-12-16-18.36.49-...`) chose 12 fallback spots hidden from the shooters, then crashed natively in vanilla `_find_cover` on a nil spawn point group; v2.0.0 skips vanilla's spawn point query when the bot stands off every group. The cold-boot check of that fix crashed again on the same mission, natively in gwnav's async worker with no Lua stack, and two played missions there on 2026-12-17 crashed or hung the same way, one of them with cover seeking off. The likely cause is hazard avoidance's dodge ledge check, which queried the navmesh while gwnav's async update ran; it now finishes that update first (`validation-tracker.md`, after the v2.0 runs). Two autopilot `op_train` runs with the fix finished without a crash after 181 consumed threats, more than the 40 and 90 the crashing missions reached. No played mission has confirmed it yet, so the setting description and the Nexus known limits still call cover seeking experimental.
   - Team area placement steers only the Telekine Dome / Shield and the regular Nuncio-Aquila drone. The Sisters banner is placed at the item's own position, the instant drone profile keeps engine aim, and Stimm Supply cannot be aimed (`use_aim_date` typo in the template), so its rules time the cast instead.
   - Servo-skull hacking (#114) needs the base talent `cryptic_servo_skull_order`, which only the `cryptic_hack` template keeps. A played mission on 2026-12-17 logged three hacks the bot started itself; one ordered by a player's tag and a cancelled one are still unseen. It works only on the local Solo Play host.
   - Precision Stance stays on, draining its charge, until 3 s after the fight ends, then toggles itself off (`stance_toggle_off_idle`, scenario `fight_then_calm`).
   - Sisters whip front count covers 5 m of the whip's 6.25 m (perception's proximity list stops at 5 m). Run B queued the second lash once (about 0.9 s after the wield).
   - `shotpistol_shield_p1_m1` reload spam is a vanilla bug (`bt_bot_reload_action` queues `reload`, the template accepts only `reload_pressed`); `weapon_action.lua` translates it unconditionally.
   - The #92 issue's `override_bot_target_node` pins for Plague Ogryn, Beast of Nurgle and Pox Hound do not exist in 1.14.3; no breed sets that field.

## Low severity

1. Perception target vs. aggregate field inconsistency.
   - `target_enemy` / `target_enemy_type` (single BT-selected target) can disagree with `challenge_rating_sum` / `num_nearby` / type counts (broadphase proximity scan).
   - Example: `target_enemy = chaos_poxwalker` with `challenge_rating_sum = 8` and `target_enemy_type = ranged` — the poxwalker is the BT's selected target while the aggregate reflects a nearby Chaos Ogryn.
   - Impact: heuristics that mix single-target and aggregate fields could make inconsistent decisions.
   - Mitigation: prefer aggregate fields (`challenge_rating_sum`, `elite_count`, `target_enemy_distance`) for threshold tuning. Use `target_enemy` only for boolean checks (`target_is_monster`, `target_is_super_armor`).

2. Injected `end_condition` values are simplified.
   - Charge templates use `done_when_arriving_at_destination = true`.
   - Functional, but not fully validated across all talent variants.

## Dependency issues

1. Tertium4Or5 profile selection can still be an external crash point depending on local patch state.
   - Symptom: crash while enumerating personalities/archetypes in Tertium profile collection (`fetch_all_profiles` path).
   - Local validation workaround: nil-guard invalid personality/archetype entries in `mods/Tertium4Or5/scripts/mods/Tertium4Or5/Tertium4Or5.lua`.
   - Tertium4Or5 26.10.12 (Nexus mod 183) guards both lookups upstream and hooks `ProfileUtils.bot_character_name` instead of the `generate_random_name` that 1.13 removed. The workaround applies only to Tertium 6/7 and older Tertium4Or5 builds.
   - BetterBots should not vendor this patch; keep it as upstream Tertium4Or5 responsibility and document it as a compatibility note.
   - Release policy: Tertium4Or5 is optional/recommended for better bot profile UX, not required for BetterBots core ability logic.

2. DMF Dev Console/Dev Mode interactions can produce crashes outside this mod's code path.
   - Treat as external until a BetterBots-specific traceback is captured.

3. Vanilla airlock teleport crash when bot count exceeds 4 teleport nodes.
   - Symptom: `door_extension.lua: bad argument #2 to 'has_node' (string expected, got nil)` when entering airlocks.
   - Root cause: Fatshark's `teleport_bots()` indexes a 4-entry node name table without a nil guard. SoloPlay mods that spawn extra bots push the index past the table bounds.
   - BetterBots does not modify bot counts or door/teleport logic. This is a vanilla/SoloPlay issue.
   - Mitigation: `airlock_guard.lua` wraps `teleport_bots` with pcall — un-teleported bots catch up via normal follow behavior.

4. Vanilla Hive Scum Stimm Field teardown crash after Solo Play death/mission teardown.
   - Symptom reported on Nexus by Skieppy for BetterBots v1.2.1: after a Solo Play death/wipe with a Hive Scum bot carrying Stimm Field, Darktide crashed while leaving/restarting the failed run with `proximity_broker_stimm_field.lua:349: Cannot access property "remove_externally_controlled_buff_with_linger" on destroyed object of type PlayerUnitBuffExtension`.
   - Root cause, at 1.13.4: `ProximityBrokerStimmField` stores each affected unit's `buff_extension` when it enters the field (`scripts/extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field.lua:127-135`). With the `broker_stimm_field_linger` talent, `destroy` (`:107-125`) and the linger branch of `_remove_buff_from_unit` (`:308-344`) call `_make_linger` (`:346-364`), which calls `remove_externally_controlled_buff_with_linger(...)` on the stored extension (`:359`; the report cites `:349` from the build it was filed on) without checking it is still alive. A `class()` object deleted during teardown raises on every property read (`scripts/foundation/utilities/class.lua:5-11`, `:86-95`), so the path is still reachable at 1.13.4.
   - BetterBots exposes the crash by letting bots deploy `broker_ability_stimm_field`; the failing call is in Darktide's own proximity/buff cleanup after the deployable exists.
   - Mitigation: `airlock_guard.lua` hooks `ProximityBrokerStimmField._make_linger`, unconditionally. When the stored buff extension carries `__deleted`, the guard drops that unit's entry instead of calling into the destroyed object and logs `stimm_field_guard:make_linger`. Live extensions keep the vanilla linger. Regression spec: `tests/airlock_guard_spec.lua`. `scripts/patch-check.sh` pins the `_make_linger` signature and the stored-extension call.

## Current fix direction

1. ~~Add explicit restore-on-disable behavior.~~ Done (#57) — set `is_togglable = false` instead.
2. ~~Align `ITEM_SEQUENCE_PROFILES` timing with decompiled action durations (#3).~~ Done — validated 100% consume rate.
3. Replace heuristic item matching with explicit per-template mapping table.
4. Reduce debug-log noise for expected transient `invalid action_input` states.
5. ~~Add smarter per-ability trigger policies~~ Done (#2, closed); v2.0 adds talent-aware rules (#38).
6. Track upstream status of the Tertium4Or5 nil-guard fix and remove local compatibility note once upstreamed.

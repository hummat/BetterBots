# Logging and Diagnostics

## Output channels

BetterBots logs with `mod:echo(...)`. DMF controls where those lines go:

- chat only
- log only
- chat + log
- disabled

Use DMF `Logging Mode = Custom` and set `Echo` to `Log` or `Log & Chat`.

**A computed message containing `%` vanished and the log showed `[ERROR] (logging) string.format: invalid option`.** DMF runs every `echo`, `warning`, `error`, `info` and `notify` message through `string.format` (`dmf/scripts/mods/dmf/modules/core/logging.lua`, `safe_format`). `BetterBots.lua` wraps those five methods so a call with a single message passes it as `("%s", message)`; build messages by concatenation and never escape `%` by hand.

## Log file locations

### Windows

`C:\Users\<your-user>\AppData\Roaming\Fatshark\Darktide\console_logs\console-*.log`

### Linux (Steam Proton, this setup)

`~/.local/share/Steam/steamapps/compatdata/1361210/pfx/drive_c/users/steamuser/AppData/Roaming/Fatshark/Darktide/console_logs/console-*.log`

## Timestamp timezone

Darktide console logs use **UTC timestamps** (`UTC time stamps` header in the log file).

If your system clock is local time (for example `CET`/`CEST`), log times will be offset by your current timezone difference:
- `CET` (winter): local = log + 1h
- `CEST` (summer): local = log + 2h

When comparing in-game events with system time, convert to UTC or account for the offset first.

## Practical workflow (learned during debugging)

1. You can read logs while still in mission; quitting game is not required.
2. Always confirm you are reading the newest `console-*.log`.
3. Toggling a DMF setting only affects runtime after reload.
4. `Ctrl+Shift+R` hot reload requires DMF dev mode enabled.
5. If `DEBUG_FORCE_ENABLED = true` in `BetterBots.lua`, debug lines appear regardless mod setting.
6. When `enable_perf_timing` is on, leaving `GameplayStateRun` auto-emits a `bb-perf:auto:` summary and per-tag breakdown to the console log only if the current recording window contains sampled bot frames. Hub-only transitions are suppressed.

## Useful commands

```bash
LOG_DIR="$HOME/.local/share/Steam/steamapps/compatdata/1361210/pfx/drive_c/users/steamuser/AppData/Roaming/Fatshark/Darktide/console_logs"
LATEST=$(ls -1t "$LOG_DIR" | head -n 1)
rg -n "BetterBots|\\[MOD\\]\\[BetterBots\\]" "$LOG_DIR/$LATEST"
```

Follow live updates for the active file:

```bash
tail -f "$LOG_DIR/$LATEST" | rg --line-buffered "BetterBots|\\[MOD\\]\\[BetterBots\\]"
```

## Key BetterBots log lines

- `BetterBots loaded`
- `BetterBots DEBUG: logging enabled (level=<debug|trace>)` (`startup:logging`; only appears when debug logs are set to `Debug` or `Trace`)
- `BetterBots DEBUG: fixed_time unavailable during bootstrap; using 0 until extension manager is ready` (one-shot bootstrap breadcrumb from `_fixed_time()`; expected only before `Managers.state.extension.latest_fixed_t` is live)
- `BetterBots DEBUG: settings: preset=..., sprint_dist=..., chase_range=..., tag_bonus=..., horde_bias=..., smart_targeting=..., dh_avoidance=...` (`startup:settings`; concise startup summary, intentionally not a full config dump)
- `patched <bt_bot_conditions|bt_conditions> (version=<N>)` (startup confirmation for the condition wrappers: melee range, ranged ammo gate, wrong slot, vent)
- `ability template metadata patch installed (version=<N>, injected=<N>, overridden=<N>)` (startup debug/info confirmation that the ability template metadata patch ran)
- `installed consolidated bt_bot_melee_action hooks (melee_attack_choice, poxburster, engagement_leash)` (startup debug/info confirmation that the shared melee hook installer ran)
- `BetterBots: hook_require_now installer failed for <path>: <err>` (startup warning followed by rethrow; a hook installer failed during cached replay or normal hook dispatch)
- `BetterBots: hook_require_now cached module is <type> for <path>` (startup warning followed by rethrow; cached replay saw an invalid non-table engine module)
- `BetterBots: hook_require_now_missing for <path>` (startup warning that a leaf module fell back to bare `hook_require`; this should only appear in narrow test doubles, not in-game)
- `installed BtBotInteractAction.enter hook` (startup debug/info confirmation for the defensive pre-revive hook)
- `entered GameplayStateRun`
- `bb-perf:auto: ...` (automatic mission-end / quit perf dump; same payload as `/bb_perf` but tagged separately for grepability; omitted when the window contains `0 bot frames`)
- `blocked lossy network-sync profile overwrite` (issue `#65` guard fired; the first lossy `BotPlayer.set_profile` sync was dropped on purpose)
- `allowed profile update (no _bb_resolved sentinel)` (the `BotPlayer.set_profile` hook passed through because the one-shot sentinel was absent or already consumed)
- `preserving external profile for bot slot <N> (character_id=<id>)` (BetterBots yielded to a real Tertium/SoloPlay profile instead of overwriting it; direct validation signal for `#68`)
- `fallback queued ...` (template fallback queued)
- `fallback held ...` (heuristic withheld ability — only logged when `num_nearby > 0`)
- `fallback blocked ...` (template fallback rejected)
- `fallback item queued ... (rule=...)` (item fallback queued wield/cast/unwield input with triggering rule)
- `fallback item blocked ...` (unsupported template, no wield input, timeout, etc.)
- `charge consumed for ...` (ability charge spent, strongest success signal)
- `grenade queued wield for <grenade> (rule=<rule>)` (grenade fallback started a throw sequence)
- `grenade held <grenade> (bot=<slot|?>, rule=<rule>, nearby=<N>, distance=<d|none>, challenge=<N>, elites=<N>, specials=<N>, monsters=<N>, breed=<breed|none>, peril=<N|nil>, companion=<present|missing>, companion_pos=<present|missing>, target_pos=<present|missing>, companion_nearby=<N>, companion_challenge=<N>, companion_priority=<N>, companion_monsters=<N>)` (grenade/blitz heuristic withheld use for an actionable reason; `rule=*block_recent_use` is the confirmation signal for the non-explosive reuse pacing gate on fire/smoke-type grenades; `companion_*` fields are dog-centered Remote Detonation context)
- `unsupported grenade template <grenade> (rule=<rule>)` (heuristic approved a grenade/blitz template that BetterBots has no throw profile for)
- `grenade queued <input> for <grenade>` (grenade fallback advanced through the named throw/blitz input; use this to distinguish Assail `zoom`/`zoom_shoot` from the crowd-burst `shoot` path)
- `grenade aim ballistic for <grenade>` / `grenade aim flat fallback for <grenade> (<reason>)` / `grenade aim unavailable for <grenade> (<reason>)` (aim solver confirmation for ballistic vs flat vs failed aim acquisition; debug lines include `bot=`, `target=`, `target_alive=`, `target_alive_source=`, and `target_breed=`)
- `grenade aim lost dead target for <grenade>` (the sequence had a target during approval or handoff, but that unit died before release so BetterBots aborted instead of throwing at a stale position)
- `grenade charge query failed for <grenade> (<error>)` (BetterBots could not read grenade/blitz charges from the live ability extension; Assail crowd bursts will then fail closed as `charges unknown`)
- `grenade retained live precision target for <grenade>` (precision blitz temporarily lost the perception slot after approval, but BetterBots kept the already-resolved still-alive target through the handoff instead of aborting immediately)
- `grenade burst unavailable for <grenade> (charges unknown)` (a depletion-style Assail crowd burst was refused because BetterBots could not confirm the remaining shard count; fail-closed guard against fake one-shot "bursts")
- `grenade releasing toward <unit> via <input> (dist_bucket=<close|mid|far|unknown>)` (throw release with resolved aim target; primary validation signal for aimed grenade/blitz releases; includes the same target identity suffix as aim logs)
- `grenade wield confirmed, waiting for aim` (item grenade actually swapped to `slot_grenade_ability`; this is the visible success signal the docs previously referred to as `grenade_wield_ok`)
- `grenade charge consumed for <grenade> (charges=<N>)` (grenade actually spent a charge; strongest throw confirmation)
- `grenade followup stopped at peril for <grenade> (<peril>)` (multi-shot blitz followup chain stopped because the configured shared warp peril line was reached; direct confirmation for Assail burst stop logic)
- `grenade followup stopped at peril guard for <grenade> (peril unavailable)` (multi-shot blitz followup chain stopped defensively because the shared peril guard was armed but the live peril reading disappeared)
- `voidblast aim fallback (reason=<reason>, bot=<unit>, target=<unit>)` (`forcestaff_p1_m1` had a live charge anchor but BetterBots could not build the override rotation or anchor state, or the anchor target's velocity lookup became unsafe, so `_wanted_aim_rotation` fell back to vanilla aim)
- `restored Voidblast locked target after vanilla _update_aim error (bot=<unit>, target=<unit>)` (`forcestaff_p1_m1` temporarily forced `perception_component.target_enemy`, vanilla `_update_aim` threw, and BetterBots restored the shared target state before rethrowing)
- `voidblast charged fire override (fire=shoot_pressed -> charged_fire=trigger_explosion)` (`forcestaff_p1_m1` charged-fire dispatch corrected a live non-ADS path before `_fire()` queued the actual release input)
- `grenade queued unwield_to_previous after charge confirmation` (BetterBots started explicit post-throw cleanup for bots)
- `grenade throw complete, slot returned to <slot>` (grenade fallback reached cleanup success: the bot left `slot_grenade_ability` and BetterBots reset the sequence with `reason = "slot_returned"`; this does **not** prove the projectile hit anything, and it is weaker than `grenade charge consumed` for confirming a spent throw)
- `grenade forced unwield_to_previous on timeout (component=weapon_action, template=<weapon template>, action=<current action>)` (cleanup fallback; indicates normal post-throw unwind did not complete. `action=action_aim` means the engine refused the release, `action=none` that the aim input never started an aim)
- `grenade released cleanup lock without explicit unwield (charge confirmed|timeout)` (templates such as Psyker blitz unwind via normal `wield`, not `unwield_to_previous`)
- `grenade released cleanup lock without explicit unwield (action confirmed)` (external cleanup templates saw their target action, so BetterBots ends the protected sequence immediately)
- `grenade released cleanup lock without explicit unwield (slot changed)` (external cleanup templates left grenade slot through the engine's normal unwind; BetterBots treats that as success)
- `grenade external action confirmed for <grenade> (action=<action_name>)` (non-charge blitz confirmation; useful for Psyker Chain Lightning charged-path validation)
- `ability blitz activated <grenade> on <component> (rule=<rule>) ...` (ability-based blitz path fired directly on the action component instead of through grenade-slot wield)
- `ability blitz complete (charge confirmed|timeout) ...` (ability-based blitz path reached its terminal confirmation or timeout)
- `grenade deferred while unarmed (slot=<slot>, template=<template>)` (grenade fallback refused to start because the bot was currently unarmed)
- `grenade deferred during active weapon charge (weapon=<template>, action=action_charge)` (grenade fallback refused to interrupt a non-grenade charged weapon action such as Voidblast staff charging)
- `grenade blocked during <stage> by <ability> <reason> (held_slot=<slot>)` (grenade fallback hit the shared BetterBots slot-lock fast retry instead of waiting out a full wield timeout)
- `grenade blocked: combat ability active` (grenade fallback deferred a new grenade/blitz because a combat ability is active or was queued in the same input-parser window)
- `fallback ability blocked: grenade sequence active for <grenade>` (the template fallback deferred a new combat ability until the grenade/blitz sequence releases its slot)
- `BT enter blocked <ability> (grenade sequence active for <grenade>)` (the vanilla BT ability path deferred a combat ability for the same slot-exclusion rule)
- `released weapon lock for forced slot_unarmed during <ability>` (an interaction or disruptive character state forced the bot unarmed, so BetterBots released its item/grenade lock before the engine emitted the state animation)
- `smart targeting using bot perception target <unit> (already_seeded=<true|false>)` (bot smart-target hook ran and fed the precision-target module a concrete target; direct validation signal for `#61`)
- `post-charge grace started (4s)` (engagement leash recorded a movement-ability charge and started the temporary 20m grace window for that bot)
- `engage check skipped main-path segments: none for <bot> or <ally>` (the `_allow_engage` crash guard hid a follow unit without a main-path segment, usually a hogtied ally the bot is going to rescue)
- `restored engagement leash overrides after vanilla error` (the `_allow_engage` hook restored shared singleton state before rethrowing; direct failure-path validation signal for `#73`)
- `restored engagement range after vanilla error` (the `_is_in_engage_range` hook restored shared singleton state before rethrowing; direct failure-path validation signal for `#73`)
- `ranged dead-zone override kept normal shot (ammo=<0.xx>, target=<breed>, weapon=<template>, action=<input>)` (bot fired a normal ranged shot while reserve ammo was in the old 20%-50% dead zone; direct validation signal for `#51`)
- `ranged ammo gate lowered from 50% to <threshold>%` (BetterBots rewrote the vanilla ranged-ammo condition to the configured threshold; setup signal for `#72`, logged once per bot and threshold value)
- `ranged permitted with lowered ammo gate (threshold=<threshold>)` (bot passed the ranged condition that vanilla's 50% gate refused for the same check; direct validation signal for `#72`)
- `ammo pickup preserved due to explicit order` (user-issued ammo orders bypassed BetterBots reserve logic; direct validation signal for `#72`)
- `ammo pickup deferred to human (bot <ammo>% > <threshold>%)` (a human ammo user was below reserve, so the bot yielded the pickup instead of topping off. One-shot per bot ammo-policy state episode, not every tick.)
- `ammo pickup permitted: bot desperate (<ammo>% <= <threshold>%) despite human reserve low` (a human was below reserve, but the bot was under its own desperation threshold and was allowed to pick up anyway. One-shot per bot ammo-policy state episode, not every tick.)
- `ammo pickup permitted: all eligible humans above reserve` (decision-level signal only: BetterBots set `pickup_component.needs_ammo = true` because no eligible human ammo user was below reserve; this does **not** prove the bot actually reached and completed the pickup interaction. One-shot per bot ammo-policy state episode, not every tick.)
- `ammo pickup success: <pickup> (bot=<slot>, ammo=<before>%-><after>%)` (actual pickup interaction succeeded and the bot's ammo reserve increased; stronger than `ammo pickup permitted` because it proves the interaction completed)
- `grenade pickup permitted: all eligible humans above reserve` / `grenade pickup permitted: human smart-tag order` (decision-level signal for grenade refills; BetterBots reserved the pickup for the bot through normal reserve arbitration or an explicit human smart-tag. Reserve-arbitrated lines include `lowest_human_grenades=<current>/<max>, threshold=<pct>` when debug logging is enabled. One-shot per bot+pickup reservation episode, not every tick.)
- `grenade pickup bound into ammo slot` / `grenade pickup bound into ammo slot from human smart-tag` (the chosen grenade pickup was attached to the ammo-pickup fields so vanilla interaction code can collect it. The smart-tag variant proves the explicit tag survived the later reserve-policy pass. One-shot per bot+pickup reservation episode, not every tick.)
- `released reserved grenade pickup to human reserve` (a previously reserved grenade pickup was explicitly given back because a human now needs it)
- `released reserved grenade pickup after leaving range` (a sticky proactive BetterBots grenade reservation was dropped because the bot drifted beyond the pickup follow range before interaction completed; explicit smart-tag grenade orders keep their reservation)
- `grenade pickup deferred to human reserve` (the bot yielded a nearby grenade refill because at least one eligible human grenade user was below reserve. Includes `lowest_human_grenades=<current>/<max>, threshold=<pct>` when debug logging is enabled. One-shot per bot+pickup defer episode, not every tick.)
- `grenade pickup skipped: ability does not use grenade pickups` (the equipped blitz replenishes through cooldown/passive logic instead of world grenade pickups, so grenade refill arbitration is bypassed. One-shot per bot+equipped ability state.)
- `grenade pickup skipped: cooldown-based blitz` (the bot has no grenade charges at all for this blitz path, so grenade refill logic is not applicable. One-shot per bot+equipped ability state.)
- `grenade pickup skipped: no ability extension` (grenade refill logic could not resolve the bot's `ability_system`, so reserve evaluation did not run. One-shot per bot until the missing-extension state changes.)
- `grenade pickup success: <pickup> (bot=<slot>, charges=<before>-><after>/<max>)` (actual pickup interaction succeeded and grenade charges increased; strongest confirmation for grenade refill pickups)
- `melee choice <attack> vs <armored|unarmored> target (crowd=<N>, bucket=<solo|pack|horde>, weapon=<template>)` (interesting `_choose_attack` decision; use to validate `#52` without per-swing spam)
- `melee defend suppressed for attack commit (target=<breed>, attackers=<N>, nearby=<N>, weapon=<template>)` (BetterBots suppressed vanilla's broad `num_melee_attackers() > 0` block gate so a bot can commit attacks into high-value armored melee targets under low-count pressure)
- `state_fail_retry ...` (combat ability state transition failed; fast retry scheduled)
- `relic channel ended for bot <slot> (reason=<reason>, time_in_action=<s>, new_action_kind=<kind>)` (every bot relic channel end. `action_complete` near 3.67 s is the full channel; an earlier `new_interrupting_action` names the action kind that cut it short, e.g. `spawn_projectile` for a knife throw, and other reasons such as `stunned` come from character-state interrupts)
- `kept <ability> action on bot node exit (<lock_reason> lock)` (a BT melee/shoot node exit tried to stop the running weapon action while an item ability held the weapon switch lock; BetterBots kept it. Pair with `relic channel ended` lines: none should show `reason=bot_left_node`)
- `blocked weapon switch while keeping ...` (bot `wield` request suppressed during protected relic/force-field stages, grenade and item sequences, and pocketable sequences: `keeping <pocketable> sequence` drops the BT's `wield_1`/`wield_2` while a hand-over, placement or stim use runs)
- `blocked foreign weapon action <input> while keeping <grenade> <stage>` (grenade/blitz sequence suppressed a stray `weapon_action` input from another behavior path)
- `blocked foreign weapon action <input> while keeping daemonhost_avoidance target=<breed> stage=<N> aggro_state=<state> dormant=true` (central `weapon_action` queue guard suppressed direct ranged/melee/grenade inputs against a non-aggroed daemonhost target; validation signal for `#17`)
- `_may_fire swap: fire=<input> -> aim_fire=<input>` (`#43` validation; `_may_fire()` swapped fire input for ADS/charge weapon — one-shot per scratchpad)
- `normalized shoot scratchpad inputs (fire=<input>, aim_fire=<input>, aim=<input>, unaim=<input>)` (`#43` validation; `BtBotShootAction.enter` repaired stale/default shoot inputs against the live wielded template before `_may_fire` validates them. For plasma, expect `fire=shoot_charge, aim_fire=shoot_charge`.)
- `bot weapon: bot=<slot> slot=<slot> weapon_template=<template> warp_template=<template> action=<input> raw_input=<raw> target_slot=<slot> target=<unit|none> target_alive=<alive|dead|unknown|none> target_breed=<breed|unknown>` (`#43` validation; template-tagged queued weapon input, keyed by target so suspected ghost-target shots can be separated from normal target changes)
- `combat utility selected ...` (debug-only `BtRandomUtilityNode.evaluate` diagnostic for the bot `in_combat` selector; includes the selected branch/leaf, utility scores, current perception target/type/distance, ally distance, and current weapon. The selector is weighted-random, so the highest utility score does not always win. No-target follow selections are suppressed, and identical selection/target/weapon tuples are logged once per bot.)
- `stream action queued for <template> via <input> (phase=<phase>, bot=<slot>)` (`#87` validation; direct confirmation that a flamer/Purgatus stream-specific queue input actually reached `bot_queue_action_input` successfully)
- `patched opportunity reaction times (min=<N>, max=<N>)` (`#44` validation; startup/runtime confirmation that `BotSettings.opportunity_target_reaction_times.normal` was patched from the selected human-likeness timing profile)
- `HumanLikeness: BotSettings.opportunity_target_reaction_times is nil or missing .normal; reaction-time patch skipped` (one-shot warning that the engine bot-settings API shape changed and the human-likeness timing patch could not bind)
- `leash scaled <base> -> <effective> (pressure=<N>)` (`#44` validation; direct confirmation that pressure-based engagement leash scaling fired in combat)
- `type flip <old> -> <new>` (`#90` math-layer validation; perception hysteresis allowed a real melee/ranged type transition after the opposite mode cleared the margin)
- `ammo conservation kept melee target type on trash (breed=<breed>, distance=<d>)` (`enable_conserve_ammo_on_trash`; the bot holds fire on melee-only trash and keeps the melee type; key `ammo_conserve_trash:<unit label>`)
- `close-range ranged family kept ranged target type (family=<family>, distance=<d>, melee=<score>, ranged=<score>)` (`#41` narrow Sprint 3 override; a supported close-range ranged family kept the bot in ranged mode under point-blank pressure instead of flipping to melee)
- `close-range ranged target skipped (reason=immediate_melee_pressure, bot=<slot>, family=<family>, weapon=<template>, secondary_status=<status>, breed=<breed>, distance=<d>, chosen=<melee|ranged>, melee=<score>, ranged=<score>)` (`#41` close-pressure validation; a supported close-range ranged family was available but BetterBots let the bot return to melee because the target was inside the immediate-pressure cutoff)
- `hipfire instead of ADS (reason=<hipfire_distance_sq|horde_hipfire_distance_sq>, family=<family>, target=<breed>, distance=<d>)` (`#41` per-family ADS policy, `weapon_action.lua`; the bot stayed in hipfire inside the family's hipfire or horde window; key `ads_hipfire:<reason>:<unit label>`, once per target per scratchpad)
- `ADS re-evaluated on the same target (now=<ads|hipfire>, target=<breed|?>, distance=<d|?>)` (`#41`; the periodic ADS re-check flipped while the bot was neither charging nor holding queued fire; key `ads_reevaluated:<mode>:<unit label>`)
- `burst pause started (family=<family>, target=<breed>, distance=<d>)` (`#41` burst fire at 15 m and beyond, never on monsters; key `burst_pause:<unit label>`)
- `melee special prelude queued before <attack> (family=<family>)` (`#33`/`#103` melee-special identity; BetterBots prepended `special_action` before the chosen melee attack, with the family marker distinguishing powered weapons, chain weapons, direct combat axe/sword/knife specials, power mauls, Ogryn latrine shovels, clubs, pickaxes, and combat blades)
- `skipped <special input> prelude for <bot> (peril=<N>%, cost=<N>%, stop=<N>%)` (force-sword peril gate; BetterBots left the chosen melee attack unwrapped because the special's basic-stat activation cost would carry peril to the warp stop line, where a payment at 100% overloads)
- `melee direct special paced (family=<family>, elapsed=<N>, cooldown=<N>)` (`#33` direct-special pacing; BetterBots left the chosen melee attack unwrapped because a direct sweep-style `special_action` was already queued inside the per-bot reuse window)
- `supported special family missing action metadata (weapon=<template>, family=<family>)` (one-shot debug diagnostic that a supported melee-special template matched BetterBots' family policy but did not expose a resolvable `special_action` action for that family; catches future Fatshark action-kind renames and partial policy additions without silently dropping the feature)
- `queued rippergun bayonet for <template> target=<breed> (bot=<slot>, fire_input=<input>)` (`#33` ranged-special identity; BetterBots rewrote close-range rippergun fire into the bayonet `stab` input for a valuable target)
- `queued ranged bash for <template> target=<breed> (bot=<slot>, fire_input=<input>)` (`#33` ranged-special identity; BetterBots rewrote close-range supported heavy-stubber/thumper, direct ranged bash, or pistol-whip fire into a weapon-special input for a valuable target)
- `type hold <current> over raw <candidate> (melee=<N>, ranged=<N>)` (`#90` math-layer validation; perception hysteresis actively suppressed a raw flip and kept the current type)
- `bot <slot> suppressed opposite-type switch <old> -> <new> (elapsed=<N>s)` (`#90` symptom-layer validation; `wrong_slot_for_target_type` wanted an immediate opposite-type reswitch, but the BT-side debounce suppressed it for a non-priority target)
- `bot <slot> wrong slot for <target_type> target (wielded=<slot>, wanted=<slot>)` (`#90` symptom-layer condition signal; `wrong_slot_for_target_type` fired for the current target type, so the BT wanted a weapon swap)
- `bot <slot> switch_melee entered (wielded=<slot>, wanted=slot_primary, target_type=melee)` / `bot <slot> switch_ranged entered (wielded=<slot>, wanted=slot_secondary, target_type=ranged)` (`#90` action-layer signal; the inventory-switch node actually executed instead of just evaluating the target-type math)
- `anti-armor ranged family kept ranged target type (family=<family>, breed=<breed>, distance=<d>)` (`#92` target-type validation; a Mauler/Bulwark/Crusher stayed ranged for an explicit anti-armor secondary family despite vanilla `killshot`'s armored-elite ranged penalty)
- `anti-armor ranged target skipped (reason=<reason>, weapon=<template>, secondary_status=<status>, breed=<breed>, distance=<d>, min_distance=<d|none>, chosen=<melee|ranged>, melee=<score>, ranged=<score>)` (`#92` target-type diagnostic; a Mauler/Bulwark/Crusher did not qualify for the anti-armor ranged lift, with enough context to distinguish unsupported secondary templates, missing visual-loadout resolution, and too-close policy distance)
- `weakspot aim selected j_head|j_spine (weapon=<template>, bot=<slot>)` (`#91` validation; bot entered `BtBotShootAction` with the head/spine weakspot aim table active while the `Weakspot aim` feature was enabled and selected an actual runtime node)
- `suppressed stale shoot aim input <input> for <template> (bot=<unit>)` / `suppressed stale shoot unaim input <input> for <template> (bot=<unit>)` (`BtBotShootAction` tried to carry an old ADS input onto a live non-aim template after a weapon/context change; BetterBots suppressed the queue before it reached `ActionInputParser`)
- `shoot scratchpad normalization skipped: missing unit_data_system or visual_loadout_system` (one-shot diagnostic from the `BtBotShootAction.enter` hook; BetterBots could not normalize ADS/brace inputs for that bot)
- `BetterBots: shoot scratchpad normalization skipped for <unit> because unit_data_system or visual_loadout_system is missing` (one-shot warning counterpart to the debug line above; emitted even when debug logging is off so operators can see why `#43` diagnostics were incomplete for a bot)
- `BetterBots: bt_bot_shoot_action hook_require resolved nil` (one-shot warning that the engine handed BetterBots a nil `BtBotShootAction` target during delayed hook installation; this is abnormal and should be investigated before trusting any shoot-action diagnostics)
- `BetterBots: ammo utility unavailable; dead-zone ranged fire detection disabled` (one-shot warning that `scripts/utilities/ammo` failed to load, so the dead-zone fire confirmation log for `#51` is unavailable in this session)
- `animation guard fell back to plain anim_event for <variable> (<reason>)` (debug-only animation guard fallback; a bot-only animation variable lookup failed, so BetterBots emitted the plain animation event instead of the variable-float event; expected for missing bot animation variables and no longer counted as a DMF warning)
- `BetterBots: suppressed failed bot <anim_event|anim_event_1p> '<event>' (<error>)` (one-shot warning per method+event name; Stingray rejected the bot's `Unit.animation_event` call. Always investigate it. Errors outside that API call still raise.)
- `released grenade weapon lock for interaction during <grenade>` (debug confirmation that a pending or active interaction took ownership of the bot's wielded slot during a grenade sequence)
- `penalizing melee score for distant special <breed> dist_sq=<N> ammo=<N>` (target selection penalty applied — bot will prefer ranged over chasing)
- `penalizing friendly companion pin <breed> -100` (melee target scoring de-prioritized an enemy already pinned by a friendly mastiff; direct validation signal for `#69`)
- `penalizing ranged target for friendly companion pin -100` (ranged target scoring de-prioritized an enemy already pinned by a friendly mastiff; direct validation signal for `#69`)
- `pushing poxburster (bypassed outnumbered gate)` (poxburster melee hook forced a push; direct validation signal for `#54`)
- `ranged suppressed (daemonhost nearby)` (bot refused ranged fire because it was inside the close daemonhost safety radius; tight proximity gate for `#17`)
- `melee suppressed (target is dormant daemonhost, target=<breed> stage=<N> aggro_state=<state> dormant=<bool>)` (bot refused melee because its current target was a non-aggroed daemonhost outside the proximity gate; stage-aware when daemonhost `stage` is available, otherwise falls back to `aggro_state`; direct validation signal for `#17`)
- `ranged suppressed (target is dormant daemonhost, target=<breed> stage=<N> aggro_state=<state> dormant=<bool>)` (bot refused ranged fire because its current target was a non-aggroed daemonhost outside the proximity gate; stage-aware when daemonhost `stage` is available, otherwise falls back to `aggro_state`; direct validation signal for `#17`)
- `ranged suppressed (target near dormant daemonhost)` (bot refused ranged fire at a non-daemonhost enemy standing inside the dormant daemonhost keepout zone; validation signal for mixed-target `#17/#107` tests)
- `fallback blocked <charge_template> (charge_nav=daemonhost_target_near)` (charge/dash validation refused a launch endpoint inside the dormant daemonhost keepout zone; validation signal for mixed-target `#17/#107` tests)
- `daemonhost scan source source=<ai_target_units|relation_units|spawned_minions> count=<N>` (trace-only scan diagnostic emitted once per source per load, with the first observed list size; use it when a passive daemonhost exists but no later target/proximity suppression marker appears)
- `daemonhost scan candidate source=<source> unit=<unit> breed=<breed> alive=<bool> aggro_state=<state|nil> stage=<N|nil> position=<yes|no> accepted=<bool> reason=<accepted|dead|aggroed>` (trace-only classifier diagnostic emitted once per daemonhost candidate/source/state tuple; distinguishes liveness, breed, stage, aggro, and missing-position rejection)
- `target near daemonhost scan target=<breed> target_unit=<unit> daemonhost=<unit> bucket=<inner|alert|keepout|near|far> target_dh_dist=<N> bot_target_dist=<N|unknown>` (debug-only diagnostic emitted once per bot+target+daemonhost+bucket when BetterBots sees any non-aggroed daemonhost while a bot has a current target; use it to distinguish detector misses from suppression policy misses)
- `ability allowed against daemonhost: <ability> (rule=<rule>, target=<breed> stage=<N> aggro_state=<state> dormant=<bool>)` (ability activation was allowed against a daemonhost; use the first such line in a daemonhost encounter to distinguish normal aggroed combat from dormant misclassification)
- `sprint STOP (daemonhost_nearby)` (bot dropped sprint because it entered daemonhost safety radius; movement-side validation signal for `#17`)
- `sprint held for active ability sequence (wanted=<reason>)` (bot wanted to sprint while a BetterBots grenade or item sequence ran; a sprint start would stop the throw or unwield the item, `interrupt.lua:41-46`, so the sprint waits for the sequence to end)
- `patched visual loadout is_local_unit=false for bot (pre-init)` (spawn-time loadout VFX suppression applied before slot scripts initialized; direct validation signal for `#53`)
- `patched ability effect context is_local_unit=false for bot` (ability effect VFX suppression applied for bot-owned ability contexts; VFX validation signal)
- `patched CharacterStateMachine _is_local_unit=false for bot` (state-machine local-unit suppression applied for bot units; VFX/SFX validation signal)
- `skipped lag compensation for bot marked non-local` (engine code read the VFX fix's `is_local_unit=false` as a remote client and asked for a bot's lag-compensation rewind; BetterBots returned 0 instead of crashing on the `RemotePlayer`-only `lag_compensation_rewind_ms`. First seen with the Sister meltagun beam)
- `restored visual loadout is_local_unit after init error` (visual loadout hook restored shared state before rethrowing; direct failure-path validation signal for `#73`)
- `installed consolidated bt_bot_melee_action hooks (melee_attack_choice, poxburster, engagement_leash)` (the shared `bt_bot_melee_action` hook installer ran; startup validation signal for `#67`)
- `BetterBots: <module> hook install failed: <err>` (startup/runtime warning for optional hook installation failures; these are warning-channel messages so `bb-log warnings` can see them)
- `bot <slot> pinged <target> (reason: <reason>)` (ping system — bot pinged an elite/special)
- `bot <slot> ping fail for <target>: <err>` (ping system — ping attempt failed)
- `bot <slot> skipped ping for <target> (reason: already_tagged|no_los|hold_last_tag|companion_tag|recent_companion_tag|dormant_daemonhost)` (ping system — meaningful suppression, one-shot per repeated target/reason; `companion_tag` means an Arbites bot yielded enemy tagging to mastiff smart-tagging instead of issuing a normal ping on the same target, `recent_companion_tag` means another Arbites bot just issued a mastiff command on that enemy so the generic ping path deliberately backs off instead of re-pinging it, and `dormant_daemonhost` means stage-aware daemonhost avoidance blocked the normal ping path)
- `bot <slot> skipped pinging (reason: failure_backoff)` (ping system — previous ping failure is still inside the retry backoff window)
- `bot <slot> companion-tagged <target> (reason: <reason>)` (Arbites mastiff smart-tag — companion command issued on a priority target)
- `bot <slot> skipped companion tag for <target> (reason: no_los|dormant_daemonhost)` (Arbites mastiff smart-tag — meaningful suppression, one-shot per repeated target/reason; non-aggroed daemonhosts never get mastiff command tags while daemonhost avoidance is enabled, using daemonhost `stage` when available)
- `holding existing companion tag on <target> (reason: <reason>)` (Arbites mastiff smart-tag — current companion order preserved through the minimum hold window)
- `skipped player-tag boost for chaos_daemonhost (reason: dormant_daemonhost)` (target selection — human tag no longer boosts a non-aggroed daemonhost into melee target priority while daemonhost avoidance is enabled; stage-aware when daemonhost `stage` is available)
- `suppressed <template> (team_cd:<category>)` (team cooldown staggering — another bot already activated the same category within the suppression window; direct validation signal for `#14`)
- `<profile> (<interaction_type>) dist=<N>` such as `shield (objective) dist=4.2` or `escort (luggable) dist=2.1` (interaction scan — ally detected in objective interaction; throttle key `interaction_scan:<unit>`, 5s interval; direct validation signal for `#37`)
- `revive candidate observed: <ability> (template=<template>, need_type=<type>)` (bot selected a rescue destination while carrying a defensive revive ability; this fires before `BtBotInteractAction.enter` and distinguishes selector/path misses from interact-hook misses for `#7`)
- `rescue interaction opened: target=<unit> need_type=<type> interaction=<type>` (`revive_priority.lua` detected that the assigned rescuer can already interact within the engine interaction-distance radius and snapped the ally-aid destination to the bot position so vanilla `can_revive` / `can_remove_net` / ledge / hogtied conditions can enter the interaction node)
- `rescue interaction succeeded: target=<unit> need_type=<type> interaction=<type>` (source-backed completion marker from the direct rescue interaction `stop(...)` hooks; emitted only for server-side `result == "success"` on `revive`, `remove_net`, `pull_up`, or `rescue`)
- `rescue disabled state cleared: target=<unit> need_type=<type>` (completion marker for disabler-target rescue assignments where no direct interaction exists; emitted when the tracked `pounced` / `mutant_charged` / `grabbed` / `consumed` / `warp_grabbed` ally leaves the disabled state)
- `revive ability queued: <ability> (interaction=<type>, enemies=<N>)` (bot fired a defensive ability before starting a rescue interaction; for shared veteran template this logs the equipped ability name, e.g. `veteran_combat_ability_shout`)
- `[bot=<slot>] revive ability skipped (...)` (`[unit=<label>]` when no slot is known) with reasons `no enemies nearby`, `suppressed: <reason>`, `grenade sequence active: <name>`, `combat ability activation already in progress`, `no unit_data_system extension`, `no ability_system extension`, `ability <template>, equipped=<name> not in defensive whitelist`, `<template> disabled by setting`, `<template> can_use_ability=false`, `<template> charges=0`, `<template> missing ability_meta_data.activation`, `<template> activation has no action_input`, `no action_input_system extension`, or `<template> action_input <input> not bot-queueable` (key `revive_ability_skip:<reason tag>:<unit label>`; the emitted text is the human-readable skip message)
- `[bot=<slot>] rescue priority assigned: target=<unit> reason=<ally_rescue|mission_critical> need_type=<type> mode=<disabler|non_urgent_interaction|interaction> target_kind=<human|bot> distance=<d>[ disabler=<breed>][ cap=<m>]` (`revive_priority.lua`; `cap=` only for `need_type=hogtied`, which always uses `mode=non_urgent_interaction`; order is disabled humans, hogtied humans, disabled bots, hogtied bots; key `human_revive_priority:<bot>:<target>`; #112)
- `[bot=<slot>] hogtied rescue skipped: target=<unit> reason=<distance|liquid|path_failed|interaction_unavailable> distance=<d> cap=<m>` (#112; the hogtied ally is beyond `hogtied_rescue_distance`, in a liquid area bots may not assist in, behind a failed ally path, or `can_interact(ally, "rescue")` is false; key `hogtied_rescue_skip:<reason>:<target>:<bot>`, 5 s throttle)
- `[bot=<slot>] rescue interaction started: target=<unit> need_type=<type> interaction=<type>` (the bot began the rescue interaction; key `rescue_interaction_start:<interaction>:<target>:<bot>`)
- `[bot=<slot>] rescue candidate left to another bot: target=<unit> need_type=<type>` (another bot already covers this rescue; key `rescue_candidate_covered:<target>:<bot>`)
- `combat_ability_identity: unknown template_name '<template>' — returning passthrough identity ...` (`combat_ability_identity.resolve` encountered a template not present in any of the category/cooldown/revive tables; one-shot per unique template per load, gated on debug — fires on Fatshark renames or unclassified abilities)
- `BetterBots: veteran combat ability could not be resolved to shout/stance (class_tag=<tag>, ability_name=<name>). Defaulting to stance gating.` (one-shot `mod:warning` when the Veteran shared template can't disambiguate via class_tag or ability name — operator-visible signal of a new Veteran variant the mod hasn't classified)
- `psyker heuristic context missing talents table; build-aware checks falling back to untuned defaults` / `ogryn heuristic context missing talents table; build-aware checks falling back to untuned defaults` (one-shot debug diagnostics that a build-aware heuristic received a malformed context without `talents`; BetterBots still falls back safely, but the build-specific branches are disabled until the caller/context seed is fixed)
- `cleared stale mule pickup ref (source=<path>)` (`#32`/stale-unit validation; deleted pickup refs were sanitized without touching invalid engine units)
- `mule pickup success: <pickup> (bot=<slot>)` (authoritative `PocketableInteraction.stop(result == "success")` confirmation for side-mission books and supported mule-pocketables such as stims/crates; use this to prove the item was actually inserted, not merely assigned)
- `BetterBots: group_system unavailable; mule pickup live-sync skipped` (one-shot warning that the live mule-sync path could not resolve `group_system`; pickup metadata patching still ran, but live reservation cleanup did not)
- `BetterBots: blackboard utility unavailable; mule pickup destination refresh skipped` (one-shot warning that the blackboard write helper could not be loaded, so mule destination refresh fell back to a no-op for that session)
- `material pickup assigned <pickup> to <bot> (dist=<m>)` (`material_pickup.lua` put a plasteel/diamantine pickup into the bot's mule slot; key `material_pickup_assign:<scan|tag>:<pickup>:<unit>`, `scan` for the 1.5 s proactive scan, `tag` for a human smart-tag; #121)
- `material pickup skipped <pickup> behind the team (<m> m behind the lead human)` (the scan left a material more than 5 m behind the leading human on a linear main path; key `material_pickup_behind:<pickup unit>`)
- `material pickup cleared <pickup> (reason=<despawned|combat|timeout|disabled|retagged>)` (a material assignment the module still owned was dropped; `timeout` means not collected within 20 s and skips that pickup for 30 s; key `material_pickup_clear:<reason>:<unit>`)
- `capture zone <objective> counts <n> players (<b> bots, needed <m>)` (`bot_teammates.lua` counted bots in a capture zone; logged when bots are inside and the zone's count changed; `<n>` is capped at 4 for the timer speed; key `bot_capture_zone:<objective>:<n>`)
- `mortis boons: <bot> chose family <family>` / `mortis boons: <bot> got <buff>` (Mortis Trials only; a bot's random family pick, or a boon that reached the bot's unit, including random legendary picks; once per bot and buff per run; keys `bot_mortis_boons:family:<bot>`, `bot_mortis_boons:buff:<bot>:<buff>`)
- `material pickup collected <material>_<size> by <bot>` (`PickupSystem.register_material_collected` ran for a bot interactor; authoritative collection signal, though materials only pay out with an offline reward backend such as FullSolo; key `material_pickup_collected:<material>:<bot>:<pickup>`)
- `ammo policy skipped: no pickup_component` (debug-only diagnostic that `_update_ammo` ran on a bot without a pickup component, so reserve logic was skipped for that tick)
- `reserved tagged health station for bot` (a medicae smart-tag was converted into a per-bot explicit station reservation, so the selected bot can keep the same station after the short global tag window expires)
- `deferred health station to human player` / `deferred medical crate to human player` (healing deferral yielded a medicae station or med-crate because a human player was below the configured reserve; station lines include `bot_health=<pct>, lowest_human_health=<pct>, threshold=<pct>` when debug logging is enabled)
- `deferred health station to more injured bot` (station-charge-aware bot ordering yielded a scarce medicae charge to a clearly more-injured bot)
- `deferred health station: no human within <m>m on the same floor (nearest <m>m away, <±m>m height)` (no human stood within `health_station_team_distance` of the station with at most 2.5 m height difference, so the bot dropped the station and refreshed its destination; runs in every healing deferral mode, tagged stations exempt; key `healing_station_far:<bot>`, logged on station-state change)
- `health station destination refresh requested from human smart-tag` (ping-only health-station mode allowed a tagged or explicitly reserved medicae station and requested an immediate vanilla destination refresh; normal health, human-priority, and Martyrdom guards still apply before this can fire; skipped when the bot is already inside its engine interaction-distance radius)
- `health station interaction opened for bot` (BetterBots detected that the assigned bot passed medicae state checks and was inside its engine interaction-distance radius, set the vanilla interaction unit, and snapped the stored level-unit destination to the bot position so `can_use_health_station` can enter the interaction node)
- `health station heal applied: bot=<slot> ...` (server-side `HealthStationInteraction.stop(result == "success")` completed for a bot and BetterBots observed a health/corruption or charge delta; includes precise current-health, permanent-damage, raw damage, raw permanent-damage, charge, and duration deltas)
- `health station no-op: bot=<slot> ...` (the bot reached `HealthStationInteraction.stop(result == "success")`, but BetterBots observed no health/corruption or charge delta; this means the BT interaction completed but the station likely preserved its charge because the engine found nothing to heal)
- `health station permitted: explicit human smart-tag order` (a bot kept the specific medicae station assigned by a human smart-tag after the global tag window expired; this is the medicae counterpart to explicit grenade reservation persistence)
- `battle cry request noted: aggressive preset override for <N>s` / `need ammo request noted for <N>s` / `need health request noted for <N>s` (`com_wheel_response.lua` observed the relevant communication-wheel trigger and cached its short-lived override state)
- `battle cry override applied: <preset> -> aggressive` (`com_wheel_response.lua`; once per battle cry, when `Settings.resolve_preset()` first returns the override; key `com_wheel_battle_cry_applied`)
- `smart-tag pickup routed <pickup> to bot <slot> (family=<family>)` / `smart-tag pickup ignored for <pickup> (reason=<reason>[, detail=bot=<slot>:<reason>, ...])` (`smart_tag_orders.lua` accepted or rejected an explicit item tag after reusing the normal BetterBots pickup policy gates; `detail=` is only present when `reason=no_eligible_bot`)
- `smart-tag pickup routed <pickup> to bot <slot> (family=material)` / `smart-tag pickup ignored for <pickup> (reason=<reason>)` for crafting materials (only with `enable_material_pickup` on; rejection reasons come from `MaterialPickup.can_assign_tagged`/`assign_tagged`: `material_pickup_disabled`, `not_material`, `no_bot_data`, `pickup_assigned`, `busy_state`, `no_pickup_component`, `has_mule_pickup`, `ammo_pickup`, `health_pickup`, `pickup_order`, `ally_needs_aid`, `in_combat`, `no_position`, `too_far_from_follow_position`, plus `material_reservation_unavailable` / `material_reservation_failed` from `smart_tag_orders.lua`)
- `skill adaptation <match|compensate>: score <s> (prior <p>, perf <+x>: dmg/min <n>, downs <n>, kill share <k>) -> reaction x<factor>` (info level, `skill_adaptation.lua`; the reaction factor moved by more than 0.05 and `BotSettings` was re-patched, or the level prior resolved late; key `skill_adaptation:<mode>`, 10 s throttle; #122)
- `skill tracking start: <mission> (<label>) challenge <c> resistance <r> circumstance <c>, <archetype> level <N>, mode <mode>, prior <p>` (info level, `skill_adaptation.lua`; once per real mission while `enable_skill_tracking` is on or the skill mode is not `off`; key `skill_tracking:start`)
- `skill tracking skipped: not a real mission (game mode <name>)` (info level; hub, prologue, shooting range and training grounds are not tracked; key `skill_tracking:skip:<game_mode>`)
- `skill tracking skipped: mission not hosted locally` (info level; a Fatshark server runs the mission, so neither the player nor the bots get a record; key `skill_tracking:skip:not_host`)
- `skill tracking record: <mission> <challenge> <result>, <N>s, mode <m>, score <s>-><e> (mean ..., min ..., max ...), kills <n> (elite <n>, special <n>, monster <n>) of <team>, downs <n>, deaths <n>, revives <n>, dmg taken <n>, dmg dealt <n>` (info level at `GameplayStateRun` exit when the mission ran at least 30 s of tracked time; `result` is `won`/`lost`/`unknown`; key `skill_tracking:record`)
- `skill tracking combat: shots <n> (hit <r>, weakspot <r>, kills <n>), swings <n> (hit <r>, weakspot <r>, heavy <n>, enemies hit <n>), dodges <n> (melee <n>, ranged <n>), blocks <n>, toughness breaks <n>, dmg taken melee <n> ranged <n> other <n>, special clear <s> s (n <n>), dmg dealt melee <n> ranged <n>, kills melee <n> ranged <n>, ammo used <n>` (info level, logged with each `skill tracking record` line; rates print `-` below 10 samples, special clear below 3 specials; key `skill_tracking:record_combat`)
- `skill tracking defense: avoidance <r> (dodged <n>, blocked <n>, hits taken melee <n> ranged <n>), perfect blocks <n>, blocks broken <n>, dodges started <n>, toughness dmg taken <n> (melee <n>, ranged <n>), disabled <s> s, coherency <s> s (allies <avg>)` (info level, same exit point; avoidance prints `-` below 10 attacks, allies is the mean ally count while in coherency; key `skill_tracking:record_defense`)
- `skill tracking damage taken: first <attack_type> hit (<attacker breed or none>, <damage>)` (info level, once per attack type per mission; key `skill_tracking:damage_type:<attack_type>`)
- `bot performance tracking on: preset <preset>, <n> changed settings, autopilot <bool>, BetterBots <version>, game <game version> (content <revision>)` (info level, `bot_performance.lua`; once per real mission this client hosts, with `enable_bot_performance_tracking` on; key `bot_performance:start`; #125)
- `bot performance tracking bot<slot>: <template or source> (<archetype> level <L>, <n> talents, combat <ability>, blitz <ability>, weapons <primary> / <secondary>)` (info level, once per bot per mission, on the first 1 s tick after its combat ability is equipped; key `bot_performance:bot:<unit label>`)
- `bot performance record bot<slot> <template or source>: kills <n> (elite <n>, special <n>, monster <n>), dmg dealt <n>, dmg taken <n>, downs <n>, deaths <n>, revives <n>; combat <ability> spent <n> of <n> queued (ready <s> s), blitz <ability> spent <n> of <n> queued (ready <s> s)` and `bot performance rules bot<slot> (spent/queued): combat <rule> <spent>/<queued>, ...; blitz ...` (info level, per bot at `GameplayStateRun` exit, also for missions too short for a saved record; `none` counts charges spent before the slot's first queue; a blitz without charges (Smite, Chain Lightning) shows `ready n/a` and counts confirmed casts as spent; keys `bot_performance:record:<slot>` and `bot_performance:record:<slot>:rules`)
- `bot performance blocks bot<slot> (hold episodes/held s): combat <rule> <n>/<s> s, ...; blitz ...` (info level, same exit point; `-` when the slot recorded no block; key `bot_performance:record:<slot>:blocks`; record v3)
- `bot performance combat bot<slot>: avoidance <r> (dodged <n>, blocked <n>, hits taken <n>), perfect blocks <n>, timed dodges evaded <n>/<n>, timed blocks perfect <n>/<n>, toughness dmg taken <n>, disabled <s> s, coherency <s> s, ammo used <n>` (info level, same exit point; key `bot_performance:record:<slot>:combat`; record v4)
- `skill history loaded (<n> records) from <path>` (debug level, key `skill_history:loaded`), `skill history saved (<n> records) to <path>` (info, `skill_history:saved`), `skill history moved unreadable <path> to <path>.bak` (info, `skill_history:backup`); failures are `mod:warning` lines starting `BetterBots: skill history`
- `skill report written (<n> records) to <path>` (info, `skill_report:write`), `skill report sent to the system browser: <path>` (info, `skill_report:open`; `start "" "<path>"` exited 0), `skill report not written (no report path or io)` (warning, `skill_report:unavailable`); write/open failures are `mod:warning` lines starting `BetterBots: skill report`
- `skill dashboard opened (<n> records, live=<bool>)` / `skill dashboard closed` (info, keys `skill_dashboard:open` / `skill_dashboard:close`) and `skill dashboard unavailable (<reason>)` (info, once per reason per load: `ui_manager_missing`, `view_not_registered`, `open_rejected`; key `skill_dashboard:unavailable:<reason>`)
- `patched opportunity reaction times (min=<s>, max=<s>, skill x<factor>)` (the `skill x` suffix appears only while skill adaptation scales the timing profile; key `human_likeness_patch`)
- `random slots skip DLC classes at bot level <N|max> (outfit tier <tier>)` (info level, once per mission while the bots' outfit tier is below endgame; key `bot_profiles:random_dlc_gate`)
- `bots match the player but the local player has no profile yet; resolving bots unadapted` (info level, once per mission; key `bot_profiles:adapt_no_player`)
- `adapted <class> to bot level <N (player)|N (fixed)|max>: talents kept <k>/<total> (points <budget>), weapon power <primary>/<secondary>, traits/perks kept <k>/<total>, outfit tier <tier>` (info level, once per resolved class per mission; talents for Bot level `match` or `fixed`, power and traits/perks for Bot gear `match`, `low` or `medium`; key `bot_profiles:adapted:<class>`; #122, #126)
- `<slot> quality=<setting> power=<N> stat_value=<v> baseItemLevel=<N> stats=<N> (<stat names>) traits=<N> perks=<N>` (debug line per resolved bot weapon; `quality` is the Bot gear setting; with `match`, `power` is the player's same-slot value, else the difficulty's for an empty slot, and `traits`/`perks` are counted after the caps; key `bot_profiles:weapon:<class>:<slot>`)
- `queued pocketable wield <input> for <pickup> (reason=<reason>)` / `queued pocketable input <input> for <pickup> (reason=<reason>)` (`pocketable_pickup.lua` advanced the carried-item state machine into wield/use; `reason` is `stim_threat`, `corruption`, `health_request`, `ammo_request`, `team_health` or `team_ammo`, the team checks including the bot itself)
- `aiming at the floor before placing <pickup>` (a crate bot hard-aims at the floor 1.5 m ahead for 0.2 s before `place`; key `pocketable_pickup_aim:<unit label>`)
- `pocketable use completed for <pickup>` / `pocketable ended without confirmation for <pickup>` / `pocketable use timed out for <pickup>` / `pocketable wield timed out for <pickup>` (carried pocketable follow-through succeeded, ended ambiguously, or stalled)
- `fallback item blocked <ability> (slot locked by <ability> <reason>)` (item fallback hit the shared BetterBots slot-lock fast retry instead of waiting out the normal wield timeout)

v2.0 lines (all debug level with the default 2 s throttle unless noted; `<U>` is the bot's unit label in the key):

- Pocketable support (#24, #97, `pocketable_pickup.lua`):
  - `pocketable ally use completed: <pickup> -> <target> (reason=<r>, target_health=<N>%)` (`enable_pocketable_ally_use`; corruption syringe used on an ally within `pocketable_ally_range`; key `pocketable_ally_success:<U>`)
  - `pocketable handed over: <pickup> -> <target> (reason=<r>, target <slot>=<v>)` (`enable_pocketable_handover`; give to a player who asked on the com wheel; key `pocketable_handover_success:<U>`)
  - `cancelled pocketable <mode> of <pickup> at <target> (<reason>)` (ally use or hand-over aborted; key `pocketable_pickup_target_cancel:<U>`)
  - `queued pocketable input <input> at <target> for <pickup> (reason=<r>)` (targeted ally or give input; `reason` adds `ally_heal`, `<health|ammo>_request_ally` and `<health|ammo>_request_give`; key `pocketable_pickup_target:<U>`)
  - `allowing spare healing pickup <pickup>: humans with an empty <slot> are healthy` (`enable_pocketable_spare_healing`; once per bot and pickup; key `pocketable_pickup_spare:<U>`)
  - `Cartel Special to refresh Chemical Dependency (stacks=<s>/<max>)` (#38 Hive Scum; key `broker_syringe:chemical_dependency:<U>`)
- Healing deferral (#97, `healing_deferral.lua`):
  - `medical crate permitted: bot=<U> health=<pct> needs_non_permanent_health=<bool> human_needs_healing=<bool>` (once per bot and crate; key `healing_deployable_permit:<U>`)
  - `medical crate reached: bot=<U> distance=<d>m health=<pct>` (once per crate, inside the crate's heal radius; key `healing_deployable_reached:<U>`)
  - `health station interaction skipped: ally needs aid (<need_type>)` (key `healing_station_interact_ally_aid:<U>`)
- Ammo (#97, `ammo_policy.lua`): `grenade refill from ammo pickup: <pickup> (bot=<slot>, ability=<name|unknown>, charges=<a>-><b>/<max>)` (a throwing-knife style blitz refilled from an ammo pickup; key `grenade_ammo_refill:<U>:<pickup>`)
- Team placement and revive cover (#119, #86, `area_placement.lua`):
  - `area placement <ability> mode=<mode> point=<x,y,z|engine_aim> covered=<n>/<members|n/a> human_dist=<d|none> rule=<rule>` (plan chosen; key `area_place:<ability>:<U>`)
  - `area placement steering <ability> aim to <point> (flat=<d>[, launch=<angle>][, clamp=<reason>], profile=<p>)` / `area placement <ability> keeps engine aim (profile=<p>)` (once per plan; the second for casts BetterBots cannot steer)
  - `revive cover: <ability> cast for <target> (need=<need_type>, dist=<d>, rule=<rule>)`, `revive cover: holding interaction with <target> until <ability> lands` (once per plan; key `revive_cover_hold:<U>`), `revive cover: released interaction with <target> after <ability> (outcome=<placed|hold_timeout|...>, held=<s>s)`
- Friendly zones and formation (#120, #117):
  - `friendly zone detected: <kind> seek_radius=<r>m` (info, once per zone unit; key `zone_detect:<kind>:<U>`)
  - `zone follow entered <kind> (zone_dist=<d>m, from_follow=<d>m)` / `zone follow released <kind> (reason=<r>)` (info, interval 0; reasons `no_leader`, `follow_inside`, `unreachable`, `switch`, `disabled`, `zone_ended`, or the busy reason `hold_position`, `revive`, `combat`, `pickup`; key `zone_follow:<kind>:<U>`)
  - `formation spread <m>m: found <f>/<needed> destination points` (key `formation_spread:points:<m>:<f>:<needed>`) and `formation spread <m>m: <U> coherency members=<N>` (key `formation_spread:coherency:<N>:<U>`); each logs only when the count changes
- Cover seeking (`cover_seeking.lua`, `enable_cover_seeking`; keys `cover_seeking:<kind>:<U>`):
  - `cover fallback chosen (reason=<vanilla_too_far|vanilla_out_of_coherency|vanilla_all_failed|no_vanilla_candidate>, blocked=<b>/<shooters>, bot_dist=<d>, leader_dist=<d>, candidates=<N>)` (info)
  - `cover kept vanilla spawn point (bot_dist=<d>, leader_dist=<d>, candidates=<N>)`
  - `cover found no line-of-sight-breaking spot (reason=<r>, shooters=<N>, candidates=<N>)`
  - `cover threats withheld (reason=<reason>)` (only when threats were set; ally aid, priority target, interaction or melee pressure)
- Ranged (#115, #92):
  - `combat utility floored for ranged target (distance=<d>, vanilla=<u>, floor=<f>, max=<m>)` (`ranged_engagement.lua`; only with `ranged_engagement_distance` > 0; key `ranged_engagement:<U>`)
  - `weakspot override applied (breed=<breed>, node=<node>)` (interval 0; key `weakspot_aim:<target>:<U>`), `weakspot shield API missing; leaving Bulwark on vanilla aim`, `weakspot override node missing; leaving vanilla aim (breed=<breed>, node=<node>)` (one-shot)
  - `ranged aim node <j_head|j_spine> (breed=<breed>, chance=<c>, bot=<U>)` (the head-aim roll on a gun that lists both nodes; once per bot, key `weakspot_head_chance:<U>`)
  - `melee head aim (target=<unit>, bot=<U>)` (`enable_melee_head_aim`; once per bot, key `melee_head_aim:<U>`)
  - `translated reload -> reload_pressed (template=<template>, bot=<U>)` (shotpistol_shield vanilla bug: the bot BT queues `reload`, the template only accepts `reload_pressed`; key `reload_translate:<template>:<U>`)
- Peril and vent (#38):
  - `vent held for peril talent <talent> (peril=<p>, vent_start=<p>, vent_stop=<p>)` (`enable_peril_talent_vent_window`; key `peril_talent_vent_hold:<U>`)
  - `grenade deferred during active vent (weapon=<template>, action=<action_vent|action_force_vent>, peril=<p>)` (`grenade_fallback.lua`; key `grenade_defer_vent:<U>`)
- Abilities (#38):
  - `talent rule <rule> (talent=<talent>, activate=<bool>)` (Veteran, Zealot, Ogryn, Hive Scum heuristics; global key `talent_rule:<rule>`)
  - `precision stance toggled off after <s>s idle (no target, no enemies within 30m)` (`ability_queue.lua`; key `stance_toggle_off_idle:<U>`)
  - `relic channel aborted (health=<h>, nearby=<N>, coherency=0)` (`item_fallback.lua`, `enable_relic_channel_abort`; queues `cancel_channeling` once per channel; key `relic_channel_abort:<U>`)
  - `hive scum heuristic context missing talents table; talent-aware rules stay off` and the zealot and skitarii equivalents (one-shot, key `missing_talents_context:<class>`)
- Sisters (#123, `heuristics_sisters.lua` / `sisters_abilities.lua`):
  - `sisters faith reserve held <ability> (faith=<f>, cost=<c>, reserved for <other>=<c2>)` (`enable_dauntless_faith_reserve`; key `sisters_faith_reserve:<ability>:<U>`); the decision logs carry rule `<ability>_block_faith_reserve`
  - `sisters syringe seeded ally <ally> (needs_help=<bool>, dist=<d>, action=<action>)` (interval 0, logged when the seeded ally changes; key `sisters_syringe_seed:<U>`)
  - `sisters whip second lash queued (rule=<r>, front=<N>, faith=<f>)` (interval 0; key `sisters_whip_second_lash:<U>`); a dropped second lash shows as `blocked foreign weapon action ability_pressed while keeping dauntless_whip second_lash:<rule>` under the existing `lock_weapon_action:` key
  - `sisters suppressed bot faith HUD sound` (30 s interval; key `sisters_faith_sound`)
  - rule names in the decision and queue logs: syringe `dauntless_syringe_revive`, `_heal`, `_cleanse`, `_block_no_ally`; whip `dauntless_whip_crowd`, `_stagger_priority`, `_peel`, `_replenish_toughness`; `dauntless_prayer_revive_cover`, `dauntless_prayer_crowd_pressure`, `dauntless_banner_revive_cover`; holy grenade `grenade_holy_block_out_of_range`, `grenade_holy_block_no_crowd`
- Grenade tactics (#80, `grenade_fallback.lua` / `grenade_tactics.lua`):
  - `grenade tactics commit <template> (family=<f>, opportunity=<o>, placement=<pm>, target=<unit|none>, pos=<x,y,z>, cluster=<count>/<score>, claimed_skipped=<N>, commit_policy=<cp>, confidence=<c>, rule=<r>)` (key `grenade_tactics_commit:<template>:<U>`)
  - `grenade tactics held <template>: <detail>` with details `cluster already claimed by <U> (...)` (`grenade_tactics_block_team_overlap`), `live mine within <r>m of <pos>` (`grenade_tactics_block_mine_overlap`) and `reserve charge kept (charges=<c>/<max>, preset=<p>, opportunity=<o>)` (`grenade_tactics_block_reserve`)
  - `grenade tactics whistle retask: dog left on companion tag (#49) toward <unit|none>, whistle charge held`
  - `grenade aim aborted after revalidation (rule=<r>, reason=<rr>, ...)` / `grenade soft-hold ignored after commit (rule=<r>, reason=<rr>, ...)`; reasons `gate_passed`, `soft_hold`, `gate_blocked`, `safety_block`, `intent_target_alive`, `cluster_holds`, `cluster_dispersed`, `zone_placement`, `companion_assumption_lost`, `pressure_remains`, `pressure_gone`
- Weapon specials (#33, #43):
  - `ranged special <windup|queued|released> (family=<stock_bash|shove|pistol_whip|bayonet|shield_bash>, weapon=<template>, target=<breed|unknown>, bot=<slot>, fire_input=<input>)` (`enable_extended_weapon_specials`; key `ranged_special:<family>:<stage>:<U>`)
  - `defense special started (family=<parry|slab_brace>, input=<input>, attacker=<breed>, bot=<U>)` / `defense special ended (family=<f>, action=<action>, bot=<U>)` (`enable_parry_specials`)
  - `voidblast charge queued (start=<forced_start|rearm>, bot=<U>, peril=<N>%)`, `voidblast charge ready (level=<l>, min=<m>, bot=<U>)` (once per charge), `voidblast anchor locked (lead=<l>, bot=<U>, target=<unit>, pos=<x,y,z>)` (`enable_voidblast_charged_fire`, `voidblast_min_charge`)
- Timed dodge (`timed_dodge.lua`, `enable_timed_dodge`):
  - `timed dodge (reason=<unblockable|no_block|block_break>, attacker=<breed>, lead=<s>, dir=<side|away|back_side|back>, bot=<U>)` (key `timed_dodge:<U>`)
  - `timed dodge skipped: no clear escape (reason=<r>, attacker=<breed>, bot=<U>)` (key `timed_dodge_blocked:<U>`)
  - `timed dodge <evaded|not evaded> (attacker=<breed>, bot=<U>, dist=<m>, evaded <n>/<total>)` after the hit; evaded means the attacker dealt the dodging bot no damage during that swing; `dist` is the flat attacker distance at the hit; for a weapon-reach swing (default dodge reach 2.4 m) a miss inside that reach means the dodge fell short (key `timed_dodge_outcome:<outcome>:<U>`)
- Perfect-block timing (`perfect_block.lua`, `enable_perfect_block_timing`):
  - `perfect block timed (lead=<s>, bot=<U>)` when a held block goes up (key `perfect_block_timed:<U>`)
  - `melee blocks perfect: timed <p>/<n>, other <p>/<n> (bot=<U>)`, running counts of the bot's melee blocks and perfect ones (key `perfect_block_stats:<U>`, every 5 s at most)
- Skitarii servo-skull (#114, keys `servo_skull_hack:<kind>:<U>`):
  - `servo-skull hack ordered on <device> (source=<human_tag|autonomous>, dist=<d>)`, `servo-skull hack started on <device> (source=<s>)`, `servo-skull hack ended on <device> (<device_gone|decode_finished|decode_resumed|device_still_stalled>)`, `servo-skull hack tag on <device> never started`
  - `servo-skull hack held on <device> (<claimed_tag|claimed_skull|human_decoding|engine_rejects>)` (deduped per bot and device)
  - `bot <slot> servo-skull-tagged <target> (reason: <r>, skull_on_target=<bool>, improved_tagging=<bool>)` (`enable_servo_skull_tag`, needs `enable_pinging`; key `companion_tag:servo_skull:<U>`) and `bot <slot> skipped companion tag for <target> (reason: servo_skull_rejects)`
- Pinging: `bot <slot> skipped ping for <target> (reason: not_facing)` (`ping_system.lua`; the engine rejects a tag the tagger does not face; check shared with `companion_tag.lua`) and `bot <slot> deferred companion tag on <target> (not facing target; engine would reject)`
- User profiles (#84):
  - `loaded <N> custom bot profiles from <path> (<S> skipped[, checks pending: <a, b>])` (info, interval 0; key `user_profiles:loaded`)
  - `mod:warning` lines `BetterBots: custom bot profiles: <file error> ...`, `BetterBots: skipped custom bot profile <label>: <error>[ (+N more, see /bb_profiles)]`, `BetterBots: custom profile <class> not used: <message>` and `BetterBots: bot slot <N>: custom profile <key> is not loaded or failed its checks; the slot keeps the base-game bot (see /bb_profiles)`

### Version stamps and `bot_performance` record v4

Each mission record in `betterbots_skill_history.json` (`skill_adaptation.lua`, record `v=1`) carries `betterbots_version`, `game_version` and `game_content_revision`. `bootstrap.lua` `record_versions()` builds them from `MOD_VERSION` (`BetterBots.lua`, currently `"2.0.0"`; `scripts/release.sh` refuses a tag that does not match it), `APPLICATION_SETTINGS.game_version` and `APPLICATION_SETTINGS.content_revision` (else `LOCAL_CONTENT_REVISION`). Older records lack them; `bb-log perf --version unknown` selects those.

The `bot_performance` table (`bot_performance.lua`, `RECORD_VERSION = 4`) holds the same three stamps next to `v`, `window_s`, `preset`, `autopilot`, `settings` and `bots`. v2 added free-blitz cast counting; v3 added the stamps and `decision_blocks` on each ability record:

```text
decision_blocks = { <rule> = { n = <hold episodes>, s = <held seconds, rounded> } }
```

A rule that blocks again within 1 s (`BLOCK_EPISODE_GAP_S`) extends the current episode; otherwise `n` grows. Each slot keeps at most 24 rules (`MAX_BLOCK_RULES`): the 24th place is `other`, which collects every later rule; a non-string rule counts as `none`. The field is not called `blocks` because the bot record already has a `blocks` counter for blocked melee hits.

v4 added `combat_stats.lua`'s new counters to each bot entry: `damage_dealt_melee`/`_ranged`, `kills_melee`/`_ranged`, `ammo_used`, `dodges_started`, `perfect_blocks`, `blocks_broken`, `hits_taken_melee`/`_ranged`, `toughness_damage_taken` (and `_melee`/`_ranged`), `coherency_s`, `coherency_allies_s` and `disabled_s`. The player's mission record gains the same fields and `avoidance_rate` and stays `v=1`, since the fields are additive. Bot entries also carry the bot-only `timed_dodges`, `timed_dodges_evaded`, `timed_blocks` and `timed_blocks_perfect`. Hits and toughness damage count only while the player is not disabled. `bb-log perf` reads these fields for its combat table and skips older records.

## Intentionally suppressed (noise reduction)

The following were removed/throttled to reduce chat spam during testing:

- **`bt gate evaluated`** — removed entirely; redundant with decision log
- **`decision -> false`** — suppressed; BT-path false decisions are no longer logged
- **`fallback held` with `nearby=0`** — suppressed; idle holds produce no log output
- **`blocked (template_name=none)` in BT path** — throttled to 20s (was 2s); expected for item abilities
- **Cached `charge_nav` blocked JSONL events** — suppressed; the first concrete
  failure reason is still emitted, but `cached_<reason>` repeats are console-
  throttled only and do not enter `betterbots_events_*.jsonl`

**Observability impact:** Idle-state bot decisions (no enemies nearby) are completely invisible in new logs. `bb-log summary` `held_idle` counter will show 0 for runs after this change. This is acceptable for combat-focused heuristic tuning but means idle behavior issues won't appear in logs. Re-enable by reverting the `num_nearby > 0` guard on the `fallback held` log in `ability_queue.lua` if needed.

## Interpreting failures

- `fallback queued` without `charge consumed`:
  - the input was queued, but the activation pipeline failed later.
- `fallback skipped combat_ability_action (template_name=..., equipped=unknown)`:
  - the combat ability has no usable template and no equipped combat ability for the item path to take over. Item abilities (Stimm Supply, Chordclaw, relic, force field, drone) skip the template path silently by design; their item path logs `fallback item ...` lines instead.
- repeated `fallback item blocked ... unsupported weapon template`:
  - add a new item sequence mapping in `BetterBots.lua`.
- repeated `fallback item continuing charge confirmation ... lost combat-ability wield ...`:
  - another behavior node is switching away during cast/channel; verify whether lock lines (`blocked weapon switch while keeping ...`) are present.
- repeated `grenade queued wield for <grenade> ...` plus `blocked weapon switch while keeping <grenade> sequence (raw_input=grenade_ability_pressed)`, with no `grenade wield confirmed, waiting for aim`, `grenade queued <aim_input> for <grenade>`, `grenade releasing toward ...`, or `grenade charge consumed`:
  - the wield blocker is swallowing the grenade's **own** slot-switch request (`wield` + raw input `grenade_ability_pressed`) during `state.stage == "wield"`.
  - this is an allowlist/sequence bug in `grenade_runtime.should_block_wield_input()`, not a ballistic/gravity-aim failure.
- `grenade auto-fire complete without stable grenade slot (slot=slot_primary|...)` for Zealot knives or Broker flash:
  - expected since 1.13.0: those blitzes throw from the current weapon through the base quick-throw actions, so the grenade slot is never wielded.
- `Could not find matching input_sequence for queued action_input ...` in the engine console log:
  - BetterBots queued an input the current weapon template no longer defines; the engine drops it silently. `make patch-check` should have caught a literal one (see `docs/dev/debugging.md`).
  - do not blame the gravity-aware aim path unless the log first reaches `grenade wield confirmed, waiting for aim` and then starts emitting `grenade aim ballistic for <grenade>` / `grenade aim flat fallback for <grenade>`.
- `ERROR [WorldLevelDespawnManager] Unregistering orphaned unit [Unit '#ID[74520a188ed5e821]']` at level teardown, once per Boom Bringer shot:
  - vanilla and harmless. `#ID[74520a188ed5e821]` is `content/weapons/player/ranged/missile_launcher/launcher_prop/launcher_prop`, the discarded launcher that `MissileLauncherEffects._spawn_prop` spawns untracked on unwield after a shot (`missile_launcher_effects.lua:24-53`). Teardown deletes it right after logging it (`world_level_despawn_manager.lua:177-190`).

## Writing debug logging for new features

Debug logging is **permanent infrastructure**, not throwaway diagnostics. Every feature's logs must survive across releases to catch regressions and validate working state. Never mark logs as "remove after validation."

### Log levels

`enable_debug_logs` is a dropdown in DMF options:

- `Off` — no `_debug_log` output
- `Info` — one-shot patches and confirmations only
- `Debug` — default diagnostic level for ability decisions and state changes
- `Trace` — includes per-frame diagnostics such as sprint traces

Poxburster suppression confirmations are logged at `Debug`, not `Trace`, so normal validation runs can confirm that path.

### Rules

1. **Gate expensive reads behind `_debug_enabled()`**. `read_component()`, `has_extension()`, and string concatenation run on the hot path (multiple bots, every frame). Only pay that cost when debug mode is on.

2. **One-shot dedup for repeated events**. Most bot actions repeat every frame. Use one of two patterns:
   - **Weak-keyed set** for object-keyed dedup (scratchpad, unit): `local _logged = setmetatable({}, { __mode = "k" })`. Entries auto-clear when the key is GC'd (e.g. scratchpad recycled between missions).
   - **String-keyed set** for combo dedup: `local _logged_combos = {}`. Build a key like `bot_slot .. ":" .. template .. ":" .. action` and skip if already seen. Use this when the discriminator is a value, not an object reference.

3. **Throttle key convention**. The first argument to `_debug_log(key, t, msg, interval, level)` is `"feature_tag:" .. discriminator` — e.g. `"may_fire_swap:shoot_charged"`, `"grenade_state:wait_aim"`, `"peril_block:shoot_pressed:" .. _unit_label(unit)`. This key is an internal throttle/dedup identifier only. `_debug_log` prints **only the message**, not the key, so console-log filtering must grep the human-readable message text (for example `_may_fire swap: ...`), not the key string.

   **Per-bot keys are mandatory in per-bot code paths.** `_debug_log` throttles by key — if multiple bots fire the same key in the same frame (same `fixed_t`), only the first bot's message appears. All others are silently dropped. Any `_debug_log` call inside a hook or function that runs per-bot (condition evaluation, ability queue, grenade fallback, etc.) **must** include `.. ":" .. _unit_label(unit)` in the key. Logs that fire once globally (init patches, startup messages) don't need this. Keep the **message prefix** stable and grep-friendly too, because that is what actually lands in the console log.

   **Unit labels.** Never `tostring(unit)`: an engine unit stringifies to its model's resource ID (`[Unit '#ID[f888cbd0f5a35360]']`), which every human player character shares, and every poxwalker shares another. `_unit_label(unit)` (`Debug.unit_label`, injected through `init` deps) returns `bot<slot>` / `player<slot>` for player units (via `Managers.state.player_unit_spawn:owner`) and a per-instance `unit#<n>` for everything else; non-unit values (strings in tests, `"none"`) pass through `tostring`. Messages and JSONL fields that name units (`bot=`, `target=`, `unit=`) use these labels. A `unit#<n>` number is assigned on first sight and restarts when the mod reloads, so compare numbers only between two reloads.

4. **Log the confirmation signal**. Each feature should log the event that proves it fired correctly:
   - State machine transition → log the new state and trigger
   - Input swap/translation → log what was swapped and why
   - Suppression/block → log what was blocked and the reason
   - Injection/patch → log once at load time that the patch applied

5. **Don't log no-ops**. Idle paths, false conditions, and expected skips produce no output. If a bot has no enemies nearby and the heuristic returns false, that's not interesting. Only log when something happened.

### Example: one-shot scratchpad logging

```lua
local _logged = setmetatable({}, { __mode = "k" })

-- Inside a hook:
if not _logged[scratchpad] and _debug_enabled() then
    _logged[scratchpad] = true
    _debug_log(
        "feature_tag:" .. tostring(discriminator),
        _fixed_time(),
        "human-readable message with key values"
    )
end
```

### Example: combo-key logging

```lua
local _logged_combos = {}

-- Inside a per-frame hook:
if _debug_enabled() then
    local key = bot_slot .. ":" .. template .. ":" .. action
    if not _logged_combos[key] then
        _logged_combos[key] = true
        _debug_log("feature:" .. key, _fixed_time(), "descriptive message")
    end
end
```

### Updating the log line catalog

When adding new `_debug_log` calls, add the corresponding log line to the "Key BetterBots log lines" section above. Include the prefix pattern and a brief description of when it appears.

## Structured event log (JSONL)

Parallel to debug text logging. Enable via mod setting `Enable event log (JSONL)` (`enable_event_log` in code).

### Output

`./dump/betterbots_events_<timestamp>.jsonl` — one JSON object per line.

**Filename timestamp** uses wall-clock `os.time()` (epoch seconds), not simulation `fixed_t` which resets each mission. This prevents filename collisions across runs.

**Working directory caveat:** Darktide's CWD is `binaries/`, so files land in `<game-root>/binaries/dump/`. The `bb-log events` command expects `EVENTS_DIR=./dump` relative to CWD — run it from the `binaries/` directory or adjust the path.

### Event types

| Event | When | Key fields |
|-------|------|-----------|
| `session_start` | First bot update tick | version, bots[] |
| `decision` | Every heuristic eval | result, rule, source, bot, ctx, skipped_since_last |
| `queued` | Action input sent | input, source, rule, attempt_id |
| `item_stage` | Item state transition | stage, profile, input, attempt_id |
| `consumed` | Charge spent | charges, attempt_id |
| `blocked` | Item sequence failure | reason, stage, profile, attempt_id |
| `snapshot` | Every 30s per bot | cooldown_ready, charges, ctx, item_stage |
| `grenade_stage`, `complete` (grenade) | Grenade/blitz sequence stage and end | bot, ability, stage, attempt_id, source=`grenade`, reason, input, plus the #80 tactics fields below |
| `revive_ability` | Defensive ability before a rescue | bot, ability, template, equipped_ability_name, interaction, enemies |
| `scenario_start`, `scenario_spawn`, `scenario_spawn_failed`, `scenario_result`, `scenario_clear` | `/bb_scenario` runs | scenario, run_id, expect[], requested/resolved distance and count, breed, placement, status |
| `scenario_wound`, `scenario_ally_state`, `scenario_deployable` | v2.0 scenario setup | unit, health; unit, state (`knocked_down`/`hogtied`); deployable, anchor, placement |

Grenade events (`grenade_stage`, `complete`, `blocked` with `source="grenade"`) carry the grenade tactics fields from `grenade_tactics.event_fields` when a decision exists: `opportunity` (`companion_retask`, `companion_detonate`, `defensive_breathing_room`, `boss_or_elite_punish`, `interrupt_special`, `hold_point_denial`, `priority_pick`, `horde_clear`), `placement_mode` (`target`, `direct`, `cluster`, `ally_zone`, `ally_defense`, `self_feet`, `choke_path`, `self`), `commit_policy` (`track_target`, `cluster`, `pressure`, `zone`, `companion`, `legacy`), `family` (`direct_impact`, `aoe_lethal`, `aoe_control`, `placeable`, `companion`, `self_cast`), `cluster_count`, `cluster_score` and `confidence` (cluster or ally zone: `min(1, count/6)`; direct: `min(1, score/4)`; a placement point: 0.75; else 0.5). `blocked` with `reason="revalidation"` also carries `rule` and `revalidation_reason`.

For daemonhost investigations, `decision.ctx` now preserves
`target_is_dormant_daemonhost`, `target_daemonhost_aggro_state`, and
`target_daemonhost_stage` when the current target is a daemonhost, so JSONL
traces can distinguish stage-aware pre-aggro suppression from active-fight
self-defense behavior.

### Hot-reload behavior

`Ctrl+Shift+R` resets all module-local state (buffer, file path, enabled flag). DMF does **not** re-fire `on_game_state_changed` for the current state, so the normal `start_session` path doesn't trigger.

**Recovery:** At load time, BetterBots checks if the event log setting is enabled and bots are alive. If so, it re-enables logging and starts a new session file. This means a hot-reload mid-mission produces a new JSONL file (previous buffer is lost if not yet flushed).

### Correlation

Events carry `attempt_id` (monotonic per session) to link decision → queued → consumed chains. `bot` field is the player slot index.

`ctx` is the `Debug.context_snapshot(...)` payload. It includes the combat signals used by heuristics, including `in_hazard` for hazard-aware validation and `target_is_near_dormant_daemonhost` for daemonhost keepout checks.

### Analysis

```bash
bb-log events summary    # counts + approval rate + per-bot consumes
bb-log events rules      # hit rates per ability+rule
bb-log events trace N    # timeline for bot slot N
bb-log events holds      # false decision distribution
bb-log events items      # item sequence success/fail
bb-log events raw FILTER # passthrough to jq
```

### Text-log Consume counter is profile-dependent

`bb-log summary`'s "Consumes by ability" table is built from the text-log `grenade charge consumed` line, which only fires for grenade profiles whose completion signal is auto-unwield (frag, krak, fire, throwing knives, rocks, box, adamant grenades). Profiles whose completion signal is **external action confirmation** — most notably `psyker_smite` via `confirmation_action = "action_use_power"`, plus assail and chain lightning — complete the state machine via the `grenade external action confirmed` path and **never emit a consume line**. Those grenades still fire correctly; they just don't appear in the text-log Consumes table.

**Authoritative counts live in the JSONL event log.** When validating "did this grenade actually fire", use:

```bash
bb-log events raw | grep '"ability":"psyker_smite"' | \
  grep -oE '"event":"(queued|complete|blocked)"' | sort | uniq -c
```

or the equivalent `jq` filter. The `queued` → `complete` ratio tells you whether throws landed or got blocked (usually via `reason=revalidation` when density-gated templates lose the aim-window race).

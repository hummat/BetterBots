# Debugging and Testing

## Debug tools available

### DMF built-in (already available)

| Tool | Usage | Notes |
|------|-------|-------|
| `mod:echo(msg, ...)` | Print to chat + log file | What we use now. Configurable output modes (0-7). |
| `mod:error(msg, ...)` | Red alert + log | For serious errors. Plays notification sound. |
| `mod:warning(msg, ...)` | Warning level | For unexpected but non-fatal conditions. |
| `mod:debug(msg, ...)` | Debug level | Disabled by default in DMF. We use our own `_debug_log()` instead. |
| `mod:dump(table, name, depth)` | Dump table to log | Recursively prints table with depth limit. Handles circular refs. |
| `mod:dtf(table, name, depth)` | Dump table to JSON file | Exports to `./dump/table_name.json`. Alias: `mod:dump_to_file()`. |
| `mod:pcall(func, ...)` | Safe call with stack trace | Wraps in `xpcall` + `Script.callstack()`. Errors logged, no crash. |
| `mod:command(name, desc, func)` | Register `/name` chat command | Runtime debugging commands. Per-mod namespace. |
| `mod:persistent_table(id, default)` | Table survives hot reload | For debug state across `Ctrl+Shift+R` reloads. |

### Community tools

| Tool | What it does | Install |
|------|-------------|---------|
| **Modding Tools** (Nexus #312) | Table inspector, variable watcher, enhanced console | Recommended for development |
| **Power DI** (Nexus #281) | Data collection framework, auto-saves to disk | For statistical analysis of bot behavior over time |

### Log file workflow

**Location (Linux/Proton):**
```
~/.local/share/Steam/steamapps/compatdata/1361210/pfx/drive_c/users/steamuser/AppData/Roaming/Fatshark/Darktide/console_logs/
```

**Real-time monitoring:**
```bash
tail -f "<path>/console_logs/console-*.log" | grep --line-buffered "BetterBots\|Script Error\|Lua Stack"
```

**Key log markers to grep:**
- `[MOD][BetterBots]` — our mod's output
- `<<Script Error>>` — Lua errors
- `<<Lua Stack>>` — stack traces
- `<<Crash>>` — engine crashes

**BetterBots-specific log patterns (for grep/rg):**

| Pattern | What it means |
|---------|---------------|
| `fallback queued` | Ability input was sent to the action queue (activation attempt) |
| `fallback held` | Heuristic decided NOT to activate (with rule name + nearby count) |
| `fallback blocked` | Ability on cooldown or action_input invalid (post-activation spam) |
| `blocked lossy network-sync profile overwrite` | `BotPlayer.set_profile` one-shot guard blocked the lossy 1.11+ sync overwrite for a resolved bot profile (#65) |
| `allowed profile update` | `BotPlayer.set_profile` hook passed a later legitimate profile update through after the one-shot guard |
| `named cryptic bot <name> (base game has no cryptic bot names)` / `named ogryn bot …` | `ProfileUtils.bot_character_name` returned the base-game `<bot_character_name>` placeholder for a breed without a `BotSettings.bot_names` list, and BetterBots gave the bot a fallback name instead. Key: `bot_profiles:fallback_name:<name>` |
| `Stimm Lab points <spent>/<budget>, Cartel Special recharge <n> s` | A Hive Scum bot spawned with its template's Stimm Lab picks; the recharge comes from the engine's own syringe lerp and is omitted when that module is unavailable. Key: `bot_profiles:stimm_points:<slot>` |
| `bot compensation profile base-game` / `bot compensation profile override` / `bot compensation profile buff-suppressed` | Bot survivability compensation selector resolved to the base-game identifier, a BetterBots override, or the temporary spawn-buff suppression value. Logged once per identifier when debug logging is enabled. |
| `suppressed base-game bot incoming damage modifier` | Bot incoming-damage reduction toggle removed an enemy attack's bot-only damage multiplier for the synchronous base-game damage call. |
| `charge consumed` | Ability charge was spent (confirmed activation) |
| `post-charge grace started` | Engagement leash recorded a movement-ability charge and started the temporary grace window (#47) |
| `one-shot context dump` | First-time context dump for a template (debug-only) |
| `fallback item queued` | Tier 3 item-ability input sent |
| `fallback item blocked` | Tier 3 sequence failed (timeout, drift, etc.) |
| `unsupported grenade template` | Grenade/blitz heuristic approved a template with no mapped throw profile |
| `grenade queued <input> for <grenade>` | Grenade/blitz stage machine advanced a named input for a specific grenade; use this to distinguish Assail aimed `zoom`/`zoom_shoot` from crowd-burst `shoot` |
| `grenade aim ballistic for <grenade>` / `grenade aim flat fallback for <grenade>` / `grenade aim unavailable for <grenade>` | Aim solver path chosen for the current grenade/blitz; strongest runtime signal for new Assail/area-grenade aiming logic. Aim lines include `bot=`, `target=`, `target_alive=`, and `target_breed=` so no-LOS aborts can be correlated with later throws. `(no_los)` means the target perception reported wall occlusion, so the throw was refused before release. |
| `grenade aim lost dead target for <grenade>` | The grenade/blitz had a target earlier in the sequence, but that unit died before release so BetterBots aborted instead of using a stale aim point |
| `grenade soft-hold ignored after commit` | A grenade/blitz already reached the aimed-throw stage, so a revalidation `*_hold` rule was treated as transient density/context drift and the throw continued; hard `*_block_*` rules still abort |
| `grenade charge query failed for <grenade>` | The live ability extension threw while BetterBots queried grenade/blitz charges; Assail crowd bursts then fail closed as `charges unknown` |
| `grenade retained live precision target for <grenade>` | Precision blitz lost the live perception slot during the handoff but kept the already-resolved still-alive target instead of aborting immediately |
| `grenade burst unavailable for <grenade>` | A depletion-style Assail crowd burst was refused because the live shard count could not be resolved, so BetterBots failed closed instead of guessing |
| `grenade followup stopped at peril for <grenade>` | Assail or another multi-shot blitz stopped its followup chain because the configured shared warp peril line was reached |
| `grenade followup stopped at peril guard for <grenade>` | A multi-shot blitz stopped defensively because the peril stop line was armed but the live peril reading disappeared |
| `voidblast aim fallback` | `forcestaff_p1_m1` had a locked charge anchor but BetterBots had to fall back to vanilla aim because anchor resolution, target-velocity lookup, or direct-look rotation setup failed |
| `restored Voidblast locked target after vanilla _update_aim error` | BetterBots restored `perception_component.target_enemy` after a forced-target `forcestaff_p1_m1` `_update_aim` call threw |
| `voidblast charged fire override` | `forcestaff_p1_m1` forced the charged release input (`trigger_explosion`) even though vanilla was still on the non-ADS `shoot_pressed` path |
| `grenade deferred during active weapon charge` | Grenade fallback refused to interrupt an already-charging non-grenade weapon action, notably Voidblast staff `action_charge` |
| `patched poxburster breed` | Poxburster `not_bot_target` flag removed (#34) |
| `suppressed poxburster target_enemy (` | Bot cleared `target_enemy` when a poxburster was unsafe to shoot (#34) |
| `suppressed poxburster opportunity_target_enemy (` / `suppressed poxburster urgent_target_enemy (` / `suppressed poxburster priority_target_enemy (` | Bot cleared unsafe poxbursters from the secondary perception slots (#34) |
| `pushing poxburster (bypassed outnumbered gate)` | Bot forced the melee push path against a poxburster; key is per-bot via `scratchpad.unit` to avoid throttle collisions (#54) |
| `injected default bot_gestalts` | T5/T6 bot received killshot/linesman gestalts (#35) |
| `bot ADS confirmed (ranged_gestalt=` | Bot entered aim-down-sights with injected gestalt (#35) |
| `bot weapon: bot=` | Template-tagged queued weapon input for `#43` diagnosis; includes bot slot, wielded slot, weapon template, warp template, action, raw_input, target slot, target unit, target liveness, and target breed |
| `combat utility selected` | Debug-only `BtRandomUtilityNode` diagnostic for the bot `in_combat` selector; shows chosen branch/leaf (`combat/shoot`, `follow/successful_follow`, etc.), utility scores, target type/distance, ally distance, and current weapon so hesitation can be localized to utility choice vs action execution. The selector is weighted-random, so the highest utility score does not always win. No-target follow selections are intentionally suppressed, and repeated identical selection/target/weapon tuples are logged once per bot. |
| `stream action queued for` | Direct confirmation that a stream-specific queue input (`shoot_braced`, `trigger_charge_flame`, etc.) actually reached `bot_queue_action_input` successfully (#87) |
| `patched opportunity reaction times` | Human-likeness timing patch applied live (#44). With skill adaptation active the line ends in `, skill x<factor>)` and the min/max are already scaled (#122) |
| `HumanLikeness: BotSettings.opportunity_target_reaction_times is nil or missing .normal` | Human-likeness timing patch could not bind because the engine settings shape changed |
| `leash scaled` | Human-likeness pressure leash scaling fired in combat (#44) |
| `type flip ` | Target-type hysteresis allowed a real melee/ranged transition at the perception/math layer (#90) |
| `type hold ` | Target-type hysteresis actively suppressed a raw type flip at the perception/math layer (#90) |
| `close-range ranged family kept ranged target type` | Supported close-range ranged family overrode the normal melee fallback and kept the bot in ranged mode (#41 narrow) |
| `ammo conservation kept melee target type on trash (breed=<breed>, distance=<d>)` | `enable_conserve_ammo_on_trash` turned a ranged pick on melee-only trash into melee, so the bot holds fire. Key: `ammo_conserve_trash:<unit>` |
| `anti-armor ranged family kept ranged target type` | Mauler/Bulwark/Crusher target was kept ranged for an explicit anti-armor secondary family (plasma, bolter/bolt pistol, helbore, stub revolver, heavy stubber, galvanic rifle) despite vanilla `killshot`'s armored-elite ranged penalty (#92 validation path) |
| `anti-armor ranged target skipped` | Mauler/Bulwark/Crusher did not qualify for the anti-armor ranged lift; includes reason, secondary weapon resolution status, distance/min-distance, chosen type, and melee/ranged scores (#92 diagnostic path) |
| `close-range hipfire suppressed ADS` | Supported close-range ranged family stayed in hipfire instead of ADS inside the close-range window (#41 narrow) |
| `melee defend suppressed for attack commit` | BetterBots suppressed vanilla's broad melee block gate so the bot can commit attacks into a high-value armored target when only one or two melee attackers are registered and the current target is not actively attacking the bot |
| `melee special prelude queued before` | Melee special was armed before the chosen attack; the `(family=...)` suffix now distinguishes `powersword_1h`, `powersword_2h`, `forcesword_1h`, `forcesword_2h`, `thunderhammer`, `chain`, `combat_axe_special`, `combat_sword_special`, `combat_knife_jab`, `powermaul`, `ogryn_powermaul`, `ogryn_latrine_shovel`, `ogryn_club_uppercut`, `ogryn_club_fist`, `ogryn_pickaxe`, `ogryn_combatblade_uppercut`, and `sister_bless` |
| `queued sister_bless` | A Sister bot queued the Novitiate Blade or Blade and Shield bless before its attack; line includes the bless action, faith before paying, the bless cost and the Act of Faith reserve the payment keeps; key `melee_bless:sister_bless:<bot>` |
| `skipped special_action prelude for` | A force-sword special was left out because its activation cost would carry the bot's peril to the warp stop line (`warp_weapon_peril_threshold`); line includes bot, peril, cost and stop line; key `melee_special_peril_skip:<bot>` |
| `melee direct special paced` | A direct sweep-style weapon special was still on BetterBots' per-bot reuse timer, so the chosen melee attack was left unwrapped instead of spamming another `special_action` |
| `armed shotgun special for` | Supported shotgun special-shell loader rewrote a queued fire input into `special_action`; line includes template, current target breed, bot slot, and the original fire input |
| `queued bless for crossbow_p1_m1` | A Sister bot rewrote a Stakethrower shot at an elite, special, monster or armored target into the faith-paid `special_action` bless; line includes target breed, bot slot, original fire input, faith before paying, cost and reserve; key `ranged_bless:<bot>:crossbow_p1_m1` |
| `spent shotgun special for` | A previously armed supported shotgun later fired; line includes template, current spend-time target breed, bot slot, and fire input so wasted shells can be distinguished from good spends |
| `queued rippergun bayonet for` | Supported rippergun fire was rewritten into the close-range `stab` input; line includes template, current target breed, bot slot, and original fire input |
| `queued ranged bash for` | Supported close-range heavy-stubber/thumper, direct ranged bash, or pistol-whip fire was rewritten into a weapon-special input; line includes template, current target breed, bot slot, and original fire input |
| `suppressed opposite-type switch ` | BT-side debounce suppressed an immediate melee↔ranged reswitch after `wrong_slot_for_target_type` fired (#90) |
| `resolve_decision cache hit ` | Same-frame `Heuristics.resolve_decision(...)` reuse fired for a bot/template; direct runtime proof for the final `#82` BT↔fallback cache path |
| `weakspot aim selected` | Bot entered `BtBotShootAction` with the head/spine weakspot aim table active while the `Weakspot aim` feature was enabled (#91) |
| `normalized shoot scratchpad inputs` | `BtBotShootAction.enter` repaired stale/default fire, aim-fire, aim, or unaim inputs against the live wielded template before vanilla `_may_fire` validates them; for plasma, expect `fire=shoot_charge, aim_fire=shoot_charge` |
| `suppressed stale shoot aim input` / `suppressed stale shoot unaim input` | `BtBotShootAction` tried to carry old ADS inputs onto a live non-aim weapon after a weapon/context change; BetterBots suppressed the stale queue instead of relying on the parser drop guard |
| `plasma _may_fire blocked` | Plasma was selected for `combat/shoot`, but vanilla `_may_fire` refused to queue `shoot_charge`; includes the first block reason per scratchpad (`obstructed`, `aiming`, `range`, `invalid_input`, etc.) |
| `fixed_time unavailable during bootstrap` | `_fixed_time()` is intentionally returning `0` during bootstrap because the extension manager is not ready yet; one-shot breadcrumb, not a failure |
| `shoot scratchpad normalization skipped` | Bot shoot-action enter hook could not see `unit_data_system` or `visual_loadout_system`; #43 diagnostics are incomplete for that unit |
| `shoot scratchpad normalization skipped for` | One-shot warning counterpart to the debug line above; emitted even with debug logs off so operators can still see why `#43` diagnostics were incomplete |
| `bt_bot_shoot_action hook_require resolved nil` | Abnormal delayed-hook install failure for `BtBotShootAction`; shoot-action diagnostics/hooks are suspect until this is explained |
| `ammo utility unavailable; dead-zone ranged fire detection disabled` | `scripts/utilities/ammo` failed to load, so the dead-zone ranged-fire confirmation log for `#51` is unavailable in this session |
| `animation guard fell back to plain anim_event for` | Bot animation attempted `anim_event_with_variable_float` with a missing/invalid animation variable, so BetterBots emitted the plain event instead. This is expected fallback behavior and is debug-only, not a DMF warning. |
| `suppressed failed bot anim_event` | Stingray rejected a bot's `Unit.animation_event` call. BetterBots suppressed the API error to keep the session alive. This is a defect signal: check what slot the bot had wielded. |
| `released grenade weapon lock for interaction during <grenade>` | An interaction began during an active grenade sequence, and the grenade lock yielded before the interaction wielded `slot_unarmed` or `slot_device`. |
| `ammo pickup success` | Actual pickup interaction completed and bot ammo reserve increased; stronger than `ammo pickup permitted` |
| `ammo pickup deferred until a human smart-tags it` | Strict pickup-tag mode is enabled and the current ammo pickup target has no recent human smart-tag |
| `grenade pickup permitted: all eligible humans above reserve` / `grenade pickup permitted: human smart-tag order` | BetterBots reserved a world grenade pickup for the bot either through normal reserve arbitration or an explicit human smart-tag; reserve-arbitrated lines include `lowest_human_grenades=<current>/<max>, threshold=<pct>` when debug logging is enabled; one-shot per bot+pickup reservation episode |
| `grenade pickup bound into ammo slot` / `grenade pickup bound into ammo slot from human smart-tag` | BetterBots attached the reserved world grenade pickup to the ammo-pickup fields so vanilla interaction code can collect it; the smart-tag variant proves an explicit tag survived the later reserve-policy pass |
| `grenade pickup deferred to human reserve` | Bot yielded a nearby world grenade pickup because at least one eligible human grenade user was below reserve; includes `lowest_human_grenades=<current>/<max>, threshold=<pct>` when debug logging is enabled; one-shot per bot+pickup defer episode |
| `grenade pickup deferred until a human smart-tags it` | Strict pickup-tag mode is enabled and the nearby grenade refill has no recent human smart-tag |
| `grenade pickup skipped: ability does not use grenade pickups` | Equipped blitz replenishes via cooldown/passive logic instead of world grenade pickups; one-shot per bot+equipped ability state |
| `grenade pickup skipped: cooldown-based blitz` | Blitz has no grenade charges at all, so world grenade pickup logic does not apply; one-shot per bot+equipped ability state |
| `grenade pickup skipped: no ability extension` | Grenade refill logic could not resolve the bot's `ability_system`; grenade reserve policy did not run |
| `ammo policy skipped: no pickup_component` | `_update_ammo` ran on a bot without a pickup component; ammo/grenade pickup policy did not run for that tick |
| `grenade pickup success` | Actual pickup interaction completed and bot grenade charges increased |
| `grenade blocked during <stage> by <ability> <reason>` | Grenade fallback hit the shared BetterBots slot-lock fast retry instead of idling into a wield timeout |
| `grenade deferred during active weapon charge` | Grenade fallback saw a non-grenade charged weapon action in progress and skipped starting a new grenade/blitz sequence for that tick |
| `grenade blocked: combat ability active` | Grenade fallback deferred a new grenade/blitz because a combat ability is active or was queued in the same input-parser window |
| `fallback ability blocked: grenade sequence active for <grenade>` | The template fallback deferred a new combat ability until the current grenade/blitz sequence releases its weapon slot |
| `BT enter blocked <ability> (grenade sequence active for <grenade>)` | The vanilla BT ability path deferred a combat ability for the same grenade-slot exclusion rule |
| `released weapon lock for forced slot_unarmed during <ability>` | An interaction or disruptive character state forced the bot unarmed; BetterBots released its item/grenade slot lock so the engine animation event runs on the correct state machine |
| `grenade held <grenade> (rule=*_block_recent_use` | Non-explosive reuse pacing suppressed a second fire/smoke-style grenade too soon after the last confirmed spend |
| `fallback item blocked <ability> (slot locked by <ability> <reason>)` | Item fallback hit the same shared slot-lock fast retry path |
| `blackboard utility unavailable; mule pickup destination refresh skipped` / `blackboard utility unavailable; grenade pickup order refresh skipped` | BetterBots could not load the blackboard helper for an explicit pickup order; reservation metadata still ran, but immediate destination refresh became a no-op for that session |
| `battle cry request noted` / `need ammo request noted` / `need health request noted` | Communication-wheel bridge cached a short-lived aggressive override or human-priority resource request |
| `battle cry override applied: <preset> -> aggressive` | Once per battle cry, the first time `Settings.resolve_preset()` returned the aggressive override inside the 5 s window, so the heuristics ran on it. No line when the base preset is already `aggressive` or `testing`. Key: `com_wheel_battle_cry_applied` |
| `smart-tag pickup routed` / `smart-tag pickup ignored` | Explicit item tag was accepted or rejected after BetterBots reused its normal pickup policy gates; `reason=no_eligible_bot` lines can now include per-bot `detail=bot=<slot>:<reason>` suffixes |
| `smart-tag pickup hook skipped` | Smart-tag hook fired but did not become a BetterBots pickup/heal permission or pickup order; includes hook source, reason, template, target unit, pickup type, smart-tag target type, human-resolution result, and alternate tag mode |
| `pickup smart-tag recorded for bot use` | A human tagged a pickup; when strict pickup-tag mode is enabled, proactive bot pickup claims may use that pickup for the next short permission window |
| `blocked mule pickup until a human smart-tags it` | Strict pickup-tag mode is enabled and a proactive book/crate/stim mule pickup target has no recent human smart-tag |
| `health station smart-tag recorded for bot use` | A human tagged a health station; when ping-only health-station use is enabled, bots may use that station for the next short permission window. |
| `reserved tagged health station for bot` | A human medicae smart-tag was converted into a per-bot explicit station reservation; this lets the selected bot keep the specific station after the short global tag window expires. |
| `health station destination refresh requested from human smart-tag` | Ping-only health-station use allowed a tagged or explicitly reserved medicae station and BetterBots requested an immediate vanilla destination refresh; normal health, human-priority, and Martyrdom guards still apply before this can fire. If the bot is already within its engine interaction-distance radius, BetterBots opens the interaction directly instead of refreshing the path again. |
| `health station interaction opened for bot` | BetterBots detected that the assigned bot passed medicae state checks and was within its engine interaction-distance radius, set the vanilla interaction unit, and snapped the stored level-unit destination to the bot position so `can_use_health_station` can enter the interaction node. |
| `health station heal applied: bot=<slot> ...` | `HealthStationInteraction.stop(result == "success")` completed on the server for a bot and BetterBots observed a health/corruption or charge delta. Includes precise current-health, permanent-damage, raw damage, raw permanent-damage, charge, and duration deltas. |
| `health station no-op: bot=<slot> ...` | The bot reached `HealthStationInteraction.stop(result == "success")`, but BetterBots observed no health/corruption or charge delta. This means the BT interaction completed but the station likely preserved its charge because the engine found nothing to heal. |
| `health station permitted: explicit human smart-tag order` | A bot kept using the specific medicae station originally assigned by a human smart-tag, even if the global tag window has expired. |
| `deferred health station to human player` | Healing deferral yielded a medicae station because a human was below reserve; includes `bot_health=<pct>, lowest_human_health=<pct>, threshold=<pct>` when debug logging is enabled. |
| `deferred health station until a human smart-tags it` | Ping-only health-station use is enabled and the current station has no recent human tag, so BetterBots cleared the bot's station demand. |
| `deferred health station: no human within <m>m on the same floor (nearest <m>m away, <±m>m height)` | No human stood within `health_station_team_distance` of the bot's station on the same floor, so BetterBots cleared the station demand and requested a destination refresh. Applies in every healing deferral mode; tagged stations are exempt. Logged when the bot's station state changes. Key: `healing_station_far:<bot>`. |
| `queued pocketable wield` / `queued pocketable input` | Carried pocketable state machine advanced into wield/use. The `(reason=...)` suffix names the trigger: `stim_threat`, `corruption`, `health_request`, `ammo_request`, `team_health`, `team_ammo` |
| `aiming at the floor before placing <pickup>` | A crate bot pitched its view down before `place`. Repeated `pocketable timed out waiting for consume` after it means the placement still found no floor |
| `pocketable use completed` / `pocketable ended without confirmation` / `pocketable timed out waiting for consume|wield` | Pocketable follow-through either finished, ended ambiguously, or stalled |
| `queued pocketable wield wield_4 for syringe_broker_pocketable` / `queued pocketable input use_self for syringe_broker_pocketable` | Hive Scum bot started its Cartel Special (`enable_broker_syringe`). Keys: `broker_syringe:wield:<unit>`, `broker_syringe:use:<unit>` |
| `Cartel Special charge consumed (<before> -> <after>)` | The Cartel Special `pocketable_ability` charge dropped after the wield/use; this is the success signal, since the syringe stays in its slot. Key: `broker_syringe:used:<unit>` |
| `Cartel Special use timed out without a charge drop` | The Cartel Special was wielded/used but its charge never dropped within 3 s. Keys: `broker_syringe:timeout:<unit>` (use stage), `broker_syringe:wield_timeout:<unit>` (wield stage, logged as `pocketable wield timed out for syringe_broker_pocketable`) |
| `holding Cartel Special: Stimm Supply will spend the charge for its Stimm Lab buffs` | High threat would use the Cartel Special, but the bot's Stimm Supply is ready, or recharges before the syringe would, and spends the same charge on deploy. Key: `broker_syringe:hold_for_field:<unit>` |
| `Cartel Special carried=<true\|false> (pocketable_ability=<bool>, slot_pocketable_small=<pickup or slot item>)` | One-shot per Hive Scum bot, the first time the pocketable path runs: proves whether the bot holds the Cartel Special. `carried=false` means no Stimm Lab talent was selected, so the conditional `broker_syringe` base talent was not granted (`broker_archetype.lua:72-90`). Key: `broker_syringe:carried:<unit>` |
| `Stimm Field teardown guarded: skipped linger removal on a destroyed buff extension` | Warning-level. The vanilla Stimm Field linger cleanup reached a buff extension that teardown had already deleted; `airlock_guard.lua` dropped the entry instead of crashing (known-issues #4). Key: `stimm_field_guard:make_linger` |
| `sprint START/STOP` | Bot sprint state change — only logged for catch_up, ally_rescue, daemonhost_nearby (#36) |
| `sprint held for active ability sequence` | A wanted sprint waited for a grenade or item sequence; a sprint start stops the throw or unwields the item |
| `hazard_prop triggered` | A fused hazard prop entered vanilla's triggered state; line compares the vanilla AoE threat origin (`POSITION_LOOKUP`) against the broadphase and `c_explosion` positions, plus radius/timer (#107) |
| `hazard_prop buffered threat` | BetterBots emitted an extra buffered AoE threat from the barrel `c_explosion` node when available (#107) |
| `aoe_threat accepted` / `aoe_threat skipped` / `aoe_threat missed` | Vanilla `BotGroup.aoe_threat_created` result per bot. `accepted` means an escape direction was stored, `skipped` means an existing later threat won, and `missed` means vanilla did not store a usable escape direction (#107) |
| `aoe_threat consumed` | `BotUnitInput._update_movement` actually consumed a stored AoE threat and wrote the movement vector; use this to separate threat creation from movement execution (#107) |
| `movement safety blocked` | BetterBots cancelled a pending dodge whose projected endpoint failed nav continuity or dropped too far, used mainly for ledge safety (#107). Logged once per bot/reason per load. Ordinary movement fails open because stairs/downhill pathing can look like a ledge in the coarse endpoint probe. |
| `movement safety steered away from daemonhost` | A bot inside the tighter daemonhost movement radius had movement biased away from a non-aggroed daemonhost (#107/#17). Logged once per bot/strength bucket per load and includes `bucket=<soft|medium|firm>` plus `strength=<N>`. The configurable keepout radius still controls risky action suppression. |
| `daemonhost scan source` / `daemonhost scan candidate` | Trace-only scanner diagnostics for passive/awake daemonhost detection. Source lines show the first observed list size per source; candidate lines show breed, liveness, aggro state, stage, position availability, accepted flag, and rejection reason. |
| `target near daemonhost scan` | Debug-only diagnostic emitted once per bot+target+daemonhost+range bucket when the bot has a current target and BetterBots can see a non-aggroed daemonhost; use it to prove the detector saw the daemonhost even if no suppression fired yet (#17/#107) |
| `skipped ping for <target> (reason: recent_companion_tag)` | Generic pinging backed off because an Arbites bot had just issued a mastiff smart-tag on the same target; use this when checking remaining tag-spam reports |
| `companion tag skipped for archetype cryptic` | A Skitarii bot with a live servo-skull reached the companion tag; the Arbites `enemy_companion_target` order is gated to `adamant`, so it was skipped and the bot pings normally instead. Key: `companion_tag:wrong_archetype:<unit>` (#113) |
| `grenade held cryptic_servo_skull_order (… rule=cryptic_servo_skull_order_dedicated_path …)` / `grenade held cryptic_servo_skull_order_base_inactive (… rule=cryptic_servo_skull_order_inactive_passive …)` | Skitarii blitz variants the grenade fallback holds on purpose: the targeted full order is driven by `servo_skull_order.lua` instead; the passive order has 0 charges. Expected; they should never show as `unsupported grenade template`. Key: `grenade_decision_block:<grenade>:<unit>` (#113) |
| `servo-skull order aiming inject_ally at <ally> (ally_disabled dist=…)` / `… aiming flamer at <enemy> (horde\|elite_special\|monster dist=…)` | Target choice for the targeted order: the press went out on `grenade_ability_action`. Key: `servo_skull_order:press:<inject_ally\|flamer>:<unit>`. The seeding hook logs `smart_targeting:servo_skull_seed:<unit>:<ally>` once per ally (#113) |
| `servo-skull order released … (engine target_unit_1)` / `… (engine landing_error=…)` | The engine's target finder confirmed the ally, or its ground position landed within 2.5 m of the enemy, so `aim_released` went out. Key: `servo_skull_order:release:<mode>:<unit>` (#113) |
| `servo-skull order spent a charge on <mode> …` / `servo-skull order released but no charge was spent` | Charge confirmation through `charge_tracker`; `no_charge` means the engine refused the order at release (ally picked up, skull busy). Keys: `servo_skull_order:charge:<mode>:<unit>`, `servo_skull_order:no_charge:<mode>:<unit>` (#113) |
| `servo-skull order cancelled … (aim_timeout\|target_invalid\|out_of_reach\|…)` / `servo-skull order held (<reason>)` | The order gave up: the engine never confirmed the target within 1 s, or the target stopped qualifying. `block_cancel` goes out at once only when `action_aim` has run past its 0.1 s `minimum_hold_time`; otherwise the orphan sweep sends it. Hold reasons: `no_disabled_ally`, `inject_skull_unavailable`, `flamer_skull_unavailable`, `flamer_reserve_for_inject`, `no_enemy_target`, `low_value`, `dormant_daemonhost`, `too_close`, `out_of_reach`, `no_los`. Keys: `servo_skull_order:cancel:<reason>:<unit>`, `servo_skull_order:hold:<reason>:<unit>`, `servo_skull_order:disabled:<unit>` (#113) |
| `servo-skull order cancelling an action_aim it does not own (after <reason>\|wait_charge\|reset)` | An `action_aim` was running that no live order owned: a press still queued when the order cancelled, a cancel the engine dropped inside `minimum_hold_time`, or a release the engine dropped. `block_cancel` is resent once per fixed frame until the aim ends. A run of these that never stops means the cancel isn't reaching the engine; before this fix the bot aimed with a ground decal for the rest of the mission. Key: `servo_skull_order:orphan_cancel:<unit>` (#113) |
| `patched effect template companion_servo_skull_aim_on_ground_effect is_local_unit=false for bot` | The skull order's ground decal started for a bot and was marked non-local, so the host no longer sees the bot's aim decal (vanilla gates it on `not player.remote`). Key: `vfx_suppression:effect_template:<template>:<unit>` (#42/#113) |
| `skipped lag compensation for bot marked non-local` | A bot's meltagun beam (or other engine code that reads the `is_local_unit = false` VFX fix as a remote client) asked for its lag-compensation rewind; BetterBots returned 0 instead of the crash `lag_compensation.lua:10: attempt to call method 'lag_compensation_rewind_ms'`. Logged once per bot. Key: `vfx_fix_lag_comp:<unit>` (#42/#123) |
| `ability blitz complete (charge confirmed) (component=grenade_ability_action, template=cryptic_force_field …)` | One-press Skitarii blitz (`cryptic_force_field`, `cryptic_servo_skull_order_base`) spent its charge; `(timeout)` means the press did not start the action within 3 s. Key: `grenade_ability_complete:<unit>` (#113) |
| `fallback held cryptic_precision_stance (already active; re-press would end it)` | The Precision Stance is running; pressing it again would toggle it off, so the template path skips it. Key: `stance_active:<template>:<unit>` (#113) |
| `precision stance active, kept ranged target type over melee` / `precision stance yields to melee under immediate pressure` | Target-type retention while the stance runs: the stance ends on any slot but `slot_secondary`, so BetterBots holds the ranged target type unless an enemy is inside the immediate-pressure distance. Keys: `stance_keep_ranged:<unit>`, `stance_melee_pressure:<unit>` (#113) |
| `fallback item queued cryptic_chordclaw input=instant_ability_use` / `… input=lunge_aim_end` | The Chordclaw takes the item path (`chordclaw_instant`, then `chordclaw_charge` after a confirm timeout). The charge event on `cryptic_chordclaw` confirms the strike; the claw unwields itself afterwards (#113) |
| `fallback item queued dauntless_banner input=place_aim_end` / `… dauntless_buff_drone input=place_aim_end` / `… dauntless_prayer input=channel` | Sister abilities in the combat slot (#123). Banner and drone queue `place_aim_end` 1.3 s / 0.5 s after the wield, once the aim dummy runs; the prayer's wield chains its own cast. `charge consumed for dauntless_<ability>` confirms the faith spend. In the blitz slot the same abilities go through the grenade fallback. Rules: `dauntless_banner_{horde,team_toughness,monster}`, `dauntless_buff_drone_{horde,protect_interactor,peel}`, `dauntless_prayer_{self_emergency,low_health,protect_interactor,team_emergency,monster}` |
| `bot placed unit without camera projection (placed=<bool>)` | A Sister bot's banner or drone ran `ActionPlacePredictedUnit._place_unit` on the remote-player path (crash guard, #123). `placed=false` repeats each fixed frame until the unit finds static ground or the 5 s action ends. Key: `place_predicted_unit:<unit>` |
| `ranged suppressed (daemonhost nearby)` | Close-range daemonhost safety gate fired; bot was inside the tight daemonhost combat radius and refused ranged fire (`#17`). Mixed-target melee is still allowed; direct dormant daemonhost targets still log `melee suppressed (target is dormant daemonhost...)`. |
| `melee suppressed (target is dormant daemonhost, target=<breed> stage=<N> aggro_state=<state> dormant=<bool>)` / `ranged suppressed (...)` | Non-aggroed daemonhost target suppression fired outside the proximity gate; stage-aware when daemonhost `stage` is available, otherwise falls back to `aggro_state` (`#17`) |
| `ranged suppressed (target near dormant daemonhost)` | Bot refused ranged fire at a non-daemonhost target whose position was inside the dormant daemonhost keepout zone (`#17/#107`) |
| `fallback blocked <charge_template> (charge_nav=daemonhost_target_near)` | Charge/dash nav validation refused a launch endpoint inside the dormant daemonhost keepout zone (`#17/#107`) |
| `blocked foreign weapon action <input> while keeping daemonhost_avoidance target=<breed> stage=<N> aggro_state=<state> dormant=true` | Central `weapon_action` queue guard suppressed direct ranged/melee/grenade inputs against a non-aggroed daemonhost target (`#17`) |
| `ability allowed against daemonhost: <ability> (rule=<rule>, target=<breed> stage=<N> aggro_state=<state> dormant=<bool>)` | Ability activation was allowed against a daemonhost; use this with first-action timestamps to distinguish legitimate aggroed fights from dormant misclassification (`#17`) |
| `skipped ping for chaos_daemonhost (reason: dormant_daemonhost)` / `skipped companion tag for chaos_daemonhost (reason: dormant_daemonhost)` / `skipped player-tag boost for chaos_daemonhost (reason: dormant_daemonhost)` | Stage-aware daemonhost avoidance suppressed pinging, mastiff smart-tagging, or human-tag score boosts on a non-aggroed daemonhost (#17) |
| `boosting score for own Execution Order mark <breed> +2` | An Arbites bot with the `adamant_execution_order` keystone scored an enemy it marked itself +2 in target selection (`target_selection.lua`, opportunity-weight hook), so it prefers its own marks. Gated on `enable_smart_targeting`. Key: `target_sel_exec_order:<enemy>:<bot>` |
| `shield (` / `escort (` | Ally detected in objective interaction — the full line is `<profile> (<interaction_type>) dist=<N>`. Key: `interaction_scan:<unit>`, 5s throttle (#37) |
| `revive candidate observed: <ability> (template=<template>, need_type=<type>)` | Bot selected a rescue destination while carrying a defensive revive ability, before `BtBotInteractAction.enter`. Use this to tell selector/path misses from interact-hook misses. Key: `revive_candidate:<ability>:<unit>` (#7) |
| `rescue interaction opened: target=<unit> need_type=<type> interaction=<type>` | BetterBots detected that the assigned rescuer can already interact within the engine interaction-distance radius, set the vanilla interaction unit, and snapped the ally-aid destination to the bot position so the direct rescue condition can enter the interaction node. |
| `rescue interaction succeeded: target=<unit> need_type=<type> interaction=<type>` | Direct rescue interaction completed successfully for `revive`, `remove_net`, `pull_up`, or `rescue`. This is stronger than `rescue interaction opened`. Key: `rescue_interaction_success:<bot>:<target>:<interaction>` (#108) |
| `rescue disabled state cleared: target=<unit> need_type=<type>` | A disabler rescue assignment (`pounced`, `mutant_charged`, `grabbed`, `consumed`, `warp_grabbed`) ended because the tracked ally no longer reports a disabled state. Key: `rescue_disabled_clear:<bot>:<target>` (#108) |
| `revive ability queued: <ability> (interaction=<type>, enemies=<N>)` | Bot fired a defensive ability before starting a rescue interaction. Key: `revive_ability:<ability>:<unit>` (#7) |
| `revive ability skipped (` | Rescue-interaction diagnostics. The throttle key encodes the reason, but the emitted line is always a human-readable `[Bot <slot>] revive ability skipped (...)`. |
| `cleared stale mule pickup ref` | Deleted mule/grimoire pickup ref was sanitized without crashing; source path in message shows which cache/blackboard field was cleaned |
| `material pickup assigned <pickup> to <bot> (dist=<m>)` | `material_pickup.lua` put a plasteel/diamantine pickup into the bot's mule slot, from the periodic scan or a human smart-tag. Key: `material_pickup_assign:<scan\|tag>:<pickup>:<unit>` (#121) |
| `material pickup skipped <pickup> behind the team (<m> m behind the lead human)` | The scan left a material the team has walked past on the main path. Key: `material_pickup_behind:<pickup unit>` |
| `material pickup cleared <pickup> (reason=<reason>)` | A material assignment the module still owned was dropped. Reasons: `despawned` (pickup gone, usually collected by someone else), `combat`, `timeout` (not collected within 20 s; that pickup is skipped for 30 s), `disabled` (setting off or not a local Solo Play host), `retagged` (a smart-tag moved the bot to another material). Key: `material_pickup_clear:<reason>:<unit>` (#121) |
| `capture zone <objective> counts <n> players (<b> bots, needed <m>)` | `bot_teammates.lua` counted bots in a capture or hold-the-area zone. Logged when at least one bot is inside and the count for that zone changed; `<n>` is the count the timer speed uses (capped at 4). Key: `bot_capture_zone:<objective>:<n>` |
| `mortis boons: <bot> chose family <family>` / `mortis boons: <bot> got <buff>` | Mortis Trials only. A bot's family choice resolved at random (`chose family`), or a boon reached the bot's unit (`got`) (family buffs, legendary picks, spawn catch-up, mutator buffs). Once per bot and buff per run. Keys: `bot_mortis_boons:family:<bot>`, `bot_mortis_boons:buff:<bot>:<buff>` |
| `material pickup collected <material>_<size> by <bot>` | `PickupSystem.register_material_collected` ran for a bot interactor; the success signal for #121. Only pays out with an offline reward backend such as FullSolo. Key: `material_pickup_collected:<material>:<bot>:<pickup>` |
| `smart-tag pickup routed <pickup> to bot <slot> (family=material)` / `smart-tag pickup ignored for <pickup> (reason=<reason>)` | A human tagged a material with `enable_material_pickup` on. Material-specific reasons: `material_pickup_disabled`, `not_material`, `no_bot_data`, `pickup_assigned`, `busy_state`, `no_pickup_component`, `has_mule_pickup`, `ammo_pickup`, `health_pickup`, `pickup_order`, `ally_needs_aid`, `in_combat`, `no_position`, `too_far_from_follow_position`, `material_reservation_unavailable`, `material_reservation_failed`; per-bot reasons also appear in `detail=bot=<slot>:<reason>` (#121) |
| `skill adaptation <match\|compensate>: score <s> (prior <p>, perf <+x>: dmg/min <n>, downs <n>, kill share <k>) -> reaction x<factor>` | Info level. Skill adaptation moved the reaction factor by more than 0.05 and re-patched `BotSettings`, or resolved the level prior late because the player profile was not ready at `GameplayStateRun` entry. No line at mission start when the prior resolves immediately. Key: `skill_adaptation:<mode>`, 10 s throttle (#122) |
| `skill tracking start: <mission> (<label>) challenge <c> resistance <r> circumstance <c>, <archetype> level <N>, mode <mode>, prior <p>` | Info level, once per real mission when tracking runs (`enable_skill_tracking` on or skill mode not `off`). Key: `skill_tracking:start` |
| `skill tracking skipped: not a real mission (game mode <name>)` | Info level. `GameplayStateRun` entered a hub, prologue, shooting range or training grounds game mode, so nothing is tracked or recorded. Key: `skill_tracking:skip:<game_mode>` |
| `skill tracking skipped: mission not hosted locally` | Info level. A Fatshark server runs the mission (public or matched play); this client sees none of its kill, damage or result stats, so neither the player nor the bots get a record. Key: `skill_tracking:skip:not_host` |
| `skill tracking record: <mission> <challenge> <result>, <N>s, mode <m>, score <s>-><e> (mean, min, max), kills <n> (elite, special, monster) of <team>, downs, deaths, revives, dmg taken, dmg dealt` | Info level, at `GameplayStateRun` exit. The mission ran at least 30 s of tracked time and produced a history record. `result` is `won`/`lost` from `_gamemode_complete`, else `unknown`. Key: `skill_tracking:record` |
| `skill tracking combat: shots <n> (hit <r>, weakspot <r>, kills <n>), swings <n> (hit <r>, weakspot <r>, heavy <n>, enemies hit <n>), dodges <n> (melee <n>, ranged <n>), blocks <n>, toughness breaks <n>, dmg taken melee <n> ranged <n> other <n>, special clear <s> s (n <n>)` | Info level, right after `skill tracking record`. The player's combat counts for that record. The rates print `-` below 10 shots, hits or swings, and the special clear median prints `-` below 3 timed specials. Key: `skill_tracking:record_combat` |
| `skill tracking damage taken: first <attack_type> hit (<attacker breed or none>, <damage>)` | Info level, once per attack type per mission, when the player first takes health damage of that type. Shows which types feed `dmg taken melee/ranged/other`: anything but `melee` and `ranged` lands in other, including `nil` for damage over time such as a grenadier's fire (2026-12-05: `first nil hit (renegade_grenadier, 19)`). Key: `skill_tracking:damage_type:<attack_type>` |
| `bot performance tracking on: preset <p>, <n> changed settings, autopilot <bool>` / `bot performance tracking bot<slot>: <template or source> (<archetype> level <L>, <n> talents, combat <a>, blitz <a>, weapons <p> / <s>)` | Info level. `enable_bot_performance_tracking` is on: once per real mission, then once per bot when its combat ability is equipped (a few frames after the unit spawns; `combat nil` would mean the abilities were read too early). `source` is `betterbots`, `character` (Tertium player character) or `other`. Keys: `bot_performance:start`, `bot_performance:bot:<unit label>` (#125) |
| `bot performance record bot<slot> ...: kills ..., combat <a> spent <n> of <n> queued (ready <s> s), blitz ...` / `bot performance rules bot<slot> (spent/queued): combat <rule> <n>/<n>, ...; blitz ...` | Info level, per bot at `GameplayStateRun` exit. Spent far below queued means the input queued but the ability never fired; a high `ready` with few queues means the heuristics held the ability back. `none` counts charges spent before the slot's first queue. A blitz without charges (Smite, Chain Lightning) shows `ready n/a`; its `spent` counts casts the grenade fallback confirmed. Keys: `bot_performance:record:<slot>`, `bot_performance:record:<slot>:rules` |
| `skill history saved (<n> records) to <path>` / `skill history loaded (<n> records) from <path>` | Info / debug level. The history JSON was written after a recorded mission, or read on first use. Keys: `skill_history:saved`, `skill_history:loaded` |
| `skill history moved unreadable <path> to <path>.bak` | Info level. The history file failed to decode on load (a `mod:warning` said so then); the next save moved it aside and started a new file. Key: `skill_history:backup` |
| `skill report written (<n> records) to <path>` / `skill report sent to the system browser: <path>` | Info level. The HTML report was refreshed after a save, or `/bb_skill_report` ran `start "" "<path>"`, which exited 0. Keys: `skill_report:write`, `skill_report:open`. `skill report not written (no report path or io)` (warning, `skill_report:unavailable`) means `Mods.lua` io or the path was missing. A nonzero exit is a `mod:warning`: `BetterBots: skill report could not be opened (start returned <status>); open <path> in a browser`. **`Application.open_url_in_browser` ignores `file://` URLs**: under Proton it made no portal call while an https URL opened (2026-12-05), so the report goes through the shell's `.html` handler instead (winebrowser and `xdg-open` under Proton) |
| `skill dashboard opened (<n> records, live=<bool>)` / `skill dashboard closed` | Info level. `/bb_skill` or the keybind toggled the view; `live=true` means a tracked mission is running. Keys: `skill_dashboard:open`, `skill_dashboard:close` |
| `skill dashboard unavailable (<reason>)` | Info level, once per reason per load. `ui_manager_missing`, `view_not_registered` (DMF `register_view` did not take) or `open_rejected` (`Managers.ui:open_view` refused). Key: `skill_dashboard:unavailable:<reason>` |
| `random slots skip DLC classes at bot level <N\|max> (outfit tier <tier>)` | Info level, once per mission. The bots' outfit tier is below endgame, so random slots draw no Arbites, Hive Scum, Skitarius or Sister template. Key: `bot_profiles:random_dlc_gate` |
| `bots match the player but the local player has no profile yet; resolving bots unadapted` | Info level, once per mission. Bot level or Bot gear is on match but `Managers.player:local_player(1)` had no usable profile when the first bot resolved. Key: `bot_profiles:adapt_no_player` (#122) |
| `adapted <class> to bot level <N (player)\|N (fixed)\|max>: talents kept <k>/<total> (points <budget>), weapon power <primary>/<secondary>, traits/perks kept <k>/<total>, outfit tier <tier>` | Info level, once per resolved class per mission, unless the bot keeps its full build, gear and curated outfit. Talents appear for Bot level `match` or `fixed`, power and traits/perks for Bot gear `match`, `low` or `medium`. Outfit tiers: `starter`, `mid`, `endgame`. Key: `bot_profiles:adapted:<class>` (#122, #126) |
| `<slot> quality=<setting> power=<N> stat_value=<v> baseItemLevel=<N> stats=<N> (...) traits=<N> perks=<N>` | Debug line for each resolved bot weapon. `quality` is the Bot gear setting. With `match`, `power` is the player's same-slot value (the difficulty's when that slot is empty); `traits`/`perks` are the counts after the caps. Key: `bot_profiles:weapon:<class>:<slot>` |

**Preferred: use `bb-log`** (project root):
```bash
bb-log summary        # one-shot overview: counts + top rules + top holds
bb-log activations    # raw fallback queued + charge consumed lines
bb-log rules          # activation counts by rule + consume counts by ability
bb-log holds          # non-idle hold rules (nearby > 0)
bb-log errors         # Script Error / Lua Stack / Crash lines
bb-log tail           # real-time monitoring (grep BetterBots + errors)
bb-log list           # show 10 most recent log files with indices
bb-log raw <pattern>  # arbitrary rg pattern against log
bb-log <cmd> 1        # use second-latest log (0=latest, default)
bb-log events summary # JSONL: event counts + approval rate + per-bot consumes
bb-log events rules   # JSONL: true/false decision counts by ability+rule
bb-log events trace N # JSONL: timeline for bot slot N
bb-log events holds   # JSONL: false decision distribution
bb-log events items   # JSONL: item stage transitions + blocks
bb-log events scenarios  # JSONL: /bb_scenario start/spawn/result rows
bb-log events raw 'jq-filter'  # JSONL: raw jq passthrough
bb-log warnings       # BetterBots warning breakdown (rehook, install failures)
bb-log perf           # per-bot performance tables from the skill history (scripts/bot_perf_report.py)
```

`bb-log perf [options]` runs `scripts/bot_perf_report.py` over the `bot_performance` tables in `betterbots_skill_history.json` (`--file PATH`, else `$BB_SKILL_HISTORY`, else the Proton `AppData` path, else `binaries/dump/`). Records without a `bot_performance` table are skipped. Filters, each repeatable: `--version X` (`unknown` selects records from before the version stamps), `--game-version X`, `--preset P`, `--template T` (template or source); plus `--autopilot on|off|any` (default `any`) and `--last N`. `--table template|class|rule|combat` (repeatable, default all four) picks the `Per template`, `Per class`, `Per rule` and `Combat` tables; the combat table puts the player's row next to each bot template and reads only records with the v4 combat counters. Columns: missions, kills, damage, activations, spent, kills and damage in the 10 s windows after each spent charge (total and per charge), ready seconds, blocks and blocked seconds; rule rows merge a rule's activations with its blocks. An unreadable file exits 1 with `bot_perf_report: cannot read <path>: ...`.

For recurring "check for regressions" requests and major-release log reviews,
use `docs/dev/core-regression-checks.md` as the checklist.

**Manual grep recipes** (if bb-log unavailable):
```bash
LOG_DIR="$HOME/.local/share/Steam/steamapps/compatdata/1361210/pfx/drive_c/users/steamuser/AppData/Roaming/Fatshark/Darktide/console_logs"
LATEST=$(ls -1t "$LOG_DIR"/console-*.log | head -n 1)

# Activations only
rg "fallback queued|charge consumed" "$LATEST"

# Active holds (combat, not idle)
rg "fallback held" "$LATEST" | grep -v "nearby=0)"

# Errors only
rg "Script Error|Lua Stack" "$LATEST"
```

**Common mistakes:**
- Do **not** grep `_debug_log` throttle keys like `target_type_flip:<unit>` or `human_likeness_patch`. `_debug_log` prints only the human-readable message, not the key.
- Do **not** grep for `"decision:"` or `"-> true"`: neither pattern exists in the log. For activation evidence, use `"fallback queued"` / `"charge consumed"`.

## Current BetterBots debug pattern

```lua
-- Throttled logging gated by mod setting
_debug_log(key, fixed_t, message, min_interval_s, level)
```

- Gated by `enable_debug_logs` mod setting (dropdown: Off / Info / Debug / Trace)
- Omitted `level` defaults to `debug`
- Throttled to 2s per unique key (avoids spam)
- Outputs to chat via `mod:echo("BetterBots DEBUG: " .. message)`

### Runtime commands in BetterBots

These are implemented and intended for targeted diagnostics, not constant spam.

1. `/bb_state`
   - Shows each bot's current ability, cooldown, and fallback state on one line.
   - Includes current template, charges, cooldown, active flag, wielded slot, fallback stage, retry timer, and last charge age.
   - Use this first when something looks off.
2. `/bb_decide`
   - Shows whether each alive bot would use its ability right now, without actually triggering it.
   - Includes the current decision (`true/false`) and rule for each bot.
   - Context snapshots include `target_ally_need_type`, which separates direct interaction rescues (`knocked_down`, `ledge`, `netted`, `hogtied`) and disabler-target rescues (`pounced`, `mutant_charged`, `grabbed`, `consumed`, `warp_grabbed`) from soft heal/attention states. Rescue movement and support rules should not spend cooldowns on soft aid alone.
   - Best for threshold tuning or "why didn't it cast?" questions.
   - Do **not** run after every successful cast; run around suspected misses or surprising behavior.
3. `/bb_brain`
   - Writes a deeper bot snapshot to the log via `mod:dump()` (context + selected perception + fallback state).
   - Use only when `/bb_state` + logs are insufficient.
4. `/bb_perf`
   - Shows and resets the current runtime timing window when `Performance timings` is on.
   - Reports total `µs/bot/frame` over every BetterBots hook handler, engine field wrapper and `mod.update` (each boundary's own time without the hooked or wrapped engine function; engine functions BetterBots calls on its own count), one row per boundary (`<file>:<Owner>.<method>`), then the breakdown rows marked `inside`.
   - `GameplayStateRun` exit also auto-emits the same report to the console log with `bb-perf:auto:` prefixes, but only when the recording window contains at least one sampled bot frame. Hub-only `GameplayStateRun` transitions are intentionally suppressed so starting a mission does not produce meaningless `0 bot frames` dumps.
   - Every `Perf.begin` / `Perf.finish` row is breakdown-only: it shows where a boundary's time goes, never adds to the total, and includes any engine calls inside it. `ability_queue` has `ability_queue`, `item_fallback`, `template_setup`, `input_validation`, `decision` and `queue`; `grenade_fallback` has `grenade_fallback`, `stage_machine`, `profile_resolution`, `launch`, `build_context` (the `heuristics.build_context` call) and `heuristic` (the `evaluate_grenade_heuristic` call); `target_type_hysteresis.post_process` covers the post-vanilla melee/ranged stabilization pass.
   - Do not compare arbitrary mid-mission `/bb_perf` dumps across branches. The command resets the window. For release/perf decisions, compare only mission-end `bb-perf:auto:` totals captured from real missions under the same protocol.
5. `/bb_reset`
   - Resets all BetterBots settings to their defaults and saves them when the DMF save hook is available.
   - Each `mod:set` is `pcall`-wrapped, so a failure on one setting does not abort the loop. On any failure the echo reads `"BetterBots: reset partially failed: <id (err), ...>"`; clean success echoes `"BetterBots: all settings reset to defaults"`.
   - Reopen the mod settings menu if the UI does not immediately redraw after the reset.
6. `/bb_scenarios`, `/bb_scenario <name> [distance] [count]`, and `/bb_scenario_clear`
   - Lists and runs scripted validation spawns for live Solo Play testing.
   - Built-in scenarios: `poxburster_push`, `crusher_pack`, `mauler_weakspot`, `mixed_horde_pressure`, `daemonhost_passive_near`, `daemonhost_aggroed_control`, `ogryn_ammo_crate`, `need_ammo`, `cheer`, plus the v2.0 rescue, support and ranged scenarios below. Distance is clamped to 2-80 m and count to 1-12 (or the scenario's `max_repeat`).
   - Optional `distance` overrides the forward spawn distance in meters; optional `count` repeats each scenario spawn and spreads copies sideways. `mixed_horde_pressure` caps repeat count at 2 because its base composition is already 20 spawned units.
   - `poxburster_push` spawns near the first live bot and targets that bot when possible; if no live bot can be resolved, it falls back to the local player.
   - `mixed_horde_pressure` spawns trash, melee, Maulers, a gunner, and a grenadier to exercise ability triggers, grenade/blitz targeting, melee specials, target-type hysteresis, and perf under realistic clutter.
   - `daemonhost_passive_near` spawns `chaos_daemonhost` with `optional_aggro_state = "passive"` and no forced target; use it for `#17` dormant-classifier validation. Useful detection/suppression markers are `daemonhost scan source`, `daemonhost scan candidate`, `target near daemonhost scan`, `movement safety steered away from daemonhost`, `skipped ping for chaos_daemonhost (reason: dormant_daemonhost)`, `melee/ranged suppressed (... daemonhost ... dormant=true)`, `ranged suppressed (target near dormant daemonhost)`, `fallback blocked <charge_template> (charge_nav=daemonhost_target_near)`, `blocked foreign weapon action ... daemonhost_avoidance ... dormant=true`, and `daemonhost_nearby_target`; `ability allowed against daemonhost ... dormant=false` before real aggro is the failure marker.
   - `daemonhost_aggroed_control` spawns an aggroed daemonhost targeting the player; use it as the control case proving BetterBots still allows legitimate daemonhost combat once aggro is real.
   - `ogryn_ammo_crate` spawns an ammo crate pickup 2 m ahead of the first live Ogryn bot and orders that bot to take it (`BotOrder.pickup`, the smart-tag order path); `need_ammo` sends the local player's Need Ammo com-wheel request. Run `need_ammo` once the bot holds the crate: within the 10 s request window it places it (`queued pocketable input place for ammo_cache_pocketable (reason=ammo_request)`). An autopilot player never carries a crate, so without these the bots leave crates alone and the crate floor aim (#88) never runs.
   - `cheer` sends the local player's For the Emperor com-wheel cheer; the bots play the aggressive preset for 5 s (`battle cry override applied: balanced -> aggressive`, #56).
   - v2.0 scenarios, with the lines each one expects and the setting it needs (default settings unless named):

     | Scenario | What it does | Expect | Needs |
     |---|---|---|---|
     | `hogtie_ally` | Writes `hogtied_state_input.hogtie` on a bot | `need_type=hogtied`, `rescue interaction started`, `rescue interaction succeeded` | `enable_human_revive_priority` on, `hogtied_rescue_distance` > 0 (#112) |
     | `down_ally` | Knocks a bot down (`PlayerDeath.knock_down`) and spawns 4 `renegade_melee` 14 m ahead | `need_type=knocked_down`, `revive cover:`, `revive ability queued`, `rescue interaction succeeded` | A bot with a force field, drone or Stimm Supply for `revive cover:` (`enable_revive_cover`, #86) |
     | `down_player` | Knocks the local player down | `need_type=knocked_down`, `rescue interaction succeeded` | |
     | `net_ally` | One `renegade_netgunner` 9 m ahead of the first bot | `need_type=netted`, `rescue interaction succeeded` | |
     | `bulwark_pack` | 3 `chaos_ogryn_bulwark` 12-13 m ahead | `anti-armor ranged`, `weakspot aim selected` | An anti-armor secondary (#92) |
     | `distant_grenadier` | One `renegade_grenadier` 27 m ahead | `grenade queued`, `grenade releasing toward` | A bot with a long-range blitz (the #123 holy grenade stall) |
     | `medcrate_deployed` | Wounds a bot to 50 % and deploys a `medical_crate` 3 m ahead of it | `medical crate permitted`, `medical crate reached` | (#97) |
     | `wounded_ally_stim` | Wounds the player to 40 % with 25 % corruption and drops `syringe_corruption_pocketable` 2 m ahead, ordered to the first bot | `for syringe_corruption_pocketable`, `pocketable ally use completed` | `enable_pocketable_support`, `enable_pocketable_ally_use` (#24) |
     | `zone_idle` | Places a Psyker void shell (`deployable_force_field`) 9 m to the player's right, no enemies | `friendly zone detected: dome`, `zone follow entered dome`, `zone follow released dome (reason=zone_ended)` | `--bb-set enable_zone_seeking=true` (off by default, #120) |
     | `ammo_refill_knives` | Empties the grenade charges of the bot holding `zealot_throwing_knives` and drops a `small_clip` 3 m ahead, no order | `grenade pickup bound into ammo slot`, `grenade refill from ammo pickup`, `ammo pickup success: small_clip` | A Zealot bot with throwing knives (#97) |
     | `ranged_mix` | Crusher and Bulwark 22 m, Rager 20 m, Reaper 30 m, plasma gunner 28 m, 2 `renegade_gunner` 32 m, 2 `renegade_rifleman` 34 m | `weakspot override applied`, `burst pause started`, `cryptic_precision_stance`, `combat utility floored for ranged target` | Skitarii with Precision Stance; `--bb-set ranged_engagement_distance=40` for the floor line (#92, #41, #115). Rager and Crusher close in fast; a short corridor clamps the spawns |
     | `close_horde` | 12 poxwalkers in rows of 4 at 3, 4.5 and 6 m | `hipfire instead of ADS` | `--invulnerable` (#41) |
     | `grenade_cluster` | 1 poxwalker 6 m ahead, 6 more at 15-16 m | `grenade tactics commit`, `placement=cluster` | A bot with an area grenade (#80) |
     | `monster_alive` | One `chaos_plague_ogryn` 25 m ahead | `grenade_missile_block_reserve_monster`, `zealot_relic_monster` | A Boom Bringer bot and a relic Zealot (#38, #80) |
     | `crusher_close` | 3 Crushers 6 m ahead (the autopilot form of `/bb_scenario crusher_pack 6`) | `grenade_missile_armored_pack`, `timed dodge (reason=unblockable`, `melee head aim` | A Boom Bringer bot (#80); the Crusher overhead (`chaos_ogryn_executor_cleave`) is unblockable |
     | `fight_then_calm` | 4 `renegade_melee` 10 m ahead; the calm is the scenario interval | `precision stance toggled off after` | Skitarii with Precision Stance, `--interval` of at least 20 s (#38) |
     | `medical_crate_carry` | Drops a `medical_crate_pocketable` 2 m ahead of a bot and orders it picked up | `mule pickup success: medical_crate_pocketable` | A hurt team: the bot places the crate (`team_health`) |
     | `request_health` | Wounds the player to 40 % (bypasses `--invulnerable`), drops a `medical_crate_pocketable` 1 m ahead of the player, orders a bot to fetch it, and sends `com_need_health` | `need health request noted`, `pocketable handed over` | `enable_pocketable_handover` (#97); the bot must reach the crate inside the 10 s request window |

   - `/bb_scenario_clear` despawns units created by the scenario harness via `MinionSpawnManager:despawn_minion`.
   - Scenario start/spawn/result rows go to JSONL with requested and resolved distance/count fields and are summarized by `bb-log events scenarios`. Spawns are clamped to the navmesh between the anchor and the requested point, so a wall ahead shortens the distance; `placement=nav_clamped` marks those rows and the chat line ends with `N stopped at a wall`.
7. `/bb_skill` and `/bb_skill_report`
   - `/bb_skill` opens or closes the in-game skill dashboard (same as the `Skill dashboard keybind` setting, unbound by default): live score curve and metric tiles during a tracked mission, end score over the last 20 missions and the last 5 missions everywhere. Esc closes it. On failure it echoes `BetterBots: skill dashboard is not available right now (<reason>)`.
   - `/bb_skill_report` opens `betterbots_skill_report.html` (next to the history JSON in `%APPDATA%/Fatshark/Darktide/`, else `./dump/`) in the browser. It writes nothing; the report refreshes after each recorded mission. With no report yet it echoes `BetterBots: no skill report yet; finish a tracked mission first (<path>)`.
   - Missions are only recorded while `enable_skill_tracking` is on (default). History warnings (`BetterBots: skill history ...`) go through `mod:warning`; a corrupt history file is moved to `.bak` on the next save.
   - Preview the report outside the game with `lua scripts/render_skill_report.lua [record_count] [out_path]` (default `/tmp/bb-skill-report.html`).
   - `/bb_log` (`log_report.lua`, a copy of darktide-devkit `lua/log_report.lua`; change it there) copies the report players paste into a bug report and opens the log folder with `start`, except under Proton, where Wine's folder window would keep the game running in Steam. The report holds BetterBots' warnings and errors, matched by word, and every `<<Crash>>`, `<<Callstack>>`, `<<Script Error>>` and `<<Lua Stack>>` block, from this session's log and the previous one's, with ids and the Windows user name removed. `watch` also records `mod:warning` and `mod:error` in memory, since the log file lags. `%APPDATA%/Fatshark/Darktide/betterbots_last_log` keeps the two log paths.
8. `/bb_profiles` and `/bb_profiles reload` (#84, `user_profiles.lua`)
   - `/bb_profiles` echoes the profile file path (or `no profile file; create it to add custom bots`, or the file error), one `loaded <name> (<key>, <archetype>, looks from <base>)` line per valid profile with any `spawn error:` sub-lines, and a `skipped <label>:` block per rejected profile.
   - `/bb_profiles reload` re-reads the file and echoes `custom bot profiles reloaded; restart the game to update the bot slot lists`. The slot dropdowns are built once when `BetterBots_data.lua` loads, so a new profile shows up only after a restart.
   - File: `betterbots_profiles.json` in `%APPDATA%/Fatshark/Darktide/` (else `./dump/`), `{"version":1,"profiles":[...]}`. Field reference: the header comment in `user_profiles.lua`. Each valid profile becomes a `Custom: <name>` entry (value `user_<id>`) at the end of every `bot_slot_N_profile` dropdown; there is no separate setting. Item ids are checked against the item catalog when the bot spawns, so catalog errors appear as `spawn error:` lines, and a slot whose profile is missing or invalid keeps the base-game bot.
   - hadrons-blessing exports a build into this format: `npm run build && npm run betterbots:profile -- data/builds/<file>.json --out "$APPDATA/Fatshark/Darktide/betterbots_profiles.json"`.

### Practical debug workflow

1. Observe behavior in mission.
2. If behavior looks correct, continue without commands.
3. If behavior looks wrong, run `/bb_state`.
4. If decision logic is unclear, run `/bb_decide` once around the event.
5. If still unclear, run `/bb_brain` once and inspect the dump.
6. Correlate with log lines (`fallback held/queued`, `charge consumed`, `invalid action_input`).

### Unattended runs (autopilot)

`scripts/autopilot.sh` plays a mission with nobody at the keyboard on the Linux/Proton host. It wraps the generic runner in darktide-devkit (`../darktide-devkit/tools/autopilot.sh`, which must sit next to BetterBots) and its `autopilot` mod: the runner writes `binaries/devkit_autopilot.txt`, launches Darktide through Steam, waits for the game to exit, then prints the autopilot lines and the cold-boot checks (`rehook active`, `[ERROR]`, `lua error`, `CRASH` lines and `[Log end]`). The wrapper adds the BetterBots options below and prints `bb-log summary 0` for the run's console log at the end. The game skips the title screen, starts the SoloPlay mission from the main menu, and quits itself at the end. Plan keys, the menu driving and the generic log lines are documented in darktide-devkit.

```bash
scripts/autopilot.sh --duration 600 --scenarios crusher_pack,mixed_horde_pressure --interval 90
```

For the load-order sessions of the pre-release test (step 3 below), `--load-order first` and `--load-order last` put BetterBots first or last in `mods/mod_load_order.txt` for that launch; the devkit runner restores the file afterwards. Other runs use the installed order. Either way the wrapper adds the devkit `autopilot` mod for the run when the installed order lacks it. **`[MOD][DMF][ERROR] (developer console) could not get the console system menu` on every launch:** DMF's "Show developer console" is on, and under Proton `GetSystemMenu` returns nil for the console window (`dmf/scripts/mods/dmf/modules/debug/dev_console.lua:66-68`). It is harmless; turn the option off (`show_developer_console = false`) and keep "Developer mode" for hot reload.

- Mission and difficulty come from the current SoloPlay settings. The bot lineup does too unless `--bots a,b,c` names BetterBots profiles (keys of `DEFAULT_PROFILE_TEMPLATES`, e.g. `psyker_dome,adamant_charge,adamant_stance`): the script then writes those slot options, sets every Tertium character to `none`, sets Tertium4Or5's `num_bots` to the number of profiles (at least 3, the slider's minimum), and restores `user_settings.config` after the game exits. Without that, a 4th profile in `--bots` never spawned while `num_bots` stayed at 3 (2026-12-12). The ability-specific profiles exist so one run can cover the Psyker dome and Arbites charge, stance, whistle, and mine paths without hand-built characters.
- `--preset testing` sets the BetterBots behavior preset for one run the same way. The `balanced` thresholds rarely fire some abilities in a few minutes against spawned scenarios (Telekine Dome waits for low toughness or an ally in trouble); the testing preset turns their hold and safe-toughness blocks into casts when an elite, a special, or two enemies are near.
- `--bb-set key=value` (repeatable) sets any other BetterBots option for one run, e.g. `--bb-set adapt_player_skill_mode=match --bb-set enable_event_log=true`. The key must be in `M.DEFAULTS` of `settings.lua`, and the value must fit its default's type: `true`/`false`, a number, or text, which the script writes quoted. Keybind (table) options are refused, and so are `behavior_profile` with `--preset` and `bot_slot_N_profile` with `--bots`. An option missing from `user_settings.config` is added to the BetterBots block; the file is restored after the game exits.
- `--mission NAME` picks the SoloPlay mission for one run: it sets `choose_mission` in the SoloPlay block of `user_settings.config` (added when missing) and restores the file after the game exits. NAME is a mission template name (`^[a-z0-9_]+$`) and must exist in `scripts/settings/mission/templates/*.lua` of the decompiled source (`$DARKTIDE_SOURCE_DIR`, else `../Darktide-Source-Code`), because SoloPlay silently falls back to its first mission on an unknown name. The script's help names `km_station` and `dm_rise` as missions with decoding objectives, which the Skitarii servo-skull hack (#114) needs. In the 1.14.3 templates `minigame_type = "decode_search"` also appears in `lm_cooling`, `fm_cargo` and `hm_cartel`.
- `--mission-end X` is passed to the devkit runner: `quit` (default) quits the game at `--duration`, `complete` wins the mission, and `run_through` walks (teleports) the player along the main path doing the objectives. With `run_through` the player can work a decoder itself, so a hack line (`servo-skull hack started`) is the evidence the skull did it.
- `--dashboard-at S` opens the in-game skill dashboard `S` seconds after mission settle and closes it 15 s later (`S` + 15 must fit in `--duration`). With `--screenshot-dir DIR` as well, `autopilot.lua` writes `betterbots_autopilot_dashboard.txt` (the mission second) next to `user_settings.config` when it opens the dashboard, and a background watcher waits for that file to change after launch, then takes two full-screen captures 5 s apart with `spectacle -b -n -f` (KDE) as `DIR/skill-dashboard-<YYYYmmdd-HHMMSS>.png`; the script lists them after the run. The watcher stops when the game exits or at `--timeout` + 300 s.
- **Console log lines reach the file minutes late.** Darktide buffers `console_logs/console-*.log`: in a quiet mission the `skill dashboard opened` line (09:49:51) reached the file only at the quit four minutes later, so a watcher grepping the log captured the desktop after the game closed (2026-12-05). A script that must react during a run cannot use the console log as its trigger; have the mod write and close a small file instead. Reading the log after the game exits is fine.
- The local player stands at the spawn without using its weapons (the default `mission_end=quit` plan). Bots fight, revive, and rescue around it but never move through the level, so traversal, sprint catch-up, and airlock behavior still need a played run, and so do the player's own combat metrics (shots, swings, dodges, blocks, special clear time). Without `--scenarios` few enemies reach the spawn: a 6-minute run on Archivum Sycorax with none logged no kills and no ability use.
- The player is mortal by default so downs and bot revives get exercised. The human dying fails the mission, which ends the run early; the game quits and the log covers everything up to that point. `--invulnerable` makes the player take no damage for long runs.
- The devkit mod counts the mission from 20 s after the player spawns; `--duration` starts there, and the first scenario runs at once, then one per `--interval`. `--timeout` (default 1200 s) quits from any state; the runner kills the game 300 s after that.
- **The game can hang on quit without `[Log end]`.** After `quitting (mission duration reached)` the process stalled for minutes in teardown with `[D3D12_RESOURCE] Render Target ... was not released` as the last lines (2026-12-04, one of seven runs; again after a played session on 2026-12-05; see [FullSolo #10](https://github.com/hummat/FullSolo/issues/10)). The runner only kills it at `--timeout` + 300 s from launch, so an outer limit (agent tool timeout, `timeout(1)`) at or below that can SIGKILL the scripts first, and their EXIT traps never restore `user_settings.config` or the load order. Give the outer limit at least `--timeout` + 400 s, or kill `Darktide.exe` once the quit line is in the log.
- Log lines (console log): the devkit mod's `autopilot: ...` lines (`plan loaded (...)`, `mission started`, `quitting (<reason>)` and the rest) and BetterBots' `BetterBots autopilot: scenario <name> at <t>s (spawned=<bool>)` and `BetterBots autopilot: skill dashboard opened at <t>s` / `... closed at <t>s`, where `<t>` counts from mission settle. A `skill_dashboard_at_s` plan value that is not a number, or a build without the dashboard module, logs `BetterBots autopilot: ignored skill_dashboard_at_s ...` instead.
- Without the plan file both mods do nothing, so manual launches are unaffected. Run the script with Darktide closed; it refuses to start otherwise.
- **Autopilot tries to copy `user_settings.config` from the log archive.** The wrapper defaults to looking for settings beside the directory in `BB_LOG_DIR`. Set `BB_LOG_DIR` only on individual `bb-log` commands. If you already exported it for an archive, launch with `env -u BB_LOG_DIR scripts/autopilot.sh` or provide the live `BB_SETTINGS_FILE` explicitly.

### Perf benchmark protocol (v1.0.0)

Use this protocol for any claim that BetterBots got faster, slower, or is "good enough":

1. Cold boot Darktide. Do not rely on hot-reload.
2. Run Solo Play with a full 4-bot squad on the build you want to measure.
3. Turn on only `Performance timings`. Leave JSONL event logging off and do not run an active debug session that intentionally increases BetterBots logging/work.
4. Play **three** combat-heavy live missions. Ignore hub transitions and ignore ad hoc mid-mission `/bb_perf` snapshots.
5. For each run, record only the mission-end `bb-perf:auto: <N> µs/bot/frame total` line from the raw console log.
6. Use the **median of three** as the headline number. A single run is a spot check, not a benchmark.

Acceptance bar since v2.1.1:

- Reference runs: `207.9`, `192.2` and `187.0 µs/bot/frame total` (median `192.2`), three missions played on 2026-12-21 in one session with three bots (`console-2026-12-21-19.23.51`). Debug logging was on, so these totals are an upper bound for the quiet protocol above.
- Highest played run: `272.1` on `op_train`, 2026-12-20 (`console-2026-12-20-16.55.42`).
- Acceptable for release: **median <= `210 µs/bot/frame`** and **no single run > `275 µs/bot/frame`**
- Totals from before v2.1.0 (v1.0 band: median 125, cap 140) timed a hand-picked set of hot hooks including the engine work inside them. Do not compare them with current ones.
- The old `<80 µs/bot/frame` target is retired. It was never tied to a stable mission protocol and is not a credible release gate.

**Every `bb-perf` total is a whole number of milliseconds.** LuaJIT's `os.clock` wraps the C runtime's `clock()`, which ticks in 1 ms under Proton (`CLOCKS_PER_SEC` is 1000 on Windows), so each timed call reads 0 or a whole tick. The sums stay unbiased over many calls, but a row with few calls (`weapon_action.wield_slot`, 78 calls, `615.4 µs/call` in the 2026-12-17 perf-skill run) is noise; read per-call figures only for rows with thousands of calls.

If a future branch misses that bar or produces a real user-visible perf complaint, inspect the dominant buckets first: `ability_queue.decision`, `grenade_fallback`, `sprint.update_movement`, and `ammo_policy.update_ammo`.

### Pre-release verification (required before `make release`)

Static checks (`make check`) and hot-reload testing (`Ctrl+Shift+R`) do **not** surface hook-registration issues, load-order crashes, or DMF warnings. A clean test run is not sufficient to ship to Nexus.

When the game runs on AirGPU, follow `docs/dev/remote-validation.md` for packaging,
RDP transfer, Moonlight sequencing, and returning the logs before applying this
checklist.

1. **Cold boot** — fully quit Darktide and relaunch. Do not rely on a hot reload.
2. **Run a mission** — booting to the hub is not enough; at least one mission load exercises the full hook chain.
3. **Test both mod load orders** when the release changes hook registration (`hook_require` or `mod:hook*` sites, `BetterBots.lua`, `bootstrap.lua`) or mutates shared engine tables (`attack_meta_data`, `ability_meta_data`, breed data). Run once with BetterBots first in `mod_load_order.txt` and once with it last. Sibling mods that pre-mutate shared state (Tertium4Or5, SoloPlay) can mask or reveal crashes depending on order. Otherwise one session in the installed order is enough.
4. **Check BetterBots events and warnings**: `./bb-log summary` — verify expected activations, `Error lines: 0`, and `BB warnings: 0`. The summary now includes a DMF warning counter (rehook attempts, hook install failures) and prints a breakdown when non-zero. For more detail: `./bb-log warnings`.
5. Only after the cold-boot sessions are clean, run `make release VERSION=X.Y.Z` and push to Nexus.

The v0.11.0 release shipped a startup CTD (`ranged_meta_data.lua: attempt to index local 'original_fields'`) that passed all static checks and reproduced only with BetterBots loaded before the sibling mod that pre-set `attack_meta_data`. Dev-side load order masked it. Steps 3 and 5 catch this class of bug.

### Grenade regression shortcut

For item-based grenade regressions, check the grenade state-machine phases before blaming aim, gravity, or heuristics:

1. `grenade queued wield for <grenade>` appears:
   - sequence started, but nothing is proven yet.
2. `grenade wield confirmed, waiting for aim` appears:
   - grenade slot swap succeeded; only **after this** is it reasonable to suspect aim/ballistic logic.
3. `grenade queued <aim_input> for <grenade>` / `grenade releasing toward ...` appears:
   - aim/release phase actually ran.
4. `grenade charge consumed for <grenade>` appears:
   - authoritative success for item-based grenades.

If you instead see repeated `grenade queued wield for <grenade>` plus `blocked weapon switch while keeping <grenade> sequence (raw_input=grenade_ability_pressed)`, with no `grenade wield confirmed, waiting for aim`, a BetterBots blocker is killing the grenade's own slot-switch request (`wield` + raw input `grenade_ability_pressed`) during the grenade `wield` stage. `grenade_runtime.should_block_wield_input` must let exactly that raw input through. That is a sequence-allowlist bug, not an aim bug.

### Reading context dumps (deep verification)

When debug logging is enabled, BetterBots emits a **one-shot context dump** the first time each ability template is activated in a session. These are written via `mod:dump()` (table → log) and contain the full decision context at the moment of activation.

**What to look for in a dump:**

| Field | Meaning | Trust level |
|-------|---------|-------------|
| `rule` | Which heuristic branch fired (e.g. `ogryn_gunlugger_high_threat`) | High — directly from code |
| `activation_input` | The action_input queued (e.g. `stance_pressed`) | High |
| `challenge_rating_sum` | Aggregate threat score from perception | High — use for tuning |
| `num_nearby` / `elite_count` / `special_count` | Threat composition | High |
| `target_enemy_distance` | Distance to selected target | High |
| `health_pct` / `toughness_pct` / `peril_pct` | Bot survival state | High |
| `target_enemy` | Breed name of selected target | **Medium** — can disagree with aggregates (see below) |
| `target_enemy_type` | `melee` or `ranged` classification | **Medium** — same caveat |

**Perception field inconsistency:** `target_enemy` and `target_enemy_type` reflect the bot's *selected* target (single unit from the BT targeting system), while `challenge_rating_sum`, `num_nearby`, and type counts reflect the *broadphase proximity scan* (all enemies within range). These two sources can disagree — e.g. a poxwalker may be the selected target while the aggregate CR and type counts reflect a nearby Chaos Ogryn. When tuning heuristics, **trust the aggregate fields over the single-target label**.

**Verification workflow with dumps:**

1. Enable debug logging in mod settings.
2. Play through combat encounters.
3. After the session, grep for `one-shot context dump` to find dump entries.
4. For each dump, find the matching `fallback queued` (activation) and `charge consumed` (confirmation) lines nearby in the log.
5. Check whether the `rule` and context fields match what you'd expect for that combat situation.
6. If they don't match, the heuristic thresholds may need tuning — the dump gives you the exact values to adjust against.

## Automated testing

### What's testable outside the game

The sub-module split (`heuristics.lua` dispatcher, `heuristics_context.lua`, the career-specific `heuristics_*.lua` files, `meta_data.lua`, `event_log.lua`, etc.) created clean test seams. The 27 `_can_activate_*` heuristic functions (17 combat + 10 item, 5 of them Sisters rules that also serve the blitz slot) are **pure functions** — they take a context table and return `(bool, string)` with zero engine dependencies. The `evaluate_heuristic(template_name, context, opts)` public API exposes them for testing without the ugly internal 10-param dispatch signature. The `event_log` module is independently testable (buffer, flush, lifecycle, false-decision compression).

### Test structure

```
tests/
  test_helper.lua           # make_context(), mock factories, engine stubs
  heuristics_helper.lua     # shared setup for the heuristics_<topic>_spec.lua files below
  heuristics_combat_*_spec.lua # rules for 14 combat templates (Veteran to Hive Scum)
  heuristics_items_and_interaction_spec.lua # 4 item templates, interaction protection, unknown templates
  heuristics_grenade_spec.lua, heuristics_blitz_spec.lua, heuristics_grenade_presets_spec.lua # grenade/blitz rules
  heuristics_build_context_spec.lua # build_context
  heuristics_profiles_spec.lua # behavior profiles, preset thresholds, daemonhost guards
  heuristics_sisters_spec.lua # Sisters banner, buff drone, prayer, syringe and whip rules in both slots, faith reserve; holy grenade rule
  heuristics_skitarii_spec.lua # Skitarii Discharge, Precision Stance, Chordclaw rules
  meta_data_spec.lua        # injection, overrides, idempotency
  resolve_decision_spec.lua # centralized nil→fallback paths
  event_log_spec.lua        # buffer, flush, lifecycle, false-decision compression
  sprint_spec.lua           # sprint conditions + daemonhost safety
  target_selection_spec.lua # melee target distance penalty
```

### Running tests

```bash
make tool-info # shows the exact binaries this repo will use
make test      # runs busted on LuaJIT
make check     # auto-formats, then runs lint + lsp + type + test + patch-check + doc-check
make check-ci  # non-mutating CI gate: format-check + lint + lsp + type + test + patch-check + doc-check
make patch-audit # refreshes decompiled source, then runs check-ci
```

`make test` runs busted on LuaJIT, the game's Lua: Arch's `lua51-busted` package
when installed, else `busted` on PATH. It does not depend on shell `PATH` mutation.

Tests are enforced by CI — `make check-ci` depends on `test`, and darktide-devkit's
shared `darktide-check.yml` workflow installs busted for LuaJIT. Engine contracts are also enforced by CI through
`patch-check`, which requires a sibling `../Darktide-Source-Code` checkout.

**Talent rule keyed on a talent no tree has:** `scripts/profile_template_check.lua`
(in `patch-check`) checks the talents modules key behavior on through `_has_talent`
and through any helper that forwards a talent parameter to a lookup
(`talent_forwarders`, e.g. `_talent_rule`). Before v2.0 it only saw `_has_talent`,
so the #38 talent names in the Ogryn, Veteran, Zealot, Arbites and Hive Scum
heuristics went unchecked.

**Engine method removed but every check green:** hook anchors only cover functions
BetterBots wraps, so 1.13.0 removing `PlayerUnitAbilityExtension.remaining_ability_cooldown`
left `/bb_state` (`debug.lua`) calling a nil method with no static signal.
`scripts/engine_api_check.lua`, run inside `patch-check`, now resolves every
receiver bound to `ScriptUnit.(has_)extension(unit, "<system>")` (same-file binding
first, else the one system that variable name is bound to elsewhere in the mod) and
requires each `:method(` call and `.field` read to exist on a class under
`scripts/extension_systems/<system dir>/`, base classes included. It also checks the
`tests/test_helper.lua` builder allowlists against their engine classes. Receivers that
are table fields (`state.ext:call()`) and `_betterbots_*` / `__bb*` markers are not
checked. A new system whose directory differs from its name goes in `SYSTEM_DIRS`; a
new audited builder goes in `BUILDER_CLASSES`.

**Target scoring crashes on the first enemy after a patch:** Darktide 1.14 replaced
`SmartTagSystem:unit_tag()` with `unit_tag_ids()` and `tag_by_id()`. The old audit
missed the crash because the target-scoring hook gets its system from the extension
manager, not `ScriptUnit`. The API audit now checks manager-system receivers too.
To distinguish this crash from a ping warning, look for `target_selection.lua`
and `unit_tag` in the crashing session's Lua stack. Disabling enemy pinging does
not bypass target scoring.

**Ability or blitz never fires, no error, log says "queued":** 1.13.0 removed the per-template
`combat_ability` / `grenade_ability` action inputs that BetterBots queued to switch into the
item slot. The engine drops an unknown queued input with only a `Could not find matching
input_sequence` line (`ActionInputParser._update_bot_action_input_requests`), so Chorus,
force field, drone, and every item grenade silently stopped. The slot switch is now the
shared `wield` input with raw input `combat_ability_pressed` / `grenade_ability_pressed`
(what `BtBotInventorySwitchAction` queues). `engine_api_check.lua` now collects every literal
queued input (`*_input = "x"` fields and constants, `*_inputs` lists, `bot_queue_action_input`
/ `_queue_weapon_action_input` / `queue_weapon_input` arguments) and requires action inputs
to be defined in some `action_inputs` table under `scripts/settings/` and raw inputs to be
slot `wield_inputs` in `player_character_constants.lua`. Inputs built at runtime (profile
lookups, string concatenation) are not checked.

**Hooked engine method renamed, check green:** hook anchors were written by hand, so a hook
without one only failed in game (DMF logs `trying to hook function or method that doesn't
exist` and skips it). `engine_api_check.lua` now collects every `mod:hook*`, `_wrap` and
`_wrap_engine_field` call and requires `Receiver.method = function` in the decompiled source,
parent classes included. A receiver the script cannot resolve is an error: add it to
`HOOK_ALIASES` (one local name standing for several engine modules), `HOOK_METHOD_LISTS`
(method names from a literal list) or `HOOK_SKIPS` (helper forwarding its own arguments), each
with a comment. A table entry that matches nothing is also an error.

**Player-only member called on an enemy unit, check green:** the member check accepted any
class in the system directory, so `read_component` on a minion's `unit_data_system` extension
passed. A binding whose unit expression names an enemy (`ENEMY_UNIT_TOKENS`: `target`, `enemy`,
`minion`, `attacker`, ...) must now use members that exist on a class that is neither `Player*`
nor `Bot*`. Guarded accesses go in `ENEMY_MEMBER_ALLOWLIST` with the reason. The check picks
the nearest binding of that name above the access and ignores function scope, so reusing one
name for a bot and an enemy extension in the same file can misfire. Rename the local.

**Host crashed when a Sister bot fired its meltagun, every check green:** the #42 VFX fix sets
`is_local_unit = false` for bot units in the slot-script contexts, and `MeltagunBeamEffects`
read that as a remote client: it called `LagCompensation.rewind_miliseconds`, which calls
`player:lag_compensation_rewind_ms()`, a `RemotePlayer` method that `BotPlayer` lacks.
`engine_api_check.lua` now scans the engine scripts in `NON_LOCAL_BOT_CONTEXTS` (plus the
effect templates in `OWNER_GATED_EFFECT_TEMPLATE_PATHS`) for calls to methods `RemotePlayer`
defines and `BotPlayer` does not, directly or through required modules, and fails unless a
function on the path is hooked. A new context the VFX fix patches goes in
`NON_LOCAL_BOT_CONTEXTS`. Calls through `self:` methods or table fields are not traced.

**Binding inside a wrapped closure ignored:** `logical_lines` joined everything between the
parentheses of `_wrap(t, "k", function(original) ... end)` into one statement, so only the
first assignment in the closure counted as a binding. A line that opens a function body now
ends its statement.

**Inputs valid one by one but never together:** inputs listed in one profile table (fields and
`*_inputs` lists) must all exist in a single engine template's `action_inputs` (plus the base
template inputs). Nested tables such as the `meta_data.lua` activation and wait pairs are not
grouped, and a group can pass through an unrelated template that happens to define all of it.

**Visual-loadout anchor fails after a harmless lookup move:** engine 1.12.5
(`0f0cb459`) resolves `weapon_template` before changing the wielded slot; the old
anchor required the reverse order. BetterBots redirects the slot argument before
calling the engine function (`weapon_action.lua:817-868`), so the earlier lookup
still receives the redirected slot. The check accepts either lookup position but
requires lookup and wield before animation setup, within the same function body.
`runtime_contracts_spec.lua` exercises the actual ripgrep pattern against both
layouts, missing/reordered steps, and a later-function decoy. The prior suite
passed 1718 tests without covering this checker; the new cases failed on both the
lookup move and the cross-function false match before the anchor repair. This
format-aware anchor follows the decompiler's indented bodies; it is not a Lua
semantic proof or a substitute for the cold-boot animation checks.

**`BetterBots duplicate hook_require for <path>` at mod init, mod does not load:** two
modules registered the same `hook_require` path, so the duplicate-path guard in
`BetterBots.lua` raised during load. On 2026-12-05 skill tracking and bot compensation both
hooked `game_modes/game_mode_coop_complete_objective`, and BetterBots failed on a cold boot.
Fix: one dispatcher in `BetterBots.lua` registers the shared path and calls each module's
installer (here `BotCompensation.install_game_mode_hooks` and
`SkillAdaptation.install_game_mode_hooks`); the modules no longer register that path
themselves. `startup_regressions_source_guards_spec.lua` boots `BetterBots.lua` with the real module files
through the real guard, and its static scan fails on a `hook_require` path it cannot resolve.

### Engine stubs

Phase 1 tests need no engine stubs for the pure heuristic functions. The `resolve_decision` tests use a minimal `ScriptUnit` stub (returns nil for all extensions, so `build_context` produces default zeros). See `test_helper.setup_engine_stubs()`.

### Mock fidelity rule

`ScriptUnit.has_extension()` / `ScriptUnit.extension()` test doubles must match the real engine extension class for the unit type under test. Do not give minion/enemy units player-only methods just because the code path is convenient to test.

Verified from decompiled source:

| Extension system | Player API used by BetterBots | Minion API used by BetterBots | Gotcha |
|---|---|---|---|
| `unit_data_system` | `PlayerUnitDataExtension:read_component()` | `MinionUnitDataExtension:breed()`, `faction_name()`, `is_companion()`, `breed_name()`, `breed_size_variation()` | Minions do **not** have `read_component()` |
| `locomotion_system` | `PlayerUnitLocomotionExtension` (player movement internals) | `MinionLocomotionExtension:current_velocity()` | Prefer the exact method the production code calls; do not invent shared component access |

Practical rule:

- Player/bot self units: use player-style `unit_data_system` mocks with `read_component()`.
- Enemy/minion targets: use minion-style `unit_data_system` mocks with `breed()` and no `read_component()`.
- If a code path can handle both, test both paths explicitly.
- Prefer shared builders in `tests/test_helper.lua` over ad-hoc extension tables so impossible method combinations stay impossible in tests too.
- `scripts/doc-check.sh` now fails CI if audited `ScriptUnit` extension families reappear as raw table literals in specs.
- Full audited surface and source-line evidence live in `docs/dev/mock-api-audit.md`.

## What CANNOT be tested outside the game

- Ability actually firing (engine input queue → ActionInputParser → ability system)
- Timing behavior (hold durations, frame-dependent sequences)
- Tier 3 item-ability state machine (weapon extension state, action transitions)
- BT node priority evaluation (full behavior tree context)
- Multiplayer state (not applicable — Solo Play only)

For these, use the existing manual verification workflow: launch game → observe → check logs → update `docs/dev/validation-tracker.md`.

## Fatshark's Testify framework

Darktide has a built-in coroutine-based test framework (`scripts/foundation/utilities/testify.lua`) with bot-specific helpers (`bot_manager_testify.lua`). Features: async test execution, request/response pattern, `TestifyExpect` assertions.

**Not accessible to modders** — requires `GameParameters.testify` launch flag and an external test runner that Fatshark hasn't published. But the architecture (coroutine-based, polling between frames) could be replicated within a mod for integration tests.

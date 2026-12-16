# Roadmap

## Vision

Make Darktide bots as capable as VT2's modded bots (Grimalackt's Bot Improvements - Combat). Start with ability activation (already shipped), then add smart trigger heuristics, safety guards, and general behavior improvements.

## Milestones

Every open issue sits in one GitHub milestone. Version milestones ship in order; `Validation` and `Architecture backlog` carry no version.

### v2.0: implemented on `dev/v2.0`, validated in game

v1.7.0 shipped on 2026-12-12 with bot performance records (#125) and the crate, Smite and Stunstorm fixes. v2.0 (the former v1.8.0 scope plus the Architecture backlog's #80, #84 and #86) is implemented with unit specs. Each row names the scenario or evidence that closes it (`docs/dev/debugging.md` lists the expected lines). Seven tower autopilot runs on 2026-12-16 (`validation-tracker.md`, Run 2026-12-16-tower-autopilot-v2.0) showed every row except #114, which no built-in Skitarii build can reach. Not seen within the other rows: the relic channel abort (#38), the opt-in spare healing pickup (#24), the shotpistol shield reload translation (#43), the Sisters faith reserve (#123) and a chosen cover spot.

| # | Issue | Implemented | Validation evidence |
|---|-------|-------------|---------------------|
| 123 | Sisters Novitiate bot support | Syringe and Whip from either slot, two-slot faith reserve, holy grenade range and crowd blocks, faith HUD sound fix (`sisters_abilities.lua`); templates `dauntless_syringe`, `dauntless_whip` | Syringe on a downed or netted ally 5-15 m away (`dauntless_syringe_revive`, seed log), whip on a frontal crowd (`dauntless_whip_crowd`, second-lash log); `distant_grenadier` for the holy grenade stall |
| 112 | Rescue hogtied bots | `side.player_units` scan, non-urgent rescue, `hogtied_rescue_distance` | `hogtie_ally` |
| 119 | Place area abilities where they cover the team | `area_placement.lua` steers the dome, shield and regular drone | `area placement steering` on a dome or drone cast |
| 86 | Tier 3 revive cover | Revive-cover rules and the 2.5 s revive hold | `down_ally` (`revive cover:`) |
| 120 | Bots move into friendly area effects | `friendly_zones.lua` move overrides, `enable_zone_seeking` (off by default) | `zone_idle` with `--bb-set enable_zone_seeking=true` |
| 117 | Formation spacing | `formation_spread_m` (3-6 m) | `formation spread` lines with the slider above 3 |
| 115 | Short ranged engagements | `ranged_engagement.lua` combat utility floor (`ranged_engagement_distance`, default 0) | `ranged_mix` with `ranged_engagement_distance=40` |
| 41 | Weapon- and enemy-aware ADS vs hip-fire | Per-family ADS policy, burst fire | `close_horde`, `ranged_mix` |
| 92 | Per-breed weakspot aim | 15-breed static map, static Crusher `j_head` | `ranged_mix`, `bulwark_pack` |
| 33 | Weapon special actions | 10 new melee families, extended ranged specials, parry and slab brace | `ranged special`, `melee defense special started` lines |
| 43 | Force staff charged fire | Voidblast charge cycle with `voidblast_min_charge`, shotpistol shield reload translation | `voidblast charge ready` plus a charged release |
| 38 | Talent-aware behavior | Keystone-aware rules for all classes, Precision Stance idle toggle-off, relic channel abort, peril talent vent window | `fight_then_calm`, `monster_alive`, `talent rule` lines |
| 80 | Grenade/blitz tactical evaluator | `grenade_tactics.lua` | `grenade_cluster`, `crusher_close`, `monster_alive` |
| 24 | Healing item management | Corruption syringe on allies, com-wheel hand-over, spare healing pickup (off by default) | `wounded_ally_stim`, `medical_crate_carry`, `request_health` |
| 97 | Non-book resource arbitration | Medical crate and grenade refill markers | `medcrate_deployed`, `ammo_refill_knives` |
| 114 | Skitarii servo-skull objective hacking | `servo_skull_hack.lua` | A decoder mission (`--mission km_station` or `dm_rise`) with a Skitarii bot that has `cryptic_servo_skull_order` |
| 84 | User-authored bot profiles | `user_profiles.lua`, `/bb_profiles`, hadrons-blessing exporter | A `Custom:` slot spawning its build |

Decided against in v2.0: #22 (utility scoring; converting the validated heuristics to spline utilities changes nothing a player sees and would void every in-game validation) and #28 (Tertium replacement; per-slot profile selection already ships, Tertium4Or5 26.10.12 is patched upstream, and #84 covers custom builds).

### Validation

Shipped code that still needs in-game evidence. Close an issue from a run log, or move it to a version milestone when a run shows a bug.

| # | Issue | Missing evidence |
|---|-------|------------------|
| 8 | Hive Scum ability support | Stimm Supply on the balanced preset. |
| 113 | Skitarii ability support | Inject-ally skull order, Arc Grenade, Force Field, Precision Stance on the balanced preset. |
| 13 | Navmesh validation for charge/dash | The Arbites charge reporter's log, build and settings. |
| 43 | Force staff charged fire | Voidblast p1: `voidblast anchor locked` plus a charged-fire override or a real `trigger_explosion`; v2.0 reworks the charge cycle (see the v2.0 table). |
| 92 | Per-breed weakspot aim | v2.0 replaces the Crusher rear-arc proxy with a static `j_head` pin; see the v2.0 table. |
| 97 | Non-book resource arbitration | Med-crate use to completion and the ammo-driven grenade refill marker; v2.0 scenarios `medcrate_deployed` and `ammo_refill_knives`. |
| 101 | Wield timeout on a BetterBots slot lock | A `slot_locked` fast retry in a run log. |

### Architecture backlog

Empty: #80, #84 and #86 are implemented in v2.0, and #22 and #28 were decided against. Details in the Post-1.0 section below.

## What's shipped

### v0.1.0 (2026-03-05)
- Tier 1 + Tier 2 ability activation for all 6 classes (whitelist removal + meta_data injection)
- Tier 3 item-based abilities (zealot relic, force field, drone — initial implementation)
- Runtime diagnostics (condition/enter/charge trace hooks, debug logging)
- Generic trigger: `enemies_in_proximity() > 0`

### v0.2.0 (2026-03-06)
- Sub-module refactor: thin `heuristics.lua` dispatcher + split `heuristics_context.lua` / `heuristics_*.lua`, plus `meta_data.lua`, `item_fallback.lua`, `debug.lua` (#25)
- Per-career threat heuristics (#2): 18 functions (14 combat + 4 item) with per-ability activate/hold rules
- 142 unit tests via busted

### v0.3.0 (2026-03-07)
- Tier 3 reliability fix (#3): all testable item abilities at 100% consume rate
- Structured JSONL event logging (#29) with `bb-log events` analysis subcommands
- Item heuristics: per-ability rules for relic, force field, drone, stimm field

### v0.4.0 (2026-03-08)
- Poxburster targeting (#34), ADS fix (#35), bot sprinting (#36)
- Charge/dash rescue aim (#10): rescue triggers + aim correction for zealot dash, ogryn charge, arbites charge
- 198 unit tests, M3 complete

### v0.5.0 (2026-03-09)
- VFX/SFX bleed fix (#42), smart melee attack selection (#23), ranged fire fix (#31), warp venting (#30)
- Staff charged fire (#43, partial — p4 PASS in-game, p3 untested, p1/p2 need investigation)

### v0.6.0 (2026-03-11)
- Grenade/blitz throw (#4): state machine for 19 templates, profile-driven. Standard/handleless/mine/knives/whistle/missile. Initial support only.
- Staff charged fire complete (#43): all 4 staves PASS — chain-only fire derivation fix for p1 Voidstrike + p2 Purgatus.
- Bot pinging (#16): bots ping elites/specials for human player.
- Distant special penalty (#19): melee target distance penalty for specials.
- Daemonhost avoidance (#17): suppress combat near dormant daemonhosts.
- 305 unit tests

### v0.7.0 (2026-03-12)
- Batch 2 shipped: grenade heuristics + Psyker blitz follow-up (#4), hazard-aware abilities (#21), boss engagement refinement (#18), tiered log levels (#40), healing deferral implementation (#39), player-tag smart-target response (#48), and follow-up validation/logging cleanup.

### v0.7.1 (2026-03-14)
- P0/P1 stabilization: animation crash guard (#50), ammo threshold (#51), melee horde bias (#52), Assail void throws (#61), grenade misaim (#62), unarmed defer, smart blitz targeting, ADS fire fix. Repo cleanup (scrapers migrated to hadrons-blessing). 461 tests.

### v0.8.0 (2026-03-16)
- Default class-diverse bot profiles (#45): 4-class loadouts with per-slot settings, Tertium compat, cosmetic overrides.
- Full talent enrichment (#63): ~30 talents per class from hadrons-blessing builds, including abilities, keystones, and stat nodes. Bot-optimized build selection (Voice of Command veteran, Electro Shriek psyker, Gun-Lugger ogryn).
- Weapon blessings and perks (#63 phase 2): 2 T4 blessings + 1-2 T4 perks per weapon via synthetic `get_item_instance` overrides. First mod to construct blessed weapons without player backend profiles.
- Settings control surface (#6): category checkboxes, 4 behavior presets, feature gates, veteran semantic stance/shout gate.
- Heuristic dispatch refactor (#60), grenade fallback logging (#59), toggle safety audit (#57).
- Log throttle collision fix: 19 per-bot debug log keys were silently dropping multi-bot messages. Convention updated in AGENTS.md + logging.md.
- 518 unit tests.

### v0.9.0 (2026-04-02)
- Combat-aware engagement leash (#47): coherency-anchored melee leash with already-engaged, under-attack, ranged-foray, and post-charge-grace overrides. 700+ override events validated.
- Non-veteran profile crash fix (#65): `set_profile` hook blocks lossy network-sync overwrite on 1.11.x.
- Mastiff-pounced priority (#55): score boost for pounced enemies + fix for zero-score gate when bot has no slot.
- Poxburster push (#54): bypass `_should_push` outnumbered gate for poxbursters.
- Rumbler VFX timing gap (#53): pre-call hook on loadout init.
- Healing deferral validated (#39): health station deferral confirmed in-game.
- Parser-level ability input validation: `_action_input_is_bot_queueable` in shared_rules.lua fixes 1.11.x action input rejection for combat abilities.
- Event log JSON fix: `_json_safe_number` sanitizes infinity/NaN before cjson.encode.
- Debug logging: set_profile guard, record_charge, per-bot poxburster keys.
- 579 unit tests via busted.

### v0.9.1 (2026-04-07)
- Hotfix for user-reported regressions: hook_require clobbering (#67), veteran class swap (#68), exception-safe shared state (#73), mastiff fixation (#69), whistle (#70), ogryn grenade (#71), configurable ammo (#72). Bot build overhaul. 632 tests.

### v0.10.0 (2026-04-11)
- "Team Coordination": ability cooldown staggering (#14), objective-aware abilities (#37), revive-with-ability (#7), companion-command smart tag (#49), expanded settings surface (#81, #83). 813 tests.

### v0.11.0 (2026-04-15)
- "Combat Execution": mule item pickup (#32), human-likeness tuning (#44), perf audit (#82), sustained fire (#87), grenade pickup (#89), target type hysteresis (#90), weakspot aim MVP (#91), grenade ballistic arc (#93). 1100+ tests.

### v1.0.0 (2026-04-24)
- "Bot Identity" terminal release: 6-sprint plan — talent-aware behavior (#38), navmesh charge validation (#13), close-range ranged classifier (#41), melee specials (#33), pocketable carry/deploy (#88), stim usage (#24), com-wheel response (#56), smart-tag item bridge (#96), non-book resource arbitration (#97), metadata hardening (#98), perf benchmark protocol (#99). 1324 tests.

### v1.1.1 (2026-05-03)
- Hotfix: hazard-prop crash on dedicated-server clients, health station bot-priority deferral fix, mock fidelity hardening.

### v1.1.0 (2026-05-02)
- Post-1.0 hardening: daemonhost avoidance hardened (#17), hazard movement safety (#107), pickup follow-through fixed, healing priority fixed, rescue priority (#108), non-veteran bot profile refresh, scenario harness expanded (#100), core regression checklist, perf cap verified (#106).

### v1.1.2 (2026-05-06)
- Pickup hooks gated to local SoloPlay after a public-match crash report.

### v1.2.0 (2026-05-16)
- Bot compensation controls, tag-required pickups, tagged medicae orders, rescue and smart-tag pickup routing fixes.

### v1.2.1 (2026-05-20) to v1.2.3 (2026-07-25)
- Hotfixes: cached `hook_require` replay, suppression and grenade animation crashes, close-range and whistle tuning.

### v1.2.4 (2026-10-11)
- Darktide 1.13 compatibility (#118): item abilities and item grenades fire again after 1.13 removed the slot-switch inputs.

### v1.3.0 (2026-12-03)
- Review fixes against 1.13.4: combat abilities activate only through `ability_queue.lua` (`docs/dev/review-2026-11.md`).

### v1.4.0 (2026-12-04)
- Hive Scum (#8) and Skitarii (#113) support, Games Lantern-based templates for all seven classes, psyker critical-peril fix.

### v1.5.0 (2026-12-05)
- Player adaptation (#122): BetterBots profile bots take the player's level (talent trimming), weapon power, blessings and perks, and a level-tier outfit; skill tracking with the `/bb_skill` dashboard and the `/bb_skill_report` HTML report; optional skill mode, off by default. Bots pick up plasteel and diamantine (#121).

### v1.5.1 (2026-12-08)
- Darktide 1.14 compatibility: tag reads use the new smart-tag ID API (fixes a crash when bots score an enemy), and built-in profiles use the new talent format.

## Planned batches

Issues are tracked on [GitHub](https://github.com/hummat/BetterBots/issues). The batches below are the plans as written for v0.9.0 to v1.0.0; open work lives in the milestones at the top of this file.

### v0.9.0 — "Combat Awareness"

*Theme: bots perceive and react to combat situations better.*

| # | Issue | Notes |
|---|-------|-------|
| 65 | **P0: non-veteran profiles CTD on 1.11.0** | **Done.** `set_profile` hook blocks lossy network-sync overwrite. Validated on 1.11.3. |
| 54 | Push poxbursters | **Done.** Bypass `_should_push` outnumbered gate for poxburster breed + push logging. |
| 55 | Prioritize mastiff-pounced enemies | **Done.** Score boost for immobilized targets. Fixed `score=0` gate bug (pounced enemies have no bot slot). Validated with 80+ pounce events. |
| 53 | Rumbler VFX timing gap | **Done.** Pre-call hook on loadout init restored (crash was from profiles, not VFX). |
| 47 | Combat-aware engagement leash | **Done.** Coherency-anchored leash: stickiness-limit extension, post-charge grace (validated), under-attack/ranged-foray overrides. 700+ override events in-game. |
| 39 | Healing deferral | **Done.** Validated: 80+ health station deferral events. Correct no-defer when human at full health. |
| — | Parser-level input validation | **Done.** `_action_input_is_bot_queueable` in shared_rules.lua: check parser sequence_configs before action handler validation. Fixes 1.11.x action input rejection. |
| — | Event log JSON fix | **Done.** `_json_safe_number` sanitizes `math.huge`/`NaN` before `cjson.encode`. |

### v0.9.1 — Hotfix (user-reported regressions)

*Theme: fix regressions and behavior issues reported on Nexus after v0.9.0.*

| # | Issue | Notes |
|---|-------|-------|
| 67 | **P0: hook_require clobbering** | **Done.** April 7 logs show the consolidated `bt_bot_melee_action` hook install and repeated `melee choice ...` lines, confirming the clobbering regression is fixed. |
| 68 | **P1: Veteran class swap with other mods** | **Done.** Yield guard now checks `profile.character_id and profile.name` (real backend characters always carry `name`; vanilla bot stubs use `name_list_id` instead), committed in `8520485`. Validated from run `console-2026-04-07-15.36.11`: BetterBots preserved external profiles for bot slots 1–4 with real `character_id` values and logged `allowed profile update (no _bb_resolved sentinel)`. Regression coverage in `tests/bot_profiles_spec.lua`. Closed. |
| 73 | **P1: exception-safe shared state mutation** | **Done.** Wrapped the temporary shared-state mutations in restore-on-error guards. Kept as defensive hardening; reopen only on actual repro. |
| 69 | P2: Mastiff-pinned target fixation | **Done.** Validated in run `0`: friendly companion-pin penalties fired in both melee and ranged scoring. |
| 70 | P2: Arbites whistle ignores dog position | **Done.** Remote Detonation requires a live companion with known position before queuing; missing companion position has a distinct block rule, and dog-centered pressure approves detonation for 5+ enemies, 3+ elites/specials, or any monster in the 5m effect radius. |
| 71 | P2: Ogryn grenade mid-horde | **Done.** April 7 event log shows `grenade_ogryn_frag_block_melee_range` below 4m and `grenade_ogryn_frag_horde` only above 4m. |
| 72 | P3: Configurable ammo policy | **Done.** April 7 logs exercised both the lowered ranged fire gate and ammo pickup decisions in runtime. |

### v0.10.0 — "Team Coordination"

*Theme: bots coordinate with each other, protect interacting allies, and direct companions deliberately.*

| # | Issue | Notes |
|---|-------|-------|
| 14 | Ability cooldown staggering | **Done + validated** in `console-2026-04-11-17.41.41`: textbook timeline at 17:50:09–17:50:18 — vet shout records `aoe_shout` at t0, two psyker shouts suppressed at Δ=2 s and Δ=4 s (`fallback suppressed psyker_shout (team_cd:aoe_shout)`), third psyker attempt at Δ=8 s fires through normally after the 6 s window expires. Two integration bugs found and fixed in `d890695`: variant talent name vs semantic_key in `TeamCooldown.record()`, and missing `is_suppressed` check in `ability_queue.lua` fallback path (the dominant activation path in solo play). Closed. |
| 37 | Objective-aware ability activation (P1) | **Done + validated** in `console-2026-04-11-16.51`: `veteran_voc_protect_interactor` queued 4× and `ogryn_charge_block_protecting_interactor` held 7× during the same run. Both the activate-defensively and suppress-aggressive sides confirmed. Closed. |
| 7 | Revive-with-ability (P1) | **Done + validated** in `console-2026-04-11-16.51`: 5 `revive_candidate observed` lines (psyker × 4, vet × 1; both `knocked_down` and `netted` interaction types) plus `revive ability skipped (psyker_shout can_use_ability=false)` proving the full hook → identity → ability check chain executes. Closed. |
| 49 | Arbites companion-command smart tag | **Done + validated.** 42+ `companion-tagged` events across 2 sessions plus `bot 5 companion-tagged renegade_netgunner (reason: opportunity_target_enemy)` in the latest run, with `already_tagged` dedup firing as expected. Closed. |
| 81 | Expand settings surface | **Done + validated** in `console-2026-04-11-16.51`: startup log line `settings: preset=balanced, sprint_dist=12, chase_range=18, tag_bonus=3, horde_bias=4, smart_targeting=true, dh_avoidance=true` resolves all 7 spec values. Always-emit-all-values mode landed in `ed9f12b`. Closed. |
| 83 | Settings UI: reorganize groups, factory functions, visual polish | **Done.** All 8 checklist items complete across `962a384`, `c7c9954`, `5695e1f`, `ed9f12b`. Group split, slot dropdown factory + deep-copy, Testing preset moved last, slider tooltip pattern, "Max" string fix, slot grouping with descriptions, gold/citrine group headers, event_log/perf_timing show_widgets gating. Plus golden mod_name with U+E048 mastery glyph. Closed. |

### v0.11.0 — "Combat Execution" (final polish batch)

*Theme: small, high-ROI polish. Trivial wins and one teammate-feel feature. `v0.11.0` was released on `2026-04-15`; the remaining live-validation issues are post-release follow-up, not release blockers.*

| # | Issue | Notes |
|---|-------|-------|
| 32 | Mule item pickup | **Closed 2026-04-15.** `mule_pickup.lua` activates the dead vanilla book-carry path by mirroring `inventory_slot_name -> slot_name` and setting `bots_mule_pickup` on the side-mission book pickup templates. Tomes and grimoires each have their own BetterBots toggle (tome defaults on, grimoire defaults off); disabling a toggle also blocks pickup orders and prunes cached references for that type. Stale-unit cleanup runs unconditionally regardless of toggle state (fix on 2026-04-14 after review found the gate was silently skipping stale cleanup when grimoires were enabled). On 2026-04-15 BetterBots also added a post-vanilla mule-assignment override so nearby humans no longer suppress default book pickup. The same day, `console-2026-04-15-18.01.55...` added the authoritative runtime proof: `mule pickup success: tome (bot=4)` followed by stale-ref cleanup. Explicit tag -> pickup-order routing remains separate in `#96`. |
| 44 | Human-likeness tuning (Tier A) | **Closed 2026-04-13.** The old checkbox is replaced by split timing/leash profiles: `human_likeness.lua` now resolves `off/fast/medium/slow/custom` timing into BotSettings reaction times plus defensive/opportunistic jitter buckets, while `engagement_leash.lua` reads `off/light/medium/strong/custom` pressure-leash scaling instead of the old fixed half-leash model. `console-2026-04-13-14.10.19` confirmed the runtime reaction-time patch and pressure leash scaling; jitter remains covered by tests but is not separately logged. Grenade/blitz timing, aim tuning, and dodge tuning remain out of scope. |
| 82 | Perf low-hanging fruit audit | **Closed 2026-04-16.** The low-risk audit is complete. Final branch cuts included same-frame `Heuristics.resolve_decision(...)` reuse between `condition_patch.lua` and `ability_queue.lua`, plus BT-side one-shot `AbilityTemplates` fetch + `_MetaData.inject()` so the BT path stops paying that metadata guard on every `can_activate_ability` evaluation. Closure is based on direct live evidence from `console-2026-04-16-15.35.10...`: `resolve_decision cache hit ...` lines prove the new reuse path is active in-game, and the same log contains a mission-end `bb-perf:auto: 104.9 us/bot/frame total` block. That validates the implementation, but not the original `<80 us/bot/frame` target; any deeper perf work moved to follow-up `#99`. |
| 87 | Sustained fire for flamers and held-fire weapons | **Closed 2026-04-13.** `sustained_fire.lua` now observes queued `weapon_action` inputs, arms per-unit sustained state for supported full-auto / stream paths, and injects required raw hold inputs through `BotUnitInput._update_actions` until the path goes stale or clears. Covered: flamer, Purgatus, recon lasguns, autoguns, autopistol, dual autopistols, bolter hipfire, heavy stubbers, and rippergun braced fire. `console-2026-04-13-15.20.37...` captured both the stream-route markers and the hold confirmation lines (`holding sustained fire inputs`) for Purgatus and flamer. Scope remains execution-only; ADS/brace choice still belongs to #41. |
| 89 | Bot grenade pickup heuristic | **Closed 2026-04-15.** `ammo_policy.lua` piggybacks the vanilla `pickup_component.ammo_pickup` slot for nearby `small_grenade` refills whenever every eligible human is above the configured grenade reserve threshold, while cooldown-only blitz users are excluded from grenade-pickup arbitration. `console-2026-04-15-14.44.35...` now contains the missing standalone world-pickup proof: `grenade pickup permitted`, `grenade pickup bound into ammo slot`, then `grenade pickup success: small_grenade (bot=3, charges=0->3/3)` and again `... (bot=3, charges=1->3/3)`. |
| 90 | Melee/ranged target type hysteresis | **Closed 2026-04-16.** `target_type_hysteresis.lua` now runs on the actual live path by post-processing `BotPerceptionExtension._update_target_enemy`, not by patching the dead `bot_target_selection_template.lua` table. `BetterBots.lua` owns the consolidated `bot_perception_extension` hook so hysteresis and poxburster post-processing do not clobber each other. Closure is based on `console-2026-04-16-17.51.56...`: `32` `type flip ...` lines, `46` `type hold ...` lines, `4` `suppressed opposite-type switch ...` lines, and the mission-end perf row `target_type_hysteresis.post_process 143.000 ms total (11473 calls, 12.5 us/call)`. That resolves the earlier proof gap where the BT-side debounce fired but the math-layer hook never showed up in logs. |
| 91 | Bot weakspot aim MVP | Closed 2026-04-13; expanded 2026-04-29. `ranged_meta_data.lua` injects vanilla-style `aim_at_node = { 'j_head', 'j_spine' }` for lasguns, autoguns, bolters/bolt pistols, stub revolvers, plasma guns, and both twin-linked `ogryn_heavystubber_p1_*` and single `ogryn_heavystubber_p2_*` heavy stubbers when the template leaves `attack_meta_data.aim_at_node` unset. Existing `aim_at_node` values still win, and vanilla `target_breed.override_bot_target_node` behavior is unchanged. Live runtime confirmation now exists via `weakspot aim selected j_head|j_spine ...`. Per-breed weakspot map (Mauler/Crusher/Bulwark) remains deferred to `#92`. |
| 93 | Grenade ballistic arc fix | **Closed 2026-04-13.** `grenade_fallback.lua` now resolves projectile locomotion data from the equipped grenade weapon template and mirrors vanilla `Trajectory.angle_to_hit_moving_target(...)` solving for supported gravity-affected manual-physics projectile families. `console-2026-04-13-14.10.19` confirmed ballistic aim, queued wield, and charge consumption during live throws; closure used that runtime evidence plus manual gameplay confirmation that the remaining short-throw concern was gone. Covered: standard grenades, handleless grenades, Ogryn grenade throws, and zealot throwing knives. Flat fallback remains for `broker_missile`, psyker knives, whistle, smite, chain lightning, and mines. |

### v1.0.0 — "Bot Identity" (final release)

*Theme: bots feel like teammates, not automatons. VT2 Bot Improvements parity. Mechanical polish + talent awareness + consumable-item coordination.*

**Release framing.** `v1.0.0` is scoped as the terminal release. Post-1.0 work may never ship — the milestone therefore includes everything feasible without architectural rewrites, not just the cheapest wins. Broad-scope follow-ups under individual issues are formally documented as scope-exit (see Post-1.0 section).

**Execution order.** Sprints are a logical dependency ordering, not calendar weeks. Foundation primitives (F1 talent context, F2 pocketable carry bootstrap) are load-bearing — F2 unlocks the carried-consumable MVP on its own.

#### Sprint 1 — Foundations + cheap independent wins

| # | Item | Notes |
|---|------|-------|
| F1 | Talent/buff context extension | Additive fields in `build_context()` — `has_talent()`, `current_stacks()`. Prerequisite for `#38`. Pure additive. |
| 13 | Navmesh charge/dash validation | **Implemented 2026-04-18.** Shared `charge_nav_validation.lua` validates the actual launch endpoint with `NavQueries.ray_can_go(...)` before committing `ogryn_charge`, `adamant_charge`, and zealot dash variants. Zealot dash resolves its targeted enemy from bot perception/smart-targeting, rescue charges validate the explicit ally aim point, and directional charges fall back to `navigation_extension:destination()` when no better endpoint exists. Wired into both `BtBotActivateAbilityAction.enter` and `ability_queue.lua`, with rescue aim applied only after validation passes so a blocked charge cannot leave `BotUnitInput` stuck on the ally position. Same-endpoint failures cache for 0.5s so GwNav queries do not repeat every tick, and the behavior is exposed behind `enable_charge_nav_validation` as a user kill switch. |
| 92 | Per-breed weakspot aim override | Hook `BtBotShootAction._set_new_aim_target` atop the `#91` MVP allowlist in `ranged_meta_data.lua:224`, with live `_aim_position` re-evaluation for the two stateful cases. Implemented in code for Scab Mauler (`j_spine`), Bulwark exposed-head routing (`j_head` only when the shield is open or the bot is outside the 70° blocking cone, using the engine's flat block-angle math), and a **provisional** Crusher rear-arc proxy (`j_head` only when the bot is behind the target). The Crusher path is documented assumption, not rig-verified fact: the original back-of-head claim still lacks a confirmed node name in decompiled source. Independent of `#41`. |
| 86 | Tier 3 revive cover — timing investigation | **Done 2026-04-17.** Scope-exit at the `enter` hook confirmed by two independent investigations. `PlayerCharacterStateInteracting.on_enter` interrupts any in-flight ability/weapon action and force-wields `slot_unarmed`, killing Tier 3 sequences on revive entry. Viable-but-substantial architecture (approach-phase hook via `on_refresh_destination` + gated `can_revive`) documented on the issue and moved to Post-1.0. |

#### Sprint 2 — Keystone-aware layer (shipped-roster coverage)

Not a Zealot-Martyrdom one-liner. BB ships three tuned builds in `bot_profiles.lua`; each needs heuristic touchpoints.

| Build | Talent marker | Touchpoint |
|---|---|---|
| Zealot Martyrdom | `zealot_martyrdom` | Live healing suppression on stations/med-crates + `zealot_invisibility` low-HP panic disable; pocketable wound-cure path stays deferred with F2 |
| Psyker Warp Siphon / glass cannon | `psyker_damage_based_on_warp_charge` + `psyker_warp_glass_cannon` | Raise peril vent threshold to preserve warp-charge-scaled damage |
| Psyker Venting Shriek cadence | `psyker_shout_vent_warp_charge` | Shout as vent-trigger; cooldown shape differs from burst-damage shout |
| Veteran VoC + Focus Target | existing stance path | Verify tag ownership, then narrow ping override so Focus Target can still claim already-tagged priority targets |
| Psyker Scrier's Gaze follow-up (`#104`) | `psyker_new_mark_passive`, `psyker_overcharge_weakspot_kill_bonuses`, `psyker_overcharge_reduced_warp_charge`, `psyker_overcharge_stance_infinite_casting` | Lower stance threat/density gates for aggressive mark/weakspot builds; widen upper peril ceilings for reduced-peril / Warp Unbound variants |
| Ogryn Point-Blank Barrage follow-up (`#104`) | `ogryn_special_ammo_fire_shots`, `ogryn_special_ammo_armor_pen`, `ogryn_ranged_stance_toughness_regen` | Build-specific activation reasons for horde pressure, hard ranged targets, and low-toughness ranged sustain (the movement branch keyed on `ogryn_special_ammo_movement`, which no tree has had since 1.5.0, was removed) |

Further keystone/build extensions beyond the current shipped batch (Broker Chemical Dependency / Adrenaline Junkie, Ogryn Carapace Armor, wider Veteran specialization coverage, deeper Scrier vent logic) remain post-1.0.

| # | Issue | Notes |
|---|-------|-------|
| 38 | Talent-aware behavior | **Code-complete 2026-04-18; first broader follow-up `#104` landed 2026-04-19 and closed 2026-04-22 after live validation.** The base MVP still covers Martyrdom live-healing suppression + low-HP Shroudfield panic disable, Psyker shout peril preservation keyed off warp-charge damage talents plus `psyker_shout_vent_warp_charge`, and Veteran Focus Target's one-shot tag reclaim for `enemy_over_here_veteran`. The first broader build-aware follow-up now also tunes Scrier's Gaze for aggressive mark/weakspot builds and reduced-peril / Warp Unbound variants, and tunes Point-Blank Barrage for Fire Shots, Armor Pen, movement, and toughness-regen branches. Detection still degrades cleanly when talents are absent (non-BB profiles). |

#### Sprint 3 — Close-range ranged gap + melee identity

| # | Issue | Notes |
|---|-------|-------|
| 41 (narrow) | Weapon-family close-range classifier | **Code-complete 2026-04-18; first explicit family-expansion follow-up `#105` landed 2026-04-19 and closed 2026-04-22 after live validation.** Narrow family policy landed in `ranged_meta_data.lua`, then wired into both `target_type_hysteresis.lua` and the vanilla `BtBotShootAction._should_aim` hook. Supported close-range families are now flamer, Purgatus (`forcestaff_p2_m1`), shotgun, heavy stubber, autopistol/dual autopistols, and rippergun. Under close pressure those families keep ranged target type instead of falling back to melee; ADS suppression applies to the true hipfire families (including autopistols), while Purgatus and ripperguns preserve their non-hipfire fire paths. Broad enemy-aware fire cadence and any autogun subgroup expansion stay post-1.0. |
| 33 (narrow) | Activate_special melee | **Code-complete 2026-04-18; follow-ups landed 2026-04-19, 2026-04-20, 2026-04-22, and 2026-04-29; chain-family follow-up `#103` closed 2026-04-22 after live validation.** `melee_attack_choice.lua` now caches supported weapon-special metadata during `BtBotMeleeAction.enter` and prepends `special_action` before the chosen attack when the current family-specific rule says the target is worth it. The first post-1.0 pass added chain-family `toggle_special` weapons (`chainaxe_`, `chainsword_`, `chainsword_2h_`) for elite/captain/monster/boss or super-armor targets. The next pass split the old powered bucket into real families: 1H power swords now arm in live combat windows instead of only elite/special cases, Zealot 2H power swords resolve their `toggle_special` path correctly, force swords stay targeted, thunder hammers now widen to armored/heavy elites plus captain/monster/boss, Ogryn latrine shovels (`ogryn_club_p1_m2/m3`) now fold for high-health or armored targets with heavy follow-up bias, and direct Ogryn club/pickaxe/combat blade specials are paced after a queued `special_action` so they do not replace every melee swing. First-pass ranged specials also landed for supported shotgun special-shell loaders; broader bash/bayonet ranged-special policy remains post-1.0. |

#### Sprint 4 — Pocketable pickup primitive + consumable features

Sprint 4 stopped being "invent a missing primitive" once the decompiled source was checked closely on 2026-04-18. Vanilla already has the carry side (`pickup_component.mule_pickup`, `BotBehaviorExtension._refresh_destination`, `PocketableInteraction.stop`); BetterBots needed to patch supported pocketables into that path, then layer conservative bot policy and use/deploy sequencing on top.

| # | Item | Notes |
|---|------|-------|
| F2 | Pocketable carry bootstrap | **Code-complete 2026-04-18; in-game validation pending.** New module `pocketable_pickup.lua` patches supported pocketables (`ammo_cache_pocketable`, `medical_crate_pocketable`, the three combat stims, and `syringe_corruption_pocketable`) into the existing vanilla mule path, blocks proactive grabs while a human still has the matching slot open, and hooks `update_dispatcher.lua` for conservative wield/use/place follow-through. |
| 24 (a) | Medicae discipline | **Code-complete 2026-04-18; in-game validation pending.** `healing_deferral.lua` owns the human-first medicae policy, Martyrdom carve-out, and station/deployable deferral hooks. The original Sprint 4 MVP shipped conservative bot-side onset rules here; `#97` later narrowed that to "any missing amount once humans are above reserve" for non-Martyrdom bots without reviving the broad wound-cure / ally-handoff scope. A 2026-05-02 follow-up added station-charge-aware bot ordering so scarce charges go to clearly more-injured bots first. A later setting can require a human smart-tag before bots use health stations at all. Broad ally-handoff behavior is still not shipped. |
| 24 (b) | Stim usage | **Code-complete 2026-04-18; in-game validation pending.** Supported combat stims self-use on high-threat combat entry after the carried stim is wielded into `slot_pocketable_small`; `syringe_corruption_pocketable` is also pickable now and self-uses conservatively when the bot itself needs healing/corruption relief while ally-give stays deferred. |
| 24 (c) | Pocketable wound-cure / ally distribution | **Deferred post-1.0 on 2026-04-18.** The carry primitive exists, but reliable give-to-ally / wound-cure behavior is not load-bearing for v1.0.0 and the vanilla handoff path is too narrow/flaky for an MVP claim. |
| 88 | Deployable crate carry + deploy | **Closed 2026-12-12.** Ammo + medical crates ride the vanilla mule carry path and auto-deploy from `slot_pocketable` only when the bot is safe, at least two allies are in coherency, and the team actually needs the resource; explicit `Need Ammo` / `Need Health` wheel requests make a bot deploy the matching carried crate immediately. A played run showed both carries and deploys; an autopilot run showed the crate floor aim fixing repeated place timeouts (`validation-tracker.md`, run 2026-12-12-tower-autopilot-release-fixes). |

#### Sprint 5 — Team coordination + safety

| # | Issue | Notes |
|---|-------|-------|
| 56 | Communication wheel response | **Closed 2026-12-12.** Narrow Solo Play MVP in `com_wheel_response.lua`: hook `Vo.on_demand_vo_event` so vanilla + ForTheEmperor wheel events share one detection path, temporarily force `aggressive` after `com_cheer`, treat `com_need_ammo` / `com_need_health` as short-lived human-priority overrides in `ammo_policy.lua` / `healing_deferral.lua`, and use those same requests as immediate deploy commands for matching carried crates in `pocketable_pickup.lua`. All three seen live on 2026-12-12 (`validation-tracker.md`, run 2026-12-12-tower-autopilot-release-fixes, and the played 17.13 run). `Need Help` convergence and location-directed movement stay out of scope because BetterBots still has no movement-order layer. |
| 96 | Smart-tag item interaction bridge | **Closed 2026-05-02; direct `set_tag` pickup routing repaired 2026-05-15.** `smart_tag_orders.lua` hooks direct `SmartTagSystem.set_tag`, `set_contextual_unit_tag` first-time item pings, and `trigger_tag_interaction` already-tagged item interactions; marker interactions that omit `target_unit` resolve it from `tag_by_id(...)` before routing. Explicit item-tag interactions for ammo, books, and supported pocketables route back into `BotOrder.pickup(...)`; world grenade-refill tags reserve the target through `ammo_policy.lua`'s grenade lane. Existing `MulePickup`/`PocketablePickup` policy gates still apply where relevant, and the bridge chooses the nearest eligible bot. Live proof: repeated `smart-tag pickup routed ... to bot ... (family=slot_order)` lines in `console-2026-05-02-14.33.58...`; the grenade tag path is unit-covered and pending live validation. Health-station tags are recorded only as optional healing permission; location-style interactions stay out of scope for the MVP. |
| 97 | Non-book resource arbitration | **Partially validated 2026-05-03 from May 2-3 logs; still open.** Ammo top-off is confirmed at tiny deficits (`98%->102%`, `98%->110%`, `96%->100%`, `93%->100%`), and world grenade pickup is confirmed via `grenade pickup success: small_grenade` at `2->4/4`, `2->3/3`, `1->4/4`, and `3->4/4`. Medicae is practically confirmed by `health station permitted: humans above reserve and bot not full` followed by `shield (health_station)` and then `deferred health station because bot is already full`. Remaining gaps: med-crate / health-deployable use completion was not observed, and no log gives a clean ammo-driven grenade-refill-via-ammo-pickup marker. |
| 101 | Weapon-slot wield timeout on BB-locked swap | **Code-complete 2026-04-18; in-game validation pending.** Grenade + item fallbacks now query shared BetterBots slot-lock state and fast-retry with `reason = "slot_locked"` instead of waiting out the full wield timeout when another BB sequence is holding a different slot. Fits coordination-polish neighborhood; not load-bearing. |

#### Sprint 6 — Validation, hardening, release

| # | Issue | Notes |
|---|-------|-------|
| 98 | Sparse metadata hardening | **Closed 2026-05-03.** Targeted boundary guards landed in `melee_attack_choice.lua`, `melee_meta_data.lua`, and `ranged_meta_data.lua`: truthy non-table `attack_meta_data` is now treated as invalid at the boundary instead of being indexed as if it were sane, while the metadata injectors replace malformed values only for the enabled lifetime of the feature and restore the original value on disable. Regression coverage includes non-table top-level melee selection plus malformed existing `attack_meta_data` on both melee and ranged injectors. Closed from focused spec evidence (`159 successes, 0 failures`) because malformed-template hardening is not meaningfully validated by waiting for a random in-game repro. No blanket `pcall`, no broad refactor. |
| 102 | ActionInputParser zoom/unzoom noise | **Closed 2026-04-18.** `ranged_meta_data.resolve_vanilla_fallback()` no longer invents `"zoom"`/`"zoom_shoot"` on templates that do not actually expose aim inputs; it keeps explicit vanilla action start_inputs, derives brace/charge aim paths when they exist, and otherwise returns nil aim fields. `weapon_action.lua` now clears stale scratchpad zoom/unzoom fields when the current template has no aim chain and drops parser-proven unsupported queued `zoom` / `unzoom` inputs on the currently wielded template before they reach the engine parser. |
| 99 | Perf benchmark protocol | **Closed 2026-04-18.** BetterBots already had the reusable recorder; the missing piece was a credible gate. `docs/dev/debugging.md` now defines the v1.0.0 benchmark protocol: use mission-end `bb-perf:auto:` totals from three combat-heavy Solo Play runs on the same build, with only `Performance timings` enabled, and evaluate the median rather than a single cherry-picked dump. Current validated reference band is `104.9`, `113.8`, and `124.5 µs/bot/frame total`, so the old `<80 µs/bot/frame` target is retired; v1.0.0 accepts **median <= `125`** with **no single run > `140`**. Reopen only on user-visible perf complaints or future runs outside that band, then investigate `ability_queue.decision`, `grenade_fallback`, `sprint.update_movement`, and `ammo_policy.update_ammo`. |
| 85 | Combat ability identity refactor | **Closed 2026-04-18.** The shared `combat_ability_identity.lua` resolver already landed, duplicated Veteran-specific sniffers are gone from leaf modules, and regression guards now enforce both table drift and "no duplicate local resolver" invariants in `tests/startup_regressions_spec.lua`. Later live validation already exercised the important shared-template paths: `#7` proved the revive hook → identity → ability check chain on real revive candidates, and `#14` proved semantic cooldown routing for Veteran shout. No further v1.0.0 code work is justified here. |
| — | Full cold-boot soak | Both mod load orders, grep DMF warnings in raw console, Auric mission runs. |
| — | Nexus package + changelog + outreach | Release mechanics. |

#### Tier-cut priority if runway tight

Runway cuts are now mostly moot. The planned code/doc items for v1.0.0 are either landed or explicitly scope-exited; the remaining release work is validation and packaging, not feature triage.

**Do not cut:** Sprint 4's shipped MVP (`F2` bootstrap + `#24a/b` + `#88` carry/deploy), `#33-narrow` melee identity, `#38` keystone layer, `#13` + `#92` mechanical polish. These are load-bearing for "v1.0.0 was worth shipping."

### Post-1.0: "Intelligence Architecture" (milestone `Architecture backlog`)

*Theme: architectural upgrades and research-track items. If post-1.0 happens, each is a mini-project.*

| # | Issue | Notes |
|---|-------|-------|
| 80 | Grenade/blitz tactical evaluator | Implemented in v2.0 (`grenade_tactics.lua`). Shared grenade/blitz decision object, family-specific targeting/placement, Arbites dog vs `Lone Wolf` split, and execution-time revalidation tied to original tactical intent. Planning docs: `docs/superpowers/specs/2026-04-08-grenade-blitz-tactical-evaluator-design.md`, `docs/superpowers/plans/2026-04-08-grenade-blitz-tactical-evaluator.md`. References `#49` and is intentionally narrower than `#22`. |
| 84 | User-authored bot profiles | Implemented in v2.0 (`user_profiles.lua`, `betterbots_profiles.json` format v1, hadrons-blessing exporter). |
| 86 | Tier 3 revive cover | Implemented in v2.0 (`area_placement.lua` revive-cover rules and a 2.5 s hold on `InteractorExtension.can_interact`). Moved 2026-04-17 after Sprint 1 timing investigation confirmed `BtBotInteractAction.enter` is unusable (engine interrupt on interacting state entry). Viable architecture: approach-phase hook in `revive_ability.on_refresh_destination` + gate `bt_bot_conditions.can_revive` while item sequence mid-flight. Ships instant-variant shield + drone; relic stays excluded (5.6s unwield + slot lock). Full plan on the issue. |

#### Post-1.0 ROI triage (2026-04-28)

Use this as the execution map, not as a replacement for issue acceptance criteria. ROI means player-visible impact plus risk reduction divided by implementation and validation cost. `needs-testing` on GitHub means code/support is present but live proof is missing.

| Rank | Issue | Class | ROI call / next action |
|---|---|---|---|
| R1 | `#108` Rescue priority | Closed | Closed from `console-2026-04-29-17.10.48...`: repeated bot 2 `human revive priority assigned` markers on the same human target, ally-rescue sprint, `shield (revive)`, and follow-up `interacting with` blocks confirm the BetterBots assignment and vanilla interaction seam. Later regression specs extend the forced path to netted bot allies and source-verified disabler states (`pounced`, `mutant_charged`, `grabbed`, `consumed`, `warp_grabbed`) while keeping humans ahead of bots. Completion diagnostics now include source-backed `rescue interaction succeeded` markers for direct rescue interactions and `rescue disabled state cleared` for disabler rescues. Respawned/hogtied allies remain outside this path because Darktide removes them from `valid_player_units` before BetterBots selects a rescue target. |
| R2 | `#17` Daemonhost avoidance | Closed | Closed from `console-2026-05-02-14.33.58...`: passive/awake-but-not-aggroed daemonhost detection, close movement steering, mixed-target ranged suppression, and grenade/blitz/ability holds all fired in the targeted scenario. |
| R3 | `#106` Perf cap miss | Closed | Closed from April 29 `bb-perf:auto` totals: median `95.7 us/bot/frame`, worst `116.5`, and `ability_queue + grenade_fallback` below 50% in checked runs. No second perf slice is justified until fresh logs exceed the bar again. |
| R4 | `#100` Scenario validation harness | Closed | MVP closed from April 29 live scenario rows: three `mauler_weakspot` runs spawned 10 `renegade_executor` units at distance 22 and emitted `scenario_result status=spawned`. First library expansion adds `mixed_horde_pressure`, `daemonhost_passive_near`, and `daemonhost_aggroed_control`; future work should add scenario result predicates, not more ad-hoc spawn commands. |
| R5 | `#96` Smart-tag item bridge | Closed | Closed from `console-2026-05-02-14.33.58...`: explicit supported item tags produced repeated `smart-tag pickup routed ... to bot ... (family=slot_order)` lines after the liveness fix. |
| R6 | `#43` Voidblast p1 charged fire | Validate/fix | Narrow Psyker build payoff. Close only after `voidblast anchor locked` plus `voidblast charged fire override` or real `trigger_explosion` evidence. |
| R7 | `#92` Per-breed weakspot aim | Deprioritize | Mauler scenario validated the player-visible anti-armor behavior and spine override. Do not chase generic weakspot proof manually; revisit only if a cheap scenario can expose it. |
| R8 | `#33` Remaining weapon specials | Implement slices | Continue only high-value families: Ogryn specials, mauls, rippergun/bayonet/bash where they change survival or damage. Leave flashlight/parry theater alone until evidence says otherwise. |
| R9 | `#41` Weapon/enemy-aware ranged behavior | Implement slices | High potential but broad. Keep family-scoped after perf/harness; avoid a general fire-control rewrite. |
| R10 | `#107` Barrel avoidance | Closed | Closed from `console-2026-05-02-14.33.58...`: `hazard_prop triggered`, `aoe_threat accepted`, `aoe_threat consumed`, and `movement safety blocked` markers proved the hazard/movement path. |

Lower ROI for now: `#80` and `#22` are architectural follow-ups; `#86` is cool but less important than revive priority work already closed under `#108`; broad `#24`, `#28`, and `#84` carry support and UX burden.

**Broad-scope cuts (scope-exit, captured under parent issues):**

- Broad `#24`: complex healing-item ping negotiation beyond F2 primitive + medicae + basic distribution
- Broad `#33`: ranged weapon specials (bayonet, pistol-whip, racking slide) and richer per-family target policy beyond the current powered-vs-chain split
- Broad `#41`: full enemy-aware fire cadence, dynamic gestalt per target type, plus any autogun subgroup audit beyond the current family set
- ~~Broad `#92`: replace the provisional Crusher rear-arc proxy~~ Done in v2.0: static Crusher `j_head` (the head is its only weakspot)
- Keystone/build extensions beyond the current shipped batch: deeper Scrier's Gaze vent logic, Broker Chemical Dependency / Adrenaline Junkie, Ogryn Carapace Armor stack mgmt, broader Veteran specialization coverage, and any future Brain Burst proc-cooldown-aware follow-up beyond the shipped `psyker_smite_on_hit` de-prioritization carve-out

### Validation open (milestone `Validation`)

| # | Issue | Remaining |
|---|-------|-----------|
| 8 | Hive Scum ability support | Shipped in v1.4.0. All abilities, blitzes and the Cartel Special validated 2026-12-03, including the Boom Bringer charge line and the Stimm Lab-scaled recharge. Open: Stimm Supply on the balanced preset (every cast so far was a testing-preset override). |
| 113 | Dedicated Skitarii support | Shipped in v1.4.0. Voltaic Emitter, Precision Stance, Chordclaw Strike, the flamer servo-skull order and the base skull order validated 2026-12-03. Open: inject-ally skull order, Arc Grenade, Force Field, Precision Stance on the balanced preset. |

## September 2026 Nexus follow-ups

Source audit: engine `0f0cb459` (1.12.5). These are investigation/support tasks,
not shipped behavior changes.

| # | Scope | Next evidence |
|---|-------|---------------|
| 13 | Arbites charge report | Fresh mission log, versions, Break the Line build and settings; distinguish heuristic holds from nav rejection and failed execution. |
| 113 | Dedicated Skitarii support | Shipped in v1.4.0; remaining validation under "Validation open" above. |
| 114 | Servo-skull objective hacking | Implemented in v2.0 (`servo_skull_hack.lua`); needs a decoder-mission run. |
| 115 | Longer ranged engagements | Implemented in v2.0: the blocker was the `in_combat` utility roll (combat utility 0 at 30 m); `ranged_engagement_distance` floors it. |

## Design principles

1. **Don't break what works.** Vanilla bot combat (melee, shoot, revive, rescue, follow) must remain functional. Every change is additive.
2. **Per-ability, not per-class.** Trigger heuristics are per ability template, not per archetype. A Zealot with Dash needs different rules than a Zealot with Stealth.
3. **Precise triggers, eager usage.** Bots should use abilities frequently but only when the trigger conditions genuinely apply. Community consensus (VT2 and Darktide) strongly favors maximizing ability uptime — conservation frustrates players more than occasional misfires. Heuristics should be confident, not rare.
4. **Observable.** Debug logging traces every activation decision. If a bot does something wrong, the log should explain why.

## Research basis

Heuristics and feature ideas are sourced from:
- **VT2 Bot Improvements - Combat** (Grimalackt) — per-career threat thresholds, revive-with-ability, elite pinging, boss engagement, melee selection
- **VT2 Bot Improvements - Impulse Control** (Squatting-Bear) — ability suppression, anti-waste conditions
- **VT2 decompiled source** — 14-level BT, utility-based scoring, 90+ considerations, item management
- **Darktide community** (Fatshark forums, Steam, Reddit) — prioritized pain points
- **Darktide decompiled source** (v1.10.7) — untapped perception signals, blackboard data, cover system, formation logic
- **Per-class tactics docs** (`docs/classes/*-tactics.md`) — community-sourced USE WHEN / DON'T USE / proposed bot rules

See `docs/related-mods.md` for detailed mod analysis and `docs/classes/*-tactics.md` for per-ability heuristics.

## Milestone history

1. **M1 (v0.1.0):** Tier 1 + Tier 2 abilities activate in solo play. Published on Nexus.
2. **M2 (v0.2.0–v0.3.0):** Per-career threat heuristics + Tier 3 reliability + structured event logging.
3. **M3 (v0.4.0):** Ability quality + bot fixes — suppression, charge rescue, Psyker overcharge, revive protection, poxburster targeting, ADS fix, bot sprinting.
4. **M4 (v0.5.0):** Ability polish + weapon fixes — VFX/SFX bleed, melee/ranged meta_data, warp venting, staff charged fire (partial).
5. **M5 (v0.6.0):** Scope expansion — grenade/blitz, staff charged fire complete, bot pinging, daemonhost avoidance, distant special penalty.
6. **M5-batch2 (v0.7.0):** Grenade heuristics + Psyker blitz, ping anti-spam, hazard-aware abilities, boss engagement, healing deferral, player-tag response.
7. **v0.7.1:** P0/P1 stabilization — animation crash guard, ammo threshold, melee horde bias, Assail void throws, grenade misaim. 461 tests.

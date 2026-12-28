# Status Snapshot (December 28, 2026)

## Current work

### v2.3.0 (released 2026-12-28)

- Fixes the melee engage crash on hogtied rescues, seen working in game on 2026-12-28 (see
  [known-issues.md](known-issues.md)).
- `/bb_log` copies a log report for bug reports.

### v2.1.0 to v2.2.0 (released 2026-12-17 to 2026-12-22)

- Bot slots: the new slot value `random` is every slot's default. Each bot gets a built-in
  template no other bot has that mission; classes can repeat (`bot_profiles.lua` `_pick_random_template`).
  DMF keeps a saved slot value, so existing installs keep their old picks.
- New templates `cryptic_arc_grenade` (Arc Grenade), `cryptic_hack` (no blitz node, so the base
  servo skull hacks decoders, #114) and `dauntless_drone` (Auto-Broadcaster), 36 keys in all.
  All three have run in game since.
- Bot progression (#126): Bot level, Bot outfit and Bot gear replace the player-matching
  checkboxes and Bot weapon quality. Seen in game at a fixed level 5 on 2026-12-22.
- Performance: held abilities, the ammo policy and the mule pickup search no longer run every
  frame. The overall saving still needs played missions under the perf protocol; the first one
  measured 215.0 µs/bot/frame.
- Diagnostics: perf timing covers every BetterBots hook, engine wrap and `mod.update`
  without the hooked engine functions, so totals are not comparable with v2.0.0 and older; the
  acceptance bar was reset from the missions of 2026-12-21. Skill tracking and `bot_performance` (record v4, via
  `combat_stats.lua`) add avoidance, perfect and broken blocks, dodges started, hits and
  toughness taken by attack type, melee/ranged damage and kills, ammo used, coherency and
  disabled seconds, plus the bots' timed dodge and timed block outcomes; `bb-log perf
  --table combat` puts the player next to each bot template. An autopilot run on 2026-12-17
  exercised the bot counters and timed-dodge outcomes; timed-block counting and the player's
  own attack counters still need a played mission.

### December 2026: v2.0.0 (released 2026-12-16)

- All v2.0 slices are implemented with unit specs, and seven tower autopilot runs on
  2026-12-16 showed them in game (`validation-tracker.md`, Run 2026-12-16-tower-autopilot-v2.0).
  Not seen: #114 servo-skull hacking, the relic channel abort, the opt-in spare healing pickup,
  the shotpistol shield reload translation, the Sisters faith reserve and a chosen cover spot.
  `MOD_VERSION` is `"2.0.0"` (`BetterBots.lua`; `scripts/release.sh` refuses a tag that
  does not match it). Patch target: Darktide 1.14.3 (`darktide-source.json` 185d23f04).
- Rescue and support: hogtied ally rescue (#112, `hogtied_rescue_distance`), team-aware
  area placement and revive cover (#119, #86, `area_placement.lua`), pocketable ally use,
  com-wheel hand-over and spare healing (#24, #97), Skitarii servo-skull hacking (#114,
  `servo_skull_hack.lua`) and the servo-skull tag (off by default).
- Movement: friendly-zone move overrides (#120, `friendly_zones.lua`, zone seeking off by
  default), wider formation spacing (#117, `formation_spread_m`), cover seeking
  (`cover_seeking.lua`, off by default; vanilla cover is dead in 1.14.3).
- Combat: talent-aware ability rules, the Precision Stance idle toggle-off, the relic channel
  abort and the peril talent vent window (#38); grenade tactics (#80,
  `grenade_tactics.lua`); per-family ADS policy and burst fire (#41); the ranged engagement
  floor (#115, `ranged_engagement.lua`, off at the default 0 m); the 15-breed weakspot map
  with a static Crusher pin (#92); extended melee and ranged specials, parry and slab brace,
  Voidblast charged fire and the shotpistol shield reload translation (#33, #43).
- Sisters (#123): Syringe and Whip from either slot, the two-slot faith reserve, holy grenade
  range and crowd blocks, and the bot faith HUD sound fix (`sisters_abilities.lua`).
- Profiles: 17 new templates in `bot_profile_templates.lua` (33 keys in all) and
  user-authored profiles from `betterbots_profiles.json` (#84, `user_profiles.lua`,
  `/bb_profiles`).
- Diagnostics: `bot_performance` record v3 with `decision_blocks` and version stamps,
  `bb-log perf` / `scripts/bot_perf_report.py`, `bb-log warnings` (#125 follow-ups); 18
  new scenarios and `scripts/autopilot.sh --mission` / `--mission-end`.
- Not built: #22 utility scoring (converting the validated heuristics to spline utilities
  changes nothing a player sees and would void every in-game validation) and #28 Tertium
  replacement (per-slot profile selection already ships, Tertium4Or5 26.10.12 is patched
  upstream, and #84 covers custom builds).
- Released v2.0.0 on 2026-12-16; the release closed the v2.0.0 milestone and moved #114 to
  Validation. Open limits are item 10 under Medium severity in `docs/dev/known-issues.md`.
- The v2.0.0 release was re-cut on 2026-12-16 before the Nexus upload to include `e81f477`: a
  played `op_train` mission with cover seeking on crashed natively because vanilla `_find_cover`
  passes a nil spawn point group to `GwNavSpawnPoints.get_occluded_points` when the bot stands off
  every group; `cover_seeking.lua` now calls vanilla only when the group exists. The cold-boot
  check of that fix crashed again in async gwnav work with no Lua stack
  (`validation-tracker.md`, after the v2.0 runs), so cover seeking is marked experimental.
  On 2026-12-17 the likely cause was found in hazard avoidance's dodge ledge check, which
  queried the navmesh between gwnav's async kick and join; the check now joins first. Two
  autopilot `op_train` runs with the fix finished without a crash; a played mission is pending.

### December 2026: bot performance records (v1.7.0)

- Released v1.7.0 on 2026-12-12 (4aed7e1): per-bot performance records (#125, off by
  default), crates aimed at the floor so the first placement lands (#88, closed), the Psyker
  weapon switch held until Smite casts, the Stunstorm melee re-check at 3 m, chargeless blitz
  casts counted as spent, skill tracking limited to missions this client hosts, and the
  `cheer` scenario (#56, closed). Cold boot: runs 3 and 4 of
  `2026-12-12-tower-autopilot-release-fixes` (installed order, zero warnings). Hook
  registration did not change since v1.6.0, so the BetterBots-first and -last boots were
  skipped.

### December 2026: Sisters Novitiate bots (v1.6.0)

- Released v1.6.0 on 2026-12-11 (fc55c0e): Sister bots (#123, open for the rest), Sister weapon
  blesses, Arbites bots favoring their own Execution Order marks, smoke grenades kept for ranged
  pressure and ally aid, the latrine shovel attack waiting for the fold, and the meltagun host
  crash fix. The cold boot was run 3 of `2026-12-11-tower-autopilot-sisters` (installed order,
  zero warnings); the user waived the BetterBots-first and -last boots.
- Sisters Novitiate (`dauntless`, new in 1.14, #123): shipped in v1.6.0, first run in game on
  2026-12-11 (`2026-12-11-tower-autopilot-sisters`). Templates `dauntless_banner` (Wolfnacht's
  "SISTER FLAMEBEARER": banner + holy grenade) and `dauntless_prayer` (epiccole's "Pray on the
  Weak": prayer alone) are published Games Lantern builds from hadrons-blessing; `talent_slots`
  sets each ability node's slot. Prayer, banner and buff drone work from either slot (item
  fallback in the combat slot, grenade fallback in the blitz slot) with rules in
  `heuristics_sisters.lua`; the holy grenade works from the blitz slot with a rule in
  `heuristics_grenade.lua`. Bots place the banner and drone through the remote-player path of
  `ActionPlacePredictedUnit._place_unit`, since they have no camera. In the runs the banner,
  prayer, holy grenade, buff drone (on a temporary template), meltagun and the Stakethrower and
  blade blesses all fired. The first run crashed the host when a bot fired the meltagun;
  `9fbda44` fixes it. Open: the prayer never fired on the balanced preset, and on the testing
  preset one bot aimed 35 holy grenades at a distant grenadier without a throw. No template
  carries the drone, and the syringe and whip have no support yet. Checklist:
  `docs/dev/validation-tracker.md`, Active Scope 9.

### December 2026: Darktide 1.14 compatibility (v1.5.1)

- Released v1.5.1 on 2026-12-08 (8a42af4) after a Nexus report of a crash when bots met an
  enemy on 1.14. 1.14 replaced `SmartTagSystem:unit_tag()` with `unit_tag_ids()` and
  `tag_by_id()`, and BetterBots' target scoring still called the old method. Target scoring,
  pinging, smart-tag orders and companion tags now read each tag on a unit by ID. Built-in
  profiles build 1.14's `{ tier, choice }` node selections and add the archetype's base talents
  themselves, since the local parser no longer does.
- `engine_api_check.lua` now also checks calls on systems fetched from the extension manager; it
  missed the crash because target scoring gets the smart-tag system there. CI checks against the
  decompiled source pinned in `darktide-source.json` (1.14.2 since 2026-12-11; `patch-check`
  needed no change for it), and the Engine drift workflow runs `patch-check` against the newest
  source every hour.
- Validated in run `2026-12-08-tower-114-compat` (`docs/dev/validation-tracker.md`): cold boots
  with BetterBots first and last, then the installed order with updated mods, all with zero
  BetterBots warnings. The runs did not reach a Poxwalker Spewer, a human and a bot tagging the
  same enemy, or Expedition.

### December 2026: player adaptation and material pickup (v1.5.0)

- Shipped in v1.5.0; #121 material pickup and #122 player adaptation are closed.
- #121: bots pick up plasteel and diamantine near the team between fights
  (`material_pickup.lua`, `enable_material_pickup`, radius 20 m). In a played FullSolo
  mission on 2026-12-05 the bots collected 17 of the team's 29 material pickups and
  FullSolo paid +310 plasteel and +70 diamantine. Plain SoloPlay pays nothing, so there
  the pickups only raise the tactical overlay tally.
- #122: BetterBots profile bots (not Tertium-assigned player characters) take the local
  player's level and prune their talent build to the player's talent points, keeping the
  ability, blitz and aura nodes (`player_adaptation.lua`); weapons take the power and the
  blessing and perk count and rank of the player's weapon in the same slot; outfits follow
  a level tier (`outfit_tiers.lua`). All three are on by default and each has its own
  toggle. Skill tracking (`skill_adaptation.lua`, `skill_history.lua`, on by default)
  saves a per-mission score plus combat metrics (aim, melee, dodges, blocks, damage taken
  by type, special clear time) for the `/bb_skill` dashboard and the `/bb_skill_report`
  HTML report. The skill mode that changes bot reaction time (`match`/`compensate`) is off
  by default.
- Validated in played missions at level 8 and level 1 (`talents kept 8/30` and `1/30`),
  cold boots with BetterBots first and last, and the 2026-12-05 pre-release launches:
  clean cold boot in the installed 31-mod order, in-mission dashboard, `/bb_skill_report`
  handed to the desktop portal, dashboard in the hub (`live=false`). Details:
  `docs/dev/validation-tracker.md`, runs from `2026-12-05-tower-autopilot-player-adaptation`
  to `2026-12-05-tower-pre-release`.
- Fixed during validation: `Application.open_url_in_browser` ignores `file://` URLs under
  Proton, so `/bb_skill_report` opens the report with `start` (6d409a9). Untested on
  Windows, where `start` may flash a console window.
- Open, cause unknown: quitting to desktop sometimes hangs in native shutdown after Lua has
  finished ([FullSolo #10](https://github.com/hummat/FullSolo/issues/10); seen with and
  without long missions on 2026-12-05). The skill record is saved before that point.

### December 2026: Hive Scum, Skitarii and base-class profiles (v1.4.0)

- Tracked under #8 (Hive Scum, `broker`) and #113 (Skitarii, `cryptic`), both closed
  2026-12-22 (`validation-tracker.md`, Run 2026-12-22-tower-autopilot-validation-gaps).
- New bot templates: `broker_rage` (Rampage! + Chem Grenade), `broker_stimm` (Stimm Supply
  + Boom Bringer), `cryptic_discharge` and `cryptic_chordclaw` (both with the targeted
  servo-skull order). Desperado and Precision Stance have no template; BetterBots still
  drives both for player-made bot profiles.
- Validated in four tower autopilot runs (invulnerable, testing preset, spawned
  scenarios, zero BetterBots errors or warnings, clean cold boot): Desperado 9/9,
  Rampage! 9/9 and 8, Stimm Supply 10/10, 12/12 and 5/5, Blinder 5, Chem Grenade 2 and
  3, Boom Bringer 3 charges logged, Cartel Special self-use 3 of 5 attempts and a 63 s
  recharge from 24/30 Stimm Lab points, Voltaic Emitter 8 and 12, Precision Stance 5/5
  (temporary template), Chordclaw Strike 18/18, 16/16 and 10/10, flamer servo-skull
  order 1 and 4 aimed, released and consumed, base skull order 4. Skitarius bot names
  applied. Details: `docs/dev/validation-tracker.md`, runs
  `2026-12-03-tower-autopilot-dlc-classes` and `-3`.
- Fixes confirmed in run 3: Boom Bringer shots register as spent charges (e9eaede); the
  templates spend their Stimm Lab points, so the Cartel Special recharge scales
  (044d3f4); an orphaned skull-order aim is cancelled and the aim decal stays hidden
  from the host (0a74474). The see-through Hive Scum template torsos are fixed in
  524b751 (not called out in the run reports).
- Not seen in these runs, but validated on 2026-12-22: the inject-ally skull order, Arc
  Grenade, Force Field, and Stimm Supply and Precision Stance on the balanced preset.
- #114 servo-skull objective hacking was not supported in v1.4.0; v2.0 adds it (see above).
- Base-class templates rebased on Games Lantern builds for patch 1.13 (08820ff):
  `veteran`, `zealot`, `psyker`, `psyker_dome`, `ogryn` and `adamant_charge` follow
  a published build, and the new `zealot_chorus`, `psyker_shriek`, `ogryn_gunlugger`
  and `adamant_stance` add Chorus, Venting Shriek, Point-Blank Barrage and Castigator's
  Stance builds. `adamant_charge` now runs Lone Wolf without a Cyber-Mastiff. Each
  entry cites its source build and bot swaps in `bot_profile_templates.lua`; the
  per-key table is in `docs/bot/custom-profiles.md`. `adamant_drone` is retired: a
  saved choice loads `adamant_stance` (`RETIRED_PROFILE_CHOICES` in
  `bot_profiles.lua`), and the DMF menu shows it as "Unavailable" until the slot is
  picked again. All ten templates queued and consumed their combat ability in
  autopilot runs on 2026-12-03/04 (`docs/dev/validation-tracker.md`). The psyker run
  exposed a peril lock: force-sword specials pinned the Telekine Dome bot at 100%
  peril, where the critical-peril guard also dropped its blocks and swings, and it
  went down three times. Fixed in c86a9d0, with a skip log in b6250c4.

### November 2026: review fixes (v1.3.0)

- Full review of the mod against Darktide 1.13.4. Findings, what landed, the debug-log line to
  look for per fix, and per-ID status: `docs/dev/review-2026-11.md`.
- Largest change: combat abilities activate only through `ability_queue.lua`. The engine inlines
  `can_activate_ability` into the generated bot selector, so the condition replacement and the
  `BtBotActivateAbilityAction.enter` hook were dead for every ability except the Veteran ones,
  which bypassed every BetterBots gate. Both are deleted.
- `patch-check` now derives its hook anchors from the mod's hook calls and pins the vanilla
  Veteran `stance_pressed` input the new activation path relies on.
- Shipped in v1.3.0 after six Solo Play runs with BetterBots first and last in the load
  order (`docs/dev/validation-tracker.md`).

### Darktide 1.13 compatibility (v1.2.4)

- Tracked under #118. 1.13.0 removed the slot-switch inputs and
  `use_ability_charge`; item abilities (relic, force field, drone) and every item
  grenade/blitz stopped firing. Fixed in `5471574`, with the queued-input check in
  `engine_api_check.lua` (`ef227cd` adds single-quote literals after an Astra
  cross-model review). Five AirGPU runs on 1.13.2 confirmed the fix and found three
  more breaks, all fixed: the relic bot double-spent its charges (`02678e9`,
  unit-tested only, no two-charge relic bot in the later runs), built-in bot profiles
  failed to parse on the new talent table shape (`fcbdb61`), and item abilities timed
  out against a same-bot grenade throw (`02678e9`). Cold boot with BetterBots first
  and last, a mid-mission `Ctrl+Shift+R`, and `/bb_state` all passed. Details:
  `docs/dev/validation-tracker.md`.
- The 1.13.0 Mourningstar crash from the same Nexus report is unexplained and needs
  a log.

### September 3, 2026: Nexus report triage

- Repaired the visual-loadout patch-check anchor for engine `0f0cb459` (1.12.5),
  with red/green cases for a moved lookup and cross-function false matches. No
  gameplay code changed.
- Arbites charge report tracked under #13; current-session logs and settings are
  still needed. Historical charge validation does not resolve this new report.
- New work: #113 dedicated Skitarii support, #114 servo-skull objective hacking,
  and #115 ranged-engagement diagnosis before choosing a distance control.
- Four-person/DLC-profile question under #28 resolved from the supplied Tertium 7
  archive: uncheck the misleading **Enable 4 bots** option while leaving the mod
  enabled. Its count hook returns the upstream count and profile assignment stays
  active. Archive-hook smoke check passed; no in-game validation performed.

### Unreleased (after v1.1.1)
- **Hotfix pending**: smart-tag pickup routing and BetterBots pickup-order policy hooks now exit outside local SoloPlay before touching bot pickup state. The local-session guard consumes SoloPlay's `is_soloplay()` helper and Darktide's `Managers.multiplayer_session:host_type()` (`singleplay` / `singleplay_backend_session`), with `host_singleplay` only as a fallback because real SoloPlay mission logs can leave that game-mode flag false. This fixes a Nexus report where marking ammo in public/Havoc could call `Ammo.reserve_ammo_is_full` on a dedicated-server client husk visual-loadout extension that lacks `slot_configuration_by_type`, and also hardens the adjacent `BotOrder.pickup` hook against the same public-match leakage class.
- **Tag-follow-up pending**: latest SoloPlay validation showed ammo, stims, books, and crates working through smart-tags, while tagged medicae stations and `small_grenade` pickups still needed follow-up. Explicit `small_grenade` smart-tags now survive the later human-reserve scan without transferring tag permission to a different nearby grenade. Tagged medicae stations now become per-bot explicit station reservations, so the selected bot can keep the specific station after the short global tag window expires; once the bot passes medicae state checks and is within its engine interaction-distance radius, BetterBots opens the vanilla health-station interaction instead of refreshing the path again, and server-side `HealthStationInteraction.stop(result == "success")` now logs whether a bot heal was applied or the stop was a no-op, with precise health/corruption/charge deltas. Normal bot-health, human-priority, bot-priority, and Martyrdom guards still apply before station use.
- **Defense-in-depth**: `target_selection.slot_weight` now skips its `Ammo.current_slot_percentage("slot_secondary")` lookup when the unit lacks a player-side `visual_loadout_system` extension. The hook is unreachable for husks today (BotPerceptionExtension is `local_init`-only) but the guard removes the latent crash class so a future engine change cannot resurface it.

## What's shipped

### v1.1.1 (2026-05-03)
- **Hotfix**: hazard-prop hook crashed on dedicated-server clients (public/Havoc games) where `GroupSystem._bot_groups` is nil. Added `_is_server`/`_bot_groups` guard. Also fixed `healing_deferral` reading nonexistent `Side.valid_bot_units` — health station bot-priority deferral was dead code. Mock fidelity rule broadened to cover engine object fields and server-only initialization.

### v1.1.0 (2026-05-02)
- **Post-1.0 hardening**: daemonhost avoidance now detects passive and awake-but-not-aggroed daemonhosts through side lists plus the minion-spawn fallback, suppresses ranged/grenade/blitz/ability paths near them, and uses softer keepout steering so narrow passages remain usable.
- **Hazard movement safety**: fused barrels emit buffered AoE threats, AoE threat consumption is logged, and ledge safety blocks only dodge endpoints instead of ordinary stair/downhill movement.
- **Pickup and healing repairs**: explicit smart-tag pickup orders are materialized into mule pickup state, stale pickup refs are cleared before vanilla update, scarce healing stations prefer the bot/human that actually needs the charge most while preserving Martyrdom wounds, and an optional ping-only mode blocks bot health-station use until a human tags the station.
- **Release regression surface**: scenario library expansion, core regression checklist, and log cleanup for repeated daemonhost/charge-path diagnostics.
- **Validation**: latest release-candidate log `console-2026-05-02-16.44.02...` has zero BetterBots warnings/errors and shows daemonhost detection, soft/medium steering, ranged/grenade/ability suppression while passive, and normal combat only after aggro.

### v0.1.0 (2026-03-05)
- Tier 1 + Tier 2 ability activation for all 6 classes
- Tier 3 item-based abilities: zealot relic, force field, drone (initial implementation, later fixed to 100% in v0.3.0)
- Generic trigger: `enemies_in_proximity() > 0`
- Runtime diagnostics (condition/enter/charge trace hooks, debug logging)
- Published on Nexus Mods

### v0.2.0 (2026-03-06)
- **Refactored** into sub-modules: thin `heuristics.lua` dispatcher + split `heuristics_context.lua` / `heuristics_*.lua`, plus `meta_data.lua`, `item_fallback.lua`, `debug.lua` (#25/#26)
- **Per-career threat heuristics** (#2): 18 per-template heuristic functions (14 combat + 4 item)
- **Rich context**: `build_context()` reads health, toughness, peril, challenge_rating_sum, breed tags, ally state, super armor

### v0.3.0 (2026-03-07)
- **Tier 3 reliability** (#3): all testable item abilities at 100% consume rate
- **Structured event logging** (#29): opt-in JSONL event log with `bb-log events` analysis
- **Item heuristics**: per-ability rules for relic, force field, drone, stimm field
- **Safety guards**: revive/interaction protection (#20), ability suppression (#11), warp weapon peril block (#27)

### v0.4.0 (2026-03-08)
- **Poxburster targeting** (#34): removed `not_bot_target` breed flag, suppresses shots when poxburster is close to the bot (<5m) or any human player (<8m)
- **ADS fix for T5/T6 bots** (#35): inject default `bot_gestalts` (`killshot`/`linesman`) when profile omits them
- **Bot sprinting** (#36): sprint module with catch-up (>12m), rescue, traversal conditions + daemonhost safety
- **Charge/dash rescue aim** (#10): zealot dash, ogryn charge, and arbites charge aim toward disabled allies. 14 rescue activations confirmed in-game.
- **Unit tests**: 230 tests via busted (heuristics, meta_data, resolve_decision, event_log, sprint, melee_meta_data, ranged_meta_data)
- **Debug commands**: `/bb_state`, `/bb_decide`, `/bb_brain`

### v0.5.0 (2026-03-09)
- **VFX/SFX bleed fix** (#42): suppress bot ability VFX/SFX bleeding to human player
- **Smart melee attack selection** (#23): armor-aware `attack_meta_data` injection (66 templates)
- **Ranged fire fix** (#31): `attack_meta_data` injection for non-standard fire paths (36 templates patched)
- **Warp venting** (#30): `Overheat.slot_percentage` warp charge bridge + `should_vent_overheat` hysteresis fix + `reload→vent` translation
- **Staff charged fire** (#43, partial): `_may_fire()` hook + aim chain derivation. p4 trauma PASS in v0.5.0. Root cause for p2/p1: `find_aim_fire_input()` couldn't find chain-only fire actions (no `start_input`). Fix: `find_chain_target_action()` fallback scans `allowed_chain_actions` (dev/m5-batch1, commit 09e0f22). p2 flame PASS, p3/p4 PASS, p1 surge structural fix in place (no in-game evidence yet).

### v0.6.0 (2026-03-11)
- **Grenade/blitz throw** (#4): state machine for 19 grenade/blitz templates — wield→aim→throw→unwield for item-based, direct `grenade_ability_action` for ability-based (whistle). Profiles for standard/handleless/mine/knives/whistle/missile launcher.
- **Staff charged fire fix** (#43): all 4 force staves now fire charged attacks. `find_chain_target_action()` fallback for chain-only fire actions (p1 Voidstrike, p2 Purgatus).
- **Bot pinging** (#16): bots ping elites and specials for the human player.
- **Distant special penalty** (#19): melee target selection distance penalty discourages bots from chasing distant specials.
- **Daemonhost avoidance** (#17/#107): suppress bot combat and risky movement near non-aggroed daemonhosts. The current branch has several gates: daemonhost `stage` is authoritative when available for target-based suppression, offensive abilities plus close-range ranged checks bail out on daemonhost proximity, the central `weapon_action` queue blocks direct ranged/melee/grenade inputs when the current `target_enemy` is a non-aggroed daemonhost, charge/dash endpoint validation rejects launches into keepout, and movement safety softly biases bots away only inside a tighter movement radius capped below the action keepout. Mixed-target melee remains available so bots can defend themselves. The daemonhost proximity scan now uses the bot side's known enemy relation list plus the minion spawn manager's live minion list, with a minion-spawn fallback even when side lookup is missing, so passive/awake-but-not-aggroed daemonhosts can still suppress sprint, abilities, blitzes, charge/dash launches, and ranged fire into their keepout zone.
- **Unit tests**: 370 tests via busted.

## Current Tier Status

| Tier | Status | Notes |
|------|--------|-------|
| 1 | PASS (9/9) | Broker Focus/Rage, Skitarii Voltaic Emitter and Precision Stance validated 2026-12-03 (Precision Stance on a temporary template; its heuristic fired only through testing-preset overrides) |
| 2 | PASS (6/6 testable) | `adamant_shout` N/A (cut content) |
| 3 | PASS (5/5) | `zealot_relic`, `force_field`, `drone` all 100%. `broker_stimm_field` and `cryptic_chordclaw` validated 2026-12-03. |

## Evidence Source

- Latest analyzed log: `console-2026-12-08-12.35.48` (1.14 installed-order run, commit `8a42af4`)
- Full evidence matrix: `docs/dev/validation-tracker.md`
- Log timestamps are UTC, not local timezone

## M5 Batch Status (dev/m5-batch1)

In-game validation: 2026-03-11, commit 8cce4bd.

| Issue | Feature | Status | Evidence |
|-------|---------|--------|----------|
| #4 | Grenade throw | **PASS** | 7 charges consumed (krak + fire), 0 forced timeouts |
| #4 | Blitz: knives | **PASS** | 8+ charges consumed; wield timeout noise (quick_throw returns to previous slot before detection) |
| #4 | Blitz: whistle | **PASS** | 3/3 charge confirmed on fresh launch; `action_aim` starts, chains to `action_order_companion`. Previous hot-reload session failed — hot-reload resets component state. |
| #4 | Blitz: shock mine | **Untested** | Profile in place, no bot equipped with it yet |
| #4 | Grenade: ogryn cluster | **PASS** | 3 charges consumed with full wield→aim→throw→unwield cycle |
| #16 | Bot pinging | **PASS** | 4 ping events for elites across multiple bots |
| #17 | Daemonhost avoidance | **Closed** | Closed from `console-2026-05-02-14.33.58...`: BetterBots detected a passive `chaos_daemonhost` at `stage=1`, then awake-but-not-aggroed `stage=2`/`stage=4`, steered bots away inside the close movement radius, logged Mauler-to-DH range buckets, suppressed ranged fire at non-DH targets inside keepout, and held grenades/blitzes/abilities with `daemonhost_nearby_target`. |
| #19 | Distant special penalty | **PASS** | 30+ penalty events across 6 special breeds |
| #43 | Staff p1 Voidblast charged fire | **Re-validation pending** | Older `_may_fire swap` evidence proved only the validation seam, not the live release. The 2026-04-23 log still showed `forcestaff_p1_m1` entering `action_charge` and later falling back to plain `shoot_pressed` / `vent` with no `voidblast ...` confirmation. Current branch now keys the p1 fix stack off the live `weapon_action.current_action_name == "action_charge"` path; in-game proof is still pending. |
| #43 | Staff p2 Purgatus charged fire | **PASS** | `_may_fire swap: fire=shoot_pressed -> aim_fire=trigger_charge_flame` (post-hotreload, charge=4) |
| #43 | Staff p3 Surge / p4 Equinox charged fire | **PASS** | `_may_fire swap: fire=shoot_pressed -> aim_fire=shoot_charged` (same input for both; p4 confirmed v0.5.0, p3 structurally identical) |

## Known Blockers

1. **Hive Scum and Skitarii gaps**: see the December 2026 section above. The DLC no longer blocks validation.
2. **v2.0 gaps**: the parts the 2026-12-16 runs did not show are listed in the v2.0 section above.

## v0.7.0 (2026-03-12)

| Issue | Feature | Scope | Status |
|-------|---------|-------|--------|
| #40 | Tiered debug log levels | Replace checkbox with info/debug/trace dropdown; tag `_debug_log` calls by level | Implemented, validated in-game |
| #15 | Dodge suppression audit | Research whether dodge interrupts abilities | Closed as not-a-bug |
| #34 | Poxburster targeting fix | Add human-player proximity suppression (don't shoot poxbursters near human) | Implemented, validated in-game |
| #16 | Ping system redesign | Replace 2s cooldown with target tracking + distance escalation anti-spam | Implemented, validated in-game |
| #18 | Boss engagement refinement | Add "boss targeting this bot" self-defense exception to vanilla monster weight | Implemented, validated in-game |
| #48 | Player-tag smart-target response | Add a small score bonus for enemies tagged by a human player | Implemented, validated in-game |
| #21 | Hazard-aware abilities | USE defensive abilities (relic, shout) in hazards; suppress movement-locking stances | Implemented, validated in-game |
| #39 | Healing deferral | Bots defer health stations, med-crates, pickups to human players; emergency override at <25%; optional ping-only health-station use | Implemented, awaiting in-game trigger |
| #4 | Grenade heuristics + psyker blitz | Per-grenade heuristics (elite/horde/CC/mine/whistle); psyker Assail/Smite/Chain Lightning support | Implemented, validated in-game |

**Unit tests**: 418 tests via busted.

Archived implementation plan: `docs/superpowers/plans/2026-03-12-m5-batch2.md`

## P0/P1 Stabilization (dev/p0-p1-stabilization)

In-game validation: 2026-03-13, latest analyzed log `console-2026-03-13-13.21.23-06323070-33d6-49e5-9e07-a918eea1e556.log`.

| Issue | Feature | Status | Evidence |
|-------|---------|--------|----------|
| #50 | Arbites drone crash guard | **Closed** | Extended 4-Arbites stress run, repeated drone + whistle activations, 0 Lua errors |
| #51 | Ranged ammo threshold override | **Closed** | 270 "ranged permitted with lowered ammo gate" in standard-profile mission (2026-03-14) |
| #52 | Melee heavy-bias reduction | **Closed** | 0 heavies vs unarmored in horde across 2 sessions; all heavies vs armored targets |
| #61 | Assail smart-target seeding | **Closed** | 87 queued → 92 consumed, 0 aim_target=none, both zoom and shoot paths active |
| #62 | Grenade aim direction | **Closed** | 55 aimed releases all with real targets, 0 blind throws, 0 aim unavailable aborts |

**Unit tests**: 461 tests via busted.

All P0/P1 stabilization issues closed. Released as v0.7.1 (2026-03-14).

## v0.8.0 (2026-03-16)

| Issue | Feature | Status | Evidence |
|-------|---------|--------|----------|
| #57 | Toggle safety audit | **Closed** | `is_togglable = false`, singleton mutations not revertible |
| #6 | Settings control surface | **Closed** | Category gates (stances/charges/shouts/stealth/deployables/grenades), 4 behavior presets, feature toggles, veteran semantic stance/shout gate |
| #45 | Default class profiles | **Closed** | 4-class profiles (Veteran/Zealot/Psyker/Ogryn), hadrons-blessing weapon picks, per-class cosmetics, Tertium compat, `BotSynchronizerHost.add_bot` hook + 5 per-slot dropdowns |
| #63 | Talent enrichment + weapon blessings | **Closed** | ~30 talents per class, 2 T4 blessings + 1-2 T4 perks per weapon, bot-optimized build selection |
| #60 | Heuristic dispatch refactor | **Closed** | `fn(context)` signature simplification |
| #59 | Grenade fallback logging | **Closed** | Per-stage lifecycle events (queued/stage/complete/failed) |

**Unit tests**: 518 tests via busted.

## v0.9.0 — "Combat Awareness" (2026-04-02)

| Issue | Feature | Status | Evidence |
|-------|---------|--------|----------|
| #65 | **P0: non-veteran profiles CTD on 1.11.0** | **Closed** | Profile overwrite guard: `is_local_profile` + `_bb_resolved` + `set_profile` hook. Validated on 1.11.3. |
| #54 | Push poxbursters | **Closed** | Validated 2026-04-11 (run `2026-04-11-poxburster-push`): full chain `suppressed poxburster (too_close_to_bot)` → `poxburster in push range, keeping target` → `defend gate bypassed for poxburster target` → `pushing poxburster (bypassed outnumbered gate)` at 16:33:12.312–16:33:12.531. |
| #55 | Prioritize mastiff-pounced enemies | **Closed** | Original score boost shipped in v0.9.0. **Follow-up:** friendly mastiff pins are now explicitly de-prioritized on `dev/v0.9.1` (#69). |
| #53 | Rumbler VFX timing gap | **Closed** | Pre-call hook on loadout init. |
| #47 | Combat-aware engagement leash | **Closed** | Coherency-anchored leash: stickiness-limit extension, post-charge grace, under-attack/ranged-foray overrides. 700+ override events. |
| #39 | Healing deferral | **Closed** | Validated: 80+ health station deferral events. |
| #37 | Objective-aware ability activation | Deferred to v0.10.0 (P1) | Phased design (P1 thresholds → P2 dash-toward → P3 per-type) |

**Unit tests**: 579 tests via busted.

## v0.9.1 — Hotfix

User-reported regressions, behavior issues from Nexus feedback (2026-04-05/07), and bot profile overhaul.

| Issue | Feature | Severity | Status |
|-------|---------|----------|--------|
| #67 | hook_require clobbering (melee light + poxburster push) | **Closed** | April 7 logs showed the consolidated `bt_bot_melee_action` hook install plus repeated `melee choice ...` lines, which is enough to confirm the clobbering regression itself is fixed. |
| #68 | Veteran class swap with other mods + Tertium None yield fix | **Closed** | Validated in run `0`: external real profiles with `character_id` were preserved for bot slots 1-4. `profile.name` guard replaces `character_id`/`current_level` check so Tertium "None" slots pass vanilla profiles through. |
| #73 | Exception-safe shared state mutation in hooks | **Closed** | Defensive failure-path hardening. Tests pass; no restore-after-error log fired in the April 7 runs, but keeping this open for a vanilla throw repro is unnecessary. |
| #69 | Mastiff-pinned target fixation | **Closed** | Validated in run `0`: friendly companion-pin penalties fired in both melee and ranged scoring |
| #70 | Arbites whistle ignores dog position | **Closed** | Requires a live companion with known position before queuing; missing companion position logs a distinct rule, and dog-centered pressure approves detonation for 5+ enemies, 3+ elites/specials, or any monster in the 5m effect radius |
| #71 | Ogryn grenade mid-horde | **Closed** | April 7 event log shows `grenade_ogryn_frag_block_melee_range` below 4m and `grenade_ogryn_frag_horde` approvals only above 4m. That is the requested fix. |
| #72 | Configurable ammo policy | **Closed** | April 7 logs exercised both the lowered ranged fire gate and the pickup gate in runtime under different threshold settings. |
| — | Bot build overhaul | **Closed** | All 4 class profiles were redesigned and then retuned again from live `/build_dump` exports. Current defaults: Veteran = VoC + Focus Target + power sword + plasma gun; Zealot = Redoubled Zeal + Martyrdom + thunder hammer + boltgun; Psyker = Scrier's Gaze + Disrupt Destiny + force greatsword + recon lasgun; Ogryn = Loyal Protector + Heavy Hitter + latrine shovel + kickback. The shipped profile source authors runtime weapon perks/blessings and dumped curio packages for both downstream consumers and runtime equip. In-game loading of the older lineup was confirmed; the 2026-05-02 dump-based non-veteran lineup still needs a full mission validation pass. |

**Unit tests**: 632 tests via busted.

### v1.0.0 (2026-04-24)
- **Terminal release**: 6-sprint plan covering talent-aware heuristics, navmesh charge validation, melee/ranged weapon specials, pocketable carry/deploy, com-wheel response, smart-tag item pickup, team coordination, and metadata hardening.
- All Sprint 1-6 issues closed. 1324 tests via busted.
- Perf benchmark protocol: median <= 125 us/bot/frame, no single run > 140.
- See `docs/dev/roadmap.md` v1.0.0 section for the full sprint-by-sprint history.

## Post-v1.0 validation (closed 2026-05-02)

All post-v1.0 validation items are closed with live evidence:

- `#108` rescue priority — closed from `console-2026-04-29-17.10.48...`; later hardened so the forced nearest-bot path covers netted bot allies and disabler-target rescues while keeping humans ahead of bots. This does not cover respawned/hogtied allies: Darktide filters them out of `valid_player_units` before the BetterBots selector runs.
- `#17` daemonhost avoidance — closed from `console-2026-05-02-14.33.58...`
- `#106` perf cap — closed from April 29 runs (median 95.7 us/bot/frame)
- `#100` scenario harness — closed from April 29 live scenario rows
- `#107` barrel/hazard avoidance — closed from `console-2026-05-02-14.33.58...`
- `#96` smart-tag item bridge — closed from `console-2026-05-02-14.33.58...`

## Open post-1.0 issues

- **Post-1.0 "Intelligence Architecture" (milestone `Architecture backlog`)**: #80, #84 and #86 are implemented in v2.0 and validated in the 2026-12-16 runs; #22 and #28 were decided against (see the v2.0 section).
- **Broad-scope cuts** (scope-exited under parent issues): v2.0 covers the ally pocketable part of #24, the extended specials of #33, ADS and burst fire of #41 and the static Crusher pin of #92; the dropped specials (flashlights, forcestaff stab, `ogryn_gauntlet`, transonic sword stance, stub pistol twirl, needle pistol chem cycle) stay out.
- **`needs-testing`**: none open. #8, #101, #113 and #114 closed 2026-12-22, #13 closed 2026-12-16 on balanced-preset Ogryn charges (`validation-tracker.md`, Run 2026-12-12-tower-autopilot-release-fixes).
- **Closed from focused non-game evidence**: #98 sparse metadata hardening, because the acceptance criteria are boundary guards plus sparse-shape regressions rather than a naturally reproducible gameplay trigger.

See `docs/dev/roadmap.md` for the milestone plan (v2.0, Validation, Architecture backlog) and batch details.

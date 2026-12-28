# In-Game Validation Tracker

## Purpose

Track manual Darktide validation runs with consistent evidence so issue decisions are based on logs, not memory.

## Active Scope

1. Tier 1 ability validation (baseline)
2. Tier 2 ability validation (`#1`)
3. Tier 3 item-ability fallback validation (`#3`)
4. Regression sanity checks (revive/rescue/navigation/basic combat)
5. Open `needs-testing` issues: #8, #101
6. v1.2.3 Ogryn animation-slot regression: the forced `slot_unarmed` release has not fired in any run (v1.3.0, v1.5.0 and v1.5.1 cold-booted cleanly with BetterBots first and last). Exercise a Rock/grenade Ogryn with Gunlugger stance and a Poxburster catapult; require zero `animation_event failed`, `airtime_bwd`, `mid_reload_finished`, Lua errors, or crash lines
7. DLC classes shipped in v1.4.0 (#8 Hive Scum, #113 Skitarii): an inject-ally servo-skull order (needs a downed ally), Arc Grenade and Force Field (in no template), and Stimm Supply and Precision Stance on the balanced preset (every in-game cast so far was a testing-preset override). #114 objective hacking is not supported.

Expected v1.2.3 coordination markers when the collision paths occur:

- `fallback ability blocked: grenade sequence active for <grenade>`
- `released weapon lock for forced slot_unarmed during <ability>` when a catapult, ledge, or disabled state interrupts an owned ability/grenade slot
- `released grenade weapon lock for interaction during <grenade>` when an interaction starts during an active grenade sequence
- normal grenade and combat-ability activation after the conflicting sequence finishes

8. v1.2.4 Darktide 1.13 slot-switch fix (#118): cold boot on 1.13.x with a Zealot relic (Chorus) bot, a Psyker force-field or Arbites drone bot, and an item-grenade bot (frag/krak/fire/Rock); Zealot knives and Broker flash when available. Expected markers per ability:

- `fallback item queued <ability> input=wield raw_input=combat_ability_pressed (wield slot_combat_ability)`, then the profile's start input, then `charge consumed for <ability>`
- `grenade queued wield for <grenade>`, then `grenade wield confirmed, waiting for aim` (or `grenade auto-fire complete without stable grenade slot` for knives/flash), then `grenade charge consumed for <grenade>`
- `/bb_state` prints `cd=x/y` for a bot on cooldown without a Lua error
- zero `Could not find matching input_sequence for queued action_input "combat_ability"` / `"grenade_ability"` engine lines, and zero `blocked weapon switch while keeping <grenade> sequence (raw_input=grenade_ability_pressed)`
- the item bot returns to its weapon after each relic channel, force-field placement, and drone release (no stuck `slot_combat_ability`)
- a grenade or blitz interrupted mid-sequence (stagger, catapult, ledge) resets cleanly; Assail, Smite, and Chain Lightning sequences still end without a stuck grenade lock
- team cooldown still staggers same-category abilities (`suppressed <template> (<reason>)` or rule `team_cooldown_suppressed` after another bot's `charge consumed`)
- after `Ctrl+Shift+R`, the `consume_ability_usage_cost` hook still fires (`charge consumed` lines resume, zero rehook warnings in `bb-log warnings`)

9. Sisters Novitiate (#123, new in 1.14): the 2026-12-11 runs covered the banner, the prayer (testing preset only), the holy grenade, the buff drone (on a temporary template), the meltagun, Stakethrower blesses from the hip and aimed, and a blade bless. Still open:

- `dauntless_prayer_*` rules on the balanced preset: the prayer bot never prayed in a balanced run with an invulnerable player
- a holy grenade stall on the testing preset: a banner bot ran wield, `aim_hold` and `aim_released` 35 times at one grenadier 25 to 29 m away without a throw, and the stuck sequence blocked the banner for four minutes. The timeout line now names the weapon action (`grenade forced unwield_to_previous on timeout (component=weapon_action, template=holy_grenade, action=<action>)`), so the next stall shows whether the aim never started or the engine refused the release
- a faith UI sound on the human's side when a bot spends faith and can still cast: `ActionBase._consume_ability_usage_cost` plays it on any non-dedicated host for a `dauntless` caster (`action_base.lua:166-175`)

10. v2.0 batch (`dev/v2.0`). Four autopilot runs cover the 17 new templates and one custom profile. Pass `--bb-set enable_adapt_player_level=false --bb-set enable_adapt_player_gear=false --bb-set enable_bot_performance_tracking=true` so the builds keep their talents and gear and the run records bot stats. Each run must log `BetterBots loaded`, show zero `[ERROR]`, `lua error`, `CRASH` or rehook lines, and leave `bb-log warnings` empty.

| Run | Command flags | Bots | Scenarios (interval 60 s) |
|---|---|---|---|
| A | `--load-order first --preset balanced` (mortal host) | veteran_infiltrate, adamant_nuncio, broker_adrenaline, psyker_assail, dauntless_syringe | down_ally, hogtie_ally, net_ally, wounded_ally_stim, medcrate_deployed, medical_crate_carry, request_health, grenade_cluster, fight_then_calm |
| B | `--load-order last --preset testing --invulnerable` | veteran_executioner, zealot_shroudfield, ogryn_carapace, cryptic_precision, dauntless_whip | close_horde, crusher_close, monster_alive, bulwark_pack, ranged_mix, distant_grenadier, fight_then_calm |
| C | `--preset balanced --invulnerable --bb-set enable_zone_seeking=true --bb-set enable_cover_seeking=true --bb-set formation_spread_m=5 --bb-set ranged_engagement_distance=40` | veteran_smoke, psyker_voidblast, adamant_grenade, broker_vulture, psyker_dome | zone_idle, down_ally, ranged_mix, distant_grenadier, grenade_cluster, monster_alive, crusher_close, close_horde |
| D | `--preset balanced --invulnerable`, `betterbots_profiles.json` from the hadrons-blessing exporter (`05-zealot-meta-havoc40`) | user_zealot_meta_havoc40, psyker_smite, ogryn_indomitable, broker_desperado, dauntless_banner | ammo_refill_knives, close_horde, bulwark_pack, crusher_close, monster_alive, ranged_mix, grenade_cluster, distant_grenadier, request_health |

Expected markers (each needs at least one hit in the run that covers it):

- Templates: every bot spawns with its template weapons, and the profile parse produces no `profile parse failed` line. Run D logs `loaded 1 custom bot profiles` and `bot slot 1 uses custom profile`.
- #112 hogtied rescue (A): `rescue priority assigned ... need_type=hogtied`, then `rescue interaction started`.
- #119/#86 placement (A, C): `area placement <ability> mode=`, `revive cover: ... cast` around a revive in `down_ally`.
- #97 knife refill (D): `grenade refill from ammo pickup` after `ammo_refill_knives`.
- #24/#97 healing (A, D): `pocketable ally use completed` in `wounded_ally_stim`, `medical crate permitted` or `medical crate reached` in `medcrate_deployed`, and `pocketable handed over` after `request_health`. `request_health` drops its own crate beside the player: in run A the crate from `medical_crate_carry` was already placed when the request came, so nothing was handed over.
- #38 talent rules (all): `talent rule <rule> (talent=..., activate=...)` lines for the class keystones; Precision Stance toggles off after `fight_then_calm` (B).
- #41/#115/#92 ranged (B, C, D): ADS policy and burst lines from `logging.md` in `ranged_mix` and `distant_grenadier`; no burst fire at a monster.
- #33/#43 weapon specials (B, D): `ranged special <windup|queued|released>`, a parry or defense special against crushers, and a Voidblast charged shot (C).
- #80 grenade tactics (A, C, D): `grenade tactics commit` in `grenade_cluster`; `held ... team overlap` when two bots aim at one pack.
- #120/#117 zones and spacing (C): `friendly zone detected:`, then `zone follow entered dome` in `zone_idle`; `formation spread` only with `formation_spread_m` above 3.
- Cover seeking (C): `cover fallback chosen` or `cover kept vanilla spawn point` in `ranged_mix` or `distant_grenadier`; zero cover lines in runs without the setting.
- #123 Sisters (A, B, D): the syringe bot injects an ally (`dauntless` syringe lines), the whip bot whips a crowd, the banner bot keeps its faith reserve, and no holy grenade stall (no repeated `aim_hold`/`aim_released` without a throw).
- Records: `bb-log perf` reads the run's record (version 3, `decision_blocks` present).
- Cold boot: A with BetterBots first and B with BetterBots last cover the release check for this release's hook changes.

Not reachable by autopilot: #114 objective hacking needs `cryptic_servo_skull_order`, which no published build takes and so no template carries, and the devkit's `run_through` solves decoders itself. Hacking stays unvalidated in game unless a human plays a decoder mission with a custom Skitarii profile.

11. Bots as teammates (`bot_teammates.lua`). Run 2026-12-17-tower-fullsolo-mortis-boons covered the Mortis Trials family choice and the wave 1 boons. Still open:

- capture zones: no run has reached one yet. The Mortis Trials void and rooftop islands have zone objectives that the level flow starts (`psykhanium_objective_template.lua:283-304`); the run above drew `island_machine` and quit after wave 1. `cm_archives` ends in the zone objective `objective_cm_archives_control_end_event` (`cm_archives_objective_template.lua:70`), and the devkit's `run_through` holds the player in an active capture zone (`autopilot.lua:2412-2431`); the level data, not the Lua, decides whether that zone is a capture zone. Expect `capture zone <objective> counts <n> players (<b> bots, needed <m>)` when bots step in, a HUD counter that includes them, and a faster fill.
- legendary boons for bots at waves 3, 6 and 9 (`hordes_mode_settings.lua:12-16`): expect `mortis boons: <bot> got <buff>` for each bot and no bot choice card on the human's screen.
- a bot that dies and respawns during a trial gets its boons back.

**v1.2.4 #118 candidate (2026-10-11)**: branch `fix/118-slot-wield-input`, commit
`78a6fda4a864a4f588699f7bcdbb8ed9d2c5060e`; `BetterBots.zip` SHA-256
`9c9b3db0928da3a3d0330338d31615407bac33778ee8e8c13870fe42844bfc31`.
`make check-ci` passed. Staged for AirGPU as `~/transfer/BetterBots.zip`. The
local-only game-root bundle `BetterBots-airgpu-118-bundle.zip` (SHA-256
`aba6b7bbaa04069330a79d739a19a875098862aa9185f83e173fac02707093c8`) contains the
Nexus downloads of DML 26.06.24, DMF 26.08.19, and SoloPlay 2.6.10, plus
Tertium 7 (Nexus file 5878) with the
local personality/archetype nil-guard, and this BetterBots build, loaded
BetterBots first.

The 2026-10-11 AirGPU runs on Darktide 1.13.2 confirmed the slot-switch fix. Both
ran with FullSoloProbe loaded alongside. Run 1 (`console-2026-10-11-15.47.52`,
BetterBots second after FullSoloProbe) logged drone 3/3, force field 2/2, frag 1/1,
plus working whistle and shout; two wield timeouts recovered on the next attempt.
Run 2 (`console-2026-10-11-16.09.18`, BetterBots last) logged Ogryn Rock 5/5, Zealot
knives 1/1 through `auto-fire complete without stable grenade slot`, and drone 2/2.
Neither run had a BetterBots Lua error. They found two bugs:

- The relic bot spent both charges in a row. 1.13 cut `action_zealot_channel`
  to 3.67 s, below the `channel` profile's 5.6 s unwield delay, so BetterBots' lock
  turned the engine's `wield_previous` back into `slot_combat_ability`, and the
  relic template re-channels on wield while a charge remains. The lock now lets go
  once the charge is spent.
- Every built-in profile failed `parse_profile` with `player_talents.lua:42: attempt
  to index local 'talent_data' (a number value)`; the logs show Zealot, Psyker, and Ogryn.
  1.13 stores talents as `{ tier, target_slot, node_name }`; `bot_profiles.lua` now
  builds that shape from the archetype talent tree.

The runs did not cover `/bb_state`, `Ctrl+Shift+R` mid-mission, or Broker flash (no
DLC). Tertium logs `generate_random_name` as a missing hook target because 1.13
removed `ProfileUtils.generate_random_name`; only Tertium's bot names depend on it.

**v1.2.4 #118 follow-up build (2026-10-11)**: commit `78a6fda` plus the uncommitted
relic and talent fixes; `BetterBots.zip` SHA-256
`b9fb136868a5d8d955227d3d21a518af87d0bb23c68944fd8989c56bf82f04f1`. `make check-ci`
passed with 1750 tests, and an Astra cross-model review found no defects. Installed on
AirGPU in place of the earlier build (kept as `mods\BetterBots.prev-118a`), load order
FullSoloProbe, SoloPlay, Tertium4Or5, BetterBots.

Run 3 on this build (`console-2026-10-11-16.38.31`) passed the talent fix. The Zealot,
Psyker, and Ogryn built-in profiles resolved with no `profile parse failed` line. The built-in Zealot
(Heinrike) spawned with thunder hammer and bolter, dashed 3 times, and threw Flame
grenades twice, so the template blitz kept the base Shock grenade out. `/bb_state` ran
twice without an error and printed `cd=36.97/52.80` for the relic bot on cooldown. The
relic bot (Leatha, a Tertium character) channelled twice, 88 s apart, one charge each.
Both times it went back to `slot_primary` about 3.7 s after the channel, with no
`redirected wield_slot` line. Leatha has one relic charge (`charges=0/1`), so the run
could not reach the re-channel itself. The run 2 bot spent two charges 4.2 s apart
after a redirect at the 3.67 s channel end, so it had at least two. `Ctrl+Shift+R` was
not exercised (one `BetterBots loaded` line).

Run 4 (`console-2026-10-11-16.49.49`, load order SoloPlay, Tertium4Or5, BetterBots,
no FullSoloProbe, DMF Developer Mode on) passed the hot reload. `Ctrl+Shift+R` at
16:55:13 logged `Mods reloaded.` and a second `BetterBots loaded`; the relic bot's
`charge consumed` fired 20 s later, and `bb-log warnings` stayed empty. The only error
lines are Tertium's `generate_random_name` hook, once per load. Force field went 1/1
(place, then `unwield_to_previous`) and `/bb_state` printed six bots without an error.
The relic bot (Severa) again had one charge (`charges=0/1`). Its first two attempts
ended in `wield timeout` because the same bot started a Zealot knives throw in the same
frame (16:53:32.697 relic, 32.698 knives) and again 0.2 s into the next knives throw;
the third attempt at 16:53:46 channelled. Item abilities skipped the `grenade sequence
active` gate, and the grenade's `combat ability active` gate ignored an item still in
`waiting_wield`. Both gates now cover that gap.

**v1.2.4 #118 build 3 (2026-10-11)**: the follow-up build plus the item/grenade gate
fix; `BetterBots.zip` SHA-256
`04a9baacbf9ffbb9ee1a43bf603159c06a86f431f9f46c4c03a9bead79cc9246`. `make check`
passed with 1752 tests. Installed on AirGPU (previous build kept as
`mods\BetterBots.prev-118b`), load order BetterBots, SoloPlay, Tertium4Or5, the first
BetterBots-first boot of a v1.2.4 build.

Run 5 on build 3 (`console-2026-10-11-17.03.30`, cold boot, BetterBots loaded first)
passed. Zero `wield timeout` lines, zero BetterBots warnings, and the only error line is
Tertium's `generate_random_name`. The relic bot (Liari, `charges=0/1`) went 4 wields, 4
channels, 4 consumes, one charge each, and returned to its weapon after every channel.
Both new gates fired: `fallback item blocked zealot_relic (grenade sequence active for
zealot_throwing_knives)` 14 times, then the relic went through once the throw ended,
and `grenade blocked: combat ability active` fired in the same frame as each relic wield.
Force field went 2/2, knives 14, and `/bb_state` printed six bots twice without an error.
One force field attempt was skipped while the bot held `unarmed` and retried. The relic
double-spend still has no live repro, since no bot in runs 3 to 5 had two relic charges.

**v1.2.3 hardening candidate (2026-07-25)**: based on commit
`60fe30c715254360500f4aec45fed6da3589ac54` plus the reviewed, uncommitted
animation and interaction guards. `BetterBots.zip` SHA-256:
`d64bf05329eb970edcad0b0c506d47c25892fb734206d92c7b337771c891d76c`.
`make check-ci` passed with 1718 tests. This checksum identifies the exact runtime
artifact; replace the base-commit wording after the changes are committed.

**v1.2.3 candidate (2026-07-24)**: commit
`60fe30c715254360500f4aec45fed6da3589ac54`; `BetterBots.zip` SHA-256
`e1aa09180ed7263cc568db3f8431bad90a3e5e5e85a25f467aa3e4ec898dcb72`.
The local-only game-root bundle
`BetterBots-airgpu-v1.2.3-test.zip` has SHA-256
`ea0dcdbd1c5fd31e4639cd2fb45c56b4bf9e6982c2f7eb3684726ad8a6429319`
and starts with BetterBots first in the user-mod order. `make check-ci`, archive
integrity, and the staged Tertium Lua load check passed. The BetterBots-first cold
boot ran on 2026-07-24 with zero errors but could not exercise either reported crash
path, because the Ogryn bot used the built-in profile template (Loyal Protector +
frag bomb) instead of Point-Blank Barrage + Big Friendly Rock. Both cold-boot runs
therefore remain outstanding and the release gate is still closed.

To reach the reported paths, assign a real Ogryn character to a bot slot through the
Tertium `character_N` dropdown and give that character `ogryn_special_ammo`
(Point-Blank Barrage), `ogryn_grenade_friend_rock` (Big Friendly Rock), and a
reload-heavy ranged weapon. BetterBots preserves any bot profile that carries a
backend `name`, so its own slot template no longer applies to that bot.

The 2026-07-25 runs did this and cleared the stance/grenade collision twice. Two
gaps remain: the BetterBots-last cold boot, and the forced `slot_unarmed` release.

Catapults are a poor way to reach the release. The window is only the ~0.8 s a bot
spends holding `slot_grenade_ability` between `grenade queued wield` and `grenade
releasing`, and lining a Poxburster detonation up with it is chance. Interactions
provide a repeatable target: `player_character_state_interacting.lua:88` wields
`slot_unarmed` for most interactions and `slot_device` for four templates. The
grenade lock now yields while `interaction.target_unit` is set and prints `released
grenade weapon lock for interaction during <grenade>`. Force the overlap by getting
downed while the Ogryn bots throw Rocks under horde pressure, so a bot begins a
revive inside the throw window.

## Completed validation queues

**v1.2.2 release-candidate validation (2026-06-27)**: airgpu Windows 11 cold-launch run with the staged full test bundle confirmed the v1.2.2 pocketable safe-hook fix under SoloPlay + Tertium setup. The copied log `console-2026-06-27-15.03.17-28b4576c-7ef4-4e68-94a3-7db109049ce4.log` has `BetterBots loaded`, zero `safe_hook`, zero `bad argument #1 to '__index'`, zero `pocketable_pickup.lua:110`, zero `[MOD][BetterBots][ERROR]`, and zero `Script Error` matches. `pocketable_pickup` ran `28584` calls (`202 ms total`) and the run logged `assigned proactive mule pickup for syringe_power_boost_pocketable` followed by `mule pickup success: syringe_power_boost_pocketable (bot=2)`.
The recovered AirGPU, Moonlight, RDP transfer, and log-return procedure is now
documented in `docs/dev/remote-validation.md`.

**v1.0.0 validation (Sprints 1-6)**: all sprint validation items are closed. See `docs/dev/status.md` for per-issue evidence.

**Post-v1.0 validation (2026-04-29 / 2026-05-02)**: #17, #96, #100, #106, #107, #108 all closed with live log evidence. See `docs/dev/status.md` "Post-v1.0 validation" section.

**Focused non-game closure (2026-05-03)**: #98 closed from targeted sparse-metadata regression evidence (`melee_meta_data_spec.lua`, `melee_attack_choice_spec.lua`, `ranged_meta_data_spec.lua`) because the issue is about malformed engine/template boundary behavior rather than an in-game validation trigger.

**Recent-log evidence sweep (2026-05-03)**: May 2-3 console logs narrow #97 substantially but do not close it. Evidence found:
- tiny ammo top-off: `console-2026-05-02-14.33.58...` has `ammo pickup success: small_clip (bot=4, ammo=98%->102%)`; `console-2026-05-02-13.41.45...` has `small_clip (bot=2, ammo=98%->110%)`; `console-2026-05-02-15.49.21...` has `large_clip (bot=4, ammo=96%->100%)` and `small_clip (bot=3, ammo=93%->100%)`.
- world grenade pickup: `console-2026-05-02-13.41.45...` has `grenade pickup success: small_grenade (bot=5, charges=2->4/4)` and `(bot=2, charges=2->3/3)`; `console-2026-05-02-15.49.21...` has `(bot=5, charges=1->4/4)`; `console-2026-05-02-16.07.32...` has `(bot=5, charges=3->4/4)`.
- medicae practical use: latest log shows `health station permitted: humans above reserve and bot not full`, then `shield (health_station) dist=2.6`, then `deferred health station because bot is already full`.
- remaining #97 gaps: no `health_deployable` / medical-crate use completion marker found, and no clear ammo-driven grenade-refill-via-ammo-pickup marker. No May 1 console logs were present in the log directory.

**Latest-run combat policy notes (2026-05-03)**: `console-2026-05-03-18.52.16...` keeps several interpretation notes from being rediscovered later:
- Brain Burst uses the internal weapon/template name `psyker_smite`; frequent `grenade held psyker_smite` rows are mostly manual Brain Burst evaluation/holds, not proof of the `psyker_smite_on_hit` passive proc firing. The build did exercise the proc-cover suppression (`grenade_smite_block_proc_cover`) as well as melee/peril safety blocks (`grenade_smite_block_melee_range`, `grenade_smite_block_melee_pressure`, `grenade_smite_block_peril`). One manual Brain Burst attempt queued late (`19:04:17 grenade queued wield ... rule=grenade_smite_priority_target`, then `charge_power_sticky`) but lost the target before completion.
- Manual Brain Burst is distance/pressure guarded by `SMITE_THRESHOLDS` and currently blocks at `context.peril_pct >= 0.85` in `heuristics_grenade.lua`, separate from the configurable shared warp weapon threshold default of 99%. Treat that as a tuning caveat, not a regression from this run.
- Melee light/heavy/special selection looked coherent in the log: light attacks were chosen into unarmored packs/hordes, heavy attacks appeared for armored/high-value cases, and direct `special_action` queue evidence exists for force sword (`18:55:51.676 forcesword_2h_p1_m1 action=special_action`) and thunder hammer (`19:03:50.967 thunderhammer_2h_p1_m1 action=special_action`), with repeated power sword preludes. Thunder hammer also logged `melee special prelude queued before heavy_attack` in high-value/armor windows (`19:01:35`, `19:01:43`, `19:01:46`), but the latest log does not prove a full uninterrupted powered-heavy hit landed. For 2H force sword, code only proves `num_special_charges >= 10`; the log does not distinguish a full 20-charge release.

## Run Entry Template

Use one block per in-game session:

```text
Run ID:
Date (local):
Date (UTC):
Git commit:
Log file:
Bot lineup / abilities:
Map + difficulty:

Tier 2 evidence:
- <ability_template>: PASS/FAIL/UNKNOWN
  - visual: yes/no
  - charge consumed log: yes/no
  - key lines / timestamps:

Tier 3 evidence:
- <ability_template>: PASS/FAIL/UNKNOWN
  - visual: yes/no
  - charge consumed log: yes/no
  - blocked-switch / retry logs seen: yes/no
  - key lines / timestamps:

Regression checks:
- fresh launch / startup load: PASS/FAIL/UNKNOWN
- second mission without restart: PASS/FAIL/UNKNOWN
- duplicate startup spam: yes/no
- template/item/grenade smoke all observed: yes/no
- revive/rescue: PASS/FAIL/UNKNOWN
- navigation/pathing: PASS/FAIL/UNKNOWN
- basic combat loop: PASS/FAIL/UNKNOWN
- Lua errors: yes/no (+ first traceback line if yes)

Conclusion:
- promote issue state / next fix target:
```

## Recorded Runs

### Run 2026-12-28-tower-autopilot-hogtied-segment-guard

Tower, working tree on `9fd0ada` with the `_allow_engage` main-path guard, `scripts/autopilot.sh
--bots zealot,ogryn,veteran --bb-set enable_debug_logs=debug --invulnerable --interval 8
--duration 180`, scenarios crusher_pack, close_horde and hogtie_ally mixed so that a bot fights on
its way to a hogtied ally. Cold boot, installed load order without FullSoloOffline and
FullSoloControl. Log: `console-2026-12-28-07.28.29-08be8428-fcee-4263-b9db-1548287dda00.log`.

- `engage check skipped main-path segments: none for bot4 or bot2` nine times between 07:29:49 and
  07:30:06, while bot4 fought next to the hogtied bot2, and once for `bot2 or player1` right after
  the rescue. Unguarded, vanilla compares that missing segment, the reported error, unless the bot is
  already too far from its follow position (`bt_bot_melee_action.lua:688-702`).
- Four hogties of bot2 ended in three rescues (`rescue interaction succeeded`). The second hogtie
  came before the first rescue had finished.
- No Lua error, crash, rehook or BetterBots warning line; the log ends with `[Log end]`.
- The build without the guard was not run, so the crash itself was not reproduced.

### Run 2026-12-22-tower-played-v2.2.0

Played mission on `d7a58d8` before the v2.2.0 release, FullSolo offline, level 11 character,
default Bot Progression settings, random slots (psyker_voidblast, zealot, ogryn_gunlugger).
Log: `console-2026-12-22-19.02.19*.log`, ended with `[Log end]`, no Lua error, crash or BetterBots
warning. The user reported that everything seemed to work.

- All three bots resolved at `bot level 11 (player)` with 11 talents and the mid outfit.
- Perf: 215.0 µs/bot/frame over 143673 bot frames, with 755 debug lines in the log. That is under the
  275 single-run limit and inside the 187.0 to 272.1 of the four missions on 2026-12-20 and
  2026-12-21. One run says nothing about the 210 median.
- Against those four missions, the mule pickup hook fell from 12.2-15.3 to 7.8 µs per bot and frame,
  and `ability_queue` from 41.7-59.3 to 34.6. Builds and missions differ.

### Run 2026-12-22-tower-autopilot-validation-gaps

Tower, `18c4d8d`, `dm_rise`, balanced preset, `enable_debug_logs = debug`, installed load order
without FullSoloOffline and FullSoloControl. All three runs ended with `[Log end]`, no BetterBots
error or warning and no crash.

| Run | Log | Setup |
| --- | --- | --- |
| 1 | `console-2026-12-22-13.59.34-23f7729c-2afc-4dd5-82f4-7bc944d2ae2c.log` | veteran, broker_stimm, cryptic_chordclaw, cryptic_arc_grenade, cryptic_precision; level and gear max; invulnerable player; 11 scenarios, 45 s apart |
| 2 | `console-2026-12-22-14.10.10-c540822d-b8ce-443d-85bd-89e5f330dcd8.log` | three random slots, `bot_level_mode = fixed`, `bot_fixed_level = 5`, `bot_gear_mode = low` |
| 3 | `console-2026-12-22-14.14.26-604e5a9a-c175-4658-8ec3-f6c506137a5c.log` | veteran, cryptic_chordclaw; down_ally and down_player in turn, 3 s apart |

- #8: Stimm Supply spent 10 of 10 charges on balanced rules (`stimm_protect_interactor`,
  `stimm_lab_team_buff`, `stimm_corruption_heal` among them).
- #113: Arc Grenade 3 charges (`arc_grenade_horde` the first), Force Field 4, Precision Stance 3 of 3
  on `cryptic_precision_stance_ranged_priority`. In run 3 the inject-ally order was aimed, released
  and spent 5 times, on a bot and on the player. Run 1 never gave it: the engine refuses an ally
  someone is already reviving (`companion_servo_skull_ability.lua`,
  `validate_target_func_inject_ally_ability`), and a bot 1-2 m away started each revive at once.
- #126, run 2: all three bots resolved at `bot level 5 (fixed)` with 5 talents, weapon power 200,
  one trait and one perk per weapon, and the starter outfit; random slots skipped the DLC classes.
- #101: no slot-lock abort in 31 BetterBots logs from 2026-12-17 to run 2, with about 890 queued
  wields. Four of them hit the plain wield timeout. The fast retry stays covered by specs only.
- Perf after `18c4d8d`, run 1 against `console-2026-12-17-12.40.39` (same mission, but three bots
  with other builds), in µs per bot and frame: ammo check 12.1 to 4.1, mule pickups 10.6 to 4.7,
  ability queue 52.7 to 29.5. Ability decisions ran on 9% of bot frames instead of 29%. The total
  did not move (145.0 to 147.5): pocketable and grenade checks cost more with this lineup (2.6 to
  14.8 and 5.8 to 14.5). The builds differ, so this does not measure the overall saving.

### Run 2026-12-17-tower-autopilot-op-train-nav-join

Tower, the `616fd5e` tree (dodge ledge check joins gwnav's async update first), `op_train`,
installed load order with FullSoloOffline first, timed dodges and hazard avoidance on, cover
seeking off, `enable_debug_logs = trace`. Runs 1 and 2 used `scripts/autopilot.sh --mission
op_train --mission-end run_through --invulnerable --duration 20`; run 2 added `--interval 60` and
crusher_pack, mixed_horde_pressure, close_horde, mauler_weakspot and crusher_close in turn.

| Run | Log | Join lines | `aoe_threat consumed` | Timed dodges | Result |
| --- | --- | --- | --- | --- | --- |
| 1 | `console-2026-12-17-19.33.52-bc7329b7-dfbf-4cfb-8009-d86d6cda9f65.log` | 48 | 62 | 19 | no crash, `[Log end]` |
| 2 | `console-2026-12-17-19.47.27-aa272262-6d99-4cd7-9c7b-6cbaed8d1109.log` | 84 | 119 | 44 | no crash, `[Log end]` |

- The 12-16 and 12-17 worker crashes came after 40 and 90 consumed threats in their missions; the hang
  session logged 192 over two missions. The two runs took 181 without a crash. Each join line
  marks a check that ran while gwnav's async update was still running; the line is throttled to
  one per bot every 2 s, so the count is a lower bound.
- `--mission-end run_through` starts after `--duration`, and the player starts in an aircraft,
  so a long duration leaves everyone standing there. The run-through left the aircraft about 40 s
  after the mission start and covered the 382-unit main path in about 4 minutes. Bots then got
  stuck on the train and the autopilot teleported them forward until it forced the completion,
  which `op_train` counts as lost (`quitting (failed: mission lost)`), a property of the forced end.
- Not covered: a played mission (with a vulnerable player and no teleports).

### Run 2026-12-17-tower-played-random-slots

Tower, the `32eeb34` tree, two missions played by the user on a fresh level 1 character, Solo Play,
all three slots `random`, player adaptation (level, gear, outfit) on, skill mode `match`,
`material_pickup_radius = 20`, `enable_debug_logs = trace`.
Log: `console-2026-12-17-13.02.46-88aa88d5-249c-4a17-9ab3-2bf51d621ed7.log`.

- `km_station` at level 1 (bots cryptic_arc_grenade, cryptic_hack, dauntless_prayer) and
  `dm_stockpile` at level 3 (adamant_nuncio, cryptic_precision, veteran_infiltrate), both won.
  The player made 185 of 757 and 185 of 705 kills. "Bot survivability: Auto" on Uprising gives
  vanilla `low`, which adds no buff (`bot_spawning.lua:60-69`), so the bots' strength came from
  their behavior. dauntless_prayer logged `outfit tier endgame` at level 1: `outfit_tiers.lua`
  had no Sister tiers (added afterwards).
- Melee trash drew about 395 of roughly 740 shoot decisions (newly_infected 157, poxwalker 131,
  renegade_melee 95), many beyond 20 m. Vanilla ranged scoring picks them and
  `ranged_engagement.lua`'s utility floor keeps the bot shooting. Fixed afterwards by the trash
  ammo rule (`enable_conserve_ammo_on_trash`).
- Material pickup made 43 assignments: 10 collected, 12 cleared by combat, and about 21 dropped
  without a BetterBots line, because vanilla `BotGroup._update_mule_pickups` clears a mule pickup
  more than 20 m from the follow position (`bot_group.lua:1370`, `1411-1433`) once the team
  walks on. 35 of the 43 lay 10-20 m away. This was the backtracking the user saw: bots walked
  back, then turned around. Fixed afterwards: scans assign within 10 m of the follow position
  and skip materials more than 5 m behind the leading human on the main path.
- Timed blocks stayed `0/0` for five of six bot records (one `1/1`) despite 10
  `perfect block timed` lines. Vanilla `BtBotMeleeAction._should_push`
  (`bt_bot_melee_action.lua:465-497`) pushes right after the block starts when the bot is
  outnumbered, so the raised block rarely meets the swing. Engine perfect blocks still counted
  0-6 per bot.

### Run 2026-12-17-tower-autopilot-perf-skill

Tower, `32eeb34` (full-boundary perf timing, `combat_stats.lua`, timed-dodge outcome by damage),
`scripts/autopilot.sh --invulnerable --duration 600 --interval 90 --bb-set enable_debug_logs=debug
--bb-set enable_perf_timing=true --bb-set enable_skill_tracking=true
--bb-set enable_bot_performance_tracking=true`, installed load order without FullSoloOffline,
`dm_rise`, the default lineup (bot2 adamant_charge, bot3 cryptic_chordclaw, bot4 dauntless_whip),
scenarios crusher_close, mixed_horde_pressure, fight_then_calm, close_horde, ranged_mix, down_ally.
Log: `console-2026-12-17-12.40.39-d9a053ff-f28c-44c5-9b71-2d002fa3e68a.log`.

- All six scenarios spawned. No Lua error, crash, rehook or BetterBots warning line; `[Log end]`
  present.
- `bb-perf:auto: 145.0 µs/bot/frame total (132936 bot frames, 2305741 calls)`, one row per
  boundary, then the `inside` rows. Debug logging was on and the player stood at the spawn, so
  this is no baseline. Every total is a whole number of milliseconds: `os.clock` ticks in 1 ms
  under Proton.
- `bot performance combat` lines for all three bots and `skill tracking combat` / `defense` for
  the player; the history saved (46 records) and `bb-log perf --table combat --last 1` printed
  the player row and the three templates. The down_ally scenario shows as bot2 `downs 1`,
  `disabled 3 s`. The invulnerable player still counts toughness hits (5 melee hits, 556
  toughness damage); its shots and swings stay 0, as it never attacks.
- Four timed dodges, all `reason=no_block`; three reached their hit and all evaded (bot2 against
  a renegade_melee at 3.1 m, bot4 against a Poxwalker at 3.3 m and a renegade_melee at 4.2 m).
  No `not evaded` outcome, so the damage-hook path that marks a hit is unexercised in game.
- No bot blocked anything: the engine's `hook_blocked_damage` (`attack.lua:897`) counted 0 blocks
  for every bot, and no `perfect block timed` line appeared. The three bots spent about a minute
  in `BtBotMeleeAction` together over the 10 minutes (3967 `_should_defend` calls at about 70 bot
  frames per second) and bot4 took no hit.
  Timed-block counting and its 1 s window stay unvalidated in game.

### Run 2026-12-17-tower-autopilot-file-splits

Tower, branch `refactor/file-splits` at `de4f690` (the file splits on `47a33d1`),
`scripts/autopilot.sh --bb-set enable_debug_logs=debug`, installed load order without
FullSoloOffline. Checks that the split modules load and behave as before.

- Run 1, bots zealot, veteran, ogryn, scenarios down_ally, hogtie_ally, close_horde, crusher_close
  at 60 s intervals for 300 s. Log: `console-2026-12-17-11.09.25-ab5ecbc3-4a57-433d-9581-f498d09ed06a.log`.
  - All four scenarios spawned. Rescue priority lines for the downed ally (`need_type=knocked_down`)
    and the hogtied one (`need_type=hogtied mode=non_urgent_interaction ... cap=30`).
  - `melee special prelude queued` for ogryn_pickaxe, powersword_1h and chain; 7 consumes, 13
    combat holds.
- Run 2, `cm_archives`, `--mission-end run_through --invulnerable --duration 30`, the default bot
  lineup. Log: `console-2026-12-17-11.15.46-0834193d-4448-463a-a987-a9df40297829.log`.
  - The run-through reached the end of the main path; the autopilot ended six stalled objectives
    and forced the win.
  - 121 consumes: dauntless_whip 45, cryptic_chordclaw 31, adamant_charge 30, adamant_shock_mine
    12, dauntless_holy_grenade 3. Rescue priority lines for netted, mutant_charged and pounced
    allies; `melee special prelude queued` for powermaul and chainsword_2h_rip.
  - No capture zone. The end event `objective_cm_archives_control_end_event` ran as servo-skull
    and scan stages, which the autopilot finished, and no `capture zone` line appeared. The
    capture-zone check of Active Scope item 11 stays open.
- Both runs: `BetterBots loaded`, no Lua error, crash, rehook or BetterBots warning line, and no
  `failed to load` or profile-template count line.

### Run 2026-12-17-tower-autopilot-dodge-weakspot

Tower, `scripts/autopilot.sh --invulnerable` with the user's settings (debug logs at `trace`),
installed load order without FullSoloOffline. Checks timed dodges, perfect-block timing, melee
head aim and the ranged head-aim roll.

- Run 1, `ab941f1`, bots zealot, broker_rage, cryptic_chordclaw, scenarios crusher_close,
  mixed_horde_pressure, close_horde, mauler_weakspot, crusher_pack, ranged_mix at 75 s intervals
  for 480 s. Log: `console-2026-12-17-10.29.37-37117799-3528-4bac-a681-5b53a22a2c9c.log`.
  - One timed dodge (`reason=unblockable`, Crusher, `lead=0.13`, bot4); `grenade blocked:
    suppressed (dodging)` 0.15 s later shows the dodge started. No outcome line, so the swing
    ended before its hit time.
  - Four `perfect block timed` lines (lead 0.19-0.20 s); every counted timed block was perfect
    (`timed 1/1` for bot2 and bot3).
  - Three `melee head aim` and four `ranged aim node` lines.
- Run 2, `47a33d1`, bots ogryn, veteran, dauntless_banner, scenarios poxburster_push,
  crusher_close, close_horde, mixed_horde_pressure, crusher_pack, bulwark_pack at 70 s intervals
  for 450 s. Log: `console-2026-12-17-10.39.59-59c4a510-09cd-47ec-99d5-2bc4f435628f.log`.
  - The Ogryn (bot2, pickaxe) dodged four Mauler swings 0.19-0.22 s before the hit and evaded one
    (`evaded 1/4`). A dodge that starts that late covers about half its distance by the hit,
    and a Mauler swing still lands inside 2.4 m (`minion_attack.lua:1358-1399`), so the lead
    for weapon-reach and oobb swings moved to 0.3-0.4 s.
  - The Ogryn's blocks: timed 3/3 perfect, other 3/4.
- Run 3, `5b574f6` (0.3-0.4 s lead), bots ogryn, zealot, veteran, scenarios mauler_weakspot,
  crusher_close, mixed_horde_pressure, crusher_pack, mauler_weakspot, crusher_close at 70 s
  intervals for 450 s. Log: `console-2026-12-17-11.00.02-cc56aecd-067c-4ddc-9c60-91db60b1bfa4.log`.
  - Two timed dodges against Crushers by the Ogryn (`lead=0.33`); the first evaded at 3.6 m, the
    second logged no outcome. One dodge of a Poxwalker outside the block angle (`no_block`, no
    outcome). No timed dodge against a Mauler. Too few dodges to compare rates.
  - Ogryn blocks: timed 1/1 perfect.
- All three runs: no Lua error, crash, rehook or BetterBots warning line.

### Run 2026-12-17-tower-fullsolo-mortis-boons

Tower, BetterBots `530d3f0`, the first commit with `bot_teammates.lua`. The FullSolo autopilot
played it in a blocked offline run (FullSolo `964bb7e`):
`tools/fullsolo-run.sh offline --label bots-horde2 --select-archetype psyker --stop-at hub_mission --horde-mission --horde-first-wave --mission-end quit --duration 900 --timeout 1500 --user-mods`.
Load order FullSoloOffline, FullSoloProbe, autopilot, SoloPlay, then the user's mods, Tertium4Or5
and BetterBots among them. BetterBots ran on the user's settings with debug logs at `trace`;
`user_settings.config` did not hold the two new options, so both were on by default. Log:
`console-2026-12-17-08.57.33-9f314947-2d3a-420a-8e07-702b3a7ad674.log` (copy and save in
`~/git/FullSolo/evidence/2026-12-17-bots-horde2/`).

- Trial: Psykhanium, challenge 5, resistance 4, island `island_machine`, 08:58:39 to 09:00:05. A
  psyker host and three bots: bot2 Arbites, bot3 Skitarii, bot4 Sister. The autopilot picked the
  host's family on the card and quit once the level flow had completed wave 1.
- Boon data: each bot got its own record (`AccountID[bb_bot_<peer>:2:2]`, `:3:3`, `:4:4`) with
  its own class's legendary pool (adamant, cryptic, dauntless).
- Family choice: when the game queued the host's family card (08:58:46.003), each bot picked at
  once. bot2 took elementalist, bot3 unkillable and bot4 electric (`mortis boons: <bot> chose
  family <family>`, matching the game's `Setting Buff Family` lines), and each got that family's
  priority boon. The host's card showed only its own three families; the host picked electric at
  08:58:46.421.
- Wave 1 boons (09:00:05): bot2 `hordes_buff_damage_vs_electrocuted`, bot3
  `hordes_buff_combat_ability_cooldown_on_damage_taken`, bot4
  `hordes_buff_shock_closest_enemy_on_interval`, each from its own family's list
  (`mission_buffs_allowed_buffs.lua:324-376`). The game queued one `Buff Received` card, the
  host's.
- Errors: no Lua error, crash, rehook or BetterBots warning line. The game logged `Tried
  triggering catchup on player without family selected!` once per player at spawn, the bots
  included; it logs the same line for the host in every recorded FullSolo horde run
  (`~/git/FullSolo/evidence/2026-12-16-horde-*`).
- Not reached: capture zones and legendary boons (Active Scope item 11).

### Run 2026-12-16-tower-autopilot-v2.0

Tower, `dm_rise`, the v2.0 batch from Active Scope item 10, each with
`enable_adapt_player_level=false`, `enable_adapt_player_gear=false` and
`enable_bot_performance_tracking=true`, debug logs on. `betterbots_profiles.json` held the
exported `05-zealot-meta-havoc40` build for every run, and each run logged `loaded 1 custom bot
profiles (0 skipped)`. Load order without FullSolo.

- Run A, `bd1c6ab`, `--load-order first --preset balanced`, mortal host. Log:
  `console-2026-12-16-16.22.22-21495001-0fb5-4bc3-9777-72dc24d458aa.log`.
  - Rescue (#112): a revive, and a hogtied ally freed after `rescue priority assigned ...
    need_type=hogtied`.
  - Syringe (#123): the revive seed injected the downed ally, and a corruption syringe went to an
    ally. While bot2 was hogtied the syringe went to a healthy player instead: the side system
    drops hogtied players from `valid_player_units` (`side_system.lua:404-427`). Fixed in
    `1d3c964`, which reads `player_units`.
  - Medical crate (#24/#97): permit, reach, carry and placement all logged, but the permit line
    repeated every time perception alternated between two crates. `533a4fd` logs each crate once
    per bot. No `pocketable handed over`: the `medical_crate_carry` crate was already placed when
    `request_health` came. `1b09bd5` gives `request_health` its own crate beside the player.
  - Drone (#119): `area placement adamant_area_buff_drone mode=human_team`. Grenade tactics
    (#80): `grenade tactics commit` in `grenade_cluster`.
  - Three `[ERROR] (logging) string.format: invalid option '% h'` lines: DMF formats a lone
    message argument, so a computed message with `%` broke it. `225b4ed` passes such messages
    as `("%s", message)`.
  - No `talent rule` line: the Broker rules need Frenzy or Adrenaline stacks, which the light
    fights never built.
- Run B, `bd1c6ab`, `--load-order last --preset testing --invulnerable`, bots
  veteran_executioner, zealot_shroudfield, ogryn_carapace, cryptic_precision, dauntless_whip. Log:
  `console-2026-12-16-16.35.30-5c6fc48c-da65-41ee-ab88-466a434d4f89.log`.
  - Precision Stance toggled off twice after 3.0 s without a target, and
    `veteran_stance_ogryn_outlines_monster` fired once (#38).
  - Ranged (#41): `hipfire instead of ADS` and `ADS re-evaluated` lines. Melee specials: `melee
    special prelude queued` on the power sword, Rip chainsword and thunder hammer.
  - Whip (#123): 21 whip rule hits and one `sisters whip second lash queued`. The holy grenade
    threw once with no stall. `grenade tactics held ... cluster already claimed by bot<N>` shows
    the team overlap check.
  - Two of nine Veteran frag sequences queued `aim_released`, consumed no charge and ended on
    `grenade forced unwield_to_previous on timeout (... action=none)`. Starting a sprint stops
    a throw that disallows sprinting (`interrupt.lua:41-46`), and a catch-up sprint could start
    once the release left the input queue. Fixed in `c3921a5`: the sprint waits while a grenade
    or item sequence runs (`sprint held for active ability sequence`).
  - A frag blocked by line of sight re-planned every frame: about 2,500 `blocked no_los` events in
    55 s against a sniper behind a wall. `bd6038b` keeps the 0.15 s idle cadence for that case
    and logs committed-aim failures, which had aborted one holy grenade silently after a
    re-anchor.
  - Not covered: no burst weapon in the lineup, and no `ranged special` or `defense special`
    line.
- Run C, `c3921a5`, `--preset balanced --invulnerable` with zone seeking, cover seeking,
  `formation_spread_m=5` and `ranged_engagement_distance=40`, bots veteran_smoke,
  psyker_voidblast, adamant_grenade, broker_vulture, psyker_dome. Log:
  `console-2026-12-16-16.55.11-41d6af91-7be7-48eb-9cb8-c401b218ecbd.log`.
  - Zones (#120): `friendly zone detected: dome`, then `zone follow entered dome` for four bots in
    `zone_idle`; they released on `revive` and `zone_ended`.
  - Formation (#117): `found 5/5 destination points`, but 1,860 identical lines in 11 minutes.
    `39744b6` logs the fan and coherency only when they change.
  - Revive cover (#86/#119): in `down_ally` the dome bot placed its shield over the downed bot2
    (`area placement psyker_force_field_dome mode=revive_cover ... covered=6/6`) while another
    bot revived it.
  - Voidblast (#43): 9 `voidblast charge queued`, 4 `charge ready`, 1 `anchor locked`. Grenade
    tactics: 9 commits. Ranged: 5 `hipfire instead of ADS`.
  - The sprint hold fired twice (`wanted=traversal`, `wanted=catch_up`), and no grenade sequence
    ended on the unwield timeout.
  - Cover seeking ran (18 fallback searches in `bb-perf`), but the five logged outcomes in
    `ranged_mix` were all `cover found no line-of-sight-breaking spot (reason=vanilla_too_far)`,
    so there is no `cover fallback chosen` line.
  - The Veteran never threw smoke (`grenade_smoke_hold` and `grenade_smoke_block_melee_range`)
    and never used Infiltrate (`veteran_stealth_block_no_enemies`).
- Run D, `39744b6`, `--preset balanced --invulnerable`, bots user_zealot_meta_havoc40,
  psyker_smite, ogryn_indomitable, broker_desperado, dauntless_banner. Log:
  `console-2026-12-16-17.08.04-b564f48d-40ce-4120-a1a8-20e3435d7aee.log`.
  - Custom profile (#29): `bot slot 1 uses custom profile "SPICY'S META HAVOC 40 ZEALOT"`, and
    its relic queued and spent a charge.
  - Knife refill (#97): `grenade refill from ammo pickup: small_clip (... charges=0->2/12)` in
    `ammo_refill_knives`.
  - Banner (#123): two placements (`dauntless_banner_horde`, `dauntless_banner_monster`), each
    confirmed by its charge. Talent rule: `broker_focus_kill_refund_elite`.
  - 21 grenade tactics commits, 23 `hipfire instead of ADS` on the Ripper gun, 13 melee special
    preludes, 5 sprint holds, no grenade unwield timeout.
  - 788 `[ERROR] (safe_hook) ...:341: bad argument #1 to '__index' (Vector3 or Vector4 expected,
    got userdata)` from the relic rule's monster-distance closure: the decision context cache
    was keyed on the latest fixed time, which spans several render frames, so a reused context
    held stale `POSITION_LOOKUP` positions. `ea7361e` keys both decision caches on the main
    timer as well.
  - No `pocketable handed over`: all five medical crate gives ended `cancelled ... (target_lost)`,
    and 48 Cartel Special uses timed out against 5 spent. A distant sniper kept the BT on its
    ranged target, so the BT switch node queued `wield_2` in the frame the pocketable came out.
    `705eb44` holds BT `wield_1`/`wield_2` inputs while a pocketable sequence runs.
  - Not covered: no `burst pause started` (the autopistol and the Ripper gun shot past 15 m only
    three times), no `ranged special` or `defense special` line, and the banner faith reserve
    never engaged.
- Run E, `705eb44`, `--preset balanced --invulnerable`, bots user_zealot_meta_havoc40,
  dauntless_syringe, broker_desperado, ogryn_indomitable, psyker_smite. Log:
  `console-2026-12-16-17.25.32-8929fe52-ba3e-41df-9e92-8e3fbaf7155b.log`. Confirms both fixes.
  - Zero `[ERROR]` lines.
  - Hand-over (#24): `pocketable handed over: medical_crate_pocketable -> player1
    (reason=health_request_give, ...)` on the second request. On the first, player1 was past the
    3 m give range 0.2 s in (`cancelled ... (target_lost)`), and the bot placed the crate instead.
  - Cartel Special: 5 spent, no timeout. `blocked weapon switch while keeping <pocketable>
    sequence` held the BT switch four times (medical crate, Cartel Special twice, corruption stim).
  - Ranged special (#33): `ranged special windup` then `released` (stock_bash, shotgun_p2_m1)
    against the `monster_alive` Plague Ogryn.
  - `ranged_mix` spawned all nine enemies against the wall at the `dm_rise` start, so no
    target stood past 15 m and bursts did not come up.
- Run F, `705eb44`, `--preset balanced --invulnerable --mission-end run_through`, bots
  ogryn_gunlugger, dauntless_syringe, psyker_assail, ogryn_carapace, veteran_executioner, scenarios
  `hogtie_ally`, `ranged_mix`, `crusher_pack`, `distant_grenadier`, `mauler_weakspot`, then 12 min
  running through the mission until the timeout. Log:
  `console-2026-12-16-17.34.52-7c610648-1a90-434b-9ca4-72316f3c27cb.log`. Zero `[ERROR]` lines.
  - Syringe on a tied-up ally (`1d3c964`): `sisters syringe seeded ally bot2 (needs_help=true)`
    with `rule=dauntless_syringe_revive`, then `charge consumed`. A second attempt 2 s later seeded
    player1 while bot2 was still tied up, and spent no charge.
  - Defense specials (#33): five `defense special started (family=slab_brace)` from the Ogryn
    slab shield against Crushers, a Bulwark and a flamer, and one `family=parry` from the Psyker's
    sword against a shock trooper. No `defense special ended`; that line marks only a broken brace or
    a timed-out parry.
  - No `burst pause started` in 85 heavystubber shots at 15 m or more. Aimed fire took the #43
    input swap in `_may_fire`, which skipped the burst gate; `97f9b8c` runs the gate on both paths.
- Run G, `97f9b8c`, the release cold boot: `--load-order first --preset balanced --invulnerable
  --mission-end run_through`, bots ogryn_gunlugger, psyker_smite, ogryn_indomitable, veteran_smoke,
  dauntless_prayer, no scenarios, 14 min running through the mission until the timeout. Log:
  `console-2026-12-16-17.57.22-e0c2b4fd-0446-49c1-9087-77381097e8a0.log`. Zero `[ERROR]` lines.
  No hook registration changed since Run A (first) and Run B (last), so one ordering covers the
  release check.
  - Burst fire (#41): five `burst pause started (family=heavystubber, ...)` at 20 to 46 m.
  - Shield of Aversion on the balanced preset: three `charge consumed for dauntless_prayer`.
  - Smoke and Infiltrate again never fired (378 `grenade_smoke_hold`, 136
    `veteran_stealth_hold`). Both rules wait for low toughness or an ally who needs help;
    invulnerable bots keep their toughness, and the autopilot frees a disabled player in the same
    frame. Neither rule changed in v2.0.

All seven runs logged `[Log end]` and zero `rehook active`, `lua error`, `CRASH` or BetterBots
warning lines; the `[ERROR]` lines are the ones listed above. `bb-log perf` reads the records with
hold episodes per rule.

Cover seeking crashes on `op_train`, both with `enable_cover_seeking = true`:
- Played board mission (FullSolo offline, user):
  `console-2026-12-16-18.36.49-099667fe-78fe-4e04-873b-e8de315b0910.log`. Native crash in
  `GwNavSpawnPoints.get_occluded_points` called from vanilla `_find_cover` with `group_index = nil`
  (Lua locals in the crash report). Before it, 12 `cover fallback chosen` lines, the first chosen
  cover spots seen in game. `e81f477` calls vanilla only when the spawn group exists.
- Cold-boot check of `e81f477`: `--mission op_train --invulnerable --bb-set
  enable_cover_seeking=true --scenarios ranged_mix x4 --interval 100`, the user also playing.
  `console-2026-12-16-18.54.32-2720eb3d-8c01-46a9-a5a5-117aad403834.log`. One
  `cover fallback chosen (reason=no_spawn_group, ...)` at 18:58:45, the case that crashed before,
  and 121 fallback spots chosen in all. At 19:01:48 a second native crash: access violation at
  `0x18` inside `gwnav_pluginw64` on a worker thread, no Lua stack. In the minidump the main
  thread waits in a different gwnav binding than `get_occluded_points` (most likely
  `GwNavWorld.join_async_update`), so a worker hit it while processing async navigation work such
  as path searches. The last cover pick was 14 s earlier. Cause unknown; no earlier crash log on
  this machine involves gwnav. Cover seeking stays opt-in and is marked experimental.

Two more `op_train` failures on 2026-12-17, both played missions (FullSolo offline, user):
- `console-2026-12-17-17.58.17-1795e907-daee-4fb2-86c8-4279713634e0.log`, cover seeking on:
  access violation in a gwnav worker thread at 18:05:25, on a locked reference count increment
  at `[RCX+8]` through a noncanonical pointer (the crash report gives `0xFFFFFFFFFFFFFFFF`).
- `console-2026-12-17-18.08.33-1346abfc-a073-4874-a113-c556c37df666.log`, cover seeking off:
  `Deadlock detected while waiting on main thread` at 18:30:56. In the minidump a gwnav worker
  sits in the call chain of both worker crashes, and the main thread waits in the same gwnav
  binding as in the 12-16 dump.
- In all three logs the last `aoe_threat consumed` line comes at most 0.16 s before the log goes
  silent. The crash reports are stamped about 2.1 s later and the deadlock report 17.5 s later;
  these are report times, not fault times.

Likely cause, from source and dumps, not yet confirmed in game: while a bot dodges,
`_unsafe_movement_endpoint` in `hazard_avoidance.lua` calls `NavQueries.ray_can_go` from the
`BotUnitInput._update_movement` hook. Bot input runs in `input_system`, after
`BehaviorSystem.update` kicks gwnav's async update (`behavior_system.lua:70`) and before
`NavigationSystem.update` joins it (`navigation_system.lua:36`), and Stingray's
`GwNavWorld.kick_async_update` reference forbids any navigation call in between. The check now
joins the update first and logs `movement safety joined async nav update before endpoint check`.
A source guard in `startup_regressions_source_guards_spec.lua` lists BetterBots' direct navmesh
calls and the engine helpers known to reach gwnav, each with its update phase. A cross-model
review (Astra) reached the same cause independently from the dumps and the DLL: the main-thread
projection and the worker's agent avoidance and path following take scratch storage from the
navmesh database's default workspace, whose slot claim is not atomic, and the 18:05 crash
dereferences a bad pointer from that storage. Nothing shows both threads in the same slot, so
this stays circumstantial. Why only `op_train` failed is unknown: `cm_archives` logged 225
consumed threats without a crash. Two autopilot `op_train` runs with the fix finished without a
crash (`Run 2026-12-17-tower-autopilot-op-train-nav-join`); a played mission is still needed.

### Run 2026-12-12-tower-autopilot-release-fixes

Tower, `dm_rise`, balanced preset, `scripts/autopilot.sh --invulnerable --interval 40`,
debug logs on `trace` and `enable_bot_performance_tracking` on. Both runs were cold
boots in the installed mod order. They cover the three fixes from the 12-12 17.13 log
check (`4c046f1`, `9b9cb46`, `58d2e8e`).

- Run 1, `zealot`, `psyker`, `ogryn`, `psyker_dome`, `87a830c`, scenarios
  `ogryn_ammo_crate` and `need_ammo`, then hordes, Crushers and Maulers for 480 s.
  Tertium4Or5 `num_bots` was 3, so `psyker_dome` never spawned; `scripts/autopilot.sh
  --bots` now sets it to the lineup size. Log:
  `console-2026-12-12-18.19.55-64efef55-e22f-4f2a-8620-923968ffad23.log`.
  - Ammo crate (#88): the Ogryn took the ordered crate at once. On Need Ammo 40 s later
    it wielded the crate (`reason=ammo_request`), aimed at the floor 12 ms later, queued
    `place` 0.21 s after that and logged `pocketable use completed for
    ammo_cache_pocketable` at 0.56 s. It placed on the first try, and took ammo from
    the deployed cache four times afterwards.
  - The played 17.13 run before the fix
    (`console-2026-12-12-17.13.07-12c9251b-b619-4afa-a1b0-30198ca68355.log`) covers the
    rest of #88: proactive mule pickups of an ammo crate (bot4, 17:36:08) and a medical
    crate (bot2, 17:39:39), an ammo crate placed for team need at 17:37:34 (before any
    Need Ammo request) that timed out 10 times before it went down, and a medical crate
    placed on the first try inside a Need Health window (17:41:44). #88 closed on these
    two logs.
  - The same 17.13 log has an Ogryn charge through the charge navmesh check on the
    balanced preset (#13): `fallback validated ogryn_charge (charge_nav=clear,
    endpoint=lunge_forward_wall)` and `charge consumed for ogryn_charge` at 17:40:48
    (rule `ogryn_charge_escape`). An earlier balanced run on 12-08
    (`console-2026-12-08-13.07.15-4e4ec8dc-b936-46c8-b2a4-24d3f4dfe0a8.log`) shows the
    negative paths first (`ray_blocked`, `cached_ray_blocked`, `projection_failed`),
    then two clear validations, each consumed within 40 ms (13:18:03, 13:18:27). #13
    closed on these two logs.
  - Chain Lightning (#125): `blitz psyker_chain_lightning spent 3 of 7 queued (ready
    n/a)`. One sequence aborted on the peril revalidation. Three released sequences had
    switched back to the staff by the first `wait_unwield` tick, so the record missed
    them; `1c57120` makes the hold stage note the charged action.
  - Stunstorm: `zealot_shock_grenade spent 2 of 3`. Its one revalidation abort came at
    2.06 m, inside the new 3 m line. The 17.13 log from before the fix had three, at
    3.40, 3.58 and 3.91 m.
- Run 2, `psyker_dome`, `psyker`, `zealot`, `1c57120`, hordes, Crushers and Maulers for
  420 s. Log: `console-2026-12-12-18.32.40-637e9ba6-d27a-45d2-b5d1-d1ae71ba133f.log`.
  - Chain Lightning: `spent 12 of 13 queued`; the missing one aborted on peril before
    the cast.
  - Smite: `spent 2 of 5 queued (ready n/a)`. Two aborted on
    `grenade_smite_block_proc_cover` before the cast. In the fifth (18:36:58) the bot
    queued `use_power`, and 24 ms later the wielded slot was `slot_primary` with no
    `action_use_power` seen. `action_use_power` allows a wield only after 0.3 s
    (`psyker_smite.lua`), so the bot's own melee switch cancelled the sticky charge
    before the cast: once the sequence reaches `wait_unwield`, `is_sequence_active`
    stopped blocking the behavior tree's weapon switch, and a wield input clears the
    queued `use_power`. The played 17.13 run lost 1 of 13 casts the same way
    (17:35:57). Fixed: `is_sequence_active` now holds the switch until
    `action_use_power` starts, for at most 0.5 s.
  - Stunstorm: 3 of 3 spent, no revalidation aborts.
- Run 3, `psyker_dome`, `psyker_shriek`, `ogryn`, `zealot`, `b15a682` (Smite switch hold,
  Tertium4Or5 `num_bots` from `--bots`), crusher, horde and Mauler scenarios every 40 s
  for 600 s. Log: `console-2026-12-12-18.53.28-08d70511-2253-4c0c-b0de-1f13272d6eaf.log`.
  - All four bots spawned (bot2 to bot5).
  - Smite on both Psykers: 20 of 32 queued spent. All 20 `use_power` inputs reached
    `action_use_power` and none ended on `slot changed`; the 12 others stopped before
    `use_power`, 8 of them on `grenade_smite_block_proc_cover`. Before the fix, 2 of 16
    `use_power` inputs were lost. The switch-block line logs once per sequence, so the
    log cannot show how often the hold itself fired.
  - The Ogryn's frag grenade was ready for the whole mission (`ready 619 s`) and never
    queued. That matches the rule (`grenade_ogryn_frag`): it keeps the single charge for
    a monster, or for 3+ elites/specials with 4+ enemies nearby, at 6 m or more, and no
    scenario spawned a monster.
- Run 4, `psyker_shriek`, `zealot`, `ogryn`, `psyker_dome`, `555f462` (skill tracking
  only in hosted missions, `cheer` scenario), horde and crusher scenarios with `cheer`
  between them every 20 s for 300 s. Log:
  `console-2026-12-12-19.25.14-3e728631-040c-4a4b-a998-2e6616881f88.log`.
  - Cheer (#56): all five `battle cry request noted` lines were followed 2-4 ms later by
    `battle cry override applied: balanced -> aggressive`. Each 20 s gap had cleared the
    previous spawn: the first three windows logged no target, the last two only targets
    114-151 m away, so no ability decision changed; the run shows the preset switch,
    not a decision it flipped.
  - Solo Play still counts as hosted: `skill tracking start` at mission start and a
    `skill tracking record` at the end, no `mission not hosted locally` line.

All four runs logged `[Log end]`, zero `rehook active`, `[ERROR]`, `lua error` or `CRASH`
lines and zero BetterBots warnings.

### Run 2026-12-11-tower-autopilot-sisters

Tower, `scripts/autopilot.sh --invulnerable --duration 480 --interval 60` with eight
scenarios (mixed horde, Crushers, Maulers). The operative was level 10, so player
adaptation cut every template to 10 talent points. Runs 1 and 2 used temporary
templates on a throwaway branch: `dauntless_blade` (prayer, Novitiate Blade),
`dauntless_shield_drone` (buff drone, Blade and Shield), `veteran_smoke` and
`ogryn_shovel`.

- Run 1, `dauntless_banner`, `dauntless_prayer`, `dauntless_blade`, testing preset,
  `41b02a6` plus the templates: the game crashed about 20 s into the mission when the
  banner bot fired its meltagun, `lag_compensation.lua:14: attempt to call method
  'lag_compensation_rewind_ms' (a nil value)` from `meltagun_beam_effects.lua:264`.
  Fixed in `9fbda44`. Before the crash the bot threw 3 holy grenades, all consumed. Log:
  `console-2026-12-11-10.36.34-628dd1b0-d357-4211-82af-a95f365efeb4.log`.
- Run 1 again on `9fbda44` plus the templates: no crash, and `skipped lag compensation
  for bot marked non-local` once for the meltagun bot. Banner 4 casts (`bot placed unit
  without camera projection (placed=true)`), prayer 12. The holy grenade bot queued 35
  `aim_hold`/`aim_released` pairs at one renegade grenadier 25 to 29 m away, often
  without line of sight, and none threw: each sequence ended in `grenade forced
  unwield_to_previous on timeout`, and the banner logged 71 `grenade sequence active`
  blocks. No bless: on the testing preset the prayer spends faith at 65, so faith never
  reached the 85 a blade bless needs. Log:
  `console-2026-12-11-10.46.57-3b7ca65a-9415-44c2-8f10-6c2f10866721.log`.
- Run 2, `dauntless_shield_drone`, `veteran_smoke`, `ogryn_shovel`, testing preset,
  same commit: buff drone 5 casts, smoke grenade 10 (`grenade_smoke_hold->testing_profile_priority`),
  Veteran stance 14, Ogryn taunt 10. The Sister queued one blade bless (`queued
  sister_bless action_bless for bot2 (faith=70, cost=20, reserve=50)`). The shovel bot
  queued its fold 14 times (`melee special prelude queued before heavy_attack
  (family=ogryn_latrine_shovel)`); in the first sequence the attack followed the special
  0.63 s later, the 0.62 s chain from `94d5681`. The game hung on quit and autopilot
  killed it after 90 s (FullSolo #10). Log:
  `console-2026-12-11-10.56.56-64bde9b4-a8d8-43c7-9dc5-760224cde80f.log`.
- Run 3, `dauntless_banner`, `dauntless_prayer`, `adamant_stance`, balanced preset,
  `71741c0`: banner 2 casts (`dauntless_banner_horde`), holy grenade 2, both consumed
  (`grenade_holy_horde`), Arbites whistle 7 and drone 4. The Stakethrower bot queued 5
  blesses, 3 of them with `fire_input=zoom_shoot`, at faith 91 to 100 against a reserve
  of 65. The prayer never fired. Log:
  `console-2026-12-11-11.08.30-b1d61f02-f02d-4bc9-90e9-bd2c2a6441f6.log`.

Runs after the fix logged zero Lua errors, zero BetterBots warnings and zero `Could not
find matching input_sequence`. Not exercised: Execution Order mark targeting, the faith
UI sound, the prayer on the balanced preset.


### Run 2026-12-08-tower-114-compat

Commit `8a42af4`, tower, `dm_rise` (challenge 3). The bots used
`broker_stimm`, `adamant_charge`, and `cryptic_discharge` with the testing preset.

- Isolated cold boots, BetterBots first and last: both reached the 105 s
  stop, spawned 20 mixed enemies and three Crushers, and recorded 10
  ability consumes each in `bb-log events summary`. Both logs had zero
  BetterBots warnings. SoloPlay 2.6.11 logged one startup error per run
  because it tried to import the removed `expedition_logic_server` module.
  Logs: `console-2026-12-08-12.29.18-b56b2139-5d6f-40df-8015-1b8167a3c39e.log`
  and `console-2026-12-08-12.32.18-e14eeae8-63cf-4112-be0d-2ea1cb0b33bc.log`.
- The original mod list crashed before the scenarios. `bb-log errors`
  traced the crash to `markers_aio`'s heretical idol marker calling the
  removed `unit_tag_id` method. After installing Markers Improved All-in-One
  2.18.0, SoloPlay 2.7.0, and the other downloaded updates, the installed
  order reached the 90 s stop. All three scenarios spawned, and `bb-log
  summary` recorded 10 ability and blitz consumes, zero errors and zero
  BetterBots warnings. Bots pinged a Mauler, a grenadier and a Crusher.
  The Hive Scum profile reported 24/30 Stimm Lab points and 63 s Cartel
  Special recharge. Log: `console-2026-12-08-12.35.48-4908454a-9b48-4c95-8631-de63c66cc85d.log`.

The runs did not exercise a Poxwalker Spewer, a player and bot tagging the
same enemy, or Expedition gameplay.


### Run 2026-12-05-tower-pre-release

```text
Run ID: 2026-12-05-tower-pre-release
Date (local): 2026-12-05 (UTC+1)
Git commit: 78a2dcf (mod code unchanged since 9c7662b)
Branch: dev/121-122-player-adaptation
Machine: tower, darktide-devkit tools/autopilot.sh with the installed 31-mod order
(BetterBots 4th, after FullSoloProbe, SoloPlay, Tertium4Or5) plus autopilot and a
throwaway helper mod that ran /bb_skill_report and /bb_skill through DMF's run_command.
Operative: broker level 1.

Launch 1, mission (console-2026-12-05-13.24.16-09bef115-d099-4a52-8a7f-bf45c291fdd4.log):
dm_rise challenge 3, invulnerable, 150 s.
- Cold boot: PASS. 0 `rehook active | [ERROR] | lua error | CRASH` lines, `[Log end]`
  present, bb-log summary error lines 0 and BB warnings 0, `bb-log warnings` none.
- Level adaptation: zealot, psyker, ogryn each `talents kept 1/30 (points 1), weapon
  power 100/100, traits/perks kept 12/20, outfit tier starter`.
- Dashboard: `skill dashboard opened (6 records, live=true)` at 30 s, closed at 45 s.
- Report: PASS. `/bb_skill_report` at 145 s logged `skill report sent to the system
  browser: C:\...\betterbots_skill_report.html`; dbus-monitor caught one portal OpenFile
  call in the same second, and its file descriptor has the report file's inode.
- Record saved (7 records), report rewritten, clean quit.

Launches 2-4, hub only (console-2026-12-05-13.28.26-96487542-...,
13.31.15-abe31885-..., 13.34.48-89814f4f-...):
- Dashboard in the hub: PASS. `skill dashboard opened (7 records, live=false)` and
  `skill dashboard closed` in all three. In launches 2 and 3 the devkit's vendor and
  crafting views covered it in the screenshots; launch 4 opened it 0.5 s after the vendor
  view, and the screenshot shows the score chart of the last 7 missions, the metric
  tiles and the last-missions list, without the live block.
- 0 error lines in all three. Launch 3 hung in native shutdown after `Lua signals
  application exit`; the devkit killed it after 90 s (FullSolo #10). Launches 2 and 4
  quit cleanly.

Side finding: scripts/autopilot.sh cut mod names at the first space ("Lantern of the
Omnissiah" became "Lantern"); fixed in 78a2dcf. The devkit's "Mod load order" echo
still prints only the first word, but the order it writes is complete and the mod
loaded.

Launch 1 added a 0-kill `unknown` record to the user's skill history (171 s, score
0.03 -> 0.10).

Conclusion: PASS. Nothing open for #121 or #122.
```

### Run 2026-12-05-tower-quick-session-report-probe

```text
Run ID: 2026-12-05-tower-quick-session-report-probe
Date (local): 2026-12-05 (UTC+1)
Git commit: fac0819 (session); fix 6d409a9 (not yet run in game)
Branch: dev/121-122-player-adaptation
Log file: console-2026-12-05-13.00.26-00df74e9-851f-49af-8a9b-ce474eeb5ff8.log
Machine: tower, played by hand online (no FullSoloOffline)
Mission: dm_rise challenge 3, quit to desktop after 129 s. Operative: broker level 1.

Level adaptation (#122): PASS. All three bots: `talents kept 1/30 (points 1)`.

Blocks (#122): PASS. `blocks 6` in the combat line; the 0 in the played mission was
the player not blocking.

Dashboard (#122): PASS in the mission. `skill dashboard opened (5 records, live=true)`
twice; the user confirmed the view. Esc closes it through the UI manager, so no
`skill dashboard closed` line appears. Not opened in the hub.

Report (#122): FAIL, fixed in 6d409a9. `/bb_skill_report` logged `skill report opened
in browser: file:///C:/...` and no browser appeared. A probe mod (no BetterBots)
opened three targets 12 s apart while dbus-monitor watched the portal:
- Application.open_url_in_browser(file:///C:/.../copy.html): no portal call
- os.execute('start "" "C:\...\copy.html"'): rc 0 in 0.31 s, portal OpenFile
- Application.open_url_in_browser(https://example.com/?bbprobe): portal OpenURI
The fix opens the report with `start`. Needs one `/bb_skill_report` in game.

Quit: hung after `Lua signals application exit` with no `[Log end]` (the known native
shutdown hang, FullSolo #10). The probe launch quit cleanly.

Conclusion: blocks and the in-mission dashboard PASS; the report needs a retest.
```

### Run 2026-12-05-tower-fullsolo-played-mission

```text
Run ID: 2026-12-05-tower-fullsolo-played-mission
Date (local): 2026-12-05 (UTC+1)
Git commit: 5dad21a
Branch: dev/121-122-player-adaptation
Log file: console-2026-12-05-11.53.00-d843bc83-4d45-4ee0-823c-b4f700dd30af.log
(copy and FullSolo save in ~/git/FullSolo/evidence/2026-12-05-tower-play1/)
Machine: tower, played by hand through FullSolo offline
(`tools/fullsolo-run.sh play --user-mods`; FullSoloOffline, SoloPlay, Tertium4Or5,
BetterBots and 27 other user mods)
Mission: Archivum Sycorax challenge 3, won, 1896 s. Operative: broker level 8.
Bots: zealot, psyker, ogryn. Settings: user's own (adapt_player_skill_mode off).

Startup: PASS. 0 `rehook active | [ERROR] | lua error | CRASH` lines, `bb-log warnings`
none, `_gamemode_complete` hooked once per game mode.

Level adaptation (#122): PASS. All three bots: `talents kept 8/30 (points 8), weapon
power 100/100, traits/perks kept 12/20, outfit tier starter`.

Material pickup (#121): PASS. Bots collected 17 pickups (plasteel 10 small, 3 large;
diamantine 2 small, 2 large) of the team's 29. Assignments dropped on combat (24 times)
and were picked up again; one smart tag routed a pickup to a bot. FullSolo's mission
reward: `REWARD won challenge=3 ... plasteel=+310 diamantine=+70`.

Skill tracking (#122): PASS except blocks.
- Record: `won`, score 0.27 -> 0.28 (mean 0.32, min 0.19, max 0.41), kills 504
  (elite 63, special 23) of 1476, downs 3, revives 1, dmg taken 872.
- Combat: shots 3892 (hit 0.35, weakspot 0.14, kills 338), swings 699 (hit 0.58,
  weakspot 0.65, heavy 181), dodges 223 (melee 34, ranged 188), blocks 0, toughness
  breaks 15, dmg taken melee 733 ranged 64 other 75, special clear 19.7 s (n 23).
- First hits: ranged (renegade_sniper), nil (attacker breed `human`, so damage over
  time owned by a player), melee (chaos_newly_infected). The split adds up to the total.
- Blocks 0 is unexplained: `hook_blocked_damage` fires for every blocked hit
  (attack.lua:876-881). Either the player never blocked or the count is broken.
- History grew to 5 records; the report was rewritten.

Not exercised: `/bb_skill` in the hub, `/bb_skill_report` opening the browser.

Conclusion: PASS for #121; PASS for #122 apart from the open block count.
```

### Run 2026-12-05-tower-autopilot-player-adaptation

```text
Run IDs: 2026-12-05-tower-autopilot-player-adaptation-1 to -5
Date (local): 2026-12-05 (UTC+1)
Git commit: 48d64f2 (run 1), d6f6f1b (run 2), 83daccb (run 3), 83daccb plus the
damage-type debug line committed right after it (runs 4-5)
Branch: dev/121-122-player-adaptation
Log files: console-2026-12-05-09.32.10-e4818adc-463a-444c-b5f7-9d629426e556.log (1),
console-2026-12-05-09.46.53-2219aad1-e761-4369-8997-14335771dbc7.log (2),
console-2026-12-05-10.00.49-55053061-ed93-4ba6-a2a2-188b9df00c3e.log (3),
console-2026-12-05-10.04.38-0c5e6f3b-fd67-497e-a58f-eb6bbe8e24f7.log (4, BetterBots first),
console-2026-12-05-10.09.26-45ca910c-f256-4540-9970-fc0549476cf1.log (5, BetterBots last)
Machine: tower, cold boot per run, Archivum Sycorax challenge 5, operative 6 (broker, level 1)
Autopilot: testing preset, adapt_player_skill_mode=match (runs 1-4); run 3 mixed_horde_pressure
then more scenarios every 60 s, run 4 mixed_horde_pressure once; dashboard at 120 s (2),
150 s (3), 30 s (4); run 5 invulnerable, 120 s, no scenarios

Cold boot: FAIL in run 1, fixed in f7accb5; PASS in runs 2-5 (installed order, first, last)
- Run 1: BetterBots failed at mod init with `BetterBots duplicate hook_require for
  ...game_mode_coop_complete_objective` (skill tracking and bot compensation both
  registered it).
- Runs 2-5: 0 `rehook active | [ERROR] | lua error | CRASH` lines, `[Log end]` present,
  `bb-log warnings` none. `_gamemode_complete` hooked once each on coop, expedition and
  survival.

Level adaptation (#122): PASS
- All three bots logged `adapted <class> to player level 1: talents kept 1/30 (points 1),
  weapon power 100/100, traits/perks kept 12/20, outfit tier starter`.

Skill tracking and history (#122): PASS
- `skill tracking start` on mission entry, `match` reaction x1.48 at score 0.03.
- Records written on the autopilot quit (result `unknown`, runs 2 and 4) and on the lost
  mission (result `lost`, run 3: player died at 79 s). History grew 1 -> 2 -> 3 records;
  the report was rewritten each time.
- Team kills counted (16 in run 3, 18 in run 4). The player never fires, so shots,
  swings, dodges, blocks and special clear time stayed 0 and their rates `-`.
- Damage split: all player health damage landed in `other`. The run 4 log shows why:
  `first nil hit (renegade_grenadier, 19)`, grenadier fire has no attack type. Melee hits
  were absorbed by toughness (1 toughness break). Melee and ranged health damage still
  need a played run.

Skill dashboard: PASS (run 4 screenshots)
- In-mission view at 30 s: live curve, six mission tiles, six combat tiles with `-`
  for empty rates. Run 2's screenshots fired at quit because the console log is
  buffered; fixed in 83daccb (marker file).

HTML report: PASS with the real history (4 records after run 5) opened from the Proton
prefix in headless Chromium at 1440 px: no overflow, the combat section shows `-` tiles
and gaps for the empty player metrics. `/bb_skill_report` opening it from the game was
not exercised.

Not exercised: material pickup (#121), the player's own aim, melee, dodge and special
clear metrics.

Conclusion: PARTIAL. Startup, adaptation, tracking, history and the dashboard work in
game; the player-driven combat metrics need a played mission.
```

### Run 2026-12-04-v1.4.0-tower-cold-boot-pair

```text
Run IDs: 2026-12-04-v1.4.0-tower-cold-boot-betterbots-first,
2026-12-04-v1.4.0-tower-cold-boot-betterbots-last
Date (local): 2026-12-04 (UTC+1)
Git commit: ca598f2 (main, fast-forwarded from dev/dlc-classes; later commits are docs only)
Log files: console-2026-12-04-08.10.53-e921531b-4733-490d-abf6-93e8a4ad1229.log (first),
console-2026-12-04-08.17.03-275327cf-3e60-4ab0-aa79-198f69945373.log (last)
Machine: tower, cold boot, scripts/autopilot.sh from the main checkout (no HbLocDump)
Autopilot: 300 s mission, testing preset, invulnerable, a scenario every 45 s
Bot lineups: first broker_stimm, cryptic_chordclaw, psyker_dome; last broker_rage,
cryptic_discharge, zealot_chorus
Why both orders: the release adds hook_require_now sites in BetterBots.lua and
bootstrap.lua (projectile ammo, Stimm Field linger guard, bot names, effect templates).

Cold-boot checks: PASS in both orders
- `rehook active | [ERROR] | lua error | CRASH`: 0 lines; `[Log end]` present.
- `bb-log warnings`: none. 29 consumes in each run.

Conclusion: PASS. Pre-release gate for v1.4.0 met.
```

### Run 2026-12-03-tower-autopilot-base-classes

```text
Run IDs: 2026-12-03-tower-autopilot-base-classes-1 to -4,
2026-12-04-tower-autopilot-base-classes-psyker-fix, -psyker-skip-log
Date (local): 2026-12-03 to 2026-12-04 (UTC+1)
Git commit: 08820ff (runs 1-4), c86a9d0 (psyker rerun), b6250c4 (skip-log rerun)
Log files: console-2026-12-03-22.30.34-b38b5287-ee10-4eb2-afb9-f50e9988b318.log (1),
console-2026-12-03-22.36.33-4ff17e18-ef58-48e9-b49f-f608e7028ccf.log (2),
console-2026-12-03-22.42.25-d024403d-6c76-43ea-8136-135111ab2689.log (3),
console-2026-12-03-22.48.16-8d1e4339-124b-4442-a62f-f66b252d0317.log (4),
console-2026-12-04-07.44.41-f7802459-6ce0-44da-a85f-218daf6de695.log (psyker rerun),
console-2026-12-04-07.52.45-8f1d035d-7e64-459b-8c6e-c1e95e93a6b5.log (skip-log rerun)
Machine: tower, cold boot per run
Autopilot: 300 s mission, testing preset, invulnerable, a scenario every 45 s
(mixed_horde_pressure, crusher_pack, mauler_weakspot, mixed_horde_pressure,
crusher_pack, mixed_horde_pressure)
Bot lineups: (1) veteran, zealot, zealot_chorus; (2) psyker, psyker_dome,
psyker_shriek; (3) ogryn, ogryn_gunlugger, adamant_charge; (4) adamant_stance,
psyker_shriek, ogryn_gunlugger; rerun as (2)

Startup and error checks: PASS
- BB warnings 0 and zero BetterBots errors in all five runs; no cold-boot hits.
- Vanilla lines only: the EventManager `event_state_splash_continue` teardown error
  (every autopilot log since 19:04), one `still has children attached` (4), one
  `PlayerDeath die called on player ... already dead` (2), and one orphaned-unit pair
  0.4 s after quit (rerun).

Template smoke (consumed counts):
- Run 1: Voice of Command 7, frag 9, Fury dash 6, Chorus 5, throwing knives 17,
  Stunstorm 3. Weapons in use: plasma gun, power sword p1_m2, Heavy Eviscerator
  (chainsword_2h_p1_m2), bolt pistol, flamer, relic blade (powersword_2h_p1_m1).
- Run 2: Scrier's Gaze 2, Venting Shriek 5, Telekine Dome 3, Smite
  (psyker_chain_lightning) fired, Brain Rupture (psyker_smite) 1. Weapons: EK staff
  (forcestaff_p3_m1), Inferno staff (forcestaff_p2_m1), forcesword_p1_m2,
  forcesword_2h_p1_m1, forcesword_2h_p1_m2.
- Run 3: Loyal Protector 7, Point-Blank Barrage 3, Break the Line 13, Arbites mine 5,
  Big Box of Hurt 3, Ogryn frag 1. Weapons: pickaxe, ripper, club p2_m3, stubber
  p1_m3, powermaul_p2_m1, shotgun_p4_m1.
- Run 4: Castigator's Stance 8, whistle 6, Venting Shriek 6, Point-Blank Barrage 4,
  Big Box of Hurt 3, Brain Rupture 2.

Psyker peril lock (run 2): FAIL, fixed in c86a9d0
- 45 peril-guard drops: bot3 (psyker_dome, forcesword_p1_m2) from 22:38:32 to
  22:39:17, bot2 for 8 s at 22:40:35. 18 start_attack, 10 light_attack, 9
  heavy_attack, 5 block, 3 special_action.
- The melee special prelude activated the force-sword special (0.5 peril at basic
  stats) against elites with no peril check, so bot3 sat at 0.91-1.0. At 0.99 the guard
  dropped every input except wield and vent, blocks and swings included. Bot3 went
  down three times; the run logged 7 revives and 1 death.
- After its death at 22:39:44, bot3 logged 62 `psyker_force_field_dome (weapon
  template lacks wield input: unarmed)` blocks, one every 2 s while dead. Expected,
  but noisy.

Psyker rerun (c86a9d0): PASS
- 0 peril-guard drops, 0 knockdowns, 0 revives. Bot3 peril peaked at 0.80 over 114
  heuristic samples; bot3 still used the force-sword special 8 times.
- Scrier's Gaze 4, Venting Shriek 9, Telekine Dome 7. Smite and Brain Rupture fired.
  19 dome attempts waited for an active Brain Rupture sequence, then fired.

Skip-log rerun (b6250c4): PARTIAL
- 0 BB warnings or errors, 0 peril-guard drops, 17 consumes. Bot2 reached 1.0 peril
  and bot3 0.97 while Smite and Brain Rupture were held for peril.
- 0 `skipped special_action prelude` lines: bot3's 5 force-sword specials all came
  in the first two minutes at low peril. The skip line is covered by
  melee_attack_choice_spec only.
- All three bots went down within 25 s in the 200 s crusher pack with grenadiers
  (bot4 first at 07:56:46, peril never above 0.5), and each was revived. Three psykers
  have no frontline; run 2 had 7 revives and the c86a9d0 rerun none.
- The game hung on quit: no `[Log end]`, teardown stalled on unreleased D3D12 render
  targets until killed (see debugging.md, "Unattended runs").

Conclusion: PASS. All ten base-class templates queued and consumed their combat
ability. Every cast ran on the testing preset, some through its overrides.
```

### Run 2026-12-03-tower-autopilot-dlc-classes-3

```text
Run ID: 2026-12-03-tower-autopilot-dlc-classes-3
Date (local): 2026-12-03 (UTC+1)
Git commit: a38744b (0a74474 plus a throwaway commit restoring a `cryptic_stance`
template; that template is not shipped)
Log file: console-2026-12-03-21.45.50-253d798c-a8a8-4e39-89e5-90c757784dab.log
Machine: tower, cold boot
Autopilot: 300 s mission, testing preset, invulnerable
Bot lineup: broker_stimm, cryptic_stance, cryptic_chordclaw

Startup and error checks: PASS
- BB warnings: 0; zero BetterBots errors.

Ability smoke:
- Precision Stance (cryptic_precision_stance): PASS, 5 queued, 5 consumed. Rules:
  `cryptic_precision_stance_hold->testing_profile_priority` 4,
  `->testing_profile_crowd` 1. The re-press guard held 8 times ("already active;
  re-press would end it"); 6 holds were `cryptic_precision_stance_block_melee_pressure`.
  Activations came only from testing-preset overrides, so the heuristic stays PARTIAL.
- Boom Bringer charge tracking (e9eaede): PASS, 3 `grenade charge consumed for
  broker_missile_launcher`.
- Stimm Supply: 5/5; 5 attempts blocked while the Boom Bringer sequence was active,
  then fired.
- Chordclaw Strike: 10/10.
- Cartel Special recharge (044d3f4): PASS. `bot slot 1 Stimm Lab points 24/30, Cartel
  Special recharge 63 s`; carried=true. The Stimm Supply bot held the syringe 4 times
  for the field and never self-used, by design: Stimm Supply's 60 s cooldown is below
  the 63 s recharge, so the hold rule always wins for broker_stimm. Self-use is
  validated on broker_rage (Skitarii 2 below).
- Servo-skull flamer order: 4 aimed, released (engine landing error 0.0-0.1 m) and
  consumed. One flamer aim was cancelled `too_close` 67 ms after the press; no aim was
  left stuck, and the next order 3 s later released normally (0a74474). Aim-decal
  suppression fired: `patched effect template companion_servo_skull_aim_on_ground_effect
  is_local_unit=false for bot`.
- Base servo-skull order (stance bot, no blitz node): 4 consumed.
- Skitarius bot names applied (Sigma-Rho 4, Psi-Delta 2).

Not seen: inject-ally order (no ally went down), Arc Grenade, Force Field.

Teardown `ERROR [WorldLevelDespawnManager] Unregistering orphaned unit` (3 per run with a Boom Bringer bot, 19.55.13, 20.10.34, 21.45.50): resolved as vanilla Boom Bringer discard debris (`launcher_prop`, one untracked unit per shot from `missile_launcher_effects.lua:53`, deleted at teardown by `world_level_despawn_manager.lua:177-190`); harmless and not caused by BetterBots.

Conclusion: PASS. Precision Stance, Boom Bringer charge tracking, the scaled Cartel
Special recharge, the orphaned-aim cancel and the base skull order validated. #8 and
#113 stay open for inject-ally, Arc Grenade, Force Field and balanced-preset casts.
```

### Run 2026-12-03-tower-autopilot-dlc-classes

```text
Run IDs: 2026-12-03-tower-autopilot-hive-scum-2, 2026-12-03-tower-autopilot-skitarii-1,
2026-12-03-tower-autopilot-skitarii-2
Date (local): 2026-12-03 (UTC+1)
Git commits: 8e25463 (Hive Scum 2, old templates), 78783f7 (Skitarii 1), abd1ef6
(Skitarii 2), all on dev/dlc-classes
Log files: console-2026-12-03-19.55.13-bee947fe-1a22-46df-b87e-78d4a817b93a.log (Hive Scum 2),
console-2026-12-03-20.10.34-f31e7ea6-d524-40db-8bb8-364474ef1372.log (Skitarii 1),
console-2026-12-03-21.11.36-3aa522ba-d812-40f6-9569-33873a07a3a2.log (Skitarii 2)
Machine: tower, cold boot each run
Autopilot plan (all three, from the log): preset=testing, invulnerable, duration 600 s,
interval 60 s, timeout 1100 s, scenarios mixed_horde_pressure, crusher_pack,
mauler_weakspot, mixed_horde_pressure, crusher_pack, mixed_horde_pressure,
mauler_weakspot, mixed_horde_pressure, crusher_pack
Bot lineup: broker_focus, broker_rage, broker_stimm (Hive Scum 2);
cryptic_discharge, cryptic_chordclaw, broker_stimm (Skitarii 1);
cryptic_discharge, cryptic_chordclaw, broker_rage (Skitarii 2)

Startup and error checks: PASS (all three)
- BB warnings: 0; zero BetterBots errors.

Hive Scum 2 (old templates):
- Desperado (broker_ability_focus_improved): 9/9 consumed. Rules: broker_focus_density 2,
  broker_focus_low_toughness 2, broker_focus_ranged_pressure 2, 3 testing-preset
  overrides of broker_focus_hold.
- Rampage! (broker_ability_punk_rage): 9/9. Rules: broker_rage_melee_pressure 5,
  broker_rage_elite_pressure 2, broker_rage_low_toughness 2.
- Stimm Supply (broker_ability_stimm_field): 10/10 queued and consumed. Every
  activation was a testing-preset override of stimm_hold (testing_profile_priority /
  testing_profile_crowd); no balanced Stimm Supply rule fired.
- Blinder (broker_flash_grenade_improved): 5 consumed. Chem Grenade (broker_tox_grenade): 2.
- Boom Bringer: fired all 3 shots, but no `grenade charge consumed` line, because the
  shot spends the charge as ammo. Fixed in e9eaede; not yet rerun.
- Cartel Special: absent; the old templates had no Stimm Lab picks.

Skitarii 1:
- Voltaic Emitter (cryptic_discharge): 8 consumed. Rules: cryptic_discharge_full_crowd 4,
  cryptic_discharge_full_elite 2, 2 testing-preset overrides.
- Chordclaw Strike (cryptic_chordclaw): 18/18 wield + instant_ability_use, all consumed.
  Rules: cryptic_chordclaw_priority_target, cryptic_chordclaw_chain, testing-preset
  overrides of cryptic_chordclaw_hold.
- Stimm Supply: 12/12, again only through testing-preset overrides.
- Servo-skull order: held as cryptic_servo_skull_order_unsupported; the targeted order
  did not exist at 78783f7 (added in 1b9d3e7).

Skitarii 2:
- Voltaic Emitter: 12 consumed. Rules: cryptic_discharge_full_elite 6,
  cryptic_discharge_full_crowd 5, 1 testing-preset override.
- Chordclaw Strike: 16/16. Rampage!: 8 (melee_pressure 5, elite_pressure 3).
  Chem Grenade: 3.
- Servo-skull order (cryptic_servo_skull_order): 1 flamer order aimed at an elite 9.8 m
  away, released (`engine landing_error=0.1`), `grenade charge consumed`. One more aim
  cancelled (too_close, 3.2 m). Inject ally not exercised: no ally went down (every
  other check held as no_disabled_ally or no_enemy_target).
- Cartel Special: `Cartel Special carried=true` at spawn; 3 consumes (`charge consumed
  (1 -> 0)`) from 5 attempts. One use timed out without a charge drop (cut off by
  Rampage!), one wield timed out and the retry 1 s later consumed.
- Skitarius bot names applied (Theta-Xi 5, Kappa-Lambda 21).

Bugs found and fixed after these runs:
- An orphaned skull-order aim could stay up forever with its ground decal visible to
  the host (0a74474; confirmed in run 3 above).
- Hive Scum template torsos were see-through under strap outfits (524b751).
- Boom Bringer shots were not counted as spent charges (e9eaede; confirmed in run 3).
- Cartel Special recharge always took the full 75 s on BetterBots template bots,
  because their profiles carried no Stimm Lab selection; templates now spend their
  Stimm Lab points (044d3f4; confirmed in run 3).

Conclusion: Desperado, Rampage!, Stimm Supply (activation path), Blinder, Chem Grenade,
Cartel Special self-use, Voltaic Emitter, Chordclaw Strike and the flamer skull order
PASS. Open after run 3: inject-ally order, Arc Grenade and Force Field (in no
template). #8 and #113 stay open.
```

### Run 2026-12-03-tower-autopilot-arbites-dome

```text
Run IDs: 2026-12-03-tower-autopilot-arbites-dome-balanced,
2026-12-03-tower-autopilot-arbites-dome-testing,
2026-12-03-tower-autopilot-arbites-dogs, 2026-12-03-tower-autopilot-cold-boot-first
Date (local): 2026-12-03 (UTC+1)
Git commits: 92219ff (balanced), 2d627fc (testing: catalog item ids), 9374950 (dogs),
d0d89cb (cold boot)
Log files: console-2026-12-03-16.10.57-ef7148b0-ed3e-4d7c-ae74-f95a79182970.log (balanced),
console-2026-12-03-16.28.04-5abe76ad-beef-4788-ad6e-0c35b269bdce.log (testing),
console-2026-12-03-16.35.16-5863500f-012c-4c4e-bedb-2f5a4776d1b7.log (dogs),
console-2026-12-03-16.39.24-ebc09d44-32a3-4231-a633-d9366180ffaf.log (cold boot)
Machine: tower; load order dmf, SoloPlay, Tertium4Or5, BetterBots (cold boot: BetterBots
right after dmf)
Commands: scripts/autopilot.sh --bots psyker_dome,adamant_charge,adamant_drone
--invulnerable --duration 300 --interval 40 --timeout 800 --scenarios
mixed_horde_pressure,crusher_pack,mixed_horde_pressure,mauler_weakspot,
mixed_horde_pressure,crusher_pack (balanced; the second run adds --preset testing);
scripts/autopilot.sh --bots adamant_charge,adamant_drone,psyker_dome --invulnerable
--duration 150 --interval 60 --timeout 600 --scenarios mixed_horde_pressure,crusher_pack;
scripts/autopilot.sh --load-order first --bots adamant_charge,psyker_dome,veteran
--invulnerable --duration 120 --interval 40 --timeout 600 --scenarios
mixed_horde_pressure,crusher_pack
Bot lineup / abilities: BetterBots profiles psyker_dome (Telekine Dome + Smite),
adamant_charge (charge + whistle), adamant_drone (drone + shock mine); veteran (shout +
krak) in the cold boot

Startup and error checks: PASS (all four)
- BB warnings: 0; zero [ERROR], `rehook active`, `lua error`, `CRASH`; `[Log end]` present.

Ability smoke, balanced / testing:
- 6 / 12 Arbites charge, 5 / 6 whistle, 3 / 5 drone, 2 / 2 shock mine, 0 / 5 dome
- The balanced dome never fired: `force_field_block_safe` holds while toughness is
  above 0.80. The testing preset turned it into `testing_profile_priority` and
  `testing_profile_crowd` casts. The `fallback item blocked psyker_force_field_dome
  (grenade sequence active for psyker_smite)` lines are logged before the heuristic
  runs and do not mean the dome wanted to fire.

Review findings (docs/dev/review-2026-11.md), balanced / testing:
- F05 PASS (Arbites): `fallback validated adamant_charge (charge_nav=clear, ...)` 6 / 12,
  one of them `endpoint=lunge_forward_wall`. Testing also logged 17
  `charge_nav=projection_failed` blocks (plus 16 cached), one every 2 s from 16:31:11
  to 16:31:42, then a clear validation. Positions are not logged; it reads as one bot
  facing a drop.
- F07 PASS (companion): `deferred companion tag` 20 / 11, engine rejections 25 / 12
- F13 PASS: zero `redirected wield_slot` across 8 drone and 5 dome casts
- R6 PASS: zero `blocked weapon switch while keeping adamant_whistle`
- F20 PASS: `patched opportunity reaction times` at load (min=2, max=4) and at mission
  entry (min=1, max=3) in both runs

Profile fixes:
- Balanced run: Arbites melee resolved traits=0 and traits=1, every default Blessed
  Bullet curio traits=0 perks=0. The template ids were trait names, not item ids
  (fixed in 0806097). Testing run: every weapon traits=2 perks=2, every curio
  traits=1 perks=3. The cold boot shows the Veteran's three Blessed Bullet curios at
  traits=1 perks=3 as well.
- Arbites dogs were invisible with `<Missing Name>` nameplates in the first two runs
  (no companion slots or name in the base-game bot profile). The dogs run, after
  9374950: `bot slot 1 → adamant_charge (companion Warrant, gear
  .../companion_dog_set_03_var_01)`; dogs visible and named (checked by eye).

Conclusion: PASS. F05 (Arbites), F07 companion, F13, R6 and F20 validated. The
Ogryn F05 path is still unexercised.
```

### Run 2026-12-03-tower-autopilot-review-fixes

```text
Run IDs: 2026-12-03-tower-autopilot-review-fixes-first,
2026-12-03-tower-autopilot-review-fixes-last
Date (local): 2026-12-03 (UTC+1)
Git commit: 1b9843e (main with the 2026-11 review fixes merged)
Log files: console-2026-12-03-15.20.21-eb523035-f484-4b57-a1be-e4ff68ed0d9e.log (first),
console-2026-12-03-15.31.33-4e410184-3b99-4783-b86d-bc4a20fac23b.log (last)
Machine: tower, same mod versions as the v1.2.4 tower runs below
Commands: scripts/autopilot.sh --load-order first --invulnerable --duration 600
--interval 75 --scenarios crusher_pack,mixed_horde_pressure,mauler_weakspot,
poxburster_push,mixed_horde_pressure,crusher_pack,daemonhost_passive_near;
scripts/autopilot.sh --load-order last --invulnerable --duration 240 --interval 40
--scenarios poxburster_push,mixed_horde_pressure,crusher_pack,mauler_weakspot,
mixed_horde_pressure
Bot lineup / abilities: bot 2 Zealot (relic + throwing knives), bot 3 Veteran
(stance + krak), bot 4 Ogryn (charge + Big Friendly Rock)

Startup and error checks: PASS (both orders)
- BB warnings: 0; zero `rehook active`, `lua error`, `CRASH`; `[Log end]` present.
  The first run's only [ERROR] is DMF's developer-console line; the option was off
  for the second run, which has no [ERROR] line.

Ability smoke: PASS
- first: 15 Veteran stance, 14 knives, 13 rock, 5 krak, 3 relic
- last: 13 knives, 7 rock, 6 Veteran stance, 4 relic, 3 krak

Review findings (docs/dev/review-2026-11.md), first / last:
- F01 PASS: every Veteran stance consume follows `fallback queued
  veteran_combat_ability` (15/15, 6/6)
- F03 PASS: `melee defend kept for high-threat attacker` 2 / 0
- F04 PASS: Krak rules seen are hold, block_melee_range and priority_target; no Krak
  `_priority_pack`
- F07 PARTIAL: 44 pings / 193 engine rejections (first), 16 / 18 (last); repeated
  rejections for one bot are at least 1.99 s apart. No companion deferral (no Arbites).
- F09 PASS: `zealot_relic_hazard` 2 / 1, each 5-9 s after mixed_horde_pressure's
  grenadier fire
- F11 PASS: `ledge_no_mesh` 2 / 3
- F14 PASS: `health station interaction skipped: ally needs aid` 9 / 0
- R1 PASS: `poxburster suppressed, retargeted` 2 / 0
- R2 PASS: `policy re-check on kept target` 2 / 1
- R5 PASS: `fallback item blocked (bot is interacting)` 8 / 0,
  `fallback item suppressed` 76 / 9
- R7 PASS: knives `no_los` 130 / 50
- F17 INCONCLUSIVE: the live speed is read in the first aim frames, while
  AimProjectile still lerps speed_initial to speed_maximal (rock 33.3/34.9 live vs 47.1
  modelled; Krak 26.0 vs 30.0)
- F20: one `patched opportunity reaction times` line per run at mod load; the
  mission-entry line was dropped by the debug throttle (fixed in 482399d)

Conclusion: PASS for both load orders. F05, F13, R6 and the F07 companion path need the
dome/Arbites lineup run; Ogryn F05 was never exercised (the Ogryn charge was held as
`target_too_close`).
```

### Run 2026-12-03-tower-autopilot-cold-boot-pair

```text
Run IDs: 2026-12-03-tower-autopilot-cold-boot-betterbots-first,
2026-12-03-tower-autopilot-cold-boot-betterbots-last
Date (local): 2026-12-03 (UTC+1)
Date (UTC): 2026-12-03
Git commit: tree of 806d971 before it was rebased onto fix/review-2026-11 (the 2026-11
review fixes were not in this build)
Log files: console-2026-12-03-13.38.15-2185a4e8-d6f6-4a30-9d04-b080ac995ada.log (first),
console-2026-12-03-13.43.32-8ecd96e4-f679-48fc-99f0-3ba05048ebc4.log (last)
Machine: tower, same mod versions as the v1.2.4 tower runs below
Load order: dmf, BetterBots, SoloPlay, Tertium4Or5 (first); dmf, SoloPlay, Tertium4Or5,
BetterBots (last), set and restored by scripts/autopilot.sh --load-order
Command: scripts/autopilot.sh --load-order <first|last> --invulnerable --duration 240
--interval 60 --scenarios crusher_pack,mixed_horde_pressure,mauler_weakspot
Bot lineup / abilities: bot 2 Zealot (relic + throwing knives), bot 3 Veteran
(stance + krak), bot 4 Ogryn (charge + Big Friendly Rock)

Startup and error checks: PASS (both orders)
- Unattended cold boots, no hot reload; one title continue each, mission started
  about 35 s after the plan loaded
- BB warnings: 0; the only [ERROR] line is DMF's developer-console message; zero
  `rehook active`, `lua error`, `CRASH`; `[Log end]` present
- mods/mod_load_order.txt restored to SoloPlay, Tertium4Or5, BetterBots afterwards

Ability smoke: PASS
- first: 6 friend_rock, 4 krak, 3 veteran stance, 1 knives, 1 relic
- last: 13 knives, 7 veteran stance, 6 friend_rock, 3 krak, 1 relic
- relic channel ran 3.67 s in both runs, each with one
  `kept zealot_relic action on bot node exit (sequence lock)`

Conclusion: PASS for both load orders.
```

### Run 2026-12-03-tower-autopilot-relic-node-exit

```text
Run ID: 2026-12-03-tower-autopilot-relic-node-exit
Date (local): 2026-12-03 (UTC+1)
Git commit: 49155e1 (relic node-exit fix) before the rebase onto fix/review-2026-11, plus
the first autopilot title gate
Log file: console-2026-12-03-13.27.01-2c89c34a-3f1a-4d10-8be7-bce0a69b4a11.log
Load order: dmf, BetterBots, SoloPlay, Tertium4Or5 (BetterBots first)
Command: scripts/autopilot.sh --load-order first --invulnerable --duration 600
--interval 75 (7 scenarios: crusher_pack, mixed_horde_pressure x3, mauler_weakspot,
poxburster_push, crusher_pack)
Bot lineup: same as above

Relic channel (#2 from the v1.2.4 tower runs): PASS
- 5 channels, 5 relic consumes; every `relic channel ended for bot 2` shows
  `reason=new_interrupting_action, time_in_action=3.67, new_action_kind=unwield_to_previous`
- 4 `kept zealot_relic action on bot node exit (sequence lock)`, each 3.7 s before
  its channel end. Before the fix a node exit cut a channel at 2.40 s
  (`reason=bot_left_node`, console-2026-12-03-13.11.20).
- no knife throw interrupted a channel (13 knife consumes in the run)

Logging:
- `ranged ammo gate lowered` 3 times (once per bot); `ranged permitted with lowered
  ammo gate` 0 (no ranged check landed between the 20% and 50% gates)

Error checks: FAIL, fixed afterwards
- 13 `[MOD][BetterBots][ERROR] ... Cannot access property "state" on destroyed object of
  type StateTitle` at 13:27:22.6-22.9: the title view outlives StateTitle by a few
  frames. The autopilot now stops reading the title state on StateTitle exit; the
  cold-boot pair above is clean.

Earlier autopilot development runs (same day): 12:55 first end-to-end run; 13:07 froze
at the first scenario spawn (explicit nil traverse logic to GwNavQueries.raycast); 13:11
navmesh clamp confirmed (3 of 3 crushers, 9 of 20 horde units stopped at a wall), player
died at 13:13:42 with the mortal default.
```

### Run 2026-12-03-v1.2.4-tower-cold-boot-betterbots-last

```text
Run ID: 2026-12-03-v1.2.4-tower-cold-boot-betterbots-last
Date (local): 2026-12-03 (UTC+1)
Date (UTC): 2026-12-03
Git commit: 8dc4405b8a1df1bb97fe3f64de8bcbca78ffc963 (v1.2.4 code + docs-only commits)
Log file: console-2026-12-03-10.16.11-b54feb80-7109-44a6-8bbe-8d5567341efc.log
Machine: fresh Linux install (Arch, RTX 4070, Proton Experimental), DML 26.06.24 +
dtkit-patch 0.1.8, DMF 26.10.22, SoloPlay 2.6.11, Tertium4Or5 26.10.12
Load order: dmf, SoloPlay, Tertium4Or5, BetterBots (BetterBots last)
Bot lineup / abilities: bot 2 Zealot (relic + throwing knives), bot 3 Veteran
(stance + krak), bot 4 Ogryn (charge + Big Friendly Rock)
Map + difficulty: cm_archives, challenge 5 / resistance 4 (about 3 minutes in mission)

Startup and error checks: PASS
- `BetterBots loaded` at 10:16:18.000 after a full game restart, no hot reload
- BB warnings: 0; only error line is DMF's `(developer console) could not get the
  console system menu`; zero `rehook active`, `lua error`, `CRASH`; `[Log end]` present

Ability smoke: PASS
- consumes: 2 `zealot_throwing_knives`, 1 `zealot_relic`, 1 `veteran_krak_grenade`,
  1 `veteran_combat_ability_stance`, 1 `ogryn_grenade_friend_rock`
- 8 combat holds with expected rule names (Ogryn charge too-close/hold, Veteran
  stance hold/surrounded)

Findings:
- Relic channel ended early: channel queued 10:20:14.992, charge consumed 15.014,
  still active at 17.011 (`blocked weapon switch while keeping zealot_relic active`),
  but at 17.393 the grenade gate let `zealot_throwing_knives` wield and a knife was
  consumed at 17.665, about 2.7 s into a 3.67 s channel. Cause not yet pinned;
  `ActionZealotChannel.finish` is now logged (`relic channel ended for bot ...`).
- `tostring(unit)` gave every human player character the same
  `[Unit '#ID[f888cbd0f5a35360]']`, so log lines could not name the bot and the
  Veteran's krak `grenade_wield:<unit>` line was throttled behind the Zealot's knife
  wield 0.3 s earlier. Fixed with `Debug.unit_label`.

Conclusion: PASS for the BetterBots-last cold boot on the new machine.
- Not exercised: `released grenade weapon lock for interaction`,
  `released weapon lock for forced slot_unarmed`, BT-enter gate, relic double-spend,
  Gunlugger stance, team cooldown stagger.
```

### Run 2026-12-03-v1.2.4-tower-cold-boot-betterbots-first

```text
Run ID: 2026-12-03-v1.2.4-tower-cold-boot-betterbots-first
Date (local): 2026-12-03 (UTC+1)
Date (UTC): 2026-12-03
Git commit: 8dc4405b8a1df1bb97fe3f64de8bcbca78ffc963 (v1.2.4 code + docs-only commits)
Log file: console-2026-12-03-10.01.19-6770802d-3526-481e-9fa4-3cbd45541526.log
Machine: same as the BetterBots-last run above
Load order: dmf, BetterBots, SoloPlay, Tertium4Or5 (BetterBots first)
Bot lineup / abilities: bot 2 Psyker (force field dome + smite), bot 3 Veteran
(shout + frag), bot 4 Ogryn (charge + Big Friendly Rock)
Map + difficulty: cm_archives, challenge 5 / resistance 4

Startup and error checks: PASS
- `BetterBots loaded` at 10:01:26.630 after a full game restart; a second
  `BetterBots loaded` at 10:11:36.561 is the deliberate Ctrl+Shift+R hot reload,
  which also worked
- BB warnings: 0; only error line is DMF's developer-console message; zero
  `animation_event failed`, `airtime_bwd`, `mid_reload_finished`, `Lua Error`, `CRASH`
- `/bb_state` printed without error

Ability smoke: PASS
- consumes: 14 `veteran_combat_ability_shout`, 12 `ogryn_grenade_friend_rock`,
  2 `veteran_frag_grenade`, 1 `psyker_force_field_dome`
- dome ran its full item sequence: wield, aim_force_field, place_force_field,
  unwield_to_previous
- 27 combat holds with expected rule names

Conclusion: PASS for the BetterBots-first cold boot on the new machine.
- Ogryn charge never fired: every evaluation held (`ogryn_charge_hold`,
  `ogryn_charge_block_target_too_close`).
```

### Run 2026-07-25-v1.2.3-airgpu-hardened-build

```text
Run ID: 2026-07-25-v1.2.3-airgpu-hardened-build
Date (local): 2026-07-25
Date (UTC): 2026-07-25
Git commit: 60fe30c plus the uncommitted interaction-exemption and animation-event
guard changes. The transferred `BetterBots.zip` was CRC-compared file by file
against a fresh `make package` of the working tree and matches exactly, so the run
did exercise the hardened code. It does not correspond to any commit hash.
Log file: console-2026-07-25-13.16.17-5352d88b-ea15-4e9d-bb55-1bac35cab614.log
Load order: dmf, BetterBots, SoloPlay, Tertium4Or5 (BetterBots first AGAIN)
Bot lineup / abilities: three Ogryn bots, Point-Blank Barrage + Big Friendly Rock
Map + difficulty: dm_rise, challenge 5 / resistance 4, second mission in session

Startup and error checks: PASS
- `BetterBots loaded` at 13:16:23.147, no rehook or hook-install warnings
- Error lines: 0, BB warnings: 0
- zero `animation_event failed`, `airtime_bwd`, `mid_reload_finished`, `Lua Error`,
  `CRASH`, `[ERROR]`
- zero `suppressed failed bot anim_event`, so the new guard never had to act

Ability activity: 7 Rock throws, 3 stance activations, 39 combat holds

Stance-vs-grenade exclusion: PASS, third independent confirmation
- 6 x `fallback ability blocked: grenade sequence active for
  ogryn_grenade_friend_rock`
- the reverse direction (`grenade blocked: combat ability active`) did not appear
  in this run; it has live evidence from the 12:03 and 12:23 runs

Still not exercised:
- `released weapon lock for forced slot_unarmed`
- `released grenade weapon lock for interaction` (new exemption; needs a bot
  interaction that starts inside a throw window)
- `BT enter blocked … grenade sequence active`

Conclusion: the hardened build is clean across a cold boot and a full mission, but
this is the fourth consecutive BetterBots-first run. The load order gate is still
open. The observed order is exactly alphabetical, which is what a regenerated
`mod_load_order.txt` would produce, so verify the file was not rewritten by
`toggle_darktide_mods.bat` after being edited.
```

### Run 2026-07-25-v1.2.3-airgpu-poxburster-push-disabled

```text
Run ID: 2026-07-25-v1.2.3-airgpu-poxburster-push-disabled
Date (local): 2026-07-25
Date (UTC): 2026-07-25
Git commit: 60fe30c715254360500f4aec45fed6da3589ac54
Log file: console-2026-07-25-12.23.16-c61c5c42-d526-46b4-bbf8-5be1ed1ce24d.log
Load order: dmf, BetterBots, SoloPlay, Tertium4Or5 (BetterBots first)
Bot lineup / abilities: same three Ogryn bots, Point-Blank Barrage + Big Friendly
Rock
Map + difficulty: dm_rise, challenge 5 / resistance 4, with `/bb_scenario`
`crusher_pack`, `mauler_weakspot` (x3), and `poxburster_push` (x4)
Settings deviation: `enable_poxburster` off — the four `poxburster_push` spawns
produced no `pushing poxburster` or `suppressed poxburster` lines, unlike the
12:03 run

Startup and error checks: PASS
- Error lines: 0, BB warnings: 0
- zero `animation_event failed`, `airtime_bwd`, `mid_reload_finished`, `Lua Error`,
  `CRASH`, `[ERROR]`

Ability activity: 12 Rock throws, 3 stance activations, 62 combat holds (58
`ogryn_gunlugger_block_melee_pressure`)

Stance-vs-grenade exclusion: PASS, second independent confirmation
- 2 x `grenade blocked: combat ability active`
- 4 x `fallback ability blocked: grenade sequence active for
  ogryn_grenade_friend_rock`

Forced `slot_unarmed` release: STILL NOT EXERCISED
- zero `released weapon lock for forced slot_unarmed` despite the poxburster
  defence being off
- three bot revives of the downed player completed normally (bots 2, 3, 4), so
  interactions did occur, but none began while a bot held the grenade slot

Regression checks:
- revive/rescue: PASS (`rescue interaction succeeded` x3)
- second mission without restart: PASS
- Lua errors: no

Conclusion: the stance/grenade exclusion is confirmed twice on independent runs.
The release branch remains unobserved in game. The marker only prints when the lock
is actually held at the moment of the forced wield, so its absence means the
collision never occurred, not that the branch failed.
```

### Run 2026-07-25-v1.2.3-airgpu-rock-gunlugger-betterbots-first

```text
Run ID: 2026-07-25-v1.2.3-airgpu-rock-gunlugger-betterbots-first
Date (local): 2026-07-25
Date (UTC): 2026-07-25
Git commit: 60fe30c715254360500f4aec45fed6da3589ac54
Log file: console-2026-07-25-12.03.35-9349ee8c-80de-4105-8f72-a9eabb97c94f.log
Load order: dmf, BetterBots, SoloPlay, Tertium4Or5 (BetterBots first)
Bot lineup / abilities: all three Tertium slots assigned the same Ogryn character
(`Sumsi`, character_id `aef1aa3b-…`) with `ogryn_ranged_stance` (Point-Blank
Barrage) and `ogryn_grenade_friend_rock` (Big Friendly Rock). BetterBots logged
`preserving external profile` for slots 1-3, so its own template did not apply.
Map + difficulty: dm_rise, challenge 5 / resistance 4, two missions in one session,
plus `/bb_scenario mixed_horde_pressure`, `poxburster_push`, and `crusher_pack`

Startup and error checks: PASS
- `BetterBots loaded` at 12:03:40.625, no rehook or hook-install warnings
- Error lines: 0, BB warnings: 0
- zero `animation_event failed`, `airtime_bwd`, `mid_reload_finished`, `Lua Error`,
  `CRASH`, `[ERROR]`

Ability activity: 7 stance activations (5 `ogryn_gunlugger_armor_pen_target`,
2 `ogryn_gunlugger_fire_shots_pressure`), 8 Rock throws, 23 combat holds

Stance-vs-grenade exclusion (the `mid_reload_finished` path): PASS
- 5 x `grenade blocked: combat ability active`
- 2 x `fallback ability blocked: grenade sequence active for
  ogryn_grenade_friend_rock`
- tightest interleave at 12:14:19: grenade blocked at .751, stance charge consumed
  at .780, ability blocked at .890, grenade wield queued at .890, Rock released at
  12:14:20.671 and its charge consumed at .912 — the two sequences serialized
  inside 150 ms instead of sharing the slot

Forced `slot_unarmed` release (the `airtime_bwd` path): NOT EXERCISED
- zero `released weapon lock for forced slot_unarmed`
- `/bb_scenario poxburster_push` ran three times and every attempt ended in
  `pushing poxburster (bypassed outnumbered gate)`, so no bomber ever detonated on
  a bot. The mod's own poxburster defence blocks the state that triggers this path.

BT-enter gate: NOT EXERCISED
- zero `BT enter blocked … grenade sequence active`; all 7 stance activations came
  through the template fallback path, so the vanilla BT enter hook never contended
  with a live grenade sequence.

Conclusion: the reported stance/grenade collision is covered by live evidence. The
disruptive-state release and the BT-enter gate are still only covered by unit tests,
and the BetterBots-last cold boot has not run. Release gate stays closed.
```

### Run 2026-07-24-v1.2.3-airgpu-cold-boot-betterbots-first

```text
Run ID: 2026-07-24-v1.2.3-airgpu-cold-boot-betterbots-first
Date (local): 2026-07-24
Date (UTC): 2026-07-24
Git commit: 60fe30c715254360500f4aec45fed6da3589ac54
Log file: console-2026-07-24-06.56.15-59af983b-57cf-4daa-a94e-b01b877dfd70.log
Load order: dmf, BetterBots, SoloPlay, Tertium4Or5 (BetterBots first)
Bot lineup / abilities: BetterBots profile templates only (no Tertium character
assigned) — bot 2 Zealot (dash + fire grenade), bot 3 Psyker (stance + smite),
bot 4 Ogryn (`ogryn_taunt_shout` + `ogryn_grenade_frag`)
Map + difficulty: dm_rise, challenge 5 / resistance 4

Startup and error checks: PASS
- `BetterBots loaded` at 06:56:21.876, no rehook or hook-install warnings
- Error lines: 0, BB warnings: 0
- zero `animation_event failed`, `airtime_bwd`, `mid_reload_finished`, `Lua Error`,
  `CRASH`

Ability smoke: PASS
- 3 activations / 3 charge consumes: `zealot_targeted_dash_improved_double`,
  `psyker_overcharge_stance`, `ogryn_taunt_shout`
- 10 combat holds with expected rule names

v1.2.3 coordination markers: PARTIAL
- grenade-vs-ability exclusion fired once for a Zealot fire grenade
- no `released weapon lock for forced slot_unarmed` — the catapult/ledge/disabled
  release path was never entered

Conclusion: INCONCLUSIVE for the v1.2.3 gate.
- The Ogryn bot came from BetterBots' own `ogryn` profile template
  (`bot_slot_3_profile` default), which is Loyal Protector + frag bomb. The two
  reported crash signatures need Point-Blank Barrage (`ogryn_special_ammo`) and
  Big Friendly Rock (`ogryn_grenade_friend_rock`), so neither reported path could
  run. Assigning a real Ogryn character through the Tertium `character_N` setting
  is the only way to change a bot's build; BetterBots yields any slot whose profile
  has a backend `name`.
- The BetterBots-last cold boot is still outstanding.
```

### Run 2026-06-27-v1.2.2-airgpu-pocketable-safe-hook

```text
Run ID: 2026-06-27-v1.2.2-airgpu-pocketable-safe-hook
Date (local): 2026-06-27
Date (UTC): 2026-06-27
Git commit: 5ccc983 (v1.2.2-test.2, staged full test bundle)
Log file: console-2026-06-27-15.03.17-28b4576c-7ef4-4e68-94a3-7db109049ce4.log
Environment: airgpu Windows 11, SoloPlay + Tertium4Or5/Tertium6 setup from staged test bundle
Bot lineup / abilities: mixed SoloPlay bot squad; log shows zealot_dash, psyker_overcharge_stance, ogryn_taunt_shout, zealot_fire_grenade, psyker_smite
Map + difficulty: transit / mission_dm_rise segment; exact difficulty not recorded

Regression checks:
- fresh launch / startup load: PASS (`BetterBots loaded` at 15:03:23)
- duplicate startup spam: no
- old pocketable safe-hook spam: PASS
  - `safe_hook`: 0
  - `bad argument #1 to '__index'`: 0
  - `pocketable_pickup.lua:110`: 0
  - `[MOD][BetterBots][ERROR]`: 0
- pocketable hot path: PASS
  - perf report: `pocketable_pickup 202.000 ms total (28584 calls, 7.1 us/call)`
  - pickup evidence: `assigned proactive mule pickup for syringe_power_boost_pocketable`; `mule pickup success: syringe_power_boost_pocketable (bot=2)`
- ability/grenade smoke: PASS
  - `fallback queued zealot_dash` x12, `charge consumed for zealot_targeted_dash_improved_double` x11
  - `fallback queued psyker_overcharge_stance` x5, `charge consumed for psyker_overcharge_stance` x5
  - `fallback queued ogryn_taunt_shout` x5, `charge consumed for ogryn_taunt_shout` x5
  - `grenade external action confirmed for psyker_smite` x1
  - `grenade charge consumed for zealot_fire_grenade` x3
- Lua errors: no BetterBots traceback; unrelated engine/network `AdaptiveClockHandler` panic and shutdown PSO/resource warnings present

Conclusion:
- Promote v1.2.2 pocketable safe-hook fix to stable release.
```

### Run 2026-05-02-daemonhost-hazard-smart-tag-closure

```text
Run ID: 2026-05-02-daemonhost-hazard-smart-tag-closure
Date (local): 2026-05-02
Date (UTC): 2026-05-02
Git commit: dev/post-v1.0 local branch before commits 82ceb32/a8453fb
Log file: console-2026-05-02-14.33.58-fe67c8a9-b7bf-472f-8848-c73f3602b77a.log
Map + difficulty: targeted daemonhost scenario plus live hazard/smart-tag checks

#17 daemonhost avoidance: PASS / CLOSED
- daemonhost classifier accepted the scenario DH as non-aggroed:
  - `daemonhost scan candidate ... breed=chaos_daemonhost alive=true aggro_state=passive stage=1 ... accepted=true`
  - later repeats at `stage=2` and `stage=4`
- movement safety fired while the DH was non-aggroed: repeated `movement safety steered away from daemonhost`
- mixed-target keepout fired after a Mauler spawn near the DH:
  - `target near daemonhost scan target=renegade_executor ... bucket=inner`
  - `ranged suppressed (target near dormant daemonhost)`
  - `grenade held ... rule=daemonhost_nearby_target` for Ogryn frag, Zealot fire grenade, Veteran krak, and Psyker smite
  - `fallback held zealot_dash (rule=daemonhost_nearby_target)` and `fallback held ogryn_taunt_shout (rule=daemonhost_nearby_target)`
- mixed-target melee remained available for self-defense

#107 hazard movement safety: PASS / CLOSED
- `hazard_prop triggered ...`
- vanilla/BetterBots threat path stored bot threats: `aoe_threat accepted ...`
- movement consumed them: `aoe_threat consumed ... move=... escape=...`
- ledge endpoint guard fired: `movement safety blocked unit=<slot> reason=ledge_ray_blocked`
- daemonhost close movement steering was validated in the same movement-safety pass

#96 smart-tag item bridge: PASS / CLOSED
- explicit supported item tags routed to bots:
  - `smart-tag pickup routed syringe_speed_boost_pocketable to bot 3/4/5 (family=slot_order)`
  - `smart-tag pickup routed syringe_power_boost_pocketable to bot 2/3/5 (family=slot_order)`
- no `bot_dead` rejection appeared in this run
- same run exposed duplicate `BotOrder.pickup` rehook warnings; fixed afterward in `a8453fb`

Conclusion:
- Closed `#17`, `#96`, `#100`, and `#107` on GitHub on 2026-05-02.
- Do not close `#92` from this evidence; it remains too niche / under-observed unless a cheap scenario exposes the weakspot marker.
```

### Run 2026-05-02-daemonhost-passive-scenario-01

```text
Run ID: 2026-05-02-daemonhost-passive-scenario-01
Date (local): 2026-05-02
Date (UTC): 2026-05-02
Git commit: da19d7a+ (local dirty tree: passive daemonhost scenario + weakspot crash fix)
Log file: console-2026-05-02-09.54.51-c4128d88-f30f-413a-83f9-5e8a38987e40.log
Map + difficulty: targeted `/bb_scenario daemonhost_passive_near`

#17 daemonhost avoidance: FAIL before follow-up fix
- scenario spawned `chaos_daemonhost` via `daemonhost_passive_near` at t=17.2115
- first daemonhost combat appeared ~18s later:
  - `bot 4 pinged chaos_daemonhost (reason: target_enemy)`
  - `bot 5 pinged chaos_daemonhost (reason: target_enemy_focus_target_override)`
  - weapon/grenade actions followed against `target_breed=chaos_daemonhost` (`zoom`, `shoot_pressed`, Ogryn rock, Veteran krak, Assail, melee attacks)
- no `dormant_daemonhost` skip/suppress marker appeared before the attacks
- follow-up code fix adds a central `weapon_action` guard for current `target_enemy` = non-aggroed daemonhost. Later 2026-05-02 retests still lacked `daemonhost_nearby` / keepout markers while the player circled the passive DH, then blocked ranged better but still allowed Krak grenades and Zealot dash toward a Mauler inside the awake-but-not-aggroed DH zone. Follow-up code now also scans `Managers.state.minion_spawn:spawned_minions()` when side lookup is missing, logs `daemonhost scan source` / `daemonhost scan candidate` classifier diagnostics, logs `target near daemonhost scan` once per bot+target+daemonhost+range bucket, blocks ranged fire at non-daemonhost targets inside dormant DH keepout, blocks grenade/blitz decisions with `daemonhost_nearby_target`, and blocks charge/dash endpoints with `charge_nav=daemonhost_target_near`. Re-test should pass only if the next passive/awake run shows `target near daemonhost scan`, `movement safety steered away from daemonhost`, `ranged suppressed (target near dormant daemonhost)`, `fallback blocked <charge_template> (charge_nav=daemonhost_target_near)`, `blocked foreign weapon action ... daemonhost_avoidance ... dormant=true`, or `daemonhost_nearby_target`, with no damaging weapon/grenade release or dash into enemies inside its keepout zone. If those suppression markers are absent, inspect `daemonhost scan source` and `daemonhost scan candidate` first.

#107 hazard movement safety: code-complete after this failed run; live re-test pending
- the follow-up branch now adds daemonhost keepout steering, buffered fused-barrel AoE threats, and nav/drop endpoint blocking for pending dodge output only. A 2026-05-02 retest showed generic movement endpoint blocking misclassified stairs/downhill traversal as `ledge_drop`, so normal movement now fails open.
- re-test should check `/bb_scenario daemonhost_passive_near` plus a mission segment with barrels, floor hazards, and ledges
- expected markers: `movement safety steered away from daemonhost`, `daemonhost scan source`, `daemonhost scan candidate`, `target near daemonhost scan`, `ranged suppressed (target near dormant daemonhost)`, `fallback blocked <charge_template> (charge_nav=daemonhost_target_near)`, `daemonhost_nearby_target`, `hazard_prop buffered threat`, `aoe_threat consumed`, and `movement safety blocked`
```

### Run 2026-04-29-post-v1-validation-rollup

```text
Run ID: 2026-04-29-post-v1-validation-rollup
Date (local): 2026-04-29
Date (UTC): 2026-04-29
Git commit: dev/post-v1.0 April 29 validation branch
Log files:
- console-2026-04-29-16.32.07-a435de8b-052f-4722-89b6-60c12c07c3a9.log
- console-2026-04-29-16.58.08-db4d37bd-80f0-4296-91c1-d15b5c5a0e50.log
- console-2026-04-29-17.10.48-79271f1d-b285-428d-82a3-5f42e970f3b9.log
- console-2026-04-29-17.58.08-8271338f-2e3d-413f-9bda-b7f2fa277afd.log
- console-2026-04-29-18.20.42-2637bc0d-fa9c-4ef1-81ac-948f5e33f7bb.log
- console-2026-04-29-18.46.59-5cba60d0-4e7b-472c-9070-8ea2d4fa4159.log
- console-2026-04-29-19.11.14-595beab0-65b3-4115-9dcd-9a8514037073.log

Regression checks:
- BetterBots warnings: no in latest checked run (`./bb-log warnings` = none)
- Lua errors: no in latest checked run (`./bb-log errors` = none)

#108 rescue priority:
- PASS
  - key lines / timestamps: `17:14:31.929 ... [bot=2] human revive priority assigned ... reason=mission_critical distance=4.1089`
  - follow-up pathing/interaction: `17:14:32.034 ... sprint START (ally_rescue)`, `17:14:33.178 ... shield (revive) dist=10.9`, and `17:14:33.289 ... grenade blocked: interacting with [Unit '#ID[f888cbd0f5a35360]']`
  - repeat evidence: second revive-pressure window at `17:18:55.294` assignment, `17:18:55.338` ally-rescue sprint, `17:18:55.565` shield, and `17:18:55.790` interacting block on the same human unit
  - note: the log does not print a literal vanilla `do_revive` marker, but the assignment -> ally-rescue sprint -> shield/interacting sequence validates the BetterBots seam and shows vanilla interaction ownership took over

#106 perf cap:
- PASS
  - mission-end `bb-perf:auto` totals across April 29: `116.5`, `79.3`, `98.1`, `90.2`, `90.1`, `102.2`, `95.7 us/bot/frame`
  - median: `95.7 us/bot/frame`
  - worst run: `116.5 us/bot/frame`
  - `ability_queue + grenade_fallback` stayed below 50% in the checked runs; worst checked share was the 18:46 run at `(3161 + 422) / 7715 = 46.4%`

#100 scenario harness:
- PASS for MVP live spawn/logging
  - key lines / timestamps: `bb-log events scenarios` showed three `mauler_weakspot` runs (`mauler_weakspot:49788`, `:82096`, `:112923`), each with 10 `scenario_spawn` rows for `renegade_executor` at distance 22 and `scenario_result status=spawned`
  - follow-up: do not hold the MVP issue open for scenario-library quality; track useful new scenarios separately

#17 daemonhost avoidance:
- NOT VALIDATED
  - April 29 logs only show context dumps with `target_is_dormant_daemonhost = false`
  - no decisive first-action `ability allowed against daemonhost ... stage=<N> aggro_state=<state> dormant=<bool>` or `melee/ranged suppressed (... daemonhost ...)` marker was found
  - next useful action is a targeted daemonhost scenario if spawning one is reliable, not more random log review

#92 per-breed weakspot:
- DEPRIORITIZED
  - Mauler scenario validated the important behavior: anti-armor ranged target type above 12m, melee fallback below 12m, no heavy-stubber bash loop, and hard-armor knife blocks
  - remaining generic `weakspot aim selected` proof is too niche to chase manually

Conclusion:
- `#108`, `#106`, and `#100` are closed.
- `#17` was later closed from the 2026-05-02 targeted daemonhost run above.
- Do not spend more manual validation time on `#92` unless the scenario harness makes it cheap.
```

### Run 2026-04-29-mauler-weakspot-scenario-01

```text
Run ID: 2026-04-29-mauler-weakspot-scenario-01
Date (local): 2026-04-29
Date (UTC): 2026-04-29
Git commit: 833e140
Log file: console-2026-04-29-19.11.14-595beab0-65b3-4115-9dcd-9a8514037073.log
Bot lineup / abilities: validation roster with bolter, heavy stubber, krak grenade, Ogryn frag, and Zealot throwing knives present
Map + difficulty: `/bb_scenario mauler_weakspot 22 10` targeted scenario smoke

Regression checks:
- fresh launch / startup load: UNKNOWN
- duplicate startup spam: no evidence in summary
- BetterBots warnings: no (`./bb-log summary` = `BB warnings: 0`)
- Lua errors: no (`./bb-log summary` = `Error lines: 0`)

Scenario harness / #100 evidence:
- Scenario command distance/count: PASS
  - key lines / timestamps: three `mauler_weakspot` runs spawned 10 `renegade_executor` units at distance 22 (`mauler_weakspot:49788`, `mauler_weakspot:82096`, `mauler_weakspot:112923`)

Sprint 1 / #92 evidence:
- Mauler anti-armor ranged target type: PASS
  - key lines / timestamps: `anti-armor ranged family kept ranged target type (family=bolter, breed=renegade_executor, distance=24.94)` and `family=heavystubber ... distance=24.19` at 19:13:29, with repeated keep-ranged markers above the 12m minimum
- Close hard-armor melee fallback: PASS
  - key lines / timestamps: `anti-armor ranged target skipped (reason=distance_below_min, weapon=bolter_p1_m1, ... distance=12.00, min_distance=12.00, chosen=melee)` plus `bot 5 switch_melee entered` at 19:13:37; equivalent heavy-stubber skip/switch at 19:13:37 and 19:14:40
- Heavy-stubber ranged bash loop regression: PASS
  - key lines / timestamps: no `queued ranged bash` marker found in the checked raw log
- Mauler weakspot override: PARTIAL PASS
  - key lines / timestamps: `weakspot override applied (breed=renegade_executor, node=j_spine)` at 19:13:29 and 19:14:05
  - remaining gap: no `weakspot aim selected` marker in this run; Mauler spine override is not enough to close generic weakspot validation

Grenade / blitz evidence:
- Zealot knives blocked against Maulers: PASS
  - key lines / timestamps: repeated `grenade held zealot_throwing_knives (rule=grenade_knives_block_hard_armor, ... breed=renegade_executor, ...)`
  - negative evidence: no `grenade queued wield for zealot_throwing_knives`, `ability blitz activated zealot_throwing_knives`, `bot weapon ... zealot_throwing_knives`, or release line found
- Veteran krak against Maulers: PASS
  - key lines / timestamps: 7 `veteran_krak_grenade` consumes in `./bb-log summary`, with repeated `grenade releasing toward ... target_breed=renegade_executor`
- Ogryn frag against Mauler packs: PASS
  - key lines / timestamps: 1 `ogryn_grenade_frag` consume in `./bb-log summary`, with `grenade releasing toward ... target_breed=renegade_executor` at 19:13:34

Conclusion:
- The anti-armor target-type regression and heavy-stubber bash-loop regression look fixed in this scenario.
- Knife hard-armor blocking is behaving correctly in the log; visual knife-like behavior was not backed by a BetterBots knife queue/release marker.
- Keep `#92` open for a non-Mauler weakspot target that should produce `weakspot aim selected`.
```

### Run 2026-04-22-v1-0-0-followup-02

```text
Run ID: 2026-04-22-v1-0-0-followup-02
Date (local): 2026-04-22
Date (UTC): 2026-04-22
Git commit: local (post corruption-stim pickup follow-up)
Log file: console-2026-04-22-10.46.31-a0fff67f-573b-4d89-9e32-eb3b9675ed14.log
Bot lineup / abilities: current validation-first defaults — Veteran (Voice of Command + Focus Target + precision lasgun + chainsword), Zealot (Fury + Martyrdom + chainaxe + stub revolver), Psyker (Scrier's Gaze + Brain Rupture + electrokinetic staff + force sword), Ogryn (Point-Blank Barrage + Kickback + latrine shovel)
Map + difficulty: live mission test run (exact map/difficulty not recorded in log)

Regression checks:
- fresh launch / startup load: PASS
- duplicate startup spam: no
- BetterBots warnings: no (`./bb-log warnings` = none)
- Lua errors: no

Sprint 2 / #104 evidence:
- Psyker Scrier's Gaze: PASS
  - visual: unknown
  - charge consumed log: yes
  - key lines / timestamps: `fallback queued psyker_overcharge_stance ... (rule=psyker_stance_threat_window_build)` at 10:50:17 / 10:53:38 / 10:55:20, plus `psyker_stance_combat_density_build` at 10:51:45
- Ogryn Point-Blank Barrage: PASS
  - visual: unknown
  - charge consumed log: yes
  - key lines / timestamps: `fallback queued ogryn_gunlugger_stance ... (rule=ogryn_gunlugger_armor_pen_target)` at 10:50:27, `ogryn_gunlugger_ranged_pack` at 10:54:06, and `ogryn_gunlugger_high_threat` at 10:55:19
  - blocking rules observed: `ogryn_gunlugger_block_melee_pressure`, `ogryn_gunlugger_block_target_too_close`, `ogryn_gunlugger_block_low_threat`

Sprint 3 / #103 + #105 evidence:
- Chain-family melee special execution: PASS
  - visual: unknown
  - queue log: yes
  - key lines / timestamps: `chainsword_p1_m1 action=special_action` at 10:50:17 and `chainaxe_p1_m2 action=special_action` at 10:50:19
- Force sword melee special execution: PASS
  - visual: unknown
  - queue log: yes
  - key lines / timestamps: `forcesword_p1_m1 action=special_action` at 10:50:18
- Rippergun close-range ranged hold: PASS
  - visual: unknown
  - key lines / timestamps: repeated `ogryn_rippergun_p1_m2 action=zoom_shoot` / `holding sustained fire inputs` from 10:50:48 onward, with repeated same-window `type hold ranged over raw melee` lines
- `forcestaff_p3_m1` close-range ranged hold: UNKNOWN
  - key lines / timestamps: `forcestaff_p3_m1` did fire (`vent`, `charge`, `shoot_pressed`, later `grenade_ability`), but this run still has no isolated positive keep-ranged marker for the family

Sprint 4 / pocketable carry evidence:
- Combat stim pickup primitive: PASS
  - key lines / timestamps: `assigned proactive mule pickup for syringe_power_boost_pocketable` at 10:52:49 and `mule pickup success: syringe_power_boost_pocketable (bot=5)` at 10:54:24
- Smart-tag item bridge: PARTIAL PASS
  - key lines / timestamps: repeated `smart-tag pickup ignored for syringe_power_boost_pocketable (reason=no_eligible_bot)` from 10:51:34 onward
  - remaining gap: no positive `smart-tag pickup routed ...` line in this run

Other gaps:
- Weakspot aim (`#92`): UNKNOWN
  - no `weakspot aim selected` / `weakspot override applied` line in this run
- Daemonhost avoidance (`#17`): UNKNOWN
  - no real daemonhost spawn; only debug context lines with `target_is_dormant_daemonhost = false`

Conclusion:
- This run is enough to close `#103` and `#104`.
- On a lenient close standard, it is also enough to close `#105`: autopistol already had live proof from the 2026-04-19 smoke run, and this run adds the missing rippergun live evidence.
- This run is still not enough to close `#17`, `#92`, or `#96`, and it does not prove corruption-stim self-use yet.
```

### Run 2026-04-19-v1-0-0-smoke-01

```text
Run ID: 2026-04-19-v1-0-0-smoke-01
Date (local): 2026-04-19
Date (UTC): 2026-04-19
Git commit: local (post weapon_action / weakspot_aim hook conflict fix)
Log file: console-2026-04-19-13.47.30-9f74e98d-a19e-4398-b3bf-93c243233c93.log
Bot lineup / abilities: validation-first lineup used in this run — Veteran (Voice of Command + Focus Target + boltgun + power sword), Zealot (Fury + Martyrdom + heavy eviscerator + autopistol), Psyker (Scrier's Gaze + Brain Rupture + electro staff + force sword), Ogryn (Point-Blank Barrage + armor-pen + rippergun + Bully Club)
Map + difficulty: live mission smoke run

Regression checks:
- fresh launch / startup load: PASS
- duplicate startup spam: no
- BetterBots warnings: no (`./bb-log warnings` = none)
- Lua errors: no

Sprint 2 / #104 evidence:
- Psyker Scrier's Gaze: PARTIAL PASS
  - visual: unknown
  - charge consumed log: yes
  - key lines / timestamps: `fallback queued psyker_overcharge_stance ... (rule=psyker_stance_threat_window_build)` at 13:50:23 / 13:51:37 / 13:55:05, plus `psyker_stance_combat_density_build` at 13:52:21
- Ogryn Point-Blank Barrage: PARTIAL PASS
  - visual: unknown
  - charge consumed log: yes
  - key lines / timestamps: `fallback queued ogryn_gunlugger_stance ... (rule=ogryn_gunlugger_ranged_pack)` at 13:52:12 / 13:54:55 / 13:56:58
  - blocking rules observed: `ogryn_gunlugger_block_melee_pressure`, `ogryn_gunlugger_block_target_too_close`, `ogryn_gunlugger_block_low_threat`
  - remaining gap: no `ogryn_gunlugger_armor_pen_target` confirmation in this run

Sprint 3 / #103 + #105 evidence:
- Powered melee special prelude: PARTIAL PASS
  - visual: unknown
  - queue log: yes
  - key lines / timestamps: repeated `melee special prelude queued before ... (family=powered)` from 13:50:15 onward
- Chain-family melee special prelude: PARTIAL PASS
  - visual: unknown
  - queue log: yes
  - key lines / timestamps: repeated `melee special prelude queued before heavy_attack (family=chain)` and later `light_attack (family=chain)` from 13:51:02 onward
  - remaining gap: current lineup only proves the equipped chain-family path, not all chain subfamilies
- Autopistol close-range ADS suppression: PARTIAL PASS
  - visual: unknown
  - key lines / timestamps: `close-range hipfire suppressed ADS (family=autopistol, distance=7.95)` at 13:51:32
- Rippergun / `forcestaff_p3_m1` close-range ranged hold: UNKNOWN
  - no `close-range ranged family kept ranged target type` line for either family in this run

Brain Burst / psyker_smite follow-up evidence:
- Arbitration hold rules: PARTIAL PASS
  - key lines / timestamps: `grenade_smite_block_melee_pressure`, `grenade_smite_block_melee_range`, and `grenade_smite_block_peril` all observed repeatedly from 13:50:19 onward
  - remaining gap: no clean end-to-end positive execute trace on the intended hard target in this run; multiple `grenade aim aborted after revalidation` lines remain

Other gaps:
- Weakspot aim (`#92`): UNKNOWN
  - no `weakspot aim selected` line in this run

Conclusion:
- The `BtBotShootAction.enter` rehook warning is resolved in a real cold run: 0 BetterBots warnings, 0 Lua errors.
- This run partially validates the validation-first lineup and the post-v0.11.3 follow-up batch, but it is not enough to close `#103`, `#104`, or `#105`.
- Next targeted checks: weakspot aim, rippergun + `forcestaff_p3_m1` close-range hold, and a clean positive Brain Burst execution trace.
```

### Run 2026-04-20-v1-0-0-followup-01

```text
Run ID: 2026-04-20-v1-0-0-followup-01
Date (local): 2026-04-20
Date (UTC): 2026-04-20
Git commit: 0cecb61 (dev/v1.0.0, local dirty)
Log file: console-2026-04-20-18.30.47-c687b3e8-22d8-4beb-b875-379986fd2fd4.log
Bot lineup / abilities: then-current defaults at run time — Veteran (Voice of Command + Focus Target + precision lasgun + power sword), Zealot (Fury + Martyrdom + heavy eviscerator + autopistol), Psyker (Scrier's Gaze + Brain Rupture + electrokinetic staff + force sword), Ogryn (Point-Blank Barrage + armor-pen rippergun + Bully Club)
Map + difficulty: live mission follow-up run

Regression checks:
- fresh launch / startup load: PASS
  - dedicated new console log file for the session
- duplicate startup spam: no
- BetterBots warnings: no (`./bb-log warnings` = none)
- Lua errors: no

Sprint 2 / #104 evidence:
- Psyker Scrier's Gaze: PARTIAL PASS
  - visual: unknown
  - charge consumed log: yes
  - key lines / timestamps: `fallback queued psyker_overcharge_stance ... (rule=psyker_stance_threat_window_build)` at 18:34:20 / 18:35:18 / 18:37:29 / 18:39:07
- Ogryn Point-Blank Barrage: PASS (targeted armor-pen follow-up)
  - visual: unknown
  - charge consumed log: yes
  - key lines / timestamps: `fallback queued ogryn_gunlugger_stance ... (rule=ogryn_gunlugger_armor_pen_target)` at 18:34:46 / 18:36:11
  - blocking rules observed: `ogryn_gunlugger_block_melee_pressure`, `ogryn_gunlugger_block_target_too_close`, `ogryn_gunlugger_block_low_threat`

Sprint 3 / #103 + #105 evidence:
- 1H power sword melee special prelude: PASS
  - visual: unknown
  - queue log: yes
  - key lines / timestamps: repeated `melee special prelude queued before ... (family=powersword_1h)` from 18:34:12 onward
- Chain-family melee special prelude: PASS
  - visual: unknown
  - queue log: yes
  - key lines / timestamps: repeated `melee special prelude queued before ... (family=chain)` from 18:34:21 onward
- 1H force sword melee special prelude: PASS
  - visual: unknown
  - queue log: yes
  - key lines / timestamps: repeated `melee special prelude queued before ... (family=forcesword_1h)` from 18:34:22 onward
- Autopistol close-range ADS suppression: PASS
  - visual: unknown
  - key lines / timestamps: `close-range hipfire suppressed ADS (family=autopistol, distance=9.57)` at 18:33:36
- Rippergun / `forcestaff_p3_m1` close-range ranged hold: UNKNOWN
  - no `close-range ranged family kept ranged target type` line for either family in this run
- Shotgun special-shell support: UNKNOWN
  - no `armed shotgun special for` / `spent shotgun special for` lines in this run

Brain Burst / psyker_smite follow-up evidence:
- Proc-cover suppression: PASS
  - key lines / timestamps: repeated `grenade held psyker_smite (rule=grenade_smite_block_proc_cover, ...)` from 18:33:19 onward, plus `grenade aim aborted after revalidation (rule=grenade_smite_block_proc_cover)` at 18:35:48 / 18:38:11
- Positive executes preserved: PARTIAL PASS
  - key lines / timestamps: `grenade queued wield for psyker_smite (rule=grenade_smite_monster)` at 18:34:49 / 18:35:06, `grenade external action confirmed for psyker_smite` at 18:34:52 (close); `grenade queued wield for psyker_smite (rule=grenade_smite_priority_target)` at 18:35:15 / 18:35:23 / 18:38:03 with `grenade external action confirmed for psyker_smite` at 18:35:26 (mid) / 18:38:05 (far)
  - remaining gap: no explicit bomber-specific confirmation in this run

Other gaps:
- Weakspot aim (`#92`): UNKNOWN
  - no `weakspot aim selected` line in this run despite the Veteran precision-lasgun default swap

Conclusion:
- The new Brain Burst proc-cover carve-out is working in a live run: manual casts are being suppressed by `grenade_smite_block_proc_cover` without removing positive monster / priority-target executes.
- The melee special family split is live for `powersword_1h`, `chain`, and `forcesword_1h`.
- `ogryn_gunlugger_armor_pen_target` now has positive live evidence.
- This run still does not close `#92`, shotgun support validation, or the close-range rippergun / `forcestaff_p3_m1` hold path.
```

### Run 2026-03-05-tier1-01

```text
Run ID: 2026-03-05-tier1-01
Date (local): 2026-03-05
Date (UTC): 2026-03-05
Git commit: 7d35dbf (run-time build)
Log file: console-2026-03-05-14.44.43-6d3afdc1-0848-40b4-8e35-951e6e86401a.log
Bot lineup / abilities: Veteran (Voice of Command), Psyker (Scrier's Gaze), Ogryn (Point-Blank Barrage), Arbites (Castigator's Stance)
Map + difficulty: Psykhanium (modded realm), difficulty>=4 in crash locals

Tier 1 evidence:
- veteran_combat_ability: PASS
  - visual: yes
  - charge consumed log: yes
  - key lines / timestamps: 14:51:42 / 14:52:09 (`charge consumed for veteran_combat_ability_shout`)
- psyker_overcharge_stance: PASS
  - visual: yes
  - charge consumed log: yes
  - key lines / timestamps: 14:51:44 (`charge consumed for psyker_overcharge_stance`)
- ogryn_gunlugger_stance: PASS
  - visual: yes
  - charge consumed log: yes
  - key lines / timestamps: 14:51:44 (`charge consumed for ogryn_ranged_stance`)
- adamant_stance: PASS
  - visual: yes
  - charge consumed log: yes
  - key lines / timestamps: 14:51:42 (`charge consumed for adamant_stance`)

Regression checks:
- revive/rescue: UNKNOWN
- navigation/pathing: UNKNOWN
- basic combat loop: FAIL (session terminated by Lua crash)
- Lua errors: yes (weapon_system queue_perils_of_the_warp_elite_kills_achievement, nil account_id path)

Conclusion:
- Tier 1 baseline has positive activation evidence for the 4 tested abilities.
- Crash requires defensive guard before further stability validation.
```

### Run 2026-03-05-tier2-01

```text
Run ID: 2026-03-05-tier2-01
Date (local): 2026-03-05
Date (UTC): 2026-03-05
Git commit: local (post nil-account guard)
Log file: console-2026-03-05-14.57.34-ff2ae36c-e683-46b6-9b33-2885b60f2153.log
Bot lineup / abilities: Veteran (Voice of Command), Psyker (Venting Shriek), Ogryn (Loyal Protector), Arbites (Break the Line)
Map + difficulty: Hordes/Survival mission

Tier 2 evidence:
- psyker_shout: PASS
  - visual: yes
  - charge consumed log: yes
  - key lines / timestamps: 15:05:55, 15:06:21 (`charge consumed for psyker_discharge_shout_improved`)
- ogryn_taunt_shout: PASS
  - visual: yes
  - charge consumed log: yes
  - key lines / timestamps: 15:05:57 (`charge consumed for ogryn_taunt_shout`)
- adamant_charge: PASS
  - visual: yes
  - charge consumed log: yes
  - key lines / timestamps: 15:05:57, 15:06:14 (`charge consumed for adamant_charge`)
- zealot_dash: UNKNOWN
  - not tested in this run (Veteran was loaded by mistake)

Regression checks:
- revive/rescue: UNKNOWN
- navigation/pathing: UNKNOWN
- basic combat loop: PASS (no crash signature in this log)
- Lua errors: no BetterBots/weapon_system crash traceback seen

Conclusion:
- Tier 2 progress is real for Psyker/Ogryn/Arbites.
- Zealot dash remains unverified and is the next targeted check.
```

### Run 2026-03-05-tier2-02 (player-confirmed Zealot dash)

```text
Run ID: 2026-03-05-tier2-02
Date (local): 2026-03-05
Date (UTC): 2026-03-05
Git commit: local (post nil-account guard)
Log file: console-2026-03-05-14.57.34-ff2ae36c-e683-46b6-9b33-2885b60f2153.log (same rolling file)
Bot lineup / abilities: Zealot dash variant equipped (Fury of the Faithful)
Map + difficulty: mission segment in same game session

Tier 2 evidence:
- zealot_dash: PASS
  - visual: yes (player-observed in-game)
  - charge consumed log: yes
  - key lines / timestamps: 15:10:25, 15:10:52, 15:11:46, 15:12:13 (`charge consumed for zealot_targeted_dash_improved_double`)

Regression checks:
- basic combat loop: PASS (no new crash signature in file)

Conclusion:
- Zealot dash is now log-confirmed in the same rolling session log.
```

### Run 2026-03-05-tier2-03 (Tier 2 cleanup)

```text
Run ID: 2026-03-05-tier2-03
Date (local): 2026-03-05
Date (UTC): 2026-03-05
Git commit: local (post nil-account guard)
Log file: console-2026-03-05-14.57.34-ff2ae36c-e683-46b6-9b33-2885b60f2153.log (same rolling file)
Bot lineup / abilities: Zealot (Shroudfield), Ogryn (Bull Rush/Indomitable charge path), fillers stable
Map + difficulty: mission segment in same game session

Tier 2 evidence:
- zealot_invisibility: PASS
  - visual: yes
  - charge consumed log: yes
  - key lines / timestamps: 15:28:52, 15:29:10, 15:29:49 (`charge consumed for zealot_invisibility_improved`)
- ogryn_charge: PASS
  - visual: yes
  - charge consumed log: yes
  - key lines / timestamps: 15:28:29, 15:28:56, 15:29:46 (`charge consumed for ogryn_charge_increased_distance`)

Regression checks:
- basic combat loop: PASS (no crash signature in log)
- Lua errors: no new crash traceback in this segment

Conclusion:
- Remaining Tier 2 unknowns are resolved.
- Tier 2 is complete for all non-N/A rows.
```

### Run 2026-03-05-tier3-01 (item abilities)

```text
Run ID: 2026-03-05-tier3-01
Date (local): 2026-03-05
Date (UTC): 2026-03-05
Git commit: local (post nil-account guard + item locks)
Log file: console-2026-03-05-14.57.34-ff2ae36c-e683-46b6-9b33-2885b60f2153.log (same rolling file)
Bot lineup / abilities: Zealot relic, Psyker force-field dome, Arbites Nuncio-Aquila; Hive Scum unavailable (DLC not owned)
Map + difficulty: mission segment in same game session

Tier 3 evidence:
- zealot_relic: PASS
  - visual: yes
  - charge consumed log: yes
  - blocked-switch / retry logs seen: yes (`blocked weapon switch while keeping zealot_relic ...`)
  - key lines / timestamps: 15:36:07 (`charge consumed for zealot_relic`)
- psyker_force_field_dome: PARTIAL
  - visual: yes
  - charge consumed log: yes (at least one)
  - blocked-switch / retry logs seen: yes (`blocked weapon switch while keeping psyker_force_field_dome sequence`)
  - key lines / timestamps: 15:36:04 (`charge consumed for psyker_force_field_dome`)
- adamant_area_buff_drone: FAIL (this run)
  - visual: no confirmed deploy effect
  - charge consumed log: no
  - blocked-switch / retry logs seen: repeated profile rotation
  - key lines / timestamps: repeated `fallback item finished without charge consume ...` for both `drone_regular` and `drone_instant` (15:35:57 through 15:36:26)
- broker_ability_stimm_field: BLOCKED
  - not testable in current environment (DLC not owned)

Regression checks:
- basic combat loop: PASS (no new crash signature in this segment)
- Lua errors: no new crash traceback in this segment

Conclusion:
- Relic and force-field consume events are confirmed in this run.
- Drone remains the active Tier 3 failure.
- Hive Scum stimm validation is blocked until DLC access exists.
```

### Run 2026-03-05-tier3-02 (item abilities, post drone lock extension)

```text
Run ID: 2026-03-05-tier3-02
Date (local): 2026-03-05
Date (UTC): 2026-03-05
Git commit: local (post adamant_area_buff_drone sequence lock)
Log file: console-2026-03-05-14.57.34-ff2ae36c-e683-46b6-9b33-2885b60f2153.log (same rolling file)
Bot lineup / abilities: Zealot relic, Psyker force-field dome, Arbites Nuncio-Aquila
Map + difficulty: mission segment in same game session

Tier 3 evidence:
- zealot_relic: PASS
  - visual: yes
  - charge consumed log: yes (5 observed in this segment extraction)
  - blocked-switch / retry logs seen: yes (sequence + active lock lines present)
  - key lines / timestamps: 15:36:07, 15:37:26, 15:41:12, 15:43:00, 15:44:16 (`charge consumed for zealot_relic`)
- psyker_force_field_dome: PARTIAL
  - visual: yes (player-observed)
  - charge consumed log: yes (5 observed)
  - blocked-switch / retry logs seen: yes (many sequence lock lines)
  - key lines / timestamps: consumes at 15:36:04, 15:37:41, 15:42:20, 15:43:15, 15:44:22; no-charge completions remain frequent (24 observed)
- adamant_area_buff_drone: PARTIAL
  - visual: yes (player-observed at least one Nuncio-Aquila placement)
  - charge consumed log: yes (3 observed)
  - blocked-switch / retry logs seen: yes (sequence lock lines now present)
  - key lines / timestamps: consumes at 15:42:06, 15:42:45, 15:44:50; no-charge completions still dominate (39 observed), with repeated `aim/release` or `instant_aim/instant_release` followed by `finished without charge consume`
- broker_ability_stimm_field: BLOCKED
  - not testable in current environment (DLC not owned)

Regression checks:
- basic combat loop: PASS (no new BetterBots crash signature in this segment)
- Lua errors: no BetterBots traceback tied to this run segment

Conclusion:
- Zealot relic is stable in this run.
- Force-field and Nuncio-Aquila both work intermittently, but reliability is still below acceptable for "set-and-forget" behavior.
- Tier 3 focus should shift from "works at least once" to reliability hardening.
```

### Run 2026-03-05-tier3-03 (post timing patch smoke)

```text
Run ID: 2026-03-05-tier3-03
Date (local): 2026-03-05
Date (UTC): 2026-03-05
Git commit: local (timing/profile update: instant_place_force_field + slower unwield/longer confirmation)
Log file: console-2026-03-05-14.57.34-ff2ae36c-e683-46b6-9b33-2885b60f2153.log (same rolling file)
Bot lineup / abilities: Zealot relic, Psyker force-field dome, Arbites Nuncio-Aquila
Map + difficulty: mission segment in same game session

Tier 3 evidence:
- zealot_relic: PASS (unchanged; not re-targeted in this slice)
- psyker_force_field_dome: PARTIAL
  - visual: yes (player-observed at least two deployments)
  - charge consumed log: yes (post-patch window contains consumes at 16:01:33, 16:02:00, 16:02:47, 16:03:05)
  - key window metric (from first `instant_place_force_field` onward): 4 consume vs 34 no-charge
- adamant_area_buff_drone: PARTIAL
  - visual: yes (multiple observed deployments)
  - charge consumed log: yes (post-patch window contains consumes at 15:57:29, 15:58:41, 16:01:25, 16:02:35, 16:02:46, 16:03:42, 16:03:46)
  - key window metric (from first `instant_place_force_field` onward): 7 consume vs 26 no-charge

Conclusion:
- Patch is active in runtime logs (`instant_place_force_field` is now queued).
- Force-field and drone both produce post-patch consume evidence.
- Reliability is still mixed, but behavior is acceptable for today’s validation stop.
```

### Run 2026-03-06-heuristics-01

```text
Run ID: 2026-03-06-heuristics-01
Date (local): 2026-03-06
Date (UTC): 2026-03-06
Git commit: e9e7610 (post refactor + heuristics)
Log file: console-2026-03-06-10.38.03-679b7ed4-cec1-49d3-adeb-5299fd03a39b.log
Bot lineup / abilities: Veteran (VoC), Psyker (Venting Shriek), Ogryn (Point-Blank Barrage), Zealot (Shroudfield)
Map + difficulty: mission (standard)

Heuristic validation evidence:
- veteran_combat_ability (VoC): PASS
  - queued: 4 (rule=veteran_voc_surrounded, nearby=4-10)
  - charge consumed: 10 (veteran_combat_ability_shout)
  - hold rules observed: veteran_voc_block_safe_state (13), veteran_voc_hold (3)
  - note: 6 consumes without matching fallback-queue = BT condition path (expected)

- psyker_shout: PASS
  - queued: 10 (rule=psyker_shout_surrounded, nearby=3-7)
  - charge consumed: 11 (psyker_discharge_shout_improved)
  - hold rules observed: psyker_shout_block_low_value (7)

- ogryn_gunlugger_stance: PASS
  - queued: 2 (rule=ogryn_gunlugger_high_threat)
  - charge consumed: 2 (ogryn_ranged_stance)
  - hold rules observed: ogryn_gunlugger_block_melee_pressure (42), block_target_too_close (22), block_low_threat (4)

- zealot_invisibility: PASS
  - queued: 2 (rules: zealot_stealth_overwhelmed nearby=10, zealot_stealth_ally_reposition nearby=8)
  - charge consumed: 2 (zealot_invisibility_improved)
  - hold rules observed: zealot_stealth_hold (64)

Not covered (different bot loadout needed):
- veteran_stealth_combat_ability, veteran_combat_ability (ranger/stance)
- zealot_dash
- psyker_overcharge_stance
- ogryn_charge, ogryn_taunt_shout
- adamant_stance, adamant_charge, adamant_shout
- broker_focus, broker_punk_rage

Regression checks:
- basic combat loop: PASS
- Lua errors: 1 engine error (script_world.lua get_data nil World), not BetterBots

Conclusion:
- 4/13 heuristic functions validated with correct activate + hold behavior
- Hold rules are actively suppressing low-value activations (157 combat holds vs 18 queued)
- Next: swap bot loadouts to cover remaining 9 heuristic functions
```

### Run 2026-03-06-heuristics-02b

```text
Run ID: 2026-03-06-heuristics-02b
Date (local): 2026-03-06
Date (UTC): 2026-03-06
Git commit: 452ed12 (post threshold loosening + log noise reduction)
Log file: console-2026-03-06-13.10.29-496d0373-62c7-4a55-9e45-3224b9dcb189.log
Bot lineup / abilities: Veteran (Executioner's Stance), Zealot (Fury of the Faithful), Psyker (Scrier's Gaze), Ogryn (Indomitable/charge)
Map + difficulty: mission (standard)

Heuristic validation evidence:
- veteran_combat_ability (ranger): PASS
  - queued: 1 (rule=veteran_stance_target_elite_special)
  - charge consumed: 1 (veteran_combat_ability_stance_improved)
  - hold rules observed: veteran_stance_hold (17), veteran_stance_block_surrounded (8)

- zealot_dash: PASS
  - queued: 5 (rules: combat_gap_close ×4, elite_special_gap ×1)
  - charge consumed: 5 (zealot_targeted_dash_improved_double)
  - hold rules observed: zealot_dash_hold (8), zealot_dash_block_target_too_close (4)
  - note: new combat_gap_close trigger is the primary activation rule

- psyker_overcharge_stance: PASS
  - queued: 0 (activated via BT condition path, not fallback)
  - charge consumed: 2 (psyker_overcharge_stance)
  - hold rules observed: psyker_stance_block_peril_window (5), psyker_stance_hold (1)
  - note: bot generates peril via staff attacks; exploded twice from overcharge
  - finding: peril=0 bypass works, but Scrier's Gaze builds peril with no vent ability

- ogryn_charge: PASS
  - queued: 1 (rule=ogryn_charge_ally_aid)
  - charge consumed: 1 (ogryn_charge_increased_distance)
  - hold rules observed: ogryn_charge_block_target_too_close (15), ogryn_charge_hold (10)
  - note: Ogryn stays in melee most of the time, limiting charge opportunities

Regression checks:
- basic combat loop: PASS
- Lua errors: 0 error lines

Conclusion:
- 4/4 targeted heuristics validated with correct rule + hold behavior
- Zealot dash combat_gap_close is the dominant activation path — lenient threshold working
- Psyker stance overcharge explosion is a new known issue — needs peril budget or stance cancellation
- Heuristic validation now at 8/13 PASS
```

### Run 2026-03-07-tier3-final (Tier 3 reliability validation)

```text
Run ID: 2026-03-07-tier3-final
Date (local): 2026-03-07
Date (UTC): 2026-03-07
Git commit: f092be1 (feat/tier3-reliability-heuristics, merged to main as 9d409e8)
Log file: console-2026-03-07-18.53.28-afefc763-305e-4973-9d27-677b17aa17ee.log
Bot lineup / abilities: Zealot (Bolstering Prayer/relic), Psyker (Telekine Shield dome), Arbites (Nuncio-Aquila)
Map + difficulty: mission (standard)

Fixes validated in this run:
- wield_slot hook redirects to slot_combat_ability instead of returning nil (breaks cancel loop)
- followup_delay shortened: force_field_regular 1.2→0.35, drone_regular 1.9→0.35
- build_context excludes self from allies_in_coherency count

Tier 3 evidence:
- zealot_relic: PASS
  - visual: yes
  - charge consumed log: yes (2 consumes at 19:00:58, 19:01:04)
  - key lines: `charge consumed for zealot_relic (charges=1)`
- psyker_force_field_dome: PASS
  - visual: yes
  - charge consumed log: yes (1 consume at 18:59:12)
  - key lines: `charge consumed for psyker_force_field_dome (charges=1)`
- adamant_area_buff_drone: PASS
  - visual: yes (multiple aquila deployments observed)
  - charge consumed log: yes (5 consumes at 18:54:56, 18:56:18, 18:58:03, 18:59:07, 19:00:36)
  - key lines: `charge consumed for adamant_area_buff_drone (charges=1)`
- broker_ability_stimm_field: BLOCKED
  - not testable (DLC not owned)

Reliability: 8 consumed, 0 no-charge completions = 100.0%

Regression checks:
- basic combat loop: PASS
- Lua errors: 1 modding_tools on_unload error (not BetterBots)

Conclusion:
- All three testable Tier 3 abilities at 100% consume rate.
- #3 closed.
```

### Run 2026-03-11-m5batch-01 (M5 batch: grenade, pinging, target selection, daemonhost)

```text
Run ID: 2026-03-11-m5batch-01
Date (local): 2026-03-11
Date (UTC): 2026-03-11
Git commit: a178251 (dev/m5-batch1)
Log files:
  0: console-2026-03-11-17.40.36-...bf048e0d2bd0.log (post wield-block split fix)
  3: console-2026-03-11-15.23.41-...d75639931113.log
  4: console-2026-03-11-14.40.45-...c04eb02d483a.log
Bot lineup / abilities: Veteran (VoC + krak grenade), Zealot (dash + fire grenade),
  Psyker (Scrier's Gaze + chain lightning), + variable 4th
Map + difficulty: mission (standard)

#4 Grenade throw evidence:
- veteran_krak_grenade: PASS
  - charge consumed: yes (5 in log 0)
  - forced unwield timeouts: 0
  - wield lock active: yes (blocked weapon switch during sequence)
  - key lines: 17:42:38 "grenade charge consumed for veteran_krak_grenade"
               17:42:38 "grenade throw complete, slot returned to slot_secondary"
- zealot_fire_grenade: PASS
  - charge consumed: yes (3 in log 0)
  - forced unwield timeouts: 0
  - key lines: 17:42:38 "grenade charge consumed for zealot_fire_grenade"
               17:42:48 "grenade throw complete, slot returned to slot_secondary"
- psyker_chain_lightning: correctly blocked (unsupported blitz template)

#16 Bot pinging evidence:
- PASS
  - 4 ping events in log 0 for cultist_berzerker (elite)
  - multiple bots pinging (bot 2, 4, 5)
  - key lines: 17:43:07 "bot 5 pinged cultist_berzerker (reason: target_enemy)"
               17:43:11 "bot 4 pinged cultist_berzerker (reason: target_enemy)"

#17 Daemonhost avoidance evidence:
- UNVERIFIABLE
  - no daemonhost spawned in any of today's 5 sessions
  - no dh_suppress events in any log

#19 Distant special penalty evidence:
- PASS
  - logs 3-4: 30+ penalty events across chaos_hound, cultist_mutant,
    renegade_netgunner, renegade_flamer, renegade_grenadier, chaos_poxwalker_bomber
  - distance range: 324–3567 dist_sq (18–60m)
  - ammo check working: penalties only when ammo > 0.5
  - key lines: 15:34:51 "penalizing melee score for distant special renegade_netgunner dist_sq=1721"
               14:45:19 "penalizing melee score for distant special renegade_netgunner dist_sq=3567"

Regression checks:
- combat ability activation: PASS (17 fallback queued, 19 consumed in log 0)
- basic combat loop: PASS
- Lua errors: 0 error lines

Conclusion:
- #4 grenade PASS: krak + fire grenades confirmed, full throw cycle with charge consumed
- #16 pinging PASS: bots ping elites during combat
- #17 daemonhost: needs a daemonhost encounter to verify (opportunity-dependent)
- #19 distant specials PASS: penalty firing across 6 special breeds at range
```

## Reliability Snapshot (current)

```text
Source log: console-2026-03-07-18.53.28-afefc763-305e-4973-9d27-677b17aa17ee.log
Git commit: f092be1
Method: success_rate = consume_events / (consume_events + no_charge_completions)

- zealot_relic: 2 success, 0 no-charge => 100.0%
- psyker_force_field_dome: 1 success, 0 no-charge => 100.0%
- adamant_area_buff_drone: 5 success, 0 no-charge => 100.0%
- overall: 8 success, 0 no-charge => 100.0%
```

Historical progression:
- Pre-fix (2026-03-05): relic 100%, force field ~13%, drone ~13%
- Post-timing-patch (2026-03-05): relic 100%, force field ~10%, drone ~21%
- Post-wield-redirect (2026-03-07): all 100%

## Tier 3 Root Cause Analysis (Stage 1 Research, 2026-03-06)

### Problem

Force field (~13%) and drone (~21%) have low success rates despite the item fallback state machine working end-to-end. Zealot relic (100%) works reliably with the same mechanism.

### Root cause: timing mismatch

The mod's `ITEM_SEQUENCE_PROFILES` advance the state machine to the next stage (followup/unwield) before the engine finishes processing the current input. The `followup_delay` and `unwield_delay` values were set too aggressively compared to actual engine action durations.

### Specific timing mismatches

| Ability | Profile | Mod `followup_delay` | Actual time needed | Buffer | Action `total_time` | Gap |
|---------|---------|---------------------|-------------------|--------|---------------------|-----|
| Drone | regular | 0.24s | ~1.9s | 0.6s `buffer_time` | 1.3s | **1.66s too fast** |
| Drone | instant | 0.1s | ~1.0s | 0s (`dont_queue=true`) | 1.0s | **0.9s too fast** |
| Force field | regular | 0.12s | ~1.2s | 0.6s `buffer_time` | 0.6s | **1.08s too fast** |
| Force field | instant | 0.12s | ~0.1s | 0s (`dont_queue=true`) | 0.1s | ~0s (close match) |

### Why "instant" variants perform better

Templates with `dont_queue = true` skip the 0.6s `buffer_time` penalty because the engine processes them immediately rather than queuing them for the next action window. This explains why the drone's instant profile (21.2% post-patch) outperforms its regular profile, and why force field instant is closer to working.

### Proposed fix values

| Ability | Profile | `followup_delay` | `unwield_delay` |
|---------|---------|-----------------|-----------------|
| Drone | regular | ~1.9s | ~2.3s |
| Drone | instant | 0.1s | ~1.1s |
| Force field | regular | ~1.2s | ~1.6s |
| Force field | instant | 0.12s (current) | ~0.5s |

### Why zealot relic works

Zealot relic's action is a simple channel with short duration. The mod's existing timing values happen to align with the engine's processing time, so the state machine stays in sync.

## Current Validation Matrix

Legend: `PASS` = repeated successful evidence in logs and in-game effect, `PARTIAL` = can work but unstable, `UNKNOWN` = not enough evidence.

### Tier 1 (Baseline)

| Ability Template | Status | Evidence Notes |
|---|---|---|
| `veteran_combat_ability` | PASS | run `2026-03-05-tier1-01`: `charge consumed for veteran_combat_ability_shout` |
| `veteran_stealth_combat_ability` | PASS | run H-03: 2 consumes (`veteran_combat_ability_stealth`), `stealth_hold` (37) |
| `psyker_overcharge_stance` | PASS | runs `2026-03-05-tier1-01` + `H-02b`: `charge consumed for psyker_overcharge_stance` (2 in H-02b) |
| `ogryn_gunlugger_stance` | PASS | run `2026-03-05-tier1-01`: `charge consumed for ogryn_ranged_stance` |
| `adamant_stance` | PASS | run `2026-03-05-tier1-01`: `charge consumed for adamant_stance` |
| `broker_focus` | PASS | run `2026-12-03-tower-autopilot-dlc-classes` (Hive Scum 2): 9/9 `charge consumed for broker_ability_focus_improved` |
| `broker_punk_rage` | PASS | run `2026-12-03-tower-autopilot-dlc-classes`: 9/9 (Hive Scum 2) and 8 (Skitarii 2) `charge consumed for broker_ability_punk_rage` |
| `cryptic_discharge` | PASS | run `2026-12-03-tower-autopilot-dlc-classes`: 8 (Skitarii 1) and 12 (Skitarii 2) `charge consumed for cryptic_discharge` |
| `cryptic_precision_stance` | PASS | run `2026-12-03-tower-autopilot-dlc-classes-3`: 5 queued, 5 consumed; re-press guard held 8 times. No shipped template; run 3 used a temporary `cryptic_stance` template |

### Tier 2 (`#1`)

| Ability Template | Status | Evidence Notes |
|---|---|---|
| `zealot_invisibility` | PASS | run `2026-03-05-tier2-03`: `charge consumed for zealot_invisibility_improved` |
| `zealot_dash` | PASS | runs `2026-03-05-tier2-02` + `H-02b`: 5 consumes in H-02b (`zealot_targeted_dash_improved_double`) |
| `ogryn_charge` | PASS | runs `2026-03-05-tier2-03` + `H-02b`: 1 consume in H-02b (`ogryn_charge_increased_distance`) |
| `ogryn_taunt_shout` | PASS | run `2026-03-05-tier2-01`: `charge consumed for ogryn_taunt_shout` |
| `psyker_shout` | PASS | run `2026-03-05-tier2-01`: `charge consumed for psyker_discharge_shout_improved` |
| `adamant_shout` | N/A | internal template present, but not currently exposed as Arbites player-facing ability in live UI |
| `adamant_charge` | PASS | run `2026-03-05-tier2-01`: `charge consumed for adamant_charge` |

### Tier 3 (`#3`)

| Ability Template | Status | Evidence Notes |
|---|---|---|
| `zealot_relic` | PASS | run `2026-03-07-tier3-final`: 2 consumes, 0 failures, 100% rate |
| `psyker_force_field*` | PASS | run `2026-03-07-tier3-final`: 1 consume, 0 failures, 100% rate |
| `adamant_area_buff_drone` | PASS | run `2026-03-07-tier3-final`: 5 consumes, 0 failures, 100% rate |
| `broker_ability_stimm_field` | PASS | runs `2026-12-03-tower-autopilot-dlc-classes` and `-3`: 10/10 (Hive Scum 2), 12/12 (Skitarii 1) and 5/5 (run 3) queued and consumed. Earlier: Nexus report by Skieppy on 2026-05-20 for v1.2.1 crashed in vanilla `proximity_broker_stimm_field.lua` linger cleanup after a Solo Play death with a Hive Scum Stimm Field bot. |
| `cryptic_chordclaw` | PASS | runs `2026-12-03-tower-autopilot-dlc-classes` and `-3`: 18/18 (Skitarii 1), 16/16 (Skitarii 2) and 10/10 (run 3) `wield` → `instant_ability_use`, all consumed |

### Heuristic Validation (post-refactor, #2)

Legend: `PASS` = activated with correct rule + holds observed, `UNTESTED` = not in bot lineup yet.

| Heuristic Function | Template(s) | Status | Run | Rules fired |
|---|---|---|---|---|
| `_can_activate_veteran_combat_ability` (VoC) | `veteran_combat_ability` | PASS | H-01 | `voc_surrounded`, `voc_block_safe_state` |
| `_can_activate_veteran_combat_ability` (ranger) | `veteran_combat_ability` | PASS | H-02b | `stance_target_elite_special`, `stance_hold`, `stance_block_surrounded` |
| `_can_activate_veteran_stealth` | `veteran_stealth_combat_ability` | PASS | H-03 | 2 consumes (`veteran_combat_ability_stealth`); `stealth_hold` (37). Activated under pressure on standard difficulty. |
| `_can_activate_zealot_dash` | `zealot_dash`, `zealot_targeted_dash*` | PASS | H-02b | `combat_gap_close` (4), `elite_special_gap` (1), `dash_hold`, `block_target_too_close` |
| `_can_activate_zealot_invisibility` | `zealot_invisibility` | PASS | H-01 | `stealth_overwhelmed`, `stealth_ally_reposition`, `stealth_hold` |
| `_can_activate_psyker_shout` | `psyker_shout` | PASS | H-01 | `shout_surrounded`, `shout_block_low_value` |
| `_can_activate_psyker_stance` | `psyker_overcharge_stance` | PASS | H-02b | 2 consumes; `block_peril_window` (5), `stance_hold` (1). Bot generates peril via staff/stance — exploded twice from overcharge. See known issues. |
| `_can_activate_ogryn_charge` | `ogryn_charge*` | PASS | H-02b | `ally_aid` (1); `block_target_too_close` (15), `charge_hold` (10). Ogryn stays in melee, limiting charge opportunities. |
| `_can_activate_ogryn_taunt` | `ogryn_taunt_shout` | PASS | H-03 | 5 consumes; `horde_control` (3), `block_low_value` (11). |
| `_can_activate_ogryn_gunlugger` | `ogryn_gunlugger_stance` | PASS | H-01 | `gunlugger_high_threat`, `block_melee_pressure`, `block_target_too_close` |
| `_can_activate_adamant_stance` | `adamant_stance` | PASS | H-03 | 2 consumes; `low_toughness` (1), `block_safe_state` (20), `stance_hold` (27). |
| `_can_activate_adamant_charge` | `adamant_charge` | PASS | H-03 | 6 consumes; `block_target_too_close` (3), `charge_hold` (1). |
| `_can_activate_adamant_shout` | `adamant_shout` | N/A | — | not player-facing |
| `_can_activate_broker_focus` | `broker_focus` | PASS | 2026-12-03 Hive Scum 2 | 9 consumes; `broker_focus_density` (2), `broker_focus_low_toughness` (2), `broker_focus_ranged_pressure` (2), plus 3 testing-preset overrides of `broker_focus_hold` |
| `_can_activate_broker_rage` | `broker_punk_rage` | PASS | 2026-12-03 Hive Scum 2, Skitarii 2 | 9 + 8 consumes; `broker_rage_melee_pressure` (5 + 5), `broker_rage_elite_pressure` (2 + 3), `broker_rage_low_toughness` (2 + 0) |
| `_can_activate_cryptic_discharge` | `cryptic_discharge` | PASS | 2026-12-03 Skitarii 1, Skitarii 2 | 8 + 12 consumes; `cryptic_discharge_full_crowd` (4 + 5), `cryptic_discharge_full_elite` (2 + 6), plus 2 + 1 testing-preset overrides of `cryptic_discharge_hold` |
| `_can_activate_cryptic_precision_stance` | `cryptic_precision_stance` | PARTIAL | 2026-12-03 run 3 | 5 consumes, all testing-preset overrides of `cryptic_precision_stance_hold` (`testing_profile_priority` 4, `testing_profile_crowd` 1); `cryptic_precision_stance_block_melee_pressure` (6) holds; re-press guard held 8 times. No balanced-preset activation yet. |

### Item Heuristic Validation (#3)

Legend: `PASS` = activated with correct rule + holds observed, `UNTESTED` = not yet validated in-game.

| Heuristic Function | Ability Name(s) | Status | Run | Rules fired |
|---|---|---|---|---|
| `_can_activate_zealot_relic` | `zealot_relic` | PASS | 2026-03-07-tier3-final | 2 consumes; `self_critical` observed (toughness-gated activation) |
| `_can_activate_force_field` | `psyker_force_field*` | PASS | 2026-03-07-tier3-final | 1 consume; activated under combat pressure |
| `_can_activate_drone` | `adamant_area_buff_drone` | PASS | 2026-03-07-tier3-final | 5 consumes; activated reliably in combat |
| `_can_activate_stimm_field` | `broker_ability_stimm_field` | PARTIAL | 2026-12-03 Hive Scum 2, Skitarii 1, run 3 | 27 consumes, every one a testing-preset override of `stimm_hold` (`testing_profile_priority` / `testing_profile_crowd`). The item path is validated; no balanced-preset Stimm Supply rule has fired yet. |
| `_can_activate_cryptic_chordclaw` | `cryptic_chordclaw` | PASS | 2026-12-03 Skitarii 1, Skitarii 2 | 18 + 16 consumes; `cryptic_chordclaw_priority_target`, `cryptic_chordclaw_chain`, plus testing-preset overrides of `cryptic_chordclaw_hold` |

### M5 Batch Validation (2026-03-11)

```text
Run ID: 2026-03-11-m5-batch1
Date (local): 2026-03-11
Date (UTC): 2026-03-11
Git commit: 8cce4bd (post hot-reload)
Log file: console-2026-03-11-18.25.35-84b3f3e9-7c0c-4425-9c6e-3dd118b4a90d.log
Bot lineup / abilities: Arbites (whistle blitz, standard grenades), bots with force staves
Map + difficulty: Standard mission, Tertium 5/6 bots

Staff charged fire (#43):
- p2 Purgatus (trigger_charge_flame): PASS
  - _may_fire swap confirmed: fire=shoot_pressed -> aim_fire=trigger_charge_flame (18:54:54.306)
  - charge override count: 4 (all staves matched, up from 1 pre-fix)
- p3 Surge / p4 Equinox (shoot_charged): PASS
  - _may_fire swap confirmed: fire=shoot_pressed -> aim_fire=shoot_charged (19:15:05.813)
  - p4 already PASS from v0.5.0; p3 uses same input, structurally identical
- p1 Voidstrike (trigger_explosion): PASS
  - _may_fire swap confirmed: fire=shoot_pressed -> aim_fire=trigger_explosion (20:04:16.133, run 2026-03-11-m5-fresh)
  - bot=2, weapon_template=forcestaff_p1_m1

Grenade/blitz (#4):
- Standard grenades (krak, fire): PASS (confirmed in earlier session, 7 charges)
- Zealot knives: PASS (auto-fire observed)
- Adamant whistle: PASS (fresh launch; FAIL after hot-reload)
  - 3/3 activations: charge confirmed
  - action_aim started from aim_pressed, chained to action_order_companion via aim_released
  - Charge consumed ~1s after activation (0.15s throw_delay + 0.3s trigger_time + frame latency)
  - Timestamps: 20:04:18.955→20:04:20.155, 20:04:22.151→20:04:23.348, 20:05:37.444→20:05:38.641
  - Hot-reload failure (previous session): component template_name likely reset to "none" by DMF reload
- Shock mine: UNTESTED (no bot equipped)
- Ogryn cluster grenades: PASS — 3 charges consumed (20:04:18.824, 20:04:22.779, 20:04:26.347)
- Zealot throwing knives: PASS — 8+ charges consumed; wield timeout noise (quick_throw returns to previous slot before our wield detection fires)
```

### Run 2026-03-11-m5-fresh

```text
Run ID: 2026-03-11-m5-fresh
Date (local): 2026-03-11
Date (UTC): 2026-03-11
Git commit: 8cce4bd (fresh launch, no hot-reload)
Log file: console-2026-03-11-20.01.33-7a0c9c5e-47ea-4b35-994c-aca0c09fc50b.log
Bot lineup / abilities: Arbites (whistle), Psyker (smite), Zealot (throwing knives), Ogryn (cluster grenades)
  Bot 2: forcestaff_p1_m1 (Voidblast)
Map + difficulty: Standard mission

Staff charged fire (#43):
- p1 Voidblast (trigger_explosion): PASS
  - _may_fire swap: fire=shoot_pressed -> aim_fire=trigger_explosion (20:04:16.133)
  - bot=2, weapon_template=forcestaff_p1_m1
- All 4 staves now confirmed PASS (p2 Purgatus in earlier session, p3/p4 in earlier session, p1 this session)

Later note (2026-04-23): that p1 signal turned out to be insufficient. A later live log still showed `forcestaff_p1_m1` entering `action_charge` and then falling back to plain `shoot_pressed` / `vent` with no `voidblast ...` confirmation, so the current branch treats p1 as re-validation pending after the live-`action_charge` fix.

Grenade/blitz (#4):
- Adamant whistle: PASS — 3/3 charge confirmed
- Ogryn cluster grenades: PASS — 3 charges consumed
- Zealot throwing knives: PASS — 8+ charges consumed (wield timeout noise, not real failure)
- Shock mine: UNTESTED

Regression checks:
- revive/rescue: PASS
- navigation/pathing: PASS
- basic combat loop: PASS
- Lua errors: no

Conclusion:
- #43 all 4 staves PASS. Issue can be closed.
- #4 whistle PASS on fresh launch. Hot-reload failure is dev-only, not a shipping blocker.
- Zealot knives wield timeout is cosmetic — quick_throw fires before wield detection.
- Shock mine still needs a bot equipped with it.

Bot pinging (#16): PASS (confirmed in earlier session)
Distant special penalty (#19): PASS (confirmed in earlier session)
Daemonhost avoidance (#17): UNVERIFIABLE (no spawn)

Regression checks:
- revive/rescue: PASS
- navigation/pathing: PASS
- basic combat loop: PASS
- Lua errors: no

Conclusion:
- #43 staff p2/p3/p4: promote to PASS. p1 needs dedicated test.
- #4 grenades: PASS. Whistle: FAIL, needs diagnosis.
- Batch overall: ready for merge except whistle (can ship independently).
```

**Template heuristic summary: 15/17 PASS, 1 N/A, 1 PARTIAL (Precision Stance fired only through testing-preset overrides).** Hive Scum and Skitarii rows from the 2026-12-03 DLC runs.
**Item heuristic summary: 4/5 PASS, 1 PARTIAL (Stimm Supply fired only through testing-preset overrides).**

**Remaining validation runs needed:**

1. **DLC follow-ups**: inject-ally servo-skull order with a downed ally, Arc Grenade, Force Field, and Stimm Supply and Precision Stance on the balanced preset

## dev/m5-batch2 Test Plan

Branch: `dev/m5-batch2` | Archived plan: `docs/superpowers/plans/2026-03-12-m5-batch2.md`

### Features under test

| Issue | Feature | What to verify |
|-------|---------|---------------|
| #40 | Tiered log levels | Off→silent; Info→patches only; Debug→decisions; Trace→sprint/suppression per-frame |
| #15 | Dodge suppression | Research-only — close if audit confirms no interaction |
| #34 | Poxburster targeting | Bots shoot at range, suppress when poxburster near human player |
| #16 | Ping anti-spam | Tag holds on one elite until death; no flipping; closer elite triggers escalation |
| #18 | Boss engagement | Vanilla deprioritization preserved; bot fights back when boss targets it |
| #48 | Player-tag smart-target response | Human-tagged elite/special/monster gets a modest target-selection score bonus without yanking bots out of active melee |
| #21 | Hazard abilities | Defensive ability (relic/shout) in fire/gas; no regression to Arbites stance defensive use |
| #39 | Healing deferral | Bot defers health station/med-crate/pickup to human; emergency override at <25% bot HP |
| #4 | Grenade heuristics | Krak→elite only; frag→horde 4+; smoke/shock→pressure tools; Psyker Assail/Smite/Chain Lightning fire with peril gate |

### Pre-test checklist

- [ ] All feature branches merged to `dev/m5-batch2`
- [ ] `make check` PASS on merged branch
- [ ] Bot loadouts cover: standard grenades, krak, smoke, throwing knives, psyker blitz, whistle
- [ ] Mod settings: test each log level setting
- [ ] Mission with mixed enemies (horde + elites + specials) for grenade heuristic validation
- [ ] Mission with hazard zones (fire/gas) for #21 validation

### Current status (2026-03-12)

| Issue | Feature | Status | Evidence / gap |
|-------|---------|--------|----------------|
| #15 | Dodge suppression audit | PASS | Audit-only, closed as not-a-bug |
| #16 | Ping anti-spam | PASS | Ping events seen in early `dev/m5-batch2` run |
| #18 | Boss engagement | PASS | Consume/engagement evidence seen in early `dev/m5-batch2` run |
| #48 | Player-tag smart-target response | PASS | Repeated `boosting score for player-tagged ... +3` lines in run `2026-03-12-m5-batch2-03` |
| #21 | Hazard abilities | PASS | `zealot_relic_hazard` confirmed earlier; `veteran_voc_hazard` observed in latest `dev/m5-batch2` run |
| #34 | Poxburster targeting | PASS | `suppressed poxburster target (near_human_player)` and `(too_close_to_bot)` at `Debug` |
| #39 | Healing deferral | UNKNOWN | No in-mission trigger logged yet |
| #40 | Tiered log levels | PASS | `Info/Debug/Trace` behavior exercised during batch2 validation; startup debug chatter now obeys level gating and event-log-backed post-run validation is usable |
| #4 | Grenade heuristics + Psyker blitz | PASS | Grenades/knives/whistle work; Assail validated on both `shoot` and `zoom -> zoom_shoot`; Smite validated on `charge_power_sticky -> use_power`; Chain Lightning validated on `charge_heavy -> shoot_heavy_hold -> shoot_heavy_hold_release -> action_spread_charged` |

### Run 2026-03-12-m5-batch2-05

```text
Run ID: 2026-03-12-m5-batch2-05
Date (local): 2026-03-12
Date (UTC): 2026-03-12
Git commit: local (post universal testing-profile leniency + Assail dual-path + foreign-input guard)
Log file: console-2026-03-12-20.33.39-6cf09325-5a2b-46e1-81c1-1df9d57d8da9.log
Bot lineup / abilities: included Psyker Assail, Psyker Smite, Veteran shout, Zealot relic, Psyker shield wall
Map + difficulty: mixed-combat mission

Stability:
- Lua errors: no BetterBots-specific error lines
- basic combat loop: PASS

#4 Grenade/blitz:
- psyker_assail: PASS
  - `bb-log summary`: 13 consumes for `psyker_throwing_knives`
  - both paths observed:
    - close/pressure path: `action=shoot`
    - aimed path: `action=zoom` then `action=zoom_shoot`
  - strongest success confirmation:
    - `grenade external action confirmed for psyker_throwing_knives (action=action_rapid_zoomed)`
- psyker_smite: PASS
  - intended sequence observed:
    - `weapon_template=psyker_smite ... action=charge_power_sticky`
    - `weapon_template=psyker_smite ... action=use_power`
  - old `charge_release` parser-noise no longer appears in this run
- guard behavior:
  - stray foreign inputs are now blocked and logged (`blocked foreign weapon action ... while keeping ...`) instead of being queued into the Psyker blitz templates

#40 Tiered log levels:
- PASS
  - debug-level validation logs remain visible and actionable during this run
  - startup debug chatter is gated behind Debug/Trace instead of always echoing at load

Conclusion:
- Assail and Smite are now validated in practice.
- The shared foreign-input guard removed the old Psyker blitz parser-noise path.
- #4 is ready for closure pending a final clean Chain Lightning confirmation.
```

### Run 2026-03-12-m5-batch2-06

```text
Run ID: 2026-03-12-m5-batch2-06
Date (local): 2026-03-12
Date (UTC): 2026-03-12
Git commit: local (post foreign-input guard)
Log file: console-2026-03-12-20.44.32-4a4f2a96-387f-4ab4-9bbf-ddc54b64a498.log
Bot lineup / abilities: included Psyker Chain Lightning
Map + difficulty: mixed-combat mission

Stability:
- Lua errors: no BetterBots-specific error lines
- basic combat loop: PASS

#4 Grenade/blitz:
- psyker_chain_lightning: PASS
  - intended heavy path observed:
    - `charge_heavy`
    - `shoot_heavy_hold`
    - `shoot_heavy_hold_release`
  - strongest success confirmation:
    - `grenade external action confirmed for psyker_chain_lightning (action=action_spread_charged)`
  - stray foreign inputs are blocked and logged instead of leaking into the template:
    - `blocked foreign weapon action charge_release while keeping psyker_chain_lightning wield`

Conclusion:
- Chain Lightning is now validated on the charged crowd-control path.
- With Assail and Smite already validated in the previous run, the Psyker blitz portion of #4 is complete.
```

### Run 2026-03-12-m5-batch2-04

```text
Run ID: 2026-03-12-m5-batch2-04
Date (local): 2026-03-12
Date (UTC): 2026-03-12
Git commit: local (post perf-instrumentation + Smite use_power fix)
Log file: console-2026-03-12-19.26.03-abeda3ac-73d0-4ce4-82c9-341ad6a28ab1.log
Bot lineup / abilities: included Veteran shout, Psyker dome + Smite, Zealot relic
Map + difficulty: mixed-combat mission

Stability:
- Lua errors: no
- basic combat loop: PASS

#21 Hazard abilities:
- PASS
  - `veteran_voc_hazard` observed once in this run
  - `zealot_relic_hazard` continues to appear in the same run

#4 Grenade/blitz:
- psyker_smite: PARTIAL PASS
  - repeated live sequence:
    - `grenade queued charge_power_sticky`
    - `grenade queued use_power`
    - `grenade external action confirmed for psyker_smite (action=action_use_power)`
  - residual issue:
    - intermittent `Could not find matching input_sequence for queued action_input "charge_release" in template "psyker_smite"`
- psyker_force_field_dome: PASS
  - one full confirmed activation:
    - `fallback item queued psyker_force_field_dome input=combat_ability`
    - `aim_force_field`
    - `place_force_field`
    - `charge consumed for psyker_force_field_dome`
    - `fallback item confirmed charge consume ... (rule=force_field_ranged_pressure)`
  - a second dome attempt started in the same run but was not cleanly confirmed to completion from logs alone
- psyker_assail:
  - no in-game evidence yet in this run

Conclusion:
- #21 can be promoted to PASS.
- Dome remains validated.
- Smite now works in practice, but the residual `charge_release` parser-noise keeps the Psyker blitz work short of fully clean.
- #4 remains open for Assail evidence and Smite cleanup.
```

### Run 2026-03-12-m5-batch2-02

```text
Run ID: 2026-03-12-m5-batch2-02
Date (local): 2026-03-12
Date (UTC): 2026-03-12
Git commit: local (post poxburster-debug + item-rule-attribution + grenade cleanup-lock fixes)
Log file: console-2026-03-12-15.24.57-b0aee589-fffe-4c97-9b36-17973ef85b25.log
Bot lineup / abilities: included Zealot relic, Veteran shout, Psyker Chain Lightning
Map + difficulty: mixed-combat mission with hazards and multiple poxbursters

#34 Poxburster targeting:
- PASS
  - `suppressed poxburster target (near_human_player)`
  - `suppressed poxburster target (too_close_to_bot)`

#21 Hazard abilities:
- zealot_relic: PASS
  - visual: yes
  - rule-attributed log: yes
  - key lines: `fallback item queued zealot_relic input=channel (rule=zealot_relic_hazard)`
               `fallback item confirmed charge consume for zealot_relic (profile=channel, rule=zealot_relic_hazard)`
- veteran_combat_ability_shout: PARTIAL
  - visual: yes (general shout use)
  - hazard-specific rule: no
  - key lines: repeated `hazard=true` decisions with `rule=veteran_voc_hold`; no `veteran_voc_hazard` observed

#4 Grenade/blitz:
- zealot_throwing_knives: PASS
- adamant_whistle: PASS
- ogryn_grenade_box_cluster: PASS
- psyker_chain_lightning: FAIL
  - visual: player observed only light-cast behavior
  - strongest log signal: queued `shoot_light_pressed` then `shoot_light_hold_release`
  - no charged-path evidence (`charge_heavy` / `shoot_heavy_hold`) in this run

Regression checks:
- Lua errors: no
- basic combat loop: PASS

Conclusion:
- #34 is validated.
- #21 is partially validated: hazard-triggered relic works, hazard-triggered veteran shout still needs an in-game hit.
- #4 remains open because Chain Lightning is using the light path instead of the charged crowd-control path documented for bot use.
```

### Run 2026-03-12-m5-batch2-03

```text
Run ID: 2026-03-12-m5-batch2-03
Date (local): 2026-03-12
Date (UTC): 2026-03-12
Git commit: local (post Chain Lightning charged-path + relic interaction lock guard fixes)
Log file: console-2026-03-12-17.25.56-9995a2c3-d860-4399-a7fa-5158b17afc61.log
Bot lineup / abilities: included Zealot relic, Veteran shout, Psyker Chain Lightning
Map + difficulty: mixed-combat mission

Stability:
- Lua errors: no
- basic combat loop: PASS

#48 Player-tag smart-target response:
- PASS
  - repeated confirmation lines:
    - `boosting score for player-tagged renegade_grenadier +3`
    - `boosting score for player-tagged cultist_flamer +3`

#21 Hazard abilities:
- zealot_relic: PASS
  - key lines:
    - `fallback item queued zealot_relic input=channel (rule=zealot_relic_hazard)`
    - `fallback item confirmed charge consume for zealot_relic (profile=channel, rule=zealot_relic_hazard)`
- veteran_combat_ability_shout: not re-observed on hazard-specific rule in this run

#4 Grenade/blitz:
- psyker_chain_lightning: PARTIAL
  - charged heavy path observed:
    - `grenade queued wield for psyker_chain_lightning (rule=grenade_chain_lightning_crowd)`
    - `charge_heavy`
    - `shoot_heavy_hold`
    - `shoot_heavy_hold_release`
  - strongest success confirmation:
    - `grenade external action confirmed for psyker_chain_lightning (action=action_spread_charged)`
    - `grenade released cleanup lock without explicit unwield (action confirmed)`
  - gap:
    - many later attempts still end with `grenade released cleanup lock without explicit unwield (slot changed)` and no matching `action confirmed` line, so reliability is still mixed

Relic interaction crash guard:
- PARTIAL
  - no crash reproduced in this run
  - the exact former crash path (interaction entry requesting `slot_unarmed` while relic lock is active) was not directly re-hit, so the guard fix is not yet specifically validated

Conclusion:
- #48 is validated.
- #21 remains partial.
- #4 improves from “light path only” to “charged path confirmed once, but inconsistent.”
- The branch is stable in this run, but the relic interaction fix still needs a direct interaction-state re-test.
```

### Run 2026-03-13-p0-p1-stabilization-01

```text
Run ID: 2026-03-13-p0-p1-stabilization-01
Date (local): 2026-03-13
Date (UTC): 2026-03-13
Git commit: local (exact SHA not captured in run log)
Log file: console-2026-03-13-13.21.23-06323070-33d6-49e5-9e07-a918eea1e556.log
Bot lineup / abilities: 4 Arbites bots; repeated Nuncio-Aquila drone + whistle usage
Map + difficulty: extended mission session (stress run)

Stability:
- Lua errors: no
- basic combat loop: PASS
- startup/load: PASS (`BetterBots loaded`)

#50 Arbites drone crash guard:
- PASS
  - no `Script Error`, `Lua Stack`, or crash lines in the session log
  - repeated successful drone sequences observed:
    - `fallback item queued adamant_area_buff_drone input=combat_ability`
    - `fallback item queued adamant_area_buff_drone input=aim_drone`
    - `fallback item queued adamant_area_buff_drone input=release_drone`
    - `charge consumed for adamant_area_buff_drone (charges=1)`
  - summary counts:
    - 12 consumes for `adamant_area_buff_drone`
    - 12 consumes for `adamant_whistle`
  - note: the specific animation-guard fallback branch did not log in this run, so this is strong no-crash evidence rather than direct proof of the fallback path

#51 Ranged ammo threshold override:
- PARTIAL
  - live-session evidence only:
    - repeated `ranged ammo gate lowered from 0.5 to 0.2`
  - this confirms the override is active in-game, but this run does not prove user-visible ranged behavior across the full 20%-50% reserve window

#61/#62 Precision targeting / grenade aim:
- UNKNOWN
  - not meaningfully exercised in this Arbites-only run

#52 Melee heavy-bias reduction:
- UNKNOWN
  - not evidenced in log and not isolated by this run composition

Conclusion:
- The branch survives an extended 4-Arbites stress run with repeated drone and whistle activations and no crash signature.
- #50 now has strong in-game stability evidence.
- Remaining validation should focus on a mixed lineup that can exercise smart targeting, grenade aim, and melee attack choice.
```

**New issue discovered in H-02b:**

Psyker bot exploded twice from warp overcharge. Scrier's Gaze builds peril while active, and without Venting Shriek (different ability slot) the bot has no way to vent. The `block_peril_window` gate correctly prevents re-activation at high peril, but cannot cancel an active stance. Needs investigation — possible mitigations:
- Block Scrier's Gaze activation if bot lacks a peril vent ability
- Lower the peril ceiling for stance activation (e.g., block above 0.50 instead of 0.90)
- Tie into stance cancellation (#12) to exit early when peril is critical

### Run 2026-04-07-profile-overhaul

```text
Run ID: 2026-04-07-profile-overhaul
Date (local): 2026-04-07
Date (UTC): 2026-04-07
Git commit: 8520485 (dev/v0.9.1)
Log file: (hot-reload session, no dedicated log captured)
Bot lineup / abilities:
  Veteran: Voice of Command + Focus Target + plasma + Devil's Claw
  Zealot: Chorus + Martyrdom keystone + Relic Blade + Flamer + Benediction aura
  Psyker: Venting Shriek + Warp Siphon + Force Greatsword m1 + Voidblast staff p4
  Ogryn: Indomitable charge + Heavy Hitter keystone + Bully Club + Rumbler
Map + difficulty: hot-reload test session

Profile loading:
- PASS
  - all 4 classes loaded successfully after hot-reload
  - user confirmed "works" — bots spawned with correct archetypes and weapons
  - Tertium "None" yield fix (#68): profile.name guard prevents overwriting

Later default-profile swap (2026-04-20):
- The shipped built-in defaults were later retuned for validation coverage and no longer match the April 7 lineup above.
- Current defaults: Veteran = VoC + Focus Target + precision lasgun + chainsword; Zealot = Fury + Martyrdom + chainaxe + stub revolver; Psyker = Scrier's Gaze + Brain Rupture + electrokinetic staff + force sword; Ogryn = Point-Blank Barrage + Kickback + latrine shovel.
- That later swap has static coverage and profile-loading coverage, but it does not yet have a dedicated live mission entry in this tracker.
    Tertium/SoloPlay external profiles (validated in earlier run 0)

Ability activation:
- UNKNOWN
  - hot-reload session confirms profiles load, but abilities need a full
    fresh-launch mission to validate activation with the new talent trees

Regression checks:
- revive/rescue: UNKNOWN
- navigation/pathing: UNKNOWN
- basic combat loop: PASS (bots fighting observed)
- Lua errors: no

Conclusion:
- Bot profile overhaul loads in-game. Full mission validation needed to
  confirm ability activation and talent synergies with the new builds.
- Tertium None yield fix (#68) already validated in earlier session.
```

### Run 2026-04-11-dh-first-spawn

```text
Run ID: 2026-04-11-dh-first-spawn
Date (local): 2026-04-11
Date (UTC): 2026-04-11
Git commit: 74e0d43 (v0.10.0, pre-fix)
Log file: console-2026-04-11-16.51.08-7b0e1b12-f7ec-459e-8dd6-2d556581d8d0.log
JSONL file: betterbots_events_1775926799.jsonl
Bot lineup / abilities:
  Psyker: discharge_shout_improved + smite blitz + forcestaff_p2_m1 + forcesword
  Veteran: combat_ability_shout + krak grenade + lasgun_p3_m2 + combatknife
  Ogryn: charge_increased_distance + grenade_box_cluster + ogryn_rippergun_p1_m1 + ogryn_combatblade
  Zealot: invisibility_improved + zealot_throwing_knives + combatknife + flamer_p1_m1
Map + difficulty: live mission, chaos_daemonhost spawned via monster pacing

#17 Daemonhost avoidance evidence:
- FAIL (GAP EXPOSED)
  - DH spawned 17:01:26
  - 17:02:42.732 bot 5 pinged chaos_daemonhost (reason: target_enemy)
    — bots were already targeting dormant DH from vanilla selection
  - 17:02:42.753 "grenade queued wield for psyker_smite (rule=grenade_smite_priority_target)"
    — psyker_smite approved against dormant DH, no suppression
  - JSONL line 54953 at t=165.71: psyker_smite decision result=true,
    ctx.target_enemy=chaos_daemonhost, target_is_monster=true,
    num_nearby=0, monster_count=0, priority/urgent/opportunity_target_enemy=none
  - 17:02:44.963 smite landed ("grenade external action confirmed for psyker_smite")
  - 17:02:43.827 onward "restoring monster weight for boss targeting bot chaos_daemonhost"
    — post-aggro amplifier (secondary, not the ignition)
  - ZERO dh_suppress_melee / dh_suppress_ranged log lines in the entire session
    — the condition_patch wrappers never fired because they sit on BT
    melee/shoot conditions; grenades and blitzes go through grenade_fallback
    and can_activate_ability, bypassing those wrappers entirely.

Root cause:
- heuristics_context.lua `build_context()` set `target_is_monster=true` for DH
  (vanilla breed tag) with no daemonhost awareness.
- heuristics_grenade.lua `_grenade_priority_target` used `target_is_monster` as a
  green-light priority-target signal without a DH carve-out. Fires for
  smite / psyker knives / vet krak / zealot knives / ogryn rock / broker missile.
- heuristics_grenade.lua `_grenade_assail` monster fast-path same issue.
- heuristics_arbites.lua `_can_activate_adamant_stance` monster_pressure same.
- heuristics_arbites.lua `_can_activate_drone` monster_fight same.

Fix staged (local, not yet pushed, not yet re-validated):
- 03ce4fd fix(heuristics): refuse dormant daemonhost via target_is_dormant_daemonhost (#17)
- ffe7c6b test(heuristics): cover build_context DH flag + patch testing_profile gap (#17)
- Adds ctx.target_is_dormant_daemonhost flag in build_context via global
  aggro_state check against the target breed's perception blackboard.
- Global semantics (not bot-relative): once DH enters aggro_state=aggroed
  on anyone, the whole group commits — trying to run from a triggered DH
  is not a recoverable tactic.
- Gates 5 heuristic sites via shared _is_monster_signal_allowed helper.
- Wires daemonhost_avoidance setting (#81) into Heuristics.init so the
  toggle actually affects the grenade/blitz path (previously only affected
  condition_patch and sprint).
- Tests: 796 → 813 (+17 cases including direct build_context coverage).

Open (deferred, separate issue worth filing):
- How chaos_daemonhost enters bot target_enemy pre-aggro with zero other
  enemies in proximity. Vanilla _is_valid_target requires
  aggroed_minion_target_units[unit]; no code found that writes passive DH
  into that set. Codex cross-review (session 019d7dc0) couldn't trace the
  writer. The heuristic carve-out masks the symptom but doesn't address
  the upstream quirk.

Regression checks:
- revive/rescue: PASS (5 revive_candidate lines observed in session)
- navigation/pathing: PASS
- basic combat loop: PASS (22 veteran shout consumes, 17 psyker shout consumes)
- Lua errors: no

Conclusion:
- #17 suppression gap confirmed and patched. Re-validation with the new
  build is the next gate. Expected shape: *_block_dormant_daemonhost rule
  hits on a DH spawn, no smite/knife/krak/rock/missile fire on dormant DH,
  normal combat resuming once DH aggros on any party member.
- Issue #17 comment posted 2026-04-11 with full evidence.
```

### Run 2026-04-11-poxburster-push

```text
Run ID: 2026-04-11-poxburster-push
Date (local): 2026-04-11
Date (UTC): 2026-04-11
Git commit: 07655a0 (v0.10.0)
Log file: console-2026-04-11-16.16.43-21381d2c-a496-4023-9696-734534acf458.log
Bot lineup: included Arbites (powermaul_p1_m2 / powermaul_p2_m1) and Ogryn
  (ogryn_club_p1_m3) — confirmed via `bot weapon:` debug lines before the
  push event.
Map + difficulty: live mission with poxburster spawn

#54 Poxburster push evidence:
- PASS (full chain at 16:33:12, sub-second window):
  - 16:33:12.312 "suppressed poxburster target_enemy (too_close_to_bot)"
  - 16:33:12.478 "poxburster in push range, keeping target for melee push"
  - 16:33:12.479 "defend gate bypassed for poxburster target"
  - 16:33:12.531 "pushing poxburster (bypassed outnumbered gate)"
- The final line is the instrumentation signal emitted from
  `poxburster._should_push` after the outnumbered-gate bypass returns
  `true, push_action_input`, confirming the end-to-end path:
  close-range suppression → push-range override → defend bypass →
  push action queued.
- `_should_defend` ran before `_should_push` (setting
  `scratchpad._bb_bot_unit`), so the throttle key
  `poxburster_push:<target>:<bot_unit>` had a real unit instead of `nil`.

#74 Poxburster push per-bot discriminator evidence:
- PASS (infrastructure validated):
  - The push line emitted cleanly with the fixed throttle key
    (`poxburster_push:<target>:<bot_unit>` constructed via the
    `scratchpad._bb_bot_unit` capture from `_should_defend` shipped in
    v0.9.1 commits 80459d8 + 773c067).
  - No `nil`-unit collision artifacts, no dropped multi-bot lines.
- Residual UX gap: the printed message itself does not carry a bot
  identifier. The dedup is correct but a human reader still cannot tell
  from `pushing poxburster (bypassed outnumbered gate)` alone which bot
  acted. That is a log-ergonomics improvement, not a bug — captured as
  a future polish item, not a blocker.

Regression checks:
- basic combat loop: PASS
- Lua errors: no

Conclusion:
- #54 closed with full chain evidence.
- #74 closed — throttle discriminator shipped in v0.9.1 and exercised
  in production without collision.
```

### Run 2026-04-13-v0.11.0-combat-execution-01

```text
Run ID: 2026-04-13-v0.11.0-combat-execution-01
Date (local): 2026-04-13
Date (UTC): 2026-04-13
Git commit: d80b934 (pre follow-up logging + hook-guard docs)
Log file: console-2026-04-13-14.10.19-dcbaab88-4b7a-4797-bd74-76e3f399fa32.log
Bot lineup / abilities: mixed live squad including Veteran krak, Ogryn box, Zealot knives, Psyker smite, flamer, and Purgatus staff
Map + difficulty: live mission, combat-heavy session (multiple daemonhost spawns reported by the player)

v0.11.0 evidence:
- #93 grenade ballistic execution: PASS
  - visual: yes (player-confirmed in session)
  - charge consumed log: yes
  - key lines / counts:
    - 11 `grenade charge consumed for veteran_krak_grenade`
    - 6 `grenade charge consumed for ogryn_grenade_box_cluster`
    - 12 `grenade charge consumed for zealot_throwing_knives`
    - repeated `grenade external action confirmed for psyker_smite`
- ammo pickup regression: PASS
  - visual: yes (player-confirmed in session)
  - pickup success log: yes
  - key lines / timestamps:
    - multiple `ammo pickup success: large_clip ...`
    - multiple `ammo pickup success: small_clip ...`
- #87 sustained fire: PARTIAL
  - stream routing log: yes
  - hold confirmation log: no
  - key lines / timestamps:
    - `stream action queued for flamer_p1_m1 via shoot_braced`
    - `stream action queued for forcestaff_p2_m1 via trigger_charge_flame`
    - zero `holding sustained fire inputs`
- #32 mule pickup stability: PARTIAL
  - crash fix signal: yes
  - tome/scripture pickup confirmation: no
  - key lines / timestamps:
    - `cleared stale mule pickup ref`
    - zero live tome/scripture carry confirmation lines
- #89 grenade pickup heuristic: PARTIAL
  - policy log: yes
  - pickup success log: no
  - key lines / timestamps:
    - `grenade pickup permitted ...`
    - `grenade pickup bound into ammo slot`
    - zero `grenade pickup success`
- #90 target-type hysteresis: UNKNOWN
  - key lines / timestamps:
    - zero `type flip ...`
    - zero `type hold ... over raw ...`
- #91 weakspot aim MVP: UNKNOWN
  - key lines / timestamps:
    - zero `weakspot aim selected ...`
- #17 daemonhost avoidance: FAIL
  - dormancy suppression log: no
  - key lines / timestamps:
    - `Spawned monster chaos_daemonhost successfully`
    - repeated `restoring monster weight for boss targeting bot chaos_daemonhost`
    - `bot 5 pinged chaos_daemonhost (reason: target_enemy)`
    - zero `dh_suppress_*` lines

Regression checks:
- revive/rescue: PASS
- navigation/pathing: PASS
- basic combat loop: PASS
- Lua errors: no (error lines = 0)

Conclusion:
- #93 has live throw/consume evidence and is releasable from logs.
- Ammo pickup is fixed in live play.
- #82, #87, #90, #91 remain validation-gated.
- #17 is not closeable from this session; the run is evidence against closure.
```

### Run 2026-04-13-v0.11.0-combat-execution-02

```text
Run ID: 2026-04-13-v0.11.0-combat-execution-02
Date (local): 2026-04-13
Date (UTC): 2026-04-13
Git commit: 2b4574e+ / 4dd9a96+ / 6a4cbe5+ / d80b934 (post sustained-fire hold fix, pickup-success logging, grenade wield unblock)
Log file: console-2026-04-13-15.20.37-656e5a8c-12cf-40a6-935a-4d044c41a745.log
Bot lineup / abilities: mixed live squad including flamer, Purgatus, Veteran krak, Ogryn box, Psyker smite, lasgun weakspot routing
Map + difficulty: live combat-heavy session

v0.11.0 evidence:
- #87 sustained fire: PASS
  - stream routing log: yes
  - hold confirmation log: yes
  - key lines / timestamps:
    - `15:27:02.693 ... stream action queued for forcestaff_p2_m1 via trigger_charge_flame`
    - `15:27:02.693 ... holding sustained fire inputs (bot=2, template=forcestaff_p2_m1, action=trigger_charge_flame)`
    - `15:27:04.820 ... stream action queued for flamer_p1_m1 via shoot_braced`
    - `15:27:04.821 ... holding sustained fire inputs (bot=5, template=flamer_p1_m1, action=shoot_braced)`
  - parser noise:
    - one stray `zoom_release` parser error on `unarmed`; no flamer or Purgatus parser errors
- #89 grenade pickup heuristic: PARTIAL
  - policy log: yes
  - pickup success log: yes
  - key lines / timestamps:
    - `15:32:12.742 ... grenade pickup success: small_clip (bot=5, charges=0->2/12)`
    - `15:33:02.025 ... grenade pickup success: ammo_cache_deployable (bot=5, charges=0->12/12)`
    - `15:33:02.750 ... grenade pickup success: ammo_cache_deployable (bot=4, charges=2->3/3)`
  - remaining gap:
    - still no unambiguous standalone `small_grenade` world pickup confirmation
- #91 weakspot aim MVP: PARTIAL
  - runtime route log: yes
  - key lines / timestamps:
    - `15:26:47.045 ... weakspot aim selected j_head (weapon=lasgun_p3_m2, bot=3)`
  - remaining gap:
    - issue body asked for stronger in-game weakspot efficacy / breakpoint validation
- #93 grenade ballistic execution: PASS
  - key lines / timestamps:
    - repeated `grenade charge consumed for veteran_krak_grenade`
    - `15:27:52.327 ... grenade charge consumed for ogryn_grenade_box_cluster`
    - repeated `grenade external action confirmed for psyker_smite`

Conclusion:
- #87 is closeable from this run.
- #89 gained real runtime evidence, but still does not meet its stricter issue text yet.
- #91 now has live weakspot-routing confirmation and is closeable on the MVP "runtime path proven" standard.
```

### Run 2026-04-15-v0.11.0-tome-regression

```text
Run ID: 2026-04-15-v0.11.0-tome-regression
Date (local): 2026-04-15
Date (UTC): 2026-04-15
Git commit: dev/v0.11.0 working tree after the mule-pickup slot-cache fix (post-`24c6e00` local validation run)
Log file: console-2026-04-15-12.52.04-c4ab46ed-a65e-44d1-9dc4-c3816d070a6b.log
Bot lineup / abilities: mixed live squad including psyker shout, veteran shout, zealot relic, knives, ogryn frag/charge
Map + difficulty: `dm_rise`, Heresy/Hunting Grounds, `side_mission_tome`

v0.11.0 evidence:
- #32 mule pickup stability: PARTIAL
  - post-fix tome mission crash regression: pass
  - tome/scripture pickup confirmation: no
  - key lines / timestamps:
    - `12:53:17.499 ... side_mission(side_mission_tome)`
    - `12:55:21.357 ... cleared stale mule pickup ref (source=behavior_component.interaction_unit)`
    - `12:55:21.357 ... cleared stale mule pickup ref (source=behavior_component.interaction_unit)`
    - `bb-log summary`: `Error lines: 0`
  - remaining gap:
    - zero positive tome/scripture carry or consume lines, so the issue is still not closeable as a pickup feature
- #89 grenade pickup heuristic: PARTIAL
  - pickup success log: yes
  - key lines / timestamps:
    - `12:55:27.267 ... grenade pickup success: small_clip (bot=2, charges=4->6/12)`
    - `12:58:20.743 ... grenade pickup success: small_clip (bot=2, charges=0->2/12)`
  - remaining gap:
    - still no standalone `small_grenade` world pickup confirmation
- #90 target-type hysteresis: UNKNOWN
  - key lines / timestamps:
    - zero `type flip ...`
    - zero `type hold ... over raw ...`
- #17 daemonhost avoidance: UNKNOWN
  - key lines / timestamps:
    - no daemonhost spawn in this run

Conclusion:
- The mule-pickup slot-cache fix survived a live tome mission without reproducing the 2026-04-15 noon crash.
- That is only a regression check, not full #32 closure evidence.
- No additional issue becomes closeable from this run.
```

### Run 2026-04-15-v0.11.0-book-manual-confirmation

```text
Run ID: 2026-04-15-v0.11.0-book-manual-confirmation
Date (local): 2026-04-15
Date (UTC): 2026-04-15
Git commit: dev/v0.11.0 working tree after the mule-pickup success-log hook
Evidence type: direct in-game observation from the operator during live play

v0.11.0 evidence:
- #32 mule pickup stability: PASS
  - behavior confirmation: yes
  - authoritative post-hook log line: no
  - observed behavior:
    - a bot picked up the side-mission book
    - the top-right scripture counter incremented immediately afterward
  - context:
    - the confirming run happened after the repo-level mule-assignment override was already in place
    - BetterBots now also logs `mule pickup success: tome|grimoire (bot=<slot>)`, but that hook landed after the earlier tome-regression run and did not yet have a fresh confirming mission log

Conclusion:
- #32 is closeable from direct in-game confirmation.
- Future regressions should use the new `mule pickup success: ...` line as the authoritative log signal instead of relying on assignment logs or memory.
```

### Run 2026-04-15-v0.11.0-book-success-and-open-gates

```text
Run ID: 2026-04-15-v0.11.0-book-success-and-open-gates
Date (local): 2026-04-15
Date (UTC): 2026-04-15
Git commit: dev/v0.11.0 working tree after mule-pickup success logging, BT-side target-type debounce, and companion-tag churn fixes
Log file: console-2026-04-15-18.01.55-f3aa051f-6f95-4c12-afcc-f66d4839fa59.log
Bot lineup / abilities: mixed live squad including Arbites mastiff, veteran krak grenade, zealot dash, ogryn taunt
Map + difficulty: live tome mission

v0.11.0 evidence:
- #32 mule pickup stability: PASS
  - authoritative success log: yes
  - key lines / timestamps:
    - `18:04:53.480 ... assigned proactive mule pickup for tome`
    - `18:05:16.723 ... mule pickup success: tome (bot=4)`
    - `18:05:16.883 ... cleared stale mule pickup ref (source=behavior_component.interaction_unit)`
- #82 perf low-hanging fruit audit: STILL OPEN
  - key line / timestamp:
    - `18:09:24.214 ... bb-perf:auto: 124.5 µs/bot/frame total (61576 bot frames, 944763 calls, 7665.000 ms total)`
  - conclusion:
    - latest live sample is above the original `<80 µs/bot/frame` target
- #90 target-type hysteresis: STILL OPEN
  - key counts:
    - `92` `switch_melee|switch_ranged entered`
    - `43` `suppressed opposite-type switch ...`
    - `0` `type hold ...`
    - `0` `type flip ...`
  - conclusion:
    - BT-side debounce is firing, but visible switch churn remains high
- #17 daemonhost avoidance: UNKNOWN
  - key lines / timestamps:
    - no daemonhost spawn in this run
    - only debug context probes showed `target_is_dormant_daemonhost = false`

Other confirmations:
- no crashes:
  - `bb-log summary`: `Error lines: 0`
- grenade and ammo pickup regressions stayed green:
  - `18:05:40.128 ... grenade pickup success: small_grenade (bot=2, charges=2->3/3)`
  - `18:05:57.468 ... grenade pickup success: small_grenade (bot=5, charges=0->1/1)`
  - `18:08:35.377 ... grenade pickup success: small_grenade (bot=3, charges=0->3/3)`
  - `18:06:34.661 ... ammo pickup success: ammo_cache_deployable (bot=2, ammo=99%->105%)`
  - `18:06:35.389 ... ammo pickup success: ammo_cache_deployable (bot=5, ammo=77%->100%)`

Conclusion:
- #32 is now closed on authoritative runtime log evidence, not only manual observation.
- #82 remains open.
- #90 remains open.
- #17 still needs a real daemonhost encounter.
```

### Run 2026-04-15-v0.11.0-small-grenade-confirmation

```text
Run ID: 2026-04-15-v0.11.0-small-grenade-confirmation
Date (local): 2026-04-15
Date (UTC): 2026-04-15
Git commit: dev/v0.11.0 working tree after grenade-pickup success logging and sticky reservation fixes
Log file: console-2026-04-15-14.44.35-da4b2a9a-48d4-4aa4-8c7a-4b6d71d03dd5.log
Bot lineup / abilities: mixed live squad including adamant whistle, veteran krak grenade, zealot knives, ogryn frag
Map + difficulty: live combat session

v0.11.0 evidence:
- #89 grenade pickup heuristic: PASS
  - policy log: yes
  - standalone `small_grenade` success log: yes
  - key lines / timestamps:
    - `14:46:59.743 ... grenade pickup permitted: all eligible humans above reserve`
    - `14:46:59.743 ... grenade pickup bound into ammo slot`
    - `14:47:02.024 ... grenade pickup success: small_grenade (bot=3, charges=0->3/3)`
    - `14:48:20.564 ... grenade pickup permitted: all eligible humans above reserve`
    - `14:48:20.564 ... grenade pickup bound into ammo slot`
    - `14:48:23.146 ... grenade pickup success: small_grenade (bot=3, charges=1->3/3)`
  - supporting signals:
    - repeated `grenade pickup skipped: ability does not use grenade pickups` lines in the same run, confirming non-pickup blitz users were excluded from arbitration
    - `bb-log summary`: `Error lines: 1`, but none of the grenade pickup evidence depends on that unrelated error

Conclusion:
- #89 is closeable from this run.
- The previously missing standalone `small_grenade` world-pickup confirmation now exists twice in one live session.
```

### Run 2026-04-15-v0.11.0-daemonhost-regression-03

```text
Run ID: 2026-04-15-v0.11.0-daemonhost-regression-03
Date (local): 2026-04-15
Date (UTC): 2026-04-15
Git commit: f7b3e18+ (stage-aware daemonhost branch before close-range suppression restore)
Log file: console-2026-04-15-18.12.45-1f5fb20f-7bff-4a5a-a0b4-ce39ce25b999.log
Bot lineup / abilities: mixed squad including psyker smite and zealot throwing knives
Map + difficulty: live daemonhost encounter

#17 daemonhost avoidance: FAIL
- sleeping daemonhost spawned:
  - `18:15:26.033 ... Spawned monster chaos_daemonhost successfully`
- bots still used offensive abilities before reliable daemonhost suppression appeared:
  - `18:15:31.776 ... grenade queued wield for psyker_smite (rule=grenade_smite_priority_target)`
  - repeated `grenade charge consumed for zealot_throwing_knives`
- later evidence showed the branch could identify the daemonhost correctly once state had caught up:
  - `18:15:51.353 [target_daemonhost_stage] = 6`
  - `18:15:51.354 [target_is_dormant_daemonhost] = false`
  - `18:15:59.768 ... melee suppressed (target is dormant daemonhost)`
  - `18:15:59.768 ... ranged suppressed (target is dormant daemonhost)`
- conclusion:
  - the stage-aware target gate was not enough
  - offensive abilities were still allowed near a sleeping daemonhost before `target_enemy`/target-state suppression converged

Follow-up fix staged after this run:
- restore a tight close-range daemonhost proximity gate for offensive abilities plus close-range ranged checks
- keep the longer-range target-based dormant-daemonhost carve-out for direct daemonhost targets
```

### Run 2026-04-24-v1.0.0-daemonhost-observation-04

```text
Run ID: 2026-04-24-v1.0.0-daemonhost-observation-04
Date (local): 2026-04-24
Date (UTC): 2026-04-24
Git commit: dev/v1.0.0 after charged-weapon/blitz targeting fixes
Log file: console-2026-04-24-09.15.48-d7fdfcb1-dd40-4a14-b8cd-de990858a54b.log
Bot lineup / abilities: mixed squad; first segment preserved external profiles, second segment used BetterBots profiles
Map + difficulty: live combat session with daemonhost spawn

#17 daemonhost avoidance: INCONCLUSIVE / NOT VALIDATED
- daemonhost spawned:
  - `09:20:00.674 ... Spawned monster chaos_daemonhost successfully`
- bots later targeted and engaged it:
  - `09:22:29.102 ... bot 5 pinged chaos_daemonhost (reason: target_enemy)`
  - `09:22:29.315 ... bot weapon: ... stubrevolver_p1_m2 ... action=grenade_ability ... target_breed=chaos_daemonhost`
  - `09:22:29.315 ... bot weapon: ... lasgun_p3_m3 ... action=zoom_shoot ... target_breed=chaos_daemonhost`
  - `09:22:29.340 ... grenade aim ballistic for veteran_krak_grenade ... target_breed=chaos_daemonhost`
  - `09:22:29.341 ... grenade aim flat fallback for psyker_smite ... target_breed=chaos_daemonhost`
  - `09:22:30.487 ... grenade releasing toward ... target_breed=chaos_daemonhost`
- no `dormant_daemonhost` suppression lines appeared in this encounter
- supporting context only shows BetterBots treating the current target as non-dormant:
  - `09:21:36.777 ... [target_is_dormant_daemonhost] = false`
  - later context snapshots also print `target_is_dormant_daemonhost = false`
- adjacent logs:
  - `console-2026-04-23-16.43.14-de19ea9a-78df-4316-b878-c15036ee76cd.log` spawned daemonhosts at `16:46:06.543` and `16:52:21.380`; bots pinged/restored monster weight for one at `16:47:12-16:47:25`, with no suppression proof
  - `console-2026-04-24-08.21.22-853d01c4-0e56-4784-a2fd-7afb169be015.log` spawned a daemonhost at `08:24:58.361`, with no BetterBots engagement/suppression proof

Conclusion:
- this does not validate #17
- if the daemonhost was already fully aggroed before `09:22:29`, bot commitment was expected
- if it was still dormant or only waking, this is still a daemonhost-avoidance failure
- the text log lacks the decisive first-action `target_daemonhost_stage` / `target_daemonhost_aggro_state` values, so the next validation pass needs those values logged when a daemonhost target/action is allowed or suppressed
- follow-up 2026-04-28: text logging now includes `target=<breed> stage=<N> aggro_state=<state> dormant=<bool>` on dormant melee/ranged suppression and on allowed ability activations against daemonhost targets. The next daemonhost run should use the first `ability allowed against daemonhost` or `*_suppressed (... daemonhost ...)` line as the decisive classifier evidence.
```

### Run 2026-04-16-v0.11.0-target-type-hysteresis-closure

```text
Run ID: 2026-04-16-v0.11.0-target-type-hysteresis-closure
Date (local): 2026-04-16
Date (UTC): 2026-04-16
Git commit: main working tree after the BotPerceptionExtension._update_target_enemy hook fix and consolidated bot_perception_extension install
Log file: console-2026-04-16-17.51.56-7d4a2e9c-1ea7-4dbf-a4f0-0337a9f5cd8a.log
Bot lineup / abilities: mixed live squad including zealot relic, veteran shout, psyker shout, knives, frag grenades
Map + difficulty: live combat session

v0.11.0 evidence:
- #90 target-type hysteresis: PASS
  - math-layer runtime proof: yes
  - perf row: yes
  - key counts:
    - `32` `type flip ...`
    - `46` `type hold ...`
    - `4` `suppressed opposite-type switch ...`
    - `72` `wrong slot ...`
  - key lines / timestamps:
    - `17:55:47.689 ... type hold ranged over raw melee (melee=7.01, ranged=7.00)`
    - `17:55:54.213 ... type flip ranged -> melee`
    - `17:56:39.709 ... bot 3 suppressed opposite-type switch ranged -> melee (elapsed=0.02s)`
    - `18:01:05.447 ... bb-perf:auto: target_type_hysteresis.post_process 143.000 ms total (11473 calls, 12.5 us/call)`
  - conclusion:
    - the hysteresis hook is now running on the correct live path
    - raw melee/ranged flips are being both suppressed and allowed in real play
    - the earlier startup-order / dead-hook failure mode is no longer present

Other confirmations:
- no crashes:
  - `bb-log summary`: `Error lines: 0`
- general perf snapshot:
  - `18:01:05.447 ... bb-perf:auto: 113.8 µs/bot/frame total (80076 bot frames, 1022369 calls, 9111.000 ms total)`

Conclusion:
- #90 is closeable from this run.
```

## Decision Rules

1. Close `#1` only when every Tier 2 row that is not `N/A` is `PASS` in at least one documented run.
2. ~~Keep `#3` open until force-field is no longer `PARTIAL` and drone has explicit `PASS` evidence.~~ **Done** — #3 closed 2026-03-07, all testable Tier 3 at 100%.
3. `BLOCKED` rows are excluded from closure decisions until environment access exists.
4. If a run has conflicting outcomes, keep the stricter status (`PARTIAL`/`FAIL`/`UNKNOWN`) and open a focused fix task.

## Recommended Run Order (4 bots/session)

1. Tier 1 first (baseline):
   - Prioritize single-press stances first (`veteran_combat_ability`, `psyker_overcharge_stance`, `ogryn_gunlugger_stance`, `adamant_stance`), then run Hive Scum variants (`broker_focus`, `broker_punk_rage`) and `veteran_stealth_combat_ability`.
2. Tier 2 second (`#1`):
   - Prioritize currently unknown templates first (`zealot_invisibility`, `ogryn_charge`).
3. Tier 3 third (`#3`):
   - `psyker_force_field*`, `zealot_relic`, `adamant_area_buff_drone`, `broker_ability_stimm_field`.

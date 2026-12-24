# Developing BetterBots

This is the developer and contributor guide; players should read the [README](../../README.md) and the [Nexus page](https://www.nexusmods.com/warhammer40kdarktide/mods/745).

## Project status

- The [releases page](https://github.com/hummat/BetterBots/releases) has the latest version and what changed in each one. [`docs/dev/status.md`](status.md) describes the current state and [`docs/dev/roadmap.md`](roadmap.md) the milestones.
- The primary maintainer is stepping back. The mod is stable and covers its original scope; issues, PRs and forks are welcome, and reviews happen when time allows.
- Every open issue sits in a GitHub milestone: Validation for shipped code that still needs in-game evidence (some Hive Scum and Skitarii abilities among it), and Architecture backlog for larger redesigns. [`docs/dev/roadmap.md`](roadmap.md) lists the v2.0 slices (rescue, team placement, zones, cover, grenade tactics, ranged engagement, weapon specials, Sisters syringe and whip, user profiles and more) and what the 2026-12-16 runs did not show.

## Project orientation

BetterBots removes a hardcoded whitelist in the Darktide bot behavior tree that only allowed two abilities, then fills in the missing metadata so the rest of the vanilla infrastructure handles everything else. Most of the code is in that "fill in missing metadata + add heuristics that decide when to fire" loop.

A five-line mental model:

1. At mod load, [`meta_data.lua`](../../scripts/mods/BetterBots/meta_data.lua) + [`melee_meta_data.lua`](../../scripts/mods/BetterBots/melee_meta_data.lua) + [`ranged_meta_data.lua`](../../scripts/mods/BetterBots/ranged_meta_data.lua) inject `ability_meta_data` / `attack_meta_data` entries the engine expects.
2. At runtime, [`ability_queue.lua`](../../scripts/mods/BetterBots/ability_queue.lua) queues combat ability inputs from the bot update tick. The vanilla ability node never fires for these abilities: the generated bot selector inlines the whitelist, so patching the BT condition has no effect.
3. Before an input is queued, per-class heuristics in [`heuristics_*.lua`](../../scripts/mods/BetterBots/) decide whether this specific ability should trigger, given the current context (enemy count, threat, peril, allies, talents, etc.).
4. If the BT can't handle it directly (Tier 3 items, grenades, shotgun specials), a state-machine fallback drives the engine-facing inputs: [`item_fallback.lua`](../../scripts/mods/BetterBots/item_fallback.lua), [`grenade_fallback.lua`](../../scripts/mods/BetterBots/grenade_fallback.lua), [`ranged_special_action.lua`](../../scripts/mods/BetterBots/ranged_special_action.lua).
5. Cross-cutting policies (sprint, pinging, pickups, healing deferral, engagement leash, com-wheel response) hook BotBehaviorExtension through [`update_dispatcher.lua`](../../scripts/mods/BetterBots/update_dispatcher.lua).

Close-range target-type tuning is exposed through the DMF settings UI; `immediate_melee_pressure_distance` controls when bots stop preserving close-range guns and let melee targeting win again.

For a full walkthrough, start with [`docs/dev/architecture.md`](architecture.md) and then [`docs/bot/behavior-tree.md`](../bot/behavior-tree.md). Both are kept up to date alongside the code.

## Quick start (development)

```bash
git clone https://github.com/hummat/BetterBots.git
git clone --depth 1 https://github.com/Aussiemon/Darktide-Source-Code.git Darktide-Source-Code
cd BetterBots
make deps          # install the commit-msg hook
make check-ci      # non-mutating gate: format-check + lint + lsp + types + tests + patch checks + doc checks
```

Typical inner loop:

```bash
# edit code, then:
make check         # auto-formats, then runs lint + lsp + types + tests + patch checks + doc checks
make test          # tests only, faster
```

The repo does not modify your shell `PATH`. `make tool-info` prints exactly which binaries will be used ([luacheck](https://github.com/lunarmodules/luacheck), [stylua](https://github.com/JohnnyMorganz/StyLua), [lua-language-server](https://github.com/LuaLS/lua-language-server), [busted](https://lunarmodules.github.io/busted/)).

### Required tools

- Sibling [decompiled Darktide source](https://github.com/Aussiemon/Darktide-Source-Code) checkout at `../Darktide-Source-Code` for patch checks
- [LuaJIT](https://luajit.org/), the game's Lua, with `busted` installed for it (Arch: `lua51-busted`) — tests
- `luacheck` — lint
- `stylua` — format
- `lua-language-server` — static diagnostics
- `shellcheck` — shell script lint
- [uv](https://docs.astral.sh/uv/) — ruff and pyright for the Python scripts (`uv sync --group dev`)

### Required for live validation

- Darktide + [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19) + [DMF](https://www.nexusmods.com/warhammer40kdarktide/mods/8)
- [Solo Play](https://www.nexusmods.com/warhammer40kdarktide/mods/176) — required to host missions locally
- [Tertium 5](https://www.nexusmods.com/warhammer40kdarktide/mods/183) (Tertium4Or5 26.10.12 or newer): optional; adds a fourth bot and lets your own characters play as bots. Without it, BetterBots fills the three Solo Play slots with its own profiles.

### Installing from source

Clone into `Darktide/mods/BetterBots`, add `BetterBots` to `mods/mod_load_order.txt` below `dmf`, then re-patch mods from the game root: `toggle_darktide_mods.bat` on Windows, `tools/dtkit-patch --patch bundle` on Linux. The mod loader ships only `dtkit-patch.exe`, so take the Linux binary from the [dtkit-patch releases](https://github.com/ManShanko/dtkit-patch/releases). Mods are disabled after every game update; re-patching is required each time.

Verify in-game: start a Solo Play mission and look for `BetterBots loaded` in chat, plus `BetterBots: injected meta_data for ...` lines.

## Make targets

| Target | Description |
|--------|-------------|
| `make deps` | Install git hooks ([Conventional Commits](https://www.conventionalcommits.org/)) |
| `make check` | Auto-format, then run lint + lsp + types + tests + patch checks + doc checks |
| `make check-ci` | Non-mutating CI gate: format-check + lint + lsp + types + tests + patch checks + doc checks |
| `make test` | Run busted tests on LuaJIT |
| `make lint` | LuaJIT parse, luacheck, ruff and shellcheck |
| `make type` | Run pyright on the Python scripts |
| `make format` | Format with StyLua and ruff |
| `make format-check` | Dry-run format check |
| `make lsp-check` | Run lua-language-server diagnostics |
| `make doc-check` | Validate doc invariants (see `scripts/doc-check/`) |
| `make patch-check` | Verify decompiled Darktide engine anchors against the current local checkout |
| `make patch-check-refresh` | `git pull --ff-only` the decompiled checkout, then verify anchors |
| `make patch-audit` | Refresh decompiled source, then run the full non-mutating local gate |
| `make profile-authoring-reference` | Refresh generated custom-profile lookup tables from [`hadrons-blessing`](https://github.com/hummat/hadrons-blessing) and the item catalog Darktide caches locally, exported through a sibling [`darktide-devkit`](https://github.com/hummat/darktide-devkit) checkout |
| `make package` | Build Nexus-ready `BetterBots.zip` |
| `make release VERSION=X.Y.Z` | patch-check-refresh + check + package + tag + push + upload ZIP |
| `make tool-info` | Print which tool binaries and fallbacks will run |

CI runs `make check-ci` through darktide-devkit's shared `darktide-check.yml` workflow on every push to `main` and every PR, against the decompiled source revision pinned in `darktide-source.json`. Use `make patch-audit` after a Darktide patch: it refreshes the decompiled checkout, then runs the same non-mutating local gate.

## Development workflow

### Editing code

- Lua 5.1 / LuaJIT target. Tabs for indentation (width 4). 120-char line limit. `snake_case` for locals and filenames. `PascalCase` for class/module names.
- Run `make format` before committing (the hook does not auto-format). StyLua diffs are the #1 repeated review finding.
- Follow Conventional Commits: `type(scope): description`. Types: `feat`, `fix`, `docs`, `refactor`, `perf`, `test`, `chore`, `ci`. The commit-msg hook validates this locally; CI also checks on PRs.

### Tests

All new features and fixes should ship with busted coverage under `tests/`. The suite runs offline against stubbed engine globals; there is no Darktide runtime in CI.

- `tests/test_helper.lua` and per-spec `before_each` hooks set up the fake engine. Specs split from one large spec share their setup through `tests/<module>_helper.lua` (for example `grenade_fallback_helper.lua`); per-test mutable state lives in the helper's `state` table, which its `reset()` reinitializes. Before inventing new fields on existing stubs, cross-check the decompiled source — `docs/dev/mock-api-audit.md` tracks known mock/real drift.
- Prefer one red-green cycle per behavior. The codebase has a strong TDD pattern; batching multiple changes before a green run hides bugs.

### Patch-day workflow

`make patch-check` compares BetterBots with a local decompiled-source checkout (`../Darktide-Source-Code`). It checks hook targets, engine API calls on objects obtained from `ScriptUnit.(has_)extension(...)` or the extension manager, and the members allowed by audited test mocks. It doesn't trace receivers stored in table fields such as `state.action_input_extension`. It also checks queued action inputs against weapon and ability templates and raw slot inputs against `player_character_constants.lua`.

The `Engine drift` workflow uses darktide-devkit's shared engine-drift workflow to run `make patch-check` at minute 17 of each hour against the newest [Aussiemon/Darktide-Source-Code](https://github.com/Aussiemon/Darktide-Source-Code) commit. It can only check a game patch after the decompiled scripts are available, and GitHub can delay scheduled runs. You can also start it from the Actions tab. It opens or updates one `engine-drift` issue and mentions the repo owner when it finds a new broken source revision, then closes the issue once the check passes. The workflow fails on new reports so GitHub can send a failure notification without repeating it on every run. GitHub disables scheduled workflows in public repos after 60 days without activity; re-enable the workflow from the Actions tab if that happens.

When a patch lands:

1. `make patch-audit` — pulls the decompiled source, then runs format-check, lint, LSP, tests, patch-check, and doc-check.
2. If it fails, the failing anchor will tell you which hook or engine contract needs updating and where.
3. Update the hook, re-run `make patch-audit`, then validate in-game before releasing.
4. Once `make patch-check-refresh` passes on the new source, set both fields in `darktide-source.json` to that source (`git_revision` and `game_version`) so CI checks it. The steps shared with the other Darktide repos are in [darktide-devkit's game-updates doc](https://github.com/hummat/darktide-devkit/blob/main/docs/game-updates.md).

### Live validation

The mod ships with structured diagnostics for post-mission analysis:

- **`bb-log`** (repo root) — CLI over `event_log.jsonl` and console logs. Use this first, not raw `grep`. Key commands: `./bb-log summary 0`, `./bb-log warnings 0`, `./bb-log raw <pattern> 0` where `0` is "most recent log".
- **`/bb_state`, `/bb_decide`, `/bb_brain`** — in-game chat commands that dump bot decision state.
- **`/bb_perf`** — per-hook runtime recorder. Mission-end totals are the documented benchmark metric.
- **JSONL event log** — toggle in settings; authoritative for smite/assail/chain-grenade validation because bb-log's `consumes` view is profile-dependent.
- **`/bb_skill`, `/bb_skill_report`**: `/bb_skill` opens or closes the in-game skill dashboard (the `Skill dashboard keybind` setting does the same, unbound by default). `/bb_skill_report` opens the HTML skill report in your browser. Both read the per-mission history that `enable_skill_tracking` (on by default) saves to `%APPDATA%/Fatshark/Darktide/betterbots_skill_history.json` for missions you host through Solo Play, which also holds your aim, melee, defense and special clear time; `lua scripts/render_skill_report.lua` previews the report outside the game.
- **Bot performance records**: `enable_bot_performance_tracking` (off by default) adds a `bot_performance` table to each history record: every bot's build, its combat stats, and per ability the charges queued and spent, the seconds it stood ready, and per ability rule the kill and damage sums in the 10 s after each spent charge. Neither the dashboard nor the HTML report shows it; read it with `./bb-log perf` (`scripts/bot_perf_report.py`: per-template, per-class and per-rule tables, filterable by BetterBots version, game version, preset and autopilot).

[`docs/dev/debugging.md`](debugging.md) and [`docs/dev/logging.md`](logging.md) have the full reference.

### Custom bot profiles

Manual profile edits are documented in [`docs/bot/custom-profiles.md`](../bot/custom-profiles.md). The generated
lookup tables in [`docs/bot/profile-authoring-reference.md`](../bot/profile-authoring-reference.md) map in-game
weapon, talent, perk, and blessing names to the exact engine strings used in `bot_profile_templates.lua`.

Players can add their own bots without editing the mod: `user_profiles.lua` reads `betterbots_profiles.json`
from `%APPDATA%/Fatshark/Darktide/` and lists each valid profile as `Custom: <name>` in the bot slot dropdowns
(after a restart). `/bb_profiles` shows what loaded and why a profile was skipped; the format is in the header of
`user_profiles.lua` and in [`docs/dev/debugging.md`](debugging.md).

### Per-bot logging discipline

`_debug_log(key, ...)` deduplicates by key. Any log line that can fire per-bot **must** include the bot's unit in the key or multi-bot events will silently collapse to one. See grep results for existing patterns (`"foo:" .. tostring(_scratchpad_player_unit(scratchpad))`).

## Release process

Releases are cut from `main` after merging the sprint branch. `make release` automates most of it.

### Pre-release checks

1. `make check-ci` on the integration branch.
2. Run one or more Solo Play missions and confirm `bb-log summary 0` shows no new errors or warnings.
3. For features touching weapon behavior, explicitly validate both mod load orders (BetterBots-first and BetterBots-last in `mod_load_order.txt`). Some regressions only reproduce with a specific order.
4. Run `make patch-check` if any Darktide patch landed since the last release.

### Cutting the release

```bash
git checkout main
git merge --no-ff dev/vX.Y.Z -m "Merge dev/vX.Y.Z into main for vX.Y.Z release"
make release VERSION=X.Y.Z
```

Before that, write `docs/release-notes/vX.Y.Z.md` and commit it. CI publishes it as the GitHub release notes, and `scripts/release.sh` refuses a version without it. Write it for players: a few plain sentences or short bullets, one per change a player notices, with no commit lists, issue numbers, module names or run labels. Details a reader might want go into docs and are linked once.

`make release` runs `scripts/release.sh`, which in turn:

1. Requires `MOD_VERSION` to match and `docs/release-notes/vX.Y.Z.md` to exist.
2. Requires a clean working tree.
3. Runs `make patch-check-refresh`.
4. Runs `make check`.
5. Fails if `make check` produced formatter diffs (commit them and re-run).
6. Builds `BetterBots.zip` via `make package`.
7. Tags `vX.Y.Z` locally and pushes the commit + tag.
8. Waits for CI to publish the GitHub release and attach the ZIP.

### Nexus upload

`make release` stops at GitHub; the Nexus side is manual. Each release touches these fields:

1. Summary (≤350 chars, plain text): what the mod does as a whole. It sits at the top of the mod page and on the mod's tile in search results, which shows about the first 150 characters. Leave it alone unless the mod's scope changes, and keep version news out of it.
2. File description (≤255 chars, plain text): what this release brings, as a short list of changes. Nexus prints the version next to the file, so it needs no `vX.Y.Z:` prefix.
3. Changelog: Nexus's "Separate text fields" form, version `X.Y.Z` without a `v` (Nexus natural-sorts), one short change per row. Nexus shows these in the Changelogs section of the mod page.
4. Description: paste [`docs/nexus-description.bbcode`](../nexus-description.bbcode). It describes the mod as it is and carries no release notes. Update it when a release changes what the bots do, the settings or the known limits, and commit it to `main` before pasting.

### Hotfixes

Same flow from a `dev/vX.Y.Z` patch branch. Tag bumps follow semver: feature additions are minor, fixes are patch, and user-visible behavior breaks are major.

## Repository layout

```text
BetterBots.mod                    # DMF entry point
bb-log                            # Log analysis CLI (use first, not raw grep)
darktide-source.json              # Decompiled source revision CI checks against
scripts/mods/BetterBots/          # Mod source
  BetterBots.lua                  #   Orchestrator: init, module wiring, BT hooks
  bootstrap.lua                   #   Module loading, initialization, and cross-module wiring
  condition_patch.lua             #   BT condition wrappers: melee range, ranged ammo gate, wrong-slot, vent hysteresis
  ability_queue.lua               #   Fallback combat ability activation (Tier 1/2)
  charge_tracker.lua              #   consume_ability_usage_cost dispatch, team cooldown, fallback completion
  combat_ability_identity.lua     #   Semantic ability identity (shout vs stance, etc.)
  combat_stats.lua                #   Per-player combat counters and their event counting (skill + bot records)
  heuristics.lua                  #   Thin public API + dispatcher for split heuristic modules
  heuristics_context.lua          #   Shared context builder + target/breed helpers
  heuristics_veteran.lua          #   Veteran ability heuristics
  heuristics_zealot.lua           #   Zealot ability heuristics
  heuristics_psyker.lua           #   Psyker ability heuristics
  heuristics_ogryn.lua            #   Ogryn ability heuristics
  heuristics_arbites.lua          #   Arbites ability heuristics
  heuristics_hive_scum.lua        #   Hive Scum ability heuristics
  heuristics_sisters.lua          #   Sisters Novitiate ability heuristics
  sisters_abilities.lua           #   Sisters syringe/whip context, syringe seed, second-lash gate, faith sound fix (#123)
  heuristics_skitarii.lua         #   Skitarii ability heuristics
  heuristics_grenade.lua          #   Grenade/blitz tactical evaluators
  meta_data.lua                   #   ability_meta_data injection at load time
  gestalt_injector.lua            #   Default bot_gestalts injection for ADS-capable profiles
  item_fallback.lua               #   Tier 3 item wield/use/unwield state machine
  item_profiles.lua               #   Tier 3 item input profiles and profile rotation
  grenade_fallback.lua            #   Grenade throw state machine (wield/aim/throw/unwield)
  grenade_profiles.lua            #   Grenade/blitz input profiles and Assail profile selection
  grenade_aim.lua                 #   Grenade target resolution, LOS checks, and ballistic aim
  grenade_runtime.lua             #   Grenade context, state reset, locks, queueing, and events
  grenade_tactics.lua             #   Grenade/blitz tactical decision: plan, reserve, team stagger, claims, revalidate (#80)
  area_placement.lua              #   Team-aware aim for force field/drone placement + revive cover hold (#119, #86)
  update_dispatcher.lua           #   BotBehaviorExtension.update dispatcher ordering and gating
  scenario_harness.lua            #   /bb_scenario scripted validation spawns + JSONL markers
  scenario_definitions.lua        #   What each /bb_scenario name spawns, and the listing order
  autopilot.lua                   #   Scenarios during a darktide-devkit autopilot run (scripts/autopilot.sh)
  hazard_avoidance.lua            #   Fused-barrel, AoE, and dodge ledge safety
  settings.lua                    #   Presets, category/feature gates, slider readers
  bot_profile_templates.lua       #   Assembles the authored templates; item-id helpers
  bot_profile_templates_veteran.lua #   Authored Veteran loadout/talent templates
  bot_profile_templates_zealot.lua #   Authored Zealot loadout/talent templates
  bot_profile_templates_psyker.lua #   Authored Psyker loadout/talent templates
  bot_profile_templates_ogryn.lua #   Authored Ogryn loadout/talent templates
  bot_profile_templates_adamant.lua #   Authored Arbites loadout/talent templates
  bot_profile_templates_broker.lua #   Authored Hive Scum loadout/talent templates
  bot_profile_templates_cryptic.lua #   Authored Skitarii loadout/talent templates
  bot_profile_templates_dauntless.lua #   Authored Sisters Novitiate loadout/talent templates
  bot_profiles.lua                #   Bot-optimized class profiles per slot
  user_profiles.lua               #   User-authored bot profiles from betterbots_profiles.json + /bb_profiles (#84)
  player_adaptation.lua           #   Player snapshot (level, gear) + talent trimming for profile adaptation
  outfit_tiers.lua                #   Level-tiered starter/mid outfits for BetterBots profiles
  bot_compensation.lua            #   Vanilla bot survivability tier and incoming-damage controls
  bot_targeting.lua               #   Shared perception target resolver + helpers
  charge_nav_validation.lua       #   Shared navmesh launch validation for charge/dash abilities (#13)
  sprint.lua                      #   Bot sprint injection (catch-up, rescue, traversal)
  target_selection.lua            #   Player tag boost, special chase penalty, boss engagement
  target_type_hysteresis.lua     #   Perception-layer melee/ranged type stabilization
  weakspot_aim.lua                #   Per-breed ranged aim-node override (#92), head-aim chance, melee head aim
  ranged_engagement.lua           #   Combat utility floor that keeps long guns shooting at range (#115)
  melee_meta_data.lua             #   Armor-aware melee attack_meta_data injection
  melee_attack_choice.lua         #   Melee attack-choice: light bias into unarmored hordes
  melee_special_policies.lua      #   Weapon families and action kinds that get melee special preludes (#33)
  ranged_meta_data.lua            #   Per-family ranged attack_meta_data injection
  weapon_action.lua               #   Weapon-action hook owner: overheat, vent, peril, ADS, queue rewrites
  weapon_action_logging.lua       #   Weapon-action debug contexts and one-shot queue logging
  weapon_action_shoot.lua         #   BT shoot scratchpad normalization and stale/plasma diagnostics
  weapon_action_voidblast.lua     #   Voidblast charged-shot anchor and forced charged release helpers
  ranged_special_action.lua       #   Shotgun special-shell preload policy + arm/spend logging
  sustained_fire.lua              #   Held-input bridge for sustained-fire ranged weapons
  ping_system.lua                 #   Bot elite/special pinging
  companion_tag.lua               #   Arbites Cyber-Mastiff companion-command smart tag
  smart_targeting.lua             #   Precision blitz target seeding from perception
  servo_skull_order.lua           #   Skitarii targeted skull order: inject a downed ally / flamer
  servo_skull_hack.lua            #   Skitarii servo-skull hacking of decoding objectives (#114)
  poxburster.lua                  #   Poxburster targeting + close-range suppression
  human_likeness.lua              #   Tier A teammate-feel tuning
  skill_adaptation.lua            #   Player skill score + mission records; optional reaction/jitter factor
  bot_performance.lua             #   Per-bot mission records: build, stats, ability use per rule (#125)
  skill_history.lua               #   Mission skill history JSON (load, cap, save, report refresh)
  skill_report.lua                #   Self-contained HTML skill report + /bb_skill_report
  skill_report_template.lua       #   HTML/CSS/JS page the skill report embeds its JSON into
  log_report.lua                  #   /bb_log problem report (copy of darktide-devkit lua/log_report.lua)
  skill_dashboard.lua             #   In-game skill dashboard open/close, data shaping, view registration
  skill_dashboard_view.lua        #   Skill dashboard BaseView subclass
  skill_dashboard_definitions.lua #   Skill dashboard widget/scenegraph definitions
  engagement_leash.lua            #   Coherency-anchored melee engagement range
  timed_dodge.lua                 #   Timed dodges against enemy swings a bot cannot block
  perfect_block.lua               #   Blocks timed for the perfect-block window
  friendly_zones.lua              #   Bot follow-point override API + friendly zone seeking (#120)
  formation_spacing.lua           #   Wider idle follow fan around the leader (#117)
  cover_seeking.lua               #   Cover from shooters: fills vanilla's empty threat list + fallback search
  healing_deferral.lua            #   Defer health stations/med-crates to humans; optional ping-only station use
  ammo_policy.lua                 #   Bot ammo + grenade pickup policy
  com_wheel_response.lua          #   Communication-wheel aggression/resource overrides
  mule_pickup.lua                 #   Book mule pickup + grimoire opt-in guard
  material_pickup.lua             #   Plasteel/diamantine pickup between fights
  bot_teammates.lua               #   Bots count in capture zones; Mortis Trials boons for bots
  pocketable_pickup.lua           #   Pocketable carry policy + stim/crate use/deploy
  smart_tag_orders.lua            #   Explicit smart-tag pickup orders + resource permission pings
  team_cooldown.lua               #   Team-level ability cooldown staggering
  revive_ability.lua              #   Pre-revive defensive ability activation + rescue success hooks
  revive_priority.lua             #   Rescue priority: nearest bot to downed/disabled/hogtied allies (#108)
  vfx_suppression.lua             #   Bot VFX/SFX bleed suppression
  animation_guard.lua             #   Animation crash guard for bot-only item paths
  airlock_guard.lua               #   Airlock teleport crash guard
  suppression_guard.lua           #   Vanilla suppression LOS node crash guard
  event_log.lua                   #   Structured JSONL event logging
  debug.lua                       #   Debug commands (/bb_state, /bb_decide, /bb_brain)
  log_levels.lua                  #   Tiered debug log level constants
  perf.lua                        #   Per-hook runtime recorder + /bb_perf
  shared_rules.lua                #   Shared rule tables (daemonhost breeds, rescue charges, Sisters faith reserve)
  BetterBots_data.lua             #   Mod options / widget definitions
  BetterBots_localization.lua     #   Display strings
tests/                            # Unit tests (busted) — offline, stubbed engine
scripts/hooks/                    # Git hooks (Conventional Commits)
scripts/release.sh                # Release automation (see "Release process")
scripts/doc-check/                # Doc-invariant validator (make doc-check)
docs/                             # Architecture, class refs, status, roadmap, validation tracker
.github/
  workflows/                      # CI, release, label sync
  ISSUE_TEMPLATE/                 # Bug report, feature request
  CONTRIBUTING.md                 # Contributor-specific guidelines (docs/dev/development.md covers setup)
  PULL_REQUEST_TEMPLATE.md
  labels.yml                      # Issue labels (auto-synced)
  dependabot.yml                  # GH Actions auto-updates
```

## Key documents

**Start here:**
- [Architecture](architecture.md) — module boundaries, data flow, hook ordering
- [Status Snapshot](status.md) — what's shipped, what's pending, per-issue state
- [Roadmap](roadmap.md) — sprint history + post-1.0 backlog
- [Known Issues and Risks](known-issues.md)

**While working:**
- [Debugging and Testing](debugging.md)
- [Logging and Diagnostics](logging.md)
- [Manual Test Plan](test-plan.md)
- [Validation Tracker](validation-tracker.md) — per-issue live-log evidence
- [Mock API Audit](mock-api-audit.md) — known drift between test stubs and decompiled source

**Bot system internals (reverse-engineered from decompiled source):**
- [Behavior Tree](../bot/behavior-tree.md) — full node hierarchy and conditions
- [Combat Actions](../bot/combat-actions.md) — melee, shoot, ability activation
- [Perception and Targeting](../bot/perception-targeting.md) — scoring, gestalt weights
- [Navigation](../bot/navigation.md) — pathfinding, follow, teleport, formation
- [Input System](../bot/input-system.md) — input routing, ActionInputParser
- [Profiles and Spawning](../bot/profiles-spawning.md) — loadouts, weapon templates
- [Vanilla Capabilities](../bot/vanilla-capabilities.md) — what stock bots can and can't do

**Class references** (internal template names, input actions, cooldowns, talent interactions, per-class tactics):
- [Veteran](../classes/veteran.md) · [Tactics](../classes/veteran-tactics.md)
- [Zealot](../classes/zealot.md) · [Tactics](../classes/zealot-tactics.md)
- [Psyker](../classes/psyker.md) · [Tactics](../classes/psyker-tactics.md)
- [Ogryn](../classes/ogryn.md) · [Tactics](../classes/ogryn-tactics.md)
- [Arbites](../classes/arbites.md) (DLC) · [Tactics](../classes/arbites-tactics.md)
- [Hive Scum](../classes/hive-scum.md) (DLC) · [Tactics](../classes/hive-scum-tactics.md)
- [Skitarii](../classes/skitarii.md) (DLC) · [Tactics](../classes/skitarii-tactics.md)
- [Sisters Novitiate](../classes/sisters.md) (DLC) · [Tactics](../classes/sisters-tactics.md)

## Gotchas

- **Mods are disabled every patch.** Re-run the toggle/patch script after every Darktide update.
- **Use Tertium 5 (Tertium4Or5 26.10.12 or newer).** Older Tertium4Or5 builds and the Tertium 6/7 files (Nexus mod 725, last updated June 2026) predate Darktide 1.13: they hook the removed `ProfileUtils.generate_random_name` and index personalities without nil guards. Tertium is optional; without it, BetterBots fills the three Solo Play slots with its own profiles.
- **Decompiled source drift.** The decompiled-source checkout is the source of truth for engine anchors. `make patch-check-refresh` validates it; if you invent fields on existing stubs in tests, cross-check against the real source first (`docs/dev/mock-api-audit.md` tracks known drift).
- **DMF hot-reload.** Anything installed via `mod:hook`/`mod:hook_require` must be idempotent. Use sentinel guards attached to the engine class, not module-local, so state survives hot-reload.
- **`fassert` throws, `ScriptUnit.extension` does not.** In 1.14.3 `fassert(...)` raises on a false condition (`error.lua:37-52`), while `ScriptUnit.extension(unit, system)` returns nil on a miss (`script_unit.lua:49-54`). Nil-check its result like `ScriptUnit.has_extension`.
- **Per-bot log keys.** `_debug_log(key, ...)` deduplicates by key. Any per-bot event must include the bot unit in the key or multi-bot events silently collapse.
- **`grenade_fallback` parallels the BT.** BT condition wrappers do not cover the grenade/blitz fallback path. Guards must be duplicated when adding new gates.
- **Mock/real drift in tests.** `tests/test_helper.lua` stubs the engine. Before inventing new fields on a stub, verify the field exists in the decompiled source — invented fields can hide dead features.

## Contributing

See [CONTRIBUTING.md](../../.github/CONTRIBUTING.md) for contributor-side process notes (PR flow, issue-first convention, review expectations). This guide covers setup.

**Good entry points for new contributors:**

- v2.0 validation: run a scenario from `docs/dev/debugging.md` and attach the log lines it expects (or their absence).
- DLC class gaps: a Solo Play log where a Skitarius bot's servo-skull injects a downed ally, or where a bot throws Arc Grenades or raises the Force Field.
- Sisters Novitiate (#123): a Solo Play log with a Sister bot using the syringe or whip (templates `dauntless_syringe`, `dauntless_whip`, or a player-made Sister through Tertium 5).
- Performance — re-check the v1.0 target (median ≤125 µs/bot/frame, no single run > 140) if new runtime logs exceed the bar again.

**Review cadence:** best-effort. Forks are fine. If activity resumes, it will show up in `docs/dev/status.md`.

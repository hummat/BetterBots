# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

A Darktide Mod Framework (DMF) mod that makes bots use their combat abilities in Solo Play. The game has a complete bot ability activation system (behavior tree node + condition guard + action input queue), but Fatshark hardcoded a whitelist that only allows two abilities, and the generated bot root selector (`bt_bot_selector_node.lua`) inlines that check, so it cannot be patched. This mod therefore decides and queues ability inputs itself (`ability_queue.lua` → `bot_queue_action_input`), using the templates' metadata plus mod-owned metadata for templates that lack or misdeclare it.

**Scope — critical:** BetterBots is client-side and only affects bots in locally-hosted sessions. SoloPlay missions are identified by `get_mod("SoloPlay").is_soloplay()` or `Managers.multiplayer_session:host_type() == "singleplay"`/`"singleplay_backend_session"`; `game_mode_settings.host_singleplay = true` is only a fallback and is false in some real SoloPlay mission logs. Darktide uses Fatshark dedicated servers for all public and matched play, so this mod has zero effect on bots there. In practice, the Solo Play mod is the only context where BetterBots runs. When answering "does the mod work in [Havoc / public / matched / Penances / X]" questions, the answer is **no** unless X is locally hosted — verify against the local singleplayer host type before investigating engine capabilities. Do not pattern-match from Vermintide 2's P2P/listen-server model; Darktide's architecture is different.

## Deployment

The mod lives in `$GIT_ROOT/BetterBots/` and is symlinked into the Darktide mods directory:
```
mods/BetterBots -> $GIT_ROOT/BetterBots
```
Darktide install: `~/.local/share/Steam/steamapps/common/Warhammer 40,000 DARKTIDE/` (Proton prefix and console logs under `~/.local/share/Steam/steamapps/compatdata/1361210/`).

Mods are disabled after every game update. Re-patch from the game root with `toggle_darktide_mods.bat` (Windows) or `tools/dtkit-patch --patch bundle` (Linux). The mod loader ships only `dtkit-patch.exe`; the Linux binary comes from the [dtkit-patch releases](https://github.com/ManShanko/dtkit-patch/releases).

**Fatshark launcher shows only a taskbar icon under Proton.** Its window never draws (Proton Experimental, KDE Wayland, NVIDIA). Skip it with the Steam launch option `bash -c 'cd "$HOME/.local/share/Steam/steamapps/common/Warhammer 40,000 DARKTIDE/binaries" && exec "${@/launcher\/Launcher.exe/binaries\/Darktide.exe}" -eac-untrusted --bundle-dir ../bundle --ini settings' -- %command%` (wrappers such as `gamemoderun` go before `%command%`). A SIGSEGV in the `renderer` thread after `[Log end]` on quit is Proton tearing the process down; the log is complete, so ignore it.

**Mission load freezes on "READING DATA FROM DISK" with memory climbing.** The GPU device was lost (`NVRM: Xid ... 31 ... MMU Fault` in `journalctl -k`) with DLSS Frame Generation on under Proton (RTX 4070, nvidia-open 620). Turn frame generation off in the game's graphics settings; MangoHud is fine.

## Testing

**Automated** (outside the game):
- `make test` — unit tests via busted on LuaJIT, the game's Lua (see `tests/*_spec.lua` for the full list; inventory enforced by `make doc-check`)
- `make patch-check` — verify BetterBots' engine anchor contracts, plus (`scripts/engine_api_check.lua`) every engine function it hooks or wraps (`mod:hook*`, `_wrap`; alias receivers via `HOOK_ALIASES`), methods and fields on variables bound through `ScriptUnit.(has_)extension(...)` or the extension manager (table-field receivers are not checked; enemy bindings must use members minion classes have), every audited mock-builder member, every literal action/raw input it queues (inputs listed in one profile must share a template), and every call from engine scripts that see the VFX fix's `is_local_unit = false` for bots (`NON_LOCAL_BOT_CONTEXTS`) that reaches a `RemotePlayer`-only method through unhooked functions, plus (`scripts/profile_template_check.lua`) every bot profile template's talents against its archetype's tree layout (node exists, reachable from the start node, one per exclusive group, within the talent points), its resulting combat ability and blitz against BetterBots' heuristics tables, its loadout weapons against the weapon template registry, and every talent name a module keys behavior on (`_has_talent`, `talents.x ~= nil`) against the tree layouts and base talents, against the current `../Darktide-Source-Code` checkout
- `make patch-check-refresh` — `git pull --ff-only` the decompiled source, then rerun the engine anchor checks
- `make patch-audit` — refresh the decompiled source, then run the full non-mutating local gate
- `Engine drift` GitHub workflow — hourly `make patch-check` against the newest decompiled source via darktide-devkit's shared engine-drift workflow; failures open or update one `engine-drift` issue. Check that issue first after a Darktide patch.
- `make profile-item-check` — every item id in the bot profile templates and `outfit_tiers.lua` (weapons, blessings, perks, curios, cosmetics) against the item catalog Darktide caches locally; CI has no catalog. Needs the game started once since the last patch and `../darktide-devkit`. Run it after a Darktide patch and before a release.
- `make check` — local quality gate: auto-format, then lint + lsp + type + test + patch-check + doc-check
- `make check-ci` — CI quality gate: format-check + lint + lsp + type + test + patch-check + doc-check

**In-game** (manual verification):
1. Launch with SoloPlay + Tertium4Or5 (Tertium 5, 26.10.12 or newer) active
2. Check for `BetterBots loaded` in game chat
3. After mission: `bb-log summary` to verify activations and hold rules
4. See `docs/dev/validation-tracker.md` for structured run entries and the heuristic validation matrix
5. For AirGPU testing, use `docs/dev/remote-validation.md`

Hot-reload with `Ctrl+Shift+R` when dev mode is enabled in DMF settings.

**Pre-release cold-boot test (mandatory before `make release` → Nexus push).** Static checks pass for code that still crashes on real bootstrap (v0.11.0 shipped clean tests but CTD'd on cold launch). Hot-reload skips the Lua state reset that exposes `hook_require` sentinel bugs. Before pushing a release:
1. Fully quit Darktide, relaunch, load into a mission — no hot-reload, state must reset.
2. Run `bb-log summary` AND `bb-log warnings` — expect zero rehook / install-failure lines.
3. Grep the raw console log: `grep -cE "rehook active|\[ERROR\]|lua error|CRASH" <newest-console-log>` — expect 0.
4. If the release changes hook registration (`hook_require` or `mod:hook*` sites, `BetterBots.lua`, `bootstrap.lua`) or mutates shared engine tables (`attack_meta_data`, `ability_meta_data`, breed or weapon templates), repeat the launch with BetterBots loaded **first** and **last** in the mod order. Some crashes only reproduce under one ordering (v0.11.0 regression was BetterBots-first-only). Otherwise one launch in the installed order is enough.

On the Linux tower, `scripts/autopilot.sh` (a wrapper around darktide-devkit's `tools/autopilot.sh`, checked out next to BetterBots) runs steps 1 and 3 unattended, and `--load-order first` / `--load-order last` cover step 4 (see `docs/dev/debugging.md`, "Unattended runs").

**Mock fidelity rule:** Test mocks must only expose methods and fields verified to exist on the real engine class — via decompiled source (`../Darktide-Source-Code/`) or in-game dump. This applies to all mocked surfaces: `ScriptUnit.has_extension`/`ScriptUnit.extension` doubles, manager-system doubles (`Managers.state.extension:system(...)`), and direct engine object fields (`Side`, `BotGroup`, `GroupSystem`, etc.). Darktide has extension subtype splits where the same `system_name` returns different classes for players vs minions (e.g. `unit_data_system` → `PlayerUnitDataExtension` with `read_component` for players, `MinionUnitDataExtension` with only `breed()` for enemies), and server-only initialization where fields exist on the server instance but are nil on dedicated-server clients (e.g. `GroupSystem._bot_groups`, `Side.ai_target_units` population). Mocks that expose nonexistent fields or assume server-side state create false test confidence — tests pass, production crashes or silently misbehaves. When code can receive both player and minion units, test both paths. When code can run on both server and client, verify field availability for both. See #95. Current audited surface + source-line evidence: `docs/dev/mock-api-audit.md`.

**Bug-catch audit (mandatory for every bug fix).** Every time a bug surfaces — Codex/Claude review finding, runtime crash, Nexus report, in-game regression, DMF warning — the fix is not complete until you have asked *"should the harness have caught this?"* and acted on the answer.

Required steps before closing the task:

1. **Reproduce the miss.** Temporarily restore the buggy code on a scratch branch or via `git stash`, run the relevant subset of `make check` (or the spec in question), and confirm it still passes. Silence proves the gap is real.
2. **Classify the gap.** Is it (a) a test that never existed, (b) a test that exists but has a blind spot (regex only matches literals, fake bypasses real runtime guard, mock exposes methods the real class lacks, patch-check missing an anchor), or (c) a test that runs but asserts nothing meaningful? All three count.
3. **Close it for the class, not the instance.** A stronger regex that handles the specific variable name is not the fix; a resolver that handles any indirection is. Ask whether the next bug of the same shape would be caught.
4. **Drive the change with TDD.** New/strengthened test goes red against the original bug, green with the fix. This is non-negotiable — a harness improvement that was not seen to fail has the same credibility as untested production code.
5. **Ship harness + code together.** Same commit, same PR. Never merge the fix and defer the harness. The next commit will always be "more urgent."

Historical worked examples (keep for pattern-matching):

- *Duplicate `hook_require` path (#92 Sprint 1, 2026-04-18):* the bootstrap `rejects duplicate hook_require targets` check missed a case where one of the two registrations used a module-local constant instead of a string literal — regex only matched `hook_require("…"`. Strengthened by resolving `local IDENT = "…"` declarations per-file and mapping `hook_require(IDENT, …)` calls through that table. `tests/startup_regressions_source_guards_spec.lua` (`rejects duplicate or unresolvable hook_require targets`).
- *Duplicate `hook_require` path behind a loop (2026-12-05):* BetterBots failed to load on a cold boot with `BetterBots duplicate hook_require for scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective`, because skill tracking and bot compensation both registered that path. The static duplicate check passed: bot compensation registered it through `GAME_MODE_BUFF_HOOK_PATHS[i]` in a loop, and the scan skipped any path it could not resolve. Fixed with one game-mode dispatcher in `BetterBots.lua`. The scan now resolves `local IDENT = { ... }` path lists and fails on any `hook_require` path it still cannot resolve (one documented allowlist), and a second test boots `BetterBots.lua` with the real module files through the real runtime guard, so the guard sees every path as a runtime value. `tests/startup_regressions_source_guards_spec.lua` (`rejects duplicate or unresolvable hook_require targets` and `boots BetterBots.lua with the real module files`).
- *Mock fidelity (#95):* see the rule above. The fix was an audit doc (`docs/dev/mock-api-audit.md`) + per-spec discipline, not just a per-crash mock patch.

If the bug cannot be caught by a static check or spec — for example, an engine-side rename that a unit test could never see — escalate it to `scripts/patch-check.sh` as an anchor instead. That is still "strengthening the harness," just at the contract layer.

## Debugging

Every new feature must include enough `_debug_log` calls to verify correctness from a single in-game session. Not exhaustive or verbose — just sufficient to confirm each code path fires when expected. This logging is **permanent** — it exists to catch regressions and validate working state across releases, not just during initial development. Before marking a feature complete, audit: can you grep `bb-log` output and tell with certainty that it works?

**Writing `_debug_log` calls — mandatory rules:**
- **Gate expensive reads**: never call `read_component()`, `has_extension()`, or build context strings unless `_debug_enabled()` is true. These run on the hot path every frame.
- **One-shot dedup for repeated events**: use a weak-keyed set (`setmetatable({}, { __mode = "k" })`) keyed on scratchpad/unit, or a string-keyed set for `combo_key` patterns. Log each unique occurrence once per load, not per frame.
- **Throttle key convention**: first arg to `_debug_log` is `"feature_tag:" .. discriminator` (e.g. `"may_fire_swap:" .. input_name`). This enables grep-based filtering. **Per-bot code paths must include `.. ":" .. _unit_label(unit)` in the key** — otherwise `_debug_log`'s time-based throttle silently drops all but the first bot's message when multiple bots fire the same key in the same frame. Never `tostring(unit)`: engine units stringify to the model's resource ID, which all human player characters share, so it neither separates bots nor identifies them in messages. `_unit_label` (`Debug.unit_label`, passed through `init` deps) returns `bot<slot>`, `player<slot>`, or `unit#<n>`; `tests/startup_regressions_reload_spec.lua` rejects `tostring(<unit>)` in module sources.
- **Log the confirmation signal**: the event that proves the feature fired correctly (e.g. "input was swapped", "grenade state transitioned", "target was penalized"), not intermediate state.
- **Don't log no-ops**: idle paths, false conditions, and expected skips produce no output. Only log when something interesting happened.

See `docs/dev/logging.md` for the full logging architecture, output channels, log line catalog, and analysis tools. See `docs/dev/debugging.md` for debug tool reference. Key tools:
- **`bb-log`** (project root) — primary log analysis tool. Use `bb-log summary` for overview (includes DMF warning counter), `bb-log activations` for raw events, `bb-log rules` for counts, `bb-log warnings` for the full BetterBots warning breakdown (rehook attempts, hook install failures), `bb-log events summary` for JSONL event analysis. **Always use this instead of raw rg/grep on log files.**
- `mod:echo(msg)` — print to chat + log (current approach)
- `mod:dump(table, name, depth)` — recursively dump tables to log
- `mod:dtf(table, name, depth)` — export table as JSON to `./dump/`
- `mod:pcall(func)` — safe call with stack trace via `Script.callstack()`
- `mod:command(name, desc, func)` — register `/name` chat commands for runtime debugging
- In-game: `/bb_state`, `/bb_decide`, `/bb_brain` for live bot diagnostics
- Hot-reload: `Ctrl+Shift+R` (requires DMF Developer Mode)
- Console logs: `tail -f` on `console_logs/console-*.log` — **read `docs/dev/debugging.md` for log patterns and grep recipes before searching logs** (the log format is non-obvious and easy to miss with wrong patterns)
- **Modding Tools** (Nexus #312): table inspector + variable watcher (recommended for development)

## Settings surface

Every BetterBots addition must be adjustable or toggleable via the mod settings UI, with one exception: vanilla bug fixes (guards against engine crashes, nil-safety patches, etc.) that restore correct behavior may be unconditionally active.

**What "adjustable" means per feature type:**
- **New behavior** (ability activation, targeting changes, pickup policies): a boolean toggle under the appropriate settings category, defaulting to `true` (on)
- **Tuning parameters** (distances, thresholds, timers): a numeric slider or dropdown with sensible defaults and min/max bounds
- **Risky or opinionated behavior** (grimoire pickup, aggressive presets): default to `false` (off) — opt-in, not opt-out

**Implementation checklist for new settings:**
1. Add default to `M.DEFAULTS` in `settings.lua`
2. Add `FEATURE_GATES` entry (for boolean toggles) or accessor function (for numeric values)
3. Add widget definition in `BetterBots_data.lua`
4. Add localized label + description in `BetterBots_localization.lua`
5. Wire `is_enabled` / getter through the module's `init()` deps
6. Gate the module's hooks/behavior behind the setting at runtime

**Why:** Solo Play users have wildly different preferences and hardware. A feature that helps one player may annoy another. Settings cost almost nothing to add but are impossible to retrofit without breaking saved configs. The mod's value proposition is "bots that actually use abilities" — not "bots that behave exactly how the developer thinks they should."

## Built-in templates

Every template in `bot_profile_templates.lua` copies a published Games Lantern build that [hadrons-blessing](https://github.com/hummat/hadrons-blessing) has scraped into `../hadrons-blessing/data/builds/` (source link in each file's `provenance.source_url`). Never author a build from scratch; if no published build fits, say so and ask first.

To add or replace a template:
1. Pick a build whose combat ability and blitz BetterBots drives (`make patch-check` fails otherwise). Among those, prefer one without negative `BOT:` flags in its hadrons-blessing score (`npm run score -- <file>`, frozen results in `tests/fixtures/ground-truth/scores/`), then the higher score.
2. Copy weapons, blessings, perks and curios as published.
3. Swap only talents bots cannot trigger (dodge, backstab, block timing, melee weakspot hits). Each replacement must keep the tree connected; `make patch-check` checks reachability and the point budget.
4. In the comment above `talents`, cite the build's title, author, date and patch, and URL, and list every swap with its reason.

## Local static checks

Use project-local tooling configs before handing off changes:

- `make tool-info` → show the exact tool binaries and fallback paths that `make` will use
- `make deps` → install git hooks (conventional commits + StyLua pre-commit)
- `make lint` → the mod parses as LuaJIT, then `luacheck` with `.luacheckrc`, ruff and shellcheck
- `make format-check` / `make format` → `stylua` with `.stylua.toml` and `ruff format`
- `make lsp-check` → `lua-language-server --check` with `.luarc.json`
- `make type` → pyright on `scripts/*.py`
- `make patch-check` / `make patch-check-refresh` → verify BetterBots' engine contract anchors against `../Darktide-Source-Code`
- `make profile-item-check` → check bot profile item ids against the locally cached item catalog
- `make patch-audit` → refresh decompiled source, then run `make check-ci`
- `make doc-check` → verify doc claims against code (heuristic function counts, closed issue state)
- `make check` → auto-formats, then runs lint + lsp + type + test + patch-check + doc-check
- `make check-ci` → non-mutating CI gate
- `make package` → build Nexus-ready `BetterBots.zip`
- `make release VERSION=X.Y.Z` → patch-check-refresh + check + package + tag + push + upload ZIP (CI also attaches ZIP)
  - Commit `docs/release-notes/vX.Y.Z.md` first (see "Outward-facing writing"): CI publishes it as the GitHub release body, and `scripts/release.sh` refuses a version without it.
  - **`CI did not create release vX.Y.Z within timeout` after the tag push is usually a false failure.** `scripts/release.sh` waits 60 s, and the `Create GitHub Release` workflow reruns the checks first (1m16s for v1.2.4). Run `gh run watch <id>`, then confirm `BetterBots.zip` with `gh release view vX.Y.Z`; do not re-run `make release`, the tag already exists.
  - **Post-release (Nexus; see "Nexus upload" in `docs/dev/development.md` for what each field is):**
    1. Update `docs/nexus-description.bbcode` where the release changes what the bots do, the settings or the "Known limits" list. It carries no per-version notes; the Nexus changelog does. Commit + push.
    2. Summary (≤350 chars, plain text) describes the whole mod; it shows at the top of the page and on search tiles (about 150 characters visible). Change it only when the mod's scope changes, never for version news.
    3. File description (≤255 chars, plain text) for the upload: what this release brings, with no `vX.Y.Z:` prefix (Nexus shows the version next to the file).
    4. Changelog rows (version `X.Y.Z`, one short change per row) via the Nexus "Add new changelog" form.
    5. Close every issue the release finished (see **GitHub issues** below) and close its version milestone (`gh api -X PATCH repos/hummat/BetterBots/milestones/<N> -f state=closed`).

Notes:

- `make test` runs busted on LuaJIT: Arch's `lua51-busted` package when installed, else `busted` on PATH.
- ruff and pyright come from `uv sync --group dev` (`pyproject.toml`).
- CI runs darktide-devkit's shared `darktide-check.yml` workflow, which installs the same toolchain for BetterBots, FullSolo and darktide-devkit and runs `make check-ci`.

## Commit conventions

Use [Conventional Commits](https://www.conventionalcommits.org/): `type(scope): description`

Types: `feat`, `fix`, `docs`, `refactor`, `perf`, `test`, `chore`, `ci`, `revert`, `style`, `build`

Enforced by local `commit-msg` hook (install via `make deps`) and CI commit-lint on PRs.

## Outward-facing writing

**Writing for readers.** Decide what each text must convey before writing it, and keep only that.
- The README says what BetterBots does for a player and why it is worth having, then the requirements and install, and holds nothing else. Developer and contributor content lives in `docs/dev/development.md`, linked once from the README.
- Release notes (`docs/release-notes/vX.Y.Z.md`), the Nexus file description and changelog rows, and comments on BetterBots' own issues state the change or finding in a few plain sentences or short bullets, one per change a player notices. No commit lists, internal or function names, issue numbers, test counts or run labels. The file description says what this release brings; install steps belong to the README.
- Details a reader may want (rules, limits, run records, source citations) go into docs under `docs/`, linked once; no reader should need them. An issue comment names the run that covers the finding and links the doc.
- Replies to other people are drafted for Matthias, who posts them.

Before drafting any text aimed at users or external communities, invoke **both** of these skills:

1. **`human-writing`** skill — strips AI-generated patterns (over-enthusiastic openings, buzzword soup, vague claims, unnecessary hedging, robotic feature lists). Mandates specifics, honest limitations, active voice.
2. **`style`** skill with **`blog:`** register — applies Matthias's voice (first person singular, "turns out" signature, short payoff sentences alternating with longer ones, fragments OK, honest opinions, no banned vocab like "delve"/"showcase"/"underscore"/"utilize").

Order: detect the surface is outward-facing → invoke `human-writing` → invoke `style` with `blog:` prefix → draft → self-check against both skills' red flags before presenting.

**Surfaces this applies to:**
- Nexus description (`docs/nexus-description.bbcode`)
- Nexus changelog text (when preparing a release entry)
- README (the whole file is for players)
- GitHub release notes (`docs/release-notes/vX.Y.Z.md`)
- Comments on BetterBots' own GitHub issues
- Reddit / Fatshark forum / Discord / Steam Community Hub posts
- Promotion drafts in memory (`promotion_drafts.md`)
- Any DM/PM to a mod author, creator, or community member
- Any text copied out of this repo into an external channel

**Exempt:**
- CLAUDE.md, AGENTS.md, internal docs under `docs/dev/`
- Source code + code comments
- Commit messages (use the `/commit` skill instead)
- Test specs
- Conversational replies inside a session

**Register calibration.** Outward-facing is not one register. The two skills strip AI patterns and apply Matthias-blog voice, but that voice is not always the right tone. Pick the register before drafting:

- **Blog / showcase register** — Nexus description, Reddit/forum post, Steam Guide, README, release notes, changelog, Modders Discord `#creation-showcase` (compressed to link + 1 player-facing sentence; no dev-speak). Explanatory, opinionated, first-person, problem → fix → honest limits. Default when writing *about* the mod for a broad audience. Even the Modders Discord channel reaches mod-using gamers, not just mod authors — frame around what the mod does for players, not internals.
- **Peer / insider register** — mod-author DMs once contact is established, technical PR comments, GitHub issue threads with other mod authors. Skip the problem setup — they know vanilla bots are broken. Lead with what you built mechanically. Concise.
- **Favor-ask / cold-PM register** — first DM to a stranger (other mod authors, creators, Fatshark staff). Warm, deferential, low-pressure. Name the recipient. Lead with the ask, not the feature list. Keep the feature paragraph short. Close with genuine thanks.

All three still invoke `human-writing` + `style:blog` for pattern-stripping, but the **framing and cadence** differ. A cold-email pitch written in blog-showcase register reads transactional and templated. See `memory/promotion_plan.md` "Positioning principles" and `memory/promotion_drafts.md` for worked examples.

## Branching workflow

### Single feature
1. `git checkout -b feat/<issue-number>-<short-name>` from `main`
2. Implement, commit, `make check`
3. Test in-game (new mission, not hot-reload)
4. Merge to `main`

### Batch testing (2–4 features)
In-game testing requires launching Darktide + Solo Play + running a mission (~5 min setup). When multiple features are ready, batch them into a single test session:

1. Implement each feature in its own `feat/*` branch off `main`
2. Create `dev/<batch-name>` from `main`
3. Merge each `feat/*` into `dev/<batch-name>`
4. Write a test checklist before testing (what to verify per feature)
5. Test `dev/<batch-name>` in one in-game session
6. If all pass: merge `dev/<batch-name>` to `main` — ships the exact tested tree
7. If one fails: revert the broken feature from `dev/*`, retest, then ship

Rules:
- Keep batches small (2–4 features). Larger batches lose causal traceability.
- Write the test checklist before coding, not after.
- Ship what you tested — never merge individual `feat/*` branches after testing the integration branch.
- `dev/*` branches are disposable — delete after merge to `main`.

### Branch naming
- `feat/<N>-<name>` — new features (N = GitHub issue number)
- `fix/<N>-<name>` — bug fixes
- `dev/<batch-name>` — disposable integration branch for batch testing
- `docs/<name>` — documentation only

## Architecture

### How vanilla bot abilities work (the call chain)

```
BotBehaviorExtension.update()
  → AiBrain → generated root selector (bt_bot_selector_node.lua) evaluates priority children
    → inlined can_activate_ability whitelist (only veteran_combat_ability; zealot_relic is not a template name)
      → BtBotActivateAbilityAction.enter/run()
        → action_input_extension:bot_queue_action_input(component, action_input, raw_input)
          → ActionInputParser drains queue next frame → ability fires
```

The BT already has nodes for `activate_combat_ability` and `activate_grenade_ability`, but the root selector is generated code that inlines its conditions, so replacing `bt_bot_conditions.can_activate_ability` has no effect. Vanilla Veteran metadata ships `action_input = "stance_pressed"`, which is not a start input of the Veteran ability actions, so even the whitelisted Veteran branch never fires. The ability system (`PlayerUnitAbilityExtension`) has zero `is_human_controlled` gates — once input is queued, abilities process identically for bots and humans.

### What this mod does

1. **Tier 1 (existing metadata):** Templates that already ship a usable `ability_meta_data`. `ability_queue.lua` queues their declared input. Veteran templates are the exception: their vanilla input is invalid, so `meta_data.lua` keeps a mod-owned override that `MetaData.resolve()` returns instead (the engine template stays untouched).
2. **Tier 2 (meta_data injection):** Templates that exist but lack `ability_meta_data`. We inject it at load time (same pattern Tertium4Or5 uses for `attack_meta_data`).
3. **Activation path:** `ability_queue.lua` runs every bot frame and gates each attempt on interaction, suppression, category settings, input validity, 25 per-template heuristics split across `heuristics_context.lua`, career-specific `heuristics_*.lua` modules, and `heuristics_grenade.lua` (with `heuristics.lua` as the thin public dispatcher), and team cooldown. Each ability has specific activate/block conditions based on health, toughness, peril, enemy composition, distance, and ally state. Unknown templates fall back to `enemies_in_proximity() > 0`. `condition_patch.lua` only wraps the BT conditions the engine still looks up by name (`bot_in_melee_range`, `has_target_and_ammo_greater_than`, `wrong_slot_for_target_type`, `should_vent_overheat`).

**DLC classes in bot templates:** bot profile templates may use DLC classes (`adamant`, `broker`, `cryptic`, `dauntless`) the player does not own. The game checks DLC ownership only for the player's own operative: class selection (`scripts/utilities/dlc_utils.lua:50-75`) and the license check on joining (`scripts/multiplayer/connection/local_states/local_dlc_verification_state.lua:20-34`). No Fatshark rule found covers local bots. Do not add an ownership check to the mod. Rationale and sources: [darktide-devkit docs/dlc-classes.md](https://github.com/hummat/darktide-devkit/blob/main/docs/dlc-classes.md).

### Ability tiers

| Tier | Status | Examples | What's needed |
|------|--------|----------|---------------|
| 1 | Validated | Veteran Stance/Stealth, Psyker Stance, Ogryn Gunlugger, Arbites Stance | Queued by `ability_queue.lua` (Veteran via mod-owned metadata) |
| 1 | Validated | Hive Scum Desperado/Rampage!, Skitarii Voltaic Emitter/Precision Stance | Queued by `ability_queue.lua`; validated 2026-12-03 on `dev/dlc-classes` (Precision Stance on a temporary template; no shipped template carries it) |
| 2 | Validated | Zealot Dash/Invisibility, Ogryn Charge/Taunt, Psyker Shout, Arbites Charge | Meta_data injection + `ability_queue.lua` |
| 3 | Validated | Zealot Relic, Psyker Force Field, Arbites Drone | Item-based fallback (wield/use/unwield sequence). Drone crash guard for #50 validated in a 2026-03-13 Arbites stress run. |
| 3 | Validated | Hive Scum Stimm Supply, Skitarii Chordclaw Strike | Item-based fallback; validated 2026-12-03 on `dev/dlc-classes` |
| 3 | Validated | Standard grenades, Psyker Smite/Assail/Chain Lightning, knives, whistle, mines | Grenade/blitz fallback + per-grenade heuristics |
| 3 | Validated | Hive Scum Blinder/Chem Grenade/Boom Bringer/Cartel Special, Skitarii flamer and base servo-skull orders | Grenade fallback, `pocketable_pickup.lua`, `servo_skull_order.lua`; validated 2026-12-03. Inject-ally order, Arc Grenade and Force Field not yet seen in game |
| 3 | Validated | Sisters Shield of Aversion (prayer), Icon of Purity (banner), Auto-Broadcaster (buff drone), holy grenade (#123) | Item fallback in the combat slot, grenade fallback in the blitz slot; banner, prayer and drone rules in `heuristics_sisters.lua`, the holy grenade rule (blitz slot only) in `heuristics_grenade.lua`; bots place the banner and drone through the remote-player path of `ActionPlacePredictedUnit._place_unit`. Templates `dauntless_banner` (banner + holy grenade), `dauntless_prayer` (prayer) and `dauntless_drone` (drone + holy grenade). Validated 2026-12-11 (drone on a temporary template; prayer on the testing preset, then on balanced in run G of 2026-12-16) |
| 3 | Validated | Sisters Syringe, Whip (#123, v2.0) | Item profiles `syringe_use` / `whip_lash` in the combat slot, `grenade_profiles.lua` entries in the blitz slot, rules in `heuristics_sisters.lua`, context, syringe ally seed and second-lash gate in `sisters_abilities.lua`; every Sister rule honors the faith slot reserve (`shared_rules.faith_slot_reserve`). Templates `dauntless_syringe`, `dauntless_whip`. Validated 2026-12-16 (syringe in runs A and F, whip with its second lash in run B); the faith reserve never engaged |

### Decompiled source repo (Aussiemon/Darktide-Source-Code)

Local clone: `../Darktide-Source-Code/`

**Before starting any new feature work, or answering any Darktide patch/"latest"/"did Fatshark change X" question, pull the latest decompiled source first. Do this before any web search or browsing.** The local decompiled repo is the first source of truth for mechanics and patch impact in this project; online sources are fallback only when the local clone is missing or confirmed not yet updated.

Required command:
```bash
cd ../Darktide-Source-Code && git pull && cd -
```
If the clone doesn't exist, create it:
```bash
gh repo clone Aussiemon/Darktide-Source-Code ../Darktide-Source-Code
```

**Hard rule for patch analysis:** if the user mentions a version number (for example `1.11.4`), "Warband", "new path", patch notes, or asks whether a game change has implications for BetterBots, first:
1. Check that `../Darktide-Source-Code/` exists
2. Run `git pull`
3. Inspect the local repo's latest commit/version
4. Run `make patch-check` (or `make patch-check-refresh` if you want the pull + contract gate in one step)
5. Only then decide whether external browsing is still necessary

CI checks against the revision pinned in `darktide-source.json`; the hourly `Engine drift` workflow checks the newest one. Once `make patch-check-refresh` passes on a new source, set both fields of `darktide-source.json` (`git_revision`, `game_version`) to it. Cross-repo procedure: [darktide-devkit docs/game-updates.md](https://github.com/hummat/darktide-devkit/blob/main/docs/game-updates.md).

Do not jump to web search first for Darktide mechanics or patch-impact questions.

**Repo structure:**
- `scripts/extension_systems/` — runtime systems (ability, behavior, weapon, input, UI)
- `scripts/managers/` — orchestration and stateful managers
- `scripts/settings/` — data-driven templates and tuning (ability templates, breed actions, weapons)
- `scripts/tests/` and `*_testify.lua` — in-engine test scenarios (Testify framework)
- `content/` — game assets and level content
- `core/` — shared engine/core Lua

**Lua style conventions (match when reading/referencing):**
- Tabs for indentation, `snake_case` for filenames/locals, `PascalCase` for class/module names
- `local ... = require(...)` blocks at file top
- Method pattern: `Class.method = function (self, ...) ... end`

**Key files for bot abilities:**
- `scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions.lua` — the whitelist source (lines 59-100); not consulted by the bot root selector
- `scripts/extension_systems/behavior/nodes/generated/bt_bot_selector_node.lua` — generated bot root selector that inlines the whitelist (lines 507-649)
- `scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_activate_ability_action.lua` — BT leaf that queues ability input
- `scripts/settings/breed/breed_actions/bot_actions.lua` — action_data for BT nodes
- `scripts/extension_systems/ability/player_unit_ability_extension.lua` — ability system internals
- `scripts/extension_systems/behavior/trees/bot/bot_behavior_tree.lua` — BT structure
- `scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_melee_action.lua` — melee action (falls back to light-only when `attack_meta_data` missing)
- `scripts/extension_systems/input/bot_unit_input.lua` — bot input class (`get()` method)
- `scripts/extension_systems/input/player_unit_input_extension.lua` — switches between human/bot input
- `scripts/extension_systems/behavior/bot_behavior_extension.lua` — brain update tick (gated on `is_human_controlled`)

## DMF Conventions

- `mod:hook(obj, method, handler)` — intercept function, handler receives `(func, self, ...)`, must call `func` to chain
- `mod:hook_safe(obj, method, handler)` — callback after original, no control over execution
- `mod:hook_origin(obj, method, handler)` — full replacement, one per function
- For condition tables loaded via `require()`, directly replace the function on the table (not via `mod:hook`)
- `mod:echo(msg)` — print to game chat (useful for debug)
- `require()` returns cached singletons — mutating the returned table affects the game globally
- BetterBots-local modules must be loaded in `scripts/mods/BetterBots/BetterBots.lua` via `mod:io_dofile("BetterBots/scripts/mods/BetterBots/<name>")`
- Leaf modules must not `require("scripts/mods/BetterBots/...")` or `dofile("scripts/mods/BetterBots/...")` other BetterBots files; pass shared helpers through `init({...})` / `wire({...})` instead
- Aim for source and test files under 1,000 lines. Split a file that approaches 2,000 lines, unless every split would be brittle, painful or arbitrary. Between the two, split only where a clean seam exists, such as a feature, a data table or a group of specs with their own fixtures. LuaJIT caps a function at 200 locals and 60 upvalues, and a file's top level counts as one function; a large module can hit these limits first.

## MANDATORY: Read relevant docs before acting, update them after

**Read first:** Before performing ANY task in this project — implementation, debugging, log analysis, validation, planning — check the doc index below and read the relevant docs first. Do not guess from memory. The docs are the ground truth for game internals, log formats, mod conventions, and validation status. This applies to all tasks, not just code changes.

**GitHub issues:** When asked to work on a GitHub issue (e.g. "implement #X", "fix #X"), always read the full issue including ALL comments before starting — not just the issue body. Comments accumulate design decisions, code review feedback, and implementation notes over time. Keep track of the open issues a session touches and close each one as soon as it is done: its acceptance criteria hold on `main` and, for `needs-testing` issues, a run log shows it. Drop the `needs-testing` label and close with a comment naming the commit or release, any deviation from the issue's plan, and the validation run.

**CLI failure handling:** If a critical CLI command fails in a way that looks like sandbox/network/auth-context breakage, retry it once with escalation before declaring the tool unavailable. This especially applies to `gh`: a sandboxed auth failure or API connection error is not evidence that GitHub is actually unreachable from the host.

**Update after:** When your code change affects a documented fact, update the docs in the same commit. `make doc-check` catches stale heuristic function counts, module/spec inventory parity, and closed-issue references automatically, but semantic claims (tier status, capability descriptions, template names) require manual updates. Common triggers:

| You just... | Update |
|---|---|
| Added/removed a `_can_activate_*` function | Function count in this file + `docs/dev/debugging.md` |
| Changed tier status or validation result | Tier table in this file + `docs/dev/validation-tracker.md` + `docs/dev/status.md` + `docs/nexus-description.bbcode` (feature sections + "Known limits") |
| Closed a GitHub issue | Remove from active tables in `docs/dev/roadmap.md` + `docs/dev/status.md` |
| Added a new module under `scripts/mods/BetterBots/` | `docs/dev/architecture.md` + the repo layout block in `docs/dev/development.md` + AGENTS.md "Mod file structure" block. `make doc-check` will fail until the file inventories are restored. |
| Added a new hook (no new module) | `docs/dev/architecture.md` |
| Added a new `tests/*_spec.lua` file | AGENTS.md test list. `make doc-check` will fail until the spec inventory is restored. |
| Changed debug commands or log patterns | `docs/dev/debugging.md` |
| Fixed a user-reported bug or known issue | `docs/nexus-description.bbcode` ("Known limits") + relevant GitHub issue |
| Added/changed user-visible behavior | `docs/nexus-description.bbcode` (the section for that feature, "Settings") |
| Released a new version (`make release`) | Nexus file description + changelog rows; summary and `docs/nexus-description.bbcode` only when the release changes what the mod does (see "Post-release" above) |

### Doc index by activity

| You're about to... | Read first |
|---------------------|------------|
| Write or modify ability heuristics | `docs/classes/<name>.md` + `docs/classes/<name>-tactics.md` for the class |
| Analyze game logs | `docs/dev/debugging.md` (log patterns, grep recipes, file locations) |
| Analyze logging code | `docs/dev/logging.md` (log format, throttle keys, output levels, JSONL event log) |
| Check core combat/regression coverage | `docs/dev/core-regression-checks.md` + `docs/dev/debugging.md` |
| Understand what vanilla bots can/cannot do | `docs/bot/vanilla-capabilities.md` |
| Modify bot behavior (targeting, movement, weapons) | Relevant `docs/bot/*.md` file(s) |
| Modify input queueing or action sequences | `docs/bot/input-system.md` |
| Assess what works / what's broken | `docs/dev/validation-tracker.md` + `docs/dev/known-issues.md` + `docs/nexus-description.bbcode` ("Known limits") |
| Work on Tier 3 item abilities | `docs/bot/input-system.md` + `docs/related-mods.md` |
| Work on grenade/blitz support | `docs/classes/grenade-inventory.md` + `docs/bot/input-system.md` |
| Gate ability activation on bot state | `docs/classes/character-state-api.md` |
| Integrate with or reference other mods | `docs/related-mods.md` |
| Implement or fix a GitHub issue | Full issue + all comments (`gh issue view <N> --comments`) |
| Plan work or prioritize issues | `docs/dev/roadmap.md` + `docs/dev/status.md` |
| Understand meta builds, weapon/ability popularity | `docs/classes/meta-builds-research.md` |
| Update Nexus mod page or release text | `docs/nexus-description.bbcode` |
| Verify a change in-game | `docs/dev/debugging.md` (debug commands, verification workflow) |
| Verify a change on AirGPU | `docs/dev/remote-validation.md` + `docs/dev/validation-tracker.md` |
| Understand the module architecture | `docs/dev/architecture.md` |
| Create branches, batch test, or merge | Branching workflow section (this file) |
| Add per-frame logic, hooks, or engine queries | `docs/dev/architecture.md` (Performance section) |
| Write or modify tests | `docs/dev/debugging.md` (automated testing section) |
| Understand backend/progression/economy systems | `docs/backend-progression.md` |
| Explore local co-op / LAN / multiplayer modding | `docs/local-multiplayer.md` |

### Required reading order for ability work

1. This file (architecture overview)
2. The relevant `docs/classes/<name>.md` (template names, input patterns, tiers)
3. The relevant `docs/classes/<name>-tactics.md` (when/how to use each ability, proposed bot rules)
4. The relevant `docs/bot/*.md` files (system internals)
5. Decompiled source in `../Darktide-Source-Code/` for field-level verification

Do not write trigger heuristics without first reading the tactics doc for that class.

### No unsourced claims

Every assumption behind a claim, a design or a code change needs at least one source you have read: the decompiled source, in-repo docs, the mod source, another project (`../hadrons-blessing`, `../darktide-devkit`, other mods' code), or a web page. This covers Darktide mechanics (talent effects, ability interactions, buff values, tree structure, weapon behavior, bot capabilities) and the judgments built on them, such as "bots cannot trigger this talent", "dodging hordes is a poor fit for bots" or "blocking beats dodging here". Cite the source (`file:line` or URL) next to the claim. If you haven't read a source, you don't know the answer; say so and go read it. When no source can settle a claim (how a behavior plays out in a mission, say), it is a hypothesis: label it unverified and name the measurement that would settle it.

**Verification chain (in priority order):**
1. Decompiled source (`../Darktide-Source-Code/`) — ground truth for mechanics, tree structure, buff values
2. In-repo docs (`docs/knowledge/`, `docs/classes/`) — curated summaries, cross-reference with (1) when uncertain
3. Mod source (`scripts/mods/BetterBots/`) — ground truth for what BetterBots actually does
4. Other local projects (`../hadrons-blessing` builds, ground-truth entities and scorer `BOT:` flags; `../darktide-devkit`): scraped or generated data, so cross-check it against (1)
5. Online sources (Games Lantern, wiki, Reddit) — community knowledge, may be wrong or outdated

**Concrete rules:**
- When analyzing a build: read the class doc, tactics doc, and relevant `buff_templates.md` / `class-talents.md` entries BEFORE writing any assessment. Not after. Not "I'll verify later." Before.
- When a label or classification comes from scraped/generated data: cross-check it against decompiled source. Scraper heuristics have bugs. Generated labels are hypotheses, not facts.
- When claiming what BetterBots can or cannot do: read the actual module source. The validation tracker and CLAUDE.md tier table exist for this purpose.
- When stating a talent is a keystone, modifier, or regular node: verify against the decompiled tree layout file (node `type` field), not against display names or frame shapes.
- If you haven't verified a claim and can't verify it right now, mark it explicitly: "(unverified)" or "I haven't read the source for this." Never present an unverified guess as fact.

**Why this matters:** Wrong assumptions propagate. They get written into docs, shape heuristic design, and waste hours of debugging when the assumed behavior doesn't match reality. Reading one file takes seconds. Correcting a cascade of wrong assumptions takes sessions.

### Full doc listing

Per-class ability references and tactical heuristics live under `docs/classes/` (one `<class>.md` + `<class>-tactics.md` per class). Bot system internals live under `docs/bot/`. Project management lives under `docs/dev/`. Below are the non-obvious entries that filename alone doesn't explain.

**API references:**
- `docs/classes/grenade-inventory.md` — all 19 grenade/blitz templates, input patterns, implementation approach
- `docs/classes/character-state-api.md` — character state detection components, fields, access patterns
- `docs/classes/meta-builds-research.md` — endgame meta builds per class, weapon/ability rankings, community build database
- `docs/backend-progression.md` — backend API architecture, progression systems, local backend feasibility
- `docs/local-multiplayer.md` — local co-op feasibility, engine networking, VT2 comparison

**Game knowledge base** (`docs/knowledge/`):
- `class-talents.md` — all 6 classes: abilities, keystones, key passives, coherency (from decompiled source)
- `talent-system.md` — engine internals: profile.talents format, stat node naming, add_archetype_base_talents behavior, ability template dispatch, hadrons-blessing entity ID mapping
- `perks-curios.md` — weapon perk + curio perk T1→T4 tables (from decompiled source)
- `buff-templates.md` — exhaustive buff template stat values for all 6 classes (from decompiled source)
- `damage-system.md` — 13-stage damage pipeline, ADM, rending, finesse, toughness absorption
- `enemy-stats.md` — enemy HP/armor tables by breed and difficulty
- `build-knowledge.md` — class base stats, coherency, talent architecture, meta overview
- `weapon-blessings.md` — blessing catalog for 18 S/A-tier weapons
- `research.md` — ability patterns, bot system docs, API gotchas, healing architecture
- `patch-history.md` — balance changes Mar 2025–Mar 2026

**Release:** `docs/nexus-description.bbcode` — Nexus mod page description (BBCode format, copy to Nexus when releasing).

## Mod file structure

For per-module descriptions see the repo layout block in `docs/dev/development.md`; for architecture and hook wiring see `docs/dev/architecture.md`. The inventories below are what `make doc-check` cross-checks against the filesystem — keep them in lockstep with `scripts/mods/BetterBots/` and `tests/`.

**Modules** (`scripts/mods/BetterBots/`): `BetterBots.lua`, `BetterBots_data.lua`, `BetterBots_localization.lua`, `ability_queue.lua`, `airlock_guard.lua`, `ammo_policy.lua`, `animation_guard.lua`, `area_placement.lua`, `autopilot.lua`, `bot_compensation.lua`, `bot_performance.lua`, `bot_profile_templates.lua`, `bot_profile_templates_adamant.lua`, `bot_profile_templates_broker.lua`, `bot_profile_templates_cryptic.lua`, `bot_profile_templates_dauntless.lua`, `bot_profile_templates_ogryn.lua`, `bot_profile_templates_psyker.lua`, `bot_profile_templates_veteran.lua`, `bot_profile_templates_zealot.lua`, `bot_profiles.lua`, `bot_targeting.lua`, `bot_teammates.lua`, `bootstrap.lua`, `charge_nav_validation.lua`, `charge_tracker.lua`, `combat_ability_identity.lua`, `combat_stats.lua`, `com_wheel_response.lua`, `companion_tag.lua`, `condition_patch.lua`, `cover_seeking.lua`, `debug.lua`, `engagement_leash.lua`, `event_log.lua`, `formation_spacing.lua`, `friendly_zones.lua`, `gestalt_injector.lua`, `grenade_aim.lua`, `grenade_fallback.lua`, `grenade_profiles.lua`, `grenade_runtime.lua`, `grenade_tactics.lua`, `hazard_avoidance.lua`, `healing_deferral.lua`, `heuristics.lua`, `heuristics_arbites.lua`, `heuristics_context.lua`, `heuristics_grenade.lua`, `heuristics_hive_scum.lua`, `heuristics_ogryn.lua`, `heuristics_psyker.lua`, `heuristics_sisters.lua`, `heuristics_skitarii.lua`, `heuristics_veteran.lua`, `heuristics_zealot.lua`, `human_likeness.lua`, `item_fallback.lua`, `item_profiles.lua`, `log_levels.lua`, `log_report.lua`, `material_pickup.lua`, `melee_attack_choice.lua`, `melee_meta_data.lua`, `melee_special_policies.lua`, `meta_data.lua`, `mule_pickup.lua`, `outfit_tiers.lua`, `perf.lua`, `perfect_block.lua`, `ping_system.lua`, `player_adaptation.lua`, `pocketable_pickup.lua`, `poxburster.lua`, `ranged_engagement.lua`, `ranged_meta_data.lua`, `ranged_special_action.lua`, `revive_ability.lua`, `revive_priority.lua`, `scenario_definitions.lua`, `scenario_harness.lua`, `servo_skull_hack.lua`, `servo_skull_order.lua`, `settings.lua`, `shared_rules.lua`, `sisters_abilities.lua`, `skill_adaptation.lua`, `skill_dashboard.lua`, `skill_dashboard_definitions.lua`, `skill_dashboard_view.lua`, `skill_history.lua`, `skill_report.lua`, `skill_report_template.lua`, `smart_tag_orders.lua`, `smart_targeting.lua`, `sprint.lua`, `suppression_guard.lua`, `sustained_fire.lua`, `target_selection.lua`, `target_type_hysteresis.lua`, `team_cooldown.lua`, `timed_dodge.lua`, `update_dispatcher.lua`, `user_profiles.lua`, `vfx_suppression.lua`, `weakspot_aim.lua`, `weapon_action.lua`, `weapon_action_logging.lua`, `weapon_action_shoot.lua`, `weapon_action_voidblast.lua`.

**Test specs** (`tests/`): `ability_queue_fallback_rescue_spec.lua`, `ability_queue_fallback_spec.lua`, `ability_queue_fallback_templates_spec.lua`, `ability_queue_gates_spec.lua`, `ability_queue_jitter_spec.lua`, `airlock_guard_spec.lua`, `ammo_policy_ammo_spec.lua`, `ammo_policy_grenade_reservation_spec.lua`, `ammo_policy_grenade_reserve_spec.lua`, `ammo_policy_grenade_tags_spec.lua`, `ammo_policy_pickup_logging_spec.lua`, `animation_guard_spec.lua`, `area_placement_spec.lua`, `autopilot_spec.lua`, `boss_engagement_spec.lua`, `bot_compensation_spec.lua`, `bot_performance_spec.lua`, `bot_profiles_overrides_talents_spec.lua`, `bot_profiles_player_adaptation_spec.lua`, `bot_profiles_resolve_spec.lua`, `bot_profiles_templates_spec.lua`, `bot_profiles_warnings_hooks_spec.lua`, `bot_targeting_spec.lua`, `bot_teammates_spec.lua`, `charge_nav_validation_spec.lua`, `charge_tracker_spec.lua`, `com_wheel_response_spec.lua`, `combat_ability_identity_spec.lua`, `combat_stats_spec.lua`, `companion_tag_spec.lua`, `condition_patch_spec.lua`, `cover_seeking_spec.lua`, `debug_spec.lua`, `engagement_leash_spec.lua`, `engine_api_check_spec.lua`, `event_log_spec.lua`, `formation_spacing_spec.lua`, `friendly_zones_spec.lua`, `gestalt_injector_spec.lua`, `grenade_fallback_aim_spec.lua`, `grenade_fallback_blitz_profiles_spec.lua`, `grenade_fallback_event_log_spec.lua`, `grenade_fallback_gating_spec.lua`, `grenade_fallback_projectile_spec.lua`, `grenade_fallback_psyker_blitz_spec.lua`, `grenade_fallback_sequence_spec.lua`, `grenade_tactics_spec.lua`, `hazard_avoidance_spec.lua`, `healing_deferral_behavior_hooks_spec.lua`, `healing_deferral_bot_group_spec.lua`, `healing_deferral_interaction_hooks_spec.lua`, `healing_deferral_policy_spec.lua`, `heuristics_arbites_spec.lua`, `heuristics_blitz_spec.lua`, `heuristics_build_context_spec.lua`, `heuristics_combat_ogryn_arbites_hive_scum_spec.lua`, `heuristics_combat_veteran_zealot_psyker_spec.lua`, `heuristics_grenade_presets_spec.lua`, `heuristics_grenade_spec.lua`, `heuristics_hive_scum_spec.lua`, `heuristics_items_and_interaction_spec.lua`, `heuristics_ogryn_spec.lua`, `heuristics_profiles_spec.lua`, `heuristics_psyker_spec.lua`, `heuristics_sisters_spec.lua`, `heuristics_skitarii_spec.lua`, `heuristics_veteran_spec.lua`, `heuristics_zealot_spec.lua`, `human_likeness_spec.lua`, `item_fallback_spec.lua`, `log_levels_spec.lua`, `material_pickup_spec.lua`, `melee_attack_choice_extended_specials_spec.lua`, `melee_attack_choice_hammer_chain_specials_spec.lua`, `melee_attack_choice_maul_bless_specials_spec.lua`, `melee_attack_choice_scoring_defend_spec.lua`, `melee_attack_choice_shovel_ogryn_specials_spec.lua`, `melee_attack_choice_sword_specials_spec.lua`, `melee_meta_data_spec.lua`, `meta_data_spec.lua`, `mule_pickup_spec.lua`, `outfit_tiers_spec.lua`, `perf_spec.lua`, `perfect_block_spec.lua`, `ping_system_spec.lua`, `player_adaptation_spec.lua`, `pocketable_pickup_spec.lua`, `poxburster_spec.lua`, `profile_template_check_spec.lua`, `ranged_engagement_spec.lua`, `ranged_meta_data_spec.lua`, `ranged_special_action_spec.lua`, `release_script_spec.lua`, `resolve_decision_spec.lua`, `revive_ability_hooks_spec.lua`, `revive_ability_pre_revive_spec.lua`, `revive_ability_rescue_priority_spec.lua`, `runtime_contracts_spec.lua`, `scenario_harness_spec.lua`, `servo_skull_hack_spec.lua`, `servo_skull_order_spec.lua`, `settings_spec.lua`, `shared_rules_spec.lua`, `sisters_abilities_spec.lua`, `skill_adaptation_spec.lua`, `skill_dashboard_spec.lua`, `skill_history_spec.lua`, `skill_report_spec.lua`, `smart_tag_orders_spec.lua`, `smart_targeting_spec.lua`, `sprint_spec.lua`, `startup_regressions_boot_spec.lua`, `startup_regressions_hook_replay_spec.lua`, `startup_regressions_reload_spec.lua`, `startup_regressions_source_guards_spec.lua`, `suppression_guard_spec.lua`, `sustained_fire_spec.lua`, `target_selection_spec.lua`, `target_type_hysteresis_spec.lua`, `team_cooldown_spec.lua`, `test_helper_spec.lua`, `timed_dodge_spec.lua`, `update_dispatcher_spec.lua`, `user_profiles_spec.lua`, `vfx_suppression_spec.lua`, `weakspot_aim_spec.lua`, `weapon_action_ads_policy_spec.lua`, `weapon_action_queue_spec.lua`, `weapon_action_shoot_hooks_spec.lua`, `weapon_action_stale_aim_spec.lua`, `weapon_action_voidblast_aim_spec.lua`, `weapon_action_voidblast_fire_spec.lua`, `weapon_action_warp_spec.lua`.

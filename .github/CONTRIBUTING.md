# Contributing to BetterBots

Thanks for your interest in contributing! This document covers development setup and guidelines.

## Development Setup

### Prerequisites

- Lua 5.1 / LuaJIT
- [luacheck](https://github.com/mpeterv/luacheck)
- [StyLua](https://github.com/JohnnyMorganz/StyLua)
- [lua-language-server](https://github.com/LuaLS/lua-language-server)
- Darktide with [DMF](https://github.com/Darktide-Mod-Framework/Darktide-Mod-Framework), [Solo Play](https://www.nexusmods.com/warhammer40kdarktide/mods/176), and optionally [Tertium 5](https://www.nexusmods.com/warhammer40kdarktide/mods/183) (26.10.12 or newer) for a fourth bot or your own characters as bots

### Quick Start

```bash
git clone https://github.com/hummat/BetterBots.git
cd BetterBots

# Install git hooks
make deps

# Run all checks
make check
```

The repo does not edit your shell `PATH`. Use `make tool-info` to see the exact
tool paths and fallbacks the Make targets will use locally.

### Available Make Targets

| Target | Description |
|--------|-------------|
| `make deps` | Install git hooks |
| `make lint` | LuaJIT parse, luacheck, ruff and shellcheck |
| `make format` | Format with StyLua and ruff |
| `make format-check` | Check formatting (dry run) |
| `make lsp-check` | Run lua-language-server diagnostics |
| `make type` | Run pyright on the Python scripts |
| `make check` | Auto-format, then run lint + lsp + types + tests + patch checks + doc checks |
| `make check-ci` | Non-mutating CI gate: format-check + lint + lsp + types + tests + patch checks + doc checks |
| `make test` | Run busted tests on LuaJIT |
| `make doc-check` | Validate doc invariants |
| `make patch-check` | Verify decompiled engine anchors against local checkout |
| `make patch-check-refresh` | Pull decompiled source, then re-run patch-check |
| `make patch-audit` | Pull decompiled source, then run the full non-mutating gate |
| `make package` | Build Nexus-ready `BetterBots.zip` |
| `make tool-info` | Show which tool binaries and fallbacks will run |
| `make release VERSION=X.Y.Z` | Run patch-check-refresh + check + package + tag + push + upload ZIP |

### Tool Resolution

- `make lint` uses `luacheck` from PATH; override with `LUACHECK=...`.
- `make test` runs busted on LuaJIT, the game's Lua: Arch's `lua51-busted`
  package when installed, else `busted` on PATH; override with `BUSTED=...`.
- ruff and pyright come from `uv sync --group dev`.
- `make patch-check`, `make patch-audit`, `make check`, and `make check-ci`
  expect a sibling decompiled source checkout at `../Darktide-Source-Code`. Create it with:
  `git clone --depth 1 https://github.com/Aussiemon/Darktide-Source-Code.git ../Darktide-Source-Code`.
  CI checks out the revision pinned in `darktide-source.json` instead.
- `make tool-info` prints the exact paths and fallbacks used by the Makefile.

## Code Style

- Lua 5.1 / LuaJIT target
- Tabs for indentation (width 4)
- 120-character line limit
- `snake_case` for locals and filenames
- `PascalCase` for class/module names
- Run `make format` before committing

## Commit Messages

Use [Conventional Commits](https://www.conventionalcommits.org/) format:

```
type(scope): description

feat: add Zealot dash ability support
fix(ogryn): correct charge meta_data timing
docs: update class reference for Psyker
```

**Types:** `feat`, `fix`, `docs`, `refactor`, `perf`, `test`, `chore`, `ci`

The commit-msg hook validates this locally; CI also checks on PRs.

## Pull Request Process

1. **Create an issue first** for non-trivial changes
2. **Fork and branch** from `main`
3. **Make your changes** following the style guide
4. **Add or update tests** under `tests/` — new features and fixes should ship with busted coverage
5. **Run `make check`** — all checks must pass
6. **Test in-game** with Solo Play (plus Tertium 5 for a fourth bot) if changing bot behavior
7. **Submit PR** using the template

## Project status

The primary maintainer is stepping back after v1.0.0. Issues, PRs, and forks are welcome; review cadence is best-effort. See the [development guide](../docs/dev/development.md#project-status) for a current overview of open validation gaps and good entry points.

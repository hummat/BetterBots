#!/usr/bin/env python3
"""Summarize BetterBots bot performance records per template, class and rule.

Reads the skill history file that skill_history.lua writes
(`{"v": 1, "records": [...]}`, one record per tracked mission). Only records
that carry a `bot_performance` table (enable_bot_performance_tracking on)
count. Each bot entry holds its counters, and per ability slot (combat,
grenade) the queued inputs, spent charges, seconds ready, the kills and damage
in the window after each charge per activation rule, and the decision blocks
per rule (hold episodes and held seconds, record v3+).

The combat table compares the bots' combat counters (record v4+) with the
player's, which the same mission record carries at its top level.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from collections.abc import Callable, Iterable, Iterator
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

JsonObject = dict[str, Any]

HISTORY_FILE = "betterbots_skill_history.json"
# skill_history.lua stores the file in %APPDATA%/Fatshark/Darktide/, or in ./dump/
# (the game's CWD is binaries/) when APPDATA is unset.
STEAM_ROOT = Path.home() / ".local/share/Steam/steamapps"
DEFAULT_PATHS = (
    STEAM_ROOT / "compatdata/1361210/pfx/drive_c/users/steamuser/AppData/Roaming/Fatshark/Darktide" / HISTORY_FILE,
    STEAM_ROOT / "common/Warhammer 40,000 DARKTIDE/binaries/dump" / HISTORY_FILE,
)
SLOTS = ("combat", "grenade")
UNKNOWN = "unknown"
PLAYER_ROW = "player"
# combat_stats.lua counters the combat table sums, plus bot_performance.lua's bot-only ones.
COMBAT_FIELDS = (
    "shots",
    "shots_hit",
    "shots_weakspot",
    "swings",
    "swings_hit",
    "swings_weakspot",
    "damage_dealt",
    "damage_dealt_melee",
    "damage_dealt_ranged",
    "damage_taken",
    "knockdowns",
    "dodges",
    "blocks",
    "perfect_blocks",
    "hits_taken_melee",
    "hits_taken_ranged",
    "toughness_damage_taken",
    "disabled_s",
    "coherency_s",
    "timed_dodges",
    "timed_dodges_evaded",
    "timed_blocks",
    "timed_blocks_perfect",
)
# First recorded with bot performance record v4; older records lack the combat counters.
COMBAT_MARKER = "hits_taken_melee"


def _num(value: object) -> float:
    return float(value) if isinstance(value, int | float) and not isinstance(value, bool) else 0.0


def _obj(value: object) -> JsonObject:
    # cjson writes an empty Lua table as {} or [] depending on its settings.
    return value if isinstance(value, dict) else {}


def _text(value: object) -> str:
    return value if isinstance(value, str) and value else UNKNOWN


@dataclass
class Totals:
    """Sums over every bot-mission (and, for rules, every slot) that falls in one row."""

    missions: set[int] = field(default_factory=set)
    kills: float = 0.0
    damage: float = 0.0
    activations: float = 0.0
    spent: float = 0.0
    windows: float = 0.0
    window_kills: float = 0.0
    window_damage: float = 0.0
    ready_s: float = 0.0
    has_ready: bool = False
    blocks: float = 0.0
    blocked_s: float = 0.0
    has_bot_counters: bool = True

    def add_rule(self, rule_entry: JsonObject) -> None:
        self.activations += _num(rule_entry.get("queued"))
        self.spent += _num(rule_entry.get("consumed"))
        after = _obj(rule_entry.get("after"))
        self.windows += _num(after.get("n"))
        self.window_kills += _num(after.get("kills"))
        self.window_damage += _num(after.get("damage_dealt"))

    def add_block(self, block: JsonObject) -> None:
        self.blocks += _num(block.get("n"))
        self.blocked_s += _num(block.get("s"))

    def add_ability(self, ability: JsonObject) -> None:
        for rule_entry in _obj(ability.get("rules")).values():
            self.add_rule(_obj(rule_entry))
        for block in _obj(ability.get("decision_blocks")).values():
            self.add_block(_obj(block))
        ready = ability.get("ready_s")
        if isinstance(ready, int | float):
            self.ready_s += ready
            self.has_ready = True

    def add_bot(self, mission: int, bot: JsonObject) -> None:
        self.missions.add(mission)
        self.kills += _num(bot.get("kills"))
        self.damage += _num(bot.get("damage_dealt"))
        for slot in SLOTS:
            self.add_ability(_obj(bot.get(slot)))


@dataclass
class CombatTotals:
    """Combat counter sums over every mission (bot or player) that falls in one row."""

    is_bot: bool
    missions: set[int] = field(default_factory=set)
    seconds: float = 0.0
    sums: dict[str, float] = field(default_factory=dict)

    def add(self, mission: int, seconds: float, counters: JsonObject) -> None:
        self.missions.add(mission)
        self.seconds += seconds
        for name in COMBAT_FIELDS:
            self.sums[name] = self.sums.get(name, 0.0) + _num(counters.get(name))


@dataclass(frozen=True)
class Filters:
    versions: frozenset[str]
    game_versions: frozenset[str]
    presets: frozenset[str]
    templates: frozenset[str]
    autopilot: bool | None
    last: int | None


def _stamp(record: JsonObject, performance: JsonObject, key: str) -> str:
    return _text(performance.get(key) or record.get(key))


def _bot_key(bot: JsonObject) -> str:
    return _text(bot.get("template") or bot.get("source"))


def select_missions(records: list[JsonObject], filters: Filters) -> list[tuple[JsonObject, JsonObject]]:
    """Records with a bot_performance table that pass the mission filters, oldest first."""
    selected: list[tuple[JsonObject, JsonObject]] = []
    for record in records:
        performance = _obj(record.get("bot_performance"))
        if not performance:
            continue
        if filters.versions and _stamp(record, performance, "betterbots_version") not in filters.versions:
            continue
        if filters.game_versions and _stamp(record, performance, "game_version") not in filters.game_versions:
            continue
        if filters.presets and _text(performance.get("preset")) not in filters.presets:
            continue
        if filters.autopilot is not None and (performance.get("autopilot") is True) != filters.autopilot:
            continue
        selected.append((record, performance))
    if filters.last is not None:
        selected = selected[-filters.last :] if filters.last > 0 else []
    return selected


def iter_bots(missions: list[tuple[JsonObject, JsonObject]], filters: Filters) -> Iterator[tuple[int, JsonObject]]:
    for index, (_, performance) in enumerate(missions):
        bots = performance.get("bots")
        for raw in bots if isinstance(bots, list) else []:
            bot = _obj(raw)
            if filters.templates and _bot_key(bot) not in filters.templates:
                continue
            yield index, bot


def group_bots(
    missions: list[tuple[JsonObject, JsonObject]], filters: Filters, key: Callable[[JsonObject], str]
) -> dict[str, Totals]:
    groups: dict[str, Totals] = {}
    for index, bot in iter_bots(missions, filters):
        groups.setdefault(key(bot), Totals()).add_bot(index, bot)
    return groups


def group_rules(missions: list[tuple[JsonObject, JsonObject]], filters: Filters) -> dict[str, Totals]:
    """Rows keyed `slot ability rule`; a rule's row merges its activations and its blocks."""
    groups: dict[str, Totals] = {}
    for index, bot in iter_bots(missions, filters):
        for slot in SLOTS:
            ability = _obj(bot.get(slot))
            name = _text(ability.get("name"))

            def row(rule: str, ability_name: str = name, slot_name: str = slot, mission: int = index) -> Totals:
                totals = groups.setdefault(f"{slot_name} {ability_name} {rule}", Totals(has_bot_counters=False))
                totals.missions.add(mission)
                return totals

            for rule, rule_entry in _obj(ability.get("rules")).items():
                row(rule).add_rule(_obj(rule_entry))
            for rule, block in _obj(ability.get("decision_blocks")).items():
                row(rule).add_block(_obj(block))
    return groups


def group_combat(missions: list[tuple[JsonObject, JsonObject]], filters: Filters) -> dict[str, CombatTotals]:
    """The player's row plus one row per bot template; missions without the combat counters are skipped."""
    groups: dict[str, CombatTotals] = {}
    for index, (record, _) in enumerate(missions):
        if COMBAT_MARKER in record:
            groups.setdefault(PLAYER_ROW, CombatTotals(is_bot=False)).add(index, _num(record.get("duration_s")), record)
    for index, bot in iter_bots(missions, filters):
        if COMBAT_MARKER in bot:
            seconds = _num(missions[index][0].get("duration_s"))
            groups.setdefault(_bot_key(bot), CombatTotals(is_bot=True)).add(index, seconds, bot)
    return groups


def _fmt(value: float) -> str:
    return f"{value:.0f}"


def _ratio(numerator: float, denominator: float) -> str:
    return f"{numerator / denominator:.1f}" if denominator > 0 else "-"


def _pct(numerator: float, denominator: float) -> str:
    return f"{100 * numerator / denominator:.0f}%" if denominator > 0 else "-"


def _per_min(value: float, seconds: float) -> str:
    return f"{60 * value / seconds:.1f}" if seconds > 0 else "-"


HEADERS = (
    "missions",
    "kills",
    "damage",
    "activations",
    "spent",
    "win kills",
    "win dmg",
    "win kills/chg",
    "ready s",
    "blocks",
    "blocked s",
)


def row_cells(totals: Totals) -> list[str]:
    bot_counter = _fmt if totals.has_bot_counters else (lambda _: "-")
    return [
        str(len(totals.missions)),
        bot_counter(totals.kills),
        bot_counter(totals.damage),
        _fmt(totals.activations),
        _fmt(totals.spent),
        _fmt(totals.window_kills),
        _fmt(totals.window_damage),
        _ratio(totals.window_kills, totals.windows),
        _fmt(totals.ready_s) if totals.has_ready and totals.has_bot_counters else "-",
        _fmt(totals.blocks),
        _fmt(totals.blocked_s),
    ]


COMBAT_HEADERS = (
    "missions",
    "min",
    "rng acc",
    "rng ws",
    "mel hit",
    "mel ws",
    "mel dmg",
    "dmg/min",
    "avoid",
    "perfect",
    "hits/min",
    "tgh/min",
    "hp/min",
    "downs",
    "disabled",
    "coherent",
    "td evaded",
    "tb perfect",
)


def combat_cells(totals: CombatTotals) -> list[str]:
    s = totals.sums
    seconds = totals.seconds
    damage = s["damage_dealt"]
    avoided = s["dodges"] + s["blocks"]
    hits = s["hits_taken_melee"] + s["hits_taken_ranged"]
    return [
        str(len(totals.missions)),
        _fmt(seconds / 60),
        _pct(s["shots_hit"], s["shots"]),
        _pct(s["shots_weakspot"], s["shots_hit"]),
        _pct(s["swings_hit"], s["swings"]),
        _pct(s["swings_weakspot"], s["swings_hit"]),
        _pct(s["damage_dealt_melee"], damage),
        _per_min(damage, seconds),
        _pct(avoided, avoided + hits),
        _pct(s["perfect_blocks"], s["blocks"]),
        _per_min(hits, seconds),
        _per_min(s["toughness_damage_taken"], seconds),
        _per_min(s["damage_taken"], seconds),
        _fmt(s["knockdowns"]),
        _pct(s["disabled_s"], seconds),
        _pct(s["coherency_s"], seconds),
        _pct(s["timed_dodges_evaded"], s["timed_dodges"]) if totals.is_bot else "-",
        _pct(s["timed_blocks_perfect"], s["timed_blocks"]) if totals.is_bot else "-",
    ]


def _render(title: str, headers: list[str], rows: list[list[str]], out: Callable[[str], None]) -> None:
    out(f"=== {title} ===")
    if not rows:
        out("(no data)")
        out("")
        return
    widths = [max(len(cells[i]) for cells in [headers, *rows]) for i in range(len(headers))]

    def line(cells: list[str]) -> str:
        first = cells[0].ljust(widths[0])
        rest = (cell.rjust(widths[i + 1]) for i, cell in enumerate(cells[1:]))
        return "  ".join([first, *rest])

    out(line(headers))
    for cells in rows:
        out(line(cells))
    out("")


def render_table(title: str, label: str, groups: dict[str, Totals], out: Callable[[str], None]) -> None:
    rows = [[name, *row_cells(groups[name])] for name in sorted(groups, key=lambda n: (-groups[n].spent, n))]
    _render(title, [label, *HEADERS], rows, out)


def render_combat(groups: dict[str, CombatTotals], out: Callable[[str], None]) -> None:
    names = sorted(groups, key=lambda n: (n != PLAYER_ROW, n))
    _render("Combat per template", ["template", *COMBAT_HEADERS], [[n, *combat_cells(groups[n])] for n in names], out)


def _counts(values: Iterable[str]) -> str:
    tally: dict[str, int] = {}
    for value in values:
        tally[value] = tally.get(value, 0) + 1
    return ", ".join(f"{key} x{count}" for key, count in sorted(tally.items())) or "-"


def report(records: list[JsonObject], filters: Filters, tables: frozenset[str], out: Callable[[str], None]) -> int:
    missions = select_missions(records, filters)
    tracked = sum(1 for record in records if _obj(record.get("bot_performance")))
    out(f"Records: {len(records)}, with bot performance: {tracked}, selected: {len(missions)}")
    out("BetterBots versions: " + _counts(_stamp(r, p, "betterbots_version") for r, p in missions))
    out("Game versions: " + _counts(_stamp(r, p, "game_version") for r, p in missions))
    out("Presets: " + _counts(_text(p.get("preset")) for _, p in missions))
    out("Autopilot: " + _counts(str(p.get("autopilot") is True).lower() for _, p in missions))
    out(
        "kills/damage: bot totals; activations: queued inputs; spent: charges (free blitzes: confirmed casts); "
        "win: kills and damage in the window after each charge; blocks: decision hold episodes"
    )
    out("")
    if "template" in tables:
        render_table("Per template", "template", group_bots(missions, filters, _bot_key), out)
    if "class" in tables:
        render_table("Per class", "class", group_bots(missions, filters, lambda bot: _text(bot.get("archetype"))), out)
    if "rule" in tables:
        render_table("Per rule", "slot ability rule", group_rules(missions, filters), out)
    if "combat" in tables:
        out(
            "combat (record v4+): rng/mel = ranged shots and melee swings hit, ws = weakspot share of hits; "
            "mel dmg: melee share of damage dealt; avoid: (dodged + blocked) / (those + hits taken); perfect: "
            "perfect blocks / blocks; tgh/hp: toughness and health damage taken; disabled, coherent: share of "
            "tracked time; td evaded: timed dodges that evaded; tb perfect: timed blocks that were perfect"
        )
        render_combat(group_combat(missions, filters), out)
    return len(missions)


def default_history_path() -> Path:
    override = os.environ.get("BB_SKILL_HISTORY")
    if override:
        return Path(override)
    for path in DEFAULT_PATHS:
        if path.is_file():
            return path
    return DEFAULT_PATHS[0]


def load_records(path: Path) -> list[JsonObject]:
    data = json.loads(path.read_text(encoding="utf-8"))
    records = _obj(data).get("records")
    if not isinstance(records, list):
        raise ValueError(f"{path}: no records array")
    return [record for record in records if isinstance(record, dict)]


def _autopilot_flag(value: str) -> bool | None:
    return {"on": True, "off": False, "any": None}[value]


def parse_args(argv: list[str] | None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0] if __doc__ else None)
    parser.add_argument("--file", type=Path, default=None, help="history file (default: $BB_SKILL_HISTORY or Proton)")
    parser.add_argument(
        "--version",
        dest="versions",
        action="append",
        default=[],
        help="BetterBots version; repeatable ('unknown' = records before version stamps)",
    )
    parser.add_argument("--game-version", dest="game_versions", action="append", default=[], help="game version")
    parser.add_argument("--preset", dest="presets", action="append", default=[], help="behavior preset; repeatable")
    parser.add_argument("--template", dest="templates", action="append", default=[], help="bot template or source")
    parser.add_argument("--autopilot", choices=("on", "off", "any"), default="any", help="autopilot runs only")
    parser.add_argument("--last", type=int, default=None, help="only the newest N selected missions")
    parser.add_argument(
        "--table",
        dest="tables",
        action="append",
        choices=("template", "class", "rule", "combat"),
        default=[],
        help="tables to print; repeatable (default: all)",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    path: Path = args.file or default_history_path()
    try:
        records = load_records(path)
    except (OSError, ValueError) as err:
        print(f"bot_perf_report: cannot read {path}: {err}", file=sys.stderr)
        return 1

    filters = Filters(
        versions=frozenset(args.versions),
        game_versions=frozenset(args.game_versions),
        presets=frozenset(args.presets),
        templates=frozenset(args.templates),
        autopilot=_autopilot_flag(args.autopilot),
        last=args.last,
    )
    tables = frozenset(args.tables or ("template", "class", "rule", "combat"))
    print(f"History: {path}")
    report(records, filters, tables, print)
    return 0


if __name__ == "__main__":
    sys.exit(main())

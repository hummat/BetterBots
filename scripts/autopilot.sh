#!/usr/bin/env bash
# Unattended in-game validation run with BetterBots: sets the bot lineup and behavior preset for
# one launch, then hands over to darktide-devkit's tools/autopilot.sh, which writes the plan,
# launches Darktide through Steam, waits for the game to quit and prints the autopilot lines and
# cold-boot checks. BetterBots' scenarios run from scripts/mods/BetterBots/autopilot.lua.
set -euo pipefail

usage() {
	cat <<'EOF'
Usage: scripts/autopilot.sh [--duration S] [--scenarios a,b] [--interval S] [--invulnerable] [--timeout S] [--load-order first|last] [--bots a,b,c] [--preset P]

  --duration S      seconds in the mission after it settles before the game quits (default 600)
  --scenarios a,b   /bb_scenario names to run in order, one per interval (default none)
  --interval S      seconds between scenarios (default 60)
  --invulnerable    make the local player invulnerable (default: mortal, so bots revive you)
  --timeout S       quit after S seconds from launch no matter what (default 1200)
  --load-order X    load BetterBots first or last for this run; the devkit runner restores
                    mods/mod_load_order.txt afterwards (pre-release cold-boot test; default:
                    installed order)
  --bots a,b,c      BetterBots profiles for bot slots 1..N (keys of DEFAULT_PROFILE_TEMPLATES,
                    e.g. psyker_dome,adamant_charge,adamant_stance) for this run: sets the slot
                    options, sets every Tertium character to none, then restores
                    user_settings.config after the game exits (default: unchanged)
  --preset P        BetterBots behavior preset for this run: testing, aggressive, balanced or
                    conservative (testing fires abilities on most combat signals; default:
                    unchanged)

Needs darktide-devkit checked out next to BetterBots (../darktide-devkit); its autopilot mod
is added to the load order for the run when it is not listed. Mission and difficulty come from
the current SoloPlay settings; without --bots, so does the bot lineup (Tertium characters,
then the BetterBots slot options).
EOF
}

GAME_DIR="${DARKTIDE_DIR:-$HOME/.local/share/Steam/steamapps/common/Warhammer 40,000 DARKTIDE}"
LOG_DIR="${BB_LOG_DIR:-$HOME/.local/share/Steam/steamapps/compatdata/1361210/pfx/drive_c/users/steamuser/AppData/Roaming/Fatshark/Darktide/console_logs}"
LOAD_ORDER_FILE="$GAME_DIR/mods/mod_load_order.txt"
SETTINGS_FILE="${BB_SETTINGS_FILE:-$(dirname "$LOG_DIR")/user_settings.config}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVKIT_AUTOPILOT="$REPO_DIR/../darktide-devkit/tools/autopilot.sh"

duration=600
scenarios=""
interval=60
invulnerable=false
timeout=1200
load_order=""
bots=""
settings_backup=""
preset=""
output=""

while [[ $# -gt 0 ]]; do
	case "$1" in
	--duration) duration="$2"; shift 2 ;;
	--scenarios) scenarios="$2"; shift 2 ;;
	--interval) interval="$2"; shift 2 ;;
	--invulnerable) invulnerable=true; shift ;;
	--timeout) timeout="$2"; shift 2 ;;
	--load-order) load_order="$2"; shift 2 ;;
	--bots) bots="$2"; shift 2 ;;
	--preset) preset="$2"; shift 2 ;;
	-h | --help) usage; exit 0 ;;
	*) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
	esac
done

case "$load_order" in
"" | first | last) ;;
*) echo "--load-order takes first or last" >&2; exit 2 ;;
esac

case "$preset" in
"" | testing | aggressive | balanced | conservative) ;;
*) echo "--preset takes testing, aggressive, balanced or conservative" >&2; exit 2 ;;
esac

if [[ -n "$bots" ]]; then
	IFS=, read -ra bot_list <<<"$bots"
	if ((${#bot_list[@]} > 5)); then
		echo "--bots takes at most 5 profiles" >&2
		exit 2
	fi
	for bot in "${bot_list[@]}"; do
		if ! awk -v key="$bot" '$1 == key && $2 == "=" && $3 == "{" && /^\t[^\t]/ { found = 1 } END { exit !found }' \
			"$REPO_DIR/scripts/mods/BetterBots/bot_profile_templates.lua"; then
			echo "--bots: unknown profile '$bot' (see DEFAULT_PROFILE_TEMPLATES in bot_profile_templates.lua)" >&2
			exit 2
		fi
	done
fi

if [[ ! -f "$DEVKIT_AUTOPILOT" ]]; then
	echo "$DEVKIT_AUTOPILOT not found; clone darktide-devkit next to BetterBots" >&2
	exit 1
fi

# Checked here as well as in the devkit runner: the settings rewrite below must not race a
# running game, which writes user_settings.config on exit.
if pgrep -f 'Darktide\.exe' >/dev/null; then
	echo "Darktide is already running; quit it first." >&2
	exit 1
fi

# The devkit runner needs its autopilot mod in the load order. Without --load-order and with
# autopilot already listed, the installed order is used unchanged; otherwise this builds the
# run's order: installed mods, autopilot appended when missing, BetterBots moved first or last.
mods="$(awk -v where="$load_order" '
	/^[[:space:]]*(--|$)/ { next }
	where != "" && $1 == "BetterBots" { next }
	{ list[++n] = $1; if ($1 == "autopilot") has_autopilot = 1 }
	END {
		if (!has_autopilot) list[++n] = "autopilot"
		out = where == "first" ? "BetterBots" : ""
		for (i = 1; i <= n; i++) out = out (out == "" ? "" : ",") list[i]
		if (where == "last") out = out ",BetterBots"
		if (where != "" || !has_autopilot) print out
	}
' "$LOAD_ORDER_FILE")"

cleanup() {
	rm -f "$output"
	if [[ -n "$settings_backup" ]]; then
		cp "$settings_backup" "$SETTINGS_FILE"
		rm -f "$settings_backup"
	fi
}
trap cleanup EXIT

if [[ -n "$bots" || -n "$preset" ]]; then
	settings_backup="$(mktemp)"
	cp "$SETTINGS_FILE" "$settings_backup"
	# Rewrites behavior_profile and bot_slot_<N>_profile inside the BetterBots block and
	# character_<N> inside any Tertium block, so Tertium passes vanilla bots through for
	# BetterBots to replace.
	awk -v bots="$bots" -v preset="$preset" '
		BEGIN { n = bots == "" ? 0 : split(bots, b, ",") }
		/^\t[A-Za-z0-9_]+ = \{$/ { block = $1 }
		/^\t\}$/ { block = "" }
		block == "BetterBots" && preset != "" && $1 == "behavior_profile" {
			print "\t\tbehavior_profile = \"" preset "\""
			preset_written = 1
			next
		}
		block == "BetterBots" && $1 ~ /^bot_slot_[0-9]+_profile$/ {
			slot = $1
			gsub(/[^0-9]/, "", slot)
			if (slot + 0 <= n) {
				print "\t\t" $1 " = \"" b[slot + 0] "\""
				written++
				next
			}
		}
		n > 0 && block ~ /^Tertium/ && $1 ~ /^character_[0-9]+$/ { print "\t\t" $1 " = \"none\""; next }
		{ print }
		END { if (written != n || (preset != "" && !preset_written)) exit 1 }
	' "$settings_backup" >"$SETTINGS_FILE" || {
		echo "$SETTINGS_FILE lacks behavior_profile or bot_slot_N_profile in the BetterBots block;" \
			"change the preset and each slot once in the mod options" >&2
		exit 1
	}
	if [[ -n "$bots" ]]; then
		echo "Bot lineup: $bots (Tertium characters set to none for this run)"
	fi
	if [[ -n "$preset" ]]; then
		echo "Behavior preset: $preset"
	fi
fi

args=(--duration "$duration" --timeout "$timeout")
if [[ "$invulnerable" == true ]]; then
	args+=(--invulnerable)
fi
if [[ -n "$scenarios" ]]; then
	args+=(--set "scenarios=$scenarios" --set "scenario_interval_s=$interval")
fi
if [[ -n "$mods" ]]; then
	args+=(--mods "$mods")
fi

output="$(mktemp)"
status=0
DARKTIDE_DIR="$GAME_DIR" DARKTIDE_LOG_DIR="$LOG_DIR" bash "$DEVKIT_AUTOPILOT" "${args[@]}" | tee "$output" || status=$?

# The devkit runner prints the console log path as its last line.
log="$(awk '/^AUTOPILOT_LOG=/ { path = substr($0, 15) } END { print path }' "$output")"
if [[ -z "$log" ]]; then
	echo "The devkit runner reported no console log; skipping bb-log summary." >&2
	exit "$((status == 0 ? 1 : status))"
fi
echo
BB_LOG_DIR="$(dirname "$log")" "$REPO_DIR/bb-log" summary 0
exit "$status"

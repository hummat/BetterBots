#!/usr/bin/env bash
# Unattended in-game validation run: writes a BetterBots autopilot plan, launches Darktide
# through Steam, waits for the game to quit, then summarizes the new console log.
# The mod side lives in scripts/mods/BetterBots/autopilot.lua.
set -euo pipefail

usage() {
	cat <<'EOF'
Usage: scripts/autopilot.sh [--duration S] [--scenarios a,b] [--interval S] [--invulnerable] [--timeout S] [--load-order first|last] [--bots a,b,c] [--preset P]

  --duration S      seconds in the mission before the game quits (default 600)
  --scenarios a,b   /bb_scenario names to run in order, one per interval (default none)
  --interval S      seconds between scenarios (default 60)
  --invulnerable    make the local player invulnerable (default: mortal, so bots revive you)
  --timeout S       quit after S seconds from launch no matter what (default 1200)
  --load-order X    load BetterBots first or last in mods/mod_load_order.txt for this run,
                    then restore the file (pre-release cold-boot test; default: unchanged)
  --bots a,b,c      BetterBots profiles for bot slots 1..N (keys of DEFAULT_PROFILE_TEMPLATES,
                    e.g. psyker_dome,adamant_charge,adamant_stance) for this run: sets the slot
                    options, sets every Tertium character to none, then restores
                    user_settings.config after the game exits (default: unchanged)
  --preset P        BetterBots behavior preset for this run: testing, aggressive, balanced or
                    conservative (testing fires abilities on most combat signals; default:
                    unchanged)

Mission and difficulty come from the current SoloPlay settings; without --bots, so does
the bot lineup (Tertium characters, then the BetterBots slot options).
EOF
}

GAME_DIR="${DARKTIDE_DIR:-$HOME/.local/share/Steam/steamapps/common/Warhammer 40,000 DARKTIDE}"
LOG_DIR="${BB_LOG_DIR:-$HOME/.local/share/Steam/steamapps/compatdata/1361210/pfx/drive_c/users/steamuser/AppData/Roaming/Fatshark/Darktide/console_logs}"
PLAN_FILE="$GAME_DIR/binaries/betterbots_autopilot.txt"
LOAD_ORDER_FILE="$GAME_DIR/mods/mod_load_order.txt"
SETTINGS_FILE="${BB_SETTINGS_FILE:-$(dirname "$LOG_DIR")/user_settings.config}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

duration=600
scenarios=""
interval=60
invulnerable=false
timeout=1200
load_order=""
load_order_backup=""
bots=""
settings_backup=""
preset=""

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

game_running() {
	pgrep -f 'Darktide\.exe' >/dev/null
}

newest_log() {
	find "$LOG_DIR" -maxdepth 1 -type f -name 'console-*.log' -printf '%T@ %p\n' 2>/dev/null \
		| sort -rn | awk 'NR == 1 { sub(/^[^ ]+ /, ""); print }'
}

if game_running; then
	echo "Darktide is already running; quit it first." >&2
	exit 1
fi

cleanup() {
	rm -f "$PLAN_FILE"
	if [[ -n "$load_order_backup" ]]; then
		cp "$load_order_backup" "$LOAD_ORDER_FILE"
		rm -f "$load_order_backup"
	fi
	if [[ -n "$settings_backup" ]]; then
		cp "$settings_backup" "$SETTINGS_FILE"
		rm -f "$settings_backup"
	fi
}
trap cleanup EXIT

if [[ -n "$load_order" ]]; then
	load_order_backup="$(mktemp)"
	cp "$LOAD_ORDER_FILE" "$load_order_backup"
	# Comments and blank lines stay; BetterBots moves before the first mod or after the last.
	awk -v where="$load_order" '
		/^[[:space:]]*(--|$)/ { print; next }
		$1 == "BetterBots" { next }
		where == "first" && !placed { print "BetterBots"; placed = 1 }
		{ print }
		END { if (!placed) print "BetterBots" }
	' "$load_order_backup" >"$LOAD_ORDER_FILE"
fi
echo "Mod load order: dmf, $(awk '!/^[[:space:]]*(--|$)/ { print $1 }' "$LOAD_ORDER_FILE" | paste -sd, - | sed 's/,/, /g')"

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

printf 'duration_s=%s\nscenarios=%s\nscenario_interval_s=%s\ninvulnerable=%s\ntimeout_s=%s\n' \
	"$duration" "$scenarios" "$interval" "$invulnerable" "$timeout" >"$PLAN_FILE"

previous_log="$(newest_log)"
echo "Launching Darktide (plan: duration=${duration}s scenarios=${scenarios:-none} interval=${interval}s invulnerable=$invulnerable timeout=${timeout}s)"
steam -applaunch 1361210 >/dev/null 2>&1 &

deadline=$((SECONDS + 300))
until [[ "$(newest_log)" != "$previous_log" ]]; do
	if ((SECONDS >= deadline)); then
		echo "No new console log within 300 s; did the game start?" >&2
		exit 1
	fi
	sleep 5
done
log="$(newest_log)"
echo "Console log: $log"

# The mod quits the game at its own timeout; allow 300 s on top for boot and shutdown.
deadline=$((SECONDS + timeout + 300))
until ! game_running; do
	if ((SECONDS >= deadline)); then
		echo "Game still running after $((timeout + 300)) s; killing it." >&2
		pkill -f 'Darktide\.exe' || true
		break
	fi
	sleep 10
done

echo
echo "=== Autopilot lines ==="
awk '/BetterBots autopilot:/ { sub(/^.*BetterBots autopilot: /, substr($0, 1, 12) " "); print }' "$log"
echo
"$REPO_DIR/bb-log" summary 0
echo
echo "=== Cold-boot checks (rehook active | [ERROR] | lua error | CRASH) ==="
grep -E 'rehook active|\[ERROR\]|lua error|CRASH' "$log" || echo "(none)"
grep -q '^\[Log end\]' "$log" && echo "[Log end] present" || echo "[Log end] MISSING"

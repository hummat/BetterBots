#!/usr/bin/env bash
# Unattended in-game validation run with BetterBots: sets the bot lineup, behavior preset and any
# other BetterBots settings for one launch, then hands over to darktide-devkit's tools/autopilot.sh,
# which writes the plan, launches Darktide through Steam, waits for the game to quit and prints the
# autopilot lines and cold-boot checks. BetterBots' scenarios and the skill dashboard capture run
# from scripts/mods/BetterBots/autopilot.lua.
set -euo pipefail

usage() {
	cat <<'EOF'
Usage: scripts/autopilot.sh [--duration S] [--scenarios a,b] [--interval S] [--invulnerable] [--timeout S] [--load-order first|last] [--bots a,b,c] [--preset P] [--bb-set KEY=VALUE]... [--dashboard-at S [--screenshot-dir DIR]] [--mission NAME] [--mission-end X]

  --duration S      seconds in the mission after it settles before the game quits (default 600)
  --scenarios a,b   /bb_scenario names to run in order, one per interval (default none)
  --interval S      seconds between scenarios (default 60)
  --invulnerable    make the local player invulnerable (default: mortal, so bots revive you)
  --timeout S       quit after S seconds from launch no matter what (default 1200)
  --load-order X    load BetterBots first or last for this run; the devkit runner restores
                    mods/mod_load_order.txt afterwards (pre-release cold-boot test; default:
                    installed order)
  --bots a,b,c      BetterBots profiles for bot slots 1..N (keys of DEFAULT_PROFILE_TEMPLATES,
                    e.g. psyker_dome,adamant_charge,adamant_stance, or user_<id> for a custom
                    profile from betterbots_profiles.json) for this run: sets the slot
                    options, sets every Tertium character to none and Tertium4Or5's num_bots to
                    N (at least 3, its minimum), then restores user_settings.config after the
                    game exits (default: unchanged)
  --preset P        BetterBots behavior preset for this run: testing, aggressive, balanced or
                    conservative (testing fires abilities on most combat signals; default:
                    unchanged)
  --bb-set K=V      set the BetterBots option K (a key of M.DEFAULTS in settings.lua) to V for this
                    run, e.g. --bb-set adapt_player_skill_mode=match --bb-set enable_event_log=true;
                    repeatable. V must fit the option's type: true/false, a number, or text
                    (written quoted). The option is added when user_settings.config lacks it;
                    the file is restored after the game exits. Not for options --preset or --bots
                    already set
  --dashboard-at S  open the in-game skill dashboard S seconds after mission settle and close it
                    15 s later (S + 15 must not exceed --duration)
  --screenshot-dir DIR
                    with --dashboard-at: once BetterBots writes betterbots_autopilot_dashboard.txt
                    next to user_settings.config (it does so when it opens the dashboard), capture
                    the screen twice, 5 s apart, with spectacle (KDE) to
                    DIR/skill-dashboard-<time>.png
  --mission NAME    SoloPlay mission for this run: a mission template name from the game's
                    scripts/settings/mission/templates (e.g. km_station or dm_rise, which have
                    decoding objectives); sets choose_mission in the SoloPlay block of
                    user_settings.config, restored after the game exits (default: unchanged)
  --mission-end X   passed to the devkit runner: quit (default), complete, or run_through, which
                    walks the player along the main path doing the objectives

Needs darktide-devkit checked out next to BetterBots (../darktide-devkit); its autopilot mod
is added to the load order for the run when it is not listed. Mission and difficulty come from
the current SoloPlay settings; without --bots, so does the bot lineup (Tertium characters,
then the BetterBots slot options).
EOF
}

die() {
	echo "$1" >&2
	exit 2
}

GAME_DIR="${DARKTIDE_DIR:-$HOME/.local/share/Steam/steamapps/common/Warhammer 40,000 DARKTIDE}"
LOG_DIR="${BB_LOG_DIR:-$HOME/.local/share/Steam/steamapps/compatdata/1361210/pfx/drive_c/users/steamuser/AppData/Roaming/Fatshark/Darktide/console_logs}"
LOAD_ORDER_FILE="$GAME_DIR/mods/mod_load_order.txt"
SETTINGS_FILE="${BB_SETTINGS_FILE:-$(dirname "$LOG_DIR")/user_settings.config}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SETTINGS_LUA="$REPO_DIR/scripts/mods/BetterBots/settings.lua"
DEVKIT_AUTOPILOT="$REPO_DIR/../darktide-devkit/tools/autopilot.sh"
# BetterBots' autopilot.lua writes this file when it opens the dashboard. The console log is no
# use as a trigger: Darktide buffers it, and the "opened" line reached the file minutes late.
DASHBOARD_MARKER="$(dirname "$LOG_DIR")/betterbots_autopilot_dashboard.txt"
DASHBOARD_OPEN_S=15

duration=600
scenarios=""
interval=60
invulnerable=false
timeout=1200
load_order=""
bots=""
settings_backup=""
preset=""
bb_sets=()
dashboard_at=""
screenshot_dir=""
output=""
run_dir=""
mission=""
mission_end=""
MISSION_TEMPLATES_DIR="${DARKTIDE_SOURCE_DIR:-$REPO_DIR/../Darktide-Source-Code}/scripts/settings/mission/templates"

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
	--bb-set) bb_sets+=("$2"); shift 2 ;;
	--dashboard-at) dashboard_at="$2"; shift 2 ;;
	--screenshot-dir) screenshot_dir="$2"; shift 2 ;;
	--mission) mission="$2"; shift 2 ;;
	--mission-end) mission_end="$2"; shift 2 ;;
	-h | --help) usage; exit 0 ;;
	*) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
	esac
done

[[ "$duration" =~ ^[0-9]+$ ]] || die "--duration takes whole seconds"
[[ "$timeout" =~ ^[0-9]+$ ]] || die "--timeout takes whole seconds"

case "$load_order" in
"" | first | last) ;;
*) echo "--load-order takes first or last" >&2; exit 2 ;;
esac

case "$preset" in
"" | testing | aggressive | balanced | conservative) ;;
*) echo "--preset takes testing, aggressive, balanced or conservative" >&2; exit 2 ;;
esac

case "$mission_end" in
"" | quit | complete | run_through) ;;
*) die "--mission-end takes quit, complete or run_through" ;;
esac

# SoloPlay silently falls back to its first mission for an unknown name, so check the name
# against the mission templates (one "\t<name> = {" entry per mission) first.
if [[ -n "$mission" ]]; then
	[[ "$mission" =~ ^[a-z0-9_]+$ ]] || die "--mission takes a mission template name such as km_station"
	[[ -d "$MISSION_TEMPLATES_DIR" ]] ||
		die "--mission needs the decompiled game source at $MISSION_TEMPLATES_DIR (set DARKTIDE_SOURCE_DIR)"
	awk -v key="$mission" '$0 == "\t" key " = {" { found = 1 } END { exit !found }' "$MISSION_TEMPLATES_DIR"/*.lua ||
		die "--mission: no mission template '$mission' in $MISSION_TEMPLATES_DIR"
fi

if [[ -n "$bots" ]]; then
	IFS=, read -ra bot_list <<<"$bots"
	if ((${#bot_list[@]} > 5)); then
		echo "--bots takes at most 5 profiles" >&2
		exit 2
	fi
	# Tertium4Or5 spawns num_bots bots (its slider runs from 3); a 4th or 5th profile needs it raised.
	tertium_bots=$((${#bot_list[@]} > 3 ? ${#bot_list[@]} : 3))
	for bot in "${bot_list[@]}"; do
		# user_<id> keys name custom profiles from betterbots_profiles.json; BetterBots checks
		# those at load and warns on an unknown id.
		[[ "$bot" =~ ^user_[A-Za-z0-9_]+$ ]] && continue
		if ! awk -v key="T.$bot" '$1 == key && $2 == "=" && $3 == "{" && /^\t[^\t]/ { found = 1 } END { exit !found }' \
			"$REPO_DIR"/scripts/mods/BetterBots/bot_profile_templates_*.lua; then
			echo "--bots: unknown profile '$bot' (see DEFAULT_PROFILE_TEMPLATES in bot_profile_templates.lua)" >&2
			exit 2
		fi
	done
fi

# One "key = value" line per --bb-set, in the form user_settings.config stores it.
bb_lines=""
if ((${#bb_sets[@]} > 0)); then
	# "<setting id> <boolean|number|string|table|other>" for each M.DEFAULTS entry.
	setting_types="$(awk '
		/^M\.DEFAULTS = \{$/ { inside = 1; next }
		inside && /^\}/ { exit }
		inside && match($0, /^\t[A-Za-z0-9_]+ = /) {
			value = substr($0, RLENGTH + 1)
			if (value ~ /^"/) type = "string"
			else if (value ~ /^\{/) type = "table"
			else if (value ~ /^(true|false),/) type = "boolean"
			else if (value ~ /^-?[0-9.]+,/) type = "number"
			else type = "other"
			print $1, type
		}
	' "$SETTINGS_LUA")"
	[[ -n "$setting_types" ]] || die "found no M.DEFAULTS table in $SETTINGS_LUA"
	unquotable='["\\]'
	bb_keys=" "
	for entry in "${bb_sets[@]}"; do
		key="${entry%%=*}"
		value="${entry#*=}"
		[[ "$entry" == *=* && -n "$key" ]] || die "--bb-set takes KEY=VALUE: '$entry'"
		type="$(awk -v key="$key" '$1 == key { print $2 }' <<<"$setting_types")"
		[[ -n "$type" ]] || die "--bb-set: unknown setting '$key' (not a key of M.DEFAULTS in scripts/mods/BetterBots/settings.lua)"
		[[ "$bb_keys" != *" $key "* ]] || die "--bb-set: '$key' given twice"
		[[ "$key" != behavior_profile || -z "$preset" ]] || die "--bb-set behavior_profile conflicts with --preset; use one"
		[[ ! ("$key" =~ ^bot_slot_[0-9]+_profile$ && -n "$bots") ]] || die "--bb-set $key conflicts with --bots; use one"
		case "$type" in
		boolean) [[ "$value" == true || "$value" == false ]] || die "--bb-set $key takes true or false, not '$value'" ;;
		number) [[ "$value" =~ ^-?[0-9]+(\.[0-9]+)?$ ]] || die "--bb-set $key takes a number, not '$value'" ;;
		string)
			[[ ! "$value" =~ $unquotable && "$value" != *$'\n'* ]] ||
				die "--bb-set $key: the value must not contain quotes, backslashes or newlines"
			value="\"$value\""
			;;
		*) die "--bb-set cannot set $key (its default in settings.lua is a $type value, e.g. a keybind)" ;;
		esac
		bb_keys+="$key "
		bb_lines+="$key = $value"$'\n'
	done
fi

if [[ -n "$dashboard_at" ]]; then
	[[ "$dashboard_at" =~ ^[0-9]+$ ]] || die "--dashboard-at takes whole seconds after mission settle"
	((dashboard_at + DASHBOARD_OPEN_S <= duration)) ||
		die "--dashboard-at $dashboard_at: the dashboard stays open ${DASHBOARD_OPEN_S} s, so it needs --duration of at least $((dashboard_at + DASHBOARD_OPEN_S))"
fi
if [[ -n "$screenshot_dir" ]]; then
	[[ -n "$dashboard_at" ]] || die "--screenshot-dir needs --dashboard-at"
	command -v spectacle >/dev/null || die "--screenshot-dir needs spectacle (KDE) on PATH"
	mkdir -p "$screenshot_dir"
	screenshot_dir="$(cd "$screenshot_dir" && pwd)"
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
# A line is one mod name, which may contain spaces ("Lantern of the Omnissiah").
mods="$(awk -v where="$load_order" '
	/^[[:space:]]*(--|$)/ { next }
	{ name = $0; sub(/^[[:space:]]+/, "", name); sub(/[[:space:]]+$/, "", name) }
	where != "" && name == "BetterBots" { next }
	{ list[++n] = name; if (name == "autopilot") has_autopilot = 1 }
	END {
		if (!has_autopilot) list[++n] = "autopilot"
		out = where == "first" ? "BetterBots" : ""
		for (i = 1; i <= n; i++) out = out (out == "" ? "" : ",") list[i]
		if (where == "last") out = out ",BetterBots"
		if (where != "" || !has_autopilot) print out
	}
' "$LOAD_ORDER_FILE")"

# shellcheck disable=SC2329 # invoked by the EXIT trap
cleanup() {
	rm -f "$output"
	if [[ -n "$settings_backup" ]]; then
		cp "$settings_backup" "$SETTINGS_FILE"
		rm -f "$settings_backup"
	fi
	if [[ -n "$run_dir" ]]; then
		if [[ -s "$run_dir/watcher.pid" ]]; then
			kill "$(<"$run_dir/watcher.pid")" 2>/dev/null || true
		fi
		rm -rf "$run_dir"
	fi
}
trap cleanup EXIT

if [[ -n "$bots" || -n "$preset" || -n "$bb_lines" || -n "$mission" ]]; then
	settings_backup="$(mktemp)"
	cp "$SETTINGS_FILE" "$settings_backup"
	# Rewrites behavior_profile, bot_slot_<N>_profile and the --bb-set options inside the
	# BetterBots block (--bb-set options it lacks go in before the block's closing brace) and
	# character_<N> inside any Tertium block, so Tertium passes vanilla bots through for
	# BetterBots to replace, plus num_bots in the Tertium4Or5 block (added when missing).
	# With --mission, choose_mission in the SoloPlay block (added when missing).
	# Exit 3: no BetterBots block; exit 4: no SoloPlay block; exit 1: preset or slot lines missing.
	rewrite_status=0
	BB_SETS="$bb_lines" awk -v bots="$bots" -v preset="$preset" -v num_bots="${tertium_bots:-}" -v mission="$mission" '
		BEGIN {
			n = bots == "" ? 0 : split(bots, b, ",")
			m = split(ENVIRON["BB_SETS"], set_lines, "\n")
			for (i = 1; i <= m; i++) {
				if (set_lines[i] == "") continue
				key = set_lines[i]
				sub(/ = .*$/, "", key)
				set_line[key] = set_lines[i]
				set_order[++set_count] = key
			}
		}
		/^\t[A-Za-z0-9_]+ = \{$/ { block = $1; num_bots_written = 0 }
		block == "BetterBots" && /^\t\t[^\t]/ && ($1 in set_line) {
			print "\t\t" set_line[$1]
			set_written[$1] = 1
			next
		}
		block == "BetterBots" && /^\t\}$/ {
			betterbots_seen = 1
			for (i = 1; i <= set_count; i++) {
				if (!(set_order[i] in set_written)) print "\t\t" set_line[set_order[i]]
			}
		}
		n > 0 && block == "Tertium4Or5" && /^\t\}$/ && !num_bots_written { print "\t\tnum_bots = " num_bots }
		mission != "" && block == "SoloPlay" && $1 == "choose_mission" {
			print "\t\tchoose_mission = \"" mission "\""
			mission_written = 1
			next
		}
		mission != "" && block == "SoloPlay" && /^\t\}$/ && !mission_written {
			print "\t\tchoose_mission = \"" mission "\""
			mission_written = 1
		}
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
		n > 0 && block == "Tertium4Or5" && $1 == "num_bots" { print "\t\tnum_bots = " num_bots; num_bots_written = 1; next }
		{ print }
		END {
			if (set_count > 0 && !betterbots_seen) exit 3
			if (mission != "" && !mission_written) exit 4
			if (written != n || (preset != "" && !preset_written)) exit 1
		}
	' "$settings_backup" >"$SETTINGS_FILE" || rewrite_status=$?
	case "$rewrite_status" in
	0) ;;
	3)
		echo "$SETTINGS_FILE has no BetterBots block; change any BetterBots option once in the mod options" >&2
		exit 1
		;;
	4)
		echo "$SETTINGS_FILE has no SoloPlay block; pick a mission once in SoloPlay's menu" >&2
		exit 1
		;;
	*)
		echo "$SETTINGS_FILE lacks behavior_profile or bot_slot_N_profile in the BetterBots block;" \
			"change the preset and each slot once in the mod options" >&2
		exit 1
		;;
	esac
	if [[ -n "$bots" ]]; then
		echo "Bot lineup: $bots (Tertium characters set to none and Tertium4Or5 num_bots to $tertium_bots for this run)"
	fi
	if [[ -n "$preset" ]]; then
		echo "Behavior preset: $preset"
	fi
	if [[ -n "$bb_lines" ]]; then
		echo "BetterBots settings for this run: ${bb_sets[*]}"
	fi
	if [[ -n "$mission" ]]; then
		echo "SoloPlay mission: $mission"
	fi
fi

# Runs in the background, started by the devkit runner's --on-start once Darktide.exe runs
# (AUTOPILOT_GAME_PID is set there). Waits for the dashboard marker file to be written after the
# launch marker, then takes two full-screen captures 5 s apart. Gives up when the game exits or
# after limit_s seconds.
# shellcheck disable=SC2329 # invoked by the runner's --on-start hook
dashboard_watcher() {
	local marker="$1" shot_dir="$2" limit_s="$3" dashboard_marker="$4"
	local shot n start=$SECONDS
	while kill -0 "$AUTOPILOT_GAME_PID" 2>/dev/null && ((SECONDS - start < limit_s)); do
		if [[ "$dashboard_marker" -nt "$marker" ]]; then
			# Give the view a moment to draw before the first capture.
			sleep 2
			for n in 1 2; do
				shot="$shot_dir/skill-dashboard-$(date +%Y%m%d-%H%M%S).png"
				if spectacle -b -n -f -o "$shot"; then
					echo "Dashboard screenshot: $shot"
				else
					echo "spectacle failed to capture $shot"
				fi
				((n == 2)) || sleep 5
			done
			return 0
		fi
		sleep 1
	done
	echo "$dashboard_marker was not written before the game exited or ${limit_s} s passed; no dashboard screenshots"
}

args=(--duration "$duration" --timeout "$timeout")
if [[ "$invulnerable" == true ]]; then
	args+=(--invulnerable)
fi
if [[ -n "$mission_end" ]]; then
	args+=(--mission-end "$mission_end")
fi
if [[ -n "$scenarios" ]]; then
	args+=(--set "scenarios=$scenarios" --set "scenario_interval_s=$interval")
fi
if [[ -n "$dashboard_at" ]]; then
	args+=(--set "skill_dashboard_at_s=$dashboard_at")
fi
if [[ -n "$mods" ]]; then
	args+=(--mods "$mods")
fi

run_dir="$(mktemp -d)"
if [[ -n "$screenshot_dir" ]]; then
	# The runner starts the watcher through bash -c, which inherits the exported function. Its
	# output goes to stderr so it does not hold the tee pipe below open; its pid lets cleanup stop
	# it. The runner kills the game at --timeout + 300 s, so the watcher never needs longer.
	export -f dashboard_watcher
	printf -v on_start 'dashboard_watcher %q %q %q %q </dev/null >&2 & echo $! >%q' \
		"$run_dir/launch" "$screenshot_dir" "$((timeout + 300))" "$DASHBOARD_MARKER" \
		"$run_dir/watcher.pid"
	args+=(--on-start "$on_start")
fi
touch "$run_dir/launch"

output="$(mktemp)"
status=0
DARKTIDE_DIR="$GAME_DIR" DARKTIDE_LOG_DIR="$LOG_DIR" bash "$DEVKIT_AUTOPILOT" "${args[@]}" | tee "$output" || status=$?

if [[ -n "$screenshot_dir" ]]; then
	echo
	echo "=== Skill dashboard screenshots ==="
	find "$screenshot_dir" -maxdepth 1 -type f -name 'skill-dashboard-*.png' -newer "$run_dir/launch" | sort | grep . ||
		echo "(none)"
fi

# The devkit runner prints the console log path as its last line.
log="$(awk '/^AUTOPILOT_LOG=/ { path = substr($0, 15) } END { print path }' "$output")"
if [[ -z "$log" ]]; then
	echo "The devkit runner reported no console log; skipping bb-log summary." >&2
	exit "$((status == 0 ? 1 : status))"
fi
echo
BB_LOG_DIR="$(dirname "$log")" "$REPO_DIR/bb-log" summary 0
exit "$status"

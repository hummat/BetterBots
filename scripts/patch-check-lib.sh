# shellcheck shell=bash
# Check helpers for scripts/patch-check.sh, which sources this file after it sets
# REPO_ROOT, DECOMPILE_ROOT and errors.

err() {
	echo "ERROR: $*" >&2
	errors=$((errors + 1))
}

ok() {
	echo "  ok:  $*"
}

check_anchor() {
	local relative_file="$1"
	local anchor="$2"
	local label="$3"
	local file="$DECOMPILE_ROOT/$relative_file"
	local match

	if [[ ! -f "$file" ]]; then
		err "$label missing file: $relative_file"
		return
	fi

	match=$(rg -nF -m 1 "$anchor" "$file" 2>/dev/null || true)
	if [[ -z "$match" ]]; then
		err "$label missing anchor in $relative_file: $anchor"
		return
	fi

	ok "$label -> ${match%%:*}:${match#*:}"
}

# Multi-line regex variant for anchors that need to span lines (e.g. pinning a
# specific cooldown value to its enclosing ability block when the value alone is
# not unique within the file).
check_anchor_multiline() {
	local relative_file="$1"
	local anchor="$2"
	local label="$3"
	local file="$DECOMPILE_ROOT/$relative_file"
	local match

	if [[ ! -f "$file" ]]; then
		err "$label missing file: $relative_file"
		return
	fi

	match=$(rg -nU -m 1 "$anchor" "$file" 2>/dev/null || true)
	if [[ -z "$match" ]]; then
		err "$label missing multiline anchor in $relative_file: $anchor"
		return
	fi

	ok "$label -> ${match%%:*}:${match#*:}"
}

# Count an engine call surface when new call sites require manual compatibility
# review, even if the existing pinned call sites remain unchanged.
check_anchor_count() {
	local relative_path="$1"
	local anchor="$2"
	local expected_count="$3"
	local label="$4"
	local path="$DECOMPILE_ROOT/$relative_path"
	local actual_count

	if [[ ! -e "$path" ]]; then
		err "$label missing path: $relative_path"
		return
	fi

	actual_count=$({ rg -nF -- "$anchor" "$path" 2>/dev/null || true; } | wc -l)

	if ((actual_count != expected_count)); then
		err "$label expected $expected_count anchor(s) in $relative_path, found $actual_count: $anchor"
		return
	fi

	ok "$label -> $actual_count call sites"
}

check_special_rule_strings() {
	# BetterBots checks special rules by name, e.g. engagement_leash.lua's
	# `talent_ext:has_special_rule(rule_name)` over ALWAYS_COHERENCY_RULES. If
	# Fatshark renames a rule, the check silently returns false and the bot loses
	# the branch with no test signal, so every such name must still appear in
	# decompiled `scripts/settings/`. Talent names get the stricter on-a-tree
	# check in scripts/profile_template_check.lua.
	local tmp_file missing_count=0 total

	tmp_file="$(mktemp)"
	# Scoped to archetype-prefixed names to avoid unrelated string constants.
	grep -hoE '"(adamant|broker|cryptic|dauntless|ogryn|psyker|veteran|zealot)_[a-z0-9_]+"' \
		"$REPO_ROOT"/scripts/mods/BetterBots/engagement_leash.lua 2>/dev/null \
		| sed -E 's/"([^"]+)"/\1/' | sort -u > "$tmp_file"
	total=$(wc -l < "$tmp_file")

	while IFS= read -r name; do
		if ! rg -lF "$name" "$DECOMPILE_ROOT/scripts/settings/" >/dev/null 2>&1; then
			err "special_rule string not found in decompiled source: $name"
			missing_count=$((missing_count + 1))
		fi
	done < "$tmp_file"

	if ((missing_count == 0)); then
		ok "special_rule string inventory -> $total strings verified"
	fi

	rm -f "$tmp_file"
}

check_engine_module_paths() {
	local tmp_file path missing_count=0

	tmp_file="$(mktemp)"

	awk '
		{
			line = $0
			while (match(line, /"scripts\/[^"]+"/)) {
				path = substr(line, RSTART + 1, RLENGTH - 2)
				if (path !~ /^scripts\/mods\/BetterBots\//) {
					print path
				}
				line = substr(line, RSTART + RLENGTH)
			}
		}
	' "$REPO_ROOT"/scripts/mods/BetterBots/*.lua | sort -u > "$tmp_file"

	while IFS= read -r path; do
		if [[ ! -f "$DECOMPILE_ROOT/$path.lua" ]]; then
			err "engine module path missing: $path.lua"
			missing_count=$((missing_count + 1))
		fi
	done < "$tmp_file"

	if ((missing_count == 0)); then
		ok "engine module path inventory -> $(wc -l < "$tmp_file") paths"
	fi

	rm -f "$tmp_file"
}

# Direct engine-extension calls and private-field reads in production code, the
# member allowlists of the audited mock builders in tests/test_helper.lua, queued
# inputs, and the existence of every engine function BetterBots hooks or wraps.
# Hand-written anchors below pin signatures, bodies, and other engine facts.
check_engine_api_usage() {
	local lua_bin output status line reported=0

	lua_bin="$(command -v luajit || command -v lua || true)"
	if [[ -z "$lua_bin" ]]; then
		err "engine API usage check needs LuaJIT (or another Lua) in PATH"
		return
	fi

	status=0
	output=$("$lua_bin" "$REPO_ROOT/scripts/engine_api_check.lua" "$REPO_ROOT" "$DECOMPILE_ROOT" 2>&1) || status=$?

	while IFS= read -r line; do
		if [[ "$line" == ERROR:\ * ]]; then
			err "${line#ERROR: }"
			reported=$((reported + 1))
		elif [[ -n "$line" ]]; then
			echo "$line"
		fi
	done <<< "$output"

	# The checker exits 1 when it reports contract errors, but an uncaught Lua error
	# or syntax error also exits 1; without ERROR lines that is a crash, not a pass.
	if ((status != 0 && (status != 1 || reported == 0))); then
		err "engine API usage check crashed (exit $status)"
	fi
}

check_minion_attack_damage_hooks() {
	local minion_file="$DECOMPILE_ROOT/scripts/utilities/minion_attack.lua"
	local hooks_file="$REPO_ROOT/scripts/mods/BetterBots/bot_compensation.lua"
	local tmp_dir expected_file declared_file missing extra

	if [[ ! -f "$minion_file" ]]; then
		err "bot compensation MinionAttack coverage missing file: scripts/utilities/minion_attack.lua"
		return
	fi

	if [[ ! -f "$hooks_file" ]]; then
		err "bot compensation hook table missing file: scripts/mods/BetterBots/bot_compensation.lua"
		return
	fi

	tmp_dir="$(mktemp -d)"
	expected_file="$tmp_dir/expected"
	declared_file="$tmp_dir/declared"

	awk '
		/^MinionAttack\.[[:alnum:]_]+[[:space:]]*=[[:space:]]*function/ {
			if (in_func && reaches_modifier) {
				print name
			}

			in_func = 1
			reaches_modifier = 0
			name = $0
			sub(/^MinionAttack\./, "", name)
			sub(/[[:space:]]*=.*/, "", name)
		}

		in_func && /^((local[[:space:]]+)?function)[[:space:]]+[[:alnum:]_]+/ {
			if (reaches_modifier) {
				print name
			}

			in_func = 0
			reaches_modifier = 0
			name = ""
			next
		}

		in_func && /^end$/ {
			if (reaches_modifier) {
				print name
			}

			in_func = 0
			reaches_modifier = 0
			name = ""
			next
		}

		in_func && (/bot_power_level_modifier/ || /_melee_hit/ || (name == "melee" && /_melee_with_/)) {
			reaches_modifier = 1
		}

		END {
			if (in_func && reaches_modifier) {
				print name
			}
		}
	' "$minion_file" | sort -u > "$expected_file"

	awk '
		/local MINION_ATTACK_DAMAGE_HOOKS[[:space:]]*=/ {
			in_hooks = 1
			next
		}

		in_hooks && /^}/ {
			exit
		}

		in_hooks && /method[[:space:]]*=[[:space:]]*"/ {
			line = $0
			sub(/.*method[[:space:]]*=[[:space:]]*"/, "", line)
			sub(/".*/, "", line)
			print line
		}
	' "$hooks_file" | sort -u > "$declared_file"

	missing="$(comm -23 "$expected_file" "$declared_file" || true)"
	extra="$(comm -13 "$expected_file" "$declared_file" || true)"

	if [[ -n "$missing" ]]; then
		err "bot compensation missing MinionAttack hook(s): ${missing//$'\n'/, }"
	fi

	if [[ -n "$extra" ]]; then
		err "bot compensation declares stale MinionAttack hook(s): ${extra//$'\n'/, }"
	fi

	if [[ -z "$missing" && -z "$extra" ]]; then
		ok "bot compensation MinionAttack damage hooks -> $(paste -sd, "$declared_file")"
	fi

	rm -rf "$tmp_dir"
}

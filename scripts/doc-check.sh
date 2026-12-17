#!/usr/bin/env bash
# Verify documentation claims against code and GitHub issue state.
# Catches stale heuristic function counts and closed-but-listed-open issues.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

errors=0
warnings=0

err()  { echo "ERROR: $*" >&2; errors=$((errors + 1)); }
warn() { echo "WARN:  $*" >&2; warnings=$((warnings + 1)); }
ok()   { echo "  ok:  $*"; }

# ── 1. Heuristic function count ──────────────────────────────────────────────

actual_heuristic_count=$(grep -hc '^local function _can_activate_' scripts/mods/BetterBots/heuristics_*.lua | awk '{ total += $1 } END { print total + 0 }')

for f in AGENTS.md docs/dev/debugging.md; do
  # Match lines like "18 per-template heuristic functions" or "18 `_can_activate_*` heuristic functions"
  while IFS= read -r match; do
    claimed=$(echo "$match" | grep -oP '\b\d+(?=\s+(per-template\s+)?heuristic\s+function)')
    if [[ -n "$claimed" && "$claimed" != "$actual_heuristic_count" ]]; then
      err "$f claims $claimed heuristic functions, code has $actual_heuristic_count"
    fi
  done < <(grep -nP '\d+\s+(per-template\s+)?heuristic\s+function' "$f" 2>/dev/null || true)
done

ok "heuristic function count: $actual_heuristic_count"

# ── 2. GitHub issue state vs docs ────────────────────────────────────────────

# NOTE: In CI, ensure GH_TOKEN or GITHUB_TOKEN is exported for issue state checks.
if command -v gh >/dev/null 2>&1 && gh auth status -h github.com >/dev/null 2>&1; then
  closed_issues=$(gh issue list --state closed --limit 100 --json number --jq '.[].number' 2>/dev/null || true)

  if [[ -n "$closed_issues" ]]; then
    # Only check lines in active-work sections (tables with issue numbers as task items)
    # Pattern: "| <number> |" at start of table row — these are the P1/P2/P3 task tables
    for doc in docs/dev/roadmap.md docs/dev/status.md; do
      [ -f "$doc" ] || continue
      while IFS= read -r num; do
        # Match table rows where the issue number is the task ID column
        # Require issue number >= 4 to skip tier numbers (1/2/3) in status tables
        [[ "$num" -lt 4 ]] && continue
        matches=$(grep -nP "^\|\s*${num}\s*\|" "$doc" 2>/dev/null || true)
        while IFS= read -r line; do
          [[ -z "$line" ]] && continue
          if grep -qiP '~~|shipped|closed|\bDone\b' <<< "$line"; then
            continue
          fi
          warn "$doc lists closed issue #$num as active task: $line"
        done <<< "$matches"
      done <<< "$closed_issues"
    done

    # Also check "Next Steps" / "Known Blockers" sections for closed issue references
    doc="docs/dev/status.md"
    if [ -f "$doc" ]; then
      in_next_steps=false
      while IFS= read -r line; do
        if grep -qiP '^##\s*Next\s*Steps|^##\s*Known\s*Blockers' <<< "$line"; then
          in_next_steps=true
          continue
        fi
        if grep -qP '^##' <<< "$line"; then
          in_next_steps=false
          continue
        fi
        if $in_next_steps; then
          while IFS= read -r num; do
            if grep -qP "\(#${num}\)|#${num}\b" <<< "$line"; then
              if ! grep -qiP '~~|closed|\bDone\b' <<< "$line"; then
                warn "$doc lists closed issue #$num in active section: $line"
              fi
            fi
          done <<< "$closed_issues"
        fi
      done < "$doc"
    fi
  fi

  ok "GitHub issue state cross-check done"
else
  echo " info: gh CLI not available or not authenticated — skipping issue state checks"
fi

# ── 3. Module inventory parity ───────────────────────────────────────────────

# Every *.lua file under scripts/mods/BetterBots/ must be mentioned by basename
# in both docs/dev/development.md (repo layout block) and AGENTS.md (mod file
# structure block). Catches the drift where new modules ship without being
# listed in the developer docs.

actual_module_count=$(find scripts/mods/BetterBots -maxdepth 1 -name '*.lua' | wc -l | tr -d ' ')

missing_in_devdoc=()
missing_in_agents=()
for module_file in scripts/mods/BetterBots/*.lua; do
  base=$(basename "$module_file")
  grep -qF "$base" docs/dev/development.md || missing_in_devdoc+=("$base")
  grep -qF "$base" AGENTS.md  || missing_in_agents+=("$base")
done
if ((${#missing_in_devdoc[@]} > 0)); then
  err "docs/dev/development.md repo layout missing modules: ${missing_in_devdoc[*]}"
fi
if ((${#missing_in_agents[@]} > 0)); then
  err "AGENTS.md mod file structure missing modules: ${missing_in_agents[*]}"
fi

ok "module inventory: $actual_module_count files (parity verified across docs/dev/development.md + AGENTS)"

# ── 4. Test spec inventory parity ────────────────────────────────────────────

# Every tests/*_spec.lua file must be mentioned in AGENTS.md (the test list).

missing_specs=()
for spec_file in tests/*_spec.lua; do
  [ -f "$spec_file" ] || continue
  base=$(basename "$spec_file")
  grep -qF "$base" AGENTS.md || missing_specs+=("$base")
done
if ((${#missing_specs[@]} > 0)); then
  err "AGENTS.md test list missing specs: ${missing_specs[*]}"
fi

actual_spec_count=$(find tests -maxdepth 1 -name '*_spec.lua' | wc -l | tr -d ' ')
ok "test spec inventory: $actual_spec_count files (parity verified in AGENTS)"

# ── 5. Audited mock helper enforcement ───────────────────────────────────────

# Current hard enforcement is scoped to audited ScriptUnit extension families.
# Specs must route these through tests/test_helper.lua builders rather than
# ad-hoc table literals. This catches regressions where impossible engine APIs
# get reintroduced into the suite.

# Shared setup split out of large specs (tests/<module>_helper.lua and
# tests/<module>_harness.lua) is held to the same rules; tests/test_helper.lua
# is the builder module itself.
audited_test_files=(tests/*_spec.lua)
for helper_file in tests/*_helper.lua tests/*_harness.lua; do
  [[ "$helper_file" == tests/test_helper.lua ]] || audited_test_files+=("$helper_file")
done

audited_extension_regex='unit_data_system|locomotion_system|ability_system|action_input_system|input_system|perception_system|smart_tag_system|companion_spawner_system|coherency_system|talent_system|buff_system|behavior_system'

direct_assignment_matches=$(rg -nP "\b(${audited_extension_regex})\s*=\s*\{" "${audited_test_files[@]}" 2>/dev/null || true)
if [[ -n "$direct_assignment_matches" ]]; then
  err "audited ScriptUnit extension mocks must use tests/test_helper.lua builders, found ad-hoc table literals:
$direct_assignment_matches"
fi

direct_return_matches=$(rg -nUP "has_extension\\s*=\\s*function[\\s\\S]{0,220}\"(${audited_extension_regex})\"[^\\n]*then\\s*\\n\\s*return\\s*\\{" "${audited_test_files[@]}" 2>/dev/null || true)
if [[ -n "$direct_return_matches" ]]; then
  err "audited ScriptUnit.has_extension mocks must not return raw table literals for audited systems:
$direct_return_matches"
fi

extension_return_matches=$(rg -nUP "extension\\s*=\\s*function[\\s\\S]{0,220}\"(${audited_extension_regex})\"[^\\n]*then\\s*\\n\\s*return\\s*\\{" "${audited_test_files[@]}" 2>/dev/null || true)
if [[ -n "$extension_return_matches" ]]; then
  err "audited ScriptUnit.extension mocks must not return raw table literals for audited systems:
$extension_return_matches"
fi

bare_unit_data_return_matches=$(rg -nUP "has_extension\\s*=\\s*function[^\\n]*\\n\\s*return\\s*\\{[\\s\\S]{0,160}(read_component\\s*=\\s*function|breed\\s*=\\s*function|faction_name\\s*=\\s*function|is_companion\\s*=\\s*function|breed_name\\s*=\\s*function)" "${audited_test_files[@]}" 2>/dev/null || true)
if [[ -n "$bare_unit_data_return_matches" ]]; then
  err "bare ScriptUnit.has_extension mocks for unit_data-style APIs must use tests/test_helper.lua builders:
$bare_unit_data_return_matches"
fi

ok "audited ScriptUnit extension mocks route through shared builders"

# ── 5b. Manager-system doubles ───────────────────────────────────────────────

audited_manager_regex='side_system|liquid_area_system|group_system'

manager_ad_hoc_matches=$(rg -nUP ":system\\(\"(${audited_manager_regex})\"\\)[^\\n]*\\n\\s*return\\s*\\{" "${audited_test_files[@]}" 2>/dev/null || true)
manager_variable_matches=$(rg -nP "\\b[[:alnum:]_]*(${audited_manager_regex})[[:alnum:]_]*\\s*=\\s*\\{" "${audited_test_files[@]}" 2>/dev/null || true)
manager_dynamic_return_matches=$(rg -nUP "(name|system_name)\\s*==\\s*\"(${audited_manager_regex})\"[\\s\\S]{0,220}return\\s*\\{" "${audited_test_files[@]}" 2>/dev/null || true)
manager_inverted_return_matches=$(rg -nUP "(name|system_name)\\s*~=\\s*\"(${audited_manager_regex})\"[\\s\\S]{0,220}return\\s*\\{" "${audited_test_files[@]}" 2>/dev/null || true)

manager_matches=""
if [[ -n "$manager_ad_hoc_matches" ]]; then
  manager_matches="$manager_ad_hoc_matches"
fi
if [[ -n "$manager_variable_matches" ]]; then
  if [[ -n "$manager_matches" ]]; then
    manager_matches+=$'\n'
  fi
  manager_matches+="$manager_variable_matches"
fi
if [[ -n "$manager_dynamic_return_matches" ]]; then
  if [[ -n "$manager_matches" ]]; then
    manager_matches+=$'\n'
  fi
  manager_matches+="$manager_dynamic_return_matches"
fi
if [[ -n "$manager_inverted_return_matches" ]]; then
  if [[ -n "$manager_matches" ]]; then
    manager_matches+=$'\n'
  fi
  manager_matches+="$manager_inverted_return_matches"
fi

if [[ -n "$manager_matches" ]]; then
  err "audited Managers.state.extension:system(...) doubles must use tests/test_helper.lua builders:
$manager_matches"
fi

ok "audited manager-system doubles route through shared builders"

# The Side API has valid_human_units and valid_player_units, but no
# valid_bot_units. Keep this explicit because a previous test double invented
# the field and masked dead production logic.
valid_bot_units_matches=$(rg -n "valid_bot_units" scripts/mods/BetterBots tests 2>/dev/null || true)
if [[ -n "$valid_bot_units_matches" ]]; then
  err "Side.valid_bot_units does not exist in Darktide; use BotGroup._bot_data for bot peers:
$valid_bot_units_matches"
fi
ok "no hallucinated Side.valid_bot_units field"

# ── 7. Profile authoring reference generator ────────────────────────────────

if command -v python3 >/dev/null 2>&1; then
  python3 scripts/profile-authoring-reference.py --self-test
  ok "profile authoring reference generator self-test"
else
  err "python3 is required for scripts/profile-authoring-reference.py self-test"
fi

# ── 8. Summary ───────────────────────────────────────────────────────────────

echo ""
if ((errors > 0)); then
  echo "doc-check: $errors error(s), $warnings warning(s)"
  exit 1
elif ((warnings > 0)); then
  echo "doc-check: $warnings warning(s), 0 errors"
  exit 1
else
  echo "doc-check: all checks passed"
  exit 0
fi

#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DECOMPILE_ROOT="${DECOMPILE_ROOT:-$REPO_ROOT/../Darktide-Source-Code}"
REFRESH=false
errors=0

if ! command -v rg >/dev/null 2>&1; then
	echo "ERROR: ripgrep (rg) is required by patch-check but was not found in PATH." >&2
	echo "       On Debian/Ubuntu: sudo apt-get install ripgrep" >&2
	exit 2
fi

usage() {
	cat <<'EOF'
Usage:
  scripts/patch-check.sh [--refresh]

Checks the decompiled Darktide source for the engine anchors BetterBots depends on.

Options:
  --refresh   Run 'git pull --ff-only' in the decompile repo before checking.

Environment:
  DECOMPILE_ROOT   Override the decompiled source checkout path.
EOF
}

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

while (($# > 0)); do
	case "$1" in
		--refresh)
			REFRESH=true
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			echo "Unknown argument: $1" >&2
			usage >&2
			exit 2
			;;
	esac
	shift
done

if [[ ! -d "$DECOMPILE_ROOT/.git" ]]; then
	echo "Missing decompiled source checkout: $DECOMPILE_ROOT" >&2
	echo "Clone it with:" >&2
	echo "  gh repo clone Aussiemon/Darktide-Source-Code \"$DECOMPILE_ROOT\" -- --depth 1" >&2
	exit 2
fi

if $REFRESH; then
	echo "Refreshing decompiled source..."
	git -C "$DECOMPILE_ROOT" pull --ff-only
fi

echo "Using decompiled source: $(git -C "$DECOMPILE_ROOT" log -1 --format='%h %s')"

check_engine_module_paths

check_special_rule_strings

check_engine_api_usage

check_anchor \
	"scripts/extension_systems/ability/player_unit_ability_extension.lua" \
	"PlayerUnitAbilityExtension.consume_ability_usage_cost = function (self, ability_type, optional_usage_cost_override" \
	"ability usage-cost hook"
check_anchor \
	"scripts/extension_systems/ability/actions/action_character_state_change.lua" \
	'_character_sate_component = unit_data_extension:read_component("character_state")' \
	"state-change component read"
check_anchor \
	"scripts/extension_systems/ability/actions/action_character_state_change.lua" \
	"_wanted_state_name = action_settings.state_name" \
	"state-change wanted state"
check_anchor \
	"scripts/extension_systems/ability/actions/action_character_state_change.lua" \
	"local consume_ability_usage_cost = action_settings.consume_ability_usage_cost" \
	"state-change usage-cost flag"
check_anchor \
	"scripts/extension_systems/ability/actions/action_character_state_change.lua" \
	"ability_extension:consume_ability_usage_cost(self._ability_type)" \
	"state-change usage-cost consume"
check_anchor \
	"scripts/extension_systems/weapon/actions/action_zealot_channel.lua" \
	"ActionZealotChannel.finish = function (self, reason, data, t, time_in_action, action_settings)" \
	"relic channel finish hook"
check_anchor \
	"scripts/extension_systems/weapon/player_unit_weapon_extension.lua" \
	"PlayerUnitWeaponExtension.stop_action = function (self, reason, data, t, allow_reason_chain_action)" \
	"weapon extension stop_action hook"
check_anchor \
	"scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_melee_action.lua" \
	'weapon_extension:stop_action("bot_left_node", STOP_ACTION_INTERRUPT_DATA, fixed_t)' \
	"melee node exit stops the running weapon action"
check_anchor \
	"scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action.lua" \
	'weapon_extension:stop_action("bot_left_node", interrupt_data, fixed_t)' \
	"shoot node exit stops the running weapon action"
check_anchor \
	"scripts/utilities/action/action_handler.lua" \
	"interrupting_action_data.new_action_kind = action_settings.kind" \
	"interrupting action kind passed to finish"
check_anchor \
	"scripts/extension_systems/weapon/actions/action_base.lua" \
	"self._is_human_controlled = action_context.is_human_controlled" \
	"weapon action human-control flag"
check_anchor \
	"scripts/managers/player/player_unit_spawn_manager.lua" \
	"PlayerUnitSpawnManager.owner = function (self, unit)" \
	"player unit owner lookup for debug unit labels"
check_anchor \
	"scripts/managers/nav_mesh/nav_mesh_manager.lua" \
	"NavMeshManager.nav_world = function (self)" \
	"scenario spawn nav world"
check_anchor \
	"scripts/managers/nav_mesh/nav_mesh_manager.lua" \
	"NavMeshManager.client_traverse_logic = function (self)" \
	"scenario spawn traverse logic"
check_anchor \
	"scripts/utilities/nav_queries.lua" \
	"NavQueries.position_on_mesh_guaranteed = function (nav_world, position, above, below, traverse_logic, horizontal_search, distance_from_obstacle)" \
	"scenario spawn anchor projection"
check_anchor \
	"scripts/extension_systems/character_state_machine/character_states/utilities/netted.lua" \
	"local _, end_position = GwNavQueries.raycast(nav_world, latest_position_on_nav_mesh, sample_position, traverse_logic)" \
	"GwNavQueries.raycast returns (success, end position) for scenario spawn clamping"
check_anchor \
	"scripts/extension_systems/behavior/nodes/actions/bt_shoot_liquid_beam_action.lua" \
	"local _, raycast_position = GwNavQueries.raycast(nav_world, target_position_on_navmesh, shot_from_on_navmesh)" \
	"3-argument GwNavQueries.raycast (no traverse logic) used by server-side scenario spawns"
check_anchor \
	"scripts/extension_systems/behavior/bot_behavior_extension.lua" \
	"self._player:is_human_controlled()" \
	"behavior human-control gate"
check_anchor \
	"scripts/managers/main_path/utilities/spawn_point_queries.lua" \
	"SpawnPointQueries.group_from_position = function (nav_world, nav_spawn_points, position" \
	"cover seeking spawn-group guard"
check_anchor \
	"scripts/extension_systems/side/side_system.lua" \
	"self.side_by_unit = {}" \
	"side system unit lookup"
check_anchor \
	"scripts/extension_systems/side/side.lua" \
	"Side.relation_units = function (self, relation)" \
	"side relation_units lookup"
check_anchor \
	"scripts/extension_systems/interaction/interactor_extension.lua" \
	"InteractorExtension.can_interact = function (self, target_unit, interaction_type)" \
	"interactor can_interact signature"
check_anchor \
	"scripts/extension_systems/interaction/interactor_extension.lua" \
	"InteractorExtension._max_interaction_distance = function (self)" \
	"interactor max interaction distance helper"
check_anchor \
	"scripts/settings/interaction/interaction_templates.lua" \
	"interaction_class_name = \"health_station\"" \
	"health station interaction template"
check_anchor \
	"scripts/extension_systems/interaction/interactions/health_station_interaction.lua" \
	"HealthStationInteraction.stop = function (self, world, interactor_unit, unit_data_component, t, result, interactor_is_server)" \
	"health station interaction stop signature"
check_anchor \
	"scripts/extension_systems/interaction/interactions/revive_interaction.lua" \
	"ReviveInteraction.stop = function (self, world, interactor_unit, unit_data_component, t, result, interactor_is_server)" \
	"revive interaction stop signature"
check_anchor \
	"scripts/extension_systems/interaction/interactions/remove_net_interaction.lua" \
	"RemoveNetInteraction.stop = function (self, world, interactor_unit, unit_data_component, t, result, interactor_is_server)" \
	"remove-net interaction stop signature"
check_anchor \
	"scripts/extension_systems/interaction/interactions/pull_up_interaction.lua" \
	"PullUpInteraction.stop = function (self, world, interactor_unit, unit_data_component, t, result, is_server)" \
	"pull-up interaction stop signature"
check_anchor \
	"scripts/extension_systems/interaction/interactions/rescue_interaction.lua" \
	"RescueInteraction.stop = function (self, world, interactor_unit, unit_data_component, t, result, interactor_is_server)" \
	"rescue interaction stop signature"
check_anchor \
	"scripts/extension_systems/health_station/health_station_extension.lua" \
	"HealthStationExtension.charge_amount = function (self)" \
	"health station charge amount accessor"
check_anchor \
	"scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions.lua" \
	"ScriptUnit.extension(unit, \"interactor_system\")" \
	"bot condition interactor extension"
# bot_profiles.lua replaces the placeholder name ProfileUtils.bot_character_name returns
# for breeds without a BotSettings.bot_names list (Skitarius, Ogryn).
check_anchor_multiline \
	"scripts/utilities/profile_utils.lua" \
	'ProfileUtils\.bot_character_name = function \(profile\)[\s\S]*?local breed_name_list = BOT_NAMES\[breed\][\s\S]*?return "<bot_character_name>"' \
	"bot name lookup by breed returns the placeholder bot_profiles.lua replaces"
check_anchor \
	"scripts/loading/profile_synchronizer_host.lua" \
	"local generated_name = ProfileUtils.bot_character_name(profile)" \
	"bot add names the bot through ProfileUtils.bot_character_name"
# BetterBots' ability queue is the only path that fires the Veteran combat ability.
# Vanilla ability_meta_data asks the bot selector for "stance_pressed", which no
# Veteran action starts, chains, or stops on, so action_input_is_currently_valid fails
# and the generated veteran_combat_ability branch never runs. If Fatshark fixes the
# input, vanilla bots fire the ability on their own and bypass every BetterBots gate.
for veteran_template in veteran_combat_ability veteran_stealth_combat_ability; do
	check_anchor_multiline \
		"scripts/settings/ability/ability_templates/$veteran_template.lua" \
		'ability_template\.ability_meta_data = \{\s+activation = \{\s+action_input = "stance_pressed",' \
		"$veteran_template vanilla bot activation input stays stance_pressed (changed: vanilla bots fire it past BetterBots gates)"
	check_anchor_count \
		"scripts/settings/ability/ability_templates/$veteran_template.lua" \
		"stance_pressed" \
		1 \
		"$veteran_template has no action input stance_pressed (added: vanilla bots fire it past BetterBots gates)"
done
check_anchor_multiline \
	"scripts/extension_systems/behavior/nodes/generated/bt_bot_selector_node.lua" \
	'local action_input, used_input = activation_data\.action_input[\s\S]*?local action_input_is_valid = ability_extension:action_input_is_currently_valid\(ability_component_name, action_input, used_input, fixed_t\)\s+if not action_input_is_valid then\s+condition_result = false[\s\S]*?if ability_template_name == "veteran_combat_ability" then' \
	"bot selector rejects invalid activation inputs before its Veteran branch (removed: vanilla bots fire the Veteran ability past BetterBots gates)"
check_anchor \
	"scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions.lua" \
	"conditions.should_vent_overheat = function" \
	"vent overheat condition"
check_anchor \
	"scripts/extension_systems/behavior/utilities/bt_conditions.lua" \
	'_add_conditions("scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions")' \
	"bt condition aggregator"
check_anchor \
	"scripts/extension_systems/input/player_unit_input_extension.lua" \
	"PlayerUnitInputExtension.bot_unit_input = function" \
	"player input bot accessor"
check_anchor_multiline \
	"scripts/extension_systems/animation/authoritative_player_unit_animation_extension.lua" \
	'AuthoritativePlayerUnitAnimationExtension\.anim_event = function \(self, event_name\)\s+local unit = self\._unit\s+local event_index = Unit\.animation_event\(unit, event_name\)' \
	"third-person animation event hook contract"
check_anchor_multiline \
	"scripts/extension_systems/animation/authoritative_player_unit_animation_extension.lua" \
	'AuthoritativePlayerUnitAnimationExtension\.anim_event_1p = function \(self, event_name\)\s+local fp_unit = self\._first_person_unit\s+local event_index = Unit\.animation_event\(fp_unit, event_name\)' \
	"first-person animation event hook contract"
# Keep all three steps inside the indented wield_slot body. The template lookup
# may precede or follow the slot change, but both must precede animation setup.
check_anchor_multiline \
	"scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout.lua" \
	'(?m)^PlayerUnitVisualLoadout\.wield_slot = function \(slot_to_wield, player_unit, t, skip_wield_action\)\n(?:[ \t]+[^\n]*\n|\n)*[ \t]+(?:local weapon_template = visual_loadout_extension:weapon_template_from_slot\(slot_to_wield\)\n(?:[ \t]+[^\n]*\n|\n)*[ \t]+visual_loadout_extension:wield_slot\(slot_to_wield\)|visual_loadout_extension:wield_slot\(slot_to_wield\)\n(?:[ \t]+[^\n]*\n|\n)*[ \t]+local weapon_template = visual_loadout_extension:weapon_template_from_slot\(slot_to_wield\))\n(?:[ \t]+[^\n]*\n|\n)*[ \t]+animation_extension:inventory_slot_wielded\(weapon_template, t\)' \
	"visual loadout wield updates animation state machine"
check_anchor_multiline \
	"scripts/extension_systems/character_state_machine/character_states/player_character_state_catapulted.lua" \
	'PlayerUnitVisualLoadout\.wield_slot\("slot_unarmed", unit, t\)\s+end\s+Fall\.set_fall_height\(locomotion, inair_state\)\s+self:_trigger_anim_event\(catapulted_direction, "enter"\)' \
	"catapult forced-unarmed wield precedes enter animation"
check_anchor_multiline \
	"scripts/extension_systems/character_state_machine/character_states/player_character_state_catapulted.lua" \
	'PlayerCharacterStateCatapulted\._trigger_anim_event = function \(self, direction, reason\)[\s\S]*?anim_extension:anim_event_1p\(anim_event\)\s+anim_extension:anim_event\(anim_event_3p\)' \
	"catapult first-person then third-person animation events"
check_anchor_count \
	"scripts/extension_systems/character_state_machine/character_states" \
	"PlayerUnitVisualLoadout.wield_slot(" \
	19 \
	"character-state visual-loadout wield surface"
check_anchor_multiline \
	"scripts/extension_systems/character_state_machine/character_states/player_character_state_interacting.lua" \
	'local interaction_component = self\._interaction_component\s+local interactee_unit = interaction_component\.target_unit[\s\S]*?PlayerUnitVisualLoadout\.wield_slot\(wield_slot, self\._unit, t\)' \
	"interaction target is set before forced wield"
check_anchor_count \
	"scripts/settings/interaction/interaction_templates.lua" \
	'wield_slot = "slot_device"' \
	4 \
	"device-wield interaction template surface"
check_anchor_multiline \
	"scripts/settings/ability/ability_templates/ogryn_gunlugger_stance.lua" \
	'action_stance_change = \{[\s\S]*?anim = "mid_reload_finished",[\s\S]*?auto_wield_slot = "slot_secondary",[\s\S]*?start_input = "stance_pressed",' \
	"Gunlugger stance animation and auto-wield contract"
# item_fallback releases the relic sequence lock after the charge is spent because the
# channel exits through action_end -> wield_previous, and re-wielding the relic with a
# charge left starts another channel (#118 runtime validation, 2026-10-11).
check_anchor_multiline \
	"scripts/settings/equipment/weapon_templates/combat_abilities/zealot_relic.lua" \
	'action_zealot_channel = \{[\s\S]*?conditional_state_to_action_input = \{\s+action_end = \{\s+input_name = "wield_previous",[\s\S]*?weapon_template\.conditional_state_to_action_input = \{\s+\{\s+conditional_state = "combat_ability_charges_left",\s+input_name = "channel",' \
	"relic channel engine-owned exit and re-channel on wield"
# bot_profiles builds selected talents and applies the same base talent merge as ProfileUtils.
check_anchor_multiline \
	"scripts/utilities/player_talents/player_talents.lua" \
	'PlayerTalents\.add_archetype_base_talents = function \(profile, talents\)\s+table\.clear\(_has_target_slot_scratch\)\s+for talent_name, talent_data in pairs\(talents\) do\s+local target_slot = talent_data\.target_slot[\s\S]*?local base_talents = PlayerTalents\.base_talents\(profile, talents\)[\s\S]*?talent_data\.tier = talent_data\.tier \+ base_talent_data\.tier\s+talent_data\.target_slot = base_talent_data\.target_slot' \
	"base talents merge into table-shaped profile talents"
check_anchor \
	"scripts/utilities/profile_utils.lua" \
	"PlayerTalents.add_archetype_base_talents(profile, talents)" \
	"backend profiles apply archetype base talents outside the local parser"
check_anchor_multiline \
	"scripts/ui/views/talent_builder_view/utilities/talent_layout_parser.lua" \
	'TalentLayoutParser\.selected_talents_from_selected_nodes = function[\s\S]*?local tier = selection_data and selection_data\.tier or 0[\s\S]*?local node_slot = node\.target_slot[\s\S]*?talent_data\.node_name = node\.widget_name' \
	"real characters read tier from the node selection and take slot and name from the layout"
# bot_profiles stores an ability_choice pick (Sisters Novitiate) the way the parser does:
# the 1-based index of the node choice whose target_slot the talent takes, 0 for the node's own.
check_anchor_multiline \
	"scripts/ui/views/talent_builder_view/utilities/talent_layout_parser.lua" \
	'local choice = 0\s+if node\.choices then\s+local target_slot = talent_data\.target_slot\s+for choice_index, choice_data in ipairs\(node\.choices\) do\s+if choice_data\.target_slot == target_slot then\s+choice = choice_index' \
	"ability choice picks store the index of the choice whose slot they take"
check_anchor_multiline \
	"scripts/utilities/character_sheet.lua" \
	'local player_ability = talent\.player_ability\s+if player_ability then\s+local is_main_ability = talent\.is_main_ability\s+if selected_talent_data\.target_slot == "slot_combat_ability" then[\s\S]*?elseif selected_talent_data\.target_slot == "slot_grenade_ability" then' \
	"a picked ability fills the slot its talent entry names"
# item_fallback.on_place_predicted_unit gives bots the remote-player path: the camera
# projection reads the player's viewport, and host bots get "player<id>", which no world
# viewport carries.
check_anchor_multiline \
	"scripts/extension_systems/weapon/actions/action_place_predicted_unit.lua" \
	'if not self\._player\.remote then\s+local viewport_name = self\._player\.viewport_name\s+local camera = Managers\.state\.camera:camera\(viewport_name\)' \
	"placed-unit camera projection runs for every non-remote player"
check_anchor \
	"scripts/bot/bot_synchronizer_host.lua" \
	'local viewport_name = "player" .. local_player_id' \
	"host bots get a per-player viewport name"
# area_placement revive cover holds a bot's revive by returning false from
# InteractorExtension.can_interact; the generated bot selector checks it before do_revive.
check_anchor \
	"scripts/extension_systems/interaction/interactor_extension.lua" \
	'InteractorExtension.can_interact = function (self, target_unit, interaction_type)' \
	"interactor can_interact keeps its (target_unit, interaction_type) signature"
check_anchor \
	"scripts/extension_systems/behavior/nodes/generated/bt_bot_selector_node.lua" \
	'interactor_extension:can_interact(target_ally, interaction_type)' \
	"bot revive selector asks can_interact for the target ally"
# area_placement steers the force field and drone casts with a replay of these casts.
check_anchor_multiline \
	"scripts/extension_systems/weapon/actions/action_aim_force_field.lua" \
	'local max_steps = 10\s+local max_time = 2[\s\S]*?local speed = 12\.5\s+local angle = math\.pi / 16' \
	"force field aim casts 10 steps over 2 s at 12.5 m/s tilted pi/16"
# item_profiles place_banner/place_drone and the matching grenade profiles wait for the
# wield action to chain place_aim_start into the aim dummy before queueing place_aim_end.
check_anchor_multiline \
	"scripts/settings/equipment/weapon_templates/combat_abilities/dauntless_banner.lua" \
	'action_wield = \{[\s\S]*?total_time = 1\.1,[\s\S]*?conditional_state_to_action_input = \{\s+action_end = \{\s+input_name = "place_aim_start",[\s\S]*?action_place_aim = \{[\s\S]*?place_aim_end = \{\s+action_name = "action_place",' \
	"banner wield chains into the aim dummy after 1.1 s; place_aim_end places"
check_anchor_multiline \
	"scripts/settings/equipment/weapon_templates/combat_abilities/dauntless_area_buff_drone.lua" \
	'action_wield = \{[\s\S]*?total_time = 0\.3,[\s\S]*?conditional_state_to_action_input = \{\s+action_end = \{\s+input_name = "place_aim_start",[\s\S]*?action_place_aim = \{[\s\S]*?place_aim_end = \{\s+action_name = "action_place",' \
	"buff drone wield chains into the aim dummy after 0.3 s; place_aim_end places"
check_anchor_multiline \
	"scripts/settings/equipment/weapon_templates/combat_abilities/dauntless_prayer.lua" \
	'action_wield = \{[\s\S]*?allowed_chain_actions = \{\s+channel = \{\s+action_name = "action_pray",[\s\S]*?conditional_state_to_action_input = \{\s+action_end = \{\s+input_name = "channel",' \
	"prayer wield chains channel into the pray action on its own"
# bot_profiles sets selected_nodes and the tree point budgets before parse_profile, which
# keeps preset values; the Cartel Special recharge lerps on them, and
# tests/bot_profiles_spec.lua transcribes the lerp.
check_anchor_multiline \
	"scripts/utilities/local_profile_backend_parser.lua" \
	'if not profile\.selected_nodes then\s+profile\.selected_nodes = \{\}\s+end\s+profile\.talent_points = profile\.talent_points or 0\s+profile\.expertise_points = profile\.expertise_points or 0[\s\S]*?if not profile\.runtime_talents then\s+profile\.runtime_talents = \{\}' \
	"local profile parser keeps preset selected_nodes and point budgets and initializes runtime talents"
check_anchor_multiline \
	"scripts/ui/views/talent_builder_view/utilities/talent_layout_parser.lua" \
	'TalentLayoutParser\.profile_specialization_node_points_spent = function \(profile, optional_node_tiers\)[\s\S]*?local node_tiers = optional_node_tiers or profile\.selected_nodes[\s\S]*?total_points = total_points \+ selection_data\.tier \* node\.cost[\s\S]*?max_points = profile\.expertise_points' \
	"specialization points come from selected_nodes and expertise_points"
check_anchor_multiline \
	"scripts/settings/ability/player_abilities/abilities/broker_abilities.lua" \
	'resource_cost_per_charge = \{\s+max = 75,\s+min = 15,\s+\},\s+resource_cost_per_charge_lerp_func = function \(profile, min, max, override_viscosity\)[\s\S]*?TalentLayoutParser\.profile_specialization_node_points_spent\(profile\)[\s\S]*?if used_points <= 0 then\s+min = 0[\s\S]*?math\.clamp01\(\(used_points - 1\) / \(max_points - 1\)\)\s+return math\.ceil\(math\.lerp\(min, max, viscosity\)\)' \
	"Cartel Special recharge lerps 15-75 s on Stimm Lab points"
check_anchor \
	"scripts/extension_systems/ability/player_unit_ability_extension.lua" \
	"resource_cost_per_charge = ability.resource_cost_per_charge_lerp_func(self._player:profile(), min, max)" \
	"ability extension charges the lerp from the player's profile"
check_anchor \
	"scripts/extension_systems/input/bot_unit_input.lua" \
	"BotUnitInput.set_aim_position = function" \
	"bot input aim position"
check_anchor \
	"scripts/extension_systems/input/bot_unit_input.lua" \
	"BotUnitInput.set_aim_rotation = function" \
	"bot input aim rotation"
check_anchor \
	"scripts/extension_systems/input/bot_unit_input.lua" \
	"BotUnitInput.set_aiming = function" \
	"bot input aiming toggle"
check_anchor \
	"scripts/managers/bot/bot_spawning.lua" \
	"BotSpawning.get_bot_config_identifier = function ()" \
	"bot spawning config selector"
check_anchor \
	"scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective.lua" \
	"GameModeCoopCompleteObjective.on_player_unit_spawn = function (self, player, unit, is_respawn)" \
	"coop game mode spawn hook"
check_anchor \
	"scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective.lua" \
	'BotSpawning.get_bot_config_identifier()' \
	"coop game mode bot compensation selector"
check_anchor \
	"scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective.lua" \
	'add_internally_controlled_buff("bot_" .. bot_config_identifier .. "_buff", t)' \
	"coop game mode bot compensation buff"
check_anchor \
	"scripts/managers/game_mode/game_modes/game_mode_expedition.lua" \
	"GameModeExpedition.on_player_unit_spawn = function (self, player, unit, is_respawn)" \
	"expedition game mode spawn hook"
check_anchor \
	"scripts/managers/game_mode/game_modes/game_mode_expedition.lua" \
	'BotSpawning.get_bot_config_identifier()' \
	"expedition game mode bot compensation selector"
check_anchor \
	"scripts/managers/game_mode/game_modes/game_mode_expedition.lua" \
	'add_internally_controlled_buff("bot_" .. bot_config_identifier .. "_buff", t)' \
	"expedition game mode bot compensation buff"
check_anchor \
	"scripts/settings/buff/player_buff_templates.lua" \
	"templates.bot_medium_buff = {" \
	"bot medium compensation buff"
check_anchor \
	"scripts/settings/buff/player_buff_templates.lua" \
	"templates.bot_high_buff = {" \
	"bot high compensation buff"
check_anchor \
	"scripts/utilities/attack/suppression.lua" \
	'Unit.world_position(attacking_unit, Unit.node(attacking_unit, "enemy_aim_target_03"))' \
	"suppression attacker enemy aim node lookup"
check_anchor \
	"scripts/extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field.lua" \
	"ProximityBrokerStimmField._make_linger = function (self, unit, t, linger_time)" \
	"Stimm Field linger teardown hook"
check_anchor \
	"scripts/extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field.lua" \
	"buff_extension:remove_externally_controlled_buff_with_linger(local_id, nil, t, linger_time)" \
	"Stimm Field linger removal on the stored buff extension"
check_anchor \
	"scripts/foundation/utilities/class.lua" \
	"self.__deleted = true" \
	"class() delete marks destroyed objects"
# Boom Bringer spends its grenade charge as ammunition, not through
# consume_ability_usage_cost; charge_tracker hooks ActionShootProjectile._set_current_ammo.
check_anchor \
	"scripts/settings/equipment/weapon_templates/missile_launchers/missile_launcher.lua" \
	"weapon_template.is_grenade_ability_weapon = true" \
	"Boom Bringer is a grenade-ability weapon"
check_anchor \
	"scripts/extension_systems/weapon/actions/action_shoot.lua" \
	"self:_set_current_ammo(new_ammunition, t, fire_config)" \
	"shoot ammunition spend writes through _set_current_ammo"
check_anchor \
	"scripts/extension_systems/weapon/actions/action_shoot.lua" \
	'current_ammo = self._ability_extension:set_ability_charges("grenade_ability", ammo)' \
	"grenade-ability weapon ammo is the grenade charge"
check_anchor \
	"scripts/extension_systems/weapon/actions/action_shoot_projectile.lua" \
	'local ActionShootProjectile = class("ActionShootProjectile", "ActionShoot")' \
	"shoot_projectile inherits ActionShoot ammo spend"
check_anchor \
	"scripts/foundation/utilities/class.lua" \
	"class_table[k] = v" \
	"class() copies base methods into subclasses"
# Galvanic rifle anti-armor family matches the template keyword.
check_anchor_multiline \
	"scripts/settings/equipment/weapon_templates/galvanic_rifle/galvanic_rifle_p1_m1.lua" \
	'weapon_template\.keywords = \{\s*"ranged",\s*"galvanic_rifle",' \
	"galvanic rifle family keyword"
# One-shot broker_syringe:carried log reads the pocketable_ability slot.
check_anchor \
	"scripts/extension_systems/ability/player_unit_ability_extension.lua" \
	"PlayerUnitAbilityExtension.has_ability_type = function (self, ability_type)" \
	"ability type presence check"
# Skitarii blitzes (#113). Force field and base skull order are one-press
# grenade_ability_action profiles that spend the charge at start, so
# grenade_fallback completes them on the charge event without a release input.
check_anchor \
	"scripts/settings/ability/ability_templates/cryptic_servo_skull_order_base.lua" \
	"ability_function = CompanionServoSkullAbility.start_order_ability_base," \
	"base servo-skull order ability function"
check_anchor_multiline \
	"scripts/settings/ability/ability_templates/cryptic_servo_skull_order_base.lua" \
	'input = "grenade_ability_pressed",[\s\S]*?consume_usage_cost_at_start = true,' \
	"base servo-skull order is one press and consumes at start"
check_anchor_multiline \
	"scripts/settings/ability/ability_templates/cryptic_force_field.lua" \
	'input = "grenade_ability_pressed",[\s\S]*?consume_usage_cost_at_start = true,\s+kind = "activate_force_shield",' \
	"force field is one press and consumes at start"
check_anchor \
	"scripts/utilities/companion/companion_servo_skull_ability.lua" \
	"spawned_unit_lookup(special_rules.cryptic_servo_skull_hack)" \
	"base servo-skull order targets the hacking skull (BetterBots requires a live companion)"
check_anchor \
	"scripts/settings/ability/archetype_talents/talents/cryptic_talents.lua" \
	"cryptic_force_field_duration_increase = {" \
	"force field duration talent name (12 s active-shield window)"
check_anchor \
	"scripts/settings/ability/archetype_talents/talents/cryptic_talents.lua" \
	'"cryptic_force_field_increased_duration_and_extra_explosion",' \
	"force field duration talent special rule"
check_anchor \
	"scripts/settings/ability/player_abilities/abilities/cryptic_abilities.lua" \
	"abilities.cryptic_servo_skull_order_base_inactive.max_charges = 0" \
	"inactive servo-skull order has no charges (BetterBots holds it)"
check_anchor \
	"scripts/extension_systems/ability/player_unit_ability_extension.lua" \
	"if self:max_ability_charges(ability_type) <= 0 then" \
	"zero-max-charge abilities pass can_use_ability (inactive skull order needs its hold heuristic)"
# Targeted servo-skull order (#113): servo_skull_order.lua holds aim_pressed on
# grenade_ability_action, seeds the ally through the smart-targeting hook or aims the
# flamer pitch by replaying the target finder's stepped ballistic cast, then releases.
check_anchor_multiline \
	"scripts/settings/ability/ability_templates/cryptic_servo_skull_order.lua" \
	'minimum_hold_time = 0\.1,[\s\S]*?stop_input = "block_cancel",[\s\S]*?aim_released = \{\s+action_name = "action_companion_start_ability",' \
	"targeted skull order: hold >= 0.1 s, block_cancel stops, aim_released starts the order"
check_anchor \
	"scripts/settings/ability/ability_templates/cryptic_servo_skull_order.lua" \
	'ability_template.module_target_component_name = "action_module_ability_target_finder"' \
	"targeted skull order target component read by servo_skull_order"
check_anchor \
	"scripts/extension_systems/weapon/actions/modules/smart_target_targeting_action_module.lua" \
	"local new_target_unit = targeting_data.unit" \
	"smart targeting module takes its candidate from targeting_data.unit (inject ally seed)"
check_anchor \
	"scripts/settings/equipment/smart_targeting_templates.lua" \
	"max_range = CompanionServoSkullSettings.max_target_distance_range," \
	"servo-skull ally target range comes from the skull settings"
check_anchor \
	"scripts/settings/companion/companion_servo_skull_settings.lua" \
	"companion_servo_skull_settings.max_target_distance_range = 25" \
	"servo-skull ally target range 25 m (INJECT_MAX_RANGE)"
check_anchor_multiline \
	"scripts/extension_systems/weapon/actions/modules/multi_targeting_action_module.lua" \
	'local max_steps = 5\s+local max_time = 2\s+local instant_cast = self\._instant_cast\s+local speed = instant_cast and 2\.5 or 12\.5\s+local angle = math\.pi / 16\s+local gravity = -19\.64' \
	"skull order ground cast constants (flamer solver CAST_*)"
check_anchor \
	"scripts/extension_systems/weapon/actions/modules/multi_targeting_action_module.lua" \
	"hit_position = hit_position and hit_position + Vector3.up() * 2" \
	"skull order ground position sits 2 m above the hit"
check_anchor \
	"scripts/extension_systems/weapon/actions/modules/multi_targeting_action_module.lua" \
	'write_component("action_module_position_finder")' \
	"skull order ground position component read by servo_skull_order"
check_anchor_multiline \
	"scripts/extension_systems/weapon/actions/utilities/ballistic_raycast.lua" \
	'Quaternion\.multiply\(first_person_rotation, Quaternion\(Vector3\.right\(\), angle\)\)\) \* speed[\s\S]*?local new_position = position \+ velocity \* time_step[\s\S]*?velocity = velocity \+ gravity \* time_step' \
	"ballistic cast tilts the first-person rotation and steps explicitly (flamer solver)"
check_anchor_multiline \
	"scripts/utilities/companion/companion_servo_skull_ability.lua" \
	'local target_ally = target_finder_component\.target_unit_1\s+local position_valid = position_finder_component\.position_valid' \
	"skull order picks inject from target_unit_1, else flamer from position_valid"
check_anchor \
	"scripts/utilities/companion/companion_servo_skull_ability.lua" \
	"CompanionServoSkullAbility.validate_target_func_inject_ally_ability = function (target_unit, ability_extension, companion_unit)" \
	"inject validator signature called by servo_skull_order"
check_anchor \
	"scripts/utilities/companion/companion_servo_skull_ability.lua" \
	"CompanionServoSkullAbility.validate_target_func_flamethrower_ability = function (position_valid, ability_extension, companion_unit)" \
	"flamer validator signature called by servo_skull_order"
check_anchor \
	"scripts/utilities/companion/companion_servo_skull_ability.lua" \
	"ability_extension:consume_ability_usage_cost(ability_type, ability_charges, usage_cost_multiplier, telemetry_ability_name)" \
	"skull order spends its charge through consume_ability_usage_cost (charge_tracker confirms)"
check_anchor_multiline \
	"scripts/settings/ability/special_rules_settings.lua" \
	'"cryptic_servo_skull_flamethrower",\s+"cryptic_servo_skull_inject_ally",' \
	"skull variant names are members of the special rule enum"
check_anchor \
	"scripts/extension_systems/input/bot_unit_input.lua" \
	"wanted_rotation = self._aim_rotation:unbox()" \
	"bot aim rotation applies directly (flamer pitch)"
# servo_skull_order.lua cancels every action_aim it does not own: action_aim never ends by
# itself, a press buffers 0.2 s, and block_cancel (buffer 0) is ignored then dropped inside
# minimum_hold_time, so the cancel is resent past the hold.
check_anchor_multiline \
	"scripts/settings/ability/ability_templates/cryptic_servo_skull_order.lua" \
	'aim_pressed = \{\s+buffer_time = 0\.2,[\s\S]*?aim_released = \{\s+buffer_time = 0\.1,[\s\S]*?block_cancel = \{\s+buffer_time = 0,' \
	"skull order input buffers (PRESS_SETTLE_S, RELEASE_SETTLE_S, cancel resend)"
check_anchor_multiline \
	"scripts/settings/ability/ability_templates/cryptic_servo_skull_order.lua" \
	'stop_input = "block_cancel",\s+target_finder_module_class_name = "multi_targeting",\s+total_time = math\.huge,' \
	"skull order action_aim never ends by itself (orphan aim sweep)"
check_anchor_multiline \
	"scripts/utilities/action/action_handler.lua" \
	'if minimum_hold_time and t < start_t \+ minimum_hold_time then\s+return\s+end[\s\S]*?if action_input == stop_input then' \
	"stop_input ignored inside minimum_hold_time (ENGINE_MIN_HOLD_S cancel gate)"
check_anchor \
	"scripts/extension_systems/action_input/action_input_parser.lua" \
	"local time_to_buffer = buffer_time_or_nil and t >= self._input_queue_first_entry_became_first_entry_t + buffer_time_or_nil or false" \
	"queued action inputs drop after their buffer_time (unconsumed block_cancel is lost)"
# vfx_suppression.lua: the skull order's ground decal is marked local from `not player.remote`;
# a bot is not remote, so its start() is wrapped to mark bot owners non-local.
check_anchor_multiline \
	"scripts/settings/fx/effect_templates/companion_servo_skull_aim_on_ground_effect.lua" \
	'local is_local_unit = not player\.remote\s+template_data\.is_local_unit = is_local_unit' \
	"aim decal start() derives is_local_unit from player.remote (vfx_suppression wraps it)"
check_anchor_multiline \
	"scripts/settings/fx/effect_templates/companion_servo_skull_aim_on_ground_effect.lua" \
	'update = function \(template_data, template_context, dt, t\)\s+if DEDICATED_SERVER or not template_data\.is_local_unit then[\s\S]*?stop = function \(template_data, template_context\)\s+if DEDICATED_SERVER or not template_data\.is_local_unit then' \
	"aim decal update()/stop() gate on template_data.is_local_unit"
check_anchor \
	"scripts/extension_systems/weapon/actions/modules/multi_targeting_action_module.lua" \
	"self._template_effect_id = self:_start_effect_template(self._player_unit, self._effect_template_name)" \
	"skull order aim decal starts through the effect template handler on the server"
check_anchor \
	"scripts/extension_systems/fx/utilities/effect_templates_handler.lua" \
	"template.start(template_data, template_context, owner_unit_or_nil, shared_running_template_effect_data_by_template_name[template_effect_name])" \
	"effect templates start through template.start (hook_safe wrap point)"
check_anchor \
	"scripts/extension_systems/companion_spawner/companion_spawner_extension.lua" \
	"local spawn_companions_from_talent_func = archetype.spawn_companions_from_talent_func" \
	"archetype-specific companion spawning"
check_anchor \
	"scripts/utilities/spawn_companions_from_talent.lua" \
	"SpawnCompanionsFromTalent.cryptic_spawn_companions_from_talent = function (unit)" \
	"Skitarii servo-skull companion spawning"
# companion_tag gates the Arbites double-tag order on this archetype name.
check_anchor \
	"scripts/extension_systems/unit_data/player_unit_data_extension.lua" \
	"PlayerUnitDataExtension.archetype_name = function (self)" \
	"player archetype name accessor"
check_anchor \
	"scripts/settings/equipment/weapon_templates/grenades/arc_grenade.lua" \
	'local weapon_template = grenade_weapon_template_generator("grenade_ability")' \
	"arc grenade uses the standard aim/throw grenade template"
# Skitarii combat abilities (#113). A Precision Stance re-press toggles it off, so
# ability_queue skips the queue while combat_ability.active; target_type_hysteresis keeps
# the ranged slot because the stance ends on any other wielded slot. Discharge spends
# every banked charge in one press. Chordclaw is a template-bearing item ability.
check_anchor \
	"scripts/extension_systems/ability/actions/action_cryptic_precision_stance_toggle.lua" \
	"if combat_ability_component.active then" \
	"Precision Stance re-press toggles the active stance off"
check_anchor \
	"scripts/settings/ability/ability_templates/cryptic_precision_stance.lua" \
	'action_input = "stance_pressed",' \
	"Precision Stance bot input"
check_anchor_multiline \
	"scripts/settings/buff/archetype_buff_templates/cryptic_buff_templates.lua" \
	'if template_data.stop_ability or wielded_slot ~= "slot_secondary" then\s+template_data.combat_ability_component.active = false' \
	"Precision Stance ends when the ranged slot is not wielded"
check_anchor \
	"scripts/settings/ability/ability_templates/cryptic_discharge_base.lua" \
	'action_input = "ability_pressed",' \
	"base Discharge bot input"
check_anchor \
	"scripts/settings/ability/ability_templates/cryptic_discharge.lua" \
	'action_input = "ability_pressed",' \
	"upgraded Discharge bot input"
check_anchor \
	"scripts/extension_systems/ability/player_unit_ability_extension.lua" \
	"PlayerUnitAbilityExtension.get_num_ability_charges_to_use = function (self, ability_type, optional_num_charges)" \
	"Discharge spends every available charge per press (charge banking)"
check_anchor \
	"scripts/extension_systems/ability/actions/action_cryptic_discharge.lua" \
	"local target_num_ability_charges_effect = always_give_full_charges_bonus and 3 or ability_charges_used_at_start" \
	"Discharge effect scales with charges used at start"
check_anchor_multiline \
	"scripts/settings/ability/player_abilities/abilities/cryptic_abilities.lua" \
	'cryptic_chordclaw = \{[\s\S]*?ability_locked_while_active = true,' \
	"Chordclaw locks the ability while the claw is out"
check_anchor \
	"scripts/extension_systems/weapon/actions/action_cryptic_chordclaw_activation.lua" \
	"local target_cost, _ = self:_consume_ability_usage_cost()" \
	"Chordclaw activation spends the charge (item charge confirmation)"
check_anchor_multiline \
	"scripts/settings/equipment/weapon_templates/combat_abilities/cryptic_transonic_claw.lua" \
	'instant_ability_use = \{\s+action_name = "action_instant_use",' \
	"Chordclaw wield chains instant_ability_use (chordclaw_instant profile)"
check_anchor \
	"scripts/settings/equipment/weapon_templates/combat_abilities/cryptic_transonic_claw.lua" \
	'stop_input = "lunge_aim_end",' \
	"Chordclaw lunge aim ends on lunge_aim_end (chordclaw_charge profile)"
check_anchor \
	"scripts/settings/buff/archetype_buff_templates/cryptic_buff_templates.lua" \
	"local is_not_wielding_combat_ability_slot = wielded_slot ~= COMBAT_ABILITY_SLOT" \
	"Chordclaw ability stays active until the claw leaves its slot (no active weapon-switch lock)"

# Ability cooldown anchors — pin specific CDs our heuristics docs/tuning rely on.
# ogryn_2.combat_ability feeds ogryn_charge (Bull Rush) in ogryn_abilities.lua;
# the taunt (Loyal Protector) sets its own cooldown inline in its ability block.
check_anchor_multiline \
	"scripts/settings/talent/talent_settings_ogryn.lua" \
	'ogryn_2 = \{\s+combat_ability = \{\s+active_duration = 5,\s+cooldown = 25,' \
	"Ogryn Bull Rush (ogryn_charge) cooldown = 25s"
check_anchor_multiline \
	"scripts/settings/ability/player_abilities/abilities/ogryn_abilities.lua" \
	'ogryn_taunt_shout = \{\s+ability_group = "ogryn_taunt_shout",\s+ability_template = "ogryn_taunt_shout",[\s\S]*?max_charges = 1,\s+resource_cost_per_charge = 50,\s+resource_regen_per_second = 1,\s+usage_cost_type = "charges",' \
	"Ogryn Loyal Protector (ogryn_taunt_shout) cooldown = 50s"

# Ping and pickup orders compare the last ID before a call with IDs appended by the server.
check_anchor_multiline \
	"scripts/extension_systems/smart_tag/smart_tag_system.lua" \
	'SmartTagSystem\._generate_tag_id = function \(self\)\s+local id = self\._tag_id \+ 1\s+self\._tag_id = id\s+return id' \
	"smart tag IDs increase"
check_anchor_multiline \
	"scripts/extension_systems/smart_tag/smart_tag_extension.lua" \
	'SmartTagExtension\.register_tag = function \(self, tag_id\)[\s\S]*?tag_ids\[#tag_ids \+ 1\] = tag_id\s+end\s+SmartTagExtension\.unregister_tag = function \(self, tag_id\)[\s\S]*?table\.remove\(tag_ids, remove_index\)\s+end\s+SmartTagExtension\.tag_ids = function \(self\)\s+return self\._tag_ids' \
	"smart tag IDs are appended and removed in place"

# bot_teammates.lua reimplements players_inside_status without the human filter and caps the
# in-zone count at the speed table's length; a changed body or table needs the hook redone.
check_anchor_multiline \
	"scripts/extension_systems/mission_objective_zone/mission_objective_zone_capture_extension.lua" \
	'MissionObjectiveZoneCaptureExtension\.players_inside_status = function \(self\)\s+local players_in_zone = 0\s+local total_players = 0\s+local player_manager = Managers\.player\s+local players = player_manager:players\(\)\s+for _, player in pairs\(players\) do\s+local valid_player = player:is_human_controlled\(\)\s+local player_unit = player\.player_unit\s+if valid_player and player_unit and ALIVE\[player_unit\] then\s+local player_position = POSITION_LOOKUP\[player_unit\]\s+local dead = false\s+local unit_data_extension = ScriptUnit\.has_extension\(player_unit, "unit_data_system"\)\s+if unit_data_extension then\s+local character_state_component = unit_data_extension:read_component\("character_state"\)\s+if PlayerUnitStatus\.is_dead_for_mission_failure\(character_state_component\) then\s+dead = true\s+end\s+end\s+if not dead then\s+if self:point_in_zone\(player_position\) then\s+players_in_zone = players_in_zone \+ 1\s+end\s+total_players = total_players \+ 1\s+end\s+end\s+end\s+local num_players_needed = self\._required_number_of_players\s+if self\._require_half_playes then\s+num_players_needed = math\.max\(num_players_needed, math\.ceil\(total_players / 2\)\)\s+end\s+return num_players_needed <= players_in_zone, players_in_zone, num_players_needed\s+end' \
	"capture zone status counts living humans only (bot_teammates.lua reimplements it)"
check_anchor_multiline \
	"scripts/extension_systems/mission_objective_zone/mission_objective_zone_capture_extension.lua" \
	'local PROGRESSION_PER_PLAYER_AMOUNT = \{\s+0\.4,\s+0\.6,\s+0\.8,\s+1,\s+\}' \
	"capture zone speed table has four steps (bot_teammates.lua caps the count at 4)"
check_anchor \
	"scripts/extension_systems/mission_objective_zone/mission_objective_zone_capture_extension.lua" \
	"math.min(PROGRESSION_PER_PLAYER_AMOUNT[players_in_zone], #PROGRESSION_PER_PLAYER_AMOUNT)" \
	"capture zone speed indexes the table with the in-zone count"
check_anchor \
	"scripts/extension_systems/mission_objective_zone/mission_objective_zone_system.lua" \
	"return extension:players_inside_status()" \
	"capture zone HUD counter reads the hooked status"

# bot_teammates.lua runs bots through the Mortis Trials buff code as proxies with their own
# account key. These pin the human-only loops and gates it extends, the account keying, and
# the host-peer UI branches it skips for proxies.
check_anchor \
	"scripts/bot/bot_synchronizer_host.lua" \
	"player_manager:add_bot_player(BotPlayer, nil, self._peer_id" \
	"bots join without an account id"
check_anchor \
	"scripts/managers/game_mode/game_modes/game_mode_survival.lua" \
	"HordeMissionBuffsManager:new(self._is_server, self, game_mode_name, network_event_delegate)" \
	"survival builds the horde mission buffs manager"
check_anchor \
	"scripts/managers/mission_buffs/horde_mission_buffs_manager.lua" \
	'local HordeMissionBuffsManager = class("HordeMissionBuffsManager", "MissionBuffsManager")' \
	"horde mission buffs manager class name"
check_anchor_multiline \
	"scripts/managers/mission_buffs/mission_buffs_persistent_data.lua" \
	'MissionBuffsPersistentData\._get_player_data = function \(self, player\)\s+local persistent_data = self\._persistent_data\s+local players_data = persistent_data\.players_data\s+local player_account_id = player:account_id\(\)\s+return players_data\[player_account_id\]' \
	"mission buffs player data is keyed by account id"
check_anchor_multiline \
	"scripts/managers/mission_buffs/mission_buffs_persistent_data.lua" \
	'MissionBuffsPersistentData\.have_all_players_chosen_family = function \(self\)\s+local players = Managers\.player:human_players\(\)' \
	"wave-one family gate checks humans only"
check_anchor_multiline \
	"scripts/managers/mission_buffs/horde_mission_buffs_manager.lua" \
	'HordeMissionBuffsManager\._manage_player_spawn = function \(self, player, is_respawn\)\s+local is_human = player:is_human_controlled\(\)\s+if not is_human or not self:_is_server_or_host\(\) then\s+return\s+end' \
	"horde player spawn skips bots"
check_anchor_multiline \
	"scripts/managers/mission_buffs/horde_mission_buffs_manager.lua" \
	'HordeMissionBuffsManager\._notify_buff_family_given_to_player = function \(self, player, buff_family_name\)[\s\S]*?elseif self:_is_hosting_client\(\) and is_player_hosting_client then\s+self\._local_player_active_buff_family = buff_family_name' \
	"family notification sets the host's active family"
check_anchor_multiline \
	"scripts/managers/mission_buffs/horde_mission_buffs_manager.lua" \
	'HordeMissionBuffsManager\.send_choice_options_to_player = function \(self, player, current_choice\)[\s\S]*?elseif self:_is_hosting_client\(\) and is_player_hosting_client then\s+self\._mission_buffs_ui_manager:queue_choice_selection_ui\(is_buff_family_choice, options, wave_num\)' \
	"choice options for the host peer open the host's choice UI"
for selector_loop in \
	'give_family_buff_to_all = function \(self, skip_notification\)' \
	'create_buff_family_choice_for_all = function \(self, num_choices\)' \
	'create_legendary_buff_choice_for_all = function \(self, wave_num, num_choices\)'; do
	check_anchor_multiline \
		"scripts/managers/mission_buffs/mission_buffs_selector.lua" \
		"MissionBuffsSelector\\.$selector_loop\\s+local players = Managers\\.player:human_players\\(\\)" \
		"selector loop walks humans only: ${selector_loop%% =*}"
done
for handler_loop in give_buff_to_all remove_buff_from_all; do
	check_anchor_multiline \
		"scripts/managers/mission_buffs/mission_buffs_handler.lua" \
		"MissionBuffsHandler\\.$handler_loop = function \\(self, buff_name\\)\\s+local players = Managers\\.player:human_players\\(\\)" \
		"handler loop walks humans only: $handler_loop"
done
check_anchor_multiline \
	"scripts/managers/mission_buffs/mission_buffs_selector.lua" \
	'self:create_legendary_buff_choice_for_player\(player, wave_num, num_choices\)\s+self:try_start_new_buff_choice_for_player\(player\)' \
	"legendary choice for all starts each player's choice"
check_anchor_multiline \
	"scripts/managers/mission_buffs/mission_buffs_selector.lua" \
	'MissionBuffsSelector\._get_player_key = function \(player\)\s+if player\.unique_id then\s+return player:unique_id\(\)' \
	"selector keys its start guard by unique id"
check_anchor_multiline \
	"scripts/managers/mission_buffs/mission_buffs_selector.lua" \
	'if num_options ~= 1 then\s+self\._mission_buffs_manager:send_choice_options_to_player\(player, new_choice\)' \
	"selector sends multi-option choices through the manager"
check_anchor_multiline \
	"scripts/managers/mission_buffs/mission_buffs_selector.lua" \
	'MissionBuffsSelector\.player_selected_buff_choice = function \(self, player, choice_index\)[\s\S]*?if is_buff_family_choice then\s+self:set_buff_family_for_player\(player, selected_choice_name, true\)\s+self:give_family_buff_to_player\(player\)\s+self\._mission_buffs_manager:check_catchup_for_new_player\(player\)\s+self\._mission_buffs_handler:check_if_all_players_chosen_family\(\)' \
	"family pick grants a family buff and catch-up"
check_anchor_multiline \
	"scripts/managers/mission_buffs/mission_buffs_handler.lua" \
	'MissionBuffsHandler\.check_if_all_players_chosen_family = function \(self\)\s+local all_players_have_chosen_family = self\._persistent_data:have_all_players_chosen_family\(\)' \
	"wave-one gate reads the human-only family check"
check_anchor_multiline \
	"scripts/managers/mission_buffs/mission_buffs_handler.lua" \
	'MissionBuffsHandler\.give_buff_to_player = function \(self, player, buff_name, skip_notification, skip_saving_buff_in_player_data\)\s+local player_unit = player\.player_unit\s+local is_human = player:is_human_controlled\(\)[\s\S]*?buff_extension:add_externally_controlled_buff\(buff_name, current_time\)' \
	"handler applies boons to the player's own unit for humans only"

check_minion_attack_damage_hooks

# Bot profile templates against the decompiled source: unknown or off-tree talents,
# unreachable nodes, exclusive-group clashes, the talent point budget, combat abilities
# and blitzes without BetterBots rules, and unregistered loadout weapons; plus talents the
# modules key behavior on that no build can have. The engine accepts all of these, so a
# game patch leaves them silent.
check_profile_templates() {
	local lua_bin output status=0 line reported=0

	lua_bin="$(command -v lua5.4 || command -v lua || command -v luajit || true)"
	if [[ -z "$lua_bin" ]]; then
		err "profile template check needs a Lua interpreter (lua5.4, lua, or luajit) in PATH"
		return
	fi

	output=$("$lua_bin" "$REPO_ROOT/scripts/profile_template_check.lua" "$REPO_ROOT" "$DECOMPILE_ROOT" 2>&1) || status=$?

	while IFS= read -r line; do
		if [[ "$line" == ERROR:\ * ]]; then
			err "${line#ERROR: }"
			reported=$((reported + 1))
		elif [[ -n "$line" ]]; then
			echo "$line"
		fi
	done <<< "$output"

	if ((status != 0 && (status != 1 || reported == 0))); then
		err "profile template check crashed (exit $status)"
	fi
}

check_profile_templates

echo ""
if ((errors > 0)); then
	echo "patch-check: $errors error(s)"
	exit 1
fi

echo "patch-check: all engine anchors present"

-- Engine API contract check, run by scripts/patch-check.sh.
--
-- A renamed or removed engine function does not fail at load time: DMF logs
-- "trying to hook function or method that doesn't exist" and skips the hook, a
-- direct call raises "attempt to call a nil value" at runtime, and a dropped action
-- input is discarded by ActionInputParser. No static check notices on its own
-- (1.13.0 removed `remaining_ability_cooldown` and the `combat_ability` inputs).
--
-- Five surfaces are verified against the decompiled source:
--   1. Production accesses: every `name:member(` / `name.member` where `name` is
--      bound to `ScriptUnit.(has_)extension(unit, "<system>")` must resolve to a
--      method or `self.<field>` of a class under
--      scripts/extension_systems/<system dir>/ (or one of its base classes). When
--      the binding's unit expression names an enemy (ENEMY_UNIT_TOKENS), the member
--      must also exist on a class that is not player-specific: many systems return
--      PlayerUnit*/Bot* classes for players and Minion* classes for enemies.
--      Manager lookups (`:system(...)` or `pcall(manager.system, manager, ...)`)
--      use only the system class registered in ExtensionSystemConfiguration.
--   2. Mock builder allowlists in tests/test_helper.lua must name members that
--      exist on the specific engine class each builder stands in for.
--   3. Queued inputs: every literal action input BetterBots queues or stores in a
--      sequence profile must be a key of some `action_inputs` table under
--      scripts/settings/, inputs listed together in one table must all be keys of a
--      single template file (plus the shared base_template_settings inputs), and
--      every literal raw input must be a slot wield input in
--      player_character_constants.lua.
--   4. Hooks: every `mod:hook`, `mod:hook_safe`, `mod:hook_origin` and module-local
--      `_wrap(target, "key", ...)` call must target a `Receiver.method = function`
--      that exists in the decompiled source (directly or through a base class).
--      Receivers that are local aliases resolve through HOOK_ALIASES.
--   5. Bot units marked non-local: vfx_suppression.lua sets is_local_unit = false
--      for bot units in the contexts NON_LOCAL_BOT_CONTEXTS lists. Engine code there
--      reads a non-local unit on the server as a remote client's and may call
--      RemotePlayer methods that BotPlayer lacks. No such call may run unguarded:
--      a direct `:method(` call fails, and a call into a required module fails when
--      it reaches one through functions BetterBots does not hook.
--
-- Receiver resolution for accesses: a binding in the same file wins; otherwise a
-- name bound to exactly one system anywhere in the mod is used, which covers
-- parameters and helper return values that reuse the conventional variable name.

local M = {}

-- System name -> extension_systems directory, only where it differs from the
-- system name minus "_system".
M.SYSTEM_DIRS = {
	interactor_system = "interaction",
}

-- tests/test_helper.lua builder -> engine class it doubles.
M.BUILDER_CLASSES = {
	make_player_unit_data_extension = "PlayerUnitDataExtension",
	make_minion_unit_data_extension = "MinionUnitDataExtension",
	make_player_locomotion_extension = "PlayerUnitLocomotionExtension",
	make_minion_locomotion_extension = "MinionLocomotionExtension",
	make_player_ability_extension = "PlayerUnitAbilityExtension",
	make_player_action_input_extension = "PlayerUnitActionInputExtension",
	make_bot_unit_input = "BotUnitInput",
	make_player_input_extension = "PlayerUnitInputExtension",
	make_bot_perception_extension = "BotPerceptionExtension",
	make_minion_perception_extension = "MinionPerceptionExtension",
	make_bot_behavior_extension = "BotBehaviorExtension",
	make_minion_behavior_extension = "MinionBehaviorExtension",
	make_interactor_extension = "InteractorExtension",
	make_smart_tag_extension = "SmartTagExtension",
	make_coherency_extension = "UnitCoherencyExtension",
	make_player_talent_extension = "PlayerUnitTalentExtension",
	make_player_buff_extension = "PlayerUnitBuffExtension",
	make_companion_spawner_extension = "CompanionSpawnerExtension",
	make_side_system_double = "SideSystem",
	make_smart_tag_system_double = "SmartTagSystem",
	make_liquid_area_system_double = "LiquidAreaSystem",
	make_group_system_double = "GroupSystem",
}

-- Unit expressions naming an enemy: any `_`/`.`-separated word in ENEMY_UNIT_TOKENS
-- and none in NON_ENEMY_UNIT_TOKENS, or a whole name in ENEMY_UNIT_NAMES. Chosen
-- from the mod's bindings: target_unit, target_enemy, enemy_unit, attacker_unit,
-- aim_unit, ping `candidate`, `last_tag.target`; ally_unit and station_unit are not.
M.ENEMY_UNIT_TOKENS = {
	target = true,
	enemy = true,
	minion = true,
	attacker = true,
	daemonhost = true,
	candidate = true,
}
M.NON_ENEMY_UNIT_TOKENS = {
	ally = true,
	player = true,
	bot = true,
	station = true,
}
M.ENEMY_UNIT_NAMES = {
	aim_unit = true,
}

-- Classes that only player units carry (PlayerUnit*, PlayerHusk*,
-- AuthoritativePlayerUnit*, Bot*). Every other class can sit on an enemy unit.
M.PLAYER_CLASS_PATTERNS = { "Player", "^Bot" }

-- Accesses on enemy-bound extensions to members that only player classes define,
-- keyed by mod file name, then `name.member`. Each needs a reason.
M.ENEMY_MEMBER_ALLOWLIST = {
	["grenade_aim.lua"] = {
		-- target_velocity() tests unit_data_extension.read_component before calling
		-- it; minion targets (MinionUnitDataExtension) fall through to locomotion_system.
		["unit_data_extension.read_component"] = "guarded by a read_component presence check",
	},
}

-- DMF hook helpers (`mod:<helper>(receiver, "method", ...)`) and module-local
-- wrappers that replace an engine field (`_wrap(target, "key", make_wrapper)`).
M.HOOK_HELPERS = { hook = true, hook_safe = true, hook_origin = true }
M.WRAP_HELPERS = { _wrap = true, _wrap_engine_field = true }

-- Hook receivers that are aliases for engine modules, keyed by mod file name then
-- receiver. Every listed module must define the hooked method. An entry is either a
-- list of module paths or `{ list = "NAME" }`, which takes the module paths from the
-- string literals of `local NAME = { ... }` in the hooking file, so a path added there
-- is checked without touching this table.
M.HOOK_ALIASES = {
	["bot_compensation.lua"] = {
		-- GAME_MODE_BUFF_HOOK_PATHS
		GameMode = {
			"scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective",
			"scripts/managers/game_mode/game_modes/game_mode_expedition",
		},
	},
	["condition_patch.lua"] = {
		-- bt_conditions aggregates bt_bot_conditions through _add_conditions, so the
		-- functions are defined once, in bt_bot_conditions.
		conditions = {
			"scripts/extension_systems/behavior/utilities/conditions/bt_bot_conditions",
		},
	},
	["revive_ability.lua"] = {
		-- RESCUE_INTERACTION_HOOK_PATHS
		Interaction = {
			"scripts/extension_systems/interaction/interactions/revive_interaction",
			"scripts/extension_systems/interaction/interactions/remove_net_interaction",
			"scripts/extension_systems/interaction/interactions/pull_up_interaction",
			"scripts/extension_systems/interaction/interactions/rescue_interaction",
		},
	},
	["skill_adaptation.lua"] = {
		-- install_game_mode_hooks: BetterBots.lua passes each game mode class.
		GameMode = {
			"scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective",
			"scripts/managers/game_mode/game_modes/game_mode_expedition",
			"scripts/managers/game_mode/game_modes/game_mode_survival",
		},
	},
	["smart_targeting.lua"] = {
		-- TARGETING_MODULE_PATHS
		TargetingActionModule = {
			"scripts/extension_systems/weapon/actions/modules/smart_target_targeting_action_module",
			"scripts/extension_systems/weapon/actions/modules/psyker_smite_targeting_action_module",
		},
	},
	["vfx_suppression.lua"] = {
		-- OWNER_GATED_EFFECT_TEMPLATE_PATHS: each `require`d effect template table has
		-- its start() wrapped.
		effect_template = { list = "OWNER_GATED_EFFECT_TEMPLATE_PATHS" },
	},
}

-- Hooks whose method argument is a field of each entry of a local literal list,
-- keyed by mod file name then receiver.
M.HOOK_METHOD_LISTS = {
	["bot_compensation.lua"] = {
		MinionAttack = { argument = "spec.method", list = "MINION_ATTACK_DAMAGE_HOOKS", field = "method" },
	},
}

-- Hook calls that are not engine targets, keyed by mod file name then the receiver
-- argument as written. Each needs a reason.
local WRAP_FORWARDER = "the module's _wrap helper forwarding to wrap_engine_field; its callers are checked"
M.HOOK_SKIPS = {
	["condition_patch.lua"] = { target = WRAP_FORWARDER },
	["revive_ability.lua"] = { target = WRAP_FORWARDER },
	["suppression_guard.lua"] = { target = WRAP_FORWARDER },
	["weapon_action.lua"] = { target = WRAP_FORWARDER },
}

-- Shared inputs that weapon templates merge in with
-- `table.add_missing(weapon_template.action_inputs, BaseTemplateSettings.action_inputs)`.
M.BASE_TEMPLATE_SETTINGS = "scripts/settings/equipment/weapon_templates/base_template_settings.lua"

-- Engine scripts that see BetterBots' is_local_unit = false for bot units (surface 5):
-- the wieldable and equipped slot scripts built from PlayerUnitVisualLoadoutExtension's
-- contexts, the ability effect scripts built from PlayerUnitAbilityExtension's context,
-- and the two extensions whose own _is_local_unit vfx_suppression.lua overwrites. The
-- effect templates in vfx_suppression.lua's OWNER_GATED_EFFECT_TEMPLATE_PATHS are added
-- at run time. A directory entry covers every script in it.
M.NON_LOCAL_BOT_CONTEXTS = {
	"scripts/extension_systems/visual_loadout/wieldable_slot_scripts",
	"scripts/extension_systems/visual_loadout/equipped_slot_scripts",
	"scripts/extension_systems/ability/equipped_ability_effect_scripts",
	"scripts/extension_systems/visual_loadout/player_unit_visual_loadout_extension.lua",
	"scripts/extension_systems/character_state_machine/character_state_machine_extension.lua",
}

local function shell_quote(value)
	return "'" .. value:gsub("'", "'\"'\"'") .. "'"
end

local function read_file(path)
	local handle = assert(io.open(path, "r"))
	local content = handle:read("*a")
	handle:close()
	return content
end

local function command_lines(command)
	local handle = assert(io.popen(command, "r"))
	local lines = {}
	for line in handle:lines() do
		lines[#lines + 1] = line
	end
	handle:close()
	return lines
end

local function lookup(entries_by_file, file_name, key)
	local entries = entries_by_file[file_name]
	return entries and key and entries[key]
end

-- Joins wrapped statements (stylua breaks long `a and b and c` chains and call
-- arguments across lines) so a binding and its system string share one line.
-- A line that opens a function body ends its statement: the body of a closure
-- passed as a call argument (`_wrap(t, "k", function(original)`) holds statements
-- of its own, and joining them would hide every binding after the first assignment.
-- Returns { { text = ..., line = first_line_number }, ... }.
function M.logical_lines(source)
	local result = {}
	local current
	local open_parens = 0

	local line_number = 0
	for raw in (source .. "\n"):gmatch("([^\n]*)\n") do
		line_number = line_number + 1
		local code = raw:gsub("%-%-.*$", "")
		local trimmed = code:match("^%s*(.-)%s*$")
		local continues = current
			and (
				open_parens > 0
				or trimmed:match("^and[%s(]")
				or trimmed:match("^or[%s(]")
				or trimmed:match("^[.:)]")
				or current.text:match("[=(,]%s*$")
				or current.text:match("%f[%w_]and%s*$")
				or current.text:match("%f[%w_]or%s*$")
			)

		if continues then
			current.text = current.text .. " " .. trimmed
		else
			current = { text = trimmed, line = line_number }
			result[#result + 1] = current
			open_parens = 0
		end

		local without_strings = trimmed:gsub('"[^"]*"', ""):gsub("'[^']*'", "")
		local _, opens = without_strings:gsub("%(", "")
		local _, closes = without_strings:gsub("%)", "")
		if without_strings:match("%f[%w_]function%s*[%w_.:]*%s*%b()$") then
			current = nil
			open_parens = 0
		else
			open_parens = math.max(0, open_parens + opens - closes)
		end
	end

	return result
end

-- Returns { { name, system, unit, manager, line }, ... } for literal system
-- bindings and local aliases, in source order. The manager flag distinguishes a
-- registered system from the per-unit extensions bearing the same system name.
function M.collect_binding_sites(source)
	local sites = {}
	local manager_bindings = {}
	for _, statement in ipairs(M.logical_lines(source)) do
		local text = statement.text
		local name = text:match("([%a_][%w_]*)%s*=[^=]")
		local manager_system = text:match(':%s*system%s*%(%s*"([%w_]+_system)"%s*%)')
			or text:match(":%s*system%s*%(%s*'([%w_]+_system)'%s*%)")
		local receiver, argument, quote, protected_system =
			text:match("pcall%s*%(%s*([%w_.]+)%.system%s*,%s*([%w_.]+)%s*,%s*([\"'])([%w_]+_system)%3%s*%)")
		if receiver and receiver == argument and quote then
			manager_system = protected_system
		end
		local alias = text:match("=%s*([%a_][%w_]*)%s*$")
		manager_system = manager_system or (alias and manager_bindings[alias])
		if name then
			manager_bindings[name] = manager_system
		end
		if name and manager_system then
			sites[#sites + 1] = { name = name, system = manager_system, manager = true, line = statement.line }
		elseif text:find("[Ee]xtension%s*%(") then
			local systems = {}
			local count = 0
			local only_system, unit
			for unit_text, system in text:gmatch('[Ee]xtension%s*%(([^()]-),%s*"([%w_]+_system)"%s*%)') do
				if not systems[system] then
					systems[system] = true
					count = count + 1
				end
				only_system = system
				unit = unit_text:match("^%s*(.-)%s*$")
			end
			if name and count == 1 then
				sites[#sites + 1] = { name = name, system = only_system, unit = unit, line = statement.line }
			end
		end
	end
	return sites
end

function M.is_enemy_unit_expression(text)
	if M.ENEMY_UNIT_NAMES[text] then
		return true
	end
	local enemy = false
	for word in text:lower():gmatch("%a+") do
		if M.NON_ENEMY_UNIT_TOKENS[word] then
			return false
		end
		enemy = enemy or M.ENEMY_UNIT_TOKENS[word] == true
	end
	return enemy
end

-- Mod-namespaced markers BetterBots stores on engine objects (`self._betterbots_player_unit`,
-- `__bb_*` sentinels) are not engine API.
local function is_mod_owned(member)
	return member:sub(1, 12) == "_betterbots_" or member:sub(1, 4) == "__bb"
end

-- Returns { { name, member, line }, ... } for `name:member(` calls and `name.member`
-- reads. Assignments are writes, not API reads, and are skipped. Receivers that
-- are themselves fields (`Managers.state.extension:system()`) are skipped: their
-- variable name says nothing about which engine object they hold. Matching runs on
-- the whole file so calls wrapped before `:` or `(` are still seen; `line` is the
-- line holding the member name.
function M.collect_accesses(source)
	local stripped = {}
	for raw in (source .. "\n"):gmatch("([^\n]*)\n") do
		stripped[#stripped + 1] = raw:gsub('"[^"]*"', '""'):gsub("'[^']*'", "''"):gsub("%-%-.*$", "")
	end
	local code = table.concat(stripped, "\n")

	local accesses = {}
	local line_number = 1
	local counted_to = 0
	for start, name, separator, member_start, member, rest in
		code:gmatch("()([%a_][%w_]*)%s*([.:])%s*()([%a_][%w_]*)()")
	do
		local receiver_is_field = code:sub(math.max(1, start - 256), start - 1):match("[.:]%s*$")
		local tail = code:sub(rest, rest + 64)
		local is_read = separator == "." and not tail:match("^%s*=[^=]")
		local is_call = separator == ":" and tail:match("^%s*%(")
		if not receiver_is_field and (is_read or is_call) and not is_mod_owned(member) then
			local _, newlines = code:sub(counted_to + 1, member_start - 1):gsub("\n", "")
			line_number = line_number + newlines
			counted_to = member_start - 1
			accesses[#accesses + 1] = { name = name, member = member, line = line_number }
		end
	end
	return accesses
end

-- Returns builder -> { member, ... } from `_apply_audited_overrides("builder", ..., { member = true })`.
function M.collect_builder_allowlists(source)
	local allowlists = {}
	for builder, body in source:gmatch('_apply_audited_overrides%("([%w_]+)"[^{]-(%b{})') do
		local members = {}
		for member in body:gmatch("([%a_][%w_]*)%s*=%s*true") do
			members[#members + 1] = member
		end
		allowlists[builder] = members
	end
	return allowlists
end

-- Engine index over the decompiled checkout. Members are methods defined as
-- `Class.name = function` plus every `self.name =` assignment in the class file,
-- inherited through `class("Name", "Base")`.
function M.new_engine_index(decompile_root)
	local index = { root = decompile_root, classes = {}, members_cache = {}, manager_classes = {} }
	local registry = io.open(decompile_root .. "/scripts/extension_systems/extension_system_configuration.lua", "r")
	if registry then
		local source = registry:read("*a")
		registry:close()
		for system, class_name in source:gmatch('{%s*"([%w_]+_system)"%s*,%s*"([%w_]+)"%s*,') do
			index.manager_classes[system] = class_name
		end
	end

	local declarations = command_lines(
		"rg -n --no-heading -o "
			.. shell_quote('class\\("[A-Za-z0-9_]+"(, *"[A-Za-z0-9_]+")?\\)')
			.. " -g '*.lua' "
			.. shell_quote(decompile_root .. "/scripts")
	)
	for _, line in ipairs(declarations) do
		local path, declaration = line:match("^(.-):%d+:(.*)$")
		local name = declaration and declaration:match('^class%("([%w_]+)"')
		if name and not index.classes[name] then
			index.classes[name] = {
				path = path,
				base = declaration:match('^class%("[%w_]+",%s*"([%w_]+)"'),
			}
		end
	end

	return index
end

function M.class_members(index, class_name)
	local cached = index.members_cache[class_name]
	if cached then
		return cached
	end

	local members = {}
	index.members_cache[class_name] = members
	local class = index.classes[class_name]
	if not class then
		return members
	end

	local source = read_file(class.path)
	local escaped = class_name:gsub("%p", "%%%0")
	for member in source:gmatch("\n" .. escaped .. "%.([%a_][%w_]*)%s*=%s*function") do
		members[member] = true
	end
	for member in source:gmatch("self%.([%a_][%w_]*)%s*=[^=]") do
		members[member] = true
	end
	if class.base then
		for member in pairs(M.class_members(index, class.base)) do
			members[member] = true
		end
	end

	return members
end

local function is_player_class(class_name)
	for _, pattern in ipairs(M.PLAYER_CLASS_PATTERNS) do
		if class_name:find(pattern) then
			return true
		end
	end
	return false
end

-- Members of every class under the system's directory; with `enemy_only`, only of
-- classes that are not player-specific. Returns nil when the directory has no class.
function M.system_members(index, system, enemy_only)
	local dir = M.SYSTEM_DIRS[system] or system:gsub("_system$", "")
	local prefix = index.root .. "/scripts/extension_systems/" .. dir .. "/"
	local members = {}
	local found_class = false
	for class_name, class in pairs(index.classes) do
		if class.path:sub(1, #prefix) == prefix then
			found_class = true
			if not (enemy_only and is_player_class(class_name)) then
				for member in pairs(M.class_members(index, class_name)) do
					members[member] = true
				end
			end
		end
	end
	return found_class and members or nil, dir
end

-- Every top-level `Name.method = function` definition under scripts/, by name and
-- by module path (`scripts/...` without `.lua`). `fields_by_module` adds the
-- one-tab-indented `field = function` entries of a module's top-level table
-- literals (effect templates return `local effect_template = { start = function ...`).
function M.collect_engine_functions(decompile_root)
	local functions = { by_name = {}, by_module = {}, fields_by_module = {} }
	local prefix = decompile_root .. "/"
	local function module_of(path)
		return (path:sub(#prefix + 1):gsub("%.lua$", ""))
	end
	local lines = command_lines(
		"rg -n --no-heading -g '*.lua' "
			.. shell_quote("^[A-Za-z_][A-Za-z0-9_]*\\.[A-Za-z_][A-Za-z0-9_]*\\s*=\\s*function")
			.. " "
			.. shell_quote(decompile_root .. "/scripts")
	)
	for _, line in ipairs(lines) do
		local path, name, method = line:match("^(.-):%d+:([%a_][%w_]*)%.([%a_][%w_]*)")
		if path then
			local by_name = functions.by_name[name] or {}
			functions.by_name[name] = by_name
			by_name[method] = true
			local module = module_of(path)
			local by_module = functions.by_module[module] or {}
			functions.by_module[module] = by_module
			by_module[method] = true
		end
	end
	local field_lines = command_lines(
		"rg -n --no-heading -g '*.lua' "
			.. shell_quote("^\\t[A-Za-z_][A-Za-z0-9_]*\\s*=\\s*function")
			.. " "
			.. shell_quote(decompile_root .. "/scripts")
	)
	for _, line in ipairs(field_lines) do
		local path, field = line:match("^(.-):%d+:\t([%a_][%w_]*)")
		if path then
			local module = module_of(path)
			local fields = functions.fields_by_module[module] or {}
			functions.fields_by_module[module] = fields
			fields[field] = true
		end
	end
	return functions
end

-- True when `name.method` is defined on the named table or class, or inherited
-- through `class("Name", "Base")`.
local function engine_defines(index, functions, name, method)
	local seen = {}
	while name and not seen[name] do
		seen[name] = true
		local methods = functions.by_name[name]
		if methods and methods[method] then
			return true
		end
		name = index.classes[name] and index.classes[name].base
	end
	return false
end

local function module_defines(index, functions, module, method)
	local methods = functions.by_module[module]
	if methods and methods[method] then
		return true
	end
	local fields = functions.fields_by_module[module]
	if fields and fields[method] then
		return true
	end
	local path = index.root .. "/" .. module .. ".lua"
	for _, class in pairs(index.classes) do
		if class.path == path and class.base and engine_defines(index, functions, class.base, method) then
			return true
		end
	end
	return false
end

-- Returns `code` with comments blanked and `masked`, the same with string contents
-- blanked too. Both keep every character position and line of `source`.
local function blank_comments(source)
	local code_lines, masked_lines = {}, {}
	for raw in (source .. "\n"):gmatch("([^\n]*)\n") do
		local masked = raw:gsub('"[^"]*"', function(text)
			return '"' .. ("x"):rep(#text - 2) .. '"'
		end):gsub("'[^']*'", function(text)
			return "'" .. ("x"):rep(#text - 2) .. "'"
		end)
		local comment = masked:find("--", 1, true)
		if comment then
			local blank = (" "):rep(#raw - comment + 1)
			code_lines[#code_lines + 1] = raw:sub(1, comment - 1) .. blank
			masked_lines[#masked_lines + 1] = masked:sub(1, comment - 1) .. blank
		else
			code_lines[#code_lines + 1] = raw
			masked_lines[#masked_lines + 1] = masked
		end
	end
	return table.concat(code_lines, "\n"), table.concat(masked_lines, "\n")
end

local function line_at(source, position)
	local _, newlines = source:sub(1, position - 1):gsub("\n", "")
	return newlines + 1
end

-- Splits a parenthesised argument list on top-level commas.
local function split_arguments(list)
	local arguments = {}
	local depth, quote, start = 0, nil, 2
	for i = 2, #list - 1 do
		local char = list:sub(i, i)
		if quote then
			if char == quote and list:sub(i - 1, i - 1) ~= "\\" then
				quote = nil
			end
		elseif char == '"' or char == "'" then
			quote = char
		elseif char == "(" or char == "{" then
			depth = depth + 1
		elseif char == ")" or char == "}" then
			depth = depth - 1
		elseif char == "," and depth == 0 then
			arguments[#arguments + 1] = list:sub(start, i - 1)
			start = i + 1
		end
	end
	arguments[#arguments + 1] = list:sub(start, #list - 1)
	return arguments
end

-- Returns up to `count` trimmed arguments of the call whose `(` is at `open`
-- (`masked` has string contents blanked, so commas inside strings do not split).
-- Stops early so hook bodies are never scanned.
local function leading_arguments(code, masked, open, count)
	local arguments = {}
	local depth, start = 0, open + 1
	local position = open + 1
	while #arguments < count do
		local found, char = masked:match("()([(){}%[%],])", position)
		if not found then
			break
		end
		if char == "(" or char == "{" or char == "[" then
			depth = depth + 1
		elseif depth > 0 and char ~= "," then
			depth = depth - 1
		elseif depth == 0 then
			arguments[#arguments + 1] = code:sub(start, found - 1):match("^%s*(.-)%s*$")
			if char ~= "," then
				break
			end
			start = found + 1
		end
		position = found + 1
	end
	return arguments
end

local function string_literal(text)
	return text and select(2, text:match("^([\"'])([%a_][%w_]*)%1$"))
end

-- Returns { { helper, receiver, receiver_text, method, method_text, line }, ... } for
-- every DMF hook call and wrap helper call. `receiver` is set when the first
-- argument is an identifier or a string literal (a global name), `method` when the
-- second is a string literal. Hook and wrap helper definitions are not calls.
function M.collect_hooks(source)
	local code, masked = blank_comments(source)
	local hooks = {}

	local function add(position, helper, open)
		local arguments = leading_arguments(code, masked, open, 2)
		local receiver_text = arguments[1] or ""
		hooks[#hooks + 1] = {
			helper = helper,
			receiver = receiver_text:match("^[%a_][%w_]*$") or string_literal(receiver_text),
			receiver_text = receiver_text,
			method = string_literal(arguments[2]),
			method_text = arguments[2] or "",
			line = line_at(code, position),
		}
	end

	for position, helper, open in masked:gmatch("()[%a_][%w_]*%s*:%s*([%a_][%w_]*)%s*()%(") do
		if
			M.HOOK_HELPERS[helper] and not masked:sub(math.max(1, position - 64), position - 1):match("function%s+$")
		then
			add(position, helper, open)
		end
	end
	for position, helper, open in masked:gmatch("()([%a_][%w_]*)%s*()%(") do
		if M.WRAP_HELPERS[helper] then
			local before = masked:sub(math.max(1, position - 64), position - 1)
			if not (before:match("function%s+$") or before:match("[.:]%s*$")) then
				add(position, helper, open)
			end
		end
	end

	table.sort(hooks, function(a, b)
		return a.line < b.line
	end)
	return hooks
end

-- Returns { name, ... } of every `field = "name"` inside `local <list_name> = { ... }`.
function M.collect_listed_methods(source, list_name, field)
	local methods = {}
	local body = source:match("local%s+" .. list_name .. "%s*=%s*(%b{})")
	if body then
		for _, name in body:gmatch(field .. "%s*=%s*([\"'])([%a_][%w_]*)%1") do
			methods[#methods + 1] = name
		end
	end
	return methods
end

-- Returns { "path", ... } of every string literal inside `local <list_name> = { ... }`.
function M.collect_listed_paths(source, list_name)
	local paths = {}
	local code = blank_comments(source)
	local body = code:match("local%s+" .. list_name .. "%s*=%s*(%b{})")
	if body then
		for _, path in body:gmatch("([\"'])([^\"']+)%1") do
			paths[#paths + 1] = path
		end
	end
	return paths
end

-- Field or constant names (any case) ending in `_input` hold one input: a raw input
-- when a whole `_`-separated suffix is one of RAW_INPUT_SUFFIXES (`raw_input`,
-- `wield_input`, `GRENADE_WIELD_RAW_INPUT`), otherwise an action input
-- (`action_input`, `start_input`, `unwield_input`, ...). Lowercase `*_inputs`
-- lists hold action inputs.
M.RAW_INPUT_SUFFIXES = { "raw_input", "wield_input" }

local function input_kind(name)
	local lowered = name:lower()
	if not lowered:match("^[a-z][a-z_]*_input$") then
		return nil
	end
	for _, suffix in ipairs(M.RAW_INPUT_SUFFIXES) do
		if lowered == suffix or lowered:sub(-#suffix - 1) == "_" .. suffix then
			return "raw"
		end
	end
	return "action"
end

-- Queue helpers -> argument positions holding the action input and the raw input.
M.QUEUE_CALLS = {
	bot_queue_action_input = { action = 2, raw = 3 },
	_queue_weapon_action_input = { action = 2, raw = 3 },
	queue_weapon_input = { action = 2 },
}

-- Returns { open_position, close_position } for every `{ ... }` in `masked`.
local function table_spans(masked)
	local spans, stack = {}, {}
	for position, char in masked:gmatch("()([{}])") do
		if char == "{" then
			stack[#stack + 1] = position
		elseif #stack > 0 then
			spans[#spans + 1] = { stack[#stack], position }
			stack[#stack] = nil
		end
	end
	return spans
end

local function enclosing_table(spans, position)
	local best
	for _, span in ipairs(spans) do
		if span[1] < position and position < span[2] and (not best or span[1] > best) then
			best = span[1]
		end
	end
	return best
end

local function is_table_field(masked, position)
	return masked:sub(math.max(1, position - 256), position - 1):match("[{,;]%s*$") ~= nil
end

-- Returns { { kind = "action" | "raw", name, line, group }, ... } for literal inputs
-- in `*_input = "x"` fields and constants, `*_inputs = { "x", ... }` lists, and
-- QUEUE_CALLS arguments. Action inputs that are fields of the same table (including
-- the strings of an `*_inputs` list field) share a `group`; a standalone
-- `*_inputs` list is its own group.
function M.collect_queued_inputs(source)
	local code, masked = blank_comments(source)
	local spans = table_spans(masked)
	local inputs = {}

	for position, field, _, name in code:gmatch("()([%a_][%w_]*)%s*=%s*([\"'])([%w_]+)%3") do
		local kind = input_kind(field)
		if kind then
			local group = kind == "action" and is_table_field(masked, position) and enclosing_table(spans, position)
				or nil
			inputs[#inputs + 1] = { kind = kind, name = name, line = line_at(code, position), group = group }
		end
	end

	for position, body in code:gmatch("()[a-z][a-z_]*_inputs%s*=%s*(%b{})") do
		local group = is_table_field(masked, position) and enclosing_table(spans, position) or position
		for _, name in body:gmatch("([\"'])([%w_]+)%1") do
			inputs[#inputs + 1] = { kind = "action", name = name, line = line_at(code, position), group = group }
		end
	end

	for helper, positions in pairs(M.QUEUE_CALLS) do
		for position, list in code:gmatch("()%f[%w_]" .. helper .. "%s*(%b())") do
			local arguments = split_arguments(list)
			for kind, index in pairs(positions) do
				local name = arguments[index] and select(2, arguments[index]:match("^%s*([\"'])([%w_]+)%1%s*$"))
				if name then
					inputs[#inputs + 1] = { kind = kind, name = name, line = line_at(code, position) }
				end
			end
		end
	end

	return inputs
end

-- Action inputs per settings file: keys of every `action_inputs = { ... }` table
-- (including `combat_ability_action_inputs`, generator `base_template.action_inputs`)
-- and `action_inputs.<name> =` additions. Returns the per-file key sets, the
-- base_template_settings keys every weapon template merges in, and their union.
function M.collect_template_action_inputs(decompile_root)
	local templates, base, defined = {}, {}, {}
	local base_path = decompile_root .. "/" .. M.BASE_TEMPLATE_SETTINGS
	local files =
		command_lines("rg --files -g '*.lua' " .. shell_quote(decompile_root .. "/scripts/settings") .. " 2>/dev/null")
	for _, path in ipairs(files) do
		local source = read_file(path)
		local keys = {}
		for body in source:gmatch("action_inputs%s*=%s*(%b{})") do
			local top_level = body:sub(2, -2):gsub("%b{}", "{}")
			for name in top_level:gmatch("([%a_][%w_]*)%s*=") do
				keys[name] = true
			end
		end
		for name in source:gmatch("action_inputs%.([%a_][%w_]*)%s*=[^=]") do
			keys[name] = true
		end
		if next(keys) then
			templates[#templates + 1] = keys
			if path == base_path then
				base = keys
			end
			for name in pairs(keys) do
				defined[name] = true
			end
		end
	end
	return templates, base, defined
end

local function shared_by_template(names, templates, base)
	for _, keys in ipairs(templates) do
		local all = true
		for name in pairs(names) do
			if not (keys[name] or base[name]) then
				all = false
				break
			end
		end
		if all then
			return true
		end
	end
	return false
end

-- Raw inputs: every string in a `wield_inputs = { ... }` table of
-- player_character_constants.lua (per-slot pressed/hold/released and the shared
-- wield list).
function M.collect_raw_wield_inputs(decompile_root)
	local defined = {}
	local path = decompile_root .. "/scripts/settings/player_character/player_character_constants.lua"
	local handle = io.open(path, "r")
	if not handle then
		return defined
	end
	local source = handle:read("*a")
	handle:close()
	for body in source:gmatch("wield_inputs%s*=%s*(%b{})") do
		for name in body:gmatch('"([%w_]+)"') do
			defined[name] = true
		end
	end
	return defined
end

local function preceding_site(sites, name, line)
	local found
	for _, site in ipairs(sites) do
		if site.line > line then
			break
		end
		if site.name == name then
			found = site
		end
	end
	return found
end

-- Checks one hook call. `used` records matched table entries for the stale check.
local function check_hook(context, file, hook)
	local errors, summary, used = context.errors, context.summary, context.used
	local index, functions = context.index, context.functions
	local where = string.format("%s:%d:", file.relative, hook.line)

	if lookup(M.HOOK_SKIPS, file.name, hook.receiver_text) then
		used["HOOK_SKIPS:" .. file.name .. ":" .. hook.receiver_text] = true
		summary.hook_skips = summary.hook_skips + 1
		return
	end

	local methods
	if hook.method then
		methods = { hook.method }
	else
		local list = lookup(M.HOOK_METHOD_LISTS, file.name, hook.receiver)
		if not (list and list.argument == hook.method_text) then
			errors[#errors + 1] = string.format(
				"%s %s on %s passes non-literal method %s"
					.. " (add it to HOOK_METHOD_LISTS or HOOK_SKIPS in scripts/engine_api_check.lua)",
				where,
				hook.helper,
				hook.receiver_text,
				hook.method_text
			)
			return
		end
		used["HOOK_METHOD_LISTS:" .. file.name .. ":" .. hook.receiver] = true
		methods = M.collect_listed_methods(file.source, list.list, list.field)
		if #methods == 0 then
			errors[#errors + 1] =
				string.format("%s hook method list %s has no %s entries", where, list.list, list.field)
			return
		end
	end

	local modules = lookup(M.HOOK_ALIASES, file.name, hook.receiver)
	if modules then
		used["HOOK_ALIASES:" .. file.name .. ":" .. hook.receiver] = true
		summary.hook_aliases = summary.hook_aliases + 1
		if modules.list then
			local list_name = modules.list
			modules = M.collect_listed_paths(file.source, list_name)
			if #modules == 0 then
				errors[#errors + 1] = string.format("%s hook module list %s has no paths", where, list_name)
				return
			end
		end
	elseif not (hook.receiver and (functions.by_name[hook.receiver] or index.classes[hook.receiver])) then
		errors[#errors + 1] = string.format(
			"%s cannot resolve %s receiver %s to an engine table"
				.. " (add it to HOOK_ALIASES or HOOK_SKIPS in scripts/engine_api_check.lua)",
			where,
			hook.helper,
			hook.receiver_text
		)
		return
	end

	for _, method in ipairs(methods) do
		summary.hooks = summary.hooks + 1
		if modules then
			for _, module in ipairs(modules) do
				context.hooked[module .. ":" .. method] = true
				if not module_defines(index, functions, module, method) then
					errors[#errors + 1] =
						string.format("%s hooked %s.%s is not defined by %s", where, hook.receiver, method, module)
				end
			end
		else
			context.hooked[hook.receiver .. "." .. method] = true
			if not engine_defines(index, functions, hook.receiver, method) then
				errors[#errors + 1] = string.format(
					"%s hooked %s.%s is not defined in the decompiled source",
					where,
					hook.receiver,
					method
				)
			end
		end
	end
end

-- Entries of a per-file table whose file was scanned but that matched nothing.
local function report_stale(errors, used, scanned, table_name, entries_by_file)
	for file_name, entries in pairs(entries_by_file) do
		if scanned[file_name] then
			for key in pairs(entries) do
				if not used[table_name .. ":" .. file_name .. ":" .. key] then
					errors[#errors + 1] = string.format(
						"scripts/engine_api_check.lua: %s entry %s for %s matches nothing (remove it)",
						table_name,
						key,
						file_name
					)
				end
			end
		end
	end
end

-- Methods RemotePlayer defines and BotPlayer (with its HumanPlayer base) lacks, or nil
-- when either class is missing.
local function remote_only_methods(index, functions)
	local remote = functions.by_name.RemotePlayer
	if not remote or not index.classes.BotPlayer then
		return nil
	end
	local methods = {}
	for method in pairs(remote) do
		if not engine_defines(index, functions, "BotPlayer", method) then
			methods[method] = true
		end
	end
	return methods
end

-- `local Name = require("path")` bindings of a source.
local function required_modules(code)
	local requires = {}
	for name, path in code:gmatch("local%s+([%a_][%w_]*)%s*=%s*require%(%s*[\"']([^\"']+)[\"']%s*%)") do
		requires[name] = path
	end
	return requires
end

-- Calls in `masked` text: each `Name.func(` (dotted) and each bare `func(`.
local function scan_calls(masked, on_dotted, on_bare)
	for position, name, func in masked:gmatch("()([%a_][%w_]*)%.([%a_][%w_]*)%s*%(") do
		if not masked:sub(position - 1, position - 1):match("[%w_.:]") then
			on_dotted(position, name, func)
		end
	end
	if on_bare then
		for position, func in masked:gmatch("()([%a_][%w_]*)%s*%(") do
			if not masked:sub(position - 1, position - 1):match("[%w_.:]") then
				on_bare(position, func)
			end
		end
	end
end

-- Top-level functions of an engine module: `Name.func = function` (exported) and
-- `local function func` / `function func` (local), each with the RemotePlayer-only
-- method its body calls directly and the functions it calls. Cached per module.
local function analyze_module(context, module)
	local cached = context.modules[module]
	if cached ~= nil then
		return cached or nil
	end
	local handle = io.open(context.decompile_root .. "/" .. module .. ".lua", "r")
	if not handle then
		context.modules[module] = false
		return nil
	end
	local code, masked = blank_comments(handle:read("*a"))
	handle:close()
	local info = { nodes = {}, exported = {}, requires = required_modules(code), tables = {} }
	local bodies = {}
	for name, func, body in ("\n" .. masked):gmatch("\n([%a_][%w_]*)%.([%a_][%w_]*)%s*=%s*function(.-)\nend%f[^%w_]") do
		info.tables[name] = true
		info.exported[func] = name .. "." .. func
		bodies[#bodies + 1] = { key = name .. "." .. func, table_name = name, func = func, body = body }
	end
	for func, body in ("\n" .. masked):gmatch("\nlocal%s+function%s+([%a_][%w_]*)(.-)\nend%f[^%w_]") do
		bodies[#bodies + 1] = { key = func, body = body }
	end
	for func, body in ("\n" .. masked):gmatch("\nfunction%s+([%a_][%w_]*)(.-)\nend%f[^%w_]") do
		bodies[#bodies + 1] = { key = func, body = body }
	end
	local locals = {}
	for _, entry in ipairs(bodies) do
		if not entry.table_name then
			locals[entry.key] = true
		end
	end
	for _, entry in ipairs(bodies) do
		local node = { table_name = entry.table_name, func = entry.func, calls = {} }
		for method in entry.body:gmatch(":%s*([%a_][%w_]*)%s*%(") do
			if context.remote_only[method] then
				node.direct = method
			end
		end
		scan_calls(entry.body, function(_, name, func)
			if info.tables[name] then
				node.calls[#node.calls + 1] = { module = module, func = func }
			elseif info.requires[name] then
				node.calls[#node.calls + 1] = { module = info.requires[name], func = func }
			end
		end, function(_, func)
			if locals[func] then
				node.calls[#node.calls + 1] = { module = module, key = func }
			end
		end)
		info.nodes[entry.key] = node
	end
	context.modules[module] = info
	return info
end

-- Follows calls from `module`.`func` (exported) or the local `key` until one reaches a
-- RemotePlayer-only method call without passing a function BetterBots hooks. Returns
-- "module key calls :method()" for the first such call, or nil.
local function find_unguarded(context, module, func, key, visited)
	local info = analyze_module(context, module)
	key = key or (info and info.exported[func])
	local node = info and key and info.nodes[key]
	local id = module .. "|" .. tostring(key)
	if not node or visited[id] then
		return nil
	end
	visited[id] = true
	if
		node.table_name
		and (context.hooked[node.table_name .. "." .. node.func] or context.hooked[module .. ":" .. node.func])
	then
		return nil
	end
	if node.direct then
		return string.format("%s %s calls :%s()", module, key, node.direct)
	end
	for _, call in ipairs(node.calls) do
		local found = find_unguarded(context, call.module, call.func, call.key, visited)
		if found then
			return found
		end
	end
	return nil
end

local function check_non_local_bot_contexts(context, sources)
	local errors, summary, root = context.errors, context.summary, context.decompile_root
	context.remote_only = remote_only_methods(context.index, context.functions)
	if not context.remote_only then
		errors[#errors + 1] = "found no RemotePlayer or BotPlayer class under scripts/ (parser drift)"
		return
	end
	context.modules = {}

	local files = {}
	for _, entry in ipairs(M.NON_LOCAL_BOT_CONTEXTS) do
		local found = entry:match("%.lua$")
				and command_lines("ls " .. shell_quote(root .. "/" .. entry) .. " 2>/dev/null")
			or command_lines("rg --files -g '*.lua' " .. shell_quote(root .. "/" .. entry) .. " 2>/dev/null | sort")
		if #found == 0 then
			errors[#errors + 1] = string.format("non-local bot context %s has no scripts (parser drift)", entry)
		end
		for _, path in ipairs(found) do
			files[#files + 1] = path:sub(#root + 2)
		end
	end
	for _, file in ipairs(sources) do
		if file.name == "vfx_suppression.lua" then
			for _, module in ipairs(M.collect_listed_paths(file.source, "OWNER_GATED_EFFECT_TEMPLATE_PATHS")) do
				files[#files + 1] = module .. ".lua"
			end
		end
	end

	for _, relative in ipairs(files) do
		local handle = io.open(root .. "/" .. relative, "r")
		if handle then
			summary.non_local_scripts = summary.non_local_scripts + 1
			local code, masked = blank_comments(handle:read("*a"))
			handle:close()
			for position, method in masked:gmatch("():%s*([%a_][%w_]*)%s*%(") do
				if context.remote_only[method] then
					errors[#errors + 1] = string.format(
						"%s:%d: calls RemotePlayer-only :%s(), which BotPlayer lacks, where BetterBots"
							.. " marks bot units non-local (vfx_suppression.lua)",
						relative,
						line_at(masked, position),
						method
					)
				end
			end
			local requires = required_modules(code)
			scan_calls(masked, function(position, name, func)
				local module = requires[name]
				if not module then
					return
				end
				summary.non_local_calls = summary.non_local_calls + 1
				local found = find_unguarded(context, module, func, nil, {})
				if found then
					errors[#errors + 1] = string.format(
						"%s:%d: %s.%s reaches a RemotePlayer-only method BotPlayer lacks (%s) where"
							.. " BetterBots marks bot units non-local (vfx_suppression.lua); hook a function"
							.. " on that path to skip it for bots",
						relative,
						line_at(masked, position),
						name,
						func,
						found
					)
				end
			end)
		end
	end
end

-- Runs all five checks. Returns errors (list of strings) and a summary table.
function M.run(repo_root, decompile_root)
	local index = M.new_engine_index(decompile_root)
	local errors = {}
	local summary = {
		accesses = 0,
		systems = 0,
		enemy_accesses = 0,
		builder_members = 0,
		queued_inputs = 0,
		input_sequences = 0,
		hooks = 0,
		hook_aliases = 0,
		hook_skips = 0,
		non_local_scripts = 0,
		non_local_calls = 0,
	}
	local used = {}

	local mod_files =
		command_lines("rg --files -g '*.lua' " .. shell_quote(repo_root .. "/scripts/mods/BetterBots") .. " | sort")
	local sources = {}
	local scanned = {}
	local global_bindings = {}
	local ambiguous = {}
	for _, path in ipairs(mod_files) do
		local source = read_file(path)
		local sites = M.collect_binding_sites(source)
		local bindings = {}
		for _, site in ipairs(sites) do
			bindings[site.name] = site
		end
		local relative = path:sub(#repo_root + 2)
		local name = relative:match("[^/]+$")
		scanned[name] = true
		sources[#sources + 1] = {
			path = path,
			relative = relative,
			name = name,
			source = source,
			sites = sites,
			bindings = bindings,
		}
		for binding_name, site in pairs(bindings) do
			local global_site = global_bindings[binding_name]
			if global_site and (global_site.system ~= site.system or global_site.manager ~= site.manager) then
				ambiguous[binding_name] = true
			end
			global_bindings[binding_name] = site
		end
	end
	for name in pairs(ambiguous) do
		global_bindings[name] = nil
	end

	local system_cache = {}
	local enemy_cache = {}
	local seen_systems = {}
	for _, file in ipairs(sources) do
		for _, access in ipairs(M.collect_accesses(file.source)) do
			local local_site = preceding_site(file.sites, access.name, access.line)
			local binding = local_site or file.bindings[access.name] or global_bindings[access.name]
			if binding and binding.manager then
				local system = binding.system
				local class_name = index.manager_classes[system]
				seen_systems[system] = true
				summary.accesses = summary.accesses + 1
				if not class_name or not index.classes[class_name] then
					errors[#errors + 1] = string.format(
						"%s:%d: %s has no registered engine system class",
						file.relative,
						access.line,
						system
					)
				elseif not M.class_members(index, class_name)[access.member] then
					errors[#errors + 1] = string.format(
						"%s:%d: %s.%s not found on %s (%s)",
						file.relative,
						access.line,
						access.name,
						access.member,
						class_name,
						system
					)
				end
			elseif binding then
				local system = binding.system
				if system_cache[system] == nil then
					local members, dir = M.system_members(index, system)
					system_cache[system] = members or false
					if not members then
						errors[#errors + 1] = string.format(
							"%s used by BetterBots has no engine classes under scripts/extension_systems/%s/"
								.. " (add it to SYSTEM_DIRS in scripts/engine_api_check.lua)",
							system,
							dir
						)
					end
				end
				local members = system_cache[system]
				seen_systems[system] = true
				summary.accesses = summary.accesses + 1
				if members and not members[access.member] then
					errors[#errors + 1] = string.format(
						"%s:%d: %s.%s not found on any %s engine class",
						file.relative,
						access.line,
						access.name,
						access.member,
						system
					)
				elseif members and local_site and M.is_enemy_unit_expression(local_site.unit) then
					summary.enemy_accesses = summary.enemy_accesses + 1
					if enemy_cache[system] == nil then
						enemy_cache[system] = M.system_members(index, system, true)
					end
					local key = access.name .. "." .. access.member
					local on_enemy_class = enemy_cache[system][access.member]
					local allowlisted = not on_enemy_class and lookup(M.ENEMY_MEMBER_ALLOWLIST, file.name, key)
					if allowlisted then
						used["ENEMY_MEMBER_ALLOWLIST:" .. file.name .. ":" .. key] = true
					elseif not on_enemy_class then
						errors[#errors + 1] = string.format(
							"%s:%d: %s.%s exists only on player %s classes, but %s holds the extension of"
								.. " enemy unit %s (guarded? add it to ENEMY_MEMBER_ALLOWLIST in"
								.. " scripts/engine_api_check.lua)",
							file.relative,
							access.line,
							access.name,
							access.member,
							system,
							access.name,
							local_site.unit
						)
					end
				end
			end
		end
	end
	for _ in pairs(seen_systems) do
		summary.systems = summary.systems + 1
	end

	local helper_path = repo_root .. "/tests/test_helper.lua"
	local allowlists = M.collect_builder_allowlists(read_file(helper_path))
	for builder, members in pairs(allowlists) do
		local class_name = M.BUILDER_CLASSES[builder]
		if not class_name then
			errors[#errors + 1] = "tests/test_helper.lua: builder "
				.. builder
				.. " has no engine class mapping (add it to BUILDER_CLASSES in scripts/engine_api_check.lua)"
		elseif not index.classes[class_name] then
			errors[#errors + 1] = "tests/test_helper.lua: "
				.. builder
				.. " doubles "
				.. class_name
				.. ", which no longer exists in the decompiled source"
		else
			local class_members = M.class_members(index, class_name)
			for _, member in ipairs(members) do
				summary.builder_members = summary.builder_members + 1
				if not class_members[member] then
					errors[#errors + 1] = "tests/test_helper.lua: "
						.. builder
						.. " allows "
						.. member
						.. ", which "
						.. class_name
						.. " does not define"
				end
			end
		end
	end

	local templates, base_inputs, defined_actions = M.collect_template_action_inputs(decompile_root)
	local defined_raw = M.collect_raw_wield_inputs(decompile_root)
	if next(defined_actions) == nil then
		errors[#errors + 1] = "found no action_inputs tables under scripts/settings/ (parser drift)"
	end
	if next(defined_raw) == nil then
		errors[#errors + 1] =
			"found no wield_inputs in scripts/settings/player_character/player_character_constants.lua"
	end
	for _, file in ipairs(sources) do
		local groups, group_order = {}, {}
		for _, input in ipairs(M.collect_queued_inputs(file.source)) do
			summary.queued_inputs = summary.queued_inputs + 1
			if input.kind == "action" and not defined_actions[input.name] then
				errors[#errors + 1] = string.format(
					'%s:%d: action input "%s" is not defined by any weapon or ability template',
					file.relative,
					input.line,
					input.name
				)
			elseif input.kind == "raw" and not defined_raw[input.name] then
				errors[#errors + 1] = string.format(
					'%s:%d: raw input "%s" is not a slot wield input in player_character_constants.lua',
					file.relative,
					input.line,
					input.name
				)
			end
			if input.group then
				local group = groups[input.group]
				if not group then
					group = { names = {}, sorted = {}, line = input.line, defined = true }
					groups[input.group] = group
					group_order[#group_order + 1] = group
				end
				if not group.names[input.name] then
					group.names[input.name] = true
					group.sorted[#group.sorted + 1] = input.name
				end
				group.line = math.min(group.line, input.line)
				group.defined = group.defined and defined_actions[input.name] == true
			end
		end
		-- Groups with an undefined input already failed the per-input check above.
		for _, group in ipairs(group_order) do
			if #group.sorted >= 2 and group.defined then
				summary.input_sequences = summary.input_sequences + 1
				if not shared_by_template(group.names, templates, base_inputs) then
					table.sort(group.sorted)
					errors[#errors + 1] = string.format(
						'%s:%d: action inputs "%s" are listed as one sequence,'
							.. " but no single template defines them all",
						file.relative,
						group.line,
						table.concat(group.sorted, '", "')
					)
				end
			end
		end
	end

	local functions = M.collect_engine_functions(decompile_root)
	local context = {
		errors = errors,
		summary = summary,
		used = used,
		index = index,
		functions = functions,
		hooked = {},
		decompile_root = decompile_root,
	}
	for _, file in ipairs(sources) do
		for _, hook in ipairs(M.collect_hooks(file.source)) do
			check_hook(context, file, hook)
		end
	end
	if next(functions.by_name) == nil then
		errors[#errors + 1] = "found no `Name.method = function` definitions under scripts/ (parser drift)"
	end
	check_non_local_bot_contexts(context, sources)

	report_stale(errors, used, scanned, "HOOK_SKIPS", M.HOOK_SKIPS)
	report_stale(errors, used, scanned, "HOOK_ALIASES", M.HOOK_ALIASES)
	report_stale(errors, used, scanned, "HOOK_METHOD_LISTS", M.HOOK_METHOD_LISTS)
	report_stale(errors, used, scanned, "ENEMY_MEMBER_ALLOWLIST", M.ENEMY_MEMBER_ALLOWLIST)

	table.sort(errors)
	return errors, summary
end

if arg and arg[0] and arg[0]:match("engine_api_check%.lua$") then
	local repo_root, decompile_root = arg[1], arg[2]
	if not repo_root or not decompile_root then
		io.stderr:write("usage: lua scripts/engine_api_check.lua <repo_root> <decompile_root>\n")
		os.exit(2)
	end
	local errors, summary = M.run(repo_root, decompile_root)
	for _, message in ipairs(errors) do
		print("ERROR: engine API " .. message)
	end
	print(
		string.format(
			"  %s:  engine API usage -> %d production accesses across %d systems (%d on enemy units),"
				.. " %d mock allowlist members, %d queued inputs (%d sequences),"
				.. " %d engine hooks (%d aliased receivers, %d skipped calls),"
				.. " %d scripts seeing non-local bots (%d module calls traced)",
			#errors == 0 and "ok" or "--",
			summary.accesses,
			summary.systems,
			summary.enemy_accesses,
			summary.builder_members,
			summary.queued_inputs,
			summary.input_sequences,
			summary.hooks,
			summary.hook_aliases,
			summary.hook_skips,
			summary.non_local_scripts,
			summary.non_local_calls
		)
	)
	os.exit(#errors == 0 and 0 or 1)
end

return M

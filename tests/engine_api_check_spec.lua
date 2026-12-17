local EngineApiCheck = dofile("scripts/engine_api_check.lua")

local ENGINE_ABILITY_FILE = "scripts/extension_systems/ability/player_unit_ability_extension.lua"
local ENGINE_ABILITY_BASE_FILE = "scripts/extension_systems/ability/ability_extension_base.lua"
local BASE_TEMPLATE_FILE = "scripts/settings/equipment/weapon_templates/base_template_settings.lua"
local GENERATOR_FILE = "scripts/settings/equipment/weapon_templates/weapon_template_generators/drone_generator.lua"
local CONSTANTS_FILE = "scripts/settings/player_character/player_character_constants.lua"

local function write_tree(root, files)
	for relative, content in pairs(files) do
		local path = root .. "/" .. relative
		assert(os.execute("mkdir -p '" .. path:match("^(.*)/[^/]+$") .. "'"))
		local handle = assert(io.open(path, "w"))
		handle:write(content)
		handle:close()
	end
end

local function make_root()
	local root = os.tmpname()
	os.remove(root)
	assert(os.execute("mkdir -p '" .. root .. "'"))
	return root
end

local function engine_tree()
	local files = {
		[ENGINE_ABILITY_BASE_FILE] = table.concat({
			"-- chunkname: base",
			'local AbilityExtensionBase = class("AbilityExtensionBase")',
			"AbilityExtensionBase.init = function (self)",
			"\tself._equipped_abilities = {}",
			"end",
			"AbilityExtensionBase.can_use_ability = function (self, ability_type)",
			"end",
		}, "\n"),
		[ENGINE_ABILITY_FILE] = table.concat({
			"-- chunkname: player",
			'local PlayerUnitAbilityExtension = class("PlayerUnitAbilityExtension", "AbilityExtensionBase")',
			"PlayerUnitAbilityExtension.remaining_ability_charges = function (self, ability_type)",
			"end",
		}, "\n"),
		["scripts/extension_systems/extension_system_configuration.lua"] = [[
local systems = {
	{
		"ability_system",
		"AbilitySystem",
		{ "PlayerUnitAbilityExtension" },
	},
}
]],
		["scripts/extension_systems/ability/ability_system.lua"] = [[
local AbilitySystem = class("AbilitySystem")
AbilitySystem.update = function (self) end
]],
		[BASE_TEMPLATE_FILE] = table.concat({
			"local base_template_settings = {}",
			"base_template_settings.action_inputs = {",
			"\twield = {",
			"\t\tbuffer_time = 0.4,",
			"\t\tinput_sequence = {",
			"\t\t\t{ inputs = wield_inputs },",
			"\t\t},",
			"\t},",
			"}",
		}, "\n"),
		[GENERATOR_FILE] = table.concat({
			"base_template.action_inputs = {",
			"\t\taim_drone = { buffer_time = 0 },",
			"\t}",
			"weapon_template.action_inputs.channel = { buffer_time = 0.2 }",
		}, "\n"),
		[CONSTANTS_FILE] = table.concat({
			"slot_combat_ability = {",
			"\twield_inputs = {",
			'\t\tpressed = { "combat_ability_pressed" },',
			"\t},",
			"}",
		}, "\n"),
		-- Surface 5 needs the player classes and a script in each non-local bot context.
		["scripts/managers/player/remote_player.lua"] = table.concat({
			'local RemotePlayer = class("RemotePlayer")',
			"RemotePlayer.is_human_controlled = function (self)",
			"end",
			"RemotePlayer.lag_compensation_rewind_ms = function (self)",
			"end",
		}, "\n"),
		["scripts/managers/player/human_player.lua"] = table.concat({
			'local HumanPlayer = class("HumanPlayer")',
			"HumanPlayer.is_human_controlled = function (self)",
			"end",
		}, "\n"),
		["scripts/managers/player/bot_player.lua"] = 'local BotPlayer = class("BotPlayer", "HumanPlayer")\n',
	}
	for _, entry in ipairs(EngineApiCheck.NON_LOCAL_BOT_CONTEXTS) do
		files[entry:match("%.lua$") and entry or entry .. "/fixture.lua"] = "local Fixture = {}\n"
	end
	return files
end

local function run(mod_files, test_helper_source, engine_files)
	local repo_root = make_root()
	local decompile_root = make_root()
	local files = {
		["scripts/mods/BetterBots/BetterBots.lua"] = "",
		["tests/test_helper.lua"] = test_helper_source or "",
	}
	for name, source in pairs(mod_files) do
		files["scripts/mods/BetterBots/" .. name] = source
	end
	write_tree(repo_root, files)
	write_tree(decompile_root, engine_files or engine_tree())

	local errors = EngineApiCheck.run(repo_root, decompile_root)
	os.execute("rm -rf '" .. repo_root .. "' '" .. decompile_root .. "'")
	return errors
end

describe("engine API usage check", function()
	it("flags a removed method called through a binding wrapped across lines", function()
		local errors = run({
			["debug.lua"] = table.concat({
				"local function state(unit)",
				"\tlocal ability_extension = ScriptUnit.has_extension",
				'\t\tand ScriptUnit.has_extension(unit, "ability_system")',
				'\treturn ability_extension:remaining_ability_cooldown("combat_ability")',
				"end",
			}, "\n"),
		})

		assert.same({
			"scripts/mods/BetterBots/debug.lua:4: ability_extension.remaining_ability_cooldown"
				.. " not found on any ability_system engine class",
		}, errors)
	end)

	it("flags removed methods when the call is wrapped before the colon or the parenthesis", function()
		local errors = run({
			["debug.lua"] = table.concat({
				'local ability_extension = ScriptUnit.extension(unit, "ability_system")',
				"local cooldown = ability_extension",
				'\t:remaining_ability_cooldown("combat_ability")',
				"local max = ability_extension:max_ability_cooldown",
				'\t("combat_ability")',
			}, "\n"),
		})

		assert.same({
			"scripts/mods/BetterBots/debug.lua:3: ability_extension.remaining_ability_cooldown"
				.. " not found on any ability_system engine class",
			"scripts/mods/BetterBots/debug.lua:4: ability_extension.max_ability_cooldown"
				.. " not found on any ability_system engine class",
		}, errors)
	end)

	it("resolves parameters by a name bound elsewhere and accepts inherited methods and fields", function()
		local errors = run({
			["binder.lua"] = 'local ability_extension = ScriptUnit.extension(unit, "ability_system")\n',
			["user.lua"] = table.concat({
				"local function ready(ability_extension)",
				'\tlocal charges = ability_extension:remaining_ability_charges("combat_ability")',
				"\tlocal equipped = ability_extension._equipped_abilities",
				'\treturn ability_extension:can_use_ability("combat_ability") and ability_extension:gone()',
				"end",
			}, "\n"),
		})

		assert.same({
			"scripts/mods/BetterBots/user.lua:4: ability_extension.gone not found on any ability_system engine class",
		}, errors)
	end)

	it("resolves direct and protected system bindings against the registered manager class", function()
		local errors = run({
			["direct.lua"] = [[
local ability_system = Managers.state.extension:system("ability_system")
local system = ability_system
system:update()
return system:remaining_ability_charges("combat_ability")
]],
			["extension.lua"] = [[
local ability_system = ScriptUnit.extension(unit, "ability_system")
return ability_system:remaining_ability_charges("combat_ability")
]],
			["protected.lua"] = [[
local ext_manager = Managers and Managers.state and Managers.state.extension
local ok, sys = pcall(ext_manager.system, ext_manager, "ability_system")
if ok and sys then
	pcall(sys.update, sys)
	pcall(sys.removed_method, sys)
end
]],
		})

		assert.same({
			"scripts/mods/BetterBots/direct.lua:4: system.remaining_ability_charges not found on AbilitySystem (ability_system)",
			"scripts/mods/BetterBots/protected.lua:5: sys.removed_method not found on AbilitySystem (ability_system)",
		}, errors)
	end)

	it("fails a manager system with no registered class instead of using an extension class", function()
		local errors = run({
			["user.lua"] = [[
local system = Managers.state.extension:system("renamed_system")
return system:member()
]],
		})

		assert.same({
			"scripts/mods/BetterBots/user.lua:2: renamed_system has no registered engine system class",
		}, errors)
	end)

	it("ignores field receivers, writes, mod-owned markers, comments, and strings", function()
		local errors = run({
			["binder.lua"] = 'local extension = ScriptUnit.has_extension(unit, "ability_system")\n',
			["user.lua"] = table.concat({
				'local side_system = Managers.state.extension:system("side_system")',
				"extension.cached_by_mod = true",
				"local marker = extension._betterbots_player_unit or extension.__bb_installed",
				"-- extension:removed_in_comment()",
				'local text = "extension:removed_in_string()"',
			}, "\n"),
		})

		assert.same({}, errors)
	end)

	it("fails a system whose extension directory cannot be found", function()
		local errors = run({
			["user.lua"] = table.concat({
				'local renamed = ScriptUnit.has_extension(unit, "renamed_system")',
				"return renamed:anything()",
			}, "\n"),
		})

		assert.equals(1, #errors)
		assert.matches("renamed_system used by BetterBots has no engine classes", errors[1], 1, true)
	end)

	it("checks mock builder allowlists against the doubled class, including inherited members", function()
		local errors = run(
			{},
			table.concat({
				'_apply_audited_overrides("make_player_ability_extension", ext, opts.overrides, {',
				"\tcan_use_ability = true,",
				"\t_equipped_abilities = true,",
				"\tremaining_ability_cooldown = true,",
				"})",
				'_apply_audited_overrides("make_invented_extension", ext, opts.overrides, {',
				"\tanything = true,",
				"})",
			}, "\n")
		)

		assert.same({
			"tests/test_helper.lua: builder make_invented_extension has no engine class mapping"
				.. " (add it to BUILDER_CLASSES in scripts/engine_api_check.lua)",
			"tests/test_helper.lua: make_player_ability_extension allows remaining_ability_cooldown,"
				.. " which PlayerUnitAbilityExtension does not define",
		}, errors)
	end)

	it("flags queued action inputs no template defines and raw inputs no slot wields", function()
		local errors = run({
			["queue.lua"] = table.concat({
				'action_input_extension:bot_queue_action_input("weapon_action", "combat_ability", nil)',
				"_queue_weapon_action_input(",
				"\tstate,",
				'\t"grenade_ability"',
				")",
				'local PROFILE = { required_inputs = { "channel", "removed_input" }, aim_input = "buffer_time" }',
				'ext:bot_queue_action_input("weapon_action", "wield", "wield_9")',
				'M.SLOT_WIELD_RAW_INPUT = "wield_8"',
			}, "\n"),
		})

		local prefix = "scripts/mods/BetterBots/queue.lua:"
		assert.same({
			prefix .. '1: action input "combat_ability" is not defined by any weapon or ability template',
			prefix .. '2: action input "grenade_ability" is not defined by any weapon or ability template',
			prefix .. '6: action input "buffer_time" is not defined by any weapon or ability template',
			prefix .. '6: action input "removed_input" is not defined by any weapon or ability template',
			prefix .. '7: raw input "wield_9" is not a slot wield input in player_character_constants.lua',
			prefix .. '8: raw input "wield_8" is not a slot wield input in player_character_constants.lua',
		}, errors)
	end)

	it("flags single-quoted queued inputs the same as double-quoted ones", function()
		local errors = run({
			["queue.lua"] = table.concat({
				"ext:bot_queue_action_input('weapon_action', 'combat_ability', nil)",
				"ext:bot_queue_action_input('weapon_action', 'wield', 'wield_9')",
				"local PROFILE = { required_inputs = { 'removed_input' }, aim_input = 'buffer_time' }",
			}, "\n"),
		})

		local prefix = "scripts/mods/BetterBots/queue.lua:"
		assert.same({
			prefix .. '1: action input "combat_ability" is not defined by any weapon or ability template',
			prefix .. '2: raw input "wield_9" is not a slot wield input in player_character_constants.lua',
			prefix .. '3: action input "buffer_time" is not defined by any weapon or ability template',
			prefix .. '3: action input "removed_input" is not defined by any weapon or ability template',
		}, errors)
	end)

	it("accepts generator and appended template inputs and ignores comparisons, components, and log text", function()
		local errors = run({
			["queue.lua"] = table.concat({
				'ext:bot_queue_action_input("weapon_action", "wield", "combat_ability_pressed")',
				'_queue_weapon_action_input(state, "aim_drone")',
				'local PROFILE = { start_input = "channel", wield_input = "combat_ability_pressed" }',
				'local ITEM = { unwield_input = "aim_drone" }',
				'queue_weapon_input(unit, "aim_drone", "grenade_ability_action")',
				'if action_input == "removed_input" then end',
				'local text = ", fire_input=" .. tostring(fire_input)',
				'local COMBAT_ABILITY_WIELD_RAW_INPUT = "combat_ability_pressed"',
			}, "\n"),
		})

		assert.same({}, errors)
	end)

	it("fails closed when the decompiled tree has no input tables to check against", function()
		local engine_files = engine_tree()
		engine_files[BASE_TEMPLATE_FILE] = nil
		engine_files[GENERATOR_FILE] = nil
		engine_files[CONSTANTS_FILE] = nil

		local errors = run({}, nil, engine_files)

		assert.same({
			"found no action_inputs tables under scripts/settings/ (parser drift)",
			"found no wield_inputs in scripts/settings/player_character/player_character_constants.lua",
		}, errors)
	end)

	it("flags inputs one profile lists together when no single template defines them all", function()
		local engine_files = engine_tree()
		engine_files["scripts/settings/equipment/weapon_templates/zoom_template.lua"] = table.concat({
			"weapon_template.action_inputs = {",
			"\tzoom = { buffer_time = 0 },",
			"\tzoom_shoot = { buffer_time = 0 },",
			"}",
		}, "\n")

		local errors = run({
			["profiles.lua"] = table.concat({
				"local PROFILES = {",
				'\tmixed = { aim_input = "aim_drone", followup_input = "zoom_shoot" },',
				'\taimed = { aim_input = "zoom", followup_input = "zoom_shoot", unwield_input = "wield" },',
				'\tlisted = { required_inputs = { "channel", "zoom" } },',
				"}",
				'local drone_only = { aim_input = "aim_drone" }',
				'local zoom_only = { aim_input = "zoom_shoot" }',
			}, "\n"),
		}, nil, engine_files)

		local suffix = " are listed as one sequence, but no single template defines them all"
		assert.same({
			'scripts/mods/BetterBots/profiles.lua:2: action inputs "aim_drone", "zoom_shoot"' .. suffix,
			'scripts/mods/BetterBots/profiles.lua:4: action inputs "channel", "zoom"' .. suffix,
		}, errors)
	end)

	it("requires members used through enemy-unit bindings to exist on a non-player class", function()
		local engine_files = engine_tree()
		local perception_dir = "scripts/extension_systems/perception/"
		engine_files[perception_dir .. "bot_perception_extension.lua"] = table.concat({
			'local BotPerceptionExtension = class("BotPerceptionExtension")',
			"BotPerceptionExtension.enemies_in_proximity = function (self)",
			"end",
		}, "\n")
		engine_files[perception_dir .. "minion_perception_extension.lua"] = table.concat({
			'local MinionPerceptionExtension = class("MinionPerceptionExtension")',
			"MinionPerceptionExtension.has_line_of_sight = function (self, target_unit)",
			"end",
		}, "\n")

		local errors = run({
			["perception.lua"] = table.concat({
				"local function scan(unit, target_unit)",
				'\tlocal perception_extension = ScriptUnit.has_extension(unit, "perception_system")',
				"\tlocal enemies = perception_extension:enemies_in_proximity()",
				'\tlocal target_perception_extension = ScriptUnit.has_extension(target_unit, "perception_system")',
				"\tlocal seen = target_perception_extension:has_line_of_sight(unit)",
				"\treturn target_perception_extension:enemies_in_proximity()",
				"end",
				"local function rescan(target_unit)",
				'\tlocal perception_extension = ScriptUnit.has_extension(target_unit, "perception_system")',
				"\treturn perception_extension:enemies_in_proximity()",
				"end",
				"local function guarded(unit)",
				"\treturn pcall(function()",
				"\t\tlocal count = 0",
				'\t\tlocal perception_extension = ScriptUnit.has_extension(unit, "perception_system")',
				"\t\treturn count + perception_extension:enemies_in_proximity()",
				"\tend)",
				"end",
			}, "\n"),
		}, nil, engine_files)

		local function enemy_error(line, name)
			return string.format(
				"scripts/mods/BetterBots/perception.lua:%d: %s.enemies_in_proximity exists only on player"
					.. " perception_system classes, but %s holds the extension of enemy unit target_unit"
					.. " (guarded? add it to ENEMY_MEMBER_ALLOWLIST in scripts/engine_api_check.lua)",
				line,
				name,
				name
			)
		end
		assert.same({
			enemy_error(10, "perception_extension"),
			enemy_error(6, "target_perception_extension"),
		}, errors)
	end)

	it("flags hooks and wraps on missing engine methods and receivers it cannot resolve", function()
		local engine_files = engine_tree()
		engine_files["scripts/utilities/attack/suppression.lua"] = table.concat({
			"local Suppression = {}",
			"Suppression.apply_suppression = function (hit_unit, attacking_unit)",
			"end",
		}, "\n")

		local errors = run({
			["hooks.lua"] = table.concat({
				'_mod:hook(PlayerUnitAbilityExtension, "can_use_ability", function(func, self) end)',
				"mod:hook_safe(",
				"\tPlayerUnitAbilityExtension,",
				'\t"remaining_ability_cooldown",',
				"\tfunction(self) end",
				")",
				'_mod:hook("PlayerUnitAbilityExtension", "remaining_ability_charges", function(func, self) end)',
				'_mod:hook(self._target, "anything", function(func, self) end)',
				'-- _mod:hook(PlayerUnitAbilityExtension, "commented_out", function(func, self) end)',
				"function mod:hook(obj, method, handler) end",
			}, "\n"),
			["suppression_guard.lua"] = table.concat({
				"local function _wrap(target, key, make_wrapper)",
				"\treturn _wrap_engine_field(target, key, make_wrapper)",
				"end",
				'_wrap(Suppression, "apply_suppression", function(original) return original end)',
				'_wrap(Suppression, "apply_area_minion_suppression", function(original) return original end)',
			}, "\n"),
		}, nil, engine_files)

		assert.same({
			"scripts/mods/BetterBots/hooks.lua:2: hooked PlayerUnitAbilityExtension.remaining_ability_cooldown"
				.. " is not defined in the decompiled source",
			"scripts/mods/BetterBots/hooks.lua:8: cannot resolve hook receiver self._target to an engine table"
				.. " (add it to HOOK_ALIASES or HOOK_SKIPS in scripts/engine_api_check.lua)",
			"scripts/mods/BetterBots/suppression_guard.lua:5: hooked Suppression.apply_area_minion_suppression"
				.. " is not defined in the decompiled source",
		}, errors)
	end)

	it("resolves aliased receivers and listed hook methods against every engine module they stand for", function()
		local engine_files = engine_tree()
		local modules_dir = "scripts/extension_systems/weapon/actions/modules/"
		engine_files[modules_dir .. "smart_target_targeting_action_module.lua"] = table.concat({
			'local SmartTargetingActionModule = class("SmartTargetingActionModule")',
			"SmartTargetingActionModule.fixed_update = function (self, dt, t)",
			"end",
		}, "\n")
		engine_files[modules_dir .. "psyker_smite_targeting_action_module.lua"] = table.concat({
			'local PsykerSmiteTargetingActionModule = class("PsykerSmiteTargetingActionModule")',
			"PsykerSmiteTargetingActionModule.update = function (self, dt, t)",
			"end",
		}, "\n")
		engine_files["scripts/utilities/minion_attack.lua"] = table.concat({
			"local MinionAttack = {}",
			"MinionAttack.sweep = function ()",
			"end",
		}, "\n")

		local errors = run({
			["smart_targeting.lua"] = '_mod:hook(TargetingActionModule, "fixed_update", function(func, self) end)\n',
			["bot_compensation.lua"] = table.concat({
				"local MINION_ATTACK_DAMAGE_HOOKS = {",
				'\t{ method = "sweep", kind = "melee" },',
				'\t{ method = "shoot_hit_scan", kind = "ranged" },',
				"}",
				"local function _install(MinionAttack, spec)",
				"\t_mod:hook(MinionAttack, spec.method, function(func, ...) end)",
				"end",
			}, "\n"),
		}, nil, engine_files)

		assert.same({
			"scripts/engine_api_check.lua: HOOK_ALIASES entry GameMode for bot_compensation.lua matches nothing"
				.. " (remove it)",
			"scripts/mods/BetterBots/bot_compensation.lua:6: hooked MinionAttack.shoot_hit_scan"
				.. " is not defined in the decompiled source",
			"scripts/mods/BetterBots/smart_targeting.lua:1: hooked TargetingActionModule.fixed_update"
				.. " is not defined by scripts/extension_systems/weapon/actions/modules/psyker_smite_targeting_action_module",
		}, errors)
	end)

	describe("list aliases", function()
		local EFFECTS_DIR = "scripts/settings/fx/effect_templates/"

		-- Effect templates are returned table literals with one-tab `start = function` fields
		-- (companion_servo_skull_aim_on_ground_effect.lua:14-17).
		local function effect_template(name, field)
			return table.concat({
				"local effect_template = {",
				'\tname = "' .. name .. '",',
				"\t" .. field .. " = function (template_data, template_context)",
				"\tend,",
				"}",
				"return effect_template",
			}, "\n")
		end

		local function engine_with(b_field)
			local engine_files = engine_tree()
			engine_files[EFFECTS_DIR .. "a_effect.lua"] = effect_template("a_effect", "start")
			engine_files[EFFECTS_DIR .. "b_effect.lua"] = effect_template("b_effect", b_field)
			return engine_files
		end

		local function vfx_source(list_lines)
			local lines = {}
			for _, line in ipairs(list_lines) do
				lines[#lines + 1] = line
			end
			lines[#lines + 1] = "local function _install(effect_template)"
			lines[#lines + 1] = '\t_mod:hook_safe(effect_template, "start", function(template_data) end)'
			lines[#lines + 1] = "end"
			return table.concat(lines, "\n")
		end

		local PATH_LIST = {
			"local OWNER_GATED_EFFECT_TEMPLATE_PATHS = {",
			'\t-- a comment naming "scripts/not/a/path" is ignored',
			'\t"' .. EFFECTS_DIR .. 'a_effect",',
			"\t'" .. EFFECTS_DIR .. "b_effect',",
			"}",
		}

		it("resolves every path of the hooking file's list against table-literal fields", function()
			local errors = run({ ["vfx_suppression.lua"] = vfx_source(PATH_LIST) }, nil, engine_with("start"))

			assert.same({}, errors)
		end)

		it("flags a listed module whose table does not define the hooked method", function()
			local errors = run({ ["vfx_suppression.lua"] = vfx_source(PATH_LIST) }, nil, engine_with("update"))

			assert.same({
				"scripts/mods/BetterBots/vfx_suppression.lua:7: hooked effect_template.start is not defined by "
					.. EFFECTS_DIR
					.. "b_effect",
			}, errors)
		end)

		it("flags a list that is missing or has no paths", function()
			local missing = run({ ["vfx_suppression.lua"] = vfx_source({}) }, nil, engine_with("start"))
			local empty = run({
				["vfx_suppression.lua"] = vfx_source({ "local OWNER_GATED_EFFECT_TEMPLATE_PATHS = {}" }),
			}, nil, engine_with("start"))

			assert.same({
				"scripts/mods/BetterBots/vfx_suppression.lua:2: hook module list"
					.. " OWNER_GATED_EFFECT_TEMPLATE_PATHS has no paths",
			}, missing)
			assert.same({
				"scripts/mods/BetterBots/vfx_suppression.lua:3: hook module list"
					.. " OWNER_GATED_EFFECT_TEMPLATE_PATHS has no paths",
			}, empty)
		end)
	end)

	it("traces calls where bots count as non-local to RemotePlayer-only methods, up to a hooked function", function()
		local engine_files = engine_tree()
		local slot_dir = EngineApiCheck.NON_LOCAL_BOT_CONTEXTS[1]
		local ability_dir = EngineApiCheck.NON_LOCAL_BOT_CONTEXTS[3]
		-- Mirrors lag_compensation.lua:5-20.
		engine_files["scripts/utilities/lag_compensation.lua"] = table.concat({
			"local LagCompensation = {}",
			"LagCompensation.rewind_miliseconds = function (is_server, is_local_unit, player)",
			"\tif is_server and not is_local_unit then",
			"\t\treturn player:lag_compensation_rewind_ms()",
			"\tend",
			"\treturn 0",
			"end",
			"LagCompensation.rewind_seconds = function (is_server, is_local_unit, player)",
			"\treturn LagCompensation.rewind_miliseconds(is_server, is_local_unit, player) * 0.001",
			"end",
			"return LagCompensation",
		}, "\n")
		-- Reaches the remote-only call through a renamed require, a local helper, and a
		-- second function of the required module.
		engine_files[slot_dir .. "/beam_effects.lua"] = table.concat({
			'local LagComp = require("scripts/utilities/lag_compensation")',
			"local function _do_raycast(is_server, is_local_unit, player)",
			"\treturn LagComp.rewind_seconds(is_server, is_local_unit, player)",
			"end",
		}, "\n")
		engine_files[ability_dir .. "/lunge_effects.lua"] = table.concat({
			"LungeEffects.update = function (self)",
			"\treturn self._player:lag_compensation_rewind_ms()",
			"end",
		}, "\n")
		local direct_error = "scripts/extension_systems/ability/equipped_ability_effect_scripts/lunge_effects.lua:2:"
			.. " calls RemotePlayer-only :lag_compensation_rewind_ms(), which BotPlayer lacks, where BetterBots"
			.. " marks bot units non-local (vfx_suppression.lua)"

		local unguarded = run({}, nil, engine_files)
		local guarded = run({
			["lag_guard.lua"] = '_mod:hook(LagCompensation, "rewind_miliseconds", function(func, ...) end)\n',
		}, nil, engine_files)

		assert.same({
			direct_error,
			"scripts/extension_systems/visual_loadout/wieldable_slot_scripts/beam_effects.lua:3:"
				.. " LagComp.rewind_seconds reaches a RemotePlayer-only method BotPlayer lacks"
				.. " (scripts/utilities/lag_compensation LagCompensation.rewind_miliseconds calls"
				.. " :lag_compensation_rewind_ms()) where BetterBots marks bot units non-local"
				.. " (vfx_suppression.lua); hook a function on that path to skip it for bots",
		}, unguarded)
		assert.same({ direct_error }, guarded, "a hook on rewind_miliseconds guards every caller")
	end)
end)

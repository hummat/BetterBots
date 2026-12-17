-- startup regressions: the perception dispatcher, hot-reload reinstalls, #116 registries and
-- install sentinels. Shared helpers live in startup_regressions_helper.lua.
local H = require("tests.startup_regressions_helper")
local each_mod_source_file = H.each_mod_source_file
local read_file = H.read_file
local read_bootstrap_surface = H.read_bootstrap_surface
local find_named_call = H.find_named_call
local count_install_calls = H.count_install_calls
local find_echo = H.find_echo
local count_hooks = H.count_hooks
local make_bootstrap_harness = H.make_bootstrap_harness

describe("startup regressions", function()
	describe("_update_target_enemy dispatcher", function()
		local PERCEPTION_PATH = "scripts/extension_systems/perception/bot_perception_extension"
		local SELF_POSITION = { x = 1, y = 2, z = 3 }
		local BEHAVIOR_COMPONENT = { melee_gestalt = "linesman" }
		local ENEMIES_IN_PROXIMITY = { "enemy_1" }
		local SIDE = { ai_target_units = { "enemy_1" } }
		local BOT_GROUP = { name = "bot_group" }

		-- Stands in for vanilla, which writes the new target into perception_component
		-- and returns nothing (bot_perception_extension.lua:154-211).
		local function make_perception_ext(on_original)
			return {
				_update_target_enemy = function(
					_self,
					_self_unit,
					_self_position,
					perception_component,
					_behavior_component,
					_enemies_in_proximity,
					_side,
					_bot_group,
					_dt,
					t
				)
					if on_original then
						on_original()
					end
					perception_component.target_enemy = "new_target"
					perception_component.target_enemy_type = "ranged"
					perception_component.target_enemy_reevaluation_t = t + 0.3
				end,
			}
		end

		local function make_perception_component()
			return {
				target_enemy = "old_target",
				target_enemy_type = "melee",
				target_enemy_reevaluation_t = 4,
			}
		end

		local function run_dispatch(overrides, on_original)
			local harness = make_bootstrap_harness(overrides)
			harness:load()
			local perception_ext = make_perception_ext(on_original)
			harness:invoke_hook_require(PERCEPTION_PATH, perception_ext)

			local perception_component = make_perception_component()
			local result_count = select(
				"#",
				perception_ext:_update_target_enemy(
					"bot_1",
					SELF_POSITION,
					perception_component,
					BEHAVIOR_COMPONENT,
					ENEMIES_IN_PROXIMITY,
					SIDE,
					BOT_GROUP,
					0.1,
					5
				)
			)

			return {
				harness = harness,
				perception_ext = perception_ext,
				perception_component = perception_component,
				result_count = result_count,
			}
		end

		it("captures the perception pre-state before the original _update_target_enemy runs", function()
			local seen_pre_state
			local run = run_dispatch({
				TargetTypeHysteresis = {
					post_update_target_enemy = function(_self, pre_state)
						seen_pre_state = pre_state
					end,
				},
			})

			assert.same(make_perception_component(), seen_pre_state)
			assert.equals("new_target", run.perception_component.target_enemy)
		end)

		it("hands each perception post-processor its arguments in order after the original", function()
			local calls = {}
			local function record(name)
				return function(...)
					calls[#calls + 1] = { name = name, n = select("#", ...), args = { ... } }
				end
			end
			local run = run_dispatch({
				TargetTypeHysteresis = { post_update_target_enemy = record("hysteresis") },
				Poxburster = { post_update_target_enemy = record("poxburster") },
			}, function()
				calls[#calls + 1] = { name = "original" }
			end)

			assert.same({ "original", "hysteresis", "poxburster" }, { calls[1].name, calls[2].name, calls[3].name })

			local hysteresis = calls[2]
			assert.equals(11, hysteresis.n)
			assert.equals(run.perception_ext, hysteresis.args[1])
			assert.equals("old_target", hysteresis.args[2].target_enemy)
			assert.equals("bot_1", hysteresis.args[3])
			assert.equals(SELF_POSITION, hysteresis.args[4])
			assert.equals(run.perception_component, hysteresis.args[5])
			assert.equals(BEHAVIOR_COMPONENT, hysteresis.args[6])
			assert.equals(ENEMIES_IN_PROXIMITY, hysteresis.args[7])
			assert.equals(SIDE, hysteresis.args[8])
			assert.equals(BOT_GROUP, hysteresis.args[9])
			assert.equals(0.1, hysteresis.args[10])
			assert.equals(5, hysteresis.args[11])

			local poxburster = calls[3]
			assert.equals(5, poxburster.n)
			assert.equals(run.perception_ext, poxburster.args[1])
			assert.equals("bot_1", poxburster.args[2])
			assert.equals(SELF_POSITION, poxburster.args[3])
			assert.equals(run.perception_component, poxburster.args[4])
			assert.equals(SIDE, poxburster.args[5])
		end)

		it("still runs poxburster and keeps the original's result when hysteresis throws", function()
			local poxburster_seen_target
			local run = run_dispatch({
				TargetTypeHysteresis = {
					post_update_target_enemy = function()
						error("hysteresis boom")
					end,
				},
				Poxburster = {
					post_update_target_enemy = function(_self, _self_unit, _self_position, perception_component)
						poxburster_seen_target = perception_component.target_enemy
					end,
				},
			})

			assert.equals("new_target", poxburster_seen_target)
			assert.equals("new_target", run.perception_component.target_enemy)
			assert.equals("ranged", run.perception_component.target_enemy_type)
			assert.equals(0, run.result_count)
			assert.is_truthy(find_echo(run.harness.echoes, "hysteresis boom"))
		end)

		it("keeps the original and hysteresis results when poxburster throws", function()
			local run = run_dispatch({
				TargetTypeHysteresis = {
					post_update_target_enemy = function(...)
						local perception_component = select(5, ...)
						perception_component.target_enemy_type = "melee"
					end,
				},
				Poxburster = {
					post_update_target_enemy = function()
						error("poxburster boom")
					end,
				},
			})

			assert.equals("new_target", run.perception_component.target_enemy)
			assert.equals("melee", run.perception_component.target_enemy_type)
			assert.equals(0, run.result_count)
			assert.is_truthy(find_echo(run.harness.echoes, "poxburster boom"))
		end)
	end)

	it("re-resolves the auto human timing profile from each mission's difficulty", function()
		local function reaction_times_per_mission(profile)
			local RealSettings = dofile("scripts/mods/BetterBots/settings.lua")
			local RealHumanLikeness = dofile("scripts/mods/BetterBots/human_likeness.lua")
			local harness = make_bootstrap_harness({
				__settings = { human_timing_profile = profile, enable_debug_logs = "debug" },
				LogLevels = dofile("scripts/mods/BetterBots/log_levels.lua"),
				Settings = { resolve_human_timing_config = RealSettings.resolve_human_timing_config },
				HumanLikeness = {
					init = RealHumanLikeness.init,
					patch_bot_settings = RealHumanLikeness.patch_bot_settings,
				},
			})
			RealSettings.init({ mod = harness.mod, combat_ability_identity = {} })
			local mod = harness:load()

			local bot_settings = { opportunity_target_reaction_times = { normal = { min = 10, max = 20 } } }
			harness:invoke_hook_require("scripts/settings/bot/bot_settings", bot_settings)
			local normal = bot_settings.opportunity_target_reaction_times.normal

			local results = {}
			local saved_managers = rawget(_G, "Managers")
			local ok, err = pcall(function()
				for _, challenge in ipairs({ 1, 5 }) do
					-- DifficultyManager:get_challenge (difficulty_manager.lua:68), created
					-- before GameplayStateRun (gameplay_init_step_managers.lua:99).
					rawset(_G, "Managers", {
						state = {
							difficulty = {
								get_challenge = function()
									return challenge
								end,
							},
						},
					})
					mod.on_game_state_changed("enter", "GameplayStateRun")
					results[#results + 1] = { min = normal.min, max = normal.max }
					mod.on_game_state_changed("exit", "GameplayStateRun")
				end
			end)
			rawset(_G, "Managers", saved_managers)
			assert.is_true(ok, tostring(err))

			return results, harness.echoes
		end

		local auto_results, auto_echoes = reaction_times_per_mission("auto")
		assert.same({ { min = 3, max = 6 }, { min = 1, max = 3 } }, auto_results)
		-- The patch log is the in-game proof that the mission-entry patch ran; a throttle
		-- keyed on a constant time would print it once per Lua state.
		assert.is_truthy(
			find_echo(auto_echoes, "patched opportunity reaction times (min=1, max=3)"),
			"second mission entry must log its patched reaction times"
		)
		assert.same({ { min = 3, max = 6 }, { min = 3, max = 6 } }, reaction_times_per_mission("slow"))
	end)

	it("reinstalls _refresh_destination hooks after a hot reload (file re-execution)", function()
		local behavior_ext = {
			_refresh_destination = function() end,
			_verify_target_ally_aid_destination = function() end,
			_init_blackboard_components = function() end,
			update = function() end,
		}

		local harness1 = make_bootstrap_harness()
		harness1:load()
		harness1:invoke_hook_require("scripts/extension_systems/behavior/bot_behavior_extension", behavior_ext)

		local harness2 = make_bootstrap_harness()
		harness2:load()
		harness2:invoke_hook_require("scripts/extension_systems/behavior/bot_behavior_extension", behavior_ext)

		assert.equals(1, count_hooks(harness1.hook_registrations, behavior_ext, "_refresh_destination", "hook_safe"))
		assert.equals(1, count_hooks(harness2.hook_registrations, behavior_ext, "_refresh_destination", "hook_safe"))
		assert.equals(
			1,
			count_hooks(harness2.hook_registrations, behavior_ext, "_verify_target_ally_aid_destination", "hook_safe")
		)
		assert.equals(1, count_hooks(harness2.hook_registrations, behavior_ext, "_init_blackboard_components", "hook"))
		assert.equals(1, count_hooks(harness2.hook_registrations, behavior_ext, "update", "hook_safe"))
	end)

	it("reinstalls BotGroup hooks after a hot reload (file re-execution)", function()
		local bot_group = {
			init = function() end,
			_update_mule_pickups = function() end,
			_update_pickups_and_deployables_near_player = function() end,
		}

		local harness1 = make_bootstrap_harness()
		harness1:load()
		harness1:invoke_hook_require("scripts/extension_systems/group/bot_group", bot_group)

		local harness2 = make_bootstrap_harness()
		harness2:load()
		harness2:invoke_hook_require("scripts/extension_systems/group/bot_group", bot_group)

		assert.equals(1, count_install_calls(harness1.install_calls, "HealingDeferral", "install_bot_group_hooks"))
		assert.equals(1, count_install_calls(harness2.install_calls, "HealingDeferral", "install_bot_group_hooks"))
		assert.equals(1, count_install_calls(harness2.install_calls, "MulePickup", "install_bot_group_hooks"))
		assert.equals(1, count_install_calls(harness2.install_calls, "HazardAvoidance", "install_bot_group_hooks"))
	end)

	it("routes each game-mode class through one dispatcher to its installers", function()
		local coop = {}
		local expedition = {}
		local survival = {}
		local harness = make_bootstrap_harness()
		harness:load()
		harness:invoke_hook_require("scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective", coop)
		harness:invoke_hook_require("scripts/managers/game_mode/game_modes/game_mode_expedition", expedition)
		harness:invoke_hook_require("scripts/managers/game_mode/game_modes/game_mode_survival", survival)
		-- A second replay on the same class (cached-module replay) must not reinstall.
		harness:invoke_hook_require("scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective", coop)

		local installed = {}
		for _, call in ipairs(harness.install_calls) do
			if call.method == "install_game_mode_hooks" then
				local target = call.args[1]
				local name = target == coop and "coop" or target == expedition and "expedition" or "survival"
				installed[#installed + 1] = call.module .. ":" .. name
			end
		end
		table.sort(installed)

		assert.same({
			"BotCompensation:coop",
			"BotCompensation:expedition",
			"SkillAdaptation:coop",
			"SkillAdaptation:expedition",
			"SkillAdaptation:survival",
		}, installed)
	end)

	it("wires the reload-safe field registries into every raw-replacement module (#116)", function()
		-- These modules replace engine fields outright instead of using
		-- mod:hook, so DMF never restores them. Without the shared registries
		-- each reload wraps the previous load's wrapper (functions) or adopts
		-- our own patched values as vanilla (plain values).
		local harness = make_bootstrap_harness()
		harness:load()

		local required_dep = {
			SuppressionGuard = "wrap_engine_field",
			WeaponAction = "wrap_engine_field",
			ConditionPatch = "wrap_engine_field",
			ReviveAbility = "wrap_engine_field",
			HumanLikeness = "pristine_engine_value",
		}

		for module_name, dep_name in pairs(required_dep) do
			local init_call = find_named_call(harness.init_calls, module_name)
			assert.is_truthy(init_call, module_name .. " was never initialised")
			assert.is_function(init_call.deps[dep_name], module_name .. " is missing the " .. dep_name .. " dep")
		end
	end)

	it("unwraps its own wrapper but never a foreign one when re-wrapping a field (#116)", function()
		-- Exercises the real registry from BetterBots.lua, not a spec double.
		local harness = make_bootstrap_harness()
		harness:load()

		local wrap_engine_field = find_named_call(harness.init_calls, "WeaponAction").deps.wrap_engine_field
		local vanilla_calls = 0
		local target = {
			fn = function()
				vanilla_calls = vanilla_calls + 1
				return "vanilla"
			end,
		}
		local vanilla = target.fn

		local function install()
			return wrap_engine_field(target, "fn", function(original)
				return function(...)
					return original(...)
				end
			end)
		end

		assert.equals(vanilla, install())
		assert.equals(vanilla, install(), "a reload must unwrap back past our own wrapper")

		local ours = target.fn
		local foreign_calls = 0
		target.fn = function(...)
			foreign_calls = foreign_calls + 1
			return ours(...)
		end
		local foreign = target.fn

		assert.equals(foreign, install(), "a foreign wrapper must stay in the chain")
		assert.equals("vanilla", target.fn())
		assert.equals(1, vanilla_calls)
		assert.equals(1, foreign_calls)
	end)

	local PER_LOAD_TOKENS = { M = true, LOAD_TOKEN = true }

	it("stores the per-load token in every hook-install sentinel (#116)", function()
		-- DMF removes every mod hook on reload but the engine class table keeps
		-- whatever we wrote on it. Any process-lifetime value (`true`, a string,
		-- a number) therefore permanently disables the installer; the value must
		-- be the current load's table identity.
		local offenders = {}

		each_mod_source_file(function(path)
			local line_number = 0
			for line in read_file(path):gmatch("[^\n]*") do
				line_number = line_number + 1
				local written = line:match("%[[%w_]*SENTINEL[%w_]*%]%s*=%s*([%w_]+)")
					or line:match("rawset%(%s*[%w_.]+%s*,%s*[%w_]*SENTINEL[%w_]*%s*,%s*([%w_]+)%s*%)")
				if written and not PER_LOAD_TOKENS[written] then
					offenders[#offenders + 1] = path .. ":" .. line_number .. " = " .. written
				end
			end
		end)

		assert.same({}, offenders)
	end)

	it("compares hook-install sentinels against a per-load token (#116)", function()
		-- A truthy-only read (`if rawget(T, SENTINEL) then`) reintroduces #116
		-- even when the write side stores the right value, so every read has to
		-- compare against this load's token.
		local offenders = {}

		each_mod_source_file(function(path)
			local line_number = 0
			for line in read_file(path):gmatch("[^\n]*") do
				line_number = line_number + 1
				local reads_sentinel = (
					line:match("rawget%(%s*[%w_.]+%s*,%s*[%w_]*SENTINEL[%w_]*%s*%)")
					or (line:match("%[[%w_]*SENTINEL[%w_]*%]") and not line:match("%[[%w_]*SENTINEL[%w_]*%]%s*="))
				)
						and true
					or false
				local compared = line:match("==%s*([%w_]+)")
				if reads_sentinel and not (compared and PER_LOAD_TOKENS[compared]) then
					offenders[#offenders + 1] = path .. ":" .. line_number
				end
			end
		end)

		assert.same({}, offenders)
	end)

	it("fails bootstrap when a required module API is missing", function()
		local harness = make_bootstrap_harness({
			WeaponAction = {
				__strict = true,
				init = function() end,
			},
		})

		local ok, err = pcall(function()
			harness:load()
		end)

		assert.is_false(ok)
		assert.matches("register_hooks", tostring(err))
	end)

	it("fails when fake hook wrappers target a missing method", function()
		local harness = make_bootstrap_harness()

		local ok, err = pcall(function()
			harness.mod:hook({}, "extensions_ready", function() end)
		end)

		assert.is_false(ok)
		assert.matches("extensions_ready", tostring(err))
	end)

	it("wires Perf into AbilityQueue initialization", function()
		local source = read_bootstrap_surface()
		local init_block = assert(source:match("AbilityQueue%.init%(%{%s*(.-)%s*%}%)"))

		assert.is_truthy(init_block:find("perf%s*=%s*Perf", 1))
	end)

	it("restores close-range daemonhost suppression for ability activation", function()
		local source = read_bootstrap_surface()
		local condition_init_block = assert(source:match("ConditionPatch%.init%(%{%s*(.-)%s*%}%)"))

		assert.is_truthy(source:find("Sprint%.is_near_daemonhost%(unit, Sprint%.DAEMONHOST_COMBAT_RANGE_SQ%)", 1))
		assert.is_truthy(condition_init_block:find("is_near_daemonhost%s*=%s*function%(unit%)", 1))
		assert.is_truthy(
			condition_init_block:find("Sprint%.is_near_daemonhost%(unit, Sprint%.DAEMONHOST_COMBAT_RANGE_SQ%)", 1)
		)
	end)

	it("suppresses auto perf dumps when no bot frames were sampled", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")
		local auto_dump = assert(source:match("local function _auto_dump_perf_report%(%)%s*(.-)%s*end"))

		assert.is_truthy(auto_dump:find("report%.bot_frames%s*<=%s*0", 1))
	end)

	it("guards vanilla bot_groups_from_sides calls behind server bot-group state", function()
		local unsafe_paths = {}

		each_mod_source_file(function(path)
			local source = read_file(path)
			if source:find("bot_groups_from_sides", 1, true) then
				local has_server_guard = source:find("_is_server", 1, true) ~= nil
				local has_bot_groups_guard = source:find("_bot_groups", 1, true) ~= nil
				if not (has_server_guard and has_bot_groups_guard) then
					unsafe_paths[#unsafe_paths + 1] = path
				end
			end
		end)

		assert.same({}, unsafe_paths)
	end)

	it("labels units through unit_label instead of tostring in logs and throttle keys", function()
		-- tostring(unit) prints the unit's resource ID, which every instance of a model shares, so
		-- per-bot log lines and throttle keys collided across bots. Allowed: breed-name display
		-- fallbacks and Debug.unit_label's own passthrough for non-unit values.
		local function is_unit_operand(operand)
			local path = operand:match("^[%a_][%w_%.]*$")
			if path then
				local last = path:match("([%w_]+)$")
				return last:match("unit$") ~= nil
					or last == "target_enemy"
					or last == "target_ally"
					or last:match("_target$") ~= nil
			end

			local callee = operand:match("^([%a_][%w_%.:]*)%(%)$")
			return callee ~= nil and callee:match("_unit$") ~= nil and callee:match("for_unit$") == nil
		end

		local function value_operands(args)
			-- Collapse nested calls so only top-level `or` alternatives remain; in `a and b` only b
			-- can be a unit-valued result.
			local flat = args:gsub("%b()", "()")
			local operands = {}
			for alternative in (flat .. " or "):gmatch("(.-)%s+or%s+") do
				local value = alternative
				for piece in (alternative .. " and "):gmatch("(.-)%s+and%s+") do
					value = piece
				end
				operands[#operands + 1] = value:match("^%s*(.-)%s*$")
			end
			return operands
		end

		local offenders = {}
		each_mod_source_file(function(path)
			local source = read_file(path)
			local search_from = 1
			while true do
				local call_start, open_paren = source:find("tostring%(", search_from)
				if not call_start then
					break
				end
				local args = source:match("^%b()", open_paren):sub(2, -2)
				local prefix = source:sub(math.max(1, call_start - 40), call_start - 1)
				local exempt = prefix:find("breed%.name%)?%s+or%s+$") ~= nil
					or (path:match("/debug%.lua$") ~= nil and prefix:find('~= "table" then%s+return%s+$') ~= nil)
				if not exempt then
					for _, operand in ipairs(value_operands(args)) do
						if is_unit_operand(operand) then
							local line = select(2, source:sub(1, call_start):gsub("\n", "")) + 1
							offenders[#offenders + 1] = path .. ":" .. line .. ": tostring(" .. args .. ")"
						end
					end
				end
				search_from = open_paren + 1
			end
		end)

		assert.same({}, offenders)
	end)
end)

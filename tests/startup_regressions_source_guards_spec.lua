-- startup regressions: static guards over the module sources, settings copy and cross-module
-- drift. Shared helpers live in startup_regressions_helper.lua.
local H = require("tests.startup_regressions_helper")
local each_mod_source_file = H.each_mod_source_file
local read_file = H.read_file
local find_named_call = H.find_named_call
local trim = H.trim
local line_for_position = H.line_for_position
local read_call_argument = H.read_call_argument
local collect_method_hooks = H.collect_method_hooks
local make_bootstrap_harness = H.make_bootstrap_harness
local boot_betterbots_with_real_modules = H.boot_betterbots_with_real_modules

describe("startup regressions", function()
	it("rejects duplicate or unresolvable hook_require targets across BetterBots source files", function()
		local owners_by_target = {}
		local duplicates = {}
		local unresolved = {}
		-- Names that register a path with DMF (directly or through the guard).
		local registration_call_names = {
			hook_require = true,
			hook_require_now = true,
			_hook_require_now = true,
			_original_hook_require = true,
		}
		-- Functions that only forward their caller's `path` parameter: the guard
		-- in BetterBots.lua and the leaf _hook_require_now shims. Their callers'
		-- paths are what get checked.
		local forwarding_functions = {
			["mod:hook_require"] = true,
			["mod:hook_require_now"] = true,
			_hook_require_now = true,
		}
		-- Sites whose path argument the scanner cannot resolve, keyed by
		-- `file:argument`, with every path they register. These still count
		-- toward duplicate detection, and each path must stay a literal in that
		-- file so the list cannot silently go stale.
		local allowed_unresolved_sites = {
			-- register_hooks loops over RESCUE_INTERACTION_HOOK_PATHS records.
			["scripts/mods/BetterBots/revive_ability.lua:path"] = {
				"scripts/extension_systems/interaction/interactions/revive_interaction",
				"scripts/extension_systems/interaction/interactions/remove_net_interaction",
				"scripts/extension_systems/interaction/interactions/pull_up_interaction",
				"scripts/extension_systems/interaction/interactions/rescue_interaction",
			},
		}

		local function record_owner(target, path)
			local owners = owners_by_target[target]
			if not owners then
				owners = {}
				owners_by_target[target] = owners
			end

			for i = 1, #owners do
				if owners[i] == path then
					return
				end
			end

			owners[#owners + 1] = path
		end

		each_mod_source_file(function(path)
			local source = read_file(path)

			-- Collect `local IDENT = "LITERAL"` assignments so that
			-- `hook_require(IDENT, cb)` resolves to the underlying path.
			-- Without this step, wrapping the path in a module-local constant
			-- silently bypasses the duplicate check (as happened with #92 in
			-- weakspot_aim.lua before Codex caught the P0 at runtime).
			local local_string_consts = {}
			for ident, literal in source:gmatch('local%s+([%w_]+)%s*=%s*"([^"]+)"') do
				local_string_consts[ident] = literal
			end

			-- `local IDENT = { "a", CONST_B }` path lists, so that
			-- `hook_require(IDENT[i], cb)` resolves to every element. A table
			-- with any non-path entry is not a path list and stays unresolved.
			local local_path_lists = {}
			for ident, body in source:gmatch("local%s+([%w_]+)%s*=%s*(%b{})") do
				local entries = {}
				local is_path_list = true
				for raw_entry in body:sub(2, -2):gsub("%-%-[^\n]*", ""):gmatch("[^,]+") do
					local entry = trim(raw_entry)
					if entry ~= "" then
						local resolved = entry:match('^"([^"]+)"$') or local_string_consts[entry]
						if not resolved then
							is_path_list = false
							break
						end
						entries[#entries + 1] = resolved
					end
				end
				if is_path_list and #entries > 0 then
					local_path_lists[ident] = entries
				end
			end

			-- Every hook_require registration's path must resolve here. A path
			-- passed as a table element, loop variable, parameter or another
			-- file's constant used to be skipped silently, which hid the
			-- duplicate game_mode hook_require behind the cold-boot crash.
			local position = 1
			while true do
				local call_start, open_paren, name = source:find("%f[%w_]([%w_]*hook_require[%w_]*)%s*%(", position)
				if not call_start then
					break
				end

				local is_declaration = source
					:sub(math.max(1, call_start - 40), call_start - 1)
					:find("function%s+[%w_.:]*$") ~= nil
				if registration_call_names[name] and not is_declaration then
					local arg, next_position = read_call_argument(source, open_paren + 1)
					-- Skip the receiver of explicit-self calls: f(_mod, path, ...).
					if arg == "self" or arg == "_mod" then
						arg = read_call_argument(source, next_position)
					end
					local literal = arg and (arg:match('^"([^"]+)"$') or local_string_consts[arg])
					local list = arg and local_path_lists[arg:match("^([%w_]+)%[[%w_]+%]$") or ""]
					local enclosing
					for fn_name in source:sub(1, call_start):gmatch("function%s+([%w_.:]+)%s*%(") do
						enclosing = fn_name
					end

					if literal then
						record_owner(literal, path)
					elseif list then
						for i = 1, #list do
							record_owner(list[i], path)
						end
					elseif not (arg == "path" and forwarding_functions[enclosing]) then
						local allowed = allowed_unresolved_sites[path .. ":" .. tostring(arg)]
						if allowed then
							for _, allowed_target in ipairs(allowed) do
								assert.is_truthy(
									source:find('"' .. allowed_target .. '"', 1, true),
									path .. " no longer declares allowlisted hook_require path " .. allowed_target
								)
								record_owner(allowed_target, path)
							end
						else
							unresolved[#unresolved + 1] = path
								.. ":"
								.. line_for_position(source, call_start)
								.. ": "
								.. tostring(arg)
						end
					end
				end

				position = open_paren + 1
			end
		end)

		for target, owners in pairs(owners_by_target) do
			if #owners > 1 then
				table.sort(owners)
				duplicates[#duplicates + 1] = target .. " => " .. table.concat(owners, ", ")
			end
		end

		table.sort(duplicates)
		assert.same({}, duplicates)
		table.sort(unresolved)
		assert.same({}, unresolved)
	end)

	it("boots BetterBots.lua with the real module files through the runtime hook_require guard", function()
		local ok, err, registered_paths, duplicate_hooks, callback_errors = boot_betterbots_with_real_modules()

		assert.is_true(ok, tostring(err))

		local registered = {}
		for i = 1, #registered_paths do
			registered[registered_paths[i]] = (registered[registered_paths[i]] or 0) + 1
		end
		-- Real module register_hooks ran (not stubs), so their paths reached the guard.
		assert.equals(1, registered["scripts/managers/bot/bot_spawning"])
		assert.equals(1, registered["scripts/managers/stats/stats_manager"])
		assert.equals(1, registered["scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective"])
		assert.equals(1, registered["scripts/managers/game_mode/game_modes/game_mode_expedition"])
		assert.equals(1, registered["scripts/managers/game_mode/game_modes/game_mode_survival"])

		-- A second mod:hook on the same engine (obj, method) from two modules is
		-- silently dropped by DMF. The bt_random_utility_node callback hosts the
		-- evaluate dispatcher that once collided with a module's own hook.
		assert.is_nil(callback_errors["scripts/extension_systems/behavior/nodes/bt_random_utility_node"])
		table.sort(duplicate_hooks)
		assert.same({}, duplicate_hooks)
	end)

	it("requires production hook_require call sites to use eager cached-module replay", function()
		local bare_hook_require_sites = {}
		local allow_bare_hook_require = {
			["scripts/mods/BetterBots/BetterBots.lua:scripts/extension_systems/behavior/nodes/bt_random_utility_node"] = true,
		}

		each_mod_source_file(function(path)
			local source = read_file(path)

			for target in source:gmatch('[:%.]hook_require%(%s*"([^"]+)"') do
				local key = path .. ":" .. target
				if not allow_bare_hook_require[key] then
					bare_hook_require_sites[#bare_hook_require_sites + 1] = key
				end
			end

			local local_string_consts = {}
			for ident, literal in source:gmatch('local%s+([%w_]+)%s*=%s*"([^"]+)"') do
				local_string_consts[ident] = literal
			end
			for ident in source:gmatch("[:%.]hook_require%(%s*([%w_]+)[,%)]") do
				local target = local_string_consts[ident]
				if target then
					local key = path .. ":" .. target
					if not allow_bare_hook_require[key] then
						bare_hook_require_sites[#bare_hook_require_sites + 1] = key
					end
				elseif ident ~= "path" then
					local key = path .. ":" .. ident
					bare_hook_require_sites[#bare_hook_require_sites + 1] = key
				end
			end
		end)

		table.sort(bare_hook_require_sites)
		assert.same({}, bare_hook_require_sites)
	end)

	it("keeps hook_require_now patch-state caches persistent across hot reload", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")

		assert.is_truthy(source:find('_persistent_weak_table%("bb_patched_ability_templates"', 1))
		assert.is_truthy(source:find('_persistent_weak_table%("bb_patched_weapon_templates"', 1))
		assert.is_truthy(source:find('_persistent_weak_table%("bb_patched_weapon_templates_ranged"', 1))
	end)

	it("warns hook install failures instead of echoing them as chat-only messages", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")

		assert.is_nil(source:find('mod:echo%("BetterBots: [^"]*hook install failed', 1))
		assert.is_truthy(source:find('mod:warning%("BetterBots: [^"]*hook install failed', 1))
	end)

	it("requires leaf hook_require_now shims to warn on fallback and preserve real callsites", function()
		local offenders = {}

		each_mod_source_file(function(path)
			local source = read_file(path)
			if source:find("local function _hook_require_now", 1, true) then
				if not source:find("hook_require_now_missing", 1, true) then
					offenders[#offenders + 1] = path .. ":missing warning"
				end
				if not source:find("hook_require_now%(_mod, path, callback, 4%)", 1) then
					offenders[#offenders + 1] = path .. ":missing caller-level override"
				end
			end
		end)

		table.sort(offenders)
		assert.same({}, offenders)
	end)

	it("does not hide hook_require_now installer failures behind pcall require", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")

		assert.is_nil(source:find("pcall%(require", 1))
		assert.is_truthy(source:find("package%.loaded%[path%]", 1))
	end)

	it("guards hook_require registration against same-path clobbers at runtime", function()
		local source = read_file("scripts/mods/BetterBots/BetterBots.lua")

		-- The raw DMF function must be stashed on the shared mod table so repeated script
		-- executions (hot reload) don't recursively wrap the previous guard.
		assert.is_truthy(source:find("mod%._raw_hook_require = mod%.hook_require", 1))
		assert.is_truthy(source:find("local _original_hook_require = mod%._raw_hook_require", 1))
		assert.is_truthy(source:find("local _hook_require_callsite_by_path = {}", 1, true))
		assert.is_truthy(source:find("BetterBots duplicate hook_require for %%s", 1))
	end)

	it("rejects duplicate DMF method hook ownership across BetterBots source files", function()
		local allowed_duplicates = {
			-- Test-only legacy helpers kept beside the production consolidated
			-- BotPerceptionExtension dispatcher; BetterBots.lua owns runtime install.
			["BotPerceptionExtension::_update_target_enemy"] = true,
		}
		local owners_by_target_method = {}
		local duplicates = {}

		each_mod_source_file(function(path)
			local source = read_file(path)
			for _, hook in ipairs(collect_method_hooks(path, source)) do
				local key = hook.target .. "::" .. hook.method_name
				local owners = owners_by_target_method[key]
				if not owners then
					owners = {}
					owners_by_target_method[key] = owners
				end

				owners[#owners + 1] = string.format("%s:%d:%s", hook.path, hook.line, hook.hook_type)
			end
		end)

		for key, owners in pairs(owners_by_target_method) do
			if #owners > 1 and not allowed_duplicates[key] then
				table.sort(owners)
				duplicates[#duplicates + 1] = key .. " => " .. table.concat(owners, ", ")
			end
		end

		table.sort(duplicates)
		assert.same({}, duplicates)
	end)

	it("lists each direct navmesh call and gwnav-reaching engine helper with its update phase", function()
		-- GwNavWorld.kick_async_update: "No Navigation related functions must be called before calling
		-- join_update(), otherwise crashes or other undefined behavior will occur" (Stingray GwNavWorld Lua
		-- reference). BehaviorSystem.update kicks (behavior_system.lua:70) and NavigationSystem.update joins
		-- (navigation_system.lua:36), so the input, character state and ability systems run inside the
		-- window. Each call is listed by file, name and count with its phase, so a new one fails here
		-- until its phase is reviewed. Only direct spellings and the helpers below are seen, not aliases
		-- or other engine helpers; hazard_avoidance_spec.lua covers the one "window" call's join.
		local gwnav_helpers = {
			_find_points = true, -- BotGroup._raycast -> GwNavQueries.raycast (bot_group.lua:722-814)
			-- PathTypeLinear._information_from_position -> SpawnPointQueries.group_from_position
			-- (path_type_linear.lua:104-112).
			travel_distance_from_position = true,
			aoe_threat_created = true, -- BotAoeThreat.detect_* -> NavQueries.ray_can_go (bot_aoe_threat.lua:27)
		}
		local reviewed = {
			-- ability_queue.try_queue from the BotBehaviorExtension.update hook.
			["charge_nav_validation.lua raycast x1"] = "behavior",
			["charge_nav_validation.lua ray_can_go x1"] = "behavior",
			-- BotBehaviorExtension._update_cover and _find_cover hooks.
			["cover_seeking.lua position_on_mesh x1"] = "behavior",
			["cover_seeking.lua group_from_position x1"] = "behavior",
			-- BotGroup._find_destination_points hook (GroupSystem.update, before the kick).
			["formation_spacing.lua _find_points x1"] = "group",
			-- BotGroup._update_move_targets hook (GroupSystem.update).
			["friendly_zones.lua position_on_mesh x1"] = "group",
			["friendly_zones.lua ray_can_go x1"] = "group",
			-- HazardPropExtension.set_current_state hook, where the damage that triggers the barrel lands;
			-- vanilla emits its own threat there (hazard_prop_extension.lua:160-177).
			["hazard_avoidance.lua aoe_threat_created x1"] = "damage",
			-- BotUnitInput._update_movement hook (input_system).
			["hazard_avoidance.lua ray_can_go x1"] = "window",
			-- BotGroup._update_pickups hook (GroupSystem.update).
			["material_pickup.lua travel_distance_from_position x1"] = "group",
			-- Chat commands and the autopilot (mod.update), outside the extension systems' update.
			["scenario_harness.lua position_on_mesh_guaranteed x1"] = "mod_update",
			["scenario_harness.lua raycast x2"] = "mod_update",
			-- BtMeleeAttackAction.run hook (minion brains in BehaviorSystem.update, before the kick).
			["timed_dodge.lua ray_can_go x1"] = "behavior",
		}
		local found = {}

		each_mod_source_file(function(path)
			local source = read_file(path):gsub("%-%-%[%[.-%]%]", ""):gsub("%-%-[^\n]*", "")
			local file = path:match("[^/]+$")
			local counts = {}
			for qualifier, name in source:gmatch('([%w_]+)"?%)?%.([%w_]+)%s*[%(,]') do
				if qualifier:find("^_?GwNav") or qualifier:lower():find("queries$") then
					counts[name] = (counts[name] or 0) + 1
				end
			end
			for name in source:gmatch(":([%w_]+)%(") do
				if gwnav_helpers[name] then
					counts[name] = (counts[name] or 0) + 1
				end
			end
			for name, count in pairs(counts) do
				found[#found + 1] = string.format("%s %s x%d", file, name, count)
			end
		end)

		local expected = {}
		for key in pairs(reviewed) do
			expected[#expected + 1] = key
		end
		table.sort(expected)
		table.sort(found)
		assert.same(expected, found)
	end)

	it("keeps mod-local helper loading in BetterBots.lua instead of leaf modules", function()
		each_mod_source_file(function(path)
			if path ~= "scripts/mods/BetterBots/BetterBots.lua" then
				local handle = assert(io.open(path, "r"))
				local source = assert(handle:read("*a"))
				handle:close()

				assert.is_nil(
					source:find('require%("scripts/mods/BetterBots/', 1),
					path .. " must not require BetterBots local modules directly"
				)
				assert.is_nil(
					source:find('dofile%("scripts/mods/BetterBots/', 1),
					path .. " must not dofile BetterBots local modules directly"
				)
			end
		end)
	end)

	it("routes startup debug chatter through the log-level gate instead of unconditional echo", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_nil(source:find('mod:echo%("BetterBots DEBUG: logging enabled %(level=', 1))
		assert.is_truthy(source:find('_debug_log%(%s*"startup:logging"', 1))
	end)

	it("keeps the startup banner free of hardcoded module counts", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('mod:echo%("BetterBots loaded"%)', 1))
		assert.is_nil(source:find('mod:echo%("BetterBots loaded %(', 1))
		assert.is_nil(source:find("local _MODULE_COUNT =", 1, true))
	end)

	it("emits an install log for the consolidated bt_bot_melee_action hook", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('"hook_require:bt_bot_melee_action"', 1))
	end)

	it("keeps BotBehaviorExtension hook_require consolidated in BetterBots.lua", function()
		local main_source = read_file("scripts/mods/BetterBots/BetterBots.lua")
		local revive_source = read_file("scripts/mods/BetterBots/revive_ability.lua")

		local hook_pattern = 'hook_require_now%("scripts/extension_systems/behavior/bot_behavior_extension"'
		local main_count = 0
		for _ in main_source:gmatch(hook_pattern) do
			main_count = main_count + 1
		end
		local revive_count = 0
		for _ in revive_source:gmatch(hook_pattern) do
			revive_count = revive_count + 1
		end

		assert.equals(1, main_count)
		assert.equals(0, revive_count)
		assert.is_truthy(main_source:find("ReviveAbility%.on_refresh_destination", 1))
		assert.is_truthy(main_source:find("MulePickup%.on_refresh_destination", 1))
	end)

	it("restores session-scoped EventLog behavior on bootstrap after hot reload", function()
		local saved_mods = rawget(_G, "Mods")
		local event_log = dofile("scripts/mods/BetterBots/event_log.lua")

		_G.Mods = {
			lua = {
				io = {
					open = function()
						return nil
					end,
				},
				os = {
					execute = function() end,
					time = function()
						return 123
					end,
				},
			},
		}

		event_log._reset()

		local harness = make_bootstrap_harness({
			Debug = {
				collect_alive_bots = function()
					return { { unit = "bot_unit_1" } }
				end,
			},
			EventLog = event_log,
		})

		harness.mod:set("enable_event_log", true)
		harness:load()

		assert.is_true(event_log.is_enabled())
		assert.are.equal(0, #event_log._get_buffer())
		event_log.emit({ event = "probe" })
		assert.are.equal(1, #event_log._get_buffer())

		_G.Mods = saved_mods
	end)

	it("persists /bb_reset through DMF instead of the BetterBots mod object", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('rawget%(_G, "dmf"%)', 1))
		assert.is_truthy(source:find('type%(dmf_module%.save_unsaved_settings_to_file%) == "function"', 1))
		assert.is_truthy(source:find("dmf_module%.save_unsaved_settings_to_file%(", 1))
		assert.is_nil(source:find("mod%.save_unsaved_settings_to_file", 1))
		assert.is_nil(source:find("mod:save_unsaved_settings_to_file", 1))
	end)

	it("reports /bb_reset persistence failures instead of claiming success", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find("local save_ok", 1, true))
		assert.is_truthy(source:find("saving to disk failed", 1, true))
	end)

	it("refreshes human-likeness BotSettings patch when setting changes", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find("function mod%.on_setting_changed%(setting_id%)", 1))
		assert.is_truthy(source:find("local TIMING_SETTING_IDS = {", 1, true))
		assert.is_truthy(source:find("human_timing_profile = true", 1, true))
		assert.is_truthy(source:find("human_timing_opportunistic_jitter_max_ms = true", 1, true))
		assert.is_truthy(source:find("if TIMING_SETTING_IDS%[setting_id%] then", 1))
		assert.is_truthy(source:find("HumanLikeness%.patch_bot_settings%(", 1))
		assert.is_nil(source:find('if setting_id == "enable_human_likeness" then', 1, true))
	end)

	it("eagerly patches BotSettings in case bot_settings was already required", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('mod:hook_require_now%("scripts/settings/bot/bot_settings"', 1))
	end)

	it("refreshes live mule pickup state when the grimoire setting changes", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('if setting_id == "enable_bot_grimoire_pickup" then', 1, true))
		assert.is_truthy(source:find("MulePickup%.patch_pickups%(", 1))
		assert.is_truthy(source:find("MulePickup%.sync_live_bot_groups%(", 1))
	end)

	it("exposes the full 0-100 bot ranged ammo slider and warp peril slider in DMF settings", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots_data.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find('make_numeric("bot_ranged_ammo_threshold", { 0, 100 }, 5)', 1, true))
		assert.is_truthy(source:find('make_numeric("warp_weapon_peril_threshold", { 0, 100 }, 1)', 1, true))
	end)

	it("surfaces weapon-special behavior in the melee and ranged settings copy", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots_localization.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find("supported melee weapon specials", 1, true))
		assert.is_truthy(source:find("supported shotgun special shells", 1, true))
		assert.is_truthy(source:find("warp_weapon_peril_threshold = {", 1, true))
	end)

	it("keeps settings UI organized through behavior-focused groups", function()
		local handle = assert(io.open("scripts/mods/BetterBots/BetterBots_data.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_truthy(source:find("local DEFAULTS = Settings.DEFAULTS", 1, true))
		assert.is_truthy(source:find("local function make_slot_dropdown", 1, true))
		assert.is_truthy(source:find("local function make_checkbox", 1, true))
		local team_setup_index = assert(source:find('setting_id = "bot_profiles_group"', 1, true))
		local abilities_index = assert(source:find('setting_id = "abilities_group"', 1, true))
		local combat_index = assert(source:find('setting_id = "bot_feature_toggles_group"', 1, true))
		local support_index = assert(source:find('setting_id = "bot_tuning_group"', 1, true))
		local diagnostics_index = assert(source:find('setting_id = "diagnostics_group"', 1, true))
		assert.is_true(team_setup_index < abilities_index)
		assert.is_true(abilities_index < combat_index)
		assert.is_true(combat_index < support_index)
		assert.is_true(support_index < diagnostics_index)
		assert.is_nil(source:find('setting_id = "healing_deferral_group"', 1, true))
		assert.is_truthy(source:find("make_slot_dropdown%(1, DEFAULTS%.bot_slot_1_profile%)"))
		assert.is_truthy(source:find("make_slot_dropdown%(5, DEFAULTS%.bot_slot_5_profile%)"))
		assert.is_truthy(source:find('setting_id = "bot_weapon_quality"', 1, true))
		assert.is_truthy(source:find('setting_id = "bot_survivability_profile"', 1, true))
		assert.is_truthy(source:find('make_checkbox("enable_bot_incoming_damage_reduction")', 1, true))
		assert.is_truthy(source:find('make_checkbox("enable_melee_improvements", {', 1, true))
		assert.is_truthy(source:find('make_checkbox("enable_ammo_policy", {', 1, true))
		assert.is_truthy(source:find('make_checkbox("enable_charge_nav_validation")', combat_index, true))
		local diagnostics_body = source:sub(diagnostics_index)
		assert.is_nil(diagnostics_body:find('make_checkbox("enable_charge_nav_validation")', 1, true))
		assert.is_nil(source:find('setting_id = "bot_slots_core_group"', 1, true))
		assert.is_nil(source:find('setting_id = "bot_slots_tertium_group"', 1, true))
		assert.is_truthy(source:find('text = "behavior_profile_testing", value = "testing"', 1, true))
		local loc_handle = assert(io.open("scripts/mods/BetterBots/BetterBots_localization.lua", "r"))
		local localization = assert(loc_handle:read("*a"))
		loc_handle:close()
		assert.is_truthy(localization:find('en = title("Combat Abilities")', 1, true))
		assert.is_truthy(localization:find('en = title("Combat Behavior")', 1, true))
		assert.is_truthy(localization:find('en = title("Support & Pickups")', 1, true))
		assert.is_truthy(localization:find('en = title("Bot Team Setup")', 1, true))
		assert.is_truthy(localization:find('en = "Prevent unsafe charge paths"', 1, true))
		assert.is_truthy(localization:find('bot_weapon_quality = {%s*en = "Bot weapon quality"', 1))
		assert.is_nil(localization:find("bot_slots_core_group = {", 1, true))
		assert.is_nil(localization:find("bot_slots_tertium_group = {", 1, true))
		assert.is_truthy(localization:find('bot_weapon_quality_max = {%s*en = "Max %(fully upgraded%)"', 1))
		assert.is_nil(localization:find("vanilla"))
		assert.is_nil(localization:find("Game default", 1, true))
		assert.is_nil(localization:find("Bot Tweaks", 1, true))
		assert.is_nil(localization:find("Bot Tuning", 1, true))
		assert.is_nil(localization:find("Healing Priority", 1, true))
	end)

	it("centralizes combat ability identity instead of duplicating veteran sniffers", function()
		local function read(path)
			local handle = assert(io.open(path, "r"))
			local source = assert(handle:read("*a"))
			handle:close()
			return source
		end

		local settings = read("scripts/mods/BetterBots/settings.lua")
		local heuristics = read("scripts/mods/BetterBots/heuristics.lua")
		local revive = read("scripts/mods/BetterBots/revive_ability.lua")

		assert.is_nil(settings:find("local function _veteran_class_tag", 1, true))
		assert.is_nil(heuristics:find("local function _resolve_veteran_class_tag", 1, true))
		assert.is_nil(revive:find("local function _combat_ability_name", 1, true))
	end)

	it("heuristics_context.lua uses breed.ranged for ranged_count (not tags.ranged)", function()
		local handle = assert(io.open("scripts/mods/BetterBots/heuristics_context.lua", "r"))
		local source = assert(handle:read("*a"))
		handle:close()

		assert.is_nil(
			source:find('_is_tagged%(tags, "ranged"%)'),
			"ranged_count must use enemy_breed.ranged, not _is_tagged(tags, 'ranged')"
		)
		assert.is_not_nil(
			source:find("enemy_breed%.ranged"),
			"ranged_count classification must check enemy_breed.ranged"
		)
	end)

	describe("cross-module category drift guard", function()
		local function extract_table_keys(source, table_name)
			local block = source:match("local%s+" .. table_name .. "%s*=%s*(%b{})")
			assert.is_not_nil(block, "could not find '" .. table_name .. "' in source")
			local keys = {}
			-- Match bare identifiers on the LHS of '=' (not inside ["string"] form)
			for key in block:gmatch("([%w_]+)%s*=") do
				keys[key] = true
			end
			return keys
		end

		it("TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY keys all exist in team_cooldown CATEGORY_MAP", function()
			local identity_source = read_file("scripts/mods/BetterBots/combat_ability_identity.lua")
			local team_source = read_file("scripts/mods/BetterBots/team_cooldown.lua")

			local identity_keys = extract_table_keys(identity_source, "TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY")
			local team_keys = extract_table_keys(team_source, "CATEGORY_MAP")

			assert.is_true(next(identity_keys) ~= nil, "identity TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY is empty")
			assert.is_true(next(team_keys) ~= nil, "team_cooldown CATEGORY_MAP is empty")

			for key in pairs(identity_keys) do
				assert.is_true(
					team_keys[key] == true,
					"combat_ability_identity.TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY key '"
						.. key
						.. "' is missing from team_cooldown.CATEGORY_MAP — drift detected"
				)
			end

			-- Inverse: team_cooldown CATEGORY_MAP entries that look like semantic keys
			-- (not raw engine templates) should be known to the identity module.
			for key in pairs(team_keys) do
				assert.is_true(
					identity_keys[key] == true,
					"team_cooldown.CATEGORY_MAP key '"
						.. key
						.. "' is missing from combat_ability_identity.TEAM_COOLDOWN_CATEGORY_BY_SEMANTIC_KEY — drift detected"
				)
			end
		end)

		it("CATEGORY_SETTING_BY_SEMANTIC_KEY entries match settings.lua CATEGORY_* tables", function()
			local Settings = dofile("scripts/mods/BetterBots/settings.lua")
			local identity_source = read_file("scripts/mods/BetterBots/combat_ability_identity.lua")

			local identity_keys = extract_table_keys(identity_source, "CATEGORY_SETTING_BY_SEMANTIC_KEY")
			assert.is_true(next(identity_keys) ~= nil, "CATEGORY_SETTING_BY_SEMANTIC_KEY is empty")

			local settings_union = {}
			assert.is_not_nil(Settings._CATEGORY_TABLES, "settings._CATEGORY_TABLES not exposed")
			for _, tbl in pairs(Settings._CATEGORY_TABLES) do
				for template_name in pairs(tbl) do
					settings_union[template_name] = true
				end
			end

			-- Forward: every non-veteran semantic key in the identity module must appear
			-- in at least one of settings.lua's CATEGORY_* tables. Veteran shared templates
			-- (veteran_combat_ability_stance/shout) are resolved by the identity module
			-- itself and intentionally absent from the settings tables.
			for key in pairs(identity_keys) do
				if not key:match("^veteran_") then
					assert.is_true(
						settings_union[key] == true,
						"combat_ability_identity semantic key '"
							.. key
							.. "' is missing from settings.lua CATEGORY_* tables — drift detected"
					)
				end
			end

			-- Inverse: every template in the settings CATEGORY_* tables must have a
			-- category_setting_id entry in the identity module.
			for template_name in pairs(settings_union) do
				assert.is_true(
					identity_keys[template_name] == true,
					"settings.lua CATEGORY_* template '"
						.. template_name
						.. "' is missing from combat_ability_identity.CATEGORY_SETTING_BY_SEMANTIC_KEY — drift detected"
				)
			end
		end)
	end)

	describe("widget parity guard", function()
		it("surfaces the new human-likeness profile widgets and localization keys", function()
			local data_source = read_file("scripts/mods/BetterBots/BetterBots_data.lua")
			local localization_source = read_file("scripts/mods/BetterBots/BetterBots_localization.lua")

			assert.is_truthy(data_source:find('setting_id = "human_timing_profile"', 1, true))
			assert.is_truthy(data_source:find('setting_id = "pressure_leash_profile"', 1, true))
			assert.is_truthy(data_source:find('text = "human_timing_profile_auto", value = "auto"', 1, true))
			assert.is_truthy(data_source:find('text = "pressure_leash_profile_auto", value = "auto"', 1, true))
			assert.is_nil(data_source:find('setting_id = "enable_human_likeness"', 1, true))
			assert.is_truthy(data_source:find("show_widgets = { 1, 2, 3, 4, 5, 6, 7 }", 1, true))
			assert.is_truthy(data_source:find("show_widgets = { 1, 2, 3, 4 }", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_description = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_auto = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_off = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_fast = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_medium = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_slow = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_profile_custom = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_reaction_min_description = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_reaction_max_description = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_defensive_jitter_min_ms_description = {", 1, true))
			assert.is_truthy(localization_source:find("human_timing_defensive_jitter_max_ms_description = {", 1, true))
			assert.is_truthy(
				localization_source:find("human_timing_opportunistic_jitter_min_ms_description = {", 1, true)
			)
			assert.is_truthy(
				localization_source:find("human_timing_opportunistic_jitter_max_ms_description = {", 1, true)
			)
			assert.is_truthy(localization_source:find("pressure_leash_profile = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_description = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_auto = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_off = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_light = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_medium = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_strong = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_profile_custom = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_start_rating_description = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_full_rating_description = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_scale_percent_description = {", 1, true))
			assert.is_truthy(localization_source:find("pressure_leash_floor_m_description = {", 1, true))
		end)

		it("every widget setting_id has a matching Settings.DEFAULTS entry and vice versa", function()
			local Settings = dofile("scripts/mods/BetterBots/settings.lua")
			local data_source = read_file("scripts/mods/BetterBots/BetterBots_data.lua")

			-- Extract all setting_id string literals from the widget definitions.
			-- Skip fragment strings that are part of Lua concatenations (..) used by
			-- factory functions like make_slot_dropdown — those are synthesized below.
			local widget_ids = {}
			for prefix, setting_id, suffix in data_source:gmatch('([%.]?)setting_id%s*=%s*"([^"]+)"([^,}]*)') do
				local is_concat_fragment = suffix:find("%.%.") ~= nil
				if not is_concat_fragment and not setting_id:match("_group$") and prefix ~= "." then
					widget_ids[setting_id] = true
				end
			end

			-- Synthesized slot dropdowns are generated by make_slot_dropdown(1..5) and
			-- only appear in the source as 'bot_slot_" .. tostring(slot) .. "_profile'.
			-- Detect the factory call and inject the expected ids.
			if data_source:find("make_slot_dropdown%(%s*1%s*,") then
				for slot = 1, 5 do
					widget_ids["bot_slot_" .. slot .. "_profile"] = true
				end
			end
			-- make_numeric("foo", ...) is already covered by the setting_id regex pattern
			-- because make_numeric passes the id through as a string literal at call site.
			for setting_id in data_source:gmatch('make_numeric%(%s*"([^"]+)"') do
				widget_ids[setting_id] = true
			end
			for setting_id in data_source:gmatch('make_checkbox%(%s*"([^"]+)"') do
				widget_ids[setting_id] = true
			end

			assert.is_true(next(widget_ids) ~= nil, "no widget setting_ids discovered in BetterBots_data.lua")

			-- Forward: every widget id must map to a DEFAULTS entry
			for id in pairs(widget_ids) do
				assert.is_not_nil(
					Settings.DEFAULTS[id],
					"widget setting_id '" .. id .. "' has no matching entry in Settings.DEFAULTS"
				)
			end

			-- Inverse: every DEFAULTS key must have a matching widget
			for id in pairs(Settings.DEFAULTS) do
				assert.is_true(
					widget_ids[id] == true,
					"Settings.DEFAULTS['" .. id .. "'] has no matching widget in BetterBots_data.lua"
				)
			end
		end)
	end)

	it("engagement_leash module loads without error", function()
		local ok, result = pcall(dofile, "scripts/mods/BetterBots/engagement_leash.lua")
		assert.is_true(ok, "engagement_leash.lua failed to load: " .. tostring(result))
		assert.is_not_nil(result)
		assert.is_not_nil(result.init)
		assert.is_not_nil(result.register_hooks)
		assert.is_not_nil(result.compute_effective_leash)
		assert.is_not_nil(result.record_charge)
		assert.is_not_nil(result.is_movement_ability)
	end)
	it("passes split heuristics modules into Heuristics.init", function()
		local harness = make_bootstrap_harness()
		harness:load()

		local heuristics_init = find_named_call(harness.init_calls, "Heuristics")

		assert.equals(harness.modules.HeuristicsContext, heuristics_init.deps.context_module)
		assert.equals(harness.modules.HeuristicsVeteran, heuristics_init.deps.veteran_module)
		assert.equals(harness.modules.HeuristicsZealot, heuristics_init.deps.zealot_module)
		assert.equals(harness.modules.HeuristicsPsyker, heuristics_init.deps.psyker_module)
		assert.equals(harness.modules.HeuristicsOgryn, heuristics_init.deps.ogryn_module)
		assert.equals(harness.modules.HeuristicsArbites, heuristics_init.deps.arbites_module)
		assert.equals(harness.modules.HeuristicsHiveScum, heuristics_init.deps.hive_scum_module)
		assert.equals(harness.modules.HeuristicsSkitarii, heuristics_init.deps.skitarii_module)
		assert.equals(harness.modules.HeuristicsSisters, heuristics_init.deps.sisters_module)
		assert.equals(harness.modules.HeuristicsGrenade, heuristics_init.deps.grenade_module)
	end)
end)

-- Stateless harness for target_type_hysteresis_spec.lua: global overrides and
-- drivers that run the module's hooks against stubbed engine globals.

local test_helper = require("tests.test_helper")

local function find_debug_log(logs, fragment)
	for i = 1, #logs do
		if logs[i].message:find(fragment, 1, true) then
			return logs[i]
		end
	end

	return nil
end

local function with_global_overrides(overrides, callback)
	local saved = {}
	local keys = {}

	for key, value in pairs(overrides) do
		saved[key] = rawget(_G, key)
		keys[#keys + 1] = key
		rawset(_G, key, value)
	end

	local ok, result_or_err = xpcall(callback, debug.traceback)

	for i = 1, #keys do
		local key = keys[i]
		rawset(_G, key, saved[key])
	end

	if not ok then
		error(result_or_err, 0)
	end

	return result_or_err
end

local function run_hooked_selection(opts)
	opts = opts or {}

	local RuntimeHysteresis = dofile("scripts/mods/BetterBots/target_type_hysteresis.lua")
	local saved_require = require
	local saved_script_unit = _G.ScriptUnit
	local saved_vector3 = _G.Vector3
	local saved_position_lookup = _G.POSITION_LOOKUP
	local saved_health_alive = _G.HEALTH_ALIVE
	local warnings = {}
	local debug_logs = {}
	local perf_tags = {}
	local perf_token = 0
	local bot_selection = opts.bot_selection or {}
	local enabled = opts.is_enabled
	local bot_perception_extension = {
		_threat_units = opts.threat_units or {},
	}
	-- Stands in for vanilla BotPerceptionExtension._update_target_enemy.
	local function vanilla_update_target_enemy(perception_component, t)
		perception_component.target_enemy = opts.vanilla_target_enemy or "target_1"
		perception_component.target_enemy_distance = opts.vanilla_target_enemy_distance or 2
		perception_component.target_enemy_type = opts.vanilla_target_type or "ranged"
		perception_component.target_enemy_reevaluation_t = opts.vanilla_reevaluation_t or t
		perception_component.incoming_projectile = opts.vanilla_incoming_projectile
	end

	rawset(_G, "require", function(path)
		if path == "scripts/utilities/bot_target_selection" then
			return {
				opportunity_weight = bot_selection.opportunity_weight or function()
					return 0
				end,
				priority_weight = bot_selection.priority_weight or function()
					return 0
				end,
				monster_weight = bot_selection.monster_weight or function()
					return 0
				end,
				invulnerable_weight = bot_selection.invulnerable_weight or function()
					return 0
				end,
				current_target_weight = bot_selection.current_target_weight or function()
					return 0
				end,
				gestalt_weight = bot_selection.gestalt_weight or function()
					return 0
				end,
				slot_weight = bot_selection.slot_weight or function()
					return 0
				end,
				melee_distance_weight = bot_selection.melee_distance_weight or function()
					return 0
				end,
				ranged_distance_weight = bot_selection.ranged_distance_weight or function()
					return 0
				end,
				line_of_sight_weight = bot_selection.line_of_sight_weight or function()
					return 0
				end,
			}
		end

		if path == "scripts/utilities/breed" then
			return {
				is_player = function()
					return false
				end,
			}
		end

		if path == "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout" then
			return opts.visual_loadout_api
				or {
					weapon_template_from_slot = function(_visual_loadout_extension, slot_name)
						if slot_name == "slot_secondary" then
							return opts.bot_secondary_weapon_template
						end

						return nil
					end,
				}
		end

		return saved_require(path)
	end)

	_G.ScriptUnit = {
		has_extension = function(unit, system_name)
			if unit == "bot_1" and system_name == "unit_data_system" then
				return test_helper.make_player_unit_data_extension({
					inventory = { wielded_slot = opts.bot_wielded_slot or "slot_secondary" },
					combat_ability = opts.bot_combat_ability,
					combat_ability_action = opts.bot_combat_ability_action,
				})
			end

			if unit == "bot_1" and system_name == "visual_loadout_system" then
				return opts.visual_loadout_extension or { unit = unit }
			end

			if unit == "target_1" and system_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension(opts.target_breed or {
					name = "renegade_gunner",
					not_bot_target = false,
				})
			end

			local extra_breed = opts.extra_target_breeds and opts.extra_target_breeds[unit]
			if extra_breed and system_name == "unit_data_system" then
				return test_helper.make_minion_unit_data_extension(extra_breed)
			end
		end,
	}
	_G.Vector3 = {
		distance_squared = function()
			return opts.target_distance_sq or 4
		end,
	}
	_G.POSITION_LOOKUP = {
		target_1 = { x = 1, y = 0, z = 0 },
	}
	_G.HEALTH_ALIVE = {
		target_1 = opts.target_alive ~= false,
	}
	for unit in pairs(opts.extra_target_breeds or {}) do
		_G.POSITION_LOOKUP[unit] = { x = 2, y = 0, z = 0 }
		_G.HEALTH_ALIVE[unit] = true
	end

	RuntimeHysteresis.init({
		mod = {
			hook_require = function() end,
			hook_safe = function() end,
			warning = function(_, message)
				warnings[#warnings + 1] = message
			end,
		},
		unit_label = tostring,
		debug_log = function(key, fixed_t, message)
			debug_logs[#debug_logs + 1] = {
				key = key,
				fixed_t = fixed_t,
				message = message,
			}
		end,
		debug_enabled = function()
			return opts.debug_enabled == true
		end,
		fixed_time = function()
			return opts.fixed_t or opts.t or 0
		end,
		is_enabled = function()
			return enabled ~= false
		end,
		perf = {
			begin = function()
				perf_token = perf_token + 1
				return perf_token
			end,
			finish = function(tag, token)
				perf_tags[#perf_tags + 1] = { tag = tag, token = token }
			end,
		},
		immediate_melee_pressure_distance = opts.immediate_melee_pressure_distance,
		is_stance_retention_enabled = opts.is_stance_retention_enabled,
		is_conserve_ammo_on_trash_enabled = opts.conserve_ammo_on_trash ~= nil and function()
			return opts.conserve_ammo_on_trash
		end or nil,
		anti_armor_ranged_policy = opts.anti_armor_ranged_policy,
		close_range_ranged_policy = opts.close_range_ranged_policy or function(weapon_template)
			local keywords = weapon_template and weapon_template.keywords or {}
			for i = 1, #keywords do
				if keywords[i] == "flamer" then
					return {
						family = "flamer",
						hold_ranged_target_distance_sq = 100,
						hipfire_distance_sq = 100,
					}
				end
			end

			return nil
		end,
	})

	local perception_component = {
		target_enemy = opts.previous_target_enemy,
		target_enemy_type = opts.previous_target_type or "melee",
		target_enemy_reevaluation_t = opts.previous_reevaluation_t or 0,
		target_ally = nil,
	}
	local invoke_count = opts.repeat_calls or 1
	local side = opts.side
		or {
			aggroed_minion_target_units = { target_1 = true },
			ai_target_units = { "target_1" },
		}

	local t = opts.t or 1
	for _ = 1, invoke_count do
		local pre_state = {
			target_enemy = perception_component.target_enemy,
			target_enemy_type = perception_component.target_enemy_type,
			target_enemy_reevaluation_t = perception_component.target_enemy_reevaluation_t,
		}
		vanilla_update_target_enemy(perception_component, t)
		RuntimeHysteresis.post_update_target_enemy(
			bot_perception_extension,
			pre_state,
			"bot_1",
			{ x = 0, y = 0, z = 0 },
			perception_component,
			{ melee_gestalt = "linesman", ranged_gestalt = "killshot" },
			{},
			side,
			{},
			0,
			t
		)
	end

	rawset(_G, "require", saved_require)
	_G.ScriptUnit = saved_script_unit
	_G.Vector3 = saved_vector3
	_G.POSITION_LOOKUP = saved_position_lookup
	_G.HEALTH_ALIVE = saved_health_alive

	return {
		perception_component = perception_component,
		warnings = warnings,
		debug_logs = debug_logs,
		perf_tags = perf_tags,
	}
end

local function run_inventory_switch_enter_hook(opts)
	opts = opts or {}

	local RuntimeHysteresis = dofile("scripts/mods/BetterBots/target_type_hysteresis.lua")
	local saved_script_unit = _G.ScriptUnit
	local debug_logs = {}
	local inventory_switch_action = {
		enter = function(_self, _unit, _breed, _blackboard, scratchpad)
			scratchpad.inventory_component = {
				wielded_slot = opts.wielded_slot or "slot_secondary",
			}
		end,
	}

	_G.ScriptUnit = {
		extension = function(unit, system_name)
			if unit == "bot_1" and system_name == "unit_data_system" then
				return test_helper.make_player_unit_data_extension({
					inventory = { wielded_slot = opts.wielded_slot or "slot_secondary" },
				})
			end
		end,
	}

	RuntimeHysteresis.init({
		mod = {
			hook_require = function(_, path, callback)
				if path == "scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_inventory_switch_action" then
					callback(inventory_switch_action)
				end
			end,
			hook_safe = function(_, target, method_name, handler)
				local original = target[method_name]
				target[method_name] = function(...)
					local result = original(...)
					handler(...)
					return result
				end
			end,
			warning = function() end,
		},
		unit_label = tostring,
		debug_log = function(key, fixed_t, message)
			debug_logs[#debug_logs + 1] = {
				key = key,
				fixed_t = fixed_t,
				message = message,
			}
		end,
		debug_enabled = function()
			return opts.debug_enabled ~= false
		end,
		fixed_time = function()
			return opts.fixed_t or 0
		end,
		is_enabled = function()
			return true
		end,
		bot_slot_for_unit = function()
			return opts.bot_slot or 4
		end,
	})

	RuntimeHysteresis.register_hooks()
	inventory_switch_action.enter(
		{},
		"bot_1",
		nil,
		{ perception = { target_enemy_type = opts.target_type or "melee" } },
		{},
		{ wanted_slot = opts.wanted_slot or "slot_primary" },
		opts.t or 3
	)

	_G.ScriptUnit = saved_script_unit

	return debug_logs
end

return {
	find_debug_log = find_debug_log,
	with_global_overrides = with_global_overrides,
	run_hooked_selection = run_hooked_selection,
	run_inventory_switch_enter_hook = run_inventory_switch_enter_hook,
}

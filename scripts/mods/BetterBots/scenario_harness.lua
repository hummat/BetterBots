-- scenario_harness.lua -- scripted in-mission validation scenarios (#100)
local M = {}

local _mod
local _event_log
local _fixed_time
local _debug
local _spawned_units = {}
local _scenarios -- scenario_definitions.lua SCENARIOS
local _scenario_order -- scenario_definitions.lua SCENARIO_ORDER

local ENEMY_SIDE_ID = 2
-- Projection window for finding the navmesh under a spawn anchor.
local NAV_ABOVE = 2
local NAV_BELOW = 2

local function _echo(message)
	if _mod and _mod.echo then
		_mod:echo(message)
	end
end

local function _emit(event)
	if _event_log and _event_log.emit then
		_event_log.emit(event)
	end
end

local function _now()
	return _fixed_time and _fixed_time() or 0
end

local function _parse_command_args(...)
	local count = select("#", ...)
	if count == 0 then
		return nil, {}
	end

	local raw = select(1, ...)
	if raw == nil then
		return nil, {}
	end

	local tokens = {}
	for i = 1, count do
		raw = select(i, ...)
		if raw ~= nil then
			for token in tostring(raw):gmatch("%S+") do
				tokens[#tokens + 1] = token
			end
		end
	end

	return tokens[1], {
		distance = tonumber(tokens[2]),
		count = tonumber(tokens[3]),
	}
end

local function _clamp_number(value, default, min_value, max_value)
	local number = tonumber(value)
	if not number then
		return default
	end
	if number < min_value then
		return min_value
	end
	if number > max_value then
		return max_value
	end

	return number
end

local function _spawn_repeat_count(options, scenario)
	local max_repeat = scenario and scenario.max_repeat or 12
	return math.floor(_clamp_number(options and options.count, 1, 1, max_repeat))
end

local function _spawn_forward(spawn, options)
	return _clamp_number(options and options.distance, spawn.forward, 2, 80)
end

local function _spawn_right(spawn, repeat_index, repeat_count)
	local base_right = spawn.right or 0
	if repeat_count <= 1 then
		return base_right
	end

	return base_right + (repeat_index - (repeat_count + 1) / 2) * 2
end

local function _alive_bot_unit()
	local bots = _debug and _debug.collect_alive_bots and _debug.collect_alive_bots() or nil
	if not bots then
		return nil
	end

	for i = 1, #bots do
		local unit = bots[i] and bots[i].unit
		if unit and Unit and Unit.alive and Unit.alive(unit) then
			return unit
		end
	end

	return nil
end

local function _is_server()
	local game_session = Managers and Managers.state and Managers.state.game_session
	return game_session and game_session.is_server and game_session:is_server() == true
end

local function _local_player_unit()
	local player_manager = Managers and Managers.player
	local player = player_manager and player_manager.local_player and player_manager:local_player(1)
	if not player then
		return nil
	end

	if player.unit_is_alive and not player:unit_is_alive() then
		return nil
	end

	return player.player_unit
end

local function _component(value, field)
	return value and (value[field] or 0) or 0
end

local function _vector(x, y, z)
	if Vector3 then
		return Vector3(x, y, z)
	end

	return { x = x, y = y, z = z }
end

local function _relative_position(origin, rotation, forward_distance, right_distance)
	local forward = Quaternion.forward and Quaternion.forward(rotation) or _vector(1, 0, 0)
	local right = Quaternion.right and Quaternion.right(rotation) or _vector(0, 1, 0)
	local fx, fy, fz = _component(forward, "x"), _component(forward, "y"), _component(forward, "z")
	local rx, ry, rz = _component(right, "x"), _component(right, "y"), _component(right, "z")
	local ox, oy, oz = _component(origin, "x"), _component(origin, "y"), _component(origin, "z")
	local forward_scale = forward_distance or 0
	local right_scale = right_distance or 0

	return _vector(
		ox + fx * forward_scale + rx * right_scale,
		oy + fy * forward_scale + ry * right_scale,
		oz + fz * forward_scale + rz * right_scale
	)
end

-- Walks the navmesh from the anchor toward the wanted point and stops at the first border,
-- so a spawn lands on walkable ground on the anchor's side of any wall.
local function _place_on_nav_mesh(origin, wanted_position)
	local nav_mesh_manager = Managers and Managers.state and Managers.state.nav_mesh
	local nav_world = nav_mesh_manager and nav_mesh_manager:nav_world()
	if not nav_world then
		return wanted_position, "unchecked"
	end

	local NavQueries = require("scripts/utilities/nav_queries")
	-- nil on the server (SoloPlay host): NavMeshManager only builds it for clients.
	local traverse_logic = nav_mesh_manager:client_traverse_logic()
	local origin_on_mesh =
		NavQueries.position_on_mesh_guaranteed(nav_world, origin, NAV_ABOVE, NAV_BELOW, traverse_logic)
	if not origin_on_mesh then
		return wanted_position, "unchecked"
	end

	-- The engine binding rejects an explicit nil traverse logic, so drop the argument instead.
	local unobstructed, hit_position
	if traverse_logic then
		unobstructed, hit_position = GwNavQueries.raycast(nav_world, origin_on_mesh, wanted_position, traverse_logic)
	else
		unobstructed, hit_position = GwNavQueries.raycast(nav_world, origin_on_mesh, wanted_position)
	end

	return hit_position or origin_on_mesh, unobstructed and "nav_clear" or "nav_clamped"
end

local function _spawn_params(target_unit, spawn)
	local params = {
		optional_health_modifier = spawn.health_modifier,
	}
	if spawn.aggro_state ~= false then
		params.optional_aggro_state = spawn.aggro_state or "aggroed"
	end
	if spawn.target ~= false then
		params.optional_target_unit = target_unit
	end

	return params
end

local function _spawn_count(spawn, repeat_count)
	return math.floor(_clamp_number(spawn and spawn.count, 1, 1, 24)) * repeat_count
end

local function _spawn_anchor_unit(spawn, player_unit)
	if spawn.target == false then
		return nil
	end
	if spawn.anchor == "bot" then
		return _alive_bot_unit() or player_unit
	end

	return player_unit
end

local function _clear_spawned(reason)
	local minion_spawner = Managers and Managers.state and Managers.state.minion_spawn
	if not (minion_spawner and minion_spawner.despawn_minion) then
		_echo("BetterBots: scenario cleanup unavailable (minion despawn not ready)")
		return false
	end

	local fixed_t = _now()
	local despawned = 0
	for i = #_spawned_units, 1, -1 do
		local unit = _spawned_units[i]
		if not Unit or not Unit.alive or Unit.alive(unit) then
			minion_spawner:despawn_minion(unit)
			despawned = despawned + 1
		end
		_spawned_units[i] = nil
	end

	_emit({
		t = fixed_t,
		event = "scenario_clear",
		reason = reason or "manual",
		despawned = despawned,
	})
	_echo("BetterBots: scenario cleanup despawned " .. tostring(despawned) .. " unit(s)")

	return true
end

local function _alive_bot_of_archetype(archetype)
	local bots = _debug and _debug.collect_alive_bots and _debug.collect_alive_bots() or {}
	for i = 1, #bots do
		if bots[i].player:archetype_name() == archetype then
			return bots[i].unit
		end
	end

	return nil
end

-- The first live bot whose grenade slot holds the named ability
-- (ability_type_by_ability_name, player_unit_ability_extension.lua:391-399).
local function _alive_bot_with_grenade(ability_name)
	local bots = _debug and _debug.collect_alive_bots and _debug.collect_alive_bots() or {}
	for i = 1, #bots do
		local ability_extension = ScriptUnit.has_extension(bots[i].unit, "ability_system")
		if ability_extension and ability_extension:ability_type_by_ability_name(ability_name) == "grenade_ability" then
			return bots[i].unit
		end
	end

	return nil
end

local function _pickup_bot(pickup)
	if pickup.grenade_ability then
		return _alive_bot_with_grenade(pickup.grenade_ability)
	end
	if pickup.archetype then
		return _alive_bot_of_archetype(pickup.archetype)
	end

	return _alive_bot_unit()
end

local function _fail(name, run_id, fixed_t, reason)
	_emit({
		t = fixed_t,
		event = "scenario_result",
		scenario = name,
		run_id = run_id,
		status = "failed",
		spawned = 0,
		reason = reason,
	})
	_echo("BetterBots: scenario " .. name .. " failed (" .. reason .. ")")

	return false
end

local function _ally_unit(ally, player_unit)
	if ally == "player" then
		return player_unit
	end

	return _alive_bot_unit()
end

-- Damage written straight into the health extension (PlayerUnitHealthExtension.add_damage,
-- player_unit_health_extension.lua:289-304): no attack, so toughness, knock-down and
-- invulnerability never apply. wound.health is the remaining fraction of max health,
-- wound.corruption the fraction of max health added as permanent damage.
local function _run_wound(name, wound, player_unit, run_id, fixed_t)
	local unit = _ally_unit(wound.target, player_unit)
	if not unit then
		return _fail(name, run_id, fixed_t, "no " .. wound.target .. " to wound")
	end

	local health_extension = ScriptUnit.extension(unit, "health_system")
	local max_health = health_extension:max_health()
	local damage = math.max(health_extension:current_health() - max_health * wound.health, 0)
	health_extension:add_damage(damage, max_health * (wound.corruption or 0))
	local health_percent = health_extension:current_health_percent()

	_emit({
		t = fixed_t,
		event = "scenario_wound",
		scenario = name,
		run_id = run_id,
		unit = _debug.unit_label(unit),
		health = health_percent,
	})
	_echo(
		"BetterBots: scenario "
			.. name
			.. " wounded "
			.. _debug.unit_label(unit)
			.. " to "
			.. string.format("%d", health_percent * 100)
			.. "% health"
	)

	return true
end

-- knocked_down: as the training grounds down a bot (PlayerDeath.knock_down,
-- player_death.lua:48-58; training_grounds_steps.lua:5194). hogtied: the hogtie input the
-- character state machine polls (health_state_transitions.lua:25-28) and the rescue
-- interaction clears (rescue_interaction.lua:28-30).
local function _run_ally_state(name, ally_state, player_unit, run_id, fixed_t)
	local unit = _ally_unit(ally_state.ally, player_unit)
	if not unit then
		return _fail(name, run_id, fixed_t, "no " .. ally_state.ally .. " ally")
	end

	if ally_state.state == "knocked_down" then
		require("scripts/utilities/player_death").knock_down(unit)
	else
		local unit_data_extension = ScriptUnit.extension(unit, "unit_data_system")
		unit_data_extension:write_component("hogtied_state_input").hogtie = true
	end

	_emit({
		t = fixed_t,
		event = "scenario_ally_state",
		scenario = name,
		run_id = run_id,
		unit = _debug.unit_label(unit),
		state = ally_state.state,
	})
	_echo("BetterBots: scenario " .. name .. " set " .. _debug.unit_label(unit) .. " " .. ally_state.state)

	return true
end

-- Places the deployable as ActionPlaceDeployable._place_unit does
-- (action_place_deployable.lua:11-26), with the local player as the placer. Not tracked
-- for /bb_scenario_clear: the crate empties and the void shell expires (60 s) on their own.
local function _run_deployable(name, deployable, player_unit, run_id, fixed_t)
	local anchor_unit = _ally_unit(deployable.anchor, player_unit)
	if not anchor_unit then
		return _fail(name, run_id, fixed_t, "no " .. deployable.anchor .. " anchor")
	end

	local settings = require("scripts/settings/deployables/deployables")[deployable.name]
	local origin = Unit.local_position(anchor_unit, 1)
	local wanted_position =
		_relative_position(origin, Unit.local_rotation(anchor_unit, 1), deployable.forward, deployable.right)
	local position, placement = _place_on_nav_mesh(origin, wanted_position)
	local rotation = Quaternion.identity()
	local unit_spawner = Managers.state.unit_spawner
	local unit
	if settings.spawn_params then
		unit = unit_spawner:spawn_network_unit(
			settings.unit_name,
			settings.unit_template,
			position,
			rotation,
			nil,
			settings.spawn_params(player_unit, settings)
		)
	else
		local side_id = Managers.state.extension:system("side_system").side_by_unit[player_unit].side_id
		unit = unit_spawner:spawn_network_unit(
			settings.unit_name,
			settings.unit_template,
			position,
			rotation,
			nil,
			side_id,
			settings,
			nil,
			player_unit
		)
	end
	if not unit then
		return _fail(name, run_id, fixed_t, deployable.name .. " spawn returned nil")
	end

	_emit({
		t = fixed_t,
		event = "scenario_deployable",
		scenario = name,
		run_id = run_id,
		deployable = deployable.name,
		anchor = _debug.unit_label(anchor_unit),
		placement = placement,
	})
	_echo(
		"BetterBots: scenario " .. name .. " placed " .. deployable.name .. " near " .. _debug.unit_label(anchor_unit)
	)

	return true
end

-- Spawns the pickup ahead of a bot (ahead of the player with near_player) and, unless
-- pickup.order is false, orders that bot to take it, as a player's smart-tag order does
-- (BotOrder.pickup, bot_order.lua:64-106). empty_grenades spends the bot's grenade
-- charges first (set_ability_charges, player_unit_ability_extension.lua:941-953).
local function _run_pickup_scenario(name, scenario, player_unit, run_id, fixed_t)
	local pickup = scenario.pickup
	local bot_unit = _pickup_bot(pickup)
	if bot_unit then
		if pickup.empty_grenades then
			ScriptUnit.extension(bot_unit, "ability_system"):set_ability_charges("grenade_ability", 0)
		end
		local anchor_unit = pickup.near_player and player_unit or bot_unit
		local origin = Unit.local_position(anchor_unit, 1)
		local wanted_position = _relative_position(origin, Unit.local_rotation(anchor_unit, 1), pickup.forward, 0)
		local position = _place_on_nav_mesh(origin, wanted_position)
		local pickup_system = Managers.state.extension:system("pickup_system")
		local pickup_unit = pickup_system:spawn_pickup(pickup.name, position, Quaternion.identity())
		if pickup.order ~= false then
			require("scripts/utilities/bot_order").pickup(bot_unit, pickup_unit, Managers.player:local_player(1))
		end
	end

	_emit({
		t = fixed_t,
		event = "scenario_result",
		scenario = name,
		run_id = run_id,
		status = bot_unit and "spawned" or "failed",
		spawned = bot_unit and 1 or 0,
		pickup = pickup.name,
		bot = bot_unit and _debug.unit_label(bot_unit) or nil,
	})
	if bot_unit and pickup.order == false then
		_echo("BetterBots: scenario " .. name .. " dropped " .. pickup.name .. " near " .. _debug.unit_label(bot_unit))
	elseif bot_unit then
		_echo(
			"BetterBots: scenario "
				.. name
				.. " ordered "
				.. _debug.unit_label(bot_unit)
				.. " to pick up "
				.. pickup.name
		)
	else
		_echo(
			"BetterBots: scenario "
				.. name
				.. " found no "
				.. (pickup.grenade_ability or pickup.archetype or "live")
				.. " bot"
		)
	end

	return bot_unit ~= nil
end

-- The local player's com-wheel request, sent as hud_element_smart_tagging.lua:368 does.
local function _run_com_wheel_scenario(name, scenario, player_unit, run_id, fixed_t)
	require("scripts/utilities/vo").on_demand_vo_event(player_unit, "on_demand_com_wheel", scenario.com_wheel)
	_emit({
		t = fixed_t,
		event = "scenario_result",
		scenario = name,
		run_id = run_id,
		status = "sent",
		spawned = 0,
	})
	_echo("BetterBots: scenario " .. name .. " sent " .. scenario.com_wheel)

	return true
end

local function _run_scenario(name, options)
	local scenario = _scenarios[name]
	if not scenario then
		_echo("BetterBots: unknown scenario '" .. tostring(name) .. "'")
		return false
	end

	if not _is_server() then
		_echo("BetterBots: /bb_scenario unavailable (not server)")
		return false
	end

	local minion_spawner = Managers and Managers.state and Managers.state.minion_spawn
	if not minion_spawner then
		_echo("BetterBots: /bb_scenario unavailable (minion_spawn not ready)")
		return false
	end

	local player_unit = _local_player_unit()
	if not (player_unit and Unit and Unit.alive and Unit.alive(player_unit)) then
		_echo("BetterBots: /bb_scenario unavailable (local player unit not alive)")
		return false
	end

	local origin = Unit.local_position(player_unit, 1)
	local player_rotation = Unit.local_rotation(player_unit, 1)
	local fixed_t = _now()
	local run_id = name .. ":" .. tostring(math.floor(fixed_t * 1000))
	local spawned_count = 0
	local clamped_count = 0
	local repeat_count = _spawn_repeat_count(options, scenario)

	_emit({
		t = fixed_t,
		event = "scenario_start",
		scenario = name,
		run_id = run_id,
		expect = scenario.expect,
		requested_distance = options and options.distance,
		requested_count = options and options.count,
		repeat_count = repeat_count,
	})

	if scenario.wound and not _run_wound(name, scenario.wound, player_unit, run_id, fixed_t) then
		return false
	end
	if scenario.pickup then
		local picked_up = _run_pickup_scenario(name, scenario, player_unit, run_id, fixed_t)
		if not (picked_up and scenario.com_wheel) then
			return picked_up
		end
	end
	if scenario.com_wheel then
		return _run_com_wheel_scenario(name, scenario, player_unit, run_id, fixed_t)
	end
	if scenario.ally_state and not _run_ally_state(name, scenario.ally_state, player_unit, run_id, fixed_t) then
		return false
	end
	if scenario.deployable and not _run_deployable(name, scenario.deployable, player_unit, run_id, fixed_t) then
		return false
	end
	if not scenario.spawns then
		_emit({
			t = fixed_t,
			event = "scenario_result",
			scenario = name,
			run_id = run_id,
			status = "staged",
			spawned = 0,
		})
		return true
	end

	for i = 1, #scenario.spawns do
		local spawn = scenario.spawns[i]
		local breed_name = spawn.breed
		local anchor_unit = _spawn_anchor_unit(spawn, player_unit)
		local target_unit = anchor_unit
		local placement_unit = anchor_unit or player_unit
		local spawn_origin = placement_unit ~= player_unit and Unit.local_position(placement_unit, 1) or origin
		local spawn_rotation = placement_unit ~= player_unit and Unit.local_rotation(placement_unit, 1)
			or player_rotation
		local forward_distance = _spawn_forward(spawn, options)
		local per_spawn_count = _spawn_count(spawn, repeat_count)
		for repeat_i = 1, per_spawn_count do
			local right_distance = _spawn_right(spawn, repeat_i, per_spawn_count)
			local wanted_position = _relative_position(spawn_origin, spawn_rotation, forward_distance, right_distance)
			local position, placement = _place_on_nav_mesh(spawn_origin, wanted_position)
			local rotation = Quaternion.identity and Quaternion.identity() or spawn_rotation
			local unit = minion_spawner:spawn_minion(
				breed_name,
				position,
				rotation,
				spawn.side_id or ENEMY_SIDE_ID,
				_spawn_params(target_unit, spawn)
			)
			if unit then
				spawned_count = spawned_count + 1
				if placement == "nav_clamped" then
					clamped_count = clamped_count + 1
				end
				_spawned_units[#_spawned_units + 1] = unit
				_emit({
					t = fixed_t,
					event = "scenario_spawn",
					scenario = name,
					run_id = run_id,
					breed = breed_name,
					unit = _debug.unit_label(unit),
					side_id = spawn.side_id or ENEMY_SIDE_ID,
					index = i,
					repeat_index = repeat_i,
					repeat_count = per_spawn_count,
					forward_distance = forward_distance,
					right_distance = right_distance,
					anchor = spawn.anchor,
					target_unit = _debug.unit_label(target_unit),
					placement = placement,
				})
			else
				_emit({
					t = fixed_t,
					event = "scenario_spawn_failed",
					scenario = name,
					run_id = run_id,
					breed = breed_name,
					reason = "spawn_returned_nil",
				})
			end
		end
	end

	_emit({
		t = fixed_t,
		event = "scenario_result",
		scenario = name,
		run_id = run_id,
		status = spawned_count > 0 and "spawned" or "failed",
		spawned = spawned_count,
		repeat_count = repeat_count,
	})
	local clamped_note = clamped_count > 0 and (", " .. tostring(clamped_count) .. " stopped at a wall") or ""
	_echo("BetterBots: scenario " .. name .. " spawned " .. tostring(spawned_count) .. " unit(s)" .. clamped_note)

	return spawned_count > 0
end

local function _list_scenarios()
	local parts = {}
	for i = 1, #_scenario_order do
		local name = _scenario_order[i]
		parts[#parts + 1] = name .. " (" .. _scenarios[name].description .. ")"
	end

	_echo("BetterBots scenarios: " .. table.concat(parts, ", "))
end

function M.init(deps)
	_mod = deps.mod
	_event_log = deps.event_log
	_fixed_time = deps.fixed_time
	_debug = deps.debug
	_scenarios = deps.definitions.SCENARIOS
	_scenario_order = deps.definitions.SCENARIO_ORDER
	_spawned_units = {}
end

function M.register_commands()
	_mod:command("bb_scenarios", "List BetterBots validation scenarios", function()
		_list_scenarios()
	end)
	_mod:command("bb_scenario_clear", "Despawn units spawned by BetterBots validation scenarios", function()
		_clear_spawned("manual")
	end)
	_mod:command(
		"bb_scenario",
		"Run a BetterBots validation scenario: /bb_scenario <name> [distance] [count]",
		function(...)
			local name, options = _parse_command_args(...)
			if not name then
				_echo(
					"BetterBots: usage: /bb_scenario <" .. table.concat(_scenario_order, "|") .. "> [distance] [count]"
				)
				return
			end

			_run_scenario(name, options)
		end
	)
end

function M.run(name, options)
	return _run_scenario(name, options)
end

function M.clear()
	return _clear_spawned("manual")
end

function M.scenarios()
	return _scenarios
end

return M

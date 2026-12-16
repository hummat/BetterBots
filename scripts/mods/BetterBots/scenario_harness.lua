-- scenario_harness.lua -- scripted in-mission validation scenarios (#100)
local M = {}

local _mod
local _event_log
local _fixed_time
local _debug
local _spawned_units = {}

local ENEMY_SIDE_ID = 2
-- Projection window for finding the navmesh under a spawn anchor.
local NAV_ABOVE = 2
local NAV_BELOW = 2

local SCENARIOS = {
	poxburster_push = {
		description = "spawn one aggroed poxburster near a bot",
		spawns = {
			{ breed = "chaos_poxwalker_bomber", forward = 3, anchor = "bot" },
		},
		expect = {
			"pushing poxburster",
			"suppressed poxburster",
		},
	},
	crusher_pack = {
		description = "spawn three crushers 15m ahead",
		spawns = {
			{ breed = "chaos_ogryn_executor", forward = 15, right = -2 },
			{ breed = "chaos_ogryn_executor", forward = 16, right = 0 },
			{ breed = "chaos_ogryn_executor", forward = 15, right = 2 },
		},
		expect = {
			"fallback queued",
			"grenade queued",
			"melee special prelude queued",
		},
	},
	mauler_weakspot = {
		description = "spawn one scab mauler 12m ahead",
		spawns = {
			{ breed = "renegade_executor", forward = 12 },
		},
		expect = {
			"weakspot aim selected",
			"weakspot override applied",
		},
	},
	mixed_horde_pressure = {
		description = "spawn mixed trash, melee, elite, ranged, and special pressure",
		max_repeat = 2,
		spawns = {
			{ breed = "chaos_poxwalker", count = 10, forward = 11, right = -3 },
			{ breed = "renegade_melee", count = 6, forward = 13, right = 3 },
			{ breed = "renegade_executor", count = 2, forward = 16, right = 0 },
			{ breed = "renegade_gunner", forward = 20, right = -4 },
			{ breed = "renegade_grenadier", forward = 22, right = 4 },
		},
		expect = {
			"fallback queued",
			"grenade releasing toward",
			"melee special prelude queued",
			"type hold",
		},
	},
	daemonhost_passive_near = {
		description = "spawn one passive daemonhost without a forced target",
		spawns = {
			{ breed = "chaos_daemonhost", forward = 12, aggro_state = "passive", target = false },
		},
		expect = {
			"skipped ping for chaos_daemonhost (reason: dormant_daemonhost)",
			"melee suppressed (target is dormant daemonhost",
			"ranged suppressed (target is dormant daemonhost",
		},
	},
	daemonhost_aggroed_control = {
		description = "spawn one aggroed daemonhost targeting the player",
		spawns = {
			{ breed = "chaos_daemonhost", forward = 18, aggro_state = "aggroed", target = "player" },
		},
		expect = {
			"ability allowed against daemonhost",
			"target=chaos_daemonhost",
			"dormant=false",
		},
	},
	-- With nobody playing, no bot ever carries a crate: the player's own slot stays
	-- empty, so bots leave crates to them. These two give the Ogryn one and ask for it,
	-- for the crate floor aim (#88); run need_ammo after the pickup.
	ogryn_ammo_crate = {
		description = "drop an ammo crate 2m ahead of the Ogryn bot and order it picked up",
		pickup = { name = "ammo_cache_pocketable", archetype = "ogryn", forward = 2 },
		expect = {
			"queued pocketable wield wield_3 for ammo_cache_pocketable",
		},
	},
	need_ammo = {
		description = "send the local player's Need Ammo com-wheel request",
		com_wheel = "com_need_ammo",
		expect = {
			"need ammo request noted",
			"aiming at the floor before placing ammo_cache_pocketable",
			"pocketable use completed for ammo_cache_pocketable",
		},
	},
	-- For the Emperor: bots play the aggressive preset for 5 s (#56).
	cheer = {
		description = "send the local player's For the Emperor com-wheel cheer",
		com_wheel = "com_cheer",
		expect = {
			"battle cry request noted",
			"battle cry override applied: balanced -> aggressive",
		},
	},
	-- Nothing hogties a living player in the game: a respawn spawns the unit hogtied
	-- (respawn_beacon_extension.lua:120). This sets the hogtie input that state machine polls
	-- instead (health_state_transitions.lua:25-28), the closest faithful state.
	hogtie_ally = {
		description = "hogtie a bot as a respawn does, for a rescue",
		ally_state = { ally = "bot", state = "hogtied" },
		expect = {
			"need_type=hogtied",
			"rescue interaction started",
			"rescue interaction succeeded",
		},
	},
	-- Melee pressure so revive cover and revive abilities have enemies to answer.
	down_ally = {
		description = "knock a bot down with four melee enemies 14m ahead",
		ally_state = { ally = "bot", state = "knocked_down" },
		spawns = {
			{ breed = "renegade_melee", count = 4, forward = 14 },
		},
		expect = {
			"need_type=knocked_down",
			"revive cover:",
			"revive ability queued",
			"rescue interaction succeeded",
		},
	},
	down_player = {
		description = "knock the local player down for the bots to revive",
		ally_state = { ally = "player", state = "knocked_down" },
		expect = {
			"need_type=knocked_down",
			"rescue interaction succeeded",
		},
	},
	-- The trapper nets from up to 14m (max_net_distance, renegade_netgunner_actions.lua:246).
	net_ally = {
		description = "spawn a trapper 9m ahead of a bot, aimed at it",
		spawns = {
			{ breed = "renegade_netgunner", forward = 9, anchor = "bot" },
		},
		expect = {
			"need_type=netted",
			"rescue interaction succeeded",
		},
	},
	bulwark_pack = {
		description = "spawn three bulwarks 12m ahead",
		spawns = {
			{ breed = "chaos_ogryn_bulwark", forward = 12, right = -2 },
			{ breed = "chaos_ogryn_bulwark", forward = 13, right = 0 },
			{ breed = "chaos_ogryn_bulwark", forward = 12, right = 2 },
		},
		expect = {
			"anti-armor ranged",
			"weakspot aim selected",
		},
	},
	-- The holy grenade stall (#123): aim/release sequences at a grenadier 25-29m away.
	distant_grenadier = {
		description = "spawn one grenadier 27m ahead",
		spawns = {
			{ breed = "renegade_grenadier", forward = 27 },
		},
		expect = {
			"grenade queued",
			"grenade releasing toward",
		},
	},
	-- Vanilla bots walk to a crate when hurt (bot_behavior_extension.lua:734-751).
	medcrate_deployed = {
		description = "wound a bot to half health and deploy a medical crate 3m ahead of it",
		wound = { target = "bot", health = 0.5 },
		deployable = { name = "medical_crate", anchor = "bot", forward = 3 },
		expect = {
			"medical crate permitted",
			"medical crate reached",
		},
	},
	-- A corruption stim only restores health locked by permanent damage, so the player gets both.
	wounded_ally_stim = {
		description = "wound the local player and hand a bot a corruption stim",
		wound = { target = "player", health = 0.4, corruption = 0.25 },
		pickup = { name = "syringe_corruption_pocketable", forward = 2 },
		expect = {
			"for syringe_corruption_pocketable",
			"pocketable ally use completed",
		},
	},
	-- No enemies and healthy bots: idle bots should walk into the void shell (60 s, radius 6).
	-- Needs --bb-set enable_zone_seeking=true.
	zone_idle = {
		description = "deploy a void shell 9m right of the local player, no enemies",
		deployable = { name = "deployable_force_field", anchor = "player", right = 9 },
		expect = {
			"friendly zone detected: dome",
			"zone follow entered dome",
			"zone follow released dome (reason=zone_ended)",
		},
	},
	-- Spent knives refill from ammo pickups (ammunition_interaction.lua:74-83,103-121).
	-- The bot gets no order: picking the clip up is its own decision.
	ammo_refill_knives = {
		description = "empty the knives bot's knives and drop a small clip 3m ahead of it",
		pickup = {
			name = "small_clip",
			grenade_ability = "zealot_throwing_knives",
			empty_grenades = true,
			order = false,
			forward = 3,
		},
		expect = {
			"grenade pickup bound into ammo slot",
			"grenade refill from ammo pickup",
			"ammo pickup success: small_clip",
		},
	},
	-- Mixed ranged and armoured targets 20-34m out; with --bb-set ranged_engagement_distance=40
	-- also "combat utility floored for ranged target".
	ranged_mix = {
		description = "spawn crusher, bulwark, rager, reaper, plasma gunner and four shooters 20-34m ahead",
		spawns = {
			{ breed = "chaos_ogryn_executor", forward = 22, right = 0 },
			{ breed = "chaos_ogryn_bulwark", forward = 22, right = 3 },
			{ breed = "renegade_berzerker", forward = 20, right = -3 },
			{ breed = "chaos_ogryn_gunner", forward = 30, right = 0 },
			{ breed = "renegade_plasma_gunner", forward = 28, right = 5 },
			{ breed = "renegade_gunner", count = 2, forward = 32, right = -5 },
			{ breed = "renegade_rifleman", count = 2, forward = 34, right = 5 },
		},
		expect = {
			"weakspot override applied",
			"burst pause started",
			"cryptic_precision_stance",
			"combat utility floored for ranged target",
		},
	},
	-- Three rows of four, so the sideways spread stays within 3m of the centre line.
	close_horde = {
		description = "spawn twelve poxwalkers 3-6m ahead",
		spawns = {
			{ breed = "chaos_poxwalker", count = 4, forward = 3 },
			{ breed = "chaos_poxwalker", count = 4, forward = 4.5 },
			{ breed = "chaos_poxwalker", count = 4, forward = 6 },
		},
		expect = {
			"hipfire instead of ADS",
		},
	},
	-- A lone poxwalker close and a tight pack of six further out, for cluster placement.
	grenade_cluster = {
		description = "spawn one poxwalker 6m ahead and a pack of six 15-16m ahead",
		spawns = {
			{ breed = "chaos_poxwalker", forward = 6 },
			{ breed = "chaos_poxwalker", count = 3, forward = 15 },
			{ breed = "chaos_poxwalker", count = 3, forward = 16 },
		},
		expect = {
			"grenade tactics commit",
			"placement=cluster",
		},
	},
	-- The Plague Ogryn carries the monster tag (chaos_plague_ogryn_breed.lua:67) and only
	-- melees and charges: no disable that could hold the player, unlike the Beast of Nurgle's
	-- consume or the Chaos Spawn's grab.
	monster_alive = {
		description = "spawn one plague ogryn 25m ahead",
		spawns = {
			{ breed = "chaos_plague_ogryn", forward = 25 },
		},
		expect = {
			"grenade_missile_block_reserve_monster",
			"zealot_relic_monster",
		},
	},
	-- crusher_pack at Boom Bringer range; /bb_scenario crusher_pack <distance> does the same
	-- by hand, but the autopilot plan passes names only.
	crusher_close = {
		description = "spawn three crushers 6m ahead",
		spawns = {
			{ breed = "chaos_ogryn_executor", forward = 6, right = -2 },
			{ breed = "chaos_ogryn_executor", forward = 6, right = 0 },
			{ breed = "chaos_ogryn_executor", forward = 6, right = 2 },
		},
		expect = {
			"grenade_missile_armored_pack",
		},
	},
	-- A pack the bots kill in seconds; the calm after it is the scenario interval itself.
	fight_then_calm = {
		description = "spawn four scab melee 10m ahead, then nothing",
		spawns = {
			{ breed = "renegade_melee", count = 4, forward = 10 },
		},
		expect = {
			"precision stance toggled off after",
		},
	},
	-- A carried crate goes down for a hurt team (pocketable_pickup.lua team_health).
	medical_crate_carry = {
		description = "drop a medical crate 2m ahead of a bot and order it picked up",
		pickup = { name = "medical_crate_pocketable", forward = 2 },
		expect = {
			"mule pickup success: medical_crate_pocketable",
		},
	},
	-- The human's Need Health request: com_wheel_response.lua hooks Vo.on_demand_vo_event,
	-- which the HUD calls with "com_need_health" (hud_element_smart_tagging.lua:368).
	-- A bot fetches a crate dropped beside the player, so it carries one inside the
	-- 10 s request window and within the 3 m hand-over reach (pocketable_pickup.lua
	-- _ally_in_range); a crate carried from an earlier scenario is already placed.
	request_health = {
		description = "wound the local player, drop a medical crate beside them for a bot, send Need Health",
		wound = { target = "player", health = 0.4 },
		pickup = { name = "medical_crate_pocketable", forward = 1, near_player = true },
		com_wheel = "com_need_health",
		expect = {
			"need health request noted",
			"pocketable handed over",
		},
	},
}

local SCENARIO_ORDER = {
	"poxburster_push",
	"crusher_pack",
	"mauler_weakspot",
	"mixed_horde_pressure",
	"daemonhost_passive_near",
	"daemonhost_aggroed_control",
	"ogryn_ammo_crate",
	"need_ammo",
	"cheer",
	"hogtie_ally",
	"down_ally",
	"down_player",
	"net_ally",
	"bulwark_pack",
	"distant_grenadier",
	"medcrate_deployed",
	"wounded_ally_stim",
	"zone_idle",
	"ammo_refill_knives",
	"ranged_mix",
	"close_horde",
	"grenade_cluster",
	"monster_alive",
	"crusher_close",
	"fight_then_calm",
	"medical_crate_carry",
	"request_health",
}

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
	local scenario = SCENARIOS[name]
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
	for i = 1, #SCENARIO_ORDER do
		local name = SCENARIO_ORDER[i]
		parts[#parts + 1] = name .. " (" .. SCENARIOS[name].description .. ")"
	end

	_echo("BetterBots scenarios: " .. table.concat(parts, ", "))
end

function M.init(deps)
	_mod = deps.mod
	_event_log = deps.event_log
	_fixed_time = deps.fixed_time
	_debug = deps.debug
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
					"BetterBots: usage: /bb_scenario <" .. table.concat(SCENARIO_ORDER, "|") .. "> [distance] [count]"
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
	return SCENARIOS
end

return M

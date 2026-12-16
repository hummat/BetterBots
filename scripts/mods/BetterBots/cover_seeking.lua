-- Cover seeking from ranged enemies.
--
-- Vanilla: BotBehaviorExtension._update_cover (bot_behavior_extension.lua:502-568)
-- runs every movement update (:429). _in_line_of_fire (:592-620) walks
-- cover_data.threats (attacker -> victim, :27-34) and flags the bot when it is the
-- victim or stands within LINE_OF_FIRE_CHECK_WIDTH 2.5 m (6 m sticky) of an
-- attacker's line to its victim, up to 40 m (:587-590). On a change it calls
-- _find_cover (:624-646), which returns the nav spawn points of the bot's spawn
-- group occluded from the attackers (SpawnPointQueries.occluded_positions_in_group,
-- spawn_point_queries.lua:307-322; groups are 10 m apart, main_path_settings.lua:10).
-- The first point not failed (cb_cover_path_result, :965-973) and not claimed by
-- another bot (BotGroup.in_cover, bot_group.lua:287-301) wins; cover then overrides
-- the follow destination unless a hold order forbids it (:440-456).
--
-- In Darktide 1.14.3 nothing writes cover_data.threats: the only references are
-- the init (:31) and the reads at :506-507, and no other script touches
-- cover_data. Vanilla cover seeking therefore never fires. This module
--   1. fills cover_data.threats with aggroed minions whose running BT action is a
--      shoot action, so vanilla's line-of-fire check and spawn point search run;
--   2. wraps _find_cover: vanilla's pick is kept when it is close to the bot and
--      inside coherency; when vanilla has no pick or a poor one, nav mesh points
--      around the bot and its follow point are scored by how many shooters a
--      static raycast says they hide from, distance from the bot and distance
--      from the followed player. Without such a point a poor vanilla pick is
--      dropped too, and vanilla counts a failed search (:542-545).
-- Threats are withheld while the bot has melee pressure, an ally to aid or a
-- priority (disabler) target, so cover never outranks those (vanilla puts cover
-- ahead of _refresh_destination, :440-475).
-- Filling threats makes vanilla's dead _find_cover live, and it passes
-- SpawnPointQueries.group_from_position's result to occluded_positions_in_group
-- unchecked (:638-639). A bot more than 1.5 m above or below every spawn point
-- group gets a nil group (spawn_point_queries.lua:294-305), and
-- GwNavSpawnPoints.get_occluded_points crashes natively on it, so the wrapper
-- only calls vanilla when the group exists.

local M = {}

local _mod
local _debug_log
local _debug_enabled
local _unit_label
local _fixed_time
local _is_enabled
local _perf
local _NavQueries
local _SpawnPointQueries
local _los_blocked
local _physics_world_for

local BEHAVIOR_EXT_PATCH_SENTINEL = "__bb_cover_seeking_installed"

-- Vanilla line-of-fire length (bot_behavior_extension.lua:587).
local SHOOTER_MAX_DISTANCE = 40
local SHOOTER_MAX_DISTANCE_SQ = SHOOTER_MAX_DISTANCE * SHOOTER_MAX_DISTANCE
-- Minion shoot leaves are named "shoot", "shoot_spray_n_pray", "shoot_net", ...
-- (renegade_rifleman_behavior_tree.lua:50, renegade_gunner_behavior_tree.lua:50,
-- renegade_netgunner_behavior_tree.lua:111); AiBrain.running_action returns the
-- leaf identifier (ai_brain.lua:280-293).
local SHOOT_ACTION_PREFIX = "shoot"
local THREAT_REFRESH_S = 0.3
-- A shooter between bursts or reloading keeps its threat for this long, so the
-- bot does not leave cover the moment a burst ends.
local THREAT_LINGER_S = 3
-- A failed search makes vanilla clear active threats (:543-545), which re-runs
-- the search next frame; withhold threats this long after a failure instead.
local RETRY_COOLDOWN_S = 1
-- Bot perception counts enemies within 5 m (bot_perception_extension.lua:8, 178).
local MELEE_PRESSURE_ENEMIES = 2

-- Coherency radius 8 m (player_character_constants.lua:908-909).
local COHERENCY_RADIUS = 8
local VANILLA_MAX_BOT_DISTANCE = 15
local FALLBACK_MAX_BOT_DISTANCE = 10
local MIN_SHOOTER_DISTANCE = 4
local MAX_LOS_SHOOTERS = 4
local BOT_RING_RADII = { 2.5, 5, 7.5 }
local FOLLOW_RING_RADIUS = 3
local NUM_DIRECTIONS = 8
local NAV_ABOVE, NAV_BELOW = 1.5, 1.5
-- Ray from a minion's head height to a player's chest height.
local SHOOTER_EYE_HEIGHT = 1.6
local COVER_CHEST_HEIGHT = 1.2
-- Minion line-of-sight filter (renegade_rifleman_breed.lua:44).
local LOS_COLLISION_FILTER = "filter_minion_line_of_sight_check"

local SCORE_LOS_WEIGHT = 10
local SCORE_BOT_DISTANCE_WEIGHT = 0.4
local SCORE_LEADER_DISTANCE_WEIGHT = 0.3

local DIRECTIONS = {}
for i = 1, NUM_DIRECTIONS do
	local angle = (i - 1) * 2 * math.pi / NUM_DIRECTIONS
	DIRECTIONS[i] = { math.cos(angle), math.sin(angle) }
end

local _state_by_unit = setmetatable({}, { __mode = "k" })
local SHOOTERS = {}
local SHOOTER_DISTANCES = {}
local FALLBACK_RESULT = {}

local function _distance(a, b)
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z

	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function _flat_distance_sq(a, b)
	local dx, dy = a.x - b.x, a.y - b.y

	return dx * dx + dy * dy
end

-- Same hash vanilla keys failed and claimed covers by (bot_behavior_extension.lua:498-500).
local function _to_hash(position)
	return position.x + position.y * 10000 + position.z * 0.0001
end

local function _clear(t)
	for key in pairs(t) do
		t[key] = nil
	end
end

local function _state_for(unit)
	local state = _state_by_unit[unit]
	if not state then
		state = { last_seen = {}, next_refresh_t = -math.huge, retry_t = -math.huge }
		_state_by_unit[unit] = state
	end

	return state
end

-- Why threats are withheld this frame, or nil.
local function _hold_reason(self, unit, t, state)
	if t < state.retry_t then
		return "retry_cooldown"
	end

	local perception_component = self._perception_component
	if perception_component then
		-- Ally aid and priority targets route through _refresh_destination
		-- (bot_behavior_extension.lua:684-707), which cover would starve.
		if
			perception_component.target_ally_needs_aid
			and perception_component.target_ally_need_type ~= "in_need_of_attention_look"
		then
			return "ally_aid"
		end
		if perception_component.priority_target_enemy then
			return "priority_target"
		end
	end

	local interaction_component = self._interaction_component
	-- interaction_settings.lua:15.
	if interaction_component and interaction_component.state == "is_interacting" then
		return "interacting"
	end

	local perception_extension = ScriptUnit.has_extension(unit, "perception_system")
	if perception_extension then
		local _, num_close = perception_extension:enemies_in_proximity()
		if num_close and num_close >= MELEE_PRESSURE_ENEMIES then
			return "melee_pressure"
		end
	end

	return nil
end

-- Aggroed minions against the bot's side (side_system.lua:287-298, side.lua:48-49)
-- whose running leaf is a shoot action, keyed to their perception target
-- (bt_shoot_action.lua:57 reads perception.target_unit).
local function _refresh_shooters(self, self_position, threats, state, t)
	local side = self._side
	local aggroed_units = side and side.aggroed_minion_target_units
	if not aggroed_units then
		return
	end

	local last_seen = state.last_seen
	for i = 1, side.num_aggroed_minion_target_units or 0 do
		local enemy_unit = aggroed_units[i]
		local enemy_position = enemy_unit and ALIVE[enemy_unit] and POSITION_LOOKUP[enemy_unit]
		if enemy_position and _flat_distance_sq(enemy_position, self_position) <= SHOOTER_MAX_DISTANCE_SQ then
			local behavior_extension = ScriptUnit.has_extension(enemy_unit, "behavior_system")
			local action_name = behavior_extension and behavior_extension:running_action()
			if action_name and string.sub(action_name, 1, #SHOOT_ACTION_PREFIX) == SHOOT_ACTION_PREFIX then
				local blackboard = BLACKBOARDS[enemy_unit]
				local perception = blackboard and blackboard.perception
				local victim = perception and perception.target_unit
				if victim and ALIVE[victim] then
					threats[enemy_unit] = victim
					last_seen[enemy_unit] = t
				end
			end
		end
	end
end

local function _prune_threats(threats, last_seen, t)
	for attacker in pairs(threats) do
		local seen_t = last_seen[attacker]
		if not (ALIVE[attacker] and POSITION_LOOKUP[attacker]) or not seen_t or t - seen_t > THREAT_LINGER_S then
			threats[attacker] = nil
			last_seen[attacker] = nil
		end
	end
end

function M.on_update_cover(func, self, unit, self_position, follow_component)
	local cover_data = self._cover_data
	local threats = cover_data and cover_data.threats
	if not threats then
		return func(self, unit, self_position, follow_component)
	end

	local state = _state_for(unit)
	if not _is_enabled() then
		-- Empty threats let vanilla release any cover this module started.
		if next(threats) then
			_clear(threats)
			_clear(state.last_seen)
		end

		return func(self, unit, self_position, follow_component)
	end

	local t = _fixed_time()
	local hold_reason = _hold_reason(self, unit, t, state)
	if hold_reason then
		if next(threats) then
			_clear(threats)
			_clear(state.last_seen)
			if _debug_enabled() then
				_debug_log(
					"cover_seeking:hold:" .. hold_reason .. ":" .. _unit_label(unit),
					t,
					"cover threats withheld (reason=" .. hold_reason .. ")"
				)
			end
		end
	else
		if t >= state.next_refresh_t then
			state.next_refresh_t = t + THREAT_REFRESH_S
			local perf_t0 = _perf and _perf.begin()
			_refresh_shooters(self, self_position, threats, state, t)
			if perf_t0 then
				_perf.finish("cover_seeking.refresh_shooters", perf_t0)
			end
		end
		_prune_threats(threats, state.last_seen, t)
	end

	local fails_before = cover_data.fails
	local cover_position, cover_hash = func(self, unit, self_position, follow_component)
	if cover_data.fails > fails_before then
		state.retry_t = t + RETRY_COOLDOWN_S
	end

	return cover_position, cover_hash
end

-- Mirrors vanilla's selection loop (bot_behavior_extension.lua:513-531).
local function _vanilla_pick(cover_data, bot_group, num_positions, positions)
	local failed = cover_data.failed_cover_positions
	local occupied
	for i = 1, num_positions do
		local position = positions[i]
		local hash = _to_hash(position)
		if not failed[hash] then
			if bot_group:in_cover(hash) then
				occupied = occupied or position
			else
				return position
			end
		end
	end

	return occupied
end

-- The followed player's position, else the bot's follow point
-- (PlayerGroupExtension.bot_group_data, player_group_extension.lua:43;
-- follow_position/follow_unit written at bot_group.lua:984-996).
local function _coherency_anchor(self)
	local group_extension = self._group_extension
	local data = group_extension and group_extension:bot_group_data()
	if not data then
		return nil, nil
	end

	local follow_unit = data.follow_unit
	local leader_position = follow_unit and POSITION_LOOKUP[follow_unit]

	return leader_position or data.follow_position, data.follow_position
end

local function _collect_shooters(taking_cover_from, self_position)
	local num = 0
	for attacker in pairs(taking_cover_from) do
		local position = POSITION_LOOKUP[attacker]
		if position then
			num = num + 1
			SHOOTERS[num] = position
			SHOOTER_DISTANCES[num] = _flat_distance_sq(position, self_position)
		end
	end

	-- Keep the nearest MAX_LOS_SHOOTERS (selection sort over a handful).
	local keep = math.min(num, MAX_LOS_SHOOTERS)
	for i = 1, keep do
		local best = i
		for j = i + 1, num do
			if SHOOTER_DISTANCES[j] < SHOOTER_DISTANCES[best] then
				best = j
			end
		end
		SHOOTERS[i], SHOOTERS[best] = SHOOTERS[best], SHOOTERS[i]
		SHOOTER_DISTANCES[i], SHOOTER_DISTANCES[best] = SHOOTER_DISTANCES[best], SHOOTER_DISTANCES[i]
	end
	for i = keep + 1, num do
		SHOOTERS[i] = nil
		SHOOTER_DISTANCES[i] = nil
	end

	return keep
end

local function _blocked_count(physics_world, position, num_shooters)
	local to = Vector3(position.x, position.y, position.z + COVER_CHEST_HEIGHT)
	local blocked = 0
	for i = 1, num_shooters do
		local shooter = SHOOTERS[i]
		local from = Vector3(shooter.x, shooter.y, shooter.z + SHOOTER_EYE_HEIGHT)
		if _los_blocked(physics_world, from, to) then
			blocked = blocked + 1
		end
	end

	return blocked
end

local function _too_close_to_shooter(position, num_shooters)
	local min_sq = MIN_SHOOTER_DISTANCE * MIN_SHOOTER_DISTANCE
	for i = 1, num_shooters do
		if _flat_distance_sq(position, SHOOTERS[i]) < min_sq then
			return true
		end
	end

	return false
end

local function _evaluate_center(ctx, center, radius)
	for d = 1, NUM_DIRECTIONS do
		local dir = DIRECTIONS[d]
		local wanted = Vector3(center.x + dir[1] * radius, center.y + dir[2] * radius, center.z)
		local position = _NavQueries.position_on_mesh(ctx.nav_world, wanted, NAV_ABOVE, NAV_BELOW, ctx.traverse_logic)
		if position then
			ctx.num_candidates = ctx.num_candidates + 1
			local bot_distance = _distance(position, ctx.self_position)
			local leader_distance = ctx.anchor and _distance(position, ctx.anchor) or nil
			local hash = _to_hash(position)
			if
				bot_distance <= FALLBACK_MAX_BOT_DISTANCE
				and (not leader_distance or leader_distance <= COHERENCY_RADIUS)
				and not ctx.failed[hash]
				and not ctx.bot_group:in_cover(hash)
				and not _too_close_to_shooter(position, ctx.num_shooters)
			then
				local blocked = _blocked_count(ctx.physics_world, position, ctx.num_shooters)
				if blocked > 0 then
					local score = SCORE_LOS_WEIGHT * blocked / ctx.num_shooters
						- SCORE_BOT_DISTANCE_WEIGHT * bot_distance
						- SCORE_LEADER_DISTANCE_WEIGHT * (leader_distance or 0)
					if not ctx.best_score or score > ctx.best_score then
						ctx.best_score = score
						ctx.best_position = position
						ctx.best_blocked = blocked
						ctx.best_bot_distance = bot_distance
						ctx.best_leader_distance = leader_distance
					end
				end
			end
		end
	end
end

local function _search_fallback(self, unit, self_position, anchor, follow_position, num_shooters)
	local physics_world = _physics_world_for(unit)
	if not (physics_world and self._nav_world) then
		return nil
	end

	_NavQueries = _NavQueries or require("scripts/utilities/nav_queries")

	local ctx = {
		nav_world = self._nav_world,
		traverse_logic = self._traverse_logic,
		physics_world = physics_world,
		bot_group = self._bot_group,
		failed = self._cover_data.failed_cover_positions,
		self_position = self_position,
		anchor = anchor,
		num_shooters = num_shooters,
		num_candidates = 0,
	}

	for i = 1, #BOT_RING_RADII do
		_evaluate_center(ctx, self_position, BOT_RING_RADII[i])
	end
	if follow_position and _flat_distance_sq(follow_position, self_position) > 1 then
		_evaluate_center(ctx, follow_position, FOLLOW_RING_RADIUS)
	end

	return ctx
end

local function _fmt_distance(value)
	return value and string.format("%.1f", value) or "none"
end

local function _has_spawn_group(self, self_position)
	local nav_spawn_points = self._nav_spawn_points
	if nav_spawn_points == nil then
		return false
	end

	_SpawnPointQueries = _SpawnPointQueries or require("scripts/managers/main_path/utilities/spawn_point_queries")

	return _SpawnPointQueries.group_from_position(self._nav_world, nav_spawn_points, self_position) ~= nil
end

function M.on_find_cover(func, self, taking_cover_from, self_position)
	local num_positions, positions = 0, nil
	local has_spawn_group = _has_spawn_group(self, self_position)
	if has_spawn_group then
		num_positions, positions = func(self, taking_cover_from, self_position)
	end
	if not _is_enabled() then
		return num_positions, positions
	end

	local unit = self._unit
	local t = _fixed_time()
	local anchor, follow_position = _coherency_anchor(self)
	local reason
	local vanilla_position = num_positions > 0
		and _vanilla_pick(self._cover_data, self._bot_group, num_positions, positions)
	if vanilla_position then
		local bot_distance = _distance(vanilla_position, self_position)
		local leader_distance = anchor and _distance(vanilla_position, anchor) or nil
		if bot_distance > VANILLA_MAX_BOT_DISTANCE then
			reason = "vanilla_too_far"
		elseif leader_distance and leader_distance > COHERENCY_RADIUS then
			reason = "vanilla_out_of_coherency"
		else
			if _debug_enabled() then
				_debug_log(
					"cover_seeking:vanilla:" .. _unit_label(unit),
					t,
					"cover kept vanilla spawn point (bot_dist="
						.. _fmt_distance(bot_distance)
						.. ", leader_dist="
						.. _fmt_distance(leader_distance)
						.. ", candidates="
						.. num_positions
						.. ")"
				)
			end

			return num_positions, positions
		end
	else
		if num_positions > 0 then
			reason = "vanilla_all_failed"
		else
			reason = has_spawn_group and "no_vanilla_candidate" or "no_spawn_group"
		end
	end

	local num_shooters = _collect_shooters(taking_cover_from, self_position)
	if num_shooters == 0 then
		return 0, positions
	end

	local perf_t0 = _perf and _perf.begin()
	local ctx = _search_fallback(self, unit, self_position, anchor, follow_position, num_shooters)
	if perf_t0 then
		_perf.finish("cover_seeking.fallback_search", perf_t0)
	end

	if ctx and ctx.best_position then
		if _debug_enabled() then
			_debug_log(
				"cover_seeking:fallback:" .. _unit_label(unit),
				t,
				"cover fallback chosen (reason="
					.. reason
					.. ", blocked="
					.. ctx.best_blocked
					.. "/"
					.. num_shooters
					.. ", bot_dist="
					.. _fmt_distance(ctx.best_bot_distance)
					.. ", leader_dist="
					.. _fmt_distance(ctx.best_leader_distance)
					.. ", candidates="
					.. ctx.num_candidates
					.. ")",
				nil,
				"info"
			)
		end
		FALLBACK_RESULT[1] = ctx.best_position

		return 1, FALLBACK_RESULT
	end

	if _debug_enabled() then
		_debug_log(
			"cover_seeking:no_spot:" .. _unit_label(unit),
			t,
			"cover found no line-of-sight-breaking spot (reason="
				.. reason
				.. ", shooters="
				.. num_shooters
				.. ", candidates="
				.. (ctx and ctx.num_candidates or 0)
				.. ")"
		)
	end

	return 0, positions
end

-- Raycast against static geometry with the minion line-of-sight filter, the
-- same call shape as MinionPerceptionExtension (minion_perception_extension.lua:206).
local function _default_los_blocked(physics_world, from, to)
	local physics_world_api = rawget(_G, "PhysicsWorld")
	local dx, dy, dz = to.x - from.x, to.y - from.y, to.z - from.z
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	if length < 0.01 then
		return false
	end

	local hit = physics_world_api.raycast(
		physics_world,
		from,
		Vector3(dx / length, dy / length, dz / length),
		length,
		"any",
		"types",
		"statics",
		"collision_filter",
		LOS_COLLISION_FILTER
	)

	return hit and true or false
end

-- Same physics-world lookup as charge_nav_validation.lua (hang_ledge.lua:126-127).
local function _default_physics_world_for(unit)
	local world_api = rawget(_G, "World")

	return world_api and world_api.physics_world(Unit.world(unit)) or nil
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_unit_label = deps.unit_label
	_fixed_time = deps.fixed_time
	_is_enabled = deps.is_enabled
	_perf = deps.perf
	_NavQueries = deps.nav_queries
	_SpawnPointQueries = deps.spawn_point_queries
	_los_blocked = deps.los_blocked or _default_los_blocked
	_physics_world_for = deps.physics_world_for or _default_physics_world_for
	_state_by_unit = setmetatable({}, { __mode = "k" })
end

-- Called from the consolidated bot_behavior_extension hook_require in BetterBots.lua.
function M.install_behavior_ext_hooks(BotBehaviorExtension)
	if not BotBehaviorExtension or rawget(BotBehaviorExtension, BEHAVIOR_EXT_PATCH_SENTINEL) == M then
		return
	end

	BotBehaviorExtension[BEHAVIOR_EXT_PATCH_SENTINEL] = M

	_mod:hook(BotBehaviorExtension, "_update_cover", function(func, self, unit, self_position, follow_component)
		return M.on_update_cover(func, self, unit, self_position, follow_component)
	end)
	_mod:hook(BotBehaviorExtension, "_find_cover", function(func, self, taking_cover_from, self_position)
		return M.on_find_cover(func, self, taking_cover_from, self_position)
	end)
end

M._CONSTANTS = {
	COHERENCY_RADIUS = COHERENCY_RADIUS,
	VANILLA_MAX_BOT_DISTANCE = VANILLA_MAX_BOT_DISTANCE,
	THREAT_LINGER_S = THREAT_LINGER_S,
	RETRY_COOLDOWN_S = RETRY_COOLDOWN_S,
}

return M

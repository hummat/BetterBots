-- grenade_tactics.lua — grenade/blitz tactical evaluator (#80).
-- Turns the per-template yes/no heuristic into a decision object that carries the
-- tactical intent from evaluation through wield, aim and release:
--   plan()       family-specific candidate resolution (direct target, cluster anchor,
--                defensive zone, mine placement) before the heuristic gate runs
--   decide()     opportunity type, reserve policy, cross-bot AoE stagger, mine memory
--   commit()     claims the placement so other bots skip a cluster already being hit
--   revalidate() re-checks a committed attempt against its original intent
-- Companion-command smart tags stay in companion_tag.lua (#49); this module only
-- decides whether the whistle detonates, yields to that retask, or holds. #22 is the
-- repo-wide utility-scoring direction; this stays grenade/blitz-scoped.
local M = {}

local _debug_log
local _unit_label
local _debug_enabled
local _has_line_of_sight
local _is_enabled
local _is_team_stagger_enabled

local FAMILY_BY_TEMPLATE = {
	-- Single-target throws and casts. The Big Box has no explosion, only an impact
	-- damage profile (player_projectile_templates.lua:472-487).
	veteran_krak_grenade = "direct_impact",
	ogryn_grenade_friend_rock = "direct_impact",
	ogryn_grenade_box = "direct_impact",
	zealot_throwing_knives = "direct_impact",
	psyker_throwing_knives = "direct_impact",
	psyker_smite = "direct_impact",
	broker_missile_launcher = "direct_impact",
	-- Explosions and damage clouds.
	veteran_frag_grenade = "aoe_lethal",
	zealot_fire_grenade = "aoe_lethal",
	broker_tox_grenade = "aoe_lethal",
	ogryn_grenade_box_cluster = "aoe_lethal",
	ogryn_grenade_frag = "aoe_lethal",
	adamant_grenade = "aoe_lethal",
	adamant_grenade_improved = "aoe_lethal",
	arc_grenade = "aoe_lethal",
	dauntless_holy_grenade = "aoe_lethal",
	-- Disruption and breathing room.
	veteran_smoke_grenade = "aoe_control",
	zealot_shock_grenade = "aoe_control",
	broker_flash_grenade = "aoe_control",
	broker_flash_grenade_improved = "aoe_control",
	psyker_chain_lightning = "aoe_control",
	adamant_shock_mine = "placeable",
	adamant_whistle = "companion",
	cryptic_servo_skull_order_base = "companion",
	cryptic_force_field = "self_cast",
}

local COMMIT_POLICY_BY_FAMILY = {
	direct_impact = "track_target",
	aoe_lethal = "cluster",
	aoe_control = "pressure",
	placeable = "zone",
	companion = "companion",
	self_cast = "pressure",
}

-- Families whose placement other bots should not stack on, and that hold a reserve.
local SPATIAL_FAMILIES = {
	aoe_lethal = true,
	aoe_control = true,
	placeable = true,
}

-- Scoring radius around a cluster anchor. Explosion radii are the outer falloff
-- (player_grenade_explosion_templates.lua: frag 10 :27-33, shock 8 :68-75, flash 3.5
-- :131-137, tox 4 :162-166, box cluster 8 :338-344, ogryn frag 16 :293-299, adamant 10
-- :379-385); damage drops off past close_radius (2-2.5 m), so the bot scores the dense
-- core, not the full falloff. Bot policy.
local CLUSTER_RADIUS = {
	veteran_frag_grenade = 5,
	zealot_fire_grenade = 3,
	broker_tox_grenade = 4,
	ogryn_grenade_box_cluster = 5,
	ogryn_grenade_frag = 6,
	adamant_grenade = 5,
	adamant_grenade_improved = 5,
	arc_grenade = 5,
	dauntless_holy_grenade = 3,
	veteran_smoke_grenade = 5,
	zealot_shock_grenade = 4,
	broker_flash_grenade = 3.5,
	broker_flash_grenade_improved = 3.5,
	psyker_chain_lightning = 4,
}
local DEFAULT_CLUSTER_RADIUS = 4

-- How long a committed AoE placement stays claimed against other bots: flight plus
-- detonation for explosives, the cloud for fire/tox/holy/smoke. Bot policy.
local CLAIM_S = {
	veteran_frag_grenade = 4,
	zealot_fire_grenade = 10,
	broker_tox_grenade = 10,
	dauntless_holy_grenade = 15,
	veteran_smoke_grenade = 15,
}
local DEFAULT_CLAIM_S = 5

-- Shock mine: 3 m proximity trigger, 1 s arming, 15 s fuse
-- (player_projectile_templates.lua:1091-1100,1121-1138; talent_settings_adamant.lua:85-88).
local MINE_RADIUS = 3
local MINE_LIFETIME_S = 15
local MINE_OVERLAP_RADIUS = 2 * MINE_RADIUS
local MINE_SELF_FEET_RANGE = 6
local MINE_SELF_FEET_MIN_ENEMIES = 3
local MINE_SELF_FEET_OFFSET = 1.5
local MINE_ALLY_RANGE = 12
local MINE_ALLY_THREAT_RANGE = 10
local MINE_ALLY_OFFSET = MINE_RADIUS - 1
local MINE_CHOKE_MIN = 3
local MINE_CHOKE_MAX = 8
local MINE_CHOKE_SCAN = 15

local MAX_THROW_RANGE = 25
-- Matches the committed-throw melee block in heuristics_grenade.lua (#71).
local MIN_ANCHOR_DISTANCE = 4
local ALLY_ZONE_RANGE = 8
local MAX_CANDIDATES = 40
local MAX_LOS_TRIES = 3

-- Reserve policy through the behavior preset: charges a reserve family keeps back for
-- emergencies. Bot policy; only Conservative holds one by default.
local RESERVE_CHARGES = {
	aggressive = 0,
	balanced = 0,
	conservative = 1,
	testing = 0,
}
-- Opportunities allowed to spend the reserved charge.
local RESERVE_EXEMPT_OPPORTUNITIES = {
	defensive_breathing_room = true,
	boss_or_elite_punish = true,
	interrupt_special = true,
}

-- Rules that make a committed attempt unsafe or impossible. Every other block is a
-- preference the attempt was already committed past (e.g. Brain Burst's proc cover).
local SAFETY_RULE_PATTERNS = {
	"_block_peril",
	-- The grenade rules' _block_dormant_daemonhost and the dispatcher's
	-- daemonhost_dormant_target / daemonhost_nearby_target (heuristics.lua:107, 116).
	"daemonhost",
	"_block_out_of_range",
	"_block_melee_range",
	"_melee_pressure",
	"_block_no_companion",
	"_block_companion",
	"_block_no_target",
	"_block_super_armor",
	"_block_monster",
	"_block_hard_armor",
	"_block_unknown_charges",
	"_block_no_enemies",
	"_block_no_skull",
	"_block_active",
	"_block_cloud_active",
}

local DIRECT_SLOTS = {
	"priority_target_enemy",
	"opportunity_target_enemy",
	"urgent_target_enemy",
	"target_enemy",
}

-- Live claims: { unit, template, family, x, y, z, radius, until_t, confirmed }.
local _claims = {}
local _logged_retask_target_by_unit = setmetatable({}, { __mode = "k" })

-- Per-scan scratch, reused across calls.
local _cand_units = {}
local _cand_pos = {}
local _cand_weight = {}
local _cand_count = 0
local _los_rejected = {}

local function _contains(rule, pattern)
	return string.find(rule, pattern, 1, true) ~= nil
end

local function _is_alive(unit)
	if HEALTH_ALIVE ~= nil then
		return HEALTH_ALIVE[unit] == true
	end
	return unit ~= nil
end

local function _breed(unit)
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	return unit_data_extension and unit_data_extension:breed() or nil
end

local function _position(unit)
	return unit and POSITION_LOOKUP and POSITION_LOOKUP[unit] or nil
end

local function _dist_sq(a, b)
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
	return dx * dx + dy * dy + dz * dz
end

local function _copy_position(pos)
	return { x = pos.x, y = pos.y, z = pos.z }
end

local function _format_position(pos)
	if not pos then
		return "none"
	end
	return string.format("%.1f,%.1f,%.1f", pos.x, pos.y, pos.z)
end

local function _enemy_units(unit)
	local extension_manager = Managers and Managers.state and Managers.state.extension
	local side_system = extension_manager and extension_manager:system("side_system")
	local side = side_system and side_system.side_by_unit and side_system.side_by_unit[unit]
	return side and side:relation_units("enemy") or nil
end

local function _tags(breed)
	return breed and breed.tags or nil
end

local function _lethal_weight(breed)
	local tags = _tags(breed)
	if not tags then
		return 1
	end
	return 1 + (tags.elite and 1 or 0) + (tags.special and 0.5 or 0) + (tags.monster and 2 or 0)
end

-- Smoke blinds enemies inside it (smoke_fog_system.lua:230), so it scores shooters.
local function _ranged_weight(breed)
	if breed and (breed.ranged or breed.game_object_type == "minion_ranged") then
		return 1
	end
	return 0.25
end

local function _purge_claims(fixed_t)
	for i = #_claims, 1, -1 do
		if _claims[i].until_t <= fixed_t then
			table.remove(_claims, i)
		end
	end
end

-- The live claim of another bot that covers pos, if any.
local function _claim_covering(unit, pos, family_filter)
	for i = 1, #_claims do
		local claim = _claims[i]
		if claim.unit ~= unit and (not family_filter or claim.family == family_filter) then
			if _dist_sq(claim, pos) <= claim.radius * claim.radius then
				return claim
			end
		end
	end
	return nil
end

local function _mine_claim_near(pos)
	for i = 1, #_claims do
		local claim = _claims[i]
		if claim.family == "placeable" and _dist_sq(claim, pos) <= MINE_OVERLAP_RADIUS * MINE_OVERLAP_RADIUS then
			return claim
		end
	end
	return nil
end

local function _collect_candidates(unit, center, max_range, weight_fn, exclude_unit_claims)
	_cand_count = 0
	local excluded = 0
	local enemies = _enemy_units(unit)
	if not (enemies and center) then
		return 0, 0
	end

	local max_sq = max_range * max_range
	for i = 1, #enemies do
		if _cand_count >= MAX_CANDIDATES then
			break
		end
		local enemy = enemies[i]
		local pos = _position(enemy)
		if pos and _is_alive(enemy) and _dist_sq(center, pos) <= max_sq then
			if exclude_unit_claims and _claim_covering(exclude_unit_claims, pos) then
				excluded = excluded + 1
			else
				local weight = weight_fn(_breed(enemy))
				if weight > 0 then
					_cand_count = _cand_count + 1
					_cand_units[_cand_count] = enemy
					_cand_pos[_cand_count] = pos
					_cand_weight[_cand_count] = weight
				end
			end
		end
	end

	return _cand_count, excluded
end

-- Densest weighted cluster among the collected candidates, anchored on a unit at least
-- min_distance from bot_pos. Returns anchor index, weighted score, member count.
local function _best_cluster(bot_pos, radius, min_distance, preferred_unit)
	local radius_sq = radius * radius
	local min_sq = min_distance * min_distance
	local best_i, best_score, best_count = nil, 0, 0
	for i = 1, _cand_count do
		if not _los_rejected[_cand_units[i]] and _dist_sq(bot_pos, _cand_pos[i]) >= min_sq then
			local score, count = 0, 0
			local pos_i = _cand_pos[i]
			for j = 1, _cand_count do
				if _dist_sq(pos_i, _cand_pos[j]) <= radius_sq then
					score = score + _cand_weight[j]
					count = count + 1
				end
			end
			if score > best_score or (score == best_score and best_i and _cand_units[i] == preferred_unit) then
				best_i, best_score, best_count = i, score, count
			end
		end
	end
	return best_i, best_score, best_count
end

local function _resolve_cluster(unit, plan, context, bot_pos, weight_fn)
	local exclude = _is_team_stagger_enabled() and unit or nil
	local count, excluded = _collect_candidates(unit, bot_pos, MAX_THROW_RANGE, weight_fn, exclude)
	plan.claimed_enemies = excluded
	if count == 0 then
		return false
	end

	for k in pairs(_los_rejected) do
		_los_rejected[k] = nil
	end
	for _ = 1, MAX_LOS_TRIES do
		local i, score, members = _best_cluster(bot_pos, plan.radius, MIN_ANCHOR_DISTANCE, context.target_enemy)
		if not i then
			return false
		end
		local anchor = _cand_units[i]
		if not _has_line_of_sight or _has_line_of_sight(unit, anchor) then
			plan.target_unit = anchor
			plan.placement_position = _copy_position(_cand_pos[i])
			plan.cluster_score = score
			plan.cluster_count = members
			return true
		end
		_los_rejected[anchor] = true
	end

	return false
end

local function _direct_score(target_unit, context)
	local tags = _tags(_breed(target_unit))
	local score = 1
	if tags then
		if tags.monster then
			score = 4
		elseif tags.special then
			score = 3
		elseif tags.elite then
			score = 2
		end
	end
	-- Persistence: the unit the bot is already fighting keeps its lead on ties.
	if target_unit == context.target_enemy then
		score = score + 0.5
	end
	return score
end

local function _resolve_direct(plan, context)
	local best_unit, best_score = nil, 0
	for i = 1, #DIRECT_SLOTS do
		local target_unit = context[DIRECT_SLOTS[i]]
		if target_unit and _is_alive(target_unit) then
			local score = _direct_score(target_unit, context)
			if score > best_score then
				best_unit, best_score = target_unit, score
			end
		end
	end
	if not best_unit then
		return false
	end
	plan.target_unit = best_unit
	plan.intent_score = best_score
	local pos = _position(best_unit)
	plan.placement_position = pos and _copy_position(pos) or nil
	return true
end

local function _defended_ally(context)
	if context.revive_cover_target then
		return context.revive_cover_target
	end
	if context.target_ally_needs_aid and context.target_ally_unit then
		return context.target_ally_unit
	end
	if context.ally_interacting and context.ally_interacting_unit then
		return context.ally_interacting_unit
	end
	return nil
end

-- Anchor on the enemy closest to the ally that needs help.
local function _resolve_ally_zone(unit, plan, context, bot_pos)
	local ally = _defended_ally(context)
	local ally_pos = _position(ally)
	if not ally_pos then
		return false
	end
	local count = _collect_candidates(unit, ally_pos, ALLY_ZONE_RANGE, _lethal_weight, nil)
	local best_i, best_sq = nil, math.huge
	for i = 1, count do
		local d_sq = _dist_sq(ally_pos, _cand_pos[i])
		if d_sq < best_sq and _dist_sq(bot_pos, _cand_pos[i]) >= MIN_ANCHOR_DISTANCE * MIN_ANCHOR_DISTANCE then
			best_i, best_sq = i, d_sq
		end
	end
	if not best_i then
		return false
	end
	local anchor = _cand_units[best_i]
	if _has_line_of_sight and not _has_line_of_sight(unit, anchor) then
		return false
	end
	plan.target_unit = anchor
	plan.placement_position = _copy_position(_cand_pos[best_i])
	plan.defended_ally = ally
	plan.cluster_count = count
	return true
end

-- Weighted centroid of the collected candidates.
local function _centroid()
	local sx, sy, sz, sw = 0, 0, 0, 0
	for i = 1, _cand_count do
		local w = _cand_weight[i]
		local pos = _cand_pos[i]
		sx, sy, sz, sw = sx + pos.x * w, sy + pos.y * w, sz + pos.z * w, sw + w
	end
	if sw <= 0 then
		return nil
	end
	return { x = sx / sw, y = sy / sw, z = sz / sw }
end

-- Point `distance` from `from` toward `to` in the horizontal plane, at from's height.
local function _flat_step(from, to, distance)
	local dx, dy = to.x - from.x, to.y - from.y
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.01 then
		return nil
	end
	return { x = from.x + dx / len * distance, y = from.y + dy / len * distance, z = from.z }
end

-- Mine doctrine: guard a downed or interacting ally, drop at the bot's feet when a
-- crowd collapses on it, else seed the approach path between the bot and the pack.
local function _resolve_mine(unit, plan, context, bot_pos)
	local ally = _defended_ally(context)
	local ally_pos = _position(ally)
	if ally_pos and _dist_sq(bot_pos, ally_pos) <= MINE_ALLY_RANGE * MINE_ALLY_RANGE then
		local count = _collect_candidates(unit, ally_pos, MINE_ALLY_THREAT_RANGE, _lethal_weight, nil)
		local threat = count > 0 and _centroid() or nil
		local pos = threat and _flat_step(ally_pos, threat, MINE_ALLY_OFFSET) or _copy_position(ally_pos)
		plan.placement_mode = "ally_defense"
		plan.placement_position = pos
		plan.defended_ally = ally
		plan.cluster_count = count
		return true
	end

	local near_count = _collect_candidates(unit, bot_pos, MINE_SELF_FEET_RANGE, _lethal_weight, nil)
	if near_count >= MINE_SELF_FEET_MIN_ENEMIES then
		local threat = _centroid()
		local pos = threat and _flat_step(bot_pos, threat, MINE_SELF_FEET_OFFSET)
		if pos then
			plan.placement_mode = "self_feet"
			plan.placement_position = pos
			plan.cluster_count = near_count
			return true
		end
	end

	local count = _collect_candidates(unit, bot_pos, MINE_CHOKE_SCAN, _lethal_weight, nil)
	local threat = count > 0 and _centroid() or nil
	if threat then
		local d = math.sqrt(_dist_sq(bot_pos, threat))
		local step = math.max(MINE_CHOKE_MIN, math.min(MINE_CHOKE_MAX, d * 0.6))
		local pos = _flat_step(bot_pos, threat, step)
		if pos then
			plan.placement_mode = "choke_path"
			plan.placement_position = pos
			plan.cluster_count = count
			return true
		end
	end

	return false
end

-- Map-wide live-monster check for the Boom Bringer reserve.
local function _monster_alive(unit)
	local enemies = _enemy_units(unit)
	if not enemies then
		return false
	end
	for i = 1, #enemies do
		local enemy = enemies[i]
		if _is_alive(enemy) then
			local tags = _tags(_breed(enemy))
			if tags and tags.monster then
				return true
			end
		end
	end
	return false
end

function M.family(grenade_name)
	return FAMILY_BY_TEMPLATE[grenade_name]
end

-- Candidate resolution. Returns the decision object; decision.target_unit is the unit
-- the heuristic gate and the aim should use (nil keeps the shared target resolver).
function M.plan(unit, grenade_name, context, fixed_t)
	local family = FAMILY_BY_TEMPLATE[grenade_name]
	local plan = {
		template = grenade_name,
		family = family,
		enabled = _is_enabled() and family ~= nil,
		placement_mode = "target",
		commit_policy = family and COMMIT_POLICY_BY_FAMILY[family] or "legacy",
		radius = CLUSTER_RADIUS[grenade_name] or DEFAULT_CLUSTER_RADIUS,
	}

	-- Heuristic input, independent of the tactics toggle (hive-scum-tactics.md:182).
	if grenade_name == "broker_missile_launcher" then
		plan.monster_alive = _monster_alive(unit)
	end

	if not plan.enabled or not context then
		return plan
	end

	_purge_claims(fixed_t)

	local bot_pos = _position(unit)
	local has_enemies = (context.num_nearby or 0) > 0 or context.target_enemy ~= nil
	if not (bot_pos and has_enemies) and family ~= "companion" and family ~= "self_cast" then
		return plan
	end

	if family == "direct_impact" then
		if _resolve_direct(plan, context) then
			plan.placement_mode = "direct"
		end
	elseif family == "aoe_lethal" then
		if _resolve_cluster(unit, plan, context, bot_pos, _lethal_weight) then
			plan.placement_mode = "cluster"
		end
	elseif family == "aoe_control" then
		if _defended_ally(context) and _resolve_ally_zone(unit, plan, context, bot_pos) then
			plan.placement_mode = "ally_zone"
		elseif
			_resolve_cluster(
				unit,
				plan,
				context,
				bot_pos,
				grenade_name == "veteran_smoke_grenade" and _ranged_weight or _lethal_weight
			)
		then
			plan.placement_mode = "cluster"
		end
	elseif family == "placeable" then
		if _resolve_mine(unit, plan, context, bot_pos) then
			plan.mine_overlap = _mine_claim_near(plan.placement_position) ~= nil
		end
	elseif family == "companion" then
		plan.placement_mode = context.companion_unit and "companion" or "none"
	elseif family == "self_cast" then
		plan.placement_mode = "self"
	end

	-- No anchor left after skipping other bots' claims: the only remaining throw would
	-- land on a cluster another bot is already hitting.
	if SPATIAL_FAMILIES[family] and plan.placement_mode == "target" and _is_team_stagger_enabled() then
		local target_pos = _position(context.target_enemy)
		local claim = target_pos and _claim_covering(unit, target_pos)
		if claim then
			plan.overlap_claim = claim
		end
	end

	return plan
end

local function _opportunity(plan, rule)
	local family = plan.family
	if _contains(rule, "whistle_retask") then
		return "companion_retask"
	end
	if _contains(rule, "whistle_companion") then
		return "companion_detonate"
	end
	if _contains(rule, "ally_aid") or _contains(rule, "protect_interactor") or _contains(rule, "low_toughness") then
		return "defensive_breathing_room"
	end
	if _contains(rule, "monster") or _contains(rule, "super_armor") or _contains(rule, "armored") then
		return "boss_or_elite_punish"
	end
	if _contains(rule, "interrupt") then
		return "interrupt_special"
	end
	if family == "placeable" or _contains(rule, "hold_point") then
		return "hold_point_denial"
	end
	if _contains(rule, "_pressure") and (family == "aoe_control" or family == "self_cast") then
		return "defensive_breathing_room"
	end
	if _contains(rule, "priority") or _contains(rule, "elite") or _contains(rule, "_pressure") then
		return "priority_pick"
	end
	if
		_contains(rule, "horde")
		or _contains(rule, "crowd")
		or _contains(rule, "soften")
		or _contains(rule, "engaged")
	then
		return "horde_clear"
	end
	if family == "direct_impact" then
		return "priority_pick"
	elseif family == "aoe_lethal" then
		return "horde_clear"
	elseif family == "companion" then
		return "companion_detonate"
	end
	return "defensive_breathing_room"
end

local function _is_emergency(plan, rule)
	return _contains(rule, "ally_aid")
		or _contains(rule, "protect_interactor")
		or plan.placement_mode == "ally_zone"
		or plan.placement_mode == "ally_defense"
end

local function _confidence(plan)
	if plan.placement_mode == "cluster" or plan.placement_mode == "ally_zone" then
		return math.min(1, (plan.cluster_count or 0) / 6)
	end
	if plan.placement_mode == "direct" then
		return math.min(1, (plan.intent_score or 1) / 4)
	end
	if plan.placement_position then
		return 0.75
	end
	return 0.5
end

local function _log_hold(unit, plan, fixed_t, tag, detail)
	if _debug_enabled() then
		_debug_log(
			"grenade_tactics_" .. tag .. ":" .. tostring(plan.template) .. ":" .. _unit_label(unit),
			fixed_t,
			"grenade tactics held " .. tostring(plan.template) .. ": " .. detail
		)
	end
end

-- Applies the tactical layer on top of the heuristic gate. Returns should_throw, rule.
function M.decide(unit, plan, should_throw, rule, context, fixed_t)
	rule = rule or "grenade_no_rule"
	plan.reason = rule
	plan.opportunity = _opportunity(plan, rule)
	plan.confidence = _confidence(plan)
	plan.intent_score = plan.intent_score or plan.cluster_score

	if not plan.enabled then
		return should_throw, rule
	end

	if not should_throw then
		if plan.opportunity == "companion_retask" and _debug_enabled() then
			local retask = context and (context.priority_target_enemy or context.opportunity_target_enemy)
			if _logged_retask_target_by_unit[unit] ~= retask then
				_logged_retask_target_by_unit[unit] = retask
				_debug_log(
					"grenade_tactics_whistle_retask:" .. _unit_label(unit),
					fixed_t,
					"grenade tactics whistle retask: dog left on companion tag (#49) toward "
						.. (retask and _unit_label(retask) or "none")
						.. ", whistle charge held"
				)
			end
		end
		return false, rule
	end

	local emergency = _is_emergency(plan, rule)

	if plan.overlap_claim and not emergency then
		local claim = plan.overlap_claim
		_log_hold(
			unit,
			plan,
			fixed_t,
			"team_overlap",
			"cluster already claimed by "
				.. _unit_label(claim.unit)
				.. " ("
				.. tostring(claim.template)
				.. ", rule="
				.. rule
				.. ")"
		)
		return false, "grenade_tactics_block_team_overlap"
	end

	if plan.mine_overlap and not emergency then
		_log_hold(
			unit,
			plan,
			fixed_t,
			"mine_overlap",
			"live mine within " .. MINE_OVERLAP_RADIUS .. "m of " .. _format_position(plan.placement_position)
		)
		return false, "grenade_tactics_block_mine_overlap"
	end

	local reserve = RESERVE_CHARGES[context and context.preset or "balanced"] or 0
	local charges = context and context.grenade_charges_remaining
	local max_charges = context and context.grenade_max_charges
	if
		reserve > 0
		and SPATIAL_FAMILIES[plan.family]
		and charges ~= nil
		and max_charges ~= nil
		and max_charges > reserve
		and charges <= reserve
		and not RESERVE_EXEMPT_OPPORTUNITIES[plan.opportunity]
		and not emergency
	then
		_log_hold(
			unit,
			plan,
			fixed_t,
			"reserve",
			"reserve charge kept (charges="
				.. tostring(charges)
				.. "/"
				.. tostring(max_charges)
				.. ", preset="
				.. tostring(context.preset)
				.. ", opportunity="
				.. plan.opportunity
				.. ")"
		)
		return false, "grenade_tactics_block_reserve"
	end

	return true, rule
end

-- Claims the placement of a queued attempt for the cross-bot stagger and mine memory.
function M.commit(unit, plan, fixed_t)
	if not (plan.enabled and SPATIAL_FAMILIES[plan.family] and plan.placement_position) then
		return
	end
	local is_mine = plan.family == "placeable"
	if not is_mine and not _is_team_stagger_enabled() then
		return
	end
	local pos = plan.placement_position
	_claims[#_claims + 1] = {
		unit = unit,
		plan = plan,
		template = plan.template,
		family = plan.family,
		x = pos.x,
		y = pos.y,
		z = pos.z,
		radius = is_mine and MINE_RADIUS or plan.radius,
		until_t = fixed_t + (is_mine and MINE_LIFETIME_S or (CLAIM_S[plan.template] or DEFAULT_CLAIM_S)),
	}
end

-- Drops the claim of one attempt that ended before a charge was spent. Claims from
-- earlier confirmed throws (live mines, burning clouds) stay until they expire.
function M.release(unit, plan)
	for i = #_claims, 1, -1 do
		if _claims[i].unit == unit and _claims[i].plan == plan then
			table.remove(_claims, i)
		end
	end
end

local function _is_safety_rule(rule)
	for i = 1, #SAFETY_RULE_PATTERNS do
		if _contains(rule, SAFETY_RULE_PATTERNS[i]) then
			return true
		end
	end
	return false
end

-- Revalidation preferences: holds and blocks a committed attempt has already accepted.
function M.is_preference_rule(rule)
	if type(rule) ~= "string" then
		return false
	end
	-- Brain Burst's proc-cover block keys on perception's priority slots, which drop the
	-- committed target during the wield (8 of 32 queued Smites aborted, 2026-12-12).
	return _contains(rule, "_hold") or _contains(rule, "_block_proc_cover")
end

local function _members_near(unit, center, radius)
	local count = _collect_candidates(unit, center, radius, _lethal_weight, nil)
	return count
end

-- Re-checks a committed attempt against its original intent after the wield.
-- Returns continue, reason (commit or abort reason).
function M.revalidate(unit, plan, should_throw, rule, aim_unit)
	rule = rule or "grenade_no_rule"
	if should_throw then
		return true, "gate_passed"
	end

	if not (plan and plan.enabled) then
		if M.is_preference_rule(rule) then
			return true, "soft_hold"
		end
		return false, "gate_blocked"
	end

	if _is_safety_rule(rule) then
		return false, "safety_block"
	end

	local policy = plan.commit_policy
	if policy == "track_target" then
		return true, "intent_target_alive"
	end

	-- No tactical placement was chosen: the shared target rules apply.
	if plan.placement_mode == "target" then
		if M.is_preference_rule(rule) then
			return true, "soft_hold"
		end
		return false, "gate_blocked"
	end

	if policy == "cluster" then
		local center = _position(aim_unit) or plan.placement_position
		local members = center and _members_near(unit, center, plan.radius) or 0
		local needed = math.max(1, math.ceil((plan.cluster_count or 1) / 2))
		if members >= needed then
			return true, "cluster_holds"
		end
		return false, "cluster_dispersed"
	end

	if policy == "zone" then
		return true, "zone_placement"
	end

	if policy == "companion" then
		return false, "companion_assumption_lost"
	end

	-- pressure: continue only while pressure is still there (gate soft hold).
	if M.is_preference_rule(rule) then
		return true, "pressure_remains"
	end
	return false, "pressure_gone"
end

-- Replacement aim unit when the committed one died. Direct throws only retarget
-- during a multi-shot burst; cluster throws re-anchor on a survivor near the anchor.
function M.replacement_target(unit, plan, context, allow_direct_retarget)
	if plan.placement_mode == "direct" then
		if not allow_direct_retarget or not context then
			return nil, "target_lost"
		end
		local retarget = { radius = plan.radius }
		if _resolve_direct(retarget, context) then
			plan.target_unit = retarget.target_unit
			return retarget.target_unit, "burst_retarget"
		end
		return nil, "target_lost"
	end

	local center = plan.placement_position
	if not center then
		return nil, "cluster_dispersed"
	end
	local count = _collect_candidates(unit, center, plan.radius, _lethal_weight, nil)
	local best_i, best_sq = nil, math.huge
	for i = 1, count do
		local d_sq = _dist_sq(center, _cand_pos[i])
		if d_sq < best_sq then
			best_i, best_sq = i, d_sq
		end
	end
	if not best_i then
		return nil, "cluster_dispersed"
	end
	plan.target_unit = _cand_units[best_i]
	plan.placement_position = _copy_position(_cand_pos[best_i])
	return plan.target_unit, "reanchored"
end

-- Mine doctrine placements aim at a world point instead of a unit.
function M.uses_position(plan)
	return plan ~= nil
		and plan.enabled
		and plan.family == "placeable"
		and plan.placement_position ~= nil
		and plan.placement_mode ~= "target"
end

-- Placements whose aim follows a committed unit (target, cluster anchor, ally zone).
function M.tracks_unit(plan)
	if not (plan and plan.enabled) then
		return false
	end
	local mode = plan.placement_mode
	return mode == "direct" or mode == "cluster" or mode == "ally_zone"
end

-- One-line summary for commit logs; callers gate on _debug_enabled().
function M.describe(plan)
	return "family="
		.. tostring(plan.family)
		.. ", opportunity="
		.. tostring(plan.opportunity)
		.. ", placement="
		.. tostring(plan.placement_mode)
		.. ", target="
		.. (plan.target_unit and _unit_label(plan.target_unit) or "none")
		.. ", pos="
		.. _format_position(plan.placement_position)
		.. ", cluster="
		.. tostring(plan.cluster_count or 0)
		.. "/"
		.. string.format("%.1f", plan.cluster_score or 0)
		.. ", claimed_skipped="
		.. tostring(plan.claimed_enemies or 0)
		.. ", commit_policy="
		.. tostring(plan.commit_policy)
		.. ", confidence="
		.. string.format("%.2f", plan.confidence or 0)
		.. ", rule="
		.. tostring(plan.reason)
end

function M.event_fields(plan, extra)
	extra = extra or {}
	extra.opportunity = plan.opportunity
	extra.placement_mode = plan.placement_mode
	extra.commit_policy = plan.commit_policy
	extra.family = plan.family
	extra.cluster_count = plan.cluster_count
	extra.cluster_score = plan.cluster_score
	extra.confidence = plan.confidence
	return extra
end

function M.reset()
	for i = #_claims, 1, -1 do
		_claims[i] = nil
	end
	_logged_retask_target_by_unit = setmetatable({}, { __mode = "k" })
end

function M.init(deps)
	deps = deps or {}
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled or function()
		return false
	end
	_has_line_of_sight = deps.has_line_of_sight
	_is_enabled = deps.is_enabled or function()
		return true
	end
	_is_team_stagger_enabled = deps.is_team_stagger_enabled or function()
		return true
	end
	M.reset()
end

return M

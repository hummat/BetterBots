-- Sisters Novitiate (archetype "dauntless") runtime support (#123):
-- * augment_context: faith pool and per-slot costs, the syringe ally candidate, the whip's
--   frontal crowd. heuristics_context calls it for every bot; it returns at once for
--   bots without an Act of Faith.
-- * syringe_seed_target: the ally the syringe's ActionTargetAlly aims at
--   (PocketablePickup.register_ally_seed).
-- * should_block_weapon_action_input: gates the press that chains the whip's second lash.
-- * Bot casters skip the host's "faith still ready" HUD sound.
local M = {}

local _mod
local _debug_log
local _debug_enabled
local _unit_label
local _fixed_time
local _is_feature_enabled
local _build_context
local _whip_second_lash

local BANNER_ABILITY = "dauntless_banner"
-- Moving: 3 m/s flat, the threshold heuristics_context uses for allies (75 % of the base
-- move_speed 4).
local SELF_MOVING_SPEED_SQ = 3 * 3
local SYRINGE_ABILITY = "dauntless_syringe"
local WHIP_ABILITY = "dauntless_whip"
-- Weapon template names (weapon_templates.lua:389-390).
local SYRINGE_WEAPON_TEMPLATE = "dauntless_syringe"
local WHIP_WEAPON_TEMPLATE = "dauntless_whip"

-- Syringe reach: the close use targets up to min_lunge_distance, the syringe_dash lunge up to
-- max_lunge_distance (smart_targeting_templates.lua:540-561, talent_settings_dauntless.lua:154-161).
-- The use itself has no range check (weapon_action_handler_data.lua:748-758,
-- action_use_syringe.lua:255-266), so the candidate must already be in reach.
local SYRINGE_CLOSE_REACH = 3
local SYRINGE_DASH_REACH = 21
-- syringe_dash grants this special rule (special_rules_settings.lua:270,
-- weapon_action_handler_data.lua:716-732).
local SYRINGE_DASH_SPECIAL_RULE = "allow_dash"

-- Whip: hits enemies in front with flat dot > 0.55 (0.95 with focused attacks) within
-- total_distance RANGE.CLOSE / 2 = 6.25 m (talent_settings_dauntless.lua:106-110,
-- action_dauntless_whip.lua:56-62, :316-338).
local WHIP_RANGE_SQ = 6.25 * 6.25
local WHIP_DOT = 0.55
local WHIP_NARROW_DOT = 0.95
local WHIP_FOCUSED_TALENT = "dauntless_ability_whip_focused_attacks"
-- Presses that chain the next lash (dauntless_whip.lua:150-360).
local WHIP_LASH_ACTIONS = {
	action_whip_left = true,
	action_whip_right = true,
}

-- PlayerUnitStatus.REQUIRES_ALLIED_INTERACTION_HELP (player_unit_status.lua:31-36): the
-- syringe forces the assist for these (dauntless_syringe.lua:43-56).
local REQUIRES_ALLIED_INTERACTION_HELP = {
	hogtied = true,
	knocked_down = true,
	ledge_hanging = true,
	netted = true,
}

-- UiSoundEvents.ability_used_and_still_ready_faith (ui_sound_events.lua:7).
local FAITH_READY_SOUND_EVENT = "wwise/events/ui/play_hud_faith_ability_ready"

local _last_seed_by_unit = setmetatable({}, { __mode = "k" })
-- Set when a bot's Act of Faith spends faith, read by the HUD sound that the same
-- ActionBase._consume_ability_usage_cost call plays next (action_base.lua:166-175).
local _bot_faith_consumed = false

local function _feature_enabled(feature_name)
	return not _is_feature_enabled or _is_feature_enabled(feature_name)
end

local function _is_dauntless_ability(name)
	return name ~= nil and string.find(name, "dauntless_", 1, true) == 1
end

local function _distance_sq(a, b)
	local dx = a.x - b.x
	local dy = a.y - b.y
	local dz = a.z - b.z
	return dx * dx + dy * dy + dz * dz
end

function M.syringe_reach(unit)
	local talent_extension = ScriptUnit.has_extension(unit, "talent_system")
	if talent_extension and talent_extension:has_special_rule(SYRINGE_DASH_SPECIAL_RULE) then
		return SYRINGE_DASH_REACH
	end

	return SYRINGE_CLOSE_REACH
end

-- player_units, not valid_player_units: SideSystem drops hogtied players from the valid
-- list (side_system.lua:404-427), and the syringe forces their assist too.
local function _side_player_units(unit)
	local extension_manager = Managers.state and Managers.state.extension
	local side_system = extension_manager and extension_manager:system("side_system")
	local side = side_system and side_system.side_by_unit[unit]

	return side and side.player_units
end

-- The ally the syringe should reach: one that needs an assist first (nearest), else the
-- lowest health. Returns ally, distance, needs_help, health_pct, corruption_pct.
function M.select_syringe_ally(unit, unit_position)
	unit_position = unit_position or POSITION_LOOKUP[unit]
	local player_units = unit_position and _side_player_units(unit)
	if not player_units then
		return nil
	end

	local reach = M.syringe_reach(unit)
	local reach_sq = reach * reach
	local best_unit, best_dist_sq, best_needs_help, best_health, best_corruption
	for i = 1, #player_units do
		local ally_unit = player_units[i]
		local ally_position = ally_unit ~= unit and POSITION_LOOKUP[ally_unit] or nil
		local dist_sq = ally_position and _distance_sq(unit_position, ally_position)
		local health_extension = dist_sq
			and dist_sq <= reach_sq
			and HEALTH_ALIVE[ally_unit]
			and ScriptUnit.has_extension(ally_unit, "health_system")
		if health_extension then
			local unit_data_extension = ScriptUnit.has_extension(ally_unit, "unit_data_system")
			local character_state = unit_data_extension and unit_data_extension:read_component("character_state")
			local needs_help = character_state ~= nil
				and REQUIRES_ALLIED_INTERACTION_HELP[character_state.state_name] == true
			local health = health_extension:current_health_percent()
			local better
			if not best_unit then
				better = true
			elseif needs_help ~= best_needs_help then
				better = needs_help
			elseif needs_help then
				better = dist_sq < best_dist_sq
			else
				better = health < best_health
			end
			if better then
				best_unit = ally_unit
				best_dist_sq = dist_sq
				best_needs_help = needs_help
				best_health = health
				best_corruption = health_extension:permanent_damage_taken_percent()
			end
		end
	end

	if not best_unit then
		return nil
	end

	return best_unit, best_dist_sq and math.sqrt(best_dist_sq), best_needs_help, best_health, best_corruption
end

-- Enemies the whip would hit now: flat dot against the first-person forward, 3D range.
-- enemies_in_proximity covers 5 m (bot_perception_extension.lua:8) of the whip's 6.25 m.
function M.whip_front_count(unit, unit_position, talents)
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local first_person = unit_data_extension and unit_data_extension:read_component("first_person")
	local perception_extension = ScriptUnit.has_extension(unit, "perception_system")
	if not (first_person and perception_extension and unit_position) then
		return 0
	end

	local forward = Quaternion.forward(first_person.rotation)
	local fx, fy = forward.x, forward.y
	local flen = math.sqrt(fx * fx + fy * fy)
	if flen < 0.0001 then
		return 0
	end
	fx, fy = fx / flen, fy / flen

	local min_dot = talents and talents[WHIP_FOCUSED_TALENT] and WHIP_NARROW_DOT or WHIP_DOT
	local enemies, num_enemies = perception_extension:enemies_in_proximity()
	local count = 0
	for i = 1, num_enemies or 0 do
		local enemy_position = POSITION_LOOKUP[enemies[i]]
		if enemy_position and _distance_sq(unit_position, enemy_position) <= WHIP_RANGE_SQ then
			local dx = enemy_position.x - unit_position.x
			local dy = enemy_position.y - unit_position.y
			local dlen = math.sqrt(dx * dx + dy * dy)
			if dlen < 0.0001 or (dx * fx + dy * fy) / dlen > min_dot then
				count = count + 1
			end
		end
	end

	return count
end

-- DauntlessBannerSystem keys live banners by unit and stores the owner player from the
-- extension init data; on_remove_extension clears the entry (dauntless_banner_system.lua:9,
-- :20-29). It has no public owner query, so this reads that map.
function M.own_banner_alive(unit)
	local extension_manager = Managers.state and Managers.state.extension
	local banner_system = extension_manager and extension_manager:system("dauntless_banner_system")
	local owners = banner_system and banner_system._banner_owner_players_by_banner_unit
	if not owners or next(owners) == nil then
		return false
	end

	local player_unit_spawn = Managers.state.player_unit_spawn
	local player = player_unit_spawn and player_unit_spawn:owner(unit)
	if not player then
		return false
	end

	for _, owner_player in pairs(owners) do
		if owner_player == player then
			return true
		end
	end

	return false
end

local function _self_moving(unit)
	local locomotion_extension = ScriptUnit.has_extension(unit, "locomotion_system")
	local velocity = locomotion_extension and locomotion_extension:current_velocity()
	return velocity ~= nil and velocity.x * velocity.x + velocity.y * velocity.y >= SELF_MOVING_SPEED_SQ
end

function M.augment_context(unit, context, unit_position)
	local ability_extension = ScriptUnit.has_extension(unit, "ability_system")
	local equipped = ability_extension and ability_extension:equipped_abilities()
	if not equipped then
		return
	end

	local combat_ability = equipped.combat_ability
	local grenade_ability = equipped.grenade_ability
	local combat_name = combat_ability and combat_ability.name
	local grenade_name = grenade_ability and grenade_ability.name
	if not (_is_dauntless_ability(combat_name) or _is_dauntless_ability(grenade_name)) then
		return
	end

	-- Every Act of Faith spends the combat_ability pool (dauntless_abilities.lua
	-- resource_pool_override); the per-use cost includes cost buffs such as auto_chastise.
	context.faith_unit = unit
	context.faith_remaining = ability_extension:remaining_ability_resource("combat_ability")
	context.faith_max = ability_extension:max_ability_resource("combat_ability")
	context.faith_combat_ability = combat_name
	context.faith_grenade_ability = grenade_name
	context.faith_combat_cost = ability_extension:get_ability_resource_cost_per_use("combat_ability")
	context.faith_grenade_cost = ability_extension:get_ability_resource_cost_per_use("grenade_ability")

	if combat_name == SYRINGE_ABILITY or grenade_name == SYRINGE_ABILITY then
		local ally, distance, needs_help, health, corruption = M.select_syringe_ally(unit, unit_position)
		context.syringe_ally_unit = ally
		context.syringe_ally_distance = distance
		context.syringe_ally_needs_help = needs_help == true
		context.syringe_ally_health_pct = health
		context.syringe_ally_corruption_pct = corruption
	end

	if combat_name == WHIP_ABILITY or grenade_name == WHIP_ABILITY then
		context.whip_front_count = M.whip_front_count(unit, unit_position, context.talents)
	end

	if combat_name == BANNER_ABILITY or grenade_name == BANNER_ABILITY then
		context.own_banner_alive = M.own_banner_alive(unit)
		context.sisters_self_moving = _self_moving(unit)
	end
end

local function _weapon_action(unit)
	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	return unit_data_extension and unit_data_extension:read_component("weapon_action")
end

-- PocketablePickup ally seed provider: while the bot holds the syringe, aim it at the
-- candidate the rule cast for. nil leaves vanilla targeting.
function M.syringe_seed_target(bot_unit)
	local weapon_action = _weapon_action(bot_unit)
	if not weapon_action or weapon_action.template_name ~= SYRINGE_WEAPON_TEMPLATE then
		_last_seed_by_unit[bot_unit] = nil
		return nil
	end
	if not _feature_enabled(SYRINGE_ABILITY) then
		return nil
	end

	local ally, distance, needs_help = M.select_syringe_ally(bot_unit)
	if ally and _last_seed_by_unit[bot_unit] ~= ally and _debug_enabled() then
		_debug_log(
			"sisters_syringe_seed:" .. _unit_label(bot_unit),
			_fixed_time(),
			"sisters syringe seeded ally "
				.. _unit_label(ally)
				.. " (needs_help="
				.. tostring(needs_help)
				.. ", dist="
				.. string.format("%.1f", distance or 0)
				.. ", action="
				.. tostring(weapon_action.current_action_name)
				.. ")",
			0
		)
	end
	_last_seed_by_unit[bot_unit] = ally

	return ally
end

-- Gate the press that chains the next lash: during a lash, ability_pressed goes to
-- action_aim_right/left for another 20 faith (dauntless_whip.lua:150-360).
function M.should_block_weapon_action_input(unit, action_input)
	if action_input ~= "ability_pressed" then
		return false
	end

	local weapon_action = _weapon_action(unit)
	if
		not weapon_action
		or weapon_action.template_name ~= WHIP_WEAPON_TEMPLATE
		or not WHIP_LASH_ACTIONS[weapon_action.current_action_name]
	then
		return false
	end

	local allowed, rule
	if not _feature_enabled(WHIP_ABILITY) then
		allowed, rule = false, "dauntless_whip_block_disabled"
	else
		local blackboard = BLACKBOARDS and BLACKBOARDS[unit]
		local context = _build_context and blackboard and _build_context(unit, blackboard)
		if not (context and _whip_second_lash) then
			allowed, rule = false, "dauntless_whip_block_no_context"
		else
			allowed, rule = _whip_second_lash(context)
			if allowed and _debug_enabled() then
				_debug_log(
					"sisters_whip_second_lash:" .. _unit_label(unit),
					_fixed_time(),
					"sisters whip second lash queued (rule="
						.. tostring(rule)
						.. ", front="
						.. tostring(context.whip_front_count)
						.. ", faith="
						.. tostring(context.faith_remaining)
						.. ")",
					0
				)
			end
		end
	end

	if allowed then
		return false
	end

	return true, WHIP_ABILITY, "second_lash:" .. tostring(rule)
end

-- From the consume_ability_usage_cost hook_safe (BetterBots.lua): remember whether the
-- spender is a bot, for the HUD sound the calling action plays right after.
function M.note_ability_cost_consumed(ability_extension)
	local player = ability_extension and ability_extension._player
	_bot_faith_consumed = player ~= nil and not player:is_human_controlled()
end

-- ActionBase._consume_ability_usage_cost plays the faith HUD sound through the host's
-- UIManager for any Sister that spends faith, bots included (action_base.lua:166-175).
local function _play_2d_sound_hook(func, self, event_name)
	if _bot_faith_consumed and event_name == FAITH_READY_SOUND_EVENT then
		_bot_faith_consumed = false
		if _debug_enabled() then
			_debug_log("sisters_faith_sound", _fixed_time(), "sisters suppressed bot faith HUD sound", 30)
		end
		return
	end

	return func(self, event_name)
end

local function _hook_require_now(path, callback)
	local hook_require_now = _mod and _mod.hook_require_now
	if hook_require_now then
		return hook_require_now(_mod, path, callback, 4)
	end
	if _mod and _mod.warning and _mod._raw_hook_require then
		_mod:warning("BetterBots: hook_require_now_missing for " .. tostring(path))
	end
	return _mod["hook_require"](_mod, path, callback)
end

local UI_MANAGER_PATCH_SENTINEL = "__bb_sisters_faith_sound_installed"

function M.register_hooks()
	_hook_require_now("scripts/managers/ui/ui_manager", function(UIManager)
		if not UIManager or rawget(UIManager, UI_MANAGER_PATCH_SENTINEL) == M then
			return
		end
		UIManager[UI_MANAGER_PATCH_SENTINEL] = M
		_mod:hook(UIManager, "play_2d_sound", _play_2d_sound_hook)
	end)
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_unit_label = deps.unit_label
	_fixed_time = deps.fixed_time
	_is_feature_enabled = deps.is_feature_enabled
	_bot_faith_consumed = false
end

function M.wire(refs)
	_build_context = refs.build_context
	_whip_second_lash = refs.whip_second_lash
end

return M

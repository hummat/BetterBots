-- weakspot_aim.lua — per-breed override for ranged aim nodes on armored elites.
--
-- Vanilla ranged weapon metadata can expose multiple aim nodes, and the shoot
-- action picks one per target acquisition. For breeds where one of those nodes
-- is a trap (for example Mauler helmet shots glancing off armor), this module
-- post-processes the chosen node and pins the scratchpad to the safer weakspot.
--
-- Per-target cost: one breed lookup on acquisition for static breeds, plus a
-- live re-check for the Bulwark while the target stays locked so shield/facing
-- changes do not go stale mid-burst.
--
-- Where no breed pin applies, the head is picked per target with the head-aim
-- chance (human timing profile, or the player's measured weakspot rate in skill
-- match mode) on guns that list it, and the same chance moves melee swings from
-- the spine to the head.

local _mod -- luacheck: ignore 231
local _debug_log
local _unit_label
local _debug_enabled
local _is_enabled
local _is_melee_enabled
local _head_aim_chance
local _random = math.random

local M = {}

local HEAD_NODE = "j_head"
-- Hit-zone weakspot types that get the full finesse boost (weakspot_settings.lua:6-11);
-- breeds list theirs in hit_zone_weakspot_types (e.g. chaos_poxwalker_breed.lua:473-475).
local FULL_WEAKSPOT_TYPES = { headshot = true, weakspot = true }
local BULWARK_BREED_NAME = "chaos_ogryn_bulwark"
local BULWARK_WEAKSPOT_NODE = "j_head"
-- chaos_ogryn_bulwark_shield_template.lua:13. Ranged hits are only absorbed when
-- they land on the c_shield actor while blocking (minion_shield_extension.lua:
-- can_block_from_position, :142-154; shield damage multiplier 0 in
-- chaos_ogryn_bulwark_breed.lua ~:433-435), so the head is only reachable from
-- outside the front arc or while the shield is open.
local BULWARK_BLOCKING_ANGLE = math.rad(70)
local BLOCK_ANGLE_DISTANCE_SQUARED_EPSILON = 0.01
local _missing_override_node_logged_by_breed = {}
local _missing_shield_api_logged_by_unit = setmetatable({}, { __mode = "k" })

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_is_enabled = deps.is_enabled
	_is_melee_enabled = deps.is_melee_enabled
	_head_aim_chance = deps.head_aim_chance
	_random = deps.random or math.random
end

-- Static breed → override node map (#92). Vanilla weakspot-capable weapons pick
-- j_head or j_spine at random per target (ranged_meta_data WEAKSPOT_AIM_NODES).
-- An entry pins the node when the breed's hitzone armor makes one of them a
-- trap. Armor citations are scripts/settings/breed/breeds/<faction>/<breed>_breed.lua
-- `armor_type` and `hitzone_armor_override`. Breeds with uniform armor keep the
-- random pick (head is the headshot weakspot there). A node missing on the rig
-- falls back to vanilla aim through Unit.has_node.
-- The issue's "override_bot_target_node" pins for Plague Ogryn, Beast of Nurgle
-- and Pox Hound do not exist in 1.14.3: no breed file sets that field.
-- Angle-aware weakspots (Bulwark shield exposure) are handled separately.
local BREED_WEAKSPOT_OVERRIDE = {
	-- Helmet is super_armor over a softer body: aim at the torso.
	-- Scab Mauler: armored body (renegade_executor_breed.lua:72), head super_armor (:386).
	renegade_executor = "j_spine",
	-- Scab plasma gunner: armored body (:78), head super_armor (:482).
	renegade_plasma_gunner = "j_spine",
	-- Twin captains: head super_armor, center_mass unarmored
	-- (renegade_twin_captain_breed.lua:82, :467, :475; _two :82, :325, :334).
	renegade_twin_captain = "j_spine",
	renegade_twin_captain_two = "j_spine",
	-- Ogryn houndmaster: resistant body (:82), head super_armor (:442).
	chaos_ogryn_houndmaster = "j_spine",
	-- Armored hound: armored body (:71), head super_armor (:478).
	chaos_armored_hound = "j_spine",

	-- Body armored or super_armor, head softer or the only weakspot: aim at the head.
	-- Crusher: uniform super_armor (chaos_ogryn_executor_breed.lua:81), no hitzone
	-- override, head (c_head/c_neck, :160-166) is the only weakspot (:410-411).
	-- There is no back-of-head hit zone; the head itself is the weakspot.
	chaos_ogryn_executor = "j_head",
	-- Rager: armored (:72), center_mass/torso super_armor (:454-455).
	renegade_berzerker = "j_head",
	-- Reaper: resistant (:83), torso armored (:450).
	chaos_ogryn_gunner = "j_head",
	-- Armored body, unarmored head.
	cultist_gunner = "j_head", -- :79, :508
	cultist_shocktrooper = "j_head", -- :78, :466
	renegade_grenadier = "j_head", -- :77, :440
	renegade_radio_operator = "j_head", -- :74, :489
	renegade_melee = "j_head", -- :67, :421
}

M._BREED_WEAKSPOT_OVERRIDE = BREED_WEAKSPOT_OVERRIDE

function M._breed_override_for(breed_name)
	if not breed_name then
		return nil
	end
	return BREED_WEAKSPOT_OVERRIDE[breed_name]
end

local function requires_live_refresh(breed_name)
	return breed_name == BULWARK_BREED_NAME
end

local function flat_normalized_xy(x, y)
	if not Vector3 or not Vector3.normalize then
		return nil
	end

	local distance_squared = x * x + y * y
	if distance_squared < BLOCK_ANGLE_DISTANCE_SQUARED_EPSILON then
		return nil
	end

	local vector = nil
	local vector3_meta = type(Vector3) == "table" and getmetatable(Vector3) or nil
	if type(Vector3) == "function" or vector3_meta and vector3_meta.__call then
		local ok, constructed = pcall(Vector3, x, y, 0)
		if ok then
			vector = constructed
		end
	end

	vector = vector or {
		x = x,
		y = y,
		z = 0,
	}

	return Vector3.normalize(vector)
end

local function vector_component(value, key)
	if value == nil then
		return nil
	end

	local ok, component = pcall(function()
		return value[key]
	end)
	if not ok then
		return nil
	end

	return component
end

local function vector_xy(value)
	return vector_component(value, "x"), vector_component(value, "y")
end

local function target_forward_angle_to_bot(target_unit, scratchpad)
	local target_position = POSITION_LOOKUP and POSITION_LOOKUP[target_unit] or nil
	if
		not target_position
		or not scratchpad
		or not scratchpad.first_person_component
		or not scratchpad.first_person_component.position
		or not Unit
		or not Quaternion
		or not Quaternion.forward
		or not Vector3
		or not Vector3.angle
	then
		return nil
	end

	local target_rotation = nil
	if Unit.local_rotation then
		local ok, rotation = pcall(Unit.local_rotation, target_unit, 1)
		if ok then
			target_rotation = rotation
		end
	elseif Unit.world_rotation then
		local ok, rotation = pcall(Unit.world_rotation, target_unit, 1)
		if ok then
			target_rotation = rotation
		end
	end

	local target_forward = nil
	if target_rotation then
		local ok, forward = pcall(Quaternion.forward, target_rotation)
		if ok then
			target_forward = forward
		end
	end
	if not target_forward then
		return nil
	end

	local target_forward_x, target_forward_y = vector_xy(target_forward)
	if not (target_forward_x and target_forward_y) then
		return nil
	end
	local target_forward_flat_normalized = flat_normalized_xy(target_forward_x, target_forward_y)
	if not target_forward_flat_normalized then
		return nil
	end

	local bot_position = scratchpad.first_person_component.position
	local bot_x, bot_y = vector_xy(bot_position)
	local target_x, target_y = vector_xy(target_position)
	if not (bot_x and bot_y and target_x and target_y) then
		return nil
	end
	local to_bot_flat_normalized = flat_normalized_xy(bot_x - target_x, bot_y - target_y)

	if not to_bot_flat_normalized then
		return nil
	end

	return Vector3.angle(target_forward_flat_normalized, to_bot_flat_normalized)
end

M._target_forward_angle_to_bot = target_forward_angle_to_bot

local function log_missing_shield_api_once(target_unit)
	if not (_debug_log and _debug_enabled and _debug_enabled()) then
		return
	end
	if _missing_shield_api_logged_by_unit[target_unit] then
		return
	end

	_missing_shield_api_logged_by_unit[target_unit] = true
	_debug_log(
		"weakspot_aim:shield_api_missing:" .. _unit_label(target_unit),
		0,
		"weakspot shield API missing; leaving Bulwark on vanilla aim"
	)
end

local function log_missing_override_node_once(breed_name, override)
	if not breed_name or not override then
		return
	end
	if not (_debug_log and _debug_enabled and _debug_enabled()) then
		return
	end

	local key = tostring(breed_name) .. ":" .. tostring(override)
	if _missing_override_node_logged_by_breed[key] then
		return
	end

	_missing_override_node_logged_by_breed[key] = true
	_debug_log(
		"weakspot_aim:missing_node:" .. key,
		0,
		"weakspot override node missing; leaving vanilla aim (breed="
			.. tostring(breed_name)
			.. ", node="
			.. tostring(override)
			.. ")"
	)
end

local function resolve_bulwark_override(target_unit, scratchpad)
	if
		not target_unit
		or not scratchpad
		or not scratchpad.first_person_component
		or not scratchpad.first_person_component.position
	then
		return nil
	end

	if not ScriptUnit or not ScriptUnit.has_extension then
		return nil
	end

	local shield_extension = ScriptUnit.has_extension(target_unit, "shield_system")
	if not shield_extension then
		return nil
	end
	if not shield_extension.is_blocking then
		log_missing_shield_api_once(target_unit)
		return nil
	end
	if not shield_extension:is_blocking() then
		return BULWARK_WEAKSPOT_NODE
	end

	local angle = target_forward_angle_to_bot(target_unit, scratchpad)

	if angle and angle >= BULWARK_BLOCKING_ANGLE then
		return BULWARK_WEAKSPOT_NODE
	end

	return nil
end

local function resolve_override(target_unit, scratchpad, breed_name)
	if breed_name == BULWARK_BREED_NAME then
		return resolve_bulwark_override(target_unit, scratchpad)
	end

	return breed_name and BREED_WEAKSPOT_OVERRIDE[breed_name] or nil
end

-- `BtBotShootAction.enter` picks one node from the weapon's `aim_at_node`
-- list (random when the field is a table) and caches it on the scratchpad,
-- then calls `_set_new_aim_target` before returning. Our hook_safe post-hook
-- on `_set_new_aim_target` fires BEFORE `enter` returns, so any `enter`
-- post-hook would see a scratchpad that has already been overridden if the
-- first target is a Mauler. Capture the baseline lazily on the first
-- `apply_override` call — before any mutation — so retargets to non-override
-- breeds restore the vanilla random pick, not the overridden `j_spine`.
local function capture_baseline_once(scratchpad)
	if scratchpad.__bb_weakspot_baseline_captured then
		return
	end
	scratchpad.__bb_weakspot_baseline_captured = true
	scratchpad.__bb_weakspot_baseline_aim_at_node = scratchpad.aim_at_node
	scratchpad.__bb_weakspot_baseline_aim_at_node_charged = scratchpad.aim_at_node_charged
end

local function resolve_breed(target_unit)
	if not target_unit or not ScriptUnit or not ScriptUnit.has_extension then
		return nil
	end
	local data_ext = ScriptUnit.has_extension(target_unit, "unit_data_system")
	if not data_ext then
		return nil
	end
	return data_ext:breed()
end

local function current_breed(target_unit, scratchpad)
	local target_breed = scratchpad and scratchpad.target_breed
	if target_breed and target_breed.name then
		return target_breed
	end

	return resolve_breed(target_unit)
end

local function head_is_weakspot(breed)
	local weakspot_types = breed and breed.hit_zone_weakspot_types

	return weakspot_types ~= nil and FULL_WEAKSPOT_TYPES[weakspot_types.head] == true
end

local function roll_head(breed, kind)
	return head_is_weakspot(breed) and _random() < _head_aim_chance(kind)
end

-- Vanilla shoots the head or the spine at random per target on guns whose
-- aim_at_node lists both (bt_bot_shoot_action.lua:53-60, set before
-- _set_new_aim_target at :115). The head is picked with the head-aim chance
-- instead, once per target so the Bulwark's live refresh does not re-roll it.
local function apply_head_chance(target_unit, scratchpad, breed, shooter_unit)
	local attack_meta_data = scratchpad.attack_meta_data
	local nodes = attack_meta_data and attack_meta_data.aim_at_node
	if type(nodes) ~= "table" then
		return
	end

	local node = scratchpad.__bb_head_aim_target == target_unit
			and scratchpad.__bb_head_aim_meta == attack_meta_data
			and scratchpad.__bb_head_aim_node
		or nil
	if not node then
		local lists_head, body_node = false, nil
		for i = 1, #nodes do
			if nodes[i] == HEAD_NODE then
				lists_head = true
			elseif not body_node then
				body_node = nodes[i]
			end
		end
		if not lists_head or not body_node then
			return
		end

		node = roll_head(breed, "ranged") and HEAD_NODE or body_node
		scratchpad.__bb_head_aim_target = target_unit
		scratchpad.__bb_head_aim_meta = attack_meta_data
		scratchpad.__bb_head_aim_node = node
		if _debug_enabled and _debug_enabled() and _debug_log then
			_debug_log(
				"weakspot_head_chance:" .. _unit_label(shooter_unit),
				0,
				"ranged aim node "
					.. node
					.. " (breed="
					.. tostring(breed and breed.name)
					.. ", chance="
					.. string.format("%.2f", _head_aim_chance("ranged"))
					.. ", bot="
					.. _unit_label(shooter_unit)
					.. ")"
			)
		end
	end

	scratchpad.aim_at_node = node
	if attack_meta_data.aim_at_node_charged == nil then
		scratchpad.aim_at_node_charged = node
	end
end

local function restore_baseline(scratchpad)
	-- Keyed on the captured flag, not the captured value: a nil vanilla
	-- baseline is legitimate and must be restored as nil, not skipped.
	if not scratchpad.__bb_weakspot_baseline_captured then
		return
	end
	local baseline = scratchpad.__bb_weakspot_baseline_aim_at_node
	if scratchpad.aim_at_node ~= baseline then
		scratchpad.aim_at_node = baseline
	end
	local baseline_charged = scratchpad.__bb_weakspot_baseline_aim_at_node_charged or baseline
	if scratchpad.aim_at_node_charged ~= baseline_charged then
		scratchpad.aim_at_node_charged = baseline_charged
	end
end

function M.apply_override(target_unit, scratchpad, self_unit)
	if not scratchpad then
		return nil
	end
	capture_baseline_once(scratchpad)
	if _is_enabled and not _is_enabled() then
		restore_baseline(scratchpad)
		return nil
	end
	local breed = current_breed(target_unit, scratchpad)
	local breed_name = breed and breed.name or nil
	local override = resolve_override(target_unit, scratchpad, breed_name)
	if override and Unit and Unit.alive and not Unit.alive(target_unit) then
		override = nil
	end
	if override and Unit and Unit.has_node and not Unit.has_node(target_unit, override) then
		log_missing_override_node_once(breed_name, override)
		override = nil
	end

	if not override then
		restore_baseline(scratchpad)
		apply_head_chance(target_unit, scratchpad, breed, self_unit or scratchpad.__bb_weakspot_self_unit)
		return nil
	end

	scratchpad.aim_at_node = override
	scratchpad.aim_at_node_charged = override
	if _debug_enabled and _debug_enabled() and _debug_log then
		local shooter_unit = self_unit or scratchpad.__bb_weakspot_self_unit
		_debug_log(
			"weakspot_aim:" .. _unit_label(target_unit) .. ":" .. _unit_label(shooter_unit),
			0,
			"weakspot override applied (breed=" .. breed_name .. ", node=" .. override .. ")"
		)
	end
	return override
end

function M.refresh_live_override(target_unit, scratchpad, self_unit)
	if not scratchpad then
		return nil
	end

	local breed = current_breed(target_unit, scratchpad)
	if not requires_live_refresh(breed and breed.name) then
		return nil
	end

	return M.apply_override(target_unit, scratchpad, self_unit)
end

-- Vanilla bots swing at breed.bot_melee_aim_node or j_spine
-- (bt_bot_melee_action.lua:249-262); no breed sets bot_melee_aim_node. A head
-- pin above always aims at the head, a spine pin keeps vanilla, the Bulwark
-- keeps vanilla (its shield covers the front), and other breeds get the head
-- with the head-aim chance when it is a full weakspot. Chosen once per target.
local function choose_melee_node(target_unit)
	local breed = resolve_breed(target_unit)
	local breed_name = breed and breed.name
	if not breed_name or breed_name == BULWARK_BREED_NAME then
		return false
	end

	local pin = BREED_WEAKSPOT_OVERRIDE[breed_name]
	local head = pin == HEAD_NODE or (pin == nil and roll_head(breed, "melee"))

	return head and Unit.has_node(target_unit, HEAD_NODE) and HEAD_NODE or false
end

function M.apply_melee_aim(unit, scratchpad)
	local target_unit = scratchpad.perception_component.target_enemy
	if scratchpad.__bb_melee_aim_target ~= target_unit then
		local node = choose_melee_node(target_unit)
		scratchpad.__bb_melee_aim_target = target_unit
		scratchpad.__bb_melee_aim_node = node
		if node and _debug_enabled() then
			_debug_log(
				"melee_head_aim:" .. _unit_label(unit),
				0,
				"melee head aim (target=" .. _unit_label(target_unit) .. ", bot=" .. _unit_label(unit) .. ")"
			)
		end
	end

	local node = scratchpad.__bb_melee_aim_node
	if node then
		scratchpad.bot_unit_input:set_aim_position(Unit.world_position(target_unit, Unit.node(target_unit, node)))
	end
end

local MELEE_SENTINEL = "__bb_weakspot_aim_melee_installed"

-- Called from the consolidated bt_bot_melee_action hook_require in BetterBots.lua (#67).
-- _update_melee aims at the spine, then returns true when the target is dead
-- (bt_bot_melee_action.lua:111-130, 203); the head aim overrides that aim position.
function M.install_melee_hooks(BtBotMeleeAction)
	if not BtBotMeleeAction or rawget(BtBotMeleeAction, MELEE_SENTINEL) == M then
		return
	end
	BtBotMeleeAction[MELEE_SENTINEL] = M

	_mod:hook(BtBotMeleeAction, "_update_melee", function(func, self, unit, scratchpad, action_data, t)
		local done, evaluate = func(self, unit, scratchpad, action_data, t)
		if not done and _is_melee_enabled() then
			M.apply_melee_aim(unit, scratchpad)
		end

		return done, evaluate
	end)
end

local SENTINEL = "__bb_weakspot_aim_installed"

-- This module only patches the class it is handed. It deliberately does not
-- own any `hook_require` registration because the mod bootstrap consolidates
-- shared hook targets and rejects duplicate path ownership.
function M.install_on_shoot_action(BtBotShootAction)
	if not _mod or not BtBotShootAction then
		return
	end
	if rawget(BtBotShootAction, SENTINEL) == M then
		return
	end
	BtBotShootAction[SENTINEL] = M

	_mod:hook_safe(BtBotShootAction, "_set_new_aim_target", function(_self, _t, target_unit, scratchpad, _action_data)
		M.apply_override(target_unit, scratchpad, scratchpad and scratchpad.__bb_weakspot_self_unit or nil)
	end)
	_mod:hook(
		BtBotShootAction,
		"_aim_position",
		function(func, self, self_unit, scratchpad, action_data, dt, current_position, current_rotation, target_unit)
			M.refresh_live_override(target_unit, scratchpad, self_unit)

			return func(self, self_unit, scratchpad, action_data, dt, current_position, current_rotation, target_unit)
		end
	)
end

return M

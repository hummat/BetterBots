-- melee_attack_choice.lua — replace vanilla melee attack scoring so bots stop
-- over-valuing wide heavies into unarmored horde trash.
local M = {}

local _mod
local _debug_log
local _unit_label
local _debug_enabled
local _fixed_time = function()
	return 0
end
local _armored_type
local _super_armor_type
local _armor
local _is_enabled
local _shared_rules
local _logged_choice_keys = {}
local _logged_missing_special_action_meta = {}
local _logged_defend_suppression_keys = {}
local _logged_special_pace_keys = {}
local _last_direct_special_t_by_unit = setmetatable({}, { __mode = "k" })
local _direct_special_meta = setmetatable({}, { __mode = "k" })
local _direct_special_template_names = {}
local _melee_horde_light_bias
local _warp_weapon_peril_threshold
local _is_extended_specials_enabled
local _is_parry_specials_enabled
local _weapon_charge_templates
local WEAPON_CHARGE_TEMPLATES_PATH = "scripts/settings/equipment/weapon_handling_templates/weapon_charge_templates"
local DEFAULT_WARP_WEAPON_PERIL_THRESHOLD = 0.99
local MELEE_HOOK_PATCH_SENTINEL = "__bb_melee_attack_choice_installed"

local DEFAULT_MAXIMAL_MELEE_RANGE = 2.5
local DIRECT_SPECIAL_REUSE_DELAY_S = 6
local FORCE_SWORD_2H_MIN_CHARGES = 10
local FORCE_SWORD_2H_MIN_ENEMIES = 4
-- Sister blesses buff for 40 s but hold the Sister in a 2 s uninterruptible action
-- (combatsword_p4_m1.lua:1456-1472, combatsword_shield_p1_m1.lua:1394-1408), so they open
-- a real fight: a priority target or this many enemies close by.
local SISTER_BLESS_MIN_ENEMIES = 3
local CROWD_SPECIAL_MIN_ENEMIES = 3
local HIGH_HEALTH_BREEDS = {
	-- Approximate "worth folding the latrine shovel for" table, sourced from
	-- docs/knowledge/enemy-stats.md (Damnation/Auric HP). Keep this intentionally
	-- narrow: only breeds that clearly sit above ordinary elite/special health.
	cultist_mutant = true,
	chaos_ogryn_gunner = true,
	chaos_ogryn_bulwark = true,
	chaos_ogryn_executor = true,
	renegade_executor = true,
}
local DEFAULT_ATTACK_META_DATA = {
	light_attack = {
		arc = 0,
		penetrating = false,
		max_range = DEFAULT_MAXIMAL_MELEE_RANGE,
		action_inputs = {
			{
				action_input = "start_attack",
				timing = 0,
			},
			{
				action_input = "light_attack",
				timing = 0,
			},
		},
	},
}

local function normalize_attack_meta_data(attack_meta_data)
	if type(attack_meta_data) ~= "table" then
		return nil
	end

	local action_inputs = attack_meta_data.action_inputs
	if type(action_inputs) ~= "table" or type(action_inputs[1]) ~= "table" or action_inputs[1].action_input == nil then
		return nil
	end

	if attack_meta_data.arc == nil then
		attack_meta_data.arc = 0
	end
	if attack_meta_data.penetrating == nil then
		attack_meta_data.penetrating = false
	end
	if attack_meta_data.no_damage == nil then
		attack_meta_data.no_damage = false
	end
	if attack_meta_data.max_range == nil then
		attack_meta_data.max_range = DEFAULT_MAXIMAL_MELEE_RANGE
	end

	return attack_meta_data
end

-- Vanilla `_choose_attack` reads `attack_meta_data.arc` numerically for every
-- `pairs` entry, so a string field (a ranged template's `unaim_action_name`) or
-- an arc-less table crashes it outright with `attempt to compare number with
-- nil` as soon as the bot is outnumbered (#116). Returns a scoreable subset
-- when the live metadata would crash vanilla, or nil when it is already safe.
local function _vanilla_safe_attack_meta_data(weapon_meta_data)
	if type(weapon_meta_data) ~= "table" then
		return nil
	end

	local needs_sanitizing = false
	for _, attack_meta_data in pairs(weapon_meta_data) do
		if type(attack_meta_data) ~= "table" or type(attack_meta_data.arc) ~= "number" then
			needs_sanitizing = true
			break
		end
	end

	if not needs_sanitizing then
		return nil
	end

	local sanitized = {}
	for attack_input, attack_meta_data in pairs(weapon_meta_data) do
		if normalize_attack_meta_data(attack_meta_data) then
			sanitized[attack_input] = attack_meta_data
		end
	end

	return sanitized
end

local function _is_armored_bucket(target_armor, armored_type, super_armor_type)
	return target_armor == armored_type or (super_armor_type ~= nil and target_armor == super_armor_type)
end

local function _score_attack(attack_input, attack_meta_data, target_armor, num_enemies, armored_type, super_armor_type)
	local outnumbered = num_enemies > 1
	local massively_outnumbered = num_enemies > 3
	local armored_bucket = _is_armored_bucket(target_armor, armored_type, super_armor_type)
	local utility = 0
	local arc = attack_meta_data.arc or 0
	local penetrating = not not attack_meta_data.penetrating
	local no_damage = not not attack_meta_data.no_damage

	if outnumbered and arc == 1 then
		utility = utility + 1
	elseif no_damage and massively_outnumbered and arc > 1 then
		utility = utility + 2
	elseif not no_damage and ((outnumbered and arc > 1) or (not outnumbered and arc == 0)) then
		utility = utility + 4
	end

	if not armored_bucket or penetrating then
		utility = utility + 8
	end

	local horde_bias = _melee_horde_light_bias and _melee_horde_light_bias() or 4
	if horde_bias > 0 and outnumbered and not armored_bucket and attack_input == "light_attack" and not no_damage then
		utility = utility + horde_bias
	end

	return utility
end

local function choose_attack_meta_data(weapon_meta_data, target_armor, num_enemies, armored_type, super_armor_type)
	local meta_data = type(weapon_meta_data) == "table" and weapon_meta_data or DEFAULT_ATTACK_META_DATA
	local best_attack_input
	local best_attack_meta_data
	local best_utility = -math.huge

	for attack_input, attack_meta_data in pairs(meta_data) do
		local normalized_attack_meta_data = normalize_attack_meta_data(attack_meta_data)
		if normalized_attack_meta_data then
			local utility = _score_attack(
				attack_input,
				normalized_attack_meta_data,
				target_armor,
				num_enemies,
				armored_type,
				super_armor_type
			)
			local prefer_light_tie = utility == best_utility
				and attack_input == "light_attack"
				and best_attack_input ~= "light_attack"

			if best_utility < utility or prefer_light_tie then
				best_attack_input = attack_input
				best_attack_meta_data = normalized_attack_meta_data
				best_utility = utility
			end
		end
	end

	return best_attack_meta_data or DEFAULT_ATTACK_META_DATA.light_attack
end

local function _enemy_bucket(num_enemies)
	if num_enemies > 3 then
		return "horde"
	end
	if num_enemies > 1 then
		return "pack"
	end
	return "solo"
end

local function _chosen_attack_input(weapon_meta_data, chosen_attack_meta_data)
	local meta_data = type(weapon_meta_data) == "table" and weapon_meta_data or DEFAULT_ATTACK_META_DATA

	for attack_input, attack_meta_data in pairs(meta_data) do
		if attack_meta_data == chosen_attack_meta_data then
			return attack_input
		end
	end

	return "unknown"
end

local SPECIAL_WEAPON_POLICIES = {
	{
		family = "powersword_1h",
		prefixes = {
			"powersword_p1_",
			"powersword_p2_",
		},
		action_kinds = {
			activate_special = true,
			toggle_special_with_block = true,
		},
	},
	{
		family = "powersword_2h",
		prefixes = {
			"powersword_2h_",
		},
		action_kinds = {
			toggle_special = true,
			toggle_special_with_block = true,
		},
	},
	{
		family = "forcesword_1h",
		prefixes = {
			"forcesword_p1_",
		},
		action_kinds = {
			activate_special = true,
		},
	},
	{
		family = "forcesword_2h",
		prefixes = {
			"forcesword_2h_",
		},
		action_kinds = {
			activate_special = true,
		},
	},
	{
		family = "thunderhammer",
		prefixes = {
			"thunderhammer_",
		},
		action_kinds = {
			activate_special = true,
		},
	},
	{
		-- chainsword_2h_p2_m1 action_special_start_1 is a windup that revs the chain
		-- (activate_special_during_windup) and releases into action_special_1 through
		-- light_attack_special after 0.8 s (chainsword_2h_p2_m1.lua:1302-1390). It has
		-- no start_attack chain, so the special replaces the attack.
		family = "chainsword_2h_rip",
		extended = true,
		prefixes = {
			"chainsword_2h_p2_",
		},
		action_kinds = {
			windup = true,
		},
		followup_input = "light_attack_special",
	},
	{
		family = "chain",
		prefixes = {
			"chainaxe_",
			"chainsword_",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		family = "combat_axe_special",
		prefixes = {
			"combataxe_p1_",
			"combataxe_p2_",
			"combataxe_p3_m1",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "combat_sword_special",
		prefixes = {
			"combatsword_p2_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "combat_knife_jab",
		prefixes = {
			"combatknife_p1_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "ogryn_latrine_shovel",
		prefixes = {
			"ogryn_club_p1_m2",
			"ogryn_club_p1_m3",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		family = "ogryn_club_uppercut",
		prefixes = {
			"ogryn_club_p1_m1",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "ogryn_club_fist",
		prefixes = {
			"ogryn_club_p2_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "ogryn_pickaxe",
		prefixes = {
			"ogryn_pickaxe_2h_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "ogryn_combatblade_uppercut",
		prefixes = {
			"ogryn_combatblade_p1_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "powermaul",
		prefixes = {
			"powermaul_p1_",
			"powermaul_p2_",
			"powermaul_2h_",
		},
		action_kinds = {
			activate_special = true,
			sweep = true,
		},
	},
	{
		family = "ogryn_powermaul",
		prefixes = {
			"ogryn_powermaul_p1_",
		},
		action_kinds = {
			activate_special = true,
		},
	},
	{
		-- Faith-paid blesses: Novitiate Blade action_special_bless (melee power,
		-- combatsword_p4_m1.lua:1456-1532) and Blade and Shield action_bless (block cost,
		-- combatsword_shield_p1_m1.lua:1394-1463, _m2.lua:1310-1379). combatsword_p4_m2's
		-- special is a sweep stab with no faith cost (combatsword_p4_m2.lua:1287-1376).
		family = "sister_bless",
		prefixes = {
			"combatsword_p4_m1",
			"combatsword_shield_p1_",
		},
		action_kinds = {
			block = true,
		},
	},
	-- #33 extended families, gated by enable_extended_weapon_specials.
	{
		-- action_attack_special stab sweep, start_attack chain 0.45 (combatsword_p4_m2.lua:1287-1376).
		family = "sister_sword_stab",
		extended = true,
		prefixes = {
			"combatsword_p4_m2",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		-- action_special_jab sweep, start_attack chain 0.32 (transonic_knife_p1_m1.lua:897-973).
		family = "transonic_knife_jab",
		extended = true,
		prefixes = {
			"transonic_knife_p1_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		-- Shovel fold toggle (WeaponSpecialShovels), start_attack chain 0.5 into the
		-- folded special moveset (combataxe_p3_m2.lua:1407-1436, :1454-1466).
		family = "combat_shovel_fold",
		extended = true,
		prefixes = {
			"combataxe_p3_m2",
			"combataxe_p3_m3",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		-- Sticky stance toggle (WeaponSpecialActivateToggle), start_attack chain 0.5
		-- into the crowbar special profiles (crowbar_p1_m1.lua:1438-1471, :1851-1866).
		family = "crowbar_stance",
		extended = true,
		prefixes = {
			"crowbar_p1_",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		-- Charge-gated power toggle, special-active profiles and start_attack chain
		-- 0.65 (powermaul_p3_m1.lua:279, :1582-1654).
		family = "powermaul_charged",
		extended = true,
		prefixes = {
			"powermaul_p3_",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		-- weapon_shout sphere 2-6 m with a damage profile (weapon_shout_templates.lua:30-41),
		-- start_attack chain 0.55 (maul_2h_p1_m1.lua:1499-1591).
		family = "maul_2h_shout",
		extended = true,
		prefixes = {
			"maul_2h_p1_",
		},
		action_kinds = {
			weapon_shout = true,
		},
	},
	{
		-- block_windup (blocks unblockables) released by special_action_release after
		-- 0.4 s into a cone shout bash (powermaul_shield_p1_m1.lua:1194-1300,
		-- weapon_shout_templates.lua:6-17). No start_attack chain.
		family = "powermaul_shield_bash",
		extended = true,
		prefixes = {
			"powermaul_shield_p1_",
		},
		action_kinds = {
			block_windup = true,
		},
		followup_input = "special_action_release",
	},
	{
		-- Alternate special moveset: start_attack_special windup into the special
		-- heavy through heavy_attack_special after 0.8 s (powersword_p3_m1.lua:1631-1660
		-- powers the blade during the windup; ogryn_hammer_2h_p1_m1.lua:1328-1360,
		-- action_heavy_1_special :1383).
		family = "special_heavy_moveset",
		extended = true,
		prefixes = {
			"powersword_p3_",
			"ogryn_hammer_2h_",
		},
		start_input = "start_attack_special",
		action_kinds = {
			windup = true,
		},
		followup_input = "heavy_attack_special",
	},
	{
		-- weapon_throw of a charge-paid knife; the action condition checks the
		-- charges (dual_shivs_p1_m1.lua:1115-1176). Only block chains after it.
		family = "dual_shivs_throw",
		extended = true,
		prefixes = {
			"dual_shivs_p1_",
		},
		action_kinds = {
			weapon_throw = true,
		},
	},
}

local DIRECT_SPECIAL_KINDS = {
	sweep = true,
	windup = true,
	weapon_shout = true,
	block_windup = true,
	weapon_throw = true,
}

local function _starts_with(value, prefix)
	return type(value) == "string" and string.sub(value, 1, #prefix) == prefix
end

local function _resolve_special_weapon_policy_by_name(weapon_name)
	for i = 1, #SPECIAL_WEAPON_POLICIES do
		local policy = SPECIAL_WEAPON_POLICIES[i]

		for j = 1, #policy.prefixes do
			if _starts_with(weapon_name, policy.prefixes[j]) then
				return policy
			end
		end
	end

	return nil
end

local function _resolve_special_weapon_policy(weapon_template)
	return _resolve_special_weapon_policy_by_name(weapon_template and weapon_template.name or nil)
end

-- An allowed_chain_actions entry is one chain or an array the engine tries in order
-- (action_handler.lua:851-866): the latrine shovel fold, the Novitiate Blade bless and the
-- 2h power sword's sprint special use arrays. Take the latest chain_time: an attack queued
-- before its chain opens can be lost, one queued after it is still taken.
local function _start_attack_chain_time(start_attack)
	if start_attack == nil or start_attack[1] == nil then
		return start_attack and start_attack.chain_time
	end

	local latest
	for i = 1, #start_attack do
		local chain_time = start_attack[i].chain_time
		if chain_time and (latest == nil or chain_time > latest) then
			latest = chain_time
		end
	end

	return latest
end

local function _resolve_special_action_meta(weapon_template)
	local policy = _resolve_special_weapon_policy(weapon_template)

	if not policy then
		return nil
	end

	if policy.extended and not (_is_extended_specials_enabled and _is_extended_specials_enabled()) then
		return nil
	end

	local start_input = policy.start_input or "special_action"
	for action_name, action in pairs(weapon_template.actions or {}) do
		if action.start_input == start_input and policy.action_kinds[action.kind] then
			local allowed_chain_actions = action.allowed_chain_actions or {}
			local start_attack = allowed_chain_actions.start_attack
			local meta = {
				action_input = start_input,
				action_name = action_name,
				chain_time = _start_attack_chain_time(start_attack) or action.activation_time or 0,
				family = policy.family,
				ability_resource_cost = action.ability_resource_cost,
			}

			-- Specials without a start_attack chain replace the attack: the special,
			-- then its release input once that chain opens, or nothing more.
			local followup_input = policy.followup_input
			if followup_input then
				local followup_chain = allowed_chain_actions[followup_input]
				if not followup_chain then
					return nil
				end
				meta.sequence = {
					{ action_input = start_input, timing = 0 },
					{ action_input = followup_input, timing = _start_attack_chain_time(followup_chain) or 0 },
				}
			elseif policy.extended and not start_attack then
				meta.sequence = {
					{ action_input = start_input, timing = 0 },
				}
			end

			if action.kind == "sweep" or (policy.extended and DIRECT_SPECIAL_KINDS[action.kind]) then
				_direct_special_meta[meta] = true
			end

			return meta
		end
	end

	local weapon_name = weapon_template and weapon_template.name or "unknown"
	if _debug_log and _debug_enabled and _debug_enabled() and not _logged_missing_special_action_meta[weapon_name] then
		_logged_missing_special_action_meta[weapon_name] = true
		_debug_log(
			"special_action_meta_missing:" .. weapon_name,
			_fixed_time and _fixed_time() or 0,
			"supported special family missing action metadata (weapon="
				.. tostring(weapon_name)
				.. ", family="
				.. tostring(policy.family)
				.. ")",
			nil,
			"debug"
		)
	end

	return nil
end

local function _is_power_sword_target(scratchpad, target_breed, target_armor)
	local tags = target_breed and target_breed.tags or nil
	local num_nearby = scratchpad and scratchpad.num_enemies_in_proximity or 0

	if target_breed and target_breed.is_boss then
		return true
	end

	if tags and (tags.monster or tags.captain or tags.elite or tags.special) then
		return true
	end

	if _super_armor_type ~= nil and target_armor == _super_armor_type then
		return true
	end

	return num_nearby >= 2 and num_nearby <= 3
end

local function _is_high_health_target(target_breed)
	local tags = target_breed and target_breed.tags or nil

	if target_breed and target_breed.is_boss then
		return true
	end

	if tags and (tags.monster or tags.captain) then
		return true
	end

	local breed_name = target_breed and target_breed.name or nil
	return breed_name ~= nil and HIGH_HEALTH_BREEDS[breed_name] == true or false
end

local function _is_force_sword_1h_target(_scratchpad, target_breed, target_armor)
	local tags = target_breed and target_breed.tags or nil

	if target_breed and target_breed.is_boss then
		return true
	end

	if tags and (tags.elite or tags.special or tags.monster or tags.captain) then
		return true
	end

	return _super_armor_type ~= nil and target_armor == _super_armor_type
end

local function _is_force_sword_2h_target(scratchpad, target_breed, target_armor)
	local inventory_slot_component = scratchpad and scratchpad.inventory_slot_component or nil
	local num_special_charges = inventory_slot_component and inventory_slot_component.num_special_charges or 0
	if num_special_charges < FORCE_SWORD_2H_MIN_CHARGES then
		return false
	end

	if (scratchpad and scratchpad.num_enemies_in_proximity or 0) < FORCE_SWORD_2H_MIN_ENEMIES then
		return false
	end

	if _is_armored_bucket(target_armor, _armored_type, _super_armor_type) then
		return false
	end

	if _is_high_health_target(target_breed) then
		return false
	end

	local tags = target_breed and target_breed.tags or nil

	return not (tags and (tags.elite or tags.special or tags.monster or tags.captain))
end

local function _is_thunder_hammer_target(target_breed, target_armor)
	local tags = target_breed and target_breed.tags or nil

	if target_breed and target_breed.is_boss then
		return true
	end

	if tags and (tags.monster or tags.captain) then
		return true
	end

	if _super_armor_type ~= nil and target_armor == _super_armor_type then
		return true
	end

	return tags and tags.elite and _is_armored_bucket(target_armor, _armored_type, _super_armor_type) or false
end

local function _is_chain_special_target(target_breed, target_armor)
	local tags = target_breed and target_breed.tags or nil

	if target_breed and target_breed.is_boss then
		return true
	end

	if tags and (tags.monster or tags.captain) then
		return true
	end

	if _super_armor_type ~= nil and target_armor == _super_armor_type then
		return true
	end

	return tags and tags.elite and _is_armored_bucket(target_armor, _armored_type, _super_armor_type) or false
end

local function _is_ogryn_latrine_shovel_target(target_breed, target_armor)
	return _is_high_health_target(target_breed) or _is_armored_bucket(target_armor, _armored_type, _super_armor_type)
end

local function _is_ogryn_club_uppercut_target(target_breed, target_armor)
	return _is_high_health_target(target_breed) or _is_armored_bucket(target_armor, _armored_type, _super_armor_type)
end

local function _is_direct_melee_special_target(target_breed, target_armor)
	return _is_high_health_target(target_breed) or _is_armored_bucket(target_armor, _armored_type, _super_armor_type)
end

local function _is_powermaul_target(target_breed, target_armor)
	return _is_high_health_target(target_breed) or _is_armored_bucket(target_armor, _armored_type, _super_armor_type)
end

local function _is_ogryn_latrine_shovel_heavy_target(target_breed, target_armor)
	if _super_armor_type ~= nil and target_armor == _super_armor_type then
		return true
	end

	return _is_high_health_target(target_breed) and _is_armored_bucket(target_armor, _armored_type, _super_armor_type)
end

-- Area staggers (maul shout sphere, shield cone) pay off against a crowd or an
-- elite/special in front; monsters and bosses shrug off the stagger, so they
-- count only through the crowd size.
local function _is_crowd_special_target(scratchpad, target_breed)
	if (scratchpad and scratchpad.num_enemies_in_proximity or 0) >= CROWD_SPECIAL_MIN_ENEMIES then
		return true
	end

	local tags = target_breed and target_breed.tags or nil
	if not tags or target_breed.is_boss or tags.monster then
		return false
	end

	return (tags.elite or tags.special) == true
end

-- Thrown knives spend special charges, so keep them for specials and elites.
local function _is_throw_special_target(target_breed)
	local tags = target_breed and target_breed.tags or nil
	if not tags or target_breed.is_boss or tags.monster then
		return false
	end

	return (tags.special or tags.elite) == true
end

local function _is_sister_bless_target(scratchpad, target_breed)
	local tags = target_breed and target_breed.tags or nil

	if target_breed and target_breed.is_boss then
		return true
	end

	if tags and (tags.elite or tags.special or tags.monster or tags.captain) then
		return true
	end

	return (scratchpad and scratchpad.num_enemies_in_proximity or 0) >= SISTER_BLESS_MIN_ENEMIES
end

local function _is_priority_special_target(special_action_meta, scratchpad, target_breed, target_armor)
	if not special_action_meta then
		return false
	end

	if special_action_meta.family == "powersword_1h" or special_action_meta.family == "powersword_2h" then
		return _is_power_sword_target(scratchpad, target_breed, target_armor)
	end

	if special_action_meta.family == "forcesword_1h" then
		return _is_force_sword_1h_target(scratchpad, target_breed, target_armor)
	end

	if special_action_meta.family == "forcesword_2h" then
		return _is_force_sword_2h_target(scratchpad, target_breed, target_armor)
	end

	if special_action_meta.family == "thunderhammer" then
		return _is_thunder_hammer_target(target_breed, target_armor)
	end

	if special_action_meta.family == "chain" then
		return _is_chain_special_target(target_breed, target_armor)
	end

	if
		special_action_meta.family == "combat_axe_special"
		or special_action_meta.family == "combat_sword_special"
		or special_action_meta.family == "combat_knife_jab"
	then
		return _is_direct_melee_special_target(target_breed, target_armor)
	end

	if special_action_meta.family == "ogryn_latrine_shovel" then
		return _is_ogryn_latrine_shovel_target(target_breed, target_armor)
	end

	if special_action_meta.family == "ogryn_club_uppercut" then
		return _is_ogryn_club_uppercut_target(target_breed, target_armor)
	end

	if
		special_action_meta.family == "ogryn_club_fist"
		or special_action_meta.family == "ogryn_pickaxe"
		or special_action_meta.family == "ogryn_combatblade_uppercut"
	then
		return _is_direct_melee_special_target(target_breed, target_armor)
	end

	if special_action_meta.family == "powermaul" or special_action_meta.family == "ogryn_powermaul" then
		return _is_powermaul_target(target_breed, target_armor)
	end

	if special_action_meta.family == "sister_bless" then
		return _is_sister_bless_target(scratchpad, target_breed)
	end

	if
		special_action_meta.family == "sister_sword_stab"
		or special_action_meta.family == "transonic_knife_jab"
		or special_action_meta.family == "crowbar_stance"
	then
		return _is_direct_melee_special_target(target_breed, target_armor)
	end

	if special_action_meta.family == "combat_shovel_fold" then
		return _is_ogryn_latrine_shovel_target(target_breed, target_armor)
	end

	if special_action_meta.family == "powermaul_charged" then
		return _is_powermaul_target(target_breed, target_armor)
	end

	if special_action_meta.family == "chainsword_2h_rip" then
		return _is_chain_special_target(target_breed, target_armor)
	end

	if special_action_meta.family == "maul_2h_shout" or special_action_meta.family == "powermaul_shield_bash" then
		return _is_crowd_special_target(scratchpad, target_breed)
	end

	if special_action_meta.family == "dual_shivs_throw" then
		return _is_throw_special_target(target_breed)
	end

	if special_action_meta.family == "special_heavy_moveset" then
		return _is_chain_special_target(target_breed, target_armor)
	end

	return false
end

local function _attack_meta_for_input(weapon_meta_data, attack_input)
	if type(weapon_meta_data) ~= "table" then
		return nil
	end

	local attack_meta_data = weapon_meta_data[attack_input]
	return normalize_attack_meta_data(attack_meta_data)
end

local function _can_activate_special(scratchpad)
	local weapon_extension = scratchpad and scratchpad.weapon_extension or nil

	if not weapon_extension or not weapon_extension.action_input_is_currently_valid then
		return false
	end

	local special_action_meta = scratchpad.special_action_meta
	local action_input = special_action_meta and special_action_meta.action_input or "special_action"

	return weapon_extension:action_input_is_currently_valid("weapon_action", action_input, nil, _fixed_time())
end

local function _is_direct_special_meta(special_action_meta)
	return special_action_meta
		and (_direct_special_meta[special_action_meta] or special_action_meta.is_direct_attack) == true
end

local function _mark_direct_special_template(scratchpad, special_action_meta)
	if not _is_direct_special_meta(special_action_meta) then
		return
	end

	local weapon_template = scratchpad and scratchpad.weapon_template or nil
	if weapon_template and weapon_template.name then
		_direct_special_template_names[weapon_template.name] = true
	end
end

-- Force sword specials pay peril on activation (WeaponSpecialWarpChargedAttacks
-- .on_special_activation -> WarpCharge.increase_immediate with the activate
-- action's charge template). Skip the prelude when the worst-case (basic-stat)
-- cost would carry peril to the warp stop line: a saturated bot loses its
-- talent block/damage conversion (capped at 0.97) and the next payment overloads.
local function _special_warp_cost(scratchpad, special_action_meta)
	local actions = scratchpad.weapon_template and scratchpad.weapon_template.actions or nil
	local action = actions and special_action_meta.action_name and actions[special_action_meta.action_name] or nil
	local charge_template_name = action and action.charge_template or nil
	if not charge_template_name then
		return nil
	end

	if _weapon_charge_templates == nil then
		local ok, templates = pcall(require, WEAPON_CHARGE_TEMPLATES_PATH)
		_weapon_charge_templates = ok and templates or false
	end

	local charge_template = _weapon_charge_templates and _weapon_charge_templates[charge_template_name] or nil
	local cost = charge_template and charge_template.warp_charge_percent or nil
	if type(cost) == "table" then
		cost = cost.lerp_basic
	end

	return type(cost) == "number" and cost or nil
end

local function _special_would_saturate_peril(scratchpad, special_action_meta)
	local cost = _special_warp_cost(scratchpad, special_action_meta)
	local unit = scratchpad.bb_unit
	if not cost or cost <= 0 or not unit then
		return false
	end

	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	local warp_charge = unit_data_extension and unit_data_extension:read_component("warp_charge") or nil
	local peril = warp_charge and warp_charge.current_percentage or 0
	local threshold = _warp_weapon_peril_threshold and _warp_weapon_peril_threshold()
		or DEFAULT_WARP_WEAPON_PERIL_THRESHOLD

	if peril + cost < threshold then
		return false
	end

	if _debug_log and _debug_enabled and _debug_enabled() then
		local label = _unit_label(unit)
		_debug_log(
			"melee_special_peril_skip:" .. label,
			_fixed_time(),
			string.format(
				"skipped %s prelude for %s (peril=%.0f%%, cost=%.0f%%, stop=%.0f%%)",
				tostring(special_action_meta.action_input),
				label,
				peril * 100,
				cost * 100,
				threshold * 100
			)
		)
	end

	return true
end

local function _direct_special_on_cooldown(scratchpad, special_action_meta)
	local unit = scratchpad and scratchpad.bb_unit or nil
	local family = special_action_meta and special_action_meta.family or nil
	if not (unit and family and _is_direct_special_meta(special_action_meta)) then
		return false
	end

	local last_t = _last_direct_special_t_by_unit[unit]
	local fixed_t = _fixed_time and _fixed_time() or 0
	if not last_t or fixed_t - last_t >= DIRECT_SPECIAL_REUSE_DELAY_S then
		return false
	end

	if _debug_log and _debug_enabled and _debug_enabled() then
		local key = _unit_label(unit) .. ":" .. tostring(family)
		if not _logged_special_pace_keys[key] then
			_logged_special_pace_keys[key] = true
			_debug_log(
				"melee_special_paced:" .. key,
				fixed_t,
				"melee direct special paced (family="
					.. tostring(family)
					.. ", elapsed="
					.. tostring(fixed_t - last_t)
					.. ", cooldown="
					.. tostring(DIRECT_SPECIAL_REUSE_DELAY_S)
					.. ")"
			)
		end
	end

	return true
end

local function _prepend_special_action(chosen_attack_meta_data, special_action_meta)
	local action_inputs = chosen_attack_meta_data and chosen_attack_meta_data.action_inputs or nil

	if
		type(action_inputs) ~= "table"
		or type(action_inputs[1]) ~= "table"
		or action_inputs[1].action_input ~= "start_attack"
	then
		return chosen_attack_meta_data
	end

	local wrapped = {}
	for key, value in pairs(chosen_attack_meta_data) do
		wrapped[key] = value
	end

	local wrapped_action_inputs = {
		{
			action_input = special_action_meta.action_input,
			timing = 0,
		},
	}

	for i = 1, #action_inputs do
		local source = action_inputs[i]
		local copy = {}

		for key, value in pairs(source) do
			copy[key] = value
		end

		if i == 1 then
			copy.timing = special_action_meta.chain_time or 0
		end

		wrapped_action_inputs[#wrapped_action_inputs + 1] = copy
	end

	wrapped.action_inputs = wrapped_action_inputs

	return wrapped
end

-- Keeps range and scoring fields of the chosen attack (vanilla uses max_range for
-- the melee range check, bt_bot_melee_action.lua:323-335) but swaps its inputs.
local function _replace_with_special_sequence(chosen_attack_meta_data, sequence)
	if type(chosen_attack_meta_data) ~= "table" then
		return chosen_attack_meta_data
	end

	local wrapped = {}
	for key, value in pairs(chosen_attack_meta_data) do
		wrapped[key] = value
	end
	wrapped.action_inputs = sequence

	return wrapped
end

local function _maybe_wrap_special_attack(target_breed, target_armor, scratchpad, chosen_attack_meta_data)
	local special_action_meta = scratchpad and scratchpad.special_action_meta or nil
	local inventory_slot_component = scratchpad and scratchpad.inventory_slot_component or nil

	if
		not special_action_meta
		or not inventory_slot_component
		or inventory_slot_component.special_active
		or not _is_priority_special_target(special_action_meta, scratchpad, target_breed, target_armor)
		or _direct_special_on_cooldown(scratchpad, special_action_meta)
		or not _can_activate_special(scratchpad)
		or _special_would_saturate_peril(scratchpad, special_action_meta)
	then
		return chosen_attack_meta_data, false
	end

	local faith_cost = special_action_meta.ability_resource_cost
	local unit = scratchpad.bb_unit
	local faith_allowed, faith, faith_reserve, faith_consumption
	if faith_cost then
		faith_allowed, faith, faith_reserve, faith_consumption =
			_shared_rules.faith_after_cost_keeps_reserve(ScriptUnit.has_extension(unit, "ability_system"), faith_cost)
		if not faith_allowed then
			return chosen_attack_meta_data, false
		end
	end

	_mark_direct_special_template(scratchpad, special_action_meta)

	local wrapped
	if special_action_meta.sequence then
		wrapped = _replace_with_special_sequence(chosen_attack_meta_data, special_action_meta.sequence)
	else
		wrapped = _prepend_special_action(chosen_attack_meta_data, special_action_meta)
	end

	if faith_cost and wrapped ~= chosen_attack_meta_data and _debug_log and _debug_enabled and _debug_enabled() then
		local label = _unit_label(unit)
		_debug_log(
			"melee_bless:" .. tostring(special_action_meta.family) .. ":" .. label,
			_fixed_time(),
			string.format(
				"queued %s %s for %s (faith=%.0f, cost=%.0f, reserve=%.0f)",
				tostring(special_action_meta.family),
				tostring(special_action_meta.action_name),
				label,
				faith,
				faith_consumption,
				faith_reserve
			)
		)
	end

	return wrapped, true
end

local function _armor_api()
	if _armor then
		return _armor
	end

	local global_armor = rawget(_G, "Armor")
	if global_armor then
		_armor = global_armor
		return _armor
	end

	local ok, armor = pcall(require, "scripts/utilities/attack/armor")
	if ok then
		_armor = armor
	elseif _mod and _mod.warning then
		_mod:warning("BetterBots: melee attack-choice disabled; failed to load scripts/utilities/attack/armor")
	end

	return _armor
end

local function _target_breed(target_unit)
	local unit_data_extension = target_unit
			and ScriptUnit
			and ScriptUnit.has_extension
			and ScriptUnit.has_extension(target_unit, "unit_data_system")
		or nil

	return unit_data_extension and unit_data_extension.breed and unit_data_extension:breed() or nil
end

local function _num_melee_attackers(scratchpad)
	local attack_intensity_extension = scratchpad and scratchpad.attack_intensity_extension or nil
	if not attack_intensity_extension or not attack_intensity_extension.num_melee_attackers then
		return nil
	end

	local ok, attackers = pcall(attack_intensity_extension.num_melee_attackers, attack_intensity_extension)
	return ok and attackers or nil
end

local function _target_is_attacking_me(self, unit, target_unit)
	if not (self and self._is_attacking_me) then
		return false
	end

	local ok, attacking = pcall(self._is_attacking_me, self, unit, target_unit)
	return ok and attacking == true or false
end

local function _is_commit_defend_suppression_target(target_breed, target_armor)
	local tags = target_breed and target_breed.tags or nil
	if target_breed and target_breed.is_boss or tags and (tags.monster or tags.captain) then
		return false
	end

	if _super_armor_type ~= nil and target_armor == _super_armor_type then
		return true
	end

	local armored_bucket = _is_armored_bucket(target_armor, _armored_type, _super_armor_type)
	if tags and (tags.elite or tags.special) and armored_bucket then
		return true
	end

	return _is_high_health_target(target_breed)
end

-- An attacker whose breed cannot be read counts as high-threat so the block stays.
local function _is_high_threat_attacker(breed)
	if not breed or breed.is_boss then
		return true
	end

	local tags = breed.tags
	return tags ~= nil and (tags.elite or tags.special or tags.monster or tags.captain) == true
end

-- Vanilla _should_defend (bt_bot_melee_action.lua:388-396) blocks while any
-- minion is mid-melee-attack on the bot (bt_melee_attack_action.lua:402,524).
-- Committing to the target is only safe when every counted attacker is found
-- in the bot's proximity list (bot_perception_extension.lua:99, the same list
-- vanilla counts into num_enemies_in_proximity) and none of them is a breed
-- whose swing must be blocked. Unidentified attackers keep the block.
local function _other_attackers_allow_commit(self, unit, target_unit, scratchpad, attackers)
	local perception_extension = scratchpad and scratchpad.perception_extension or nil
	if not (perception_extension and perception_extension.enemies_in_proximity) then
		return false
	end

	local enemies, num_enemies = perception_extension:enemies_in_proximity()
	if not enemies then
		return false
	end

	local identified = 0
	for i = 1, num_enemies or 0 do
		local enemy_unit = enemies[i]
		if enemy_unit ~= target_unit and _target_is_attacking_me(self, unit, enemy_unit) then
			local attacker_breed = _target_breed(enemy_unit)
			if _is_high_threat_attacker(attacker_breed) then
				if _debug_enabled and _debug_enabled() and _debug_log then
					_debug_log(
						"melee_defend_kept_threat:" .. _unit_label(unit),
						_fixed_time(),
						"melee defend kept for high-threat attacker (attacker="
							.. tostring(attacker_breed and attacker_breed.name)
							.. ", target="
							.. _unit_label(target_unit)
							.. ")"
					)
				end

				return false
			end

			identified = identified + 1
		end
	end

	return identified >= attackers
end

local function _log_defend_suppressed(unit, target_unit, scratchpad, target_breed, attackers, nearby)
	if not (_debug_log and _debug_enabled and _debug_enabled()) then
		return
	end

	local weapon_template = scratchpad and scratchpad.weapon_template or nil
	local weapon_name = tostring(weapon_template and (weapon_template.name or weapon_template.display_name) or "weapon")
	local breed_name = tostring(target_breed and target_breed.name or "unknown")
	local key = _unit_label(unit)
		.. ":"
		.. _unit_label(target_unit)
		.. ":"
		.. tostring(attackers)
		.. ":"
		.. tostring(nearby)
		.. ":"
		.. weapon_name

	if _logged_defend_suppression_keys[key] then
		return
	end
	_logged_defend_suppression_keys[key] = true

	_debug_log(
		"melee_defend_suppressed:" .. key,
		_fixed_time(),
		"melee defend suppressed for attack commit (target="
			.. breed_name
			.. ", attackers="
			.. tostring(attackers)
			.. ", nearby="
			.. tostring(nearby)
			.. ", weapon="
			.. weapon_name
			.. ")"
	)
end

local function should_suppress_defend(self, unit, target_unit, scratchpad, target_breed_override)
	if _is_enabled and not _is_enabled() then
		return false
	end

	local attackers = _num_melee_attackers(scratchpad)
	if not attackers or attackers <= 0 or attackers > 2 then
		return false
	end

	local nearby = scratchpad and scratchpad.num_enemies_in_proximity or attackers
	if nearby > 3 then
		return false
	end

	local target_breed = target_breed_override or _target_breed(target_unit)
	local armor = _armor_api()
	local target_armor = armor and armor.armor_type(target_unit, target_breed) or nil
	if not _is_commit_defend_suppression_target(target_breed, target_armor) then
		return false
	end

	if _target_is_attacking_me(self, unit, target_unit) then
		return false
	end

	if not _other_attackers_allow_commit(self, unit, target_unit, scratchpad, attackers) then
		return false
	end

	_log_defend_suppressed(unit, target_unit, scratchpad, target_breed, attackers, nearby)

	return true
end

-- #33 defense specials. Both kinds block unblockable attacks (block.lua:120):
--   parry: special_action into a kind=block parry_block action (1.5 s) that
--     ripostes through the `parry` input once it blocks (running_action_state
--     has_blocked; combatsword_p1_m1.lua:966-1011, combatsword_p3_m1.lua:1014,
--     transonic_sword_p1_m1.lua:972) and costs at most 2 stamina on a perfect
--     block (block.lua:180-185). It ends on its own, so the bot re-blocks after.
--   slab_brace: special_action_hold into a held kind=block block_goes_brrr pose
--     released by special_action_release, blocking at zero stamina cost
--     (ogryn_powermaul_slabshield_p1_m1.lua:1224-1273, block.lua:191-193).
local function _resolve_defense_special(weapon_template)
	local actions = weapon_template and weapon_template.actions or nil
	if not actions then
		return nil
	end

	local defense
	for action_name, action in pairs(actions) do
		if action.kind == "block" and action.start_input == "special_action" and action.parry_block then
			defense = defense or { family = "parry", start_input = "special_action", action_names = {} }
			defense.action_names[action_name] = true
			local parry_chain = action.allowed_chain_actions and action.allowed_chain_actions.parry or nil
			if parry_chain and parry_chain.action_name then
				defense.action_names[parry_chain.action_name] = true
			end
		elseif
			action.kind == "block"
			and action.start_input == "special_action_hold"
			and action.block_goes_brrr
			and action.stop_input
		then
			defense = {
				family = "slab_brace",
				start_input = "special_action_hold",
				stop_input = action.stop_input,
				action_names = { [action_name] = true },
			}
		end
	end

	return defense
end

local function _parry_specials_enabled()
	return (not _is_enabled or _is_enabled()) and _is_parry_specials_enabled ~= nil and _is_parry_specials_enabled()
end

local function _is_dangerous_breed(breed)
	local tags = breed and breed.tags or nil

	return breed ~= nil and (breed.is_boss or (tags and (tags.elite or tags.special or tags.monster or tags.captain)))
		or false
end

-- timed_dodge.lua leaves a swing to the defense special when the bot would answer it with one.
function M.defense_special_covers(weapon_template, attacker_breed)
	return _is_dangerous_breed(attacker_breed)
		and _parry_specials_enabled()
		and _resolve_defense_special(weapon_template) ~= nil
end

-- The special replaces the block only when a dangerous swing is coming: an
-- elite, special, monster, captain or boss in the proximity list that is
-- mid-attack on the bot (same sources as _other_attackers_allow_commit).
local function _dangerous_attacker(self, unit, scratchpad)
	local perception_extension = scratchpad and scratchpad.perception_extension or nil
	if not (perception_extension and perception_extension.enemies_in_proximity) then
		return nil
	end

	local enemies, num_enemies = perception_extension:enemies_in_proximity()
	for i = 1, num_enemies or 0 do
		local enemy_unit = enemies[i]
		if _target_is_attacking_me(self, unit, enemy_unit) then
			local breed = _target_breed(enemy_unit)
			if _is_dangerous_breed(breed) then
				return breed
			end
		end
	end

	return nil
end

local function _current_weapon_action_name(unit)
	local unit_data_extension = unit and ScriptUnit.has_extension(unit, "unit_data_system") or nil
	local weapon_action_component = unit_data_extension and unit_data_extension:read_component("weapon_action") or nil

	return weapon_action_component and weapon_action_component.current_action_name or nil
end

local function try_start_defense_special(self, scratchpad)
	local defense = scratchpad and scratchpad.bb_defense_special or nil
	if not defense or scratchpad.start_defend_request_id or not _parry_specials_enabled() then
		return false
	end

	local unit = scratchpad.bb_unit
	local attacker_breed = _dangerous_attacker(self, unit, scratchpad)
	if not attacker_breed then
		return false
	end

	local weapon_extension = scratchpad.weapon_extension
	if
		not weapon_extension
		or not weapon_extension:action_input_is_currently_valid(
			"weapon_action",
			defense.start_input,
			nil,
			_fixed_time()
		)
	then
		return false
	end

	scratchpad.start_defend_request_id =
		scratchpad.action_input_extension:bot_queue_action_input("weapon_action", defense.start_input, nil)
	scratchpad.bb_defense_special_active = defense

	if _debug_enabled and _debug_enabled() then
		local label = _unit_label(unit)
		_debug_log(
			"melee_defense_special:" .. defense.family .. ":" .. label,
			_fixed_time(),
			"defense special started (family="
				.. defense.family
				.. ", input="
				.. defense.start_input
				.. ", attacker="
				.. tostring(attacker_breed.name)
				.. ", bot="
				.. label
				.. ")"
		)
	end

	return true
end

-- Vanilla holds is_defending until no attacker is left (bt_bot_melee_action.lua:152-163)
-- and only then queues the stop input. A parry that timed out, or a brace that
-- a stagger broke, leaves the bot unblocked; drop is_defending so vanilla
-- re-blocks with its normal block on the next frame.
local function update_defense_special_window(scratchpad)
	local defense = scratchpad and scratchpad.bb_defense_special_active or nil
	if not defense or not scratchpad.is_defending then
		return false
	end

	local unit = scratchpad.bb_unit
	local current_action_name = _current_weapon_action_name(unit)
	if defense.action_names[current_action_name] then
		return false
	end

	scratchpad.bb_defense_special_active = nil
	scratchpad.is_defending = false

	if _debug_enabled and _debug_enabled() then
		local label = _unit_label(unit)
		_debug_log(
			"melee_defense_special_end:" .. defense.family .. ":" .. label,
			_fixed_time(),
			"defense special ended (family="
				.. defense.family
				.. ", action="
				.. tostring(current_action_name)
				.. ", bot="
				.. label
				.. ")"
		)
	end

	return true
end

local function stop_defense_special(scratchpad)
	local defense = scratchpad and scratchpad.bb_defense_special_active or nil
	if not defense then
		return false
	end

	scratchpad.bb_defense_special_active = nil
	if defense.stop_input then
		scratchpad.action_input_extension:bot_queue_action_input("weapon_action", defense.stop_input, nil)
	end

	return true
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time or _fixed_time
	_armored_type = deps.ARMOR_TYPE_ARMORED
	_super_armor_type = deps.ARMOR_TYPE_SUPER_ARMOR
	_is_enabled = deps.is_enabled
	_melee_horde_light_bias = deps.melee_horde_light_bias
	_warp_weapon_peril_threshold = deps.warp_weapon_peril_threshold
	_shared_rules = deps.shared_rules
	_is_extended_specials_enabled = deps.is_extended_specials_enabled
	_is_parry_specials_enabled = deps.is_parry_specials_enabled
end

-- Called from the consolidated bt_bot_melee_action hook_require in BetterBots.lua (#67).
function M.install_melee_hooks(BtBotMeleeAction)
	-- The sentinel stores this module instance, not `true`: DMF drops every mod
	-- hook on Ctrl+Shift+R while the engine class table survives, so only a guard
	-- that dies with the module load reinstalls after a reload (#116).
	if not BtBotMeleeAction or rawget(BtBotMeleeAction, MELEE_HOOK_PATCH_SENTINEL) == M then
		return
	end

	BtBotMeleeAction[MELEE_HOOK_PATCH_SENTINEL] = M

	_mod:hook(BtBotMeleeAction, "enter", function(func, self, unit, breed, blackboard, scratchpad, action_data, t)
		func(self, unit, breed, blackboard, scratchpad, action_data, t)

		if _is_enabled and not _is_enabled() then
			return
		end

		local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
		local inventory_component = unit_data_extension and unit_data_extension:read_component("inventory") or nil
		local wielded_slot = inventory_component and inventory_component.wielded_slot or nil

		scratchpad.bb_unit = unit
		scratchpad.inventory_slot_component = wielded_slot and unit_data_extension:read_component(wielded_slot) or nil
		scratchpad.special_action_meta = _resolve_special_action_meta(scratchpad.weapon_template)
		_mark_direct_special_template(scratchpad, scratchpad.special_action_meta)
		scratchpad.bb_defense_special = _resolve_defense_special(scratchpad.weapon_template)
		scratchpad.bb_defense_special_active = nil
	end)

	-- run() calls _choose_attack before its defend branch (bt_bot_melee_action.lua:143-163),
	-- so the special's window is settled before vanilla reads is_defending.
	_mod:hook(BtBotMeleeAction, "_update_start_defend", function(func, self, scratchpad, defense_meta_data)
		if try_start_defense_special(self, scratchpad) then
			return
		end

		return func(self, scratchpad, defense_meta_data)
	end)

	_mod:hook(BtBotMeleeAction, "_stop_defend", function(func, self, scratchpad, defense_meta_data)
		if stop_defense_special(scratchpad) then
			return
		end

		return func(self, scratchpad, defense_meta_data)
	end)

	_mod:hook(BtBotMeleeAction, "_choose_attack", function(func, self, target_unit, target_breed, scratchpad)
		update_defense_special_window(scratchpad)
		if _is_enabled and not _is_enabled() then
			-- Vanilla scores every entry of weapon_template.attack_meta_data, so a
			-- ranged template's string fields (unaim_action_name = "action_unzoom")
			-- both crash the scoring loop when the bot is outnumbered and can win
			-- and crash _calculate_melee_range on max_range (#116). Let vanilla
			-- score a scoreable subset when the live metadata would kill it, and
			-- normalize whatever comes back.
			local weapon_template = scratchpad.weapon_template
			local sanitized = _vanilla_safe_attack_meta_data(weapon_template and weapon_template.attack_meta_data)
			local vanilla_choice

			if sanitized then
				scratchpad.weapon_template = setmetatable(
					{ attack_meta_data = sanitized },
					{ __index = weapon_template }
				)
				local ok, result = pcall(func, self, target_unit, target_breed, scratchpad)
				scratchpad.weapon_template = weapon_template
				vanilla_choice = ok and result or nil
			else
				vanilla_choice = func(self, target_unit, target_breed, scratchpad)
			end

			return normalize_attack_meta_data(vanilla_choice) or DEFAULT_ATTACK_META_DATA.light_attack
		end
		local num_enemies = scratchpad.num_enemies_in_proximity or 0
		local armor = _armor_api()
		local target_armor = armor and armor.armor_type(target_unit, target_breed) or nil
		local weapon_template = scratchpad.weapon_template or {}
		local chosen = choose_attack_meta_data(
			weapon_template.attack_meta_data,
			target_armor,
			num_enemies,
			_armored_type,
			_super_armor_type
		)

		local special_action_meta = scratchpad.special_action_meta or nil
		if
			special_action_meta
			and special_action_meta.family == "ogryn_latrine_shovel"
			and _is_ogryn_latrine_shovel_heavy_target(target_breed, target_armor)
		then
			chosen = _attack_meta_for_input(weapon_template.attack_meta_data, "heavy_attack") or chosen
		end

		local chosen_attack = _chosen_attack_input(weapon_template.attack_meta_data, chosen)
		local wrapped_special

		chosen, wrapped_special = _maybe_wrap_special_attack(target_breed, target_armor, scratchpad, chosen)
		local armored_bucket = _is_armored_bucket(target_armor, _armored_type, _super_armor_type)

		if _debug_enabled() and ((not armored_bucket and num_enemies > 1) or armored_bucket) then
			local weapon_name = tostring(weapon_template.name or weapon_template.display_name or "weapon")
			local armor_bucket = armored_bucket and "armored" or "unarmored"
			local choice_key = weapon_name
				.. ":"
				.. tostring(chosen_attack)
				.. ":"
				.. armor_bucket
				.. ":"
				.. _enemy_bucket(num_enemies)

			if not _logged_choice_keys[choice_key] then
				_logged_choice_keys[choice_key] = true
				_debug_log(
					"melee_choice:" .. choice_key,
					_fixed_time(),
					"melee choice "
						.. tostring(chosen_attack)
						.. " vs "
						.. armor_bucket
						.. " target (crowd="
						.. tostring(num_enemies)
						.. ", bucket="
						.. _enemy_bucket(num_enemies)
						.. ", weapon="
						.. weapon_name
						.. ")"
				)
			end
		elseif
			_debug_enabled()
			and not armored_bucket
			and num_enemies > 1
			and chosen == (weapon_template.attack_meta_data or {}).light_attack
		then
			_debug_log(
				"melee_light_bias:"
					.. tostring(weapon_template.name or weapon_template.display_name or "weapon")
					.. ":"
					.. tostring(scratchpad),
				_fixed_time(),
				"melee light-bias selected light attack for unarmored horde target"
			)
		end

		if _debug_enabled() and wrapped_special then
			_debug_log(
				"melee_special_prelude:"
					.. tostring(weapon_template.name or weapon_template.display_name or "weapon")
					.. ":"
					.. tostring(scratchpad),
				_fixed_time(),
				"melee special prelude queued before "
					.. tostring(chosen_attack)
					.. " (family="
					.. tostring((scratchpad.special_action_meta or {}).family or "powered")
					.. ")"
			)
		end

		return chosen
	end)
end

function M.register_hooks() end

function M.observe_queued_weapon_action(unit, action_input)
	if action_input ~= "special_action" and action_input ~= "start_attack_special" then
		return
	end

	local unit_data_extension = unit
		and ScriptUnit
		and ScriptUnit.has_extension
		and ScriptUnit.has_extension(unit, "unit_data_system")
	local weapon_action_component = unit_data_extension and unit_data_extension:read_component("weapon_action") or nil
	local template_name = weapon_action_component and weapon_action_component.template_name or nil

	if _direct_special_template_names[template_name] then
		_last_direct_special_t_by_unit[unit] = _fixed_time and _fixed_time() or 0
	end
end

M.choose_attack_meta_data = choose_attack_meta_data
M.DEFAULT_ATTACK_META_DATA = DEFAULT_ATTACK_META_DATA
M.should_suppress_defend = should_suppress_defend

return M

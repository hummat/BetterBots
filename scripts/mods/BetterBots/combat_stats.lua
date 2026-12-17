-- Per-player combat counters. Skill tracking keeps the human's mission totals in
-- them (skill_adaptation.lua) and bot performance tracking one table per player
-- (bot_performance.lua); count() adds one player's event to such a table.
--
-- Events are the engine's stat triggers, which skill_adaptation.lua lists with
-- their sources and hooks through StatsManager.record_private, plus:
--   hook_ammo_consumed     action_shoot.lua:585 (wielded_slot, ammo_usage, ...)
--   hook_coherency_update  unit_coherency_extension.lua:35-49, once a second per
--                          player (elapsed_s, units in coherency counting the
--                          player: on_coherency_enter at :200 treats 1 as alone)
-- and BetterBots' own events, which skill_adaptation.lua raises from hooks:
--   bb_hit_taken       PlayerUnitToughnessExtension.add_damage (toughness lost,
--                      attack_type). Damage.deal_damage calls it for every attack
--                      on a player that got past block and dodge (damage.lua:55;
--                      attack.lua:470-545 resolve both before it). An attack
--                      blocked without stamina (damage_through_block,
--                      attack.lua:490-499,550-552) counts as a block and a hit.
--   bb_blocked_attack  PlayerUnitWeaponExtension.blocked_attack (block_broken,
--                      is_perfect_block), block.lua:280
--   bb_dodge_started   PlayerCharacterStateDodging.on_enter: every dodge the
--                      player makes, whether or not an attack was coming
local M = {}

local BREEDS_PATH = "scripts/settings/breed/breeds"
local PLAYER_UNIT_STATUS_PATH = "scripts/utilities/attack/player_unit_status"
-- AttackSettings.attack_types (attack_settings.lua:21).
local ATTACK_TYPE_MELEE = "melee"
local ATTACK_TYPE_RANGED = "ranged"
-- Slots whose shots spend weapon ammo (stat_definitions.lua remaining_primary_ammo /
-- remaining_secondary_ammo read the same event for these two).
local WEAPON_SLOTS = { slot_primary = true, slot_secondary = true }

local _breeds
local _player_unit_status

-- Record fields. Hits and toughness damage taken count only while the player
-- is not disabled (disabled_s holds that time); damage_taken is health damage.
M.COUNTERS = {
	"damage_taken",
	"damage_taken_melee",
	"damage_taken_ranged",
	"damage_taken_other",
	"damage_dealt",
	"damage_dealt_melee",
	"damage_dealt_ranged",
	"knockdowns",
	"deaths",
	"kills",
	"kills_elite",
	"kills_special",
	"kills_monster",
	"kills_melee",
	"kills_ranged",
	"revives",
	"shots",
	"shots_hit",
	"shots_weakspot",
	"shots_kill",
	"ammo_used",
	"swings",
	"swings_hit",
	"swings_weakspot",
	"swings_heavy",
	"melee_enemies_hit",
	"dodges",
	"dodges_melee",
	"dodges_ranged",
	"dodges_started",
	"blocks",
	"perfect_blocks",
	"blocks_broken",
	"hits_taken_melee",
	"hits_taken_ranged",
	"toughness_damage_taken",
	"toughness_damage_taken_melee",
	"toughness_damage_taken_ranged",
	"toughness_breaks",
	"coherency_s",
	"coherency_allies_s",
	"disabled_s",
}

function M.init(deps)
	_breeds = deps and deps.breeds
	_player_unit_status = deps and deps.player_unit_status
end

function M.breed_tags(breed_name)
	if not breed_name then
		return nil
	end
	if not _breeds then
		_breeds = require(BREEDS_PATH)
	end
	local breed = _breeds[breed_name]

	return breed and breed.tags or nil
end

-- Knocked down, netted, pounced, grabbed, hogtied and the other states in
-- PlayerUnitStatus' DISABLED_STATES (player_unit_status.lua:9-22).
function M.is_disabled(unit)
	local unit_data_extension = unit and ScriptUnit.has_extension(unit, "unit_data_system")
	if not unit_data_extension then
		return false
	end
	if not _player_unit_status then
		_player_unit_status = require(PLAYER_UNIT_STATUS_PATH)
	end

	return _player_unit_status.is_disabled(unit_data_extension:read_component("character_state")) == true
end

local function _add(counters, name, amount)
	counters[name] = counters[name] + amount
end

local function _add_split(counters, name, attack_type, amount, other_name)
	_add(counters, name, amount)
	if attack_type == ATTACK_TYPE_MELEE then
		_add(counters, name .. "_melee", amount)
	elseif attack_type == ATTACK_TYPE_RANGED then
		_add(counters, name .. "_ranged", amount)
	elseif other_name then
		_add(counters, other_name, amount)
	end
end

-- Kill categories are exclusive: monster first, then special, then elite.
local function _count_kill_category(counters, tags)
	if tags.monster then
		_add(counters, "kills_monster", 1)
	elseif tags.special then
		_add(counters, "kills_special", 1)
	elseif tags.elite then
		_add(counters, "kills_elite", 1)
	end
end

-- event -> function(counters, player, ...) with the event's arguments after the player.
local COUNT = {
	hook_kill = function(counters, _, attack_table)
		if type(attack_table) ~= "table" then
			_add(counters, "kills", 1)
			return
		end
		_add_split(counters, "kills", attack_table.attack_type, 1)
		local tags = M.breed_tags(attack_table.target_breed_name)
		if tags then
			_count_kill_category(counters, tags)
		end
	end,
	hook_damage_dealt = function(counters, _, attack_table)
		local damage = type(attack_table) == "table" and attack_table.damage_dealt
		if type(damage) == "number" then
			_add_split(counters, "damage_dealt", attack_table.attack_type, damage)
		end
	end,
	hook_damage_taken = function(counters, _, damage, attack_type)
		if type(damage) == "number" then
			_add_split(counters, "damage_taken", attack_type, damage, "damage_taken_other")
		end
	end,
	hook_ranged_attack_concluded = function(counters, _, hit_minion, hit_weakspot, killing_blow)
		_add(counters, "shots", 1)
		if hit_minion then
			_add(counters, "shots_hit", 1)
		end
		if hit_weakspot then
			_add(counters, "shots_weakspot", 1)
		end
		if killing_blow then
			_add(counters, "shots_kill", 1)
		end
	end,
	-- The shot's nominal cost; a shot that empties the clip costs less when the clip held
	-- less (action_shoot.lua:571-585). Boom Bringer shoots from slot_grenade_ability
	-- (player_character_constants.lua:775-777) and spends a blitz charge, not ammo.
	hook_ammo_consumed = function(counters, _, wielded_slot, ammo_usage)
		if WEAPON_SLOTS[wielded_slot] and type(ammo_usage) == "number" then
			_add(counters, "ammo_used", ammo_usage)
		end
	end,
	hook_sweep_finished = function(counters, _, num_hit_enemies, _, _, hit_weakspot, is_heavy)
		_add(counters, "swings", 1)
		if type(num_hit_enemies) == "number" and num_hit_enemies > 0 then
			_add(counters, "swings_hit", 1)
			_add(counters, "melee_enemies_hit", num_hit_enemies)
		end
		if hit_weakspot then
			_add(counters, "swings_weakspot", 1)
		end
		if is_heavy then
			_add(counters, "swings_heavy", 1)
		end
	end,
	hook_dodged_attack = function(counters, _, _, attack_type)
		_add_split(counters, "dodges", attack_type, 1)
	end,
	bb_dodge_started = function(counters)
		_add(counters, "dodges_started", 1)
	end,
	hook_blocked_damage = function(counters)
		_add(counters, "blocks", 1)
	end,
	bb_blocked_attack = function(counters, _, block_broken, is_perfect_block)
		if block_broken then
			_add(counters, "blocks_broken", 1)
		end
		if is_perfect_block then
			_add(counters, "perfect_blocks", 1)
		end
	end,
	bb_hit_taken = function(counters, _, toughness_lost, attack_type)
		if attack_type == ATTACK_TYPE_MELEE then
			_add(counters, "hits_taken_melee", 1)
		elseif attack_type == ATTACK_TYPE_RANGED then
			_add(counters, "hits_taken_ranged", 1)
		end
		if type(toughness_lost) == "number" then
			_add_split(counters, "toughness_damage_taken", attack_type, toughness_lost)
		end
	end,
	hook_toughness_broken = function(counters)
		_add(counters, "toughness_breaks", 1)
	end,
	hook_knocked_down = function(counters)
		_add(counters, "knockdowns", 1)
	end,
	hook_death = function(counters)
		_add(counters, "deaths", 1)
	end,
	hook_assist_ally = function(counters)
		_add(counters, "revives", 1)
	end,
	hook_rescue_ally = function(counters)
		_add(counters, "revives", 1)
	end,
	hook_coherency_update = function(counters, player, elapsed_s, num_units)
		if type(elapsed_s) ~= "number" then
			return
		end
		if type(num_units) == "number" and num_units > 1 then
			_add(counters, "coherency_s", elapsed_s)
			_add(counters, "coherency_allies_s", elapsed_s * (num_units - 1))
		end
		if M.is_disabled(player.player_unit) then
			_add(counters, "disabled_s", elapsed_s)
		end
	end,
}

-- Adds one player's `event` to `counters`, a table holding M.COUNTERS; `...` are
-- the event's arguments after the player. Other events are ignored.
function M.count(counters, event, player, ...)
	local count = COUNT[event]
	if count then
		count(counters, player, ...)
	end
end

return M

local test_helper = require("tests.test_helper")
local CombatStats = dofile("scripts/mods/BetterBots/combat_stats.lua")

-- Event arguments follow the engine's calls: _attack_table.attack_type / damage_dealt /
-- target_breed_name (attack.lua:845-864), hook_damage_taken (attack.lua:913),
-- hook_ranged_attack_concluded (action_shoot.lua:1179), hook_ammo_consumed
-- (action_shoot.lua:585), hook_sweep_finished (action_sweep.lua:963), hook_dodged_attack
-- (dodge.lua:224), hook_coherency_update (unit_coherency_extension.lua:35-49); breed.tags
-- (renegade_executor_breed.lua:63-64, chaos_spawn_breed.lua:68). The unit double has
-- PlayerUnitDataExtension.read_component (player_unit_data_extension.lua); the
-- character_state component's state_name is what PlayerUnitStatus.is_disabled reads
-- (player_unit_status.lua:94-98).
local BREEDS = {
	renegade_executor = { tags = { elite = true } },
	chaos_spawn = { tags = { monster = true } },
}
local DISABLED_STATES = { knocked_down = true, netted = true }
local UNIT = { name = "player_unit" }

describe("combat_stats", function()
	local saved_script_unit
	local character_state
	local player
	local counters

	before_each(function()
		saved_script_unit = _G.ScriptUnit
		character_state = { state_name = "walking" }
		_G.ScriptUnit = {
			has_extension = function(unit, system_name)
				if unit == UNIT and system_name == "unit_data_system" then
					return test_helper.make_player_unit_data_extension({ character_state = character_state })
				end

				return nil
			end,
		}
		CombatStats.init({
			breeds = BREEDS,
			player_unit_status = {
				is_disabled = function(component)
					return DISABLED_STATES[component.state_name], false
				end,
			},
		})
		player = { player_unit = UNIT }
		counters = {}
		for _, name in ipairs(CombatStats.COUNTERS) do
			counters[name] = 0
		end
	end)

	after_each(function()
		_G.ScriptUnit = saved_script_unit
	end)

	local function count(event, ...)
		CombatStats.count(counters, event, player, ...)
	end

	it("splits a mission's offense and defense by attack type", function()
		count("hook_damage_dealt", { attack_type = "melee", damage_dealt = 300 })
		count("hook_damage_dealt", { attack_type = "ranged", damage_dealt = 100 })
		count("hook_kill", { attack_type = "melee", target_breed_name = "chaos_spawn" })
		count("hook_kill", { attack_type = "ranged", target_breed_name = "renegade_executor" })
		count("hook_damage_taken", 20, "melee", "none")
		count("hook_damage_taken", 5, "explosion", "none")
		count("hook_ranged_attack_concluded", true, true, false, false)
		count("hook_ranged_attack_concluded", false, false, false, false)
		count("hook_ammo_consumed", "slot_secondary", 2, 28, 100)
		-- Boom Bringer's shot spends a grenade charge.
		count("hook_ammo_consumed", "slot_grenade_ability", 1, 0, 0)
		count("hook_sweep_finished", 3, 1, 0, true, true)
		count("hook_dodged_attack", "renegade_berzerker", "melee")
		count("bb_dodge_started")
		count("bb_dodge_started")
		count("hook_blocked_damage")
		count("bb_blocked_attack", false, true)
		count("bb_blocked_attack", true, false)
		count("bb_hit_taken", 15, "melee")
		count("bb_hit_taken", 0, "ranged")
		count("hook_player_spawned")

		local expected = {
			damage_dealt = 400,
			damage_dealt_melee = 300,
			damage_dealt_ranged = 100,
			kills = 2,
			kills_melee = 1,
			kills_ranged = 1,
			kills_monster = 1,
			kills_elite = 1,
			damage_taken = 25,
			damage_taken_melee = 20,
			damage_taken_other = 5,
			shots = 2,
			shots_hit = 1,
			shots_weakspot = 1,
			ammo_used = 2,
			swings = 1,
			swings_hit = 1,
			swings_weakspot = 1,
			swings_heavy = 1,
			melee_enemies_hit = 3,
			dodges = 1,
			dodges_melee = 1,
			dodges_started = 2,
			blocks = 1,
			perfect_blocks = 1,
			blocks_broken = 1,
			hits_taken_melee = 1,
			hits_taken_ranged = 1,
			toughness_damage_taken = 15,
			toughness_damage_taken_melee = 15,
		}
		for _, name in ipairs(CombatStats.COUNTERS) do
			assert.equals(expected[name] or 0, counters[name], name)
		end
	end)

	it("adds coherency seconds with allies and disabled seconds from each coherency tick", function()
		count("hook_coherency_update", 1, 1)
		count("hook_coherency_update", 1, 3)
		character_state.state_name = "knocked_down"
		count("hook_coherency_update", 1, 2)

		assert.equals(2, counters.coherency_s, "one ally or more; the count includes the player")
		assert.equals(3, counters.coherency_allies_s, "2 allies, then 1")
		assert.equals(1, counters.disabled_s)
	end)
end)

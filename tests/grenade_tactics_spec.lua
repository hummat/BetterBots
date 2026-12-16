local helper = require("test_helper")
local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
local Heuristics = helper.load_split_heuristics({
	combat_ability_identity = CombatAbilityIdentity,
})
local GrenadeTactics = dofile("scripts/mods/BetterBots/grenade_tactics.lua")

local BREEDS = {
	poxwalker = { name = "chaos_poxwalker", tags = { horde = true } },
	gunner = { name = "renegade_gunner", tags = { elite = true }, ranged = true },
	trapper = { name = "renegade_netgunner", tags = { special = true } },
	plague_ogryn = { name = "chaos_plague_ogryn", tags = { monster = true } },
}

describe("grenade_tactics", function()
	local saved_globals
	local enemies
	local extension_map
	local los_blocked
	local logs
	local tactics_enabled
	local stagger_enabled

	local function place(unit, x, y, breed)
		POSITION_LOOKUP[unit] = { x = x, y = y, z = 0 }
		_G.HEALTH_ALIVE[unit] = true
		if breed then
			enemies[#enemies + 1] = unit
			extension_map[unit] = { unit_data_system = helper.make_minion_unit_data_extension(breed) }
		end
	end

	local function kill(unit)
		_G.HEALTH_ALIVE[unit] = nil
	end

	local function place_pack(prefix, x, y, breed, count)
		local offsets = { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 }, { 0.5, 0.5 } }
		for i = 1, count do
			place(prefix .. i, x + offsets[i][1], y + offsets[i][2], breed)
		end
	end

	local function has_log(pattern)
		for i = 1, #logs do
			if string.find(logs[i].key, pattern, 1, true) then
				return true
			end
		end
		return false
	end

	local function distance_from_bot(pos)
		local bot = POSITION_LOOKUP.bot_a
		return math.sqrt((pos.x - bot.x) ^ 2 + (pos.y - bot.y) ^ 2)
	end

	before_each(function()
		saved_globals = {
			POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP"),
			HEALTH_ALIVE = rawget(_G, "HEALTH_ALIVE"),
			Managers = rawget(_G, "Managers"),
			ScriptUnit = rawget(_G, "ScriptUnit"),
		}
		_G.POSITION_LOOKUP = {}
		_G.HEALTH_ALIVE = {}
		enemies = {}
		extension_map = {}
		los_blocked = {}
		logs = {}
		tactics_enabled = true
		stagger_enabled = true
		_G.ScriptUnit = helper.make_script_unit_mock(extension_map)

		local side = {
			relation_units = function(_, relation)
				return relation == "enemy" and enemies or {}
			end,
		}
		local side_system = helper.make_side_system_double({
			side_by_unit = { bot_a = side, bot_b = side },
		})
		_G.Managers = {
			state = {
				extension = {
					system = function(_, system_name)
						return system_name == "side_system" and side_system or nil
					end,
				},
			},
		}

		GrenadeTactics.init({
			debug_log = function(key, _, msg)
				logs[#logs + 1] = { key = key, msg = msg }
			end,
			unit_label = tostring,
			debug_enabled = function()
				return true
			end,
			has_line_of_sight = function(_, target)
				return not los_blocked[target]
			end,
			is_enabled = function()
				return tactics_enabled
			end,
			is_team_stagger_enabled = function()
				return stagger_enabled
			end,
		})

		place("bot_a", 0, 0)
		place("bot_b", 0, 2)
	end)

	after_each(function()
		for name, value in pairs(saved_globals) do
			_G[name] = value
		end
	end)

	describe("direct family", function()
		it("aims Smite at the priority special instead of the trash target_enemy", function()
			place("pox_1", 6, 0, BREEDS.poxwalker)
			place("trapper", 15, 0, BREEDS.trapper)

			local plan = GrenadeTactics.plan(
				"bot_a",
				"psyker_smite",
				helper.make_context({ num_nearby = 1, target_enemy = "pox_1", priority_target_enemy = "trapper" }),
				10
			)

			assert.equals("direct", plan.placement_mode)
			assert.equals("trapper", plan.target_unit)
			assert.equals("track_target", plan.commit_policy)
		end)

		it("keeps the current target when no slot holds a more dangerous enemy", function()
			place("pox_1", 6, 0, BREEDS.poxwalker)

			local plan = GrenadeTactics.plan(
				"bot_a",
				"psyker_smite",
				helper.make_context({ num_nearby = 1, target_enemy = "pox_1" }),
				10
			)

			assert.equals("pox_1", plan.target_unit)
		end)
	end)

	describe("aoe cluster family", function()
		it("anchors a frag on the densest pack instead of the lone target_enemy", function()
			place("lone", 6, 0, BREEDS.poxwalker)
			place_pack("pack_", 15, 0, BREEDS.poxwalker, 4)

			local plan = GrenadeTactics.plan(
				"bot_a",
				"veteran_frag_grenade",
				helper.make_context({ num_nearby = 5, target_enemy = "lone" }),
				10
			)

			assert.equals("cluster", plan.placement_mode)
			assert.is_not_nil(string.find(plan.target_unit, "pack_", 1, true))
			assert.equals(4, plan.cluster_count)
			assert.is_true(plan.placement_position.x >= 15)
		end)

		it("skips an anchor the bot cannot see", function()
			place_pack("pack_", 15, 0, BREEDS.poxwalker, 2)
			place("hidden", 15.5, 0.5, BREEDS.poxwalker)
			los_blocked.hidden = true

			local plan = GrenadeTactics.plan(
				"bot_a",
				"veteran_frag_grenade",
				helper.make_context({ num_nearby = 3, target_enemy = "hidden" }),
				10
			)

			assert.equals("cluster", plan.placement_mode)
			assert.are_not.equal("hidden", plan.target_unit)
		end)

		it("leaves the shared target rules in charge when tactics are off", function()
			tactics_enabled = false
			place("lone", 6, 0, BREEDS.poxwalker)
			place_pack("pack_", 15, 0, BREEDS.poxwalker, 4)

			local plan = GrenadeTactics.plan(
				"bot_a",
				"veteran_frag_grenade",
				helper.make_context({ num_nearby = 5, target_enemy = "lone" }),
				10
			)

			assert.equals("target", plan.placement_mode)
			assert.is_nil(plan.target_unit)
		end)
	end)

	describe("aoe control family", function()
		it("drops a shock grenade on the enemy next to the ally being revived", function()
			place("downed_ally", 10, 0)
			place("near_ally", 11, 0, BREEDS.poxwalker)
			place_pack("pack_", 0, 15, BREEDS.poxwalker, 4)

			local plan = GrenadeTactics.plan(
				"bot_a",
				"zealot_shock_grenade",
				helper.make_context({ num_nearby = 5, target_enemy = "pack_1", revive_cover_target = "downed_ally" }),
				10
			)

			assert.equals("ally_zone", plan.placement_mode)
			assert.equals("near_ally", plan.target_unit)
			assert.equals("downed_ally", plan.defended_ally)
		end)

		it("falls back to the densest pack when no ally needs cover", function()
			place("near_ally", 11, 0, BREEDS.poxwalker)
			place_pack("pack_", 0, 15, BREEDS.poxwalker, 4)

			local plan = GrenadeTactics.plan(
				"bot_a",
				"zealot_shock_grenade",
				helper.make_context({ num_nearby = 5, target_enemy = "near_ally" }),
				10
			)

			assert.equals("cluster", plan.placement_mode)
			assert.is_not_nil(string.find(plan.target_unit, "pack_", 1, true))
		end)
	end)

	describe("mine doctrine", function()
		it("drops the mine at the bot's feet when a crowd closes in", function()
			place_pack("pack_", 3, 0, BREEDS.poxwalker, 3)

			local plan = GrenadeTactics.plan(
				"bot_a",
				"adamant_shock_mine",
				helper.make_context({ num_nearby = 3, target_enemy = "pack_1" }),
				10
			)

			assert.equals("self_feet", plan.placement_mode)
			assert.is_true(GrenadeTactics.uses_position(plan))
			assert.is_true(math.abs(distance_from_bot(plan.placement_position) - 1.5) < 0.01)
		end)

		it("guards a downed ally between the ally and the threat", function()
			place("downed_ally", 6, 0)
			place("threat", 10, 0, BREEDS.poxwalker)

			local plan = GrenadeTactics.plan(
				"bot_a",
				"adamant_shock_mine",
				helper.make_context({ num_nearby = 1, target_enemy = "threat", revive_cover_target = "downed_ally" }),
				10
			)

			assert.equals("ally_defense", plan.placement_mode)
			assert.is_true(math.abs(plan.placement_position.x - 8) < 0.01)
		end)

		it("seeds the approach path toward a distant pack", function()
			place("far_1", 10, 0, BREEDS.poxwalker)
			place("far_2", 11, 0, BREEDS.poxwalker)

			local plan = GrenadeTactics.plan(
				"bot_a",
				"adamant_shock_mine",
				helper.make_context({ num_nearby = 0, target_enemy = "far_1" }),
				10
			)

			assert.equals("choke_path", plan.placement_mode)
			local step = distance_from_bot(plan.placement_position)
			assert.is_true(step >= 3 and step <= 8)
		end)

		it("holds a second mine on top of a live one", function()
			place("far_1", 10, 0, BREEDS.poxwalker)
			place("far_2", 11, 0, BREEDS.poxwalker)
			local context = helper.make_context({ num_nearby = 0, target_enemy = "far_1" })

			local first = GrenadeTactics.plan("bot_b", "adamant_shock_mine", context, 10)
			GrenadeTactics.decide("bot_b", first, true, "grenade_shock_mine_hold_point", context, 10)
			GrenadeTactics.commit("bot_b", first, 10)

			local second = GrenadeTactics.plan("bot_a", "adamant_shock_mine", context, 11)
			local ok, rule = GrenadeTactics.decide("bot_a", second, true, "grenade_shock_mine_hold_point", context, 11)

			assert.is_false(ok)
			assert.equals("grenade_tactics_block_mine_overlap", rule)
			assert.is_true(has_log("grenade_tactics_mine_overlap:adamant_shock_mine:bot_a"))
		end)

		it("allows a new mine once the old one has expired", function()
			place("far_1", 10, 0, BREEDS.poxwalker)
			place("far_2", 11, 0, BREEDS.poxwalker)
			local context = helper.make_context({ num_nearby = 0, target_enemy = "far_1" })

			local first = GrenadeTactics.plan("bot_b", "adamant_shock_mine", context, 10)
			GrenadeTactics.commit("bot_b", first, 10)

			local second = GrenadeTactics.plan("bot_a", "adamant_shock_mine", context, 26)
			local ok = GrenadeTactics.decide("bot_a", second, true, "grenade_shock_mine_hold_point", context, 26)

			assert.is_true(ok)
		end)
	end)

	describe("cross-bot stagger", function()
		local function smoke_context(overrides)
			local context = helper.make_context({ num_nearby = 4, ranged_count = 4, target_enemy = "gunner_1" })
			for key, value in pairs(overrides or {}) do
				context[key] = value
			end
			return context
		end

		local function claim_by_bot_b(fixed_t)
			local plan = GrenadeTactics.plan("bot_b", "veteran_smoke_grenade", smoke_context(), fixed_t)
			GrenadeTactics.decide("bot_b", plan, true, "grenade_smoke_pressure", smoke_context(), fixed_t)
			GrenadeTactics.commit("bot_b", plan, fixed_t)
			return plan
		end

		before_each(function()
			place_pack("gunner_", 12, 0, BREEDS.gunner, 4)
		end)

		it("holds a second smoke on a pack another bot already covers", function()
			claim_by_bot_b(10)

			local plan = GrenadeTactics.plan("bot_a", "veteran_smoke_grenade", smoke_context(), 11)
			local ok, rule = GrenadeTactics.decide("bot_a", plan, true, "grenade_smoke_pressure", smoke_context(), 11)

			assert.equals(4, plan.claimed_enemies)
			assert.is_false(ok)
			assert.equals("grenade_tactics_block_team_overlap", rule)
			assert.is_true(has_log("grenade_tactics_team_overlap:veteran_smoke_grenade:bot_a"))
		end)

		it("still throws onto a claimed pack when an ally needs aid", function()
			claim_by_bot_b(10)

			local context = smoke_context({ target_ally_needs_aid = true, target_ally_unit = "ally_offscreen" })
			local plan = GrenadeTactics.plan("bot_a", "veteran_smoke_grenade", context, 11)
			local ok, rule = GrenadeTactics.decide("bot_a", plan, true, "grenade_smoke_ally_aid", context, 11)

			assert.is_true(ok)
			assert.equals("grenade_smoke_ally_aid", rule)
		end)

		it("ignores other bots' claims when the stagger is off", function()
			stagger_enabled = false
			claim_by_bot_b(10)

			local plan = GrenadeTactics.plan("bot_a", "veteran_smoke_grenade", smoke_context(), 11)
			local ok = GrenadeTactics.decide("bot_a", plan, true, "grenade_smoke_pressure", smoke_context(), 11)

			assert.equals("cluster", plan.placement_mode)
			assert.is_true(ok)
		end)

		it("frees the pack when the claiming attempt is released before the throw", function()
			local claimed = claim_by_bot_b(10)
			GrenadeTactics.release("bot_b", claimed)

			local plan = GrenadeTactics.plan("bot_a", "veteran_smoke_grenade", smoke_context(), 11)

			assert.equals("cluster", plan.placement_mode)
			assert.equals(0, plan.claimed_enemies)
		end)

		it("frees the pack once the claim has expired", function()
			claim_by_bot_b(10)

			local plan = GrenadeTactics.plan("bot_a", "veteran_smoke_grenade", smoke_context(), 26)

			assert.equals("cluster", plan.placement_mode)
		end)
	end)

	describe("reserve policy", function()
		local function frag_decision(preset, charges, max_charges, rule)
			place_pack("pack_", 12, 0, BREEDS.poxwalker, 4)
			local context = helper.make_context({
				num_nearby = 5,
				target_enemy = "pack_1",
				preset = preset,
				grenade_charges_remaining = charges,
				grenade_max_charges = max_charges,
			})
			local plan = GrenadeTactics.plan("bot_a", "veteran_frag_grenade", context, 10)
			return GrenadeTactics.decide("bot_a", plan, true, rule, context, 10)
		end

		it("keeps the last frag on the conservative profile", function()
			local ok, rule = frag_decision("conservative", 1, 3, "grenade_frag_horde")

			assert.is_false(ok)
			assert.equals("grenade_tactics_block_reserve", rule)
		end)

		it("spends the last frag on the balanced profile", function()
			local ok = frag_decision("balanced", 1, 3, "grenade_frag_horde")

			assert.is_true(ok)
		end)

		it("spends the reserve on a monster", function()
			local ok = frag_decision("conservative", 1, 3, "grenade_frag_monster")

			assert.is_true(ok)
		end)

		it("does not reserve a single-charge ability", function()
			local ok = frag_decision("conservative", 1, 1, "grenade_frag_horde")

			assert.is_true(ok)
		end)
	end)

	describe("revalidation", function()
		it("keeps a committed Brain Burst when the proc-cover block appears mid-wield", function()
			place("trapper", 15, 0, BREEDS.trapper)
			local plan = GrenadeTactics.plan(
				"bot_a",
				"psyker_smite",
				helper.make_context({ num_nearby = 0, target_enemy = "trapper", priority_target_enemy = "trapper" }),
				10
			)

			local ok, reason =
				GrenadeTactics.revalidate("bot_a", plan, false, "grenade_smite_block_proc_cover", "trapper")

			assert.is_true(ok)
			assert.equals("intent_target_alive", reason)
		end)

		it("keeps the proc-cover block a soft hold with tactics off", function()
			tactics_enabled = false
			local plan = GrenadeTactics.plan("bot_a", "psyker_smite", helper.make_context({}), 10)

			local ok, reason = GrenadeTactics.revalidate("bot_a", plan, false, "grenade_smite_block_proc_cover", nil)

			assert.is_true(ok)
			assert.equals("soft_hold", reason)
		end)

		it("aborts a committed throw on unsafe peril, a sleeping daemonhost or a target out of range", function()
			place("trapper", 15, 0, BREEDS.trapper)
			local plan = GrenadeTactics.plan(
				"bot_a",
				"psyker_smite",
				helper.make_context({ num_nearby = 0, target_enemy = "trapper" }),
				10
			)

			-- Grenade rules plus the dispatcher's daemonhost vetoes (heuristics.lua:107, 116).
			for _, rule in ipairs({
				"grenade_smite_block_peril",
				"grenade_smite_block_dormant_daemonhost",
				"daemonhost_dormant_target",
				"daemonhost_nearby_target",
				"grenade_holy_block_out_of_range",
			}) do
				local ok, reason = GrenadeTactics.revalidate("bot_a", plan, false, rule, "trapper")

				assert.is_false(ok, rule)
				assert.equals("safety_block", reason, rule)
			end
		end)

		it("continues a frag while the pack holds and aborts once it scatters", function()
			place_pack("pack_", 12, 0, BREEDS.poxwalker, 4)
			local plan = GrenadeTactics.plan(
				"bot_a",
				"veteran_frag_grenade",
				helper.make_context({ num_nearby = 4, target_enemy = "pack_1" }),
				10
			)

			local ok, reason = GrenadeTactics.revalidate("bot_a", plan, false, "grenade_frag_hold", plan.target_unit)
			assert.is_true(ok)
			assert.equals("cluster_holds", reason)

			for i = 1, 4 do
				local unit = "pack_" .. i
				if unit ~= plan.target_unit then
					POSITION_LOOKUP[unit] = { x = 40 + i * 10, y = 0, z = 0 }
				end
			end

			ok, reason = GrenadeTactics.revalidate("bot_a", plan, false, "grenade_frag_hold", plan.target_unit)
			assert.is_false(ok)
			assert.equals("cluster_dispersed", reason)
		end)

		it("aborts a whistle when the dog no longer covers the pack", function()
			local plan =
				GrenadeTactics.plan("bot_a", "adamant_whistle", helper.make_context({ companion_unit = "dog" }), 10)

			local ok, reason = GrenadeTactics.revalidate("bot_a", plan, false, "grenade_whistle_hold", nil)

			assert.is_false(ok)
			assert.equals("companion_assumption_lost", reason)
		end)

		it("aborts an untargeted throw on a non-hold block", function()
			local plan = GrenadeTactics.plan("bot_a", "veteran_frag_grenade", helper.make_context({}), 10)

			local ok, reason = GrenadeTactics.revalidate("bot_a", plan, false, "grenade_frag_block_recent_use", nil)

			assert.is_false(ok)
			assert.equals("gate_blocked", reason)
		end)
	end)

	describe("replacement_target", function()
		it("re-anchors a frag on a surviving pack member", function()
			place_pack("pack_", 12, 0, BREEDS.poxwalker, 4)
			local plan = GrenadeTactics.plan(
				"bot_a",
				"veteran_frag_grenade",
				helper.make_context({ num_nearby = 4, target_enemy = "pack_1" }),
				10
			)
			local dead_anchor = plan.target_unit
			kill(dead_anchor)

			local replacement, reason = GrenadeTactics.replacement_target("bot_a", plan, nil, false)

			assert.equals("reanchored", reason)
			assert.is_not_nil(replacement)
			assert.are_not.equal(dead_anchor, replacement)
			assert.equals(replacement, plan.target_unit)
		end)

		it("drops a single Brain Burst whose target died", function()
			place("trapper", 15, 0, BREEDS.trapper)
			local context = helper.make_context({ num_nearby = 0, target_enemy = "trapper" })
			local plan = GrenadeTactics.plan("bot_a", "psyker_smite", context, 10)
			kill("trapper")

			local replacement, reason = GrenadeTactics.replacement_target("bot_a", plan, context, false)

			assert.is_nil(replacement)
			assert.equals("target_lost", reason)
		end)

		it("retargets an Assail burst onto the next priority enemy", function()
			place("trapper", 15, 0, BREEDS.trapper)
			place("gunner", 14, 3, BREEDS.gunner)
			local plan = GrenadeTactics.plan(
				"bot_a",
				"psyker_throwing_knives",
				helper.make_context({ num_nearby = 0, target_enemy = "trapper" }),
				10
			)
			kill("trapper")

			local replacement, reason = GrenadeTactics.replacement_target(
				"bot_a",
				plan,
				helper.make_context({ target_enemy = "trapper", opportunity_target_enemy = "gunner" }),
				true
			)

			assert.equals("burst_retarget", reason)
			assert.equals("gunner", replacement)
		end)
	end)

	describe("Boom Bringer monster scan", function()
		it("reports a live monster even with tactics off", function()
			tactics_enabled = false
			place("ogryn", 40, 0, BREEDS.plague_ogryn)

			local plan = GrenadeTactics.plan("bot_a", "broker_missile_launcher", helper.make_context({}), 10)
			assert.is_true(plan.monster_alive)

			kill("ogryn")
			plan = GrenadeTactics.plan("bot_a", "broker_missile_launcher", helper.make_context({}), 11)
			assert.is_false(plan.monster_alive)
		end)
	end)
end)

describe("grenade heuristics for #80", function()
	describe("adamant_whistle split", function()
		local saved_vector3
		local saved_position_lookup

		before_each(function()
			saved_vector3 = rawget(_G, "Vector3")
			saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
			_G.Vector3 = {
				distance_squared = function(a, b)
					local dx = a[1] - b[1]
					local dy = a[2] - b[2]
					local dz = a[3] - b[3]
					return dx * dx + dy * dy + dz * dz
				end,
			}
			_G.POSITION_LOOKUP = {}
		end)

		after_each(function()
			_G.Vector3 = saved_vector3
			_G.POSITION_LOOKUP = saved_position_lookup
		end)

		local function whistle(overrides)
			local context = helper.make_context({
				target_enemy = "poxwalker",
				target_enemy_position = { 3, 0, 0 },
				companion_unit = "mastiff",
				companion_position = { 0, 0, 0 },
			})
			for key, value in pairs(overrides) do
				context[key] = value
			end
			return Heuristics.evaluate_grenade_heuristic("adamant_whistle", context)
		end

		it("holds the charge for a retask when the priority target is out of the dog's reach", function()
			POSITION_LOOKUP.trapper = { 20, 0, 0 }

			local ok, rule = whistle({ priority_target_enemy = "trapper" })

			assert.is_false(ok)
			assert.equals("grenade_whistle_retask", rule)
		end)

		it("still detonates on a horde around the dog while a retask target exists", function()
			POSITION_LOOKUP.trapper = { 20, 0, 0 }

			local ok, rule = whistle({ priority_target_enemy = "trapper", companion_nearby_count = 5 })

			assert.is_true(ok)
			assert.equals("grenade_whistle_companion_horde", rule)
		end)

		it("holds when the dog already works the priority target", function()
			POSITION_LOOKUP.trapper = { 2, 0, 0 }

			local ok, rule = whistle({ priority_target_enemy = "trapper" })

			assert.is_false(ok)
			assert.equals("grenade_whistle_hold", rule)
		end)

		it("blocks without a dog (Lone Wolf)", function()
			local ok, rule = whistle({ companion_unit = false, companion_position = false })

			assert.is_false(ok)
			assert.equals("grenade_whistle_block_no_companion", rule)
		end)
	end)

	describe("broker_missile_launcher", function()
		local function missile(overrides)
			local context = helper.make_context({
				num_nearby = 1,
				target_enemy = "gunner",
				target_is_elite_special = true,
				target_enemy_distance = 12,
			})
			for key, value in pairs(overrides) do
				context[key] = value
			end
			return Heuristics.evaluate_grenade_heuristic("broker_missile_launcher", context)
		end

		it("keeps the last rocket while a monster is alive", function()
			local ok, rule = missile({ grenade_charges_remaining = 1, grenade_monster_alive = true })

			assert.is_false(ok)
			assert.equals("grenade_missile_block_reserve_monster", rule)
		end)

		it("fires a spare rocket at an elite while a monster is alive", function()
			local ok, rule = missile({ grenade_charges_remaining = 2, grenade_monster_alive = true })

			assert.is_true(ok)
			assert.equals("grenade_missile_priority_target", rule)
		end)

		it("spends the last rocket on the monster itself", function()
			local ok = missile({
				grenade_charges_remaining = 1,
				grenade_monster_alive = true,
				target_enemy = "plague_ogryn",
				target_is_monster = true,
				target_is_elite_special = false,
				monster_count = 1,
			})

			assert.is_true(ok)
		end)

		it("fires at an armored pack that closed in", function()
			local ok, rule = missile({
				num_nearby = 5,
				elite_count = 2,
				target_enemy = "crusher",
				target_is_super_armor = true,
				target_enemy_distance = 6,
			})

			assert.is_true(ok)
			assert.equals("grenade_missile_armored_pack", rule)
		end)

		it("keeps the crowd block for an unarmored target", function()
			local ok, rule = missile({ num_nearby = 5, elite_count = 2, target_enemy_distance = 6 })

			assert.is_false(ok)
			assert.equals("grenade_missile_block_priority_melee_pressure", rule)
		end)

		it("keeps the crowd block inside the rocket's close blast radius", function()
			local ok, rule = missile({
				num_nearby = 5,
				elite_count = 2,
				target_enemy = "crusher",
				target_is_super_armor = true,
				target_enemy_distance = 4.5,
			})

			assert.is_false(ok)
			assert.are_not.equal("grenade_missile_armored_pack", rule)
		end)
	end)

	describe("psyker_smite entry peril", function()
		local function smite(peril_pct, preset)
			return Heuristics.evaluate_grenade_heuristic(
				"psyker_smite",
				helper.make_context({
					target_enemy = "crusher",
					target_is_super_armor = true,
					target_enemy_distance = 9,
					peril_pct = peril_pct,
				}),
				preset and { preset = preset } or nil
			)
		end

		it("blocks a balanced cast that could not finish below full peril", function()
			local ok, rule = smite(0.60)

			assert.is_false(ok)
			assert.equals("grenade_smite_block_peril", rule)
		end)

		it("casts on the balanced profile with enough headroom", function()
			local ok, rule = smite(0.50)

			assert.is_true(ok)
			assert.equals("grenade_smite_super_armor", rule)
		end)

		it("uses a stricter entry on the conservative profile", function()
			local ok, rule = smite(0.50, "conservative")

			assert.is_false(ok)
			assert.equals("grenade_smite_block_peril", rule)
		end)

		it("accepts more peril on the aggressive profile", function()
			local ok = smite(0.65, "aggressive")

			assert.is_true(ok)
		end)
	end)
end)

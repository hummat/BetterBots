local helper = require("test_helper")
local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
local Heuristics = helper.load_split_heuristics({
	combat_ability_identity = CombatAbilityIdentity,
})

local ctx = helper.make_context

-- Each Sister ability can sit in either slot: the combat slot goes through the item
-- dispatcher, the blitz slot through the grenade dispatcher. Both must give the same answer.
local PATHS = {
	{ name = "combat slot", evaluate = Heuristics.evaluate_item_heuristic },
	{ name = "blitz slot", evaluate = Heuristics.evaluate_grenade_heuristic },
}

describe("heuristics_sisters", function()
	for _, path in ipairs(PATHS) do
		local evaluate = path.evaluate

		describe(path.name, function()
			it("banner waits for a fight the team holds", function()
				local cases = {
					{ { num_nearby = 0, target_is_monster = true }, false, "dauntless_banner_block_no_enemies" },
					{ { num_nearby = 6, allies_in_coherency = 2 }, true, "dauntless_banner_horde" },
					{ { num_nearby = 6, allies_in_coherency = 0 }, false, "dauntless_banner_hold" },
					{ { num_nearby = 3, avg_ally_toughness_pct = 0.4 }, true, "dauntless_banner_team_toughness" },
					{ { num_nearby = 1, target_is_monster = true }, true, "dauntless_banner_monster" },
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate("dauntless_banner", ctx(case[1]))
					assert.equals(case[3], rule, "banner case " .. i)
					assert.equals(case[2], ok, "banner case " .. i)
				end
			end)

			it("drone needs a crowd or an ally rescue", function()
				local cases = {
					{ { num_nearby = 2 }, false, "dauntless_buff_drone_block_few_enemies" },
					{ { num_nearby = 5 }, true, "dauntless_buff_drone_horde" },
					{
						{ num_nearby = 3, ally_interacting = true, ally_interaction_type = "revive" },
						true,
						"dauntless_buff_drone_protect_interactor",
					},
					-- Scanning shields the ally (heuristics_context.lua:16-27) but is not a rescue.
					{
						{ num_nearby = 3, ally_interacting = true, ally_interaction_type = "scanning" },
						false,
						"dauntless_buff_drone_hold",
					},
					{ { num_nearby = 3, melee_count = 3, toughness_pct = 0.2 }, true, "dauntless_buff_drone_peel" },
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate("dauntless_buff_drone", ctx(case[1]))
					assert.equals(case[3], rule, "drone case " .. i)
					assert.equals(case[2], ok, "drone case " .. i)
				end
			end)

			it("prayer is kept for emergencies", function()
				local cases = {
					{ { num_nearby = 0, health_pct = 0.1 }, false, "dauntless_prayer_block_no_enemies" },
					{
						{ num_nearby = 2, melee_count = 2, toughness_pct = 0.2 },
						true,
						"dauntless_prayer_self_emergency",
					},
					{ { num_nearby = 1, health_pct = 0.3 }, true, "dauntless_prayer_low_health" },
					{
						{ num_nearby = 2, ally_interacting = true, ally_interaction_type = "rescue" },
						true,
						"dauntless_prayer_protect_interactor",
					},
					{ { num_nearby = 4, avg_ally_toughness_pct = 0.2 }, true, "dauntless_prayer_team_emergency" },
					{ { num_nearby = 8, melee_count = 3 }, false, "dauntless_prayer_hold" },
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate("dauntless_prayer", ctx(case[1]))
					assert.equals(case[3], rule, "prayer case " .. i)
					assert.equals(case[2], ok, "prayer case " .. i)
				end
			end)

			it("aggressive places the banner on a smaller crowd than conservative", function()
				local context = ctx({ num_nearby = 5, allies_in_coherency = 2 })

				assert.is_true((evaluate("dauntless_banner", context, { preset = "aggressive" })))
				assert.is_false((evaluate("dauntless_banner", context, { preset = "conservative" })))
			end)
		end)
	end

	it("holy grenade goes into a horde and waits out its 15 s cloud", function()
		local horde = { num_nearby = 6, challenge_rating_sum = 4, target_enemy_distance = 8 }
		local function with(overrides)
			local fields = {}
			for k, v in pairs(horde) do
				fields[k] = v
			end
			for k, v in pairs(overrides) do
				fields[k] = v
			end
			return ctx(fields)
		end
		local cases = {
			{ {}, true, "grenade_holy_horde" },
			{ { num_nearby = 3 }, false, "grenade_holy_hold" },
			{ { target_enemy_distance = 2 }, false, "grenade_holy_block_melee_range" },
			{ { seconds_since_last_grenade_charge = 14 }, false, "grenade_holy_block_cloud_active" },
			{ { seconds_since_last_grenade_charge = 16 }, true, "grenade_holy_horde" },
		}
		for i, case in ipairs(cases) do
			local ok, rule = Heuristics.evaluate_grenade_heuristic("dauntless_holy_grenade", with(case[1]))
			assert.equals(case[3], rule, "holy grenade case " .. i)
			assert.equals(case[2], ok, "holy grenade case " .. i)
		end
	end)
end)

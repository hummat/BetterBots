local helper = require("test_helper")
local CombatAbilityIdentity = dofile("scripts/mods/BetterBots/combat_ability_identity.lua")
local Heuristics = helper.load_split_heuristics({
	combat_ability_identity = CombatAbilityIdentity,
})

local ctx = helper.make_context

-- A second instance whose Sisters module gets runtime toggles through wire(), as bootstrap does.
local wired_deps = helper.make_split_heuristics_deps({ combat_ability_identity = CombatAbilityIdentity })
local WiredHeuristics = dofile("scripts/mods/BetterBots/heuristics.lua")
WiredHeuristics.init(wired_deps)
local WiredSisters = wired_deps.sisters_module
local disabled_features = {}
WiredSisters.wire({
	is_feature_enabled = function(name)
		return not disabled_features[name]
	end,
	debug_log = function() end,
	debug_enabled = function()
		return false
	end,
	unit_label = tostring,
	fixed_time = function()
		return 0
	end,
})

-- Faith context as sisters_abilities.augment_context fills it (costs from
-- talent_settings_dauntless.lua: whip 20, syringe 75, banner 100, holy grenade 35).
local function faith(combat_name, combat_cost, grenade_name, grenade_cost, remaining)
	return {
		faith_remaining = remaining,
		faith_max = 100,
		faith_combat_ability = combat_name,
		faith_combat_cost = combat_cost,
		faith_grenade_ability = grenade_name,
		faith_grenade_cost = grenade_cost,
	}
end

local function merged(...)
	local fields = {}
	for i = 1, select("#", ...) do
		for k, v in pairs((select(i, ...))) do
			fields[k] = v
		end
	end
	return ctx(fields)
end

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
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate("dauntless_banner", ctx(case[1]))
					assert.equals(case[3], rule, "banner case " .. i)
					assert.equals(case[2], ok, "banner case " .. i)
				end
			end)

			it("banner goes down for a monster only with banner_vs_monsters and within 10 m", function()
				local talent = { dauntless_ability_banner_vs_monsters = 1 }
				local cases = {
					{ { talents = talent, target_enemy_distance = 6 }, true, "dauntless_banner_monster" },
					{ { talents = talent, target_enemy_distance = 14 }, false, "dauntless_banner_hold" },
					{ { target_enemy_distance = 6 }, false, "dauntless_banner_hold" },
				}
				for i, case in ipairs(cases) do
					local ok, rule =
						evaluate("dauntless_banner", merged({ num_nearby = 1, target_is_monster = true }, case[1]))
					assert.equals(case[3], rule, "banner monster case " .. i)
					assert.equals(case[2], ok, "banner monster case " .. i)
				end
			end)

			it("banner waits while its own banner stands or the team moves on", function()
				local horde = { num_nearby = 6, allies_in_coherency = 2, target_enemy_distance = 6 }
				local moving = { sisters_self_moving = true, allies_within_3m_moving = 1 }
				local cases = {
					{ { own_banner_alive = true }, false, "dauntless_banner_block_active" },
					{ { target_enemy_distance = 12 }, false, "dauntless_banner_block_moving" },
					-- Enemies within 8 m: the fight is here, plant it.
					{ {}, true, "dauntless_banner_horde" },
					{ { allies_within_3m_moving = 0, target_enemy_distance = 12 }, true, "dauntless_banner_horde" },
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate("dauntless_banner", merged(horde, moving, case[1]))
					assert.equals(case[3], rule, "banner block case " .. i)
					assert.equals(case[2], ok, "banner block case " .. i)
				end
				-- The block names carry no "_hold": the testing preset cannot flip them.
				assert.same(
					{ false, "dauntless_banner_block_active" },
					{ evaluate("dauntless_banner", merged(horde, { own_banner_alive = true }), { preset = "testing" }) }
				)
			end)

			it("prayer is not re-cast while its buff is on the bot", function()
				local emergency = { num_nearby = 2, melee_count = 2, toughness_pct = 0.2 }
				local function stacks(count)
					return function(name)
						return name == "dauntless_prayer" and count or 0
					end
				end

				assert.same(
					{ false, "dauntless_prayer_block_active" },
					{ evaluate("dauntless_prayer", merged(emergency, { current_stacks = stacks(1) })) }
				)
				assert.same(
					{ true, "dauntless_prayer_self_emergency" },
					{ evaluate("dauntless_prayer", merged(emergency, { current_stacks = stacks(0) })) }
				)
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

			it("banner and prayer cover a revive the bot is walking into", function()
				local cover = { revive_cover_target = "downed_ally", revive_cover_distance = 5 }
				local cases = {
					{ "dauntless_prayer", { num_nearby = 1 }, true, "dauntless_prayer_revive_cover" },
					{ "dauntless_prayer", { num_nearby = 0 }, false, "dauntless_prayer_block_no_enemies" },
					{ "dauntless_banner", { num_nearby = 3 }, true, "dauntless_banner_revive_cover" },
					{ "dauntless_banner", { num_nearby = 2 }, false, "dauntless_banner_hold" },
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate(case[1], merged(cover, case[2]))
					assert.equals(case[4], rule, "revive cover case " .. i)
					assert.equals(case[3], ok, "revive cover case " .. i)
				end

				local ok, rule = evaluate("dauntless_prayer", ctx({ num_nearby = 1 }))
				assert.is_false(ok)
				assert.equals("dauntless_prayer_hold", rule)
			end)

			it("balanced prayer fires on the pressure the old thresholds missed", function()
				local cases = {
					-- Old balanced: toughness < 0.25, health < 0.35, team < 0.3 with 4 nearby.
					{
						{ num_nearby = 2, melee_count = 2, toughness_pct = 0.3 },
						true,
						"dauntless_prayer_self_emergency",
					},
					{ { num_nearby = 1, health_pct = 0.38 }, true, "dauntless_prayer_low_health" },
					{ { num_nearby = 3, avg_ally_toughness_pct = 0.35 }, true, "dauntless_prayer_team_emergency" },
					{ { num_nearby = 6, toughness_pct = 0.45 }, true, "dauntless_prayer_crowd_pressure" },
					{ { num_nearby = 6, toughness_pct = 0.55 }, false, "dauntless_prayer_hold" },
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate("dauntless_prayer", ctx(case[1]))
					assert.equals(case[3], rule, "prayer retune case " .. i)
					assert.equals(case[2], ok, "prayer retune case " .. i)
				end
			end)

			it("syringe injects an ally in reach that needs it", function()
				local cases = {
					{ { num_nearby = 5 }, false, "dauntless_syringe_block_no_ally" },
					{
						{ syringe_ally_unit = "ally", syringe_ally_needs_help = true, syringe_ally_health_pct = 0.9 },
						true,
						"dauntless_syringe_revive",
					},
					{ { syringe_ally_unit = "ally", syringe_ally_health_pct = 0.2 }, true, "dauntless_syringe_heal" },
					{ { syringe_ally_unit = "ally", syringe_ally_health_pct = 0.3 }, false, "dauntless_syringe_hold" },
					{
						{
							syringe_ally_unit = "ally",
							syringe_ally_health_pct = 0.3,
							talents = { dauntless_ability_syringe_group_heal = 1 },
						},
						true,
						"dauntless_syringe_heal",
					},
					{
						{
							syringe_ally_unit = "ally",
							syringe_ally_health_pct = 0.9,
							syringe_ally_corruption_pct = 0.35,
							talents = { dauntless_ability_syringe_cleanse = 1 },
						},
						true,
						"dauntless_syringe_cleanse",
					},
					{
						{
							syringe_ally_unit = "ally",
							syringe_ally_health_pct = 0.9,
							syringe_ally_corruption_pct = 0.35,
						},
						false,
						"dauntless_syringe_hold",
					},
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate("dauntless_syringe", ctx(case[1]))
					assert.equals(case[3], rule, "syringe case " .. i)
					assert.equals(case[2], ok, "syringe case " .. i)
				end
			end)

			it("testing preset never injects without an ally in reach", function()
				local context = ctx({ num_nearby = 4, target_ally_needs_aid = true })
				local ok, rule = evaluate("dauntless_syringe", context, { preset = "testing" })

				assert.is_false(ok)
				assert.equals("dauntless_syringe_block_no_ally", rule)
			end)

			it("whip lashes a frontal crowd, not enemies beside or behind", function()
				local cases = {
					{ { num_nearby = 6, whip_front_count = 0 }, false, "dauntless_whip_block_no_front" },
					{ { num_nearby = 4, whip_front_count = 3 }, true, "dauntless_whip_crowd" },
					{ { num_nearby = 4, whip_front_count = 2 }, false, "dauntless_whip_hold" },
					{
						{ whip_front_count = 1, target_is_elite_special = true, target_enemy_distance = 5 },
						true,
						"dauntless_whip_stagger_priority",
					},
					{
						{ whip_front_count = 1, target_is_elite_special = true, target_enemy_distance = 8 },
						false,
						"dauntless_whip_hold",
					},
					{
						{ whip_front_count = 1, melee_count = 2, toughness_pct = 0.3 },
						true,
						"dauntless_whip_peel",
					},
					{
						{
							whip_front_count = 2,
							toughness_pct = 0.55,
							talents = { dauntless_ability_whip_replenish_toughness = 1 },
						},
						true,
						"dauntless_whip_replenish_toughness",
					},
					{ { whip_front_count = 2, toughness_pct = 0.55 }, false, "dauntless_whip_hold" },
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate("dauntless_whip", ctx(case[1]))
					assert.equals(case[3], rule, "whip case " .. i)
					assert.equals(case[2], ok, "whip case " .. i)
				end

				assert.is_true((evaluate("dauntless_whip", ctx({ whip_front_count = 2 }), { preset = "aggressive" })))
			end)

			it("a cheap Act of Faith keeps the faith a dearer one in the other slot needs", function()
				local crowd = { num_nearby = 5, whip_front_count = 4 }
				local cases = {
					-- whip (20) next to banner (100): 90 - 20 < 100
					{
						faith("dauntless_whip", 20, "dauntless_banner", 100, 90),
						false,
						"dauntless_whip_block_faith_reserve",
					},
					-- full pool regenerates nothing: spending is the only way forward
					{ faith("dauntless_whip", 20, "dauntless_banner", 100, 100), true, "dauntless_whip_crowd" },
					-- whip next to holy grenade: same tier, no reserve
					{ faith("dauntless_whip", 20, "dauntless_holy_grenade", 35, 25), true, "dauntless_whip_crowd" },
					-- whip in the blitz slot next to a syringe (75): 100 - 20 >= 75 at 95
					{ faith("dauntless_syringe", 75, "dauntless_whip", 20, 95), true, "dauntless_whip_crowd" },
					{
						faith("dauntless_syringe", 75, "dauntless_whip", 20, 90),
						false,
						"dauntless_whip_block_faith_reserve",
					},
				}
				for i, case in ipairs(cases) do
					local ok, rule = evaluate("dauntless_whip", merged(crowd, case[1]))
					assert.equals(case[3], rule, "reserve case " .. i)
					assert.equals(case[2], ok, "reserve case " .. i)
				end
			end)

			it("a downed ally overrides the reserve, a top-up does not", function()
				local reserve = faith("dauntless_syringe", 75, "dauntless_banner", 100, 80)
				local downed = { syringe_ally_unit = "ally", syringe_ally_needs_help = true }
				local hurt = { syringe_ally_unit = "ally", syringe_ally_health_pct = 0.1 }

				assert.same(
					{ true, "dauntless_syringe_revive" },
					{ evaluate("dauntless_syringe", merged(reserve, downed)) }
				)
				assert.same(
					{ false, "dauntless_syringe_block_faith_reserve" },
					{ evaluate("dauntless_syringe", merged(reserve, hurt)) }
				)
				-- Every emergency bypasses the reserve: here drone peel and drone rescue cover.
				local drone = faith("dauntless_buff_drone", 50, "dauntless_banner", 100, 60)
				assert.same({ true, "dauntless_buff_drone_peel" }, {
					evaluate(
						"dauntless_buff_drone",
						merged(drone, { num_nearby = 3, melee_count = 3, toughness_pct = 0.2 })
					),
				})
				assert.same({ true, "dauntless_buff_drone_protect_interactor" }, {
					evaluate(
						"dauntless_buff_drone",
						merged(drone, { num_nearby = 3, ally_interacting = true, ally_interaction_type = "revive" })
					),
				})
				assert.same(
					{ false, "dauntless_buff_drone_block_faith_reserve" },
					{ evaluate("dauntless_buff_drone", merged(drone, { num_nearby = 5 })) }
				)
				-- The banner outranks the syringe, so the banner never waits for it.
				local banner = faith("dauntless_banner", 100, "dauntless_syringe", 75, 100)
				assert.is_true(
					(evaluate("dauntless_banner", merged(banner, { num_nearby = 6, allies_in_coherency = 2 })))
				)
			end)

			it("testing preset cannot flip a faith reserve block", function()
				local context =
					merged({ whip_front_count = 4 }, faith("dauntless_whip", 20, "dauntless_banner", 100, 50))
				local ok, rule = evaluate("dauntless_whip", context, { preset = "testing" })

				assert.is_false(ok)
				assert.equals("dauntless_whip_block_faith_reserve", rule)
			end)

			it("aggressive places the banner on a smaller crowd than conservative", function()
				local context = ctx({ num_nearby = 5, allies_in_coherency = 2 })

				assert.is_true((evaluate("dauntless_banner", context, { preset = "aggressive" })))
				assert.is_false((evaluate("dauntless_banner", context, { preset = "conservative" })))
			end)
		end)
	end

	-- #123 regression: on the testing preset a lone grenadier 23-30 m out with nothing nearby
	-- made the bot wield, hold and drop the throw every 5.5 s; the hold rule was flipped by
	-- the testing override (grenade_holy_hold->testing_profile_priority).
	it("holy grenade on the testing preset does not commit without a crowd in its arc", function()
		local far =
			ctx({ num_nearby = 0, special_count = 1, target_is_elite_special = true, target_enemy_distance = 27 })
		local near =
			ctx({ num_nearby = 0, special_count = 1, target_is_elite_special = true, target_enemy_distance = 12 })

		assert.same(
			{ false, "grenade_holy_block_out_of_range" },
			{ Heuristics.evaluate_grenade_heuristic("dauntless_holy_grenade", far, { preset = "testing" }) }
		)
		assert.same(
			{ false, "grenade_holy_block_no_crowd" },
			{ Heuristics.evaluate_grenade_heuristic("dauntless_holy_grenade", near, { preset = "testing" }) }
		)
	end)

	it("holy grenade keeps the faith a banner in the combat slot needs", function()
		local horde = { num_nearby = 6, challenge_rating_sum = 4, target_enemy_distance = 8 }
		local held = merged(horde, faith("dauntless_banner", 100, "dauntless_holy_grenade", 35, 80))
		local full = merged(horde, faith("dauntless_banner", 100, "dauntless_holy_grenade", 35, 100))

		assert.same(
			{ false, "dauntless_holy_grenade_block_faith_reserve" },
			{ Heuristics.evaluate_grenade_heuristic("dauntless_holy_grenade", held) }
		)
		assert.same(
			{ true, "grenade_holy_horde" },
			{ Heuristics.evaluate_grenade_heuristic("dauntless_holy_grenade", full) }
		)
	end)

	it("faith reserve setting off lets the cheap slot spend freely", function()
		local context = merged({ whip_front_count = 4 }, faith("dauntless_whip", 20, "dauntless_banner", 100, 50))

		disabled_features.dauntless_faith_reserve = true
		local ok, rule = WiredHeuristics.evaluate_item_heuristic("dauntless_whip", context)
		disabled_features.dauntless_faith_reserve = nil

		assert.is_true(ok)
		assert.equals("dauntless_whip_crowd", rule)
		assert.same(
			{ false, "dauntless_whip_block_faith_reserve" },
			{ WiredHeuristics.evaluate_item_heuristic("dauntless_whip", context) }
		)
	end)

	it("second whip lash only while the frontal crowd persists and faith allows", function()
		local cases = {
			{ { whip_front_count = 3 }, true, "dauntless_whip_second_lash" },
			{ { whip_front_count = 2 }, false, "dauntless_whip_block_second_lash_few" },
			{
				merged({ whip_front_count = 5 }, faith("dauntless_whip", 20, "dauntless_banner", 100, 70)),
				false,
				"dauntless_whip_block_faith_reserve",
			},
		}
		for i, case in ipairs(cases) do
			local context = case[1].num_nearby and case[1] or ctx(case[1])
			local ok, rule = WiredSisters.whip_second_lash(context)
			assert.equals(case[3], rule, "second lash case " .. i)
			assert.equals(case[2], ok, "second lash case " .. i)
		end
		assert.is_true((WiredSisters.whip_second_lash(ctx({ whip_front_count = 2, preset = "aggressive" }))))
	end)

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

	it("holy grenade smoke goes on a ranged group only with holy_grenade_smoke", function()
		local smoke = { dauntless_ability_holy_grenade_smoke = 1 }
		local base = { num_nearby = 3, ranged_count = 3, target_enemy_distance = 12 }
		local function with(overrides)
			local fields = {}
			for k, v in pairs(base) do
				fields[k] = v
			end
			for k, v in pairs(overrides) do
				fields[k] = v
			end
			return ctx(fields)
		end
		local cases = {
			{ { talents = smoke }, true, "grenade_holy_smoke" },
			{ {}, false, "grenade_holy_hold" },
			{ { talents = smoke, ranged_count = 2 }, false, "grenade_holy_hold" },
			{ { talents = smoke, target_enemy_distance = 2 }, false, "grenade_holy_block_melee_range" },
			{ { talents = smoke, seconds_since_last_grenade_charge = 5 }, false, "grenade_holy_block_cloud_active" },
		}
		for i, case in ipairs(cases) do
			local ok, rule = Heuristics.evaluate_grenade_heuristic("dauntless_holy_grenade", with(case[1]))
			assert.equals(case[3], rule, "holy grenade case " .. i)
			assert.equals(case[2], ok, "holy grenade case " .. i)
		end
	end)
end)

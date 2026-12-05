local HumanLikeness = dofile("scripts/mods/BetterBots/human_likeness.lua")

describe("human_likeness", function()
	it("warns once when the bot settings reaction-time API is missing", function()
		local warnings = {}

		HumanLikeness.init({
			mod = {
				warning = function(_, message)
					warnings[#warnings + 1] = message
				end,
			},
			get_timing_config = function()
				return {
					enabled = true,
					reaction_min = 2,
					reaction_max = 4,
					defensive_jitter_min_s = 0.10,
					defensive_jitter_max_s = 0.25,
					opportunistic_jitter_min_s = 0.25,
					opportunistic_jitter_max_s = 0.70,
				}
			end,
			get_pressure_leash_config = function()
				return { enabled = false }
			end,
		})

		HumanLikeness.patch_bot_settings({})
		HumanLikeness.patch_bot_settings({})

		assert.equals(1, #warnings)
		assert.is_truthy(warnings[1]:find("opportunity_target_reaction_times", 1, true))
	end)

	it("patches opportunity target reaction times from the medium timing profile", function()
		local BotSettings = {
			opportunity_target_reaction_times = {
				normal = { min = 10, max = 20 },
			},
		}

		HumanLikeness.init({
			get_timing_config = function()
				return {
					enabled = true,
					reaction_min = 2,
					reaction_max = 4,
					defensive_jitter_min_s = 0.10,
					defensive_jitter_max_s = 0.25,
					opportunistic_jitter_min_s = 0.25,
					opportunistic_jitter_max_s = 0.70,
				}
			end,
			get_pressure_leash_config = function()
				return { enabled = false }
			end,
		})
		HumanLikeness.patch_bot_settings(BotSettings)

		assert.equals(2, BotSettings.opportunity_target_reaction_times.normal.min)
		assert.equals(4, BotSettings.opportunity_target_reaction_times.normal.max)
	end)

	it("leaves reaction times unchanged when the timing profile is off", function()
		local BotSettings = {
			opportunity_target_reaction_times = {
				normal = { min = 10, max = 20 },
			},
		}

		HumanLikeness.init({
			get_timing_config = function()
				return {
					enabled = false,
					reaction_min = 10,
					reaction_max = 20,
					defensive_jitter_min_s = 0,
					defensive_jitter_max_s = 0,
					opportunistic_jitter_min_s = 0,
					opportunistic_jitter_max_s = 0,
				}
			end,
			get_pressure_leash_config = function()
				return { enabled = false }
			end,
		})
		HumanLikeness.patch_bot_settings(BotSettings)

		assert.equals(10, BotSettings.opportunity_target_reaction_times.normal.min)
		assert.equals(20, BotSettings.opportunity_target_reaction_times.normal.max)
	end)

	it("restores original reaction times when toggled off after patching", function()
		local enabled = true
		local BotSettings = {
			opportunity_target_reaction_times = {
				normal = { min = 10, max = 20 },
			},
		}

		HumanLikeness.init({
			get_timing_config = function()
				if enabled then
					return {
						enabled = true,
						reaction_min = 2,
						reaction_max = 4,
						defensive_jitter_min_s = 0.10,
						defensive_jitter_max_s = 0.25,
						opportunistic_jitter_min_s = 0.25,
						opportunistic_jitter_max_s = 0.70,
					}
				end

				return {
					enabled = false,
					reaction_min = 10,
					reaction_max = 20,
					defensive_jitter_min_s = 0,
					defensive_jitter_max_s = 0,
					opportunistic_jitter_min_s = 0,
					opportunistic_jitter_max_s = 0,
				}
			end,
			get_pressure_leash_config = function()
				return { enabled = false }
			end,
		})
		HumanLikeness.patch_bot_settings(BotSettings)

		enabled = false
		HumanLikeness.patch_bot_settings(BotSettings)

		assert.equals(10, BotSettings.opportunity_target_reaction_times.normal.min)
		assert.equals(20, BotSettings.opportunity_target_reaction_times.normal.max)
	end)

	it("restores true vanilla reaction times after a hot reload (#116)", function()
		-- A reload re-runs patch_bot_settings against already patched values;
		-- without a baseline that outlives the load, 2/4 becomes the "vanilla"
		-- restore target and toggling the feature off never comes back to 10/20.
		local store = setmetatable({}, { __mode = "k" })
		local function pristine_engine_value(target, key)
			local captured = store[target]
			if not captured then
				captured = {}
				store[target] = captured
			end
			if captured[key] == nil then
				captured[key] = target[key]
			end

			return captured[key]
		end

		local BotSettings = {
			opportunity_target_reaction_times = {
				normal = { min = 10, max = 20 },
			},
		}
		local enabled = true
		local function load_and_patch()
			local Reloaded = dofile("scripts/mods/BetterBots/human_likeness.lua")
			Reloaded.init({
				pristine_engine_value = pristine_engine_value,
				get_timing_config = function()
					return {
						enabled = enabled,
						reaction_min = 2,
						reaction_max = 4,
						defensive_jitter_min_s = 0.10,
						defensive_jitter_max_s = 0.25,
						opportunistic_jitter_min_s = 0.25,
						opportunistic_jitter_max_s = 0.70,
					}
				end,
				get_pressure_leash_config = function()
					return { enabled = false }
				end,
			})
			Reloaded.patch_bot_settings(BotSettings)

			return Reloaded
		end

		load_and_patch()
		local Reloaded = load_and_patch()

		enabled = false
		Reloaded.patch_bot_settings(BotSettings)

		assert.equals(10, BotSettings.opportunity_target_reaction_times.normal.min)
		assert.equals(20, BotSettings.opportunity_target_reaction_times.normal.max)
	end)

	it("classifies emergency rules as immediate timing", function()
		HumanLikeness.init({})

		assert.equals("immediate", HumanLikeness.jitter_bucket_for_rule("zealot_stealth_emergency"))
		assert.equals("immediate", HumanLikeness.jitter_bucket_for_rule("ogryn_charge_escape"))
		assert.equals("immediate", HumanLikeness.jitter_bucket_for_rule("psyker_shout_high_peril"))
	end)

	it("classifies survival pressure rules as defensive timing", function()
		HumanLikeness.init({})

		assert.equals("defensive", HumanLikeness.jitter_bucket_for_rule("veteran_voc_critical_toughness"))
		assert.equals("defensive", HumanLikeness.jitter_bucket_for_rule("drone_overwhelmed"))
		assert.equals("defensive", HumanLikeness.jitter_bucket_for_rule("force_field_pressure"))
	end)

	it("classifies target-selection rules as opportunistic timing", function()
		HumanLikeness.init({})

		assert.equals("opportunistic", HumanLikeness.jitter_bucket_for_rule("ogryn_charge_priority_target"))
		assert.equals("opportunistic", HumanLikeness.jitter_bucket_for_rule("adamant_charge_density"))
	end)

	it("returns defensive jitter from the timing config", function()
		HumanLikeness.init({
			get_timing_config = function()
				return {
					enabled = true,
					reaction_min = 2,
					reaction_max = 4,
					defensive_jitter_min_s = 0.10,
					defensive_jitter_max_s = 0.25,
					opportunistic_jitter_min_s = 0.25,
					opportunistic_jitter_max_s = 0.70,
				}
			end,
		})

		local delay = HumanLikeness.random_ability_jitter_delay("veteran_voc_critical_toughness")
		assert.is_true(delay >= 0.10)
		assert.is_true(delay <= 0.25)
	end)

	it("returns opportunistic jitter from the timing config", function()
		HumanLikeness.init({
			get_timing_config = function()
				return {
					enabled = true,
					reaction_min = 2,
					reaction_max = 4,
					defensive_jitter_min_s = 0.10,
					defensive_jitter_max_s = 0.25,
					opportunistic_jitter_min_s = 0.25,
					opportunistic_jitter_max_s = 0.70,
				}
			end,
		})

		local delay = HumanLikeness.random_ability_jitter_delay("ogryn_charge_priority_target")
		assert.is_true(delay >= 0.25)
		assert.is_true(delay <= 0.70)
	end)

	it("only bypasses immediate jitter when timing is enabled", function()
		HumanLikeness.init({
			get_timing_config = function()
				return {
					enabled = true,
					reaction_min = 2,
					reaction_max = 4,
					defensive_jitter_min_s = 0.10,
					defensive_jitter_max_s = 0.25,
					opportunistic_jitter_min_s = 0.25,
					opportunistic_jitter_max_s = 0.70,
				}
			end,
		})

		assert.is_true(HumanLikeness.should_bypass_ability_jitter("zealot_stealth_emergency"))
		assert.is_false(HumanLikeness.should_bypass_ability_jitter("veteran_voc_critical_toughness"))
		assert.is_false(HumanLikeness.should_bypass_ability_jitter("ogryn_charge_priority_target"))
	end)

	it("bypasses non-emergency jitter and leash scaling when both profiles are off", function()
		HumanLikeness.init({
			get_timing_config = function()
				return {
					enabled = false,
					reaction_min = 10,
					reaction_max = 20,
					defensive_jitter_min_s = 0,
					defensive_jitter_max_s = 0,
					opportunistic_jitter_min_s = 0,
					opportunistic_jitter_max_s = 0,
				}
			end,
			get_pressure_leash_config = function()
				return {
					enabled = false,
					start_rating = 12,
					full_rating = 30,
					scale_multiplier = 0.65,
					floor_m = 7,
				}
			end,
		})

		assert.is_true(HumanLikeness.should_bypass_ability_jitter("psyker_shout_mixed_pack"))
		assert.equals(20, HumanLikeness.scale_engage_leash(20, 30))
	end)

	it("uses the pressure leash profile to scale engage range", function()
		HumanLikeness.init({
			get_pressure_leash_config = function()
				return {
					enabled = true,
					start_rating = 12,
					full_rating = 30,
					scale_multiplier = 0.65,
					floor_m = 7,
				}
			end,
		})

		assert.equals(20, HumanLikeness.scale_engage_leash(20, 0))
		assert.is_true(HumanLikeness.scale_engage_leash(20, 20) < 20)
		assert.equals(13, HumanLikeness.scale_engage_leash(20, 30))
	end)

	describe("skill adaptation factor (#122)", function()
		local MEDIUM = {
			enabled = true,
			reaction_min = 2,
			reaction_max = 4,
			defensive_jitter_min_s = 0.10,
			defensive_jitter_max_s = 0.25,
			opportunistic_jitter_min_s = 0.25,
			opportunistic_jitter_max_s = 0.70,
		}
		local factor
		local SEED = 7

		-- Base delay the timing profile alone gives for the seeded draw.
		local function seeded_base_delay(min_s, max_s)
			math.randomseed(SEED)
			return min_s + (max_s - min_s) * math.random()
		end

		local function seeded_delay(rule)
			math.randomseed(SEED)
			return HumanLikeness.random_ability_jitter_delay(rule)
		end

		local function make_bot_settings()
			return {
				opportunity_target_reaction_times = {
					normal = { min = 10, max = 20 },
				},
			}
		end

		local function init_with_factor()
			HumanLikeness.init({
				get_timing_config = function()
					return MEDIUM
				end,
				get_pressure_leash_config = function()
					return { enabled = false }
				end,
				skill_reaction_factor = function()
					return factor
				end,
			})
		end

		before_each(function()
			factor = 1
		end)

		it("factor 1 leaves the timing profile values and jitter untouched", function()
			init_with_factor()
			local BotSettings = make_bot_settings()
			HumanLikeness.patch_bot_settings(BotSettings)

			assert.equals(2, BotSettings.opportunity_target_reaction_times.normal.min)
			assert.equals(4, BotSettings.opportunity_target_reaction_times.normal.max)
			assert.is_near(seeded_base_delay(0.25, 0.70), seeded_delay("ogryn_charge_priority_target"), 1e-9)
			assert.is_near(seeded_base_delay(0.10, 0.25), seeded_delay("drone_overwhelmed"), 1e-9)
		end)

		it("scales reaction times to whole seconds and jitter by the factor", function()
			factor = 1.5
			init_with_factor()
			local BotSettings = make_bot_settings()
			HumanLikeness.patch_bot_settings(BotSettings)

			assert.equals(3, BotSettings.opportunity_target_reaction_times.normal.min)
			assert.equals(6, BotSettings.opportunity_target_reaction_times.normal.max)
			assert.is_near(seeded_base_delay(0.25, 0.70) * 1.5, seeded_delay("ogryn_charge_priority_target"), 1e-9)

			factor = 0.75
			HumanLikeness.patch_bot_settings(BotSettings)

			assert.equals(2, BotSettings.opportunity_target_reaction_times.normal.min)
			assert.equals(3, BotSettings.opportunity_target_reaction_times.normal.max)
			assert.is_near(seeded_base_delay(0.25, 0.70) * 0.75, seeded_delay("ogryn_charge_priority_target"), 1e-9)
		end)

		it("clamps an out-of-range factor", function()
			factor = 10
			init_with_factor()
			local BotSettings = make_bot_settings()
			HumanLikeness.patch_bot_settings(BotSettings)

			assert.equals(4, BotSettings.opportunity_target_reaction_times.normal.min)
			assert.equals(8, BotSettings.opportunity_target_reaction_times.normal.max)
			assert.is_near(seeded_base_delay(0.25, 0.70) * 2, seeded_delay("ogryn_charge_priority_target"), 1e-9)
		end)

		it("restores the profile values when the factor returns to 1", function()
			factor = 1.5
			init_with_factor()
			local BotSettings = make_bot_settings()
			HumanLikeness.patch_bot_settings(BotSettings)

			factor = 1
			HumanLikeness.patch_bot_settings(BotSettings)

			assert.equals(2, BotSettings.opportunity_target_reaction_times.normal.min)
			assert.equals(4, BotSettings.opportunity_target_reaction_times.normal.max)
		end)

		it("restores vanilla reaction times when the timing profile is off, whatever the factor", function()
			factor = 1.5
			local enabled = true
			HumanLikeness.init({
				get_timing_config = function()
					if enabled then
						return MEDIUM
					end
					return { enabled = false }
				end,
				get_pressure_leash_config = function()
					return { enabled = false }
				end,
				skill_reaction_factor = function()
					return factor
				end,
			})
			local BotSettings = make_bot_settings()
			HumanLikeness.patch_bot_settings(BotSettings)

			enabled = false
			HumanLikeness.patch_bot_settings(BotSettings)

			assert.equals(10, BotSettings.opportunity_target_reaction_times.normal.min)
			assert.equals(20, BotSettings.opportunity_target_reaction_times.normal.max)
		end)
	end)
end)

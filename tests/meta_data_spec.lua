local MetaData = dofile("scripts/mods/BetterBots/meta_data.lua")

local function make_mock_mod()
	local messages = {}
	return {
		echo = function(_, msg)
			messages[#messages + 1] = msg
		end,
		messages = messages,
	}
end

local function noop_debug_log() end

describe("meta_data", function()
	before_each(function()
		MetaData.init({
			mod = make_mock_mod(),
			patched_ability_templates = {},
			debug_log = noop_debug_log,
			debug_enabled = function()
				return false
			end,
			META_PATCH_VERSION = 1,
		})
	end)

	describe("inject", function()
		it("does not echo to screen when debug is disabled", function()
			local mock_mod = make_mock_mod()
			MetaData.init({
				mod = mock_mod,
				patched_ability_templates = {},
				debug_log = noop_debug_log,
				debug_enabled = function()
					return false
				end,
				META_PATCH_VERSION = 1,
			})

			MetaData.inject({ zealot_dash = {} })

			assert.equals(0, #mock_mod.messages, "inject must not echo with debug disabled")
		end)

		it("reports injections through debug_log when debug is enabled", function()
			local mock_mod = make_mock_mod()
			local debug_logs = {}
			MetaData.init({
				mod = mock_mod,
				patched_ability_templates = {},
				debug_log = function(key, _t, message)
					debug_logs[#debug_logs + 1] = { key = key, message = message }
				end,
				debug_enabled = function()
					return true
				end,
				META_PATCH_VERSION = 1,
			})

			MetaData.inject({ zealot_dash = {} })

			assert.equals(0, #mock_mod.messages, "inject must never echo to screen")
			local found = false
			for i = 1, #debug_logs do
				if debug_logs[i].key:find("meta_data_injected:zealot_dash", 1, true) then
					found = true
				end
			end
			assert.is_true(found, "injection must be reported via debug_log")
		end)

		it("injects meta_data for tier 2 templates", function()
			local templates = {
				zealot_dash = {},
				ogryn_charge = {},
				psyker_shout = {},
			}

			MetaData.inject(templates)

			assert.is_table(templates.zealot_dash.ability_meta_data)
			assert.equals("aim_pressed", templates.zealot_dash.ability_meta_data.activation.action_input)
			assert.is_table(templates.ogryn_charge.ability_meta_data)
			assert.is_table(templates.psyker_shout.ability_meta_data)
		end)

		it("does not overwrite existing meta_data", function()
			local existing = { activation = { action_input = "custom" } }
			local templates = {
				zealot_dash = { ability_meta_data = existing },
			}

			MetaData.inject(templates)

			assert.equals(existing, templates.zealot_dash.ability_meta_data)
		end)

		it("leaves vanilla veteran meta_data on the engine template", function()
			local vanilla_meta = {
				activation = { action_input = "stance_pressed" },
			}
			local templates = {
				veteran_combat_ability = { ability_meta_data = vanilla_meta },
				veteran_stealth_combat_ability = {
					ability_meta_data = { activation = { action_input = "stance_pressed" } },
				},
			}

			MetaData.inject(templates)

			assert.equals(vanilla_meta, templates.veteran_combat_ability.ability_meta_data)
			assert.equals("stance_pressed", templates.veteran_combat_ability.ability_meta_data.activation.action_input)
			assert.equals(
				"stance_pressed",
				templates.veteran_stealth_combat_ability.ability_meta_data.activation.action_input
			)
		end)

		it("is idempotent for the same table", function()
			local templates = { zealot_dash = {} }

			MetaData.inject(templates)
			local first_meta = templates.zealot_dash.ability_meta_data

			MetaData.inject(templates)
			assert.equals(first_meta, templates.zealot_dash.ability_meta_data)
		end)

		it("ignores templates not in the tier 2 list", function()
			local templates = {
				some_unknown_ability = {},
			}

			MetaData.inject(templates)

			assert.is_nil(templates.some_unknown_ability.ability_meta_data)
		end)

		it("handles missing template gracefully", function()
			local templates = {}

			assert.has_no.errors(function()
				MetaData.inject(templates)
			end)
		end)
	end)

	describe("resolve", function()
		it("returns the mod-owned veteran override instead of the vanilla template meta_data", function()
			local templates = {
				veteran_combat_ability = {
					ability_meta_data = { activation = { action_input = "stance_pressed" } },
				},
				veteran_stealth_combat_ability = {
					ability_meta_data = { activation = { action_input = "stance_pressed" } },
				},
			}
			MetaData.inject(templates)

			local veteran = MetaData.resolve("veteran_combat_ability", templates.veteran_combat_ability)
			local stealth = MetaData.resolve("veteran_stealth_combat_ability", templates.veteran_stealth_combat_ability)

			assert.equals("combat_ability_pressed", veteran.activation.action_input)
			assert.equals(0.075, veteran.activation.min_hold_time)
			assert.equals("combat_ability_released", veteran.wait_action.action_input)
			assert.equals("combat_ability_pressed", stealth.activation.action_input)
			assert.equals("stance_pressed", templates.veteran_combat_ability.ability_meta_data.activation.action_input)
		end)

		it("returns the template meta_data for templates without an override", function()
			local templates = { zealot_dash = {} }
			MetaData.inject(templates)

			assert.equals(
				templates.zealot_dash.ability_meta_data,
				MetaData.resolve("zealot_dash", templates.zealot_dash)
			)
			assert.equals("aim_pressed", MetaData.resolve("zealot_dash", templates.zealot_dash).activation.action_input)
		end)

		it("returns nil when the template is missing and has no override", function()
			assert.is_nil(MetaData.resolve("some_unknown_ability", nil))
		end)
	end)
end)

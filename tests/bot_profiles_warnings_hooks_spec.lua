-- bot_profiles: the overwrite guard's catalog warnings and missing-module paths, the set_profile
-- hook and the bot name fallback. Fixtures live in bot_profiles_helper.lua.
local H = require("tests.bot_profiles_helper")
local engine_profile_parser = H.engine_profile_parser
local fake_archetype = H.fake_archetype
local mock_mod = H.mock_mod
local BotProfiles = H.BotProfiles
local BotProfileTemplates = H.BotProfileTemplates
local all_expected_curio_defs = H.all_expected_curio_defs
local S = H.state

describe("bot_profiles", function()
	before_each(function()
		S.mock_settings = {}
		S.debug_logs = {}
		S.echo_messages = {}
		S.debug_enabled_result = false
		BotProfiles.reset()
	end)

	describe("profile overwrite guard (#65)", function()
		it("warns about each trait or perk id the item catalog lacks", function()
			-- MasterItems._validate_overrides drops unknown override ids silently, so a misspelled
			-- blessing would ship a bot without it.
			local saved_require = require
			local warnings = {}
			local template = BotProfileTemplates.DEFAULT_PROFILE_TEMPLATES.zealot
			local missing_id = template.weapon_overrides.slot_primary.traits[1].id

			local ok, err = pcall(function()
				local catalog = all_expected_curio_defs()
				local function add_ids(overrides)
					for _, kind in ipairs({ "traits", "perks" }) do
						for _, entry in ipairs(overrides[kind] or {}) do
							catalog[entry.id] = { id = entry.id }
						end
					end
				end
				for _, overrides in pairs(template.weapon_overrides) do
					add_ids(overrides)
				end
				for _, curio in ipairs(template.curios) do
					add_ids(curio)
				end
				catalog[missing_id] = nil

				local fake_master_items = {
					get_cached = function()
						return catalog
					end,
					get_item_or_fallback = function(item_id)
						return { name = item_id, source = "fallback" }
					end,
					get_item_instance = function(gear)
						return { name = gear.masterDataInstance.id, source = "instance" }
					end,
				}
				local fake_archetypes = { zealot = fake_archetype("zealot", "human") }

				rawset(_G, "require", function(modname)
					if modname == "scripts/backend/master_items" then
						return fake_master_items
					end
					if modname == "scripts/utilities/local_profile_backend_parser" then
						return engine_profile_parser
					end
					if modname == "scripts/settings/archetype/archetypes" then
						return fake_archetypes
					end
					if modname == "scripts/settings/equipment/weapon_templates/weapon_templates" then
						return {
							thunderhammer_2h_p1_m1 = { base_stats = { damage_stat = {} } },
							bolter_p1_m1 = { base_stats = { damage_stat = {} } },
						}
					end
					return saved_require(modname)
				end)

				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = {
						get = mock_mod.get,
						hook = mock_mod.hook,
						echo = mock_mod.echo,
						warning = function(_self, msg)
							warnings[#warnings + 1] = msg
						end,
					},
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.reset()

				S.mock_settings.bot_slot_1_profile = "zealot"
				S.mock_settings.bot_weapon_quality = "max"

				local _, swapped = Profiles.resolve_profile({
					archetype = "veteran",
					loadout = {
						slot_primary = "bot_combatsword_linesman_p1",
						slot_secondary = "bot_lasgun_killshot",
					},
					visual_loadout = {},
					loadout_item_ids = {},
					loadout_item_data = {},
					talents = {},
					bot_gestalts = { melee = "linesman", ranged = "killshot" },
				})

				assert.is_true(swapped, "a dropped blessing must not block the profile swap")
				local catalog_warnings = {}
				for _, message in ipairs(warnings) do
					if message:find("item catalog", 1, true) then
						catalog_warnings[#catalog_warnings + 1] = message
					end
				end
				assert.equals(
					1,
					#catalog_warnings,
					"one warning for the one missing id; got: [" .. table.concat(warnings, " | ") .. "]"
				)
				assert.truthy(catalog_warnings[1]:find(missing_id, 1, true), catalog_warnings[1])
				assert.truthy(catalog_warnings[1]:find("slot_primary", 1, true), catalog_warnings[1])
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		it("still swaps and warns when the weapon_templates engine module is unavailable", function()
			-- Guards against Fatshark renaming the weapon_templates content path:
			-- a failing require must not throw through the add_bot hook.
			local saved_require = require
			local warnings = {}

			local ok, err = pcall(function()
				local seen_gears = {}
				local fake_master_items = {
					get_cached = function()
						return all_expected_curio_defs()
					end,
					get_item_or_fallback = function(item_id)
						return { name = item_id, source = "fallback" }
					end,
					get_item_instance = function(gear)
						local slot_name = gear.slots and gear.slots[1]
						seen_gears[slot_name] = gear
						return { name = gear.masterDataInstance.id, source = "instance" }
					end,
				}
				local fake_archetypes = { zealot = fake_archetype("zealot", "human") }

				rawset(_G, "require", function(modname)
					if modname == "scripts/backend/master_items" then
						return fake_master_items
					end
					if modname == "scripts/utilities/local_profile_backend_parser" then
						return engine_profile_parser
					end
					if modname == "scripts/settings/archetype/archetypes" then
						return fake_archetypes
					end
					if modname == "scripts/settings/equipment/weapon_templates/weapon_templates" then
						error("weapon_templates path changed in patch X.Y")
					end
					return saved_require(modname)
				end)

				local warn_mod = {
					get = mock_mod.get,
					hook = mock_mod.hook,
					echo = mock_mod.echo,
					warning = function(_self, msg)
						warnings[#warnings + 1] = msg
					end,
				}

				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = warn_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.reset()

				S.mock_settings.bot_slot_1_profile = "zealot"
				S.mock_settings.bot_weapon_quality = "max"

				local vanilla = {
					archetype = "veteran",
					loadout = {
						slot_primary = "bot_combatsword_linesman_p1",
						slot_secondary = "bot_lasgun_killshot",
					},
					visual_loadout = {},
					loadout_item_ids = {},
					loadout_item_data = {},
					talents = {},
					bot_gestalts = { melee = "linesman", ranged = "killshot" },
				}
				local resolved, swapped = Profiles.resolve_profile(vanilla)

				assert.is_true(swapped, "must still swap weapons when weapon_templates is unavailable")
				assert.equals("instance", resolved.loadout.slot_primary.source)
				assert.equals("instance", resolved.loadout.slot_secondary.source)
				-- base_stats fallback: empty array (the loop didn't execute), not nil.
				assert.is_table(seen_gears.slot_primary.masterDataInstance.overrides.base_stats)
				assert.equals(0, #seen_gears.slot_primary.masterDataInstance.overrides.base_stats)

				local saw_warning = false
				for i = 1, #warnings do
					if warnings[i]:find("weapon_templates engine module unavailable", 1, true) then
						saw_warning = true
						break
					end
				end
				assert.is_true(
					saw_warning,
					"must warn once when the weapon_templates require fails; got: ["
						.. table.concat(warnings, " | ")
						.. "]"
				)
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		it("skips a curio slot whose master_item_id is missing and warns about it", function()
			local saved_require = require
			local warnings = {}

			local ok, err = pcall(function()
				local seen_gears = {}
				local fake_master_items = {
					get_cached = function()
						return all_expected_curio_defs()
					end,
					get_item_or_fallback = function(item_id)
						return { name = item_id, source = "fallback" }
					end,
					get_item_instance = function(gear)
						local slot_name = gear.slots and gear.slots[1]
						seen_gears[slot_name] = gear
						return { name = gear.masterDataInstance.id, source = "instance" }
					end,
				}
				local fake_archetypes = { zealot = fake_archetype("zealot", "human") }

				rawset(_G, "require", function(modname)
					if modname == "scripts/backend/master_items" then
						return fake_master_items
					end
					if modname == "scripts/utilities/local_profile_backend_parser" then
						return engine_profile_parser
					end
					if modname == "scripts/settings/archetype/archetypes" then
						return fake_archetypes
					end
					if modname == "scripts/settings/equipment/weapon_templates/weapon_templates" then
						return {
							thunderhammer_2h_p1_m1 = { base_stats = { damage_stat = {} } },
							bolter_p1_m1 = { base_stats = { damage_stat = {} } },
						}
					end
					return saved_require(modname)
				end)

				local warn_mod = {
					get = mock_mod.get,
					hook = mock_mod.hook,
					echo = mock_mod.echo,
					warning = function(_self, msg)
						warnings[#warnings + 1] = msg
					end,
				}

				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = warn_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.reset()

				-- Rewrite one shipped curio's master_item_id to nil before resolution.
				local profiles_table = Profiles._get_profiles()
				profiles_table.zealot.curios[2].master_item_id = nil

				S.mock_settings.bot_slot_1_profile = "zealot"
				S.mock_settings.bot_weapon_quality = "max"

				local vanilla = {
					archetype = "veteran",
					loadout = {
						slot_primary = "bot_combatsword_linesman_p1",
						slot_secondary = "bot_lasgun_killshot",
					},
					visual_loadout = {},
					loadout_item_ids = {},
					loadout_item_data = {},
					talents = {},
					bot_gestalts = { melee = "linesman", ranged = "killshot" },
				}
				local resolved, swapped = Profiles.resolve_profile(vanilla)

				assert.is_true(swapped, "weapon resolution still succeeds; curio is skipped, not fatal")
				assert.is_nil(seen_gears.slot_attachment_2, "attachment_2 must not go through get_item_instance")
				assert.equals("instance", resolved.loadout.slot_attachment_1.source)
				assert.equals("instance", resolved.loadout.slot_attachment_3.source)

				local saw_warning = false
				for i = 1, #warnings do
					if
						warnings[i]:find("skipping runtime curio", 1, true)
						and warnings[i]:find("slot_attachment_2", 1, true)
						and warnings[i]:find("zealot", 1, true)
					then
						saw_warning = true
						break
					end
				end
				assert.is_true(
					saw_warning,
					"must warn unconditionally when a curio master_item_id is missing; got: ["
						.. table.concat(warnings, " | ")
						.. "]"
				)
			end)

			rawset(_G, "require", saved_require)
			assert.is_true(ok, err)
		end)

		describe("set_profile hook", function()
			it("register_hooks registers BotPlayer.set_profile hook", function()
				local hooked_targets = {}
				local hook_mod = {
					get = function(_self, setting_id)
						return S.mock_settings[setting_id]
					end,
					hook = function(_self, target, method, _handler)
						hooked_targets[#hooked_targets + 1] = { target = target, method = method }
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()

				local found_add_bot = false
				local found_set_profile = false
				for _, h in ipairs(hooked_targets) do
					if h.target == "BotSynchronizerHost" and h.method == "add_bot" then
						found_add_bot = true
					end
					if h.target == "BotPlayer" and h.method == "set_profile" then
						found_set_profile = true
					end
				end
				assert.is_true(found_add_bot, "must hook BotSynchronizerHost.add_bot")
				assert.is_true(found_set_profile, "must hook BotPlayer.set_profile")
			end)

			it("blocks set_profile when existing profile has _bb_resolved within time window", function()
				local set_profile_handler
				local debug_logs = {}
				local echo_messages = {}
				local hook_mod = {
					get = function(_self, setting_id)
						return S.mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if target == "BotPlayer" and method == "set_profile" then
							set_profile_handler = handler
						end
					end,
					echo = function(_self, msg)
						echo_messages[#echo_messages + 1] = msg
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function(key, fixed_t, message, interval, level)
						debug_logs[#debug_logs + 1] = {
							key = key,
							fixed_t = fixed_t,
							message = message,
							interval = interval,
							level = level,
						}
					end,
					debug_enabled = function()
						return true
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()
				assert.is_not_nil(set_profile_handler, "handler must be captured")

				-- Simulate a recent resolve: set timestamp to now
				Profiles._set_last_resolve_t(os.clock())

				local original_called = false
				local original_func = function(_self, _profile)
					original_called = true
				end
				local bot_self = {
					_profile = { _bb_resolved = true, archetype = "zealot" },
				}
				local new_profile = { archetype = "zealot", _from_network = true }

				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_false(original_called, "should block overwrite for _bb_resolved profile within window")
				assert.is_nil(bot_self._profile._bb_resolved, "sentinel consumed after block")
				-- Warning echo must be emitted (unconditional, production-visible)
				assert.equals(1, #echo_messages)
				assert.matches("BetterBots WARNING", echo_messages[1], 1, true)
				assert.matches("blocked network-sync profile overwrite", echo_messages[1], 1, true)
				-- Debug log also emitted (debug_enabled=true)
				assert.equals(1, #debug_logs)
				assert.equals("bot_profiles:set_profile_blocked", debug_logs[1].key)
				assert.equals(0, debug_logs[1].fixed_t)
				assert.is_nil(debug_logs[1].interval)
				assert.equals("info", debug_logs[1].level)
				assert.equals("blocked lossy network-sync profile overwrite", debug_logs[1].message)

				-- Second call should pass through (sentinel consumed)
				original_called = false
				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_true(original_called, "should allow subsequent updates after sentinel consumed")
				assert.equals(2, #debug_logs)
				assert.equals("bot_profiles:set_profile_passthrough", debug_logs[2].key)
				assert.equals(0, debug_logs[2].fixed_t)
				assert.is_nil(debug_logs[2].interval)
				assert.equals("debug", debug_logs[2].level)
				assert.equals("allowed profile update (no _bb_resolved sentinel)", debug_logs[2].message)
			end)

			it("does NOT block set_profile when time window has expired", function()
				local set_profile_handler
				local echo_messages = {}
				local hook_mod = {
					get = function(_self, setting_id)
						return S.mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if target == "BotPlayer" and method == "set_profile" then
							set_profile_handler = handler
						end
					end,
					echo = function(_self, msg)
						echo_messages[#echo_messages + 1] = msg
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()
				assert.is_not_nil(set_profile_handler, "handler must be captured")

				-- Simulate an expired window: set timestamp to 10 s in the past
				Profiles._set_last_resolve_t(os.clock() - 10)

				local original_called = false
				local original_func = function(_self, _profile)
					original_called = true
				end
				local bot_self = {
					_profile = { _bb_resolved = true, archetype = "zealot" },
				}
				local new_profile = { archetype = "zealot" }

				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_true(original_called, "should allow update after time window expires")
				-- No warning echo — window expired, not blocked
				assert.equals(0, #echo_messages)
				-- Sentinel untouched (hook passed through without consuming it)
				assert.is_true(bot_self._profile._bb_resolved, "sentinel untouched when window expired")
			end)

			it("allows set_profile when existing profile is NOT _bb_resolved", function()
				local set_profile_handler
				local debug_logs = {}
				local hook_mod = {
					get = function(_self, setting_id)
						return S.mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if target == "BotPlayer" and method == "set_profile" then
							set_profile_handler = handler
						end
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function(key, fixed_t, message, interval, level)
						debug_logs[#debug_logs + 1] = {
							key = key,
							fixed_t = fixed_t,
							message = message,
							interval = interval,
							level = level,
						}
					end,
					debug_enabled = function()
						return true
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()

				local original_called = false
				local original_func = function(_self, _profile)
					original_called = true
				end
				local bot_self = {
					_profile = { archetype = "veteran" },
				}
				local new_profile = { archetype = "veteran" }

				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_true(original_called, "should allow overwrite for vanilla profile")
				assert.equals(1, #debug_logs)
				assert.equals("bot_profiles:set_profile_passthrough", debug_logs[1].key)
				assert.equals(0, debug_logs[1].fixed_t)
				assert.is_nil(debug_logs[1].interval)
				assert.equals("debug", debug_logs[1].level)
				assert.equals("allowed profile update (no _bb_resolved sentinel)", debug_logs[1].message)
			end)

			it("allows set_profile when no existing profile (first assignment)", function()
				local set_profile_handler
				local hook_mod = {
					get = function(_self, setting_id)
						return S.mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if target == "BotPlayer" and method == "set_profile" then
							set_profile_handler = handler
						end
					end,
					hook_require = function() end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = hook_mod,
					debug_log = function() end,
					debug_enabled = function()
						return false
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()

				local original_called = false
				local original_func = function(_self, _profile)
					original_called = true
				end
				local bot_self = { _profile = nil }
				local new_profile = { archetype = "zealot" }

				set_profile_handler(original_func, bot_self, new_profile)
				assert.is_true(original_called, "should allow first profile assignment")
			end)
		end)

		describe("bot name fallback", function()
			local PLACEHOLDER = "<bot_character_name>"
			local SKITARIUS_PATTERN = "^%a+%-%a+ %d+$"

			-- Transcribed from ../Darktide-Source-Code scripts/utilities/profile_utils.lua:727-741
			-- with BotSettings.bot_names cut to one name per gender
			-- (settings/bot/bot_settings.lua:87-221 only lists `human`).
			local function engine_profile_utils()
				local bot_names = {
					human = { female = { "Erith" }, male = { "Ackor" } },
				}
				return {
					bot_character_name = function(profile)
						local archetype = profile.archetype
						local breed = archetype.breed
						local gender = profile.gender
						local breed_name_list = bot_names[breed]
						local gender_name_list = breed_name_list and breed_name_list[gender]

						if not gender_name_list or #gender_name_list == 0 then
							return "<bot_character_name>"
						end

						return gender_name_list[math.random(1, #gender_name_list)]
					end,
				}
			end

			local function install(debug_logs)
				local ProfileUtils = engine_profile_utils()
				local mod = {
					get = function(_self, setting_id)
						return S.mock_settings[setting_id]
					end,
					hook = function(_self, target, method, handler)
						if type(target) == "table" then
							local original = target[method]
							target[method] = function(...)
								return handler(original, ...)
							end
						end
					end,
					hook_require = function(_self, path, callback)
						if path == "scripts/utilities/profile_utils" then
							callback(ProfileUtils)
						end
					end,
				}
				local Profiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
				Profiles.init({
					mod = mod,
					debug_log = function(key, fixed_t, message, interval, level)
						debug_logs[#debug_logs + 1] = {
							key = key,
							fixed_t = fixed_t,
							message = message,
							interval = interval,
							level = level,
						}
					end,
					debug_enabled = function()
						return true
					end,
					profile_templates = BotProfileTemplates,
				})
				Profiles.register_hooks()
				return ProfileUtils
			end

			it("gives Skitarius bots a designation instead of the base-game placeholder", function()
				local debug_logs = {}
				local ProfileUtils = install(debug_logs)
				local profile = { archetype = { name = "cryptic", breed = "cryptic" }, gender = "male" }

				local first = ProfileUtils.bot_character_name(profile)
				local second = ProfileUtils.bot_character_name(profile)

				assert.are_not.equal(PLACEHOLDER, first)
				assert.matches(SKITARIUS_PATTERN, first)
				assert.matches(SKITARIUS_PATTERN, second)
				assert.are_not.equal(first, second, "two Skitarius bots in one mission must not share a name")
				assert.equals(2, #debug_logs)
				assert.equals("bot_profiles:fallback_name:" .. first, debug_logs[1].key)
				assert.equals("info", debug_logs[1].level)
			end)

			it("names Ogryn bots, which the base game also leaves on the placeholder", function()
				local ProfileUtils = install({})
				local name = ProfileUtils.bot_character_name({
					archetype = { name = "ogryn", breed = "ogryn" },
					gender = "male",
				})

				assert.are_not.equal(PLACEHOLDER, name)
				assert.matches("^%a+$", name)
			end)

			it("keeps the base-game name for breeds the base game names", function()
				local debug_logs = {}
				local ProfileUtils = install(debug_logs)
				local name = ProfileUtils.bot_character_name({
					archetype = { name = "broker", breed = "human" },
					gender = "female",
				})

				assert.equals("Erith", name)
				assert.equals(0, #debug_logs)
			end)

			it("does not repeat a Skitarius name until every designation is used", function()
				local ProfileUtils = install({})
				local profile = { archetype = { name = "cryptic", breed = "cryptic" }, gender = "male" }
				local seen = {}

				for _ = 1, 16 do
					local name = ProfileUtils.bot_character_name(profile)
					assert.is_nil(seen[name], "repeated " .. name .. " before the list ran out")
					seen[name] = true
				end
			end)
		end)
	end)
end)

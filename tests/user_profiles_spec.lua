-- user_profiles_spec.lua — user-authored bot profiles (#84).
local UserProfiles = dofile("scripts/mods/BetterBots/user_profiles.lua")

local APPDATA = "C:\\Users\\player\\AppData\\Roaming"
local PROFILES_PATH = APPDATA .. "/Fatshark/Darktide/betterbots_profiles.json"
local TREE_PATH = "scripts/ui/views/talent_builder_view/layouts/veteran_tree"
local MELEE = "content/items/weapons/player/melee/powersword_p1_m2"
local RANGED = "content/items/weapons/player/ranged/plasmagun_p1_m1"

-- A small tree with the fields the layout files carry (talent_builder_view/layouts/*_tree.lua):
-- start -> a -> { b | c } (exclusive group), d hangs off a node nobody can pick.
local function make_tree()
	return {
		name = "veteran_tree",
		node_points = 30,
		talent_points = 3,
		nodes = {
			{ widget_name = "start", type = "start", talent = "veteran_combat_ability_stance", cost = 0, parents = {} },
			{
				widget_name = "n_a",
				type = "default",
				talent = "talent_a",
				cost = 1,
				max_points = 1,
				parents = { "start" },
			},
			{
				widget_name = "n_b",
				type = "default",
				talent = "talent_b",
				cost = 1,
				max_points = 1,
				parents = { "n_a" },
				requirements = { exclusive_group = "g1" },
			},
			{
				widget_name = "n_c",
				type = "default",
				talent = "talent_c",
				cost = 1,
				max_points = 1,
				parents = { "n_a" },
				requirements = { exclusive_group = "g1" },
			},
			{
				widget_name = "n_d",
				type = "default",
				talent = "talent_d",
				cost = 1,
				max_points = 1,
				parents = { "n_x" },
			},
			{
				widget_name = "n_e",
				type = "default",
				talent = "talent_e",
				cost = 2,
				max_points = 1,
				parents = { "n_b" },
			},
		},
	}
end

-- Archetype fields as settings/archetype/archetypes/veteran_archetype.lua has them.
local function make_engine()
	return {
		["scripts/settings/archetype/archetypes"] = {
			veteran = {
				name = "veteran",
				breed = "human",
				genders = { "female", "male" },
				talent_layout_file_path = TREE_PATH,
				talents = {
					veteran_combat_ability_stance = {},
					talent_a = {},
					talent_b = {},
					talent_c = {},
					talent_d = {},
					talent_e = {},
					talent_off_tree = {},
				},
			},
		},
		["scripts/settings/equipment/weapon_templates/weapon_templates"] = {
			powersword_p1_m2 = {},
			plasmagun_p1_m1 = {},
		},
		-- Keys of settings/item/item_slot_settings.lua (lines 4, 169, 234, 375, 384 and the rest).
		["scripts/settings/item/item_slot_settings"] = {
			slot_body_face = {},
			slot_gear_head = {},
			slot_attachment_1 = {},
			slot_primary = {},
			slot_secondary = {},
		},
		[TREE_PATH] = make_tree(),
	}
end

local TEMPLATES = {
	DEFAULT_PROFILE_TEMPLATES = {
		veteran = {
			archetype = "veteran",
			current_level = 30,
			gender = "male",
			selected_voice = "veteran_male_a",
			loadout = { slot_primary = "x", slot_secondary = "y" },
			cosmetic_overrides = {
				slot_gear_head = "content/items/characters/player/human/gear_head/base_head",
				slot_body_face = "content/items/characters/player/human/faces/base_face",
			},
			bot_gestalts = { melee = "linesman", ranged = "killshot" },
			curios = { { name = "Base curio", master_item_id = "content/items/gadgets/defensive_gadget_11" } },
			talents = {},
		},
		zealot = { archetype = "zealot", gender = "female", loadout = {}, talents = {} },
	},
}

local function valid_profile(overrides)
	local profile = {
		id = "squad_leader",
		name = "Squad Leader",
		class = "veteran",
		weapons = {
			melee = {
				id = MELEE,
				blessings = { "content/items/traits/bespoke_powersword_p1/increase_power_on_kill" },
				perks = { { id = "content/items/perks/melee_common/wield_increase_elite_enemy_damage", rarity = 2 } },
			},
			ranged = RANGED,
		},
		talents = { "talent_a", "talent_b" },
		cosmetics = { slot_gear_head = "content/items/characters/player/human/gear_head/my_head" },
	}
	for key, value in pairs(overrides or {}) do
		profile[key] = value
	end
	return profile
end

describe("user_profiles", function()
	local files, documents, warnings, engine

	local function init()
		UserProfiles.init({
			mod = {
				warning = function(_, message)
					warnings[#warnings + 1] = message
				end,
			},
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			io = {
				open = function(path, mode)
					assert.equals("r", mode)
					local content = files[path]
					if content == nil then
						return nil, path .. ": No such file or directory", 2
					end
					return {
						read = function()
							return content
						end,
						close = function() end,
					}
				end,
			},
			os = {
				getenv = function(name)
					return name == "APPDATA" and APPDATA or nil
				end,
			},
			-- Stands in for cjson.decode: the file text is a key into `documents`.
			json_decode = function(text)
				local document = documents[text]
				if document == nil then
					error("Expected value but found invalid token at character 1")
				end
				return document
			end,
			require = function(path)
				local module = engine[path]
				if module == nil then
					error("module '" .. path .. "' not found")
				end
				return module
			end,
			profile_templates = TEMPLATES,
		})
	end

	local function write_profiles(profiles, version)
		documents.doc = { version = version or 1, profiles = profiles }
		files[PROFILES_PATH] = "doc"
	end

	local function skipped_errors(state, index)
		return table.concat(state.skipped[index or 1].errors, "\n")
	end

	before_each(function()
		files, documents, warnings = {}, {}, {}
		engine = make_engine()
		init()
	end)

	it("turns a valid profile into a template with the base's looks and the user's gear", function()
		write_profiles({ valid_profile() })

		local state = UserProfiles.load()

		assert.equals(0, #state.skipped)
		local template = UserProfiles.template("user_squad_leader")
		assert.is_not_nil(template)
		assert.equals("veteran", template.archetype)
		assert.equals(MELEE, template.loadout.slot_primary)
		assert.equals(RANGED, template.loadout.slot_secondary)
		assert.same({ talent_a = 1, talent_b = 1 }, template.talents)
		assert.equals("veteran_male_a", template.selected_voice)
		assert.equals("killshot", template.bot_gestalts.ranged)
		-- User cosmetics win; the rest of the body comes from the base template.
		assert.equals(
			"content/items/characters/player/human/gear_head/my_head",
			template.cosmetic_overrides.slot_gear_head
		)
		assert.equals(
			"content/items/characters/player/human/faces/base_face",
			template.cosmetic_overrides.slot_body_face
		)
		assert.equals(
			"content/items/characters/player/human/gear_head/base_head",
			TEMPLATES.DEFAULT_PROFILE_TEMPLATES.veteran.cosmetic_overrides.slot_gear_head
		)
		assert.same({
			{ id = "content/items/traits/bespoke_powersword_p1/increase_power_on_kill", rarity = 4, value = 1 },
		}, template.weapon_overrides.slot_primary.traits)
		assert.same({
			{ id = "content/items/perks/melee_common/wield_increase_elite_enemy_damage", rarity = 2, value = 1 },
		}, template.weapon_overrides.slot_primary.perks)
		assert.same({}, template.weapon_overrides.slot_secondary.traits)
		-- No curios in the file: the base's curios.
		assert.equals("content/items/gadgets/defensive_gadget_11", template.curios[1].master_item_id)
		assert.same({}, warnings)
	end)

	it("accepts class names players use and an explicit empty curio list", function()
		write_profiles({ valid_profile({ class = "Veteran", curios = {} }) })

		UserProfiles.load()

		assert.same({}, UserProfiles.template("user_squad_leader").curios)
	end)

	it("lists valid profiles as dropdown options in file order and leaves out skipped ones", function()
		local unnamed = valid_profile({ id = "first" })
		unnamed.name = nil
		write_profiles({
			valid_profile({ id = "second", name = "Second" }),
			valid_profile({ id = "broken", class = "inquisitor" }),
			unnamed,
		})

		UserProfiles.load()

		assert.same({
			{ value = "user_second", name = "Second" },
			{ value = "user_first", name = "first" },
		}, UserProfiles.dropdown_options())
		assert.is_nil(UserProfiles.template("user_broken"))
	end)

	it("skips a profile with an unknown class and warns once", function()
		write_profiles({ valid_profile({ class = "inquisitor" }) })

		local state = UserProfiles.load()

		assert.equals(1, #state.skipped)
		assert.matches('class "inquisitor" is not a Darktide class', skipped_errors(state), 1, true)
		assert.equals(1, #warnings)
		assert.matches('skipped custom bot profile "squad_leader"', warnings[1], 1, true)
	end)

	it("rejects weapons that are not weapon templates or sit in the wrong slot", function()
		write_profiles({
			valid_profile({
				weapons = {
					melee = "content/items/weapons/player/melee/powersword_p9_m9",
					ranged = MELEE,
				},
			}),
		})

		local errors = skipped_errors(UserProfiles.load())

		assert.matches('"powersword_p9_m9" is not a weapon template', errors, 1, true)
		assert.matches(
			"weapons.ranged.id must be an item id starting with content/items/weapons/player/ranged/",
			errors,
			1,
			true
		)
	end)

	it("rejects talents off the tree, unknown to the class, unreachable or sharing an exclusive group", function()
		write_profiles({
			valid_profile({
				talents = { "talent_a", "talent_b", "talent_c", "talent_d", "talent_off_tree", "made_up" },
			}),
		})

		local errors = skipped_errors(UserProfiles.load())

		assert.matches('talent "made_up" does not exist for veteran', errors, 1, true)
		assert.matches('talent "talent_off_tree" is not on the veteran talent tree', errors, 1, true)
		assert.matches('talent "talent_d" is not connected to the start of the tree', errors, 1, true)
		assert.matches('talents "talent_b" and "talent_c" exclude each other', errors, 1, true)
	end)

	it("rejects talents that cost more than the tree's points", function()
		write_profiles({ valid_profile({ talents = { "talent_a", "talent_b", "talent_e" } }) })

		assert.matches("talents cost 4 points, veteran_tree has 3", skipped_errors(UserProfiles.load()), 1, true)
	end)

	it("rejects duplicate ids, unknown fields, bad item ids and a base of another class", function()
		write_profiles({
			valid_profile(),
			valid_profile({
				base = "zealot",
				hat = "yes",
				curios = { { id = "content/items/weapons/player/melee/x" } },
				cosmetics = { slot_primary = "content/items/x" },
			}),
		})

		local state = UserProfiles.load()

		assert.equals(1, #state.profiles)
		local errors = skipped_errors(state)
		assert.matches("id is used by an earlier profile", errors, 1, true)
		assert.matches('unknown field "hat"', errors, 1, true)
		assert.matches('base "zealot" is a zealot, not veteran', errors, 1, true)
		assert.matches("curios[1].id must be an item id starting with content/items/gadgets/", errors, 1, true)
		assert.matches("cosmetics.slot_primary belongs to weapons or curios", errors, 1, true)
	end)

	it("rejects unknown cosmetic slots, a weapon id without a name and objects where lists belong", function()
		write_profiles({
			valid_profile({
				weapons = {
					melee = "content/items/weapons/player/melee/powersword_p1_m2/",
					ranged = { id = RANGED, blessings = { trait = "content/items/traits/x" } },
				},
				curios = { first = { id = "content/items/gadgets/defensive_gadget_11" } },
				cosmetics = { slot_gear_haed = "content/items/characters/player/human/gear_head/my_head" },
			}),
			valid_profile({ id = "second" }),
		})

		local state = UserProfiles.load()

		assert.equals(1, #state.profiles, "a broken profile must not stop the ones after it")
		local errors = skipped_errors(state)
		assert.matches("weapons.melee.id must end in a weapon name", errors, 1, true)
		assert.matches("weapons.ranged.blessings must be a list of item ids", errors, 1, true)
		assert.matches("curios must be a list", errors, 1, true)
		-- The package synchronizer errors on an item in a slot it has no entry for.
		assert.matches('cosmetics: "slot_gear_haed" is not a loadout slot name', errors, 1, true)
	end)

	it("needs voice and cosmetics when the gender differs from the base", function()
		local profile = valid_profile({ gender = "female" })
		profile.cosmetics = nil
		write_profiles({ profile })

		assert.matches("gender female needs voice and cosmetics", skipped_errors(UserProfiles.load()), 1, true)
	end)

	it("reports a file that is not JSON or has the wrong version, and no file at all", function()
		files[PROFILES_PATH] = "{ not json"
		local state = UserProfiles.load()
		assert.matches("not valid JSON", state.file_error, 1, true)
		assert.equals(1, #warnings)

		write_profiles({ valid_profile() }, 2)
		assert.equals("version must be 1, found 2", UserProfiles.load().file_error)

		write_profiles({ squad_leader = valid_profile() })
		assert.equals('no "profiles" list', UserProfiles.load().file_error)

		files[PROFILES_PATH] = nil
		state = UserProfiles.load()
		assert.is_false(state.file_found)
		assert.same({}, UserProfiles.dropdown_options())
		assert.matches("no profile file", table.concat(UserProfiles.report_lines(), "\n"), 1, true)
	end)

	it("lists loaded profiles and every error of a skipped one for /bb_profiles", function()
		write_profiles({ valid_profile(), valid_profile({ id = "bad", class = "veteran", talents = { "made_up" } }) })
		UserProfiles.load()

		local report = table.concat(UserProfiles.report_lines(), "\n")

		assert.matches("loaded Squad Leader (user_squad_leader, veteran, looks from veteran)", report, 1, true)
		assert.matches('skipped "bad":', report, 1, true)
		assert.matches('talent "made_up" does not exist for veteran', report, 1, true)
	end)

	it("accepts a profile while the engine is not loaded, then drops it once the tree rejects it", function()
		local real = engine
		engine = {}
		write_profiles({ valid_profile({ talents = { "talent_d" } }) })

		local state = UserProfiles.load()
		assert.equals(1, #state.profiles)
		assert.is_true(state.deferred.archetypes)

		engine = real
		assert.is_nil(UserProfiles.template("user_squad_leader"))
		assert.matches("not connected to the start", warnings[1], 1, true)
	end)

	describe("catalog_errors", function()
		local archetype = { name = "veteran", breed = "human" }

		it("stops weapons the catalog lacks or the class cannot use and notes missing cosmetics", function()
			write_profiles({ valid_profile() })
			UserProfiles.load()
			local template = UserProfiles.template("user_squad_leader")
			-- Catalog entries carry archetypes/breeds lists (character_create.lua:1882-1886).
			local catalog = {
				[MELEE] = { archetypes = { "zealot" } },
				["content/items/gadgets/defensive_gadget_11"] = {},
			}

			local errors, notes = UserProfiles.catalog_errors(template, catalog, archetype)

			assert.same({
				"slot_primary " .. MELEE .. " is not a veteran weapon",
				"slot_secondary " .. RANGED .. " is not in the item catalog",
			}, errors)
			assert.equals(2, #notes)
		end)

		it("passes a weapon every class may use", function()
			write_profiles({ valid_profile({ cosmetics = {}, curios = {} }) })
			UserProfiles.load()
			local template = UserProfiles.template("user_squad_leader")
			template.cosmetic_overrides = {}
			local catalog =
				{ [MELEE] = { archetypes = {} }, [RANGED] = { archetypes = { "veteran" }, breeds = { "human" } } }

			local errors = UserProfiles.catalog_errors(template, catalog, archetype)

			assert.same({}, errors)
		end)
	end)
end)

describe("BetterBots_data slot dropdowns with user profiles", function()
	local saved_get_mod, saved_mods, saved_cjson
	-- The data file's checker requires these; other specs may leave fakes in package.loaded.
	local ENGINE_PATHS = {
		"scripts/settings/archetype/archetypes",
		"scripts/settings/equipment/weapon_templates/weapon_templates",
	}
	local saved_engine = {}

	before_each(function()
		saved_get_mod, saved_mods, saved_cjson = rawget(_G, "get_mod"), rawget(_G, "Mods"), rawget(_G, "cjson")
		for _, path in ipairs(ENGINE_PATHS) do
			saved_engine[path] = package.loaded[path]
			package.loaded[path] = nil
		end
	end)

	after_each(function()
		rawset(_G, "get_mod", saved_get_mod)
		rawset(_G, "Mods", saved_mods)
		rawset(_G, "cjson", saved_cjson)
		for _, path in ipairs(ENGINE_PATHS) do
			package.loaded[path] = saved_engine[path]
		end
	end)

	local function load_data(document)
		local localization = dofile("scripts/mods/BetterBots/BetterBots_localization.lua")
		local fake_mod = {
			io_dofile = function(_, path)
				return dofile((path:gsub("^BetterBots/", "")) .. ".lua")
			end,
			-- DMFMod.localize (dmf localization.lua): string.format on the English text, else <id>.
			localize = function(_, text_id, ...)
				local entry = localization[text_id]
				return entry and string.format(entry.en, ...) or ("<" .. text_id .. ">")
			end,
		}
		rawset(_G, "get_mod", function()
			return fake_mod
		end)
		rawset(_G, "Mods", {
			lua = {
				io = {
					open = function(path)
						if document and path == PROFILES_PATH then
							return {
								read = function()
									return "doc"
								end,
								close = function() end,
							}
						end
						return nil
					end,
				},
				os = {
					getenv = function(name)
						return name == "APPDATA" and APPDATA or nil
					end,
				},
			},
		})
		rawset(_G, "cjson", {
			decode = function()
				return document
			end,
		})
		return dofile("scripts/mods/BetterBots/BetterBots_data.lua")
	end

	local function slot_dropdowns(data)
		local found = {}
		local function walk(widgets)
			for _, widget in ipairs(widgets or {}) do
				if type(widget.setting_id) == "string" and widget.setting_id:match("^bot_slot_%d_profile$") then
					found[#found + 1] = widget
				end
				walk(widget.sub_widgets)
			end
		end
		walk(data.options.widgets)
		return found
	end

	it("appends each valid custom profile to every slot dropdown with finished text", function()
		-- The test environment has no engine modules, so tree and weapon checks wait for a spawn.
		local data = load_data({
			version = 1,
			profiles = {
				{
					id = "my_vet",
					name = "My Vet",
					class = "veteran",
					weapons = { melee = MELEE, ranged = RANGED },
					talents = { "veteran_x" },
				},
				{ id = "bad", class = "nobody" },
			},
		})

		local dropdowns = slot_dropdowns(data)
		assert.equals(5, #dropdowns)
		for _, dropdown in ipairs(dropdowns) do
			local options = dropdown.options
			assert.is_false(options.localize)
			local last = options[#options]
			assert.equals("user_my_vet", last.value)
			assert.equals("Custom: My Vet", last.text)
			assert.equals("random", options[1].value)
			assert.is_nil(options[1].text:match("^<"))
			for _, option in ipairs(options) do
				assert.not_equals("user_bad", option.value)
			end
		end
		-- Own option tables per dropdown (DMF writes into them).
		assert.are_not.equal(dropdowns[1].options[1], dropdowns[2].options[1])
	end)

	it("keeps only the built-in profiles without a profile file", function()
		local data = load_data(nil)

		for _, dropdown in ipairs(slot_dropdowns(data)) do
			for _, option in ipairs(dropdown.options) do
				assert.is_nil(option.value:match("^user_"))
			end
		end
	end)
end)

-- Shared fixtures for the bot_profiles_*_spec files (#45): engine parser mirrors, the mock mod,
-- an initialized BotProfiles and the expected curio and talent tables. S holds the state each
-- spec's before_each resets.

-- Stub `require` for game modules that aren't available in the test environment.
-- Returns nil for game-only modules so resolve_profile gracefully fails without crashing.
local _original_require = require

-- Mirrors the 1.14 engine's slot-aware base talent merge for archetypes. The
-- local parser no longer runs this merge; ProfileUtils does for backend profiles.
local function engine_base_talents(archetype, selected_talents)
	local out_talents = {}
	local conditional_talents = {}

	for talent_name, talent_data in pairs(archetype.base_talents) do
		out_talents[talent_name] = talent_data
		conditional_talents[talent_name] = { tier = talent_data.tier, target_slot = talent_data.target_slot }
	end

	if archetype.conditional_base_talents then
		for talent_name, selection_data in pairs(selected_talents or {}) do
			conditional_talents[talent_name] = selection_data
		end
		for talent_name, talent_data in pairs(archetype.conditional_base_talents) do
			local result = archetype.conditional_base_talent_funcs[talent_name](conditional_talents)
			if result then
				out_talents[talent_name] = type(result) == "table" and result or talent_data
			end
		end
	end

	return out_talents
end

local function add_archetype_base_talents(profile, talents)
	local has_target_slot = {}
	for _, talent_data in pairs(talents) do
		local target_slot = talent_data.target_slot
		if target_slot then
			has_target_slot[target_slot] = true
		end
	end

	for talent_name, base_talent_data in pairs(engine_base_talents(profile.archetype, talents)) do
		local target_slot = base_talent_data.target_slot
		if not (target_slot and has_target_slot[target_slot]) then
			local talent_data = talents[talent_name] or { tier = 0 }
			talent_data.tier = talent_data.tier + base_talent_data.tier
			talent_data.target_slot = base_talent_data.target_slot
			talents[talent_name] = talent_data
		end
	end
end

local engine_profile_parser = {
	parse_profile = function(profile, character_id)
		profile.character_id = character_id
		profile.selected_nodes = profile.selected_nodes or {}
		profile.talent_points = profile.talent_points or 0
		profile.expertise_points = profile.expertise_points or 0
		profile.talents = profile.talents or {}
		profile.runtime_talents = profile.runtime_talents or {}
	end,
}

rawset(_G, "require", function(modname)
	if modname == "scripts/utilities/player_talents/player_talents" then
		return { add_archetype_base_talents = add_archetype_base_talents }
	end
	if
		modname == "scripts/backend/master_items"
		or modname == "scripts/utilities/local_profile_backend_parser"
		or modname == "scripts/settings/archetype/archetypes"
	then
		return nil
	end
	return _original_require(modname)
end)

-- Real archetypes always carry base_talents (scripts/settings/archetype/archetypes/*.lua).
local function fake_archetype(name, breed)
	return { name = name, breed = breed, base_talents = {} }
end

local S = {}
S.mock_settings = {}
S.debug_logs = {}
S.echo_messages = {}
S.debug_enabled_result = false

local mock_mod = {
	get = function(_self, setting_id)
		return S.mock_settings[setting_id]
	end,
	hook = function() end,
	echo = function(_self, msg)
		S.echo_messages[#S.echo_messages + 1] = msg
	end,
}

local BotProfiles = dofile("scripts/mods/BetterBots/bot_profiles.lua")
local BotProfileTemplates = dofile("scripts/mods/BetterBots/bot_profile_templates.lua").load(function(filename)
	return dofile("scripts/mods/BetterBots/" .. filename .. ".lua")
end)
local Localization = dofile("scripts/mods/BetterBots/BetterBots_localization.lua")

BotProfiles.init({
	mod = mock_mod,
	debug_log = function(key, fixed_t, message, interval, level)
		S.debug_logs[#S.debug_logs + 1] = {
			key = key,
			fixed_t = fixed_t,
			message = message,
			interval = interval,
			level = level,
		}
	end,
	debug_enabled = function()
		return S.debug_enabled_result
	end,
	profile_templates = BotProfileTemplates,
})

local VANILLA_PROFILE = {
	archetype = "veteran",
	current_level = 1,
	gender = "male",
	selected_voice = "veteran_male_a",
	loadout = {
		slot_primary = "bot_combatsword_linesman_p1",
		slot_secondary = "bot_lasgun_killshot",
		slot_gear_head = "some_helmet",
	},
	bot_gestalts = {
		melee = "linesman",
		ranged = "killshot",
	},
	talents = {},
}

local EXPECTED_CURIO_NAME = "Blessed Bullet (Reliquary)"
local EXPECTED_CURIO_MASTER_ITEM_ID = "content/items/gadgets/defensive_gadget_11"
local EXPECTED_CURIOS_BY_CLASS = {
	veteran = {
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	},
	zealot = {
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	},
	psyker = {
		{ name = "Herald's Seal (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_14" },
		{ name = "Mechanicus Icon Illustrious (Casket)", master_item_id = "content/items/gadgets/defensive_gadget_18" },
		{ name = "Guardian of the Lost (Casket)", master_item_id = "content/items/gadgets/defensive_gadget_19" },
	},
	ogryn = {
		{ name = "Laurel of the Righteous (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_15" },
		{ name = "Laurel of the Just (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_16" },
		{ name = "Herald's Seal (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_14" },
	},
	adamant_charge = {
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	},
	adamant_stance = {
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
		{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	},
	broker_rage = {
		{
			name = "Gilded Inquisitorial Rosette (Reliquary)",
			master_item_id = "content/items/gadgets/defensive_gadget_10",
		},
		{ name = "Scrap of Scripture (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_8" },
		{ name = "Laurel of the Righteous (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_15" },
	},
}
EXPECTED_CURIOS_BY_CLASS.psyker_dome = EXPECTED_CURIOS_BY_CLASS.psyker
EXPECTED_CURIOS_BY_CLASS.psyker_shriek = EXPECTED_CURIOS_BY_CLASS.psyker
for _, class_name in ipairs({
	"zealot_chorus",
	"broker_stimm",
	"cryptic_discharge",
	"cryptic_chordclaw",
	"ogryn_gunlugger",
	"dauntless_banner",
	"dauntless_prayer",
	"veteran_infiltrate",
	"veteran_executioner",
	"veteran_smoke",
	"zealot_shroudfield",
	"psyker_assail",
	"psyker_voidblast",
	"psyker_smite",
	"ogryn_indomitable",
	"ogryn_carapace",
	"adamant_grenade",
	"broker_desperado",
	"broker_adrenaline",
	"broker_vulture",
	"dauntless_syringe",
	"dauntless_whip",
	"cryptic_arc_grenade",
	"cryptic_hack",
	"dauntless_drone",
}) do
	EXPECTED_CURIOS_BY_CLASS[class_name] = EXPECTED_CURIOS_BY_CLASS.adamant_charge
end
EXPECTED_CURIOS_BY_CLASS.adamant_nuncio = {
	{
		name = "Gilded Inquisitorial Rosette (Reliquary)",
		master_item_id = "content/items/gadgets/defensive_gadget_10",
	},
	{ name = "Scrap of Scripture (Reliquary)", master_item_id = "content/items/gadgets/defensive_gadget_8" },
	{
		name = "Gilded Inquisitorial Rosette (Reliquary)",
		master_item_id = "content/items/gadgets/defensive_gadget_10",
	},
}
EXPECTED_CURIOS_BY_CLASS.cryptic_precision = {
	{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	{ name = EXPECTED_CURIO_NAME, master_item_id = EXPECTED_CURIO_MASTER_ITEM_ID },
	{ name = "Gilded Mandible (Caged)", master_item_id = "content/items/gadgets/defensive_gadget_4" },
}

-- Keys of TalentSettings.broker_stimm, transcribed from the _generate_stimm_talent calls in
-- ../Darktide-Source-Code scripts/settings/talent/talent_settings_broker.lua:499-769 (1.13.4).
-- broker_archetype.lua:72-90 grants the Cartel Special syringe only when the profile selects
-- one of these; scripts/profile_template_check.lua checks template picks against the live tree.
local BROKER_STIMM_TALENTS = {
	broker_stimm_celerity_1 = true,
	broker_stimm_celerity_2 = true,
	broker_stimm_celerity_3 = true,
	broker_stimm_celerity_4 = true,
	broker_stimm_celerity_5a = true,
	broker_stimm_celerity_5b = true,
	broker_stimm_celerity_5c = true,
	broker_stimm_combat_1 = true,
	broker_stimm_combat_2 = true,
	broker_stimm_combat_3 = true,
	broker_stimm_combat_4a = true,
	broker_stimm_combat_5a = true,
	broker_stimm_combat_4b = true,
	broker_stimm_combat_5b = true,
	broker_stimm_combat_4c = true,
	broker_stimm_combat_5c = true,
	broker_stimm_durability_1 = true,
	broker_stimm_durability_2 = true,
	broker_stimm_durability_3 = true,
	broker_stimm_durability_4 = true,
	broker_stimm_durability_5a = true,
	broker_stimm_durability_5b = true,
	broker_stimm_concentration_1 = true,
	broker_stimm_concentration_2 = true,
	broker_stimm_concentration_3 = true,
	broker_stimm_concentration_4 = true,
	broker_stimm_concentration_5a = true,
	broker_stimm_concentration_5b = true,
	broker_stimm_concentration_5c = true,
}

local function all_expected_curio_defs(extra)
	local defs = extra or {}

	for _, curios in pairs(EXPECTED_CURIOS_BY_CLASS) do
		for _, curio in ipairs(curios) do
			defs[curio.master_item_id] = defs[curio.master_item_id]
				or {
					id = curio.master_item_id,
					name = curio.master_item_id,
					item_type = "GADGET",
				}
		end
	end

	return defs
end

return {
	state = S,
	_original_require = _original_require,
	engine_base_talents = engine_base_talents,
	add_archetype_base_talents = add_archetype_base_talents,
	engine_profile_parser = engine_profile_parser,
	fake_archetype = fake_archetype,
	mock_mod = mock_mod,
	BotProfiles = BotProfiles,
	BotProfileTemplates = BotProfileTemplates,
	Localization = Localization,
	VANILLA_PROFILE = VANILLA_PROFILE,
	EXPECTED_CURIO_NAME = EXPECTED_CURIO_NAME,
	EXPECTED_CURIO_MASTER_ITEM_ID = EXPECTED_CURIO_MASTER_ITEM_ID,
	EXPECTED_CURIOS_BY_CLASS = EXPECTED_CURIOS_BY_CLASS,
	BROKER_STIMM_TALENTS = BROKER_STIMM_TALENTS,
	all_expected_curio_defs = all_expected_curio_defs,
}

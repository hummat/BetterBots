-- Level-tiered cosmetic gear for BetterBots profiles (#122 outfit adaptation).
-- Pure data + lookups, no init deps. bot_profiles.lua layers the returned gear
-- slots over a template's own `cosmetic_overrides`; `endgame` returns nil so the
-- template's curated look stays as authored. overrides_for never returns body
-- slots (`slot_body_*`); body_overrides_for returns only the arms and legs the
-- tier gear needs, and the template keeps its face, hair and torso.
--
-- Item ids: backend item catalog version 139617 (http_cache.db row fetched
-- 2026-12-03), read with
--   SELECT url, body FROM resources WHERE url LIKE '%/items/versions/%'
--   ORDER BY created_at DESC LIMIT 1
-- (same query as ../darktide-devkit/tools/item_catalog.py). Every id below has
-- the tier's slot in `slots`, the archetype in `archetypes`, the class breed in
-- `breeds` (human / ogryn / cryptic), workflow_state RELEASABLE, a non-premium
-- `source`, and `genders` either empty or {female, male}, so one outfit serves
-- both genders. The Sister (dauntless) ids, from catalog version 143716, are
-- {female}-only, as is the class (dauntless_archetype.lua:52-53). empty_headgear
-- and empty_backpack list every archetype except cryptic; empty_backpack is also
-- the engine's release fallback for slot_gear_extra_cosmetic (fallback_items.lua:57).
--
-- starter: what a new operative wears out of character creation (1.13.4
--   source). Crime/precinct/gang/forge-world option 1 of each class:
--   veteran, zealot: crimes_shared.lua:15-18 (prisoner_*_c)
--   psyker:          crimes_psyker.lua:15-18 (prisoner_upperbody_psyker_c + prisoner_lowerbody_c)
--   ogryn:           crimes_ogryn.lua:15-18 (ogryn_prisoner_*_c)
--   adamant:         crimes_adamant.lua:15-20 (adamant_*_a_var_01; the precinct decal slot is left alone)
--   broker:          home_planets_broker.lua:23-27 (gang 01, *_progression_a_var_04 + headgear_15_var_04)
--   cryptic:         home_planets_cryptic.lua:24-29 (forge world 01, *_b_var_01 + backpack_d_var_01)
--   dauntless:       no backstory option carries slot_items (crimes_dauntless.lua); the
--                    catalog flags headgear_01_var_01 + *_a_var_01 is_starting_gear
--   Head empty and no backpack, as in the vanilla prisoner bots
--   (ingame_bot_profiles.lua:27-29).
-- mid: the lowest-rarity non-premium class uniform above the starter set.
--   veteran, zealot, psyker, ogryn: Commissary (credits_store) rarity 1 sets;
--     veteran also gets a rarity 2 Commissary cap, the others keep a bare head
--     because their only non-premium rarity <= 2 headgear is the penance prisoner line.
--   adamant: a_var_02 (penance, rarity 3); the catalog has no adamant gear
--     below rarity 2 besides the starter a_var_01.
--   broker: progression_b_var_01 (penance, rarity 3), the next step of the
--     progression a -> b -> c -> d ladder; headgear_04_var_01 (penance, rarity 3).
--   cryptic: the vanilla Skitarii bot outfit (ingame_bot_profiles.lua
--     bot_cryptic_a: headgear_01_var_01, *_a_var_01, backpack_d_var_01; penance, rarity 3).
--   dauntless: *_b_var_01 + headgear_02_var_01 (penance, rarity 3), the next step of
--     the a -> b -> c -> d (headgear 01 -> 04) penance ladder above the starter set.
local M = {}

-- Tier boundaries (true level, 1-30). Starter covers the levels where a new
-- character still wears creation gear; mid runs until the class's late talent
-- tiers open; 25+ wears the template's own endgame look.
M.TIER_LEVELS = {
	starter_max = 10,
	mid_max = 24,
}

local function _human_item(kind, name)
	return "content/items/characters/player/human/" .. kind .. "/" .. name
end

local function _ogryn_item(kind, name)
	return "content/items/characters/player/ogryn/" .. kind .. "/" .. name
end

local EMPTY_HEADGEAR = _human_item("gear_head", "empty_headgear")
local EMPTY_BACKPACK = _human_item("backpacks", "empty_backpack")

-- M.TIERS[archetype][tier] = { default = slots, [gender] = slots }.
-- A gender key wins over `default`; all current items are gender-neutral.
M.TIERS = {
	veteran = {
		starter = {
			default = {
				slot_gear_head = EMPTY_HEADGEAR,
				slot_gear_upperbody = _human_item("gear_upperbody", "prisoner_upperbody_c"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "prisoner_lowerbody_c"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
		mid = {
			default = {
				slot_gear_head = _human_item("gear_head", "veteran_career_02_lvl_03_headgear_set_02"),
				slot_gear_upperbody = _human_item("gear_upperbody", "veteran_upperbody_career_02_lvl_01_set_02"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "veteran_lowerbody_career_02_lvl_01_set_02"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
	},
	zealot = {
		starter = {
			default = {
				slot_gear_head = EMPTY_HEADGEAR,
				slot_gear_upperbody = _human_item("gear_upperbody", "prisoner_upperbody_c"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "prisoner_lowerbody_c"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
		mid = {
			default = {
				slot_gear_head = EMPTY_HEADGEAR,
				slot_gear_upperbody = _human_item("gear_upperbody", "zealot_upperbody_career_02_lvl_01_set_02"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "zealot_lowerbody_career_02_lvl_01_set_02"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
	},
	psyker = {
		starter = {
			default = {
				slot_gear_head = EMPTY_HEADGEAR,
				slot_gear_upperbody = _human_item("gear_upperbody", "prisoner_upperbody_psyker_c"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "prisoner_lowerbody_c"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
		mid = {
			default = {
				slot_gear_head = EMPTY_HEADGEAR,
				slot_gear_upperbody = _human_item("gear_upperbody", "psyker_upperbody_career_01_lvl_01_set_02"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "psyker_lowerbody_career_01_lvl_01_set_02"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
	},
	ogryn = {
		starter = {
			default = {
				slot_gear_head = EMPTY_HEADGEAR,
				slot_gear_upperbody = _ogryn_item("gear_upperbody", "ogryn_prisoner_upperbody_c"),
				slot_gear_lowerbody = _ogryn_item("gear_lowerbody", "ogryn_prisoner_lowerbody_c"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
		mid = {
			default = {
				slot_gear_head = EMPTY_HEADGEAR,
				slot_gear_upperbody = _ogryn_item("gear_upperbody", "ogryn_upperbody_career_01_lvl_01_set_02"),
				slot_gear_lowerbody = _ogryn_item("gear_lowerbody", "ogryn_lowerbody_career_01_lvl_01_set_02"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
	},
	adamant = {
		starter = {
			default = {
				slot_gear_head = _human_item("gear_head", "adamant_headgear_01_var_01"),
				slot_gear_upperbody = _human_item("gear_upperbody", "adamant_upperbody_a_var_01"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "adamant_lowerbody_a_var_01"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
		mid = {
			default = {
				slot_gear_head = _human_item("gear_head", "adamant_headgear_01_var_02"),
				slot_gear_upperbody = _human_item("gear_upperbody", "adamant_upperbody_a_var_02"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "adamant_lowerbody_a_var_02"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
	},
	broker = {
		starter = {
			default = {
				slot_gear_head = _human_item("gear_head", "broker_headgear_15_var_04"),
				slot_gear_upperbody = _human_item("gear_upperbody", "broker_upperbody_progression_a_var_04"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "broker_lowerbody_progression_a_var_04"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
		mid = {
			default = {
				slot_gear_head = _human_item("gear_head", "broker_headgear_04_var_01"),
				slot_gear_upperbody = _human_item("gear_upperbody", "broker_upperbody_progression_b_var_01"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "broker_lowerbody_progression_b_var_01"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
	},
	cryptic = {
		starter = {
			default = {
				slot_gear_head = _human_item("gear_head", "cryptic_headgear_10_var_01"),
				slot_gear_upperbody = _human_item("gear_upperbody", "cryptic_upperbody_b_var_01"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "cryptic_lowerbody_b_var_01"),
				slot_gear_extra_cosmetic = _human_item("backpacks", "cryptic_backpack_d_var_01"),
			},
		},
		mid = {
			default = {
				slot_gear_head = _human_item("gear_head", "cryptic_headgear_01_var_01"),
				slot_gear_upperbody = _human_item("gear_upperbody", "cryptic_upperbody_a_var_01"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "cryptic_lowerbody_a_var_01"),
				slot_gear_extra_cosmetic = _human_item("backpacks", "cryptic_backpack_d_var_01"),
			},
		},
	},
	dauntless = {
		starter = {
			default = {
				slot_gear_head = _human_item("gear_head", "dauntless_headgear_01_var_01"),
				slot_gear_upperbody = _human_item("gear_upperbody", "dauntless_upperbody_a_var_01"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "dauntless_lowerbody_a_var_01"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
		mid = {
			default = {
				slot_gear_head = _human_item("gear_head", "dauntless_headgear_02_var_01"),
				slot_gear_upperbody = _human_item("gear_upperbody", "dauntless_upperbody_b_var_01"),
				slot_gear_lowerbody = _human_item("gear_lowerbody", "dauntless_lowerbody_b_var_01"),
				slot_gear_extra_cosmetic = EMPTY_BACKPACK,
			},
		},
	},
}

-- Body parts the starter/mid gear needs, layered over the template's slot_body_*
-- by the caller whenever a tier override applies. The templates' body slots suit
-- their endgame gear: `veteran` sets empty_arms (its d7 upperbody hides arms) and
-- several templates leave slot_body_legs unset (engine fallback legs). Prisoner
-- and Commissary upperbodies hide only slot_body_torso and prisoner lowerbodies
-- hide nothing (catalog hide_slots), so arms and legs come from here. Pairings
-- copy the vanilla bots that wear this gear (1.13.4 source):
--   human male/female: attachment_base/male_arms|female_arms + gear_legs/empty_legs
--     (ingame_bot_profiles.lua:15,23 bot_1 male; :111,119 bot_4 female;
--     :783,791 bot_adamant_ma; :879,887 bot_adamant_fa; :975,983 bot_broker_ma;
--     :1071,1079 bot_broker_fa)
--   ogryn: ogryn/attachment_base/male_arms + gear_legs/empty_legs (misc_bot_profiles.lua:45,53)
--   cryptic: cryptic_base_arms/base_arms_01 + cryptic_base_legs/base_legs_01
--     (ingame_bot_profiles.lua:1168,1178 bot_cryptic_a)
-- Catalog (version 139617): attachment_base arms are gender-restricted
-- (genders {male} / {female}) and list adamant, broker, psyker, veteran, zealot;
-- ogryn male_arms and the cryptic base arms/legs are {male}-only for their
-- archetype. empty_legs lists every archetype and breeds human + ogryn; its
-- catalog slot is slot_gear_legs, yet vanilla bots put it in slot_body_legs.
-- slot_body_torso stays with the template: the human tier upperbodies hide it,
-- and the ogryn and broker templates already carry the vanilla torso.
-- dauntless has no entry: its tier upperbodies hide arms and torso and its
-- lowerbodies hide legs (catalog hide_slots), so the template's body stays.
-- M.BODY[archetype] = { default = slots, [gender] = slots }; the gender entry
-- adds to `default`.
local EMPTY_LEGS = _human_item("gear_legs", "empty_legs")
local HUMAN_BODY = {
	default = { slot_body_legs = EMPTY_LEGS },
	male = { slot_body_arms = _human_item("attachment_base", "male_arms") },
	female = { slot_body_arms = _human_item("attachment_base", "female_arms") },
}

M.BODY = {
	veteran = HUMAN_BODY,
	zealot = HUMAN_BODY,
	psyker = HUMAN_BODY,
	adamant = HUMAN_BODY,
	broker = HUMAN_BODY,
	ogryn = {
		default = { slot_body_legs = EMPTY_LEGS },
		male = { slot_body_arms = _ogryn_item("attachment_base", "male_arms") },
	},
	cryptic = {
		default = {},
		male = {
			slot_body_arms = _human_item("cryptic_base_arms", "base_arms_01"),
			slot_body_legs = _human_item("cryptic_base_legs", "base_legs_01"),
		},
	},
}

function M.tier_for_level(level)
	if type(level) ~= "number" then
		return "endgame"
	end
	if level <= M.TIER_LEVELS.starter_max then
		return "starter"
	end
	if level <= M.TIER_LEVELS.mid_max then
		return "mid"
	end
	return "endgame"
end

-- Returns a fresh table of slot_gear_* items for a starter/mid tier, or nil for endgame and
-- unknown archetypes.
function M.overrides_for(archetype_name, gender, tier)
	local tiers = archetype_name and M.TIERS[archetype_name]
	local entry = tiers and tiers[tier]
	if not entry then
		return nil
	end

	local slots = (gender and entry[gender]) or entry.default
	local overrides = {}
	for slot_name, item_id in pairs(slots) do
		overrides[slot_name] = item_id
	end

	return overrides
end

-- Returns a fresh table of slot_body_* items for a starter/mid tier, or nil for
-- endgame, unknown archetypes, or when nothing applies (cryptic without a gender).
function M.body_overrides_for(archetype_name, gender, tier)
	if tier ~= "starter" and tier ~= "mid" then
		return nil
	end
	local body = archetype_name and M.BODY[archetype_name]
	if not body then
		return nil
	end

	local overrides = {}
	local has_any = false
	for slot_name, item_id in pairs(body.default) do
		overrides[slot_name] = item_id
		has_any = true
	end
	local gendered = gender and body[gender]
	if gendered then
		for slot_name, item_id in pairs(gendered) do
			overrides[slot_name] = item_id
			has_any = true
		end
	end

	return has_any and overrides or nil
end

return M

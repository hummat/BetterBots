-- Authored bot loadout and talent templates.
-- Runtime item resolution and profile overwrite hooks live in bot_profiles.lua.
local M = {}

-- Verified via 2026-04-22 live /curio_dump in Mourningstar: the current
-- attachment-slot Blessed Bullet base item is the Reliquary gadget variant.
local BLESSED_BULLET_GADGET_ID = "content/items/gadgets/defensive_gadget_11"
local BLESSED_BULLET_DISPLAY_NAME = "Blessed Bullet (Reliquary)"

local function _trait_id(family, effect_name)
	return "content/items/traits/bespoke_" .. family .. "/" .. effect_name
end

local function _perk_id(category, perk_name)
	return "content/items/perks/" .. category .. "/" .. perk_name
end

local function _dog_item(kind, name)
	return "content/items/characters/companion/companion_dog/" .. kind .. "/" .. name
end

local function _servo_skull_item(kind, name)
	return "content/items/characters/companion/companion_servo_skull/" .. kind .. "/" .. name
end

local function _player_item(kind, name)
	return "content/items/characters/player/" .. kind .. "/" .. name
end

local function _human_item(kind, name)
	return "content/items/characters/player/human/" .. kind .. "/" .. name
end

local function _trait_override(id)
	return {
		id = id,
		rarity = 4,
		value = 1,
	}
end

local function _perk_override(id)
	return {
		id = id,
		rarity = 4,
		value = 1,
	}
end

local function _curio_entry(name, master_item_id, traits, perks)
	return {
		name = name,
		master_item_id = master_item_id,
		traits = traits,
		perks = perks,
	}
end

-- Raw profile templates — archetype as string, loadout as template ID strings.
-- These get resolved to full item objects at hook time via MasterItems.
--
-- Current shipped lineup:
--   veteran:        Voice of Command + Shredder Frag + Focus Target + power sword + plasma gun
--   veteran_infiltrate: Infiltrate + Krak + Survivalist + Weapons Specialist + power sword + combat shotgun
--   veteran_executioner: Executioner's Stance + Shredder Frag + Marksman's Focus + Devil's Claw sword + lasgun
--   veteran_smoke:  Infiltrate + Smoke Grenade + Close and Kill + Marksman's Focus + combat blade + helbore
--   zealot:         Fury of the Faithful + Redoubled Zeal + Stunstorm + Martyrdom + heavy eviscerator + bolt pistol
--   zealot_chorus:  Chorus of Spiritual Fortitude + Blades of Faith + Blazing Piety + relic blade + purgation flamer
--   zealot_shroudfield: Shroudfield + Immolation Grenade + Martyrdom + thunder hammer + spearhead boltgun
--   psyker:         Scrier's Gaze + Warp Unbound + Smite + Empowered Psionics + force greatsword + electrokinetic staff
--   psyker_dome:    Telekine Dome + Brain Rupture + Warp Siphon + force sword + inferno staff
--   psyker_shriek:  Venting Shriek + Brain Rupture + Warp Siphon + force greatsword + electrokinetic staff
--   psyker_assail:  Venting Shriek + Assail + Warp Siphon + duelling sword + voidstrike staff
--   psyker_voidblast: Telekine Shield + Brain Rupture + Warp Siphon + force sword + voidblast staff
--   psyker_smite:   Scrier's Gaze + Brain Rupture + Empowered Psionics + heavy sword + shredder autopistol
--   ogryn:          Loyal Protector + Heavy Hitter + Delver's pickaxe + ripper gun
--   ogryn_gunlugger: Point-Blank Barrage + Burst Limiter Override + bully club + heavy stubber
--   ogryn_indomitable: Indomitable + Big Friendly Rock + Heavy Hitter + cleaver + ripper gun
--   ogryn_carapace: Loyal Protector + Frag Bomb + Feel No Pain + battle maul & slab shield + grenadier gauntlet
--   adamant_charge: Break the Line + shock mine + Forceful + Lone Wolf + Arbites shock maul + Exterminator shotgun
--   adamant_stance: Castigator's Stance + whistle + Execution Order + Arbites shock maul + Exterminator shotgun
--   adamant_nuncio: Nuncio-Aquila (improved) + shock mine + Execution Order + shock maul & shield + shotpistol & shield
--   adamant_grenade: Break the Line + Arbites Grenade + Forceful + Lone Wolf + crusher + bolt pistol
--   broker_rage:    Rampage! + Chem Grenade + Anarchist + Chemical Dependency + bone saw + dual stub pistols
--   broker_stimm:   Stimm Supply + Boom Bringer + Anarchist + Chemical Dependency + bone saw + needle pistol
--   broker_desperado: Enhanced Desperado + Blackout + Chemical Dependency + assault chainaxe + double-barrel shotgun
--   broker_adrenaline: Rampage! + Chem Grenade + Adrenaline Frenzy + Devil's Claw sword + needle pistol
--   broker_vulture: Enhanced Desperado + Boom Bringer + Vulture's Mark + shivs + dual stub pistols
--   cryptic_discharge: Voltaic Emitter + Artificer skull + Foe-Render + Power Overload + arc maul + arc rifle
--   cryptic_chordclaw: Chordclaw Strike + Artificer skull + Foe-Render + Redline + transonic blades + phosphor pistol
--   cryptic_precision: Advanced Combat Doctrines + force field + Flensing Protocols + power falchion + plasma gun
--   cryptic_arc_grenade: Voltaic Emitter + Arc Grenades + Foe-Render + Flensing Protocols + arc maul + galvanic rifle
--   cryptic_hack:   Chordclaw Strike + base (hacking) skull + Foe-Render + Redline + claw sword + phosphor pistol
--   dauntless_banner: Icon of Purity + holy grenade + God-Emperor's Beacon + Mace of the Righteous + meltagun
--   dauntless_prayer: Shield of Aversion + Auto-Chastise + tactical axe + stakethrower
--   dauntless_syringe: Chirurgeon's Tools + Icon of Purity + Sainted Reliquae + mace + stakethrower
--   dauntless_whip: Neural Whip + holy grenade + Sainted Reliquae + penitent eviscerator + stakethrower
--   dauntless_drone: Auto-Broadcaster + holy grenade + Sainted Reliquae + penitent eviscerator + stakethrower
-- Template keys are slot dropdown values; `archetype` names the class. A saved
-- `adamant_drone` slot (the retired Nuncio-Aquila build) resolves to `adamant_stance`
-- (bot_profiles.lua). Every entry follows the published Games Lantern build it cites, taken
-- from hadrons-blessing's data/builds (AGENTS.md, "Built-in templates"). Trait and perk
-- paths are item ids from the game's item catalog, which can differ from the trait template
-- name (High Voltage is `damage_bonus_vs_electrocuded`); MasterItems drops unknown ids, and
-- bot_profiles warns about each one. `make profile-item-check` checks every item id
-- here against the catalog the game caches.
-- All talent keys verified against the decompiled tree layouts at 1.13.4 (Sisters at 1.14.1;
-- cryptic_arc_grenade, cryptic_hack and dauntless_drone at 1.14.3); the
-- engine applies any defined talent by name, on the tree or not
-- (character_sheet.lua:322-330), so `make patch-check` checks keys, budget and
-- reachability against the layouts, the resulting combat ability and blitz against
-- BetterBots' heuristics, and the weapons against the weapon template registry
-- (scripts/profile_template_check.lua).
-- Mapping: see docs/knowledge/talent-system.md for entity ID → engine key rules.
-- Cosmetics sourced from Darktide Seven (misc_bot_profiles.lua) and tutorial bots.
-- Each non-veteran class gets full body/gear overrides so the bot looks correct.
--
-- The templates live in one module per archetype (CLASS_MODULES). Each returns a function that
-- takes HELPERS and returns that archetype's templates; M.load assembles them.
local HELPERS = {
	trait_id = _trait_id,
	perk_id = _perk_id,
	dog_item = _dog_item,
	servo_skull_item = _servo_skull_item,
	player_item = _player_item,
	human_item = _human_item,
	trait_override = _trait_override,
	perk_override = _perk_override,
	curio_entry = _curio_entry,
	BLESSED_BULLET_GADGET_ID = BLESSED_BULLET_GADGET_ID,
	BLESSED_BULLET_DISPLAY_NAME = BLESSED_BULLET_DISPLAY_NAME,
}

M.CLASS_MODULES = {
	"bot_profile_templates_veteran",
	"bot_profile_templates_zealot",
	"bot_profile_templates_psyker",
	"bot_profile_templates_ogryn",
	"bot_profile_templates_adamant",
	"bot_profile_templates_broker",
	"bot_profile_templates_cryptic",
	"bot_profile_templates_dauntless",
}

-- load_file(name) returns the module in scripts/mods/BetterBots/<name>.lua; the caller supplies
-- it because a module cannot load its siblings itself. Fills M.DEFAULT_PROFILE_TEMPLATES and
-- returns M. The table is built in one constructor, in slot dropdown order.
function M.load(load_file)
	local by_key, loaded = {}, 0
	for i = 1, #M.CLASS_MODULES do
		for key, template in pairs(load_file(M.CLASS_MODULES[i])(HELPERS)) do
			by_key[key] = template
			loaded = loaded + 1
		end
	end

	M.DEFAULT_PROFILE_TEMPLATES = {
		veteran = by_key.veteran,
		veteran_infiltrate = by_key.veteran_infiltrate,
		veteran_executioner = by_key.veteran_executioner,
		veteran_smoke = by_key.veteran_smoke,
		zealot = by_key.zealot,
		zealot_chorus = by_key.zealot_chorus,
		zealot_shroudfield = by_key.zealot_shroudfield,
		psyker = by_key.psyker,
		psyker_dome = by_key.psyker_dome,
		psyker_shriek = by_key.psyker_shriek,
		psyker_assail = by_key.psyker_assail,
		psyker_voidblast = by_key.psyker_voidblast,
		psyker_smite = by_key.psyker_smite,
		ogryn = by_key.ogryn,
		ogryn_gunlugger = by_key.ogryn_gunlugger,
		ogryn_indomitable = by_key.ogryn_indomitable,
		ogryn_carapace = by_key.ogryn_carapace,
		adamant_charge = by_key.adamant_charge,
		adamant_stance = by_key.adamant_stance,
		adamant_nuncio = by_key.adamant_nuncio,
		adamant_grenade = by_key.adamant_grenade,
		broker_rage = by_key.broker_rage,
		broker_stimm = by_key.broker_stimm,
		broker_desperado = by_key.broker_desperado,
		broker_adrenaline = by_key.broker_adrenaline,
		broker_vulture = by_key.broker_vulture,
		cryptic_discharge = by_key.cryptic_discharge,
		cryptic_chordclaw = by_key.cryptic_chordclaw,
		cryptic_precision = by_key.cryptic_precision,
		cryptic_arc_grenade = by_key.cryptic_arc_grenade,
		cryptic_hack = by_key.cryptic_hack,
		dauntless_banner = by_key.dauntless_banner,
		dauntless_prayer = by_key.dauntless_prayer,
		dauntless_syringe = by_key.dauntless_syringe,
		dauntless_whip = by_key.dauntless_whip,
		dauntless_drone = by_key.dauntless_drone,
	}

	local listed = 0
	for _ in pairs(M.DEFAULT_PROFILE_TEMPLATES) do
		listed = listed + 1
	end
	assert(
		listed == loaded,
		"BetterBots: DEFAULT_PROFILE_TEMPLATES lists " .. listed .. " of " .. loaded .. " templates"
	)

	return M
end

return M

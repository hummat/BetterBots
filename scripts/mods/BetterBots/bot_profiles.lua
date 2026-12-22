-- bot_profiles.lua — hardcoded default class profiles for bots (#45)
-- Replaces vanilla all-veteran profiles with class-diverse loadouts so players
-- without leveled characters can still benefit from BetterBots' ability support.
-- Weapon and talent choices are curated from selected live/community builds,
-- then resolved into engine item objects at spawn time.
-- Slot values "user_<id>" name custom profiles from user_profiles.lua (#84); they resolve
-- the same way after an item catalog check.
--
-- Profile resolution: vanilla bot profiles are pre-baked by bot_character_profiles.lua
-- (items resolved, parse_profile called) BEFORE reaching add_bot. We must resolve our
-- items the same way, or the engine gets string IDs where it expects item objects.

local _mod
local _debug_log
local _debug_enabled
-- Bot progression (#122, #126): player_adaptation.lua, outfit_tiers.lua and
-- Settings.bot_progression, all through init deps.
local _player_adaptation
local _outfit_tiers
local _bot_progression
-- Full level 30 builds in curated outfits, weapon power by difficulty.
local FULL_PROGRESSION = { level = "max", outfit = "endgame", gear = "auto" }
-- Blessing and perk caps of the two lower gear settings, for weapons and curios alike;
-- high and max keep the template's.
local GEAR_CAPS = {
	low = { count = 1, max_rank = 2 },
	medium = { count = 2, max_rank = 3 },
}
-- User-authored profiles (#84, user_profiles.lua): templates for "user_<id>" slot values.
local _user_profiles
-- One human snapshot per mission (reset()), so the per-class resolved cache stays valid.
local _player_snapshot
local _player_snapshot_missing_logged = false
local _random_dlc_gate_logged = false

-- Spawn counter: incremented per add_bot call within a mission, maps to slot 1-5.
-- Reset on GameplayStateRun enter.
local _spawn_counter = 0

-- Timestamp of the last resolve_profile swap (os.clock). Used to time-window the
-- set_profile sentinel so it only blocks within 5 s of the swap that tagged the profile.
local _last_resolve_t = -math.huge

local SLOT_SETTING_IDS = {
	"bot_slot_1_profile",
	"bot_slot_2_profile",
	"bot_slot_3_profile",
	"bot_slot_4_profile",
	"bot_slot_5_profile",
}

-- Saved slot values of retired templates, mapped to the template that replaced them.
-- adamant_drone was the Nuncio-Aquila build; its slots now get Castigator's Stance.
local RETIRED_PROFILE_CHOICES = {
	adamant_drone = "adamant_stance",
}

-- Slot value "random": a built-in template no bot has had this mission. Each class with such a
-- template is equally likely, then each of its unused templates; classes may repeat.
local RANDOM_CHOICE = "random"
-- Templates handed out this mission, random or chosen.
local _used_templates = {}

local ATTACHMENT_SLOT_NAMES = {
	"slot_attachment_1",
	"slot_attachment_2",
	"slot_attachment_3",
}

-- ProfileUtils.bot_character_name (utilities/profile_utils.lua:727-741) picks a bot name from
-- BotSettings.bot_names[breed][gender] and returns this placeholder when that list is missing.
-- bot_names only has `human` (settings/bot/bot_settings.lua:87-221), so every Skitarius
-- (breed "cryptic", cryptic_archetype.lua:26) and Ogryn (breed "ogryn", ogryn_archetype.lua:24)
-- bot is named "<bot_character_name>", the base-game bot_cryptic_* bots included.
local PROFILE_UTILS_PATH = "scripts/utilities/profile_utils"
local PROFILE_UTILS_SENTINEL = "__bb_bot_profiles_installed"
-- Fresh table per module load: DMF drops our hooks on reload but ProfileUtils keeps the
-- sentinel, so the installer must only skip when this same load already installed (#116).
local LOAD_TOKEN = {}
local PLACEHOLDER_BOT_NAME = "<bot_character_name>"
local FALLBACK_BOT_NAMES = {
	cryptic = {
		"Vex-Theta 7",
		"Alpha-Kappa 12",
		"Sigma-Rho 4",
		"Delta-Omicron 9",
		"Tau-Epsilon 3",
		"Kappa-Lambda 21",
		"Theta-Xi 5",
		"Omega-Zeta 16",
		"Ixon-Mu 8",
		"Rho-Chi 11",
		"Psi-Delta 2",
		"Nu-Gamma 14",
		"Phi-Beta 6",
		"Xi-Iota 19",
		"Epsilon-Pi 10",
		"Zeta-Upsilon 13",
	},
	ogryn = {
		"Grukk",
		"Brugg",
		"Thokk",
		"Lugg",
		"Dragg",
		"Murg",
		"Krull",
		"Gorrb",
		"Skarg",
		"Rokk",
		"Bulga",
		"Hruk",
	},
}
-- Names handed out this mission, so two bots of one breed do not share a name.
local _used_fallback_names = {}

local _profile_templates

local function _copy_item_overrides(entries)
	local copy = {}

	if type(entries) ~= "table" then
		return copy
	end

	for index, entry in ipairs(entries) do
		copy[index] = {
			id = entry.id,
			rarity = entry.rarity,
			value = entry.value ~= nil and entry.value or 1,
		}
	end

	return copy
end

local function _ensure_loadout_metadata(profile)
	profile.loadout_item_ids = profile.loadout_item_ids or {}
	profile.loadout_item_data = profile.loadout_item_data or {}

	for slot_name, item in pairs(profile.loadout or {}) do
		local item_name = item and item.name

		if item_name and not profile.loadout_item_ids[slot_name] then
			profile.loadout_item_ids[slot_name] = item_name .. slot_name
		end

		if item_name and not profile.loadout_item_data[slot_name] then
			profile.loadout_item_data[slot_name] = {
				id = item_name,
			}
		end
	end
end

-- Resolved profiles cache: built on first use by resolving item strings to objects.
-- Keyed by class name. Reset on GameplayStateRun enter (item catalog may change).
local _resolved_profiles = {}

-- Per-class throttle for profile-resolution failure warnings: once a class trips
-- a given failure reason, the warning fires the first time unconditionally and
-- the detailed payload still gates on debug flag.
local _warned_resolution = {}
local function _warn_resolution(key, message)
	if _warned_resolution[key] then
		return
	end
	_warned_resolution[key] = true
	if _mod and _mod.warning then
		_mod:warning("BetterBots: " .. message)
	end
end

-- MasterItems._validate_overrides (master_items.lua:92) drops trait and perk ids the
-- item catalog lacks without a word, so a misspelled blessing ships a bot without it.
local function _warn_missing_overrides(item_definitions, class_name, slot_name, overrides)
	for _, kind in ipairs({ "traits", "perks" }) do
		for _, entry in ipairs(overrides[kind]) do
			if rawget(item_definitions, entry.id) == nil then
				_warn_resolution(
					"override_missing:" .. class_name .. ":" .. slot_name .. ":" .. tostring(entry.id),
					"dropped "
						.. kind:sub(1, -2)
						.. " id "
						.. tostring(entry.id)
						.. " from "
						.. slot_name
						.. " on "
						.. class_name
						.. " (not in the item catalog)"
				)
			end
		end
	end
end

local function _get_slot_profile_choice(slot_index)
	if not _mod then
		return "none"
	end

	local setting_id = SLOT_SETTING_IDS[slot_index]
	if not setting_id then
		return "none"
	end

	local choice = _mod:get(setting_id) or "none"
	return RETIRED_PROFILE_CHOICES[choice] or choice
end

local function _deep_copy_profile(source)
	local copy = {}
	for k, v in pairs(source) do
		if type(v) == "table" then
			copy[k] = _deep_copy_profile(v)
		else
			copy[k] = v
		end
	end
	return copy
end

local TALENT_LAYOUT_PATH_FIELDS = { "talent_layout_file_path", "specialization_talent_layout_file_path" }
-- Profile field holding each layout's point budget, as ProfileUtils.character_to_profile
-- fills it from backend progression (utilities/profile_utils.lua:655-663).
local LAYOUT_POINT_FIELDS = {
	talent_layout_file_path = "talent_points",
	specialization_talent_layout_file_path = "expertise_points",
}

-- Specialization (Stimm Lab) points each resolved template spends, keyed by template name.
local _specialization_points = {}

-- Selects the node.choices entry that puts an ability_choice node's ability (Sisters
-- Novitiate) in `wanted_slot`, the way TalentLayoutParser stores a real character's pick
-- (talent_layout_parser.lua:286-298): a 1-based index, or 0 for the node's own target_slot.
local function _node_choice(node, wanted_slot)
	for index, choice in ipairs(node.choices or {}) do
		if choice.target_slot == wanted_slot then
			return index, wanted_slot
		end
	end
	return 0, node.target_slot
end

-- The layout supplies target_slot and node_name for the profile's talents;
-- `talent_slots` names the slot of each ability_choice pick.
-- A talent that claims a slot prevents the base talent for that slot from being added.
-- The Cartel Special also reads the Stimm Lab's selected nodes and point budget
-- to calculate its recharge time.
local function _talents_from_template(class_name, archetype, template_talents, talent_slots)
	local node_by_talent = {}
	local field_by_talent = {}
	local points = {}

	for i = 1, #TALENT_LAYOUT_PATH_FIELDS do
		local layout_path = archetype[TALENT_LAYOUT_PATH_FIELDS[i]]
		local ok, layout = false, nil
		if layout_path then
			ok, layout = pcall(require, layout_path)
		end

		if ok and type(layout) == "table" and layout.nodes then
			local point_field = LAYOUT_POINT_FIELDS[TALENT_LAYOUT_PATH_FIELDS[i]]
			-- A max-level character's budget is the full tree (`node_points`, 30 for every tree).
			points[point_field] = layout.node_points
			for _, node in ipairs(layout.nodes) do
				if node.talent and not node_by_talent[node.talent] then
					node_by_talent[node.talent] = node
					field_by_talent[node.talent] = point_field
				end
			end
		end
	end

	local known_talents = archetype.talents
	local talents = {}
	local selected_nodes = {}
	local specialization_spent = 0
	for talent_name, tier in pairs(template_talents or {}) do
		local node = node_by_talent[talent_name]
		if known_talents and not known_talents[talent_name] then
			_warn_resolution(
				"unknown_talent:" .. class_name .. ":" .. talent_name,
				"unknown talent " .. talent_name .. " in the " .. class_name .. " profile"
			)
		elseif not node and _debug_enabled() then
			-- The engine applies talent definitions by name; a node missing from the tree
			-- only means the build no longer matches the current tree layout.
			_debug_log(
				"bot_profiles:talent_not_in_tree:" .. class_name .. ":" .. talent_name,
				0,
				"talent " .. talent_name .. " is not in the " .. class_name .. " talent tree (no target_slot)"
			)
		end
		local choice, target_slot = 0, nil
		if node then
			choice, target_slot = _node_choice(node, talent_slots and talent_slots[talent_name])
		end
		talents[talent_name] = {
			tier = tier,
			target_slot = target_slot,
			node_name = node and node.widget_name,
		}
		if node then
			selected_nodes[node.widget_name] = { tier = tier, choice = choice }
			if field_by_talent[talent_name] == "expertise_points" then
				-- Same sum as TalentLayoutParser.profile_specialization_node_points_spent.
				specialization_spent = specialization_spent + tier * (node.cost or 0)
			end
		end
	end
	_specialization_points[class_name] = points.expertise_points and specialization_spent or nil

	return talents, selected_nodes, points
end

-- Retries until the local player has a profile; logs the miss once per mission.
local function _mission_player_snapshot()
	if _player_snapshot then
		return _player_snapshot
	end
	_player_snapshot = _player_adaptation and _player_adaptation.snapshot() or nil
	if not _player_snapshot and not _player_snapshot_missing_logged then
		_player_snapshot_missing_logged = true
		if _debug_enabled() then
			_debug_log(
				"bot_profiles:adapt_no_player",
				0,
				"bots match the player but the local player has no profile yet; resolving bots unadapted",
				nil,
				"info"
			)
		end
	end
	return _player_snapshot
end

-- The level and talent points every bot takes, or nil for the template's full build: Bot level
-- Max, or a player without a profile. A fixed level grants that many points, the backend's rule
-- (player_adaptation.lua snapshot_from_profile).
local function _bot_level(progression)
	if progression.level == "fixed" then
		return { level = progression.fixed_level, talent_points = progression.fixed_level, source = "fixed" }
	end
	local snapshot = progression.level == "match" and _mission_player_snapshot()
	return snapshot and { level = snapshot.level, talent_points = snapshot.talent_points, source = "player" } or nil
end

local function _outfit_tier(progression, bot_level)
	if progression.outfit ~= "level" then
		return progression.outfit
	end
	return _outfit_tiers.tier_for_level(bot_level and bot_level.level)
end

-- Below the endgame outfit tier, random slots skip the DLC classes (archetype.requires_dlc,
-- adamant_archetype.lua:41, broker_archetype.lua:43, cryptic_archetype.lua:45,
-- dauntless_archetype.lua:46). Returns the archetype table to filter with, or nil.
local function _random_dlc_filter()
	local progression = _bot_progression()
	local bot_level = _bot_level(progression)
	local tier = _outfit_tier(progression, bot_level)
	if tier == "endgame" then
		return nil
	end
	local ok, Archetypes = pcall(require, "scripts/settings/archetype/archetypes")
	if not (ok and Archetypes) then
		return nil
	end

	if not _random_dlc_gate_logged and _debug_enabled() then
		_random_dlc_gate_logged = true
		_debug_log(
			"bot_profiles:random_dlc_gate",
			0,
			"random slots skip DLC classes at bot level "
				.. tostring(bot_level and bot_level.level or "max")
				.. " (outfit tier "
				.. tostring(tier)
				.. ")",
			nil,
			"info"
		)
	end

	return Archetypes
end

local function _pick_random_template()
	local dlc_archetypes = _random_dlc_filter()
	local unused_by_class, classes = {}, {}
	for key, template in pairs(_profile_templates.DEFAULT_PROFILE_TEMPLATES) do
		local class_name = template.archetype
		local archetype = dlc_archetypes and dlc_archetypes[class_name]
		if not _used_templates[key] and not (archetype and archetype.requires_dlc) then
			local keys = unused_by_class[class_name]
			if not keys then
				keys = {}
				unused_by_class[class_name] = keys
				classes[#classes + 1] = class_name
			end
			keys[#keys + 1] = key
		end
	end

	-- Five slots never use up the built-in templates, nor the four base classes' ones. Sorted
	-- so a seeded math.random gives the same pick whatever the table order.
	table.sort(classes)
	local keys = unused_by_class[classes[math.random(#classes)]]
	table.sort(keys)
	return keys[math.random(#keys)]
end

local function _log_adaptation(class_name, bot_level, adapted)
	local parts = {}
	local talents = adapted.talents
	if talents then
		parts[#parts + 1] = "talents kept "
			.. tostring(talents.kept)
			.. "/"
			.. tostring(talents.total)
			.. " (points "
			.. tostring(talents.budget)
			.. ")"
	end
	if adapted.power then
		parts[#parts + 1] = "weapon power "
			.. tostring(adapted.power.slot_primary)
			.. "/"
			.. tostring(adapted.power.slot_secondary)
		parts[#parts + 1] = "traits/perks kept "
			.. tostring(adapted.overrides_kept)
			.. "/"
			.. tostring(adapted.overrides_total)
	end
	parts[#parts + 1] = "outfit tier " .. tostring(adapted.outfit_tier)
	_debug_log(
		"bot_profiles:adapted:" .. class_name,
		0,
		"adapted "
			.. class_name
			.. " to bot level "
			.. (bot_level and tostring(bot_level.level) .. " (" .. bot_level.source .. ")" or "max")
			.. ": "
			.. table.concat(parts, ", "),
		nil,
		"info"
	)
end

local function _resolve_profile_template(class_name)
	if _resolved_profiles[class_name] then
		return _resolved_profiles[class_name]
	end

	local templates = _profile_templates and _profile_templates.DEFAULT_PROFILE_TEMPLATES or {}
	local template = templates[class_name]
	local is_user_template = false
	if not template and _user_profiles and _user_profiles.is_user_key(class_name) then
		template = _user_profiles.template(class_name)
		is_user_template = template ~= nil
	end
	if not template then
		return nil
	end

	local ok_mi, MasterItems = pcall(require, "scripts/backend/master_items")
	local ok_lp, LocalProfileBackendParser = pcall(require, "scripts/utilities/local_profile_backend_parser")
	local ok_ar, Archetypes = pcall(require, "scripts/settings/archetype/archetypes")
	local ok_pt, PlayerTalents = pcall(require, "scripts/utilities/player_talents/player_talents")

	if
		not (
			ok_mi
			and MasterItems
			and ok_lp
			and LocalProfileBackendParser
			and ok_ar
			and Archetypes
			and ok_pt
			and PlayerTalents
		)
	then
		if _mod and _mod.warning then
			_mod:warning("BetterBots: profile resolution unavailable (missing engine module)")
		end
		return nil
	end

	local item_definitions = MasterItems.get_cached()

	if not item_definitions then
		if _debug_enabled() then
			_debug_log(
				"bot_profiles:no_items",
				0,
				"MasterItems not cached yet, cannot resolve profile for " .. class_name
			)
		end
		return nil
	end

	local profile = _deep_copy_profile(template)

	-- Resolve archetype string to the Archetypes table entry.
	-- The spawning pipeline (package_synchronizer_client) reads archetype.name,
	-- so it must be the resolved table, not the raw string.
	local archetype_table = Archetypes[template.archetype]
	if not archetype_table then
		_warn_resolution(
			"bad_archetype:" .. class_name,
			"profile resolution failed for "
				.. class_name
				.. " (unknown archetype '"
				.. tostring(template.archetype)
				.. "')"
		)
		if _debug_enabled() then
			_debug_log(
				"bot_profiles:bad_archetype",
				0,
				"unknown archetype '" .. tostring(template.archetype) .. "' for " .. class_name
			)
		end
		return nil
	end
	profile.archetype = archetype_table

	-- User profiles name catalog items the file checks could not see; a weapon the catalog
	-- lacks or the class cannot use stops the profile before any item resolves.
	if is_user_template then
		local catalog_errors, catalog_notes = _user_profiles.catalog_errors(template, item_definitions, archetype_table)
		for _, note in ipairs(catalog_notes) do
			_warn_resolution(
				"user_catalog_note:" .. class_name .. ":" .. note,
				"custom profile " .. class_name .. ": " .. note
			)
		end
		if #catalog_errors > 0 then
			_user_profiles.record_runtime_errors(class_name, catalog_errors)
			for _, message in ipairs(catalog_errors) do
				_warn_resolution(
					"user_catalog:" .. class_name .. ":" .. message,
					"custom profile " .. class_name .. " not used: " .. message
				)
			end
			return nil
		end
	end

	-- Bot progression (#122, #126). The player is only read when level or gear matches them.
	local progression = _bot_progression()
	local bot_level = _bot_level(progression)
	local outfit_tier = _outfit_tier(progression, bot_level)
	local gear_setting = progression.gear
	local gear_snapshot = gear_setting == "match" and _mission_player_snapshot() or nil
	local gear_caps = GEAR_CAPS[gear_setting]
	-- Parts applied to this template, for the one adaptation log line.
	local adapted = { outfit_tier = outfit_tier }
	if bot_level then
		profile.current_level = bot_level.level
	end

	-- Add cosmetic overrides (e.g. ogryn body meshes) to loadout for resolution
	if template.cosmetic_overrides then
		for slot_name, item_id in pairs(template.cosmetic_overrides) do
			profile.loadout[slot_name] = item_id
		end
	end

	-- The outfit tier's gear slots replace the template's; endgame keeps it.
	if outfit_tier ~= "endgame" then
		for slot_name, item_id in
			pairs(_outfit_tiers.overrides_for(template.archetype, template.gender, outfit_tier) or {})
		do
			profile.loadout[slot_name] = item_id
		end
		-- Starter and mid tops hide less of the body than the curated gear, so the tier
		-- names the body slots (arms, legs) it needs; nil keeps the template's.
		for slot_name, item_id in
			pairs(_outfit_tiers.body_overrides_for(template.archetype, template.gender, outfit_tier) or {})
		do
			profile.loadout[slot_name] = item_id
		end
	end

	local item_overrides = {}
	local weapon_overrides = template.weapon_overrides or {}

	for slot_name, overrides in pairs(weapon_overrides) do
		item_overrides[slot_name] = {
			traits = _copy_item_overrides(overrides.traits),
			perks = _copy_item_overrides(overrides.perks),
		}
	end

	if template.curios then
		for index, curio in ipairs(template.curios) do
			local slot_name = ATTACHMENT_SLOT_NAMES[index]

			if not slot_name then
				break
			end

			if curio.master_item_id then
				profile.loadout[slot_name] = curio.master_item_id
				item_overrides[slot_name] = {
					traits = _copy_item_overrides(curio.traits),
					perks = _copy_item_overrides(curio.perks),
				}
			else
				_warn_resolution(
					"gadget_missing:" .. class_name .. ":" .. slot_name,
					"skipping runtime curio for "
						.. slot_name
						.. " on "
						.. class_name
						.. " (missing master_item_id for "
						.. tostring(curio.name)
						.. ")"
				)
				if _debug_enabled() then
					_debug_log(
						"bot_profiles:gadget_missing:" .. class_name .. ":" .. slot_name,
						0,
						"skipping runtime curio for "
							.. slot_name
							.. " (missing master_item_id for "
							.. tostring(curio.name)
							.. ")"
					)
				end
			end
		end
	end

	-- Cap blessing/perk count and rank at the player's same slot, or at the gear setting's caps;
	-- an empty player slot keeps the template's.
	if gear_snapshot or gear_caps then
		local kept, total = 0, 0
		for slot_name, overrides in pairs(item_overrides) do
			local slot_caps = gear_snapshot and _player_adaptation.override_caps_for_slot(gear_snapshot, slot_name)
			local trait_caps = slot_caps and slot_caps.traits or gear_caps
			local perk_caps = slot_caps and slot_caps.perks or gear_caps
			total = total + #overrides.traits + #overrides.perks
			if trait_caps then
				overrides.traits = _player_adaptation.trim_entries(overrides.traits, trait_caps)
				overrides.perks = _player_adaptation.trim_entries(overrides.perks, perk_caps)
			end
			kept = kept + #overrides.traits + #overrides.perks
		end
		adapted.power = {}
		adapted.overrides_kept = kept
		adapted.overrides_total = total
	end

	-- Resolve all template strings to item objects.
	-- For weapon slots with overrides (blessings/perks), use get_item_instance with a
	-- synthetic gear table so overrides are merged onto the base item via the proxy metatable.
	-- For everything else (cosmetics, trinkets), use get_item_or_fallback (bare definition).
	--
	-- Weapon stat quality: configurable via the "Bot gear" setting.
	-- In-game, players empower weapons at the Omnissiah in steps of 10, up to power 500.
	-- Power level drives how far each stat bar fills. In-game, bars range ~60% (basic)
	-- to ~80% (perfect/max). A real perfect weapon has one dump stat (~60%) and the
	-- rest at ~80%, NOT all five at 80%. Modelling per-stat distribution was deferred —
	-- we use a uniform stat_value for all stats instead. At power 500 with 5 stats,
	-- stat_value ≈ 0.76 (~75% bar each). This is a simplification: real weapons have
	-- uneven distributions, but uniform values are good enough for bot gameplay.
	--
	-- Under the hood: base_stats[].value (0.0-1.0) lerps between each stat template's
	-- "basic" and "perfect" values. The expertise formula is:
	--   expertise = floor((sum(values)*100 - 80) / 6) * 10
	-- Reversing: stat_value_per_stat = (power/10 * 6 + 80) / num_stats / 100
	-- For a 5-stat weapon at power 500: (50*6+80)/5/100 = 380/500 = 0.76
	--
	-- "By difficulty" (auto) matches what a player at that tier would have; it also covers the
	-- slots where a matched player has no weapon.
	local QUALITY_POWER_LEVELS = { low = 200, medium = 350, high = 450, max = 500 }
	local AUTO_POWER_BY_CHALLENGE = {
		[1] = 200, -- sedition
		[2] = 300, -- uprising
		[3] = 380, -- malice
		[4] = 450, -- heresy
		[5] = 500, -- damnation/havoc
	}

	local target_power = QUALITY_POWER_LEVELS[gear_setting]
	if not target_power then
		local difficulty_manager = Managers and Managers.state and Managers.state.difficulty
		local challenge = difficulty_manager and difficulty_manager:get_challenge() or 3
		target_power = AUTO_POWER_BY_CHALLENGE[challenge] or 380
	end

	for slot_name, item_id in pairs(profile.loadout) do
		local overrides = item_overrides[slot_name]
		if overrides then
			local master_overrides = {
				traits = _copy_item_overrides(overrides.traits),
				perks = _copy_item_overrides(overrides.perks),
			}
			_warn_missing_overrides(item_definitions, class_name, slot_name, master_overrides)
			local is_weapon_slot = slot_name == "slot_primary" or slot_name == "slot_secondary"
			local slot_power = target_power
			local adapted_power = is_weapon_slot and adapted.power
			if adapted_power then
				slot_power = _player_adaptation.weapon_power_for_slot(gear_snapshot, slot_name) or target_power
				adapted_power[slot_name] = slot_power
			end

			if is_weapon_slot then
				-- Read the master item definition to discover its stat names,
				-- then construct a base_stats array with uniform quality value.
				-- Discover stat names from the weapon template (NOT the MasterItems catalog —
				-- the catalog doesn't carry base_stats). Extract template name from the content
				-- path and look it up in WeaponTemplates.
				-- pcall-wrap the require: if Fatshark renames the weapon-templates path in a
				-- patch the mod must still fall back gracefully (warn once, skip the
				-- base_stats override) instead of throwing through the add_bot hook.
				local ok_wt, WeaponTemplates =
					pcall(require, "scripts/settings/equipment/weapon_templates/weapon_templates")
				local template_name = item_id:match("([^/]+)$") -- e.g. "combatsword_p2_m1"
				local weapon_template = ok_wt
						and type(WeaponTemplates) == "table"
						and template_name
						and WeaponTemplates[template_name]
					or nil
				if not ok_wt or type(WeaponTemplates) ~= "table" then
					_warn_resolution(
						"weapon_templates_unavailable",
						"weapon_templates engine module unavailable; bot weapons ship without base_stats override"
					)
				end
				local base_stats_override = {}
				if weapon_template and weapon_template.base_stats then
					for stat_name, _ in pairs(weapon_template.base_stats) do
						base_stats_override[#base_stats_override + 1] = { name = stat_name }
					end
				end
				local num_stats = math.max(1, #base_stats_override)
				local total_stat_points = slot_power / 10 * 6 + 80
				local stat_value = math.min(1.0, total_stat_points / num_stats / 100)
				for _, stat in ipairs(base_stats_override) do
					stat.value = stat_value
				end

				-- baseItemLevel for display: use total_stat_points (matches total_stats_value)
				master_overrides.baseItemLevel = math.floor(total_stat_points + 0.5)
				master_overrides.base_stats = base_stats_override
			end

			local gear_id = "betterbots_" .. class_name .. "_" .. slot_name
			local gear = {
				masterDataInstance = {
					id = item_id,
					overrides = master_overrides,
				},
				slots = { slot_name },
			}
			local item = MasterItems.get_item_instance(gear, gear_id)
			if not item then
				_warn_resolution(
					"item_fail:" .. class_name .. ":" .. slot_name,
					"failed to resolve weapon " .. tostring(item_id) .. " for " .. slot_name .. " on " .. class_name
				)
				if _debug_enabled() then
					_debug_log(
						"bot_profiles:item_fail:" .. class_name .. ":" .. slot_name,
						0,
						"failed to resolve weapon " .. tostring(item_id) .. " for " .. slot_name
					)
				end
				return nil
			end
			profile.loadout[slot_name] = item

			if _debug_enabled() then
				if is_weapon_slot then
					local stat_names = {}
					local debug_base_stats = master_overrides.base_stats or {}
					local stat_value = debug_base_stats[1] and debug_base_stats[1].value or 0

					for _, s in ipairs(debug_base_stats) do
						stat_names[#stat_names + 1] = s.name:match("([^_]+_stat)$") or s.name
					end

					_debug_log(
						"bot_profiles:weapon:" .. class_name .. ":" .. slot_name,
						0,
						slot_name
							.. " quality="
							.. tostring(gear_setting)
							.. " power="
							.. tostring(slot_power)
							.. " stat_value="
							.. string.format("%.2f", stat_value)
							.. " baseItemLevel="
							.. tostring(master_overrides.baseItemLevel)
							.. " stats="
							.. tostring(#debug_base_stats)
							.. " ("
							.. table.concat(stat_names, ",")
							.. ")"
							.. " traits="
							.. tostring(#(master_overrides.traits or {}))
							.. " perks="
							.. tostring(#(master_overrides.perks or {}))
					)
				else
					_debug_log(
						"bot_profiles:gadget:" .. class_name .. ":" .. slot_name,
						0,
						slot_name
							.. " item="
							.. tostring(item_id)
							.. " traits="
							.. tostring(#(master_overrides.traits or {}))
							.. " perks="
							.. tostring(#(master_overrides.perks or {}))
					)
				end
			end
		else
			local item = MasterItems.get_item_or_fallback(item_id, slot_name, item_definitions)
			if not item then
				_warn_resolution(
					"item_fail:" .. class_name .. ":" .. slot_name,
					"failed to resolve item " .. tostring(item_id) .. " for " .. slot_name .. " on " .. class_name
				)
				if _debug_enabled() then
					_debug_log(
						"bot_profiles:item_fail:" .. class_name .. ":" .. slot_name,
						0,
						"failed to resolve item " .. tostring(item_id) .. " for " .. slot_name
					)
				end
				return nil
			end
			profile.loadout[slot_name] = item
		end
	end

	local template_talents = template.talents
	local talent_budget
	if bot_level then
		-- Budget applies to the main tree only; the specialization tree keeps its picks.
		local layout_path = archetype_table.talent_layout_file_path
		local ok_layout, layout = false, nil
		if layout_path then
			ok_layout, layout = pcall(require, layout_path)
		end
		if ok_layout and type(layout) == "table" and layout.nodes then
			local tree_points = layout.talent_points or layout.node_points
			talent_budget = tree_points and math.min(bot_level.talent_points, tree_points) or bot_level.talent_points
			local info
			template_talents, info = _player_adaptation.prune_talents(layout, template_talents, talent_budget)
			adapted.talents = info
		end
	end

	local talents, selected_nodes, points =
		_talents_from_template(class_name, archetype_table, template_talents, template.talent_slots)
	profile.talents = talents
	profile.selected_nodes = selected_nodes
	profile.talent_points = talent_budget or points.talent_points or 0
	profile.expertise_points = points.expertise_points or 0

	-- Since 1.14 the local parser only fills profile metadata; the caller adds base talents.
	local parse_ok, parse_err = pcall(function()
		PlayerTalents.add_archetype_base_talents(profile, talents)
		LocalProfileBackendParser.parse_profile(profile, "betterbots_" .. class_name)
	end)
	if not parse_ok then
		if _mod and _mod.warning then
			_mod:warning("BetterBots: profile parse failed for " .. class_name .. ": " .. tostring(parse_err))
		end
		return nil
	end

	_ensure_loadout_metadata(profile)

	-- The package synchronizer client iterates visual_loadout to resolve item packages.
	-- Bot profiles don't have visual_loadout natively — vanilla bots get it set elsewhere.
	-- Set it to loadout so the package system finds our weapons.
	profile.visual_loadout = profile.visual_loadout or profile.loadout

	_resolved_profiles[class_name] = profile

	if _debug_enabled() then
		_debug_log(
			"bot_profiles:resolved:" .. class_name,
			0,
			"resolved profile for " .. class_name .. " (archetype=" .. tostring(profile.archetype) .. ")"
		)
	end
	if (bot_level or adapted.power or outfit_tier ~= "endgame") and _debug_enabled() then
		_log_adaptation(class_name, bot_level, adapted)
	end

	return profile
end

-- Resolve the profile for a given bot spawn. Returns (resolved_profile, was_swapped).
-- Extracted from the hook for testability.
local function resolve_profile(profile)
	_spawn_counter = _spawn_counter + 1
	local slot_index = _spawn_counter

	if slot_index > #SLOT_SETTING_IDS then
		return profile, false
	end

	-- Real backend character profiles (Tertium-assigned player characters) always
	-- have a persistent `name` field from the character backend. Vanilla bot profiles
	-- (including Tertium "None" pass-throughs) never have `name` — they use
	-- `name_list_id` instead. Neither `character_id` nor `current_level` is reliable:
	-- vanilla bots get character_id="high_bot_N" and current_level=1 after parse_profile().
	-- This check is load-order-independent and handles both #68 scenarios:
	-- (a) real Tertium veterans preserved, (b) Tertium "None" stubs overridden.
	local has_real_character = profile.character_id and profile.name
	if has_real_character then
		if _debug_enabled() then
			_debug_log(
				"bot_profiles:yield_character_id:" .. tostring(slot_index),
				0,
				"preserving external profile for bot slot "
					.. tostring(slot_index)
					.. " (character_id="
					.. tostring(profile.character_id)
					.. ", name="
					.. tostring(profile.name)
					.. ")"
			)
		end
		return profile, false
	end

	-- If another mod (Tertium4Or5/6) already swapped the profile to a non-veteran
	-- class, yield — vanilla only spawns veterans, so a non-veteran archetype means
	-- another mod provided a real player character for this slot.
	-- Note: profile.archetype can be a resolved table (with .name field) or a string.
	local archetype = profile.archetype
	local archetype_name = type(archetype) == "table" and archetype.name or archetype
	if archetype_name and archetype_name ~= "veteran" then
		return profile, false
	end

	local choice = _get_slot_profile_choice(slot_index)
	if choice == "none" then
		return profile, false
	end
	local is_random = choice == RANDOM_CHOICE
	if is_random then
		choice = _pick_random_template()
	end
	_used_templates[choice] = true

	local resolved = _resolve_profile_template(choice)
	if not resolved then
		if _user_profiles and _user_profiles.is_user_key(choice) then
			_warn_resolution(
				"user_profile_unavailable:" .. choice,
				"bot slot "
					.. tostring(slot_index)
					.. ": custom profile "
					.. choice
					.. " is not loaded or failed its checks; the slot keeps the base-game bot (see /bb_profiles)"
			)
		end
		if _debug_enabled() then
			_debug_log(
				"bot_profiles:resolve_failed:" .. tostring(slot_index),
				0,
				"bot slot " .. tostring(slot_index) .. " failed to resolve profile for " .. tostring(choice)
			)
		end
		return profile, false
	end

	-- Guard against partial-mutation: committing archetype/talents without resolved
	-- primary+secondary weapons would leave the bot flagged as e.g. a zealot but
	-- holding vanilla veteran weapons. Reject before touching `profile`.
	local resolved_loadout = resolved.loadout
	if not (resolved_loadout and resolved_loadout.slot_primary and resolved_loadout.slot_secondary) then
		_warn_resolution(
			"missing_weapon_slots:" .. tostring(choice),
			"resolved profile for " .. tostring(choice) .. " is missing slot_primary or slot_secondary"
		)
		return profile, false
	end

	-- Mutate the vanilla profile in-place rather than replacing it entirely.
	-- The vanilla profile has cosmetic slots, body data, and visual_loadout already
	-- set up correctly. We swap class identity fields (archetype, level, gender, voice,
	-- weapons, talents, gestalts, companion) and cosmetics. Other vanilla fields (trinkets, etc.)
	-- are preserved. Weapon item objects are MasterItems cache references — no copying.
	profile.archetype = resolved.archetype
	profile.current_level = resolved.current_level or 30
	profile.gender = resolved.gender
	profile.selected_voice = resolved.selected_voice
	-- Deep-copy: same-class bots must not share mutable talent entries
	profile.talents = _deep_copy_profile(resolved.talents or {})
	profile.runtime_talents = {}
	profile.selected_nodes = _deep_copy_profile(resolved.selected_nodes or {})
	profile.talent_points = resolved.talent_points
	profile.expertise_points = resolved.expertise_points
	profile.bot_gestalts = {}
	for k, v in pairs(resolved.bot_gestalts or {}) do
		profile.bot_gestalts[k] = v
	end
	-- Vanilla bot profiles have no companion; HumanPlayer.companion_name reads its name for
	-- the dog's nameplate, which shows "<Missing Name>" without one.
	profile.companion = resolved.companion and _deep_copy_profile(resolved.companion) or nil
	-- Dialogue applies these vox filters to cryptic voices (dialogue_extension.lua:185-186,
	-- 312-318); the base-game cryptic bots roll them per profile (ingame_bot_profiles.lua:1200-1204).
	profile.voice_effects = resolved.voice_effects and _deep_copy_profile(resolved.voice_effects) or nil
	-- ProfileUtils.get_bot_profile (utilities/profile_utils.lua:596-604) only
	-- shallow-copies the cached profile from settings/bot_character_profiles.lua,
	-- so these nested tables belong to the engine cache. Copy them before writing,
	-- or later bots reusing the same identifier inherit this bot's gear.
	local item_ids = {}
	for k, v in pairs(profile.loadout_item_ids or {}) do
		item_ids[k] = v
	end
	profile.loadout_item_ids = item_ids
	local item_data_by_slot = {}
	for k, v in pairs(profile.loadout_item_data or {}) do
		item_data_by_slot[k] = v
	end
	profile.loadout_item_data = item_data_by_slot
	profile.visual_loadout = profile.visual_loadout or {}

	for slot_name, item in pairs(resolved.loadout or {}) do
		profile.loadout[slot_name] = item

		local item_name = item and item.name
		local item_id = resolved.loadout_item_ids and resolved.loadout_item_ids[slot_name] or nil
		local item_data = resolved.loadout_item_data and resolved.loadout_item_data[slot_name] or nil

		profile.loadout_item_ids[slot_name] = item_id
			or (item_name and item_name .. slot_name)
			or profile.loadout_item_ids[slot_name]

		if item_data then
			-- Deep-copy: the resolved profile is cached per template choice, so
			-- assigning its nested tables by reference would share mutable
			-- item_data between same-class bots (see talents/bot_gestalts above).
			profile.loadout_item_data[slot_name] = _deep_copy_profile(item_data)
		elseif item_name and not profile.loadout_item_data[slot_name] then
			profile.loadout_item_data[slot_name] = {
				id = item_name,
			}
		end

		profile.visual_loadout[slot_name] = item
	end

	-- Guard against 1.11+ profile overwrite (#65): the network-sync pipeline
	-- JSON-serializes and reconstructs the profile, losing weapon overrides and
	-- running validate_talent_layouts (new in 1.11). Tag the profile so that:
	-- (1) unit_templates.lua skips talent re-validation (is_local_profile)
	-- (2) our BotPlayer.set_profile hook blocks the lossy overwrite (_bb_resolved)
	profile.is_local_profile = true
	profile._bb_resolved = true
	-- Read by bot_performance.lua to name the bot's build.
	profile._bb_template = choice
	_last_resolve_t = os.clock()

	if resolved.user_key and _debug_enabled() then
		_debug_log(
			"bot_profiles:user_profile:" .. tostring(slot_index),
			0,
			"bot slot "
				.. tostring(slot_index)
				.. ' uses custom profile "'
				.. tostring(resolved.display_name)
				.. '" ('
				.. choice
				.. ", "
				.. tostring(resolved.archetype and resolved.archetype.name)
				.. ")",
			nil,
			"info"
		)
	end

	if _debug_enabled() then
		local companion_gear = profile.visual_loadout.slot_companion_gear_full
		_debug_log(
			"bot_profiles:swap:" .. tostring(slot_index),
			0,
			"bot slot "
				.. tostring(slot_index)
				.. " → "
				.. tostring(choice)
				.. (is_random and " (random)" or "")
				.. (
					profile.companion
						and (" (companion " .. tostring(profile.companion.name) .. ", gear " .. tostring(
							companion_gear and companion_gear.name
						) .. ")")
					or ""
				)
		)

		local stimm_points = _specialization_points[choice]
		if stimm_points then
			-- The engine's own lerp, so the log shows what the ability extension charges
			-- (player_unit_ability_extension.lua:1457-1460).
			local ok_pa, PlayerAbilities = pcall(require, "scripts/settings/ability/player_abilities/player_abilities")
			local syringe = ok_pa and type(PlayerAbilities) == "table" and PlayerAbilities.broker_ability_syringe
			local cost = syringe and syringe.resource_cost_per_charge
			local recharge
			if syringe and type(cost) == "table" and syringe.resource_cost_per_charge_lerp_func then
				local ok_lerp, value = pcall(syringe.resource_cost_per_charge_lerp_func, profile, cost.min, cost.max)
				recharge = ok_lerp and value or nil
			end
			_debug_log(
				"bot_profiles:stimm_points:" .. tostring(slot_index),
				0,
				"bot slot "
					.. tostring(slot_index)
					.. " Stimm Lab points "
					.. tostring(stimm_points)
					.. "/"
					.. tostring(profile.expertise_points)
					.. (recharge and (", Cartel Special recharge " .. tostring(recharge) .. " s") or ""),
				nil,
				"info"
			)
		end
	end

	return profile, true
end

local function _hook_require_now(path, callback)
	local hook_require_now = _mod and _mod.hook_require_now
	if hook_require_now then
		return hook_require_now(_mod, path, callback, 4)
	end

	if _mod and _mod.warning and _mod._raw_hook_require then
		_mod:warning("BetterBots: hook_require_now_missing for " .. tostring(path))
	end
	return _mod["hook_require"](_mod, path, callback)
end

-- Only replaces the base-game placeholder; breeds with a name list keep the base-game pick.
local function _bot_character_name(func, profile)
	local name = func(profile)
	if name ~= PLACEHOLDER_BOT_NAME then
		return name
	end

	local archetype = profile and profile.archetype
	local breed = type(archetype) == "table" and archetype.breed or nil
	local names = breed and FALLBACK_BOT_NAMES[breed]
	if not names then
		return name
	end

	local count = #names
	local start = math.random(1, count)
	local picked = names[start]
	for offset = 0, count - 1 do
		local candidate = names[(start + offset - 1) % count + 1]
		if not _used_fallback_names[candidate] then
			picked = candidate
			break
		end
	end
	_used_fallback_names[picked] = true

	if _debug_enabled() then
		_debug_log(
			"bot_profiles:fallback_name:" .. picked,
			0,
			"named "
				.. tostring(breed)
				.. " bot "
				.. picked
				.. " (base game has no "
				.. tostring(breed)
				.. " bot names)",
			nil,
			"info"
		)
	end

	return picked
end

local function register_hooks()
	_mod:hook("BotSynchronizerHost", "add_bot", function(func, self, local_player_id, profile)
		local resolved = resolve_profile(profile)
		return func(self, local_player_id, resolved)
	end)

	_hook_require_now(PROFILE_UTILS_PATH, function(ProfileUtils)
		if not ProfileUtils or ProfileUtils[PROFILE_UTILS_SENTINEL] == LOAD_TOKEN then
			return
		end

		_mod:hook(ProfileUtils, "bot_character_name", _bot_character_name)
		ProfileUtils[PROFILE_UTILS_SENTINEL] = LOAD_TOKEN
	end)

	-- Guard against 1.11+ network-sync profile overwrite (#65).
	-- ProfileSynchronizerClient reconstructs the profile from JSON (losing weapon
	-- overrides, running validate_talent_layouts) then calls set_profile, replacing
	-- our fully-resolved profile. Time-windowed block: only intercept within 5 s of
	-- the resolve_profile swap that tagged the profile, so legitimate later profile
	-- updates (e.g. queued sync, profile_changed) pass through normally.
	_mod:hook("BotPlayer", "set_profile", function(func, self, profile)
		if self._profile and self._profile._bb_resolved and os.clock() - _last_resolve_t < 5 then
			_mod:echo("BetterBots WARNING: blocked network-sync profile overwrite (bot customization preserved)")
			if _debug_enabled() then
				_debug_log(
					"bot_profiles:set_profile_blocked",
					0,
					"blocked lossy network-sync profile overwrite",
					nil,
					"info"
				)
			end
			self._profile._bb_resolved = nil
			return
		end

		if _debug_enabled() then
			_debug_log(
				"bot_profiles:set_profile_passthrough",
				0,
				"allowed profile update (no _bb_resolved sentinel)",
				nil,
				"debug"
			)
		end
		return func(self, profile)
	end)
end

local function reset()
	_spawn_counter = 0
	_last_resolve_t = -math.huge
	-- Clear resolved cache — item catalog may have changed between missions
	for k in pairs(_resolved_profiles) do
		_resolved_profiles[k] = nil
	end
	for k in pairs(_specialization_points) do
		_specialization_points[k] = nil
	end
	for k in pairs(_used_fallback_names) do
		_used_fallback_names[k] = nil
	end
	for k in pairs(_used_templates) do
		_used_templates[k] = nil
	end
	-- Let resolution warnings fire again after a reset so a fresh mission surfaces
	-- regressions that appeared between mission loads.
	for k in pairs(_warned_resolution) do
		_warned_resolution[k] = nil
	end
	_player_snapshot = nil
	_player_snapshot_missing_logged = false
	_random_dlc_gate_logged = false
end

return {
	init = function(deps)
		_mod = deps.mod
		_debug_log = deps.debug_log
		_debug_enabled = deps.debug_enabled
		_profile_templates = deps.profile_templates
		_player_adaptation = deps.player_adaptation
		_outfit_tiers = deps.outfit_tiers
		_bot_progression = deps.bot_progression or function()
			return FULL_PROGRESSION
		end
		_user_profiles = deps.user_profiles
		assert(_profile_templates, "BetterBots: bot_profiles requires profile_templates")
	end,
	register_hooks = register_hooks,
	reset = reset,
	resolve_profile = resolve_profile,
	_get_profiles = function()
		return _profile_templates and _profile_templates.DEFAULT_PROFILE_TEMPLATES or {}
	end,
	_get_last_resolve_t = function()
		return _last_resolve_t
	end,
	_set_last_resolve_t = function(t)
		_last_resolve_t = t
	end,
}

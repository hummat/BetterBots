-- Shared stand-ins for the Mortis Trials buff transcriptions (mission_buffs_engine.lua,
-- mission_buffs_persistent_data.lua, mission_buffs_selector.lua): engine standard-library
-- extensions, network lookups, settings, small buff data tables and class().

local NUM_OPTIONS_PER_CHOICE = 3
local MAX_AUTO_GRANTED_CHOICES_PER_PASS = 16
local HOST_PEER_ID = "host_peer"

local function log_noop(...)
	return ...
end

local Log = {
	info = log_noop,
	warning = log_noop,
	error = log_noop,
	exception = log_noop,
}

-- Engine extensions to the standard libraries (scripts/foundation/utilities/{math,table}.lua).
local math = setmetatable({
	clamp = function(value, min, max)
		if value < min then
			return min
		elseif value > max then
			return max
		end

		return value
	end,
}, { __index = _G.math })

local table = setmetatable({
	clear = function(t)
		for key in pairs(t) do
			t[key] = nil
		end
	end,
	clear_array = function(t, n)
		for i = 1, n do
			t[i] = nil
		end
	end,
	shallow_copy = function(t)
		local copy = {}
		for key, value in pairs(t) do
			copy[key] = value
		end

		return copy
	end,
	swap_delete = function(t, index)
		local size = #t
		t[index] = t[size]
		t[size] = nil
	end,
}, { __index = _G.table })

local FixedFrame = {
	get_latest_fixed_time = function()
		return 0
	end,
}

local NetworkLookup = {
	buff_templates = setmetatable({}, {
		__index = function(_, key)
			return key
		end,
	}),
	hordes_build_families = setmetatable({}, {
		__index = function(_, key)
			return key
		end,
	}),
}

local Network = {
	peer_id = function()
		return HOST_PEER_ID
	end,
}

local DEDICATED_SERVER = false

-- mission_buffs_settings.lua:5-25
local MissionBuffsSettings = {
	filtering_categories = { regular = "regular", jackpot = "jackpot", ability = "ability", grenade = "grenade" },
	filtering_categories_pick_rate_per_wave = {
		wave_3 = { ability = 5, grenade = 3, jackpot = 1, regular = 1 },
		wave_6 = { ability = 3, grenade = 3, jackpot = 3, regular = 3 },
		wave_9 = { ability = 5, grenade = 5, jackpot = 2, regular = 0 },
	},
}
local filtering_categories = MissionBuffsSettings.filtering_categories
local filtering_categories_pick_rate_per_wave = MissionBuffsSettings.filtering_categories_pick_rate_per_wave

-- hordes_mode_settings.lua:3-25
local HordesModeSettings = {
	num_family_buffs_per_island = 7,
	num_legendary_buffs_per_island = 3,
	give_legendary_buffs_at_waves = { 3, 6, 9 },
	give_family_buffs_at_waves = { 1, 2, 4, 5, 7, 8, 10 },
}

-- Stand-ins for mission_buffs_allowed_buffs.lua and hordes_buffs_data.lua.
local FAMILY_NAMES = { "family_a", "family_b", "family_c", "family_d" }
local AllowedBuffs = {
	available_family_builds = FAMILY_NAMES,
	buff_families = {},
	legendary_buffs = { generic = {} },
}
local HordesBuffsData = {}

for _, family_name in ipairs(FAMILY_NAMES) do
	local priority_buff = family_name .. "_priority"
	local buffs = {}

	HordesBuffsData[priority_buff] = { is_family_buff = true }

	for i = 1, 10 do
		local buff_name = family_name .. "_" .. i

		buffs[i] = buff_name
		HordesBuffsData[buff_name] = { is_family_buff = true }
	end

	AllowedBuffs.buff_families[family_name] = { priority_buffs = { priority_buff }, buffs = buffs }
end

for i = 1, 12 do
	local buff_name = "legendary_" .. i

	AllowedBuffs.legendary_buffs.generic[i] = buff_name
	HordesBuffsData[buff_name] = {
		filter_category = i % 2 == 0 and filtering_categories.jackpot or filtering_categories.regular,
	}
end

-- class.lua:58-105, without the CLASSES registry so every build gets new tables.
local function class(class_name, super)
	local class_table = {
		super = super,
		__class_name = class_name,
	}
	class_table.__index = class_table

	class_table.new = function(_, ...)
		local object = {}

		setmetatable(object, class_table)

		if object.init then
			return object, object:init(...)
		end

		return object
	end

	if super then
		for k, v in pairs(super) do
			if k ~= "__index" and k ~= "__class_name" and k ~= "super" and k ~= "new" then
				class_table[k] = v
			end
		end
	end

	return class_table
end
return {
	NUM_OPTIONS_PER_CHOICE = NUM_OPTIONS_PER_CHOICE,
	MAX_AUTO_GRANTED_CHOICES_PER_PASS = MAX_AUTO_GRANTED_CHOICES_PER_PASS,
	HOST_PEER_ID = HOST_PEER_ID,
	Log = Log,
	math = math,
	table = table,
	FixedFrame = FixedFrame,
	NetworkLookup = NetworkLookup,
	Network = Network,
	DEDICATED_SERVER = DEDICATED_SERVER,
	filtering_categories = filtering_categories,
	filtering_categories_pick_rate_per_wave = filtering_categories_pick_rate_per_wave,
	HordesModeSettings = HordesModeSettings,
	AllowedBuffs = AllowedBuffs,
	HordesBuffsData = HordesBuffsData,
	class = class,
}

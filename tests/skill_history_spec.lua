local SkillHistory = dofile("scripts/mods/BetterBots/skill_history.lua")

-- The fake file system carries only the standard Lua 5.1 io/os members the
-- module touches (Mods.lua.io / Mods.lua.os are the stock libraries; DMF uses
-- them the same way in mods/dmf/scripts/mods/dmf/modules/debug/table_dump.lua:15,241-242):
-- io.open(path, mode) -> file | nil, err, errno; file:read("*a"); file:write(s) -> file;
-- file:close(); os.rename / os.remove -> true | nil, err, errno; os.getenv; os.execute.
local APPDATA = "C:\\Users\\player\\AppData\\Roaming"
local HISTORY_PATH = APPDATA .. "/Fatshark/Darktide/betterbots_skill_history.json"
local REPORT_PATH = APPDATA .. "/Fatshark/Darktide/betterbots_skill_report.html"

local function make_fs(opts)
	opts = opts or {}
	local fs = {
		files = {},
		env = { APPDATA = APPDATA },
		executed = {},
		-- MSVCRT rename() fails when the destination exists.
		windows_rename = opts.windows_rename == true,
		fail_write_open = false,
	}

	fs.io = {
		open = function(path, mode)
			if mode == "r" then
				local content = fs.files[path]
				if content == nil then
					return nil, path .. ": No such file or directory", 2
				end
				return {
					read = function(_, format)
						assert.equals("*a", format)
						return content
					end,
					close = function()
						return true
					end,
				}
			end

			assert.equals("w", mode)
			if fs.fail_write_open then
				return nil, path .. ": Permission denied", 13
			end
			fs.files[path] = ""
			local file = {}
			file.write = function(self, data)
				fs.files[path] = fs.files[path] .. data
				return self
			end
			file.close = function()
				return true
			end
			return file
		end,
	}

	fs.os = {
		getenv = function(name)
			return fs.env[name]
		end,
		rename = function(from, to)
			if fs.files[from] == nil then
				return nil, from .. ": No such file or directory", 2
			end
			if fs.windows_rename and fs.files[to] ~= nil then
				return nil, from .. ": File exists", 17
			end
			fs.files[to] = fs.files[from]
			fs.files[from] = nil
			return true
		end,
		remove = function(path)
			if fs.files[path] == nil then
				return nil, path .. ": No such file or directory", 2
			end
			fs.files[path] = nil
			return true
		end,
		execute = function(command)
			fs.executed[#fs.executed + 1] = command
			return 0
		end,
	}

	return fs
end

local function deep_copy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in pairs(value) do
		copy[key] = deep_copy(inner)
	end
	return copy
end

-- Stands in for cjson: string in/out, decode raises on input it did not produce.
local function make_json()
	local documents = {}
	local json = {}
	json.encode = function(value)
		local token = "json#" .. (#documents + 1)
		documents[#documents + 1] = deep_copy(value)
		return token
	end
	json.decode = function(text)
		local index = tonumber(text:match("^json#(%d+)$"))
		if not index or not documents[index] then
			error("Expected value but found invalid token at character 1")
		end
		return deep_copy(documents[index])
	end
	return json
end

local function make_record(index, with_samples)
	return {
		v = 1,
		ended_at = 1733300000 + index,
		mission = "dm_forge",
		result = "won",
		score_end = 0.5 + index / 10000,
		samples = with_samples and { { 0, 0.9 }, { 20, 0.8 } } or nil,
	}
end

describe("skill_history", function()
	local fs
	local json
	local enabled
	local logs
	local warnings
	local report_calls

	local function init(extra)
		extra = extra or {}
		SkillHistory.init({
			mod = {
				warning = function(_, message)
					warnings[#warnings + 1] = message
				end,
			},
			debug_log = function(key, t, message, interval, level)
				logs[#logs + 1] = { key = key, t = t, message = message, interval = interval, level = level }
			end,
			debug_enabled = function()
				return false
			end,
			is_enabled = function()
				return enabled
			end,
			io = fs.io,
			os = fs.os,
			json_encode = json.encode,
			json_decode = json.decode,
			write_report = extra.write_report or function(records)
				report_calls[#report_calls + 1] = {
					count = #records,
					latest = records[#records],
					history_saved = fs.files[HISTORY_PATH] ~= nil,
				}
				return REPORT_PATH
			end,
		})
	end

	local function find_log(key)
		for i = #logs, 1, -1 do
			if logs[i].key == key then
				return logs[i]
			end
		end
		return nil
	end

	before_each(function()
		fs = make_fs()
		json = make_json()
		enabled = true
		logs = {}
		warnings = {}
		report_calls = {}
		init()
	end)

	it("resolves storage under APPDATA", function()
		assert.equals(HISTORY_PATH, SkillHistory.history_path())
		assert.equals(REPORT_PATH, SkillHistory.report_path())
	end)

	it("round-trips appended records through the history file", function()
		assert.is_true(SkillHistory.append(make_record(1, true)))
		assert.is_true(SkillHistory.append(make_record(2, true)))

		assert.is_nil(fs.files[HISTORY_PATH .. ".tmp"])
		local saved = find_log("skill_history:saved")
		assert.equals("info", saved.level)
		assert.truthy(saved.message:find("2 records", 1, true))
		assert.truthy(saved.message:find(HISTORY_PATH, 1, true))

		-- Fresh session: state comes back only from disk.
		init()
		local records = SkillHistory.records()
		assert.equals(2, #records)
		assert.equals(1733300001, records[1].ended_at)
		assert.equals(1733300002, SkillHistory.latest().ended_at)
		assert.same({ { 0, 0.9 }, { 20, 0.8 } }, records[2].samples)
		assert.equals(0, #warnings)
	end)

	it("replaces the existing file when rename refuses to overwrite (Windows)", function()
		fs.windows_rename = true
		SkillHistory.append(make_record(1))
		assert.is_true(SkillHistory.append(make_record(2)))

		init()
		assert.equals(2, #SkillHistory.records())
		assert.is_nil(fs.files[HISTORY_PATH .. ".tmp"])
	end)

	it("caps history at the newest records and keeps samples only on the newest ones", function()
		local seeded = {}
		for i = 1, SkillHistory.MAX_RECORDS do
			seeded[i] = make_record(i, true)
		end
		fs.files[HISTORY_PATH] = json.encode({ v = 1, records = seeded })
		init()

		SkillHistory.append(make_record(SkillHistory.MAX_RECORDS + 1, true))

		init()
		local records = SkillHistory.records()
		assert.equals(SkillHistory.MAX_RECORDS, #records)
		assert.equals(1733300002, records[1].ended_at)
		assert.equals(1733300000 + SkillHistory.MAX_RECORDS + 1, records[#records].ended_at)

		local first_with_samples = #records - SkillHistory.SAMPLE_RECORDS + 1
		assert.is_nil(records[first_with_samples - 1].samples)
		assert.is_nil(records[1].samples)
		assert.is_not_nil(records[first_with_samples].samples)
		assert.is_not_nil(records[#records].samples)
	end)

	it("starts empty on a corrupt file, warns once and keeps the file until the next append", function()
		fs.files[HISTORY_PATH] = "{ truncated"

		assert.equals(0, #SkillHistory.records())
		assert.is_nil(SkillHistory.latest())
		assert.equals(1, #warnings)
		assert.equals("{ truncated", fs.files[HISTORY_PATH])

		enabled = false
		SkillHistory.append(make_record(1))
		assert.equals("{ truncated", fs.files[HISTORY_PATH])

		enabled = true
		assert.is_true(SkillHistory.append(make_record(2)))
		assert.equals("{ truncated", fs.files[HISTORY_PATH .. ".bak"])
		assert.equals(1, #warnings)

		init()
		local records = SkillHistory.records()
		assert.equals(1, #records)
		assert.equals(1733300002, records[1].ended_at)
	end)

	it("does nothing when skill tracking is disabled", function()
		enabled = false

		assert.is_false(SkillHistory.append(make_record(1)))

		assert.is_nil(next(fs.files))
		assert.equals(0, #report_calls)
		assert.equals(0, #SkillHistory.records())
	end)

	it("writes the report with all records after saving the history", function()
		SkillHistory.append(make_record(1))
		SkillHistory.append(make_record(2))

		assert.equals(2, #report_calls)
		assert.equals(2, report_calls[2].count)
		assert.equals(1733300002, report_calls[2].latest.ended_at)
		assert.is_true(report_calls[2].history_saved)
	end)

	it("warns and keeps records in memory when the history cannot be written", function()
		fs.fail_write_open = true

		assert.is_false(SkillHistory.append(make_record(1)))

		assert.equals(1, #warnings)
		assert.truthy(warnings[1]:find("Permission denied", 1, true))
		assert.equals(1, #SkillHistory.records())
		assert.is_nil(find_log("skill_history:saved"))

		fs.fail_write_open = false
		assert.is_true(SkillHistory.append(make_record(2)))
		init()
		assert.equals(2, #SkillHistory.records())
	end)

	it("falls back to ./dump when APPDATA is unavailable", function()
		fs.env.APPDATA = nil
		init()

		assert.equals("./dump/betterbots_skill_history.json", SkillHistory.history_path())
		assert.equals("./dump/betterbots_skill_report.html", SkillHistory.report_path())

		SkillHistory.append(make_record(1))

		assert.equals(1, #fs.executed)
		assert.truthy(fs.executed[1]:find("mkdir dump", 1, true))
		assert.is_not_nil(fs.files["./dump/betterbots_skill_history.json"])
	end)
end)

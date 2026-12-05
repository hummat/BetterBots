-- Persists per-mission player skill records (schema in skill_adaptation.lua's
-- end_mission) to one JSON file and refreshes the HTML report after each save.
-- File: { "v": 1, "records": [ oldest .. newest ] } in %APPDATA%/Fatshark/Darktide/,
-- or ./dump/ when APPDATA is unavailable.
local M = {}

local FILE_VERSION = 1
local MAX_RECORDS = 500
-- Only the newest missions keep their score curve; older records keep the summary.
local SAMPLE_RECORDS = 50
local HISTORY_FILE = "betterbots_skill_history.json"
local REPORT_FILE = "betterbots_skill_report.html"
local DUMP_DIR = "./dump/"

local _mod
local _debug_log
local _debug_enabled
local _is_enabled
local _io -- Mods.lua.io
local _os -- Mods.lua.os
local _json_encode
local _json_decode
local _write_report

local _records -- nil until first loaded from disk
local _dir -- resolved storage directory, trailing slash
local _corrupt_on_disk = false -- history file exists but is unreadable; move it to .bak before saving
local _warned_corrupt = false

local function _warn(message)
	if _mod and _mod.warning then
		_mod:warning("BetterBots: " .. message)
	end
end

-- Key skill_history:io_error; every failure is reported (at most one per saved mission).
local function _warn_io(message)
	_warn("skill history: " .. message)
end

local function _storage_dir()
	if _dir then
		return _dir
	end

	local appdata = _os and _os.getenv and _os.getenv("APPDATA")
	if appdata and appdata ~= "" then
		_dir = appdata:gsub("[/\\]+$", "") .. "/Fatshark/Darktide/"
	else
		_dir = DUMP_DIR
	end

	return _dir
end

-- %APPDATA%/Fatshark/Darktide always exists (the game keeps its user settings there);
-- the ./dump fallback may not, so create it the same way event_log does.
local function _ensure_dir()
	if _storage_dir() == DUMP_DIR and _os and _os.execute then
		_os.execute("mkdir dump 2>nul")
	end
end

function M.storage_dir()
	return _storage_dir()
end

function M.history_path()
	return _storage_dir() .. HISTORY_FILE
end

function M.report_path()
	return _storage_dir() .. REPORT_FILE
end

local function _mark_corrupt(path, reason)
	_corrupt_on_disk = true
	if _warned_corrupt then
		return
	end
	_warned_corrupt = true
	_warn(
		"skill history "
			.. path
			.. " is unreadable ("
			.. tostring(reason)
			.. "); starting empty, it moves to .bak when the next mission is saved"
	)
end

local function _load()
	_records = {}
	if not (_io and _json_decode) then
		return
	end

	local path = M.history_path()
	local file = _io.open(path, "r")
	if not file then
		-- No history yet.
		return
	end

	local content, read_err = file:read("*a")
	file:close()
	if not content then
		_mark_corrupt(path, read_err or "read failed")
		return
	end

	local ok, data = pcall(_json_decode, content)
	if not ok then
		_mark_corrupt(path, data)
		return
	end
	if type(data) ~= "table" or type(data.records) ~= "table" then
		_mark_corrupt(path, "no records array")
		return
	end

	for _, record in ipairs(data.records) do
		if type(record) == "table" then
			_records[#_records + 1] = record
		end
	end

	if _debug_enabled and _debug_enabled() then
		_debug_log("skill_history:loaded", 0, "skill history loaded (" .. #_records .. " records) from " .. path, 0)
	end
end

-- Oldest first. The array is owned by this module; callers must not modify it.
function M.records()
	if not _records then
		_load()
	end

	return _records
end

function M.latest()
	local records = M.records()

	return records[#records]
end

local function _write_file(path, content)
	local file, open_err = _io.open(path, "w")
	if not file then
		return false, open_err
	end

	local wrote, write_err = file:write(content)
	file:close()
	if not wrote then
		return false, write_err
	end

	return true
end

-- Temp file then rename, so a crash mid-write never truncates the history.
local function _write_replacing(path, content)
	if not (_os and _os.rename) then
		return _write_file(path, content)
	end

	local tmp_path = path .. ".tmp"
	local ok, err = _write_file(tmp_path, content)
	if not ok then
		return false, err
	end

	local renamed, rename_err = _os.rename(tmp_path, path)
	if not renamed and _os.remove then
		-- Windows rename() refuses to replace an existing file.
		_os.remove(path)
		renamed, rename_err = _os.rename(tmp_path, path)
	end
	if not renamed then
		if _os.remove then
			_os.remove(tmp_path)
		end
		return false, rename_err
	end

	return true
end

local function _backup_corrupt(path)
	if not (_os and _os.rename) then
		return false, "os.rename unavailable"
	end

	local backup_path = path .. ".bak"
	if _os.remove then
		_os.remove(backup_path)
	end
	local renamed, err = _os.rename(path, backup_path)
	if not renamed then
		return false, err
	end

	_corrupt_on_disk = false
	_debug_log("skill_history:backup", 0, "skill history moved unreadable " .. path .. " to " .. backup_path, 0, "info")

	return true
end

local function _save()
	local path = M.history_path()
	if not (_io and _json_encode) then
		_warn_io("cannot save " .. path .. " (file io or json unavailable)")
		return false
	end

	_ensure_dir()

	if _corrupt_on_disk then
		local backed_up, backup_err = _backup_corrupt(path)
		if not backed_up then
			_warn_io("not saving; could not move unreadable " .. path .. " aside (" .. tostring(backup_err) .. ")")
			return false
		end
	end

	local encoded, payload = pcall(_json_encode, { v = FILE_VERSION, records = _records })
	if not encoded then
		_warn_io("could not encode history (" .. tostring(payload) .. ")")
		return false
	end

	local ok, err = _write_replacing(path, payload)
	if not ok then
		_warn_io("could not write " .. path .. " (" .. tostring(err) .. ")")
		return false
	end

	_debug_log("skill_history:saved", 0, "skill history saved (" .. #_records .. " records) to " .. path, 0, "info")

	return true
end

local function _apply_caps(records)
	local excess = #records - MAX_RECORDS
	if excess > 0 then
		local count = #records
		for i = 1, count - excess do
			records[i] = records[i + excess]
		end
		for i = count - excess + 1, count do
			records[i] = nil
		end
	end

	for i = 1, #records - SAMPLE_RECORDS do
		records[i].samples = nil
	end
end

-- Adds a finished mission record, saves the history, then refreshes the report.
-- No-op while skill tracking is disabled. Returns true when the file was saved.
function M.append(record)
	if not record or not _is_enabled() then
		return false
	end

	local records = M.records()
	records[#records + 1] = record
	_apply_caps(records)

	local saved = _save()

	if _write_report then
		local ok, err = pcall(_write_report, records)
		if not ok then
			_warn("skill report write failed: " .. tostring(err))
		end
	end

	return saved
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_is_enabled = deps.is_enabled
	_io = deps.io
	_os = deps.os
	_json_encode = deps.json_encode
	_json_decode = deps.json_decode
	_write_report = deps.write_report

	_records = nil
	_dir = nil
	_corrupt_on_disk = false
	_warned_corrupt = false
end

M.MAX_RECORDS = MAX_RECORDS
M.SAMPLE_RECORDS = SAMPLE_RECORDS

return M

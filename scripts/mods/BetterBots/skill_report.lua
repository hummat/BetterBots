-- Skill report (#122): renders the player's mission skill history as one
-- self-contained HTML file (inline CSS/JS/SVG, no network, no fonts) and opens
-- it in the system browser. The records are embedded as a JS literal produced
-- by the deterministic encoder below, so the file works from file:// offline.
local M = {}

local _mod
local _debug_log
local _debug_enabled
local _io -- Mods.lua.io backup
local _os -- Mods.lua.os backup
local _report_path
local _echo
local _template -- skill_report_template.lua: HTML_HEAD and HTML_TAIL

local MAX_DEPTH = 32

-- `<`, `>` and `&` are escaped so no string can close the <script> element or
-- open an HTML comment; U+2028/U+2029 break JS string literals in old engines.
local STRING_ESCAPES = {
	['"'] = '\\"',
	["\\"] = "\\\\",
	["\b"] = "\\b",
	["\f"] = "\\f",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t",
	["<"] = "\\u003c",
	[">"] = "\\u003e",
	["&"] = "\\u0026",
}

local function _escape_char(char)
	return STRING_ESCAPES[char] or string.format("\\u%04x", string.byte(char))
end

local function _encode_string(value)
	local escaped = value:gsub('[%c"\\<>&]', _escape_char)
	escaped = escaped:gsub("\226\128\168", "\\u2028")
	escaped = escaped:gsub("\226\128\169", "\\u2029")

	return '"' .. escaped .. '"'
end

local function _encode_number(value)
	if value ~= value or value == math.huge or value == -math.huge then
		return "null"
	end
	if value == math.floor(value) and math.abs(value) < 1e15 then
		return string.format("%d", value)
	end

	return string.format("%.10g", value)
end

local _encode_value

local function _encode_table(value, depth)
	if depth > MAX_DEPTH then
		return "null"
	end

	local key_count = 0
	for _ in pairs(value) do
		key_count = key_count + 1
	end

	local length = #value
	local parts = {}
	if key_count == length then
		-- Pure array (an empty table encodes as [] because every list in the
		-- record schema may be empty, while no object may).
		for i = 1, length do
			parts[i] = _encode_value(value[i], depth + 1)
		end

		return "[" .. table.concat(parts, ",") .. "]"
	end

	local keys = {}
	for key in pairs(value) do
		keys[#keys + 1] = tostring(key)
	end
	table.sort(keys)

	local lookup = {}
	for key, item in pairs(value) do
		lookup[tostring(key)] = item
	end
	for i = 1, #keys do
		local key = keys[i]
		parts[i] = _encode_string(key) .. ":" .. _encode_value(lookup[key], depth + 1)
	end

	return "{" .. table.concat(parts, ",") .. "}"
end

_encode_value = function(value, depth)
	local value_type = type(value)
	if value_type == "string" then
		return _encode_string(value)
	elseif value_type == "number" then
		return _encode_number(value)
	elseif value_type == "boolean" then
		return value and "true" or "false"
	elseif value_type == "table" then
		return _encode_table(value, depth)
	end

	return "null"
end

-- Deterministic JSON-compatible encoding (sorted object keys) that is also safe
-- to embed verbatim inside an HTML <script> element.
function M.encode(value)
	return _encode_value(value, 0)
end

local function _log(key, message, level)
	if _debug_log and _debug_enabled and _debug_enabled() then
		_debug_log(key, _os and _os.time() or 0, message, 0, level or "info")
	end
end

-- Bot performance tables are for offline analysis; the page never reads them,
-- so the report leaves them out instead of embedding a second copy.
local function _report_records(records)
	local result = {}
	for i = 1, #records do
		local record = records[i]
		if record.bot_performance ~= nil then
			local copy = {}
			for key, value in pairs(record) do
				if key ~= "bot_performance" then
					copy[key] = value
				end
			end
			record = copy
		end
		result[i] = record
	end

	return result
end

-- opts.generated_at: os.time() stamp shown in the header (defaults to now when
-- an os table is available; omitted otherwise so output stays deterministic).
function M.render(records, opts)
	opts = opts or {}
	local generated_at = opts.generated_at
	if generated_at == nil and _os then
		generated_at = _os.time()
	end

	local payload = {
		v = 1,
		generated_at = generated_at,
		records = _report_records(records or {}),
	}

	return _template.HTML_HEAD .. M.encode(payload) .. _template.HTML_TAIL
end

function M.write(records)
	local path = _report_path and _report_path()
	if not (path and _io) then
		_log("skill_report:unavailable", "skill report not written (no report path or io)", "warning")
		return nil
	end

	local file, open_err = _io.open(path, "w")
	if not file then
		if _mod then
			_mod:warning(
				"BetterBots: skill report could not open " .. tostring(path) .. " (" .. tostring(open_err) .. ")"
			)
		end
		return nil
	end

	local ok, write_err = file:write(M.render(records))
	file:close()
	if not ok then
		if _mod then
			_mod:warning(
				"BetterBots: skill report write failed for " .. tostring(path) .. " (" .. tostring(write_err) .. ")"
			)
		end
		return nil
	end

	_log("skill_report:write", "skill report written (" .. #(records or {}) .. " records) to " .. path)

	return path
end

-- `start` takes a Windows path; the relative ./dump fallback has no browser target.
local function _windows_path(path)
	if not (path:match("^%a:[\\/]") or path:sub(1, 2) == "\\\\") then
		return nil
	end
	return (path:gsub("/", "\\"))
end

-- Opens the last written report. Writes nothing; the report is refreshed by
-- SkillHistory after every recorded mission.
function M.open()
	local path = _report_path and _report_path()
	if not path then
		if _echo then
			_echo("BetterBots: skill report location unavailable")
		end
		return false
	end

	if _io then
		local probe = _io.open(path, "r")
		if not probe then
			if _echo then
				_echo("BetterBots: no skill report yet; finish a tracked mission first (" .. path .. ")")
			end
			return false
		end
		probe:close()
	end

	local opened = false
	local windows_path = _os and _os.execute and _windows_path(path)
	if windows_path then
		-- Application.open_url_in_browser ignores file:// URLs: under Proton it made no
		-- portal call while an https URL opened (2026-12-05 probe). `start` hands the
		-- file to the shell's .html handler: the default browser on Windows,
		-- winebrowser and xdg-open under Proton.
		local status = _os.execute('start "" "' .. windows_path .. '"')
		opened = status == 0 or status == true
		if opened then
			_log("skill_report:open", "skill report sent to the system browser: " .. windows_path)
		elseif _mod then
			_mod:warning(
				"BetterBots: skill report could not be opened (start returned "
					.. tostring(status)
					.. "); open "
					.. path
					.. " in a browser"
			)
		end
	end

	if _echo then
		_echo("BetterBots: skill report: " .. path)
	end

	return opened
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_debug_enabled = deps.debug_enabled
	_io = deps.io
	_os = deps.os
	_report_path = deps.report_path
	_echo = deps.echo
	_template = deps.template
end

return M

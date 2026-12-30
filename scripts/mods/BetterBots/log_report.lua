-- A mod's problem report: copies the lines of the console log that matter to the clipboard and opens the log folder,
-- so a player can report a problem without finding and searching the log.
-- The source is darktide-devkit lua/log_report.lua. Mods ship a copy; change it there and copy it again.
--
-- local report = LogReport.new({
--     name = "MyMod",                      -- shown to the player
--     tags = { "[MyMod]" },                -- plain text that marks the mod's own log lines
--     versions = { "MyMod 1.0" },          -- first line of the report
--     state_path = ".../mymod_last_log",   -- file that keeps the log's path for the next session, or nil
-- })
-- report:watch(mod)                        -- keep the mod's DMF warnings and errors
-- local ok, message = report:share()       -- message is for the player
local LogReport = {}
LogReport.__index = LogReport

-- A mod line that matches one of these patterns (any case) is a problem. "error" counts only as a whole word, since
-- normal lines name things like errorOnEmpty and TerrorEvent.
local PROBLEMS = { "%f[%a]errors?%f[%A]", "warning", "denied", "failed", "refused", "rejected", "could not", "cannot" }
-- Blocks the engine writes for a crash or a Lua error, from any mod. Its crashify properties stay out: they hold
-- the Steam id and the machine id.
local BLOCKS = { "Crash", "Callstack", "Script Error", "Lua Stack" }
-- The longest crash seen takes 55 lines (7 crash, 24 callstack, 24 Lua stack); the report keeps the newest lines.
local MAX_ENTRIES = 80
local MAX_LENGTH = 300
local HEX = "%x%x%x%x"
local GUID = HEX .. HEX .. "%-" .. HEX .. "%-" .. HEX .. "%-" .. HEX .. "%-" .. HEX .. HEX .. HEX

local function read_file(path)
	local file = path and Mods.lua.io.open(path, "rb")
	if not file then
		return nil
	end
	local text = file:read("*a")
	file:close()
	return text
end

local function redact(line)
	return (line:gsub(GUID, "<id>"):gsub("7656119%d+", "<id>"):gsub("([Uu]sers[/\\])[^/\\]+", "%1<name>"))
end

-- Distinct lines in order, each with how often it came; the same line at another time counts as the same.
local function add(entries, line)
	local key = line:gsub("^%d+:%d+:%d+%.%d+ ", "")
	local entry = entries[key]
	if entry then
		entry.count = entry.count + 1
		return
	end
	entry = { line = line, count = 1 }
	entries[key] = entry
	entries[#entries + 1] = entry
end

local function render(entries)
	if #entries == 0 then
		return "no problems found"
	end
	local lines = {}
	local first = math.max(1, #entries - MAX_ENTRIES + 1)
	if first > 1 then
		lines[1] = "(" .. first - 1 .. " earlier lines left out)"
	end
	for i = first, #entries do
		local entry = entries[i]
		lines[#lines + 1] = redact(entry.line):sub(1, MAX_LENGTH)
			.. (entry.count > 1 and " (x" .. entry.count .. ")" or "")
	end
	return table.concat(lines, "\n")
end

function LogReport.new(options)
	-- The game reads its log's path the same way (scripts/foundation/utilities/reportify.lua:12).
	local ok, path = pcall(function()
		return Application.get_filelog_local()
	end)
	local self = setmetatable({
		_name = options.name,
		_tags = options.tags,
		_versions = options.versions,
		_path = ok and type(path) == "string" and path ~= "" and path or nil,
		_recorded = {},
	}, LogReport)
	-- The state file holds the previous session's log and this one's. A hot reload finds its own log there already.
	local previous, last = (read_file(options.state_path) or ""):match("^([^\n]*)\n([^\n]*)\n")
	if last ~= self._path then
		previous = last
	end
	self._previous = previous ~= "" and previous or nil
	local file = self._path and options.state_path and Mods.lua.io.open(options.state_path, "wb")
	if file then
		file:write((self._previous or "") .. "\n" .. self._path .. "\n")
		file:close()
	end
	return self
end

function LogReport:_is_problem(line)
	for _, tag in ipairs(self._tags) do
		if line:find(tag, 1, true) then
			local lower = line:lower()
			for _, pattern in ipairs(PROBLEMS) do
				if lower:find(pattern) then
					return true
				end
			end
			return false
		end
	end
	return false
end

-- Keeps a line the mod logs. The game writes its log file minutes late, so the file can lack the newest lines.
function LogReport:record(line)
	if self:_is_problem(line) then
		add(self._recorded, line)
	end
end

-- Records what the mod logs through DMF's warning and error, and DMF's own reports of the mod's failed hooks, which
-- call mod:error (dmf safe_calls.lua). DMF logs them as "[MOD][name][LEVEL] message" (dmf logging.lua send_to_log).
function LogReport:watch(mod)
	for _, level in ipairs({ "warning", "error" }) do
		local log = mod[level]
		mod[level] = function(this, message, ...)
			local ok, text = pcall(string.format, tostring(message), ...)
			self:record(("[MOD][%s][%s] "):format(mod:get_name(), level:upper()) .. (ok and text or tostring(message)))
			return log(this, message, ...)
		end
	end
end

function LogReport:_problems(text)
	local entries, block = {}, nil
	for line in text:gmatch("[^\r\n]+") do
		for _, name in ipairs(BLOCKS) do
			if not block and line:find("<<" .. name .. ">>", 1, true) then
				block = name
			end
		end
		if block or self:_is_problem(line) then
			add(entries, line)
		end
		if block and line:find("<</" .. block .. ">>", 1, true) then
			block = nil
		end
	end
	return entries
end

function LogReport:text()
	local current = read_file(self._path) or ""
	local entries = self:_problems(current)
	for _, entry in ipairs(self._recorded) do
		if not current:find(entry.line, 1, true) then
			add(entries, entry.line)
		end
	end
	local previous = read_file(self._previous)
	return table.concat({
		table.concat(self._versions, ", "),
		"",
		"This session:",
		render(entries),
		"",
		"Previous session:",
		previous and render(self:_problems(previous)) or "no log found",
		"",
	}, "\n")
end

-- Copies the report and opens the log folder. Returns whether it copied, and what to tell the player.
function LogReport:share()
	local ok, copied = pcall(function()
		return Clipboard.put(self:text())
	end)
	copied = ok and copied
	local message = copied and self._name .. " copied a log report. Paste it into your comment or issue with Ctrl+V."
		or self._name .. " could not copy its log report."
	local folder, file = (self._path or ""):gsub("/", "\\"):match("^(%a:\\.*)\\([^\\]+)$")
	if folder then
		-- Application.open_url_in_browser does not open folders; start hands them to the file manager. Under Proton,
		-- whose Windows user is always steamuser, that is Wine's own, and Steam shows the game as running until the
		-- player closes its window.
		if not folder:lower():find("\\users\\steamuser\\", 1, true) then
			Mods.lua.os.execute('start "" "' .. folder .. '"')
		end
		message = message
			.. " The full log is "
			.. file
			.. " in "
			.. folder
			.. ". It is complete once you quit the game."
	end
	return copied and true or false, message
end

return LogReport

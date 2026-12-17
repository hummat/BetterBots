local SkillReport = dofile("scripts/mods/BetterBots/skill_report.lua")

local function make_record(overrides)
	local record = {
		v = 1,
		ended_at = 1733312345,
		mission = "dm_forge",
		mission_label = "Ascension Riser 31",
		challenge = 4,
		resistance = 4,
		result = "won",
		duration_s = 1210,
		mode = "off",
		prior = 1,
		score_start = 1,
		score_end = 0.88,
		score_min = 0.8,
		score_max = 0.97,
		kills = 212,
		kills_elite = 18,
		kills_special = 9,
		kills_monster = 0,
		kill_share = 0.3,
		knockdowns = 1,
		deaths = 0,
		damage_taken = 640,
		samples = { { 0, 1 }, { 20, 0.94 } },
	}
	for key, value in pairs(overrides or {}) do
		record[key] = value
	end
	return record
end

-- Extracts the JS literal assigned to BB_DATA so tests read what the page reads.
local function embedded_data(html)
	return html:match("var BB_DATA = (.-);\n</script>")
end

-- Record objects in the embedded payload, in order. Records hold no nested
-- objects (samples are arrays), so each one is a single brace-free span.
local function embedded_records(html)
	local records = {}
	for object in embedded_data(html):match('"records":(%b[])'):gmatch("{[^{}]*}") do
		records[#records + 1] = object
	end
	return records
end

local function add_combat(record, overrides)
	local combat = {
		shots = 120,
		shots_hit = 60,
		shots_weakspot = 15,
		shots_kill = 20,
		swings = 200,
		swings_hit = 130,
		swings_weakspot = 26,
		swings_heavy = 40,
		melee_enemies_hit = 210,
		dodges = 50,
		dodges_melee = 42,
		dodges_ranged = 8,
		blocks = 70,
		toughness_breaks = 4,
		damage_taken_melee = 400,
		damage_taken_ranged = 200,
		damage_taken_other = 40,
		special_clear_n = 7,
		ranged_accuracy = 0.5,
		ranged_weakspot_rate = 0.25,
		melee_hit_rate = 0.65,
		melee_weakspot_rate = 0.2,
		special_clear_s = 8.5,
	}
	for key, value in pairs(combat) do
		record[key] = value
	end
	for key, value in pairs(overrides or {}) do
		record[key] = value
	end
	return record
end

local function make_fake_io(open_result)
	local fake = { opened = {}, written = {} }
	function fake.open(path, mode)
		fake.opened[#fake.opened + 1] = { path = path, mode = mode }
		if open_result == "fail" then
			return nil, path .. ": Permission denied"
		end
		return {
			write = function(self, content)
				fake.written[#fake.written + 1] = content
				return self
			end,
			close = function() end,
		}
	end
	return fake
end

local function make_mod()
	local mod = { warnings = {} }
	function mod:warning(message)
		self.warnings[#self.warnings + 1] = message
	end
	return mod
end

describe("skill_report", function()
	local echoes

	local function init(overrides)
		echoes = {}
		local deps = {
			mod = make_mod(),
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
			io = make_fake_io(),
			os = nil,
			report_path = function()
				return "C:\\Users\\op\\AppData\\Roaming\\Fatshark\\Darktide\\betterbots_skill_report.html"
			end,
			echo = function(message)
				echoes[#echoes + 1] = message
			end,
			template = dofile("scripts/mods/BetterBots/skill_report_template.lua"),
		}
		for key, value in pairs(overrides or {}) do
			deps[key] = value
		end
		SkillReport.init(deps)
		return deps
	end

	before_each(function()
		init()
	end)

	describe("encode", function()
		it("sorts object keys so output is deterministic", function()
			assert.equals('{"a":1,"b":[1,2],"c":"x"}', SkillReport.encode({ c = "x", a = 1, b = { 1, 2 } }))
		end)

		it("escapes characters that could break out of the script element", function()
			local encoded = SkillReport.encode('</script><!-- "q" \\ & \n')

			assert.is_nil(encoded:find("</", 1, true))
			assert.is_nil(encoded:find("<!--", 1, true))
			assert.equals('"\\u003c/script\\u003e\\u003c!-- \\"q\\" \\\\ \\u0026 \\n"', encoded)
		end)

		it("passes UTF-8 through but escapes JS line terminators and control bytes", function()
			assert.equals('"Säule ✠"', SkillReport.encode("Säule ✠"))
			assert.equals('"a\\u2028b\\u2029c\\u0001"', SkillReport.encode("a\226\128\168b\226\128\169c\1"))
		end)

		it("encodes nil fields as absent and non-finite numbers as null", function()
			local encoded = SkillReport.encode({ kill_share = nil, score = 0 / 0, hi = math.huge, lo = -math.huge })

			assert.equals('{"hi":null,"lo":null,"score":null}', encoded)
		end)

		it("keeps integers exact and floats compact", function()
			assert.equals("[1733312345,0.88,-3,[]]", SkillReport.encode({ 1733312345, 0.88, -3, {} }))
		end)
	end)

	describe("render", function()
		it("embeds an empty record list for the empty state", function()
			local html = SkillReport.render({}, { generated_at = 100 })

			assert.equals('{"generated_at":100,"records":[],"v":1}', embedded_data(html))
			assert.truthy(html:find("No missions recorded yet", 1, true))
		end)

		it("treats nil records like an empty history", function()
			assert.equals('{"records":[],"v":1}', embedded_data(SkillReport.render(nil)))
		end)

		it("embeds a single record with nil fields omitted", function()
			local record = make_record()
			record.kill_share = nil
			record.mission_label = nil

			local data = embedded_data(SkillReport.render({ record }, { generated_at = 5 }))

			assert.truthy(data:find('"mission":"dm_forge"', 1, true))
			assert.is_nil(data:find("kill_share", 1, true))
			assert.is_nil(data:find("mission_label", 1, true))
			assert.truthy(data:find('"samples":[[0,1],[20,0.94]]', 1, true))
		end)

		it("embeds every record in order and stays a single safe script literal", function()
			local records = {}
			for i = 1, 40 do
				records[i] = make_record({ ended_at = 1733312345 + i, mission_label = "</script> #" .. i })
			end

			local html = SkillReport.render(records, { generated_at = 1 })
			local data = embedded_data(html)

			assert.truthy(data)
			local _, record_count = data:gsub('"v":1,?', "")
			assert.equals(41, record_count) -- 40 records + payload version
			assert.truthy(data:find('#1"', 1, true) < data:find('#40"', 1, true))
			local _, closing_tags = html:gsub("</script>", "")
			assert.equals(2, closing_tags)
		end)

		it("embeds combat counts and derived ratios", function()
			local records = embedded_records(SkillReport.render({ add_combat(make_record()) }, { generated_at = 1 }))

			assert.equals(1, #records)
			for _, field in ipairs({
				'"shots":120',
				'"swings_hit":130',
				'"dodges":50',
				'"blocks":70',
				'"toughness_breaks":4',
				'"damage_taken_melee":400',
				'"damage_taken_ranged":200',
				'"damage_taken_other":40',
				'"special_clear_n":7',
				'"ranged_accuracy":0.5',
				'"ranged_weakspot_rate":0.25',
				'"melee_hit_rate":0.65',
				'"melee_weakspot_rate":0.2',
				'"special_clear_s":8.5',
			}) do
				assert.truthy(records[1]:find(field, 1, true), field)
			end
		end)

		it("omits nil combat ratios instead of embedding zero", function()
			local record = add_combat(make_record(), { shots = 6, shots_hit = 3, special_clear_n = 2 })
			record.ranged_accuracy = nil
			record.ranged_weakspot_rate = nil
			record.special_clear_s = nil

			local data = embedded_records(SkillReport.render({ record }, { generated_at = 1 }))[1]

			assert.truthy(data:find('"shots":6', 1, true))
			assert.truthy(data:find('"special_clear_n":2', 1, true))
			assert.truthy(data:find('"melee_hit_rate":0.65', 1, true))
			assert.is_nil(data:find("ranged_accuracy", 1, true))
			assert.is_nil(data:find("ranged_weakspot_rate", 1, true))
			assert.is_nil(data:find("special_clear_s", 1, true))
		end)

		it("keeps older records without combat fields beside newer ones", function()
			local old = make_record({ ended_at = 1733312000, mission = "dm_old" })
			local new = add_combat(make_record({ ended_at = 1733313000, mission = "dm_new" }))

			local records = embedded_records(SkillReport.render({ old, new }, { generated_at = 1 }))

			assert.equals(2, #records)
			assert.truthy(records[1]:find('"mission":"dm_old"', 1, true))
			assert.truthy(records[2]:find('"mission":"dm_new"', 1, true))
			for _, field in ipairs({ "shots", "swings", "dodges", "damage_taken_melee", "special_clear", "accuracy" }) do
				assert.is_nil(records[1]:find(field, 1, true), field)
			end
			assert.truthy(records[2]:find('"shots":120', 1, true))
		end)

		it("leaves bot performance tables out of the page and the history records", function()
			local plain = make_record({ mission = "dm_plain" })
			local with_bots = make_record({
				mission = "dm_bots",
				bot_performance = { v = 1, bots = { { slot = 2, template = "zealot", kills = 40 } } },
			})

			local data = embedded_data(SkillReport.render({ plain, with_bots }, { generated_at = 1 }))

			assert.is_nil(data:find("bot_performance", 1, true))
			assert.truthy(data:find('"mission":"dm_bots"', 1, true), "the record itself stays")
			assert.is_not_nil(with_bots.bot_performance, "the history record keeps its bot data")
		end)

		it("is deterministic for the same input", function()
			local records = { make_record(), make_record({ result = "lost" }) }

			assert.equals(
				SkillReport.render(records, { generated_at = 9 }),
				SkillReport.render(records, { generated_at = 9 })
			)
		end)
	end)

	describe("write", function()
		it("writes the rendered report to the report path", function()
			local deps = init()

			local path = SkillReport.write({ make_record() })

			assert.equals(deps.report_path(), path)
			assert.same({ { path = path, mode = "w" } }, deps.io.opened)
			assert.truthy(embedded_data(deps.io.written[1]):find('"mission":"dm_forge"', 1, true))
		end)

		it("returns nil and warns when the file cannot be opened", function()
			local deps = init({ io = make_fake_io("fail") })

			assert.is_nil(SkillReport.write({ make_record() }))
			assert.equals(1, #deps.mod.warnings)
			assert.truthy(deps.mod.warnings[1]:find("Permission denied", 1, true))
		end)

		it("returns nil without io or a report path", function()
			init({ io = false })
			assert.is_nil(SkillReport.write({}))

			init({
				report_path = function()
					return nil
				end,
			})
			assert.is_nil(SkillReport.write({}))
		end)
	end)

	describe("open", function()
		local commands

		-- Mods.lua.os: `execute` runs a command through cmd.exe and returns its exit
		-- status. In game under Proton, `start "" "<report>"` returned 0 and opened
		-- the report in the browser (2026-12-05 probe).
		local function make_fake_os(status)
			commands = {}
			return {
				time = function()
					return 0
				end,
				execute = function(command)
					commands[#commands + 1] = command
					return status
				end,
			}
		end

		it("hands the report to the shell's start command and echoes the path", function()
			local deps = init({
				os = make_fake_os(0),
				-- skill_history joins APPDATA and the Darktide folder with forward slashes.
				report_path = function()
					return "C:\\Users\\op\\AppData\\Roaming/Fatshark/Darktide/betterbots_skill_report.html"
				end,
			})

			assert.is_true(SkillReport.open())
			assert.same({
				'start "" "C:\\Users\\op\\AppData\\Roaming\\Fatshark\\Darktide\\betterbots_skill_report.html"',
			}, commands, "start gets one quoted Windows path with an empty window title before it")
			assert.equals(1, #echoes)
			assert.truthy(echoes[1]:find(deps.report_path(), 1, true))
			assert.same({ { path = deps.report_path(), mode = "r" } }, deps.io.opened)
		end)

		it("warns when the start command fails", function()
			local deps = init({ os = make_fake_os(1) })

			assert.is_false(SkillReport.open())
			assert.equals(1, #deps.mod.warnings)
			assert.truthy(deps.mod.warnings[1]:find(deps.report_path(), 1, true), "the warning names the file to open")
		end)

		it("does not run start when no report exists yet", function()
			init({ os = make_fake_os(0), io = make_fake_io("fail") })

			assert.is_false(SkillReport.open())
			assert.same({}, commands)
			assert.truthy(echoes[1]:find("no skill report yet", 1, true))
		end)

		it("only echoes a relative fallback path", function()
			init({
				os = make_fake_os(0),
				report_path = function()
					return "./dump/betterbots_skill_report.html"
				end,
			})

			assert.is_false(SkillReport.open())
			assert.same({}, commands)
			assert.truthy(echoes[1]:find("./dump/betterbots_skill_report.html", 1, true))
		end)
	end)
end)

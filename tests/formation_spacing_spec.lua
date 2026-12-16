local test_helper = require("tests.test_helper")
local FormationSpacing = dofile("scripts/mods/BetterBots/formation_spacing.lua")

describe("formation_spacing", function()
	local saved_script_unit
	local debug_logs
	local spread
	local extensions
	local original_calls
	local find_points_calls
	local found_points
	local BotGroup
	local bot_group

	local function find_log(fragment)
		for i = 1, #debug_logs do
			if debug_logs[i].message:find(fragment, 1, true) then
				return debug_logs[i]
			end
		end

		return nil
	end

	before_each(function()
		saved_script_unit = rawget(_G, "ScriptUnit")
		extensions = {}
		_G.ScriptUnit = test_helper.make_script_unit_mock(extensions)

		debug_logs = {}
		spread = 3
		original_calls = 0
		find_points_calls = {}
		found_points = {}

		BotGroup = {
			-- Vanilla body lives at bot_group.lua:901-913; the spy only counts calls.
			_find_destination_points = function(_self, _nav_world, _origin, _rotation, needed_points)
				original_calls = original_calls + 1
				local points = {}
				for i = 1, needed_points do
					points[i] = { vanilla = i }
				end
				return points
			end,
			-- BotGroup._find_points signature (bot_group.lua:722).
			_find_points = function(_self, ...)
				find_points_calls[#find_points_calls + 1] = { ... }
				local points = {}
				for i = 1, #found_points do
					points[i] = found_points[i]
				end
				return points
			end,
		}

		FormationSpacing.init({
			mod = {
				hook = function(_, target, method_name, handler)
					local original = target[method_name]
					target[method_name] = function(...)
						return handler(original, ...)
					end
				end,
			},
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = { key = key, message = message }
			end,
			debug_enabled = function()
				return true
			end,
			unit_label = function(unit)
				return unit and unit.label or "nil"
			end,
			fixed_time = function()
				return 0
			end,
			formation_spread = function()
				return spread
			end,
		})
		FormationSpacing.install_bot_group_hooks(BotGroup)

		local bot = { label = "bot1" }
		-- UnitCoherencyExtension.num_units_in_coherency (unit_coherency_extension.lua:59).
		extensions[bot] = {
			coherency_system = test_helper.make_coherency_extension(nil, {
				num_units_in_coherency = function()
					return 2
				end,
			}),
		}
		-- BotGroup fields: _bot_data, _left_vectors, _right_vectors (bot_group.lua:41,67-84).
		bot_group = setmetatable({
			_bot_data = { [bot] = {} },
			_left_vectors = { "left" },
			_right_vectors = { "right" },
		}, { __index = BotGroup })
	end)

	after_each(function()
		_G.ScriptUnit = saved_script_unit
	end)

	it("runs the vanilla function untouched at the default spread", function()
		local points = bot_group:_find_destination_points("nav", "origin", "rot", 3)

		assert.are.equal(1, original_calls)
		assert.are.equal(0, #find_points_calls)
		assert.are.equal(3, #points)
		assert.is_nil(find_log("formation spread"))
	end)

	it("widens the fan range and pads missing slots at the origin", function()
		spread = 5
		found_points = { "p1" }

		local points = bot_group:_find_destination_points("nav", "origin", "rot", 3)

		assert.are.equal(0, original_calls)
		local args = find_points_calls[1]
		assert.are.equal("nav", args[1])
		assert.are.equal("origin", args[2])
		assert.are.equal("rot", args[3])
		assert.are.equal(bot_group._left_vectors, args[4])
		assert.are.equal(bot_group._right_vectors, args[5])
		assert.are.equal(1, args[6])
		assert.are.equal(5, args[7])
		assert.are.equal(3, args[8])
		assert.are.same({ "p1", "origin", "origin" }, points)
		assert.is_truthy(find_log("formation spread 5.0m: found 1/3 destination points"))
		assert.is_truthy(find_log("formation spread 5.0m: bot1 coherency members=2"))
	end)

	it("logs the fan and each bot's coherency only when they change", function()
		spread = 5
		found_points = { "p1" }

		bot_group:_find_destination_points("nav", "origin", "rot", 3)
		bot_group:_find_destination_points("nav", "origin", "rot", 3)
		assert.are.equal(2, #debug_logs, "an unchanged fan must not log again")

		found_points = { "p1", "p2" }
		bot_group:_find_destination_points("nav", "origin", "rot", 3)
		assert.is_truthy(find_log("formation spread 5.0m: found 2/3 destination points"))
		assert.are.equal(3, #debug_logs)
	end)

	it("caps the range below the coherency radius", function()
		spread = 10
		found_points = { "p1", "p2" }

		local points = bot_group:_find_destination_points("nav", "origin", "rot", 2)

		assert.are.equal(FormationSpacing._CONSTANTS.MAX_RANGE, find_points_calls[1][7])
		assert.are.same({ "p1", "p2" }, points)
	end)
end)

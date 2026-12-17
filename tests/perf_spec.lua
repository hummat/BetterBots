local Perf = dofile("scripts/mods/BetterBots/perf.lua")

describe("perf", function()
	local _setting_enabled
	local _real_clock
	local _now

	-- Advances the fake os.clock by `us` microseconds.
	local function spend(us)
		_now = _now + us * 1e-6
	end

	-- A boundary that spends `us` microseconds of its own.
	local function boundary(tag, us)
		return Perf.timed(tag, function()
			spend(us)
		end)
	end

	local function us(value)
		return math.floor(value + 0.5)
	end

	before_each(function()
		_setting_enabled = false
		_now = 0
		_real_clock = os.clock
		os.clock = function() -- luacheck: ignore 122
			return _now
		end
		Perf.init({
			get_setting = function()
				return _setting_enabled
			end,
			setting_id = "enable_perf_timing",
		})
	end)

	after_each(function()
		os.clock = _real_clock -- luacheck: ignore 122
	end)

	it("starts recording when the setting is enabled mid-run and keeps samples after it is disabled", function()
		local update = boundary("update", 200)
		Perf.enter_run()
		update()
		assert.is_false(Perf.is_enabled())
		assert.is_nil(Perf.report_and_reset(), "nothing records while timing is off")

		_setting_enabled = true
		assert.is_true(Perf.sync_setting())
		update()
		Perf.mark_bot_frame()

		_setting_enabled = false
		assert.is_false(Perf.sync_setting())
		update()
		assert.is_nil(Perf.begin())

		local report = Perf.report_and_reset()
		assert.equals(1, report.bot_frames)
		assert.equals(1, report.total_calls)
		assert.equals(200, us(report.total_us_per_bot_frame))
		assert.is_nil(Perf.report_and_reset(), "reporting resets the window")
	end)

	it("counts only BetterBots' own time in the total", function()
		_setting_enabled = true
		Perf.enter_run()

		local inner = boundary("mod_b:Inner.run", 10)
		local engine_update = function(_self, value)
			spend(100)
			inner()

			return value, nil, "third"
		end
		local hooked = Perf.timed_hook("mod_a:Engine.update", function(func, self, value)
			spend(5)
			local t0 = Perf.begin()
			local a, b, c = func(self, value)
			Perf.finish("mod_a.part", t0)
			spend(5)

			return a, b, c
		end)
		local wrapped_original = Perf.engine_call(engine_update)
		local field_wrapper = Perf.timed("mod_c:apply", function(self, value)
			spend(3)

			return wrapped_original(self, value)
		end)

		Perf.mark_bot_frame()
		local a, b, c = hooked(engine_update, nil, "first")
		assert.same({ "first", nil, "third" }, { a, b, c }, "hook returns pass through")
		assert.equals("x", (field_wrapper(nil, "x")))

		local report = Perf.report_and_reset()
		assert.equals(10, us(report.tags["mod_a:Engine.update"].total_us), "hook excludes the engine call")
		assert.equals(20, us(report.tags["mod_b:Inner.run"].total_us), "nested hook counts once per call")
		assert.equals(3, us(report.tags["mod_c:apply"].total_us), "field wrapper excludes its original")
		assert.equals(110, us(report.tags["mod_a.part"].total_us), "breakdown keeps its inclusive time")
		assert.equals(33, us(report.total_us), "total sums the boundaries only")
		assert.equals(4, report.total_calls)
	end)

	it("keeps excluding engine calls after a guard catches an engine error", function()
		_setting_enabled = true
		Perf.enter_run()

		local engine_ok = Perf.engine_call(function()
			spend(50)
		end)
		local engine_raises = Perf.engine_call(function()
			spend(7)
			error("engine crash the guard knows")
		end)
		-- animation_guard.lua and suppression_guard.lua pcall the engine original this way.
		local guarded = Perf.timed("mod_a:guard", function()
			spend(2)
			engine_ok()
			assert.is_false(pcall(engine_raises))
		end)
		local later = Perf.timed("mod_a:later", function()
			spend(3)
			engine_ok()
		end)

		Perf.mark_bot_frame()
		guarded()
		later()

		local report = Perf.report_and_reset()
		assert.equals(9, us(report.tags["mod_a:guard"].total_us), "the failed call stays in its boundary")
		assert.equals(3, us(report.tags["mod_a:later"].total_us), "later boundaries still exclude engine calls")
		assert.equals(12, us(report.total_us))
	end)

	it("passes the raw engine function to handlers while timing is off", function()
		local engine_update = function() end
		local received
		local hooked = Perf.timed_hook("mod_a:Engine.update", function(func)
			received = func
		end)

		Perf.enter_run()
		hooked(engine_update)

		assert.equals(engine_update, received)
	end)

	it("formats boundary rows first and marks breakdown rows", function()
		_setting_enabled = true
		Perf.enter_run()

		Perf.mark_bot_frame()
		boundary("zeta", 100)()
		boundary("alpha", 100)()
		boundary("beta", 300)()
		Perf.finish("beta.part", nil, 0.0002)

		local lines = Perf.format_report_lines(Perf.report_and_reset(), "bb-perf:auto:")

		assert.same({
			"bb-perf:auto: 500.0 µs/bot/frame total (1 bot frames, 3 calls, 0.500 ms total)",
			"bb-perf:auto: beta 0.300 ms total (1 calls, 300.0 µs/call)",
			"bb-perf:auto: alpha 0.100 ms total (1 calls, 100.0 µs/call)",
			"bb-perf:auto: zeta 0.100 ms total (1 calls, 100.0 µs/call)",
			"bb-perf:auto: inside beta.part 0.200 ms total (1 calls, 200.0 µs/call)",
		}, lines)
	end)
end)

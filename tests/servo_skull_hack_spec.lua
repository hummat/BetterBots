local test_helper = require("tests.test_helper")

local SKULL_ABILITY_PATH = "scripts/utilities/companion/companion_servo_skull_ability"

describe("servo_skull_hack", function()
	local ServoSkullHack
	local bot, skull, human, other_bot, other_skull, device, far_device
	local now, logs, enabled, solo
	local decoders, tags, tag_ids_by_unit, next_tag_id, placed, triggered
	local skull_ready, engine_starts, has_hack_skull, human_components, saved_globals

	local function has_log(prefix)
		for i = 1, #logs do
			if logs[i]:sub(1, #prefix) == prefix then
				return true
			end
		end
		return false
	end

	local function count_logs(prefix)
		local n = 0
		for i = 1, #logs do
			if logs[i]:sub(1, #prefix) == prefix then
				n = n + 1
			end
		end
		return n
	end

	local function step(dt)
		now = now + (dt or 0)
		ServoSkullHack.update(bot)
	end

	-- DecoderDeviceExtension state (decoder_device_extension.lua:254-305). `stalled` stands for
	-- wait_for_restart(): placed, decoding started, interrupted and no minigame running.
	local function make_decoder()
		local decoder = { stalled = true, interrupted = true, finished = false }
		decoder.wait_for_restart = function()
			return decoder.stalled
		end
		decoder.decoding_interrupted = function()
			return decoder.interrupted
		end
		decoder.is_finished = function()
			return decoder.finished
		end
		return decoder
	end

	local function add_tag(target, template_name, tagger)
		next_tag_id = next_tag_id + 1
		local id = next_tag_id
		-- SmartTag.template / SmartTag.tagger_unit (smart_tag.lua:51, :85)
		tags[id] = {
			template = function()
				return { name = template_name }
			end,
			tagger_unit = function()
				return tagger
			end,
		}
		tag_ids_by_unit[target] = tag_ids_by_unit[target] or {}
		table.insert(tag_ids_by_unit[target], id)
		return id
	end

	-- What the engine does once hacking_over_here_companion is created by the bot: its start
	-- runs start_hacking_ability synchronously when the validator passes
	-- (cryptic_double_tag_templates.lua:26-43; companion_servo_skull_ability.lua:423-435).
	local function create_hack_tag(target)
		add_tag(target, "hacking_over_here_companion", bot)
		if engine_starts then
			BLACKBOARDS[skull].whistle.current_hack_target = target
		end
	end

	before_each(function()
		bot = { name = "bot" }
		skull = { name = "skull" }
		human = { name = "human" }
		other_bot = { name = "other_bot" }
		other_skull = { name = "other_skull" }
		device = { name = "device" }
		far_device = { name = "far_device" }
		now = 10
		logs = {}
		enabled = true
		solo = true
		tags = {}
		tag_ids_by_unit = {}
		next_tag_id = 0
		placed = {}
		triggered = {}
		skull_ready = true
		engine_starts = true
		has_hack_skull = true
		decoders = { [device] = make_decoder() }
		human_components = { interaction = { target_unit = nil, state = "none", type = "none" } }

		saved_globals = {
			ScriptUnit = rawget(_G, "ScriptUnit"),
			Managers = rawget(_G, "Managers"),
			POSITION_LOOKUP = rawget(_G, "POSITION_LOOKUP"),
			BLACKBOARDS = rawget(_G, "BLACKBOARDS"),
		}

		local function spawner(skull_unit, has_skull)
			return test_helper.make_companion_spawner_extension({
				companion_units = { skull_unit },
				overrides = {
					spawned_unit_lookup = function(_, rule)
						return rule == "cryptic_servo_skull_hack" and has_skull() and skull_unit or nil
					end,
				},
			})
		end

		local extensions = {
			[bot] = {
				companion_spawner_system = spawner(skull, function()
					return has_hack_skull
				end),
				ability_system = test_helper.make_player_ability_extension(),
			},
			[other_bot] = {
				companion_spawner_system = spawner(other_skull, function()
					return true
				end),
			},
			[human] = {
				unit_data_system = test_helper.make_player_unit_data_extension(human_components),
			},
		}
		_G.ScriptUnit = test_helper.make_script_unit_mock(setmetatable(extensions, {
			__index = function(_, unit)
				local decoder = decoders[unit]
				return decoder and { decoder_device_system = decoder } or nil
			end,
		}))

		local side_system = test_helper.make_side_system_double({
			side_by_unit = { [bot] = { valid_player_units = { bot, human, other_bot } } },
		})
		local smart_tag_system = test_helper.make_smart_tag_system_double({
			unit_tag_ids = function(_, unit)
				return tag_ids_by_unit[unit]
			end,
			tag_by_id = function(_, id)
				return tags[id]
			end,
			set_contextual_unit_tag = function(_, tagger, target, is_double_tag)
				placed[#placed + 1] = { tagger = tagger, target = target, double = is_double_tag }
				create_hack_tag(target)
			end,
			-- Replacing a human's hacking_over_here (smart_tag_system.lua:363-378).
			trigger_tag_interaction = function(_, tag_id, interactor, target, is_double_tag)
				triggered[#triggered + 1] =
					{ tag_id = tag_id, interactor = interactor, target = target, double = is_double_tag }
				tag_ids_by_unit[target] = {}
				create_hack_tag(target)
			end,
		})
		local decoder_system = {
			-- ExtensionSystemBase.unit_to_extension_map (extension_system_base.lua:90)
			unit_to_extension_map = function()
				return decoders
			end,
		}
		_G.Managers = {
			state = {
				extension = {
					system = function(_, name)
						if name == "side_system" then
							return side_system
						elseif name == "smart_tag_system" then
							return smart_tag_system
						elseif name == "decoder_device_system" then
							return decoder_system
						end
						return nil
					end,
				},
				-- PlayerUnitSpawnManager.owner (player_unit_spawn_manager.lua:304)
				player_unit_spawn = {
					owner = function(_, unit)
						return {
							is_human_controlled = function()
								return unit == human
							end,
						}
					end,
				},
			},
		}
		_G.POSITION_LOOKUP = {
			[bot] = { x = 0, y = 0, z = 0 },
			[human] = { x = 2, y = 0, z = 0 },
			[other_bot] = { x = -2, y = 0, z = 0 },
			[device] = { x = 0, y = 10, z = 0 },
			[far_device] = { x = 0, y = 40, z = 0 },
		}
		_G.BLACKBOARDS = {
			[skull] = { whistle = {} },
			[other_skull] = { whistle = {} },
		}
		package.loaded[SKULL_ABILITY_PATH] = {
			-- companion_servo_skull_ability.lua:437 (target_unit, ability_extension, companion_unit):
			-- charges, skull alive and following, device decoding-interactable.
			validate_target_func_hacking_ability = function(target_unit, ability_extension, companion_unit)
				assert.is_not_nil(ability_extension)
				return companion_unit == skull and skull_ready and decoders[target_unit] ~= nil
			end,
		}

		ServoSkullHack = dofile("scripts/mods/BetterBots/servo_skull_hack.lua")
		ServoSkullHack.init({
			debug_log = function(key)
				logs[#logs + 1] = key
			end,
			unit_label = function(unit)
				return unit.name
			end,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return now
			end,
			is_enabled = function()
				return enabled
			end,
			is_host_singleplay = function()
				return solo
			end,
		})
	end)

	after_each(function()
		for name, value in pairs(saved_globals) do
			_G[name] = value
		end
		package.loaded[SKULL_ABILITY_PATH] = nil
	end)

	describe("start conditions", function()
		it("double-tags a stalled device in range and confirms the skull took it", function()
			step(0)

			assert.equals(1, #placed)
			assert.equals(device, placed[1].target)
			assert.is_true(placed[1].double)
			assert.is_true(has_log("servo_skull_hack:order:autonomous:bot"))

			step(0.1)
			assert.is_true(has_log("servo_skull_hack:start:bot"))
		end)

		it("leaves a device alone while its decode is running or not set up", function()
			decoders[device].stalled = false
			step(0)
			step(1)

			assert.equals(0, #placed)
			assert.same({}, logs)
		end)

		it("ignores an untagged stalled device beyond 25 m", function()
			decoders = { [far_device] = make_decoder() }
			step(0)

			assert.equals(0, #placed)
		end)

		it("takes over a human's hacking tag at any distance", function()
			decoders = { [far_device] = make_decoder() }
			local human_tag = add_tag(far_device, "hacking_over_here", human)
			step(0)

			assert.equals(0, #placed)
			assert.equals(1, #triggered)
			assert.equals(human_tag, triggered[1].tag_id)
			assert.equals(far_device, triggered[1].target)
			assert.is_true(triggered[1].double)
			assert.is_true(has_log("servo_skull_hack:order:human_tag:bot"))
		end)

		it("prefers the human-tagged device over a nearer untagged one", function()
			decoders[far_device] = make_decoder()
			add_tag(far_device, "hacking_over_here", human)
			step(0)

			assert.equals(0, #placed)
			assert.equals(far_device, triggered[1].target)
		end)

		it("does not treat another bot's single tag as a human request", function()
			decoders = { [far_device] = make_decoder() }
			add_tag(far_device, "hacking_over_here", other_bot)
			step(0)

			assert.equals(0, #placed)
			assert.equals(0, #triggered)
		end)

		it("holds while a human is at the device, logging the hold once", function()
			human_components.interaction.target_unit = device
			step(0)
			step(0.6)

			assert.equals(0, #placed)
			assert.equals(1, count_logs("servo_skull_hack:hold:human_decoding:bot"))

			human_components.interaction.target_unit = nil
			step(0.6)
			assert.equals(1, #placed)
		end)

		it("does not double up on a device another skull already claimed", function()
			add_tag(device, "hacking_over_here_companion", other_bot)
			step(0)
			assert.equals(0, #placed)
			assert.is_true(has_log("servo_skull_hack:hold:claimed_tag:bot"))

			tag_ids_by_unit[device] = nil
			BLACKBOARDS[other_skull].whistle.current_hack_target = device
			step(0.6)
			assert.equals(0, #placed)
			assert.is_true(has_log("servo_skull_hack:hold:claimed_skull:bot"))
		end)

		it("holds when the engine validator refuses the skull (busy, dead or out of charges)", function()
			skull_ready = false
			step(0)

			assert.equals(0, #placed)
			assert.is_true(has_log("servo_skull_hack:hold:engine_rejects:bot"))
		end)

		it("does nothing without the base hacking skull", function()
			has_hack_skull = false
			step(0)

			assert.equals(0, #placed)
			assert.same({}, logs)
		end)

		it("does nothing with enable_servo_skull_hack off or outside a solo host", function()
			enabled = false
			step(0)
			assert.equals(0, #placed)

			enabled = true
			solo = false
			step(1)
			assert.equals(0, #placed)
		end)
	end)

	describe("hack lifecycle", function()
		it("logs the end once the decode resumes after the hack", function()
			step(0)
			step(0.1)
			assert.is_true(has_log("servo_skull_hack:start:bot"))

			-- finish_hacking_ability clears the target (companion_servo_skull_ability.lua:479-490);
			-- the synchronizer restarts the decode (decoder_synchronizer_extension.lua:200-216).
			BLACKBOARDS[skull].whistle.current_hack_target = nil
			tag_ids_by_unit[device] = nil
			decoders[device].interrupted = false
			decoders[device].stalled = false
			step(0.1)
			step(0.5)
			assert.is_false(has_log("servo_skull_hack:end:"))

			step(0.6)
			assert.is_true(has_log("servo_skull_hack:end:decode_resumed:bot"))
			assert.equals(1, #placed)
		end)

		it("reports a hack that ended with the device still stalled and retries it", function()
			step(0)
			step(0.1)
			BLACKBOARDS[skull].whistle.current_hack_target = nil
			tag_ids_by_unit[device] = nil
			step(0.1)
			step(1.1)
			assert.is_true(has_log("servo_skull_hack:end:device_still_stalled:bot"))

			step(0.6)
			assert.equals(2, #placed)
		end)

		it("gives up on a tag the skull never acted on after its lifetime", function()
			engine_starts = false
			step(0)
			step(5)
			assert.equals(1, #placed)
			assert.is_false(has_log("servo_skull_hack:no_start:bot"))

			step(5.1)
			assert.is_true(has_log("servo_skull_hack:no_start:bot"))
			assert.is_false(has_log("servo_skull_hack:start:bot"))
		end)
	end)
end)

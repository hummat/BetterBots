local test_helper = require("tests.test_helper")

local DOOR_PATH = "scripts/extension_systems/door/door_extension"
local STIMM_FIELD_PATH = "scripts/extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field"

local function load_airlock_guard()
	local ok, airlock_guard = pcall(dofile, "scripts/mods/BetterBots/airlock_guard.lua")
	assert.is_true(ok, "airlock_guard.lua should load")
	return airlock_guard
end

-- Installs the guard against stub hook helpers. Returns the hook handlers keyed
-- by hooked method name, the required paths in order, and the captured
-- warnings/debug logs.
local function install_guard(opts)
	opts = opts or {}
	local AirlockGuard = load_airlock_guard()
	local installed = {
		handlers = {},
		paths = {},
		warnings = {},
		logged = {},
	}
	local stub_mod = {
		hook_require = function(_, path, callback)
			installed.paths[#installed.paths + 1] = path
			callback({})
		end,
		hook = function(_, _, method, handler)
			installed.handlers[method] = handler
		end,
		warning = function(_, message)
			installed.warnings[#installed.warnings + 1] = message
		end,
	}

	AirlockGuard.init({
		mod = stub_mod,
		debug_log = function(key, _, message)
			installed.logged[#installed.logged + 1] = { key = key, message = message }
		end,
		debug_enabled = function()
			return opts.debug_enabled == true
		end,
		fixed_time = function()
			return 5.0
		end,
	})
	AirlockGuard.register_hooks()

	return installed
end

describe("airlock_guard", function()
	describe("door teleport", function()
		it("calls through to original teleport_bots when it succeeds", function()
			local installed = install_guard()

			local original_called = false
			installed.handlers.teleport_bots(function()
				original_called = true
			end, { _unit = "door_unit" })

			assert.is_true(original_called)
		end)

		it("catches crashes and warns once", function()
			local installed = install_guard()
			local teleport_bots = installed.handlers.teleport_bots

			teleport_bots(function()
				error("bad argument #2 to 'has_node' (string expected, got nil)")
			end, { _unit = "door_unit" })

			assert.equals(1, #installed.warnings)
			assert.truthy(installed.warnings[1]:find("airlock teleport guard"))

			teleport_bots(function()
				error("bad argument #2 to 'has_node' (string expected, got nil)")
			end, { _unit = "door_unit_2" })

			assert.equals(1, #installed.warnings)
		end)

		it("logs when debug is enabled", function()
			local installed = install_guard({ debug_enabled = true })

			installed.handlers.teleport_bots(function()
				error("bad argument #2 to 'has_node' (string expected, got nil)")
			end, { _unit = "door_unit" })

			assert.equals(1, #installed.logged)
			assert.equals("airlock_guard:teleport", installed.logged[1].key)
			assert.truthy(installed.logged[1].message:find("vanilla crash prevented"))
		end)

		it("rethrows unrelated crashes instead of swallowing them", function()
			local installed = install_guard()

			local ok, err = pcall(function()
				installed.handlers.teleport_bots(function()
					error("some other door failure")
				end, { _unit = "door_unit" })
			end)

			assert.is_false(ok)
			assert.matches("some other door failure", err)
			assert.equals(0, #installed.warnings)
		end)
	end)

	it("hooks the door and Stimm Field module paths", function()
		local installed = install_guard()

		assert.same({ DOOR_PATH, STIMM_FIELD_PATH }, installed.paths)
	end)

	describe("Stimm Field linger teardown", function()
		-- Body of ProximityBrokerStimmField._make_linger at 1.13.4
		-- (extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field.lua:346-364).
		local function vanilla_make_linger(self, unit, t, linger_time)
			local buff_data = self._units_in_proximity[unit]

			self._units_in_proximity[unit] = nil
			self._lingering_units[unit] = buff_data

			local buff_extension = buff_data.buff_extension
			local buff_datas = buff_data.buff_datas

			for i = 1, #buff_datas do
				if not buff_datas[i].lingering then
					local local_id = buff_datas[i].local_id

					buff_extension:remove_externally_controlled_buff_with_linger(local_id, nil, t, linger_time)

					buff_datas[i].lingering = true
				end
			end
		end

		-- Mirrors `class()` delete (foundation/utilities/class.lua:5-11, :86-95). Builder
		-- methods are raw fields here, while real instances get them from the class
		-- table, so they are cleared to match a deleted instance.
		local function delete_like_class(object, class_name)
			for key in pairs(object) do
				object[key] = nil
			end

			object.__class_name = class_name
			object.__deleted = true

			return setmetatable(object, {
				__index = function(t, k)
					error(
						string.format(
							"Cannot access property %q on destroyed object of type %s",
							tostring(k),
							rawget(t, "__class_name") or "<unknown>"
						),
						2
					)
				end,
			})
		end

		local function make_field(buff_extension)
			return {
				_units_in_proximity = {
					player_unit = {
						buff_extension = buff_extension,
						buff_datas = {
							{ local_id = 7, reappliable_buff = true, template_name = "broker_stimm_field_buff" },
						},
					},
				},
				_lingering_units = {},
			}
		end

		it("skips the linger removal on a destroyed buff extension instead of crashing", function()
			local installed = install_guard({ debug_enabled = true })
			local buff_extension =
				delete_like_class(test_helper.make_player_buff_extension(), "PlayerUnitBuffExtension")

			local unguarded_ok, unguarded_err =
				pcall(vanilla_make_linger, make_field(buff_extension), "player_unit", 12, 2)
			assert.is_false(unguarded_ok)
			assert.truthy(tostring(unguarded_err):find("on destroyed object of type PlayerUnitBuffExtension", 1, true))

			local field = make_field(buff_extension)
			installed.handlers._make_linger(vanilla_make_linger, field, "player_unit", 12, 2)

			assert.is_nil(field._units_in_proximity.player_unit)
			assert.is_nil(field._lingering_units.player_unit)
			assert.equals("stimm_field_guard:make_linger", installed.logged[1].key)
		end)

		it("keeps vanilla lingering for units whose buff extension is alive", function()
			local installed = install_guard()
			local removals = {}
			local buff_extension = test_helper.make_player_buff_extension({
				overrides = {
					remove_externally_controlled_buff_with_linger = function(_, local_id, _, t, linger_time)
						removals[#removals + 1] = { local_id = local_id, t = t, linger_time = linger_time }
					end,
				},
			})
			local field = make_field(buff_extension)

			installed.handlers._make_linger(vanilla_make_linger, field, "player_unit", 12, 2)

			assert.same({ { local_id = 7, t = 12, linger_time = 2 } }, removals)
			assert.is_nil(field._units_in_proximity.player_unit)
			assert.is_true(field._lingering_units.player_unit.buff_datas[1].lingering)
			assert.equals(0, #installed.logged)
		end)
	end)
end)

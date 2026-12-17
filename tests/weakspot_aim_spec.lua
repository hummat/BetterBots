local test_helper = require("tests.test_helper")

local saved_script_unit = rawget(_G, "ScriptUnit")
local saved_unit = rawget(_G, "Unit")
local saved_position_lookup = rawget(_G, "POSITION_LOOKUP")
local saved_vector3 = rawget(_G, "Vector3")
local saved_quaternion = rawget(_G, "Quaternion")

local WeakspotAim = dofile("scripts/mods/BetterBots/weakspot_aim.lua")

local vec_mt = {}

vec_mt.__sub = function(a, b)
	return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, vec_mt)
end

local function vec(x, y, z)
	return setmetatable({ x = x, y = y, z = z }, vec_mt)
end

local function install_bulwark_math_globals()
	_G.Vector3 = {
		angle = function(a, b)
			local dot = a.x * b.x + a.y * b.y + a.z * b.z
			local length_a = math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
			local length_b = math.sqrt(b.x * b.x + b.y * b.y + b.z * b.z)

			if length_a == 0 or length_b == 0 then
				return 0
			end

			local cos_theta = dot / (length_a * length_b)
			cos_theta = math.max(-1, math.min(1, cos_theta))

			return math.acos(cos_theta)
		end,
		normalize = function(v)
			local length = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)

			if length == 0 then
				return vec(0, 0, 0)
			end

			return vec(v.x / length, v.y / length, v.z / length)
		end,
	}
	_G.Quaternion = {
		forward = function(rotation)
			return rotation.forward
		end,
	}
end

local function install_minion_breed_mock(resolve_breed)
	local resolver = type(resolve_breed) == "function" and resolve_breed or function()
		return resolve_breed
	end

	_G.ScriptUnit = {
		has_extension = function(unit)
			return test_helper.make_minion_unit_data_extension(resolver(unit))
		end,
	}
end

describe("weakspot_aim", function()
	after_each(function()
		_G.ScriptUnit = saved_script_unit
		_G.Unit = saved_unit
		_G.POSITION_LOOKUP = saved_position_lookup
		_G.Vector3 = saved_vector3
		_G.Quaternion = saved_quaternion
	end)

	describe("_breed_override_for", function()
		it("returns j_spine for Scab Mauler (renegade_executor)", function()
			assert.equals("j_spine", WeakspotAim._breed_override_for("renegade_executor"))
		end)

		it("returns nil for a breed with no override", function()
			assert.is_nil(WeakspotAim._breed_override_for("renegade_rifleman"))
		end)
	end)

	describe("apply_override", function()
		it("overrides aim_at_node and aim_at_node_charged for Mauler", function()
			install_minion_breed_mock({ name = "renegade_executor" })
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			local scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			local node = WeakspotAim.apply_override("target_unit", scratchpad)

			assert.equals("j_spine", node)
			assert.equals("j_spine", scratchpad.aim_at_node)
			assert.equals("j_spine", scratchpad.aim_at_node_charged)
		end)

		it("leaves scratchpad untouched for unknown breed", function()
			install_minion_breed_mock({ name = "renegade_rifleman" })
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			local scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			local node = WeakspotAim.apply_override("target_unit", scratchpad)

			assert.is_nil(node)
			assert.equals("j_head", scratchpad.aim_at_node)
			assert.equals("j_head", scratchpad.aim_at_node_charged)
		end)

		it("is a no-op when the feature gate is disabled", function()
			install_minion_breed_mock({ name = "renegade_executor" })
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			WeakspotAim.init({
				mod = { echo = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				is_enabled = function()
					return false
				end,
			})

			local scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			local node = WeakspotAim.apply_override("target_unit", scratchpad)

			assert.is_nil(node)
			assert.equals("j_head", scratchpad.aim_at_node)
			assert.equals("j_head", scratchpad.aim_at_node_charged)

			WeakspotAim.init({
				mod = { echo = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				is_enabled = function()
					return true
				end,
			})
		end)

		it("logs the override decision when debug is enabled", function()
			install_minion_breed_mock({ name = "renegade_executor" })
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			local log_entries = {}
			WeakspotAim.init({
				mod = { echo = function() end },
				unit_label = tostring,
				debug_log = function(key, _t, msg)
					log_entries[#log_entries + 1] = { key = key, msg = msg }
				end,
				debug_enabled = function()
					return true
				end,
				is_enabled = function()
					return true
				end,
			})

			local scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			WeakspotAim.apply_override("target_unit_a", scratchpad, "bot_unit_a")

			assert.equals(1, #log_entries)
			assert.matches("target_unit_a", log_entries[1].key)
			assert.matches("bot_unit_a", log_entries[1].key)
			assert.matches("j_spine", log_entries[1].msg)
			assert.matches("renegade_executor", log_entries[1].msg)

			WeakspotAim.init({
				mod = { echo = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				is_enabled = function()
					return true
				end,
			})
		end)

		it("logs once when a configured weakspot node is missing at runtime", function()
			install_minion_breed_mock({ name = "renegade_executor" })
			_G.Unit = {
				has_node = function()
					return false
				end,
			}

			local log_entries = {}
			WeakspotAim.init({
				mod = { echo = function() end },
				unit_label = tostring,
				debug_log = function(key, _t, msg)
					log_entries[#log_entries + 1] = { key = key, msg = msg }
				end,
				debug_enabled = function()
					return true
				end,
				is_enabled = function()
					return true
				end,
			})

			local scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			assert.is_nil(WeakspotAim.apply_override("target_unit", scratchpad, "bot_unit"))
			assert.is_nil(WeakspotAim.apply_override("target_unit", scratchpad, "bot_unit"))

			assert.equals(1, #log_entries)
			assert.matches("missing_node", log_entries[1].key)
			assert.matches("renegade_executor", log_entries[1].key)
			assert.matches("j_spine", log_entries[1].msg)
		end)

		it("restores the vanilla baseline when the action starts on a Mauler (in-game enter order)", function()
			-- In-game, `BtBotShootAction.enter` sets scratchpad.aim_at_node to
			-- the vanilla pick and then calls `_set_new_aim_target` BEFORE
			-- returning. Our hook_safe on _set_new_aim_target fires first (inside
			-- enter), so the override stomps the vanilla pick before any enter
			-- post-hook could run. Baseline must therefore be captured lazily on
			-- the first apply_override call, before any mutation.
			local breed_name = "renegade_executor"
			install_minion_breed_mock(function()
				return { name = breed_name }
			end)
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			local scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			WeakspotAim.apply_override("mauler_unit_a", scratchpad)
			assert.equals("j_spine", scratchpad.aim_at_node)

			breed_name = "renegade_rifleman"
			local node = WeakspotAim.apply_override("gunner_unit", scratchpad)

			assert.is_nil(node)
			assert.equals("j_head", scratchpad.aim_at_node, "must restore vanilla baseline, not overridden j_spine")
			assert.equals("j_head", scratchpad.aim_at_node_charged)
		end)

		it("restores a nil vanilla baseline instead of leaking the override", function()
			local breed_name = "renegade_executor"
			install_minion_breed_mock(function()
				return { name = breed_name }
			end)
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			local scratchpad = { aim_at_node = nil, aim_at_node_charged = nil }
			WeakspotAim.apply_override("mauler_unit_a", scratchpad)
			assert.equals("j_spine", scratchpad.aim_at_node)

			breed_name = "renegade_rifleman"
			local node = WeakspotAim.apply_override("gunner_unit", scratchpad)

			assert.is_nil(node)
			assert.is_nil(scratchpad.aim_at_node, "must restore nil vanilla baseline, not leak j_spine")
			assert.is_nil(scratchpad.aim_at_node_charged)
		end)

		it("skips the node lookup on a dead target instead of erroring", function()
			install_minion_breed_mock({ name = "renegade_executor" })
			_G.Unit = {
				alive = function(unit)
					return unit ~= "dead_unit"
				end,
				has_node = function()
					error("node lookup on deleted unit")
				end,
			}

			local scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			local node = WeakspotAim.apply_override("dead_unit", scratchpad)

			assert.is_nil(node)
			assert.equals("j_head", scratchpad.aim_at_node)
		end)

		it("keeps override state isolated across bots with different targets", function()
			local breeds_by_unit = {
				mauler_unit = { name = "renegade_executor" },
				gunner_unit = { name = "renegade_rifleman" },
			}

			install_minion_breed_mock(function(unit)
				return breeds_by_unit[unit]
			end)
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			local scratchpad_a = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			local scratchpad_b = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }

			WeakspotAim.apply_override("mauler_unit", scratchpad_a)
			WeakspotAim.apply_override("gunner_unit", scratchpad_b)

			assert.equals("j_spine", scratchpad_a.aim_at_node)
			assert.equals("j_head", scratchpad_b.aim_at_node)

			WeakspotAim.apply_override("gunner_unit", scratchpad_a)

			assert.equals("j_head", scratchpad_a.aim_at_node)
			assert.equals("j_head", scratchpad_b.aim_at_node)
		end)

		it("skips override when the target rig is missing the node", function()
			install_minion_breed_mock({ name = "renegade_executor" })
			_G.Unit = {
				has_node = function(_unit, node)
					return node == "j_head"
				end,
			}

			local scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			local node = WeakspotAim.apply_override("target_unit", scratchpad)

			assert.is_nil(node)
			assert.equals("j_head", scratchpad.aim_at_node)
			assert.equals("j_head", scratchpad.aim_at_node_charged)
		end)

		it("pins Crusher to j_head even when the bot faces it from the front", function()
			-- Crusher armor is uniform super_armor and the head is its only weakspot
			-- (chaos_ogryn_executor_breed.lua:81, :410-411): facing must not matter.
			install_minion_breed_mock({ name = "chaos_ogryn_executor" })
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			local scratchpad = { aim_at_node = "j_spine", aim_at_node_charged = "j_spine" }
			local node = WeakspotAim.apply_override("target_unit", scratchpad)

			assert.equals("j_head", node)
			assert.equals("j_head", scratchpad.aim_at_node)
			assert.equals("j_head", scratchpad.aim_at_node_charged)
		end)

		it("aims at the torso of helmeted elites and at the head of body-armored ones", function()
			local breed_name
			install_minion_breed_mock(function()
				return { name = breed_name }
			end)
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			breed_name = "renegade_plasma_gunner"
			local spine_scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			assert.equals("j_spine", WeakspotAim.apply_override("plasma_unit", spine_scratchpad))

			breed_name = "chaos_ogryn_gunner"
			local head_scratchpad = { aim_at_node = "j_spine", aim_at_node_charged = "j_spine" }
			assert.equals("j_head", WeakspotAim.apply_override("reaper_unit", head_scratchpad))
			assert.equals("j_head", head_scratchpad.aim_at_node)
		end)

		it("fails closed when Bulwark facing data cannot be read while it blocks", function()
			install_bulwark_math_globals()

			local bulwark_breed = { name = "chaos_ogryn_bulwark" }
			local bad_forward = setmetatable({}, {
				__index = function()
					error("bad argument #1 to '__index' (Vector3 or Vector4 expected, got userdata)")
				end,
			})

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if unit ~= "target_unit" then
						return nil
					end
					if system_name == "unit_data_system" then
						return test_helper.make_minion_unit_data_extension(bulwark_breed)
					end
					if system_name == "shield_system" then
						return {
							is_blocking = function()
								return true
							end,
						}
					end
					return nil
				end,
			}
			_G.Unit = {
				has_node = function()
					return true
				end,
				local_rotation = function()
					return "opaque_rotation"
				end,
			}
			_G.Quaternion.forward = function()
				return bad_forward
			end
			_G.POSITION_LOOKUP = {
				target_unit = vec(0, 0, 0),
			}

			local scratchpad = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				first_person_component = { position = vec(0, -10, 0) },
			}
			local ok, node = pcall(WeakspotAim.apply_override, "target_unit", scratchpad)

			assert.is_true(ok)
			assert.is_nil(node)
			assert.equals("j_spine", scratchpad.aim_at_node)
			assert.equals("j_spine", scratchpad.aim_at_node_charged)
		end)

		it("overrides to j_head for Bulwark when the bot is outside the shield blocking angle", function()
			install_bulwark_math_globals()

			local bulwark_breed = { name = "chaos_ogryn_bulwark" }
			local shield_extension = {
				is_blocking = function()
					return true
				end,
			}

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if unit ~= "target_unit" then
						return nil
					end
					if system_name == "unit_data_system" then
						return test_helper.make_minion_unit_data_extension(bulwark_breed)
					end
					if system_name == "shield_system" then
						return shield_extension
					end
					return nil
				end,
			}
			_G.Unit = {
				has_node = function()
					return true
				end,
				local_rotation = function()
					return { forward = vec(0, 1, 0) }
				end,
			}
			_G.POSITION_LOOKUP = {
				target_unit = vec(0, 0, 0),
			}

			local scratchpad = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				first_person_component = { position = vec(-10, 0, 0) },
			}
			local node = WeakspotAim.apply_override("target_unit", scratchpad)

			assert.equals("j_head", node)
			assert.equals("j_head", scratchpad.aim_at_node)
			assert.equals("j_head", scratchpad.aim_at_node_charged)
		end)

		it("overrides to j_head for Bulwark when the shield is open", function()
			install_bulwark_math_globals()

			local bulwark_breed = { name = "chaos_ogryn_bulwark" }
			local shield_extension = {
				is_blocking = function()
					return false
				end,
			}

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if unit ~= "target_unit" then
						return nil
					end
					if system_name == "unit_data_system" then
						return test_helper.make_minion_unit_data_extension(bulwark_breed)
					end
					if system_name == "shield_system" then
						return shield_extension
					end
					return nil
				end,
			}
			_G.Unit = {
				has_node = function()
					return true
				end,
				local_rotation = function()
					return { forward = vec(0, 1, 0) }
				end,
			}
			_G.POSITION_LOOKUP = {
				target_unit = vec(0, 0, 0),
			}

			local scratchpad = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				first_person_component = { position = vec(0, 10, 0) },
			}
			local node = WeakspotAim.apply_override("target_unit", scratchpad)

			assert.equals("j_head", node)
			assert.equals("j_head", scratchpad.aim_at_node)
			assert.equals("j_head", scratchpad.aim_at_node_charged)
		end)

		it("logs once when the Bulwark shield API is missing", function()
			install_bulwark_math_globals()

			local bulwark_breed = { name = "chaos_ogryn_bulwark" }
			local log_entries = {}

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if unit ~= "target_unit" then
						return nil
					end
					if system_name == "unit_data_system" then
						return test_helper.make_minion_unit_data_extension(bulwark_breed)
					end
					if system_name == "shield_system" then
						return {}
					end
					return nil
				end,
			}
			_G.Unit = {
				has_node = function()
					return true
				end,
				local_rotation = function()
					return { forward = vec(0, 1, 0) }
				end,
			}
			_G.POSITION_LOOKUP = {
				target_unit = vec(0, 0, 0),
			}
			WeakspotAim.init({
				mod = { echo = function() end },
				unit_label = tostring,
				debug_log = function(key, _t, msg)
					log_entries[#log_entries + 1] = { key = key, msg = msg }
				end,
				debug_enabled = function()
					return true
				end,
				is_enabled = function()
					return true
				end,
			})

			local scratchpad = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				first_person_component = { position = vec(0, 10, 0) },
			}

			assert.is_nil(WeakspotAim.apply_override("target_unit", scratchpad, "bot_unit"))
			assert.is_nil(WeakspotAim.apply_override("target_unit", scratchpad, "bot_unit"))
			assert.equals(1, #log_entries)
			assert.matches("shield_api_missing", log_entries[1].key)
			assert.matches("target_unit", log_entries[1].key)
		end)

		it("restores the vanilla baseline when a Bulwark turns to block the bot from the front again", function()
			install_bulwark_math_globals()

			local bulwark_breed = { name = "chaos_ogryn_bulwark" }
			local shield_blocking = true

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if unit ~= "target_unit" then
						return nil
					end
					if system_name == "unit_data_system" then
						return test_helper.make_minion_unit_data_extension(bulwark_breed)
					end
					if system_name == "shield_system" then
						return {
							is_blocking = function()
								return shield_blocking
							end,
						}
					end
					return nil
				end,
			}
			_G.Unit = {
				has_node = function()
					return true
				end,
				local_rotation = function()
					return { forward = vec(0, 1, 0) }
				end,
			}
			_G.POSITION_LOOKUP = {
				target_unit = vec(0, 0, 0),
			}

			local scratchpad = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				first_person_component = { position = vec(-10, 0, 0) },
			}

			WeakspotAim.apply_override("target_unit", scratchpad)
			assert.equals("j_head", scratchpad.aim_at_node)

			scratchpad.first_person_component.position = vec(0, 10, 0)
			local node = WeakspotAim.apply_override("target_unit", scratchpad)

			assert.is_nil(node)
			assert.equals("j_spine", scratchpad.aim_at_node)
			assert.equals("j_spine", scratchpad.aim_at_node_charged)
		end)
	end)

	describe("install_on_shoot_action", function()
		local function make_hook_recorder()
			local hooks = {}
			local mock_mod = {
				hook = function(_self, target, method, handler)
					hooks[#hooks + 1] = { type = "hook", target = target, method = method, handler = handler }
				end,
				hook_safe = function(_self, target, method, handler)
					hooks[#hooks + 1] = { type = "hook_safe", target = target, method = method, handler = handler }
				end,
			}
			return hooks, mock_mod
		end

		it("attaches a _set_new_aim_target post-hook that applies the override", function()
			local hooks, mock_mod = make_hook_recorder()
			WeakspotAim.init({
				mod = mock_mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				is_enabled = function()
					return true
				end,
			})

			install_minion_breed_mock({ name = "renegade_executor" })
			_G.Unit = {
				has_node = function()
					return true
				end,
			}

			local BtBotShootAction = {}
			WeakspotAim.install_on_shoot_action(BtBotShootAction)

			local aim_hook
			for _, h in ipairs(hooks) do
				if h.method == "_set_new_aim_target" then
					aim_hook = h
				end
			end
			assert.is_not_nil(aim_hook, "_set_new_aim_target hook not installed")

			local scratchpad = { aim_at_node = "j_head", aim_at_node_charged = "j_head" }
			aim_hook.handler({}, 0.5, "target_unit", scratchpad, {})
			assert.equals("j_spine", scratchpad.aim_at_node)
			assert.equals("j_spine", scratchpad.aim_at_node_charged)
		end)

		it("re-evaluates Bulwark exposure while the target stays locked", function()
			local hooks, mock_mod = make_hook_recorder()
			WeakspotAim.init({
				mod = mock_mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				is_enabled = function()
					return true
				end,
			})
			install_bulwark_math_globals()

			local bulwark_breed = { name = "chaos_ogryn_bulwark" }
			local shield_blocking = true

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if unit ~= "target_unit" then
						return nil
					end
					if system_name == "unit_data_system" then
						return test_helper.make_minion_unit_data_extension(bulwark_breed)
					end
					if system_name == "shield_system" then
						return {
							is_blocking = function()
								return shield_blocking
							end,
						}
					end
					return nil
				end,
			}
			_G.Unit = {
				has_node = function()
					return true
				end,
				local_rotation = function()
					return { forward = vec(0, 1, 0) }
				end,
			}
			_G.POSITION_LOOKUP = {
				target_unit = vec(0, 0, 0),
			}

			local BtBotShootAction = {}
			WeakspotAim.install_on_shoot_action(BtBotShootAction)

			local set_new_target_hook
			local reevaluate_hook
			for _, h in ipairs(hooks) do
				if h.method == "_set_new_aim_target" then
					set_new_target_hook = h
				elseif h.method == "_aim_position" then
					reevaluate_hook = h
				end
			end

			assert.is_not_nil(set_new_target_hook)
			assert.is_not_nil(reevaluate_hook, "expected a per-frame reevaluation hook")

			local scratchpad = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				first_person_component = { position = vec(-10, 0, 0) },
				target_breed = bulwark_breed,
			}

			set_new_target_hook.handler({}, 0.5, "target_unit", scratchpad, {})
			assert.equals("j_head", scratchpad.aim_at_node)

			scratchpad.first_person_component.position = vec(0, 10, 0)
			local seen_node
			reevaluate_hook.handler(function(_self, _unit, live_scratchpad)
				seen_node = live_scratchpad.aim_at_node
				return 0, 0, nil, nil, nil
			end, {}, "bot_unit", scratchpad, {}, 0.016, vec(0, 0, 0), nil, "target_unit")

			assert.equals("j_spine", seen_node)
			assert.equals("j_spine", scratchpad.aim_at_node)
			assert.equals("j_spine", scratchpad.aim_at_node_charged)
		end)

		it("is idempotent against double-install (hot reload)", function()
			local hooks, mock_mod = make_hook_recorder()
			WeakspotAim.init({
				mod = mock_mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				is_enabled = function()
					return true
				end,
			})

			local BtBotShootAction = {}
			WeakspotAim.install_on_shoot_action(BtBotShootAction)
			WeakspotAim.install_on_shoot_action(BtBotShootAction)

			assert.equals(2, #hooks) -- _set_new_aim_target + _aim_position
		end)

		it("does not own a mod:hook_require registration (weapon_action consolidates)", function()
			-- `bt_bot_shoot_action` is already `hook_require`-owned by weapon_action.lua,
			-- and `BetterBots.lua` raises on duplicate paths. weakspot_aim must not
			-- call mod:hook_require; it should only patch the class it is handed.
			local required_paths = {}
			local mock_mod = {
				hook_require = function(_self, path)
					required_paths[#required_paths + 1] = path
				end,
				hook = function() end,
				hook_safe = function() end,
			}

			WeakspotAim.init({
				mod = mock_mod,
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				is_enabled = function()
					return true
				end,
			})

			WeakspotAim.install_on_shoot_action({})

			assert.equals(0, #required_paths)
		end)
	end)

	describe("bulwark angle handling", function()
		it("constructs flat vectors through Vector3 before normalization", function()
			local strict_vec_mt = {}
			strict_vec_mt.__index = strict_vec_mt
			local function strict_vec(x, y, z)
				return setmetatable({
					x = x,
					y = y,
					z = z,
					__strict_vector3 = true,
				}, strict_vec_mt)
			end

			_G.Vector3 = setmetatable({
				angle = function(a, b)
					local dot = a.x * b.x + a.y * b.y + a.z * b.z
					local length_a = math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
					local length_b = math.sqrt(b.x * b.x + b.y * b.y + b.z * b.z)

					return math.acos(dot / (length_a * length_b))
				end,
				normalize = function(v)
					assert(v.__strict_vector3, "userdata expected")
					local length = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)

					return strict_vec(v.x / length, v.y / length, v.z / length)
				end,
			}, {
				__call = function(_, x, y, z)
					return strict_vec(x, y, z)
				end,
			})
			_G.Quaternion = {
				forward = function(rotation)
					return rotation.forward
				end,
			}
			_G.Unit = {
				local_rotation = function()
					return { forward = strict_vec(0, 1, 0) }
				end,
			}
			_G.POSITION_LOOKUP = {
				target_unit = strict_vec(0, 0, 0),
			}

			local angle = WeakspotAim._target_forward_angle_to_bot("target_unit", {
				first_person_component = { position = strict_vec(10, 0, 0) },
			})

			assert.near(math.pi / 2, angle, 0.0001)
		end)

		it("returns nil when the bot only differs in vertical position", function()
			install_bulwark_math_globals()

			_G.Unit = {
				local_rotation = function()
					return { forward = vec(0, 1, 0) }
				end,
			}
			_G.POSITION_LOOKUP = {
				target_unit = vec(0, 0, 0),
			}

			local angle = WeakspotAim._target_forward_angle_to_bot("target_unit", {
				first_person_component = { position = vec(0, 0, 5) },
			})

			assert.is_nil(angle)
		end)

		it("does not treat elevated frontal positions as exposed", function()
			install_bulwark_math_globals()

			local bulwark_breed = { name = "chaos_ogryn_bulwark" }
			local shield_extension = {
				is_blocking = function()
					return true
				end,
			}

			_G.ScriptUnit = {
				has_extension = function(unit, system_name)
					if unit ~= "target_unit" then
						return nil
					end
					if system_name == "unit_data_system" then
						return test_helper.make_minion_unit_data_extension(bulwark_breed)
					end
					if system_name == "shield_system" then
						return shield_extension
					end
					return nil
				end,
			}
			_G.Unit = {
				has_node = function()
					return true
				end,
				local_rotation = function()
					return { forward = vec(0, 1, 0) }
				end,
			}
			_G.POSITION_LOOKUP = {
				target_unit = vec(0, 0, 0),
			}

			local scratchpad = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				first_person_component = { position = vec(0, 1, 10) },
			}

			local node = WeakspotAim.apply_override("target_unit", scratchpad)

			assert.is_nil(node)
			assert.equals("j_spine", scratchpad.aim_at_node)
			assert.equals("j_spine", scratchpad.aim_at_node_charged)
		end)
	end)

	describe("head aim chance", function()
		-- renegade_rifleman_breed.lua:491-493
		local HEAD_WEAKSPOT_BREED = { name = "renegade_rifleman", hit_zone_weakspot_types = { head = "headshot" } }
		local rolls
		local chances

		local function init_head_aim(opts)
			rolls = opts.rolls
			chances = {}
			WeakspotAim.init({
				mod = opts.mod or { echo = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				is_enabled = function()
					return true
				end,
				is_melee_enabled = function()
					return opts.melee_enabled ~= false
				end,
				head_aim_chance = function(kind)
					chances[#chances + 1] = kind
					return 0.7
				end,
				random = function()
					return table.remove(rolls, 1)
				end,
			})
		end

		after_each(function()
			WeakspotAim.init({
				mod = { echo = function() end },
				unit_label = tostring,
				debug_log = function() end,
				debug_enabled = function()
					return false
				end,
				is_enabled = function()
					return true
				end,
			})
		end)

		it("picks the head with the chance on guns that list it, once per target", function()
			local breeds = { rifleman = HEAD_WEAKSPOT_BREED, poxwalker_like = { name = "test_no_weakspot" } }
			install_minion_breed_mock(function(unit)
				return unit == "no_weakspot_unit" and breeds.poxwalker_like or breeds.rifleman
			end)
			init_head_aim({ rolls = { 0.6, 0.9, 0 } })
			-- bt_bot_shoot_action.lua:54-63
			local attack_meta_data = { aim_at_node = { "j_spine", "j_head" } }
			local scratchpad = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				attack_meta_data = attack_meta_data,
			}

			WeakspotAim.apply_override("target_a", scratchpad, "bot")
			assert.equals("j_head", scratchpad.aim_at_node, "roll 0.6 under chance 0.7")
			assert.equals("j_head", scratchpad.aim_at_node_charged)
			WeakspotAim.apply_override("target_a", scratchpad, "bot")
			assert.equals("j_head", scratchpad.aim_at_node, "same target keeps its pick")

			WeakspotAim.apply_override("target_b", scratchpad, "bot")
			assert.equals("j_spine", scratchpad.aim_at_node, "roll 0.9 over chance 0.7")

			WeakspotAim.apply_override("no_weakspot_unit", scratchpad, "bot")
			assert.equals("j_spine", scratchpad.aim_at_node, "no head weakspot, even on roll 0")
			assert.same({ "ranged", "ranged" }, chances)
		end)

		it("leaves single-node guns and charged-node overrides to the weapon", function()
			install_minion_breed_mock(HEAD_WEAKSPOT_BREED)
			init_head_aim({ rolls = { 0, 0 } })

			local single = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				attack_meta_data = { aim_at_node = "j_spine" },
			}
			WeakspotAim.apply_override("target_a", single, "bot")
			assert.equals("j_spine", single.aim_at_node)

			local charged = {
				aim_at_node = "j_spine",
				aim_at_node_charged = "j_spine",
				attack_meta_data = { aim_at_node = { "j_head", "j_spine" }, aim_at_node_charged = "j_spine" },
			}
			WeakspotAim.apply_override("target_a", charged, "bot")
			assert.equals("j_head", charged.aim_at_node)
			assert.equals("j_spine", charged.aim_at_node_charged)
		end)

		it("swings at the head with the chance, always on head-pinned breeds, never on the Bulwark", function()
			local breeds = {
				rifleman = HEAD_WEAKSPOT_BREED,
				gunner = { name = "renegade_gunner", hit_zone_weakspot_types = { head = "headshot" } },
				-- BREED_WEAKSPOT_OVERRIDE pins the Crusher to j_head.
				crusher = { name = "chaos_ogryn_executor" },
				bulwark = { name = "chaos_ogryn_bulwark", hit_zone_weakspot_types = { head = "headshot" } },
			}
			install_minion_breed_mock(function(unit)
				return breeds[unit]
			end)
			local aimed = {}
			_G.Unit = {
				has_node = function(_, node)
					return node == "j_head"
				end,
				node = function(unit, node)
					return unit .. ":" .. node
				end,
				world_position = function(_, node_index)
					return node_index
				end,
			}
			local hooks = {}
			init_head_aim({
				rolls = { 0.6, 0.9 },
				mod = {
					hook = function(_, target, method, handler)
						hooks[method] = { target = target, handler = handler }
					end,
				},
			})
			local melee_action = {}
			WeakspotAim.install_melee_hooks(melee_action)
			local target, target_dead = nil, false
			local function update(bot)
				return hooks._update_melee.handler(
					function()
						if target_dead then
							return true
						end
						return false, 1
					end,
					melee_action,
					bot,
					{
						perception_component = { target_enemy = target },
						bot_unit_input = {
							set_aim_position = function(_, position)
								aimed[#aimed + 1] = position
							end,
						},
					},
					{},
					0
				)
			end

			-- Fresh scratchpad per call, so each call picks again.
			target = "rifleman"
			update("bot_a")
			target = "gunner"
			update("bot_a")
			target = "crusher"
			update("bot_a")
			target = "bulwark"
			update("bot_a")
			target_dead = true
			assert.is_true(update("bot_a"))

			assert.same({ "rifleman:j_head", "crusher:j_head" }, aimed)
			assert.same({ "melee", "melee" }, chances)
		end)
	end)
end)

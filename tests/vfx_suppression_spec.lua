local function load_module()
	local ok, mod = pcall(dofile, "scripts/mods/BetterBots/vfx_suppression.lua")
	assert.is_true(ok, "vfx_suppression.lua should load")
	return mod
end

local AIM_ON_GROUND_EFFECT_PATH = "scripts/settings/fx/effect_templates/companion_servo_skull_aim_on_ground_effect"
local LAG_COMPENSATION_PATH = "scripts/utilities/lag_compensation"

describe("vfx_suppression", function()
	it("restores the original is_local_unit value after visual loadout init succeeds", function()
		local VfxSuppression = load_module()
		local visual_loadout_init
		local stub_mod = {
			hook_require = function(_, path, callback)
				if path == "scripts/extension_systems/visual_loadout/player_unit_visual_loadout_extension" then
					callback({})
				elseif
					path == "scripts/extension_systems/character_state_machine/character_state_machine_extension"
				then
					callback({})
				elseif path ~= AIM_ON_GROUND_EFFECT_PATH and path ~= LAG_COMPENSATION_PATH then
					error("unexpected hook_require path: " .. tostring(path))
				end
			end,
			hook = function(_, _, method_name, handler)
				if method_name == "init" and not visual_loadout_init then
					visual_loadout_init = handler
				end
			end,
			hook_safe = function() end,
		}

		VfxSuppression.init({
			mod = stub_mod,
			unit_label = tostring,
			debug_log = function() end,
			debug_enabled = function()
				return false
			end,
		})
		VfxSuppression.register_hooks()

		local extension_init_data = {
			player = {
				is_human_controlled = function()
					return false
				end,
			},
			is_local_unit = nil,
		}
		local seen_during_call

		visual_loadout_init(function(_, _, _, incoming_init_data)
			seen_during_call = incoming_init_data.is_local_unit
		end, {}, {}, "bot_unit", extension_init_data)

		assert.equals(false, seen_during_call)
		assert.is_nil(extension_init_data.is_local_unit)
	end)

	it("restores the original is_local_unit value when visual loadout init throws", function()
		local VfxSuppression = load_module()
		local visual_loadout_init
		local debug_logs = {}
		local stub_mod = {
			hook_require = function(_, path, callback)
				if path == "scripts/extension_systems/visual_loadout/player_unit_visual_loadout_extension" then
					callback({})
				elseif
					path == "scripts/extension_systems/character_state_machine/character_state_machine_extension"
				then
					callback({})
				elseif path ~= AIM_ON_GROUND_EFFECT_PATH and path ~= LAG_COMPENSATION_PATH then
					error("unexpected hook_require path: " .. tostring(path))
				end
			end,
			hook = function(_, _, method_name, handler)
				if method_name == "init" and not visual_loadout_init then
					visual_loadout_init = handler
				end
			end,
			hook_safe = function() end,
		}

		VfxSuppression.init({
			mod = stub_mod,
			unit_label = tostring,
			debug_log = function(key, fixed_t, message, interval, level)
				debug_logs[#debug_logs + 1] = {
					key = key,
					fixed_t = fixed_t,
					message = message,
					interval = interval,
					level = level,
				}
			end,
			debug_enabled = function()
				return true
			end,
		})
		VfxSuppression.register_hooks()

		local extension_init_data = {
			player = {
				is_human_controlled = function()
					return false
				end,
			},
			is_local_unit = true,
		}

		local ok = pcall(function()
			visual_loadout_init(function()
				error("boom")
			end, {}, {}, "bot_unit", extension_init_data)
		end)

		assert.is_false(ok)
		assert.equals(true, extension_init_data.is_local_unit)
		assert.equals(1, #debug_logs)
		assert.equals("vfx_fix_restore_error:bot_unit", debug_logs[1].key)
		assert.equals("info", debug_logs[1].level)
		assert.matches("restored visual loadout is_local_unit after init error", debug_logs[1].message, 1, true)
	end)

	describe("owner-gated effect templates", function()
		local saved_managers

		before_each(function()
			saved_managers = rawget(_G, "Managers")
		end)

		after_each(function()
			_G.Managers = saved_managers
		end)

		local function make_player(human, remote)
			return {
				remote = remote,
				-- HumanPlayer.is_human_controlled (human_player.lua:94), BotPlayer (bot_player.lua:25)
				is_human_controlled = function()
					return human
				end,
			}
		end

		-- Installs the hooks with a stub DMF whose hook_safe really runs after the original,
		-- and returns the effect template the hooks patched.
		local function install(debug_logs)
			local VfxSuppression = load_module()
			-- Mirrors companion_servo_skull_aim_on_ground_effect.lua:17-26: start() reads the owner
			-- through Managers.state.player_unit_spawn:owner(unit) and sets is_local_unit = not player.remote.
			local effect_template = {
				name = "companion_servo_skull_aim_on_ground_effect",
				start = function(template_data)
					local player = Managers.state.player_unit_spawn:owner(template_data.unit)
					template_data.is_local_unit = not player.remote
				end,
			}
			local stub_mod = {
				hook_require = function(_, path, callback)
					if path == AIM_ON_GROUND_EFFECT_PATH then
						callback(effect_template)
					end
				end,
				hook = function() end,
				hook_safe = function(_, obj, method_name, handler)
					local original = obj[method_name]
					obj[method_name] = function(...)
						local result = original(...)
						handler(...)
						return result
					end
				end,
			}
			VfxSuppression.init({
				mod = stub_mod,
				unit_label = tostring,
				debug_log = function(key)
					debug_logs[#debug_logs + 1] = key
				end,
				debug_enabled = function()
					return true
				end,
			})
			VfxSuppression.register_hooks()
			return effect_template
		end

		local function set_owners(owners)
			_G.Managers = {
				state = {
					-- PlayerUnitSpawnManager.owner (player_unit_spawn_manager.lua:297)
					player_unit_spawn = {
						owner = function(_, unit)
							return owners[unit]
						end,
					},
				},
			}
		end

		it("hides the servo-skull aim decal of a host-side bot from the host", function()
			local debug_logs = {}
			local effect_template = install(debug_logs)
			-- A BotPlayer is not remote, so vanilla start() marks its decal local.
			set_owners({ bot_unit = make_player(false, false) })

			local template_data = { unit = "bot_unit" }
			effect_template.start(template_data)

			assert.is_false(template_data.is_local_unit)
			assert.same(
				{ "vfx_suppression:effect_template:companion_servo_skull_aim_on_ground_effect:bot_unit" },
				debug_logs
			)
		end)

		it("keeps the decal for the local human", function()
			local debug_logs = {}
			local effect_template = install(debug_logs)
			set_owners({ human_unit = make_player(true, false) })

			local template_data = { unit = "human_unit" }
			effect_template.start(template_data)

			assert.is_true(template_data.is_local_unit)
			assert.same({}, debug_logs)
		end)
	end)

	it("gives bots marked non-local no lag compensation rewind and keeps it for remote humans", function()
		local VfxSuppression = load_module()
		-- Mirrors lag_compensation.lua:5-14.
		local LagCompensation = {
			rewind_miliseconds = function(is_server, is_local_unit, player)
				local rewind_ms = 0
				if is_server and not is_local_unit then
					rewind_ms = player:lag_compensation_rewind_ms()
				end
				return rewind_ms
			end,
		}
		local debug_logs = {}
		local stub_mod = {
			hook_require = function(_, path, callback)
				if path == LAG_COMPENSATION_PATH then
					callback(LagCompensation)
				end
			end,
			hook = function(_, obj, method_name, handler)
				local original = obj[method_name]
				obj[method_name] = function(...)
					return handler(original, ...)
				end
			end,
			hook_safe = function() end,
		}
		VfxSuppression.init({
			mod = stub_mod,
			unit_label = tostring,
			debug_log = function(key)
				debug_logs[#debug_logs + 1] = key
			end,
			debug_enabled = function()
				return true
			end,
		})
		VfxSuppression.register_hooks()

		-- BotPlayer (bot_player.lua:25) has no lag_compensation_rewind_ms; MeltagunBeamEffects
		-- passes the loadout context's is_local_unit, false for bots (meltagun_beam_effects.lua:244).
		local bot = {
			player_unit = "bot_unit",
			is_human_controlled = function()
				return false
			end,
		}
		-- RemotePlayer.lag_compensation_rewind_ms (remote_player.lua:163).
		local remote_human = {
			player_unit = "remote_unit",
			is_human_controlled = function()
				return true
			end,
			lag_compensation_rewind_ms = function()
				return 120
			end,
		}

		assert.equals(0, LagCompensation.rewind_miliseconds(true, false, bot), "bot beam must not crash the host")
		assert.equals(120, LagCompensation.rewind_miliseconds(true, false, remote_human), "remote humans still rewind")
		assert.same({ "vfx_fix_lag_comp:bot_unit" }, debug_logs)
	end)
end)

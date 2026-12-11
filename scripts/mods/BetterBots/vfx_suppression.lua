-- VFX/SFX bleed fix (#42): BotPlayer inherits from HumanPlayer, so
-- is_local_unit = true for all bots in Solo Play. Effect scripts and
-- CharacterStateMachineExtension gate first-person VFX/SFX on is_local_unit
-- but not is_human_controlled, causing screen particles, sound events, and
-- Wwise global state from bot abilities to bleed into the human player's view.
--
-- Fix: set is_local_unit = false on context tables (ability effect scripts,
-- wieldable slot scripts) and on _is_local_unit (state machine extension) for
-- bot units after init. This suppresses local-only effects (lunge screen
-- distortion, lunge sounds, shout aim indicator, targeted dash crosshair,
-- item placement previews) without touching gameplay state.
--
-- Engine code that sees the patched flag reads a non-local unit on the server as a
-- remote client's. MeltagunBeamEffects passes it to LagCompensation.rewind_miliseconds
-- (meltagun_beam_effects.lua:244, :869), which then calls
-- player:lag_compensation_rewind_ms() (lag_compensation.lua:9-10), a RemotePlayer
-- method (remote_player.lua:163) BotPlayer lacks: a Sister bot firing its meltagun
-- crashed the host. A bot runs on the host, so vanilla never rewinds it; the
-- rewind_miliseconds hook below returns 0 for bots. scripts/engine_api_check.lua
-- (surface 5) fails on any other call that reaches a RemotePlayer-only method there.
local _mod

local function _hook_require_now(path, callback)
	local hook_require_now = _mod and _mod.hook_require_now
	if hook_require_now then
		return hook_require_now(_mod, path, callback, 4)
	end

	if _mod and _mod.warning and _mod._raw_hook_require then
		_mod:warning("BetterBots: hook_require_now_missing for " .. tostring(path))
	end
	return _mod["hook_require"](_mod, path, callback)
end

local _debug_log
local _unit_label
local _debug_enabled

local M = {}
local ABILITY_EXTENSION_SENTINEL = "__bb_vfx_suppression_ability_installed"
local VISUAL_LOADOUT_EXTENSION_SENTINEL = "__bb_vfx_suppression_loadout_installed"
local CHARACTER_STATE_MACHINE_SENTINEL = "__bb_vfx_suppression_csm_installed"
local LAG_COMPENSATION_SENTINEL = "__bb_vfx_suppression_lag_compensation_installed"

-- Effect templates whose start() derives template_data.is_local_unit from
-- `not player.remote` and gate their local-only VFX on it in update()/stop(). A bot is
-- not remote, so the host sees the bot's local-only effect. These start from
-- EffectTemplatesHandler (effect_templates_handler.lua:110), outside the ability effect-script
-- context patched below, so each template's start() is wrapped instead.
local OWNER_GATED_EFFECT_TEMPLATE_PATHS = {
	-- start :22-26, update :65, stop :117; the servo-skull order's action_aim ground decal,
	-- started by MultiTargetingActionModule.start (multi_targeting_action_module.lua:38-39).
	"scripts/settings/fx/effect_templates/companion_servo_skull_aim_on_ground_effect",
}
local _patched_effect_templates = setmetatable({}, { __mode = "k" })

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
end

-- Called from the consolidated player_unit_ability_extension hook_require in BetterBots.lua (#67).
function M.install_ability_ext_hooks(PlayerUnitAbilityExtension)
	if not PlayerUnitAbilityExtension or rawget(PlayerUnitAbilityExtension, ABILITY_EXTENSION_SENTINEL) == M then
		return
	end

	PlayerUnitAbilityExtension[ABILITY_EXTENSION_SENTINEL] = M

	_mod:hook_safe(PlayerUnitAbilityExtension, "init", function(self, _context, unit, extension_init_data)
		local player = extension_init_data.player
		if player and not player:is_human_controlled() then
			local ctx = self._equipped_ability_effect_scripts_context
			if ctx then
				ctx.is_local_unit = false
				if _debug_enabled() then
					_debug_log(
						"vfx_fix_ability:" .. _unit_label(unit),
						0,
						"patched ability effect context is_local_unit=false for bot",
						nil,
						"info"
					)
				end
			end
		end
	end)
end

local function _owner_is_bot(unit)
	local player_unit_spawn = Managers.state and Managers.state.player_unit_spawn
	local player = player_unit_spawn and player_unit_spawn:owner(unit)

	return player ~= nil and not player:is_human_controlled()
end

local function _install_effect_template_hook(effect_template)
	if not effect_template or _patched_effect_templates[effect_template] then
		return
	end

	_patched_effect_templates[effect_template] = true

	_mod:hook_safe(effect_template, "start", function(template_data)
		local unit = template_data.unit
		if not template_data.is_local_unit or not _owner_is_bot(unit) then
			return
		end

		template_data.is_local_unit = false
		if _debug_enabled() then
			_debug_log(
				"vfx_suppression:effect_template:" .. tostring(effect_template.name) .. ":" .. _unit_label(unit),
				0,
				"patched effect template " .. tostring(effect_template.name) .. " is_local_unit=false for bot",
				nil,
				"info"
			)
		end
	end)
end

function M.register_hooks()
	-- #53: use pre-call hook to set is_local_unit=false BEFORE the original init
	-- constructs wieldable slot scripts. AimProjectileEffects.init caches
	-- context.is_local_unit on its own field — a hook_safe (post-call) is too late.
	-- Save/restore extension_init_data.is_local_unit so other extensions aren't affected.
	_hook_require_now(
		"scripts/extension_systems/visual_loadout/player_unit_visual_loadout_extension",
		function(PlayerUnitVisualLoadoutExtension)
			if
				not PlayerUnitVisualLoadoutExtension
				or rawget(PlayerUnitVisualLoadoutExtension, VISUAL_LOADOUT_EXTENSION_SENTINEL) == M
			then
				return
			end

			PlayerUnitVisualLoadoutExtension[VISUAL_LOADOUT_EXTENSION_SENTINEL] = M

			_mod:hook(
				PlayerUnitVisualLoadoutExtension,
				"init",
				function(func, self, extension_init_context, unit, extension_init_data, ...)
					local player = extension_init_data and extension_init_data.player
					local is_bot = player and not player:is_human_controlled()
					local original_is_local_unit = extension_init_data and extension_init_data.is_local_unit

					if is_bot then
						extension_init_data.is_local_unit = false
					end

					local ok, result = pcall(func, self, extension_init_context, unit, extension_init_data, ...)

					if is_bot then
						extension_init_data.is_local_unit = original_is_local_unit
					end

					if not ok then
						if is_bot and _debug_enabled() then
							_debug_log(
								"vfx_fix_restore_error:" .. _unit_label(unit),
								0,
								"restored visual loadout is_local_unit after init error",
								nil,
								"info"
							)
						end
						error(result, 0)
					end

					if is_bot then
						if _debug_enabled() then
							_debug_log(
								"vfx_fix_loadout:" .. _unit_label(unit),
								0,
								"patched visual loadout is_local_unit=false for bot (pre-init)",
								nil,
								"info"
							)
						end
					end

					return result
				end
			)
		end
	)

	_hook_require_now(
		"scripts/extension_systems/character_state_machine/character_state_machine_extension",
		function(CharacterStateMachineExtension)
			if
				not CharacterStateMachineExtension
				or rawget(CharacterStateMachineExtension, CHARACTER_STATE_MACHINE_SENTINEL) == M
			then
				return
			end

			CharacterStateMachineExtension[CHARACTER_STATE_MACHINE_SENTINEL] = M

			_mod:hook_safe(CharacterStateMachineExtension, "init", function(self, _context, unit, extension_init_data)
				local player = extension_init_data.player
				if player and not player:is_human_controlled() then
					self._is_local_unit = false
					if _debug_enabled() then
						_debug_log(
							"vfx_fix_csm:" .. _unit_label(unit),
							0,
							"patched CharacterStateMachine _is_local_unit=false for bot",
							nil,
							"info"
						)
					end
				end
			end)
		end
	)

	for i = 1, #OWNER_GATED_EFFECT_TEMPLATE_PATHS do
		_hook_require_now(OWNER_GATED_EFFECT_TEMPLATE_PATHS[i], _install_effect_template_hook)
	end

	_hook_require_now("scripts/utilities/lag_compensation", function(LagCompensation)
		if not LagCompensation or rawget(LagCompensation, LAG_COMPENSATION_SENTINEL) == M then
			return
		end

		LagCompensation[LAG_COMPENSATION_SENTINEL] = M

		_mod:hook(LagCompensation, "rewind_miliseconds", function(func, is_server, is_local_unit, player)
			if is_server and not is_local_unit and not player:is_human_controlled() then
				if _debug_enabled() then
					_debug_log(
						"vfx_fix_lag_comp:" .. _unit_label(player.player_unit),
						0,
						"skipped lag compensation for bot marked non-local",
						nil,
						"info"
					)
				end
				return 0
			end

			return func(is_server, is_local_unit, player)
		end)
	end)
end

return M

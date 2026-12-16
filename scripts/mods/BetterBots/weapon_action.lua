-- Weapon action hooks: overheat bridge, vent translation, peril guard,
-- _may_fire() validation, ADS logging, and diagnostic weapon logging.
local DEFAULT_WARP_WEAPON_PERIL_THRESHOLD = 0.99
-- Inputs the critical-peril guard lets through on warp weapons. Wield and vent
-- shed peril; block and the melee sweep chain add none. Force sword block and
-- sweeps carry no peril-paying charge template (forcesword_p1_m2.lua:1106 block,
-- sweeps only stage forcesword_p1_m1_weapon_special_hit), and talent block/damage
-- conversion caps below 1 (block.lua:174, psyker_buff_templates.lua:1739).
-- Everything else (special_action, staff shots, charges) can pay peril and stays
-- blocked: a payment at 100% overloads (shared_overheat_and_warp_charge_functions.lua:11).
local PERIL_GUARD_EXEMPT_INPUTS = {
	wield = true,
	vent = true,
	block = true,
	block_release = true,
	start_attack = true,
	light_attack = true,
	heavy_attack = true,
}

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
local _fixed_time
local _perf
local _is_enabled
local _ranged_ads_policy
local _is_ads_policy_enabled
local _is_burst_fire_enabled
local _warp_weapon_peril_threshold
local _is_peril_talent_vent_enabled
local _peril_talent_vent_start
local _weapon_action_logging
local _weapon_action_shoot
local _weapon_action_voidblast
local _missing_shoot_extension_warned = {}
local _wrap_engine_field
local _wrap_fallback_warned = false

-- Overheat.slot_percentage is replaced outright instead of hooked, so DMF's
-- hooks_unload leaves our wrapper in place across a reload. The registry behind
-- this dep unwraps back to what we originally wrapped (#116).
local function _wrap(target, key, make_wrapper)
	if _wrap_engine_field then
		return _wrap_engine_field(target, key, make_wrapper)
	end

	if not _wrap_fallback_warned then
		_wrap_fallback_warned = true
		if _mod and _mod.warning then
			_mod:warning("BetterBots: weapon_action missing wrap_engine_field dep; reload safety disabled")
		end
	end

	local original = target[key]
	if original == nil then
		return nil
	end

	local wrapper = make_wrapper(original)
	if type(wrapper) == "function" then
		target[key] = wrapper
	end

	return original
end

local OVERHEAT_PATCH_SENTINEL = "__bb_overheat_slot_percentage_installed"
local SHOOT_ACTION_PATCH_SENTINEL = "__bb_weapon_action_bt_bot_shoot_action_installed"
local ACTION_INPUT_PATCH_SENTINEL = "__bb_weapon_action_input_installed"
local VISUAL_LOADOUT_PATCH_SENTINEL = "__bb_weapon_action_visual_loadout_installed"
local WEAPON_SYSTEM_PATCH_SENTINEL = "__bb_weapon_action_weapon_system_installed"
local _shoot_action_hooks_installed = false
local _missing_bt_bot_shoot_action_warned = false

local _voidblast_retarget_logged_scratchpads = setmetatable({}, { __mode = "k" })
local _bt_shoot_scratchpad_context = setmetatable({}, { __mode = "k" })

local M = {}

function M._stream_action_phase(template_name, action_input)
	return _weapon_action_logging._stream_action_phase(template_name, action_input)
end

function M.log_stream_action(bot_slot, template_name, action_input)
	return _weapon_action_logging.log_stream_action(bot_slot, template_name, action_input)
end

function M.weakspot_aim_selection_context(unit, weapon_template, scratchpad)
	return _weapon_action_logging.weakspot_aim_selection_context(unit, weapon_template, scratchpad)
end

function M.log_weakspot_aim_selection(unit, weapon_template, scratchpad)
	return _weapon_action_logging.log_weakspot_aim_selection(unit, weapon_template, scratchpad)
end

function M._normalize_bt_shoot_scratchpad(weapon_template, scratchpad)
	return _weapon_action_shoot.normalize_bt_shoot_scratchpad(weapon_template, scratchpad)
end

local ADS_REEVALUATE_INTERVAL_S = 0.5

-- #41: vanilla decides ADS only when the target changes (_update_aim calls
-- _set_new_aim_target only on a new target_enemy, bt_bot_shoot_action.lua:118-134
-- and :212-216). A horde enemy that walks into hip-fire range, or one the bot
-- keeps while it backs off, would keep the stale choice, so re-run the
-- (hooked) _should_aim on a short interval and switch through vanilla
-- _start_aiming/_stop_aiming.
function M._reevaluate_ads(self, unit, scratchpad, action_data, t)
	if not scratchpad or not scratchpad.ranged_ads_policy or not action_data then
		return
	end
	if _is_ads_policy_enabled and not _is_ads_policy_enabled() then
		return
	end

	local next_t = scratchpad.__bb_ads_reevaluate_t
	if next_t and t < next_t then
		return
	end
	scratchpad.__bb_ads_reevaluate_t = t + ADS_REEVALUATE_INTERVAL_S

	-- Never interrupt a charge or a queued shot; vanilla consumes them first.
	if scratchpad.charging_shot or scratchpad.fire_input_request_id or not scratchpad.target_unit then
		return
	end

	local wants_aim = self:_should_aim(t, scratchpad, action_data) and true or false
	if wants_aim == (scratchpad.aiming_shot and true or false) then
		return
	end

	if wants_aim then
		self:_start_aiming(t, scratchpad)
	else
		self:_stop_aiming(scratchpad)
	end

	if _debug_enabled() then
		local perception_component = scratchpad.perception_component
		local distance = perception_component and perception_component.target_enemy_distance
		local target_breed = scratchpad.target_breed
		local state = wants_aim and "ads" or "hipfire"
		_debug_log(
			"ads_reevaluated:" .. state .. ":" .. _unit_label(unit),
			t,
			"ADS re-evaluated on the same target (now="
				.. state
				.. ", target="
				.. tostring(target_breed and target_breed.name or "?")
				.. ", distance="
				.. (distance and string.format("%.2f", distance) or "?")
				.. ")"
		)
	end
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_fixed_time = deps.fixed_time
	_perf = deps.perf
	_wrap_engine_field = deps.wrap_engine_field
	_is_enabled = deps.is_enabled
	_ranged_ads_policy = deps.ranged_ads_policy
	_is_ads_policy_enabled = deps.is_ads_policy_enabled
	_is_burst_fire_enabled = deps.is_burst_fire_enabled
	_warp_weapon_peril_threshold = deps.warp_weapon_peril_threshold
		or function()
			return DEFAULT_WARP_WEAPON_PERIL_THRESHOLD
		end
	_is_peril_talent_vent_enabled = deps.is_peril_talent_vent_enabled
	_peril_talent_vent_start = deps.peril_talent_vent_start
	_weapon_action_logging = deps.weapon_action_logging
	assert(_weapon_action_logging, "BetterBots: weapon_action requires weapon_action_logging")
	_weapon_action_logging.init({
		mod = _mod,
		debug_log = _debug_log,
		unit_label = _unit_label,
		debug_enabled = _debug_enabled,
		fixed_time = _fixed_time,
		bot_slot_for_unit = deps.bot_slot_for_unit,
		ammo = deps.ammo,
		is_weakspot_aim_enabled = deps.is_weakspot_aim_enabled,
	})
	_weapon_action_shoot = deps.weapon_action_shoot
	assert(_weapon_action_shoot, "BetterBots: weapon_action requires weapon_action_shoot")
	_weapon_action_shoot.init({
		debug_log = _debug_log,
		unit_label = _unit_label,
		debug_enabled = _debug_enabled,
		fixed_time = _fixed_time,
	})
	_weapon_action_voidblast = deps.weapon_action_voidblast
	assert(_weapon_action_voidblast, "BetterBots: weapon_action requires weapon_action_voidblast")
	_weapon_action_voidblast.init({
		debug_log = _debug_log,
		unit_label = _unit_label,
		debug_enabled = _debug_enabled,
		fixed_time = _fixed_time,
		scratchpad_player_unit = _weapon_action_shoot.scratchpad_player_unit,
		current_weapon_action_template_name = _weapon_action_shoot.current_weapon_action_template_name,
		is_charged_fire_enabled = deps.is_voidblast_charged_fire_enabled,
		min_charge = deps.voidblast_min_charge,
		warp_weapon_peril_threshold = deps.warp_weapon_peril_threshold,
	})
	_missing_shoot_extension_warned = {}
	_missing_bt_bot_shoot_action_warned = false
	_shoot_action_hooks_installed = false
	_voidblast_retarget_logged_scratchpads = setmetatable({}, { __mode = "k" })
	_bt_shoot_scratchpad_context = setmetatable({}, { __mode = "k" })
end

-- #38: talents whose buffs lerp with warp_charge.current_percentage. Vanilla
-- vents from 50% down to 10% (bot_behavior_tree.lua:158-176), which keeps these
-- bonuses near their floor. psyker_talents.lua:1237 (damage), :1567 (toughness
-- damage reduction), :2264 (cleave), :2368 (rending); the buffs read
-- current_percentage each update (psyker_buff_templates.lua:1489-1508).
local PERIL_SCALING_TALENTS = {
	"psyker_damage_based_on_warp_charge",
	"psyker_warp_charge_reduces_toughness_damage_taken",
	"psyker_cleave_from_peril",
	"psyker_warp_attacks_rending",
}
local PERIL_TALENT_VENT_STOP_GAP = 0.25
local DEFAULT_PERIL_TALENT_VENT_START = 0.75

local function _peril_scaling_talent(unit)
	local talent_extension = ScriptUnit.has_extension(unit, "talent_system")
	local talents = talent_extension and talent_extension.talents and talent_extension:talents()
	if not talents then
		return nil
	end

	for i = 1, #PERIL_SCALING_TALENTS do
		local name = PERIL_SCALING_TALENTS[i]
		if talents[name] ~= nil then
			return name
		end
	end

	return nil
end

-- Raises the vent node's start and stop thresholds for psykers with a
-- peril-scaling talent. start_max (0.99) is untouched, so the overload guard
-- and the vent-at-critical-peril path still work. Returns start_min, stop.
function M.warp_vent_window(unit, start_min, stop, peril, is_running)
	if not _is_peril_talent_vent_enabled or not _is_peril_talent_vent_enabled() then
		return start_min, stop
	end

	local talent = _peril_scaling_talent(unit)
	if not talent then
		return start_min, stop
	end

	local vent_start = _peril_talent_vent_start and _peril_talent_vent_start() or DEFAULT_PERIL_TALENT_VENT_START
	local new_start = math.max(start_min, vent_start)
	local new_stop = math.max(stop, new_start - PERIL_TALENT_VENT_STOP_GAP)

	if not is_running and peril >= start_min and peril < new_start and _debug_enabled and _debug_enabled() then
		_debug_log(
			"peril_talent_vent_hold:" .. _unit_label(unit),
			_fixed_time(),
			string.format(
				"vent held for peril talent %s (peril=%.2f, vent_start=%.2f, vent_stop=%.2f)",
				talent,
				peril,
				new_start,
				new_stop
			)
		)
	end

	return new_start, new_stop
end

function M.dead_zone_ranged_fire_context(unit, action_input)
	return _weapon_action_logging.dead_zone_ranged_fire_context(unit, action_input)
end

function M.log_dead_zone_ranged_fire(unit, action_input)
	return _weapon_action_logging.log_dead_zone_ranged_fire(unit, action_input)
end

function M.register_hooks(deps)
	local should_lock_weapon_switch = deps.should_lock_weapon_switch
	local should_block_wield_input = deps.should_block_wield_input or should_lock_weapon_switch
	local should_block_weapon_action_input = deps.should_block_weapon_action_input
	local rewrite_weapon_action_input = deps.rewrite_weapon_action_input
	local observe_queued_weapon_action = deps.observe_queued_weapon_action
	local install_weakspot_aim = deps.install_weakspot_aim

	-- Overheat bridge (#30): warp weapons have no overheat_configuration,
	-- so slot_percentage returns 0 and the BT vent node never fires. Bridge
	-- warp_charge.current_percentage so should_vent_overheat triggers for peril.
	-- Also guards against plasma-style nested thresholds that crash vanilla.
	_hook_require_now("scripts/utilities/overheat", function(Overheat)
		if not Overheat or rawget(Overheat, OVERHEAT_PATCH_SENTINEL) == M then
			return
		end
		Overheat[OVERHEAT_PATCH_SENTINEL] = M

		-- Raw replacement, not a DMF hook: a reload leaves our old wrapper in
		-- place, so unwrap back to the function we originally wrapped (#116).
		_wrap(Overheat, "slot_percentage", function(orig_slot_percentage)
			return function(unit, slot_name, threshold_type)
				local vis_ext = ScriptUnit.has_extension(unit, "visual_loadout_system")
				if vis_ext then
					local cfg = Overheat.configuration(vis_ext, slot_name)
					if cfg and not cfg[threshold_type] then
						return 0
					end
					if not cfg then
						local ude = ScriptUnit.has_extension(unit, "unit_data_system")
						if ude then
							local tweaks = ude:read_component("weapon_tweak_templates")
							if tweaks and tweaks.warp_charge_template_name ~= "none" then
								local warp = ude:read_component("warp_charge")
								if warp then
									return warp.current_percentage
								end
							end
						end
					end
				end
				return orig_slot_percentage(unit, slot_name, threshold_type)
			end
		end)
	end)

	-- Shoot-action hooks: weakspot handoff, scratchpad cleanup, close-range ADS
	-- policy, and the _may_fire() validation fix.
	local _ads_logged_scratchpads = setmetatable({}, { __mode = "k" })
	_hook_require_now(
		"scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_shoot_action",
		function(BtBotShootAction)
			if not BtBotShootAction then
				if not _missing_bt_bot_shoot_action_warned and _mod and _mod.warning then
					_missing_bt_bot_shoot_action_warned = true
					_mod:warning("BetterBots: bt_bot_shoot_action hook_require resolved nil")
				end
				return
			end
			if _shoot_action_hooks_installed or rawget(BtBotShootAction, SHOOT_ACTION_PATCH_SENTINEL) == M then
				return
			end
			_shoot_action_hooks_installed = true
			BtBotShootAction[SHOOT_ACTION_PATCH_SENTINEL] = M

			local PlayerUnitVisualLoadout =
				require("scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout")
			local _close_range_ads_logged_scratchpads = setmetatable({}, { __mode = "k" })

			if install_weakspot_aim then
				install_weakspot_aim(BtBotShootAction)
			end

			_mod:hook_safe(BtBotShootAction, "enter", function(_self, unit, _breed, _blackboard, scratchpad)
				if _is_enabled and not _is_enabled() then
					return
				end

				if scratchpad then
					-- This is a post-hook, so the first _set_new_aim_target call inside
					-- vanilla enter cannot rely on __bb_weakspot_self_unit functionally.
					-- Today the field is only used for weakspot logging context.
					scratchpad.__bb_weakspot_self_unit = unit
				end

				local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
				local visual_loadout_extension = ScriptUnit.has_extension(unit, "visual_loadout_system")
				if not unit_data_extension or not visual_loadout_extension then
					local unit_key = _unit_label(unit)
					if _debug_enabled() then
						_debug_log(
							"shoot_scratchpad_missing_ext:" .. unit_key,
							_fixed_time(),
							"shoot scratchpad normalization skipped: missing unit_data_system or visual_loadout_system"
						)
					end
					if not _missing_shoot_extension_warned[unit_key] and _mod and _mod.warning then
						_missing_shoot_extension_warned[unit_key] = true
						_mod:warning(
							"BetterBots: shoot scratchpad normalization skipped for "
								.. unit_key
								.. " because unit_data_system or visual_loadout_system is missing"
						)
					end
					return
				end

				local inventory_component = unit_data_extension:read_component("inventory")
				local weapon_template =
					PlayerUnitVisualLoadout.wielded_weapon_template(visual_loadout_extension, inventory_component)
				if M._normalize_bt_shoot_scratchpad(weapon_template, scratchpad) and _debug_enabled() then
					_debug_log(
						"shoot_scratchpad_normalized:" .. _unit_label(unit),
						_fixed_time(),
						"normalized shoot scratchpad inputs (fire="
							.. tostring(scratchpad.fire_action_input)
							.. ", aim_fire="
							.. tostring(scratchpad.aim_fire_action_input)
							.. ", aim="
							.. tostring(scratchpad.aim_action_input)
							.. ", unaim="
							.. tostring(scratchpad.unaim_action_input)
							.. ")"
					)
				end

				scratchpad.ranged_ads_policy = _ranged_ads_policy and _ranged_ads_policy(weapon_template) or nil
				scratchpad.__bb_ads_reevaluate_t = nil
				M.log_weakspot_aim_selection(unit, weapon_template, scratchpad)
			end)

			_mod:hook(BtBotShootAction, "_update_aim", function(func, self, unit, scratchpad, action_data, dt, t)
				if _is_enabled and not _is_enabled() then
					return func(self, unit, scratchpad, action_data, dt, t)
				end

				_weapon_action_voidblast.update_charge_cycle(scratchpad, t)
				local perception_component = scratchpad and scratchpad.perception_component or nil
				local locked_target = scratchpad
						and scratchpad.__bb_voidblast_anchor
						and scratchpad.__bb_voidblast_anchor.target_unit
					or nil
				local anchor_state, anchor_reason
				if _weapon_action_voidblast.should_lock_anchor(scratchpad) and locked_target then
					anchor_state, anchor_reason =
						_weapon_action_voidblast.resolve_anchor_state(self, unit, scratchpad, locked_target)
					if anchor_reason then
						_weapon_action_voidblast.log_fallback(scratchpad, unit, locked_target, anchor_reason)
					end
				end

				if not anchor_state then
					locked_target = nil
				end

				local should_lock = _weapon_action_voidblast.should_lock_anchor(scratchpad)
					and perception_component
					and locked_target
				local locked_perception_component = should_lock and perception_component or nil
				local original_target = locked_perception_component and locked_perception_component.target_enemy or nil

				_bt_shoot_scratchpad_context[unit] = scratchpad
				if locked_perception_component and original_target ~= locked_target then
					if
						_debug_enabled
						and _debug_enabled()
						and not _voidblast_retarget_logged_scratchpads[scratchpad]
					then
						_voidblast_retarget_logged_scratchpads[scratchpad] = true
						_debug_log(
							"voidblast_retarget:"
								.. _unit_label(_weapon_action_shoot.scratchpad_player_unit(scratchpad)),
							_fixed_time(),
							"voidblast anchor held through retarget (from="
								.. _unit_label(original_target)
								.. ", to="
								.. _unit_label(locked_target)
								.. ")"
						)
					end

					locked_perception_component.target_enemy = locked_target
				end

				local ok, done, evaluate = pcall(func, self, unit, scratchpad, action_data, dt, t)
				_bt_shoot_scratchpad_context[unit] = nil
				if scratchpad then
					scratchpad.__bb_voidblast_anchor_suppressed = nil
				end
				if ok and not done then
					M._reevaluate_ads(self, unit, scratchpad, action_data, t)
				end

				if locked_perception_component and original_target ~= locked_target then
					locked_perception_component.target_enemy = original_target
				end

				if not ok then
					if _debug_enabled and _debug_enabled() then
						local scratchpad_unit = _weapon_action_shoot.scratchpad_player_unit(scratchpad) or unit
						_debug_log(
							"voidblast_retarget_restore_error:" .. _unit_label(scratchpad_unit),
							t,
							"restored Voidblast locked target after vanilla _update_aim error"
								.. " (bot="
								.. _unit_label(scratchpad_unit)
								.. ", target="
								.. _unit_label(original_target)
								.. ")",
							nil,
							"info"
						)
					end
					error(done, 0)
				end

				return done, evaluate
			end)

			_mod:hook(
				BtBotShootAction,
				"_wanted_aim_rotation",
				function(
					func,
					self,
					self_unit,
					target_unit,
					target_breed,
					current_position,
					projectile_template,
					aim_at_node
				)
					if _is_enabled and not _is_enabled() then
						return func(
							self,
							self_unit,
							target_unit,
							target_breed,
							current_position,
							projectile_template,
							aim_at_node
						)
					end

					local scratchpad = _bt_shoot_scratchpad_context[self_unit]
					local state, state_reason =
						_weapon_action_voidblast.resolve_anchor_state(self, self_unit, scratchpad, target_unit)
					if not state then
						if state_reason then
							_weapon_action_voidblast.log_fallback(scratchpad, self_unit, target_unit, state_reason)
						end
						return func(
							self,
							self_unit,
							target_unit,
							target_breed,
							current_position,
							projectile_template,
							aim_at_node
						)
					end

					local wanted_rotation, rotation_reason =
						_weapon_action_voidblast.aim_rotation(current_position, state.position)
					if not wanted_rotation then
						if rotation_reason then
							_weapon_action_voidblast.log_fallback(scratchpad, self_unit, target_unit, rotation_reason)
						end
						return func(
							self,
							self_unit,
							target_unit,
							target_breed,
							current_position,
							projectile_template,
							aim_at_node
						)
					end

					return wanted_rotation, state.position
				end
			)

			_mod:hook(BtBotShootAction, "_should_aim", function(func, self, t, scratchpad, action_data)
				if _is_enabled and not _is_enabled() then
					return func(self, t, scratchpad, action_data)
				end

				local should_aim = func(self, t, scratchpad, action_data)
				if not should_aim then
					return false
				end

				local policy = scratchpad and scratchpad.ranged_ads_policy
				local perception_component = scratchpad and scratchpad.perception_component or nil
				local target_enemy_distance = perception_component and perception_component.target_enemy_distance or nil
				local target_enemy_distance_sq = target_enemy_distance and target_enemy_distance * target_enemy_distance
					or nil
				local hipfire_reason = (not _is_ads_policy_enabled or _is_ads_policy_enabled())
					and _weapon_action_shoot.ads_hipfire_reason(
						policy,
						scratchpad and scratchpad.target_breed,
						target_enemy_distance_sq,
						scratchpad and scratchpad.__bb_ads_hipfire
					)
				if scratchpad then
					scratchpad.__bb_ads_hipfire = hipfire_reason and true or nil
				end

				if not hipfire_reason then
					local suppress, template_name = _weapon_action_shoot.should_suppress_stale_shoot_action(
						scratchpad,
						scratchpad and scratchpad.aim_action_input
					)
					if suppress then
						_weapon_action_shoot.log_stale_shoot_action(
							scratchpad,
							"aim",
							scratchpad and scratchpad.aim_action_input,
							template_name
						)
						return false
					end
					return should_aim
				end

				if _debug_enabled() then
					local target_unit = scratchpad.target_unit
					local logged = _close_range_ads_logged_scratchpads[scratchpad]
					if logged ~= target_unit then
						_close_range_ads_logged_scratchpads[scratchpad] = target_unit
						local bot_unit = _weapon_action_shoot.scratchpad_player_unit(scratchpad)
						local target_breed = scratchpad.target_breed
						_debug_log(
							"ads_hipfire:" .. hipfire_reason .. ":" .. _unit_label(bot_unit),
							_fixed_time(),
							"hipfire instead of ADS (reason="
								.. hipfire_reason
								.. ", family="
								.. tostring(policy.family or "?")
								.. ", target="
								.. tostring(target_breed and target_breed.name or "?")
								.. ", distance="
								.. string.format("%.2f", target_enemy_distance)
								.. ")"
						)
					end
				end

				return false
			end)

			_mod:hook(BtBotShootAction, "_start_aiming", function(func, self, t, scratchpad)
				if _is_enabled and not _is_enabled() then
					return func(self, t, scratchpad)
				end

				local suppress, template_name = _weapon_action_shoot.should_suppress_stale_shoot_action(
					scratchpad,
					scratchpad and scratchpad.aim_action_input
				)
				if suppress then
					if scratchpad then
						scratchpad.aiming_shot = false
						scratchpad.aim_done_t = 0
					end
					_weapon_action_shoot.log_stale_shoot_action(
						scratchpad,
						"aim",
						scratchpad and scratchpad.aim_action_input,
						template_name
					)
					return nil
				end

				local result = func(self, t, scratchpad)
				if scratchpad and not _ads_logged_scratchpads[scratchpad] then
					_ads_logged_scratchpads[scratchpad] = true
					if _debug_enabled() then
						local gestalt = scratchpad.ranged_gestalt or "?"
						_debug_log(
							"ads_confirmed:" .. tostring(gestalt),
							_fixed_time(),
							"bot ADS confirmed (ranged_gestalt=" .. tostring(gestalt) .. ")"
						)
					end
				end
				return result
			end)

			_mod:hook(BtBotShootAction, "_stop_aiming", function(func, self, scratchpad)
				if _is_enabled and not _is_enabled() then
					return func(self, scratchpad)
				end

				local suppress, template_name = _weapon_action_shoot.should_suppress_stale_shoot_unaim(scratchpad)
				if suppress then
					if scratchpad and scratchpad.aiming_shot then
						scratchpad.aiming_shot = false
						scratchpad.aim_done_t = 0
					end
					_weapon_action_shoot.log_stale_shoot_action(
						scratchpad,
						"unaim",
						scratchpad and scratchpad.unaim_action_input,
						template_name
					)
					return nil
				end

				return func(self, scratchpad)
			end)

			-- #43: vanilla _may_fire() validates fire_action_input even though
			-- _fire() dispatches aim_fire_action_input while aiming. Swap only
			-- for this validation call so ADS/charge weapons validate the input
			-- they will actually queue.
			local _may_fire_logged = setmetatable({}, { __mode = "k" })
			_mod:hook(BtBotShootAction, "_may_fire", function(func, self, unit, scratchpad, range_squared, t)
				if _is_enabled and not _is_enabled() then
					return func(self, unit, scratchpad, range_squared, t)
				end
				if _weapon_action_voidblast.should_hold_charge(scratchpad) then
					return false
				end
				local perf_t0 = _perf and _perf.begin()
				local forced_fire_action_input = _weapon_action_voidblast.forced_fire_input(scratchpad)
				if not scratchpad or not forced_fire_action_input then
					local burst_enabled = scratchpad
						and scratchpad.ranged_ads_policy
						and scratchpad.ranged_ads_policy.burst
						and (not _is_burst_fire_enabled or _is_burst_fire_enabled())
					if burst_enabled and _weapon_action_shoot.burst_paused(scratchpad, t) then
						if perf_t0 then
							_perf.finish("weapon_action.may_fire", perf_t0)
						end
						return false
					end
					local result = func(self, unit, scratchpad, range_squared, t)
					if not result then
						_weapon_action_shoot.log_plasma_may_fire_block(scratchpad, range_squared, t)
					elseif burst_enabled and _weapon_action_shoot.burst_should_pause(scratchpad, range_squared, t) then
						result = false
						if _debug_enabled() then
							local bot_unit = _weapon_action_shoot.scratchpad_player_unit(scratchpad) or unit
							local target_breed = scratchpad.target_breed
							_debug_log(
								"burst_pause:" .. _unit_label(bot_unit),
								t,
								"burst pause started (family="
									.. tostring(scratchpad.ranged_ads_policy.family)
									.. ", target="
									.. tostring(target_breed and target_breed.name or "?")
									.. ", distance="
									.. string.format("%.1f", math.sqrt(range_squared))
									.. ")"
							)
						end
					end
					if perf_t0 then
						_perf.finish("weapon_action.may_fire", perf_t0)
					end
					return result
				end

				if not _may_fire_logged[scratchpad] and _debug_enabled() then
					_may_fire_logged[scratchpad] = true
					_debug_log(
						"may_fire_swap:" .. tostring(forced_fire_action_input),
						_fixed_time(),
						"_may_fire swap: fire="
							.. tostring(scratchpad.fire_action_input)
							.. " -> aim_fire="
							.. tostring(forced_fire_action_input)
					)
				end

				local fire_action_input = scratchpad.fire_action_input
				scratchpad.fire_action_input = forced_fire_action_input

				-- Restore the swap even when vanilla _may_fire raises; a
				-- stranded forced input would corrupt every later fire.
				local call_ok, may_fire = pcall(func, self, unit, scratchpad, range_squared, t)

				scratchpad.fire_action_input = fire_action_input
				if not call_ok then
					error(may_fire, 0)
				end
				if not may_fire then
					_weapon_action_shoot.log_plasma_may_fire_block(scratchpad, range_squared, t)
				end
				if perf_t0 then
					_perf.finish("weapon_action.may_fire", perf_t0)
				end

				return may_fire
			end)

			local _voidblast_fire_override_logged = setmetatable({}, { __mode = "k" })
			_mod:hook(BtBotShootAction, "_fire", function(func, self, scratchpad, action_data, bot_unit_input, t)
				if _is_enabled and not _is_enabled() then
					return func(self, scratchpad, action_data, bot_unit_input, t)
				end

				if not _weapon_action_voidblast.should_force_charged_fire(scratchpad) then
					return func(self, scratchpad, action_data, bot_unit_input, t)
				end

				local charged_fire_input = _weapon_action_voidblast.forced_fire_input(scratchpad)
				local aiming_shot = scratchpad.aiming_shot
				local aim_fire_action_input = scratchpad.aim_fire_action_input
				scratchpad.aiming_shot = true
				scratchpad.aim_fire_action_input = charged_fire_input

				if not _voidblast_fire_override_logged[scratchpad] and _debug_enabled() then
					_voidblast_fire_override_logged[scratchpad] = true
					_debug_log(
						"voidblast_fire_override:"
							.. _unit_label(_weapon_action_shoot.scratchpad_player_unit(scratchpad)),
						_fixed_time(),
						"voidblast charged fire override (fire="
							.. tostring(scratchpad.fire_action_input)
							.. " -> charged_fire="
							.. tostring(charged_fire_input)
							.. ")"
					)
				end

				local ok, result_a, result_b, result_c, result_d =
					pcall(func, self, scratchpad, action_data, bot_unit_input, t)
				scratchpad.aim_fire_action_input = aim_fire_action_input
				scratchpad.aiming_shot = aiming_shot

				if not ok then
					error(result_a, 0)
				end

				return result_a, result_b, result_c, result_d
			end)
		end
	)

	-- bot_queue_action_input: wield lock, vent translation, peril guard,
	-- and diagnostic weapon logging.
	_hook_require_now(
		"scripts/extension_systems/action_input/player_unit_action_input_extension",
		function(PlayerUnitActionInputExtension)
			if
				not PlayerUnitActionInputExtension
				or rawget(PlayerUnitActionInputExtension, ACTION_INPUT_PATCH_SENTINEL) == M
			then
				return
			end

			PlayerUnitActionInputExtension[ACTION_INPUT_PATCH_SENTINEL] = M

			_mod:hook_safe(PlayerUnitActionInputExtension, "extensions_ready", function(self, _world, unit)
				self._betterbots_player_unit = unit
			end)

			_mod:hook(
				PlayerUnitActionInputExtension,
				"bot_queue_action_input",
				function(func, self, id, action_input, raw_input)
					if _is_enabled and not _is_enabled() then
						return func(self, id, action_input, raw_input)
					end
					local perf_t0 = _perf and _perf.begin()
					local unit = self._betterbots_player_unit
					local original_action_input = action_input
					if unit and id == "weapon_action" and action_input == "wield" then
						local should_block, ability_name = should_block_wield_input(unit, raw_input)
						if should_block then
							if _debug_enabled() then
								local fixed_t = _fixed_time()
								local _, _, lock_reason = should_lock_weapon_switch(unit)
								_debug_log(
									"lock_wield:" .. tostring(ability_name) .. ":" .. _unit_label(unit),
									fixed_t,
									"blocked weapon switch while keeping "
										.. tostring(ability_name)
										.. " "
										.. tostring(lock_reason or "sequence")
										.. " (raw_input="
										.. tostring(raw_input)
										.. ")"
								)
							end
							if perf_t0 then
								_perf.finish("weapon_action.bot_queue_action_input", perf_t0)
							end
							return nil
						end
					end

					if unit and id == "weapon_action" and rewrite_weapon_action_input then
						local rewritten_action_input, rewritten_raw_input =
							rewrite_weapon_action_input(unit, action_input, raw_input)
						action_input = rewritten_action_input or action_input
						if rewritten_raw_input ~= nil then
							raw_input = rewritten_raw_input
						end
					end

					if unit and id == "weapon_action" and (action_input == "zoom" or action_input == "unzoom") then
						local template_name = _weapon_action_shoot.current_weapon_action_template_name(unit)
						if
							template_name
							and not _weapon_action_shoot.accepts_weapon_action_input(self, template_name, action_input)
						then
							if _debug_enabled() then
								_debug_log(
									"drop_unsupported_weapon_action:"
										.. tostring(template_name)
										.. ":"
										.. tostring(action_input),
									_fixed_time(),
									"dropped unsupported queued weapon action "
										.. tostring(action_input)
										.. " for "
										.. tostring(template_name)
								)
							end
							if perf_t0 then
								_perf.finish("weapon_action.bot_queue_action_input", perf_t0)
							end
							return nil
						end
					end

					if
						unit
						and id == "weapon_action"
						and action_input ~= "wield"
						and should_block_weapon_action_input
					then
						local should_block, ability_name, block_reason =
							should_block_weapon_action_input(unit, action_input)
						if should_block then
							if _debug_enabled() then
								local fixed_t = _fixed_time()
								_debug_log(
									"lock_weapon_action:"
										.. tostring(ability_name)
										.. ":"
										.. tostring(action_input)
										.. ":"
										.. _unit_label(unit),
									fixed_t,
									"blocked foreign weapon action "
										.. tostring(action_input)
										.. " while keeping "
										.. tostring(ability_name)
										.. " "
										.. tostring(block_reason or "sequence")
								)
							end
							if perf_t0 then
								_perf.finish("weapon_action.bot_queue_action_input", perf_t0)
							end
							return nil
						end
					end

					-- BtBotReloadAction queues "reload" but warp weapons have
					-- "vent" not "reload". Translate before the peril guard so
					-- venting is not blocked at critical peril.
					if unit and id == "weapon_action" and action_input == "reload" then
						local ude = ScriptUnit.has_extension(unit, "unit_data_system")
						if ude then
							local tweaks = ude:read_component("weapon_tweak_templates")
							if tweaks and tweaks.warp_charge_template_name ~= "none" then
								if _debug_enabled() then
									local warp = ude:read_component("warp_charge")
									local peril = warp and warp.current_percentage
									_debug_log(
										"vent_translate:" .. _unit_label(unit),
										_fixed_time(),
										"translated reload -> vent (warp weapon, bot="
											.. _unit_label(unit)
											.. ", peril="
											.. (peril and string.format("%.0f%%", peril * 100) or "?")
											.. ")"
									)
								end
								action_input = "vent"
							end
						end
					end

					-- BtBotReloadAction.run re-queues the hard-coded "reload" input every
					-- time the previous request is consumed (bt_bot_reload_action.lua:21-26).
					-- shotpistol_shield_p1_m1 has no "reload" input, only reload_pressed
					-- (shotpistol_shield_p1_m1.lua:111-120, action_reload start_input :921),
					-- so the parser drops the request and logs every frame
					-- (action_input_parser.lua:740-743) and the bot never reloads.
					if unit and id == "weapon_action" and action_input == "reload" then
						local template_name = _weapon_action_shoot.current_weapon_action_template_name(unit)
						if
							template_name
							and not _weapon_action_shoot.accepts_weapon_action_input(self, template_name, "reload")
							and _weapon_action_shoot.accepts_weapon_action_input(self, template_name, "reload_pressed")
						then
							if _debug_enabled() then
								_debug_log(
									"reload_translate:" .. tostring(template_name) .. ":" .. _unit_label(unit),
									_fixed_time(),
									"translated reload -> reload_pressed (template="
										.. tostring(template_name)
										.. ", bot="
										.. _unit_label(unit)
										.. ")"
								)
							end
							action_input = "reload_pressed"
						end
					end

					if unit and id == "weapon_action" and not PERIL_GUARD_EXEMPT_INPUTS[action_input] then
						local ude = ScriptUnit.has_extension(unit, "unit_data_system")
						if ude then
							local warp = ude:read_component("warp_charge")
							local peril_threshold = _warp_weapon_peril_threshold and _warp_weapon_peril_threshold()
								or DEFAULT_WARP_WEAPON_PERIL_THRESHOLD
							if warp and warp.current_percentage >= peril_threshold then
								local tweaks = ude:read_component("weapon_tweak_templates")
								local is_warp_weapon = tweaks and tweaks.warp_charge_template_name ~= "none"
								-- An active BetterBots blitz sequence has already filtered this input
								-- through should_block_weapon_action_input above, so it is the
								-- sequence's own input. Brain Burst (psyker_smite.lua:651 sets
								-- warp_charge_template) runs its own peril gate in the stage machine;
								-- dropping its inputs here strands the bot in the blitz slot. Item
								-- sequences hold non-warp templates and never reach this branch.
								if is_warp_weapon and should_block_wield_input and should_block_wield_input(unit) then
									if _debug_enabled() then
										_debug_log(
											"peril_block_sequence_bypass:"
												.. tostring(action_input)
												.. ":"
												.. _unit_label(unit),
											_fixed_time(),
											"passed sequence input "
												.. tostring(action_input)
												.. " above peril threshold (peril="
												.. string.format("%.0f%%", warp.current_percentage * 100)
												.. ")"
										)
									end
								elseif is_warp_weapon then
									if _debug_enabled() then
										_debug_log(
											"peril_block:" .. tostring(action_input) .. ":" .. _unit_label(unit),
											_fixed_time(),
											"blocked "
												.. tostring(action_input)
												.. " for "
												.. _unit_label(unit)
												.. " (peril="
												.. string.format("%.0f%%", warp.current_percentage * 100)
												.. ", warp weapon)"
										)
									end
									if perf_t0 then
										_perf.finish("weapon_action.bot_queue_action_input", perf_t0)
									end
									return nil
								end
							end
						end
					end

					-- Log bot weapon actions (except wield) with bot/template tags
					-- so charged inputs can be attributed to the correct bot and
					-- staff family. One-shot per unique combo.
					if id == "weapon_action" and action_input ~= "wield" and _debug_enabled() then
						_weapon_action_logging.log_bot_weapon_action(unit, action_input, raw_input)
					end

					local result = func(self, id, action_input, raw_input)
					if result ~= nil and id == "weapon_action" and unit then
						if observe_queued_weapon_action then
							observe_queued_weapon_action(unit, action_input, original_action_input)
						end
					end
					if result ~= nil and id == "weapon_action" and unit and _debug_enabled() then
						local bot_slot, _, weapon_template_name = _weapon_action_logging.weapon_log_context(unit)
						M.log_stream_action(bot_slot, weapon_template_name, action_input)
					end
					if perf_t0 then
						_perf.finish("weapon_action.bot_queue_action_input", perf_t0)
					end
					return result
				end
			)
		end
	)

	-- Wield slot redirect: keep combat ability slot wielded during item fallback.
	_hook_require_now(
		"scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout",
		function(PlayerUnitVisualLoadout)
			if not PlayerUnitVisualLoadout or rawget(PlayerUnitVisualLoadout, VISUAL_LOADOUT_PATCH_SENTINEL) == M then
				return
			end

			PlayerUnitVisualLoadout[VISUAL_LOADOUT_PATCH_SENTINEL] = M

			_mod:hook(
				PlayerUnitVisualLoadout,
				"wield_slot",
				function(func, slot_to_wield, player_unit, t, skip_wield_action)
					if _is_enabled and not _is_enabled() then
						return func(slot_to_wield, player_unit, t, skip_wield_action)
					end
					local perf_t0 = _perf and _perf.begin()
					local should_lock, ability_name, lock_reason, slot_to_keep = should_lock_weapon_switch(player_unit)
					if should_lock then
						-- Disruptive character states (catapulted, ledge, disabled)
						-- explicitly wield slot_unarmed before emitting their animation
						-- events. That engine transition must override any BetterBots
						-- item/grenade lock or the event hits the wrong state machine.
						if slot_to_wield == "slot_unarmed" then
							if _debug_enabled() then
								_debug_log(
									"lock_wield_unarmed:" .. tostring(ability_name) .. ":" .. _unit_label(player_unit),
									_fixed_time(),
									"released weapon lock for forced slot_unarmed during " .. tostring(ability_name)
								)
							end
							local result = func(slot_to_wield, player_unit, t, skip_wield_action)
							if perf_t0 then
								_perf.finish("weapon_action.wield_slot", perf_t0)
							end
							return result
						end

						slot_to_keep = slot_to_keep or "slot_combat_ability"
						if slot_to_wield ~= slot_to_keep then
							if _debug_enabled() then
								local fixed_t = _fixed_time()
								_debug_log(
									"lock_wield_direct:" .. tostring(ability_name),
									fixed_t,
									"redirected wield_slot("
										.. tostring(slot_to_wield)
										.. ") -> "
										.. tostring(slot_to_keep)
										.. " while keeping "
										.. tostring(ability_name)
										.. " "
										.. tostring(lock_reason)
								)
							end
							local result = func(slot_to_keep, player_unit, t, skip_wield_action)
							if perf_t0 then
								_perf.finish("weapon_action.wield_slot", perf_t0)
							end
							return result
						end
					end

					local result = func(slot_to_wield, player_unit, t, skip_wield_action)
					if perf_t0 then
						_perf.finish("weapon_action.wield_slot", perf_t0)
					end
					return result
				end
			)
		end
	)

	-- WeaponSystem.queue_perils_of_the_warp_elite_kills_achievement calls
	-- player:account_id() unconditionally; bot-backed player objects can return nil.
	_hook_require_now("scripts/extension_systems/weapon/weapon_system", function(WeaponSystem)
		if not WeaponSystem or rawget(WeaponSystem, WEAPON_SYSTEM_PATCH_SENTINEL) == M then
			return
		end

		WeaponSystem[WEAPON_SYSTEM_PATCH_SENTINEL] = M

		_mod:hook(
			WeaponSystem,
			"queue_perils_of_the_warp_elite_kills_achievement",
			function(func, self, player, explosion_queue_index)
				local account_id = nil
				if player and type(player.account_id) == "function" then
					account_id = player:account_id()
				end

				if account_id == nil then
					_debug_log(
						"skip_perils_nil_account",
						_fixed_time(),
						"skipped perils achievement queue with nil account_id"
					)
					return nil
				end

				return func(self, player, explosion_queue_index)
			end
		)
	end)
end

return M

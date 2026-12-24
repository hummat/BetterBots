local mod = get_mod("BetterBots")
-- DMF passes every log message through string.format and drops it with a
-- "(logging) string.format" error when that fails (dmf logging.lua safe_format).
-- BetterBots builds its messages by concatenation, so a lone message is text, not a
-- format string. A hot reload that keeps the mod object wraps the wrapper, which passes
-- the ("%s", message) pair straight through.
for _, method_name in ipairs({ "echo", "warning", "error", "info", "notify" }) do
	local dmf_method = mod[method_name]
	if dmf_method then
		mod[method_name] = function(self, message, ...)
			if select("#", ...) == 0 then
				return dmf_method(self, "%s", message)
			end

			return dmf_method(self, message, ...)
		end
	end
end
local FixedFrame = require("scripts/utilities/fixed_frame")
local ArmorSettings = require("scripts/settings/damage/armor_settings")
local LogLevels = mod:io_dofile("BetterBots/scripts/mods/BetterBots/log_levels")
local SharedRules = mod:io_dofile("BetterBots/scripts/mods/BetterBots/shared_rules")
local CombatAbilityIdentity = mod:io_dofile("BetterBots/scripts/mods/BetterBots/combat_ability_identity")
assert(CombatAbilityIdentity, "BetterBots: failed to load combat_ability_identity module")
local BotTargeting = mod:io_dofile("BetterBots/scripts/mods/BetterBots/bot_targeting")
local TeamCooldown = mod:io_dofile("BetterBots/scripts/mods/BetterBots/team_cooldown")
local DEBUG_SETTING_ID = "enable_debug_logs"
local DEBUG_LOG_INTERVAL_S = 2
local DEBUG_SKIP_RELIC_LOG_INTERVAL_S = 20
local EVENT_LOG_SETTING_ID = "enable_event_log"
-- Release version, stamped on mission records. scripts/release.sh refuses a tag
-- that does not match it.
local MOD_VERSION = "2.2.0"
-- /bb_log. Set up before the other modules load, so it records their warnings and errors.
local LogReport = mod:io_dofile("BetterBots/scripts/mods/BetterBots/log_report")
local _log_report
do
	local app_settings = rawget(_G, "APPLICATION_SETTINGS")
	local mods_global = rawget(_G, "Mods")
	local os_lib = mods_global and mods_global.lua and mods_global.lua.os
	local appdata = os_lib and os_lib.getenv and os_lib.getenv("APPDATA")
	_log_report = LogReport.new({
		name = "BetterBots",
		tags = { "[BetterBots]" },
		versions = {
			"BetterBots " .. MOD_VERSION,
			"Darktide " .. tostring(app_settings and app_settings.game_version),
		},
		state_path = appdata and appdata .. "/Fatshark/Darktide/betterbots_last_log",
	})
	_log_report:watch(mod)
end
local META_PATCH_VERSION = "2026-11-11-tier2-v4"
local CONDITIONS_PATCH_VERSION = "2026-11-11-conditions-v5"
local _last_debug_log_t_by_key = {}
local _patched_bt_bot_conditions = setmetatable({}, { __mode = "k" })
local _patched_bt_conditions = setmetatable({}, { __mode = "k" })
local _fallback_state_by_unit = setmetatable({}, { __mode = "k" })
local _last_charge_event_by_unit = setmetatable({}, { __mode = "k" })
local _grenade_state_by_unit = setmetatable({}, { __mode = "k" })
local _last_grenade_charge_event_by_unit = setmetatable({}, { __mode = "k" })
local _pocketable_state_by_unit = setmetatable({}, { __mode = "k" })
local _fallback_queue_dumped_by_key = {}
local _decision_context_cache_by_unit = setmetatable({}, { __mode = "k" })
local _resolve_decision_cache_by_unit = setmetatable({}, { __mode = "k" })
local _resolve_decision_cache_hits_logged_by_unit = setmetatable({}, { __mode = "k" })
local _suppression_cache_by_unit = setmetatable({}, { __mode = "k" })
local _session_start_state = { emitted = false }
local _fixed_time_bootstrap_unavailable_logged = false
local _SNAPSHOT_INTERVAL_S = 30
local _last_snapshot_t_by_unit = setmetatable({}, { __mode = "k" })
local _super_armor_breed_flag_by_name = {}
local _log_level = 0
local _bot_settings
local PERF_SETTING_ID = "enable_perf_timing"
local Settings
local Sprint
local TIMING_SETTING_IDS = {
	human_timing_profile = true,
	human_timing_reaction_min = true,
	human_timing_reaction_max = true,
	human_timing_defensive_jitter_min_ms = true,
	human_timing_defensive_jitter_max_ms = true,
	human_timing_opportunistic_jitter_min_ms = true,
	human_timing_opportunistic_jitter_max_ms = true,
	adapt_player_skill_mode = true,
}

-- ADS fix (#35): T5/T6 bot profiles lack bot_gestalts, causing fallback to
-- "none" gestalt which disables aim-down-sights. Inject safe defaults.
local DEFAULT_RANGED_GESTALT = "killshot"
local DEFAULT_MELEE_GESTALT = "linesman"

local function _persistent_weak_table(id)
	local state = mod.persistent_table and mod:persistent_table(id, {}) or {}

	return setmetatable(state, { __mode = "k" })
end

local _patched_ability_templates = _persistent_weak_table("bb_patched_ability_templates")
local _patched_weapon_templates = _persistent_weak_table("bb_patched_weapon_templates")
local _patched_weapon_templates_ranged = _persistent_weak_table("bb_patched_weapon_templates_ranged")
local _gestalt_injected_units = setmetatable({}, { __mode = "k" })

-- Hook-install guard identity (#116). DMF's hooks_unload restores every engine
-- method and drops all mod hooks on Ctrl+Shift+R, then every mod re-executes.
-- Engine class tables survive that, so install sentinels store this per-load
-- table instead of `true`: an in-load hook_require replay still dedupes, while
-- a reload reinstalls. Modules use their own module table for the same purpose.
local LOAD_TOKEN = {}

-- Patches applied by raw field replacement are *not* restored by DMF, so on a
-- reload the live field still holds the previous load's wrapper and wrapping it
-- again would chain wrappers (#116). Remember what each BetterBots wrapper
-- wraps, so the next load can unwrap back to the value we found originally.
-- Anything we did not install is taken as-is: another mod may legitimately own
-- the field now, and its wrapper must stay in the chain.
local _bb_engine_wrappers = _persistent_weak_table("bb_engine_wrappers")

-- Snapshot of plain (non-function) engine values we overwrite, for modules that
-- restore rather than wrap.
local _pristine_engine_values = _persistent_weak_table("bb_pristine_engine_values")

local function _pristine_engine_value(target, key)
	if type(target) ~= "table" then
		return nil
	end

	local captured = _pristine_engine_values[target]
	if not captured then
		captured = {}
		_pristine_engine_values[target] = captured
	end

	if captured[key] == nil then
		captured[key] = target[key]
	end

	return captured[key]
end

-- perf.lua. Bootstrap loads it before any hook or engine wrap installs.
local Perf

-- Perf tag for BetterBots code installed over obj[method]: "<file>:<Class>.<method>",
-- <file> being the installer `level` frames up the stack.
local function _perf_tag(obj, method, level)
	local info = debug.getinfo(level, "S")
	local file = info and info.source and info.source:match("([%w_]+)%.lua$") or "?"
	local owner = type(obj) == "string" and obj or (type(obj) == "table" and rawget(obj, "__class_name"))
	if owner then
		return file .. ":" .. owner .. "." .. tostring(method)
	end

	return file .. ":" .. tostring(method)
end

-- Install `make_wrapper(original)` over `target[key]`, unwrapping any wrapper a
-- previous BetterBots load left behind first. Returns the wrapped original, or
-- nil when there was nothing to wrap. The wrapper runs as a perf boundary and
-- gets the original timed as engine time.
local function _wrap_engine_field(target, key, make_wrapper)
	if type(target) ~= "table" then
		return nil
	end

	local original = target[key]
	while _bb_engine_wrappers[original] ~= nil do
		original = _bb_engine_wrappers[original]
	end

	if original == nil then
		return nil
	end

	local wrapper = make_wrapper(Perf.engine_call(original))
	if type(wrapper) == "function" then
		wrapper = Perf.timed(_perf_tag(target, key, 3), wrapper)
		target[key] = wrapper
		_bb_engine_wrappers[wrapper] = original
	end

	return original
end

local ARMOR_TYPES = ArmorSettings.types
local ARMOR_TYPE_SUPER_ARMOR = ARMOR_TYPES and ARMOR_TYPES.super_armor
if not mod._raw_hook_require then
	mod._raw_hook_require = mod.hook_require
end
local _original_hook_require = mod._raw_hook_require
local _hook_require_callsite_by_path = {}

local function _record_hook_require_callsite(path, caller_level)
	local caller = debug.getinfo(caller_level, "Sl")
	local callsite = string.format("%s:%s", caller and caller.short_src or "?", caller and caller.currentline or 0)
	local first_callsite = _hook_require_callsite_by_path[path]

	if first_callsite then
		error(
			string.format(
				"BetterBots duplicate hook_require for %s at %s (first registered at %s)",
				tostring(path),
				callsite,
				first_callsite
			)
		)
	end

	_hook_require_callsite_by_path[path] = callsite
end

local function _warn(message)
	if mod.warning then
		mod:warning(message)
	else
		mod:echo(message)
	end
end

local function _run_hook_require_callback(path, callback, target)
	local ok, err = pcall(callback, target)
	if not ok then
		_warn("BetterBots: hook_require_now installer failed for " .. tostring(path) .. ": " .. tostring(err))
		error(err, 0)
	end
end

function mod:hook_require(path, callback, caller_level)
	_record_hook_require_callsite(path, caller_level or 3)

	return _original_hook_require(self, path, callback)
end

function mod:hook_require_now(path, callback, caller_level)
	_record_hook_require_callsite(path, caller_level or 3)

	local result = _original_hook_require(self, path, function(target)
		return _run_hook_require_callback(path, callback, target)
	end)
	local loaded = package.loaded and package.loaded[path]
	if loaded ~= nil and loaded ~= false then
		if type(loaded) ~= "table" then
			local message = "BetterBots: hook_require_now cached module is "
				.. type(loaded)
				.. " for "
				.. tostring(path)
			_warn(message)
			error(message)
		end
		_run_hook_require_callback(path, callback, loaded)
	end

	return result
end

-- Every hook handler runs as a perf boundary, so perf timing covers all of
-- BetterBots' hooks. The raw DMF methods are kept once so a hot reload does not
-- time the timer.
if not mod._raw_hook then
	mod._raw_hook = mod.hook
	mod._raw_hook_safe = mod.hook_safe
end
local _original_hook, _original_hook_safe = mod._raw_hook, mod._raw_hook_safe

function mod:hook(obj, method, handler)
	if type(handler) == "function" then
		handler = Perf.timed_hook(_perf_tag(obj, method, 3), handler)
	end

	return _original_hook(self, obj, method, handler)
end

function mod:hook_safe(obj, method, handler)
	if type(handler) == "function" then
		handler = Perf.timed(_perf_tag(obj, method, 3), handler)
	end

	return _original_hook_safe(self, obj, method, handler)
end

local function _refresh_debug_log_level()
	_log_level = LogLevels.resolve_setting(mod:get(DEBUG_SETTING_ID))
end

local function _debug_enabled()
	return _log_level > 0
end

local function _debug_log(key, fixed_t, message, min_interval_s, level)
	if not LogLevels.should_log(_log_level, level) then
		return
	end

	local t = fixed_t or 0
	local interval_s = min_interval_s or DEBUG_LOG_INTERVAL_S
	local last_t = _last_debug_log_t_by_key[key]
	if last_t and t - last_t < interval_s then
		return
	end

	_last_debug_log_t_by_key[key] = t
	mod:echo("BetterBots DEBUG: " .. message)
end

local function _fixed_time()
	local managers_state = Managers and Managers.state
	local extension_manager = managers_state and managers_state.extension
	if not extension_manager or not extension_manager.latest_fixed_t then
		if not _fixed_time_bootstrap_unavailable_logged and _debug_enabled() then
			_fixed_time_bootstrap_unavailable_logged = true
			_debug_log(
				"bootstrap:fixed_time_unavailable",
				0,
				"fixed_time unavailable during bootstrap; using 0 until extension manager is ready"
			)
		end
		return 0
	end

	return FixedFrame.get_latest_fixed_time()
end

_refresh_debug_log_level()

local _SUPPRESSED_STATES = {
	jumping = true,
	ladder_climbing = true,
	ladder_top_entering = true,
	ladder_top_leaving = true,
	ladder_bottom_entering = true,
	ladder_bottom_leaving = true,
}

local function _is_suppressed(unit)
	local fixed_t = _fixed_time()
	local cached = _suppression_cache_by_unit[unit]
	if cached and cached.fixed_t == fixed_t then
		return cached.suppressed, cached.reason
	end

	local function remember(suppressed, reason)
		_suppression_cache_by_unit[unit] = {
			fixed_t = fixed_t,
			suppressed = suppressed,
			reason = reason,
		}
		return suppressed, reason
	end

	local unit_data_extension = ScriptUnit.has_extension(unit, "unit_data_system")
	if not unit_data_extension then
		return remember(false)
	end

	local movement = unit_data_extension:read_component("movement_state")
	if movement then
		if movement.is_dodging then
			return remember(true, "dodging")
		end
		if movement.method == "falling" then
			return remember(true, "falling")
		end
	end

	local lunge = unit_data_extension:read_component("lunge_character_state")
	if lunge and (lunge.is_lunging or lunge.is_aiming) then
		return remember(true, "lunging")
	end

	local character_state = unit_data_extension:read_component("character_state")
	if character_state and _SUPPRESSED_STATES[character_state.state_name] then
		return remember(true, character_state.state_name)
	end

	local locomotion = unit_data_extension:read_component("locomotion")
	if locomotion and locomotion.parent_unit ~= nil then
		return remember(true, "moving_platform")
	end

	-- #17: keep offensive abilities and blitzes quiet when the bot is actually
	-- inside the close daemonhost safety radius. This is intentionally tighter
	-- than the sprint safety radius so bots still fight mixed encounters unless
	-- they are crowding the sleeping daemonhost.
	if
		Settings.is_feature_enabled("daemonhost_avoidance")
		and Sprint.is_near_daemonhost(unit, Sprint.daemonhost_keepout_range_sq())
	then
		return remember(true, "daemonhost_nearby")
	end

	return remember(false)
end

local function _equipped_combat_ability(unit)
	local ability_extension = ScriptUnit.has_extension(unit, "ability_system")
	local equipped_abilities = ability_extension and ability_extension._equipped_abilities
	local combat_ability = equipped_abilities and equipped_abilities.combat_ability

	return ability_extension, combat_ability
end

local function _equipped_combat_ability_name(unit)
	local _, combat_ability = _equipped_combat_ability(unit)

	return combat_ability and combat_ability.name or "unknown"
end

local function _equipped_grenade_ability(unit)
	local ability_extension = ScriptUnit.has_extension(unit, "ability_system")
	local equipped_abilities = ability_extension and ability_extension._equipped_abilities
	local grenade_ability = equipped_abilities and equipped_abilities.grenade_ability
	return ability_extension, grenade_ability
end

local Bootstrap = mod:io_dofile("BetterBots/scripts/mods/BetterBots/bootstrap")
assert(Bootstrap, "BetterBots: failed to load bootstrap module")

local Modules = Bootstrap.load_and_init({
	mod = mod,
	LogLevels = LogLevels,
	SharedRules = SharedRules,
	CombatAbilityIdentity = CombatAbilityIdentity,
	BotTargeting = BotTargeting,
	TeamCooldown = TeamCooldown,
	debug_log = _debug_log,
	debug_enabled = _debug_enabled,
	fixed_time = _fixed_time,
	is_suppressed = _is_suppressed,
	equipped_combat_ability = _equipped_combat_ability,
	equipped_combat_ability_name = _equipped_combat_ability_name,
	equipped_grenade_ability = _equipped_grenade_ability,
	patched_bt_bot_conditions = _patched_bt_bot_conditions,
	patched_bt_conditions = _patched_bt_conditions,
	patched_ability_templates = _patched_ability_templates,
	patched_weapon_templates = _patched_weapon_templates,
	patched_weapon_templates_ranged = _patched_weapon_templates_ranged,
	fallback_state_by_unit = _fallback_state_by_unit,
	last_charge_event_by_unit = _last_charge_event_by_unit,
	grenade_state_by_unit = _grenade_state_by_unit,
	last_grenade_charge_event_by_unit = _last_grenade_charge_event_by_unit,
	pocketable_state_by_unit = _pocketable_state_by_unit,
	fallback_queue_dumped_by_key = _fallback_queue_dumped_by_key,
	decision_context_cache_by_unit = _decision_context_cache_by_unit,
	resolve_decision_cache_by_unit = _resolve_decision_cache_by_unit,
	resolve_decision_cache_hits_logged_by_unit = _resolve_decision_cache_hits_logged_by_unit,
	session_start_state = _session_start_state,
	last_snapshot_t_by_unit = _last_snapshot_t_by_unit,
	super_armor_breed_flag_by_name = _super_armor_breed_flag_by_name,
	gestalt_injected_units = _gestalt_injected_units,
	pristine_engine_value = _pristine_engine_value,
	wrap_engine_field = _wrap_engine_field,
	ARMOR_TYPES = ARMOR_TYPES,
	ARMOR_TYPE_SUPER_ARMOR = ARMOR_TYPE_SUPER_ARMOR,
	DEFAULT_RANGED_GESTALT = DEFAULT_RANGED_GESTALT,
	DEFAULT_MELEE_GESTALT = DEFAULT_MELEE_GESTALT,
	MOD_VERSION = MOD_VERSION,
	META_PATCH_VERSION = META_PATCH_VERSION,
	CONDITIONS_PATCH_VERSION = CONDITIONS_PATCH_VERSION,
	DEBUG_SKIP_RELIC_LOG_INTERVAL_S = DEBUG_SKIP_RELIC_LOG_INTERVAL_S,
	SNAPSHOT_INTERVAL_S = _SNAPSHOT_INTERVAL_S,
	PERF_SETTING_ID = PERF_SETTING_ID,
})

Settings = Modules.Settings
Sprint = Modules.Sprint
local MetaData, Heuristics, ItemFallback = Modules.MetaData, Modules.Heuristics, Modules.ItemFallback
local ChargeTracker, GestaltInjector = Modules.ChargeTracker, Modules.GestaltInjector
local UpdateDispatcher, Debug, EventLog = Modules.UpdateDispatcher, Modules.Debug, Modules.EventLog
Perf = Modules.Perf
local ScenarioHarness, Autopilot = Modules.ScenarioHarness, Modules.Autopilot
local MeleeMetaData, MeleeAttackChoice = Modules.MeleeMetaData, Modules.MeleeAttackChoice
local RangedMetaData, TargetSelection, Poxburster = Modules.RangedMetaData, Modules.TargetSelection, Modules.Poxburster
local SmartTargeting, AnimationGuard, AirlockGuard =
	Modules.SmartTargeting, Modules.AnimationGuard, Modules.AirlockGuard
local SuppressionGuard = Modules.SuppressionGuard
local VfxSuppression, WeaponAction = Modules.VfxSuppression, Modules.WeaponAction
local RangedSpecialAction, SustainedFire, ConditionPatch =
	Modules.RangedSpecialAction, Modules.SustainedFire, Modules.ConditionPatch
local GrenadeFallback, HealingDeferral = Modules.GrenadeFallback, Modules.HealingDeferral
local AmmoPolicy, ComWheelResponse, MulePickup = Modules.AmmoPolicy, Modules.ComWheelResponse, Modules.MulePickup
local MaterialPickup, BotTeammates = Modules.MaterialPickup, Modules.BotTeammates
local PocketablePickup, SmartTagOrders, BotProfiles =
	Modules.PocketablePickup, Modules.SmartTagOrders, Modules.BotProfiles
local BotCompensation, HumanLikeness = Modules.BotCompensation, Modules.HumanLikeness
local TargetTypeHysteresis, SkillAdaptation = Modules.TargetTypeHysteresis, Modules.SkillAdaptation
local SkillHistory = Modules.SkillHistory
local WeakspotAim = Modules.WeakspotAim
local RangedEngagement = Modules.RangedEngagement
local EngagementLeash, ReviveAbility = Modules.EngagementLeash, Modules.ReviveAbility
local TimedDodge, PerfectBlock = Modules.TimedDodge, Modules.PerfectBlock
local SistersAbilities = Modules.SistersAbilities
local SkillDashboard = Modules.SkillDashboard
local AreaPlacement = Modules.AreaPlacement

local function _patch_human_likeness_bot_settings(BotSettings)
	_bot_settings = BotSettings
	HumanLikeness.patch_bot_settings(BotSettings)
end

mod:hook_require_now("scripts/settings/bot/bot_settings", function(BotSettings)
	_patch_human_likeness_bot_settings(BotSettings)
end)

-- Single BtRandomUtilityNode.evaluate hook. DMF keeps one hook per (mod, obj,
-- method), so the ranged-engagement context capture and the combat utility
-- diagnostics dispatch from here. Only the in_combat node is touched
-- (bot_behavior_tree.lua); other utility nodes pass straight through.
local BT_RANDOM_UTILITY_DISPATCHER_SENTINEL = "__bb_bt_random_utility_dispatcher_installed"
local IN_COMBAT_UTILITY_NODE_NAME = "in_combat"

-- bt_random_utility_node.lua:135 evaluate signature.
local function _evaluate_utility_node(
	func,
	self,
	unit,
	blackboard,
	scratchpad,
	dt,
	t,
	evaluate_utility,
	node_data,
	old_running_child_nodes,
	new_running_child_nodes,
	last_leaf_node_running
)
	local tree_node = self and self.tree_node
	local in_combat = tree_node ~= nil and tree_node.name == IN_COMBAT_UTILITY_NODE_NAME
	local engagement = in_combat and RangedEngagement.is_active()
	local diagnostics = in_combat and _debug_enabled()
	if not engagement and not diagnostics then
		return func(
			self,
			unit,
			blackboard,
			scratchpad,
			dt,
			t,
			evaluate_utility,
			node_data,
			old_running_child_nodes,
			new_running_child_nodes,
			last_leaf_node_running
		)
	end

	local previous_unit, previous_blackboard
	if engagement then
		previous_unit, previous_blackboard = RangedEngagement.set_evaluate_context(unit, blackboard)
	end
	local ok, leaf_node = pcall(
		func,
		self,
		unit,
		blackboard,
		scratchpad,
		dt,
		t,
		evaluate_utility,
		node_data,
		old_running_child_nodes,
		new_running_child_nodes,
		last_leaf_node_running
	)
	if engagement then
		RangedEngagement.set_evaluate_context(previous_unit, previous_blackboard)
	end
	if not ok then
		error(leaf_node, 0)
	end
	if diagnostics then
		Debug.log_combat_utility(unit, blackboard, t, self, leaf_node, evaluate_utility, new_running_child_nodes)
	end

	return leaf_node
end

mod:hook_require("scripts/extension_systems/behavior/nodes/bt_random_utility_node", function(BtRandomUtilityNode)
	if not BtRandomUtilityNode or rawget(BtRandomUtilityNode, BT_RANDOM_UTILITY_DISPATCHER_SENTINEL) == LOAD_TOKEN then
		return
	end
	BtRandomUtilityNode[BT_RANDOM_UTILITY_DISPATCHER_SENTINEL] = LOAD_TOKEN
	mod:hook(BtRandomUtilityNode, "evaluate", _evaluate_utility_node)
	RangedEngagement.install_utility_hook()
end)

do
	BotCompensation.register_hooks()
	SkillAdaptation.register_hooks()
end

ReviveAbility.wire({
	MetaData = MetaData,
	EventLog = EventLog,
	Debug = Debug,
	is_combat_template_enabled = Settings.is_combat_template_enabled,
	is_grenade_sequence_active = GrenadeFallback.is_sequence_active,
})

GrenadeFallback.wire({
	build_context = Heuristics.build_context,
	normalize_grenade_context = Heuristics.normalize_grenade_context,
	evaluate_grenade_heuristic = Heuristics.evaluate_grenade_heuristic,
	equipped_grenade_ability = _equipped_grenade_ability,
	is_combat_ability_active = function(unit)
		local item_active, item_name = ItemFallback.should_lock_weapon_switch(unit)
		if item_active then
			return true, item_name
		end

		local fallback_state = _fallback_state_by_unit[unit]
		if fallback_state and fallback_state.active then
			return true, _equipped_combat_ability_name(unit)
		end

		-- The item lock above only engages once slot_combat_ability is wielded; cover the gap
		-- between queueing the item wield and the slot switch landing.
		if fallback_state and fallback_state.item_stage == "waiting_wield" then
			return true, fallback_state.item_ability_name
		end

		return false
	end,
	is_grenade_enabled = Settings.is_grenade_enabled,
	bot_targeting = BotTargeting,
	query_weapon_switch_lock = function(unit)
		local should_lock, ability_name, lock_reason, slot_to_keep = ItemFallback.should_lock_weapon_switch(unit)
		if should_lock then
			return should_lock, ability_name, lock_reason, slot_to_keep
		end

		return GrenadeFallback.should_lock_weapon_switch(unit)
	end,
})

local function _should_lock_weapon_switch(unit)
	local should_lock, ability_name, lock_reason, slot_to_keep = ItemFallback.should_lock_weapon_switch(unit)
	if should_lock then
		return should_lock, ability_name, lock_reason, slot_to_keep
	end

	return GrenadeFallback.should_lock_weapon_switch(unit)
end

-- Block BT wield inputs for the full grenade sequence (including wait_unwield).
-- Separate from should_lock_weapon_switch so the wield_slot redirect can be
-- lifted in wait_unwield without also letting the BT switch weapons mid-throw.
-- raw_input lets the grenade's own slot-switch request through.
local function _should_block_wield_input(unit, raw_input)
	local should_lock, ability_name = ItemFallback.should_lock_weapon_switch(unit)
	if should_lock then
		return true, ability_name
	end

	local pocketable_block, pickup_name = PocketablePickup.should_block_wield_input(unit, raw_input)
	if pocketable_block then
		return true, pickup_name
	end

	return GrenadeFallback.should_block_wield_input(unit, raw_input)
end

local DAEMONHOST_SAFE_WEAPON_ACTION_INPUTS = {
	reload = true,
	unwield_to_previous = true,
	unzoom = true,
	vent = true,
	wield = true,
	zoom_release = true,
}

local function _daemonhost_weapon_action_block_details(breed_name, aggro_state, stage)
	return "target="
		.. tostring(breed_name)
		.. " stage="
		.. tostring(stage ~= nil and stage or "missing")
		.. " aggro_state="
		.. tostring(aggro_state or "missing")
		.. " dormant=true"
end

local function _target_breed_name(target_unit)
	local script_unit = rawget(_G, "ScriptUnit")
	local target_data_ext = target_unit
		and script_unit
		and script_unit.has_extension
		and script_unit.has_extension(target_unit, "unit_data_system")
	local breed = target_data_ext and target_data_ext.breed and target_data_ext:breed()
	return breed and breed.name or nil
end

local function _should_block_daemonhost_weapon_action_input(unit, action_input)
	if
		DAEMONHOST_SAFE_WEAPON_ACTION_INPUTS[action_input]
		or not (Settings and Settings.is_feature_enabled and Settings.is_feature_enabled("daemonhost_avoidance"))
	then
		return false
	end

	local blackboard = BLACKBOARDS and BLACKBOARDS[unit]
	local perception = blackboard and blackboard.perception
	local target_enemy = perception and perception.target_enemy
	if not target_enemy then
		return false
	end

	local breed_name = _target_breed_name(target_enemy)
	local daemonhost_breeds = SharedRules.DAEMONHOST_BREED_NAMES
	if not (breed_name and daemonhost_breeds and daemonhost_breeds[breed_name]) then
		return false
	end

	local dormant, aggro_state, stage
	if SharedRules.is_non_aggroed_daemonhost then
		dormant, aggro_state, stage = SharedRules.is_non_aggroed_daemonhost(target_enemy)
	elseif SharedRules.daemonhost_state then
		aggro_state, stage = SharedRules.daemonhost_state(target_enemy)
		dormant = stage ~= SharedRules.DAEMONHOST_STAGE_AGGROED and aggro_state ~= "aggroed"
	else
		local target_blackboard = BLACKBOARDS and BLACKBOARDS[target_enemy]
		local target_perception = target_blackboard and target_blackboard.perception
		aggro_state = target_perception and target_perception.aggro_state or nil
		dormant = aggro_state ~= "aggroed"
	end

	if not dormant then
		return false
	end

	return true, "daemonhost_avoidance", _daemonhost_weapon_action_block_details(breed_name, aggro_state, stage)
end

local function _should_block_weapon_action_input(unit, action_input)
	local should_block, ability_name, block_reason = _should_block_daemonhost_weapon_action_input(unit, action_input)
	if should_block then
		return should_block, ability_name, block_reason
	end

	should_block, ability_name, block_reason = SistersAbilities.should_block_weapon_action_input(unit, action_input)
	if should_block then
		return should_block, ability_name, block_reason
	end

	return GrenadeFallback.should_block_weapon_action_input(unit, action_input)
end

local function _rewrite_weapon_action_input(unit, action_input, raw_input)
	return RangedSpecialAction.rewrite_weapon_action_input(unit, action_input, raw_input)
end

local function _observe_queued_weapon_action(unit, action_input, original_action_input)
	SustainedFire.observe_queued_weapon_action(unit, action_input)
	RangedSpecialAction.observe_queued_weapon_action(unit, action_input, original_action_input)
	MeleeAttackChoice.observe_queued_weapon_action(unit, action_input)
end

-- Register hooks for extracted modules
TargetSelection.register_hooks()
TargetTypeHysteresis.register_hooks()
Poxburster.register_hooks()
MeleeAttackChoice.register_hooks()
AnimationGuard.register_hooks()
AirlockGuard.register_hooks()
SuppressionGuard.register_hooks()
SmartTargeting.register_hooks()
VfxSuppression.register_hooks()
WeaponAction.register_hooks({
	should_lock_weapon_switch = _should_lock_weapon_switch,
	should_block_wield_input = _should_block_wield_input,
	should_block_weapon_action_input = _should_block_weapon_action_input,
	rewrite_weapon_action_input = _rewrite_weapon_action_input,
	observe_queued_weapon_action = _observe_queued_weapon_action,
	install_weakspot_aim = WeakspotAim.install_on_shoot_action,
})
ConditionPatch.register_hooks()
HealingDeferral.register_hooks()
AmmoPolicy.register_hooks()
ComWheelResponse.register_hooks()
PocketablePickup.register_hooks()
MulePickup.register_hooks()
MaterialPickup.register_hooks()
BotTeammates.register_hooks()
SmartTagOrders.register_hooks()
BotProfiles.register_hooks()
EngagementLeash.register_hooks()
ReviveAbility.register_hooks()
SistersAbilities.register_hooks()

-- Consolidated bot_perception_extension hook_require: two modules post-process
-- _update_target_enemy. DMF dedupes hook registrations by (mod, obj, method)
-- and silently discards duplicates, so both handlers dispatch from a single
-- hook here. One wrapper captures the pre-state (used by hysteresis) and then
-- calls both post-process functions (#90).
local PERCEPTION_DISPATCHER_SENTINEL = "__bb_perception_dispatcher_installed"
local function _install_bot_perception_extension_hooks(BotPerceptionExtension)
	if not BotPerceptionExtension or rawget(BotPerceptionExtension, PERCEPTION_DISPATCHER_SENTINEL) == LOAD_TOKEN then
		return
	end
	local original = BotPerceptionExtension._update_target_enemy
	if type(original) ~= "function" then
		return
	end
	BotPerceptionExtension[PERCEPTION_DISPATCHER_SENTINEL] = LOAD_TOKEN

	mod:hook(
		BotPerceptionExtension,
		"_update_target_enemy",
		function(
			func,
			self,
			self_unit,
			self_position,
			perception_component,
			behavior_component,
			enemies_in_proximity,
			side,
			bot_group,
			dt,
			t
		)
			local pre_state = {
				target_enemy = perception_component.target_enemy,
				target_enemy_type = perception_component.target_enemy_type,
				target_enemy_reevaluation_t = perception_component.target_enemy_reevaluation_t,
			}
			func(
				self,
				self_unit,
				self_position,
				perception_component,
				behavior_component,
				enemies_in_proximity,
				side,
				bot_group,
				dt,
				t
			)
			local h_ok, h_err = pcall(
				TargetTypeHysteresis.post_update_target_enemy,
				self,
				pre_state,
				self_unit,
				self_position,
				perception_component,
				behavior_component,
				enemies_in_proximity,
				side,
				bot_group,
				dt,
				t
			)
			if not h_ok then
				mod:echo("BetterBots: target_type_hysteresis dispatch failed: " .. tostring(h_err))
			end
			local p_ok, p_err =
				pcall(Poxburster.post_update_target_enemy, self, self_unit, self_position, perception_component, side)
			if not p_ok then
				mod:echo("BetterBots: poxburster dispatch failed: " .. tostring(p_err))
			end
		end
	)

	if _debug_enabled() then
		_debug_log(
			"hook_require:bot_perception_extension",
			0,
			"installed consolidated _update_target_enemy hook (target_type_hysteresis + poxburster)",
			nil,
			"info"
		)
	end
end

mod:hook_require_now(
	"scripts/extension_systems/perception/bot_perception_extension",
	_install_bot_perception_extension_hooks
)

-- Consolidated bt_bot_melee_action hook_require: six modules hook this path.
-- DMF hook_require is keyed by (path, mod_name) — multiple calls from the same mod
-- on the same path silently clobber each other (#67). Single callback installs all hooks.
local BT_BOT_MELEE_ACTION_PATH = "scripts/extension_systems/behavior/nodes/actions/bot/bt_bot_melee_action"
local function _install_bt_bot_melee_action_hooks(BtBotMeleeAction)
	if not BtBotMeleeAction then
		return
	end

	local ok, err
	ok, err = pcall(MeleeAttackChoice.install_melee_hooks, BtBotMeleeAction)
	if not ok then
		mod:warning("BetterBots: melee_attack_choice hook install failed: " .. tostring(err))
	end
	ok, err = pcall(Poxburster.install_melee_hooks, BtBotMeleeAction)
	if not ok then
		mod:warning("BetterBots: poxburster melee hook install failed: " .. tostring(err))
	end
	ok, err = pcall(EngagementLeash.install_melee_hooks, BtBotMeleeAction)
	if not ok then
		mod:warning("BetterBots: engagement_leash hook install failed: " .. tostring(err))
	end
	ok, err = pcall(TimedDodge.install_bot_melee_hooks, BtBotMeleeAction)
	if not ok then
		mod:warning("BetterBots: timed_dodge bot melee hook install failed: " .. tostring(err))
	end
	ok, err = pcall(PerfectBlock.install_bot_melee_hooks, BtBotMeleeAction)
	if not ok then
		mod:warning("BetterBots: perfect_block bot melee hook install failed: " .. tostring(err))
	end
	ok, err = pcall(WeakspotAim.install_melee_hooks, BtBotMeleeAction)
	if not ok then
		mod:warning("BetterBots: weakspot_aim melee hook install failed: " .. tostring(err))
	end
	if _debug_enabled() then
		_debug_log(
			"hook_require:bt_bot_melee_action",
			0,
			"installed consolidated bt_bot_melee_action hooks "
				.. "(melee_attack_choice, poxburster, engagement_leash, timed_dodge, perfect_block, weakspot_aim)",
			nil,
			"info"
		)
	end
end

mod:hook_require_now(BT_BOT_MELEE_ACTION_PATH, _install_bt_bot_melee_action_hooks)

-- Enemy melee attacks: timed_dodge plans the dodge of the bot each swing targets.
mod:hook_require_now(
	"scripts/extension_systems/behavior/nodes/actions/bt_melee_attack_action",
	function(BtMeleeAttackAction)
		TimedDodge.install_minion_attack_hooks(BtMeleeAttackAction)
		if _debug_enabled() then
			_debug_log(
				"hook_require:bt_melee_attack_action",
				0,
				"installed bt_melee_attack_action hooks (timed_dodge)",
				nil,
				"info"
			)
		end
	end
)

-- Hits that land: timed_dodge checks whether a dodged swing still hit its bot.
mod:hook_require_now("scripts/utilities/attack/damage", function(Damage)
	TimedDodge.install_damage_hooks(Damage)
end)

-- Hooks that remain in main: template injection, sprint, charge consume,
-- state change retry, ADS gestalt, update tick.

local ABILITY_TEMPLATES_PATH = "scripts/settings/ability/ability_templates/ability_templates"
local function _install_ability_template_patches(AbilityTemplates)
	if not AbilityTemplates then
		return
	end

	MetaData.inject(AbilityTemplates)
end

mod:hook_require_now(ABILITY_TEMPLATES_PATH, _install_ability_template_patches)

local WEAPON_TEMPLATES_PATH = "scripts/settings/equipment/weapon_templates/weapon_templates"
local function _install_weapon_template_patches(WeaponTemplates)
	if not WeaponTemplates then
		return
	end

	MeleeMetaData.inject(WeaponTemplates)
	RangedMetaData.inject(WeaponTemplates)
	GrenadeFallback.prime_weapon_templates(WeaponTemplates)
end

mod:hook_require_now(WEAPON_TEMPLATES_PATH, _install_weapon_template_patches)

-- DMF hook_require is keyed by (path, mod_name) — multiple callbacks from the
-- same mod on the same path silently clobber each other. Install all
-- BotUnitInput hooks through one callback so sprint and sustained-fire coexist.
local BOT_UNIT_INPUT_DISPATCHER_SENTINEL = "__bb_bot_unit_input_dispatcher_installed"
mod:hook_require_now("scripts/extension_systems/input/bot_unit_input", function(BotUnitInput)
	if not BotUnitInput or rawget(BotUnitInput, BOT_UNIT_INPUT_DISPATCHER_SENTINEL) == LOAD_TOKEN then
		return
	end

	BotUnitInput[BOT_UNIT_INPUT_DISPATCHER_SENTINEL] = LOAD_TOKEN
	SustainedFire.install_bot_unit_input_hooks(BotUnitInput)
	Sprint.install_bot_unit_input_hooks(BotUnitInput)
end)

-- DMF hook_require is keyed by (path, mod_name) — multiple callbacks from the
-- same mod on the same path silently clobber each other. Install all BotGroup
-- hooks through one callback so healing deferral, mule pickup, material pickup,
-- and hazard diagnostics all survive.
local BOT_GROUP_DISPATCHER_SENTINEL = "__bb_bot_group_dispatcher_installed"
mod:hook_require_now("scripts/extension_systems/group/bot_group", function(BotGroup)
	if not BotGroup or rawget(BotGroup, BOT_GROUP_DISPATCHER_SENTINEL) == LOAD_TOKEN then
		return
	end

	BotGroup[BOT_GROUP_DISPATCHER_SENTINEL] = LOAD_TOKEN
	HealingDeferral.install_bot_group_hooks(BotGroup)
	MulePickup.install_bot_group_hooks(BotGroup)
	MaterialPickup.install_bot_group_hooks(BotGroup)
	Modules.HazardAvoidance.install_bot_group_hooks(BotGroup)
	Modules.FriendlyZones.install_bot_group_hooks(BotGroup)
	Modules.FormationSpacing.install_bot_group_hooks(BotGroup)
end)

-- DMF hook_require is keyed by (path, mod_name). Bot compensation (spawn-buff
-- suppression on coop and expedition) and skill adaptation (mission completion on
-- all three real mission modes) both hook game-mode classes, so BetterBots.lua owns
-- these paths and fans out to each module's installer.
local GAME_MODE_COOP_PATH = "scripts/managers/game_mode/game_modes/game_mode_coop_complete_objective"
local GAME_MODE_EXPEDITION_PATH = "scripts/managers/game_mode/game_modes/game_mode_expedition"
local GAME_MODE_SURVIVAL_PATH = "scripts/managers/game_mode/game_modes/game_mode_survival"
local GAME_MODE_DISPATCHER_SENTINEL = "__bb_game_mode_dispatcher_installed"

local function _game_mode_dispatcher(install_bot_compensation)
	return function(GameMode)
		if not GameMode or rawget(GameMode, GAME_MODE_DISPATCHER_SENTINEL) == LOAD_TOKEN then
			return
		end

		GameMode[GAME_MODE_DISPATCHER_SENTINEL] = LOAD_TOKEN
		if install_bot_compensation then
			BotCompensation.install_game_mode_hooks(GameMode)
		end
		SkillAdaptation.install_game_mode_hooks(GameMode)
	end
end

mod:hook_require_now(GAME_MODE_COOP_PATH, _game_mode_dispatcher(true))
mod:hook_require_now(GAME_MODE_EXPEDITION_PATH, _game_mode_dispatcher(true))
mod:hook_require_now(GAME_MODE_SURVIVAL_PATH, _game_mode_dispatcher(false))

mod:hook_require_now("scripts/extension_systems/hazard_prop/hazard_prop_extension", function(HazardPropExtension)
	Modules.HazardAvoidance.install_hazard_prop_hooks(HazardPropExtension)
end)

-- Charge consume tracking + VFX suppression (#42). Consolidated: both modules hook this path (#67).
local PLAYER_ABILITY_DISPATCHER_SENTINEL = "__bb_player_ability_dispatcher_installed"
mod:hook_require_now(
	"scripts/extension_systems/ability/player_unit_ability_extension",
	function(PlayerUnitAbilityExtension)
		if
			not PlayerUnitAbilityExtension
			or rawget(PlayerUnitAbilityExtension, PLAYER_ABILITY_DISPATCHER_SENTINEL) == LOAD_TOKEN
		then
			return
		end

		PlayerUnitAbilityExtension[PLAYER_ABILITY_DISPATCHER_SENTINEL] = LOAD_TOKEN
		local ok, err = pcall(VfxSuppression.install_ability_ext_hooks, PlayerUnitAbilityExtension)
		if not ok then
			mod:warning("BetterBots: vfx_suppression ability hook install failed: " .. tostring(err))
		end
		mod:hook_safe(
			PlayerUnitAbilityExtension,
			"consume_ability_usage_cost",
			function(self, ability_type, optional_usage_cost_override)
				ChargeTracker.handle(self, ability_type, optional_usage_cost_override)
				SistersAbilities.note_ability_cost_consumed(self)
			end
		)
	end
)

-- Boom Bringer spends its grenade charge as ammunition, outside
-- consume_ability_usage_cost (action_shoot.lua:551-560, :1206-1210). Its shot action is
-- kind shoot_projectile (missile_launcher.lua:373-377). Hook the subclass table itself:
-- class() copies the base methods into it at definition (class.lua:100-106).
local ACTION_SHOOT_PROJECTILE_SENTINEL = "__bb_action_shoot_projectile_installed"
mod:hook_require_now("scripts/extension_systems/weapon/actions/action_shoot_projectile", function(ActionShootProjectile)
	if not ActionShootProjectile or rawget(ActionShootProjectile, ACTION_SHOOT_PROJECTILE_SENTINEL) == LOAD_TOKEN then
		return
	end

	ActionShootProjectile[ACTION_SHOOT_PROJECTILE_SENTINEL] = LOAD_TOKEN
	mod:hook(ActionShootProjectile, "_set_current_ammo", function(func, self, ammo, t, fire_config)
		return ChargeTracker.handle_grenade_weapon_ammo(func, self, ammo, t, fire_config)
	end)
end)

-- State change retry: schedule fast retry when ability state transition fails
local ACTION_CHARACTER_STATE_CHANGE_SENTINEL = "__bb_action_character_state_change_installed"
mod:hook_require_now(
	"scripts/extension_systems/ability/actions/action_character_state_change",
	function(ActionCharacterStateChange)
		if
			not ActionCharacterStateChange
			or rawget(ActionCharacterStateChange, ACTION_CHARACTER_STATE_CHANGE_SENTINEL) == LOAD_TOKEN
		then
			return
		end

		ActionCharacterStateChange[ACTION_CHARACTER_STATE_CHANGE_SENTINEL] = LOAD_TOKEN
		mod:hook(ActionCharacterStateChange, "finish", function(func, self, reason, data, t, time_in_action)
			return ItemFallback.on_state_change_finish(func, self, reason, data, t, time_in_action)
		end)
	end
)

-- Relic channel end diagnostics: logs why each bot channel finished.
local ACTION_ZEALOT_CHANNEL_SENTINEL = "__bb_action_zealot_channel_installed"
mod:hook_require_now("scripts/extension_systems/weapon/actions/action_zealot_channel", function(ActionZealotChannel)
	if not ActionZealotChannel or rawget(ActionZealotChannel, ACTION_ZEALOT_CHANNEL_SENTINEL) == LOAD_TOKEN then
		return
	end

	ActionZealotChannel[ACTION_ZEALOT_CHANNEL_SENTINEL] = LOAD_TOKEN
	mod:hook_safe(ActionZealotChannel, "finish", function(self, reason, data, _t, time_in_action)
		ItemFallback.on_zealot_channel_finish(self, reason, data, time_in_action)
	end)
end)

-- BT node exits stop the running weapon action; keep BetterBots item abilities (relic channel).
-- Blocks feed perfect_block's outcome counts.
local WEAPON_EXTENSION_STOP_SENTINEL = "__bb_weapon_extension_stop_installed"
mod:hook_require_now(
	"scripts/extension_systems/weapon/player_unit_weapon_extension",
	function(PlayerUnitWeaponExtension)
		if
			not PlayerUnitWeaponExtension
			or rawget(PlayerUnitWeaponExtension, WEAPON_EXTENSION_STOP_SENTINEL) == LOAD_TOKEN
		then
			return
		end

		PlayerUnitWeaponExtension[WEAPON_EXTENSION_STOP_SENTINEL] = LOAD_TOKEN
		mod:hook(
			PlayerUnitWeaponExtension,
			"stop_action",
			function(func, self, reason, data, t, allow_reason_chain_action)
				return ItemFallback.on_weapon_stop_action(func, self, reason, data, t, allow_reason_chain_action)
			end
		)
		mod:hook_safe(
			PlayerUnitWeaponExtension,
			"blocked_attack",
			function(
				self,
				attacking_unit,
				_hit_world_position,
				block_broken,
				_weapon_template,
				attack_type,
				_block_cost,
				is_perfect_block
			)
				PerfectBlock.on_blocked_attack(self._unit, attacking_unit, attack_type, is_perfect_block)
				SkillAdaptation.on_blocked_attack(self._unit, block_broken, is_perfect_block)
			end
		)
	end
)

-- Bots have no camera viewport; placed-unit actions (Sisters banner and buff drone) must
-- skip the camera projection like remote players do.
local PLACE_PREDICTED_UNIT_SENTINEL = "__bb_action_place_predicted_unit_installed"
mod:hook_require_now(
	"scripts/extension_systems/weapon/actions/action_place_predicted_unit",
	function(ActionPlacePredictedUnit)
		if
			not ActionPlacePredictedUnit
			or rawget(ActionPlacePredictedUnit, PLACE_PREDICTED_UNIT_SENTINEL) == LOAD_TOKEN
		then
			return
		end

		ActionPlacePredictedUnit[PLACE_PREDICTED_UNIT_SENTINEL] = LOAD_TOKEN
		mod:hook(ActionPlacePredictedUnit, "_place_unit", function(func, self, t, frame)
			return ItemFallback.on_place_predicted_unit(func, self, t, frame)
		end)
	end
)

-- Revive cover (#86): hold a bot's revive while its cover item is still being placed;
-- entering the interaction would interrupt the item's weapon action.
local INTERACTOR_CAN_INTERACT_SENTINEL = "__bb_interactor_can_interact_installed"
mod:hook_require_now("scripts/extension_systems/interaction/interactor_extension", function(InteractorExtension)
	if not InteractorExtension or rawget(InteractorExtension, INTERACTOR_CAN_INTERACT_SENTINEL) == LOAD_TOKEN then
		return
	end

	InteractorExtension[INTERACTOR_CAN_INTERACT_SENTINEL] = LOAD_TOKEN
	mod:hook(InteractorExtension, "can_interact", function(func, self, target_unit, interaction_type)
		return AreaPlacement.on_can_interact(func, self, target_unit, interaction_type)
	end)
end)

-- BotBehaviorExtension: ADS gestalt injection (#35) + healing deferral (#39)
-- + revive-candidate diagnostics (#7) + main update tick.
-- Consolidated: multiple modules hook this path (#67).
local BEHAVIOR_DISPATCHER_SENTINEL = "__bb_behavior_dispatcher_installed"
mod:hook_require_now("scripts/extension_systems/behavior/bot_behavior_extension", function(BotBehaviorExtension)
	if not BotBehaviorExtension or rawget(BotBehaviorExtension, BEHAVIOR_DISPATCHER_SENTINEL) == LOAD_TOKEN then
		return
	end
	BotBehaviorExtension[BEHAVIOR_DISPATCHER_SENTINEL] = LOAD_TOKEN
	local ok, err
	ok, err = pcall(HealingDeferral.install_behavior_ext_hooks, BotBehaviorExtension)
	if not ok then
		mod:warning("BetterBots: healing_deferral behavior hook install failed: " .. tostring(err))
	end
	ok, err = pcall(AmmoPolicy.install_behavior_ext_hooks, BotBehaviorExtension)
	if not ok then
		mod:warning("BetterBots: ammo_policy behavior hook install failed: " .. tostring(err))
	end
	ok, err = pcall(Modules.CoverSeeking.install_behavior_ext_hooks, BotBehaviorExtension)
	if not ok then
		mod:warning("BetterBots: cover_seeking behavior hook install failed: " .. tostring(err))
	end
	mod:hook_safe(BotBehaviorExtension, "_verify_target_ally_aid_destination", function(self, unit)
		local h_ok, h_err = pcall(ReviveAbility.apply_human_revive_priority, self, unit)
		if not h_ok then
			mod:echo("BetterBots: human revive priority dispatch failed: " .. tostring(h_err))
		end
	end)
	-- Consolidated _refresh_destination hook. DMF dedupes hook registrations by
	-- (mod, obj, method) and silently discards duplicates, so each feature's
	-- handler is dispatched from a single hook_safe here.
	mod:hook_safe(
		BotBehaviorExtension,
		"_refresh_destination",
		function(
			self,
			t,
			self_position,
			previous_destination,
			hold_position,
			hold_position_max_distance_sq,
			bot_group_data,
			navigation_extension,
			follow_component,
			perception_component
		)
			local m_ok, m_err = pcall(MulePickup.on_refresh_destination, self)
			if not m_ok then
				mod:echo("BetterBots: mule_pickup _refresh_destination dispatch failed: " .. tostring(m_err))
			end
			local r_ok, r_err = pcall(
				ReviveAbility.on_refresh_destination,
				self,
				t,
				self_position,
				previous_destination,
				hold_position,
				hold_position_max_distance_sq,
				bot_group_data,
				navigation_extension,
				follow_component,
				perception_component
			)
			if not r_ok then
				mod:echo("BetterBots: revive_ability _refresh_destination dispatch failed: " .. tostring(r_err))
			end
		end
	)
	mod:hook(
		BotBehaviorExtension,
		"_init_blackboard_components",
		function(func, self, blackboard, physics_world, gestalts_or_nil)
			local unit = self._unit
			if MulePickup.set_physics_world then
				MulePickup.set_physics_world(physics_world)
			end
			local had_ranged = gestalts_or_nil and gestalts_or_nil.ranged ~= nil
			local injected
			gestalts_or_nil, injected = GestaltInjector.inject(gestalts_or_nil, unit)
			if injected then
				_debug_log(
					"gestalt_inject:" .. Debug.unit_label(unit),
					0,
					"injected default bot_gestalts (ranged=killshot, melee=linesman)",
					nil,
					"info"
				)
			elseif had_ranged then
				_debug_log(
					"gestalt_skip:" .. Debug.unit_label(unit),
					0,
					"bot already has gestalts (ranged=" .. tostring(gestalts_or_nil.ranged) .. ")"
				)
			end
			return func(self, blackboard, physics_world, gestalts_or_nil)
		end
	)

	mod:hook_safe(BotBehaviorExtension, "update", function(self, unit)
		UpdateDispatcher.dispatch(self, unit)
	end)
end)

-- DMF keybind `skill_dashboard_keybind` (function_call) lands here.
mod.toggle_skill_dashboard = function()
	SkillDashboard.toggle_from_keybind()
end

mod:command("bb_skill", "Open or close the BetterBots skill dashboard", function()
	local ok, reason = SkillDashboard.toggle()
	if not ok and reason then
		mod:echo("BetterBots: skill dashboard is not available right now (" .. reason .. ")")
	end
end)

mod:command("bb_skill_report", "Open the BetterBots skill report (HTML) in your browser", function()
	local SkillReport = Modules.SkillReport
	if not SkillReport then
		mod:echo("BetterBots: skill report is not available")
		return
	end

	SkillReport.open()
end)

mod:command("bb_log", "Copy a BetterBots log report to paste into a bug report", function()
	local _, message = _log_report:share()
	mod:echo(message)
end)

-- Custom bot profiles (#84): lists loaded profiles and every validation error.
-- `/bb_profiles reload` rereads the file; the settings dropdowns only change after a restart.
mod:command(
	"bb_profiles",
	"List BetterBots custom bot profiles and their errors (reload: reread the file)",
	function(arg)
		local UserProfiles = Modules.UserProfiles
		if arg == "reload" then
			UserProfiles.load()
			mod:echo("BetterBots: custom bot profiles reloaded; restart the game to update the bot slot lists")
		end
		local lines = UserProfiles.report_lines()
		for i = 1, #lines do
			mod:echo(lines[i])
		end
	end
)

mod:command("bb_perf", "Show and clear BetterBots timing stats for the current session", function()
	Perf.sync_setting()

	local report = Perf.report_and_reset()
	if not report then
		if Perf.is_enabled() then
			mod:echo("bb-perf: no samples yet")
		else
			mod:echo("bb-perf: no samples — enable 'per-frame timing' in mod settings")
		end
		return
	end

	local lines = Perf.format_report_lines(report, "bb-perf:")
	for i = 1, #lines do
		mod:echo(lines[i])
	end
end)

local function _auto_dump_perf_report()
	local report = Perf.report_and_reset()
	if not report or report.bot_frames <= 0 then
		return
	end

	local lines = Perf.format_report_lines(report, "bb-perf:auto:")
	for i = 1, #lines do
		mod:echo(lines[i])
	end
end

mod:command("bb_reset", "Reset all BetterBots settings to their default values", function()
	local failures = {}
	for setting_id, default_value in pairs(Settings.DEFAULTS) do
		local ok, err = pcall(function()
			mod:set(setting_id, default_value, true)
		end)
		if not ok then
			local entry = setting_id
			if err ~= nil then
				entry = entry .. " (" .. tostring(err) .. ")"
			end
			failures[#failures + 1] = entry
		end
	end

	-- Always attempt to persist, even on partial failure — keeping the successful
	-- resets on disk is better than losing them alongside the failed ones.
	local save_ok = true
	local dmf_module = rawget(_G, "dmf")
	if type(dmf_module) == "table" and type(dmf_module.save_unsaved_settings_to_file) == "function" then
		save_ok = pcall(function()
			dmf_module.save_unsaved_settings_to_file()
		end)
	end

	if #failures == 0 and save_ok then
		mod:echo("BetterBots: all settings reset to defaults")
	elseif #failures == 0 then
		mod:echo("BetterBots: settings reset to defaults, but saving to disk failed — they may revert next launch")
	else
		mod:echo("BetterBots: reset partially failed: " .. table.concat(failures, ", "))
	end
end)

mod.update = Perf.timed("BetterBots:update", function()
	Autopilot.update()
	if SkillAdaptation.update() then
		HumanLikeness.patch_bot_settings(_bot_settings)
	end
end)

function mod.on_game_state_changed(status, state)
	if status == "enter" and state == "GameplayStateRun" then
		_refresh_debug_log_level()
		Perf.enter_run()
		BotProfiles.reset()
		ComWheelResponse.reset()
		TeamCooldown.reset()
		Modules.GrenadeTactics.reset()
		-- The auto timing profile follows mission difficulty, which only exists once
		-- the mission's managers are up, so the load-time patch can be stale.
		SkillAdaptation.start_mission()
		HumanLikeness.patch_bot_settings(_bot_settings)
		for key in pairs(_fallback_queue_dumped_by_key) do
			_fallback_queue_dumped_by_key[key] = nil
		end
		for unit in pairs(_decision_context_cache_by_unit) do
			_decision_context_cache_by_unit[unit] = nil
		end
		for unit in pairs(_resolve_decision_cache_by_unit) do
			_resolve_decision_cache_by_unit[unit] = nil
		end
		for unit in pairs(_resolve_decision_cache_hits_logged_by_unit) do
			_resolve_decision_cache_hits_logged_by_unit[unit] = nil
		end
		for unit in pairs(_suppression_cache_by_unit) do
			_suppression_cache_by_unit[unit] = nil
		end
		for unit in pairs(_grenade_state_by_unit) do
			_grenade_state_by_unit[unit] = nil
		end
		_debug_log("state:GameplayStateRun", _fixed_time(), "entered GameplayStateRun")
		EventLog.set_enabled(mod:get(EVENT_LOG_SETTING_ID) == true)
		EventLog.start_session(_fixed_time())
		_session_start_state.emitted = false
		for unit in pairs(_last_snapshot_t_by_unit) do
			_last_snapshot_t_by_unit[unit] = nil
		end
	end

	if status == "exit" and state == "GameplayStateRun" then
		_auto_dump_perf_report()
		EventLog.end_session()
		local record = SkillAdaptation.end_mission()
		if record and SkillHistory then
			SkillHistory.append(record)
		end
	end
end

function mod.on_setting_changed(setting_id)
	if setting_id == DEBUG_SETTING_ID then
		_refresh_debug_log_level()
	end

	if TIMING_SETTING_IDS[setting_id] then
		HumanLikeness.patch_bot_settings(_bot_settings)
	end

	-- Outside every timed boundary, so a toggle starts or stops timing cleanly.
	if setting_id == PERF_SETTING_ID then
		Perf.sync_setting()
	end

	if setting_id == "enable_bot_grimoire_pickup" then
		MulePickup.patch_pickups()
		MulePickup.sync_live_bot_groups()
	end

	if setting_id == "enable_pocketable_support" then
		PocketablePickup.patch_pickups()
		MulePickup.sync_live_bot_groups()
	end

	if setting_id == "enable_melee_improvements" then
		MeleeMetaData.sync_all()
	end

	if setting_id == "enable_ranged_improvements" then
		RangedMetaData.sync_all()
	end

	if setting_id == "enable_team_cooldown" then
		TeamCooldown.reset()
	end
end

Debug.register_commands()
ScenarioHarness.register_commands()
_refresh_debug_log_level()

-- Re-enable EventLog after hot-reload if we're mid-session.
if mod:get(EVENT_LOG_SETTING_ID) == true then
	local bots = Debug.collect_alive_bots()
	if bots and #bots > 0 then
		EventLog.set_enabled(true)
		EventLog.start_session(_fixed_time())
		_session_start_state.emitted = false
	end
end

mod:echo("BetterBots loaded")
_debug_log("startup:logging", 0, "logging enabled (level=" .. LogLevels.level_name(_log_level) .. ")", nil, "debug")

-- Emit a concise startup summary of the highest-signal behavior settings.
-- This is intentionally not a full config dump; keep it small and update
-- docs/dev/logging.md when changing the included fields.
if _debug_enabled() then
	local parts = {
		"preset=" .. Settings.resolve_preset(),
		"sprint_dist=" .. Settings.sprint_follow_distance(),
		"chase_range=" .. Settings.special_chase_penalty_range(),
		"tag_bonus=" .. Settings.player_tag_bonus(),
		"horde_bias=" .. Settings.melee_horde_light_bias(),
		"smart_targeting=" .. tostring(Settings.is_feature_enabled("smart_targeting")),
		"dh_avoidance=" .. tostring(Settings.is_feature_enabled("daemonhost_avoidance")),
	}
	_debug_log("startup:settings", 0, "settings: " .. table.concat(parts, ", "), nil, "info")
end

-- timed_dodge.lua — bots dodge the enemy melee swings they cannot block, timed to the swing.
--
-- Vanilla bots dodge at random: while an enemy swings at them, every 0.5-2 s a check may
-- start a dodge at a random moment of the next 0.5 s (bt_bot_melee_action.lua:509-579).
-- Unblockable oobb/broadphase swings and swings with aoe_threat_timing also raise an aoe
-- threat that starts a dodge at a random moment up to 0.5 s after it is created
-- (bt_melee_attack_action.lua:322-331, bot_group.lua:150-178). A dodge already running when
-- the dodge window opens counts as too early and does not count
-- (bt_melee_attack_action.lua:644-662).
--
-- With the feature on, each swing aimed at a bot is planned when its hit time is set: the
-- bot dodges LEAD_MIN_S..LEAD_MAX_S before the hit (sweeps: SWEEP_LEAD_MIN_S..SWEEP_LEAD_MAX_S)
-- and never before the dodge window opens,
-- when the swing is unblockable for it (block.lua:103-138), its weapon has no block input or
-- cannot block from that angle (block.lua:84-96), or the block would break its stamina
-- (block.lua:162-178, 236-238; stamina.lua:14-27). A swing the bot's parry special takes
-- stays with the parry (melee_attack_choice.lua, #33). The dodge goes through the bot's aoe
-- threat, the channel vanilla dodges use: BotUnitInput dodges and steers along
-- escape_direction while dodge_t < t < expires (bot_unit_input.lua:303-311). Vanilla's
-- random dodge and its aoe threat for the targeted bot are switched off; other bots near
-- the swing still get vanilla's threat.
--
-- The same hook records each swing's hit time per targeted bot, which perfect_block.lua reads
-- to time the bot's block. Only BtMeleeAttackAction registers melee attackers
-- (bt_melee_attack_action.lua:524-528, attack_intensity.lua:45), so every attacker a bot
-- blocks against has a recorded hit time.
--
-- A dodge that runs inside the window counts for the whole swing (target_dodged_during_attack,
-- bt_melee_attack_action.lua:644-658): weapon-reach swings then shrink their reach to 2.4 m and
-- their cone to 0.94 (minion_attack.lua:1358-1360, 1384-1399), oobb swings shrink their box
-- (minion_attack.lua:1442-1450), and the attacker stops turning after the bot
-- (bt_melee_attack_action.lua:638-639). Whether the swing misses then depends on how far the
-- bot got by the hit. A dodge covers 2.25-2.75 m in 0.35-0.4 s
-- (archetype_dodge_templates.lua:4-5, 41-42, 78-79, 115-116), so these swings get the earliest
-- start the window allows. Sweeps check Dodge.is_dodging on every hit instead
-- (minion_attack.lua:1024-1046); a dodge runs 0.35-0.4 s plus 0-0.25 s linger
-- (archetype_dodge_templates.lua:153-218), so a start at most SWEEP_LEAD_MAX_S before the
-- sweep still covers it.

local M = {}

local _mod
local _debug_log
local _unit_label
local _debug_enabled
local _is_enabled
local _is_tracking_enabled
local _defense_special_covers
local _bot_performance
local _random = math.random

local MINION_HOOK_SENTINEL = "__bb_timed_dodge_minion_installed"
local BOT_MELEE_HOOK_SENTINEL = "__bb_timed_dodge_bot_melee_installed"

local LEAD_MIN_S = 0.3
local LEAD_MAX_S = 0.4
local SWEEP_LEAD_MIN_S = 0.12
local SWEEP_LEAD_MAX_S = 0.28
-- Start the dodge this long after the window opens, so the window opens before the dodge.
local WINDOW_MARGIN_S = 0.1
-- Long enough for BotUnitInput to see the threat on the next frames; short enough that the
-- bot neither dodges twice nor keeps steering after the dodge.
local DODGE_HOLD_S = 0.2
-- Vanilla's escape test distance (bt_bot_melee_action.lua:506).
local ESCAPE_TEST_DISTANCE = 2.25
-- Dodge.check refuses a move that points forward (dodge.lua:62-70); the margin covers the
-- look rotation turning between this check and the dodge input.
local MAX_FORWARD_DOT = -0.2
-- block.lua:26-29
local DEFAULT_BLOCK_ANGLES = { inner = 0.33 * math.pi, outer = math.pi }
local BLOCK_ANGLE_DISTANCE_SQUARED_EPSILON = 0.01

local ENGINE_PATHS = {
	block = "scripts/utilities/attack/block",
	stamina = "scripts/utilities/attack/stamina",
	weapon_template = "scripts/utilities/weapon/weapon_template",
	nav_queries = "scripts/utilities/nav_queries",
}
local _engine_modules = {}

-- The attacker whose run() is in progress, so the aoe threat hook knows the swing.
local _running_unit
local _running_target

-- bot unit -> { [attacker unit] = hit time } for the swings aimed at that bot.
local _incoming = setmetatable({}, { __mode = "k" })
-- A recorded hit this far in the past still counts as landing now; sweeps keep
-- start_sweep_t while they sweep (bt_melee_attack_action.lua:534-578).
local IN_PROGRESS_S = 1
-- Evaded and total timed dodges per bot, for the outcome log.
local _outcomes = setmetatable({}, { __mode = "k" })
-- bot unit -> { [attacker unit] = attacker scratchpad } for each planned dodge whose
-- outcome is still open; Damage.deal_damage marks the swing as having hit the bot.
local _open_dodges = setmetatable({}, { __mode = "k" })
local DAMAGE_HOOK_SENTINEL = "__bb_timed_dodge_damage_installed"

local function _engine(name)
	local module = _engine_modules[name]
	if not module then
		module = require(ENGINE_PATHS[name])
		_engine_modules[name] = module
	end

	return module
end

local function _is_bot(unit)
	local player_unit_spawn = Managers.state.player_unit_spawn
	local player = unit and player_unit_spawn and player_unit_spawn:owner(unit)

	return player ~= nil and not player:is_human_controlled()
end

local function _bot_threat(bot_unit)
	local group_extension = ScriptUnit.has_extension(bot_unit, "group_system")
	local bot_group_data = group_extension and group_extension:bot_group_data()

	return bot_group_data and bot_group_data.aoe_threat
end

local function _flat_normalized(x, y)
	local length = math.sqrt(x * x + y * y)
	if length < 0.0001 then
		return nil
	end

	return x / length, y / length
end

-- block.lua:355-389 (_calculate_block_angle), on flat x/y.
local function _block_angle(bot_position, attacker_position, forward_x, forward_y)
	local x = attacker_position.x - bot_position.x
	local y = attacker_position.y - bot_position.y
	if x * x + y * y < BLOCK_ANGLE_DISTANCE_SQUARED_EPSILON then
		return 0
	end

	local to_x, to_y = _flat_normalized(x, y)
	local dot = math.max(-1, math.min(1, to_x * forward_x + to_y * forward_y))

	return math.acos(dot)
end

-- Stamina one block of this swing costs, mirroring Block.attempt_block_break
-- (block.lua:162-178, 307-345) and Stamina.drain (stamina.lua:20-23). nil when the weapon
-- cannot block the swing from this angle (Block.is_blocking, block.lua:84-96).
local function _block_cost(weapon_template, stamina_template, buff_extension, damage_profile, angle)
	local cost_group = stamina_template and (stamina_template.block_cost_melee or stamina_template.block_cost_default)
	if not cost_group then
		return nil
	end

	local weapon_angles = weapon_template.block_angles
	local angles = weapon_angles and (weapon_angles.melee or weapon_angles.default) or DEFAULT_BLOCK_ANGLES
	local inner = angles.inner and angle <= angles.inner
	if not inner and not (angles.outer and angle <= angles.outer) then
		return nil
	end

	local cost = inner and cost_group.inner or cost_group.outer
	if not cost then
		return nil
	end

	local multiplier = damage_profile.block_cost_multiplier or 1
	if buff_extension then
		local stat_buffs = buff_extension:stat_buffs()
		multiplier = multiplier
			* (stat_buffs.block_cost_multiplier or 1)
			* (damage_profile.unblockable and stat_buffs.block_unblockable_cost_multiplier or 1)
			* (stat_buffs.block_cost_modifier or 1)
			* (stat_buffs.stamina_cost_multiplier or 1)
	end

	return cost * multiplier
end

-- Why the bot must dodge this swing, or nil when blocking it is fine.
local function _dodge_reason(bot_unit, attacker_position, bot_position, forward_x, forward_y, breed, damage_profile)
	local WeaponTemplate, Block, Stamina = _engine("weapon_template"), _engine("block"), _engine("stamina")
	local unit_data_extension = ScriptUnit.has_extension(bot_unit, "unit_data_system")
	local weapon_action_component = unit_data_extension:read_component("weapon_action")
	local weapon_template = WeaponTemplate.current_weapon_template(weapon_action_component)
	if not weapon_template or _defense_special_covers(weapon_template, breed) then
		return nil
	end

	local buff_extension = ScriptUnit.has_extension(bot_unit, "buff_system")
	if not Block.attack_is_blockable(damage_profile, "melee", bot_unit, weapon_template, buff_extension) then
		return "unblockable"
	end

	-- Bots block through the weapon's block input (bt_bot_melee_action.lua:107).
	if not (weapon_template.action_inputs and weapon_template.action_inputs.block) then
		return "no_block"
	end

	-- Braced slab shields block for free and warp-charge blocks cost peril, not stamina
	-- (block.lua:191-196).
	local actions = weapon_template.actions
	local current_action = actions and actions[weapon_action_component.current_action_name]
	if
		(current_action and current_action.block_goes_brrr)
		or (buff_extension and buff_extension:has_keyword("block_gives_warp_charge"))
	then
		return nil
	end

	local weapon_extension = ScriptUnit.has_extension(bot_unit, "weapon_system")
	local angle = _block_angle(bot_position, attacker_position, forward_x, forward_y)
	local cost =
		_block_cost(weapon_template, weapon_extension:stamina_template(), buff_extension, damage_profile, angle)
	if not cost then
		return "no_block"
	end

	local current_stamina = Stamina.current_and_max_value(
		bot_unit,
		unit_data_extension:read_component("stamina"),
		unit_data_extension:archetype().stamina
	)
	if current_stamina <= cost then
		return "block_break"
	end

	return nil
end

local function _escape_clear(nav_world, traverse_logic, bot_position, x, y)
	local to =
		Vector3(bot_position.x + x * ESCAPE_TEST_DISTANCE, bot_position.y + y * ESCAPE_TEST_DISTANCE, bot_position.z)

	return _engine("nav_queries").ray_can_go(nav_world, bot_position, to, traverse_logic, 1, 1)
end

-- Back-diagonal to either side of the attacker, then straight away, then back-diagonal and
-- straight back in the bot's look frame. Returns the flat direction and its label.
local function _escape_direction(bot_unit, bot_position, attacker_position, forward_x, forward_y)
	local navigation_extension = ScriptUnit.has_extension(bot_unit, "navigation_system")
	local nav_world, traverse_logic = navigation_extension:nav_world(), navigation_extension:traverse_logic()
	local away_x, away_y = _flat_normalized(bot_position.x - attacker_position.x, bot_position.y - attacker_position.y)
	away_x, away_y = away_x or -forward_x, away_y or -forward_y
	local side = _random() < 0.5 and 1 or -1
	local right_x, right_y = forward_y, -forward_x

	for i = 1, 6 do
		local x, y, label
		if i <= 2 then
			local s = i == 1 and side or -side
			x, y = _flat_normalized(away_x - s * away_y, away_y + s * away_x)
			label = "side"
		elseif i == 3 then
			x, y, label = away_x, away_y, "away"
		elseif i <= 5 then
			local s = i == 4 and side or -side
			x, y = _flat_normalized(s * right_x - forward_x, s * right_y - forward_y)
			label = "back_side"
		else
			x, y, label = -forward_x, -forward_y, "back"
		end

		if
			x * forward_x + y * forward_y <= MAX_FORWARD_DOT
			and _escape_clear(nav_world, traverse_logic, bot_position, x, y)
		then
			return x, y, label
		end
	end

	return nil
end

local function _try_dodge(self, attacker_unit, breed, scratchpad, action_data, bot_unit, t)
	local threat = _bot_threat(bot_unit)
	if not threat or t < threat.expires then
		return
	end

	local bot_position = POSITION_LOOKUP[bot_unit]
	local attacker_position = POSITION_LOOKUP[attacker_unit]
	local unit_data_extension = ScriptUnit.has_extension(bot_unit, "unit_data_system")
	local forward = Quaternion.forward(unit_data_extension:read_component("first_person").rotation)
	local forward_x, forward_y = _flat_normalized(forward.x, forward.y)
	if not forward_x then
		return
	end

	local damage_profile = self:_extract_override_damage_data(scratchpad, action_data) or action_data.damage_profile
	local reason = _dodge_reason(bot_unit, attacker_position, bot_position, forward_x, forward_y, breed, damage_profile)
	if not reason then
		return
	end

	local x, y, label = _escape_direction(bot_unit, bot_position, attacker_position, forward_x, forward_y)
	if not x then
		if _debug_enabled() then
			_debug_log(
				"timed_dodge_blocked:" .. _unit_label(bot_unit),
				t,
				"timed dodge skipped: no clear escape (reason="
					.. reason
					.. ", attacker="
					.. tostring(breed.name)
					.. ", bot="
					.. _unit_label(bot_unit)
					.. ")"
			)
		end
		return
	end

	threat.expires = t + DODGE_HOLD_S
	threat.dodge_t = t
	threat.escape_direction:store(Vector3(x, y, 0))
	scratchpad.__bb_td_dodged = true
	scratchpad.__bb_td_bot = bot_unit
	scratchpad.__bb_td_hit = nil
	local open = _open_dodges[bot_unit]
	if not open then
		open = setmetatable({}, { __mode = "k" })
		_open_dodges[bot_unit] = open
	end
	open[attacker_unit] = scratchpad

	if _debug_enabled() then
		_debug_log(
			"timed_dodge:" .. _unit_label(bot_unit),
			t,
			string.format(
				"timed dodge (reason=%s, attacker=%s, lead=%.2f, dir=%s, bot=%s)",
				reason,
				tostring(breed.name),
				scratchpad.__bb_td_hit_t - t,
				label,
				_unit_label(bot_unit)
			)
		)
	end
end

local function _close_dodge(attacker_unit, scratchpad)
	local open = _open_dodges[scratchpad.__bb_td_bot]
	if open then
		open[attacker_unit] = nil
	end
	scratchpad.__bb_td_dodged, scratchpad.__bb_td_bot, scratchpad.__bb_td_hit = nil, nil, nil
end

-- Damage the planned attacker deals the bot while its dodge is open (attack.lua:545 calls
-- Damage.deal_damage for every hit past block and dodge). The swing's successful_dodge flag
-- cannot tell: a sweep sets it for whichever unit dodges first (minion_attack.lua:1045-1049,
-- 1524-1527), and a multi-hit attack keeps it set for its later swings
-- (bt_melee_attack_action.lua:553-566, 613-616).
function M.on_damage_dealt(unit, attacking_unit)
	local open = _open_dodges[unit]
	local scratchpad = open and attacking_unit and open[attacking_unit]
	if scratchpad then
		scratchpad.__bb_td_hit = true
	end
end

-- Confirmation: a swing evaded when it dealt the planned bot no damage by its end. The
-- distance at the hit tells a dodge that fell short (inside the 2.4 m dodge reach) from one
-- the swing never reached. Bot performance tracking counts every outcome.
local function _record_outcome(attacker_unit, scratchpad, breed, t)
	local target_unit = scratchpad.__bb_td_bot
	local evaded = not scratchpad.__bb_td_hit
	_close_dodge(attacker_unit, scratchpad)
	if _bot_performance then
		_bot_performance.count(target_unit, "timed_dodges")
		if evaded then
			_bot_performance.count(target_unit, "timed_dodges_evaded")
		end
	end
	if not _debug_enabled() then
		return
	end

	local outcome = evaded and "evaded" or "not evaded"
	local attacker_position, bot_position = POSITION_LOOKUP[attacker_unit], POSITION_LOOKUP[target_unit]
	local distance = attacker_position
			and bot_position
			and math.sqrt((attacker_position.x - bot_position.x) ^ 2 + (attacker_position.y - bot_position.y) ^ 2)
		or -1
	local counts = _outcomes[target_unit]
	if not counts then
		counts = { evaded = 0, total = 0 }
		_outcomes[target_unit] = counts
	end
	counts.total = counts.total + 1
	if evaded then
		counts.evaded = counts.evaded + 1
	end

	_debug_log(
		"timed_dodge_outcome:" .. outcome .. ":" .. _unit_label(target_unit),
		t,
		"timed dodge "
			.. outcome
			.. " (attacker="
			.. tostring(breed.name)
			.. ", bot="
			.. _unit_label(target_unit)
			.. string.format(", dist=%.1f", distance)
			.. ", evaded "
			.. counts.evaded
			.. "/"
			.. counts.total
			.. ")"
	)
end

local function _track_incoming(attacker_unit, scratchpad, hit_t, target_unit)
	local tracked_target = scratchpad.__bb_td_in_target
	local hits = tracked_target and _incoming[tracked_target]
	if hits then
		hits[attacker_unit] = nil
	end

	scratchpad.__bb_td_in_target = target_unit
	scratchpad.__bb_td_in_hit_t = hit_t
	if not hit_t or not target_unit or not _is_bot(target_unit) then
		return
	end

	hits = _incoming[target_unit]
	if not hits then
		hits = {}
		_incoming[target_unit] = hits
	end
	hits[attacker_unit] = hit_t
end

-- Earliest hit time of the swings aimed at bot_unit that have not landed more than
-- IN_PROGRESS_S ago, and its attacker; nil when none is known.
function M.next_incoming_hit_t(bot_unit, t)
	local hits = _incoming[bot_unit]
	if not hits then
		return nil
	end

	local best_t, best_attacker
	for attacker_unit, hit_t in pairs(hits) do
		if hit_t < t - IN_PROGRESS_S then
			hits[attacker_unit] = nil
		elseif not best_t or hit_t < best_t then
			best_t, best_attacker = hit_t, attacker_unit
		end
	end

	return best_t, best_attacker
end

-- A swing cut short (stagger, death) has no outcome.
function M.on_attack_leave(attacker_unit, scratchpad)
	_track_incoming(attacker_unit, scratchpad, nil, nil)
	if scratchpad.__bb_td_dodged then
		_close_dodge(attacker_unit, scratchpad)
	end
end

M.is_bot = _is_bot

function M.on_attack_run(self, unit, breed, scratchpad, action_data, t)
	local is_sweep = action_data.attack_type == "sweep"
	local hit_t = is_sweep and scratchpad.start_sweep_t or scratchpad.attack_timing
	local target_unit = scratchpad.perception_component.target_unit
	if hit_t ~= scratchpad.__bb_td_in_hit_t or target_unit ~= scratchpad.__bb_td_in_target then
		_track_incoming(unit, scratchpad, hit_t, target_unit)
	end

	if action_data.ignore_dodge or not _is_enabled() then
		return
	end

	local planned_hit_t = scratchpad.__bb_td_hit_t
	if scratchpad.__bb_td_dodged and t >= scratchpad.__bb_td_outcome_t then
		_record_outcome(unit, scratchpad, breed, t)
	end

	if not hit_t then
		return
	end

	if hit_t ~= planned_hit_t then
		local lead_min, lead_max = LEAD_MIN_S, LEAD_MAX_S
		if is_sweep then
			lead_min, lead_max = SWEEP_LEAD_MIN_S, SWEEP_LEAD_MAX_S
		end
		local dodge_t = hit_t - (lead_min + _random() * (lead_max - lead_min))
		local dodge_window = scratchpad.dodge_window
		if dodge_window and not scratchpad.entered_dodge_window then
			dodge_t = math.max(dodge_t, dodge_window + WINDOW_MARGIN_S)
		end

		scratchpad.__bb_td_hit_t = hit_t
		scratchpad.__bb_td_dodge_t = dodge_t
		scratchpad.__bb_td_outcome_t = is_sweep and scratchpad.stop_sweep_t or hit_t
		scratchpad.__bb_td_decided = nil
	end

	if scratchpad.__bb_td_decided or t < scratchpad.__bb_td_dodge_t then
		return
	end

	scratchpad.__bb_td_decided = true
	if _is_bot(target_unit) then
		_try_dodge(self, unit, breed, scratchpad, action_data, target_unit, t)
	end
end

function M.init(deps)
	_mod = deps.mod
	_debug_log = deps.debug_log
	_unit_label = deps.unit_label
	_debug_enabled = deps.debug_enabled
	_is_enabled = deps.is_enabled
	_is_tracking_enabled = deps.is_tracking_enabled or deps.is_enabled
	_defense_special_covers = deps.defense_special_covers
	_bot_performance = deps.bot_performance
	_random = deps.random or math.random
	_engine_modules = {
		block = deps.block,
		stamina = deps.stamina,
		weapon_template = deps.weapon_template,
		nav_queries = deps.nav_queries,
	}
end

-- Called from the bt_melee_attack_action hook_require in BetterBots.lua.
function M.install_minion_attack_hooks(BtMeleeAttackAction)
	if not BtMeleeAttackAction or rawget(BtMeleeAttackAction, MINION_HOOK_SENTINEL) == M then
		return
	end

	BtMeleeAttackAction[MINION_HOOK_SENTINEL] = M

	_mod:hook(BtMeleeAttackAction, "run", function(func, self, unit, breed, blackboard, scratchpad, action_data, dt, t)
		if not _is_tracking_enabled() then
			return func(self, unit, breed, blackboard, scratchpad, action_data, dt, t)
		end

		if _is_enabled() then
			_running_unit = unit
			_running_target = scratchpad.perception_component.target_unit
		end
		local result, extra = func(self, unit, breed, blackboard, scratchpad, action_data, dt, t)
		_running_unit, _running_target = nil, nil
		M.on_attack_run(self, unit, breed, scratchpad, action_data, t)

		return result, extra
	end)

	_mod:hook_safe(BtMeleeAttackAction, "leave", function(_self, unit, _breed, _blackboard, scratchpad)
		M.on_attack_leave(unit, scratchpad)
	end)

	-- The swing's own target gets the timed dodge instead of vanilla's random-timed one.
	_mod:hook(BtMeleeAttackAction, "_create_bot_aoe_threat", function(func, self, unit, action_data, duration)
		local threat = unit == _running_unit
			and not action_data.ignore_dodge
			and _is_bot(_running_target)
			and _bot_threat(_running_target)
		if not threat then
			return func(self, unit, action_data, duration)
		end

		local expires = threat.expires
		threat.expires = math.huge
		local ok, err = pcall(func, self, unit, action_data, duration)
		threat.expires = expires
		if not ok then
			error(err, 0)
		end
	end)
end

-- Called from the scripts/utilities/attack/damage hook_require in BetterBots.lua.
function M.install_damage_hooks(Damage)
	if not Damage or rawget(Damage, DAMAGE_HOOK_SENTINEL) == M then
		return
	end

	Damage[DAMAGE_HOOK_SENTINEL] = M

	_mod:hook_safe(Damage, "deal_damage", function(unit, _breed, attacking_unit)
		M.on_damage_dealt(unit, attacking_unit)
	end)
end

-- Called from the consolidated bt_bot_melee_action hook_require in BetterBots.lua (#67).
function M.install_bot_melee_hooks(BtBotMeleeAction)
	if not BtBotMeleeAction or rawget(BtBotMeleeAction, BOT_MELEE_HOOK_SENTINEL) == M then
		return
	end

	BtBotMeleeAction[BOT_MELEE_HOOK_SENTINEL] = M

	_mod:hook(BtBotMeleeAction, "_update_dodge", function(func, self, unit, scratchpad, target_unit, t)
		if _is_enabled() then
			return
		end

		return func(self, unit, scratchpad, target_unit, t)
	end)
end

return M

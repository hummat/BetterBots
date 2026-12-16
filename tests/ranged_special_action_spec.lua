local test_helper = require("tests.test_helper")
local RangedSpecialAction = dofile("scripts/mods/BetterBots/ranged_special_action.lua")

local _extensions = {}
local _blackboards = {}
local _debug_logs = {}
local _saved_globals = {}

setup(function()
	_saved_globals.ScriptUnit = rawget(_G, "ScriptUnit")
	_saved_globals.BLACKBOARDS = rawget(_G, "BLACKBOARDS")
	_saved_globals.Armor = rawget(_G, "Armor")

	rawset(_G, "ScriptUnit", {
		has_extension = function(unit, system_name)
			local exts = _extensions[unit]
			return exts and exts[system_name] or nil
		end,
	})

	rawset(
		_G,
		"BLACKBOARDS",
		setmetatable({}, {
			__index = function(_, unit)
				return _blackboards[unit]
			end,
		})
	)
end)

teardown(function()
	rawset(_G, "ScriptUnit", _saved_globals.ScriptUnit)
	rawset(_G, "BLACKBOARDS", _saved_globals.BLACKBOARDS)
	rawset(_G, "Armor", _saved_globals.Armor)
end)

local function reset(opts)
	opts = opts or {}

	for unit in pairs(_extensions) do
		_extensions[unit] = nil
	end
	for unit in pairs(_blackboards) do
		_blackboards[unit] = nil
	end
	_debug_logs = {}

	RangedSpecialAction.init({
		unit_label = tostring,
		debug_log = function(key, fixed_t, message)
			_debug_logs[#_debug_logs + 1] = {
				key = key,
				fixed_t = fixed_t,
				message = message,
			}
		end,
		debug_enabled = function()
			return true
		end,
		fixed_time = function()
			return 21
		end,
		bot_slot_for_unit = function()
			return 4
		end,
		ARMOR_TYPE_ARMORED = 2,
		ARMOR_TYPE_SUPER_ARMOR = 6,
		is_enabled = function()
			return true
		end,
		rippergun_bayonet_distance = opts.rippergun_bayonet_distance,
		ranged_bash_distance = opts.ranged_bash_distance,
		shared_rules = dofile("scripts/mods/BetterBots/shared_rules.lua"),
		is_extended_specials_enabled = opts.extended and function()
			return true
		end or nil,
	})
end

local function find_debug_log(pattern)
	for i = 1, #_debug_logs do
		if string.find(_debug_logs[i].message, pattern, 1, true) then
			return _debug_logs[i]
		end
	end

	return nil
end

local function mount_bot(unit, template_name, special_active)
	_extensions[unit] = {
		unit_data_system = test_helper.make_player_unit_data_extension({
			inventory = { wielded_slot = "slot_secondary" },
			slot_secondary = { special_active = special_active == true },
			weapon_action = { template_name = template_name },
		}),
	}
end

local function mount_target(unit, breed)
	_extensions[unit] = {
		unit_data_system = test_helper.make_minion_unit_data_extension(breed),
	}
end

local function set_target(bot_unit, target_unit, target_distance)
	_blackboards[bot_unit] = {
		perception = {
			target_enemy = target_unit,
			target_enemy_distance = target_distance,
		},
	}
end

-- Stakethrower bot: faith pool, act-of-faith costs per slot, and the engine's verdict on
-- special_action (the bless condition: clip loaded, no armed bolt, bare cost).
local function mount_sister_crossbow(unit, opts)
	mount_bot(unit, "crossbow_p1_m1", opts.special_active)
	_extensions[unit].weapon_system = {
		action_input_is_currently_valid = function(_, component_name, action_input)
			return component_name == "weapon_action"
				and action_input == "special_action"
				and opts.special_valid ~= false
		end,
	}
	_extensions[unit].ability_system = test_helper.make_player_ability_extension({
		overrides = {
			remaining_ability_resource = function()
				return opts.faith
			end,
			has_enough_ability_resource = function(_, _ability_type, resource_needed)
				return resource_needed <= opts.faith, resource_needed
			end,
			get_ability_resource_cost_per_use = function(_, ability_type)
				return ability_type == "combat_ability" and opts.combat_cost or 0
			end,
		},
	})
end

describe("ranged_special_action", function()
	before_each(function()
		reset()
	end)

	it("rewrites supported shotgun fire into special_action for armored elite targets", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "shotgun_p1_m1", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit)

		local action_input, raw_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)

		assert.equals("special_action", action_input)
		assert.is_nil(raw_input)
	end)

	it("does not rewrite unsupported shotgun templates", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "shotgun_p2_m1", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit)

		local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)

		assert.equals("shoot_pressed", action_input)
	end)

	it("does not rewrite rippergun fire without a close target distance", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "ogryn_rippergun_p1_m1", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit)

		local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)

		assert.equals("shoot_pressed", action_input)
	end)

	it("does not rewrite close rippergun fire for low-value targets", function()
		local bot_unit = "bot_1"
		local target_unit = "poxwalker_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 1
			end,
		})

		mount_bot(bot_unit, "ogryn_rippergun_p1_m3", false)
		mount_target(target_unit, {
			name = "chaos_poxwalker",
			tags = {},
		})
		set_target(bot_unit, target_unit, 2.4)

		local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)

		assert.equals("shoot_pressed", action_input)
	end)

	it("rewrites close rippergun fire into a bayonet stab for armored elite targets", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "ogryn_rippergun_p1_m3", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 2.4)

		local action_input, raw_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)

		assert.equals("stab", action_input)
		assert.is_nil(raw_input)
	end)

	it("does not rewrite rippergun fire into bayonet stabs at range", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "ogryn_rippergun_p1_m3", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 5.1)

		local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)

		assert.equals("shoot_pressed", action_input)
	end)

	it("honors the configured rippergun bayonet distance", function()
		reset({
			rippergun_bayonet_distance = function()
				return 2
			end,
		})

		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "ogryn_rippergun_p1_m3", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 2.4)

		local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)

		assert.equals("shoot_pressed", action_input)
	end)

	it("logs queued rippergun bayonet stabs against the current target breed", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		mount_bot(bot_unit, "ogryn_rippergun_p1_m3", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 2.4)

		RangedSpecialAction.observe_queued_weapon_action(bot_unit, "stab", "shoot_pressed")

		assert.is_truthy(find_debug_log("queued rippergun bayonet for ogryn_rippergun_p1_m3 target=renegade_executor"))
	end)

	it("rewrites close heavy stubber fire into a weapon bash for armored elite targets", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "ogryn_heavystubber_p1_m2", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 2.4)

		local action_input, raw_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot", nil)

		assert.equals("stab", action_input)
		assert.is_nil(raw_input)
	end)

	it("rewrites close thumper fire into a weapon bash for armored elite targets", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "ogryn_thumper_p1_m1", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 2.4)

		local action_input, raw_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)

		assert.equals("bash", action_input)
		assert.is_nil(raw_input)
	end)

	it("does not rewrite heavy stubber flashlight variants into ranged bashes", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "ogryn_heavystubber_p2_m1", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 2.4)

		local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot", nil)

		assert.equals("shoot", action_input)
	end)

	it("honors the configured ranged bash distance", function()
		reset({
			ranged_bash_distance = function()
				return 2
			end,
		})

		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "ogryn_heavystubber_p1_m2", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 2.4)

		local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot", nil)

		assert.equals("shoot", action_input)
	end)

	it("logs queued ranged bashes against the current target breed", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		mount_bot(bot_unit, "ogryn_heavystubber_p1_m3", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 2.4)

		RangedSpecialAction.observe_queued_weapon_action(bot_unit, "stab", "shoot")

		assert.is_truthy(find_debug_log("queued ranged bash for ogryn_heavystubber_p1_m3 target=renegade_executor"))
	end)

	it("rewrites direct human ranged bash fire for armored elite targets", function()
		local cases = {
			{ template = "autogun_p2_m1", fire_input = "shoot", expected_input = "special_action" },
			{ template = "bolter_p1_m1", fire_input = "shoot_pressed", expected_input = "special_action" },
			{ template = "boltpistol_p1_m2", fire_input = "zoom_shoot", expected_input = "special_action" },
			{ template = "flamer_p1_m1", fire_input = "shoot_braced", expected_input = "special_action" },
			{ template = "laspistol_p1_m3", fire_input = "shoot_pressed", expected_input = "special_action_push" },
			{
				template = "stubrevolver_p1_m2",
				fire_input = "shoot_pressed",
				expected_input = "special_action_pistol_whip",
			},
			{ template = "dual_autopistols_p1_m1", fire_input = "shoot", expected_input = "weapon_special" },
		}

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		for _, case in ipairs(cases) do
			local bot_unit = "bot_" .. case.template
			local target_unit = "crusher_" .. case.template

			mount_bot(bot_unit, case.template, false)
			mount_target(target_unit, {
				name = "renegade_executor",
				tags = { elite = true },
			})
			set_target(bot_unit, target_unit, 2.4)

			local action_input, raw_input =
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, case.fire_input, nil)

			assert.equals(case.expected_input, action_input, case.template)
			assert.is_nil(raw_input)
		end
	end)

	it("keeps hold-release ranged bash families on fire while extended specials are off", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})

		mount_bot(bot_unit, "autogun_p3_m1", false)
		set_target(bot_unit, target_unit, 2.4)
		assert.equals("shoot", RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot", nil))

		mount_bot(bot_unit, "shotgun_p2_m1", false)
		set_target(bot_unit, target_unit, 2.4)
		assert.equals("shoot_pressed", RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil))
	end)

	it("logs queued direct human ranged bashes against the current target breed", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		mount_bot(bot_unit, "stubrevolver_p1_m2", false)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit, 2.4)

		RangedSpecialAction.observe_queued_weapon_action(bot_unit, "special_action_pistol_whip", "shoot_pressed")

		assert.is_truthy(find_debug_log("queued ranged bash for stubrevolver_p1_m2 target=renegade_executor"))
	end)

	it("does not rewrite when the shotgun special is already active", function()
		local bot_unit = "bot_1"
		local target_unit = "crusher_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "shotgun_p1_m1", true)
		mount_target(target_unit, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		set_target(bot_unit, target_unit)

		local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)

		assert.equals("shoot_pressed", action_input)
	end)

	it("logs shotgun special arm and spend against the queued target breed", function()
		local bot_unit = "bot_1"
		local first_target = "crusher_1"
		local second_target = "poxwalker_1"

		rawset(_G, "Armor", {
			armor_type = function()
				return 2
			end,
		})

		mount_bot(bot_unit, "shotgun_p1_m1", false)
		mount_target(first_target, {
			name = "renegade_executor",
			tags = { elite = true },
		})
		mount_target(second_target, {
			name = "chaos_poxwalker",
			tags = {},
		})
		set_target(bot_unit, first_target)

		RangedSpecialAction.observe_queued_weapon_action(bot_unit, "special_action", "shoot_pressed")
		assert.is_truthy(find_debug_log("armed shotgun special for shotgun_p1_m1 target=renegade_executor"))

		set_target(bot_unit, second_target)
		RangedSpecialAction.observe_queued_weapon_action(bot_unit, "shoot_pressed", "shoot_pressed")
		assert.is_truthy(find_debug_log("spent shotgun special for shotgun_p1_m1 target=chaos_poxwalker"))
	end)

	describe("extended ranged specials", function()
		local bot_unit = "bot_1"
		local target_unit = "target_1"

		-- Bot with a live weapon action and the engine's verdict on which inputs
		-- are valid right now (action_handler.lua:1110-1144).
		local function mount_extended_bot(template_name, current_action_name, valid_inputs)
			_extensions[bot_unit] = {
				unit_data_system = test_helper.make_player_unit_data_extension({
					inventory = { wielded_slot = "slot_secondary" },
					slot_secondary = { special_active = false },
					weapon_action = {
						template_name = template_name,
						current_action_name = current_action_name or "none",
					},
				}),
				weapon_system = {
					action_input_is_currently_valid = function(_, component_name, action_input)
						return component_name == "weapon_action" and valid_inputs[action_input] == true
					end,
				},
			}
		end

		before_each(function()
			reset({ extended = true })
			rawset(_G, "Armor", {
				armor_type = function()
					return 1
				end,
			})
		end)

		it("bashes with single-input stock bashes and whips against a close elite", function()
			local cases = {
				{ template = "galvanic_rifle_p1_m1", fire = "shoot_pressed", input = "special_action" },
				{ template = "ogryn_thumper_p1_m2", fire = "shoot", input = "bash" },
				{ template = "ogryn_thumper_p1_m3", fire = "zoom_shoot", input = "bash" },
				{ template = "phosphor_pistol_p1_m1", fire = "shoot_pressed", input = "special_action_pistol_whip" },
			}
			mount_target(target_unit, { name = "renegade_executor", tags = { elite = true } })

			for i = 1, #cases do
				local case = cases[i]
				_debug_logs = {}
				mount_extended_bot(case.template, "action_shoot_hip", { [case.input] = true })
				set_target(bot_unit, target_unit, 2)

				local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, case.fire, nil)
				RangedSpecialAction.observe_queued_weapon_action(bot_unit, action_input, case.fire)

				assert.equals(case.input, action_input, case.template)
				assert.is_truthy(find_debug_log("ranged special queued (family="), case.template)
			end
		end)

		it("keeps firing at trash with priority bashes and when the engine rejects the bash", function()
			mount_target(target_unit, { name = "chaos_poxwalker", tags = {} })
			mount_extended_bot("galvanic_rifle_p1_m1", "action_shoot_hip", { special_action = true })
			set_target(bot_unit, target_unit, 2)
			assert.equals(
				"shoot_pressed",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			)

			mount_target(target_unit, { name = "renegade_executor", tags = { elite = true } })
			mount_extended_bot("galvanic_rifle_p1_m1", "action_shoot_hip", {})
			set_target(bot_unit, target_unit, 2)
			assert.equals(
				"shoot_pressed",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			)
		end)

		it("shoves any close non-monster target with the meltagun push", function()
			mount_extended_bot("meltagun_p1_m1", "none", { special_action = true })

			mount_target(target_unit, { name = "chaos_poxwalker", tags = {} })
			set_target(bot_unit, target_unit, 1.5)
			assert.equals(
				"special_action",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_braced", nil)
			)

			mount_target(target_unit, { name = "chaos_spawn", tags = { monster = true } })
			assert.equals(
				"shoot_braced",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_braced", nil)
			)

			mount_target(target_unit, { name = "chaos_poxwalker", tags = {} })
			set_target(bot_unit, target_unit, 4)
			assert.equals(
				"shoot_braced",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_braced", nil)
			)
		end)

		it("winds up the lasgun bayonet and releases it on the next fire request", function()
			mount_target(target_unit, { name = "renegade_berzerker", tags = { elite = true } })
			mount_extended_bot("lasgun_p2_m1", "action_shoot_hip_charged", { special_action_hold = true })
			set_target(bot_unit, target_unit, 2)

			local windup = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			RangedSpecialAction.observe_queued_weapon_action(bot_unit, windup, "shoot_pressed")
			assert.equals("special_action_hold", windup)
			assert.is_truthy(find_debug_log("ranged special windup (family=bayonet, weapon=lasgun_p2_m1"))

			-- The windup is running; the release goes out even if the target is no
			-- longer a priority, because nothing else ends a math.huge windup.
			mount_target(target_unit, { name = "chaos_poxwalker", tags = {} })
			mount_extended_bot(
				"lasgun_p2_m1",
				"action_stab_start",
				{ special_action_light = true, shoot_pressed = true }
			)
			local release = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "zoom_shoot", nil)
			RangedSpecialAction.observe_queued_weapon_action(bot_unit, release, "zoom_shoot")
			assert.equals("special_action_light", release)
			assert.is_truthy(find_debug_log("ranged special released (family=bayonet"))
		end)

		it("releases the helbore slash with the heavy input and waits until it is valid", function()
			mount_target(target_unit, { name = "renegade_berzerker", tags = { elite = true } })
			set_target(bot_unit, target_unit, 2)

			mount_extended_bot("lasgun_p2_m3", "action_slash_start", { shoot_pressed = true })
			assert.equals(
				"shoot_pressed",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			)

			mount_extended_bot("lasgun_p2_m3", "action_slash_start", { special_action_heavy = true })
			assert.equals(
				"special_action_heavy",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			)
		end)

		it("winds up stock bashes on the shotgun, autogun, shield pistol and arc rifle families", function()
			local cases = {
				{ template = "autogun_p3_m2", fire = "shoot", windup = "action_bash_start" },
				{ template = "shotgun_p2_m3", fire = "shoot_pressed", windup = "action_bash_start" },
				{ template = "shotpistol_shield_p1_m1", fire = "shoot_pressed", windup = "action_bash_start" },
				{ template = "arc_rifle_p1_m1", fire = "shoot", windup = "action_bash_start" },
			}
			mount_target(target_unit, { name = "renegade_executor", tags = { elite = true } })

			for i = 1, #cases do
				local case = cases[i]
				mount_extended_bot(case.template, "action_shoot_hip", { special_action_hold = true })
				set_target(bot_unit, target_unit, 2)
				assert.equals(
					"special_action_hold",
					RangedSpecialAction.rewrite_weapon_action_input(bot_unit, case.fire, nil),
					case.template
				)

				mount_extended_bot(case.template, case.windup, { special_action_light = true })
				assert.equals(
					"special_action_light",
					RangedSpecialAction.rewrite_weapon_action_input(bot_unit, case.fire, nil),
					case.template
				)
			end
		end)
	end)

	describe("Stakethrower bless", function()
		local bot_unit = "sister_1"
		local target_unit = "gunner_1"

		before_each(function()
			rawset(_G, "Armor", {
				armor_type = function()
					return 1
				end,
			})
			mount_target(target_unit, {
				name = "renegade_gunner",
				tags = { elite = true },
			})
			set_target(bot_unit, target_unit)
		end)

		it("blesses the next bolt for an elite when faith stays above the Act of Faith reserve", function()
			mount_sister_crossbow(bot_unit, { faith = 80, combat_cost = 65 })

			local action_input = RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			RangedSpecialAction.observe_queued_weapon_action(bot_unit, action_input, "shoot_pressed")

			assert.equals("special_action", action_input)
			assert.is_truthy(
				find_debug_log(
					"queued bless for crossbow_p1_m1 target=renegade_gunner "
						.. "(bot=4, fire_input=shoot_pressed, faith=80, cost=15, reserve=65)"
				)
			)
			-- The armed state lets the following shot spend the blessed bolt.
			assert.equals(
				"shoot_pressed",
				(RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil))
			)
		end)

		it("keeps firing plain bolts when the bless would dip into the reserve", function()
			mount_sister_crossbow(bot_unit, { faith = 79, combat_cost = 65 })
			assert.equals(
				"shoot_pressed",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			)

			mount_sister_crossbow(bot_unit, { faith = 65, combat_cost = 65 })
			assert.equals(
				"shoot_pressed",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			)
		end)

		it("keeps firing when a bolt is already blessed or the engine rejects the bless", function()
			mount_sister_crossbow(bot_unit, { faith = 100, combat_cost = 65, special_active = true })
			assert.equals(
				"shoot_pressed",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			)

			-- Empty clip, or a bless chain that is not open yet: the engine rejects the input.
			mount_sister_crossbow(bot_unit, { faith = 100, combat_cost = 65, special_valid = false })
			assert.equals("zoom_shoot", RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "zoom_shoot", nil))
		end)

		it("does not bless bolts for trash targets", function()
			mount_target(target_unit, {
				name = "renegade_melee",
				tags = {},
			})
			mount_sister_crossbow(bot_unit, { faith = 100, combat_cost = 65 })

			assert.equals(
				"shoot_pressed",
				RangedSpecialAction.rewrite_weapon_action_input(bot_unit, "shoot_pressed", nil)
			)
		end)
	end)
end)

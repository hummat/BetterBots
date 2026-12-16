local helper = require("test_helper")

local SistersAbilities = dofile("scripts/mods/BetterBots/sisters_abilities.lua")

local GLOBALS = { "ScriptUnit", "POSITION_LOOKUP", "HEALTH_ALIVE", "Managers", "Quaternion", "BLACKBOARDS" }

local function vec(x, y, z)
	return { x = x, y = y, z = z or 0 }
end

-- Health extension double: player_unit_health_extension.lua:166, :193.
local function health(pct, corruption)
	return {
		current_health_percent = function()
			return pct
		end,
		permanent_damage_taken_percent = function()
			return corruption or 0
		end,
	}
end

local function character_state(state_name)
	return helper.make_player_unit_data_extension({ character_state = { state_name = state_name } })
end

describe("sisters_abilities", function()
	local saved
	local extensions
	local logs
	local side

	local function init(overrides)
		local deps = {
			mod = {},
			debug_log = function(key, _t, message)
				logs[#logs + 1] = { key = key, message = message }
			end,
			debug_enabled = function()
				return true
			end,
			unit_label = tostring,
			fixed_time = function()
				return 10
			end,
		}
		for k, v in pairs(overrides or {}) do
			deps[k] = v
		end
		SistersAbilities.init(deps)
	end

	before_each(function()
		saved = {}
		for _, name in ipairs(GLOBALS) do
			saved[name] = rawget(_G, name)
		end
		extensions = {}
		logs = {}
		_G.ScriptUnit = helper.make_script_unit_mock(extensions)
		_G.POSITION_LOOKUP = {}
		_G.HEALTH_ALIVE = {}
		_G.BLACKBOARDS = {}
		-- Bot faces +x.
		_G.Quaternion = {
			forward = function(rotation)
				return rotation
			end,
		}
		-- Side keeps every player in player_units and drops hogtied ones from
		-- valid_player_units (side.lua:34-38, side_system.lua:404-427).
		side = {
			player_units = { "bot", "near_hurt", "near_downed", "far_downed" },
			valid_player_units = { "bot", "near_hurt", "near_downed", "far_downed" },
		}
		local side_system = helper.make_side_system_double({ side_by_unit = { bot = side } })
		_G.Managers = {
			state = {
				extension = {
					system = function(_, name)
						return name == "side_system" and side_system or nil
					end,
				},
			},
		}
		POSITION_LOOKUP.bot = vec(0, 0)
		POSITION_LOOKUP.near_hurt = vec(2, 0)
		POSITION_LOOKUP.near_downed = vec(0, 2.5)
		POSITION_LOOKUP.far_downed = vec(15, 0)
		for _, unit in ipairs({ "bot", "near_hurt", "near_downed", "far_downed" }) do
			_G.HEALTH_ALIVE[unit] = true
		end
		extensions.near_hurt = { health_system = health(0.2, 0.1), unit_data_system = character_state("walking") }
		extensions.near_downed = { health_system = health(0.9), unit_data_system = character_state("knocked_down") }
		extensions.far_downed = { health_system = health(0.9), unit_data_system = character_state("netted") }
		extensions.bot = { talent_system = helper.make_player_talent_extension() }
		init()
	end)

	after_each(function()
		for _, name in ipairs(GLOBALS) do
			_G[name] = saved[name]
		end
	end)

	describe("select_syringe_ally", function()
		it("picks an ally that needs an assist over a hurt one, within the close reach", function()
			local ally, distance, needs_help = SistersAbilities.select_syringe_ally("bot")

			assert.equals("near_downed", ally)
			assert.is_true(needs_help)
			assert.is_true(math.abs(distance - 2.5) < 1e-6)
		end)

		it("picks a hogtied ally, which the side drops from valid_player_units", function()
			side.player_units[#side.player_units + 1] = "hogtied"
			POSITION_LOOKUP.hogtied = vec(1.5, 0)
			_G.HEALTH_ALIVE.hogtied = true
			extensions.hogtied = { health_system = health(1), unit_data_system = character_state("hogtied") }

			local ally, _, needs_help = SistersAbilities.select_syringe_ally("bot")

			assert.equals("hogtied", ally)
			assert.is_true(needs_help)
		end)

		it("falls back to the lowest health ally when nobody is down", function()
			_G.HEALTH_ALIVE.near_downed = nil
			local ally, _, needs_help, health_pct, corruption = SistersAbilities.select_syringe_ally("bot")

			assert.equals("near_hurt", ally)
			assert.is_false(needs_help)
			assert.equals(0.2, health_pct)
			assert.equals(0.1, corruption)
		end)

		it("reaches 21 m only with syringe_dash (allow_dash)", function()
			_G.HEALTH_ALIVE.near_downed = nil
			_G.HEALTH_ALIVE.near_hurt = nil
			assert.is_nil(SistersAbilities.select_syringe_ally("bot"))

			extensions.bot.talent_system =
				helper.make_player_talent_extension({ special_rules = { allow_dash = true } })
			assert.equals("far_downed", (SistersAbilities.select_syringe_ally("bot")))
		end)
	end)

	describe("whip_front_count", function()
		local function setup(enemy_positions)
			local enemies = {}
			for i, position in ipairs(enemy_positions) do
				local enemy = "enemy_" .. i
				enemies[i] = enemy
				POSITION_LOOKUP[enemy] = position
			end
			extensions.bot.unit_data_system = helper.make_player_unit_data_extension({
				first_person = { rotation = vec(1, 0, 0) },
			})
			extensions.bot.perception_system = helper.make_bot_perception_extension({ enemies = enemies })
		end

		it("counts enemies the lash would hit: in front, inside the dot and range", function()
			setup({
				vec(3, 0), -- ahead
				vec(3, 3), -- 45 degrees: dot 0.71 > 0.55
				vec(-3, 0), -- behind
				vec(1, 3), -- dot 0.32, beside
			})

			assert.equals(2, SistersAbilities.whip_front_count("bot", POSITION_LOOKUP.bot, {}))
		end)

		it("narrows to dot 0.95 with whip_focused_attacks", function()
			setup({ vec(3, 0), vec(3, 3) })

			local talents = { dauntless_ability_whip_focused_attacks = 1 }
			assert.equals(1, SistersAbilities.whip_front_count("bot", POSITION_LOOKUP.bot, talents))
		end)
	end)

	describe("augment_context", function()
		local function equip(combat_name, grenade_name)
			extensions.bot.ability_system = helper.make_player_ability_extension({
				overrides = {
					equipped_abilities = function()
						return {
							combat_ability = { name = combat_name },
							grenade_ability = { name = grenade_name },
						}
					end,
					remaining_ability_resource = function()
						return 80
					end,
					max_ability_resource = function()
						return 100
					end,
					get_ability_resource_cost_per_use = function(_, ability_type)
						return ability_type == "combat_ability" and 75 or 20
					end,
				},
			})
		end

		it("fills faith and the syringe ally for a Sister", function()
			equip("dauntless_syringe", "dauntless_holy_grenade")
			local context = {}
			SistersAbilities.augment_context("bot", context, POSITION_LOOKUP.bot)

			assert.equals(80, context.faith_remaining)
			assert.equals(75, context.faith_combat_cost)
			assert.equals(20, context.faith_grenade_cost)
			assert.equals("near_downed", context.syringe_ally_unit)
			assert.is_true(context.syringe_ally_needs_help)
			assert.is_nil(context.whip_front_count)
		end)

		it("reports the bot's own standing banner and its movement", function()
			equip("dauntless_banner", "dauntless_holy_grenade")
			local bot_player, other_player = {}, {}
			-- DauntlessBannerSystem keeps owner players per banner unit (dauntless_banner_system.lua:9, :20-29).
			local banner_system = { _banner_owner_players_by_banner_unit = { other_banner = other_player } }
			local side_system = Managers.state.extension
			_G.Managers.state.extension = {
				system = function(_, name)
					if name == "dauntless_banner_system" then
						return banner_system
					end
					return side_system:system(name)
				end,
			}
			_G.Managers.state.player_unit_spawn = {
				owner = function(_, unit)
					return unit == "bot" and bot_player or nil
				end,
			}
			local velocity = vec(3.5, 0)
			extensions.bot.locomotion_system = helper.make_player_locomotion_extension({
				current_velocity = function()
					return velocity
				end,
			})

			local context = {}
			SistersAbilities.augment_context("bot", context, POSITION_LOOKUP.bot)
			assert.is_false(context.own_banner_alive)
			assert.is_true(context.sisters_self_moving)

			banner_system._banner_owner_players_by_banner_unit.own_banner = bot_player
			velocity = vec(1, 0)
			context = {}
			SistersAbilities.augment_context("bot", context, POSITION_LOOKUP.bot)
			assert.is_true(context.own_banner_alive)
			assert.is_false(context.sisters_self_moving)
		end)

		it("leaves other archetypes untouched", function()
			equip("veteran_combat_ability_stance", "veteran_frag_grenade")
			local context = {}
			SistersAbilities.augment_context("bot", context, POSITION_LOOKUP.bot)

			assert.is_nil(context.faith_remaining)
			assert.is_nil(context.syringe_ally_unit)
		end)
	end)

	describe("syringe_seed_target", function()
		it("seeds the chosen ally only while the bot holds the syringe", function()
			extensions.bot.unit_data_system = helper.make_player_unit_data_extension({
				weapon_action = { template_name = "dauntless_syringe", current_action_name = "action_select_aim" },
			})
			assert.equals("near_downed", SistersAbilities.syringe_seed_target("bot"))
			assert.equals(1, #logs)
			assert.matches("sisters syringe seeded ally near_downed", logs[1].message, 1, true)

			-- Same ally on the next frame: no second log.
			SistersAbilities.syringe_seed_target("bot")
			assert.equals(1, #logs)

			extensions.bot.unit_data_system = helper.make_player_unit_data_extension({
				weapon_action = { template_name = "zealot_relic", current_action_name = "action_channel" },
			})
			assert.is_nil(SistersAbilities.syringe_seed_target("bot"))
		end)
	end)

	describe("should_block_weapon_action_input", function()
		local function whip_in(action_name)
			extensions.bot.unit_data_system = helper.make_player_unit_data_extension({
				weapon_action = { template_name = "dauntless_whip", current_action_name = action_name },
			})
			BLACKBOARDS.bot = {}
		end

		local function wire(allowed, rule)
			SistersAbilities.wire({
				build_context = function()
					return { whip_front_count = 4, faith_remaining = 60 }
				end,
				whip_second_lash = function()
					return allowed, rule
				end,
			})
		end

		it("lets the second lash through while the rule allows it", function()
			whip_in("action_whip_left")
			wire(true, "dauntless_whip_second_lash")

			assert.is_false((SistersAbilities.should_block_weapon_action_input("bot", "ability_pressed")))
			assert.matches("sisters whip second lash queued", logs[1].message, 1, true)
		end)

		it("drops the second lash once the crowd is gone", function()
			whip_in("action_whip_left")
			wire(false, "dauntless_whip_block_second_lash_few")

			local blocked, ability_name, reason =
				SistersAbilities.should_block_weapon_action_input("bot", "ability_pressed")
			assert.is_true(blocked)
			assert.equals("dauntless_whip", ability_name)
			assert.equals("second_lash:dauntless_whip_block_second_lash_few", reason)
		end)

		it("never gates the first lash or other inputs", function()
			wire(false, "dauntless_whip_block_second_lash_few")

			whip_in("action_wield")
			assert.is_false((SistersAbilities.should_block_weapon_action_input("bot", "ability_pressed")))
			whip_in("action_whip_left")
			assert.is_false((SistersAbilities.should_block_weapon_action_input("bot", "unwield_to_previous")))
		end)
	end)

	describe("faith HUD sound", function()
		local FAITH_SOUND = "wwise/events/ui/play_hud_faith_ability_ready"
		local hooked

		before_each(function()
			hooked = nil
			local UIManager = {}
			init({
				mod = {
					hook_require_now = function(_, _path, callback)
						callback(UIManager)
					end,
					hook = function(_, _target, _method, fn)
						hooked = fn
					end,
				},
			})
			SistersAbilities.register_hooks()
		end)

		local function spender(is_human)
			return {
				_player = {
					is_human_controlled = function()
						return is_human
					end,
				},
			}
		end

		it("skips the sound after a bot spends faith", function()
			local played = 0
			local play = function()
				played = played + 1
			end

			SistersAbilities.note_ability_cost_consumed(spender(false))
			hooked(play, {}, FAITH_SOUND)
			assert.equals(0, played)

			SistersAbilities.note_ability_cost_consumed(spender(true))
			hooked(play, {}, FAITH_SOUND)
			assert.equals(1, played)
		end)

		it("leaves other UI sounds alone", function()
			local played = 0
			SistersAbilities.note_ability_cost_consumed(spender(false))
			hooked(function()
				played = played + 1
			end, {}, "wwise/events/ui/play_ui_click")

			assert.equals(1, played)
		end)
	end)
end)

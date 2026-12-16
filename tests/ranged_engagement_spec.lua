local saved_script_unit = rawget(_G, "ScriptUnit")

local RangedEngagement = dofile("scripts/mods/BetterBots/ranged_engagement.lua")

local LASGUN = { name = "lasgun_p1_m1", keywords = { "ranged", "lasgun", "p1" } }
local SHOTGUN = { name = "shotgun_p1_m1", keywords = { "ranged", "shotgun", "p1" } }

describe("ranged_engagement", function()
	local debug_logs
	local engagement_distance
	local secondary_by_unit

	local function make_hooking_mod()
		return {
			hook = function(_, target, method_name, handler)
				local original = target[method_name]
				target[method_name] = function(...)
					return handler(original, ...)
				end
			end,
		}
	end

	local function perception(overrides)
		local component = {
			target_enemy_type = "ranged",
			target_enemy_distance = 32,
			target_ally_needs_aid = false,
		}
		for key, value in pairs(overrides or {}) do
			component[key] = value
		end

		return { perception = component }
	end

	-- Mirrors the vanilla call shape: BtRandomUtilityNode.evaluate on the in_combat
	-- node rolls every child action through Utility.get_action_utility
	-- (bt_random_utility_node.lua:69-91). The evaluate dispatcher in
	-- BetterBots.lua brackets in_combat evaluation with set_evaluate_context.
	local function install(vanilla_combat_utility)
		local Utility = {
			get_action_utility = function(action)
				if action.name == "combat" then
					return vanilla_combat_utility
				end

				return 0.4
			end,
		}
		local BtRandomUtilityNode = {
			evaluate = function(self, unit, blackboard)
				local in_combat = self.tree_node.name == "in_combat"
				local previous_unit, previous_blackboard
				if in_combat then
					previous_unit, previous_blackboard = RangedEngagement.set_evaluate_context(unit, blackboard)
				end
				local scores = {}
				for _, action in ipairs(self.actions) do
					scores[action.name] = Utility.get_action_utility(action, blackboard, 0, {})
				end
				if in_combat then
					RangedEngagement.set_evaluate_context(previous_unit, previous_blackboard)
				end

				return scores
			end,
		}
		RangedEngagement.init({
			mod = make_hooking_mod(),
			debug_log = function(key, _t, message)
				debug_logs[#debug_logs + 1] = { key = key, message = message }
			end,
			unit_label = tostring,
			debug_enabled = function()
				return true
			end,
			fixed_time = function()
				return 5
			end,
			engagement_distance = function()
				return engagement_distance
			end,
			close_range_ranged_policy = function(weapon_template)
				return weapon_template == SHOTGUN and { family = "shotgun" } or nil
			end,
		})
		RangedEngagement.install_utility_hook(Utility)

		return BtRandomUtilityNode, Utility
	end

	local function in_combat_node(BtRandomUtilityNode)
		return {
			tree_node = { name = "in_combat" },
			actions = { { name = "combat" }, { name = "follow" } },
			evaluate = BtRandomUtilityNode.evaluate,
		}
	end

	before_each(function()
		debug_logs = {}
		engagement_distance = 40
		secondary_by_unit = { bot_1 = LASGUN }
		_G.ScriptUnit = {
			has_extension = function(unit, system_name)
				if system_name ~= "visual_loadout_system" then
					return nil
				end

				return {
					weapon_template_from_slot = function(_self, slot_name)
						return slot_name == "slot_secondary" and secondary_by_unit[unit] or nil
					end,
				}
			end,
		}
	end)

	after_each(function()
		_G.ScriptUnit = saved_script_unit
	end)

	it("keeps a long-gun bot competitive for combat against a ranged target beyond 30 m", function()
		local BtRandomUtilityNode = install(0)
		local node = in_combat_node(BtRandomUtilityNode)

		local scores = node:evaluate("bot_1", perception())

		assert.equals(RangedEngagement.COMBAT_UTILITY_FLOOR, scores.combat)
		assert.equals(0.4, scores.follow)
		assert.equals(1, #debug_logs)
		assert.equals("ranged_engagement:bot_1", debug_logs[1].key)
		assert.matches("combat utility floored for ranged target (distance=32.0", debug_logs[1].message, 1, true)
	end)

	it("keeps vanilla utility when the setting is 0", function()
		engagement_distance = 0
		local node = in_combat_node(install(0))

		assert.equals(0, node:evaluate("bot_1", perception()).combat)
		assert.equals(0, #debug_logs)
	end)

	it("keeps vanilla utility beyond the configured distance", function()
		engagement_distance = 25
		local node = in_combat_node(install(0))

		assert.equals(0, node:evaluate("bot_1", perception()).combat)
	end)

	it("keeps vanilla utility for melee targets", function()
		local node = in_combat_node(install(0))

		assert.equals(0, node:evaluate("bot_1", perception({ target_enemy_type = "melee" })).combat)
	end)

	it("keeps vanilla utility while an ally needs aid", function()
		local node = in_combat_node(install(0))

		assert.equals(0, node:evaluate("bot_1", perception({ target_ally_needs_aid = true })).combat)
	end)

	it("keeps vanilla utility for close-range secondary weapons", function()
		secondary_by_unit.bot_1 = SHOTGUN
		local node = in_combat_node(install(0))

		assert.equals(0, node:evaluate("bot_1", perception()).combat)
	end)

	it("never lowers a vanilla utility above the floor", function()
		local node = in_combat_node(install(0.6))

		assert.equals(0.6, node:evaluate("bot_1", perception({ target_enemy_distance = 3 })).combat)
		assert.equals(0, #debug_logs)
	end)

	it("leaves utility rolls outside an in_combat evaluation untouched", function()
		local BtRandomUtilityNode = install(0)
		local node = in_combat_node(BtRandomUtilityNode)
		node:evaluate("bot_1", perception())
		node.tree_node = { name = "some_other_node" }

		assert.equals(0, node:evaluate("bot_1", perception()).combat)
	end)

	it("is active only while the distance setting is positive", function()
		install(0)
		assert.is_true(RangedEngagement.is_active())

		engagement_distance = 0
		assert.is_false(RangedEngagement.is_active())
	end)
end)

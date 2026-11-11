local _patched_set
local _debug_log
local _debug_enabled
local _patch_version

-- Tier 2 templates exist but are missing ability_meta_data. Injecting it
-- cannot activate a vanilla BT branch: the generated bot selector
-- (bt_bot_selector_node.lua) only passes zealot_relic and
-- veteran_combat_ability. ability_queue reads it through resolve().
local TIER2_META_DATA = {
	zealot_invisibility = {
		activation = {
			action_input = "stance_pressed",
		},
	},
	zealot_dash = {
		activation = {
			action_input = "aim_pressed",
			min_hold_time = 0.075,
		},
		wait_action = {
			action_input = "aim_released",
		},
		end_condition = {
			done_when_arriving_at_destination = true,
		},
	},
	ogryn_charge = {
		activation = {
			action_input = "aim_pressed",
			min_hold_time = 0.01,
		},
		wait_action = {
			action_input = "aim_released",
		},
		end_condition = {
			done_when_arriving_at_destination = true,
		},
	},
	ogryn_taunt_shout = {
		activation = {
			action_input = "shout_pressed",
			min_hold_time = 0.075,
		},
		wait_action = {
			action_input = "shout_released",
		},
	},
	psyker_shout = {
		activation = {
			action_input = "shout_pressed",
			min_hold_time = 0.075,
		},
		wait_action = {
			action_input = "shout_released",
		},
	},
	adamant_shout = {
		activation = {
			action_input = "shout_pressed",
			min_hold_time = 0.075,
		},
		wait_action = {
			action_input = "shout_released",
		},
	},
	adamant_charge = {
		activation = {
			action_input = "aim_pressed",
			min_hold_time = 0.01,
		},
		wait_action = {
			action_input = "aim_released",
		},
		end_condition = {
			done_when_arriving_at_destination = true,
		},
	},
}

-- Veteran templates ship with stance_pressed metadata, which is not a start
-- input of their ability actions, so bots need combat_ability_pressed /
-- combat_ability_released. These stay mod-owned: writing them onto the engine
-- template would make the vanilla generated BT branch for
-- veteran_combat_ability live (bt_bot_selector_node.lua, elite/special
-- target only), bypassing every BetterBots gate.
local META_DATA_OVERRIDES = {
	veteran_combat_ability = {
		activation = {
			action_input = "combat_ability_pressed",
			min_hold_time = 0.075,
		},
		wait_action = {
			action_input = "combat_ability_released",
		},
	},
	veteran_stealth_combat_ability = {
		activation = {
			action_input = "combat_ability_pressed",
			min_hold_time = 0.075,
		},
		wait_action = {
			action_input = "combat_ability_released",
		},
	},
}

local function inject(AbilityTemplates)
	if _patched_set[AbilityTemplates] then
		return
	end

	local injected_count = 0

	for template_name, meta_data in pairs(TIER2_META_DATA) do
		local template = rawget(AbilityTemplates, template_name)
		if template and not template.ability_meta_data then
			template.ability_meta_data = meta_data
			injected_count = injected_count + 1
			if _debug_enabled() then
				_debug_log("meta_data_injected:" .. template_name, 0, "injected meta_data for " .. template_name)
			end
		end
	end

	_patched_set[AbilityTemplates] = true
	if _debug_enabled() then
		_debug_log(
			"meta_injection:" .. tostring(AbilityTemplates),
			0,
			"ability template metadata patch installed (version="
				.. _patch_version
				.. ", injected="
				.. tostring(injected_count)
				.. ")",
			nil,
			"info"
		)
	end
end

-- Activation metadata BetterBots queues for a template: the mod-owned override
-- when one exists, else whatever the (possibly Tier 2 injected) template has.
local function resolve(template_name, ability_template)
	local override = template_name and META_DATA_OVERRIDES[template_name]
	if override then
		return override
	end

	return ability_template and ability_template.ability_meta_data
end

return {
	init = function(deps)
		_patched_set = deps.patched_ability_templates
		_debug_log = deps.debug_log
		_debug_enabled = deps.debug_enabled
		_patch_version = deps.META_PATCH_VERSION
	end,
	inject = inject,
	resolve = resolve,
}

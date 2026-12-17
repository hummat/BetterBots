-- Melee special policies for melee_attack_choice.lua (#33): which weapon families get a
-- special-action prelude, matched by weapon template name prefix and the special's action kind
-- (SPECIAL_WEAPON_POLICIES), and which action kinds are direct specials (DIRECT_SPECIAL_KINDS).
-- bootstrap.lua passes this table to MeleeAttackChoice.wire.
local M = {}

M.SPECIAL_WEAPON_POLICIES = {
	{
		family = "powersword_1h",
		prefixes = {
			"powersword_p1_",
			"powersword_p2_",
		},
		action_kinds = {
			activate_special = true,
			toggle_special_with_block = true,
		},
	},
	{
		family = "powersword_2h",
		prefixes = {
			"powersword_2h_",
		},
		action_kinds = {
			toggle_special = true,
			toggle_special_with_block = true,
		},
	},
	{
		family = "forcesword_1h",
		prefixes = {
			"forcesword_p1_",
		},
		action_kinds = {
			activate_special = true,
		},
	},
	{
		family = "forcesword_2h",
		prefixes = {
			"forcesword_2h_",
		},
		action_kinds = {
			activate_special = true,
		},
	},
	{
		family = "thunderhammer",
		prefixes = {
			"thunderhammer_",
		},
		action_kinds = {
			activate_special = true,
		},
	},
	{
		-- chainsword_2h_p2_m1 action_special_start_1 is a windup that revs the chain
		-- (activate_special_during_windup) and releases into action_special_1 through
		-- light_attack_special after 0.8 s (chainsword_2h_p2_m1.lua:1302-1390). It has
		-- no start_attack chain, so the special replaces the attack.
		family = "chainsword_2h_rip",
		extended = true,
		prefixes = {
			"chainsword_2h_p2_",
		},
		action_kinds = {
			windup = true,
		},
		followup_input = "light_attack_special",
	},
	{
		family = "chain",
		prefixes = {
			"chainaxe_",
			"chainsword_",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		family = "combat_axe_special",
		prefixes = {
			"combataxe_p1_",
			"combataxe_p2_",
			"combataxe_p3_m1",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "combat_sword_special",
		prefixes = {
			"combatsword_p2_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "combat_knife_jab",
		prefixes = {
			"combatknife_p1_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "ogryn_latrine_shovel",
		prefixes = {
			"ogryn_club_p1_m2",
			"ogryn_club_p1_m3",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		family = "ogryn_club_uppercut",
		prefixes = {
			"ogryn_club_p1_m1",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "ogryn_club_fist",
		prefixes = {
			"ogryn_club_p2_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "ogryn_pickaxe",
		prefixes = {
			"ogryn_pickaxe_2h_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "ogryn_combatblade_uppercut",
		prefixes = {
			"ogryn_combatblade_p1_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		family = "powermaul",
		prefixes = {
			"powermaul_p1_",
			"powermaul_p2_",
			"powermaul_2h_",
		},
		action_kinds = {
			activate_special = true,
			sweep = true,
		},
	},
	{
		family = "ogryn_powermaul",
		prefixes = {
			"ogryn_powermaul_p1_",
		},
		action_kinds = {
			activate_special = true,
		},
	},
	{
		-- Faith-paid blesses: Novitiate Blade action_special_bless (melee power,
		-- combatsword_p4_m1.lua:1456-1532) and Blade and Shield action_bless (block cost,
		-- combatsword_shield_p1_m1.lua:1394-1463, _m2.lua:1310-1379). combatsword_p4_m2's
		-- special is a sweep stab with no faith cost (combatsword_p4_m2.lua:1287-1376).
		family = "sister_bless",
		prefixes = {
			"combatsword_p4_m1",
			"combatsword_shield_p1_",
		},
		action_kinds = {
			block = true,
		},
	},
	-- #33 extended families, gated by enable_extended_weapon_specials.
	{
		-- action_attack_special stab sweep, start_attack chain 0.45 (combatsword_p4_m2.lua:1287-1376).
		family = "sister_sword_stab",
		extended = true,
		prefixes = {
			"combatsword_p4_m2",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		-- action_special_jab sweep, start_attack chain 0.32 (transonic_knife_p1_m1.lua:897-973).
		family = "transonic_knife_jab",
		extended = true,
		prefixes = {
			"transonic_knife_p1_",
		},
		action_kinds = {
			sweep = true,
		},
	},
	{
		-- Shovel fold toggle (WeaponSpecialShovels), start_attack chain 0.5 into the
		-- folded special moveset (combataxe_p3_m2.lua:1407-1436, :1454-1466).
		family = "combat_shovel_fold",
		extended = true,
		prefixes = {
			"combataxe_p3_m2",
			"combataxe_p3_m3",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		-- Sticky stance toggle (WeaponSpecialActivateToggle), start_attack chain 0.5
		-- into the crowbar special profiles (crowbar_p1_m1.lua:1438-1471, :1851-1866).
		family = "crowbar_stance",
		extended = true,
		prefixes = {
			"crowbar_p1_",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		-- Charge-gated power toggle, special-active profiles and start_attack chain
		-- 0.65 (powermaul_p3_m1.lua:279, :1582-1654).
		family = "powermaul_charged",
		extended = true,
		prefixes = {
			"powermaul_p3_",
		},
		action_kinds = {
			toggle_special = true,
		},
	},
	{
		-- weapon_shout sphere 2-6 m with a damage profile (weapon_shout_templates.lua:30-41),
		-- start_attack chain 0.55 (maul_2h_p1_m1.lua:1499-1591).
		family = "maul_2h_shout",
		extended = true,
		prefixes = {
			"maul_2h_p1_",
		},
		action_kinds = {
			weapon_shout = true,
		},
	},
	{
		-- block_windup (blocks unblockables) released by special_action_release after
		-- 0.4 s into a cone shout bash (powermaul_shield_p1_m1.lua:1194-1300,
		-- weapon_shout_templates.lua:6-17). No start_attack chain.
		family = "powermaul_shield_bash",
		extended = true,
		prefixes = {
			"powermaul_shield_p1_",
		},
		action_kinds = {
			block_windup = true,
		},
		followup_input = "special_action_release",
	},
	{
		-- Alternate special moveset: start_attack_special windup into the special
		-- heavy through heavy_attack_special after 0.8 s (powersword_p3_m1.lua:1631-1660
		-- powers the blade during the windup; ogryn_hammer_2h_p1_m1.lua:1328-1360,
		-- action_heavy_1_special :1383).
		family = "special_heavy_moveset",
		extended = true,
		prefixes = {
			"powersword_p3_",
			"ogryn_hammer_2h_",
		},
		start_input = "start_attack_special",
		action_kinds = {
			windup = true,
		},
		followup_input = "heavy_attack_special",
	},
	{
		-- weapon_throw of a charge-paid knife; the action condition checks the
		-- charges (dual_shivs_p1_m1.lua:1115-1176). Only block chains after it.
		family = "dual_shivs_throw",
		extended = true,
		prefixes = {
			"dual_shivs_p1_",
		},
		action_kinds = {
			weapon_throw = true,
		},
	},
}

M.DIRECT_SPECIAL_KINDS = {
	sweep = true,
	windup = true,
	weapon_shout = true,
	block_windup = true,
	weapon_throw = true,
}

return M

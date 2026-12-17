-- Scenario definitions for scenario_harness.lua (#100): what each /bb_scenario name spawns or
-- sets up (SCENARIOS) and the order /bb_scenario lists them in (SCENARIO_ORDER). bootstrap.lua
-- passes this table to ScenarioHarness.init as `definitions`.
local M = {}

M.SCENARIOS = {
	poxburster_push = {
		description = "spawn one aggroed poxburster near a bot",
		spawns = {
			{ breed = "chaos_poxwalker_bomber", forward = 3, anchor = "bot" },
		},
		expect = {
			"pushing poxburster",
			"suppressed poxburster",
		},
	},
	crusher_pack = {
		description = "spawn three crushers 15m ahead",
		spawns = {
			{ breed = "chaos_ogryn_executor", forward = 15, right = -2 },
			{ breed = "chaos_ogryn_executor", forward = 16, right = 0 },
			{ breed = "chaos_ogryn_executor", forward = 15, right = 2 },
		},
		expect = {
			"fallback queued",
			"grenade queued",
			"melee special prelude queued",
		},
	},
	mauler_weakspot = {
		description = "spawn one scab mauler 12m ahead",
		spawns = {
			{ breed = "renegade_executor", forward = 12 },
		},
		expect = {
			"weakspot aim selected",
			"weakspot override applied",
		},
	},
	mixed_horde_pressure = {
		description = "spawn mixed trash, melee, elite, ranged, and special pressure",
		max_repeat = 2,
		spawns = {
			{ breed = "chaos_poxwalker", count = 10, forward = 11, right = -3 },
			{ breed = "renegade_melee", count = 6, forward = 13, right = 3 },
			{ breed = "renegade_executor", count = 2, forward = 16, right = 0 },
			{ breed = "renegade_gunner", forward = 20, right = -4 },
			{ breed = "renegade_grenadier", forward = 22, right = 4 },
		},
		expect = {
			"fallback queued",
			"grenade releasing toward",
			"melee special prelude queued",
			"type hold",
		},
	},
	daemonhost_passive_near = {
		description = "spawn one passive daemonhost without a forced target",
		spawns = {
			{ breed = "chaos_daemonhost", forward = 12, aggro_state = "passive", target = false },
		},
		expect = {
			"skipped ping for chaos_daemonhost (reason: dormant_daemonhost)",
			"melee suppressed (target is dormant daemonhost",
			"ranged suppressed (target is dormant daemonhost",
		},
	},
	daemonhost_aggroed_control = {
		description = "spawn one aggroed daemonhost targeting the player",
		spawns = {
			{ breed = "chaos_daemonhost", forward = 18, aggro_state = "aggroed", target = "player" },
		},
		expect = {
			"ability allowed against daemonhost",
			"target=chaos_daemonhost",
			"dormant=false",
		},
	},
	-- With nobody playing, no bot ever carries a crate: the player's own slot stays
	-- empty, so bots leave crates to them. These two give the Ogryn one and ask for it,
	-- for the crate floor aim (#88); run need_ammo after the pickup.
	ogryn_ammo_crate = {
		description = "drop an ammo crate 2m ahead of the Ogryn bot and order it picked up",
		pickup = { name = "ammo_cache_pocketable", archetype = "ogryn", forward = 2 },
		expect = {
			"queued pocketable wield wield_3 for ammo_cache_pocketable",
		},
	},
	need_ammo = {
		description = "send the local player's Need Ammo com-wheel request",
		com_wheel = "com_need_ammo",
		expect = {
			"need ammo request noted",
			"aiming at the floor before placing ammo_cache_pocketable",
			"pocketable use completed for ammo_cache_pocketable",
		},
	},
	-- For the Emperor: bots play the aggressive preset for 5 s (#56).
	cheer = {
		description = "send the local player's For the Emperor com-wheel cheer",
		com_wheel = "com_cheer",
		expect = {
			"battle cry request noted",
			"battle cry override applied: balanced -> aggressive",
		},
	},
	-- Nothing hogties a living player in the game: a respawn spawns the unit hogtied
	-- (respawn_beacon_extension.lua:120). This sets the hogtie input that state machine polls
	-- instead (health_state_transitions.lua:25-28), the closest faithful state.
	hogtie_ally = {
		description = "hogtie a bot as a respawn does, for a rescue",
		ally_state = { ally = "bot", state = "hogtied" },
		expect = {
			"need_type=hogtied",
			"rescue interaction started",
			"rescue interaction succeeded",
		},
	},
	-- Melee pressure so revive cover and revive abilities have enemies to answer.
	down_ally = {
		description = "knock a bot down with four melee enemies 14m ahead",
		ally_state = { ally = "bot", state = "knocked_down" },
		spawns = {
			{ breed = "renegade_melee", count = 4, forward = 14 },
		},
		expect = {
			"need_type=knocked_down",
			"revive cover:",
			"revive ability queued",
			"rescue interaction succeeded",
		},
	},
	down_player = {
		description = "knock the local player down for the bots to revive",
		ally_state = { ally = "player", state = "knocked_down" },
		expect = {
			"need_type=knocked_down",
			"rescue interaction succeeded",
		},
	},
	-- The trapper nets from up to 14m (max_net_distance, renegade_netgunner_actions.lua:246).
	net_ally = {
		description = "spawn a trapper 9m ahead of a bot, aimed at it",
		spawns = {
			{ breed = "renegade_netgunner", forward = 9, anchor = "bot" },
		},
		expect = {
			"need_type=netted",
			"rescue interaction succeeded",
		},
	},
	bulwark_pack = {
		description = "spawn three bulwarks 12m ahead",
		spawns = {
			{ breed = "chaos_ogryn_bulwark", forward = 12, right = -2 },
			{ breed = "chaos_ogryn_bulwark", forward = 13, right = 0 },
			{ breed = "chaos_ogryn_bulwark", forward = 12, right = 2 },
		},
		expect = {
			"anti-armor ranged",
			"weakspot aim selected",
		},
	},
	-- The holy grenade stall (#123): aim/release sequences at a grenadier 25-29m away.
	distant_grenadier = {
		description = "spawn one grenadier 27m ahead",
		spawns = {
			{ breed = "renegade_grenadier", forward = 27 },
		},
		expect = {
			"grenade queued",
			"grenade releasing toward",
		},
	},
	-- Vanilla bots walk to a crate when hurt (bot_behavior_extension.lua:734-751).
	medcrate_deployed = {
		description = "wound a bot to half health and deploy a medical crate 3m ahead of it",
		wound = { target = "bot", health = 0.5 },
		deployable = { name = "medical_crate", anchor = "bot", forward = 3 },
		expect = {
			"medical crate permitted",
			"medical crate reached",
		},
	},
	-- A corruption stim only restores health locked by permanent damage, so the player gets both.
	wounded_ally_stim = {
		description = "wound the local player and hand a bot a corruption stim",
		wound = { target = "player", health = 0.4, corruption = 0.25 },
		pickup = { name = "syringe_corruption_pocketable", forward = 2 },
		expect = {
			"for syringe_corruption_pocketable",
			"pocketable ally use completed",
		},
	},
	-- No enemies and healthy bots: idle bots should walk into the void shell (60 s, radius 6).
	-- Needs --bb-set enable_zone_seeking=true.
	zone_idle = {
		description = "deploy a void shell 9m right of the local player, no enemies",
		deployable = { name = "deployable_force_field", anchor = "player", right = 9 },
		expect = {
			"friendly zone detected: dome",
			"zone follow entered dome",
			"zone follow released dome (reason=zone_ended)",
		},
	},
	-- Spent knives refill from ammo pickups (ammunition_interaction.lua:74-83,103-121).
	-- The bot gets no order: picking the clip up is its own decision.
	ammo_refill_knives = {
		description = "empty the knives bot's knives and drop a small clip 3m ahead of it",
		pickup = {
			name = "small_clip",
			grenade_ability = "zealot_throwing_knives",
			empty_grenades = true,
			order = false,
			forward = 3,
		},
		expect = {
			"grenade pickup bound into ammo slot",
			"grenade refill from ammo pickup",
			"ammo pickup success: small_clip",
		},
	},
	-- Mixed ranged and armoured targets 20-34m out; with --bb-set ranged_engagement_distance=40
	-- also "combat utility floored for ranged target".
	ranged_mix = {
		description = "spawn crusher, bulwark, rager, reaper, plasma gunner and four shooters 20-34m ahead",
		spawns = {
			{ breed = "chaos_ogryn_executor", forward = 22, right = 0 },
			{ breed = "chaos_ogryn_bulwark", forward = 22, right = 3 },
			{ breed = "renegade_berzerker", forward = 20, right = -3 },
			{ breed = "chaos_ogryn_gunner", forward = 30, right = 0 },
			{ breed = "renegade_plasma_gunner", forward = 28, right = 5 },
			{ breed = "renegade_gunner", count = 2, forward = 32, right = -5 },
			{ breed = "renegade_rifleman", count = 2, forward = 34, right = 5 },
		},
		expect = {
			"weakspot override applied",
			"burst pause started",
			"cryptic_precision_stance",
			"combat utility floored for ranged target",
		},
	},
	-- Three rows of four, so the sideways spread stays within 3m of the centre line.
	close_horde = {
		description = "spawn twelve poxwalkers 3-6m ahead",
		spawns = {
			{ breed = "chaos_poxwalker", count = 4, forward = 3 },
			{ breed = "chaos_poxwalker", count = 4, forward = 4.5 },
			{ breed = "chaos_poxwalker", count = 4, forward = 6 },
		},
		expect = {
			"hipfire instead of ADS",
		},
	},
	-- A lone poxwalker close and a tight pack of six further out, for cluster placement.
	grenade_cluster = {
		description = "spawn one poxwalker 6m ahead and a pack of six 15-16m ahead",
		spawns = {
			{ breed = "chaos_poxwalker", forward = 6 },
			{ breed = "chaos_poxwalker", count = 3, forward = 15 },
			{ breed = "chaos_poxwalker", count = 3, forward = 16 },
		},
		expect = {
			"grenade tactics commit",
			"placement=cluster",
		},
	},
	-- The Plague Ogryn carries the monster tag (chaos_plague_ogryn_breed.lua:67) and only
	-- melees and charges: no disable that could hold the player, unlike the Beast of Nurgle's
	-- consume or the Chaos Spawn's grab.
	monster_alive = {
		description = "spawn one plague ogryn 25m ahead",
		spawns = {
			{ breed = "chaos_plague_ogryn", forward = 25 },
		},
		expect = {
			"grenade_missile_block_reserve_monster",
			"zealot_relic_monster",
		},
	},
	-- crusher_pack at Boom Bringer range; /bb_scenario crusher_pack <distance> does the same
	-- by hand, but the autopilot plan passes names only.
	crusher_close = {
		description = "spawn three crushers 6m ahead",
		spawns = {
			{ breed = "chaos_ogryn_executor", forward = 6, right = -2 },
			{ breed = "chaos_ogryn_executor", forward = 6, right = 0 },
			{ breed = "chaos_ogryn_executor", forward = 6, right = 2 },
		},
		expect = {
			"grenade_missile_armored_pack",
		},
	},
	-- A pack the bots kill in seconds; the calm after it is the scenario interval itself.
	fight_then_calm = {
		description = "spawn four scab melee 10m ahead, then nothing",
		spawns = {
			{ breed = "renegade_melee", count = 4, forward = 10 },
		},
		expect = {
			"precision stance toggled off after",
		},
	},
	-- A carried crate goes down for a hurt team (pocketable_pickup.lua team_health).
	medical_crate_carry = {
		description = "drop a medical crate 2m ahead of a bot and order it picked up",
		pickup = { name = "medical_crate_pocketable", forward = 2 },
		expect = {
			"mule pickup success: medical_crate_pocketable",
		},
	},
	-- The human's Need Health request: com_wheel_response.lua hooks Vo.on_demand_vo_event,
	-- which the HUD calls with "com_need_health" (hud_element_smart_tagging.lua:368).
	-- A bot fetches a crate dropped beside the player, so it carries one inside the
	-- 10 s request window and within the 3 m hand-over reach (pocketable_pickup.lua
	-- _ally_in_range); a crate carried from an earlier scenario is already placed.
	request_health = {
		description = "wound the local player, drop a medical crate beside them for a bot, send Need Health",
		wound = { target = "player", health = 0.4 },
		pickup = { name = "medical_crate_pocketable", forward = 1, near_player = true },
		com_wheel = "com_need_health",
		expect = {
			"need health request noted",
			"pocketable handed over",
		},
	},
}

M.SCENARIO_ORDER = {
	"poxburster_push",
	"crusher_pack",
	"mauler_weakspot",
	"mixed_horde_pressure",
	"daemonhost_passive_near",
	"daemonhost_aggroed_control",
	"ogryn_ammo_crate",
	"need_ammo",
	"cheer",
	"hogtie_ally",
	"down_ally",
	"down_player",
	"net_ally",
	"bulwark_pack",
	"distant_grenadier",
	"medcrate_deployed",
	"wounded_ally_stim",
	"zone_idle",
	"ammo_refill_knives",
	"ranged_mix",
	"close_horde",
	"grenade_cluster",
	"monster_alive",
	"crusher_close",
	"fight_then_calm",
	"medical_crate_carry",
	"request_health",
}

return M

-- Settings UI color palette (markers_aio pattern). Tune this RGB string
-- to restyle every group header in the BetterBots mod options.
local colours = {
	title = "200,140,20", -- Imperial gold: group headers
}

local function title(text)
	return "{#color(" .. colours.title .. ")}" .. text .. "{#reset()}"
end

return {
	mod_name = {
		-- U+E029: Darktide UI font PUA glyph (Adeptus Mechanicus cog,
		-- per settings/live_event/mechanicus.lua `icon`). Defined in
		-- the game UI font, not Unicode — guaranteed to render.
		-- Chosen for the tech-priest / machine-spirit theme: BetterBots
		-- is about making the Omnissiah's servitors (bots) function
		-- as intended.
		-- Alternates: E051 (Cyber-Mastiff), E048 (mastery_points),
		-- E004 (party_status), E003 (powersword).
		en = "{#color(255,180,30)} Better Bots{#reset()}",
	},
	mod_description = {
		en = "Smarter bots with unlocked abilities for Solo Play.",
	},
	-- Groups
	abilities_group = {
		en = title("Combat Abilities"),
	},
	bot_feature_toggles_group = {
		en = title("Combat Behavior"),
	},
	bot_tuning_group = {
		en = title("Support & Pickups"),
	},
	bot_profiles_group = {
		en = title("Bot Team Setup"),
	},
	player_adaptation_group = {
		en = title("Player Adaptation"),
	},
	diagnostics_group = {
		en = title("Diagnostics"),
	},
	-- Ability categories
	enable_stances = {
		en = "Stance abilities",
	},
	enable_stances_description = {
		en = "Bots use self-buff combat abilities such as stances, damage boosts, and focus skills.",
	},
	enable_charges = {
		en = "Charge & dash abilities",
	},
	enable_charges_description = {
		en = "Bots use charge and dash abilities to rush enemies or reach a rescue faster.",
	},
	enable_shouts = {
		en = "Shout abilities",
	},
	enable_shouts_description = {
		en = "Bots use shout-style abilities that stagger enemies or buff the team, including the Sisters' prayer.",
	},
	enable_stealth = {
		en = "Stealth abilities",
	},
	enable_stealth_description = {
		en = "Bots use invisibility abilities to reposition or rescue allies.",
	},
	enable_deployables = {
		en = "Deployable abilities",
	},
	enable_deployables_description = {
		en = "Bots place support tools such as relics, shields, drones, and the Sisters' banner.",
	},
	enable_chordclaw = {
		en = "Skitarii Chordclaw",
	},
	enable_chordclaw_description = {
		en = "Skitarii bots strike elites, specials and monsters in melee reach with the Chordclaw, "
			.. "and use it to break free when overwhelmed at low toughness.",
	},
	enable_broker_syringe = {
		en = "Hive Scum Cartel Special",
	},
	enable_broker_syringe_description = {
		en = "Hive Scum bots inject their Cartel Special stimm in high-threat fights. "
			.. "A bot that also runs Stimm Supply holds the stimm while the field is about to come back, "
			.. "because the field spends the stimm charge for its Stimm Lab buffs.",
	},
	enable_grenades = {
		en = "Grenades & blitz",
	},
	enable_grenades_description = {
		en = "Bots throw grenades and use blitz attacks such as Assail, Smite, and Chain Lightning. "
			.. "A Sisters bot's blitz-slot ability counts as a blitz.",
	},
	enable_servo_skull_order = {
		en = "Skitarii servo-skull order",
	},
	enable_servo_skull_order_description = {
		en = "Skitarii bots order their servo-skull to fire faster and harder while it is alive and enemies are engaged. "
			.. "With the inject-ally or flamethrower skull talents, they send it to revive a downed, netted or hogtied ally, "
			.. "or to burn a horde or elite. Needs Grenades & blitz.",
	},
	-- Behavior preset
	behavior_profile = {
		en = "Bot behavior preset",
	},
	behavior_profile_description = {
		en = "Sets the default team behavior style. Currently affects how freely bots spend combat abilities.",
	},
	behavior_profile_testing = {
		en = "Testing - use abilities as soon as possible",
	},
	behavior_profile_aggressive = {
		en = "Aggressive - use abilities often",
	},
	behavior_profile_balanced = {
		en = "Balanced - default",
	},
	behavior_profile_conservative = {
		en = "Conservative - save abilities for danger",
	},
	-- Feature toggles
	enable_pinging = {
		en = "Enemy pinging",
	},
	enable_pinging_description = {
		en = "Bots ping dangerous enemies they spot. Also helps Arbites bots send the dog after tagged targets.",
	},
	enable_poxburster = {
		en = "Poxburster safety",
	},
	enable_poxburster_description = {
		en = "Bots stop shooting poxbursters that are too close to the team. Turn this off to remove that safety check.",
	},
	enable_melee_improvements = {
		en = "Melee improvements",
	},
	enable_melee_improvements_description = {
		en = "Bots use heavier swings on armor, quicker swings into crowds, and supported melee weapon specials. "
			.. "Turn this off for base-game melee behavior.",
	},
	enable_ranged_improvements = {
		en = "Ranged improvements",
	},
	enable_ranged_improvements_description = {
		en = "Bots aim before firing, use charged shots, arm supported shotgun special shells, "
			.. "and vent heat or peril when needed. "
			.. "Turn this off for base-game ranged behavior.",
	},
	enable_team_cooldown = {
		en = "Spread out team abilities",
	},
	enable_team_cooldown_description = {
		en = "Stops several bots from using the same kind of ability at the same time.",
	},
	enable_engagement_leash = {
		en = "Stick to nearby fights",
	},
	enable_engagement_leash_description = {
		en = "Bots are less likely to drop a close fight just to run back to the group.",
	},
	enable_smart_targeting = {
		en = "Smarter targeting",
	},
	enable_smart_targeting_description = {
		en = "Bots aim blitz attacks at the enemy they are already tracking, and Arbites bots with "
			.. "Execution Order prefer the enemies they marked. Turn this off for base-game targeting.",
	},
	enable_daemonhost_avoidance = {
		en = "Avoid sleeping daemonhosts",
	},
	enable_daemonhost_avoidance_description = {
		en = "Bots stop fighting and sprinting near a sleeping daemonhost. Turn this off for base-game behavior.",
	},
	enable_hazard_movement_avoidance = {
		en = "Avoid hazards and ledges",
	},
	enable_hazard_movement_avoidance_description = {
		en = "Bots add extra movement safety around fused barrels, sleeping daemonhosts, and unsafe dodge endpoints.",
	},
	enable_target_type_hysteresis = {
		en = "Reduce weapon swap thrashing",
	},
	enable_target_type_hysteresis_description = {
		en = "Bots are less likely to keep flipping between melee and ranged when both choices are close.",
	},
	immediate_melee_pressure_distance = {
		en = "Melee danger cutoff (m)",
	},
	immediate_melee_pressure_distance_description = {
		en = "Inside this distance, bots stop preserving close-range guns such as shotguns and flamers "
			.. "and let melee targeting win again.",
	},
	enable_weakspot_aim = {
		en = "Aim for real weakspots on armored elites",
	},
	enable_weakspot_aim_description = {
		en = "Bots aim for the torso on Scab Maulers so shots do not glance off the helmet. "
			.. "Other armored elites keep base-game aim until their weakspot nodes are verified.",
	},
	enable_charge_nav_validation = {
		en = "Prevent unsafe charge paths",
	},
	enable_charge_nav_validation_description = {
		en = "Blocks bot charge and dash abilities when the projected path looks blocked, unsafe, "
			.. "or too close to a dormant daemonhost.",
	},
	human_timing_profile = {
		en = "Timing profile",
	},
	human_timing_profile_description = {
		en = "Controls how quickly bots react to opportunities and how much they hesitate "
			.. "before non-urgent ability casts. Auto scales with mission difficulty.",
	},
	human_timing_profile_auto = {
		en = "Auto (scales with difficulty)",
	},
	human_timing_profile_off = {
		en = "Off",
	},
	human_timing_profile_fast = {
		en = "Fast",
	},
	human_timing_profile_medium = {
		en = "Medium",
	},
	human_timing_profile_slow = {
		en = "Slow",
	},
	human_timing_profile_custom = {
		en = "Custom",
	},
	human_timing_reaction_min = {
		en = "Opportunity reaction min (s)",
	},
	human_timing_reaction_min_description = {
		en = "Lowest random opportunity-target reaction delay, in seconds.",
	},
	human_timing_reaction_max = {
		en = "Opportunity reaction max (s)",
	},
	human_timing_reaction_max_description = {
		en = "Highest random opportunity-target reaction delay, in seconds.",
	},
	human_timing_defensive_jitter_min_ms = {
		en = "Defensive jitter min (ms)",
	},
	human_timing_defensive_jitter_min_ms_description = {
		en = "Shortest defensive hesitation in milliseconds, used for reactive self-preservation.",
	},
	human_timing_defensive_jitter_max_ms = {
		en = "Defensive jitter max (ms)",
	},
	human_timing_defensive_jitter_max_ms_description = {
		en = "Longest defensive hesitation in milliseconds, used for reactive self-preservation.",
	},
	human_timing_opportunistic_jitter_min_ms = {
		en = "Opportunistic jitter min (ms)",
	},
	human_timing_opportunistic_jitter_min_ms_description = {
		en = "Shortest opportunistic hesitation in milliseconds, used when an ability can wait.",
	},
	human_timing_opportunistic_jitter_max_ms = {
		en = "Opportunistic jitter max (ms)",
	},
	human_timing_opportunistic_jitter_max_ms_description = {
		en = "Longest opportunistic hesitation in milliseconds, used when an ability can wait.",
	},
	pressure_leash_profile = {
		en = "Pressure leash profile",
	},
	pressure_leash_profile_description = {
		en = "Controls how much bots tighten their melee leash as combat pressure rises. "
			.. "Combat pressure is the summed challenge rating of nearby threats. "
			.. "Auto scales with mission difficulty.",
	},
	pressure_leash_profile_auto = {
		en = "Auto (scales with difficulty)",
	},
	pressure_leash_profile_off = {
		en = "Off",
	},
	pressure_leash_profile_light = {
		en = "Light",
	},
	pressure_leash_profile_medium = {
		en = "Medium",
	},
	pressure_leash_profile_strong = {
		en = "Strong",
	},
	pressure_leash_profile_custom = {
		en = "Custom",
	},
	pressure_leash_start_rating = {
		en = "Pressure start (rating)",
	},
	pressure_leash_start_rating_description = {
		en = "Combat-pressure rating where leash tightening starts. "
			.. "Higher means bots tolerate more nearby danger before staying tighter to the team.",
	},
	pressure_leash_full_rating = {
		en = "Pressure full (rating)",
	},
	pressure_leash_full_rating_description = {
		en = "Combat-pressure rating where leash tightening reaches full strength.",
	},
	pressure_leash_scale_percent = {
		en = "Full-pressure leash (%%)",
	},
	pressure_leash_scale_percent_description = {
		en = "Percentage of the base leash to keep when combat pressure is maxed out.",
	},
	pressure_leash_floor_m = {
		en = "Minimum leash floor (m)",
	},
	pressure_leash_floor_m_description = {
		en = "Smallest melee engagement leash allowed under pressure, in meters.",
	},
	enable_bot_grimoire_pickup = {
		en = "Bot grimoire pickup",
	},
	enable_bot_grimoire_pickup_description = {
		en = "Lets bots carry grimoires. Off by default because grimoires permanently corrupt the team.",
	},
	enable_material_pickup = {
		en = "Bot material pickup",
	},
	enable_material_pickup_description = {
		en = "Lets bots pick up plasteel and diamantine near the team. Only useful with an offline reward mod "
			.. "such as FullSolo. In plain Solo Play, collected materials only show in the tactical overlay.",
	},
	material_pickup_radius = {
		en = "Material pickup radius (m)",
	},
	material_pickup_radius_description = {
		en = "How far from the bot a material pickup may be before the bot goes for it, in meters.",
	},
	enable_bot_tome_pickup = {
		en = "Bot tome pickup",
	},
	enable_bot_tome_pickup_description = {
		en = "Lets bots carry tomes as mules. Tomes block only one curio slot and can be recovered by dropping.",
	},
	pickup_require_tag = {
		en = "Pickups require ping",
	},
	pickup_require_tag_description = {
		en = "Bots only take ammo, grenade refills, books, crates, and stims after a human smart-tags the pickup. "
			.. "Explicit smart-tag orders still use the normal pickup rules.",
	},
	enable_ammo_policy = {
		en = "Bot ammo/grenade pickup policy",
	},
	enable_ammo_policy_description = {
		en = "Bots defer ammo and grenades while humans are below their reserve thresholds. "
			.. "Off restores base-game pickup behavior.",
	},
	enable_pocketable_support = {
		en = "Bot pocketable support",
	},
	enable_pocketable_support_description = {
		en = "Lets bots carry supported stims and crates, then self-use or deploy them conservatively. "
			.. "Bots still leave matching empty pocket slots to humans.",
	},
	enable_smart_tag_orders = {
		en = "Respond to smart-tag pickup orders",
	},
	enable_smart_tag_orders_description = {
		en = "Routes explicit smart-tag interactions on ammo, books, and supported pocketables "
			.. "into the existing bot pickup-order path.",
	},
	enable_com_wheel_responses = {
		en = "Respond to com-wheel requests",
	},
	enable_com_wheel_responses_description = {
		en = "Battle-cry and need-ammo/health calls temporarily bias bot behavior toward the player's request.",
	},
	enable_human_revive_priority = {
		en = "Prioritize rescues",
	},
	enable_human_revive_priority_description = {
		en = "Bots treat downed, netted, ledge-hanging, and captured allies as urgent. "
			.. "Human players are handled before bot allies.",
	},
	sprint_follow_distance = {
		en = "Sprint to catch up at (m)",
	},
	sprint_follow_distance_description = {
		en = "Bots sprint when they fall this far behind the leader. "
			.. "This also covers traversal and rescue sprints. Set to 0 to disable bot sprinting.",
	},
	daemonhost_keepout_distance = {
		en = "Daemonhost keepout distance (m)",
	},
	daemonhost_keepout_distance_description = {
		en = "Bots suppress risky actions inside this distance from a sleeping daemonhost. "
			.. "Movement is softly biased away at closer range.",
	},
	hazard_avoidance_buffer = {
		en = "Hazard avoidance buffer (m)",
	},
	hazard_avoidance_buffer_description = {
		en = "Extra distance added around fused barrel explosion radii before bots dodge away.",
	},
	special_chase_penalty_range = {
		en = "Stop chasing specials into melee at (m)",
	},
	special_chase_penalty_range_description = {
		en = "Beyond this distance, bots prefer to shoot specials instead of running in. "
			.. "Set to 0 to always allow the chase.",
	},
	player_tag_bonus = {
		en = "Response to your pings (score)",
	},
	player_tag_bonus_description = {
		en = "How aggressively bots prioritize targets pinged by the human player. "
			.. "Higher values make bots respond faster. Set to 0 to ignore player pings.",
	},
	melee_horde_light_bias = {
		en = "Light attacks into crowds (score)",
	},
	melee_horde_light_bias_description = {
		en = "Higher values make bots use more quick swings against unarmored hordes. "
			.. "Set to 0 for base-game melee choices.",
	},
	rippergun_bayonet_distance = {
		en = "Rippergun bayonet range (m)",
	},
	rippergun_bayonet_distance_description = {
		en = "Bots use the rippergun bayonet instead of firing only inside this distance, "
			.. "and only against valuable targets. Set to 0 to disable bayonet rewrites.",
	},
	ranged_bash_distance = {
		en = "Ranged bash/whip range (m)",
	},
	ranged_bash_distance_description = {
		en = "Bots use supported ranged weapon bashes and pistol whips instead of firing only inside this distance, "
			.. "and only against valuable targets. Set to 0 to disable ranged bash/whip rewrites.",
	},
	bot_ranged_ammo_threshold = {
		en = "Bot ammo reserve (%%)",
	},
	bot_ranged_ammo_threshold_description = {
		en = "Below this, bots save ammo instead of taking extra ranged shots. "
			.. "If players are low on ammo, bots only grab ammo at or below this level. "
			.. "They still shoot high-priority threats.",
	},
	bot_human_ammo_reserve_threshold = {
		en = "Save ammo for players below (%%)",
	},
	bot_human_ammo_reserve_threshold_description = {
		en = "If any player with a gun is below this, bots leave ammo for players unless they are desperate.",
	},
	bot_human_grenade_reserve_threshold = {
		en = "Save grenade refills for players below (%%)",
	},
	bot_human_grenade_reserve_threshold_description = {
		en = "If any player is below this grenade reserve, bots leave grenade refills for players.",
	},
	warp_weapon_peril_threshold = {
		en = "Warp peril stop line (%%)",
	},
	warp_weapon_peril_threshold_description = {
		en = "Bots stop peril-building warp attacks and Assail crowd bursts once peril reaches this percent, "
			.. "and skip force sword specials that would reach it. Blocking, melee swings and venting stay allowed.",
	},
	-- Healing deferral
	healing_deferral_mode = {
		en = "Healing pickup priority",
	},
	healing_deferral_mode_description = {
		en = "Choose when bots leave healing for players. Off lets bots heal normally.",
	},
	healing_deferral_mode_off = {
		en = "Off",
	},
	healing_deferral_mode_stations_only = {
		en = "Health stations only",
	},
	healing_deferral_mode_stations_and_deployables = {
		en = "Health stations and med-crates",
	},
	healing_deferral_human_threshold = {
		en = "Give healing to players below (%%)",
	},
	healing_deferral_human_threshold_description = {
		en = "Bots let players heal first when any player's health is below this.",
	},
	healing_deferral_emergency_threshold = {
		en = "Bot self-heal emergency (%%)",
	},
	healing_deferral_emergency_threshold_description = {
		en = "Bots ignore the rule above and heal themselves below this. Set to 0 to never override.",
	},
	healing_deferral_require_station_tag = {
		en = "Health stations require ping",
	},
	healing_deferral_require_station_tag_description = {
		en = "Bots use health stations only after a human smart-tags the station. Med-crates and stims are unchanged.",
	},
	-- Bot profiles
	bot_slot_1_profile = {
		en = "Bot slot 1 (Solo Play)",
	},
	bot_slot_1_profile_description = {
		en = "Chooses the class for this slot. "
			.. "If a Tertium bot fills it, that takes priority. "
			.. "None keeps the base-game Veteran bot.",
	},
	bot_slot_2_profile = {
		en = "Bot slot 2 (Solo Play)",
	},
	bot_slot_2_profile_description = {
		en = "Chooses the class for this slot. "
			.. "If a Tertium bot fills it, that takes priority. "
			.. "None keeps the base-game Veteran bot.",
	},
	bot_slot_3_profile = {
		en = "Bot slot 3 (Solo Play)",
	},
	bot_slot_3_profile_description = {
		en = "Chooses the class for this slot. "
			.. "If a Tertium bot fills it, that takes priority. "
			.. "None keeps the base-game Veteran bot.",
	},
	bot_slot_4_profile = {
		en = "Bot slot 4 (Tertium)",
	},
	bot_slot_4_profile_description = {
		en = "Only used when a Tertium mod adds a fourth bot. None keeps the base-game Veteran bot.",
	},
	bot_slot_5_profile = {
		en = "Bot slot 5 (Tertium)",
	},
	bot_slot_5_profile_description = {
		en = "Only used when a Tertium mod adds a fifth bot. None keeps the base-game Veteran bot.",
	},
	bot_profile_none = {
		en = "None (base-game Veteran)",
	},
	bot_profile_veteran = {
		en = "Veteran - Plasma Gun + Power Sword",
	},
	bot_profile_zealot = {
		en = "Zealot - Bolt Pistol + Heavy Eviscerator",
	},
	bot_profile_zealot_chorus = {
		en = "Zealot (Chorus of Spiritual Fortitude) - Purgation Flamer + Relic Blade",
	},
	bot_profile_psyker = {
		en = "Psyker - Electrokinetic Staff + Force Greatsword",
	},
	bot_profile_psyker_dome = {
		en = "Psyker (Telekine Dome) - Inferno Staff + Force Sword",
	},
	bot_profile_psyker_shriek = {
		en = "Psyker (Venting Shriek) - Electrokinetic Staff + Force Greatsword",
	},
	bot_profile_ogryn = {
		en = "Ogryn - Ripper Gun + Delver's Pickaxe",
	},
	bot_profile_ogryn_gunlugger = {
		en = "Ogryn (Point-Blank Barrage) - Twin-Linked Heavy Stubber + Bully Club",
	},
	bot_profile_adamant_charge = {
		en = "Arbites (Break the Line) - Exterminator Shotgun + Arbites Shock Maul",
	},
	bot_profile_adamant_stance = {
		en = "Arbites (Castigator's Stance) - Exterminator Shotgun + Arbites Shock Maul",
	},
	bot_profile_broker_rage = {
		en = "Hive Scum (Rampage!) - Dual Stub Pistols + Bone Saw",
	},
	bot_profile_broker_stimm = {
		en = "Hive Scum (Stimm Supply) - Needle Pistol + Bone Saw",
	},
	bot_profile_cryptic_discharge = {
		en = "Skitarius (Voltaic Emitter) - Arc Rifle + Arc Maul",
	},
	bot_profile_cryptic_chordclaw = {
		en = "Skitarius (Chordclaw Strike) - Phosphor Blast Pistol + Paired Transonic Blades",
	},
	bot_profile_dauntless_banner = {
		en = "Sister (Icon of Purity) - Meltagun + Mace of the Righteous",
	},
	bot_profile_dauntless_prayer = {
		en = "Sister (Shield of Aversion) - Stakethrower + Tactical Axe",
	},
	bot_weapon_quality = {
		en = "Bot weapon quality",
	},
	bot_weapon_quality_description = {
		en = "Sets bot weapon power level for every configured bot slot. Auto scales with mission difficulty. "
			.. "With Match player gear on, this only applies to slots where you have no weapon equipped.",
	},
	bot_weapon_quality_auto = {
		en = "Auto (scales with difficulty)",
	},
	bot_weapon_quality_low = {
		en = "Low (Sedition/Uprising)",
	},
	bot_weapon_quality_medium = {
		en = "Medium (Malice/Heresy)",
	},
	bot_weapon_quality_high = {
		en = "High (Damnation)",
	},
	bot_weapon_quality_max = {
		en = "Max (fully upgraded)",
	},
	enable_adapt_player_level = {
		en = "Match player level",
	},
	enable_adapt_player_level_description = {
		en = "Bots take your character level and trim their talent build to the talent points you have.",
	},
	enable_adapt_player_gear = {
		en = "Match player gear",
	},
	enable_adapt_player_gear_description = {
		en = "Bot weapons take the power, blessings and perks of the weapon in your same slot. "
			.. "Slots where you have nothing equipped fall back to the Bot weapon quality setting.",
	},
	adapt_player_skill_mode = {
		en = "Adapt bot skill to player",
	},
	adapt_player_skill_mode_description = {
		en = "Adjusts bot reaction time based on your level and how you play this mission. "
			.. "Match: bots react slower when you struggle and sharper when you do well. "
			.. "Compensate: the reverse. Builds on the human-likeness timing profile. "
			.. "Only changes bot reaction timing; skill tracking is a separate setting.",
	},
	adapt_player_skill_mode_off = {
		en = "Off",
	},
	adapt_player_skill_mode_match = {
		en = "Match",
	},
	adapt_player_skill_mode_compensate = {
		en = "Compensate",
	},
	enable_adapt_player_outfit = {
		en = "Match player outfit tier",
	},
	enable_adapt_player_outfit_description = {
		en = "Bots wear starter outfits at low player level and curated outfits at high player level.",
	},
	enable_skill_tracking = {
		en = "Track player skill",
	},
	enable_skill_tracking_description = {
		en = "Records your skill score for each Solo Play mission for the skill dashboard (/bb_skill, /bb_skill_report). "
			.. "Works whether or not bot skill adaptation is on.",
	},
	skill_dashboard_keybind = {
		en = "Skill dashboard keybind",
	},
	skill_dashboard_keybind_description = {
		en = "Opens or closes the in-game skill dashboard. Same as /bb_skill.",
	},
	bot_survivability_profile = {
		en = "Bot survivability",
	},
	bot_survivability_profile_description = {
		en = "Controls the base-game bot stat buff. Auto keeps the game's difficulty scaling. "
			.. "None disables the stat buff without forcing low-tier bot cosmetics.",
	},
	bot_survivability_profile_auto = {
		en = "Auto (scales with difficulty)",
	},
	bot_survivability_profile_none = {
		en = "None (no stat buff)",
	},
	bot_survivability_profile_medium = {
		en = "Medium",
	},
	bot_survivability_profile_high = {
		en = "High",
	},
	enable_bot_incoming_damage_reduction = {
		en = "Bot incoming damage reduction",
	},
	enable_bot_incoming_damage_reduction_description = {
		en = "Base-game default: some enemy attacks deal less damage to bot targets. "
			.. "Disable to make bots take normal player-target damage from those attacks.",
	},
	-- Diagnostics
	enable_debug_logs = {
		en = "Debug logging",
	},
	enable_debug_logs_description = {
		en = "Controls how much BetterBots writes to the console and log file.",
	},
	debug_log_level_off = {
		en = "Off",
	},
	debug_log_level_info = {
		en = "Info - important confirmations only",
	},
	debug_log_level_debug = {
		en = "Debug - ability choices and events",
	},
	debug_log_level_trace = {
		en = "Trace - very verbose",
	},
	enable_event_log = {
		en = "Detailed event log",
	},
	enable_event_log_description = {
		en = "Writes a detailed BetterBots event log file for troubleshooting.",
	},
	enable_perf_timing = {
		en = "Performance timings",
	},
	enable_perf_timing_description = {
		en = "Measures how much time each BetterBots system takes. Use /bb_perf to view or reset it.",
	},
	enable_bot_performance_tracking = {
		en = "Record bot performance",
	},
	enable_bot_performance_tracking_description = {
		en = "Adds each bot's build, kills, damage, downs and ability use to the mission history "
			.. "(betterbots_skill_history.json, newest 500 missions) for comparing builds and ability rules. "
			.. "Records bots only in missions you host (Solo Play). Turns on mission tracking even with Track player skill off.",
	},
}

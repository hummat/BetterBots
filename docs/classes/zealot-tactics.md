# Zealot — Bot Tactical Heuristics

> Sources: community guides, Steam discussions, decompiled source checked against 1.14.2 (`Darktide-Source-Code` `7c1725139`). See bottom for links.

**Shipped bot templates** (`scripts/mods/BetterBots/bot_profile_templates_zealot.lua`; build sources and bot swaps in the comment above each entry's `talents`):
- `zealot`: Fury of the Faithful (Redoubled Zeal), Martyrdom, Stunstorm Grenade, heavy eviscerator and bolt pistol. Based on "Holy Gains - Havoc 40" by charname.
- `zealot_chorus`: Chorus of Spiritual Fortitude, Blazing Piety, Blades of Faith, relic blade and purgation flamer. Based on "SPICY'S META HAVOC 40 ZEALOT" by randomspicy.
- `zealot_shroudfield` (v2.0): Shroudfield (`zealot_stealth`), `zealot_flame_grenade`, Martyrdom (`zealot_martyrdom`) with `zealot_resist_death`. Based on "Go Go Gadget Daemonhost Impregnator" by Harelike abhuman.

## Fury of the Faithful (`zealot_dash`)

**Cooldown:** 30 resource per charge at 1/s (30s per charge; Redoubled Zeal adds a second charge) | **Role:** Gap-closer + toughness recovery + burst damage

### USE WHEN
- Toughness below 30% with enemies nearby and target at 3-20m — dash restores 50% toughness
- Elite/special at 5-20m — guaranteed crit + 100% rending on first post-dash hit
- Ally being disabled (`priority_target_enemy`) and target > 4m away, or hard ally aid (`knocked_down`, `ledge`, `netted`, `hogtied`) with ally > 3m away
- 3+ enemies in path — AoE impact damage in 3m radius during lunge
- With Unrelenting Fury (`zealot_fotf_refund_cooldown`): prefer an elite or special the bot can kill within 5s of the dash; the first such kill refunds 20% of a charge (`zealot_buff_templates.lua:2821-2856`; [kuli guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3088553235))
- Open on the dash target with a real attack: the +25% damage, crit and rending buff lasts 3s and goes to the first non-push melee hit (`zealot_buff_templates.lua:1227-1329`); pushes do not consume it

### DON'T USE WHEN
- Target is a Crusher (super armor), has a void shield, or has `resistant` armor (Bulwark, Reaper, Plague Ogryn): the dash STOPS on contact (`zealot_lunge_templates.lua:93-97`); the kuli guide lists the same stop set as Carapace and Unyielding
- Bot is airborne: the dash cannot start while jumping or falling (community, unverified)
- Already in melee range (<3m) — wastes the distance traversal and crit window
- No enemies visible

### PROPOSED BOT RULES
```
IF toughness_pct < 0.30 AND num_nearby > 0 AND target_dist > 3 AND target_dist < 20
   AND NOT target_has_super_armor THEN activate (HIGH)
IF (target has "special" or "elite") AND target_dist > 5 AND target_dist < 20
   AND NOT target_has_super_armor THEN activate (MEDIUM)
IF priority_target_enemy AND target_dist > 4 THEN activate (HIGH)
IF target_ally_needs_aid AND need_type IN {knocked_down, ledge, netted, hogtied} AND ally_dist > 3 THEN activate (HIGH)
BLOCK IF target_dist < 3
BLOCK IF target_breed IN {chaos_ogryn_bulwark, chaos_ogryn_executor, chaos_plague_ogryn}
```
**Confidence:** HIGH

**Current BetterBots rule** (`scripts/mods/BetterBots/heuristics_zealot.lua:107-170`, balanced preset): blocks with no target (`zealot_dash_block_no_target`); then, with Until Death's ability modifier (`zealot_resist_death_ability`), fires on health < 30% with 1+ nearby at any target distance (`zealot_dash_resist_death_emergency`; any non-stealth combat ability grants 4s unkillable); then blocks target < 3m, an interacting ally within 12m, or a super-armor target (`target_is_super_armor`); fires on hard ally aid (ally > 3m), priority target > 4m, toughness < 30% with enemies nearby and target 3-20m, elite/special at 5-20m; with Redoubled Zeal (`zealot_additional_charge_of_ability`) and 2+ charges left, an elite/special at 3-20m (`zealot_dash_spare_charge_elite`); else 2+ nearby enemies with target 4-15m. No breed block for Bulwarks or Plague Ogryns. Talent rules (#38) run only while `enable_talent_aware_abilities` is on (default on) and log `talent rule <rule> (talent=, activate=)` at debug level.

**Added in v2.0** (not in the proposed rules): `zealot_dash_resist_death_emergency`, `zealot_dash_spare_charge_elite`.

---

## Shroudfield (`zealot_invisibility`)

**Cooldown:** 30 resource at 1/s (30s); Perfectionist (`zealot_stealth_cooldown_regeneration`) refunds part of a charge on a stealth kill | **Role:** Defensive escape / aggro shed

**Bot note:** Offensive backstab value is limited since bots can't pathfind behind enemies. Primary bot value is **defensive** (shed aggro, toughness recovery on exit, repositioning).

### USE WHEN
- Emergency survival: `toughness_pct < 0.20 AND num_nearby >= 3`
- Low health alone only on non-Martyrdom builds: `health_pct < 0.25`
- Overwhelmed: `num_nearby >= 5 AND toughness_pct < 0.50`
- Elite/monster present and toughness OK (offensive use, lower priority)
- No hurry to break stealth: resource regen keeps running while stealthed (no `pause_resource_regen_settings` on `zealot_invisibility`, `zealot_abilities.lua:56-70`), and the community advice is to land the backstab late in the window on the biggest target (ogryns, monstrosities) for the largest refund ([Mister E](https://www.youtube.com/watch?v=35-2NhvWAFU); community)

### DON'T USE WHEN
- No enemies nearby — pure waste
- Bot is only frontliner and allies are nearby: dumps aggro on team: melee enemies re-target another player at once (community, [kuli guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3088553235))
- Daemonhost or Pack Master already locked on the bot: they keep aggro through stealth (community, unverified)
- About to throw a grenade or knife: breaks stealth

### PROPOSED BOT RULES
```
IF toughness_pct < 0.20 AND num_nearby >= 3 THEN activate (CRITICAL)
IF health_pct < 0.25 AND NOT talent(zealot_martyrdom) THEN activate (CRITICAL)
IF num_nearby >= 5 AND toughness_pct < 0.50 THEN activate (HIGH)
IF (target has "elite" or "monster") AND num_nearby >= 1 AND toughness_pct > 0.20 THEN activate (MEDIUM)
BLOCK IF num_nearby == 0
BLOCK IF allies_in_coherency == 0 AND num_nearby > 2  -- don't dump aggro if team isn't nearby
```
**Confidence:** HIGH

**Current BetterBots note:** the shipped Martyrdom carve-out keeps Shroudfield pressure-based, not health-based. Low health alone is not a panic trigger when the bot has `zealot_martyrdom`, because the keystone pays for staying wounded.

**Current BetterBots rule** (`scripts/mods/BetterBots/heuristics_zealot.lua:203-238`, balanced preset): blocks with no enemies nearby; fires on toughness < 30% with 2+ nearby, health < 30% without Martyrdom, 4+ nearby with toughness < 60%; with `zealot_leaving_stealth_restores_toughness` (#38, talent-aware setting), toughness < 50% with 2+ nearby (`zealot_stealth_leave_toughness_reset`, the exit restores toughness); or an ally needing aid within 12m with 2+ nearby. There is no offensive elite/monster trigger and no coherency block.

**Added in v2.0** (not in the proposed rules): `zealot_stealth_leave_toughness_reset`.

---

## Chorus of Spiritual Fortitude / Relic (`zealot_relic`)

**Cooldown:** 60 resource at 1/s (60s); regen pauses from channel start until the relic is unwielded | **Channel duration:** 3.67s after a 0.5s wield (5.5s before 1.13.0), uninterruptible | **Buff range:** units in coherency | **Stagger:** 10m on the first tick, 8m after; forced 2s stagger within 4m | **Role:** Team toughness support + boss/elite stagger (Tier 3 item-based)

> Renamed from "Bolstering Prayer" — `zealot_bolstering_prayer` is the talent name; in-game UI calls it Chorus of Spiritual Fortitude. The `_relic` suffix matches the inventory item.

### Mechanics (decompiled source, `zealot_relic.lua:L93-L158`, `action_zealot_channel.lua`)
- Channel is **uninterruptible** (`uninterruptible = true`) for the full 3.67s (`total_time = 3.6666666666666665`); `action_wield` (0.5s) chains into it automatically and the channel queues `wield_previous` when it ends. The charge is spent at channel start (`action_zealot_channel.lua:118`)
- Ticks every 0.8s, the first at channel start, about 5 per channel. Each tick gives every unit in coherency (the Zealot included) 1.5s `unkillable` + `stun_immune` (`bolstering_prayer_resist_death`), 20% toughness, and a +15 max toughness stack (up to 5 = +75, 10s) (`action_zealot_channel.lua:176-192`)
- Units in coherency also replenish 25% toughness per second during the channel (`action_zealot_channel.lua:145-155`)
- The stagger is part of the base ability (`zealot_bolstering_prayer` grants `zealot_channel_staggers`, `zealot_talents.lua:153-162`). The first tick suppresses every aggroed suppressible minion with line of sight and staggers enemies within 10m; later ticks only reach enemies within 8m (`action_zealot_channel.lua:217-269,348-402`)
- Enemies within 4m get a forced 2s stagger every tick; bosses only on the first and odd ticks (`action_zealot_channel.lua:404-436`)
- Older claims of a 100% self toughness restore, +400 flat toughness, 40% TDR during the channel and a 15m suppression aura came from `talent_settings_zealot.lua` zealot_3.combat_ability, which the channel never reads; the source wins

### USE WHEN
- **Monstrosity spawn or entry**: community top play deploys the Relic as the monstrosity appears, using the stagger to cancel its first slam/grab (community, unverified). Source: bosses within 4m get a forced 2s stagger on the first and odd ticks. Treat as the dominant trigger, not as a panic button.
- Ally about to go down in coherency: each tick gives 1.5s Unkillable and stun immunity to every coherent ally (`zealot_buff_templates.lua:148-157`)
- Corruption: the channel heals corruption only with the Mortis Trials buff `hordes_buff_zealot_channel_heals_corruption` (`action_zealot_channel.lua:66,194`); outside that mode it is no reason to channel
- Average ally toughness < 40% AND allies in coherency >= 2 AND `num_nearby < 2`
- Self toughness < 25% AND `num_nearby < 3`
- Ally downed in coherency AND `num_nearby < 3`: the channel buff helps the reviver, the stagger buys time
- Off cooldown and the team is fighting: the community advice is to run Chorus for uptime and not hoard it like a medipack ([randomspicy](https://darktide.gameslantern.com/builds/9ede2ba5-850b-41d0-9325-4f42cddf9836/spicys-meta-havoc-40-zealot), [Vror](https://darktide.gameslantern.com/builds/a23c8d9e-489f-406c-a187-79972a2dcf4b/actual-chorus-meta-havoc-40); community)

### DON'T USE WHEN
- `allies_in_coherency == 0`: the buffs reach only units in coherency
- `num_nearby >= 3 AND no_monstrosity` — vulnerable during the ~4s commit; only acceptable if a monstrosity threat justifies the trade
- About to engage at melee range: bot will be locked into the relic for ~4s; ranged enemies beyond 8m resume firing after the first pulse ([Fatshark 1.13.0 dev note](https://www.playdarktide.com/news/depths-of-the-damned-free-update-out-now); `action_zealot_channel.lua:244-269`)

### PROPOSED BOT RULES
```
IF enemy_monstrosity_in_proximity AND distance < 20 THEN activate (HIGH)  -- dominant trigger
IF hordes_buff_zealot_channel_heals_corruption AND allies_in_coherency >= 2 THEN activate (HIGH)
IF avg_ally_toughness_pct < 0.40 AND allies_in_coherency >= 2 AND num_nearby < 2 THEN activate (HIGH)
IF toughness_pct < 0.25 AND num_nearby < 3 THEN activate (MEDIUM)
IF target_ally_needs_aid AND ally_dist < 10 AND num_nearby < 3 THEN activate (MEDIUM)
BLOCK IF num_nearby >= 3 AND NOT enemy_monstrosity_in_proximity
BLOCK IF allies_in_coherency == 0
```
**Confidence:** HIGH on monstrosity trigger (community). The vanilla `_can_activate_zealot_relic` (`cumulative_challenge_rating >= 1.75` within 10m, `bt_bot_conditions.lua:7-40`) is unreachable because the relic has no ability template, so `can_activate_ability` returns false first (`bt_bot_conditions.lua:70-72`). BetterBots has no challenge-rating trigger; its monster trigger covers any aggroed monster within 20m, not only the current target.

**Current BetterBots rule** (`scripts/mods/BetterBots/heuristics_zealot.lua:263-303`, balanced preset):
```
IF in_hazard AND num_nearby >= 1 THEN activate   -- zealot_relic_hazard
BLOCK IF num_nearby >= 5 AND toughness_pct < 0.30   -- zealot_relic_block_overwhelmed
IF (target_is_monster AND NOT target_is_dormant_daemonhost AND target_enemy_distance < 20)
   OR nearest aggroed monster < 20m THEN activate   -- zealot_relic_monster
IF allies_in_coherency >= 2 AND max_ally_corruption_pct > 0.10
   AND stacks(hordes_buff_zealot_channel_heals_corruption) > 0 THEN activate   -- zealot_relic_corruption_heal
IF ally_interacting AND allies_in_coherency >= 1 AND num_nearby >= 1 THEN activate   -- zealot_relic_protect_interactor
IF avg_ally_toughness_pct < team_toughness AND allies_in_coherency >= 2
   AND num_nearby < team_max_enemies THEN activate   -- zealot_relic_team_low_toughness
IF toughness_pct < self_critical_toughness AND num_nearby < self_max_enemies THEN activate   -- zealot_relic_self_critical
BLOCK IF allies_in_coherency == 0   -- zealot_relic_block_no_allies
ELSE hold   -- zealot_relic_hold
```
Balanced: team_toughness 0.40, team_max_enemies 2, self_critical_toughness 0.25, self_max_enemies 3 (thresholds `:240-261`). The proposed monstrosity and corruption-heal triggers are implemented in v2.0 as `zealot_relic_monster` (`heuristics_zealot.lua:264-274`) and `zealot_relic_corruption_heal`; neither is talent-gated. The monster check falls back to `context.nearest_aggroed_monster_distance(20)` (`heuristics_context.lua:659-680`), which scans the side's aggroed-minion array because the 5m `enemies_in_proximity` scan cannot see 20m (`bot_perception_extension.lua:8`, `:178`); a dormant daemonhost is never aggroed, so it does not count. The `allies_in_coherency == 0` block comes after the other checks, so the self-critical trigger also fires alone.

**Commit warning:** the bot holds the relic for the full channel (~4.2s including the wield). Damage cannot interrupt it (`uninterruptible`). Since 1.13.0 the channel takes `stop_input = "cancel_channeling"`, chainable after 0.5s. BetterBots queues it once per channel when health < 0.20, 3+ enemies are nearby and nobody is in coherency (`scripts/mods/BetterBots/item_fallback.lua:506-560`, debug log `relic channel aborted (health=, nearby=, coherency=0)`). The abort is gated by `enable_relic_channel_abort` (default on). For 2s after an abort the item fallback does not re-lock the relic, since the channel exits through `action_unwield_to_previous`. **Added in v2.0** (not in the proposed rules): the channel abort.

---

## Grenades (Tier 3 — implemented)

| Grenade | USE WHEN | DON'T USE WHEN | Confidence |
|---------|----------|----------------|------------|
| Stun | Clustered elite/special pressure, dense crowds that need an interrupt window, or a clutch: ally down inside a horde, objective about to be lost (community advice is to save it for these, [Mister E](https://www.youtube.com/watch?v=35-2NhvWAFU)). The electrocution ignores Bulwark shields (community, [kuli guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3088553235), unverified) | Scattered enemies, point-blank throws, monstrosities and captains (not staggered by it, community, unverified) | HIGH |
| Flame | Horde of unarmoured or lightly armoured enemies, or a chokepoint to deny for 15s (enemies path around the fire, [kuli guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3088553235), community) | At bot's feet, melee range, carapace packs (fire does x0.1 to carapace, community, unverified), or immediately after another control grenade | MEDIUM |
| Throwing Knives | Special/elite at 5m+; use aggressively (12 charges; refill 1 per elite or special melee kill and from ammo pickups, `zealot_buff_templates.lua:3897-3938`) | Hordes, point-blank, monsters, super armor (no damage, `zealot_damage_profile_templates.lua:256-301`), Bulwarks and Maulers | HIGH |

**Current BetterBots rule** (`scripts/mods/BetterBots/heuristics_grenade.lua`, balanced preset):
- Stun (`_grenade_disruption` at `:390-425`, reuse delay `:805-817`): blocked under 4m; fires on 2+ elites/specials with 4+ nearby, challenge >= 3.5 and distance >= 6m, on an elite/special target with 3+ nearby at >= 6m, on 5+ nearby with challenge >= 2.5, or as a defensive fallback (ally needing aid with 2+ nearby, ranged pressure, melee pressure). A 6/8/10s reuse delay applies to non-explosive grenades.
- Flame (`:752-764`): blocked under 4m; fires on 5+ nearby with challenge >= 2.5; same reuse delay.
- Knives (`:314-341`): elite/special target at >= 5m with no upper limit; blocks dormant daemonhosts, monsters, super armor and `HIGH_ARMOR_BREEDS` (Bulwark, Crusher, Mauler, `:74-78`). Reapers are not blocked; knives do x0.5 against `resistant`.

Grenade tactics (#80, `enable_grenade_tactics`, see `docs/classes/grenade-inventory.md`): knives are `direct_impact`, Flame is `aoe_lethal` (densest cluster anchor, 3m scoring radius, claimed 10s against other bots), Stunstorm is `aoe_control` (anchored on the enemy nearest a downed, aided or interacting ally, else the densest cluster).

---

## Sources

- [Zealot Infodump (No Stealth) — GamesLantern](https://darktide.gameslantern.com/builds/9a4fa304-0b88-4cf8-827a-d0435327a8c3/zealot-infodump-no-stealth-auric)
- [Zealot Infodump (Stealth) — GamesLantern](https://darktide.gameslantern.com/builds/9a7a817d-6ef9-49b6-9e1e-c6f1d03b3fec/zealot-infodump-stealth-auric)
- [Steam: Zealot Talents & Mechanics 1.14.x (kuli)](https://steamcommunity.com/sharedfiles/filedetails/?id=3088553235)
- [Fatshark: Depths of the Damned update notes (1.13.0 Zealot and Chorus changes)](https://www.playdarktide.com/news/depths-of-the-damned-free-update-out-now)
- [SPICY'S META HAVOC 40 ZEALOT (randomspicy), GamesLantern](https://darktide.gameslantern.com/builds/9ede2ba5-850b-41d0-9325-4f42cddf9836/spicys-meta-havoc-40-zealot)
- [Actual Chorus Meta (Havoc 40) (Vror), GamesLantern](https://darktide.gameslantern.com/builds/a23c8d9e-489f-406c-a187-79972a2dcf4b/actual-chorus-meta-havoc-40)
- [Mister E: The BEST Zealot Builds of 2025 (uploaded 2026-01-05)](https://www.youtube.com/watch?v=35-2NhvWAFU)
- [Perfected Relic Warrior — GamesLantern](https://darktide.gameslantern.com/builds/9da39b45-5a0a-4ed1-9b0e-670f8ad96e33/perfected-relic-warrior-with-explanation-and-tips)
- [TheGamer: Zealot Tips](https://www.thegamer.com/warhammer-40000-darktide-zealot-preacher-class-guide/)

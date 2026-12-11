# Hive Scum — Bot Tactical Heuristics

> Sources: community guides, Steam discussions, decompiled source v1.14.2 (`Darktide-Source-Code` `7c1725139`). Engine paths are relative to `scripts/` in that repo; BetterBots paths start with `scripts/mods/BetterBots/`. Mechanics, inputs and coverage per ability: `docs/classes/hive-scum.md`. See bottom for links.

## Key Class Trait: Glass Cannon

Base toughness 100 and HP 150 (`settings/toughness/archetype_toughness_templates.lua:130-148`; `settings/archetype/archetypes/broker_archetype.lua:33`). That is not the lowest of any class (Psyker has 75 toughness, and 150 HP is shared with other classes); the class survives by dodging, and community guides call its toughness ceiling low. Both Desperado and Rampage refill toughness on activation (`settings/ability/ability_templates/broker_focus.lua:36`, `broker_punk_rage.lua:37`). **Toughness-based triggers should be weighted heavily.**

An untalented Hive Scum bot (vanilla `bot_broker_*` profiles ship `talents = {}`, `settings/bot_profiles/ingame_bot_profiles.lua:1028`) gets the base kit: Desperado + Blinder (`settings/archetype/archetypes/broker_archetype.lua:62-70`). Rampage, Stimm Supply, the other blitzes and the Cartel Special need a talented bot profile.

Every ability below was validated in game on 2026-12-03 (runs in `docs/classes/hive-scum.md`). Stimm Supply fired only through testing-preset overrides; its balanced-preset rule has not fired in game yet.

---

## Desperado (`broker_focus`)

**Recharge:** cost 45 at 1 per second (45s), regen paused while the stance buff runs (`settings/talent/talent_settings_broker.lua:121`; `settings/ability/player_abilities/abilities/broker_abilities.lua:12`, `:18`, `:22-33`) | **Duration:** 10s; with Enhanced Desperado, each close-range ranged kill pushes the end back by 1s, capped at 10s remaining (`talent_settings_broker.lua:125-129`; `settings/buff/archetype_buff_templates/broker_buff_templates.lua:234-258`) | **Role:** Ranged burst + toughness recovery + ammo sustain

### USE WHEN
- Toughness is low: instant toughness refill is critical for this fragile class
- 2+ ranged enemies: the stance grants suppression immunity and counts as dodging ranged attacks (`broker_buff_templates.lua:345-349`). Players use it to walk out against gunner packs or snipers pinning the team, since nothing can shoot them during it (community, Steam discussion 2026-06)
- About to push into a ranged group: players open engagements with it; activating it late as an escape is a listed common mistake (community, Games Lantern guide)
- Ammo clip low with several enemies nearby: free reloads
- 5+ enemies at close-mid range with Enhanced Desperado: the kill extension rewards sustained engagement

### DON'T USE WHEN
- No enemies in engagement range: wastes the 10s window
- Full toughness, full ammo, few enemies: low value
- Purely melee engagement with no ranged threats: the ranged protection goes unused, and players warn against panic-activating it inside a melee horde (community, Steam discussion 2026-06)

### CURRENT BETTERBOTS RULES (`heuristics_hive_scum.lua:28-43`)
```
BLOCK IF num_nearby == 0                                   (broker_focus_block_no_enemies)
IF toughness_pct < low_toughness           THEN activate   (broker_focus_low_toughness)
IF target_enemy_type == "ranged" AND num_nearby >= ranged_nearby THEN activate (broker_focus_ranged_pressure)
IF num_nearby >= density_nearby            THEN activate   (broker_focus_density)
ELSE hold                                                  (broker_focus_hold)
```
Per-preset thresholds (`BROKER_FOCUS_THRESHOLDS`, `heuristics_hive_scum.lua:6-11`):

| Preset | `low_toughness` | `ranged_nearby` | `density_nearby` |
|---|---|---|---|
| testing | 0.80 | 1 | 2 |
| aggressive | 0.65 | 1 | 3 |
| balanced | 0.50 | 2 | 4 |
| conservative | 0.35 | 3 | 6 |

Balanced keeps the original hardcoded values. Testing has its own lowest bar, then the testing-profile override still applies on top.

### NOT YET IMPLEMENTED
- Ammo-low trigger (`clip low AND num_nearby >= 3`)
- "Already in stance" block is unnecessary: the single charge is spent at action start and regen is paused while the buff runs (`broker_focus.lua:32-33`; `broker_abilities.lua:22-33`), so `can_use_ability` stays false during the stance.
- The `broker_focus_density` rule fires on 4+ nearby enemies of any kind (balanced). Community advice says the stance is wasted in a pure melee horde; a melee-only density block would match it.

**Confidence:** HIGH

---

## Rampage! (`broker_punk_rage`)

**Recharge:** cost 30 at 1 per second (30s), regen paused while the stance buff runs (`talent_settings_broker.lua:143`; `broker_abilities.lua:68`, `:75`, `:79-90`) | **Duration:** 10s; each melee hit pushes the end back by 0.3s, capped at 10s remaining (`talent_settings_broker.lua:154-157`; `broker_buff_templates.lua:674-692`) | **Role:** Melee burst + toughness recovery + stun immunity

### USE WHEN
- Toughness is low: instant toughness refill. Players keep it as the emergency button for this reason (community, Steam discussion 2026-06)
- 3+ melee enemies close: stun and slowdown immunity, +35% melee power, +20% melee attack speed, 25% damage reduction (`broker_buff_templates.lua:577-602`; `talent_settings_broker.lua:153`, `:160-161`)
- Elite or monster in melee range
- Horde wave incoming: natural frontliner role
- An ally is down or being revived in a melee crowd, if the bot has `broker_ability_punk_rage_sub_3`: the shout heavy-staggers unstaggered enemies within 4.5m on activation and again when Rage ends (`settings/ability/shout_target_templates.lua:35-50`; `broker_buff_templates.lua:632-636`, `:711-719`). Players take it for revives, armor packs and bosses (community, Games Lantern H40 build)

### DON'T USE WHEN
- No melee targets nearby: the stance auto-wields melee (`broker_punk_rage.lua:31`) and the buff runs out unused
- Enemies are mainly distant ranged: Desperado is better
- Cartel Special buff already active: players use the stimm as a backup when Rampage is recharging instead of stacking both (community, Gamesear guide, unverified)

### CURRENT BETTERBOTS RULES (`heuristics_hive_scum.lua:45-66`)
```
BLOCK IF num_nearby == 0                                          (broker_rage_block_no_enemies)
IF toughness_pct < low_toughness                  THEN activate   (broker_rage_low_toughness)
IF num_nearby >= melee_nearby AND melee_count >= melee_count THEN activate (broker_rage_melee_pressure)
IF elite_count + monster_count >= 1 AND num_nearby >= 1 THEN activate (broker_rage_elite_pressure)
IF num_nearby >= density_nearby                   THEN activate   (broker_rage_density)
BLOCK IF target_enemy_type == "ranged" AND num_nearby <= 2        (broker_rage_block_ranged_only)
ELSE hold                                                         (broker_rage_hold)
```
Per-preset thresholds (`BROKER_RAGE_THRESHOLDS`, `heuristics_hive_scum.lua:13-18`; the elite-pressure and ranged-only rules are fixed):

| Preset | `low_toughness` | `melee_nearby` | `melee_count` | `density_nearby` |
|---|---|---|---|---|
| testing | 0.80 | 2 | 1 | 3 |
| aggressive | 0.65 | 2 | 1 | 4 |
| balanced | 0.50 | 3 | 2 | 5 |
| conservative | 0.35 | 4 | 3 | 7 |

Rule names use the short `broker_rage_*` prefix; dispatch keys on the template name `broker_punk_rage` (`heuristics_hive_scum.lua:87`).

**Confidence:** HIGH

---

## Stimm Supply (`broker_ability_stimm_field`)

**Recharge:** cost 60 at 1 per second (60s), regen paused while the owner's field exists (`talent_settings_broker.lua:174`; `broker_abilities.lua:98`, `:101`, `:105-130`) | **Field:** 3m radius, 20s lifetime, corruption heal every 0.25s (`talent_settings_broker.lua:175`, `:180-183`) | **Role:** Team corruption healing + area buff (Tier 3 item-based)

The field also carries the Stimm Lab buffs when deployed, and it spends the owner's Cartel Special charge to do so (`extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field.lua:86-100`). With no Cartel Special charge it only heals corruption, which players also report (community, Steam discussion 2025-12). With `broker_ability_stimm_field_sub_2` it also applies Chem Toxin to enemies inside (`broker_talents.lua:566-569`). So the field has value beyond corruption.

With `broker_ability_stimm_field_sub_3` the field's charge is fully restored whenever the Cartel Special regains its charge or a syringe enters `slot_pocketable_small` (`broker_buff_templates.lua:3821-3862`), so field and syringe recharge together. Since 1.14 the Stimm Lab stats from the field and from the owner's own syringe do not stack: each stat applies once, at the higher tier, also across overlapping fields (`broker_buff_templates.lua:4212-4261`; 1.14.0 patch notes). A field placed while the owner's syringe buff runs adds nothing to the owner.

### USE WHEN
- An ally has significant corruption and allies are close
- An ally is reviving/rescuing/interacting under pressure: the field is a 3m anchor at the interaction spot
- The team is stationary or defending a position
- Before major event pushes (community, Games Lantern guide)
- The Cartel Special charge is ready and allies are clustered for a fight: the field hands the Stimm Lab buffs to the whole team. Chemical Dependency players drop it each time it recharges (community, Steam discussion 2026-06)

### DON'T USE WHEN
- Team is mobile/kiting: 3m radius is tiny
- Bot is solo or separated: team support ability

### CURRENT BETTERBOTS RULES (`heuristics_hive_scum.lua:68-82`)
```
BLOCK IF allies_in_coherency == 0                                   (stimm_block_no_allies)
IF ally_interacting AND num_nearby >= 1           THEN activate     (stimm_protect_interactor)
IF max_ally_corruption_pct > corruption_pct       THEN activate     (stimm_corruption_heal)
IF target_ally_needs_aid AND num_nearby >= aid_nearby THEN activate (stimm_ally_aid)
ELSE hold                                                           (stimm_hold)
```
Per-preset thresholds (`STIMM_FIELD_THRESHOLDS`, `heuristics_hive_scum.lua:21-26`):

| Preset | `corruption_pct` | `aid_nearby` |
|---|---|---|
| testing | 0.10 | 1 |
| aggressive | 0.20 | 1 |
| balanced | 0.30 | 2 |
| conservative | 0.45 | 3 |

### NOT YET IMPLEMENTED
- Combat-buff trigger when the bot carries Stimm Lab nodes (field adds Stimm Lab buffs) and allies are clustered in a fight
- "Team retreating" block

**Execution:** item fallback, `press_release` profile (`item_profiles.lua:41-49`, `:151`), with the weapon-switch sequence lock held until the charge is confirmed (`item_profiles.lua:9-30`). The bot is defenseless for about 0.54s while the crate is placed (`settings/equipment/weapon_templates/combat_abilities/broker_stimm_field.lua:102-111`).

**Confidence:** MEDIUM. Tier 3 item-based.

---

## Cartel Special (`broker_ability_syringe`)

**Recharge:** resource cost 15-75 at 1 per second depending on Stimm Lab points (`broker_abilities.lua:139`, `:142-163`) | **Slot:** `slot_pocketable_small`, granted only with at least one Stimm Lab node (`broker_archetype.lua:80-98`) | **Role:** Personal combat buff

Implemented in `pocketable_pickup.lua`, behind `enable_broker_syringe` (default on):
```
BLOCK IF can_use_ability("pocketable_ability") is false
BLOCK IF not high-threat combat (monster target, elite/special with num_nearby >= 3,
      or challenge_rating_sum >= 8 with num_nearby >= 3)      (implies num_nearby >= 3 or a monster target)
HOLD  IF bot's combat ability is Stimm Supply AND (it is ready OR its missing recharge
      < the syringe's full regen time)                         (broker_syringe:hold_for_field)
      (the field spends the syringe charge for its Stimm Lab buffs, proximity_broker_stimm_field.lua:86-100)
ELSE wield (raw wield_4) -> use_self; success = pocketable_ability charge drop
```
The high-threat gate is the map-stimm rule `_stim_threat_high` (`pocketable_pickup.lua:293-311`); the hold is `_stimm_field_needs_syringe_charge` (`:323-336`).

Community practice: Chemical Dependency builds use the stimm as soon as it recharges, from the start of the mission, to keep the stacks up (community, Games Lantern H40 build). Each stack lasts 90s, max 3 (60s, max 4 with `sub_3`) (`talent_settings_broker.lua:454-463`). The high-threat gate lets the stacks lapse between fights. Not yet implemented: use on recharge when the bot has `broker_keystone_chemical_dependency`.

**Confidence:** MEDIUM

---

## Blitz

| Blitz | USE WHEN | DON'T USE WHEN | Current BetterBots rule | Confidence |
|-------|----------|----------------|-------------------------|------------|
| Blinder (`broker_flash_grenade`, 3 / 5 charges, kill recharge) | Clustered specials/elites that need an interrupt, dense clusters, or emergency breathing room. Players also spend it on small problems before they escalate: a few armored enemies, trash crowding a cornered ally, a shooter on the bot (community, Fatshark forum 2026-02) | Single isolated target in a calm fight | `_grenade_disruption_nonexplosive`: 2+ elites/specials with 4+ nearby, challenge ≥3.5 and target ≥6m; elite/special target with 3+ nearby at ≥6m; crowd 5 / challenge 2.5; else the defensive fallback (ally needs aid with 2+ nearby, or ranged or melee pressure at low toughness). Counts drop by 1 when an ally is interacting. Blocked when the target is under 4m, and for 6 / 8 / 10s after the last throw (aggressive / balanced / conservative) (`heuristics_grenade.lua:55-59`, `:96-109`, `:318-378`, `:646-654`, `:698-710`, `:834-840`, `:887-892`) | MEDIUM |
| Chem Grenade (`broker_tox_grenade`, 2 charges) | Chokepoint hordes, monsters, or high-challenge mixed packs that will stay inside the cloud; players call it the fix for being overrun (community, Steam discussion 2026-06) | Open areas the pack will instantly walk around: enemies path around the toxin when they can (community, Games Lantern H40 build), or single small targets | `_grenade_denial`: monster at ≥6m; or 2+ priority targets with 4+ nearby (3+ while an ally interacts), challenge ≥4.0, target ≥6m; or horde 6 / challenge 3.0, shifted by the preset (-1 / -0.5 aggressive, +1 / +0.5 conservative) and by -1 nearby while an ally interacts. Blocked when the target is under 4m (`heuristics_grenade.lua:21-25`, `:96-126`, `:380-412`, `:893-901`) | MEDIUM |
| Boom Bringer (`broker_missile_launcher`, 2 charges) | Monster/boss or priority target beyond 8m. Players aim it at Crushers and armored Ogryn packs, and keep the charges for emergencies because they only come back from grenade pickups (community, Steam discussion 2026-06; Fatshark forum 2026-02) | Close range, scattered trash | `_grenade_priority_target` with min distance 8m (7m aggressive, 9m conservative). Blocked against a dormant daemonhost, when the target is under 4m, and when a priority target or pack is present with 4+ enemies nearby (`heuristics_grenade.lua:27-31`, `:96-109`, `:178-244`, `:902-904`) | MEDIUM |

Charges: `talent_settings_broker.lua:192-204`. Only Blinder recharges on kills: one charge per 20 close-range kills (`talent_settings_broker.lua:195-196`; `broker_buff_templates.lua:1664-1674`); Chem Grenade and Boom Bringer clear that passive (`broker_talents.lua:705-711`, `:736-742`). A bot holding Blinder can throw more freely than one holding the other two.

**Blinder throws from the current weapon.** Since 1.13 the throw is the base action `grenade_ability_quick_flash_grenade`, fired by the grenade-slot wield press; there is no aim phase (`settings/equipment/weapon_templates/base_template_settings.lua:223-283`). The bot's facing at the moment of the press is the throw direction. BetterBots' profile matches: `{ auto_unwield = true }`, no aim/release inputs (`grenade_profiles.lua:44-53`).

**Boom Bringer range.** The explosion radius is 7m (close radius 4m), and its broadphase filter covers `heroes`, `villains` and `destructibles` (`settings/damage/explosion_templates/player_grenade_explosion_templates.lua:189-206`). The 8m minimum keeps the bot outside the blast. Whether the blast damages the shooter is not confirmed from source. Firing also triggers a backblast knockback behind the shooter (`action_shoot_hip_blast`, `settings/equipment/weapon_templates/missile_launchers/missile_launcher.lua:344-371`). Players note the launcher is slow to wield and fire (community, Steam discussion 2026-06); the bot's chain takes about 2.5s (`docs/classes/hive-scum.md`).

**Not yet implemented:** holding the last Boom Bringer charge while a monster is alive on the map. The 4+ nearby block also stops the bot from firing at an armored pack that has already closed in, one of the cases players use it for.

---

## Keystone implications for bots

### Adrenaline Junkie (`broker_keystone_adrenaline_junkie`)

Source: `broker_buff_templates.lua:3621-3676`.

**Trigger is `on_melee_hit`**, not pure on-kill as some community sources frame it (`check_proc_func` requires `on_melee_hit`, `:3630-3636`):
- Base: 1 stack per melee hit, +1 on crit (2 stacks per crit hit)
- `sub_1` (regular hits → 0 stacks, weakspot hits → 3 stacks: 1 base + 2 extra; `:3596-3605`): swaps base to weakspot-only
- `sub_2` (`extra_killing_blow_stacks`): skips the per-hit grant and adds stacks on kills only, more on elite kills (`:3644-3672`)
- Max 30 stacks, 2s decay per stack, refreshing on stack add or remove

**Bot implication:** sustained melee hit rate feeds the stack pool, not kill rate alone. A bot Adrenaline Junkie running Desperado (ranged stance) will *not* build melee stacks. The keystone is misaligned with the Desperado playstyle and only pays off on Rampage builds or hybrid melee-pressure scenarios. Verify keystone selection at spawn time.

### Vulture's Mark dodge node (`broker_keystone_vultures_mark_dodge_on_ranged_crit`)

Ranged crits grant a short dodge buff (`broker_buff_templates.lua:3443`). The human Gunslinger meta is dodge-chain-dependent (community, unverified); BetterBots cannot reliably emulate human dodge timing. Accept the gap:
- Bots fire Desperado for raw ranged DPS + ammo sustain; the crit-uptime ceiling will be lower than human play
- Do NOT attempt to fake dodge inputs
- The existing `bot_medium_buff` / `bot_high_buff` survival compensation covers the missing dodge uptime well enough for Solo Play coop modes

### Low-ammo regen (`broker_passive_low_ammo_regen`)

Elite or special melee kills refill the secondary weapon's reserve to 20% when it is below 20% (`broker_buff_templates.lua:2923-2954`). Passive, no bot action required. The existing ammo_policy module already reads per-frame ammo state, so it needs no talent-aware logic.

---

## Weapon Type Awareness

Desperado auto-wields `slot_secondary` and requires a ranged weapon in primary or secondary; `can_use_ability` enforces that (`broker_focus.lua:30`; `extension_systems/ability/player_unit_ability_extension.lua:682-692`). Rampage auto-wields `slot_primary` (`broker_punk_rage.lua:31`); its `required_weapon_type = "melee"` is declarative only. Since bots have one combat ability (determined by loadout), this is spawn-time, not runtime.

---

## Sources

- [Steam: Hive Scum Talents & Mechanics 1.13.x](https://steamcommunity.com/sharedfiles/filedetails/?id=3586590987)
- [Complete Hive Scum Guide (GamesLantern, patch 1.10)](https://darktide.gameslantern.com/user/br1ckst0n/guide/the-complete-hive-scum-operative-guide)
- [PC Gamer: Best Hive Scum Build](https://www.pcgamer.com/games/fps/warhammer-40k-darktide-hive-scum-build-best/)
- [Gamesear: Hive Scum Beginner's Guide](https://www.gamesear.com/tips-and-guides/hive-scum-beginners-guide-fun-powerful-builds-for-the-endgame-warhammer-40000-darktide)
- [Fatshark Dev Blog: Hive Scum Class Design](https://www.playdarktide.com/news/dev-blog-hive-scum-class-design-talents)
- [Games Lantern H40 build: "[Explained] The actual best Hive Scum build" (2026-09)](https://darktide.gameslantern.com/builds/a2d77085-8b4f-4d3c-a705-3e578341b1e5/explained-the-actual-best-hive-scum-build-h40)
- [Steam discussion: "Hivescum is cheeks", ability post 2026-06-13](https://steamcommunity.com/app/1361210/discussions/0/573792728906770347/?ctp=2)
- [Steam discussion: "Stim supply" (2025-12)](https://steamcommunity.com/app/1361210/discussions/0/842866071372392499/)
- [Fatshark forum: Hive Scum talent discussion, Blackout grenades (2026-02)](https://forums.fatsharkgames.com/t/hive-scum-talent-discussion-coated-weaponry-pocket-toxin-booby-trap-bonesaw-flesh-tearer-blackout-grenades/118828)
- [Patch 1.14.0 notes (Stimm Supply stacking fix)](https://www.playdarktide.com/news/free-update-patch-1-14-0-out-now-sisters-novitiate-available-later-today)

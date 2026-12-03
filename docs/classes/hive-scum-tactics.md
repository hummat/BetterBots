# Hive Scum — Bot Tactical Heuristics

> Sources: community guides, Steam discussions, decompiled source v1.13.4 (`Darktide-Source-Code` `e46b892`). Engine paths are relative to `scripts/` in that repo; BetterBots paths start with `scripts/mods/BetterBots/`. Mechanics, inputs and coverage per ability: `docs/classes/hive-scum.md`. See bottom for links.

## Key Class Trait: Glass Cannon

Lowest base toughness (75) and HP (150) of any class. Both Desperado and Rampage refill toughness on activation (`settings/ability/ability_templates/broker_focus.lua:36`, `broker_punk_rage.lua:37`). **Toughness-based triggers should be weighted heavily.**

An untalented Hive Scum bot (vanilla `bot_broker_*` profiles ship `talents = {}`, `settings/bot_profiles/ingame_bot_profiles.lua:997`) gets the base kit: Desperado + Blinder (`settings/archetype/archetypes/broker_archetype.lua:53-61`). Rampage, Stimm Supply, the other blitzes and the Cartel Special need a talented bot profile.

None of the rules below has been validated in game yet; the DLC was not owned until 2026-12.

---

## Desperado (`broker_focus`)

**Cooldown:** 45s, paused while the stance buff runs (`settings/talent/talent_settings_broker.lua:121`; `settings/ability/player_abilities/abilities/broker_abilities.lua:24-35`) | **Duration:** 10s, close-range kills extend it up to 20s (`talent_settings_broker.lua:125-129`) | **Role:** Ranged burst + toughness recovery + ammo sustain

### USE WHEN
- Toughness is low: instant toughness refill is critical for this fragile class
- 2+ ranged enemies: the stance grants suppression immunity and counts as dodging ranged attacks (`settings/buff/archetype_buff_templates/broker_buff_templates.lua:354-358`)
- Ammo clip low with several enemies nearby: free reloads
- 5+ enemies at close-mid range: the kill extension rewards sustained engagement

### DON'T USE WHEN
- No enemies in engagement range: wastes the 10s window
- Full toughness, full ammo, few enemies: low value
- Purely melee engagement with no ranged threats: the ranged protection goes unused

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
- "Already in stance" block is unnecessary: the single charge is spent at action start and cooldown is paused while the buff runs (`broker_focus.lua:32-33`; `broker_abilities.lua:24-35`), so `can_use_ability` stays false during the stance.

**Confidence:** HIGH

---

## Rampage! (`broker_punk_rage`)

**Cooldown:** 30s, paused while the stance buff runs (`talent_settings_broker.lua:143`; `broker_abilities.lua:85-96`) | **Duration:** 10s, +0.3s per melee hit up to 20s (`talent_settings_broker.lua:154-157`) | **Role:** Melee burst + toughness recovery + stun immunity

### USE WHEN
- Toughness is low: instant toughness refill
- 3+ melee enemies close: stun and slowdown immunity, +35% melee power, +20% melee attack speed, 25% damage reduction (`broker_buff_templates.lua:586-611`; `talent_settings_broker.lua:153`, `:160-161`)
- Elite or monster in melee range
- Horde wave incoming: natural frontliner role

### DON'T USE WHEN
- No melee targets nearby: the stance auto-wields melee (`broker_punk_rage.lua:31`) and the buff runs out unused
- Enemies are mainly distant ranged: Desperado is better
- Just used a stimm: redundant overkill per community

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

**Cooldown:** 60s, paused while the owner's field exists (`talent_settings_broker.lua:174`; `broker_abilities.lua:113-137`) | **Field:** 3m radius, 20s lifetime, corruption heal every 0.25s (`talent_settings_broker.lua:175`, `:180-183`) | **Role:** Team corruption healing + area buff (Tier 3 item-based)

The field also carries the Stimm Lab buffs when deployed, and it spends the owner's Cartel Special charge to do so (`extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field.lua:87-101`). With `broker_ability_stimm_field_sub_2` it also applies Chem Toxin to enemies inside (`broker_talents.lua:568-571`). So the field has value beyond corruption.

### USE WHEN
- An ally has significant corruption and allies are close
- An ally is reviving/rescuing/interacting under pressure: the field is a 3m anchor at the interaction spot
- The team is stationary or defending a position
- Before major event pushes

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

**Execution:** item fallback, `press_release` profile (`item_profiles.lua:30-38`, `:96`), with the weapon-switch sequence lock held until the charge is confirmed (`item_profiles.lua:9-19`). The bot is defenseless for about 0.54s while the crate is placed (`settings/equipment/weapon_templates/combat_abilities/broker_stimm_field.lua:102-111`).

**Confidence:** MEDIUM. Tier 3 item-based.

---

## Cartel Special (`broker_ability_syringe`)

**Cooldown:** 15-75s depending on Stimm Lab points (`broker_abilities.lua:152-195`) | **Slot:** `slot_pocketable_small`, granted only with at least one Stimm Lab node (`broker_archetype.lua:72-90`) | **Role:** Personal combat buff

Implemented in `pocketable_pickup.lua`, behind `enable_broker_syringe` (default on):
```
BLOCK IF can_use_ability("pocketable_ability") is false
BLOCK IF not high-threat combat (monster target, elite/special with num_nearby >= 3,
      or challenge_rating_sum >= 8 with num_nearby >= 3)      (implies num_nearby >= 3 or a monster target)
HOLD  IF bot's combat ability is Stimm Supply AND (it is ready OR its missing cooldown
      < the syringe's full regen time)                         (broker_syringe:hold_for_field)
      (the field spends the syringe charge for its Stimm Lab buffs, proximity_broker_stimm_field.lua:87-101)
ELSE wield (raw wield_4) -> use_self; success = pocketable_ability charge drop
```
The high-threat gate is the map-stimm rule `_stim_threat_high` (`pocketable_pickup.lua:293-311`); the hold is `_stimm_field_needs_syringe_charge` (`:323-336`).

**Confidence:** MEDIUM

---

## Blitz

| Blitz | USE WHEN | DON'T USE WHEN | Current BetterBots rule | Confidence |
|-------|----------|----------------|-------------------------|------------|
| Blinder (`broker_flash_grenade`, 3 / 5 charges, kill recharge) | Clustered specials/elites that need an interrupt, dense clusters, or emergency breathing room | Single isolated target in a calm fight | `_grenade_disruption_nonexplosive` with pack 4 / challenge 3.5, crowd 5 / challenge 2.5, min distance 6m (`heuristics_grenade.lua:722-728`, `:775-780`) | MEDIUM |
| Chem Grenade (`broker_tox_grenade`, 2 charges) | Chokepoint hordes, monsters, or high-challenge mixed packs that will stay inside the cloud | Open areas the pack will instantly walk around, or single small targets | `_grenade_denial`: monster at ≥6m, or 2+ priority targets with 4+ nearby and challenge ≥4.0, or horde 6 / challenge 3.0 (`heuristics_grenade.lua:369-401`, `:781-789`) | MEDIUM |
| Boom Bringer (`broker_missile_launcher`, 2 charges) | Monster/boss or priority target beyond 8m | Close range, scattered trash | `_grenade_priority_target` with min distance 8m (`heuristics_grenade.lua:167-233`, `:790-792`) | MEDIUM |

Charges: `talent_settings_broker.lua:192-204`. Only Blinder recharges on kills: one charge per 20 close-range kills (`talent_settings_broker.lua:195-196`; `broker_buff_templates.lua:1673-1683`); Chem Grenade and Boom Bringer clear that passive (`broker_talents.lua:710-716`, `:742-748`). A bot holding Blinder can throw more freely than one holding the other two.

**Blinder throws from the current weapon.** Since 1.13 the throw is the base action `grenade_ability_quick_flash_grenade`, fired by the grenade-slot wield press; there is no aim phase (`settings/equipment/weapon_templates/base_template_settings.lua:223-283`). The bot's facing at the moment of the press is the throw direction. BetterBots' profile matches: `{ auto_unwield = true }`, no aim/release inputs (`grenade_profiles.lua:44-53`).

**Boom Bringer range.** The explosion radius is 7m (close radius 4m), and its broadphase filter includes `heroes` (`settings/damage/explosion_templates/player_grenade_explosion_templates.lua:187-204`). The 8m minimum keeps the bot outside the blast. Whether the blast damages the shooter is not confirmed from source. Firing also triggers a backblast knockback behind the shooter (`action_shoot_hip_blast`, `settings/equipment/weapon_templates/missile_launchers/missile_launcher.lua:344-371`).

**Not yet implemented:** holding the last Boom Bringer charge while a monster is alive on the map.

---

## Keystone implications for bots

### Adrenaline Junkie (`broker_keystone_adrenaline_junkie`)

Source: `broker_buff_templates.lua:3630-3685` (1.13.4).

**Trigger is `on_melee_hit`**, not pure on-kill as some community sources frame it (`check_proc_func` requires `on_melee_hit`, `:3639-3645`):
- Base: 1 stack per melee hit, +1 on crit (2 stacks per crit hit)
- `sub_1` (regular hits → 0 stacks, weakspot hits → +2): swaps base to weakspot-only
- `sub_2` (`extra_killing_blow_stacks`): skips the per-hit grant and adds stacks on kills only, more on elite kills (`:3653-3681`)
- Max 30 stacks, 2s decay per stack, refreshing on stack add or remove

**Bot implication:** sustained melee hit rate feeds the stack pool, not kill rate alone. A bot Adrenaline Junkie running Desperado (ranged stance) will *not* build melee stacks. The keystone is misaligned with the Desperado playstyle and only pays off on Rampage builds or hybrid melee-pressure scenarios. Verify keystone selection at spawn time.

### Vulture's Mark dodge node (`broker_keystone_vultures_mark_dodge_on_ranged_crit`)

Ranged crits grant a short dodge buff (`broker_buff_templates.lua:3452`). The human Gunslinger meta is dodge-chain-dependent; BetterBots cannot reliably emulate human dodge timing. Accept the gap:
- Bots fire Desperado for raw ranged DPS + ammo sustain; the crit-uptime ceiling will be lower than human play
- Do NOT attempt to fake dodge inputs
- The existing `bot_medium_buff` / `bot_high_buff` survival compensation covers the missing dodge uptime well enough for Solo Play coop modes

### Low-ammo regen (`broker_passive_low_ammo_regen`)

Elite or special melee kills refill the secondary weapon's reserve to 20% when it is below 20% (`broker_buff_templates.lua:2932-2963`). Passive, no bot action required. The existing ammo_policy module already reads per-frame ammo state, so it needs no talent-aware logic.

---

## Weapon Type Awareness

Desperado auto-wields `slot_secondary` and requires a ranged weapon in primary or secondary; `can_use_ability` enforces that (`broker_focus.lua:30`; `extension_systems/ability/player_unit_ability_extension.lua:667-679`). Rampage auto-wields `slot_primary` (`broker_punk_rage.lua:31`); its `required_weapon_type = "melee"` is declarative only. Since bots have one combat ability (determined by loadout), this is spawn-time, not runtime.

---

## Sources

- [Steam: Hive Scum Talents & Mechanics 1.10.x](https://steamcommunity.com/sharedfiles/filedetails/?id=3586590987)
- [Complete Hive Scum Guide — GamesLantern](https://darktide.gameslantern.com/user/br1ckst0n/guide/the-complete-hive-scum-operative-guide)
- [PC Gamer: Best Hive Scum Build](https://www.pcgamer.com/games/fps/warhammer-40k-darktide-hive-scum-build-best/)
- [Gamesear: Hive Scum Beginner's Guide](https://www.gamesear.com/tips-and-guides/hive-scum-beginners-guide-fun-powerful-builds-for-the-endgame-warhammer-40000-darktide)
- [Fatshark Dev Blog: Hive Scum Class Design](https://www.playdarktide.com/news/dev-blog-hive-scum-class-design-talents)

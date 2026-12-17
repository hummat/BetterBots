# Sisters Novitiate: bot tactical heuristics

> Sources: decompiled source v1.14.2 (`Darktide-Source-Code` `7c1725139`). Engine paths are relative to `scripts/` in that repo; BetterBots paths start with `scripts/mods/BetterBots/`. Mechanics, inputs and slot rules per ability: `docs/classes/sisters.md`. Tracking issue: #123.

## Key class traits: one faith pool, two free slots

The Sister picks two of six abilities, one for `slot_combat_ability` and one for `slot_grenade_ability` (`ui/views/talent_builder_view/talent_builder_view.lua:375-427`). Any ability can sit in either slot. Both slots spend one faith pool: max 100, 1 faith/s (`settings/talent/talent_settings_dauntless.lua:14-17`; `extension_systems/ability/player_unit_ability_extension.lua:1444-1460`).

Costs: whip 20, holy grenade 35, buff drone 50, prayer 65, syringe 75, banner 100 (`talent_settings_dauntless.lua:32-212`). A full bar buys one banner, or prayer plus a grenade, or drone plus a grenade. Spending on one slot delays the other, so every rule below has to account for what the second ability will cost.

Neither slot has charges; `remaining_ability_charges` is always 0 (`player_unit_ability_extension.lua:746-758`, `:782-786`). Readiness comes from `can_use_ability(<slot type>)` and the pool fraction.

Faith also pays for three weapon specials: Stakethrower 15, Novitiate Blade and Blade and Shield 20 (`docs/classes/sisters.md`, Weapons). Players report these compete with two Acts of Faith for the pool (Fatshark forum, community). BetterBots bots use them under a faith reserve that keeps the dearer Act of Faith castable ("Weapon blesses" below). With Auto-Chastise, faith regen stops while the ranged weapon is out (`settings/buff/archetype_buff_templates/dauntless_buff_templates.lua:2219-2244`). The `dauntless_prayer` template takes that keystone, so its bot refills no faith while it shoots the Stakethrower.

Health 200 and toughness 125 (`settings/archetype/archetypes/dauntless_archetype.lua:36`; `settings/toughness/archetype_toughness_templates.lua:149-150`). Vanilla `bot_dauntless_*` ship `talents = {}` (`settings/bot_profiles/ingame_bot_profiles.lua:1422`) and so cast nothing.

None of the rules below has been validated in game.

---

## Prayer, "Shield of Aversion" (`dauntless_prayer`)

Cost: 65 faith | Effect: 5 s of damage taken ×0.25, `unkillable` and `undisableable` for self and every player within 12.5 m in the front half (`settings/buff/archetype_buff_templates/dauntless_buff_templates.lua:259-340`; `extension_systems/weapon/actions/action_dauntless_prayer.lua:94-137`) | Role: team emergency defense

The cast takes 1 s and cannot be interrupted (`settings/equipment/weapon_templates/combat_abilities/dauntless_prayer.lua:70-106`). The ally check uses the caster's flat look direction with dot ≥ -0.1, so allies behind the bot miss out.

Fatshark's designer describes the intended use: stay behind the team and pray just before a big hit, such as a Crusher overhead, lands. Too early wastes the 5 s, too late misses the hit (Fatshark designer notes).

### USE WHEN
- Bot toughness low under melee pressure, or bot health low with enemies close
- An ally within 12.5 m and roughly in front is low on toughness or health with enemies on them
- An ally is being revived or the bot is reviving, with enemies near: `unkillable` protects the interaction
- A monster is engaging the bot or an ally within 12.5 m, or a Crusher or monster is about to land a heavy attack on them
- An ally within 12.5 m in front is pounced by a hound, grabbed by a mutant or swallowed by a Beast of Nurgle: `undisableable` frees them (`docs/classes/sisters.md`, prayer). A netted ally stays netted
- Pool is near full and the other slot holds a cheap ability: the spend costs little

### DON'T USE WHEN
- No enemies within about 15 m
- The prayer buff is still active on the bot (re-cast only refreshes duration)
- The pool would drop below the other slot's cost while that slot is the planned next spend, unless the trigger is an emergency
- Allies that need it are behind the bot: turn first or skip

### PROPOSED BOT RULES
```
BLOCK IF prayer buff active on self                                   (dauntless_prayer_block_active)
BLOCK IF num_nearby == 0                                              (dauntless_prayer_block_no_enemies)
IF toughness_pct < 0.25 AND melee_count >= 2       THEN activate      (dauntless_prayer_self_emergency)
IF health_pct < 0.35 AND num_nearby >= 1           THEN activate      (dauntless_prayer_low_health)
IF ally_in_front_within_12m AND ally_toughness_pct < 0.25
   AND ally_enemies_nearby >= 2                    THEN activate      (dauntless_prayer_ally_emergency)
IF ally_interacting AND num_nearby >= 2            THEN activate      (dauntless_prayer_protect_interactor)
IF ally_in_front_within_12m pounced, grabbed or consumed
                                                   THEN activate      (dauntless_prayer_free_ally)
IF monster_count >= 1 AND target_enemy_distance <= 12.5
   AND toughness_pct < 0.6                         THEN activate      (dauntless_prayer_monster)
ELSE hold                                                             (dauntless_prayer_hold)
```
`ally_in_front_within_12m` mirrors the engine test: distance ≤ 12.5 m and flat dot ≥ -0.1 against the bot's look direction (`action_dauntless_prayer.lua:97-116`). Category `enable_shouts`-like defensive, revive-defensive: yes.

Driving: wield only, with the raw input of the slot that holds the prayer. The template chains `channel` → `action_pray` → `wield_previous` by itself (`dauntless_prayer.lua:51-114`).

### CURRENT BETTERBOTS RULES
`scripts/mods/BetterBots/heuristics_sisters.lua:80-120`, `:229-262`, the same rule in both slots, wrapped by the faith reserve (below). Balanced thresholds:
```
BLOCK IF prayer buff active on self                                   (dauntless_prayer_block_active)
BLOCK IF num_nearby == 0                                              (dauntless_prayer_block_no_enemies)
IF toughness_pct < 0.35 AND melee_count >= 2       THEN activate      (dauntless_prayer_self_emergency)
IF health_pct < 0.4                                THEN activate      (dauntless_prayer_low_health)
IF revive_cover_target AND num_nearby >= 1         THEN activate      (dauntless_prayer_revive_cover)
IF ally revives, rescues, pulls up or cuts a net
   AND num_nearby >= 1                             THEN activate      (dauntless_prayer_protect_interactor)
IF avg_ally_toughness_pct < 0.4 AND num_nearby >= 3
                                                   THEN activate      (dauntless_prayer_team_emergency)
IF monster signal AND toughness_pct < 0.7          THEN activate      (dauntless_prayer_monster)
IF num_nearby >= 6 AND toughness_pct < 0.5         THEN activate      (dauntless_prayer_crowd_pressure)
ELSE hold                                                             (dauntless_prayer_hold)
```
Aggressive: 0.45 / 1 melee, health 0.5, revive cover with 1, rescue with 1 enemy, team 0.45 with 2, monster below 0.8, crowd 5 below 0.6. Conservative: 0.2 / 3 melee, health 0.3, revive cover with 2, rescue with 2, team 0.25 with 4, monster below 0.5, crowd 8 below 0.35. The balanced values were loosened in v2.0 (#123): the old 0.25 / 2 melee and team 0.3 with 4 never fired in the 2026-12 Solo Play runs, because `enemies_in_proximity` counts only 5 m (`bot_perception_extension.lua:8`).

**Added in v2.0** (not in the proposed rules): `dauntless_prayer_revive_cover` (`revive_cover_target`, #86: the bot is heading to a knocked-down, netted, ledge or hogtied ally within 8 m and has not started the interaction; `enable_revive_cover`; the `_revive_cover` suffix makes area placement hold the revive until the cast lands) and `dauntless_prayer_crowd_pressure`.

`dauntless_prayer_block_active` (`heuristics_sisters.lua:233-235`) reads `current_stacks("dauntless_prayer")`. The prayer has no ability template (`dauntless_abilities.lua:25`; only the syringe has one, `:111`), so `ability_queue` never queues it; the item fallback re-evaluates every frame and could re-cast within the 5 s buff once the pool holds 65 again, which the +50 max faith nodes make possible (`talent_settings_dauntless.lua:231-232`, `:338-339`). A re-cast only refreshes the buff (`dauntless_buff_templates.lua:259-270`, `max_stacks = 1`, `refresh_duration_on_stack`). Another Sister's prayer gives the same buff and blocks too.

Left out of the proposal: the free-ally rule, and the ally-facing test, which the average ally toughness stands in for. No rule targets an ally held by a hound, mutant or Beast of Nurgle. Category `enable_shouts` in the combat slot, `enable_grenades` in the blitz slot.

Confidence: MEDIUM (strong defensive effect, clear triggers; ally facing test untested)

---

## Banner, "Icon of Purity" (`dauntless_banner`)

Cost: 100 faith, the whole base pool | Effect: 30 s; every 1.2 s each player in line of sight gains 10 toughness, or +10 max toughness up to +100 when full (`extension_systems/dauntless_banner/dauntless_banner_system.lua:62-106`; `talent_settings_dauntless.lua:170-195`) | Role: sustained team toughness

The banner needs static ground under the bot's first-person position; otherwise placement retries until the 5 s action ends and nothing is spent (`extension_systems/weapon/actions/action_place_predicted_unit.lua:42-59`, `:163-199`). Line of sight from the banner to the player's spine or head is required; distance is not (`utilities/proximity.lua:79-160`). A new banner replaces the owner's old one (`settings/equipment/weapon_templates/combat_abilities/dauntless_banner.lua:181-248`).

### USE WHEN
- A fight is starting or ongoing, and the team will hold this area for 10 s or more: horde, holdout, defense event
- Two or more players below 60% toughness and all of them within a few metres of the bot (line of sight likely)
- With `banner_vs_monsters`: a monster or captain is engaged within 10 m. The build behind the `dauntless_banner` template takes the banner for this boss damage (SISTER FLAMEBEARER build notes)

### DON'T USE WHEN
- The team is moving through (the banner stays behind)
- A banner from this bot is still standing (replacing it wastes the remaining time)
- No enemies nearby
- The bot is on a ledge, stairs or a lift: placement may fail (inference)
- Another Sister's banner already covers the team: the bonus toughness does not stack (kuli's guide, community, unverified)

### PROPOSED BOT RULES
```
BLOCK IF own banner alive                                             (dauntless_banner_block_active)
BLOCK IF num_nearby == 0                                              (dauntless_banner_block_no_enemies)
BLOCK IF bot moving with team and no enemies within 8 m               (dauntless_banner_block_moving)
IF num_nearby >= 6 AND allies_in_coherency >= 2    THEN activate      (dauntless_banner_horde)
IF team_low_toughness_count >= 2 AND num_nearby >= 3
                                                   THEN activate      (dauntless_banner_team_toughness)
IF monster_count >= 1 AND target_enemy_distance <= 10
   AND has banner_vs_monsters                      THEN activate      (dauntless_banner_monster)
IF holdout or defense event active AND num_nearby >= 3
                                                   THEN activate      (dauntless_banner_holdout)
ELSE hold                                                             (dauntless_banner_hold)
```
Driving: wield, wait until `action_place_aim` runs (it is auto-queued after the 1.1 s wield), queue `place_aim_end`. Pitch the aim down at nearby floor. The action unwields by itself. Category defensive, team cooldown: none needed (one banner per Sister).

### CURRENT BETTERBOTS RULES
`heuristics_sisters.lua:28-50`, `:170-210`, the same rule in both slots, wrapped by the faith reserve (below). Balanced thresholds:
```
BLOCK IF own banner alive                                             (dauntless_banner_block_active)
BLOCK IF num_nearby == 0                                              (dauntless_banner_block_no_enemies)
BLOCK IF bot moving AND an ally within 3 m moving
   AND target_enemy_distance > 8                                      (dauntless_banner_block_moving)
IF monster signal AND target_enemy_distance <= 10
   AND has banner_vs_monsters                      THEN activate      (dauntless_banner_monster)
IF num_nearby >= 6 AND allies_in_coherency >= 2    THEN activate      (dauntless_banner_horde)
IF avg_ally_toughness_pct < 0.6 AND num_nearby >= 3
                                                   THEN activate      (dauntless_banner_team_toughness)
IF revive_cover_target AND num_nearby >= 3         THEN activate      (dauntless_banner_revive_cover)
ELSE hold                                                             (dauntless_banner_hold)
```
Aggressive: horde 4 with 1 ally, team toughness 0.7 with 2, revive cover with 2. Conservative: horde 8 with 2 allies, team toughness 0.5 with 4, revive cover with 4.

**Added in v2.0** (not in the proposed rules): `dauntless_banner_revive_cover` (#86, `enable_revive_cover`): plant the banner (toughness regen, suppression immunity) before the bot starts the revive; the `_revive_cover` suffix makes area placement hold the interaction until the banner lands.

Block and monster rules (`heuristics_sisters.lua:173-193`):
- `dauntless_banner_block_active` reads `context.own_banner_alive`. `sisters_abilities.own_banner_alive` (`sisters_abilities.lua:194-215`) looks for the bot's player among the owners in `DauntlessBannerSystem._banner_owner_players_by_banner_unit`, which `on_remove_extension` clears when the banner goes (`dauntless_banner_system.lua:9`, `:20-29`). The system has no public owner query.
- `dauntless_banner_block_moving` uses `context.sisters_self_moving`: the bot's flat speed is at least 3 m/s (`PlayerUnitLocomotionExtension.current_velocity`, the same threshold as `allies_within_3m_moving`), and at least one ally within 3 m is moving. "No enemies within 8 m" reads `target_enemy_distance`, because `enemies_in_proximity` stops at 5 m (`bot_perception_extension.lua:8`).
- `dauntless_banner_monster` needs `dauntless_ability_banner_vs_monsters` (`dauntless_tree.lua:2264`). Without the talent, a monster fight places the banner only through the horde or team-toughness rules.
- None of the block names carries `_hold`, so the testing preset cannot flip them.

Left out: the holdout rule. The bot context has no holdout or defense-event signal, and nothing in BetterBots reads mission objective state. The horde and team-toughness rules cover the fights such events bring. The bot places the banner at its first-person position without pitching at the floor. Category `enable_deployables` in the combat slot, `enable_grenades` in the blitz slot.

Confidence: MEDIUM (effect is simple; placement on bots unverified)

---

## Buff drone, "Auto-Broadcaster" (`dauntless_buff_drone`)

Cost: 50 faith | Effect: thrown forward; pulses every 2 s, 8 pulses, staggering enemies in a lane 6 m wide and 12.5 m long in the drone's facing; no damage (`talent_settings_dauntless.lua:62-92`; `utilities/proximity.lua:29-58`; `settings/damage/damage_profiles/archetypes/dauntless_damage_profile_templates.lua:18-60`) | Role: crowd control, peel

Pulses happen only while enemies stand in the lane (`extension_systems/proximity/side_relation_gameplay_logic/proximity_dauntless_area_buff_drone.lua:171-216`). The push gets stronger toward the far end of the lane (`:338-347`). The throw follows the bot's first-person rotation at `exit_speed` 4 (`settings/equipment/weapon_templates/combat_abilities/dauntless_area_buff_drone.lua:187-257`).

### USE WHEN
- A horde is coming down one direction toward the team
- A horde is about to reach a corridor or doorway the team holds: the drone waits for enemies before it spends pulses (Fatshark designer notes)
- Several enemies are in melee with an ally who is being revived or rescued
- With `drone_suppression`: ranged groups in front
- With `drone_brittleness`: elites grouped in front

### DON'T USE WHEN
- Enemies come from all sides: the lane covers one direction
- Only monsters, captains, or heavy elites in range: pulses do not stagger bulwarks, crushers, ragers, mutants, monsters or captains (kuli's guide, community, unverified)
- A drone from this bot already covers the same lane. Drones do not replace each other (`docs/classes/sisters.md`, drone), so a second one only helps on another approach

### PROPOSED BOT RULES
```
BLOCK IF own drone alive covering the same lane                       (dauntless_drone_block_same_lane)
BLOCK IF num_nearby < 3                                               (dauntless_drone_block_few_enemies)
IF num_nearby >= 5 AND enemies_in_front_lane >= 4  THEN activate      (dauntless_drone_horde_lane)
IF ally_interacting AND num_nearby >= 3            THEN activate      (dauntless_drone_protect_interactor)
IF toughness_pct < 0.35 AND melee_count >= 3       THEN activate      (dauntless_drone_peel)
ELSE hold                                                             (dauntless_drone_hold)
```
`enemies_in_front_lane` counts enemies within 12.5 m ahead and ±3 m sideways of the bot's facing. Driving: wield, then queue `place_aim_end` once `action_place_aim` runs, with the aim on the enemy group. Category `enable_shouts`-like crowd control.

### CURRENT BETTERBOTS RULES
`heuristics_sisters.lua:55-74`, `:212-227`, the same rule in both slots, wrapped by the faith reserve (below). Balanced thresholds:
```
BLOCK IF num_nearby < 3                                               (dauntless_buff_drone_block_few_enemies)
IF num_nearby >= 5                                 THEN activate      (dauntless_buff_drone_horde)
IF ally revives, rescues, pulls up or cuts a net   THEN activate      (dauntless_buff_drone_protect_interactor)
IF toughness_pct < 0.35 AND melee_count >= 3       THEN activate      (dauntless_buff_drone_peel)
ELSE hold                                                             (dauntless_buff_drone_hold)
```
Aggressive: at least 2 enemies, horde 4, peel below 0.5 with 2 melee. Conservative: at least 4, horde 7, peel below 0.25 with 4 melee. `dauntless_buff_drone_peel` and `dauntless_buff_drone_protect_interactor` bypass the faith reserve as emergencies. Left out: the front-lane count and the same-lane block. Lane data does not exist: the bot context counts enemies only in the 5 m proximity sphere (`bot_perception_extension.lua:8`), with no lane geometry, and nothing tracks where the bot's own drones fly or face. The drone flies along the bot's facing. Category `enable_deployables` in the combat slot, `enable_grenades` in the blitz slot.

Confidence: LOW (lane geometry from source; thrown landing point and armored-enemy behavior unverified)

---

## Holy grenade, "Sanctification Grenade" (`dauntless_holy_grenade`)

Cost: 35 faith | Effect: radius-6 explosion and a 15 s radius-6 cloud adding 1 holy stack per 0.5 s to enemies inside, up to 10 (`talent_settings_dauntless.lua:93-104`; `settings/damage/explosion_templates/player_grenade_explosion_templates.lua:616-655`; `settings/buff/weapon_buff_templates.lua:3206-3251`) | Role: area damage over time

Standard generator throw (`settings/equipment/weapon_templates/grenades/holy_grenade.lua:5-17`). Cheapest area ability; three fit in a full pool.

Holy damage per tick scales with the target's current health up to a cap (`settings/buff/weapon_buff_templates.lua:3197-3199`). The cloud therefore pays off on fresh, elite-heavy groups and does little to trash or wounded enemies (Fatshark designer notes; Fatshark forum Sanctification thread, community). The explosion clears ground fire (`player_grenade_explosion_templates.lua:616-655`).

### USE WHEN
- A horde of 6 or more within 20 m, grouped
- Enemies hold a chokepoint the team has to pass or defend
- With `holy_grenade_smoke`: the team is under heavy ranged fire (the cloud blocks line of sight; the SISTER FLAMEBEARER build uses it against gunners)
- Ground fire from a flamer, bomber or fire barrel burns an ally or blocks the team's path: the explosion puts it out (source above; SISTER FLAMEBEARER build notes)

### DON'T USE WHEN
- Fewer than 4 enemies nearby
- Only trash or already wounded enemies: the damage scales with current health
- The target is inside 3 m (the bot stands in its own cloud; harmless, but the throw wastes the area)
- Pool would fall below the other slot's emergency cost (prayer 65) and that slot has an emergency trigger pending

### PROPOSED BOT RULES
```
BLOCK IF target_enemy_distance < 3                                    (dauntless_holy_grenade_block_close)
BLOCK IF pool_after_cast < reserve_for_other_slot                     (dauntless_holy_grenade_block_reserve)
IF num_nearby >= 6 AND target_cluster_size >= 4    THEN activate      (dauntless_holy_grenade_horde)
IF elite_count >= 2 AND target_enemy_distance <= 15
                                                   THEN activate      (dauntless_holy_grenade_elites)
IF has smoke AND ranged_count >= 3                 THEN activate      (dauntless_holy_grenade_smoke)
IF ground fire within 6 m of an ally AND within 15 m of the bot
                                                   THEN activate      (dauntless_holy_grenade_extinguish)
ELSE hold                                                             (dauntless_holy_grenade_hold)
```
Driving: wield, `aim_hold`, release with `aim_released` after the 0.3 s minimum hold (`grenade_weapon_template_generator.lua:298-364`). The 0.8 s wield-to-aim chain is shorter than the frag default (`holy_grenade.lua:10-17`).

### CURRENT BETTERBOTS RULES
Blitz slot only (`scripts/mods/BetterBots/heuristics_grenade.lua:776-802`, wrapped by `heuristics_sisters.lua:407-417` `_holy_grenade_rule_with_reserve`):
```
BLOCK IF target_enemy_distance > 20                                   (grenade_holy_block_out_of_range)
BLOCK IF num_nearby == 0                                              (grenade_holy_block_no_crowd)
BLOCK IF target_enemy_distance < 4                                    (grenade_holy_block_melee_range)
IF num_nearby >= 5 AND challenge_rating_sum >= 2.5 THEN activate      (grenade_holy_horde)
ELSE IF has holy_grenade_smoke AND ranged_count >= 3
                                                   THEN activate      (grenade_holy_smoke)
  BLOCK IF seconds_since_last_grenade_charge < 15                     (grenade_holy_block_cloud_active)
  BLOCK IF faith reserve (below)                                      (dauntless_holy_grenade_block_faith_reserve)
ELSE hold                                                             (grenade_holy_hold)
```
Aggressive: horde 4, challenge 2.0. Conservative: horde 6, challenge 3.0. One enemy fewer while an ally interacts. The 15 s block keeps a second grenade out of a cloud that is still burning. The 20 m and no-crowd blocks fix a testing-preset stall: a lone special 23-30 m away flipped `grenade_holy_hold` into a throw every ~5.5 s, the moving bot never released the aim (`allowed_during_sprint = false`) and each attempt ended in the 3 s unwield timeout. Their names carry no `_hold`, so the testing override cannot flip them. The holy grenade flies on arc distance 20 at speed 20 (`grenade_weapon_template_generator.lua:300-306`). The proposed `dauntless_holy_grenade_block_reserve` is implemented as the tiered faith reserve (below). **Added in v2.0** (not in the proposed rules): `grenade_holy_block_out_of_range`, `grenade_holy_block_no_crowd`. `grenade_holy_smoke` (`heuristics_grenade.lua:779-789`) needs `dauntless_ability_holy_grenade_smoke` (`dauntless_tree.lua:2118`): with it the cloud is a smoke fog that blocks line of sight (`player_projectile_templates.lua:1333-1337`). It fires only where the horde rule would hold, so the melee-range block still applies. Left out: the elite trigger, the extinguish trigger and the holy grenade in the combat slot. The explosion does clear fire liquids (`player_grenade_explosion_templates.lua:617-639`, `clear_liquid`, `liquids_to_clear_or_nil = fire`), but the bot context only knows whether the bot itself stands in a hostile liquid (`heuristics_context.lua` `in_hazard`, fire and gas alike), and the throw aims at the target enemy, not at a fire patch near an ally. An extinguish throw would usually land somewhere else. Category `enable_grenades`.

Confidence: MEDIUM (throw path is the same as frag; cluster thresholds untested)

---

## Syringe, "Chirurgeon's Tools" (`dauntless_syringe`)

Cost: 75 faith | Effect: 100 golden health to an ally, revives a downed ally, 0.25 self heal (`talent_settings_dauntless.lua:154-169`; `settings/equipment/weapon_templates/combat_abilities/dauntless_syringe.lua:790-866`) | Role: emergency revive and ally heal

The target must be inside a 0.1° precision cone at 0.5-3 m, or 1-21 m with `syringe_dash` (`settings/equipment/smart_targeting_templates.lua:540-561`). A bot needs its aim seeded onto the ally, as BetterBots does for the Skitarii inject skull.

### USE WHEN
- An ally is knocked down, netted, hanging from a ledge or hogtied within reach, and the area around them is clear enough to reach them: the use forces the assist with half the golden health (`dauntless_syringe.lua:43-56`). No other Sister ability frees a netted ally
- An ally is below 25% health and within reach
- With `syringe_dash`: a downed ally 3-21 m away; the dash passes through enemies (Fatshark designer notes)

### DON'T USE WHEN
- No ally qualifies
- The bot itself is under heavy melee pressure without an escape (the lunge and the use take about 0.5 s)

### PROPOSED BOT RULES
```
BLOCK IF no ally within reach (3 m, or 21 m with dash)                (dauntless_syringe_block_no_target)
IF ally knocked_down, netted, ledge_hanging or hogtied within reach
                                                   THEN activate      (dauntless_syringe_revive)
IF ally_health_pct < 0.25 AND within reach         THEN activate      (dauntless_syringe_heal)
ELSE hold                                                             (dauntless_syringe_hold)
```
Driving: seed the ally as smart target, wield, wait for `action_aim_close` or `action_aim_lunge`, queue `select_lunge_or_use` (`dauntless_syringe.lua:502-750`).

### CURRENT BETTERBOTS RULES
`heuristics_sisters.lua:268-291` `_can_activate_dauntless_syringe`, thresholds `:126-130`, either slot (item profile `syringe_use`; blitz profile `dauntless_syringe` with `no_enemy_aim`). Setting `enable_dauntless_syringe` (default on).
```
BLOCK IF no ally candidate in reach                                   (dauntless_syringe_block_no_ally)
IF candidate needs help (knocked down, netted, ledge, hogtied)
                                                   THEN activate      (dauntless_syringe_revive)
IF candidate health_pct < heal_health (+0.10 with syringe_group_heal)
                                                   THEN activate      (dauntless_syringe_heal)
IF has syringe_cleanse AND candidate corruption_pct >= cleanse_corruption
                                                   THEN activate      (dauntless_syringe_cleanse)
ELSE hold                                                             (dauntless_syringe_hold)
```
| Preset | heal_health | cleanse_corruption |
|---|---|---|
| aggressive | 0.40 | 0.20 |
| balanced | 0.25 | 0.30 |
| conservative | 0.15 | 0.40 |

The candidate comes from `sisters_abilities.select_syringe_ally`: the nearest ally that needs an assist, else the lowest-health ally, within 3 m, or 21 m with the `allow_dash` rule from `syringe_dash`. The use itself has no range check (`action_use_syringe.lua:255-266`), so reach is enforced here. `syringe_seed_target` seeds that ally into `ActionTargetAlly` through `PocketablePickup.register_ally_seed` while the bot holds the syringe; selection re-runs every frame. `_block_no_ally` is a block, not a hold, so the testing preset cannot inject a syringe that would sit in `select_aim` with no target. `dauntless_syringe_revive` bypasses the faith reserve. Logs: `sisters syringe seeded ally <ally> (needs_help=..., dist=..., action=...)`.

Implemented as proposed: revive, heal (balanced 0.25) and the no-target block (named `dauntless_syringe_block_no_ally`). **Added in v2.0** (not in the proposed rules): `dauntless_syringe_cleanse` (talent `dauntless_ability_syringe_cleanse`), the +0.10 heal bar with `dauntless_ability_syringe_group_heal` (it also heals allies within 5 m of the target, `talent_settings_dauntless.lua:162-165`), and the aggressive / conservative presets.

Confidence: LOW (precision targeting needs new seeding; lunge behavior on bots unverified)

---

## Whip, "Neural Whip" (`dauntless_whip`)

Cost: 20 faith per lash | Effect: frontal lash, attack and impact power 75, ignores shields, 2 s electrocution within 10 m (`talent_settings_dauntless.lua:105-153`; `extension_systems/weapon/actions/action_dauntless_whip.lua:187-230`; `dauntless_damage_profile_templates.lua:61-80`) | Role: frontal stagger and stun

One wield gives one lash; chained lashes need extra `ability_pressed` inputs (`settings/equipment/weapon_templates/combat_abilities/dauntless_whip.lua:156-459`). Allies are hit only with `whip_allies`, which buffs them (`action_dauntless_whip.lua:145`, `:363-400`).

Damage falls to a quarter at 6.25 m (`action_dauntless_whip.lua:197-202`), so the lash is mostly stagger and stun. Players call it cheap on-demand stagger that also moves ogryns (Fatshark forum, community). `whip_focused_attacks` and `whip_holy_debuff` replace the electrocution with bleed or holy stacks (kuli's guide, community, unverified); a bot build that wants the interrupt keeps neither.

### USE WHEN
- 3 or more enemies in front within about 6 m
- A gunner or special close in front: electrocution interrupts it
- Ogryn elites (crusher, bulwark, reaper) close in front: lash and electrocution stagger them (kuli's guide and Fatshark forum, community, unverified)
- Bot toughness low with melee enemies in front (with `whip_replenish_toughness`)

### DON'T USE WHEN
- Enemies are behind or to the sides
- Only one weak enemy in front
- Pool would drop below the other slot's emergency reserve

### PROPOSED BOT RULES
```
BLOCK IF enemies_in_front_cone == 0                                   (dauntless_whip_block_no_front)
IF enemies_in_front_cone >= 3                      THEN activate      (dauntless_whip_crowd)
IF (special_count + elite_count) >= 1 AND target_enemy_distance <= 6
                                                   THEN activate      (dauntless_whip_elite)
IF toughness_pct < 0.35 AND melee_count >= 2       THEN activate      (dauntless_whip_peel)
ELSE hold                                                             (dauntless_whip_hold)
```
`enemies_in_front_cone` uses dot > 0.55 and 6.25 m (`talent_settings_dauntless.lua:105-153`).

### CURRENT BETTERBOTS RULES
`heuristics_sisters.lua:293-317` `_can_activate_dauntless_whip`, thresholds `:141-145`, either slot (item profile `whip_lash`; blitz profile `dauntless_whip`). Setting `enable_dauntless_whip` (default on).
```
BLOCK IF whip_front_count == 0                                        (dauntless_whip_block_no_front)
IF whip_front_count >= crowd                       THEN activate      (dauntless_whip_crowd)
IF target elite/special or monster AND target_enemy_distance <= 6.25
                                                   THEN activate      (dauntless_whip_stagger_priority)
IF toughness_pct < peel_toughness AND melee_count >= 2
                                                   THEN activate      (dauntless_whip_peel)
IF has whip_replenish_toughness AND toughness_pct < 0.6 AND whip_front_count >= 2
                                                   THEN activate      (dauntless_whip_replenish_toughness)
ELSE hold                                                             (dauntless_whip_hold)
```
| Preset | crowd | peel_toughness | second_lash_front |
|---|---|---|---|
| aggressive | 2 | 0.50 | 2 |
| balanced | 3 | 0.35 | 3 |
| conservative | 4 | 0.25 | 4 |

`whip_front_count` (`sisters_abilities.whip_front_count`) counts proximity enemies with flat dot > 0.55 (0.95 with `whip_focused_attacks`) against the first-person forward within 6.25 m; proximity stops at 5 m, so the last 1.25 m is not seen. Second lash (`whip_second_lash`): the press after `action_whip_left` is allowed only with `whip_front_count >= second_lash_front` (else `dauntless_whip_block_second_lash_few`) and the faith reserve (else `dauntless_whip_block_faith_reserve`); the first lash is never gated. The weapon-switch lock holds during the whip's aim and lash actions, never during `action_unwield_to_previous`. Logs: `sisters whip second lash queued (rule=..., front=N, faith=F)`, `blocked foreign weapon action ability_pressed while keeping dauntless_whip second_lash:<rule>`. Second-lash timing (press about 0.9 s after the wield, inside the 0.36-0.75 s chain window plus 0.4 s buffer) is not confirmed in game.

Implemented as proposed: the no-front block, crowd (balanced 3) and peel (balanced 0.35 with 2 melee). The proposed `dauntless_whip_elite` became `dauntless_whip_stagger_priority`. **Added in v2.0** (not in the proposed rules): `dauntless_whip_replenish_toughness` (talent `dauntless_ability_whip_replenish_toughness`: each hit restores 5% toughness, up to 25% per lash, `talent_settings_dauntless.lua:150-153`) and the second-lash gate (`heuristics_sisters.lua:386-397`).

Confidence: MEDIUM (wield-only path; cone thresholds untested)

---

## Weapon blesses (Novitiate Blade, Blade and Shield, Stakethrower)

Cost: 20 faith (blades), 15 (Stakethrower), from the same pool as the Acts of Faith | Effect: blades 40 s of `melee_power_bonus_on_bless` (Novitiate Blade `combatsword_p4_m1`) or `block_cost_reduction_on_bless` (Blade and Shield) after a 2 s uninterruptible `block`-kind action; Stakethrower arms one blessed bolt that the next shot spends (`docs/classes/sisters.md`, Weapons) | Role: damage and block uptime between Acts of Faith

### USE WHEN
- Blade: a melee fight starts against an elite, special, monster or captain, or against a crowd, and the buff is down.
- Stakethrower: the next bolt goes into an elite, special, monster or armored target.

### DON'T USE WHEN
- Paying would leave less faith than the Act of Faith in either slot costs.
- The buff is still up, a bolt is already armed, or the clip is empty.
- The 2 s blade cast would start against lone trash.

### CURRENT BETTERBOTS RULES
- Faith reserve (`shared_rules.faith_after_cost_keeps_reserve`): faith after paying the bless, with the engine's consumption buffs applied, must stay at or above the dearer per-use cost of the two slots (`player_unit_ability_extension.lua:735-744`, `:1485-1522`). With prayer that is 65, so a blade bless needs 85 faith and a Stakethrower bless 80. With the banner at the base max of 100 no bless fires; Sainted Reliquae's +50 max faith opens a 50-faith margin. With a single Act of Faith the placeholder slot costs 0, so the reserve is that one Act's cost.
- Blades (family `sister_bless` in `melee_attack_choice.lua`, `enable_melee_improvements`): the bless is queued as a `special_action` prelude before the chosen attack when the target is a boss, monster, captain, elite or special, or at least 3 enemies are in proximity, and the engine accepts `special_action` (buff down, cost in the pool). The attack follows at the bless's `start_attack` chain time (1.225 s blade, 1.7 s shield).
- Stakethrower (`ranged_special_action.lua`, `enable_ranged_improvements`): a `shoot_pressed` / `zoom_shoot` at a boss, monster, captain, elite, special or armored target becomes `special_action` when no bolt is armed and the engine accepts the input (loaded clip). Aimed shots can bless: `action_zoom` has no bless chain, but vanilla `_may_fire` validates the hip input (`bt_bot_shoot_action.lua:605-610`), which neither zoom action chains, so the bot queues its aimed shot only after they end and the bless starts with no action running (`action_handler.lua:1135-1140`). The bless drops the zoom (`stop_alternate_fire`, `crossbow_p1_m1.lua:591`); the next shot fires the blessed bolt. One bless per armed bolt.

With Auto-Chastise (`dauntless_prayer` template) faith does not regenerate while the Stakethrower is out; the reserve is what keeps the prayer castable. Left out: weighing the 40 s blade buff against the fight's expected length, and blessing from reload or wield chains.

Confidence: MEDIUM (source-verified inputs; not run in game)

---

## Pairing recommendation for bots

Bots aim poorly at small targets, dodge rarely and do not weakspot. The best pairs need no aim beyond facing the fight.

| Pair | Aim needed | Faith fit | Verdict |
|---|---|---|---|
| Banner (combat) + prayer (grenade) | Floor only (banner); facing (prayer) | Banner empties the base pool; prayer needs 65 | First choice: long team toughness plus an emergency button. Use the faith-regen nodes; spend banner at full pool, prayer only in emergencies |
| Banner (combat) + drone (grenade) | Floor; rough direction | 150 total; works best with +50 max faith (Sainted Reliquae `extra_ability_resource`) | Second choice: sustain plus crowd control |
| Prayer + holy grenade | Facing; standard throw | 100 total | Simple and cheap, no placement risk |
| Drone + prayer | Rough direction; facing | 115 total | Good peel kit |
| Syringe in any pair | None: BetterBots seeds the ally into the syringe's targeting | 75 | Viable revive and heal kit; pair with the banner ("The Immortality Provider") |
| Whip in any pair | Facing | 20 per lash | Viable filler; low value per wield |

Faith reserve rule for all pairs: when the other slot holds prayer, keep 65 faith unless the trigger is an emergency.

### Faith reserve between the two slots (BetterBots)

Implements the proposed faith reserve as value tiers instead of a flat 65-faith prayer reserve. Every Sister rule is wrapped in `_with_faith_reserve` (`heuristics_sisters.lua:322-381`); setting `enable_dauntless_faith_reserve` (default on). `shared_rules.FAITH_ABILITY_TIER` ranks the Acts of Faith:

| Tier | Abilities | Costs |
|---|---|---|
| 3 | banner, prayer | 100, 65 |
| 2 | buff drone, syringe | 50, 75 |
| 1 | holy grenade, whip | 35, 20 |

(`shared_rules.lua:103-156`)

`faith_slot_reserve` lets a cast through when its tier is equal to or above the other slot's, when the pool is full (a full pool regenerates nothing, so holding would starve the cheap slot forever), or when faith after the cost still covers the other slot's cost. Otherwise the rule returns `<ability>_block_faith_reserve`; the name carries no `_hold`, so the testing preset cannot flip it. Emergency rules bypass the reserve (`shared_rules.is_faith_emergency_rule`, `shared_rules.lua:112-132`): `dauntless_prayer_self_emergency`, `dauntless_prayer_low_health`, `dauntless_prayer_team_emergency`, `dauntless_prayer_protect_interactor`, `dauntless_buff_drone_protect_interactor`, `dauntless_buff_drone_peel`, `dauntless_syringe_revive`, `dauntless_whip_peel`, and every rule ending in `_revive_cover`. Log `sisters faith reserve held <ability> (faith=F, cost=C, reserved for <other>=C2)`.

BetterBots ships four published builds: `dauntless_banner` is Wolfnacht's "SISTER FLAMEBEARER" (banner, holy grenade, God-Emperor's Beacon), `dauntless_prayer` is epiccole's "Pray on the Weak" (prayer alone with Auto-Chastise, blitz slot empty), `dauntless_syringe` is Randomkils666's "The Immortality Provider" (syringe, banner, Sainted Reliquae) and `dauntless_whip` is jeficus's "Sister Exactor" (holy grenade, whip, Sainted Reliquae), all in `scripts/mods/BetterBots/bot_profile_templates_dauntless.lua`. None of the Sister builds in hadrons-blessing pairs the banner with the prayer or uses the drone.

## Sources

- `docs/classes/sisters.md`: mechanics, inputs and source citations
- Decompiled source `7c1725139`: `settings/talent/talent_settings_dauntless.lua`, `settings/buff/archetype_buff_templates/dauntless_buff_templates.lua`, `settings/ability/player_abilities/abilities/dauntless_abilities.lua`, `settings/equipment/weapon_templates/combat_abilities/dauntless_*.lua`, `extension_systems/weapon/actions/action_dauntless_*.lua`
- Player practice:
  - kuli, "[1.14.x] Sister Novitiate Talents & Mechanics" (Steam guide, updated 2026-12-10): https://steamcommunity.com/sharedfiles/filedetails/?id=3822266664
  - Fatshark designer notes, "Feature Highlight: Sisters Novitiate Talents and Acts of Faith": https://www.playdarktide.com/news/feature-highlight-sisters-novitiate-talents-and-acts-of-faith
  - Fatshark forum, "The Sister Novitiate – Faith Economy": https://forums.fatsharkgames.com/t/the-sister-novitiate-faith-economy/128787
  - Fatshark forum, "Sanctified status/DoT kinda just sucks + Neural Whip complains": https://forums.fatsharkgames.com/t/sanctified-status-dot-kinda-just-sucks-neural-whip-complains/128599
  - SISTER FLAMEBEARER build notes: linked below
- Community builds used as reference (talent detection on the site is heuristic):
  - "SISTER FLAMEBEARER" by Wolfnacht, banner + holy grenade, God-Emperor's Beacon (template `dauntless_banner`): https://darktide.gameslantern.com/builds/a35a28c7-105f-474b-b006-6348fae3e053/sister-flamebearer
  - "Pray on the Weak" by epiccole, prayer, Auto-Chastise (template `dauntless_prayer`): https://darktide.gameslantern.com/builds/a3635318-ad88-4aa3-81f0-35b25c01c159/pray-on-the-weak
  - "Divine Inspiration" by SkoomaV, banner + holy grenade, God-Emperor's Beacon: https://darktide.gameslantern.com/builds/a363dc29-76e1-4882-b468-546212be1ba4/divine-inspiration
  - "Day 0 Icon of Purity can have 100% uptime" by HERETIC HATER, banner, Auto-Chastise: https://darktide.gameslantern.com/builds/a3642450-0404-46af-b89c-4ffda56901f1/day-0-icon-of-purity-can-have-100-uptime
  - "Mister E's Iconic Sister" by Mister E, banner, Auto-Chastise: https://darktide.gameslantern.com/builds/a36bf97c-3ce5-4daf-9e1a-8f0997d3248f/mister-es-iconic-sister

# Arbites — Bot Tactical Heuristics

> Sources: community guides, Steam discussions, decompiled source checked against 1.14.2 (`Darktide-Source-Code` `7c1725139`). See bottom for links.
>
> Since 1.14.0 abilities spend a resource instead of going on cooldown: every Arbites ability regenerates 1 resource per second, so the recharge time below equals `resource_cost_per_charge` (`settings/ability/player_abilities/abilities/adamant_abilities.lua`).

**Shipped bot templates** (`scripts/mods/BetterBots/bot_profile_templates_adamant.lua`; build sources and bot swaps are in the comment above each entry's `talents`; per-key table in `docs/bot/custom-profiles.md`):
- `adamant_charge`: Break the Line, Forceful, Lone Wolf (no Cyber-Mastiff), Voltaic Shock Mine. Based on "Arby's OP Melee Meta Havoc-40" by B-To-The-Ryan.
- `adamant_stance`: Castigator's Stance, Execution Order, Whistle with the Cyber-Mastiff. Based on "BUSTED - Havoc 40" by charname.
- `adamant_nuncio` (v2.0): `adamant_area_buff_drone_improved`, `adamant_shock_mine`, Execution Order (`adamant_execution_order`), with the Cyber-Mastiff. Based on "[EXECUTION ORDER] Nuncio-Aquila Arbites" by fatherlyfigure.
- `adamant_grenade` (v2.0): `adamant_charge`, `adamant_grenade_improved`, Forceful (`adamant_forceful`), `adamant_disable_companion` (no Cyber-Mastiff). Based on "H40 - Crusher BTL + Forceful" by Arthiio0.
- The old Nuncio-Aquila drone template (`adamant_drone`) is retired; a saved choice still resolves to `adamant_stance` (`RETIRED_PROFILE_CHOICES` in `bot_profiles.lua`).

## Castigator's Stance (`adamant_stance`)

**Recharge:** 50s (cost 50, regen 1/s, `adamant_abilities.lua:58,61`) | **Duration:** 10s | **Role:** Combat stance: toughness refill, 70% DR (`damage_taken_multiplier = 0.3`, `talent_settings_adamant.lua:42`), melee engagement opener

### USE WHEN
- Toughness below 30% — refills toughness completely (defensive)
- Surrounded: `num_nearby >= 3 AND toughness_pct < 0.60`
- Monster engaged at close range (<8m) and bot is aggro target
- 2+ elites in proximity AND `toughness_pct < 0.50`
- **Sustained melee engagement starting**: `enemies_in_melee_range >= 2 AND target_enemy_type == "melee"`. Community top play fires Castigator's Stance proactively as a combat opener, not only as a panic button (community, unverified). The 10s window aligns with a typical melee skirmish.
- Closing on a gunner pack: guides call the stance the main tool to dive into gunners, with the DR covering the approach, or the emergency button ([nrgaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/full-arbites-guide))

### DON'T USE WHEN
- High toughness with no enemies: wasteful on a 50s recharge
- Only ranged/distant enemies — DR less needed, sprint disabled hurts repositioning
- Need to reposition urgently — stance disables sprint

### PROPOSED BOT RULES
```
IF toughness_pct < 0.30 THEN activate (HIGH)
IF num_nearby >= 3 AND toughness_pct < 0.60 THEN activate (MEDIUM)
IF target has "monster" AND target_dist < 8 THEN activate (MEDIUM)
IF count_elites >= 2 AND toughness_pct < 0.50 THEN activate (MEDIUM)
IF enemies_in_melee_range >= 2 AND target_enemy_type == "melee"
   AND NOT recently_used_stance THEN activate (MEDIUM)  -- proactive opener
BLOCK IF toughness_pct > 0.70 AND num_nearby == 0
BLOCK IF sprint_required_to_reach_ally
```
**Confidence:** HIGH. The combat-stance framing replaces the old "defensive panic button" rule. Community 2026 builds describe firing Castigator's Stance on any sustained melee skirmish (community, unverified). Malocator (`adamant_execution_order_cdr`) adds 0.5 resource per second for 8s per marked kill, so with full uptime the recharge drops from 50s to about 33s.

### CURRENT BETTERBOTS RULES (`heuristics_arbites.lua:70-112`)
```
IF toughness_pct < low_toughness THEN activate                                   (adamant_stance_low_toughness)
BLOCK IF hard ally aid (knocked_down/ledge/netted/hogtied) AND ally_dist > 6     (adamant_stance_block_sprint_to_ally)
IF monster signal allowed AND target_dist < 8 THEN activate                      (adamant_stance_monster_pressure)
BLOCK IF toughness_pct > 0.70 AND num_nearby == 0                                (adamant_stance_block_idle)
IF num_nearby >= surrounded_nearby AND toughness_pct < surrounded_toughness THEN activate (adamant_stance_surrounded)
IF melee_count >= opener_melee AND target_enemy_type == "melee" THEN activate    (adamant_stance_melee_opener)
IF elite_count >= elite_count AND toughness_pct < elite_toughness THEN activate   (adamant_stance_elite_pressure)
IF talent adamant_stance_elite_kills_stack_damage AND target_is_elite
   AND target_dist <= 5 THEN activate                                            (adamant_stance_elite_kill_window)
IF talent adamant_forceful_ability_damage AND adamant_forceful_stacks >= 10
   AND melee_count >= 1 THEN activate                                            (adamant_stance_forceful_full_stacks)
ELSE hold                                                                        (adamant_stance_hold)
```
Per-preset thresholds (`ADAMANT_STANCE_THRESHOLDS`, `heuristics_arbites.lua:1-26`):

| Preset | `low_toughness` | `surrounded_nearby` | `surrounded_toughness` | `elite_count` | `elite_toughness` | `opener_melee` |
|---|---|---|---|---|---|---|
| aggressive | 0.45 | 1 | 0.85 | 1 | 0.65 | 2 |
| balanced | 0.30 | 2 | 0.70 | 2 | 0.50 | 2 |
| conservative | 0.20 | 3 | 0.55 | 3 | 0.35 | 3 |

The proposed opener, idle block and sprint block are implemented (`adamant_stance_melee_opener`, `adamant_stance_block_idle`, `adamant_stance_block_sprint_to_ally`). The low-toughness refill fires before every block. The sprint block exists because the stance carries `no_sprint` (`adamant_buff_templates.lua:718`); it stands in for "sprint required" with hard ally aid beyond 6m. The opener has no recent-use check: the 50s recharge already keeps it from re-firing.

**Added in v2.0** (not in the proposed rules): `adamant_stance_elite_kill_window` and `adamant_stance_forceful_full_stacks` (#38, need `enable_talent_aware_abilities`, default on).

---

## Break the Line (`adamant_charge`)

**Recharge:** 20s (cost 20, regen 1/s, `adamant_abilities.lua:43,49`) | **Role:** Gap-closer + AoE CC + damage buff

### USE WHEN
- 2+ enemies at 3-10m — stagger everything in path
- Special at 3-10m — gap close
- Ally being disabled (`priority_target_enemy`) and target > 3m, or hard ally aid (`knocked_down`, `ledge`, `netted`, `hogtied`) with ally > 3m away
- Freely: 20s is the shortest combat ability recharge in the game (unverified). With `adamant_charge_cooldown_reduction` (Targeted Brutality) each charge-impact hit restores 0.5 resource, 1 per elite/special/monster, max 5 per charge (`adamant_buff_templates.lua:127-165`), so charging into elite packs brings it back fastest. Havoc melee builds charge into packs constantly to stagger-lock them ([Arby's OP Melee Meta](https://darktide.gameslantern.com/builds/9f6108ec-d547-448f-b847-38fc0e21ccce/arbys-op-melee-meta-havoc-40))
- Reviving under pressure: players use the charge to clear and stagger the pack around a downed ally before reviving ([nrgaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/full-arbites-guide), [Fatshark forum](https://forums.fatsharkgames.com/t/arbites-thought/120546))

### DON'T USE WHEN
- No enemies in charge path
- Already in melee range of priority target
- Would charge off a ledge or away from team
- Cornered and needing an escape: the lunge stops at the first elite, special, monster or captain (`stop_tags`, `settings/lunge/adamant_lunge_templates.lua:91`), so it cannot carry the bot through a big enemy ([nrgaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/full-arbites-guide))
- The same guide says the lunge gives no ranged protection, so players die to gunners mid-animation; the source disagrees, since the lunge counts as blocking melee and ranged (`adamant_charge_passive_buff`, `adamant_buff_templates.lua:81-85`)

### PROPOSED BOT RULES
```
IF num_nearby >= 2 AND target_dist > 3 AND target_dist < 10 THEN activate
IF target has "special" AND target_dist > 3 AND target_dist < 10 THEN activate
IF priority_target_enemy AND target_dist > 3 THEN activate
IF target_ally_needs_aid AND need_type IN {knocked_down, ledge, netted, hogtied} AND ally_dist > 3 THEN activate
BLOCK IF target_dist < 3
BLOCK IF num_nearby == 0
```
**Confidence:** HIGH. "Use liberally" is universal. Short recharge forgives mistakes.

### CURRENT BETTERBOTS RULES (`heuristics_arbites.lua:120-163`)
```
BLOCK IF target_dist < 3                                                        (adamant_charge_block_target_too_close)
BLOCK IF ally_interacting AND ally_interacting_distance <= 12                   (adamant_charge_block_protecting_interactor)
IF target_ally_needs_aid AND need_type IN {knocked_down, ledge, netted, hogtied} AND ally_dist > 3 THEN activate (adamant_charge_ally_aid)
BLOCK IF num_nearby == 0 AND no priority_target_enemy AND target not elite/special (adamant_charge_block_no_pressure)
IF talent adamant_forceful_ability_damage AND adamant_forceful_stacks >= 10
   AND 3 < target_dist < density_max_dist THEN activate                         (adamant_charge_forceful_full_stacks)
IF num_nearby >= density_nearby AND 3 < target_dist < density_max_dist THEN activate (adamant_charge_density)
IF target is elite/special AND 3 < target_dist < density_max_dist THEN activate  (adamant_charge_elite_special)
IF priority_target_enemy AND target_dist > 3 THEN activate                      (adamant_charge_priority_target)
ELSE hold                                                                       (adamant_charge_hold)
```
Per-preset thresholds (`ADAMANT_CHARGE_THRESHOLDS`, `heuristics_arbites.lua:114-118`): aggressive 1 enemy / 14m, balanced 2 / 10m, conservative 3 / 7m. The elite rule covers elites as well as specials, and the bot holds the charge while an ally within 12m is interacting. **Added in v2.0** (not in the proposed rules): `adamant_charge_forceful_full_stacks` (#38, talent-aware setting) spends a full stack count on the charge, since the ability turns every Forceful stack into a 12s strength stack.

---

## Nuncio-Aquila Drone (`adamant_area_buff_drone`)

**Recharge:** 60s (cost 60, regen 1/s, `adamant_abilities.lua:76,78`) | **Role:** Team buff zone (Tier 3 item-based; consumes validated in `docs/dev/known-issues.md`)

### USE WHEN
- Team grouped (`allies_within_8m >= 2`) AND `num_nearby >= 4` — maximize buff value
- Monster fight with team nearby
- Holding a position (defense events, elevators)
- Revives: the drone buff talent adds +30% revive speed and -30% TDR in the zone; guides pair it with revives and with Malocator for a shorter recharge ([nrgaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/full-arbites-guide))

### DON'T USE WHEN
- Team is moving and the drone was placed with an aimed deploy: it stays put and the team walks out of range. A quick tap deploy follows the Arbitrator since 1.13 (`follow_owner = true`, `settings/equipment/weapon_templates/combat_abilities/adamant_area_buff_drone.lua:15`; [1.13.0 patch notes](https://forums.fatsharkgames.com/t/patch-1-13-0-patch-notes/125866))
- Bot is alone
- Few enemies: 60s recharge too expensive

### PROPOSED BOT RULES
```
IF allies_within_8m >= 2 AND num_nearby >= 4 THEN activate
IF target has "monster" AND allies_within_8m >= 1 THEN activate
BLOCK IF allies_within_8m == 0
BLOCK IF num_nearby <= 2
```
**Confidence:** MEDIUM. Positioning-dependent, bot can only deploy at feet.

### CURRENT BETTERBOTS RULES (`heuristics_arbites.lua:234-266`)
```
IF revive_cover_target AND num_nearby >= 1 THEN activate                       (drone_revive_cover)
BLOCK IF allies_within_drone_radius == 0                                       (drone_block_no_allies)
IF monster signal allowed AND allies_within_drone_radius >= 1 THEN activate    (drone_monster_fight)
BLOCK IF num_nearby <= block_low_value_enemies                                 (drone_block_low_value)
IF allies_within_drone_radius >= 2 AND num_nearby >= team_horde_nearby (-1 while an ally interacts) THEN activate (drone_team_horde)
IF num_nearby >= overwhelmed_nearby AND toughness_pct < overwhelmed_toughness THEN activate (drone_overwhelmed)
ELSE hold                                                                      (drone_hold)
```
Per-preset thresholds (`DRONE_THRESHOLDS`, `heuristics_arbites.lua:210-229`):

| Preset | `block_low_value_enemies` | `team_horde_nearby` | `overwhelmed_nearby` | `overwhelmed_toughness` |
|---|---|---|---|---|
| aggressive | 1 | 3 | 4 | 0.65 |
| balanced | 2 | 4 | 5 | 0.50 |
| conservative | 3 | 5 | 6 | 0.35 |

The item sequence tries the aimed deploy (`drone_regular`: `aim_drone` -> `release_drone`) first and rotates to the tap deploy (`drone_instant`) after a failed attempt (`item_profiles.lua:70-89,150`). "Allies" means allies within the drone's 7.5m buff radius of the bot (`allies_within_drone_radius`, `heuristics_context.lua:939-949`; radius `blitz_ability.drone.range = 7.5`, `talent_settings_adamant.lua:76`, used as the allied `proximity_radius` at `player_projectile_templates.lua:1199`). The proposed 8m is the source radius rounded up; the code uses 7.5m.

**Added in v2.0** (not in the proposed rules): `drone_revive_cover`. Revive cover (#86, `enable_revive_cover`, default on): `revive_cover_target` is set while the bot is heading to a knocked-down, netted, ledge or hogtied ally within 8m and has not started the interaction (`heuristics_context.lua:951-972`). The rule runs before the ally-count block because a downed ally may stand outside the radius; with the Arbites drone talent the buff adds revive speed. A revive-cover cast holds the revive for up to 2.5s so the drone lands first.

Placement (#119, `scripts/mods/BetterBots/area_placement.lua`, `enable_team_area_placement`, default on): the aimed deploy is steered each frame until the charge is spent, onto the downed ally for revive cover, else onto the team centroid (7.5m zone) around the nearest human. The tap deploy (`drone_instant`) follows its owner and keeps the engine aim (log `area placement adamant_area_buff_drone keeps engine aim`). The proposed "deploy at feet only" limitation no longer applies to the aimed deploy.

---

## Shout (`adamant_shout`)

**Recharge:** 60s (cost 60, regen 1/s) | **Status:** Likely cut content (not in talent tree)

### CURRENT BETTERBOTS RULES (`heuristics_arbites.lua:189-208`)
Rules included defensively in case it becomes available:
```
IF ally_interacting AND num_nearby >= 1 THEN activate                            (adamant_shout_protect_interactor)
IF toughness_pct < low_toughness AND num_nearby >= low_toughness_nearby THEN activate (adamant_shout_low_toughness)
IF num_nearby >= density_nearby AND toughness_pct < density_toughness THEN activate (adamant_shout_density)
IF elite_count + special_count >= 1 AND num_nearby >= 2 AND toughness_pct < elite_toughness THEN activate (adamant_shout_elite_pressure)
```
Per-preset thresholds (`ADAMANT_SHOUT_THRESHOLDS`, `heuristics_arbites.lua:102-124`): balanced uses `low_toughness` 0.25 with 2 nearby, density 4 below 0.60, elite pressure below 0.50.

**Confidence:** LOW

---

## Talent tree keystones

Source: `talent_settings_adamant.lua`, `adamant_talents.lua`, `adamant_buff_templates.lua` and the tree layout `ui/views/talent_builder_view/layouts/adamant_tree.lua` (1.14.2). Community path names ("Investigator", "Vanquisher") do not appear in the source (unverified). The main keystones share group `keystone_1`: Execution Order, Terminus Warrant, Forceful. Lone Wolf is a separate keystone node. Detect via `talent_extension:has_talent("…")`.

### Terminus Warrant (`adamant_terminus_warrant`)

| Keystone / node | Effect |
|---|---|
| `adamant_terminus_warrant` | Ranged hits build melee stacks, melee hits build ranged stacks (max 20 each). Swapping to melee with stacks: +10% melee power and 20% TDR for 12s. Swapping to ranged: +10% ranged power, +50% suppression, +50% ranged hit mass for 12s. Each buff ends on swapping back. |
| `adamant_terminus_warrant_cdr` (Obstinate) | Swapping with 20 stacks: +0.33 resource per second for 12s (about 4s of recharge) |
| `adamant_terminus_warrant_support` (Terminal Decree) | On swap, coherency allies gain 1% toughness per stack (max 20%) |
| `adamant_terminus_warrant_improved_combined` (Writ of Judgement) | Swapping with 20 stacks: +10% melee and ranged attack speed, +10% crit for 12s |

**Playstyle:** alternating melee and ranged. Guides rate it the weakest keystone (community, unverified; [nrgaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/full-arbites-guide)).

**Bot implication:** the buffs need weapon swaps after building stacks with the other weapon; BetterBots has no swap logic for this keystone. Obstinate shortens a 50s Castigator's Stance by about 4s per 20-stack swap.

### Forceful (`adamant_forceful`)

| Keystone / node | Effect |
|---|---|
| `adamant_forceful` | Own staggering hits and blocks add stacks (max 10, 5s): +5% impact, 2.5% DR each. Unblocked damage removes one. |
| `_toughness_regen_per_stack`, `_stun_immune_and_block_all`, `_offensive`, `_ability_damage`, `_stagger_on_low_high` | Tree modifiers; see `docs/classes/arbites.md` Keystones section |

**Bot implication:** `adamant_forceful_ability_damage` turns current stacks into strength stacks when the combat ability fires, so the ability is worth more at 10 stacks. BetterBots reads `adamant_forceful_stacks` and fires the stance (`adamant_stance_forceful_full_stacks`, needs a melee enemy) or the charge (`adamant_charge_forceful_full_stacks`, target 3m to `density_max_dist`) at 10 stacks. Both need `enable_talent_aware_abilities`.

### Execution Order (`adamant_execution_order`)

| Keystone / node | Effect |
|---|---|
| `adamant_execution_order` | Marks enemies in front and in line of sight within 40m: monsters and captains at once, one elite or special every 3s. Marked kill: +15% toughness, +10% damage and +10% attack speed for 8s, companion +150% damage for 8s. |
| `adamant_execution_order_cdr` (Malocator) | Marked kill: +0.5 resource per second for 8s (about 4s of recharge per proc) |
| `adamant_execution_order_crit`, `_rending`, `_permastack` | Crit, rending and permanent monster-damage stacks on marked kills |

`adamant_exterminator` and `adamant_execution_order_monster_debuff` exist in talent data but are not in the 1.14.2 tree.

**Playstyle:** elite-density burst, ability spam via the Malocator loop.

**Bot implication:** the marked elite is the highest-value target; killing it feeds the recharge loop. With Malocator uptime Break the Line recharges in about 13s instead of 20s. Only the marking player's own kills of its own marks proc the keystone (`adamant_buff_templates.lua:1053-1057`, `:1083-1094`), so marks are worthless to the other bots.

#### CURRENT BETTERBOTS RULES (`target_selection.lua:230-265`, `:427-449`)
- A bot whose buff list holds `adamant_execution_order` adds +2 to the common target score of every candidate it marked itself (`template_data.targets[unit]`, `adamant_buff_templates.lua:951`), inside the existing `BotTargetSelection.opportunity_weight` hook. The bonus sits below the default player-tag bonus (3), so a human tag still wins, and above vanilla opportunity (1) and current-target (0.2) weights, so the mark beats an equal or slightly better unmarked enemy. It only reorders enemies vanilla already scores (aggroed minions).
- Other bots, and Arbites bots without the keystone, get no bias. Dormant daemonhosts are skipped.
- Gated on `enable_smart_targeting`. The keystone buff is looked up once per bot and rescanned every 5s only while absent or removed; per-candidate cost is one table lookup.
- Debug log: `target_sel_exec_order:<enemy>:<bot>` "boosting score for own Execution Order mark <breed> +2".

### Shared

- Break the Line: `adamant_charge_cooldown_reduction` restores 0.5 resource per impact hit and 1 per elite/special/monster hit, max 5 per charge, so 15s at best from this node alone
- Castigator's Stance modifiers `adamant_stance_elite_kills_stack_damage` and `adamant_stance_ranged_kills_transfer_ammo` (special rule `adamant_stance_ammo_from_reserve`) work with any keystone

### Cyber-Mastiff and Lone Wolf (`adamant_disable_companion`)

Source-level: the archetype always has a companion (`companion_breed = "companion_dog"`); taking Lone Wolf (`adamant_disable_companion`) removes it and grants +20% damage, 15% TDR, +10% attack speed, +1 grenade and blitz regen (45s grenade, 90s mine). Detect via `has_talent("adamant_disable_companion")`. Remote Detonation, Part of the Squad and the companion talents are incompatible with it; the drone is not tied to the companion. BetterBots places `enemy_companion_target` tags on priority targets so the dog attacks them (`companion_tag.lua`).

---

## Blitz

BetterBots implements all four Arbites blitzes (`heuristics_grenade.lua:964-1041`).

| Blitz | USE WHEN | Key note | Confidence |
|-------|----------|----------|------------|
| Remote Detonation (`adamant_whistle`) | Mastiff already on a monster, or in 3+ elites/specials or 5+ enemies | Only blitz with `ability_template`. The effect is a 5m light-stagger shout plus a 4m explosion at the dog. Guides use it on bosses once the dog has latched on, and on armored packs and Bulwark walls, keeping one charge for emergencies ([Steam levelling guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3306811785), [H40 Shield + Ext. Shotgun](https://darktide.gameslantern.com/builds/9fe7483a-6709-4c6a-afe0-0460903f55a7/h40-shield-ext-shotgun-cast-stance-dog-detonation-2), [Timur's All Arounder](https://darktide.gameslantern.com/builds/9f66e4ad-c63a-45d2-9497-f8a1768dab49/timurs-all-arounder-havoc-40-2)). Players report the dog often bounces off before the detonation ([Fatshark forum](https://forums.fatsharkgames.com/t/arbites-remote-detonation-change-please/109601)). | MEDIUM |
| Arbites Grenade | `num_nearby >= 4` or monster stagger | 3-4 charges, liberal use. Guides use it to stagger bosses and to rescue teammates (community, unverified; [nrgaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/full-arbites-guide)). | MEDIUM |
| Shock Mine | Holding position AND `num_nearby >= 5` or 3+ elites | Arms 1s after landing and lasts 15s once triggered; does not stagger mutants, poxbursters, monsters or captains (community, unverified; [Steam 1.14.x mechanics guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3472722314)). Lone Wolf players save mines for emergencies and drop them on Crusher, Mauler and Rager pushes at choke points ([Arby's OP Melee Meta](https://darktide.gameslantern.com/builds/9f6108ec-d547-448f-b847-38fc0e21ccce/arbys-op-melee-meta-havoc-40)). | LOW |

### CURRENT BETTERBOTS RULES
- Arbites Grenade and improved variant: `_grenade_horde(context, 4, 2.0, "grenade_adamant", preset)` (`heuristics_grenade.lua:154-169`): `num_nearby >= 4` and `challenge_rating_sum >= 2.0`, shifted by the preset, one fewer enemy while an ally interacts. Blocked when the target is closer than 4m (`heuristics_grenade.lua:138-152`). Grenade tactics family `aoe_lethal`: aims at the densest cluster anchor (5m scoring radius), skips a cluster another bot has claimed, and on the conservative preset keeps one charge in reserve.
- Shock Mine: `_grenade_mine_nonexplosive` (`heuristics_grenade.lua:486-506, 819-831`): fires on 3+ elites (preset offset) or 5+ enemies (preset offset, one fewer while an ally interacts) with `challenge_rating_sum >= 3.0`. Blocked when the target is closer than 4m and shortly after the previous mine (reuse delay per preset). Grenade tactics family `placeable` places the mine at a world point (`grenade_tactics.lua:470-516`): with a downed, aided or interacting ally within 12m, 2m from that ally toward the threats within 10m (`ally_defense`); else with 3+ enemies within 6m, 1.5m from the bot toward them (`self_feet`); else on the approach path toward enemies within 15m, at 60% of the distance clamped to 3-8m (`choke_path`). A new mine is held when a live mine sits within 6m of the point (`grenade_tactics_block_mine_overlap`, mines are remembered for 15s), unless an ally is in trouble. The conservative reserve applies.
- Remote Detonation: `_grenade_whistle` (`heuristics_grenade.lua:533-583`): needs a companion unit, its position and a target enemy; fires on 1+ monster, 3+ elites/specials or 5+ enemies near the companion. When a priority, opportunity or urgent target sits more than 5m from the dog, it holds the charge (`grenade_whistle_retask`) and leaves the dog on the companion tag (`companion_tag.lua`, #49) toward that target (log `grenade tactics whistle retask`). With the dog more than 5m from the bot's target it holds (`grenade_whistle_block_companion_far`); with the dog already on that target it holds (`grenade_whistle_hold`). A lone elite or special does not fire it. BetterBots also skips grenade pickups for it (`ammo_policy.lua:48-53`).

---

## Weapon specials (#33)

`enable_extended_weapon_specials` (default on) adds these Arbites families:
- Shield maul (`powermaul_shield_p1_*`, `powermaul_shield_bash`): `special_action` into the block windup, released by `special_action_release` after 0.4s into a cone shout bash. Fires with 3+ enemies nearby or an elite/special target (not monsters) (`melee_attack_choice.lua:470-484,766-779`).
- Shotpistol and shield (`shotpistol_shield_p1_m1`, `shield_bash`): `special_action_hold` into `action_bash_start`, released with `special_action_light` against elites, specials, monsters, captains, bosses and armor inside the ranged-bash distance (default 3m) (`ranged_special_action.lua:97-113`).

The shotpistol and shield also needs the reload translation: vanilla `bt_bot_reload_action` re-queues the hard-coded `reload`, but that template only takes `reload_pressed`, so the parser dropped the request every frame and the bot never reloaded. BetterBots translates `reload` to `reload_pressed` for any template that takes `reload_pressed` but not `reload` (`weapon_action.lua:992-1019`, log `translated reload -> reload_pressed (template=, bot=)`; see `docs/bot/input-system.md`).

---

## Sources

- [Full Arbites Guide — GamesLantern](https://darktide.gameslantern.com/user/nrgaa/guide/full-arbites-guide)
- [Break the Line — GamesLantern](https://darktide.gameslantern.com/abilities/break-the-line)
- [Castigator's Stance — GamesLantern](https://darktide.gameslantern.com/abilities/castigators-stance)
- [Nuncio-Aquila — GamesLantern](https://darktide.gameslantern.com/abilities/nuncio-aquila)
- [Steam: [1.14.x] Arbitrator Talents & Mechanics](https://steamcommunity.com/sharedfiles/filedetails/?id=3472722314)
- [Fatshark Dev Blog: Arbites Talent Tree](https://www.playdarktide.com/news/dev-blog-arbites-talent-tree)
- [PC Gamer: Best Arbites Build](https://www.pcgamer.com/games/fps/warhammer-40k-darktide-arbites-build-best/)
- [Fatshark: Patch 1.13.0 notes](https://forums.fatsharkgames.com/t/patch-1-13-0-patch-notes/125866)
- [Arby's OP Melee Meta Havoc-40, GamesLantern](https://darktide.gameslantern.com/builds/9f6108ec-d547-448f-b847-38fc0e21ccce/arbys-op-melee-meta-havoc-40)
- [H40 Shield + Ext. Shotgun, Cast. Stance + Dog Detonation, GamesLantern](https://darktide.gameslantern.com/builds/9fe7483a-6709-4c6a-afe0-0460903f55a7/h40-shield-ext-shotgun-cast-stance-dog-detonation-2)
- [Timur's All Arounder (Havoc 40), GamesLantern](https://darktide.gameslantern.com/builds/9f66e4ad-c63a-45d2-9497-f8a1768dab49/timurs-all-arounder-havoc-40-2)
- [Steam: Levelling Guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3306811785)
- [Fatshark forum: Arbites thought](https://forums.fatsharkgames.com/t/arbites-thought/120546)
- [Fatshark forum: Remote Detonation change please?](https://forums.fatsharkgames.com/t/arbites-remote-detonation-change-please/109601)

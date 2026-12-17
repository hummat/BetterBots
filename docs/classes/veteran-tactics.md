# Veteran — Bot Tactical Heuristics

> Sources: community guides, Steam discussions, decompiled source checked against Darktide 1.14.2 (`Darktide-Source-Code` `7c1725139`). See bottom for links.

**Shipped bot template** (`scripts/mods/BetterBots/bot_profile_templates_veteran.lua`; build source and bot swaps in the comment above the entry's `talents`): `veteran` runs Voice of Command, Focus Target and Shredder Frag with a power sword and plasma gun, based on "Veteran: Squad Leader" by seventhcodex. Added in v2.0:
- `veteran_infiltrate`: Infiltrate (`veteran_invisibility_on_combat_ability`), Krak grenade, `veteran_weapon_switch_passive`. Based on "havoc stealth" by metro.
- `veteran_executioner`: Executioner's Stance with outlines (`veteran_combat_ability_elite_and_special_outlines`), `veteran_grenade_apply_bleed`, `veteran_snipers_focus`. Based on "Veteran Sharpshooter in 2026" by Alexandria38.
- `veteran_smoke`: Infiltrate, smoke grenade, `veteran_snipers_focus`. Based on "Expedition Smoke/Stealth Vet" by Dizzy. It keeps a pick flagged as bad for bots, because it is the only published build with the smoke grenade.

## Executioner's Stance (`veteran_combat_ability_stance`, class_tag `ranger`)

**Recharge:** 30s (cost 30 at 1 resource/s) | **Duration:** 6s base / 9s with The Bigger They Are... | **Role:** Ranged DPS burst vs elites/specials

> 1.11 lengthened the Volley Fire window from 5s to 6s base (`talent_settings_veteran.lua:81-82`). The Bigger They Are... (`veteran_combat_ability_ogryn_outlines`, loc key `..._big_game_hunter`) makes it 9s at activation (`action_veteran_combat_ability.lua:178-186`). The outlined-kill refresh comes from Executioner's Stance itself (`veteran_combat_ability_elite_and_special_outlines` grants special rule `veteran_combat_ability_outlined_kills_extends_duration`, `veteran_talents.lua:287-349`): each kill of an outline-eligible enemy re-adds the stance buff at its full duration via `add_internally_controlled_buff` (`veteran_buff_templates.lua:145-168`). Buff also grants `stun_immune`, `slowdown_immune`, `suppression_immune`, `uninterruptible`: fire freely without worrying about being staggered.

### USE WHEN
- Elite or special is current target (vanilla `_can_activate_veteran_ranger_ability`, `extension_systems/behavior/utilities/conditions/bt_bot_conditions.lua:42-57`; vanilla has no distance gate, the `target_dist > 6` below is this doc's proposal)
- 2+ elites/specials visible — first kill must land within ~3s for the window to be worthwhile
- Monster visible with no melee pressure (`urgent_target_enemy` set, `num_nearby <= 2`)
- **Executioner's Stance detected** AND any outline-eligible target present: each kill refreshes the full window, lower bar than base activation
- Several outline-eligible targets in sight and a weapon that kills them fast: players pick ES weapons that rack up kills to keep refreshing it ([Steam: How to Build ES](https://steamcommunity.com/app/1361210/discussions/0/4633734182370048057/)); with The Bigger They Are... and steady special spawns it can stay up almost constantly (community, unverified; [H40 Heavy Las-pistol build](https://darktide.gameslantern.com/builds/a1938f08-56cb-470a-b89f-40528c069a61/h40-heavy-las-pistol-meta-sentry-build)). That build credits the refresh to The Bigger They Are..., but in the source it comes from Executioner's Stance; the talent only adds eligible breeds and the 9s duration
- Under gunner or shooter fire: the stun, slowdown and suppression immunity let the bot keep shooting ([Focused Executioner, 1.13](https://darktide.gameslantern.com/builds/a2c93ebf-02c6-492a-86b6-67d3c8e27c17/focused-executioner-update-113); keywords in `veteran_buff_templates.lua:86-218`)

### DON'T USE WHEN
- Surrounded by melee (`num_nearby > 5` and `target_enemy_type == "melee"`)
- No elite/special/monster visible — 6s is too short to wait for spawns
- Already in melee range of all threats — ranged buffs wasted
- No outline-eligible target present AND build has Executioner's Stance: wastes the refresh path; fire only when chain-kill is feasible
- As a panic button: ES has no instant toughness refill, push or aggro drop ([The Best Plasma Executioner](https://darktide.gameslantern.com/builds/9abe95e0-757a-4648-bf98-fc2dd1df4c43/the-best-plasma-executioner)); the source agrees, it only restores 10% toughness per second

### PROPOSED BOT RULES
```
IF target has tag "special" or "elite" AND target_dist > 6 THEN activate (HIGH)
IF urgent_target_enemy AND num_nearby <= 2 THEN activate (HIGH)
IF has_special_rule("veteran_combat_ability_outlined_kills_extends_duration")
   AND outline_eligible_targets_visible >= 1 THEN activate (MEDIUM)  -- ES kill refresh
BLOCK IF num_nearby > 5 AND target_enemy_type == "melee"
BLOCK IF outline_eligible_targets_visible == 0 AND target_kill_time_estimate > 3  -- 6s window will close before first kill
```
**Confidence:** HIGH for base activation; the ES refresh path is a new threshold and needs in-game validation.

### CURRENT BETTERBOTS RULES
`scripts/mods/BetterBots/heuristics_veteran.lua:171-206`, used for class_tag `base` and `ranger`:
```
BLOCK IF num_nearby > block_surrounded AND target_enemy_type == "melee"   -- veteran_stance_block_surrounded
IF vanilla _can_activate_veteran_ranger_ability (elite/special target) THEN activate   -- veteran_stance_target_elite_special
IF talent veteran_combat_ability_elite_and_special_outlines
   AND elite_count + special_count >= 1 AND target_enemy THEN activate   -- veteran_stance_executioner_refresh
IF talent veteran_combat_ability_ogryn_outlines AND target_is_monster THEN activate   -- veteran_stance_ogryn_outlines_monster
IF urgent_target_enemy AND num_nearby <= urgent_max_enemies THEN activate   -- veteran_stance_urgent_target
ELSE hold   -- veteran_stance_hold
```
| Preset | block_surrounded | urgent_max_enemies |
|---|---|---|
| aggressive | 7 | 3 |
| balanced | 5 | 2 |
| conservative | 4 | 1 |

Thresholds: `heuristics_veteran.lua:82-86`. There is no distance gate. The two talent rules (#38) only run while `enable_talent_aware_abilities` is on (default on); they read `context.talents` and log `talent rule <rule> (talent=, activate=)` at debug level (`heuristics_veteran.lua:23-45`). The proposed ES kill refresh (`outline_eligible_targets_visible >= 1`) is implemented as `veteran_stance_executioner_refresh` (`heuristics_veteran.lua:188-195`); it counts elites and specials within the 5m proximity scan, not outline-eligible breeds, so an ogryn elite counts even though `_can_show_outline` skips it without The Bigger They Are.... The proposed `target_kill_time_estimate` block is not implemented.

**Added in v2.0** (not in the proposed rules): `veteran_stance_ogryn_outlines_monster`.

### COOLDOWN MANAGEMENT
Aggressive: 30s is short. Use whenever elites present and a kill is achievable inside the 6s base window. The Executioner's Stance refresh changes this math: with chain-kill maintenance, a single activation can extend through 2-3 elite kills. Overwatch (`veteran_combat_ability_extra_charge`) adds a second charge at +33% cost per charge (about 40s each).

### Detection
- `has_special_rule("veteran_combat_ability_outlined_kills_extends_duration")`: Executioner's Stance present (kill refresh); `has_special_rule("veteran_combat_ability_ogryn_outlines")`; The Bigger They Are... (9s, ogryn/monster/captain outlines)
- Outline eligibility: there is no `is_outlined` keyword. The stance buff decides eligibility per breed in `_can_show_outline` (`veteran_buff_templates.lua:372-403`) and draws outlines only for a local human player, so a bot rule has to repeat the breed check (specials at any distance, human-sized elites within 50m)

---

## Voice of Command (`veteran_combat_ability_stagger_nearby_enemies`, class_tag `squad_leader`)

**Recharge:** 40s (cost 40 at 1 resource/s); 60s with the revive talent (cost +50%, radius -33%) | **Role:** AoE stagger + toughness recovery

**Note:** Shares `veteran_combat_ability` template with Executioner's Stance. Needs `class_tag == "squad_leader"` detection to branch.

### USE WHEN
- Surrounded (`num_nearby >= 4`) — 2.5s heavy stagger in 9m radius
- Toughness below 50% with enemies nearby — instant full recovery
- Toughness below 25% with any enemies — emergency
- Ally downed within about 6m (the revive talent shrinks the 9m radius by 33%, `veteran_buff_templates.lua:2490-2498`), or ally aid with enemies nearby
- Before a push through a horde or into open ground, or when a teammate is about to be hit: since 1.13 bonus toughness no longer blocks spillover, so the seventhcodex guide says to use VoC to prevent damage rather than refill toughness after it ([Squad Leader build](https://darktide.gameslantern.com/builds/9a565016-bd70-4fe0-8c82-1080bc73412e/veteran-squad-leader); [Fatshark 1.13 balance preview](https://forums.fatsharkgames.com/t/preview-upcoming-balance-changes/125587)). Support builds also hold it for a teammate about to go down ([Support Veteran VoC build](https://darktide.gameslantern.com/builds/9a7286a5-09f7-42a7-89f0-2fa8b9ee5010/support-veteran-voice-of-command))
- Toughness empty: VoC still sets the Veteran to full toughness, and Duty and Honour adds +75 bonus toughness on top for 10s (`Toughness.recover_max_toughness`; `veteran_buff_templates.lua:2307-2325`)

### DON'T USE WHEN
- No enemies within 9m — stagger hits nothing
- Full toughness, few enemies — save cooldown
- Enemies already staggered (shout doesn't re-stagger)

### PROPOSED BOT RULES
```
IF num_nearby >= 4 THEN activate
IF toughness_pct < 0.50 AND num_nearby >= 2 THEN activate
IF toughness_pct < 0.25 AND num_nearby >= 1 THEN activate
IF target_ally_needs_aid AND need_type == "knocked_down" AND ally_distance <= 6 THEN activate  -- revive radius with the talent
IF target_ally_needs_aid AND ally_distance <= 9 AND num_nearby >= 1 THEN activate
BLOCK IF toughness_pct > 0.80 AND num_nearby <= 2
```
**Confidence:** HIGH. Community consensus is "spam it." 1.11.0 raised the recharge from 30s to 40s (`veteran_3.combat_ability.cooldown`), so the tempo is slightly slower than the old guidance but the playstyle is the same.

### CURRENT BETTERBOTS RULES
`scripts/mods/BetterBots/heuristics_veteran.lua:112-169`, used for class_tag `squad_leader`:
```
IF in_hazard AND num_nearby >= 1 THEN activate   -- veteran_voc_hazard
IF ally_interacting AND num_nearby >= 1 THEN activate   -- veteran_voc_protect_interactor
IF talent veteran_combat_ability_revive_nearby_allies AND ally knocked_down:
   IF ally_distance <= 6.03 (9m * (1 - 0.33)) THEN activate   -- veteran_voc_revive_talent
   IF num_nearby == 0 THEN hold   -- veteran_voc_hold_revive_out_of_range
BLOCK IF toughness_pct > 0.80 AND num_nearby <= 2 AND no ally needs aid
   AND avg_ally_toughness_pct >= 0.50   -- veteran_voc_block_full_toughness
IF talent veteran_combat_ability_increase_and_restore_toughness_to_coherency
   AND allies_in_coherency >= 2 AND avg_ally_toughness_pct < 0.50
   AND num_nearby >= 1 THEN activate   -- veteran_voc_duty_and_honour_team
IF num_nearby >= surrounded THEN activate   -- veteran_voc_surrounded
IF toughness_pct < low_toughness AND num_nearby >= low_toughness_nearby THEN activate   -- veteran_voc_low_toughness
IF toughness_pct < critical_toughness AND num_nearby >= 1 THEN activate   -- veteran_voc_critical_toughness
IF ally needs aid (knocked_down, or any need with num_nearby >= 1)
   AND ally_distance <= ally_aid_dist THEN activate   -- veteran_voc_ally_aid
ELSE hold   -- veteran_voc_hold
```
| Preset | surrounded | low_toughness | low_toughness_nearby | critical_toughness | ally_aid_dist |
|---|---|---|---|---|---|
| aggressive | 2 | 0.65 | 1 | 0.40 | 14 |
| balanced | 3 | 0.50 | 2 | 0.25 | 9 |
| conservative | 4 | 0.35 | 3 | 0.15 | 6 |

Thresholds: `heuristics_veteran.lua:58-80`; ally check `heuristics_veteran.lua:88-96`. The proposed full-toughness block (`veteran_voc_block_full_toughness`) and revive-radius rule (`veteran_voc_revive_talent`) are implemented. The block also lets the shout through when the team's average toughness is below 0.50. The revive-talent and Duty and Honour rules (#38) only run while `enable_talent_aware_abilities` is on (default on).

**Added in v2.0** (not in the proposed rules): `veteran_voc_hold_revive_out_of_range`, `veteran_voc_duty_and_honour_team`. With the revive talent and a knocked-down ally out of reach, the bot holds only when no enemy is near; otherwise the normal rules run. VoC is in the `aoe_shout` team-stagger category (6s window, `scripts/mods/BetterBots/team_cooldown.lua:11-30`).

**Current BetterBots note:** the shipped Voice of Command + Focus Target path also cares about tag ownership, not just whether an enemy is already tagged. BetterBots allows one narrow override on an already-tagged enemy so the Veteran can still claim `enemy_over_here_veteran` and apply the Focus Target debuff instead of silently yielding the tag forever (`scripts/mods/BetterBots/ping_system.lua:123-135,244-251`). A Focus Target tag lasts 25s and only the Veteran's own `enemy_over_here_veteran` tag counts (`veteran_buff_templates.lua:3193-3485`); players re-tag monsters once stacks are full, since a tag keeps the highest stack count it was applied with (community, unverified; [Squad Leader build](https://darktide.gameslantern.com/builds/9a565016-bd70-4fe0-8c82-1080bc73412e/veteran-squad-leader)).

---

## Infiltrate (`veteran_stealth_combat_ability`, buff `veteran_invisibility`)

**Recharge:** 40s (cost 40 at 1 resource/s) | **Role:** Emergency escape / clutch revive

### USE WHEN
- Toughness critical (<15%) AND `num_nearby >= 3` — about to die
- Health low (<35%) AND `num_nearby >= 2`
- Ally downed (`target_ally_needs_aid`, `need_type == "knocked_down"`, distance < 20m, `num_nearby >= 2`)
- Overwhelmed (`num_nearby >= 7` AND `toughness_pct < 0.40`)
- Ally downed and the bot can reach them: stealth holds through the walk and the revive and breaks only when the revive finishes (`on_revive`/`on_rescue` procs, `veteran_buff_templates.lua:1115-1274`; [Steam: Veteran Talents & Mechanics 1.14.x](https://steamcommunity.com/sharedfiles/filedetails/?id=3094038976))
- Gunners or shooters close by: leaving stealth staggers and suppresses enemies within 9m (`stagger_range = in_melee_range + 1`), and players use the exit as an AoE suppress against shooters (community; [Slug Specialist](https://darktide.gameslantern.com/builds/9c05ca86-47b2-474e-b1a6-e8e9ed82646e/slug-specialist))

### DON'T USE WHEN
- No immediate danger (toughness > 60%, few enemies)
- Ally downed too far (>20m) — stealth expires en route
- Teammates already overwhelmed and bot can't resolve the situation: dumps aggro on team; enemies drop the stealthed player and retarget others (community, [Steam guide 1.14.x](https://steamcommunity.com/sharedfiles/filedetails/?id=3094038976)), so offensive users leave stealth quickly ([Slug Specialist](https://darktide.gameslantern.com/builds/9c05ca86-47b2-474e-b1a6-e8e9ed82646e/slug-specialist))

### PROPOSED BOT RULES
```
IF toughness_pct < 0.15 AND num_nearby >= 3 THEN activate (CRITICAL)
IF health_pct < 0.35 AND num_nearby >= 2 THEN activate (HIGH)
IF target_ally_needs_aid AND ally_distance < 20 AND num_nearby >= 2 THEN activate (HIGH)
IF num_nearby >= 7 AND toughness_pct < 0.40 THEN activate (MEDIUM)
DEFAULT: do not activate
```
**Confidence:** HIGH — community: "save for emergencies."

### CURRENT BETTERBOTS RULES
`scripts/mods/BetterBots/heuristics_veteran.lua:232-258`:
```
BLOCK IF num_nearby == 0   -- veteran_stealth_block_no_enemies
IF toughness_pct < critical_toughness AND num_nearby >= 2 THEN activate   -- veteran_stealth_critical_toughness
IF health_pct < low_health AND num_nearby >= 1 THEN activate   -- veteran_stealth_low_health
IF target_ally_needs_aid (any need type) AND ally_distance <= 20 AND num_nearby >= 2 THEN activate   -- veteran_stealth_ally_aid
IF num_nearby >= overwhelmed_nearby AND toughness_pct < overwhelmed_toughness THEN activate   -- veteran_stealth_overwhelmed
ELSE hold   -- veteran_stealth_hold
```
| Preset | critical_toughness | low_health | overwhelmed_nearby | overwhelmed_toughness |
|---|---|---|---|---|
| aggressive | 0.35 | 0.55 | 4 | 0.65 |
| balanced | 0.25 | 0.40 | 5 | 0.50 |
| conservative | 0.15 | 0.25 | 6 | 0.35 |

Thresholds: `heuristics_veteran.lua:211-230`. The balanced preset is looser than the proposed rules above (0.25 / 2 enemies instead of 0.15 / 3, health 0.40 / 1 instead of 0.35 / 2, overwhelmed 5 / 0.50 instead of 7 / 0.40).

---

## Grenades (BetterBots implements all three)

| Grenade | USE WHEN | DON'T USE WHEN | Confidence |
|---------|----------|----------------|------------|
| Frag | Dense horde, or clustered elite/special pressure at safe throw range. Bleed lowers the commit threshold but is not the main reason to throw it. A second Shredder on the same pack stacks bleed to 12 and raises its damage several times over (community, unverified; [Squad Leader build](https://darktide.gameslantern.com/builds/9a565016-bd70-4fe0-8c82-1080bc73412e/veteran-squad-leader)) | Few scattered enemies, or target already inside close melee range | MEDIUM |
| Krak | Elite/monster visible at safe throw range. It sticks to carapace, flak and unyielding enemies and homes only on carapace; Havoc players take it when the team lacks anti-carapace damage (community, unverified; [Steam guide 1.14.x](https://steamcommunity.com/sharedfiles/filedetails/?id=3094038976), [Steam: best Havoc 40 build](https://steamcommunity.com/app/1361210/discussions/0/805723292794114399/)) | Only chaff, or target already inside close melee range | HIGH |
| Smoke | Ranged pressure or ally-aid window. Throw it between the team and the shooters, just past the team, so shooters walk in to regain sight ([Slug Specialist](https://darktide.gameslantern.com/builds/9c05ca86-47b2-474e-b1a6-e8e9ed82646e/slug-specialist)) | Pure melee blobs (smoke does nothing against aggroed melee enemies, community; [Steam guide 1.14.x](https://steamcommunity.com/sharedfiles/filedetails/?id=3094038976)), under the team's own feet, or bad sightline denial | MEDIUM |

### CURRENT BETTERBOTS RULES
Dispatch: `scripts/mods/BetterBots/heuristics_grenade.lua:964-1041`. Every rule below is blocked when the target is closer than 4m (3m on the post-wield re-check, `heuristics_grenade.lua:138-152`). Values are for the balanced preset.
- Frag (`heuristics_grenade.lua:171-195`): `num_nearby >= 6` and challenge sum >= 2.5 (`grenade_frag_horde`; aggressive/conservative shift by -1/+1 enemies and -0.5/+0.5 challenge, one enemy fewer while an ally interacts, `:34-38,154-169`); else elites + specials >= 2, `num_nearby >= 3`, challenge >= 4.5 (4.0 with `veteran_grenade_apply_bleed`) and target at 6m or more (`grenade_frag_pressure`).
- Krak (`heuristics_grenade.lua:289-312`, `:221-287`): target must be super armor, a Bulwark, Crusher or Executioner (`HIGH_ARMOR_BREEDS`, `:74-78`), or a monster; target at 4m or more (3m / 5m for aggressive / conservative); blocked with `num_nearby >= 4` or against a dormant daemonhost.
- Smoke (`heuristics_grenade.lua:790-803,361-388`): ally needs aid and `num_nearby >= 2`; or ranged enemies >= 2 and toughness < 0.50. Presets shift toughness by ±0.10 and the ranged count by ∓1; an interacting ally lowers it by 1. No rethrow for 8s after the last charge (6s / 10s, `:68-72,742-750`). Smoke skips the melee-crowd branch the other defensive grenades share, because it only blocks the line of sight enemies need to detect a target (`minion_perception_extension.lua:529-546,804-849`).

Grenade tactics (#80, `enable_grenade_tactics`, see `docs/classes/grenade-inventory.md`): Krak is `direct_impact` (aims at the best of the bot's target slots); Frag is `aoe_lethal` (aims at the densest cluster anchor); Smoke is `aoe_control`, anchored on the enemy nearest a downed, aided or interacting ally, else on the densest shooter cluster. Frag and Smoke skip a cluster another bot has claimed (`enable_grenade_team_stagger`), and on the conservative preset they keep one charge in reserve.

---

## Implementation Notes

- VoC and Executioner's Stance share `veteran_combat_ability` template — need `class_tag` detection
- Infiltrate uses separate `veteran_stealth_combat_ability` template — can have its own branch
- Vanilla already has `_can_activate_veteran_ranger_ability` (elite/special check, no distance gate): correct for Executioner's only

## Sources

- [Executioner's Stance — GamesLantern](https://darktide.gameslantern.com/abilities/executioners-stance)
- [Voice of Command — GamesLantern](https://darktide.gameslantern.com/abilities/voice-of-command)
- [Infiltrate — GamesLantern](https://darktide.gameslantern.com/abilities/infiltrate)
- [Steam: Veteran Talents & Mechanics 1.14.x](https://steamcommunity.com/sharedfiles/filedetails/?id=3094038976)
- [Steam: How to Build Executioner's Stance](https://steamcommunity.com/app/1361210/discussions/0/4633734182370048057/)
- [Steam: Frag or Krak?](https://steamcommunity.com/app/1361210/discussions/0/3878219832281403900/)
- [Steam: State of Smoke Grenades](https://steamcommunity.com/app/1361210/discussions/0/3877095200007486037/)
- [Fatshark Forums: VoC with Duty and Honor](https://forums.fatsharkgames.com/t/veterans-voice-of-command-with-duty-and-honor-upgrade-is-overpowered-as-all-hell-and-breaks-the-game/85311)
- [Fatshark Forums: 1.13 balance preview](https://forums.fatsharkgames.com/t/preview-upcoming-balance-changes/125587)
- [GamesLantern: Veteran: Squad Leader (seventhcodex)](https://darktide.gameslantern.com/builds/9a565016-bd70-4fe0-8c82-1080bc73412e/veteran-squad-leader)
- [GamesLantern: Support Veteran Voice of Command](https://darktide.gameslantern.com/builds/9a7286a5-09f7-42a7-89f0-2fa8b9ee5010/support-veteran-voice-of-command)
- [GamesLantern: Focused Executioner (1.13)](https://darktide.gameslantern.com/builds/a2c93ebf-02c6-492a-86b6-67d3c8e27c17/focused-executioner-update-113)
- [GamesLantern: The Best Plasma Executioner](https://darktide.gameslantern.com/builds/9abe95e0-757a-4648-bf98-fc2dd1df4c43/the-best-plasma-executioner)
- [GamesLantern: H40 Heavy Las-pistol Meta Sentry](https://darktide.gameslantern.com/builds/a1938f08-56cb-470a-b89f-40528c069a61/h40-heavy-las-pistol-meta-sentry-build)
- [GamesLantern: Slug Specialist](https://darktide.gameslantern.com/builds/9c05ca86-47b2-474e-b1a6-e8e9ed82646e/slug-specialist)
- [Steam: best Havoc 40 Veteran build](https://steamcommunity.com/app/1361210/discussions/0/805723292794114399/)

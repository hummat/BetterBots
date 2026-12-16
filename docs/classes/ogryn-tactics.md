# Ogryn — Bot Tactical Heuristics

> Sources: community guides, Steam discussions, decompiled source v1.14.2 (`Darktide-Source-Code` `7c1725139`). See bottom for links.

**Shipped bot templates** (`scripts/mods/BetterBots/bot_profile_templates.lua`; build sources and bot swaps are in the comment above each entry's `talents`):
- `ogryn`: Loyal Protector with No Pain! and Go Again!, Demolition Frag (`ogryn_grenade_frag`), Heavy Hitter, Branx pickaxe and Ripper Gun Mk V. Based on the Games Lantern build "BONKtide Havoc 40 by NRGaa"; bot swap No Pushover → Batter.
- `ogryn_gunlugger`: Point-Blank Barrage (`ogryn_special_ammo` with `ogryn_special_ammo_fire_shots` and `ogryn_ranged_stance_toughness_regen`), Bombs Away! cluster box (`ogryn_box_explodes`), Leadbelcher, Bully Club and Twin-Linked Heavy Stubber. Based on "UNIVERSAL SCREEN MULCH - DotD" by Vittsul, as published.
- `ogryn_indomitable` (v2.0): Indomitable (`ogryn_longer_charge`), Big Friendly Rock (`ogryn_grenade_friend_rock`), Heavy Hitter. Based on "Speedy Stabby Rippy" by Negis.
- `ogryn_carapace` (v2.0): Loyal Protector (`ogryn_taunt_shout`), Demolition Frag, Heavy Plating (`ogryn_carapace_armor`). Based on "Hamdol's Shield Ogryn for New Havoc 40" by Hamdolsun. It keeps a pick flagged as bad for bots, because it is the only published build with that pick.

## Bull Rush / Indomitable (`ogryn_charge`)

**Cost:** 25 at 1 per second, so 25s to recharge (`talent_settings_ogryn.lua:287`, read as `resource_cost_per_charge` by `ogryn_abilities.lua:18`) | **Role:** Gap-closer, rescue, escape

### USE WHEN
- Ally being disabled (`priority_target_enemy`) and target > 4m — **#1 use case**
- Ally downed (`target_ally_needs_aid`, `need_type == "knocked_down"`, distance > 6m)
- Special at 8-18m (`opportunity_target_enemy`) — gap close
- Emergency escape: `num_nearby >= 4 AND toughness_pct < 0.20`
- Teammate in trouble: players treat the charge as a rescue tool first ([Melee Madness](https://darktide.gameslantern.com/builds/ac86ae92-d1e5-4a75-899e-52b67e0da7cc/ogryn-skullbreaker-build-melee-madness-darktide-wh40k))

### DON'T USE WHEN
- Already in melee range (<4m) — scatters enemies, wastes ability
- No target — charging into empty space
- Target is super armor without talent: the base charge stops on super armor, void shields and resistant targets (`ogryn_lunge_templates.lua:80-83`); Augmented Indomitable stops only on monsters (`:87-95`)
- Jumping or falling: the charge cannot start in the air ([kuli guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3094034467), community, unverified)
- Team is fine and no specials visible (`num_nearby <= 2 AND priority_target == nil AND opportunity_target == nil`)

### PROPOSED BOT RULES
```
IF priority_target_enemy AND target_dist > 4 THEN activate (HIGH)
IF target_ally_needs_aid AND need_type IN {knocked_down, ledge, netted, hogtied} AND ally_dist > 6 THEN activate (HIGH)
IF opportunity_target AND target_dist >= 8 AND target_dist <= 18 THEN activate (MEDIUM)  -- 18m requires ogryn_charge_increased_distance talent (base: 12m, talent: 24m)
IF num_nearby >= 4 AND toughness_pct < 0.20 THEN activate (MEDIUM)
BLOCK IF target_dist < 4
BLOCK IF target_enemy == nil
BLOCK IF num_nearby == 0 AND priority_target == nil
```
**Confidence:** HIGH — "don't charge trash" is universal.

Shipped BetterBots rules (`scripts/mods/BetterBots/heuristics_ogryn.lua:91-150`) differ from the proposal: the opportunity-target window and the escape gate come from the bot preset (aggressive / balanced / conservative: opportunity 4-28m / 6-20m / 8-15m; escape at `num_nearby >= 2/3/4` with `toughness_pct < 0.45/0.30/0.20`), and the charge is also blocked while an ally within 12m is interacting. Order:
```
BLOCK IF target_dist < 4   -- ogryn_charge_block_target_too_close
BLOCK IF ally_interacting within 12m   -- ogryn_charge_block_protecting_interactor
IF priority_target_enemy AND target_dist > 4 THEN activate   -- ogryn_charge_priority_target
IF hard ally aid (knocked_down/ledge/netted/hogtied) AND ally_dist > 6 THEN activate   -- ogryn_charge_ally_aid
IF opportunity_target AND opportunity_min_dist <= target_dist <= opportunity_max_dist THEN activate   -- ogryn_charge_opportunity_target
IF talent ogryn_longer_charge AND opportunity_target
   AND opportunity_max_dist < target_dist <= 24 THEN activate   -- ogryn_charge_longer_opportunity
IF num_nearby >= escape_nearby AND toughness_pct < escape_toughness THEN activate   -- ogryn_charge_escape
IF talent ogryn_charge_toughness AND num_nearby >= escape_nearby
   AND toughness_pct < escape_toughness + 0.20 THEN activate   -- ogryn_charge_toughness_crowd
IF talent ogryn_carapace_armor AND ogryn_carapace_armor_child stacks <= 3
   AND num_nearby >= max(escape_nearby - 1, 1)
   AND toughness_pct < escape_toughness + 0.15 THEN activate   -- ogryn_charge_carapace_stripped_escape
BLOCK IF num_nearby == 0 AND no priority target AND no ally needs aid   -- ogryn_charge_block_no_pressure
BLOCK IF no target_enemy AND no priority target   -- ogryn_charge_block_no_target
ELSE hold   -- ogryn_charge_hold
```
Talent rules (#38) run only while `enable_talent_aware_abilities` is on (default on) and log `talent rule <rule> (talent=, activate=)` at debug level. The super-armor stop and Augmented Indomitable's monster-only stop are not modelled.

**Added in v2.0** (not in the proposed rules): `ogryn_charge_longer_opportunity` (closest to the proposal's talent range note), `ogryn_charge_toughness_crowd`, `ogryn_charge_carapace_stripped_escape`.

Notes:
- Backwards movement input stops the charge early; players use this as a short crowd-control stagger ([NRGaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/complete-post-rework-ogryn-guide), community, unverified). Direct hits only stagger; the end-of-charge `ogryn_charge_impact` explosion staggers and does no damage according to the [kuli guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3094034467) (community, unverified)
- Trample stacks last 10s in source (`ogryn_buff_templates.lua:955-970`); the kuli guide's 8s is out of date

---

## Loyal Protector (`ogryn_taunt_shout`)

**Cost:** 50 at 1 per second, so 50s to recharge (`ogryn_abilities.lua:103-106`) | **Duration:** 15s taunt | **Role:** AoE taunt; with Valuable Distraction (`ogryn_taunt_damage_taken_increase`) taunted enemies take +20% damage; with No Pain! (`ogryn_taunt_restore_toughness`) the shout restores toughness

### USE WHEN
- Ally needs aid AND `num_nearby >= 2 AND toughness_pct > 0.30` — protect/revive
- High density: `num_nearby >= 4 AND toughness_pct > 0.40 AND health_pct > 0.30`
- Multiple elites threatening allies: `count_elites >= 2 AND any_ally_toughness_pct < 0.30`
- `challenge_rating_sum >= 5.0 AND num_nearby >= 3`
- Self-defense: `toughness_pct < 0.30 AND num_nearby >= 2`. The base taunt restores no toughness; with No Pain! the shout restores 10% at once, then 0.5% per second for each enemy it hit (up to 20) over 3.25s
- Just before throwing a Big Box of Hurt at an elite cluster — the +20% damage debuff amplifies the AoE
- Gunner or shooter packs: dive in and taunt them ([NRGaa Shield Spacemaker, 2026](https://darktide.gameslantern.com/builds/9e6069f8-49dd-4b32-b2f8-6bf4315f8dc6/nrgaas-shield-spacemaker-havoc-40)). Source agrees: taunted ranged users switch to melee range (`combat_range_user_behavior_extension.lua:169-172`). The kuli guide says Gunners and Reapers keep shooting (community, unverified)
- Ally grabbed by a disabler: the shout's stagger frees the ally, and it can interrupt a netter hidden in a crowd ([Ogrynomicon](https://ogrynomicon.wiki.gg/wiki/BULLGRYN), [NRGaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/complete-post-rework-ogryn-guide), community, unverified)

### DON'T USE WHEN
- Bot is alone or isolated — no allies to benefit
- Low toughness AND low health (`toughness_pct < 0.20 AND health_pct < 0.30`) — can't survive the aggro pull even with toughness refill
- Only 1-2 trash enemies (`num_nearby <= 2 AND challenge_rating_sum < 1.5`) — debuff has no meaningful target
- Against monstrosities alone: monsters get the `taunted` buff, but it only doubles the taunter's weight in their target selection (`minion_target_selection_weights.lua:5-13`, `:98-106`, `:109-118`), so the pull is weak and the boss can turn back
- Taunting and then backpedalling into the team: the taunted pack follows and swings land on allies; circle around instead ([NRGaa Shield Spacemaker, 2026](https://darktide.gameslantern.com/builds/9e6069f8-49dd-4b32-b2f8-6bf4315f8dc6/nrgaas-shield-spacemaker-havoc-40))

### PROPOSED BOT RULES
```
IF target_ally_needs_aid AND num_nearby >= 2 AND toughness_pct > 0.30 THEN activate (HIGH)
IF num_nearby >= 4 AND toughness_pct > 0.40 AND health_pct > 0.30 THEN activate (MEDIUM)
IF count_elites >= 2 AND any_ally_toughness_low THEN activate (MEDIUM)
IF toughness_pct < 0.30 AND num_nearby >= 2 THEN activate (MEDIUM)  -- self-defense
IF count_elites >= 2 AND big_box_of_hurt_ready THEN activate, then throw grenade (MEDIUM)
BLOCK IF num_nearby <= 2 AND challenge_rating_sum < 1.5
BLOCK IF toughness_pct < 0.20 AND health_pct < 0.30
```
**Confidence:** HIGH. At 50s Taunt is still an opportunity-gated tool, not an emergency-only one: holding it for a panic moment wastes most of its uses. Community top play uses it as a +20% team damage amp combo (Valuable Distraction; the [Ogrynomicon](https://ogrynomicon.wiki.gg/wiki/BULLGRYN) says +25%, source says 1.2), and No Pain! adds toughness on the shout. Go Again! (`ogryn_taunt_staggers_reduce_cooldown`, in the shipped `ogryn` template) restores 1.5% of one charge's cost (0.75 of 50) per melee or push stagger hit (`ogryn_buff_templates.lua:425-457`), so a bot landing staggering heavies gets the next cast sooner.

Shipped BetterBots rules (`scripts/mods/BetterBots/heuristics_ogryn.lua:172-246`; presets aggressive / balanced / conservative):
```
BLOCK IF toughness_pct < 0.20 AND health_pct < 0.30   -- ogryn_taunt_block_too_fragile
IF talent ogryn_taunt_restore_toughness (No Pain!) AND num_nearby >= 2
   AND toughness_pct <= 0.40 AND health_pct >= 0.30 THEN activate   -- ogryn_taunt_no_pain_toughness
BLOCK IF talent ogryn_carapace_armor AND ogryn_carapace_armor_child stacks <= 3
   AND toughness_pct < 0.50 AND no interacting ally AND no hard ally aid   -- ogryn_taunt_block_carapace_stripped
IF ally_interacting AND num_nearby >= 1 AND toughness_pct > 0.30 THEN activate   -- ogryn_taunt_protect_interactor
IF target_ally_needs_aid AND num_nearby >= 2 AND toughness_pct > 0.30 THEN activate   -- ogryn_taunt_ally_aid
IF talent ogryn_taunt_damage_taken_increase (Valuable Distraction) AND elite_count >= 2
   AND blitz is ogryn_grenade_box or ogryn_grenade_box_cluster with a charge THEN activate   -- ogryn_taunt_big_box_combo
IF num_nearby >= 2/3/4 AND toughness_pct > 0.20/0.35/0.50
   AND health_pct > 0.15/0.25/0.35 THEN activate   -- ogryn_taunt_horde_control
IF talent ogryn_taunt_damage_taken_increase (Valuable Distraction)
   AND elite_count + monster_count >= 1 AND num_nearby >= 1
   AND toughness_pct > 0.30 THEN activate   -- ogryn_taunt_distraction_priority
IF talent ogryn_taunt_staggers_reduce_cooldown (Go Again!) AND num_nearby >= horde_nearby - 1
   AND toughness and health above the horde gates THEN activate   -- ogryn_taunt_go_again_horde
IF talent ogryn_carapace_armor AND ogryn_carapace_armor_child stacks >= 8
   AND num_nearby >= horde_nearby - 1 AND toughness_pct > 0.20 THEN activate   -- ogryn_taunt_carapace_full_plates
IF challenge_rating_sum >= 3/4/5 AND num_nearby >= 2 AND toughness_pct > 0.30 THEN activate   -- ogryn_taunt_high_threat
ELSE hold   -- ogryn_taunt_hold
```
**Added in v2.0** (not in the proposed rules): `ogryn_taunt_no_pain_toughness` (closest to the proposed self-defense rule), `ogryn_taunt_block_carapace_stripped`, `ogryn_taunt_distraction_priority`, `ogryn_taunt_go_again_horde`, `ogryn_taunt_carapace_full_plates`. Talent rules (#38) need `enable_talent_aware_abilities` (default on). Heavy Plating starts at 10 child stacks and a non-blocked hit strips one, so the Ogryn taunts while its plates are intact and holds once they are stripped. The proposed `count_elites >= 2 AND big_box_of_hurt_ready` combo is implemented as `ogryn_taunt_big_box_combo` (`heuristics_ogryn.lua:211-218`). It needs Valuable Distraction, because only that talent makes the taunt apply the +20% debuff (`shout_ability.lua:150-167`, `shout_target_templates.lua:76`). The throw half: the Big Box and cluster box heuristics fire on an elite target that carries `ogryn_taunt_increased_damage_taken_buff` (`grenade_box_taunt_combo`, `grenade_box_cluster_taunt_combo`, `heuristics_grenade.lua:471-487`), still behind the 4m melee block. The blitz name and charges come from `context.grenade_ability_name` / `grenade_ability_charges` (`heuristics_context.lua:745-752`).

**Mechanics:**
- With Valuable Distraction, the taunted enemy gets `damage_taken_multiplier = 1.2` (+20% incoming damage) for 15s (`ogryn_buff_templates.lua:465-474`, applied through `special_rule_buff_enemy` in `shout_target_templates.lua:76`): applies to *all* damage sources, not just the Ogryn's
- The base shout restores no toughness: `action_shout` sets `refill_toughness = false` (`ogryn_taunt_shout.lua:78`), and `action_ogryn_shout.lua:76-78` reads only that flag. Its `toughness_replenish_percent = 1` (`:82`) is never read for the Ogryn shout. Toughness on taunt comes from No Pain! (`ogryn_buff_templates.lua:3340-3376`)
- Talents granting `damage_taken_vs_taunted` stack on top of that +20% debuff
- Cost is 50 at 1 per second (`ogryn_abilities.lua:103-106`; the talent tooltip reads the same value, `ogryn_talents.lua:106-108`). This doc used to give 30s, then 25s: `talent_settings_ogryn.lua:287` `ogryn_2.combat_ability.cooldown = 25` is Bull Rush's cost (`ogryn_abilities.lua:18`), not the taunt's
- Daemonhosts are staggered but never taunted (`shout_target_templates.lua:78-82`)

**Boss timing:**
- Against monstrosities, fire Taunt during the boss's recovery / idle phase, not mid-charge or mid-slam: the 15s debuff window aligns with the team's damage burst after the boss exits its active animation. The taunt only biases a monster's targeting (see above), so the debuff matters more than the pull
- Bots cannot reliably read boss animation state. Practical proxy: `target_is_monster AND target_velocity < 2 AND no_recent_boss_attack` (heuristic for "boss is idling"). Without a reliable proxy, default to firing Taunt when a monstrosity *first becomes attackable* — community top play also accepts this opener as second-best timing.
- The 50s recharge against a 15s taunt window means a missed opener costs a long wait. Still fire on first attackable rather than holding for the perfect moment: a late first cast also delays the second, and Go Again! shortens the wait while the bot keeps staggering enemies

---

## Point-Blank Barrage (`ogryn_gunlugger_stance`)

**Cost:** 60 at 1 per second, so 60s to recharge (`talent_settings_ogryn.lua:198`, read by `ogryn_abilities.lua:94`) | **Duration:** 12s (`talent_settings_ogryn.lua:199`) | **Role:** Ranged DPS stance

### USE WHEN
- Monster visible with no melee pressure (`urgent_target AND num_nearby <= 1 AND target_dist > 5`)
- 2+ elites/specials at range (`target_dist > 5 AND count_elites_or_specials >= 2`)
- `challenge_rating_sum >= 6.0 AND target_dist > 5 AND num_nearby <= 2`
- Fire Shots variant can also justify activation on medium-range crowd pressure, not just elite packs
- Armor Pen variant is worth spending on hard ranged targets (super armor / monster / priority ranged pressure) even when the generic CR gate is not met yet
- Toughness Regen variant can justify activation at low toughness when the bot has a ranged target and room to stand off
- Late in the stance, empty the magazine: half the ammo spent during the stance returns when it ends (`ogryn_buff_templates.lua:1894-1898`)

### DON'T USE WHEN
- In melee (`num_nearby >= 3` or `target_dist < 4`) — locked into ranged weapon
- Only trash enemies (`challenge_rating_sum < 2.0`) — 60s too expensive
- No target
- Ammo reserve empty: the stance's forced reload has nothing to load ([kuli guide](https://steamcommunity.com/sharedfiles/filedetails/?id=3094034467), community, unverified)

### PROPOSED BOT RULES
```
IF urgent_target AND num_nearby <= 1 AND target_dist > 5 THEN activate (HIGH)
IF target_enemy_type == "ranged" AND target_dist > 5 AND count_elites_or_specials >= 2 THEN activate (MEDIUM)
BLOCK IF num_nearby >= 3
BLOCK IF target_dist < 4
BLOCK IF challenge_rating_sum < 2.0
```
Build-aware rules shipped in BetterBots (`scripts/mods/BetterBots/heuristics_ogryn.lua`; thresholds per preset aggressive / balanced / conservative):
```
BLOCK IF num_nearby >= block_melee_nearby (5/4/3)
BLOCK IF target_dist < 4
IF has(ogryn_special_ammo_armor_pen) AND target_dist > 5
   AND num_nearby <= high_threat_max_enemies (3/2/1)
   AND (target_is_super_armor OR target_is_monster OR priority_target_enemy) THEN activate
IF has(ogryn_special_ammo_fire_shots) AND target_dist > 5
   AND num_nearby >= 2 AND challenge_rating_sum >= block_low_threat_cr (1.0/1.5/2.0) THEN activate
IF has(ogryn_ranged_stance_toughness_regen) AND target_dist > 5
   AND toughness_pct < 0.60 AND target_enemy_type == "ranged"
   AND challenge_rating_sum >= block_low_threat_cr THEN activate
BLOCK IF challenge_rating_sum < block_low_threat_cr
IF urgent_target AND num_nearby <= 1 AND target_dist > 5 THEN activate
IF target_enemy_type == "ranged" AND target_dist > 5 AND count_elites_or_specials >= 1 THEN activate
IF challenge_rating_sum >= high_threat_cr (3.0/4.0/5.5) AND target_dist > 5
   AND num_nearby <= high_threat_max_enemies THEN activate
```
Every Barrage build has the no-movement-penalty rule from the base talent (`ogryn_talents.lua:352-355`), so these thresholds already assume it; the removed `ogryn_special_ammo_movement` node needs no branch of its own.

**Confidence:** MEDIUM — first build-aware batch shipped; longer-horizon weapon/loadout coupling is still open.

---

## Grenades (implemented)

BetterBots holds every Ogryn grenade when the target is closer than 4m (`scripts/mods/BetterBots/heuristics_grenade.lua:138-152`). Grenade tactics (#80, `enable_grenade_tactics`, see `docs/classes/grenade-inventory.md`): Rock and Big Box are `direct_impact` (the Big Box has no explosion, only impact damage); the cluster box and Demolition Frag are `aoe_lethal` (densest cluster anchor, 5m / 6m scoring radius, skipped when another bot has claimed it, one charge kept in reserve on the conservative preset when the bot has more than one).

| Grenade | USE WHEN | Key constraint | Confidence |
|---------|----------|----------------|------------|
| B.F. Rock | BetterBots: any priority/opportunity/urgent target, elite/special/monster target, or elite/special/monster pack at ≥6m (preset ±1m); held with 4+ enemies nearby or against a dormant daemonhost. 4 charges, one regenerates every 45s (`ogryn_abilities.lua:144-154`) | Most bot-friendly blitz. That One Didn't Count refunds a charge on a miss or weakspot hit, 5s cooldown (`ogryn_buff_templates.lua:2601-2650`). Players use it to snipe Mutants and specials ([NRGaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/complete-post-rework-ogryn-guide)) | MEDIUM |
| Big Box of Hurt | BetterBots: elite+special pack (≥2) with `num_nearby >= 4`, CR ≥ 4.5 and target ≥8m; otherwise a horde of 5+ at CR ≥ 3.0 (preset-shifted) | Impact profile is stronger than a generic horde grenade, but still worse than Rock for lone picks | MEDIUM |
| Bombs Away! cluster box | BetterBots: horde only (5+ nearby, CR ≥ 3.0) | Releases 6 frag grenades on impact (`player_projectile_templates.lua:981-1003`). Players throw it at a downed teammate's feet to cover the revive ([NRGaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/complete-post-rework-ogryn-guide), community, unverified) | MEDIUM |
| Demolition Frag | BetterBots: monster at ≥6m, or 3+ elites/specials/monsters with `num_nearby >= 4`, CR ≥ 5.0 and target ≥6m | Single charge, no regen; not a generic horde grenade. Players keep it for a really bad engagement or a boss ledge push ([NRGaa guide](https://darktide.gameslantern.com/user/nrgaa/guide/complete-post-rework-ogryn-guide)) | MEDIUM |

---

## Weapon Specials

BetterBots now covers the shipped Ogryn default special actions that matter most for validation:

- `ogryn_club_p1_m1`: queues the uppercut special before a melee attack only against high-health or armored targets.
- `ogryn_club_p1_m2/m3`: folds the latrine shovel before high-health or armored targets, with heavy follow-up bias for the hardest targets.
- `ogryn_hammer_2h_*` (`special_heavy_moveset`, #33): queues `start_attack_special` and releases the special heavy through `heavy_attack_special` after 0.8s, against bosses, monsters, captains, super armor and armored elites (`melee_attack_choice.lua:487-500`).
- `ogryn_club_p2_m1/m2/m3`: queues the fist/slap special before high-health or armored targets, then paces repeat use so the bot does not replace every club swing with a hand attack.
- `ogryn_pickaxe_2h_p1_m1/m2/m3`: queues the pickaxe special before high-health or armored targets.
- `ogryn_combatblade_p1_m1/m2/m3`: queues the uppercut special before high-health or armored targets.
- `ogryn_powermaul_p1_m1/m2/m3`: activates the power maul special before high-health or armored targets.
- `ogryn_rippergun_p1_m1/m2/m3`: rewrites close-range fire into the bayonet `stab` input when the current target is inside the configured bayonet distance and worth a melee special, but target-type correction no longer keeps the bot in ranged mode against point-blank hard-armored elites just to bayonet them.
- `ogryn_thumper_p1_m2/m3` (`stock_bash`, #33): the `bash` input against elites, specials, monsters, captains, bosses and armored targets inside the ranged-bash distance (default 3m) (`ranged_special_action.lua:97-113,282-297`, log `ranged special <windup|queued|released>`).
- Slab shield (`ogryn_powermaul_slabshield_p1_*`, `slab_brace`, #33): when an elite, special, monster, captain or boss is mid-attack on the bot, it holds `special_action_hold` into the zero-stamina brace instead of a normal block and releases it with the template's stop input (`melee_attack_choice.lua:1345-1484`, logs `defense special started|ended (family=slab_brace, ...)`).
- `ogryn_heavystubber_p1_m1/m2/m3` and `ogryn_thumper_p1_m1`: rewrite close-range fire into the melee special input (`stab` for the heavy stubber, `bash` for the thumper) when the current target is inside the configured ranged-bash distance and worth a melee special; heavy stubbers can still swap back to melee when hard-armored targets are below the anti-armor ranged policy distance. Thumper-style `shotgun_grenade` weapons use the same close-range hipfire policy as shotguns, so bots stop bracing them into nearby targets.
- `ogryn_heavystubber_p2_m1/m2/m3`: deliberately ignored; the special is a flashlight toggle, not a combat action. Bot perception has no light term (only a daemonhost reacts to light), so flashlights stay off for every class.
- `ogryn_gauntlet_*`: no special support; dropped from #33.

The original families are gated by `enable_melee_improvements` or `enable_ranged_improvements`. The #33 families additionally need `enable_extended_weapon_specials` (default on), and the slab brace needs `enable_parry_specials` (default on).

---

## Sources

- [Steam: When and what to Bull Rush?](https://steamcommunity.com/app/1361210/discussions/0/3829789016663229955/)
- [Steam: Rush vs Taunt endgame](https://steamcommunity.com/app/1361210/discussions/0/4040357419297549585/)
- [Steam: Is Taunt Ogryn worth it?](https://steamcommunity.com/app/1361210/discussions/0/3878220223850988598/)
- [Steam: Ogryn Talents & Mechanics 1.14.x (kuli)](https://steamcommunity.com/sharedfiles/filedetails/?id=3094034467)
- [Complete Post-Rework Ogryn Guide — GamesLantern](https://darktide.gameslantern.com/user/nrgaa/guide/complete-post-rework-ogryn-guide)
- [Point-Blank Barrage — GamesLantern](https://darktide.gameslantern.com/abilities/point-blank-barrage)
- [Fatshark Forums: Best Ogryn Grenades](https://forums.fatsharkgames.com/t/best-ogryn-grenades/108855)
- [NRGaa's Shield Spacemaker Havoc 40, GamesLantern (updated 2026-09-28)](https://darktide.gameslantern.com/builds/9e6069f8-49dd-4b32-b2f8-6bf4315f8dc6/nrgaas-shield-spacemaker-havoc-40)
- [Ogryn Skullbreaker Build: Melee Madness, GamesLantern](https://darktide.gameslantern.com/builds/ac86ae92-d1e5-4a75-899e-52b67e0da7cc/ogryn-skullbreaker-build-melee-madness-darktide-wh40k)
- [Ogrynomicon Wiki: BULLGRYN](https://ogrynomicon.wiki.gg/wiki/BULLGRYN)
- [Patch 1.14.0 notes (ability regeneration change)](https://www.playdarktide.com/news/free-update-patch-1-14-0-out-now-sisters-novitiate-available-later-today)

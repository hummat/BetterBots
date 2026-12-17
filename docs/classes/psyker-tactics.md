# Psyker — Bot Tactical Heuristics

> Sources: community guides, Steam discussions, decompiled source checked against 1.14.2 (`Darktide-Source-Code` `7c1725139`). See bottom for links.

**Shipped bot templates** (`scripts/mods/BetterBots/bot_profile_templates_psyker.lua`; build sources and bot swaps in the comment above each entry's `talents`):
- `psyker`: Scrier's Gaze with Warp Unbound, Empowered Psionics, Smite (internal `psyker_chain_lightning`), force greatsword and electrokinetic staff. Based on "[Newcomer friendly] Unlimited Power" by IVCrusader.
- `psyker_dome`: Telekine Dome, Warp Siphon, Brain Rupture, force sword and inferno staff. Based on "Novice's Havoc 40 build: All-rounder" by krjpnovice.
- `psyker_shriek`: Venting Shriek, Warp Siphon, Brain Rupture, force greatsword and electrokinetic staff. Based on "Electro Shriek! Big Damage!" by Mizumelon.
- `psyker_assail` (v2.0): Venting Shriek (`psyker_shout_vent_warp_charge`), Assail (`psyker_grenade_throwing_knives`), Warp Siphon. Based on "Karen Mode Psyker Havoc 40" by ScottZi115.
- `psyker_voidblast` (v2.0): Telekine Shield (`psyker_combat_ability_force_field`), Brain Burst (`psyker_brain_burst_improved`), Warp Siphon. Based on "Meta Trauma/Voidblast Havoc 40" by casualfield; the scrape was incomplete (24/30 points).
- `psyker_smite` (v2.0): Scrier's Gaze, Brain Burst (`psyker_brain_burst_improved`), Empowered Psionics. Based on "EP Brain Burst Gun Psyker" by dopeslinker. It keeps a pick flagged as bad for bots, because it is the only published build with that pick.

## CRITICAL: Peril Awareness

Psyker is unique: all warp abilities share a Peril resource. **Without Peril tracking, bots WILL explode.**

**Access:** `unit_data_extension:read_component("warp_charge").current_percentage` (0.0-1.0, critical at 0.97)

### Global Peril Budget

| Peril Range | Bot Behavior |
|-------------|-------------|
| 0-30% | Free to use any warp ability. Low value for Venting Shriek. |
| 30-50% | Normal. All abilities available. Optimal Scrier's Gaze activation. |
| 50-75% | Moderate caution. Brain Burst/Chain Lightning OK if threat justifies. |
| 75-85% | Shriek-only zone (maximizes vent value). No other warp abilities. |
| 85-97% | Danger. ONLY Venting Shriek or melee. |
| 97%+ | Critical. NO warp abilities. Vent or wait. |

---

## Venting Shriek (`psyker_shout`)

**Cost / regen:** 30 at 1 per second, 30s recharge (`psyker_abilities.lua:6-17`) | **Role:** AoE stagger + Peril vent

### USE WHEN
- High Peril AND `num_nearby >= 1` — primary Peril management tool
  - base shout builds: `>= 60/75/85%` (aggressive/balanced/conservative preset)
  - `psyker_damage_based_on_warp_charge` / `psyker_warp_glass_cannon`: hold a bit longer and prefer `>= 70-95%`
  - `psyker_shout_vent_warp_charge`: hold later again so Shriek behaves like the vent valve
  - with `psyker_warpfire_on_shout`, Soulblaze stacks scale 1-6 with Peril (`psyker_buff_templates.lua:358`); the Steam guide puts 6 stacks at 83.3% and up, so a high-Peril Shriek also gets the most Soulblaze
- Surrounded (`num_nearby >= 2/3/4` by preset): AoE knockdown
- Toughness low (`< 30/20/12%` by preset) AND `num_nearby >= 1`: defensive panic
- Ally being disabled (`priority_target_enemy`) within `30/20/15m` by preset: the shout goes through objects (Steam guide)
- Aim at the densest group: stagger scales with current Peril and falls off with range inside the ~52° cone (Steam guide; source range 30m, `talent_settings_psyker.lua:163-171`)
- During the Peril explosion wind-up: Shriek is usable while exploding and prevents the self-explosion (Steam guide, community, unverified)

### DON'T USE WHEN
- No enemies nearby
- Peril < 30% AND few enemies AND toughness OK — low value
- On a lone Crusher or a boss with no horde around: hold to high Peril and turn toward a horde instead (Seinken, Games Lantern 2024, community, unverified)
- With Warp Siphon at high Souls during a boss fight: each use spends all held Souls (`psyker_buff_templates.lua:293`), trading +4% damage per Soul for 7.5% of a recharge per Soul

### PROPOSED BOT RULES
```
IF peril_pct >= dynamic_shout_threshold AND num_nearby >= 1 THEN activate
IF num_nearby >= 3 THEN activate
IF toughness_pct < 0.20 AND num_nearby >= 1 THEN activate
IF priority_target_enemy AND dist < 15 THEN activate
BLOCK IF num_nearby == 0
BLOCK IF preserve_peril_talent AND peril_pct >= base_high_peril THEN hold
BLOCK IF peril_pct < 0.30 AND num_nearby < 3 AND toughness_pct > 0.50
```
**Confidence:** HIGH

**Current BetterBots note:** the shipped Warp Siphon / warp-charge damage path is talent-aware. BetterBots raises the high-peril trigger by `+0.10` when warp-charge damage talents are present, adds another `+0.05` with `psyker_shout_vent_warp_charge`, and caps the result at `95%` so Shriek vents later instead of spending peril early.

**Current BetterBots rule** (`scripts/mods/BetterBots/heuristics_psyker.lua:125-160`; presets aggressive / balanced / conservative):
```
BLOCK IF num_nearby == 0   -- psyker_shout_block_no_enemies
IF peril_pct >= high_peril (0.60/0.75/0.85, raised by talents) THEN activate
   -- psyker_shout_high_peril_talent_aware with a preserve-peril talent, else psyker_shout_high_peril
IF num_nearby >= surrounded (2/3/4) THEN activate   -- psyker_shout_surrounded
IF toughness_pct < low_toughness (0.30/0.20/0.12) AND num_nearby >= 1 THEN activate   -- psyker_shout_low_toughness
IF priority_target_enemy AND target_dist <= priority_dist (30/20/15) THEN activate   -- psyker_shout_priority_target
IF talent psyker_discharge_damage_debuff AND elite_count + special_count >= 1
   AND num_nearby >= 2 THEN activate   -- psyker_shout_discharge_debuff
IF talent psyker_passive_souls_from_elite_kills AND souls >= max (4, 6 with psyker_increased_max_souls)
   THEN activate   -- psyker_shout_souls_full
IF preserve-peril talent AND peril_pct >= base high_peril THEN hold   -- psyker_shout_hold_preserve_peril
ELSE hold   -- psyker_shout_hold
```
The Discharge rule opens on an elite or special pack because shouted enemies take +10% damage and deal -10% for 8s. The Warp Siphon rule reads the `psyker_souls` / `psyker_souls_increased_max_stacks` stacks: at the cap further elite kills are wasted, so the bot spends the souls (each refunds 7.5% of the cooldown). Both talent rules (#38) need `enable_talent_aware_abilities` (default on). The proposed low-value block (`peril < 0.30`, few enemies, toughness OK) is not implemented.

**Added in v2.0** (not in the proposed rules): `psyker_shout_discharge_debuff`, `psyker_shout_souls_full`.

---

## Scrier's Gaze (`psyker_overcharge_stance`)

**Cost / regen:** 25 at 1 per second, 25s recharge; regen is paused while the stance buff is active (`psyker_abilities.lua:70-95`) | **Role:** Damage burst stance

### USE WHEN
- Elite/monster visible (`opportunity_target_enemy` or `urgent_target_enemy`)
- Peril between 35-85% (code target window): activation vents 50%, too low wastes vent
- `challenge_rating_sum >= 3/4/5` (aggressive/balanced/conservative): significant threat justifies stance
- Health > 25% — stance builds Peril, risky when low
- On aggressive Scrier builds (`psyker_new_mark_passive` / `psyker_overcharge_weakspot_kill_bonuses`), earlier combat windows are valid — the current bot rule lowers the threat gate by 1.0 CR and the density gate by 1 enemy
- On reduced-peril / Warp Unbound variants (`psyker_overcharge_reduced_warp_charge`, `psyker_overcharge_stance_infinite_casting`), the bot can hold stance activation deeper into the upper Peril band
- Start early in a fight and keep fighting: the stance gains 1 stack per second (+1% damage each, max 30) and kills slow the Peril build (`psyker_buff_templates.lua:1036`); the Steam guide counts about 14 stacks from 0% Peril
- Quell during the stance to stay under 100% and keep stacking; `psyker_overcharge_stance_quell_peril` allows it (IVCrusader, Games Lantern 2026)
- With Warp Unbound, spend Peril freely after the stance ends: `psyker_overcharge_stance_infinite_casting` gives 11.5s of `psychic_fortress` (`psyker_buff_templates.lua:1223`)

### DON'T USE WHEN
- Peril < 20% — wastes the 50% vent
- Peril > 90%: the code blocks above its 0.90 ceiling; the 50% vent on activation still leaves only a short window before 100% ends the stance
- No enemies — wasted duration
- Health < 25% — explosion risk

### PROPOSED BOT RULES
```
IF (opportunity_target OR urgent_target) AND peril_pct >= 0.40 AND peril_pct <= 0.85
   AND health_pct > 0.25 THEN activate
IF challenge_rating_sum >= 6.0 AND peril_pct >= 0.40 AND peril_pct <= 0.85 THEN activate
BLOCK IF peril_pct < 0.20 OR peril_pct > 0.90
BLOCK IF num_nearby == 0
BLOCK IF health_pct < 0.25
```
Build-aware follow-up now shipped in BetterBots:
```
IF has(psyker_new_mark_passive) OR has(psyker_overcharge_weakspot_kill_bonuses)
   THEN threat_cr -= 1.0 (floor 2.0), combat_density -= 1 (floor 1)
IF has(psyker_overcharge_reduced_warp_charge)
   THEN target_peril_ceiling = 0.90, block_peril_ceiling = 0.95
IF has(psyker_overcharge_stance_infinite_casting)
   THEN target_peril_ceiling = 0.95, block_peril_ceiling = 0.97
```
**Current BetterBots note:** `_can_activate_psyker_stance` (`scripts/mods/BetterBots/heuristics_psyker.lua:202-259`) blocks with no enemies, at health < 25%, or with Peril outside 0.20-0.90 (ceilings raised by the talents above). **Added in v2.0** (not in the proposed rules): with Warp Siphon souls at the cap it fires before the other triggers (`psyker_stance_souls_full`, same talent gate as the Shriek rule). It fires on `opportunity_target_enemy` / `urgent_target_enemy` or on `challenge_rating_sum >= threat_cr` while Peril is inside 0.35-0.85. When Peril reads 0, it skips the Peril window and also fires on `num_nearby >= max(2, combat_density)`.

**Vent window for peril-scaling talents** (added in v2.0; #38, `scripts/mods/BetterBots/weapon_action.lua:230-292`): vanilla vents from 50% down to 10% (`bot_behavior_tree.lua:158-176`), which keeps peril-scaled bonuses near their floor. With `psyker_damage_based_on_warp_charge`, `psyker_warp_charge_reduces_toughness_damage_taken`, `psyker_cleave_from_peril` or `psyker_warp_attacks_rending`, BetterBots raises the vent start to `peril_talent_vent_start` (50-95%, default 75%) and the stop to start - 25%. The 0.99 vent-at-critical path is untouched. Setting `enable_peril_talent_vent_window` (default on); debug log `vent held for peril talent <talent> (peril=, vent_start=, vent_stop=)`. The grenade fallback also defers a blitz while the staff is in `action_vent` / `action_force_vent` (`grenade_fallback.lua:169-194`, log `grenade deferred during active vent`): the blitz wield used to cut the vent short.

**Confidence:** MEDIUM — build-aware first batch shipped; deeper vent/casting-state logic still remains open.

---

## Telekine Shield (`psyker_force_field`)

**Cost / regen:** 40 at 1 per second for the wall (40s), 60 for the dome (60s) (`talent_settings_psyker.lua:268-270`, `psyker_abilities.lua:25-69`) | **Role:** Deployable shield (Tier 3 item-based, 100% reliability post-fix, unverified)

### USE WHEN
- Ally interacting AND (`ranged_count >= 1` OR `num_nearby >= 2`): protect the interactor
- Hard ally aid (`knocked_down`, `ledge`, `netted`, `hogtied`) or soft ally aid with `num_nearby >= 2` — protect rescue window
- `num_nearby >= 2/3/4 AND toughness_pct < 0.55/0.40/0.25` (aggressive/balanced/conservative): under pressure
- `target_enemy_type == "ranged" AND toughness_pct < 0.75/0.60/0.45`: ranged fire
- Gunner and Stalker lines: the shield blocks hitscan, Bomber grenades and Flamer direct hits, and Bombers do not throw at players inside the dome (Steam guide, community, unverified)

### DON'T USE WHEN
- No enemies and no target
- Toughness above `0.65/0.80/0.90`: not needed (the interactor and ally-aid rules fire before this check)
- Against Poxburster blasts or ground fire and gas: the shield does not stop them (Steam guide, community, unverified)
- Expecting a long hold under many Gunners: the shield breaks after 20 hits with a 0.33s damage cooldown (`talent_settings_psyker.lua:267-280`), about 6.6s under constant fire

**Current BetterBots rule** (`scripts/mods/BetterBots/heuristics_psyker.lua:282-306`; presets aggressive / balanced / conservative):
```
BLOCK IF num_nearby == 0 AND no target_enemy   -- force_field_block_no_threats
IF revive_cover_target THEN activate   -- force_field_revive_cover
IF ally_interacting AND (ranged_count >= 1 OR num_nearby >= 2) THEN activate   -- force_field_protect_interactor
IF hard ally aid, or soft ally aid with num_nearby >= 2 THEN activate   -- force_field_ally_aid
BLOCK IF toughness_pct > block_safe_toughness (0.65/0.80/0.90)   -- force_field_block_safe
IF num_nearby >= 2/3/4 AND toughness_pct < 0.55/0.40/0.25 THEN activate   -- force_field_pressure
IF target_enemy_type == "ranged" AND toughness_pct < 0.75/0.60/0.45 THEN activate   -- force_field_ranged_pressure
ELSE hold   -- force_field_hold
```
**Added in v2.0** (not in the proposed rules): `force_field_revive_cover`. `revive_cover_target` (#86, `heuristics_context.lua:910-930`) is set while the bot is heading to a knocked-down, netted, ledge or hogtied ally within 8m and has not started the interaction. `enable_revive_cover` (default on) gates it. Placement (#119, `scripts/mods/BetterBots/area_placement.lua`, `enable_team_area_placement`, default on) steers the aim each frame until the charge is spent: the dome (6m) lands on the downed ally for revive cover, else on the team centroid around the nearest human (`human_team`, or `bot_team`); the wall (13m wide) stands up to 3m from the ally or team centre toward the threat. Points are clamped to the cast's reach. A revive-cover cast holds the revive interaction for up to 2.5s (`InteractorExtension.can_interact` hook) so the shield lands first. Logs: `area placement <ability> mode=... point=... covered=... human_dist=... rule=...`, `revive cover: <ability> cast for <ally> (need=, dist=, rule=)`.

**Note:** Dome variant simpler for bots (no aiming). The wall stuns enemies that touch it and can be angled across a narrow corridor to advance on Gunners; Bursters walk through it and Trapper nets may pass (arman276, Games Lantern Havoc 40 guide 2025-12, community, unverified; the Steam guide says nets are blocked). Wall placement reaches 10m (Steam guide).

**Confidence:** LOW (implementation), HIGH (tactical use cases)

---

## Blitz (Tier 3 — implemented)

| Blitz | USE WHEN | DON'T USE WHEN | Key constraint |
|-------|----------|----------------|----------------|
| Brain Burst | Elite/special or explicit priority target at `>= 7/8/9m`; super armor at `>= 4/5/6m`; monster at `>= 7/8/9m` | `peril_pct >= 0.85`, distance `< 4/5/6m`, `num_nearby >= 4/3/2` on non-hard targets, dormant daemonhost | Up to 3s charge (`weapon_charge_templates.lua:149-161`); BetterBots fires `use_power` after 2.0s on the sticky path |
| Assail | Specials / explicit priority targets at any range; ranged pressure; crowd softening only while charge-rich (`num_nearby >= 4`, CR >= 2.0, charges >= 4/5/6) | Carapace / super armor, `peril_pct >=` warp threshold (default 0.85), low remaining shard count for crowd use | Fast burst vs horde, aimed shard vs specials |
| Chain Lightning (in-game Smite) | `num_nearby >= 3/4/5` (horde CC), or `>= 2/3/4` with an elite or special nearby; each gate is 1 lower while an ally is interacting | `peril_pct >= 0.85`, single target | Best AoE CC in game |

Community notes on the blitzes (Steam guide unless marked):
- Brain Burst targeting prefers specials > elites > monsters out to 100m, ignores Bulwark shields and keeps a 1.0 Carapace modifier, which supports the super-armor bias. Kinetic Flayer (`psyker_smite_on_hit`) does not proc on Poxbursters or Captains (community, unverified), so those still need manual casts.
- Before 1.14.2, Brain Burst could fire without waiting out its charge time; the hotfix restored the full charge and made Kinetic Resonance speed it (1.14.2 notes; `action_smite_targeting.lua` now passes `time_in_action`).
- Smite (Chain Lightning) reaches about 16m and builds about 22.5% Peril per second while channeling. It stunlocks everything except monstrosities and the Twins, releasing below 100% pushes enemies back, and it does little damage to Carapace (community, unverified).
- Assail costs 10% Peril per thrown shard and 25% per aimed shard (`weapon_charge_templates.lua:125-132`). Thrown homing weakens with distance; the aimed throw is a guaranteed hit within 50m (community, unverified). Its Carapace modifier is 0.05, which supports the super-armor block.

### Brain Burst charge mechanics (`psyker_smite`; decompiled source, `psyker_smite.lua` + `weapon_charge_templates.lua:149-167`)

The in-game Smite blitz is internal `psyker_chain_lightning`. Internal `psyker_smite` is Brain Burst, which is not a discrete-charge blitz like Assail. It is gated by the psyker's warp charge pool:

| Phase | Initial cost | Full-charge cost | Charge time |
|---|---|---|---|
| Charge (non-sticky) | 20% warp charge | +9% (`full_charge_warp_charge_percent`) | 3s |
| Lock-on / sticky | 30% warp charge | +9% | 3s |
| Fire | 25% warp charge | +10% | 0.5s |

**Full cycle minimum cost: ~64% warp charge** (non-sticky path; the sticky path BetterBots uses costs ~74%). Activating Brain Burst above ~35% Peril cannot complete a clean cycle and risks a Peril explosion.

Brain Burst does NOT chain like Chain Lightning. It is a single-target **stagger-then-kill** ability: the charge phase staggers the target via `psyker_smite_stagger`, the fire phase kills via `psyker_smite_kill`. Use it on the most threatening single target (Mauler, Bulwark, Rager) when warp charge is fresh.

**Proposed bot rule:**
```
IF warp_charge < 0.30 AND high_value_single_target_visible
   AND (target_is_carapace OR target_is_special OR target_is_elite)
   AND distance(target) < 25 THEN activate (HIGH)
BLOCK IF warp_charge >= 0.55  -- no headroom for full cycle
BLOCK IF target_is_trash_only
BLOCK IF surrounded AND distance < 5  -- vulnerable during charge
```
**Confidence:** MEDIUM. Brain Burst is implemented as `_grenade_smite` (`scripts/mods/BetterBots/heuristics_grenade.lua:585-649`) with the thresholds in the table above. The entry gate comes from the bot's own cycle cost (`SMITE_THRESHOLDS`, `:93-104`): the sticky cycle costs 0.45 (0.2 for the 2.0s lock plus 0.25 on `use_power`), so it starts only below 0.70 / 0.55 / 0.45 peril (aggressive / balanced / conservative; `grenade_smite_block_peril`). Balanced finishes below full peril; aggressive may end capped at 1.0, still below the 0.97 explosion threshold. The gate ignores the configurable warp-weapon threshold. With an empowered charge banked the peril gate is skipped, because empowered Brain Burst costs no peril. Chain Lightning's `chain_lightning_max_jumps` stat does NOT affect Brain Burst.

**Empowered Psionics** (added in v2.0, not in the proposed rules; #38, `heuristics_grenade.lua:124-147`; clauses at `:609`, `:734-735`, `:872-874`): the bot reads the `psyker_empowered_grenades_passive_visual_buff` (and `_increased`) stacks. Empowered Brain Burst skips the peril gate; empowered Assail fires on the crowd branch without the shard reserve (`grenade_assail_crowd_empowered`, an empowered throw spends no shard); empowered Chain Lightning opens one enemy earlier (`grenade_chain_lightning_empowered`, `num_nearby >= mixed_nearby - 1` and at least 2). All three need `enable_talent_aware_abilities` (default on, `heuristics_grenade.lua:131-134`), like the other talent rules.

**Grenade tactics** (#80, see `docs/classes/grenade-inventory.md`): Brain Burst and Assail are `direct_impact`; Chain Lightning is `aoe_control`. Brain Burst's `grenade_smite_block_proc_cover` is a preference at the post-wield re-check, not an abort: perception's priority slots drop the committed target during the wield, which had aborted 8 of 32 queued casts.

**Current BetterBots note:** all three Psyker blitzes are implemented. Brain Burst now has a dedicated long-charge rule instead of the generic priority-target dispatcher: it blocks at high Peril, blocks under close melee pressure on non-hard targets, and keeps its hard-target bias for super-armor / monsters. Its precision target is seeded from the bot perception priority slots rather than blindly inheriting `target_enemy`. When `psyker_smite_on_hit` is equipped, BetterBots also de-prioritizes manual Brain Burst on ordinary elite/special targets that the proc already covers, while preserving bombers, super-armor, monsters, and explicit long-range priority targets. Assail now uses that same precision-target ordering, favors the aimed shard path on specials, and only starts a crowd burst while the bot still has a substantial shard reserve; once committed, it rapidly spends that reserve unless Peril crosses the shared configurable warp peril stop line.

**Current staff note:** explicit close-range ranged-hold support exists for Purgatus (`forcestaff_p2_m1`) and Surge / electrokinetic (`forcestaff_p3_m1`). Voidblast (`forcestaff_p1_m1`) has a bot-only charged anchor on the live `action_charge` path: once the charge starts, BetterBots locks one target-root anchor plus a short flat-velocity lead and keeps that anchor through mid-charge retarget churn. It forces the charged release through `trigger_explosion` when the p1 charge path would otherwise fall back to plain `shoot_pressed`. Trauma / voidball (`forcestaff_p4_m1`) still uses the general ranged/melee logic.

**Voidblast charge cycle** (#43, `scripts/mods/BetterBots/weapon_action_voidblast.lua:251-380`; `enable_voidblast_charged_fire`, default on): vanilla queues `charge` only on a target change, so after the first blast the staff never charged again. BetterBots re-queues `charge` whenever the staff can take it (`start=forced_start`, or `rearm` while still aiming). It skips the charge with no target, while an ally needs aid, when the target is beyond the 1.5s ballistic arc, or when peril + 0.45 (worst-case cycle cost) would reach the warp-weapon threshold. In those cases it drops the aim and the staff fires its primary bolt. The aim uses the position finder's ballistic arc (speed 15, gravity 9.82), not a straight look. `trigger_explosion` is held until the charge level reaches `voidblast_min_charge` (0-100%, default 75%). Logs: `voidblast charge queued (start=, bot=, peril=)`, `voidblast charge ready`.

---

## Sources

- [Venting Shriek — GamesLantern](https://darktide.gameslantern.com/abilities/venting-shriek)
- [Scrier's Gaze — GamesLantern](https://darktide.gameslantern.com/abilities/scriers-gaze)
- [Telekine Shield — GamesLantern](https://darktide.gameslantern.com/abilities/telekine-shield)
- [Steam: [1.14.x] Psyker Talents & Mechanics (kuli, updated 2026-12-10)](https://steamcommunity.com/sharedfiles/filedetails/?id=3094028505)
- [Steam: How to Properly Play Psyker](https://steamcommunity.com/app/1361210/discussions/0/3716062978740663689/)
- [Fatshark Forums: Psyker Peril Management](https://forums.fatsharkgames.com/t/psykers-peril-management/78364)
- [TheGamer: Psyker Tips](https://www.thegamer.com/warhammer-40000-darktide-psyker-psykinetic-class-guide/)
- [Patch 1.14.0 notes](https://www.playdarktide.com/news/free-update-patch-1-14-0-out-now-sisters-novitiate-available-later-today)
- [Hotfix 1.14.2 notes](https://forums.fatsharkgames.com/t/hotfix-1-14-2-patch-notes/128826)
- [Games Lantern: [Newcomer friendly] Unlimited Power (IVCrusader, 2026)](https://darktide.gameslantern.com/builds/a14bf189-63ac-4392-a9a7-6249ed926a7f/newcomer-friendly-unlimited-power)
- [Games Lantern: In-depth Havoc 40 melee Psyker guide (arman276, 2025-12)](https://darktide.gameslantern.com/builds/a0a667cd-4d49-4f68-8cf8-2f1ee57eab29/in-depth-havoc-40-melee-psyker-guide-2-builds)
- [Games Lantern: Surge DS4 Vent Psyker (Seinken, 2024)](https://darktide.gameslantern.com/builds/9b782f2a-2bd2-49ac-abd8-0235e80bae51/surge-ds4-vent-psyker)

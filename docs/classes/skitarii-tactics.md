# Skitarii — Bot Tactical Heuristics

> Sources: decompiled source v1.14.2 (`Darktide-Source-Code` `7c1725139`). Engine paths are relative to `scripts/` in that repo; BetterBots paths start with `scripts/mods/BetterBots/`. Mechanics, inputs and coverage per ability: `docs/classes/skitarii.md`. See bottom for links.

**Shipped bot templates** (`scripts/mods/BetterBots/bot_profile_templates_cryptic.lua`; build sources and bot swaps in the comment above each entry's `talents`):
- `cryptic_discharge`: Discharge, improved servo skull, Overload (`cryptic_overload_keystone`). Based on "META Voltaic Mauler" by Wolfnacht.
- `cryptic_chordclaw`: Chordclaw, improved servo skull, Redline (`cryptic_redline`). Based on "The Alpha Primus (v5)" by Reginald.
- `cryptic_precision` (v2.0): Precision Stance, Force Field (`cryptic_grenade_ability_force_field`), Dissector (`cryptic_dissector`). Based on "The Sunfire Fusilier - Plasma Build" by Migstar117.
- `cryptic_arc_grenade`: Discharge, Arc Grenade (`cryptic_grenade_ability_arc_grenade`), Dissector. Based on "Arc Maul" by ZDO.
- `cryptic_hack`: Chordclaw, no blitz node, so the base servo-skull order (`cryptic_servo_skull_order`) and its hacking (#114) stay; Redline. Based on "Dual Claw Skitarius" by Effigy.

## Key Class Traits: Charge Banking, Companion Skull

All four combat abilities share a 3-charge pool. Each charge costs 50 resource and the resource regenerates at 1 per second, so one charge takes 50 s (`settings/talent/talent_settings_cryptic.lua:3-4`; `settings/ability/player_abilities/abilities/cryptic_abilities.lua:67-157`). Kills refill 0.02 charge, and elite or special kills refill 0.04 (`talent_settings_cryptic.lua:19-22`).

Discharge spends every available charge up to 3 in one press (`extension_systems/ability/player_unit_ability_extension.lua:1574-1599`). Its radius and effects scale with the charges spent. **Charge banking is the core decision:** fire at 3 charges unless the situation is an emergency.

Health 150 and toughness 100 (`settings/archetype/archetypes/cryptic_archetype.lua:36`; `settings/toughness/archetype_toughness_templates.lua:110-113`).

An untalented Skitarii bot (vanilla `bot_cryptic_*` ship `talents = {}`, `settings/bot_profiles/ingame_bot_profiles.lua:1242`) gets Discharge (base) plus the base servo-skull order with a shooting skull (`cryptic_archetype.lua:63-71`).

Validated in game on 2026-12-03 (`docs/classes/skitarii.md`): upgraded Discharge, Precision Stance (testing preset), Chordclaw, the flamer servo-skull order and the base order. Not yet seen in game: the inject-ally order, Arc Grenade and Force Field.

---

## Discharge (`cryptic_discharge_base`, `cryptic_discharge`)

**Cooldown:** 3 charges, 50 resource per charge at 1 per second, so 50 s per charge (`cryptic_abilities.lua:67-108`) | **Effect:** 2 s electrocution in 6/9/12 m for 1/2/3 charges (base) or 12 m always (upgraded) (`extension_systems/ability/actions/action_cryptic_discharge.lua:92-99`; `settings/damage/explosion_templates/player_explosion_templates.lua:255-269`, `:389-404`; `settings/buff/weapon_buff_templates.lua:2924-2941`) | **Role:** AoE crowd control, peel, revive cover; anti-gunner at ≥2 charges (upgraded)

The explosion itself deals no damage (`settings/damage/damage_profiles/archetypes/cryptic_damage_profile_templates.lua:551-595`). Value comes from stunning everything in range. The upgraded version adds a 30 m weapon malfunction at ≥2 charges (`action_cryptic_discharge.lua:121-123`; `player_explosion_templates.lua:270-280`) and a 15 s weapon-shock buff at 3 charges (`action_cryptic_discharge.lua:125-129`).

### USE WHEN
- 3 charges ready and a crowd is close: full radius
- Emergency at any charge count: toughness low under melee pressure, or an ally being revived or rescued nearby. The stun covers the interaction.
- Upgraded with ≥2 charges and several ranged enemies or gunner elites: the 30 m malfunction disarms them. Players report it makes shotgunners and stalkers fight in melee, sends flamers, snipers and trappers running and makes gunners cower or tinker, for 12 s (Steam guide, community, unverified)
- Monster or elite in melee range with low toughness: the stun buys disengage time. The electrocution reportedly does not stagger mutants, Poxbursters, monsters or captains (Steam guide, community, unverified), so against a lone monster the stun buys little

### DON'T USE WHEN
- No enemies nearby: the press is wasted (all charges spent)
- 1-2 charges, healthy, light pressure: wait to bank the 3-charge version
- Upgraded malfunction against gunners behind cover: the malfunction explosion is created without `ignore_cover`, so cover blocks it (`action_cryptic_discharge.lua:123`), and players report gunners behind chest-high walls keep shooting (Fatshark forum)
- Precision Stance or Chordclaw build: these templates replace Discharge, so this does not apply to them

Players with the upgraded version mostly cast at 2 charges: its radius is 12 m at any charge count, so the third charge only adds the 15 s weapon shock (`action_cryptic_discharge.lua:96-130`), and two 2-charge casts give two staggers (Fatshark forum, community). Another player opens a fight at 3 charges and then casts at 1 charge for repeated stuns (Fatshark forum, community, unverified).

### PROPOSED BOT RULES
```
BLOCK IF num_nearby == 0                                                (cryptic_discharge_block_no_enemies)
IF ally_interacting AND num_nearby >= 1               THEN activate     (cryptic_discharge_protect_interactor)
IF toughness_pct < 0.30 AND melee_count >= 2          THEN activate     (cryptic_discharge_emergency)
IF combat_ability_charges >= 3 AND num_nearby >= 4    THEN activate     (cryptic_discharge_full_crowd)
IF combat_ability_charges >= 3 AND (elite_count + monster_count) >= 1
   AND target_enemy_distance <= 6                     THEN activate     (cryptic_discharge_full_elite)
-- upgraded only:
IF template == cryptic_discharge AND combat_ability_charges >= 2
   AND ranged_count >= 3                              THEN activate     (cryptic_discharge_malfunction_ranged)
ELSE hold                                                               (cryptic_discharge_hold)
```
Radius checks use the base 1-charge radius of 6 m (`player_explosion_templates.lua:255-269`) for the elite trigger. Category `enable_shouts`, team-cooldown class `aoe_shout`, revive-defensive: yes.

### CURRENT BETTERBOTS RULES
Implemented as above in `scripts/mods/BetterBots/heuristics_skitarii.lua:166-218` (shared `_discharge`, `upgraded` only for `cryptic_discharge`), plus three keystone rules after the malfunction rule:
```
IF num_nearby >= 2 AND overload completes with min(charges, 3) spent        (cryptic_discharge_overload_trigger)
IF charges >= 2 AND num_nearby >= 2 AND dissector stacks <= max / 2        (cryptic_discharge_dissector_restore)
IF num_nearby >= 2 AND redline charges at max                              (cryptic_discharge_redline_capped)
```
`context.combat_ability_charges` comes from `remaining_ability_charges("combat_ability")` (`heuristics_context.lua:625-630`). Balanced thresholds: emergency toughness < 0.30 with ≥2 melee, full crowd ≥4 nearby at 3 charges, elite/monster within 6 m at 3 charges, malfunction at ≥2 charges with ≥3 ranged. Testing fires the banking rules at 1 charge; conservative raises every bar except `full_charges`, which stays 3, and also needs 3 charges for the malfunction (`heuristics_skitarii.lua:16-55`). Category `enable_shouts`, team cooldown `aoe_shout`, revive-defensive (`combat_ability_identity.lua`, `team_cooldown.lua`).

**Added in v2.0** (not in the proposed rules): the three keystone rules above.

**Keystone rules (#38, `heuristics_skitarii.lua:84-164`, shared by Discharge, Precision Stance and Chordclaw; all need `enable_talent_aware_abilities`):**
- Overload (`cryptic_overload_keystone_abilities`): every combat charge spent adds 5 stacks, and 30 stacks fire the keystone's coherency buff and explosion. The rule fires when `cryptic_overload_keystone_stack` + 5 × charges spent reaches 30 with 1+ ally in coherency.
- Dissector (`cryptic_dissector_ability_stacks`): any combat ability use refills the stacks, which drop on damage taken. The rule fires at half the max or lower (`cryptic_dissector_stack`, max 6, 8 with `cryptic_dissector_max_stacks`).
- Redline (`cryptic_redline`): it adds a combat charge, and at the cap the ability stops regenerating, so the rule spends a charge when `combat_ability_charges` is at max.
- Stepped keystone buffs carry `stack_offset = -1`, so stacks are read as `current_stacks - 1`, as the engine does.

**Confidence:** MEDIUM (banking rule derived from charge scaling; thresholds untested)

---

## Precision Stance (`cryptic_precision_stance`)

**Cost:** 0.25 charge on activation, 0.1 charge/s, 0.01 charge per shot; charge regen is net 0 while active (`talent_settings_cryptic.lua:98-132`; `cryptic_abilities.lua:118-119`, `:131`; `settings/buff/archetype_buff_templates/cryptic_buff_templates.lua:485-513`) | **Effect:** spread -0.9, recoil -0.6, auto-aim keyword (`cryptic_buff_templates.lua:359-377`) | **Role:** sustained ranged DPS

Toggle semantics: a second press cancels it (`extension_systems/ability/actions/action_cryptic_precision_stance_toggle.lua:34-44`). It auto-wields `slot_secondary` (`:50-58`). It ends on any switch away from `slot_secondary` or at 0 charge (`cryptic_buff_templates.lua:515-523`).

### USE WHEN
- Ranged target (`target_enemy_type == "ranged"`), especially elites or specials at range
- Several ranged enemies and little melee pressure. Players use it to take apart a pack of gunners or snipers, then turn it off for the melee that follows (Steam discussion, community)
- Toughness OK (with `..._toughness_suppression` it also clears suppression and regens 0.1 toughness/s, `talent_settings_cryptic.lua:107-109`)

### DON'T USE WHEN
- **Stance already active**: re-pressing turns it off
- Melee pressure (`melee_count >= 3` within melee range): the bot will switch to melee and end the stance, wasting the 0.25 activation
- Secondary weapon out of ammo [INFERENCE: no ammo check in the buff; reloading pauses drain, `cryptic_buff_templates.lua:499-513`]
- No enemies nearby

Players switch the stance off once the ranged pack is down to stop the 0.1 charge/s drain (Steam discussion, community). BetterBots does the same with an idle toggle-off (below).

### PROPOSED BOT RULES
```
BLOCK IF combat_ability_active                                          (cryptic_precision_stance_block_active)
BLOCK IF num_nearby == 0                                                (cryptic_precision_stance_block_no_enemies)
BLOCK IF melee_count >= 3                                               (cryptic_precision_stance_block_melee_pressure)
IF target_enemy_type == "ranged" AND (target_is_elite_special OR ranged_count >= 2)
                                                      THEN activate     (cryptic_precision_stance_ranged_priority)
IF ranged_count >= 4                                  THEN activate     (cryptic_precision_stance_ranged_density)
ELSE hold                                                               (cryptic_precision_stance_hold)
WHILE ACTIVE: prefer slot_secondary in target-type choice unless melee_count >= 3
```
Category `enable_stances`; team cooldown: none.

### CURRENT BETTERBOTS RULES
- **Active guard (bug fix, unconditional):** `ability_queue.lua:330-385` skips the queue while `combat_ability.active`, logged `stance_active:<template>:<unit>`. The heuristic blocks it too (`cryptic_precision_stance_block_active`, fed by `heuristics_context.lua:619-623`).
- **Idle toggle-off (added in v2.0, not in the proposed rules; #38, unconditional, no setting):** while the stance is active and the fight is over (no `target_enemy`, `num_nearby == 0` and no aggroed ranged enemy within 30m, `ability_queue.lua:57-71`) for 3s, the queue re-presses `stance_pressed` once. The re-press only clears the stance and returns before `ActionAbilityBase.start`, so it costs nothing; 3s idle spends 0.3 charge. The next try is pushed back 1.5s so a second press does not toggle it straight back on. Log `stance_toggle_off_idle:<bot>` "precision stance toggled off after N.Ns idle (no target, no enemies within 30m)".
- **Heuristic:** `heuristics_skitarii.lua:220-251`. The no-enemies block passes with a live `target_enemy`, since gunners shoot from beyond the 5m proximity radius. The ranged count is the larger of `ranged_count` (aggroed within 5m) and `count_ranged_enemies(30)` (aggroed ranged minions within 30m). Balanced thresholds: block at ≥3 melee, priority at ≥2 ranged (or an elite/special) with a ranged target, density at ≥4 ranged (`:57-62`). **Added in v2.0** (not in the proposed rules): a ranged target with Dissector at half stacks or lower fires `cryptic_precision_stance_dissector_restore`.
- **Slot retention:** `target_type_hysteresis.lua:867-924` holds `target_enemy_type = "ranged"` while the stance runs, unless the target is inside the immediate-melee-pressure distance (2.5 m by default). The check uses that distance rather than `melee_count >= 3`. It runs even with hysteresis off, gated on `enable_stances`.

**Confidence:** MEDIUM

---

## Chordclaw (`cryptic_chordclaw`)

**Cost:** 1 charge per use, 3 charges, 50 resource per charge at 1 per second, so 50 s per charge (`cryptic_abilities.lua:133-157`) | **Effect:** claw attack in place (big stab / chained stab / swipe by talent); 10 s buff with +0.3 melee damage, rending ×0.5, stun immunity (`settings/equipment/weapon_templates/combat_abilities/cryptic_transonic_claw.lua:553-581`; `cryptic_buff_templates.lua:875-938`) | **Role:** melee burst against elites and monsters

No Skitarii talent grants `allow_dash`, so the claw does not lunge (`settings/equipment/weapon_action_handler_data.lua:713-722`): the target must already be in melee reach. With `..._consecutive_bonus` each use adds +0.2 claw damage for 5 s, up to 3 stacks (`talent_settings_cryptic.lua:158-162`). With `..._capacitance_restoration` a claw kill restores 0.25 charge (`:154-157`).

A tap (instant path) uses the talent's attack, while a hold (charge path, `lunge_aim_end`) always does the big stab (`cryptic_transonic_claw.lua:553-581`, `:1028-1039`). Players use the big stab on a single Crusher and the horizontal swipe when several enemies need staggering (Games Lantern build; GameRant). For BetterBots, the `chordclaw_charge` profile always gives the big stab and `chordclaw_instant` gives the talent's attack.

### USE WHEN
- Elite, special or monster as target within melee reach (≤3 m [INFERENCE: claw attack reach not measured])
- Toughness low in melee: stun immunity for 10 s (`cryptic_buff_templates.lua:875-888`)
- Chain uses within 5 s when the consecutive-bonus talent is present

### DON'T USE WHEN
- Target out of melee reach: no dash closes the gap
- Only trash nearby and charges < 2
- Ally interaction to protect: Chordclaw provides no AoE cover
- Carrying a luggable: the claw drops it (`extension_systems/ability/actions/action_cryptic_chordclaw.lua:23-45`)
- Shielded target (Bulwark): the big stab's sticky hit cannot stick to shields (Steam guide, community, unverified)

### PROPOSED BOT RULES
```
BLOCK IF target_enemy == nil OR target_enemy_distance > 3               (cryptic_chordclaw_block_out_of_reach)
IF (target_is_elite_special OR target_is_monster)     THEN activate     (cryptic_chordclaw_priority_target)
IF toughness_pct < 0.35 AND melee_count >= 3          THEN activate     (cryptic_chordclaw_emergency)
IF has_talent(cryptic_chordclaw_consecutive_bonus)
   AND current_stacks(cryptic_chordclaw_consecutive_bonus) > 0
   AND melee_count >= 2                               THEN activate     (cryptic_chordclaw_chain)
ELSE hold                                                               (cryptic_chordclaw_hold)
```
Path: item sequence `wield` (raw `combat_ability_pressed`) → `instant_ability_use` (fallback `lunge_aim_end` once `action_lunge_aim` is running). The weapon then auto-chains to `attack_chain_end` → `unwield_to_previous` (`cryptic_transonic_claw.lua:331-370`, `:457-511`, `:639-642`). Setting `enable_chordclaw` (default `true`).

### CURRENT BETTERBOTS RULES
- **Routing:** `combat_ability_identity.lua:76-80` lists `cryptic_chordclaw` in `ITEM_DRIVEN_TEMPLATES`. `ability_queue.lua:113-118` and `item_fallback.lua:494` send it down the item path despite its template.
- **Profiles:** `item_profiles.lua:90-111`, `:152`. `chordclaw_instant` queues `instant_ability_use` straight after the wield. `chordclaw_charge` queues `lunge_aim_end` 0.25 s later; the rotation switches to it after a 1.5 s charge-confirm timeout. Both queue `unwield_to_previous` only if the claw is still out after 2 s, which covers a claw stuck in `action_lunge_aim`.
- **Weapon-switch lock:** the sequence lock (`item_profiles.lua:19-23`) holds until the charge event confirms the strike. There is no active-ability lock: `combat_ability.active` stays set until the claw leaves its slot (`cryptic_buff_templates.lua:923-937`), so that lock would block the claw's own unwield. The claw attack actions are `uninterruptible`.
- **Heuristic:** `heuristics_skitarii.lua:253-284` with a 3 m reach (`:66-71`). The chain rule (`:264-272`) also needs `enable_talent_aware_abilities` (default on), like the keystone rules. **Added in v2.0** (not in the proposed rules): after the chain rule come `cryptic_chordclaw_overload_trigger` (one charge completes Overload), `cryptic_chordclaw_dissector_restore` and `cryptic_chordclaw_redline_capped` (both need 1+ melee enemy); see the Discharge keystone rules.

**Confidence:** LOW (claw reach unmeasured; the input path was validated in game on 2026-12-03)

---

## Servo-skull order, base (`cryptic_servo_skull_order_base`)

**Cooldown:** 1 charge, 16 resource at 1 per second, so 16 s; regen is paused while the skull is buffed (`cryptic_abilities.lua:33-66`) | **Effect:** skull fires twice as often (shoot cooldown ×0.5) with +25% damage for 8 s (`talent_settings_cryptic.lua:50-59`; `cryptic_buff_templates.lua:1057-1069`) | **Role:** cheap, frequent DPS boost

### USE WHEN
- Skull alive (`context.companion_unit ~= nil`) and enemies engaged (`num_nearby >= 2`, or an elite, special or monster target)

### DON'T USE WHEN
- No live skull: the charge is spent for only a player dummy buff (`utilities/companion/companion_servo_skull_ability.lua:18-37`) [INFERENCE]
- No enemies

### PROPOSED BOT RULES
```
BLOCK IF companion_unit == nil                                          (cryptic_servo_skull_order_block_no_skull)
BLOCK IF num_nearby == 0                                                (cryptic_servo_skull_order_block_no_enemies)
IF num_nearby >= 2 OR target_is_elite_special OR target_is_monster
                                                      THEN activate     (cryptic_servo_skull_order_engaged)
ELSE hold                                                               (cryptic_servo_skull_order_hold)
```
Grenade component profile `aim_pressed` (no release). Setting `enable_servo_skull_order` (default `true`), nested under `enable_grenades`.

### CURRENT BETTERBOTS RULES
Implemented as proposed in `_grenade_cryptic_servo_skull_order` (`scripts/mods/BetterBots/heuristics_grenade.lua:919-942`). The monster signal goes through `_is_monster_signal_allowed`, so a dormant daemonhost target does not count. **Added in v2.0** (not in the proposed rules): `BLOCK IF companion_hacking (cryptic_servo_skull_order_block_hacking)`, after the no-skull block. While the skull hacks a device, its behavior tree runs `hack_decode` ahead of the shoot branch, so the fire-rate buff would be wasted and the order holds. Profile `grenade_profiles.lua:79-82`; the fallback queues one `aim_pressed` on `grenade_ability_action` and completes on the charge event. `context.companion_unit` is the live hacking skull: a base-order build spawns only that skull (`spawn_companions_from_talent.lua:14-19`). Known limit: the shared pre-flight still needs an aim target with line of sight before queuing.

**Confidence:** MEDIUM

---

## Servo-skull order, full (`cryptic_servo_skull_order`: flamethrower / inject ally)

Needs a ground-position or ally target through the target finder (`settings/ability/ability_templates/cryptic_servo_skull_order.lua:58-95`; `companion_servo_skull_ability.lua:266-292`). Both bot templates that take it reach it through `cryptic_servo_skull_inject_ally`: `cryptic_discharge` gets the inject skull only, `cryptic_chordclaw` also takes `cryptic_flamethrower` and gets both.

**Engine limits:** the inject validator accepts only an ally that is knocked down, netted or hogtied, not ledge hanging and not already being assisted (`companion_servo_skull_ability.lua:328-389`; `player_unit_status.lua:34-39`). A standing ally with low toughness or health is rejected, so bots do not target one. The ally must be within 25 m (`companion_servo_skull_settings.lua:21`). The flamer ground position comes from a 5-step ballistic cast off the first-person rotation (`multi_targeting_action_module.lua:52-61`), which reaches about 12 m on flat ground. When both skulls are present the engine tries the inject first, and an ally target turns the ground position off (`companion_servo_skull_ability.lua:39-79`).

Players treat the inject as a safe remote revive: the skull reportedly injects after about 1 s and the ally takes no damage during the 1.5 s assist (Steam guide, community, unverified). That supports trying the inject before the flamer.

### CURRENT BETTERBOTS RULES
```
INJECT IF a side ally within 25 m passes the engine inject validator     -> nearest ally
                                                                          (press:inject_ally, "ally_disabled")
ELSE FLAMER (cryptic_flamethrower only)
  HOLD IF the flamer skull is not alive and following                     (flamer_skull_unavailable)
  HOLD IF the inject skull is free and charges < 2                        (flamer_reserve_for_inject)
  HOLD IF target is a dormant daemonhost or near one                      (dormant_daemonhost)
  FIRE IF num_nearby >= 5 / target_is_elite_special / target_is_monster   (horde / elite_special / monster)
  HOLD IF target flat distance < 3 m or > 11 m, or no LOS                 (too_close / out_of_reach / no_los)
ELSE hold                                                                 (low_value / no_disabled_ally)
```
Driven by `servo_skull_order.lua`, not the grenade fallback, which holds this template with `cryptic_servo_skull_order_dedicated_path` (`heuristics_grenade.lua:944-946`). The module queues `aim_pressed` on `grenade_ability_action`. For an inject, the smart-targeting hook seeds the ally into `targeting_data.unit`; for the flamer, the module sets the bot's aim rotation to the pitch whose stepped cast lands on the enemy's feet. `aim_released` goes out only once the engine confirms the target (`action_module_ability_target_finder.target_unit_1` is the ally, or `action_module_position_finder.position` lands within 2.5 m of the enemy) and the hold has lasted 0.15 s (engine minimum 0.1 s); otherwise `block_cancel` after 1 s. Completion waits for the `consume_ability_usage_cost` charge event. Setting: `enable_servo_skull_order`, which also gates the base order.

**Confidence:** MEDIUM. The flamer order ran in game on 2026-12-03 (1 and 4 orders consumed); the inject order has not been seen in game yet. The flamer triggers mirror the arc grenade's horde and elite triggers.

---

## Servo-skull order, inactive (`cryptic_servo_skull_order_base_inactive`)

A passive: 0 charges, no template (`cryptic_abilities.lua:196-198`). `can_use_ability` still passes at 0 max charges (`player_unit_ability_extension.lua:650-652`), so BetterBots holds it explicitly: `HOLD always (cryptic_servo_skull_order_inactive_passive)` (`heuristics_grenade.lua:952-954`).

---

## Servo-skull hacking (#114, `servo_skull_hack.lua`)

The base servo-skull talent spawns the hacking skull (special rule `cryptic_servo_skull_hack`). A double tag by the skull's owner on a `decoding` device resolves to `hacking_over_here_companion`, which sends the skull to run the decode minigame automatically. Bots place that tag themselves: `set_contextual_unit_tag` on the device, or, when a human has single-tagged it (`hacking_over_here`), `trigger_tag_interaction` on that tag, which replaces it (a device holds one tag). Hacking costs 0 charges, so it never competes with the base order.

- **Device choice:** every 0.5s, among devices placed, stalled and with no minigame running, a human-tagged device first, else the nearest within 25m. The engine validator (charges, skull alive and following, device interactable) must pass.
- **Holds** (log `servo-skull hack held on <device> (<reason>)`): `claimed_tag` (a companion hack tag already sits on it), `claimed_skull` (another player's skull targets it), `human_decoding` (a human is at it), `engine_rejects`.
- **Lifecycle logs:** `servo-skull hack ordered on <device> (source=human_tag|autonomous, dist=)`, `servo-skull hack started on <device>`, `servo-skull hack tag on <device> never started` (after the 10s tag lifetime; retry after 2s), `servo-skull hack ended on <device> (decode_finished|decode_resumed|device_still_stalled|device_gone)`.
- **Gating:** `enable_servo_skull_hack` (default on), host single-player only, and a live hacking skull (needs the base talent `cryptic_servo_skull_order`).

---

## Force Field (`cryptic_force_field`)

Grenade tactics family `self_cast` (#80): the shield casts on the bot, no aim point.

**Cooldown:** 3 charges (+1 with talent), 75 resource per charge at 1 per second, so 75 s per charge; grenade pickups do not refill it, since the talent lacks `hack_to_allow_grenades` (`cryptic_abilities.lua:158-181`; `talent_settings_cryptic.lua:164-184`; `settings/ability/archetype_talents/talents/cryptic_talents.lua:819-826`) | **Duration:** 8 s, 12 s with talent | **Effect:** personal shield, suppression immunity, counts as dodge vs ranged; radius-5 explosion on start and end (`cryptic_buff_templates.lua:1244-1294`; `extension_systems/ability/actions/action_activate_force_shield.lua:49-141`) | **Role:** defensive vs ranged fire and suppression

### USE WHEN
- `ranged_count >= 3` or toughness < 0.5 under ranged fire
- Ally interaction nearby while being shot (revive cover via start explosion stagger [INFERENCE: explosion damage profile `force_field_explosion_damage` not analysed]). Players call it a rechargeable panic button for reviving a downed teammate among Ragers and a horde (Steam discussion, community)
- 5+ enemies close: the start explosion clears space

### DON'T USE WHEN
- Shield already up (charge spent at start; buff active)
- Pure melee trash at full toughness

### PROPOSED BOT RULES
```
BLOCK IF num_nearby == 0                                                (cryptic_force_field_block_no_enemies)
BLOCK IF seconds_since_last_grenade_charge < 8 (12 with talent)        (cryptic_force_field_block_active)
IF ranged_count >= 3                                  THEN activate     (cryptic_force_field_ranged_pressure)
IF toughness_pct < 0.40 AND num_nearby >= 3           THEN activate     (cryptic_force_field_low_toughness)
IF ally_interacting AND num_nearby >= 2               THEN activate     (cryptic_force_field_protect_interactor)
ELSE hold                                                               (cryptic_force_field_hold)
```
Grenade component profile `aim_pressed`; setting `enable_grenades`.

### CURRENT BETTERBOTS RULES
Implemented as proposed in `_grenade_cryptic_force_field` (`heuristics_grenade.lua:886-917`). The charge is spent when the shield starts, so "shield already up" is the time since the last grenade charge against the 8 s duration (12 s with `cryptic_force_field_duration_increase`), not a buff read. Profile `grenade_profiles.lua:75-78`, one `aim_pressed` on `grenade_ability_action`. The shared pre-flight still needs an aim target with line of sight before queuing.

**Confidence:** MEDIUM

---

## Arc Grenade (`arc_grenade`)

**Charges:** 3, no cooldown, refilled by grenade pickups (`cryptic_abilities.lua:182-193`; `talent_settings_cryptic.lua:185-193`) | **Effect:** radius-10 explosion, chain lightning to 4 targets (+2 with talent) (`settings/damage/explosion_templates/player_grenade_explosion_templates.lua:484-512`) | **Role:** horde clear, elite stagger

### USE WHEN
- Horde: 6+ enemies clustered around the target
- Elite group: 2+ elites close by. The arcs go first to Crushers, armored hounds, Ragers and Maulers, then to other elites (`player_grenade_explosion_templates.lua:545-557`), and players use the grenade mainly to soften a Crusher squad (Steam discussion, community)

### DON'T USE WHEN
- Single trash target
- Last charge and no elites

### PROPOSED BOT RULES
```
BLOCK IF num_nearby == 0                                                (arc_grenade_block_no_enemies)
IF num_nearby >= 6                                    THEN throw        (arc_grenade_horde)
IF elite_count >= 2                                   THEN throw        (arc_grenade_elites)
ELSE hold                                                               (arc_grenade_hold)
```
`_grenade_horde` (`scripts/mods/BetterBots/heuristics_grenade.lua:154-169`) via `GRENADE_HEURISTICS`. Profile `DEFAULT_THROW_DELAY_S`; setting `enable_grenades`.

### CURRENT BETTERBOTS RULES
Implemented in `_grenade_arc` (`heuristics_grenade.lua:863-884`). The horde rule follows the grenade preset offsets and is blocked when the target is under 4 m (`arc_grenade_block_melee_range`), and so is the elite rule. `elite_count` counts aggroed elites within 5 m of the bot, not near the target. Profile `grenade_profiles.lua:70`, standard `aim_hold` → `aim_released` throw. Grenade tactics family `aoe_lethal` (#80): aims at the densest cluster anchor (5m scoring radius), skips a cluster another bot has claimed, and keeps one charge in reserve on the conservative preset.

**Confidence:** HIGH (standard generator grenade)

---

## Companion tag

`companion_tag.lua` places the Arbites `enemy_companion_target` order only for archetype `adamant` (`scripts/mods/BetterBots/companion_tag.lua:25`, `:106-125`; unconditional bug fix). A Skitarii bot with a live skull skips it with the debug key `companion_tag:wrong_archetype:<unit>`, and `ping_system.lua` asks the same `commands_companion` check, so that bot normal-pings instead of deferring to a tag that never fires. A Skitarii skull tag (`servo_skull_enemy_companion_target`, `settings/smart_tag/double_tag/cryptic_double_tag_settings.lua:4-38`) costs 0.25 combat charge with improved tagging (`companion_servo_skull_ability.lua:492-571`; `talent_settings_cryptic.lua:60-65`). Opt-in `enable_servo_skull_tag` (default off, needs `enable_pinging`): a Skitarii bot with a live hacking skull double-tags elites, specials and monsters so the skull shoots them. The shooting validator refuses the tag below 0.25 combat charge. Log `bot <bot> servo-skull-tagged <enemy> (reason:, skull_on_target=, improved_tagging=)`.

## Proposed settings

| Key | Type | Default | Gates |
|---|---|---|---|
| `enable_shouts` (existing) | checkbox | true | `cryptic_discharge_base`, `cryptic_discharge` |
| `enable_stances` (existing) | checkbox | true | `cryptic_precision_stance` |
| `enable_chordclaw` (new) | checkbox | true | Chordclaw item path |
| `enable_servo_skull_order` (new) | checkbox | true | Base servo-skull order (also needs `enable_grenades`) |
| `enable_servo_skull_hack` | checkbox | true | Servo-skull hacking of decoding devices |
| `enable_servo_skull_tag` | checkbox | false | Skull enemy tags (needs `enable_pinging`) |
| `enable_grenades` (existing) | checkbox | true | `cryptic_force_field`, `arc_grenade` |

## Sources

- `docs/classes/skitarii.md` (all engine file:line references)
- Decompiled source, `Darktide-Source-Code` `7c1725139`: `settings/talent/talent_settings_cryptic.lua`, `settings/buff/archetype_buff_templates/cryptic_buff_templates.lua`, `settings/ability/player_abilities/abilities/cryptic_abilities.lua`, `extension_systems/ability/actions/action_cryptic_*.lua`
- Steam guide "[1.14.x] Skitarius Talents & Mechanics" (kuli): https://steamcommunity.com/sharedfiles/filedetails/?id=3674757853
- Fatshark forum, "Skitarii question: what's the optimal number of charges to use voltaic emitter?" (2026-10-16): https://forums.fatsharkgames.com/t/skitarii-question-what-s-the-optimal-number-of-charges-to-use-voltaic-emitter/126721
- Steam discussion, "The more I play skitarii the more I am hating it" (Advanced Combat Doctrines use): https://steamcommunity.com/app/1361210/discussions/0/580550781202089332/
- Steam discussion, "Integrated Refraction Emitter change: New use case ideas?": https://steamcommunity.com/app/1361210/discussions/0/589560607314877148/
- Steam discussion, "Every single issue with Skitarii" (arc grenades): https://steamcommunity.com/app/1361210/discussions/0/565912359496956949/
- Games Lantern, "A great frontline Skitarii build with a focus on Chordclaw and Capacitance": https://darktide.gameslantern.com/builds/a2553bdd-454f-424f-9ae3-d532aa1ba8ad/a-great-frontline-skitarii-build-with-a-focus-on-chordclaw-and-capacitance
- GameRant, "Best Chordclaw Skitarii Build in Darktide" (2026-06-25): https://gamerant.com/wh40k-darktide-best-skitarii-build-melee-chordclaw/

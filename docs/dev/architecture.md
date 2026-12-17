# Architecture

## Scope

This mod targets bot ability activation in three paths:

1. Template-based abilities (`combat_ability_action.template_name ~= "none"`).
2. Item-based abilities (`combat_ability_action.template_name == "none"` with an equipped combat-ability item, plus template-bearing item abilities listed in `combat_ability_identity.lua` `ITEM_DRIVEN_TEMPLATES`: the Skitarii Chordclaw's `cryptic_chordclaw` template only spends its charge from the claw's weapon action, so it takes the item path).
3. Grenade/blitz abilities (equipped grenade-ability items driven through explicit input sequences).

## Vanilla bot ability flow

1. `bot_behavior_tree.lua` runs `activate_combat_ability`, but `behavior_trees.lua` replaces the bot tree root with the generated `BtBotSelectorNode` (`bt_bot_selector_node.lua`).
2. That generated selector inlines the `can_activate_ability` whitelist: only `veteran_combat_ability` (and the non-existent template name `zealot_relic`) can pass. Patching `bt_bot_conditions.can_activate_ability` has no effect on it.
3. `BtBotActivateAbilityAction` queues bot input for ability templates only. Vanilla Veteran metadata names `stance_pressed`, which is not a start input of the Veteran actions, so the whitelisted branch does not fire either.
4. If `combat_ability_action.template_name == "none"`, vanilla exits early.

## Mod behavior

`scripts/mods/BetterBots/BetterBots.lua` coordinates hook registration and runtime lifecycle; `bootstrap.lua` loads modules, initializes dependencies, and wires cross-module references.

1. Injects missing `ability_meta_data` for Tier 2 templates (via `meta_data.lua`, installed through `mod:hook_require_now` on `AbilityTemplates`). The generated selector cannot pass these templates, so injection only feeds `ability_queue.lua`.
2. Keeps mod-owned metadata for `veteran_*` templates with bot-valid inputs; `MetaData.resolve()` returns it and the engine template stays vanilla, so the generated BT branch keeps its invalid input and never fires.
3. Does not replace `can_activate_ability`: every combat ability activates through `ability_queue.lua`, which owns all gates (interaction, suppression, category settings, input validity, heuristics, team cooldown, charge-nav validation, engagement leash).
4. Drives activation from `BotBehaviorExtension:update` (via `update_dispatcher.lua` coordinating `ability_queue.lua` for Tier 1/2 and `grenade_fallback.lua` for grenade/blitz paths):
   - per-frame order is stable: perf sync → session-start event → ability queue → grenade fallback → servo-skull order → servo-skull hack → pocketable pickup → ping/companion updates → event-log flush → snapshot emit
   - template fallback: queue ability action input directly on `combat_ability_action`
   - Precision Stance (`cryptic_precision_stance`) toggles off when pressed again, so the template path skips it while `combat_ability.active` is set (unconditional, logs `stance_active:<template>:<unit>`). Once the fight is over (no target, no enemies within 30 m) for `PRECISION_STANCE_IDLE_TOGGLE_OFF_S` (3 s), `ability_queue.lua` queues the template's start input once more to end the stance and waits 1.5 s before the next try (`stance_toggle_off_idle:<unit>`)
   - item fallback: queue explicit `weapon_action` sequence (slot switch via shared `wield` input with raw input `combat_ability_pressed`, the request `BtBotInventorySwitchAction` queues since 1.13.0, then cast follow-ups + unwind); item grenades switch the same way with `grenade_ability_pressed`
   - item sequence selection is profile-driven (shared profile catalog + per-ability priority order)
   - combat abilities and grenade/blitz sequences are mutually exclusive: new combat activations defer while a grenade sequence owns the slot, while active or just-queued combat activations prevent grenade fallback from starting in the same input-parser window
   - Skitarii targeted servo-skull order (`cryptic_servo_skull_order`, #113, via `servo_skull_order.lua`): the grenade fallback holds this template (`cryptic_servo_skull_order_dedicated_path`) and the module drives it on `grenade_ability_action` with `aim_pressed` → `aim_released`, no slot wield. It sends the inject skull to the nearest ally the engine's inject validator accepts (knocked down, netted or hogtied, not already assisted, within 25 m), else the flamer skull at a horde, elite/special or monster 3-11 m away, keeping one charge for an inject while that skull is free. The flamer pitch is solved by replaying the target finder's stepped ballistic cast (`multi_targeting_action_module.lua:52-61`). The release is queued only once the engine's `action_module_ability_target_finder.target_unit_1` matches the ally or `action_module_position_finder.position` lands within 2.5 m of the enemy; otherwise `block_cancel` after 1 s. Completion waits for the charge event. Since `action_aim` never ends by itself, every update first sweeps for an `action_aim` no live order owns (a press still buffered when the order cancelled, a dropped release) and resends `block_cancel` once per fixed frame past the engine's 0.1 s `minimum_hold_time`, inside which the engine drops it; no new press goes out while the last press is unresolved. Gated by `enable_servo_skull_order`
   - Skitarii servo-skull hacking (#114, via `servo_skull_hack.lua`, `enable_servo_skull_hack`, default on, local Solo Play host only): the base servo-skull talent (`cryptic_servo_skull_order`, special rule `cryptic_servo_skull_hack`) spawns a skull that hacks a `decoding` device when its owner double-tags the device. `M.update(unit)` runs from the update dispatcher after the servo-skull order: every 0.5 s it looks for an interactable decoder within 25 m that is stalled and unclaimed, then places the double tag itself (`set_contextual_unit_tag(bot, device, true)`), or upgrades a human's single `hacking_over_here` tag through `trigger_tag_interaction` because a device holds one tag. It skips devices another bot already claimed or a human is decoding, and devices `CompanionServoSkullAbility.validate_target_func_hacking_ability` rejects. Hacking costs no grenade charge (`ability_charges.hacking = 0`); while the skull hacks, `heuristics_context` sets `companion_hacking` and the grenade rule `cryptic_servo_skull_order_block_hacking` holds the base order. No hooks. Test missions with decoders: `km_station`, `dm_rise` (`scripts/autopilot.sh --mission`)
5. Tracks charge consumption + state-transition recovery:
   - `charge_tracker.lua` wraps `PlayerUnitAbilityExtension.consume_ability_usage_cost` (the cost-spending entry point since 1.13.0) for bot-only consumed events, semantic-key routing, team-cooldown recording, and grenade/item fallback completion
   - hook `ActionShootProjectile._set_current_ammo`: grenade-ability weapons (Boom Bringer) spend the grenade charge as ammunition through `set_ability_charges`, outside `consume_ability_usage_cost` (`action_shoot.lua:551-560`, `:1206-1210`); a charge drop routes through the same grenade charge event
   - hook `ActionCharacterStateChange.finish`
   - if bot combat ability did not reach wanted character state, schedule a fast fallback retry
   - hook `ActionZealotChannel.finish` (debug only): log why each bot relic channel ended, with the interrupting action kind
   - hook `PlayerUnitWeaponExtension.stop_action`: skip the `bot_left_node` stop that BT melee/shoot node exits issue while an item ability holds the weapon switch lock, so a relic channel runs its full 3.67 s
6. Adds queue-level weapon-switch protection for item and grenade abilities (via `weapon_action.lua`):
   - hook `PlayerUnitActionInputExtension.bot_queue_action_input`
   - block bot `weapon_action:wield` while protected item or grenade abilities are active/in-sequence; the grenade's own slot-switch request (raw input `grenade_ability_pressed` during its `wield` stage) passes
   - templates that leave the grenade slot through the normal weapon switch (Assail, Smite, Chain Lightning) free the switch in `wait_unwield`, with two holds: Assail until a charge is consumed, and Smite until `action_use_power` starts (at most 0.5 s after `use_power`). A wield input clears the action input queue (`psyker_smite.lua` `action_inputs.wield`), and the sticky charge chains to wield at any time, so a behavior-tree switch queued next to `use_power` dropped the cast in 2 of 16 Smite casts across the 2026-12-12 logs
7. Adds `wield_slot` redirect for protected ability sequences (via `weapon_action.lua`):
   - redirects conflicting wield calls back to the slot owned by the active item or grenade sequence (prevents cancel loops)
   - always permits the engine's forced `slot_unarmed` transition for interactions and disruptive character states such as catapulted, ledge, or disabled; animation events otherwise run against the stale ability/grenade state machine and can crash
8. Guards against overheat crash (via `weapon_action.lua`):
   - prevents crash when bots wield plasma guns with nested threshold config
9. Guards against perils achievement crash (via `weapon_action.lua`):
   - skips `WeaponSystem.queue_perils_of_the_warp_elite_kills_achievement` when `account_id` is nil (bot crash guard)
10. Per-template heuristics (via thin `heuristics.lua` dispatcher + split heuristic modules):
    - `evaluate_heuristic(template_name, context, opts)` for template-path abilities
    - `evaluate_item_heuristic(ability_name, context, opts)` for item-path abilities
    - `evaluate_grenade_heuristic(grenade_template_name, context, opts)` for grenade/blitz abilities
    - `heuristics_context.lua` owns `build_context()` and shared target/breed/resource helper functions
    - Arbites Remote Detonation adds dog-centered context (`companion_nearby_count`, `companion_nearby_challenge`, `companion_nearby_elite_special_count`, `companion_nearby_monster_count`) from enemies within the 5m whistle effect radius, separate from the bot-centered `num_nearby`
    - `heuristics_veteran.lua`, `heuristics_zealot.lua`, `heuristics_psyker.lua`, `heuristics_ogryn.lua`, `heuristics_arbites.lua`, `heuristics_hive_scum.lua`, `heuristics_skitarii.lua`, `heuristics_sisters.lua`, and `heuristics_grenade.lua` own the per-career and grenade/blitz trigger rules
    - `heuristics_sisters.lua` (#123) registers each Sister rule twice, as an item rule for the combat slot and as a grenade rule for the blitz slot, since any Sister ability can sit in either slot (`dauntless_tree.lua` `ability_choice` nodes). The grenade dispatcher passes no thresholds, so the blitz entries pick the preset from `context.preset`
    - Sisters runtime (#123, via `sisters_abilities.lua`; `enable_dauntless_syringe`, `enable_dauntless_whip`, `enable_dauntless_faith_reserve`, default on): `augment_context` (called by `heuristics_context.lua` right before the context cache store, through the `augment_sisters_context` wire) adds the faith pool, per-slot costs, the syringe ally candidate (downed before hurt, 3 m reach, 21 m with the `syringe_dash` special rule `allow_dash`) and the whip's frontal crowd (flat dot > 0.55, 0.95 with focused attacks; counted from perception's 5 m list, short of the whip's 6.25 m). `syringe_seed_target` is the `PocketablePickup.register_ally_seed` seed for the syringe's `ActionTargetAlly`. `should_block_weapon_action_input` (called from `_should_block_weapon_action_input` in `BetterBots.lua`) gates the press that chains the whip's second lash. Syringe and whip are item profiles (`syringe_use`, `whip_lash`) in the combat slot and `grenade_profiles.lua` entries in the blitz slot (`dauntless_syringe` with `no_enemy_aim`, `dauntless_whip`)
    - faith reserve: every Sister rule runs through `shared_rules.faith_slot_reserve` with the `FAITH_ABILITY_TIER` table (banner and prayer 3, buff drone and syringe 2, holy grenade and whip 1). A lower tier may spend only what leaves the other slot's cost in the pool, or from a full pool; blocks log `<ability>_block_faith_reserve` and the testing preset cannot flip them. The holy grenade rule adds `grenade_holy_block_out_of_range` (over 20 m, `HOLY_GRENADE_MAX_RANGE`) and `grenade_holy_block_no_crowd`
    - faith HUD sound: hook `UIManager.play_2d_sound` (`hook_require_now` on `scripts/managers/ui/ui_manager`, installed by `SistersAbilities.register_hooks`) drops `play_hud_faith_ability_ready` when the faith was spent by a bot. The bot flag comes from `note_ability_cost_consumed`, called in the existing `consume_ability_usage_cost` hook_safe, which runs just before the sound. No setting
    - `combat_ability_identity.lua` separates engine template identity (`ability_component.template_name`) from semantic ability identity (`ability_name` / `semantic_key`) so shared templates such as Veteran shout vs stance can route to different heuristics/settings without changing template-based engine lookups
    - `testing/aggressive/balanced/conservative` behavior presets: per-template threshold tables control when abilities fire (aggressive = early, conservative = emergency-only). Testing mode applies a narrow leniency override after heuristic evaluation so bots produce validation events faster without bypassing hard safety/resource guards
    - `enemy_breed` export for breed classification
    - talent-aware rules (#38, `enable_talent_aware_abilities`, default on): `build_context()` exposes the bot's talents and resources such as `secondary_ammo_reserve_pct`, `broker_syringe_ready`, and the Veteran, Zealot, Ogryn and Hive Scum modules add keystone-aware rules that log `talent rule <rule> (talent=, activate=)`. Psyker (`psyker_shout_discharge_debuff`, `psyker_shout_souls_full`, `psyker_stance_souls_full`), Arbites (`adamant_stance_*`, `adamant_charge_forceful_full_stacks`), Skitarii (`cryptic_*` overload, dissector and redline rules) and the empowered Assail and Chain Lightning grenade rules (`grenade_assail_crowd_empowered`, `grenade_chain_lightning_empowered`) read the same context. Precision Stance blocks count aggroed ranged enemies within 30 m
    - Zealot relic channel abort (`enable_relic_channel_abort`, default on, via `item_fallback.lua`): after 0.5 s in `action_zealot_channel` with health below 20 %, at least 3 enemies near and no ally in coherency, the item fallback queues `cancel_channeling` once per channel and logs `relic channel aborted`
11. Settings surface (`settings.lua`):
    - resolves DMF settings for behavior profile (testing/aggressive/balanced/conservative) and category/feature gates
    - **Category gates** replace the old tier-level gates: abilities are gated by category (stances, charges, shouts, stealth, deployables, grenades) via `is_combat_template_enabled` / `is_item_ability_enabled` / `is_grenade_enabled`
    - The Skitarii Chordclaw item path has its own `enable_chordclaw` gate (`ITEM_ABILITY_FEATURES` → `FEATURE_GATES`), independent of `enable_deployables`
    - **Semantic combat-ability gate**: shared templates resolve through `combat_ability_identity.lua`; Veteran shout routes to `enable_shouts`, Veteran stance/base/unknown falls back to `enable_stances` for settings compatibility, while engine metadata/input validation remains keyed by template name
    - **Feature gates**: optional bot behaviors (sprint, pinging, special_penalty, poxburster, melee_improvements, ranged_improvements, team_cooldown) gated via `is_feature_enabled(feature_name)` → `FEATURE_GATES` map → `mod:get(setting_id)`. `melee_improvements` covers both armor/horde attack selection and supported melee weapon specials; `ranged_improvements` covers ADS/charged-fire improvements plus supported shotgun special-shell preloads, rippergun bayonet rewrites, and direct ranged-bash/pistol-whip rewrites. Disabling all gates + all categories reverts to vanilla bot behavior.
    - **Boolean-default feature gates**: `material_pickup` (`enable_material_pickup`), `bot_capture_zones` (`enable_bot_capture_zones`), `bot_mortis_boons` (`enable_bot_mortis_boons`), `adapt_player_level` (`enable_adapt_player_level`), `adapt_player_gear` (`enable_adapt_player_gear`), `adapt_player_outfit` (`enable_adapt_player_outfit`) and `skill_tracking` (`enable_skill_tracking`) all default on. An unset gate falls back to its `DEFAULTS` entry, while older gates without a boolean default stay on. `adapt_player_skill_mode()` returns `off`/`match`/`compensate` (default `off`, unknown values fall back to `off`) and `material_pickup_radius()` reads the 5-40 m slider (default 20). `skill_dashboard_keybind` (unbound by default) calls `mod.toggle_skill_dashboard`
    - **Bot compensation settings**: `bot_survivability_profile` defaults to `auto`, which preserves vanilla `BotSpawning.get_bot_config_identifier()` difficulty scaling. Fixed `medium`/`high` profiles return those vanilla config identifiers directly. `none` preserves difficulty-based bot profile selection but suppresses the medium/high bot stat buff during spawn. `enable_bot_incoming_damage_reduction` defaults to true; disabling it temporarily clears `bot_power_level_modifier` on `minion_attack.lua` ranged/melee calls so bot targets take the unscaled player-target damage.
    - **No BT enter gate**: the generated BT selector (`bt_bot_selector_node.lua`) inlines condition logic, so BetterBots does not route combat abilities through the BT node at all; `ability_queue.lua` is the only activation path and carries every gate.
    - **DI pattern**: `init(deps)` receives `{ mod = mod }` from `BetterBots.lua`; all `mod:get()` calls are deferred to runtime so leaf modules can be unit-tested without a live DMF instance
    - Settings are reactive without restart: all gates call `mod:get()` on each evaluation, reading the current DMF setting value directly rather than caching
    - v2.0 settings (defaults from `settings.lua` `DEFAULTS`; checkbox gates through `FEATURE_GATES`):

      | Setting | Default | Range | Consumer |
      |---|---|---|---|
      | `hogtied_rescue_distance` (under `enable_human_revive_priority`) | 30 | 0-60 m, step 5, 0 = off | `revive_ability.lua` hogtied scan |
      | `enable_team_area_placement`, `enable_revive_cover` | on | | `area_placement.lua`, `heuristics_context.lua` |
      | `enable_talent_aware_abilities`, `enable_relic_channel_abort` | on | | heuristics, `item_fallback.lua` |
      | `enable_grenade_tactics`, `enable_grenade_team_stagger` | on | | `grenade_tactics.lua` |
      | `enable_servo_skull_hack` | on | | `servo_skull_hack.lua` |
      | `enable_servo_skull_tag` | off | needs `enable_pinging` | `companion_tag.lua` |
      | `enable_pocketable_ally_use` (`pocketable_ally_range` sub-slider), `enable_pocketable_handover` | on | 2-6 m, default 3 | `pocketable_pickup.lua` |
      | `enable_pocketable_spare_healing` | off | | `pocketable_pickup.lua` |
      | `enable_zone_seeking` | off | | `friendly_zones.lua` |
      | `formation_spread_m` | 3 | 3-6 m, step 0.5, 3 = vanilla | `formation_spacing.lua` |
      | `enable_cover_seeking` | off | | `cover_seeking.lua` |
      | `enable_weakspot_aim`, `enable_ranged_ads_policy`, `enable_ranged_burst_fire` | on | | `weakspot_aim.lua`, `ranged_meta_data.lua`, `weapon_action_shoot.lua` |
      | `ranged_engagement_distance` | 0 | 0-50 m, step 5, 0 = vanilla | `ranged_engagement.lua` |
      | `enable_peril_talent_vent_window` (`peril_talent_vent_start` sub-slider) | on | 50-95 %, default 75 | `weapon_action.lua`, `condition_patch.lua` |
      | `enable_extended_weapon_specials`, `enable_parry_specials` | on | | `melee_attack_choice.lua`, `ranged_special_action.lua` |
      | `enable_voidblast_charged_fire` (`voidblast_min_charge` sub-slider) | on | 0-100 %, default 75 | `weapon_action_voidblast.lua` |
      | `enable_dauntless_syringe`, `enable_dauntless_whip`, `enable_dauntless_faith_reserve` (abilities group) | on | | `heuristics_sisters.lua`, `sisters_abilities.lua`, item and grenade gates |
11a. Bot profile replacement (#45, via `bot_profiles.lua` + `bot_profile_templates.lua`):
    - `bot_profile_templates.lua` owns the authored loadout/talent tables, keyed by slot dropdown value: the four base classes plus `veteran_infiltrate`, `veteran_executioner`, `veteran_smoke`, `zealot_chorus`, `zealot_shroudfield`, `psyker_dome`, `psyker_shriek`, `psyker_assail`, `psyker_voidblast`, `psyker_smite`, `ogryn_gunlugger`, `ogryn_indomitable`, `ogryn_carapace`, `adamant_charge`, `adamant_stance`, `adamant_nuncio`, `adamant_grenade`, `broker_rage`, `broker_stimm`, `broker_desperado`, `broker_adrenaline`, `broker_vulture`, `cryptic_discharge`, `cryptic_chordclaw`, `cryptic_precision`, `cryptic_arc_grenade`, `cryptic_hack`, `dauntless_banner`, `dauntless_prayer`, `dauntless_syringe`, `dauntless_whip` and `dauntless_drone` (17 of these keys are new in v2.0; `cryptic_arc_grenade`, `cryptic_hack` and `dauntless_drone` came after it); each entry's `archetype` names its class. A saved slot value of the retired `adamant_drone` key resolves to `adamant_stance` (`RETIRED_PROFILE_CHOICES` in `bot_profiles.lua`). The slot value `random` (every slot's default) resolves per spawn to a built-in template not yet handed out that mission, explicit slots included; classes may repeat (`_pick_random_template`, `_used_templates`, cleared by `reset()`). `scripts/profile_template_check.lua` (run by `make patch-check`) checks every template's talents against the decompiled tree layouts, including the Hive Scum Stimm Lab tree, the combat ability and blitz those talents leave the bot with against the `heuristics_*.lua` rule tables, and the loadout weapons against the weapon template registry; it also fails on any talent a module keys behavior on (`_has_talent`, `talents.x ~= nil`, `talents["x"]`, and any helper that forwards a parameter to such a lookup, found by `talent_forwarders`, e.g. `_talent_rule`) that is neither a tree node nor a base talent. `make profile-item-check` adds every item id in the templates and `outfit_tiers.lua` against the item catalog the game caches
    - Sister templates add `talent_slots`, which maps an ability talent to `slot_combat_ability` or `slot_grenade_ability`. `bot_profiles.lua` `_node_choice` turns it into the node's `choice` index (1.14 `{ tier, choice }` selections); a talent without an entry takes the node default, the combat slot. `profile_template_check.lua` resolves the same map, and falls back to a layout's `node_points` when it has no `talent_points` (`dauntless_tree.lua`). `player_adaptation.lua` treats `ability_choice` nodes as ability nodes when it prunes talents
    - `bot_profiles.lua` owns runtime item resolution, spawn-slot selection, reset state, and profile-overwrite protection hooks
    - player adaptation (#122), on by default per toggle: `bootstrap.lua` loads `player_adaptation.lua` and `outfit_tiers.lua` after `bot_profile_templates.lua` and before `bot_profiles.lua`, and passes both plus `Settings.is_feature_enabled` into `BotProfiles.init` (`player_adaptation`, `outfit_tiers`, `is_feature_enabled`). Both are leaf modules with no hooks and no init
    - `_resolve_profile_template` reads one snapshot of the local human per mission (`PlayerAdaptation.snapshot()`: `current_level`, `talent_points` falling back to the level, per-slot weapon power and blessing/perk count and max rank, curio traits/perks) only when `enable_adapt_player_level`, `enable_adapt_player_gear` or `enable_adapt_player_outfit` is on. The snapshot and the per-class resolved-profile cache reset on `GameplayStateRun` entry, so setting changes apply from the next mission. Without a local profile the bots resolve unadapted and `bot_profiles:adapt_no_player` logs once
    - level: sets `profile.current_level` and trims the template's main-tree talents to the human's `talent_points`, capped at the tree's own point budget, with `PlayerAdaptation.prune_talents` (drops off-path picks first, then unprotected before ability/blitz/aura nodes, farthest from the start node first, and keeps every remaining pick reachable); `profile.talent_points` becomes that budget. The Stimm Lab tree keeps its picks
    - gear (`enable_adapt_player_gear`): each weapon slot takes the power of the human's same slot (`weapon_power_for_slot`), and each weapon and curio slot's blessings/perks are cut to the human's count in the same slot and clamped to the human's max rank there (`override_caps_for_slot`/`trim_entries`). A slot the human leaves empty keeps the template's blessings/perks, and an empty weapon slot falls back to the `bot_weapon_quality` dropdown power; with the toggle off the dropdown alone sets power
    - outfit: `OutfitTiers.overrides_for(archetype, gender, level)` returns gear slots for `starter` (level 1-10) and `mid` (11-24) and nil for `endgame` (25+), which keeps the template's own look; `body_overrides_for` adds the arms/legs the tier gear needs on top of the template's `cosmetic_overrides`
    - adaptation only touches BetterBots templates resolved here; slots that keep a Tertium/SoloPlay or other real character profile (`preserving external profile for bot slot`) are not changed
11b. Bot survivability compensation (via `bot_compensation.lua`):
    - hook `BotSpawning.get_bot_config_identifier`: optional fixed medium/high tier override for vanilla bot config selection and medium/high bot buffs
    - hook `GameModeCoopCompleteObjective.on_player_unit_spawn` and `GameModeExpedition.on_player_unit_spawn` (`BotCompensation.install_game_mode_hooks(GameMode)`, called from the game-mode dispatcher in `BetterBots.lua`): when survivability is `none`, return `low` only inside the bot spawn-buff check so the stat buff is skipped without forcing low-tier bot cosmetics/loadouts
    - hook `MinionAttack.shoot_hit_scan`, `MinionAttack.sweep`, `MinionAttack.melee`, and `MinionAttack.update_lag_compensation_melee`: when incoming bot damage reduction is disabled, temporarily remove `bot_power_level_modifier` for the vanilla attack call and restore it afterward, including error paths
12. Structured JSONL event logging (`event_log.lua`):
    - opt-in via mod setting (`enable_event_log`)
    - emits decision, queued, consumed, blocked, item_stage, snapshot events to `./dump/betterbots_events_<timestamp>.jsonl`
    - events carry `attempt_id` for cross-event correlation (decision → queued → consumed)
    - buffered with periodic flush (15s or 500 events); survives hot-reload via load-time recovery
13. Revive/interaction protection (#20):
    - blocks ability activation when `blackboard.behavior.current_interaction_unit ~= nil`
    - applied in the `ability_queue.lua` path (after in-progress state machines), for both template and item abilities
13a. Rescue priority (#108, via `revive_ability.lua`):
    - hook `BotBehaviorExtension._verify_target_ally_aid_destination` (post-process): before BT evaluation and movement refresh, detects rescue-critical allies on the bot side and assigns the nearest available bot, with a short per-target owner lease so close bots do not churn the assignment every frame; if the current owner drifts more than 3m worse than another available bot, ownership is released so the closer bot can take over
    - direct interaction rescues use the vanilla ally-aid seam: `perception.target_ally`, `target_ally_needs_aid`, `target_ally_need_type` (`knocked_down`, `netted`, `ledge`, `hogtied`), `behavior.revive_with_urgent_target = true`, `perception.force_aid = true`, and `follow.needs_destination_refresh = true`; stale combat targets are cleared while the rescue assignment is active so the generated tree does not fall back into ordinary priority-target combat before reaching the ally
    - hogtied rescue (#112, `hogtied_rescue_distance`, default 30 m, 0 = off): allies respawned tied up at a beacon stay in `side.player_units` but `SideSystem` drops them from `valid_player_units`, which vanilla perception and the BetterBots selector read, so the vanilla `hogtied` need type and `do_rescue_hogtied` node never fired. `_select_hogtied_rescues` scans `side.player_units` for the nearest hogtied human and bot within the cap and skips an ally with `reason=liquid` (`LiquidAreaSystem.is_bots_allowed_to_assist_at_position`), `reason=path_failed` (`ally_path_status`) or `reason=interaction_unavailable` (`can_interact(ally, "rescue")`). Order: disabled humans, hogtied humans, disabled bots, hogtied bots. A hogtied ally takes no damage from ordinary attacks and vanilla leaves `hogtied` out of `PRIORITY_AID_TYPES`, so the assignment is non-urgent (`mode=non_urgent_interaction`): combat targets stay, `revive_with_urgent_target` and `force_aid` stay false, and the bot clears the beacon guards first, then paths through the non-urgent ally-aid branch of `_refresh_destination`. No new hooks; the rescue `stop(...)` hooks add `rescue_interaction`
    - when the assigned rescuer passes `InteractorExtension:can_interact(...)` and is within the engine interaction-distance radius, the hook sets `behavior.interaction_unit` and snaps `target_ally_aid_destination` to the bot position so the generated vanilla revive/remove-net/ledge/hogtied condition is not blocked by the strict 0.05m destination epsilon
    - disabler rescues (`pounced`, `mutant_charged`, `grabbed`, `consumed`, `warp_grabbed`) prioritize the disabling unit through `target_enemy`, `priority_target_enemy`, and `urgent_target_enemy` instead of forcing an unsupported interaction
    - source-backed rescue completion diagnostics hook the direct rescue interaction `stop(...)` methods (`revive_interaction`, `remove_net_interaction`, `pull_up_interaction`, `rescue_interaction`) and log `rescue interaction succeeded` only for server-side `result == "success"`; disabler-target rescues log `rescue disabled state cleared` when the tracked ally leaves the disabled state
    - humans are considered before bot allies; disabled bots are excluded as potential rescuers
    - exposed through the existing `enable_human_revive_priority` setting id and logs `human_revive_priority:<bot>:<ally>` when debug logging is enabled
13b. Team-aware placement and revive cover (#119, #86, via `area_placement.lua`; `enable_team_area_placement` and `enable_revive_cover`, default on):
    - `item_fallback.lua` asks `AreaPlacement.plan_cast` for a plan when an area item rule fires, steers the bot's aim to the plan's point every frame until the charge is spent (`steer`, through `BotUnitInput.set_aim_rotation`), and ends the plan with the sequence (`finish`). Points are plain `{x, y, z}` tables
    - Telekine Dome / Shield and the regular Nuncio-Aquila drone are steered by replaying the engine's stepped ballistic cast (`FORCE_FIELD_CAST` 10 steps, `DRONE_CAST` 5 steps, `solve_launch_angle`) at a point that covers most allies (`CLUSTER_FRACTION` 0.8) or the revive target. The instant drone profile, the Sisters banner (placed at the item's own position, see 18a) and Stimm Supply (`use_aim_date` typo leaves `use_aim_data` nil; the crate lands 2 m along the look direction) cannot be steered; they log `keeps engine aim` and the Stimm rules time the cast instead
    - revive cover: `build_context()` sets `revive_cover_target` / `revive_cover_distance` when an ally needs aid, plus `allies_within_3m`, `allies_within_3m_moving`, `broker_syringe_ready` and `area_placement_enabled`. Rules `force_field_revive_cover`, `drone_revive_cover` and `stimm_revive_cover` cast over the ally; Stimm Supply also gets `stimm_lab_team_buff`, `stimm_block_team_moving` and `stimm_wait_allies_in_range`
    - hook `InteractorExtension.can_interact` (standalone `hook_require_now` in `BetterBots.lua`, sentinel `INTERACTOR_CAN_INTERACT_SENTINEL`): `AreaPlacement.on_can_interact` returns false while `should_hold_interaction(bot, target)`, so the bot holds the revive until the cover lands, for at most `REVIVE_COVER_HOLD_S` = 2.5 s. Logs `revive cover: holding ...` and `released ... (outcome=placed|hold_timeout)`
14. Ability suppression / impulse control (#11):
    - `_is_suppressed(unit)` checks dodging, falling, lunging, jumping, ladder states, moving platform
    - guards placed after "keep running" fast paths so in-progress abilities (charge mid-lunge) complete normally
15. Warp weapon peril block (#27, via `weapon_action.lua`):
    - blocks peril-paying `weapon_action` inputs for warp weapons at the configurable `warp_weapon_peril_threshold` slider (default ≥99% peril); `wield`, `vent`, `block`, `block_release`, `start_attack`, `light_attack` and `heavy_attack` pass because they add no peril, so force-sword psykers keep blocking and swinging at 100%
    - `melee_attack_choice.lua` skips the force-sword special prelude when the special's basic-stat activation cost would carry peril to the same threshold
    - prevents Scrier's Gaze overcharge explosions by stopping warp weapon attacks at critical peril
    - the same shared threshold is also used by Assail crowd-burst followups in `grenade_fallback.lua`
    - bots cannot manually vent — no BT node for warp charge venting (`should_reload` checks ammo, not peril); bots rely on passive auto-vent (3s delay, tiered decay rates)
15a. Peril talent vent window (#38, `enable_peril_talent_vent_window`, default on; `peril_talent_vent_start` 50-95 %, default 75):
    - Psykers with a peril-scaling talent (`psyker_damage_based_on_warp_charge`, `psyker_warp_charge_reduces_toughness_damage_taken`, `psyker_cleave_from_peril`, `psyker_warp_attacks_rending`) keep peril up: `WeaponAction.warp_vent_window`, called from the `should_vent_overheat` patch in `condition_patch.lua`, moves the vent start to the slider value and the stop 25 points lower (`PERIL_TALENT_VENT_STOP_GAP`); logs `vent held for peril talent`
    - vent-cut fix: `grenade_fallback.lua` defers a blitz while `action_vent` / `action_force_vent` runs (`grenade deferred during active vent`), since the blitz wield cut the vent short
16. Poxburster targeting (#34, via `poxburster.lua`):
    - patches `chaos_poxwalker_bomber` breed data to remove `not_bot_target` flag, re-enabling targeting at range
    - hook `BotPerceptionExtension._update_target_enemy` (post-process): suppresses poxburster as target/opportunity/urgent/priority target when within 5m of the bot or within 8m of any human player
17. Elite/special pinging (#16, via `ping_system.lua`):
    - hooks bot perception slots and emits contextual smart tags only for elites/specials/monsters with LOS
    - retains anti-spam behavior (`hold_last_tag`, failure backoff, companion-target carve-outs)
    - Focus Target veterans may override an existing enemy tag once so `enemy_over_here_veteran` can still proc on an already-tagged priority target; non-Focus-Target bots keep the normal `already_tagged` suppression
    - defers to `companion_tag.lua` only for bots that command a companion (`CompanionTag.commands_companion`, wired into `PingSystem.init` by `bootstrap.lua`): a live companion on an `adamant` bot. Skitarii bots with a live servo-skull do not get the Arbites `enemy_companion_target` order and ping normally (#113)
18. Animation variable guard (#50, via `animation_guard.lua`):
    - hook `AuthoritativePlayerUnitAnimationExtension.anim_event_with_variable_float`
    - for bot units only, degrades invalid animation variable IDs (`nil` / `4294967295`) or lookup failures to a plain `anim_event`, matching vanilla's multi-variable fallback instead of crashing the animation path
    - hooks `anim_event` and `anim_event_1p` as well: for bot units only, a failed Stingray `Unit.animation_event` call is reported as a one-shot warning per method+event name instead of ending the session. Errors outside that API call still raise. Disruptive character states wield a slot and then emit an event immediately (`player_character_state_catapulted.lua:106`), so a state machine that lacks the event would otherwise raise through DMF's hook chain. Human units keep the raise so vanilla animation bugs stay visible.
18a. Placement guard for bots (#123, via `item_fallback.lua`):
    - hook `ActionPlacePredictedUnit._place_unit` (`hook_require_now`, sentinel `__bb_action_place_predicted_unit_installed`)
    - a local player that is not remote gets a camera FOV correction through viewport `"player"..local_player_id` (`action_place_predicted_unit.lua:63-77`); bots carry that viewport name (`bot_synchronizer_host.lua:47-49`) but have no viewport, so the lookup reads nil. For bot units the hook swaps in a proxy with `remote = true` for the call, so the Sisters banner and buff drone place from the item's world position. Humans keep the vanilla path. Logs `place_predicted_unit:<unit>`
19. Smart-target seeding (#61/#62, via `smart_targeting.lua`):
    - hook `SmartTargetingActionModule.fixed_update`
    - swaps bot perception's selected target into `smart_targeting_extension:targeting_data().unit` only for the duration of vanilla `fixed_update()`
    - preserves vanilla sticky-targeting, soft-sticky fallback, and precision-range checks while giving bot-only precision blitzes a real enemy target to aim at
    - while a servo-skull inject order aims (`ServoSkullOrder.seed_target_unit`, wired as `seed_target_unit`), seeds the chosen ally instead of the perception enemy; this runs even with `enable_smart_targeting` off, since the order has its own setting
20. Grenade ballistic aim correction (#93, via `grenade_fallback.lua` + `grenade_aim.lua`):
    - replaces flat `set_aim_position` only for supported gravity-affected projectile families in the grenade fallback path
    - resolves projectile locomotion data from the equipped grenade weapon template at runtime, then mirrors vanilla `Trajectory.angle_to_hit_moving_target(...)` solving with target-velocity lead
    - uses `set_aim_rotation` for standard grenades, handleless grenades, Ogryn grenade throws, and zealot throwing knives; preserves flat fallback for near-flat, true-flight, and non-ballistic families
20a. Grenade tactics (#80, via `grenade_tactics.lua`; `enable_grenade_tactics` and `enable_grenade_team_stagger`, default on):
    - turns the per-template yes/no heuristic into a decision object carried through wield, aim and release: `plan()` resolves family-specific candidates (direct target, cluster anchor, defensive ally zone, mine placement) before the heuristic gate, `decide()` adds opportunity type, reserve policy, cross-bot AoE stagger and mine memory, `commit()` claims the placement so other bots skip a cluster already being hit, and `revalidate()` re-checks a committed attempt against its original intent
    - families: `direct_impact`, `aoe_lethal`, `aoe_control`, `placeable`, `companion`, `self_cast`. The reserve charge hold applies on the conservative preset only. The Arbites whistle detonates, yields to the #49 companion-tag retask, or holds. Boom Bringer uses `_grenade_missile` rules. Smite entry peril is 0.45 / 0.55 / 0.70 per preset
    - no hooks and no per-frame work of its own: `grenade_fallback.lua` calls it from `try_queue` and passes it to `grenade_aim.lua` and `grenade_runtime.lua`; `reset()` runs on game state change. It sits under the `grenade_fallback.build_context` / `grenade_fallback.heuristic` perf tags. JSONL grenade events carry its `event_fields` (see `docs/dev/logging.md`)
21. Healing deferral (#39, via `healing_deferral.lua`):
    - hook `BotBehaviorExtension._update_health_stations` (post-process): clears `needs_health` when any human player is below the configured threshold (default 90%) and the bot is not in the configured emergency override state (default <25%)
    - when every eligible human is above reserve, the same hook now promotes health-station demand for any damaged non-Martyrdom bot, overriding vanilla's heavier-damage threshold so slightly-damaged or corruption-only bots stop leaving spare medicae charges stranded
    - scarce station charges are reserved for clearly more-injured bots first; a healthier bot can still use medicae when spare charges remain after worse bots are covered
    - hook `BotGroup._update_pickups_and_deployables_near_player` (post-process): clears `health_deployable` assignments under the same defer-to-human rule when med-crate deferral is enabled; when humans are above reserve, vanilla's existing `needs_non_permanent_health` flag already gives crates an "any healable damage" onset
    - Martyrdom zealots are an explicit exception to the generic emergency override: when healing deferral is enabled, live station and med-crate seams stay blocked so the bot preserves its low-health keystone value
    - exposes DMF settings for mode (`off`, `health stations only`, `health stations + med-crates`), human-priority threshold, and emergency override; strict mode can disable the emergency override entirely
    - still does not claim generic wound-cure / give-to-ally pocketable behavior; Sprint 4 only ships medicae discipline here, with carried stims/crates handled separately in `pocketable_pickup.lua`
22. Ammo, grenade, and mule pickup policy (#72 / #89 / #32 / #24 / #88, via `ammo_policy.lua` + `mule_pickup.lua` + `pocketable_pickup.lua`):
    - hook `BotBehaviorExtension._update_ammo` (post-process): once every eligible human ammo user is above reserve, any missing ammo amount (`ammo_percentage < 1`) is enough to keep `needs_ammo` true; the configured opportunistic ranged threshold only survives as the desperation fallback while humans still need the resource
    - opportunistic ranged fire threshold (`condition_patch.lua`) and the desperation branch in ammo pickup onset share one DMF numeric setting
    - ammo pickup is blocked unless every eligible human ammo user is above the configured reserve threshold
    - `small_grenade` pickup support piggybacks the same vanilla `pickup_component.ammo_pickup` slot because vanilla never routes `group = "ability"` grenade refills into bot pickup awareness
    - grenade refills bind for charge-based grenade users whenever every eligible human is above the configured reserve threshold; cooldown-only blitz users are ignored
    - grenade refill deferral is human-first with no bot desperation override; when grenade is deferred, existing ammo pickup decisions remain intact
    - explicit ammo pickup orders are preserved
    - `mule_pickup.lua` activates vanilla side-mission book carry by mutating pickup template metadata in place: mirror `inventory_slot_name -> slot_name`, set `bots_mule_pickup = true` for tome/scripture and grimoire each gated by its own BetterBots toggle (tome defaults on, grimoire defaults off)
    - vanilla `BotGroup.init` never builds those slot buckets correctly because it iterates `pairs(Pickups)` over the top-level registry wrapper instead of `Pickups.by_name`; BetterBots backfills missing `_available_mule_pickups[slot_name]` tables during both `BotGroup.init` and live sync so the later pickup broadphase write path cannot nil-index `slot_pocketable`
    - stale-pickup cleanup (dead-unit references) runs unconditionally; tome-blocking and grimoire-blocking only run when their respective toggle is off, so opting in to either pickup type no longer strands dead references in `_available_mule_pickups` / `pickup_component.mule_pickup` / behavior-component interaction targets
    - hook `BotBehaviorExtension._refresh_destination` (post-process): sanitizes live mule state (stale drops for any type; blocked references for whichever type is currently disabled)
    - hook `BotGroup.init`, `BotGroup._update_mule_pickups`, and setting-change sync: backfills missing mule slot caches on construction, then prunes cached reservations and explicit `slot_pocketable` pickup orders immediately when a pickup type is disabled, so bots can fall through to the other type without waiting for the vanilla cache to expire
    - post-processes vanilla `_update_mule_pickups()` assignment to ignore the stock "suppress mule pickup while any human is within ~20m of the book" rule; BetterBots now materializes valid explicit pickup orders into `pickup_component.mule_pickup`, claims the nearest visible eligible unassigned book for a bot with a free mule slot and an in-leash follow position, then marks destination refresh so ordinary book pickup can happen in the common nearby-player case
    - `pocketable_pickup.lua` extends the same carry path to supported pocketables (`ammo_cache_pocketable`, `medical_crate_pocketable`, the three combat stims, and `syringe_corruption_pocketable`) by patching `bots_mule_pickup`, mirroring `inventory_slot_name -> slot_name`, and letting vanilla `PocketableInteraction.stop` perform the actual slot insert
    - proactive pocketable assignment is human-first: BetterBots refuses to claim a supported pocketable while any human still has the matching slot open, unless the pickup came from an explicit bot order
    - hook `BotOrder.pickup`: rejects pickup orders for whichever book type is currently disabled, rejects unsupported pocketables entirely, and leaves supported pocketable orders intact when the feature is enabled
    - `update_dispatcher.lua` runs the carried pocketable state machine once the bot already owns the item: combat stims self-use on high-threat entry, the corruption-heal syringe self-uses conservatively when the bot itself needs healing/corruption relief and combat is calm, and ammo/medical crates auto-deploy when at least two allies are in coherency, no enemy is currently engaged, and the team actually needs the resource; explicit `Need Ammo` / `Need Health` wheel requests bypass those conservative auto-deploy gates for matching carried crates
    - before a crate's `place` input the bot hard-aims (`BotUnitInput.set_aiming`) at the floor 1.5 m ahead and waits 0.2 s: the place action casts its rays from the camera once at start (`aim_placement.lua`), and an Ogryn looking level finds no floor within its 2 m reach. The aim is released when the state machine resets
    - the same state machine drives the Hive Scum Cartel Special (`syringe_broker_pocketable`, `enable_broker_syringe`, independent of `enable_pocketable_support` and never offered to the mule/pickup patches): with a `pocketable_ability` charge and high threat it queues `wield_4` then `use_self`, and confirms success by the charge drop because the syringe stays in its slot. It holds the syringe while Stimm Supply is ready or recharges first, since the field spends the same charge for its Stimm Lab buffs. Each carried slot is decided on its own, so a held syringe never shadows a crate in `slot_pocketable`
    - `smart_tag_orders.lua` hooks direct `SmartTagSystem.set_tag`, `set_contextual_unit_tag` first-time item pings, and `trigger_tag_interaction` already-tagged item interactions, then routes explicit item tags back into the existing pickup lanes instead of inventing a second order system: normal pickups use `BotOrder.pickup(...)`, while `small_grenade` tags reserve the target through `ammo_policy.lua`'s grenade-refill path; nested vanilla `set_tag` calls are suppressed so one player tag creates at most one bot pickup order, and marker interactions that omit `target_unit` resolve it from the tag id before routing
    - smart-tag routing stays intentionally narrow for the MVP: ammo, world grenade refills, tomes/grimoires, and supported pocketables only; health stations and location-style interactions are ignored
    - the routing layer reuses `MulePickup.should_block_pickup_order(...)` so existing BetterBots policy gates still apply (unsupported pocketables, disabled books, human-slot-open pocketables), selects the nearest eligible live bot on the interactor's side, and is guarded by the `enable_smart_tag_orders` setting, local SoloPlay detection (`SoloPlay.is_soloplay()` / `Managers.multiplayer_session:host_type()` before the older `host_singleplay` flag), plus a class-table hot-reload sentinel on `SmartTagSystem`
    - strict pickup mode (`pickup_require_tag`, default off) records human smart-tags independently of explicit order routing, then blocks proactive ammo, grenade-refill, book, crate, and stim claims unless the target pickup was recently tagged; explicit smart-tag pickup orders still bypass this strict proactive gate through the normal `BotOrder.pickup(...)` order state
22a. Pocketable ally use, hand-over and spare healing (#24, #97, via `pocketable_pickup.lua` + `healing_deferral.lua` + `ammo_policy.lua`):
    - ally use (`enable_pocketable_ally_use`, `pocketable_ally_range` 2-6 m, default 3): a bot carrying the corruption syringe uses it on a wounded or corrupted ally in range. Hook `ActionTargetAlly._find_target` (bots only, installed by `PocketablePickup.register_hooks`): the seed ally from `register_ally_seed` replaces `targeting_data.unit` for one call, as `smart_targeting.lua` does for enemies. Logs `pocketable ally use completed`
    - hand-over (`enable_pocketable_handover`): on a `Need Health` / `Need Ammo` com-wheel request the bot gives a matching carried item through `aim_give` / `aim_give_release` (`pocketable handed over`). Combat stims and `drop_pocketable` are not used for allies
    - spare healing (`enable_pocketable_spare_healing`, default off): a bot may pick up a spare healing pocketable once every human with that slot empty is healthy (`allowing spare healing pickup`)
    - healing deferral logs `medical crate permitted` / `medical crate reached` once per bot and crate; `ammo_policy.lua` logs `grenade refill from ammo pickup` when an ammo pickup refills a throwing-knife style blitz
22b. Communication-wheel response (#56, via `com_wheel_response.lua` + `settings.lua` + resource policy hooks):
    - hooks `Vo.on_demand_vo_event` through a class-table hot-reload sentinel on `scripts/utilities/vo`, so vanilla and ForTheEmperor wheel events share one cheap Solo Play-safe detection point
    - MVP scope is intentionally narrow: `com_cheer` temporarily overrides the resolved behavior preset to `aggressive`, while `com_need_ammo` and `com_need_health` set short-lived human request flags that `ammo_policy.lua` and `healing_deferral.lua` treat as stronger-than-reserve deferral signals; `pocketable_pickup.lua` also treats them as immediate deploy commands for matching carried ammo/medical crates
    - the bridge is user-toggleable (`enable_com_wheel_responses`) and resets its transient request state on `GameplayStateRun` entry so one mission's wheel traffic cannot bleed into the next
    - no fake location/pathing orders ship here; `Need Help`, `location_this_way`, and similar world-marker flows remain out of scope until BetterBots has a real movement-directive layer
22c. Material pickup (#121, via `material_pickup.lua`, `enable_material_pickup`, default on):
    - vanilla bots only loot health, ammo and `pickup_component.mule_pickup`; this module hands an idle bot a plasteel/diamantine pickup (group `forge_material`) through the mule slot, so vanilla `_refresh_destination` paths to it and the bot's own `loot` interact action collects it through the plain `PickupInteraction` (no interaction patch)
    - `bootstrap.lua` loads it right after `mule_pickup.lua` and wires `Settings.is_feature_enabled("material_pickup")`, `material_pickup_radius`, `pickups_require_tag`, `SmartTagOrders.pickup_recently_tagged` and local Solo Play host detection through `init`
    - hook_safe `BotGroup._update_pickups`, installed from the shared `group/bot_group` `hook_require_now` callback in `BetterBots.lua` after `MulePickup`, so tomes and pocketables claim their bots first. Each call validates current assignments (cleared on despawn, combat or a 20 s timeout; a timed-out pickup is skipped for 30 s) and every 1.5 s scans: one `Broadphase.query` on the `forge_material` category around each living human (15 m leash), then a greedy nearest-pair assignment of pickups within the radius slider to idle bots (walking/sprinting/jumping/falling, no other mule pickup, ammo/health pickup or pickup order, no ally needing aid, no target enemy within 10 m or aggroed enemies within 5 m) whose follow position is within 20 m of the pickup
    - hook_safe `PickupSystem.register_material_collected` (registered through `MaterialPickup.register_hooks()` with `hook_require_now`): releases the assignment and logs bot collections
    - smart-tag route: `smart_tag_orders.lua` classifies `forge_material` tags as family `material` and reserves them through `MaterialPickup.can_assign_tagged`/`assign_tagged`, which skip the radius slider and the human leash but keep every other eligibility rule; `pickup_require_tag` gates proactive scans like the other pickups
    - materials only pay out with an offline reward backend such as FullSolo; in plain Solo Play a collected material only raises the tactical overlay tally
22d. Bots as teammates (via `bot_teammates.lua`, `enable_bot_capture_zones` and `enable_bot_mortis_boons`, both default on, local Solo Play host only):
    - `bootstrap.lua` loads it after `material_pickup.lua` and wires both feature gates and local Solo Play host detection through `init`; `BotTeammates.register_hooks()` installs four `hook_require_now` callbacks (capture extension, horde mission buffs manager, selector, handler), each with a class sentinel
    - capture zones: `mod:hook` on `MissionObjectiveZoneCaptureExtension.players_inside_status` reimplements the vanilla body without the `is_human_controlled()` filter, so bots count toward the zone, the `require_half_playes` total and the HUD counter. The returned in-zone count is capped at 4 because `_progress_active` indexes `PROGRESSION_PER_PLAYER_AMOUNT` (four entries) with it; the fulfil check uses the real count. With the gate off or outside a Solo Play host the vanilla body runs
    - Mortis Trials boons: the horde buff code loops `human_players()`, returns early for bots, and keys its persistent data by `account_id()`, which bots lack. Each bot runs through that code as a proxy (`account_id` → `bb_bot_<unique_id>`, `is_human_controlled` → true, everything else falls through to the bot), cached in a weak table. Hooks on the selector's `*_for_all` methods and the handler's `give_buff_to_all`/`remove_buff_from_all` add a bot pass after vanilla; `_manage_player_spawn`, `give_buff_to_player` and `remove_buff_from_player` turn a raw bot into its proxy, so spawn catch-up and mutator buffs reach bots too
    - a bot's pending choice resolves at once through `player_selected_buff_choice` with a random option. `send_choice_options_to_player` and the notification methods return early for proxies, because bots share the host peer and the host branches would open the bot's choice on the human's screen and overwrite the human's active family
    - `check_if_all_players_chosen_family` is skipped during the bot pass: it fires the wave-one level events, and `have_all_players_chosen_family` loops humans only, so wave one still waits for the human's family pick
    - coop missions build the base `MissionBuffsManager`, so the boon hooks only act on `HordeMissionBuffsManager`
    - `scripts/patch-check.sh` pins the vanilla `players_inside_status` body, the speed table, the human-only loops and gates, the account-id keying and the host-peer branches
23. ADS fix for T5/T6 bots (#35, via `gestalt_injector.lua`):
    - hook `BotBehaviorExtension._init_blackboard_components`: injects default `bot_gestalts` (`ranged = "killshot"`, `melee = "linesman"`) when profile omits them
    - without this, engine falls back to `"none"` gestalt which disables aim-down-sights
24. Bot sprinting (#36, via `sprint.lua`):
    - hook `BotUnitInput._update_movement`: sets `hold_to_sprint`/`sprinting` inputs after vanilla movement
    - sprint conditions: catch-up (>12m from follow target), ally rescue, traversal (no enemies)
    - hard suppression near daemonhosts (<20m) to avoid triggering anger via `sprint_flat_bonus`
24a. Movement safety / hazard avoidance (#107, via `hazard_avoidance.lua` and `sprint.lua`):
    - hook `HazardPropExtension.set_current_state`: when a hazard prop enters `triggered`, logs the vanilla threat origin (`POSITION_LOOKUP`), broadphase position, `c_explosion` position, radius, and timer so fused-barrel offset issues are visible in one log
    - emits a buffered BetterBots AoE threat from the barrel `c_explosion` node when available, using the explosion template radius plus `hazard_avoidance_buffer`
    - hook `BotGroup.aoe_threat_created`: after vanilla evaluates the threat, logs per bot whether the AoE threat was accepted, skipped because an existing later threat won, or missed because vanilla did not store an escape direction
    - `sprint.lua` owns the existing `BotUnitInput._update_movement` hook and forwards post-vanilla movement state to `hazard_avoidance.lua`, which logs when `BotUnitInput` actually consumes an AoE threat for movement
    - applies a conservative ledge endpoint guard after vanilla movement: projected short movement that fails nav continuity or drops too far cancels pending dodge only. Ordinary movement fails open because the coarse nav/drop probe misclassifies stairs and downhill traversal.
    - daemonhost keepout steering remains in `sprint.lua` because it reuses the per-frame non-aggroed daemonhost scan; bots inside a tight movement radius get a distance-weighted movement bias away from the daemonhost, bots inside `daemonhost_keepout_distance` suppress risky actions, and sprint suppression still uses the wider 20m anti-aggro radius. The scan uses the bot side's known enemy relation list plus `Managers.state.minion_spawn:spawned_minions()`, not just active `ai_target_units`, so passive daemonhosts can still be treated as known hazards before they become bot AI targets.
24b. Friendly zones and formation spacing (#120, #117, via `friendly_zones.lua` + `formation_spacing.lua`):
    - hook_safe `BotGroup._update_move_targets` (in the shared `group/bot_group` callback): after vanilla writes each bot's `follow_position`, the highest-priority unexpired move override replaces it. API: `set_move_override(bot, position, reason, priority, expires_t)`, `clear_move_override(bot, reason)`, `active_move_override(bot, t)`; one entry per reason per bot. A player hold order (`BotBehaviorExtension.hold_position`) always wins, and revive, priority targets, ally aid, mule, health and ammo pickups keep outranking the follow point in vanilla `_refresh_destination`
    - zone seeking (`enable_zone_seeking`, default off) is the first client (`ZONE_REASON = "zone"`, `ZONE_PRIORITY = 10`): an idle bot's follow point moves to the nearest edge of an active friendly zone (dome, wall, Arbites drone, Stimm field, Sisters banner) within 7 m of the followed player, below the 8 m coherency radius. A close enemy (6 m), a hold order, a revive, combat or a pickup releases it at once; re-entry waits 3 s. Zones are matched to the bot's side through `SideSystem.side_by_unit`. The medicae crate, Skitarii personal field, Sisters buff drone (enemy relation only) and Zealot chorus are not zones
    - formation spacing (`formation_spread_m`, 3-6 m, 3 = vanilla): hook `BotGroup._find_destination_points` re-runs the vanilla fan with a larger range, because `DESTINATION_POINTS_RANGE = 3` is a file-local upvalue; at 3 m the original runs untouched. The cap stays under the 8 m coherency radius
24c. Cover seeking (`cover_seeking.lua`, `enable_cover_seeking`, default off):
    - vanilla cover seeking is dead in 1.14.3: `BotBehaviorExtension._update_cover` walks `cover_data.threats`, but nothing writes that table (init at `bot_behavior_extension.lua:31`, reads at `:506-507` only)
    - hook `BotBehaviorExtension._update_cover` (in the shared `bot_behavior_extension` callback): fills `threats` with aggroed minions within 40 m whose running BT action is a shoot action, refreshed every 0.3 s, lingering 3 s. Threats are withheld while the bot has melee pressure (2+ enemies), an ally to aid, a priority target or an interaction, so cover never outranks those
    - hook `BotBehaviorExtension._find_cover`: keeps vanilla's occluded spawn point when it is close to the bot and inside coherency; otherwise scores navmesh points around the bot and its follow point by how many shooters a static raycast hides them from, distance from the bot and distance from the followed player. Perf tags `cover_seeking.refresh_shooters`, `cover_seeking.fallback_search`
25. VFX/SFX bleed fix (#42, via `vfx_suppression.lua`):
    - hook `PlayerUnitAbilityExtension.init`: sets `is_local_unit = false` in the equipped ability effect scripts context for bot units
    - hook `PlayerUnitVisualLoadoutExtension.init`: sets `is_local_unit = false` in the wieldable slot scripts context for bot units
    - hook `CharacterStateMachineExtension.init`: sets `_is_local_unit = false` for bot units
    - wraps `start()` of owner-gated effect templates (`OWNER_GATED_EFFECT_TEMPLATE_PATHS`, via `hook_require_now` + `hook_safe`): these templates set `template_data.is_local_unit = not player.remote` and gate their `update`/`stop` on it, and they start through `EffectTemplatesHandler` outside the ability effect-script context. For a bot owner the wrap flips `is_local_unit` to false after `start()`, so `update` never spawns the effect. Covered: `companion_servo_skull_aim_on_ground_effect` (the servo-skull order's ground decal, started by `MultiTargetingActionModule.start`); the other templates under `scripts/settings/fx/effect_templates/` don't gate on the owner
    - hook `LagCompensation.rewind_miliseconds` (`scripts/utilities/lag_compensation`, via `hook_require_now`): returns 0 for a bot on the server whose caller passed `is_local_unit = false`. The flag above makes engine code treat the bot as a remote client: `MeltagunBeamEffects` passed it on and `LagCompensation` called `lag_compensation_rewind_ms`, which only `RemotePlayer` defines, so a Sister bot firing its meltagun crashed the host. A bot runs on the host, so vanilla never rewinds it. `scripts/engine_api_check.lua` (surface 5, `NON_LOCAL_BOT_CONTEXTS`) fails `patch-check` on any other call from these scripts that reaches a `RemotePlayer`-only method through unhooked functions
    - prevents first-person VFX/SFX (lunge screen distortion, lunge sounds, shout aim indicator, dash crosshair, item placement previews, servo-skull order aim decal, Wwise global state) from bleeding into human player's view in Solo Play
25a. Suppression LOS node crash guard (MFL87 Nexus report, via `suppression_guard.lua`):
    - hooks `scripts/utilities/attack/suppression` through `hook_require_now`
    - wraps `Suppression.apply_suppression` and `Suppression.apply_area_minion_suppression` only when the attacking unit lacks `enemy_aim_target_03`, preserving the normal direct path for ordinary player/minion units
    - catches only the vanilla `suppression.lua` `UnitApi node failed` crash after suppression side effects have already run; unrelated suppression failures rethrow
25b. Stimm Field teardown crash guard (Nexus report on v1.2.1, via `airlock_guard.lua`, unconditional):
    - hooks `scripts/extension_systems/proximity/side_relation_gameplay_logic/proximity_broker_stimm_field` through `hook_require_now`, with a class-table sentinel alongside the existing `DoorExtension.teleport_bots` airlock guard
    - wraps `ProximityBrokerStimmField._make_linger`: when the unit's stored buff extension already carries `class()`'s `__deleted` flag (read with `rawget`, since any other read raises), it drops the unit's proximity entry and logs `stimm_field_guard:make_linger` instead of calling `remove_externally_controlled_buff_with_linger` on the destroyed object; live extensions run the vanilla linger unchanged
    - see `docs/dev/known-issues.md` #4 for the source trace
26. Melee attack selection bias fix (#52, via `melee_attack_choice.lua`):
    - hook `BtBotMeleeAction.enter` and `BtBotMeleeAction._choose_attack`; export the defend-suppression predicate into `poxburster.lua` so the existing single `_should_defend` hook owns both poxburster push setup and general melee attack-commit suppression
    - adds a light-attack tie/bias for unarmored horde targets so wide-arc heavies stop winning every mixed-trash engagement by default, while armored targets still preserve penetrating heavy preference
    - suppresses vanilla's blunt `num_melee_attackers() > 0` defend gate for low-count pressure against high-value armored commit targets when the current target is not actively attacking the bot
    - also caches weapon-special metadata on enter and prepends `special_action` for supported melee families
    - 1H power swords arm broadly in live combat windows (including multi-target non-elite pressure), Zealot 2H power swords resolve both `toggle_special` and `toggle_special_with_block`, 1H force swords stay targeted at elite/special/monster/super-armor value, 2H force swords instead require at least 10 stored special charges and an unarmored horde window, thunder hammers widen to armored/heavy elites plus captain/monster/boss, chain-family `toggle_special` weapons stay armor/heavy biased, ordinary human/Ogryn power mauls arm for high-health or armored targets, Ogryn `ogryn_club_p1_m2/m3` latrine shovels fold for high-health or armored targets, and direct combat axe/sword/knife plus Ogryn club/pickaxe/combat-blade specials use the same high-value target gate
    - guards the crash reported in #116: vanilla `_choose_attack` scores every `pairs` entry of `weapon_template.attack_meta_data`, so a plain string field (a ranged template's `unaim_action_name = "action_unzoom"`, shipped by `bot_lasgun_killshot` and injected onto player ranged templates by `ranged_meta_data.lua`) either wins the scoring and crashes `_calculate_melee_range` on `attack_meta_data.max_range`, or crashes the scoring loop itself on `attack_meta_data.arc > 1` once the bot is outnumbered. When BetterBots' melee improvements are off, the hook hands vanilla only the subset of entries it can actually score (via a temporary `scratchpad.weapon_template` proxy, under `pcall`) and then normalizes the result; every returned metadata table is guaranteed a valid `action_inputs` list and a numeric `max_range`, falling back to the default light attack
26a. Extended melee specials and parry (#33, #43, `enable_extended_weapon_specials`, `enable_parry_specials`, default on):
    - new `melee_attack_choice.lua` families: `chainsword_2h_rip`, `sister_sword_stab`, `transonic_knife_jab`, `combat_shovel_fold`, `crowbar_stance`, `powermaul_charged`, `maul_2h_shout`, `powermaul_shield_bash`, `special_heavy_moveset`, `dual_shivs_throw`
    - parry and Ogryn slab brace (`parry`, `slab_brace` defense families): hooks `BtBotMeleeAction._update_start_defend` and `_stop_defend` in `install_melee_hooks` (shared `bt_bot_melee_action` installer) call `try_start_defense_special` / `stop_defense_special`; logs `melee defense special started` / `defense special ended`
    - not built: flashlights, forcestaff stab, `ogryn_gauntlet` special, transonic sword stance, stub pistol twirl, needle pistol chem cycle
27. Melee attack metadata injection (#23, via `melee_meta_data.lua`):
    - patches `WeaponTemplates` through `mod:hook_require_now`: auto-derives and injects `attack_meta_data` for all melee weapons even if another mod required the templates first
    - traverses action graph: `start_attack` → `allowed_chain_actions` → light/heavy action → `damage_profile`
    - classifies `arc` from `cleave_distribution` (0/1/2) and `penetrating` from `armor_damage_modifier[armored]` (threshold ≥ 0.5)
    - feeds the BetterBots `_choose_attack` replacement with weapon-specific arc/penetration data instead of leaving bots on the vanilla light-only fallback
    - syncs with `enable_melee_improvements`: disabling the setting removes BetterBots-injected melee metadata from the live weapon templates so bots truly fall back to vanilla behavior
28. Ranged weapon `attack_meta_data` injection (#31, via `ranged_meta_data.lua`):
    - auto-derives `attack_meta_data` for player ranged weapons where `bt_bot_shoot_action`'s hardcoded fallback chain (`action_shoot` → `start_input` → `"shoot"`) produces invalid input names
    - scans `action_inputs` for `action_one_pressed` (fire), `action_two_hold` (aim), `hold_input` combos (aim-fire)
    - runs through the same `WeaponTemplates` `hook_require_now` installer as melee metadata so load order with sibling mods cannot skip the patch
    - syncs with `enable_ranged_improvements`: disabling the setting restores any BetterBots-injected or patched ranged metadata fields on the live weapon templates
29. Sustained-fire hold bridge (#87, via `sustained_fire.lua`):
    - `weapon_action.lua` owns the single `PlayerUnitActionInputExtension.bot_queue_action_input` hook and forwards successful `weapon_action` requests to downstream observers rather than letting multiple modules hook the method independently; `weapon_action_logging.lua` owns diagnostic queue context/logging used by that hook
    - `SustainedFire.observe_queued_weapon_action(...)` remains one observer, and `ranged_special_action.lua` now shares the same seam for shotgun special-shell preload tracking
    - the same hook also exposes a narrow rewrite seam before the queued input is forwarded, so `ranged_special_action.lua` can rewrite supported shotgun fire requests into `special_action` without owning the engine hook itself
    - `BetterBots.lua` owns the single `hook_require_now("...bot_unit_input")` callback and installs both sprint + sustained-fire hooks together, avoiding DMF same-path clobbering inside one mod
    - `BetterBots.lua` also owns the shared `hook_require_now("...group/bot_group")` callback for healing deferral, mule pickup, material pickup, hazard diagnostics, friendly zones and formation spacing, and wraps hook-require registration with a duplicate-path guard so same-path registrations fail loudly instead of silently clobbering each other
    - `BetterBots.lua` owns the `hook_require_now` callbacks for the three game-mode paths (`game_mode_coop_complete_objective`, `game_mode_expedition`, `game_mode_survival`) as well. One dispatcher per path marks the class with a load-token sentinel, then calls `BotCompensation.install_game_mode_hooks` (coop and expedition) and `SkillAdaptation.install_game_mode_hooks` (all three). Before this, skill tracking and bot compensation each registered the coop path and the duplicate guard stopped BetterBots from loading on a cold boot
    - hook `BotUnitInput.update`: cache the live bot unit on the input object so later low-level injection knows which unit it is driving
    - hook `BotUnitInput._update_actions`: inject raw hold inputs (`action_one_hold` for most full-auto/stream paths, `action_two_hold` for Purgatus flame charge) while sustained state is fresh
    - scope is execution-only: it respects the current `attack_meta_data` path choice and does not decide ADS vs hipfire vs brace
    - supported templates: flamer, Purgatus, recon lasguns, infantry autoguns, braced autoguns, autopistol, dual autopistols, bolter hipfire, Ogryn heavy stubbers, and rippergun braced fire
    - cross-references with `actions` via `start_input` to find correct action names
    - only injects when vanilla fallback would fail; standard weapons (lasgun, autogun, bolter, flamer) are skipped
    - also injects vanilla-style `aim_at_node = { "j_head", "j_spine" }` for allowlisted weakspot families (lasguns, autoguns, bolters/bolt pistols, stub revolvers, plasma guns, and both twin-linked `ogryn_heavystubber_p1_*` and single `ogryn_heavystubber_p2_*` heavy stubbers) when the template leaves `aim_at_node` unset (#91 MVP)
    - fixes plasma gun (`shoot_charge`), force staff (`shoot_pressed` → `rapid_left`), and other exotic fire paths
29a. Ranged weapon specials (#33 follow-up, via `ranged_special_action.lua` + `weapon_action.lua`):
    - rewrites queued `shoot_pressed` / `zoom_shoot` inputs into `special_action` for the verified `ranged_load_special` shotgun families only (`shotgun_p1_m1/m2/m3`, `shotgun_p4_m1/m2`)
    - rewrites queued close-range rippergun fire into `stab` for `ogryn_rippergun_p1_m1/m2/m3` when the current target is inside the configured bayonet distance and is elite/special/captain/monster/boss or armored/super-armor; target-type hysteresis still lets close hard-armored melee targets flip to melee instead of trapping the bot in bayonet spam
    - rewrites queued close-range Ogryn heavy-stubber p1 `shoot` fire into `stab` and thumper `shoot_pressed` fire into `bash` under the same target-value policy, controlled by the separate ranged-bash distance slider
    - rewrites verified one-step human ranged bashes/pistol whips (`autogun_p2`, bolters, bolt pistols, flamer, laspistol, stub revolver, dual autopistols) under the same close-range target-value policy
    - rewrite policy is target-value driven: visible elite/special/captain/monster/boss or armored/super-armor target required; `shotgun_p2_m1`, autogun p3, force-staff stabs, flashlight variants, mauls, and other hold/release or non-combat specials are still out of scope
    - state is tracked per bot unit so BetterBots can log both shell-arm and shell-spend with the current target breed name, which is the validation signal for “loaded and used on something worthwhile” versus “loaded and wasted on trash”
    - rippergun bayonet and direct ranged-bash support are single-step: successful queueing logs `queued rippergun bayonet ...` or `queued ranged bash ...` with template, target breed, bot slot, and original fire input
    - the Sisters' Stakethrower (`crossbow_p1_m1`) follows the shotgun arm/spend state: a shot at the same target-value set becomes the faith-paid `special_action` bless only when the engine accepts the input (`weapon_system:action_input_is_currently_valid`, which covers the loaded clip, the armed bolt and the cost) and `shared_rules.faith_after_cost_keeps_reserve` holds; it logs `queued bless for crossbow_p1_m1 ...`. Aimed shots qualify too: vanilla `_may_fire` waits for the hip input, so a `zoom_shoot` is queued only after `action_zoom` / `action_shoot_zoomed` end, when no action is running
29b. Extended ranged specials, Voidblast and reload translation (#33, #43):
    - `EXTENDED_RANGED_SPECIALS` in `ranged_special_action.lua` (`enable_extended_weapon_specials`) adds the families `stock_bash`, `shove`, `pistol_whip`, `bayonet` and `shield_bash` (galvanic rifle, meltagun, thumper m2/m3, phosphor pistol, lasgun p2, autogun p3, shotgun p2 m1/m3, shotpistol shield, arc rifle); hold-style specs log `ranged special windup` before `queued` / `released`
    - Voidblast charged fire (`enable_voidblast_charged_fire`, `voidblast_min_charge` default 75 %): `weapon_action_voidblast.lua` holds the charge until the minimum level, logging `voidblast charge queued` / `ready`
    - `weapon_action.lua` translates a queued `reload` into `reload_pressed` when the template accepts only the latter (vanilla bug on `shotpistol_shield_p1_m1`, unconditional), next to the existing warp-weapon `reload` → `vent` translation
30. Melee target selection distance penalty (#19, via `target_selection.lua`):
    - hook `BotTargetSelection.slot_weight` during melee scoring
    - penalizes melee score for distant special enemies (>18m) when bot has sufficient ranged ammo (>50%) so ranged engagement wins instead of a long chase (#19)
    - hook `BotTargetSelection.monster_weight` to restore vanilla monster weight when the boss/miniboss blackboard says it is explicitly aggroed on this bot, even if nearby trash would normally zero the weight (#18)
    - in the same `BotTargetSelection.opportunity_weight` hook as the #48 player-tag boost, adds +2 to the common score of enemies an Arbites bot marked itself with the Execution Order keystone (the bot's own `adamant_execution_order` buff `template_data.targets`, read through `BuffExtensionBase._buffs` and `Buff:template_data()`); other bots get no bias because only the marker's kills proc the keystone. The buff reference is cached per bot (weak keys) and rescanned every 5s only while absent. Gated on `enable_smart_targeting`
31. Target-type hysteresis (#90, via `target_type_hysteresis.lua`):
    - hooks `BotPerceptionExtension._update_target_enemy` after vanilla target selection writes `perception_component`, leaving BT and weapon actions untouched
    - recomputes melee vs ranged scores with the same `BotTargetSelection` primitives, then applies a small current-type momentum bonus plus a score margin before allowing a type flip
    - stabilizes `perception_component.target_enemy_type` on both full reevaluation and current-target-only rescoring, reducing 0.3 s melee/ranged swap thrash on close scores
    - when the bot has an explicit anti-armor secondary family (plasma, bolter/bolt pistol, helbore, stub revolver, heavy stubber, galvanic rifle), lifts the ranged score above melee for Mauler/Bulwark/Crusher targets at that family's policy distance so vanilla `killshot`'s `-5` armored-elite ranged weight does not force a long melee chase
    - suppresses close-range ranged-family and anti-armor ranged holds under immediate melee pressure (configured default: 2.5m; poxbursters use at least 3m so the poxburster melee-push path can run)
    - suppresses the generic close-range ranged-family hold for hard-armored targets unless an explicit anti-armor ranged policy is active, so heavy stubbers below their anti-armor minimum and unsupported families like ripperguns can still swap to melee instead of staying ranged for point-blank specials
    - logs `type flip ...` on real transitions and `type hold ... over raw ...` when hysteresis actively suppresses a raw flip
    - logs `anti-armor ranged family kept ranged target type ...` when the anti-armor target-type lift fires
    - keeps `target_enemy_type = "ranged"` while the bot's Precision Stance is active (`combat_ability.active` with `combat_ability_action.template_name == "cryptic_precision_stance"`), because the stance ends as soon as any slot other than `slot_secondary` is wielded; yields to melee under immediate melee pressure. Runs even with hysteresis disabled, gated on `enable_stances`; logs `stance_keep_ranged:<unit>` / `stance_melee_pressure:<unit>`
31a. Per-breed weakspot aim override (#92, via `weakspot_aim.lua`):
    - wraps `BtBotShootAction.enter` to cache the shooter unit on the scratchpad, then uses `_set_new_aim_target` for initial override application and `_aim_position` for live Bulwark/Crusher refresh
    - `weapon_action.lua` owns the `bt_bot_shoot_action` `hook_require_now` callback and forwards `BtBotShootAction` into `WeakspotAim.install_on_shoot_action(...)`; BetterBots's duplicate-path guard forbids a second registration from this module
    - `weapon_action_shoot.lua` normalizes BT shoot scratchpads and suppresses stale `aim` / `unaim` queue inputs when the live `weapon_action` template no longer accepts them, so post-swap melee/warp templates do not inherit old `zoom` traffic from an earlier ranged shoot scratchpad
    - `weapon_action_voidblast.lua` carries the Voidblast (`forcestaff_p1_m1`) charged-shot fixes without stealing weakspot-owned hook slots:
      - `_update_aim` provides scratchpad context plus temporary retarget freezing once a charge anchor exists and restores the forced target even if vanilla `_update_aim` throws
      - `_wanted_aim_rotation` replaces the live `action_charge` torso tracking with a locked target-root anchor plus a short flat-velocity lead while keeping vanilla's straight-look vertical aim
      - `_fire` forces the charged release through `trigger_explosion` when the p1 charge path would otherwise fall back to plain `shoot_pressed`
    - `_set_new_aim_target` post-hook pins `scratchpad.aim_at_node` from the static `BREED_WEAKSPOT_OVERRIDE` map (#92, 15 breeds): `j_spine` where a super-armored helmet sits over a softer body (Scab Mauler, plasma gunner, both twin captains, Ogryn houndmaster, armored hound) and `j_head` where the body is armored and the head is softer or the only weakspot (Crusher, Rager, Reaper, cultist gunner and shocktrooper, Scab grenadier, radio operator, Scab melee). Bulwark gets `j_head` only when the shield is open or the bot is outside its 70° blocking cone. Breeds with uniform armor keep vanilla's random `j_head` / `j_spine` pick
    - an `_aim_position` wrapper re-evaluates the stateful Bulwark case (shield exposure) while the target stays locked, so turning or shield-state changes update live instead of going stale for the rest of the burst; when the exposure disappears or the bot retargets away, BetterBots restores the cached baseline so overrides do not leak across targets
    - baseline capture is lazy: the first `apply_override` call snapshots the current `scratchpad.aim_at_node` / `aim_at_node_charged` **before** mutation. An `enter`-level post-hook would be too late because vanilla `enter` calls `_set_new_aim_target` (and therefore our post-hook) before it returns, which on a Mauler-first acquisition would stamp the baseline with the already-overridden `j_spine`
    - Bulwark exposure uses the engine's flat-ground block-angle model (`x/y` only, same 0.01 epsilon as `scripts/utilities/attack/block.lua:_calculate_block_angle`) rather than a full 3D angle, so stairs and ledges do not falsely mark a frontal shield as exposed
    - Crusher is a static `j_head` pin: uniform super_armor, the head is its only weakspot, and the rig has no back-of-head hit zone, so the old rear-arc proxy is gone. The issue's `override_bot_target_node` pins for Plague Ogryn, Beast of Nurgle and Pox Hound do not exist in 1.14.3
    - guards with `Unit.has_node` before assignment; when debug logging is enabled it emits one-shot warnings for Bulwark shield API drift (`weakspot_aim:shield_api_missing:<unit>`) and configured node drift (`weakspot_aim:missing_node:<breed>:<node>`), then falls back to the cached vanilla baseline
    - runtime cost: one breed lookup on target acquisition for all breeds, plus live facing/shield checks only for Bulwark while it remains the current target
31c. Ranged engagement, ADS policy and burst fire (#115, #41):
    - `ranged_engagement.lua` (`ranged_engagement_distance`, default 0 = vanilla): the `in_combat` node rolls `combat` against `follow`, and vanilla's combat utility falls to 0 at 30 m, so long-gun bots stopped shooting distant gunners. Hook `Utility.get_action_utility` floors the combat utility at the vanilla 10 m value (0.25) for ranged targets up to the slider distance, only for bots whose ranged weapon is not a close-range family. The `BtRandomUtilityNode.evaluate` hook that marks the active bot and blackboard for the `in_combat` node is shared with the debug combat utility diagnostics (34a)
    - per-family ADS policy (`enable_ranged_ads_policy`, `RANGED_ADS_POLICIES` in `ranged_meta_data.lua`): hipfire inside the family's hipfire or horde window, re-evaluated periodically on the same target (`hipfire instead of ADS`, `ADS re-evaluated`)
    - burst fire (`enable_ranged_burst_fire`, `weapon_action_shoot.lua`): full-auto families fire 0.6 s bursts with 0.6 s pauses at 15 m and beyond, never against monsters; a retarget ends the pause (`burst pause started`)
31b. Charge/dash nav validation (#13, via `charge_nav_validation.lua`):
    - shared validator runs only after a charge/dash heuristic already wants to fire; it is not part of `build_context()` and does not add per-frame GwNav queries
    - validates the launch endpoint the lunge will actually use: explicit ally aim for rescue charges, current targeted-dash enemy position for zealot dash variants, and `BotNavigationExtension:destination()` only as the fallback for directional charges
    - rejects launch endpoints inside the dormant daemonhost keepout zone before the GwNav ray query (`charge_nav=daemonhost_target_near`)
    - wired into `ability_queue.lua`, which validates before mutating rescue aim, so a blocked charge does not leave `BotUnitInput` stuck on the ally position
    - caches same-destination failures per bot for 0.5s; a refreshed destination bypasses the cache immediately, preventing repeated queries against an unchanged bad path while still allowing prompt retries after follow-path refresh
    - exposed through the `enable_charge_nav_validation` setting so users have a kill switch if Fatshark changes BotNavigationExtension or GwNav behavior before BetterBots catches up
32. Human-likeness Tier A tuning (#44, via `human_likeness.lua` + queue/leash integration):
    - resolves two DMF-driven profiles in `settings.lua`: `human_timing_profile` (`auto` / `off` / `fast` / `medium` / `slow` / `custom`) and `pressure_leash_profile` (`auto` / `off` / `light` / `medium` / `strong` / `custom`)
    - `auto` resolves independently from current mission difficulty: Sedition/Uprising → `slow`/`light`, Malice → `medium`/`medium`, Heresy → `fast`/`medium`, Damnation/Havoc → `fast`/`strong`
    - patches `BotSettings.opportunity_target_reaction_times.normal` from vanilla `10-20` to the selected timing profile (default medium = `2-4`), restoring the original values when timing is off; the patch reruns on load, on timing setting changes and on every `GameplayStateRun` entry so `auto` follows the new mission's difficulty
    - classifies fallback ability rules into `immediate`, `defensive`, and `opportunistic` jitter buckets; emergency/rescue/hazard rules still bypass jitter, defensive rules use the smaller defensive range, and opportunistic rules use the larger opportunistic range
    - scales BetterBots' effective melee engagement leash from the selected pressure profile (default medium = start at `12`, full at `30`, scale to `65%`, floor `7m`) instead of the old fixed half-leash model
32a. Skill adaptation and tracking (#122, via `skill_adaptation.lua`; `adapt_player_skill_mode` = `off`/`match`/`compensate`, default `off`; `enable_skill_tracking`, default on):
    - `bootstrap.lua` loads it after `human_likeness.lua` but initializes it before `HumanLikeness.init`, which receives `SkillAdaptation.reaction_factor` as the `skill_reaction_factor` dep; `adapt_player_skill_mode` is in `BetterBots.lua`'s timing setting ids, so a mode change re-patches `BotSettings`
    - hook_safe `StatsManager.record_private` (via `hook_require_now`, registered next to `BotCompensation.register_hooks()`): counts `hook_damage_taken`, `hook_damage_dealt`, `hook_knocked_down`, `hook_death` and `hook_assist_ally`/`hook_rescue_ally` (as revives) for the local human, and `hook_kill` for the whole team, with the human's kills split into elite/special/monster through the `Breeds` tags; the hook runs before the stats manager's tracking-state guard, so it sees stats the session does not track
    - the same hook counts the human's combat events: `hook_ranged_attack_concluded` (shots, hits, weakspot hits, kills; projectile launchers and chain lightning never report), `hook_sweep_finished` (melee swings, swings that hit, weakspot swings, heavies, enemies hit), `hook_dodged_attack` (split melee/ranged by attack type), `hook_blocked_damage`, `hook_toughness_broken`, and splits `hook_damage_taken` into melee, ranged and other by attack type. The counters live in tables keyed by the exported `PLAYER_COUNTERS` list (plus `team_kills`) because LuaJIT caps a function at 60 upvalues; the counting helpers take the counters table as an argument, so every player's events also go through them into `BotPerformance.counters_for(player)` (#125)
    - hook `MinionSpawnManager.spawn_minion` (a full `mod:hook`, since hook_safe cannot see the returned unit; returns the original result unchanged and does nothing while not tracking): for a special (breed tag `special`, not `monster`, read after `replacement_breed`) it stores the spawn time under the unit's `BLACKBOARDS` entry in a weak-keyed table. `hook_kill` finds that entry through `_attack_table.target_blackboard`; any kill retires it, and only the human's kills add a special clear time. The time starts at the director's spawn, so it includes the special's approach
    - `install_game_mode_hooks(GameMode)` hook_safes `_gamemode_complete` and stores the mission result (`won`/`lost`, else `unknown`). The game-mode dispatcher in `BetterBots.lua` calls it for `GameModeCoopCompleteObjective`, `GameModeExpedition` and `GameModeSurvival`
    - tracking runs while `enable_skill_tracking` or `enable_bot_performance_tracking` is on or the mode is not `off`; the reaction factor applies only in `match`/`compensate`. `start_mission()` on `GameplayStateRun` entry (before the timing patch) only activates in the real-mission game modes `coop_complete_objective`, `survival` and `expedition` (hub, prologue, shooting range and training grounds log `skill tracking skipped`) and only in missions this client hosts (`is_host_singleplay`, `bootstrap.lua` `local_solo_session`; a public match sees none of the kill, damage or result stats, so its records held zeros), captures mission name/label, challenge, resistance and circumstance, and seeds the score from the human's level (`level / 30`). `mod.update()` calls `SkillAdaptation.update()`, which does one time compare per frame and integrates once per second: windowed damage per minute against max health, decaying knockdown pressure and kill share (expected 1/4) give a performance term in [-1, 1], the score target is `prior + 0.35 * perf`, smoothed with a 60 s time constant; the score curve keeps at most 60 samples (the interval doubles when full)
    - `end_mission()` on exit returns a schema-v1 mission record (context, result, duration, score start/end/mean/min/max, kills, downs, deaths, revives, damage, the combat counts, samples) when the mission ran at least 30 s of tracked time, else nil, and resets state. `live_status()` returns the in-progress metrics for the dashboard, nil outside a tracked mission. Both carry the derived combat fields computed once here: `ranged_accuracy`, `ranged_weakspot_rate`, `melee_hit_rate` and `melee_weakspot_rate` stay nil below 10 samples in the denominator, `special_clear_s` (median) stays nil below 3 timed specials. None of the combat fields feed the skill score or the reaction factor
    - the factor maps score 0 -> 1.5 and score 1 -> 0.75 in `match` (reversed in `compensate`); when it moves by more than 0.05, `update()` returns true and `BetterBots.lua` re-runs `HumanLikeness.patch_bot_settings`. `human_likeness.lua` clamps the factor to 0.5-2 and multiplies the opportunity reaction times (rounded to whole seconds, capped at 20) and each ability jitter delay that is not bypassed by it
    - the factor only scales the human-likeness timing profile: with `human_timing_profile = off` the reaction times are restored to vanilla and jitter is not applied, so skill mode has no effect
32b. Skill history, report and dashboard (via `skill_history.lua`, `skill_report.lua`, `skill_dashboard.lua`, `skill_dashboard_view.lua`, `skill_dashboard_definitions.lua`):
    - `bootstrap.lua` loads `skill_report.lua` and `skill_history.lua` after `skill_adaptation.lua`, and `skill_dashboard_definitions.lua` and `skill_dashboard.lua` last. Init order: `SkillReport.init` (io/os from `Mods.lua`, `report_path` from SkillHistory, chat echo; `open` runs `start "" "<path>"` through `os.execute` because `Application.open_url_in_browser` ignores `file://` URLs), `SkillHistory.init` (`is_enabled` = `skill_tracking` or `bot_performance_tracking`, cjson encode/decode, `write_report` = `SkillReport.write`), then `SkillDashboard.init` (`records` = `SkillHistory.records`, `SkillAdaptation.live_status`, the tracking gate, the definitions)
    - on `GameplayStateRun` exit `BetterBots.lua` passes the `end_mission()` record to `SkillHistory.append`, a no-op with tracking off. History lives in `%APPDATA%/Fatshark/Darktide/betterbots_skill_history.json` (`{ "v": 1, "records": [...] }`, falls back to `./dump/`), capped at 500 records with `samples` kept on the newest 50. Saves write a temp file and rename it; an unreadable file is moved to `.bak` on the next save. Each save rewrites `betterbots_skill_report.html` next to it
    - `skill_report.lua` renders a self-contained HTML page (inline CSS/JS/SVG, works offline). Its combat section shows the last mission's aim, melee, special clear time, dodges/blocks/toughness breaks per minute and melee/ranged damage taken, then per-mission charts for aim, melee, defense per minute, damage taken by attack type and special clear time; missions recorded before combat tracking show as gaps. `/bb_skill_report` only opens the existing file in the browser; `lua scripts/render_skill_report.lua` renders a synthetic history to `/tmp/bb-skill-report.html` for development
    - `skill_dashboard.lua` registers the view `betterbots_skill_dashboard_view` through `mod:add_require_path` and `mod:register_view` (`state_bound`, `load_always`, `load_in_hub`, `game_world_blur` 0.6) and opens/closes it through `Managers.ui`. `/bb_skill` toggles it; the keybind toggle skips the press while chat has input focus. On failure (`ui_manager_missing`, `view_not_registered`, `open_rejected`) `/bb_skill` echoes the reason and the module logs `skill dashboard unavailable (<reason>)` once per reason
    - `SkillDashboardView` (BaseView subclass, primitive passes only, no texture package, panel 820 x 774 px) copies `SkillDashboard.snapshot()` into widgets twice a second: in a mission the live score curve, six mission tiles and six combat tiles; everywhere else the end score of the last 20 missions, the six combat tiles of the latest record, the last 5 missions and a trend arrow. The combat tiles are ranged accuracy, ranged weakspots, melee hit rate, dodges/blocks, toughness breaks and special clear time; a nil ratio or a field an older record lacks shows `-`. Esc closes it
32c. Bot performance records (#125, via `bot_performance.lua`; `enable_bot_performance_tracking`, default off):
    - `bootstrap.lua` loads it after `skill_adaptation.lua` and passes it as the `bot_performance` dep to `SkillAdaptation`, `AbilityQueue`, `ItemFallback`, `GrenadeFallback`, `ReviveAbility` and `ChargeTracker`. Either `skill_tracking` or `bot_performance_tracking` turns on mission tracking (`SkillAdaptation` `is_tracking_enabled`, `SkillHistory` `is_enabled`); the dashboard keeps the `skill_tracking` gate
    - `SkillAdaptation` drives it: `start_mission()` in a real mission (the module reads its own gate there, so a toggle change applies from the next mission), `tick(t)` on each 1 s tracking tick, and `end_mission()` before the record is built; a saved record carries the result as `bot_performance`. `_on_stat` counts every player's stat events into `counters_for(player)` through the same helpers as the human's record; the human's table only feeds the team sums
    - `record_queued(unit, "combat"|"grenade", rule)` runs right after each `bot_queue_action_input` in `ability_queue.lua` (template abilities), `item_fallback.lua` (the item's start input, not the wield), `grenade_fallback.lua` and `revive_ability.lua` (rule `revive_<interaction type>`). `ChargeTracker.handle` calls `record_consumed(player, kind)` for each bot charge. A blitz without charges (`max_charges = 0`: Smite, Chain Lightning) never reaches `ChargeTracker`, so `grenade_runtime.lua` calls `record_cast(unit, "grenade")` when the grenade fallback confirms its action, and `record_cast` counts only for such abilities. Chain Lightning's charged action runs during the hold, so the `wait_throw` stage already watches for it (`note_confirmation_action`); a cast seen there counts even when the engine has switched back by the first `wait_unwield` tick (three of seven released sequences in the 2026-12-12 tower run ended that way, uncounted before). A slot's last queued rule stays pending until the next queue, so every charge of a burst (Assail, knives) counts toward it; charges before the slot's first queue count under `none`
    - each spent charge opens a 10 s window, closed on the next tick, that adds the bot's kills, damage dealt and taken and the team's kills and damage taken to the rule's `after` sums; windows still open at mission end are dropped, so `after.n` counts full windows
    - `SkillAdaptation` starts it only in missions this client hosts: in a Fatshark-hosted mission the bots are vanilla and this client holds husk extensions for them, whose `can_use_ability` raises
    - the tick walks `Managers.player:players()`: once a bot's unit exists it records the identity (template from `profile._bb_template`, which `bot_profiles.lua` `resolve_profile` sets; source `betterbots`/`character`/`other`; archetype, level, talent count, talent names only without a template, weapon item names, equipped ability names), then adds a second to `ready_s` per slot while `can_use_ability` is true. A blitz without charges is always usable, so its `ready_s` stays nil (since record `v` 2)
    - `record_blocked(unit, "combat"|"grenade", rule)` runs from `ability_queue.lua`, `item_fallback.lua` and `grenade_fallback.lua` whenever a heuristic holds a ready ability; per slot and rule the record keeps the hold episodes and their length as `decision_blocks` (record `v` 3). The mission table also carries `betterbots_version`, `game_version` and `game_content_revision`. Format details in `docs/dev/logging.md`
    - the mission table holds `v`, `window_s`, the resolved preset, the scalar settings that differ from `Settings.DEFAULTS`, `autopilot` (devkit autopilot `is_active()` at mission start) and `bots`. A bot entry stays around 2 KB however long the mission runs, so the 500-record history cap bounds the file at a few MB. `skill_report.lua` strips `bot_performance` before embedding records, so the HTML report does not grow with it
33. Runtime perf measurement (`perf.lua`):
    - central recorder keyed by the `enable_perf_timing` mod setting
    - instruments BetterBots-owned hot hooks and the main bot update slice with per-tag timing buckets
    - `/bb_perf` prints and resets the current recording window instead of toggling recording state
    - `GameplayStateRun` exit auto-dumps the same report to the console log with `bb-perf:auto:` prefixes when the recording window contains sampled bot frames, so mission-end and quit paths leave a perf snapshot even when `/bb_perf` is forgotten without spamming hub-only startup transitions
34. Tiered debug log levels (#40, via `log_levels.lua`):
    - replaces boolean debug toggle with info/debug/trace dropdown
    - `should_log(current_level, call_level)` gates `_debug_log` calls by severity
    - backward-compatible: nil `call_level` defaults to `"debug"`
34a. Combat utility diagnostics (via `debug.lua`):
    - hook `BtRandomUtilityNode.evaluate` only for the bot tree's `in_combat` node and only performs expensive reads after `_debug_enabled()` passes; the same single `evaluate` hook serves the `ranged_engagement.lua` utility floor (31c)
    - logs the chosen branch/leaf, current utility scores, target type/distance, ally distance, and current weapon so close-range hesitation can be distinguished between utility choice (`follow` vs `combat`) and downstream action execution (`shoot`/`fight_melee`)
35. Shared rule tables (`shared_rules.lua`):
    - single source of truth for `DAEMONHOST_BREED_NAMES` and `RESCUE_CHARGE_RULES`
    - consumed by `ability_queue.lua` and `sprint.lua` to prevent cross-module drift
    - `FAITH_ABILITY_TIER` and `faith_slot_reserve(own, own_cost, other, other_cost, remaining, max)`: the Act of Faith slot reserve used by `heuristics_sisters.lua` (see 10)
    - `faith_after_cost_keeps_reserve(ability_extension, cost)`: the Sister faith reserve shared by `melee_attack_choice.lua` (Novitiate Blade and Blade and Shield bless preludes, family `sister_bless`) and `ranged_special_action.lua` (Stakethrower bless). A bless may only spend faith above the dearer per-use cost of the two Act of Faith slots
36. Default class-diverse bot profiles (#45/#63, via `bot_profiles.lua`):
    - hook `BotSynchronizerHost.add_bot`: resolve per-slot class setting → swap archetype, weapons, talents, cosmetics, blessings/perks, and the companion name (Arbites templates also carry the dog's cosmetic slots; vanilla bot profiles have neither, so the dog would render as the empty fallback item with a `<Missing Name>` nameplate)
    - hook `BotPlayer.set_profile` (#65): block lossy network-sync overwrite for BetterBots-resolved profiles (`_bb_resolved` sentinel). Tags profiles with `is_local_profile = true` to bypass 1.11+ `validate_talent_layouts` in `unit_templates.lua`
    - hook `ProfileUtils.bot_character_name` (via `hook_require_now` on `scripts/utilities/profile_utils`): vanilla bug fix, always on. The base game only lists `human` bot names, so Skitarius and Ogryn bots, the base-game `bot_cryptic_*` bots included, are named `<bot_character_name>`; BetterBots swaps that placeholder for a Skitarius designation or an Ogryn name, without repeats until the list runs out or `reset()` runs
    - talent trees: each resolved profile supplies `{ tier, target_slot, node_name }` talents, `{ tier, choice }` node selections, and the main and Stimm Lab point budgets. Since 1.14, BetterBots calls `PlayerTalents.add_archetype_base_talents` directly; the local parser no longer does it. Each bot starts with its own empty `runtime_talents` table. The Cartel Special reads selected node tiers and `expertise_points` to calculate its recharge.
37. Coherency-anchored engagement leash (#47, via `engagement_leash.lua`):
    - hook `BtBotMeleeAction._allow_engage`: dynamically inflate `override_engage_range_to_follow_position` based on combat context (already engaged → 20m stickiness, post-charge grace → 20m for 4s, under melee attack → 20m, ranged foray → 20m when ranged enemy targets bot)
    - hook `BtBotMeleeAction._is_in_engage_range`: extend approach range from 6m to 10m when engagement extension conditions hold
    - coherency-scaled base leash: `max(12m, coherency_radius + 4m)` via `UnitCoherencyExtension:current_radius()`, hard cap 25m (30m with always-in-coherency talent)
    - per-bot state in weak-keyed table with 1s coherency cache refresh
36a. User-authored bot profiles (#84, via `user_profiles.lua`):
    - reads `betterbots_profiles.json` from `%APPDATA%/Fatshark/Darktide/` (`./dump/` when APPDATA is unavailable) through `Mods.lua.io` and `cjson`, format v1 (field reference in the module header). Each profile is checked against its archetype, the archetype's talent trees and the weapon template registry and becomes a template shaped like a `bot_profile_templates.lua` entry; item catalog checks run when the bot spawns
    - `bootstrap.lua` loads it after `outfit_tiers.lua`, runs `UserProfiles.init` and `load()` before `BotProfiles.init`, which takes it as the `user_profiles` dep. `BetterBots_data.lua` appends each valid profile to every `bot_slot_N_profile` dropdown as `Custom: <name>` (value `user_<id>`) at load time, so new profiles need a game restart. No hooks, no setting
    - `/bb_profiles` lists loaded and skipped profiles; `/bb_profiles reload` re-reads the file. A slot whose profile is missing or failed its checks keeps the base-game bot
38. Team-level ability cooldown staggering (#14, via `team_cooldown.lua`):
    - pure state tracker: records activations per ability category, suppresses same-category activations from other bots within a time window
    - 3 categories: `taunt` (8s window), `aoe_shout` (6s), `dash` (4s) — roughly half the ability cooldown
    - stances and grenades excluded: stances are self-buffs (independent benefit), grenades are consumable charges (no regeneration)
    - emergency overrides bypass suppression: `psyker_shout_high_peril`, `zealot_stealth_emergency`, `ogryn_charge_escape`, any `_ally_aid` rule
    - gated by `enable_team_cooldown`; recording happens in the `consume_ability_usage_cost` hook and suppression runs in `ability_queue.lua`
    - reset on game state change (hot-reload safe)

## DMF module loading pattern

- Load BetterBots-local modules only in `scripts/mods/BetterBots/BetterBots.lua` via `mod:io_dofile("BetterBots/scripts/mods/BetterBots/<name>")`.
- Do not call `require("scripts/mods/BetterBots/...")` from leaf modules. DMF's in-game loader does not resolve those paths reliably, even if local tests pass.
- Do not call `dofile("scripts/mods/BetterBots/...")` from leaf modules for shared helpers. That path can also fail under DMF resource loading.
- Share common tables/functions by dependency injection through `init({...})` and `wire({...})`. `shared_rules.lua` and `bot_targeting.lua` are the canonical examples.

## Hook registration: consolidation + idempotency

DMF dedupes hook registrations by `(mod, obj, method)`. A second `mod:hook` / `mod:hook_safe` call from the same mod on the same method is silently discarded, and emits `WARNING (hook_save): Attempting to rehook active hook [...]`. Two consequences follow.

**Rule 1: one hook per (obj, method) per mod.** When multiple features need to observe or wrap the same engine method, consolidate them under a single dispatcher hook in `BetterBots.lua`. Each feature module exposes a plain callback (for example `Poxburster.post_update_target_enemy`, `MulePickup.on_refresh_destination`) and the dispatcher pcall-invokes each one in turn. Current consolidated dispatchers:

| Engine method | Features dispatched | Dispatcher location |
|---|---|---|
| `BotPerceptionExtension._update_target_enemy` | `TargetTypeHysteresis`, `Poxburster` | `BetterBots.lua` `_install_bot_perception_extension_hooks` |
| `BotBehaviorExtension._verify_target_ally_aid_destination` | `ReviveAbility` rescue priority | `BetterBots.lua` `mod:hook_require_now(..., bot_behavior_extension)` callback |
| `BotBehaviorExtension._refresh_destination` | `MulePickup`, `ReviveAbility` | `BetterBots.lua` `mod:hook_require_now(..., bot_behavior_extension)` callback |
| `BotBehaviorExtension._update_cover`, `_find_cover` | `CoverSeeking` | same `bot_behavior_extension` callback (`CoverSeeking.install_behavior_ext_hooks`) |
| `BotGroup` (`_update_pickups_and_deployables_near_player`, `_update_pickups`, `init`, `_update_mule_pickups`, `aoe_threat_created`, `_update_move_targets`, `_find_destination_points`) | `HealingDeferral`, `MulePickup`, `MaterialPickup`, `HazardAvoidance`, `FriendlyZones`, `FormationSpacing` (in that order) | `BetterBots.lua` `mod:hook_require_now(..., group/bot_group)` callback |
| `BtRandomUtilityNode.evaluate` (`in_combat` node only) | `RangedEngagement` context (`set_evaluate_context`), `Debug.log_combat_utility` | `BetterBots.lua` `_evaluate_utility_node`, from the bare `mod:hook_require(..., bt_random_utility_node)` callback, which also calls `RangedEngagement.install_utility_hook` |
| `BotUnitInput._update_movement` | `Sprint`, `HazardAvoidance` movement safety | `sprint.lua` hook forwards to `hazard_avoidance.lua` |
| `BtBotMeleeAction` melee hooks | `MeleeAttackChoice`, `Poxburster`, `EngagementLeash` | `BetterBots.lua` shared installer, called by `mod:hook_require_now(..., bt_bot_melee_action)` |

**Rule 2: production `hook_require` registrations use `mod:hook_require_now`.** `mod:hook_require_now(path, callback)` registers the DMF `hook_require` callback and immediately replays the same installer when `package.loaded[path]` already has the engine module. It must not cold-`require()` the target, because DMF can execute the registered callback during that load and installer failures must not be swallowed as missing modules. Cached replay only accepts table modules; installer failures are warned and rethrown so cold-load and replay failures are visible in the console. This closes the load-order hole where another mod requires a shared engine path before BetterBots boots. The only bare `mod:hook_require` exception is `BtRandomUtilityNode`, which carries the combat utility diagnostics and the `ranged_engagement.lua` utility floor; losing it drops the floor (`ranged_engagement_distance`, default 0 = off) but no crash guard.

Leaf modules that can be unit-tested without the full BetterBots bootstrap should call a local `_hook_require_now(...)` helper that uses `_mod.hook_require_now` in production and falls back to `_mod["hook_require"]` for narrow test doubles. The helper must pass caller level `4` to preserve the real registration callsite and must warn before using the fallback. Do not add new production `mod:hook_require(...)` calls.

**Rule 3: every `hook_require` callback must be idempotent within a load and reinstall after a hot reload.** DMF re-fires every registered `hook_require` callback whenever any mod calls `require()` on the same path (not just on first load), so a callback must not stack wrappers while a single load is active. `Ctrl+Shift+R` is the opposite case: `dmf.hooks_unload()` restores every original engine function before `BetterBots.lua` re-executes, so the new load *must* install its hooks again. A boolean sentinel cannot tell those apart — it survives on the engine class table and permanently disables the installer, which is what left BetterBots running unhooked after a reload in #116. Guard pattern:

```lua
local SENTINEL = "__bb_<feature>_installed"
mod:hook_require_now("scripts/extension_systems/.../some_file", function(Target)
    if not Target or rawget(Target, SENTINEL) == M then return end
    Target[SENTINEL] = M
    -- hook / field mutation here
end)
```

The sentinel value is the current load's identity, not `true`: leaf modules store their own module table `M`, and `BetterBots.lua` stores its file-local `LOAD_TOKEN`. Both are fresh objects on every re-execution, so an in-load replay still dedupes while a reload reinstalls. The sentinel must live on the engine class table (`rawget(Target, SENTINEL)`), not in a module-level Lua local (`setmetatable({}, {__mode="k"})`), because module locals reset on reload while the engine class persists. Metadata patch bookkeeping that must survive hot reload uses `mod:persistent_table(...)` with weak keys.

**Rule 3b: raw field replacement must unwrap the previous load's wrapper.** `dmf.hooks_unload()` only restores functions installed through `mod:hook`/`hook_safe`/`hook_origin`. Fields we overwrite directly (condition tables, `Overheat.slot_percentage`, `BtBotInteractAction.enter`) still hold the previous load's wrapper when the new load runs, so reading `Target[key]` at install time would chain wrapper onto wrapper on every reload — extra pcall layers, doubled side effects, and logging routed into the dead load's closures. `BetterBots.lua` owns `_wrap_engine_field(target, key, make_wrapper)`, backed by a `mod:persistent_table("bb_engine_wrappers")` weak registry mapping each wrapper we installed to the value it wrapped. Install walks that chain down to the first non-BetterBots value, calls `make_wrapper(original)`, stores the result, and records it. Anything we did not install is taken as-is: if another mod owns the field now, its wrapper stays in the chain instead of being silently unwrapped and clobbered. The dep is named `wrap_engine_field` and goes to `suppression_guard.lua`, `weapon_action.lua`, `condition_patch.lua`, and `revive_ability.lua`; each keeps a local `_wrap(...)` helper that warns once and degrades to a plain re-wrap when the dep is missing (test doubles only), mirroring the `_hook_require_now` fallback in Rule 2.

`human_likeness.lua` patches plain values rather than functions (`BotSettings` reaction times), so there is nothing to unwrap; it takes `pristine_engine_value(target, key)` instead, a `mod:persistent_table("bb_pristine_engine_values")` snapshot of the first value seen per `(target, key)`, so toggling the feature off after a reload restores vanilla timings rather than our own patched ones.

Regression coverage:
- `tests/startup_regressions_spec.lua` loads the bootstrap harness twice against shared engine tables and asserts the second load *reinstalls* (hook registrations / install dispatch); two static checks over every module source require a per-load token on both the write and the read side of every install sentinel; a wiring test pins both registry deps; and one test drives the real `_wrap_engine_field` from `BetterBots.lua`, asserting it unwraps our own wrapper and refuses to unwrap a foreign one.
- `tests/suppression_guard_spec.lua`, `tests/weapon_action_spec.lua`, `tests/revive_ability_spec.lua`, `tests/condition_patch_spec.lua`, and `tests/human_likeness_spec.lua` each double-load their module against one engine table and assert the wrapper was replaced without stacking (single vanilla/dep call per invocation, live load owns the logging, `BotSettings` restores true vanilla reaction times).

**Rule 4: wrap optional pre-hook logic in `pcall` when the original is essential.** When a hook injects optional behavior *before* a critical engine action (revive interaction entry, rescue charge, etc.), an exception in the injected code must not prevent the original from running. A nil-component or unexpected-return error in `try_pre_revive` would otherwise leave a downed ally never rescued. Pattern:

```lua
local ok, err = pcall(M.optional_enhancement, unit, args)
if not ok and _debug_enabled and _debug_enabled() then
    _debug_log("module_error:" .. _unit_label(unit), _fixed_time(), "error: " .. tostring(err))
end
return orig_function(self, unit, args)
```

This rule applies when the injected logic is *optional enhancement* and the original is *essential gameplay* (revive, rescue, revive-related interactions, perils-of-the-warp achievement guard). Hooks where the injected logic *is* the primary behavior (for example the `condition_patch.lua` daemonhost wrappers that decide whether the melee/ranged condition may run) do not need this wrapper.

## Where behavior gates belong: three parallel ability paths

When adding a "don't fire X under condition Y" rule, identify which path the activation goes through before placing the gate. The three paths are mutually independent:

| Path | Driven by | Condition layer for new gates |
|---|---|---|
| Template-based combat ability (Tier 1/2) | `ability_queue.lua` from the `BotBehaviorExtension.update` dispatcher (the generated BT ability node cannot pass these templates) | `ability_queue.lua` |
| BT melee / ranged actions | `BtBotMeleeAction`, `BtBotShootAction` | BT condition wrappers (`conditions.bot_in_melee_range`, `conditions.has_target_and_ammo_greater_than`) |
| Grenade / blitz (Tier 3b) | `grenade_fallback.lua` state machine, **bypasses BT ability node** | Per-template heuristic in `heuristics.lua` / `heuristics_grenade.lua` |

A gate in `ability_queue.lua` does **not** cover melee/ranged BT actions, and neither covers `grenade_fallback`. The 2026-04-11 daemonhost-suppression bug landed because the v0.6.0 fix wrapped melee/ranged BT conditions only — `psyker_smite` then fired on a dormant daemonhost via `grenade_fallback` → heuristic → approve, with zero suppression log lines in the entire session.

Practical guidance:

- A gate that should affect *all three paths* is cleanest in `build_context()` (or a helper read by every per-template heuristic). Heuristics are read by both BT ability activation and `grenade_fallback`, so a context flag covers Tier 1/2/3 in one place.
- If a wrapper "isn't firing", grep the event logs for its dedicated dedup key first. Zero occurrences across a full session usually means the wrapper sits on the wrong path, not a throttle bug.
- For grenade-only or blitz-only rules, keep them in `heuristics_grenade.lua` rather than `condition_patch.lua`.

## Polymorphic change records: consumer-guard rule

The metadata injectors (`ranged_meta_data.lua`, `melee_meta_data.lua`, `meta_data.lua`) record per-template changes as structured records with a `mode` field. Two modes exist today:

- `"replace"` — the injector replaced the whole sub-table because it was empty/missing on first contact.
- `"fields"` — the injector recorded original per-key values for selective restoration. `change.original_fields` is **only** populated for this mode.

Any consumer function that reads mode-specific state (`change.original_fields[key]`, `change.replaced_value`, etc.) must early-return when the field is `nil` *or* when `change.mode` is the wrong mode. v0.11.0 crashed on startup (`ranged_meta_data.lua:342: attempt to index local 'original_fields' (a nil value)`) because `record_original_field` accessed `change.original_fields[key]` without that guard, on a load order where Tertium4Or5 had pre-set `attack_meta_data = {}` and the injector therefore took the replace path. Fixed in v0.11.2.

Rule when adding a new mode or a new consumer: every reader of `change.*` must guard on either the field's presence or `change.mode`. Add a regression spec that injects twice on the same template and exercises both the fresh path and the "already present" path.

## Grenade revalidation hysteresis (`opts.revalidation`)

`grenade_fallback.try_queue` evaluates the grenade heuristic twice per attempt: once at idle to decide "wield a grenade" and once after the aim window to re-check before releasing the throw. Both calls share `_evaluate_grenade_heuristic`. Density-gated templates (`_grenade_horde`, frag/box/fire/adamant) hard-gate at `num_nearby >= N`; across a ~0.5–1s aim window, `num_nearby` fluctuates as enemies move in and out of the bot's 5m proximity radius, so a strict re-check loses every throw to a transient one-enemy dip.

Mitigation: `_evaluate_grenade_heuristic` accepts `opts.revalidation = true`. When set, the dispatcher temporarily mutates `context.num_nearby = num_nearby + 1` for the duration of the call and restores the original value before returning. `grenade_fallback.lua` passes `{ revalidation = true }` only at the aim-window re-check. The relaxation is bounded to one enemy -- `0 -> 1` is still held by the heuristic itself. After the bot has already committed to an aimed throw, `grenade_fallback` treats a revalidation rule ending in `_hold` as a soft hold and continues the throw, while hard block rules such as `*_block_melee_range` still abort. The melee-range block itself gets the same kind of slack: the dispatcher sets `context.grenade_revalidation` for the call, and `heuristics_grenade.lua` then blocks at 3 m instead of 4 m, so a crowd closing in during the wield no longer cancels the throw (three Stunstorm aborts at 3.4-3.9 m in one 2026-12-12 mission).

When tuning grenade density thresholds in `heuristics_grenade.lua`, remember the effective revalidation floor is `threshold - 1`, not `threshold`. If you lower frag from 6 to 5, the revalidation check accepts throws at 4 nearby. Raise the initial threshold rather than relaxing the delta if that becomes too permissive. Test coverage: `tests/heuristics_spec.lua` `describe "evaluate_grenade_heuristic"` pins both the relaxation and the empty-context floor.

## Why item fallback is needed

Item-based abilities rely heavily on weapon `conditional_state_to_action_input` chains (for example wield -> channel/place).

In `ActionInputParser.action_transitioned_with_automatic_input`, bots early-return, so these automatic chains do not advance for bot-controlled units. Humans get those automatic transitions; bots do not.

Result: item abilities need explicit queued inputs from the mod.

## Ability tiers in this repo

| Tier | Current handling | Notes |
|---|---|---|
| 1 | Whitelist bypass | Templates define usable `ability_meta_data` |
| 2 | Runtime metadata injection | Includes template-specific `wait_action`/`end_condition` where needed |
| 3a | Item-based combat fallback (experimental) | Driven via `item_fallback.lua` state flow and `item_profiles.lua` sequence probing by action-input names |
| 3b | Grenade/blitz fallback (experimental) | Driven by `grenade_fallback.lua` state flow, `grenade_profiles.lua` input profiles, `grenade_aim.lua` target/ballistic aim helpers, and `grenade_runtime.lua` runtime state/event helpers |

## Class ability references

Detailed per-class ability breakdowns (internal IDs, input patterns, cooldowns, talent modifiers, bot usage notes) are in:
- `classes/veteran.md`, `classes/zealot.md`, `classes/psyker.md`, `classes/ogryn.md`, `classes/arbites.md`, `classes/hive-scum.md`

Each doc classifies abilities into the tiers above and includes implementation guidance for bot activation.

## Structured event logging

`event_log.lua` provides machine-readable JSONL output parallel to the text debug log. It is a standalone module with no engine dependencies beyond `Mods.lua.io`, `Mods.lua.os`, and `cjson`.

Key design:
- **Buffer + flush**: Events accumulate in a Lua table, flushed to disk every 15s or 500 events.
- **Wall-clock filenames**: Uses `os.time()` (not simulation `fixed_t`) for unique filenames across missions.
- **attempt_id correlation**: Monotonic counter links decision → queued → consumed chains across both BT and fallback activation paths.
- **Hot-reload recovery**: On `Ctrl+Shift+R`, module state resets but DMF doesn't re-fire `on_game_state_changed`. Load-time code detects alive bots and re-enables logging.
- **False-decision compression**: Tracks skip counts per (bot, ability) to weight false decisions without flooding the file.

Analysis via `bb-log events [summary|rules|holds|items|scenarios|trace|raw]`. See `docs/dev/logging.md` for event schema.

## Scripted validation scenarios

`scenario_harness.lua` registers `/bb_scenarios`, `/bb_scenario <name> [distance] [count]`, and `/bb_scenario_clear` for controlled live validation runs. The harness is only available while the local client is the server and `Managers.state.minion_spawn` is ready.

It uses the same raw spawn path as Creature Spawner: `Managers.state.minion_spawn:spawn_minion(breed_name, position, rotation, side_id, spawn_params)`. Most scenarios spawn aggroed enemies with `optional_target_unit` set to the local player or first live bot; `poxburster_push` anchors on the first live bot when available so the burster targets a bot rather than the player. `daemonhost_passive_near` passes `optional_aggro_state = "passive"` and omits `optional_target_unit` so the daemonhost starts from the passive path, while `daemonhost_aggroed_control` forces the opposite control case. Scenario spawns can carry per-entry counts for mixed compositions; command-level repeat count is capped per scenario so mixed hordes cannot accidentally turn into very large stress tests.

Each spawn point is the anchor's position offset forward and sideways, then clamped to the navmesh: the anchor is projected with `NavQueries.position_on_mesh_guaranteed` and `GwNavQueries.raycast` walks from there toward the offset point, stopping at the first navmesh border. Spawns therefore land on walkable ground on the anchor's side of any wall, closer than requested when a wall is in the way. `scenario_spawn` rows record `placement` = `nav_clear`, `nav_clamped`, or `unchecked` (no navmesh found, raw offset used), and the chat summary counts clamped spawns. **A `bad argument` error from `raycast` froze the game on the first spawn:** `NavMeshManager:client_traverse_logic()` is nil on the server (every SoloPlay host), and the raycast binding rejects an explicit nil; the harness drops the argument when it has no traverse logic.

Each run emits `scenario_start`, `scenario_spawn`, `scenario_spawn_failed`, `scenario_result`, and `scenario_clear` JSONL events. Inspect them with `bb-log events scenarios`.

v2.0 scenarios also set up allies and deployables: `hogtie_ally` writes `hogtied_state_input.hogtie` on a bot, `down_ally` / `down_player` call `PlayerDeath.knock_down`, `medcrate_deployed` and `wounded_ally_stim` wound a unit through its health extension (`scenario_wound`), `zone_idle` and `medcrate_deployed` place a deployable (`scenario_deployable`), and `ammo_refill_knives` empties a bot's grenade charges with `set_ability_charges`. Ally state changes emit `scenario_ally_state`. The follow-up set (`ranged_mix`, `close_horde`, `grenade_cluster`, `monster_alive`, `crusher_close`, `fight_then_calm`) spawns minions only; `medical_crate_carry` spawns a `medical_crate_pocketable` pickup with a `BotOrder.pickup`, and `request_health` wounds the player, drops a crate beside them for a bot to fetch, then sends `com_need_health` through `Vo.on_demand_vo_event`. `docs/dev/debugging.md` lists each scenario's expected lines.

Of the pre-v2.0 scenarios, three spawn no minions. `ogryn_ammo_crate` spawns an ammo crate through `PickupSystem.spawn_pickup` ahead of the first live Ogryn bot and gives that bot a `BotOrder.pickup` order; `need_ammo` and `cheer` call `Vo.on_demand_vo_event(player_unit, "on_demand_com_wheel", "com_need_ammo" | "com_cheer")` as the com wheel does, so `com_wheel_response.lua` records the request through its usual hook.

## Unattended autopilot

The generic autopilot lives in darktide-devkit: its `autopilot` DMF mod reads `./devkit_autopilot.txt` (written by `tools/autopilot.sh`), drives the title and main menu into the SoloPlay mission, and quits the game when the run ends. BetterBots' `autopilot.lua` only schedules scenarios and the skill dashboard capture on top of it. It installs no engine hooks; BetterBots forwards DMF's per-frame `mod.update` to it. Each frame it asks `get_mod("autopilot")` whether a run is active and how long the mission has been settled (`mission_elapsed_s()`), reads the plan keys `scenarios`, `scenario_interval_s` and `skill_dashboard_at_s` once through `plan_value`, and calls `ScenarioHarness.run` for each scenario in turn (the first at settle, then one per interval, 60 s by default). At `skill_dashboard_at_s` it opens the skill dashboard for 15 s and writes `betterbots_autopilot_dashboard.txt` into the skill history directory (`SkillHistory.storage_dir()`, through `Mods.lua.io`), which `scripts/autopilot.sh --screenshot-dir` waits for. Without the devkit mod or an active plan it does nothing. No settings toggle: like `/bb_scenario`, it is dev tooling.

`scripts/autopilot.sh --mission NAME` sets `choose_mission` in the SoloPlay block of `user_settings.config` for one run (checked against the decompiled mission templates, restored after exit); `km_station` and `dm_rise` have decoding objectives for the servo-skull hack. `--mission-end` passes `quit` (default), `complete` or `run_through` to the devkit runner; `run_through` walks the player along the main path doing the objectives.

## Performance analysis

### Current overhead: negligible

The mod piggybacks on data the engine already computes. There are no new per-frame scans, raycasts, or pathfinding queries.

`/bb_perf` reports the sum of top-level instrumented BetterBots hook time over the current recording window, normalized as `µs/bot/frame` using bot update samples. Some rows are breakdown-only child tags for diagnosis; these appear in the per-tag table but are excluded from the headline total when their parent hook already includes the same work. Recording is controlled by the `enable_perf_timing` setting; the chat command only prints and resets accumulated counters. The same formatter is also emitted automatically on `GameplayStateRun` exit with the `bb-perf:auto:` prefix when the window contains at least one sampled bot frame.

For v1.0.0 release decisions, BetterBots now treats perf as a mission-end benchmark problem, not a one-off headline chase. The canonical measurement is the mission-end `bb-perf:auto:` total from three combat-heavy Solo Play runs on the same build, with `Performance timings` enabled and other diagnostics quiet. The acceptance bar is **median <= `125 µs/bot/frame` with no single run > `140 µs/bot/frame`**. The old `<80 µs/bot/frame` target is retired because it was never backed by a stable protocol.

**Hot paths (per fixed frame, per bot — ~90 calls/sec total with 3 bots):**

| Path | Cost | Notes |
|---|---|---|
| `build_context()` | ~1 iteration over proximity list + coherency allies | Cached per unit per `fixed_t` — runs once per bot per frame regardless of how many call sites invoke it |
| Heuristic evaluation | ~20 arithmetic comparisons | Pure comparisons on pre-built context table, no allocations, no engine calls |
| `_fallback_try_queue_combat_ability` (update hook) | 1 `require` (cached) + `build_context` + heuristic + state machine checks | Most frames exit early (cooldown not ready, retry timer, `can_use_ability("combat_ability") == false`, or state guard) |
| `grenade_fallback.try_queue` idle path | Grenade/blitz availability + context + heuristic | Negative idle decisions are cadence-limited to 0.15s per bot so "no throw now" does not rebuild context every fixed frame; active throw stages still update every tick. |
| Event logging (`emit`) | 1 table append per event | Buffered; flush to disk every 15s or 500 events. Off by default. |
| Debug logging (`_debug_log`) | 1 string concat for key + 1 table lookup | Message body only built when debug enabled, but key argument is always evaluated |
| Material pickup (`BotGroup._update_pickups` hook_safe) | Assignment validation each call only while a bot holds a material; one `Broadphase.query` per living human every 1.5 s | Runs only in a local Solo Play host session with `enable_material_pickup` on |
| Capture zones (`players_inside_status` hook) | Same loop as vanilla over all players instead of humans; one weak-table lookup for log dedupe | Called by the zone's server update and the HUD counter while a capture zone is active |
| Mortis Trials boons (selector/handler/manager hooks) | One pass over the bots per boon event; proxies cached per bot | Event-driven (wave end, family pick, spawn), never per frame |
| Skill adaptation (`mod.update`) | One time compare per frame; a few arithmetic updates once per second | Returns immediately outside a real mission or with tracking off and mode `off`; `BotSettings` re-patch only when the factor moves by more than 0.05 |

**Instrumented perf buckets:**
- `ability_queue`, `grenade_fallback`, `ping_system`, `event_log_flush`, `event_log_snapshot`, `event_log_session_start`
- Breakdown-only child tags: `ability_queue.item_fallback`, `ability_queue.template_setup`, `ability_queue.input_validation`, `ability_queue.decision`, `ability_queue.queue`
- Breakdown-only child tags: `grenade_fallback.build_context`, `grenade_fallback.heuristic`, `grenade_fallback.profile_resolution`, `grenade_fallback.launch`, `grenade_fallback.stage_machine`
- `sprint.update_movement`
- `target_selection.slot_weight`, `target_selection.opportunity_weight`, `target_selection.monster_weight`
- `weapon_action.may_fire`, `weapon_action.bot_queue_action_input`, `weapon_action.wield_slot`
- `servo_skull_order`, `servo_skull_hack`, `pocketable_pickup`, `companion_tag` (update dispatcher)
- `revive_ability` (`BtBotInteractAction.enter` wrapper)
- `cover_seeking.refresh_shooters`, `cover_seeking.fallback_search`
- `healing_deferral.health_stations`, `healing_deferral.health_deployables`
- `poxburster.update_target_enemy`

This is intentionally "sum of instrumented BetterBots hook time", not total process wall time for the whole mod or game frame. Any BetterBots work outside the instrumented hook set is excluded until explicitly wrapped.

**What the mod does NOT do per frame:**
- No new perception scans — reads `perception_extension:enemies_in_proximity()` which the engine already computed
- No raycasts or line-of-sight checks
- No pathfinding or navmesh queries
- No duplicate per-bot daemonhost list scans in sprinting — non-aggroed daemonhost units are cached once per frame per `(side_system, enemy_side_names)` reference before per-bot distance checks (reference equality on `enemy_side_names` is safe because vanilla `Side:relation_side_names` returns a stable cached table per relation)
- No duplicate same-frame human ammo eligibility scan for each bot — ammo policy caches the all-humans-above-threshold result by frame, human unit table, and threshold
- No repeated same-frame suppression component reads per bot — `_is_suppressed(unit)` caches its result by unit and `fixed_t`
- No table allocations in the heuristic path (context is reused via cache)

### Known minor waste

`_debug_log` key strings (e.g. `"none:" .. ability_component_name`) are concatenated even when debug is disabled, because Lua evaluates all function arguments before the call. This produces ~90 throwaway strings/sec. Negligible but could be gated behind `if _debug_enabled() then` if profiling ever shows string GC pressure.

### Growth vectors to watch

When implementing these issues, verify the change doesn't add per-frame engine calls:

| Issue | Risk | What to watch |
|---|---|---|
| #4 Grenade/blitz support | **Implemented** | `grenade_fallback.lua` + `grenade_tactics.lua` (20a). Planning runs only from `try_queue` under the `grenade_fallback.*` perf tags; keep cluster and claim scans out of per-frame hooks. |
| #13 Charge/dash nav validation | **Implemented** | Keep it as a post-heuristic one-shot check only. Do not move GwNav queries into `build_context()` or other per-frame hooks, and preserve the same-destination negative cache so repeated invalid launches do not spam `ray_can_go`. |
| #15 Suppress dodge during ability hold | **Low** | One additional condition check in an existing hook. No new per-frame hook needed. |
| #22 Utility-based ability scoring | **Low-Medium** | If it replaces if/else heuristics with a scoring pass over all abilities, context build is still cached. Scoring itself would be cheap. Risk is if it queries additional engine state per ability. |
| #23 Smart melee attack selection | **Medium** | Could require reading weapon template data per frame. Keep reads cached and avoid per-frame `rawget` chains on large template tables. |
| New per-frame hooks (general) | **Medium** | DMF hook dispatch has non-trivial cost (closure call + argument forwarding + chain-call). Currently 6 hooks on per-frame paths — acceptable. Consolidate logic into fewer hook sites rather than adding one hook per feature if count grows past ~10. |

### Rules for new per-frame code

1. **No new engine queries without caching.** If you need navmesh, raycast, or LoS data, cache results per unit per frame (same pattern as `build_context`).
2. **Gate expensive checks behind cheap ones.** A navmesh query should only run after the heuristic already returned true and all other cheap conditions passed.
3. **Prefer extending `build_context` over adding parallel data-gathering.** New signals (e.g. character state, weapon slot) should be fields on the existing context table, benefiting from the frame cache.
4. **Count your hooks.** Each `mod:hook` / `mod:hook_safe` on a per-frame system adds dispatch overhead. Before adding a new one, check if the logic can live inside an existing hook.
5. **Event logging volume.** If a new event type fires every frame per bot (not just on state transitions), consider sampling or skip-counting like `emit_decision` does for false results.

## Key constraints

- Template path still depends on valid `ability_meta_data.activation.action_input`.
- Some vanilla templates ship metadata that does not match their action-input graph (for example Veteran `stance_pressed` vs actual `combat_ability_pressed`/`combat_ability_released`), so `meta_data.lua` keeps mod-owned overrides that `MetaData.resolve()` serves to `ability_queue.lua` without writing them onto the engine template.
- Item path is profile-based: it inspects weapon-template `action_inputs`, picks a compatible sequence profile, and runs one shared stage machine.
- Unsupported item templates are skipped with explicit debug logs.

## Item fallback lessons (generalized)

The same reliability rules apply across relic/force-field/drone-style abilities:

1. **Lock by stage, not by one-shot queue**
   - Separate `waiting_wield`, `waiting_start`, `waiting_followup`, `waiting_unwield`, `waiting_charge_confirmation`.
   - Validate slot/template at each stage before queueing input.

2. **Treat parser drift as first-class**
   - Before each queued input, verify the currently active `weapon_action` template still supports that input.
   - If not, abort and retry instead of sending invalid parser input.

3. **Use charge-consume as success signal**
   - Track `consume_ability_usage_cost(combat_ability)` for bots per unit.
   - Confirm sequence success via charge consumption, not only via queued inputs.

4. **Support multiple valid input profiles**
   - Some weapons expose both regular and instant cast paths.
   - Keep a prioritized profile list per ability and rotate profile when a full sequence ends without charge consumption.

5. **Prevent BT switch-away during critical item stages**
   - Some abilities are broken by immediate re-wield decisions from other bot nodes.
   - Queue-level filtering of bot `wield` requests is a reliable guardrail for channel/deploy flows.

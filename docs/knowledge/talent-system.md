# Talent System Internals

Source: decompiled `player_talents.lua`, `local_profile_backend_parser.lua`, `base_talents.lua`,
`ability_templates/`, and class-specific `*_talents.lua` files. Game sections verified against
Darktide 1.14.3 (`Darktide-Source-Code` commit `185d23f04`). Paths are relative to `scripts/`.

## Profile talent format (1.13+, unchanged in 1.14.3)

`profile.talents` maps talent names to `{ tier, target_slot, node_name }` records.
`profile.selected_nodes` maps layout widget names to `{ tier, choice }` records.
`TalentLayoutParser.selected_talents_from_selected_nodes`
(`ui/views/talent_builder_view/utilities/talent_layout_parser.lua:115-150`) converts node
selections into talents:
- `tier` accumulates across nodes that grant the same talent.
- `target_slot` comes from the node, or from `node.choices[selection.choice].target_slot`
  on choice nodes (`:134-143`). Sisters `ability_choice` nodes use this to put one ability
  in either `slot_combat_ability` or `slot_grenade_ability` (`dauntless_tree.lua:47-63`).
- `node_name` is the node's `widget_name` (`:147`).

`ProfileUtils._fill_talents_and_selected_nodes` (`utilities/profile_utils.lua:39-67`) runs the
main tree (`character.vocation.talents`), then the specialization tree
(`character.vocation.expertise`), then `add_archetype_base_talents`, then
`validate_talent_layouts`. Only Hive Scum has a specialization tree: the Stimm Lab,
`specialization_talent_layout_file_path` = `broker_stimm_tree` (`broker_archetype.lua:45`,
v12, 30 nodes). The Cartel Special also reads Stimm Lab node tiers directly for
recharge, so BetterBots fills both tables for its built-in profiles.

### Tree layouts (1.14.3)

`ui/views/talent_builder_view/layouts/<archetype>_tree.lua`; 30 points each.

| Archetype | Version | Nodes | Base crit (`archetypes/<a>_archetype.lua`) |
|---|---|---|---|
| veteran | 35 | 77 | 0.10 (:23) |
| zealot | 29 | 83 | 0.05 (:23) |
| psyker | 26 | 82 | 0.10 (:23) |
| ogryn | 25 | 87 | 0.025 (:23) |
| adamant | 19 | 87 | 0.075 (:25) |
| broker | 15 | 80 | 0.10 (:25) |
| cryptic | 18 | 98 | 0.075 (:26) |
| dauntless | 9 | 102 | 0.05 (:27) |

Node count = `widget_name` entries, start node included. Talents defined in `*_talents.lua`
without a tree node are dormant (Sisters: 67 of them; see `buff-templates.md`).

## Talent name types

All talent names live in the same flat namespace. The key is a human-readable string.

### Class-specific talents

Defined in `archetype_talents/talents/{class}_talents.lua`. Examples:
- `veteran_ranged_power_out_of_melee` — passive buff (no `player_ability` field)
- `veteran_combat_ability_elite_and_special_outlines` — ability choice (has `player_ability = { ability_type = "combat_ability" }`)
- `veteran_snipers_focus` — keystone
- `zealot_crits_grant_cd` — talent modifier (keystone modifier)

### Stat node talents

Defined in `archetype_talents/talents/base_talents.lua`. Shared across all classes.
Pattern: `base_{stat}_node_buff_{tier}_{N}` where tier is `low`/`medium`/`high` and N is 1-5 (tree position slot).

All slots of the same type+tier give **identical effects** — the N suffix is just a tree position.
141 total stat node entries across 23 stat families (1.14.3).

| Stat family | Engine pattern | Available tiers |
|---|---|---|
| `toughness` | `base_toughness_node_buff_{tier}_{N}` | low, medium |
| `toughness_damage_reduction` | `base_toughness_damage_reduction_node_buff_{tier}_{N}` | low, medium |
| `melee_damage` | `base_melee_damage_node_buff_{tier}_{N}` | low, medium, high |
| `melee_heavy_damage` | `base_melee_heavy_damage_node_buff_{tier}_{N}` | low, medium |
| `ranged_damage` | `base_ranged_damage_node_buff_{tier}_{N}` | low, medium |
| `reload_speed` | `base_reload_speed_node_buff_{tier}_{N}` | low, medium |
| `stamina` | `base_stamina_node_buff_low_{N}` | low only |
| `stamina_regen` | `base_stamina_regen_delay_{N}` | no tiers, 2 slots only |
| `health` | `base_health_node_buff_{tier}_{N}` | low, medium |
| `crit_chance` | `base_crit_chance_node_buff_low_{N}` | low only |
| `movement_speed` | `base_movement_speed_node_buff_low_{N}` | low only |
| `coherency_regen` | `base_coherency_regen_node_buff_low_{N}` | low only (+2 unnumbered) |
| `suppression` | `base_suppression_node_buff_low_{N}` | low only |
| `armor_pen` | `base_armor_pen_node_buff_low_{N}` | low only |
| `warp_charge` | `base_warp_charge_node_buff_{tier}_{N}` | low, medium |
| `melee_toughness_damage_reduction` | `base_melee_toughness_damage_reduction_node_buff_medium_{N}` | medium (+ `_old`) |
| `ranged_toughness_damage_reduction` | `base_ranged_toughness_damage_reduction_node_buff_medium_{N}` | medium |
| `impact` / `cleave` | `base_impact_node_buff_medium_1`, `base_cleave_node_buff_medium_1` | medium, 1 slot each |
| `toxin_power` | `base_toxin_power_boost_1` | 1 slot |
| `max_warp_charge` / `dodge_count` / `max_ammo` | `base_{family}_node_buff_{N}` | no tiers, 2 slots each |

Source: `settings/ability/archetype_talents/talents/base_talents.lua` (e.g. impact :989,
cleave :1013, toxin :1757, max_warp_charge :3270, dodge_count :3288, max_ammo :3306).

## add_archetype_base_talents behavior

In 1.14, `ProfileUtils` applies base talents to backend profiles after parsing the
tree selections. `LocalProfileBackendParser` no longer adds them, so BetterBots
calls `PlayerTalents.add_archetype_base_talents(profile, talents)` itself.

The merge records the `target_slot` of each selected talent, then skips base
talents for claimed slots. Otherwise it adds the base talent's tier to the
existing tier, or starts at zero. Conditional base talents are resolved from the
archetype (`conditional_base_talents`) and from the character's lore backstory
options. See `utilities/player_talents/player_talents.lua:20` (`base_talents`) and
`:79-110` (`add_archetype_base_talents`).

Slot-claiming example: Sisters' base talents include `dauntless_dummy_combat_ability_pool`
(`target_slot = "slot_combat_ability"`) and `dauntless_dummy_grenade_ability_pool`
(`slot_grenade_ability`) (`dauntless_archetype.lua:65-83`). A selected ability that claims a
slot drops the matching dummy; a Sister with one ability pick keeps the dummy in the other slot.

Use valid talent names for the selected archetype. `make patch-check` verifies
BetterBots' built-in profiles against the game's trees.

## Ability template dispatch

BetterBots separates engine template identity from semantic combat-ability identity.
Engine lookups still use **ability_template_name** from `ability_component.template_name`
for `AbilityTemplates`, metadata injection, action-input validation, and vanilla queueing.
Semantic routing uses `combat_ability_identity.lua`, which resolves a tuple of
`template_name`, equipped `ability_name`, and `semantic_key` for heuristics, settings,
revive rules, and team cooldown categories.

Multiple talent choices can map to the same ability template. Talent → player ability from
`settings/ability/archetype_talents/talents/{class}_talents.lua` (`player_ability.ability`);
player ability → template from `settings/ability/player_abilities/abilities/{class}_abilities.lua`
(`ability_template`, line cited). "item" = no `ability_template`; the ability equips an
`inventory_item_name` and BetterBots drives it as an item, keyed by player ability name.

| Talent(s) | Player ability | Ability template | BetterBots heuristic |
|---|---|---|---|
| `veteran_combat_ability_stance` (Volley Fire), `veteran_combat_ability_elite_and_special_outlines` (Exec Stance), `veteran_combat_ability_stagger_nearby_enemies` (Voice of Command) | `veteran_combat_ability_stance(_improved)`, `veteran_combat_ability_shout` | `veteran_combat_ability` (:9) | `combat_ability_identity.lua` resolves stance vs shout, then `_can_activate_veteran_combat_ability` applies the matching rule |
| `veteran_invisibility_on_combat_ability` (Infiltrate) | `veteran_combat_ability_stealth` | `veteran_stealth_combat_ability` (:67) | template heuristic |
| `zealot_dash`, `zealot_attack_speed_post_ability`, `zealot_additional_charge_of_ability` | `zealot_targeted_dash(_improved, _improved_double)` | `zealot_dash` (:9) | template heuristic |
| `zealot_stealth`, `zealot_increased_duration` (Shroudfield) | `zealot_invisibility(_improved)` | `zealot_invisibility` (:58, :73) | template heuristic |
| `zealot_bolstering_prayer` (Chorus) | `zealot_relic` | item | item heuristic |
| `psyker_combat_ability_shout`, `psyker_shout_vent_warp_charge` (Venting Shriek) | `psyker_discharge_shout(_improved)` | `psyker_shout` (:8) | template heuristic |
| `psyker_combat_ability_stance` (Scrier's Gaze) | `psyker_overcharge_stance` | `psyker_overcharge_stance` (:72) | template heuristic |
| `psyker_combat_ability_force_field`, `psyker_shield_extra_charge`, `psyker_sphere_shield` | `psyker_force_field(_improved, _dome)` | item | item heuristic |
| `ogryn_charge`, `ogryn_longer_charge` + charge modifiers (Bull Rush) | `ogryn_charge*` (5 entries) | `ogryn_charge` (:10-70) | template heuristic |
| `ogryn_special_ammo` (Point-Blank Barrage) | `ogryn_ranged_stance` | `ogryn_gunlugger_stance` (:85) | template heuristic |
| `ogryn_taunt_shout` (Loyal Protector) | `ogryn_taunt_shout` | `ogryn_taunt_shout` (:101) | template heuristic |
| `adamant_shout`, `adamant_shout_improved` | same | `adamant_shout` (:9, :25) | template heuristic |
| `adamant_charge` / `adamant_stance` | same | `adamant_charge` (:41) / `adamant_stance` (:56) | template heuristic |
| `adamant_area_buff_drone` (Nuncio-Aquila) | same | item | item heuristic |
| `adamant_whistle` (blitz) | same | `adamant_whistle` (:105) | grenade heuristic |
| `broker_ability_focus(_improved)` (Desperado) | same | `broker_focus` (:9, :37) | template heuristic |
| `broker_ability_punk_rage` (Rampage) | same | `broker_punk_rage` (:65) | template heuristic |
| `broker_ability_stimm_field` | same | item | item heuristic |
| `cryptic_discharge_base`, `cryptic_discharge` | same | same names (:69, :90) | template heuristic |
| `cryptic_precision_stance` | same | `cryptic_precision_stance` (:111) | template heuristic |
| `cryptic_chordclaw` | same | `cryptic_chordclaw` (:136), also equips `transonic_claw_p1_m1` | item heuristic |
| `cryptic_grenade_ability_force_field` (blitz) | `cryptic_force_field` | `cryptic_force_field` (:160) | grenade heuristic |
| `cryptic_servo_skull_improved` / `cryptic_flamethrower`, `cryptic_servo_skull_inject_ally` | `cryptic_servo_skull_order_base(_inactive)` / `cryptic_servo_skull_order` | `cryptic_servo_skull_order_base` (:35) / `cryptic_servo_skull_order` (:17); `_inactive` has none (:198) | grenade heuristic |
| `dauntless_ability_prayer` / `_banner` / `_buff_drone` | `dauntless_prayer` / `_banner` / `_buff_drone` | item, either slot | item heuristic (combat slot), grenade heuristic (grenade slot) |
| `dauntless_ability_syringe` | `dauntless_syringe` | `dauntless_syringe_ability` (:111); the item's `action_use_syringe` spends the faith | `enable_dauntless_syringe` toggle; see `combat_ability_identity.lua` |
| `dauntless_ability_holy_grenade` | `dauntless_holy_grenade` | item | grenade heuristic |
| `dauntless_ability_whip(_upgraded)` | `dauntless_whip` | item | `enable_dauntless_whip` toggle |

All Sisters abilities cost faith from the shared `combat_ability` resource (`usage_cost_type = "resource"`,
`dauntless_abilities.lua:18-144`); every other class uses `"charges"`.
The ability template file lives at `settings/ability/ability_templates/{template_name}.lua`.
For shared templates, the equipped combat-ability `name` from the ability extension
disambiguates the semantic ability; Veteran `class_tag` remains a compatibility fallback
only when the equipped ability name is absent or agrees with it.

## hadrons-blessing canonical_entity_id mapping

hadrons-blessing builds use `canonical_entity_id` format: `domain.type.name`.

### Class-specific talents (direct mapping)

Strip the `domain.type.` prefix — the remainder IS the engine talent key:
- `veteran.talent.veteran_ranged_power_out_of_melee` → `veteran_ranged_power_out_of_melee`
- `zealot.talent_modifier.zealot_crits_grant_cd` → `zealot_crits_grant_cd`
- `psyker.keystone.psyker_new_mark_passive` → `psyker_new_mark_passive`

Applies to: `*.talent.*`, `*.talent_modifier.*`, `*.ability.*`, `*.aura.*`, `*.keystone.*`.

### Stat nodes (require mapping)

`shared.stat_node.*` IDs do NOT directly match engine keys:

| hadrons-blessing ID | Engine pattern | Recommended tier |
|---|---|---|
| `toughness_boost` | `base_toughness_node_buff_medium_{N}` | medium |
| `melee_damage_boost` | `base_melee_damage_node_buff_high_{N}` | high |
| `ranged_damage_boost` | `base_ranged_damage_node_buff_medium_{N}` | medium |
| `toughness_damage_reduction` | `base_toughness_damage_reduction_node_buff_medium_{N}` | medium |
| `stamina_boost` | `base_stamina_node_buff_low_{N}` | low (only) |
| `stamina_regeneration_boost` | `base_stamina_regen_delay_{N}` | no tier |
| `movement_speed_boost` | `base_movement_speed_node_buff_low_{N}` | low (only) |
| `reload_boost` | `base_reload_speed_node_buff_medium_{N}` | medium |
| `critical_chance_boost` | `base_crit_chance_node_buff_low_{N}` | low (only) |

Use sequential `_N` suffixes for multiple occurrences of the same stat in a build.
Prefer highest available tier for endgame builds.

## Weapon blessing/perk overrides (Phase 2)

Source: MasterItems cache dump, 2026-03-16. 571 TRAITs, 67 PERKs in the catalog.

### How weapon overrides work

`MasterItems.get_item_or_fallback()` returns a bare weapon definition with no blessings.
`MasterItems.get_item_instance(gear, gear_id)` returns a proxied item with `overrides` merged on top.

The `gear` parameter must have this shape:
```lua
gear = {
    masterDataInstance = {
        id = "content/items/weapons/player/...",  -- master item content path
        overrides = {
            traits = {
                { id = "content/items/traits/bespoke_X/Y", rarity = 4, value = 1 },
            },
            perks = {
                { id = "content/items/perks/melee_common/Z", rarity = 4 },
            },
        },
    },
}
```

Each trait/perk `id` must exist in `MasterItems.get_cached()` or it gets silently dropped
by `_validate_overrides`.

### Trait (blessing) content paths

Format: `content/items/traits/bespoke_<weapon_family>/<effect_name>`

Weapon family = weapon template with `_mN` suffix stripped:
- `combatsword_p2_m1` → `bespoke_combatsword_p2`
- `plasmagun_p1_m1` → `bespoke_plasmagun_p1`

The `<effect_name>` is an internal description, NOT the display name:
- "Rampage" → `increased_melee_damage_on_multiple_hits`
- "Blazing Spirit" → `warp_charge_power_bonus`
- "Blaze Away" → `power_bonus_on_continuous_fire`

Each trait entry has a `trait` field containing the Lua buff template name:
`weapon_trait_bespoke_<family>_<effect_name>`.

### Perk content paths

Format: `content/items/perks/<category>/<perk_short_name>`

Categories: `melee_common`, `ranged_common`, `gadget_common`.

The `trait` field in the perk entry matches the hadrons-blessing perk entity ID directly:
- `weapon_trait_melee_common_wield_increased_armored_damage` → `content/items/perks/melee_common/wield_increase_armored_damage`
- `weapon_trait_ranged_common_wield_increased_super_armor_damage` → `content/items/perks/ranged_common/wield_increase_super_armor_damage`

Note: the content path short name doesn't always match the trait name exactly (e.g.
`increased_armored_damage` in the trait field vs `increase_armored_damage` in the path).
Use the content path as the authoritative `id` for overrides.

### hadrons-blessing entity ID → content path mapping

**Blessings** (`shared.name_family.blessing.*`): These are display-name families, NOT
directly mappable to content paths. Each blessing has a different internal effect name
per weapon family. Must look up the specific weapon family's trait list to find the
matching content path. The mapping requires either:
1. A pre-built lookup table (display_name → content_path per weapon family)
2. Runtime search of MasterItems cache by `display_name` localization key

**Perks** (`shared.weapon_perk.melee.*` / `shared.weapon_perk.ranged.*`): The entity ID's
last segment matches the `trait` field in the MasterItems perk entry. Can reverse-lookup
the content path by searching for matching `trait` values in the perk catalog.

### Verified trait content paths for bot profile weapons

From MasterItems dump (2026-03-16). Missing entries need runtime lookup.

**combatsword_p2 (veteran melee)**:
- `increased_melee_damage_on_multiple_hits` — Rampage
- `increase_power_on_hit` — Wrath
- `pass_past_armor_on_crit`, `stacking_rending_on_cleave`, `chained_hits_increases_cleave`,
  `increased_attack_cleave_on_multiple_hits`, `infinite_melee_cleave_on_weakspot_kill`,
  `increased_crit_chance_on_weakspot_kill`, `power_bonus_based_on_charge_time`

**plasmagun_p1 (veteran ranged)**:
- `power_bonus_scaled_on_heat` — (Hot-Shot candidate)
- `crit_chance_scaled_on_heat`, `lower_overheat_gives_faster_charge`,
  `reduced_overheat_on_critical_strike`, `reduced_overheat_on_continuous_fire`,
  `toughness_on_elite_kills`, `armor_rend_on_projectile_hit`,
  `power_bonus_on_continuous_fire`, `crit_chance_bonus_based_on_charge_time`,
  `no_vent_damage_but_slower`

**powersword_2h_p1 (zealot melee)**:
- `reduce_fixed_overheat_amount` — Heatsink
- `chained_weakspot_hits_increase_finesse_and_reduce_overheat` — Cranial Grounding candidate
- `increased_melee_damage_on_multiple_hits`, `chained_hits_increases_cleave`,
  `infinite_melee_cleave_on_crit`, `power_bonus_scaled_on_heat`,
  `explosion_on_overheat_lockout`, `slower_heat_buildup_on_perfect_block`,
  `attack_speed_on_perfect_block`,
  `regain_toughness_on_multiple_hits_by_weapon_special`

**flamer_p1 (zealot ranged)**:
- `power_bonus_on_continuous_fire` — Blaze Away
- `armor_rending_from_dot_burning` — Penetrating Flame
- `toughness_on_continuous_fire`, `power_scales_with_clip_percentage`,
  `faster_reload_on_empty_clip`, `ammo_spent_from_reserve_on_crit`,
  `chance_to_explode_elites_on_kill`,
  `ignore_stagger_reduction_with_primary_on_burning`

**forcesword_2h_p1 (psyker melee)**:
- `warp_charge_power_bonus` — Blazing Spirit
- `chained_hits_increases_cleave` — Shred candidate
- `warp_burninating_on_crit`, `wind_slash_periodically_crits`,
  `can_block_ranged`, `chained_hits_increases_crit_chance`,
  `dodge_grants_crit_chance`, `dodge_grants_finesse_damage`,
  `toughness_recovery_on_multiple_hits`, `vent_warp_charge_on_multiple_hits`

**forcestaff_p4 (psyker ranged)**:
- `faster_charge_on_chained_secondary_attacks` — Warp Nexus candidate
- `followup_shots_ranged_damage` — Warp Flurry candidate
- `warpfire_burn_on_crit`, `suppression_on_close_kill`,
  `allow_hipfire_while_sprinting`, `peril_vent_on_weakspot_hit`,
  `increased_crit_chance_scaled_on_peril`, `uninterruptable_while_charging`,
  `double_shot_on_crit`

**ogryn_powermaul_p1 (ogryn melee)**:
- `explosion_on_activated_attacks_on_armor` — Power Surge candidate
- `staggered_targets_receive_increased_stagger_debuff` — Skullcrusher candidate
- `armor_penetration_against_staggered`, `armor_rend_on_activated_attacks`,
  `toughness_recovery_on_chained_attacks`, `infinite_melee_cleave_on_weakspot_kill`,
  `pass_past_armor_on_crit`, `staggered_targets_receive_increased_damage_debuff`

**ogryn_thumper_p1 (ogryn ranged)**: NOT IN DUMP — zero traits found under
`bespoke_ogryn_thumper_p1`. May use a different family name. Needs investigation.

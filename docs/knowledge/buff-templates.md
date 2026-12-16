# Buff Template Values — All 8 Classes (v1.14.3)

Source: decompiled Darktide 1.14.3 (`Darktide-Source-Code` `185d23f04`), `scripts/settings/buff/archetype_buff_templates/<class>_buff_templates.lua`.
Cross-referenced with `scripts/settings/talent/talent_settings_<class>.lua` for resolved numerical values. `:N` refs are the `templates.<name> = {` definition line in the class buff file.

This is the exhaustive reference. For a concise summary, see `class-talents.md`.

**1.11.5 refactor note.** Several Veteran (and a smaller number of other-class) templates moved from `proc_buff` to `server_only_proc_buff` (still so in 1.14.3, e.g. `veteran_buff_templates.lua:89`). The behaviour is identical when the reader is on the host; on dedicated-server clients these buffs are no longer locally-authoritative. BetterBots is host-only (Solo Play), so the change is transparent for this mod. **Shout module:** buff files load `scripts/extension_systems/ability/utilities/shout_ability` as `ShoutAbility` (`ogryn_buff_templates.lua:23`, `broker_buff_templates.lua:25`, `dauntless_buff_templates.lua:30`); the old `ShoutAbilityImplementation` name is gone.

---

## VETERAN

Source: `scripts/settings/buff/archetype_buff_templates/veteran_buff_templates.lua`, `scripts/settings/talent/talent_settings_veteran.lua`

### Combat Abilities

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| veteran_combat_ability_stance_master | fov_multiplier | 0.85 | Volley Fire. 6s, max 1; refresh on restack; ends when disabled (:86) |
| | spread_modifier | −0.38 | |
| | recoil_modifier | −0.24 | |
| | sway_modifier | +0.40 | kw: stun_immune, slowdown_immune, suppression_immune, uninterruptible, deterministic_recoil, ranged_alternate_fire_interrupt_immune |
| veteran_combat_ability_stance_master_increased_duration | (clone) | | 9s (:219) |
| veteran_combat_ability_outlines | outlines | | 6s; specials/elites within 50m (:221); `_increased_duration` 9s (:265); `_coherency` 5s on allies (:267) |
| veteran_combat_ability_increased_ranged_and_weakspot_damage_base | ranged_damage | +0.15 | while stance active (:293) |
| | ranged_weakspot_damage | +0.15 | |
| | ranged_impact_modifier | +0.50 | |
| veteran_combat_ability_increased_ranged_and_weakspot_damage_outlines | ranged_damage | +0.10 | stacks with base, total +0.25 (:313) |
| | ranged_weakspot_damage | +0.10 | total +0.25 |
| | ranged_impact_modifier | +0.50 | total +1.00 |
| | toughness | 10%/s | replenished while stance active |
| veteran_combat_ability_increased_damage_vs_ogryn_and_monsters | none | (empty) | `conditional_stat_buffs = {}` in 1.14.3. Talent text says +0.25 (:339) |
| veteran_combat_ability_extra_charge | ability_extra_charges | +1 | combat_ability_resource_cost_per_use_modifier 0.33 (:355) |
| veteran_combat_ability_melee_and_ranged_damage_to_coherency | proc | | on combat ability: applies the buff below to coherency (:511) |
| veteran_combat_ability_increased_melee_and_ranged_damage | melee_damage / ranged_damage | +0.10 / +0.10 | 8s (:535) |
| veteran_combat_ability_increase_toughness_to_coherency | toughness_bonus_flat | +75 | 10s (:2307) |
| veteran_combat_ability_revive_nearby_allies | combat_ability_resource_cost_per_use_modifier | 0.50 | shout_radius_modifier −0.33 (:2490) |
| veteran_combat_ability_cooldown_reduction_on_elite_kills | proc | | on special kill: adds buff below (:2129) |
| veteran_combat_ability_cooldown_reduction_on_elite_kills_buff | combat ability CDR | 1s per 1s | 3s, max 1 (:2148) |

### Stealth / Invisibility

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| veteran_invisibility | movement_speed | +0.25 | 8s; kw: invisible; breaks on shoot/hit/action/revive/rescue (:1115) |
| veteran_invisibility_on_combat_ability | proc | | on combat ability: adds veteran_invisibility (:1275) |
| veteran_buffs_after_combat_ability | proc | | applies the post-ability buffs below (:1974) |
| veteran_damage_bonus_leaving_invisibility | damage | +0.30 | 8s post-stealth (:1080) |
| veteran_toughness_bonus_leaving_invisibility | toughness_damage_taken_multiplier | 0.50 (−50%) | 10s post-stealth (:1093) |
| veteran_reduced_threat_generation | threat_weight_multiplier | 0.10 (−90%) | 10s (:2013) |
| veteran_increased_close_damage_after_combat_ability | damage_near | +0.15 | 10s post-ability (:2029) |
| veteran_increased_weakspot_power_after_combat_ability | weakspot_power_level_modifier | +0.20 | 10s post-ability (:2045) |

### Grenades

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| veteran_extra_grenade | extra_max_amount_of_grenades | +1 | (:1287) |
| veteran_improved_grenades | frag_damage | +0.25 | (:1294) |
| | explosion_radius_modifier_frag | +0.25 | |
| | krak_damage | +0.75 | |
| | smoke_fog_duration_modifier | +1.00 (doubles) | |
| veteran_increased_explosion_radius | explosion_radius_modifier | +0.225 | (:550) |
| veteran_extra_grenade_throw_chance | extra_grenade_throw_chance | +0.20 | (:932) |
| veteran_frag_grenade_bleed | bleed stacks | 6 per explosion hit | non-kill (:1784) |
| veteran_grenade_replenishment | grenade | +1 per cycle | frag 60s, krak 90s, smoke 60s (default 75s) (:1813) |
| veteran_aura_gain_grenade_on_elite_kill | grenade | +1 | 5% proc on elite/special death by coherency ally (:2061) |

### Keystones

**Sniper's Focus** (`veteran_snipers_focus` :2738 → `veteran_snipers_focus_stat_buff` :2784): duration 5s, max 10 stacks (15 with `veteran_snipers_focus_stat_buff_increased_stacks` :2863). +3 stacks per ranged weakspot kill; other weakspot hits refresh duration.
| Stat | Per Stack |
|------|-----------|
| ranged_finesse_modifier_bonus | +0.075 |
| reload_speed | +0.01 |
| toughness_replenish_modifier | +0.04 (with toughness talent; also +10% stamina per weakspot kill) |
| At ≥10 stacks: rending_multiplier | +0.15 (via `veteran_snipers_focus_rending_buff` :2884, rending talent) |
| At ≥10 stacks: threat_weight_multiplier | 0.10 (`veteran_snipers_focus_threat_buff` :2876; `threat_bonus` is never set in 1.14.3, so it never applies) |

**Weapon Switch** (`veteran_weapon_switch_passive_buff` :2898): kills with ranged build up to 10 stacks, melee kills build 1 stack; swapping converts them to the buffs below.
| Buff | Stat | Value | Duration |
|------|------|-------|----------|
| ranged_buff (:3065) | ranged_attack_speed | +0.02/stack | 10s, max 10; ends when ranged is unwielded |
| | reload_speed | +0.02/stack | |
| | ranged_critical_strike_chance | +0.33 (until first shot) | conditional |
| melee_buff (:3126) | melee_attack_speed | +0.15 | 10s, max 1; ends when melee is unwielded |
| | dodge_speed_multiplier | ×1.1 | |
| | dodge_distance_modifier | +0.10 | |
| replenish_stamina | stamina | +20% on melee swap | talent |
| replenish_toughness | toughness | +20% on swap with stacks | 3s CD per direction |
| replenish_ammo | ammo | ceil(missing clip × 0.33 × stacks/10) reserve→clip on ranged swap | talent |
| reload_speed (:3111) | reload_speed | +0.20 | 10s |
| melee_stamina_reduction (:3177) | stamina_cost_multiplier | 0.75 | 3s |

**Focus Target** (`veteran_improved_tag` :3200): +1 stack per 1.5s, max 4 (6 with talent). Tag lasts 25s. Stacks apply to the tagged enemy on tag.
| Buff | Stat | Value | Duration |
|------|------|-------|----------|
| veteran_improved_tag_debuff (:3460) | damage_taken_multiplier | 1.05/stack (+5%) | on enemy, max 6 |
| veteran_improved_tag_allied_buff (:3468) | damage | +0.025/stack | 10s, max 4 (6 via `_increased_stacks` :3484); on target death, to coherency |
| dead bonus (talent) | toughness + stamina | +5% + 5% per stack | to coherency on target death |

### Damage / Offense

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| veteran_increase_elite_damage | damage_vs_elites | +0.15 | passive (:733) |
| veteran_big_game_hunter | damage_vs_ogryn_and_monsters | +0.20 | passive (:812) |
| veteran_rending_bonus | rending_multiplier | +0.10 | passive (:1024) |
| veteran_increase_crit_chance | critical_strike_chance | +0.10 | passive (:725) |
| veteran_flanking_damage | flanking_damage | +0.30 | passive; kw: allow_flanking (:3493) |
| veteran_increase_suppression | suppression_dealt | +0.75 | passive (:717) |
| veteran_attack_speed | melee_attack_speed | +0.10 | passive (:1073) |
| veteran_increased_melee_crit_chance_and_melee_finesse | melee_critical_strike_chance | +0.10 | passive (:1009) |
| | melee_finesse_modifier_bonus | +0.25 | |
| veteran_increased_weakspot_damage | weakspot_damage | +0.30 | passive (:2112) |
| veteran_base_ranged_damage | ranged_damage | +0.25 | passive (:2119) |
| veteran_increase_ranged_far_damage | ranged_damage / ranged_damage_far | +0.10 / +0.15 | passive (:1365) |
| veteran_ranged_power_out_of_melee | ranged_damage | +0.15 | no melee hit taken for 8s (:680) |
| veteran_increased_ranged_cleave | ranged_max_hit_mass_attack_modifier | +0.50 | passive (:3503) |
| veteran_reduce_swap_time | wield_speed | +0.50 | passive (:946) |
| veteran_reduce_sprinting_cost | sprinting_cost_multiplier | 0.80 (−20%) | passive (:939) |
| veteran_damage_after_sprinting | proc | | 1 stack per 1s sprinting/sliding (:741) |
| veteran_damage_after_sprinting_buff | damage | +0.0625/stack | 10s, max 4 (=+25%) (:796) |
| veteran_melee_kills_grant_range_damage | ranged_damage | +0.25 | 6s proc (:953) |
| veteran_ranged_kills_grant_melee_damage | melee_damage | +0.25 | 6s proc (:971) |
| veteran_melee_crits_increase_damage | damage | +0.20 | 6s proc on melee crit (:778) |
| veteran_bonus_crit_chance_on_ammo | ranged_critical_strike_chance | +0.10 | conditional: ranged wielded, ≥80% clip (:558) |
| veteran_ads_stamina_boost | critical_strike_chance | +0.25 | while ADS with stamina; drains 0.33/s + 0.1/shot (:1408) |
| | spread / recoil / sway | −0.19 / −0.12 / +0.40 | |
| veteran_reload_speed_on_elite_kill (_effect) | reload_speed | +0.30 | next reload after elite/special kill (:1304, :1322) |
| veteran_reload_speed_on_non_empty_clip | reload_speed | +0.25 | conditional: clip > 0 (:1748) |
| veteran_allies_kills_chance_to_trigger_increased_damage | proc | | 2.5% on ally kill (:2238) |
| veteran_allies_kills_damage_buff | damage / melee_impact_modifier / suppression_dealt | +0.20 / +0.20 / +0.20 | 8s (:2255) |
| veteran_hits_cause_bleed | bleed stacks | 2 per melee hit | non-kill, on target (:989) |
| veteran_crits_apply_rending | rending_debuff_medium | applied to target | proc on melee crit (:2548) |
| veteran_consecutive_hits_apply_rending | rending_debuff | applied to target | 2nd+ consecutive hit on same target (:2499) |

### Critical Strike

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| veteran_dodging_grants_crit | proc | | on successful dodge (:2571) |
| veteran_dodging_crit_buff | critical_strike_chance | +0.05/stack | 8s, max 5 (=+25%) (:2581) |
| veteran_no_ammo_consumption_on_lasweapon_crit | kw: no_ammo_consumption_on_crits | | lasweapon wielded, clip ≥1 (:591) |

### Toughness / Defense

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| veteran_tdr_on_high_toughness | toughness_damage_taken_multiplier | 0.50 (−50%) | conditional: >75% toughness (:2660) |
| veteran_toughness_damage_reduction_per_ally_in_coherency | toughness_damage_taken_multiplier | 1.00 → 0.67 | lerped over 0–3 allies in coherency (:2215) |
| veteran_all_kills_replenish_bonus_toughness | toughness_percentage | 0.05 / 0.10 | per kill (tier 1/2) (:2195) |
| veteran_toughness_on_elite_kill | toughness | 10% instant | elite/special kill (:1373) |
| veteran_toughness_on_elite_kill_effect | toughness | +2%/s | 10s (:1388) |
| veteran_toughness_regen_out_of_melee | toughness | +5%/s | no melee hit taken for 5s (:1674) |
| veteran_ranged_weakspot_toughness_recovery | toughness | 15% | ranged weakspot kill (:1713) |
| veteran_ranged_weakspot_toughenss_buff | toughness_damage_taken_multiplier | 0.90/stack | 8s, max 3 (:1731) |
| veteran_improved_toughness_stamina | proc | | on block broken / toughness broken (:2597) |
| veteran_improved_toughness_buff | toughness_damage_taken_multiplier | 0.67 (−33%) | 5s, after block broken (:2636) |
| veteran_improved_stamina_buff | block_cost_multiplier | 0.50 | 5s, after toughness broken (:2648) |
| veteran_movement_speed_on_toughness_broken | movement_speed | +0.12 | 5s proc (:634) |
| veteran_movement_bonuses_on_toughness_broken | stun_immune + slowdown_immune | +50% stamina | 6s proc, 20s CD (:648) |
| veteran_stamina_on_ranged_dodges | stamina | +30% | on ranged dodge; 3s CD; movement_speed +0.05 (:1932) |
| veteran_reduced_threat_gain | threat_weight_multiplier | 0.10 (−90%) | conditional: standing still (:1949) |
| veteran_suppression_immunity | kw: suppression_immune | | passive (:2185) |
| veteran_increased_move_speed_when_moving_towards_disabled_allies | movement_speed | +0.20 | toward disabled ally or assisting; kw: stun_immune (:2377) |
| | revive_speed_modifier / assist_speed_modifier | +0.20 / +0.20 | |
| veteran_reduced_damage_taken | damage_taken_multiplier | 0.67 (−33%) | 5s after revive (:2474) |

### Coherency Auras

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| veteran_damage_coherency | damage | +0.075 | (:827) |
| veteran_movement_speed_coherency | movement_speed | +0.075 | (:875) |
| veteran_aura_gain_ammo_on_elite_kill | ammo | +0.25% all slots to coherency | own elite/special kill, 5s CD (:1485) |
| veteran_aura_gain_ammo_on_elite_kill_improved | ammo | +0.50% all slots to coherency | 5s CD (:1539) |
| veteran_coherency_aura_size_increase | coherency_radius_modifier | +0.50 | (:819) |
| veteran_share_toughness_gained | toughness | 20% of own toughness gained, to coherency | coherency_radius_modifier +0.50 (:2326) |
| veteran_replenish_toughness_of_ally_close_to_victim | toughness | 15% to nearest ally ≤8m of ranged-kill victim | (:1594) |
| veteran_replenish_toughness_of_ally_close_to_victim_damage_buff | damage | +0.15 | 6s on that ally (:1654) |

### Ammo / Weapons

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| veteran_ammo_increase | ammo_reserve_capacity | +0.25 | (:1056) |
| veteran_clip_size | clip_size_modifier | +0.25 | (:3486) |
| veteran_survivalist_passive | ammo | +1% all slots | elite/special kill, 5s CD (:3510) |
| veteran_bolter_proficiency | spread / recoil / sway | −0.25 / −0.25 / +0.50 | bolter in ranged slot; kw: bolter_proficiency (:1031) |
| veteran_plasma_proficiency | kw: plasma_proficiency | | (:1017) |
| veteran_power_proficiency | weapon_special_max_activations | +1 | kw: power_weapon_proficiency (:1063) |

### Deployables

| Template | Effect |
|----------|--------|
| veteran_better_deployables | keywords: improved_medical_crate, improved_ammo_pickups (:2360) |

---

## ZEALOT

Source: `scripts/settings/buff/archetype_buff_templates/zealot_buff_templates.lua`, `scripts/settings/talent/talent_settings_zealot.lua`. "not in tree" = template exists but no node in `scripts/ui/views/talent_builder_view/layouts/zealot_tree.lua` grants it (unreachable in normal builds).

### Combat Abilities

| Template | Stat | Value | Duration/Notes | Src |
|----------|------|-------|----------------|-----|
| zealot_invisibility | movement_speed | +0.20 | 3s; kw: invisible, allow_backstabbing, allow_flanking; ends on hit/shot/action (bleed/burn/frag/plasma/shock DoT ticks exempt; 0.5s grace) | :4155 |
| | critical_strike_chance | +1.00 (100%) | | |
| | finesse_modifier_bonus | +1.50 | | |
| | backstab_damage | +1.50 | | |
| | flanking_damage | +1.50 | | |
| | melee_rending_multiplier | +1.00 (100%) | | |
| zealot_invisibility_increased_duration | (clone) | | 5s (`zealot_increased_duration.duration`) | :4324 |
| zealot_dash_buff | melee_damage | +0.25 | 3s; max 1; consumed by first melee hit (Fury of the Faithful) | :1227 |
| | melee_critical_strike_chance | +1.00 (100%) | | |
| | melee_rending_multiplier | +1.00 (100%) | | |
| zealot_combat_ability_attack_speed_increase | attack_speed | +0.20 | 11s (10+1) after dash | :4125 |
| zealot_combat_ability_attack_speed_increased_duration | attack_speed | +0.20 | 21s (20+1) | :4144 |
| zealot_channel_toughness_bonus | toughness_bonus_flat | +15/stack | 10s, max 5 (Bolstering Prayer) | :132 |
| zealot_channel_damage | damage | +0.06/stack | 10s, max 5 | :80 |
| zealot_channel_toughness_damage_reduction | toughness_damage_taken_multiplier | 0.92 → 0.60 | stepped −0.08/stack, max 5; 10s | :97 |
| bolstering_prayer_resist_death | kw: unkillable, stun_immune | — | 1.5s, refreshed while channelling | :148 |

### Stealth Modifiers

| Template | Stat | Value | Duration/Notes | Src |
|----------|------|-------|----------------|-----|
| zealot_leaving_stealth_restores_toughness | damage_taken_multiplier | 0.70 (−30%) | 8s post-stealth; +50% toughness on stealth start | :439 |
| zealot_decrease_threat_increase_backstab_damage | threat_weight_multiplier | 0.25 | 5s post-stealth | :454 |
| | backstab_damage | +0.50 | | |
| (zealot_invisibility special rule) | combat ability refund | 50% monster / 30% ogryn / 15% other | first kill during stealth (`zealot_stealth_cooldown_regeneration` talent) | :4155 |
| zealot_combat_ability_weakspot_backstab_hit_cooldown | ability cooldown | −0.75s/s | 2s after melee backstab/weakspot hit | :4058 |
| zealot_cooldown_based_on_health | ability cooldown | up to −0.5s/s | scales with missing HP, full at ≤25% HP | :2506 |
| zealot_increase_ability_cooldown_increase_bonus | combat_ability_resource_flat_cost_per_use | +5 (+5s cooldown) | not in tree | :4579 |
| (same, during stealth) | finesse_modifier_bonus | +0.50 | | |
| | backstab_damage | +0.50 | | |
| zealot_stealth_improved_with_block | perfect_block_timing | +0.20 | 8s after stealth; kw on perfect block: block_unblockable, stun_immune_block_broken; not in tree | :4607 |

### Keystones

**Blazing Piety / Fanatic Rage** (`zealot_fanatic_rage` :773): max 25 stacks (talent resource); +1 per enemy death within 25m and per crit; decay starts 8s after last gain, then 1 stack per `|stacks/5 − 5| × 0.8`s
| Condition | Stat | Value | Src |
|-----------|------|-------|-----|
| At max (`zealot_fanatic_rage_buff`) | critical_strike_chance | +0.15, 8s | :920 |
| (improved talent) | critical_strike_chance | +0.10 additional | :920 |
| At max (toughness talent) | toughness_damage_taken_multiplier | 0.75 (−25%) | :773 |
| At max (toughness talent) | toughness restore | 50% instant, +2%/s while at max | :773 |
| `zealot_fanatic_rage_shared` (shared talent) | critical_strike_chance (allies in coherency) | +0.10, 8s | :976 |
| `zealot_fanatic_rage_minor` / `_major` | critical_strike_chance | +0.10 / +0.0667, 8s; not referenced by any talent | :1178 / :1199 |

**Inexorable Judgement / Quickness** (`zealot_quickness_passive` :165, `zealot_quickness_active` :277): max 20 stacks; gain 1 per 5m moved (sprint ×2), +3 per successful dodge (dodge talent); all stacks consumed on next melee/ranged hit into the active buff, 6s (10s improved, :311)
| Stat | Per Stack |
|------|-----------|
| melee_attack_speed | +0.01 |
| ranged_attack_speed | +0.01 |
| damage | +0.01 |
| dodge_speed_multiplier | ×1.005 |
| dodge_distance_modifier | +0.005 |
| dodge_cooldown_reset_modifier | −0.01 |
| (momentum talent) toughness | +0.005 × stacks /s |
| (toughness-per-stack talent, not in tree) toughness | 2% per stack consumed |

**Martyrdom** (`zealot_martyrdom_base` :1331): lerped per missing health segment, max 5
| Template | Stat | Per Segment | Max | Src |
|----------|------|-------------|-----|-----|
| zealot_martyrdom_base | melee_damage | +0.10 | +0.50 | :1331 |
| zealot_martyrdom_toughness | toughness_damage_taken_modifier | −0.075 | −0.375 | :656 |
| zealot_martyrdom_toughness_modifier | toughness_replenish_modifier | +0.05 | +0.25 | :682 |
| zealot_martyrdom_attack_speed | melee_attack_speed | +0.06 | +0.30 | :1710 |
| zealot_martyrdom_cdr (not in tree) | ability cooldown | −0.1s/s | −0.5s/s | :708 |

### Until Death (Resist Death)

| Template | Stat | Value | Duration/Notes | Src |
|----------|------|-------|----------------|-----|
| zealot_resist_death | kw: unkillable | — | 8s on lethal damage; 120s CD; kw resist_death while off CD | :3467 |
| zealot_resist_death_lower_cooldown | (clone) | — | 75s CD; not in tree | :3562 |
| zealot_resist_death_improved_with_leech | (variant) | — | 5s, 120s CD; heals 0.7% dmg dealt (melee ×3) up to 25% HP; not in tree | :3564 |
| zealot_resist_death_leech | heal | 0.7% of dmg dealt (melee ×3) | while unkillable, up to 25% HP (`zealot_resist_death_heal` talent; also staggers on proc) | :4961 |
| zealot_resist_death_fire | burn stacks (flamer_assault) | 3 melee / 1 ranged per hit | while unkillable, max 12 on target | :5018 |
| zealot_resist_death_golden_toughness_buff | toughness_bonus_flat | +5/stack | +1 stack/s while unkillable, 5s, max 8 (+40) | :5126 |
| zealot_resist_death_temp | kw: unkillable | — | 4s after combat ability / leaving stealth | :5142 |
| zealot_resist_death_offensive | damage | +0.10 | while unkillable; not in tree | :5084 |
| | attack_speed | +0.10 | | |
| zealot_resist_death_recuperate | heal | 50% of damage taken over 3s | while unkillable; not in tree | :5159 |

### Toughness Restoration

| Template | Value | Notes | Src |
|----------|-------|-------|-----|
| zealot_toughness_on_heavy_kills | 10% | per heavy-attack kill | :471 |
| zealot_toughness_on_dodge | 15% | 0.5s CD | :499 |
| zealot_toughness_on_ranged_kill | 4% | per ranged kill; not in tree | :485 |
| zealot_toughness_regen_in_melee | 2.5%/s base | +1%/s per extra enemy within 5m (monster/captain counts 6), cap 7.5%/s | :1475 |
| zealot_toughness_while_shooting | 10%/s | while shooting (+0.5s) | :4637 |
| zealot_melee_kills_restore_toughness_to_target | 7.5% to ally targeted by the kill, 5% self | melee kill | :4777 |
| zealot_elite_kills_empowers_effect | 15% over 5s | + damage +0.10 5s, on elite kill | :2018 |
| zealot_backstab_allied_toughness_buff | 10%/s + toughness_damage_taken_modifier +0.10 | 5s to coherency on backstab kill; not in tree | :3068 |
| zealot_increased_toughness_recovery_from_kills | toughness_melee_replenish +0.75 | not in tree | :1434 |

### Defense

| Template | Stat | Value | Duration/Notes | Src |
|----------|------|-------|----------------|-----|
| zealot_reduced_toughness_damage_taken_on_critical_strike_hits_effect | toughness_damage_taken_multiplier | 0.60 (−40%) | 4s on crit | :1456 |
| zealot_damage_reduction_after_dodge | damage_taken_multiplier | 0.75 (−25%) | 2.5s on dodge | :4425 |
| zealot_weakspot_damage_reduction_effect | damage_taken_multiplier | 0.85 (−15%) | 4s on weakspot kill | :2129 |
| zealot_reduced_damage_from_ranged | ranged_damage_taken_multiplier | 0.80 (−20%) | passive | :4727 |
| zealot_preacher_segment_breaking_half_damage | health_segment_damage_taken_multiplier | 0.60 | passive; kw health_segment_breaking_reduce_damage_taken | :752 |
| zealot_preacher_more_segments | extra_max_amount_of_wounds | +2 | passive | :1114 |
| zealot_corruption_resistance_stacking | corruption_taken_multiplier | 1.00 → 0.50 | −0.10 per missing segment | :3092 |
| zealot_preacher_ally_defensive_buff | damage_taken_multiplier | 0.40 (−60%) | 4s on the attacked unit, 8s CD | :551 |
| zealot_preacher_push_on_hit | push | power 2000, radius 2.75 | on melee hit received, 8s CD | :581 |
| zealot_movement_enhanced | movement_speed | +0.15 | 2s on damage taken; kw slowdown_immune + stun_immune (template-level) | :3696 |
| zealot_recuperate_a_portion_of_damage_taken | heal | 20% of damage taken over 4s | | :3727 |
| zealot_revive_speed | revive_speed_modifier | +0.25 | passive; effect :2269 on revive/rescue: movement_speed +0.10, TDR 0.85, 5s | :2248 |
| zealot_uninterruptible_no_slow_heavies | kw: uninterruptible, stun_immune | — | during windup; weapon_action_movespeed_reduction_multiplier ×0 | :2039 |
| zealot_stamina_on_block_break | stamina | +50% | on block break, 12s CD; kw stun_immune_block_broken | :2477 |
| zealot_melee_crits_restore_stamina | stamina | +10% | melee crit, 1s CD | :2286 |

### Coherency Auras

| Template | Stat | Value | Notes | Src |
|----------|------|-------|-------|-----|
| zealot_coherency_toughness_damage_resistance_improved | toughness_damage_taken_multiplier | 0.85 (−15%) | Benediction; max 1 | :3334 |
| zealot_coherency_toughness_damage_resistance | toughness_damage_taken_multiplier | 0.925 (−7.5%) | not in tree | :3277 |
| zealot_preacher_coherency_corruption_healing_improved | corruption heal | 1.5/s | Beacon of Purity | :1048 |
| zealot_preacher_coherency_corruption_healing | corruption heal | 0.5/s | not in tree | :1008 |
| zealot_stamina_cost_multiplier_aura | stamina_cost_multiplier | 0.85 (−15%) | Loner; max 1 | :3402 |
| | stamina_regeneration_delay | −0.15 | | |
| zealot_backstab_damage | backstab_damage | +0.25 | coherency_id stab_guy_backstab_coherency_aura; kw allow_backstabbing, allow_flanking | :4333 |
| | flanking_damage | +0.25 | | |

### Offense

| Template | Stat | Value | Duration/Notes | Src |
|----------|------|-------|----------------|-----|
| zealot_increased_melee_attack_speed | melee_attack_speed | +0.10 | passive | :1379 |
| | movement_speed | +0.05 | | |
| zealot_damage_vs_elites | damage_vs_elites | +0.15 | passive | :2101 |
| zealot_damage_vs_nonthreat | damage_vs_nonthreat | +0.20 | passive | :2230 |
| zealot_preacher_damage_vs_disgusting | disgustingly_resilient_damage | +0.20 | passive; resistant_damage +0.20 | :997 |
| zealot_dmg_vs_burning_electrocuted | damage_vs_burning / damage_vs_electrocuted | +0.15 each | passive | :4719 |
| zealot_close_ranged_damage | damage_near | +0.25 | while ranged wielded | :3835 |
| zealot_offensive_vs_many | damage | +0.02/stack | max 5 (+0.10); 1 stack at ≥2 enemies in 5m, +1 per 2 more | :3123 |
| | max_hit_mass_attack_modifier | +0.10/stack | max +0.50 | |
| zealot_stacking_melee_damage_effect | melee_damage | +0.04/stack | 5s, max 5, on melee hit | :3881 |
| zealot_stacking_melee_damage_after_dodge_effect | melee_damage | +0.05/stack | 8s, max 3 | :2168 |
| zealot_preacher_melee_increase_next_melee_proc | melee_damage | +0.05 per enemy hit | max 5 (+0.25), next sweep | :1130 |
| zealot_more_power_when_low_on_stamina | melee_damage | up to +0.20 | lerped by missing stamina | :4385 |
| zealot_melee_damage_on_stamina_depleted | melee_damage | +0.20 | 5s on stamina depleted | :4368 |
| zealot_weapon_special_damage_effect | melee_damage | +0.20 | 5s after melee special, consumed on sweep | :4754 |
| zealot_backstab_periodic_damage | backstab_damage | +0.50 | ready every 8s; kw allow_backstabbing | :3215 |
| zealot_bleeding_crits | bleed | 2 stacks per damaging melee crit | | :1586 |
| zealot_bleeding_crits_effect | melee_critical_strike_chance | +0.10/stack | 3s, max 3; on melee hit vs bleeding / bleed kill | :1636 |
| zealot_bled_enemies_take_more_damage_effect | damage_taken_multiplier (target) | 1.15 (+15%) | 5s on bleed applied | :2213 |
| zealot_push_attacks_attack_speed | melee_attack_speed | +0.10 | 5s, attack after push | :2594 |
| zealot_critstrike_damage_on_dodge | finesse_modifier_bonus | +0.50 | 3s proc on dodge | :4347 |
| zealot_improved_weapon_handling_after_dodge | spread_modifier | −0.75 | 3s proc on dodge | :313 |
| | recoil_modifier | −0.50 | | |
| zealot_combat_ability_crits_reduce_cooldown | ability cooldown | −1s/s | 3.25s after melee crit (`zealot_crits_cooldown_buff`) | :3969 |
| zealot_reload_from_melee | ammo to clip | 10% of missing clip per melee kill | | :4671 |
| zealot_suppress_on_backstab_kill | suppression | 8m area | heavy backstab kill, 5s CD | :2794 |
| zealot_passive_replenish_throwing_knives_from_melee_kills | grenade charge | +1 knife | elite/special melee kill | :3897 |
| zealot_improved_stun_grenade | explosion_radius_modifier_shock | +0.50 | passive | :513 |
| zealot_fotf_refund_cooldown | ability cooldown | 20% refund | elite/special kill within 5s of dash | :2821 |
| zealot_flanking_damage | flanking_damage | +0.30 | passive; kw allow_flanking; not in tree | :4525 |
| zealot_improved_weapon_swapping_impact | melee_impact_modifier | +0.30 | 5s on empty clip; not in tree | :361 |
| (same) | melee_attack_speed | +0.10 | | |
| zealot_improved_weapon_swapping_reload_speed_buff | reload_speed | +0.06/stack | max 5, melee kill, until reload; not in tree | :395 |
| (same) | wield_speed | +0.06/stack | | |
| zealot_pious_stabguy_increased_weaskpot_impact | melee_weakspot_impact_modifier | +0.50 | passive (name typo is in source); not in tree | :1123 |

### Sprint / Mobility

| Template | Stat | Value | Notes | Src |
|----------|------|-------|-------|-----|
| zealot_sprint_improvements | sprinting_cost_multiplier | 0.90 (−10%) | slowdown_immune after 1s sprinting | :2568 |
| (same) | sprint_movement_speed | +0.10 | | |
| zealot_sprinting_cost_reduction | sprinting_cost_multiplier | 0.80 (−20%) | not in tree | :4326 |
| zealot_increased_sprint_speed | sprint_movement_speed | +0.05 | kw sprint_dodge_in_overtime; not in tree | :4442 |

---

## PSYKER

Source: `scripts/settings/buff/archetype_buff_templates/psyker_buff_templates.lua`, `scripts/settings/talent/talent_settings_psyker.lua`

### Keystones

**Warp Siphon / Souls** (`psyker_souls` :314, `psyker_souls_increased_max_stacks` :336): max 4 stacks (6 improved), 25s duration, refreshed on stack
| Template | Stat | Value |
|----------|------|-------|
| psyker_passive_souls_from_elite_kills (:165) | soul on elite/special kill | 1 soul (2 with increased soul generation) |
| psyker_souls_increase_damage (:1532) | damage (lerped by souls/6) | 0 → +0.24 (4 souls = +0.16; denominator is always 6) |
| psyker_reduced_warp_charge_cost_and_venting_speed (:1510) | warp_charge_amount (lerped by souls/6) | 1.0 → 0.52 (4 souls = 0.68) |
| psyker_souls_replenish_toughness_stacking_buff (:1416) | toughness regen | 6%/s for 5s, on soul gain |
| psyker_soul_on_warpfire_kill (:2122) | soul on warpfire kill | 10% chance |
| psyker_aura_souls_on_kill (:1626) | soul on coherent ally's kill | 4% chance |
| psyker_elite_kills_add_warpfire (:1554) | warpfire on elite/special kill | 2 stacks to enemies within 4m |
| Per soul: ability CDR (`_souls_proc_func`) | restore_ability_charge_percentage | +7.5% per soul; souls consumed on combat ability |

**Disrupt Destiny / Marks** (`psyker_marked_enemies_passive` :767, target range 40m; bonus `psyker_marked_enemies_passive_bonus_stacking` :985): max 15 (25 improved :1004), 5s (10s improved :1006)
| Stat | Per Stack |
|------|-----------|
| damage | +0.01 |
| critical_strike_damage | +0.02 |
| weakspot_damage | +0.025 |
| (per-mark proc `psyker_marked_enemies_passive_bonus` :1008, 2.5s) movement_speed | +0.20; toughness 25% over duration; count_as_dodge_vs_ranged |
| weakspot mark kill (talent) | 3 stacks instead of 1 |
| mark kill vent (talent) | 100% chance, vents 5% peril |

**Overcharge Stance** (`psyker_overcharge_stance` :1036): ends at 100% peril; peril rises passively, faster over time
| Stat | Value | Notes |
|------|-------|-------|
| damage (base) | +0.10 flat | + lerped 0→+0.30 (1 stack/s, max 30) |
| weakspot_damage | +0.10 | flat |
| critical_strike_chance | +0.20 | |
| finesse_modifier_bonus (weakspot variant) | lerped 0→+0.30 | conditional on weakspot talent; +1 stack per weakspot kill |
| toughness regen | 2.5%/s | |
| keywords | psyker_overcharge, suppression_immune, psychic_fortress | |

Post-stance (`psyker_overcharge_stance_damage` :1173; `psyker_overcharge_stance_finesse_damage` :1199): duration 10s, max 30 stacks
- damage: +0.01/stack accumulated during stance (finesse variant also finesse_modifier_bonus +0.01/stack)
- `psyker_overcharge_stance_cool_off` (:1165): psychic_fortress, 1.5s
- `psyker_overcharge_stance_infinite_casting` (:1223): psychic_fortress, 11.5s (replaces cool-off with talent)

Conditional during stance:
| Template | Stat | Value |
|----------|------|-------|
| psyker_overcharge_reduced_warp_charge (:1204) | warp_charge_amount | 0.80 (−20%) |
| | vent_warp_charge_speed | 0.70 (vent duration ×0.70) |
| psyker_overcharge_reduced_toughness_damage_taken (:1231) | toughness_damage_taken_multiplier | 0.80 |
| psyker_overcharge_increased_movement_speed (:1249) | movement_speed | +0.20 |
| psyker_overcharge_weakspot_kill_bonuses_buff (:1284) | finesse_modifier_bonus | +0.10/stack, max 25, ends with stance (proc :1267, no talent ref) |

### Abilities

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| psyker_shout_warp_generation_reduction (:415) | warp_charge_amount | 0.99/stack (0.98 improved) | 5s, max 25; 1 stack per enemy hit by shout (proc :401) |
| psyker_shout_applies_warpfire (:358) | warpfire on shout hit | ceil(peril × 6) stacks, 1–6 | |
| psyker_discharge_damage_debuff (enemy) (:442) | damage | −0.10 | 8s, applied to enemies hit by shout |
| | damage_taken_multiplier | 1.10 | |
| psyker_efficient_smites (:473) | warp_charge_amount_smite | 0.50 | 10s after combat ability (proc :460) |
| | smite_attack_speed | +0.75 | |
| psyker_combat_ability_extra_charge (:452) | ability_extra_charges | +1 | |
| psyker_boost_allies_in_sphere_buff (:2538) | toughness regen | 10%/s | while inside Telekine Dome |
| psyker_boost_allies_in_sphere_end_buff (:2551) | toughness_damage_taken_multiplier | 0.50 | 5s after leaving Dome |
| psyker_force_field_buff (:2606) | toughness_damage_taken_multiplier | 0.80 | 6s on Shield pass, once per ally per shield (proc :2566) |
| | movement_speed | +0.10 | |
| psyker_shield_stun_passive (:2485) | stun enemies passing shield | 20% (100% specials/monsters) | applies psyker_stun_effect (:2729) 3s; specials deal 8 dmg to shield |

### Passive Nodes

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| psyker_damage_to_peril_conversion (:1730) | damage_taken_multiplier | 0.75 | conditional: peril <97%; damage ×0.0025 → peril (cap 97%) |
| psyker_damage_resistance_stun_immunity (:1790) | damage_taken_multiplier | 0.90 | always; stun_immune at peril ≥97% |
| psyker_damage_resistance_stun_immunity_duration (:1822) | stun_immune | 4s | after peril drops below 97% |
| psyker_damage_vs_ogryns_and_monsters (:1838) | damage_vs_ogryn_and_monsters | +0.20 | |
| psyker_warp_glass_cannon (:3367) | warp_charge_amount | 0.60 (−40% peril gen) | toughness_replenish_multiplier ×0.70 |
| psyker_chance_to_vent_on_kill (:491) | warp_charge_amount | 0.90 (−10%) | 10% chance on kill to vent 10% peril |
| psyker_melee_attack_speed (:3172) | melee_attack_speed | +0.10 | |
| psyker_melee_toughness (:3644) | toughness_melee_replenish | +1.0 | no talent ref |
| psyker_toughness_on_melee (:3788) | toughness | 2.5% per melee hit (first target) | melee weakspot kill: 15% over 3s (:3807) |
| psyker_improved_dodge (:3075) | extra_consecutive_dodges | +1 | dodge_linger_time_modifier +0.50 |
| psyker_stat_mix (:1845) | warp_charge_dissipation_multiplier | 0.20 (×) | stamina_modifier +2, toughness_replenish_modifier +0.25 |
| psyker_coherency_aura_size_increase (:1854) | coherency_radius_modifier | +0.75 | |
| psyker_increased_warp_damage (:3824) | warp_damage | +0.15 | |
| psyker_increased_blitz_damage (:3834) | smite_damage, chain_lightning_damage, psyker_throwing_knives_damage_multiplier | +0.20 each | |
| psyker_brain_burst_improved (:524) | smite_damage_multiplier | 1.50 (×) | |
| psyker_smite_on_hit (:1988) | auto-smite elite/special/monster on hit | 100%, 12s cooldown | not bombers |
| psyker_reduced_throwing_knife_cooldown (:531) | grenade_ability_resource_regen_modifier | +0.30 | |
| psyker_throwing_knives_piercing (:2791) | psyker_smite_max_hit_mass_attack/impact_modifier | +0.50 each | |
| psyker_throwing_knives_ability_recharge (:2799) | restore knives on combat ability | 5 charges | |
| psyker_increased_vent_speed (:2835) | vent_warp_charge_speed | 0.70 (vent duration ×0.70) | |
| psyker_alternative_peril_explosion (:3651) | overheat_explosion_damage_modifier | +1.00 | radius +0.25, speed +1.65; costs 1 wound unless explosion kills an elite (instakill at ≤1 wound) |
| psyker_reload_speed_warp (:3466) | reload_speed | +0.30 | conditional: peril ≤80%; reload adds up to 15% peril (scaled by refill) |
| psyker_block_costs_warp_charge (:1894) | warp_charge_block_cost | 0.25 | conditional: peril <97%; block_gives_warp_charge |
| psyker_weapon_attacks_peril_equilibrium (:3849) | peril per non-warp melee/ranged hit | +2% | only while peril <75%, capped at 75% |

### Peril Scaling (lerped by peril %)

| Template | Stat | Min→Max |
|----------|------|---------|
| psyker_warp_charge_increase_force_weapon_damage (:1489) | damage | 0→+0.20 |
| psyker_warp_charge_reduces_toughness_damage_taken (:1937) | toughness_damage_taken_multiplier | 0.90→0.67 |
| psyker_warp_attacks_rending (:3375) | warp_attacks_rending_multiplier | 0→+0.20 |
| psyker_cleave_from_peril (:3179) | max_hit_mass_attack_modifier | 0→+1.00 |
| psyker_force_staff_wield_speed (:3623) | wield_speed | 0→+0.50 |
| psyker_force_staff_melee_attack_bonus (:3576) | force_staff_melee_damage | 0→+1.00; vents 10% on staff sweep (no talent ref) |

### Stacking Combat Buffs

| Template | Stat | Per Stack | Duration/Max |
|----------|------|-----------|--------------|
| psyker_cycle_stacking_warp_damage (:2864) | warp_damage | +0.05 | 10s, max 5; on non-warp kill (proc :2842) |
| psyker_cycle_stacking_non_warp_damage (:2880) | damage / warp_damage | +0.05 / −0.05 | 10s, max 5; on warp kill |
| psyker_cycle_stacking_melee_damage_stacks (:2897) | melee_damage | +0.05 | max 4; consumed on melee hit |
| psyker_cycle_stacking_ranged_damage_stacks (:2918) | ranged_damage | +0.05 | max 4; consumed on ranged hit |
| psyker_crits_empower_warp_buff (:2970) | damage | +0.03 | 10s, max 5; on crit (proc :2939) |
| psyker_stacking_movement_buff (:3053) | movement_speed | +0.05 | 4s, max 3; +10% toughness over 4s; on crit (proc :3018) |
| psyker_throwing_knife_stacking_speed_buff (:2825) | psyker_throwing_knife_speed_modifier | +0.05 | 8s, max 5 (proc :2815) |
| psyker_guaranteed_ranged_shot_on_stacked (:3113) | guaranteed_ranged_critical_strike | at 5 stacks | 1 stack per weakspot hit (proc :3083); consumed on ranged crit |
| psyker_force_staff_quick_attack_debuff (enemy) (:3566) | warp_damage_taken_multiplier | ×1.06 | 10s, max 5 (proc :3548) |

### Empowered Psyche (charge stacks)

`psyker_empowered_grenades_passive` (:2275, improved :2380): 10% chance per kill to gain a charge (elite kill guaranteed with talent); max 1 charge (3 with talent); consumed on blitz use. Visual/stat buff `psyker_empowered_grenades_passive_visual_buff` (:2382, increased :2482)
| Stat | Value |
|------|-------|
| chain_lightning_damage | +2.0 |
| chain_lightning_jump_time_multiplier | 0.50 (×) |
| psyker_smite_cost_multiplier | 0 (free smite) |
| smite_attack_speed | +0.50 |
| smite_damage | +0.50 |
| toughness to coherency allies (talent) | 20% on empowered blitz use |
| psyker_increased_chain_lightning_size (:2163) | +1 max jumps, +1 max radius |

### Coherency Auras

| Template | Stat | Value |
|----------|------|-------|
| psyker_aura_damage_vs_elites (:1307) | damage_vs_elites | +0.10 |
| psyker_aura_crit_chance_aura (:1355) | critical_strike_chance | +0.05 |
| psyker_aura_ability_cooldown (:2621) | combat_ability_resource_cost_per_use_modifier | −0.075 |
| psyker_aura_ability_cooldown_improved (:2675) | combat_ability_resource_cost_per_use_modifier | −0.10 |
| psyker_aura_toughness_on_ally_knocked_down (:3148) | toughness to coherency allies | 100% on ally knocked down |

### Toughness

| Template | Value | Notes |
|----------|-------|-------|
| psyker_toughness_on_warp_kill (:1439) | 7.5% | instant on warp kill |
| psyker_toughness_on_warp_generation (:1453) / psyker_toughness_on_vent (:1472) | Δ% × 0.40 | proportional to peril change; generation-only talent tooltip shows 0.25 (`toughness_4`) but buff uses 0.40 |
| psyker_killing_enemy_with_warpfire_boosts_boost_buff (:3346) | +5% crit, 15% toughness over 5s | on warpfire-burning enemy death (proc :3313) |
| psyker_soulblaze_reduces_damage_taken (:3404) | toughness_damage_taken_multiplier 0.67 | 3s proc on applying warpfire |

### Misc

| Template | Effect |
|----------|--------|
| psyker_venting_improvements (:1959) | movement_speed +0.05; no movement penalty during vent/reload |
| psyker_smite_vulnerable_debuff (enemy) (:1884) | non_warp_damage_taken_multiplier ×1.25, 5s (proc :1862) |
| psyker_force_staff_bonus_buff (:3758) | force_staff_single_target_damage +0.20, 5s on full charge (proc :3709) |
| psyker_force_staff_secondary_bonus_buff (:3773) | force_staff_secondary_damage +0.10, 5s on primary/flame shot |
| psyker_cooldown_buff (:1693) | restores 0.5s ability cooldown per second for 3s on own elite/special kill (proc :1662) |
| psyker_melee_weaving (:3200) | warp_charge_amount 0.80 for 4s + vents 10% peril on melee weakspot kill |
| psyker_ranged_crits_vent (:3424) | vents 4% peril on non-warp ranged crit |
| psyker_dodge_after_crits (:2986) | count_as_dodge_vs_ranged for 1s after crit |
| psyker_chain_lightning_heavy_attacks (:3528) | heavy hits apply psyker_heavy_swings_shock (improved variant with talent) |

---

## OGRYN

Source: `scripts/settings/buff/archetype_buff_templates/ogryn_buff_templates.lua`, `scripts/settings/talent/talent_settings_ogryn.lua`

### Base Passives (always active)

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| ogryn_base_passive_tank | damage_taken_multiplier | 0.80 (−20% DR) | (:58) |
| | toughness_damage_taken_multiplier | 0.75 (−25% TDR) | |
| | static_movement_reduction_multiplier | 0 | |
| | damage_taken_multiplier (dodging) | 0.50 (−50%) | while dodging + 0.25s linger after dodge end |
| ogryn_base_passive_revive | revive_speed_modifier | +0.25 | (:83) |
| | assist_speed_modifier | +0.25 | |
| ogryn_passive_revive | push_speed_modifier | −0.90 | uninterruptible while reviving/pulling up/rescuing/removing net (:1000) |
| ogryn_corruption_resistance | corruption_taken_multiplier | 0.60 (−40%) | (:2892) |

### Keystone: Heavy Hitter

`ogryn_passive_heavy_hitter` (:166) adds stacks of `ogryn_heavy_hitter_damage_effect` (:251) on the first target of a melee hit (not push): light 1 stack, heavy 2 stacks. Duration 7.5s, refresh on stack, max 8. The lerped buffs scale with current stacks / 8 and come from separate keystone modifier talents.

| Template | Stat | Per Stack | At Max (8) | Notes |
|----------|------|-----------|------------|-------|
| ogryn_heavy_hitter_damage_effect | melee_damage | +0.03 | +0.24 | base keystone (:251) |
| ogryn_heavy_hitter_tdr | toughness_damage_taken_multiplier (lerped) | −0.0125 | 0.90 (−10% TDR) | talent (:281) |
| ogryn_heavy_hitter_cleave | max_melee_hit_mass_attack_modifier (lerped) | +0.125 | +1.00 | talent (:295) |
| ogryn_heavy_hitter_stagger | melee_impact_modifier (lerped) | +0.075 | +0.60 | talent (:309) |
| ogryn_heavy_hitter_max_stacks_improves_toughness | toughness_melee_replenish (lerped) | +0.15 | +1.20 | talent (:267) |
| ogryn_heavy_hitter_attack_speed_effect | attack_speed | — | +0.10 | at max stacks only; exits below max (:323) |

Talent `ogryn_heavy_hitter_light_attacks_refresh`: light attacks refresh duration (special rule).

### Keystone: Carapace Armor (Feel No Pain)

`ogryn_carapace_armor_parent` (:610) → `ogryn_carapace_armor_child` (:584): max 10 stacks, start at max, `stack_offset = -1`. Lose a stack on damaging hit received (1s ICD; blocked hits and imperium attackers ignored); regain a stack every 2s (`restore_child_duration`). Talent: pushes that hit add a stack.

| Stat | Per Stack | At 10 Stacks |
|------|-----------|--------------|
| toughness_replenish_modifier | +0.03 | +0.30 |
| toughness_damage_taken_multiplier | ×0.97 | ≈0.74 |
| (with `ogryn_carapace_armor_more_toughness` talent) | +0.025 additional replenish | +0.25 |

`ogryn_carapace_armor_explosion_on_zero_stacks_effect` (:707): talent; triggers when stacks drop to ≤5: explosion (`ogryn_carapace_armor_explosion`, default power) + 50% toughness restore. 30s duration acts as CD.

### Point-Blank Barrage (Ranged Stance)

`stance_duration` = `ogryn_1.combat_ability.duration` = 12s. On stance end, refunds 50% of ammo spent (`ammo_return`).

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| ogryn_ranged_stance | ranged_attack_speed | +0.25 | 12s (:1822) |
| | reload_speed | +0.65 | |
| ogryn_ranged_stance_no_movement_penalty_buff | alternate_fire_movement_speed_reduction_modifier | 0.50 | 12s, while ranged wielded (:2274) |
| | weapon_action_movespeed_reduction_multiplier | 0.50 | |
| | damage_near | +0.15 | |
| ogryn_ranged_stance_armor_pierce | ranged_rending_multiplier | +0.15 | 12s (:2324) |
| | ranged_damage | +0.15 | |
| ogryn_ranged_stance_toughness_regen | toughness per shot | 2.5% | 12s (:2303) |
| | toughness per reload | 15% | |
| ogryn_ranged_stance_fire_shots | burn (`flamer_assault`) on ranged minion hit | 4 stacks | max 16 on target; 12s (:2357) |

### Bull Rush Buffs

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| ogryn_charge_speed_on_lunge | movement_speed | +0.25 | 5s after lunge end (:877) |
| | melee_attack_speed | +0.25 | |
| ogryn_charge_trample_buff | damage | +0.025/stack | 10s, max 20 (=+50%), stack per lunge hit (:955) |
| ogryn_base_lunge_toughness_and_damage_resistance | melee_heavy_damage | +0.50 | while lunging (:971) |
| | damage_taken_multiplier | 0.75 | |
| ogryn_charge_bleed | bleed on lunge hit | 5 stacks | once per target per lunge (:894) |
| ogryn_bull_rush_hits_replenish_toughness | toughness per lunge hit | 10% | (:1790) |
| ogryn_allied_movement_speed_buff | movement_speed | +0.20 | 6s for coherent allies; stun_immune + suppression_immune (:1303) |

### Offense

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| ogryn_crit_damage_increase | critical_strike_damage | +0.75 | passive (:3486) |
| ogryn_far_damage | damage_far | +0.15 | passive (:2885) |
| ogryn_weakspot_damage | melee_weakspot_power_modifier | +0.10 | passive (:3123) |
| ogryn_increased_ammo_reserve_passive | ammo_reserve_capacity | +0.25 | passive (:1930) |
| ogryn_increased_clip_size | clip_size_modifier | +0.25 | passive (:2083) |
| ogryn_increased_suppression | suppression_dealt | +0.25 | passive (:2125) |
| ogryn_suppression_increase | suppression_dealt | +0.25 | passive (:3076) |
| ogryn_passive_stagger | melee_impact_modifier | +0.25 | passive; +5% stamina per melee stagger, 0.75s CD (:1025) |
| ogryn_better_ogryn_fighting | damage_vs_ogryn / damage_vs_chaos_plague_ogryn | +0.30 | (:1105) |
| | ogryn_damage_taken_multiplier / damage_taken_by_chaos_plague_ogryn_multiplier | 0.70 | −30% damage taken from ogryns + Plague Ogryn |
| ogryn_increased_reload_speed_on_multiple_hits_effect | reload_speed | +0.15 | 3 hits within 0.5s; lasts until next reload (:2177) |
| ogryn_increased_damage_after_reload | ranged_damage | +0.15 | 8s post-reload (:2065) |
| ogryn_reload_speed_on_empty | reload_speed | +0.20 | when clip empty (:2757) |
| ogryn_rending_on_elite_kills | rending_multiplier | +0.15 | 10s on elite kill (:353) |
| ogryn_fully_charged_attacks_gain_damage_and_stagger | melee_damage | +0.40 | during fully charged swing (:846) |
| | melee_impact_modifier | +0.40 | |
| ogryn_windup_increases_power_child | melee_damage +0.075, melee_impact_modifier +0.075 | per stack | max 4; 1/windup tick, full on auto-complete; ends on sweep (:2507) |
| ogryn_melee_damage_after_heavy | melee_damage | +0.15 | 5s after heavy that hits (:2852) |
| ogryn_block_increases_power_active_buff | melee_impact_modifier | +0.10/stack | 6s, max 8 (=+80%) (:2928) |
| ogryn_stacking_attack_speed_active_buff | melee_attack_speed | +0.025/stack | 5s, max 5 (=+12.5%); from 2nd chained hit, ends on miss (:3006) |
| ogryn_melee_revenge_damage_buff | damage | +0.15 | 5s on melee hit received or dodge (:1729) |
| ogryn_hitting_multiple_with_melee_grants_melee_damage_bonus | melee_damage (lerped) | +0.03/target | max 10 targets (=+0.30), by previous sweep (:1745) |
| ogryn_block_all_attacks_perfect_damage_boost | melee_damage | +0.20 | 5s on perfect block, ends after next sweep (:3461) |
| ogryn_stagger_cleave_on_third_active_buff | max_hit_mass_attack_modifier +0.25, melee_impact_modifier +0.25 | | 3rd consecutive hitting sweep (:2814) |
| ogryn_big_box_of_hurt_more_bombs | ogryn_grenade_box_cluster_amount | +3 | passive (:3130) |
| ogryn_increase_explosion_radius | explosion_radius_modifier | +0.275 | passive (:745) |
| ogryn_movement_speed_on_ranged_kill | movement_speed | +0.20 | 3s on ranged kill (:2219) |

### Enemy Debuffs / On-Hit Effects

| Template | Effect | Value | Notes |
|----------|--------|-------|-------|
| ogryn_staggering_damage_taken_increase (enemy) | melee_damage_taken_modifier | +0.15 | 5s, on melee stagger hit / push on staggered (:3180) |
| ogryn_recieve_damage_taken_increase_debuff (enemy) | damage_taken_modifier | +0.15 | 5s, on damaging melee hit (:781) |
| ogryn_heavy_attacks_bleed | bleed | heavy 4 / light 1 stacks | damaging melee hit (:1115) |
| ogryn_frag_bomb_bleed | bleed | 12 stacks | frag grenade hits (:2452) |
| ogryn_box_bleed | bleed | 2 stacks | Big Box cluster hits (:2532) |
| ogryn_explosions_burn | burn (`flamer_assault`) | 1 stack (close 2) | max 8 on target; explosion hits (:2417) |
| ogryn_pushing_applies_brittleness | rending_debuff | 4 stacks | on push hit (:3377) |
| ogryn_dodge_stagger | ogryn_dodge_impact | power 500 × falloff | dodging into non-elite/special human-sized enemies (:3083) |

### Defense

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| ogryn_melee_attacks_give_mtdr_stacking_buff | melee_damage_taken_multiplier | ×0.96/stack | max 5 (≈0.815); stack per hitting sweep, cleared on melee hit taken (:2732) |
| ogryn_ranged_damage_immunity | ranged_damage_taken_multiplier | 0.80 | 2.5s, 4s CD (:3284) |
| ogryn_movement_boost_on_ranged_damage | ranged_damage_taken_multiplier | 0.25 | 1s(!), 6s CD (:2582) |
| ogryn_windup_reduces_damage_taken | damage_taken_multiplier | 0.85 | during windup (:513) |
| ogryn_windup_is_uninterruptible | uninterruptible, weapon_action_movespeed_reduction_multiplier 0 | | during windup (:533) |
| ogryn_bracing_reduces_damage_taken | damage_taken_multiplier | 0.75 | while braced or ≤0.5s after shooting (:556) |
| ogryn_regen_toughness_on_braced | toughness | 12.5%/s | while braced/shooting (:2237) |
| ogryn_damage_reduction_on_high_stamina | damage_taken_multiplier | 0.875 | stamina >75% (:2944) |
| ogryn_damage_reduction_after_elite_kill | damage_taken_multiplier | 0.90 | 5s on elite/special kill (:2698) |
| ogryn_reduce_damage_taken_per_bleed | damage_taken_multiplier (lerped) | 1.0→0.70 | bleeding enemies in melee range, max 6, 1s check (:1468) |
| ogryn_reduce_damage_taken_on_disabled_allies | damage_taken_multiplier (lerped) | 1.0→0.40 | allies needing help within 20m, max 3 (:1543) |
| ogryn_increased_toughness_at_low_health | toughness_replenish_modifier | +1.00 | HP <50% (:1616) |
| ogryn_heavy_hits_toughness | toughness | heavy 15% / light 5% | sweep hitting exactly 1 enemy (:1071) |
| ogryn_multiple_enemy_heavy_hits_restore_toughness | toughness | heavy 15% / light 5% | sweep hitting 2+ enemies (:1088) |
| ogryn_multiple_staggers_restore_stamina | stamina | 15% | sweep hitting 2+ enemies (:2969) |
| ogryn_block_cost_reduction | block_cost_multiplier | 0.80 | passive (:799) |
| ogryn_blocking_reduces_push_cost | push_cost_multiplier | 0.80 | 5s on block (:807) |
| ogryn_empowered_push | push_impact_modifier | +2.50 | 8s CD (:823) |
| ogryn_block_all_attacks | block_unblockable | keyword | passive (:3432) |
| ogryn_block_all_attacks_perfect | block_unblockable | keyword | while perfect blocking (:3439) |
| ogryn_protect_allies_toughness_broken | toughness_damage_taken_multiplier 0.75, power_level_modifier +0.10 | | 10s on ally toughness break, 20s CD (:2651) |
| ogryn_protect_allies | revive_speed_modifier +0.25 | stun_immune | 10s on ally knocked down (:2674) |
| ogryn_suppression_immunity_on_high_toughness | suppression_immune | keyword | toughness >50% (:2558) |
| ogryn_increased_coherency_regen | toughness_regen_rate_modifier | +1.00 (doubles) | passive (:1064) |
| ogryn_wield_speed_increase | wield_speed | +0.35 | passive (:3277) |
| ogryn_taking_damage_improves_handling | spread −0.35, recoil −0.35 | | 5s on hit received (:2899) |
| ogryn_drain_stamina_for_handling | spread −0.20, recoil −0.15, sway +0.40 | drains 0.5 stamina/s | while braced with stamina (:3221) |
| ogryn_decrease_suppressed_decay | suppressor_decay_multiplier | 0.50 | passive (:791) |

### Taunt

| Template | Stat | Value | Duration/Notes |
|----------|------|-------|----------------|
| ogryn_taunt_radius_increase | shout_radius_modifier | +0.50 | passive (:458) |
| ogryn_taunt_increased_damage_taken_buff (enemy) | damage_taken_multiplier | ×1.20 | 15s (:465) |
| ogryn_taunt_restore_toughness_over_time | toughness | 10% instant + 0.5%/s × enemies hit | 3.25s, max 20 stacks (:3358) |
| ogryn_taunt_staggers_reduce_cooldown | combat ability charge | 1.5% per melee/push stagger | 0.1s ICD (:425) |
| ogryn_repeat_taunt | extra shout pulses (radius 12) | at 3s and 6s | 6s (:401) |
| ogryn_blocking_ranged_taunts | `taunted_short` on blocked/pushed non-monster | | (:475) |

### Leadbelcher Stacking

Base Leadbelcher free-ammo proc chance 0.15 (0.12 with `spec_passive_2` talent) lives in `action_shoot.lua`, not a buff template.

| Template | Stat | Per Stack | Max |
|----------|------|-----------|-----|
| ogryn_blo_stacking_buff | ranged_damage | +0.02 | 10s, max 10 (=+20%); on ranged kill (:3558) |
| ogryn_blo_wield_speed (lerped) | wield_speed | +0.015 | max 10 (=+15%) (:3583) |
| ogryn_blo_fire_rate (lerped) | ranged_attack_speed | +0.015 | max 10 (=+15%) (:3600) |
| ogryn_blo_melee_active_buff | leadbelcher_chance_bonus | +0.10 | max 10 (=+100%); 1 per sweep with melee kill, consumed on next shot (:3519) |
| ogryn_blo_ally_ranged_buff | ranged_damage | +0.15 | 8s for coherent allies on Leadbelcher proc (:3638) |
| ogryn_no_ammo_consumption_passive_cooldown_buff | combat ability regen | +1/s | 2.5s on Leadbelcher proc (:1975) |

### Stacking Toughness/Power

| Template | Stat | Per Stack | Max |
|----------|------|-----------|-----|
| ogryn_crit_chance_on_kill_effect | critical_strike_chance | +0.02 | 12s, max 8 (=+16%) (:2108) |
| ogryn_melee_improves_ranged_stacking_buff | ranged_damage | +0.03 | 10s, max 5 (=+15%); on melee kill (:3324) |
| ogryn_damage_taken_by_all_increases_strength_tdr_buff | power_level_modifier | +0.02 | 10s, max 5 (=+10%); self or coherent ally takes damage (:3690) |
| ogryn_damage_taken_by_all_increases_strength_tdr_max_buff | toughness_damage_taken_multiplier | 0.85 | while at 5 stacks (:3706) |
| ogryn_ranged_improves_melee | melee_damage +0.15, melee_attack_speed +0.075 | | 6s when clip emptied (:3399) |

### Utility / Cooldown

| Template | Effect | Value | Notes |
|----------|--------|-------|-------|
| ogryn_cooldown_on_elite_kills_buff | combat ability regen | +0.5/s | 8s when coherent ally kills elite (:1427) |
| ogryn_free_reload_after_ability_effect | next reload moves clip to reserve for free | | on combat ability (:3739) |
| ogryn_passive_ammo_replenishment | ammo | 1% every 15s | (:3814) |
| ogryn_replenish_rock_on_miss | +1 rock charge | on miss or weakspot hit | 5s CD (:2601) |
| ogryn_friend_grenade_replenishment | rock recharge indicator/timer | | (:1141) |

### Coherency Auras

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| ogryn_aura_increased_damage_vs_suppressed | damage_vs_suppressed | +0.20 | (:2012) |
| ogryn_coherency_increased_melee_damage | melee_damage | +0.075 | (:1324) |
| ogryn_melee_damage_coherency_improved | melee_damage | +0.10 | (:1342) |
| ogryn_toughness_regen_aura | toughness_replenish_modifier | +0.20 | (:105) |
| ogryn_bigger_coherency_radius | coherency_radius_modifier | +0.50 | (:1269) |
| coherency_aura_size_increase | coherency_radius_modifier | +0.50 | (:94) |

---

## ADAMANT (Arbites)

Source: `scripts/settings/buff/archetype_buff_templates/adamant_buff_templates.lua`, `scripts/settings/talent/talent_settings_adamant.lua`. "not in tree" = template/talent exists but no node in `adamant_tree.lua` references it, so no 1.14.3 build can get it.

### Hunt Stance

| Template | Stat | Value | Duration |
|----------|------|-------|----------|
| adamant_hunt_stance (:692) | movement_speed | +0.15 | 10s |
| | damage_taken_multiplier | 0.30 (−70%) | |
| | power_level_modifier | +0.20 | |
| | alternate_fire / weapon_action movespeed reduction | ×0 (no slowdown) | keywords no_sprint, adamant_hunt_stance |
| | (ammo talent) ranged kill moves ceil(10% clip) from reserve to clip | | `ammo_icd` 1.5 unused |
| adamant_hunt_stance_linger_dr (:780) | damage_taken_multiplier | 0.30 (−70%) | 2s post-stance |
| adamant_hunt_stance_damage (:791) | damage | +0.075/stack | 12s, max 6 (elite/special kills during stance) |
| adamant_hunt_stance_dog_bloodlust (:807) | companion_damage_modifier | +0.75 | 10s on combat ability, + keyword adamant_dog_bloodlust |

### Charge

| Template | Stat | Value |
|----------|------|-------|
| adamant_charge_passive_buff (:73) | keywords while lunging | count_as_blocking (+ vs ranged), dodge vs hound pounce/netgunner; applies post-charge buff on lunge end |
| adamant_post_charge_buff (:108) | damage +0.25, impact +0.50 | 6s |
| adamant_charge_increased_distance (:224) | lunge_distance | +3.75 |
| adamant_charge_cooldown_buff (:127) | CDR on lunge end | 0.5s/hit, 1s/elite/special/monster hit, cap 5s |
| adamant_charge_toughness_buff (:168) | toughness + stamina on lunge end | 20% toughness + 15% stamina per unique elite/special/monster hit; caps 100% / 75% |

### Drone (Nuncio-Aquila)

Radius 7.5m, life 20s (`player_projectile_templates.lua`).

| Template | Stat | Value |
|----------|------|-------|
| adamant_drone_base_buff (:410) | toughness regen | 5%/s (base drone, not in tree) |
| adamant_drone_improved_buff (:426) | toughness regen | 7.5%/s |
| | suppression_dealt +0.30, impact +0.30 | |
| | recoil_modifier | −0.25 | + suppression/slowdown/stun immune |
| adamant_drone_talent_buff (:452) | toughness_damage_taken_multiplier | 0.70 (−30%) |
| | revive_speed +0.30, attack_speed +0.10 | |
| adamant_drone_enemy_debuff (:462, enemy) | damage_taken_multiplier | 1.15 (+15%) |
| adamant_drone_talent_debuff (:470, enemy) | melee_attack_speed −0.25, melee_damage −0.25 | |

### Keystone: Execution Order

Marks an elite/special in LOS within 40m and within 60° of view direction (dot > 0.5), one new mark per 3s (monsters/captains instantly). Killing a marked target: +15% toughness and procs the buffs below.

| Template | Stat | Value | Duration |
|----------|------|-------|----------|
| adamant_execution_order (:988) | proc driver | marked kill → buffs; dog pounce on mark → companion buff | |
| adamant_execution_order_buff (:1100) | damage +0.10, attack_speed +0.10 | | 8s on marked kill |
| adamant_execution_order_crit (:1125) | crit_chance +0.10, crit_damage +0.25 | | 8s |
| adamant_execution_order_rending (:1139) | rending_multiplier +0.10 | | 8s |
| adamant_execution_order_cdr (:1152) | CDR | 0.5s per s (4s total) | 8s |
| adamant_execution_order_permastack (:1186) | damage_vs_monsters +0.01, monster_damage_taken_multiplier 0.99 per stack | max 30 | permanent |
| adamant_execution_order_companion_buff (:1115) | companion_damage_modifier +1.50 | | 8s |
| adamant_execution_order_monster_debuff (:1201, enemy) | melee_damage −0.25 | | on companion hit on monster; not in tree |
| (ally_toughness rule) | `Toughness.replenish_flat` 0.1 to coherency allies | | not in tree |

### Keystone: Forceful

`adamant_forceful` (:1209): +1 stack on a staggering hit (first target only, not dog hits) or on block. Taking damage (not blocked) removes 1 stack (0.25s ICD).
`adamant_forceful_stacks` (:1271): max 10, 5s each (refresh on gain and loss). Combat ability with `adamant_forceful_ability_damage` consumes all stacks.
| Stat | Per Stack |
|------|-----------|
| impact_modifier | +0.05 |
| damage_taken_multiplier | 0.975 (−2.5%) |
| (ranged talent, not in tree) ranged_attack_speed | +0.025 |
| (ranged talent, not in tree) reload_speed | +0.02 |
| (toughness talent) toughness | 0.5%/s per stack (5%/s at 10) |

At max stacks / on use:
| Template | Stat | Value |
|----------|------|-------|
| adamant_forceful_offensive (:1501) | attack_speed +0.10, max_hit_mass (cleave) +0.50 | while at 10 stacks |
| adamant_forceful_offensive_duration (:1512) | same | 3s linger after dropping below 10 |
| adamant_forceful_stun_immune (:1528) | stun_immune, slowdown_immune; block_unblockable while perfect blocking | while at 10 stacks |
| adamant_forceful_stun_immune_duration (:1553) | same | 3s linger |
| adamant_forceful_strength_stacks (:1486) | power_level_modifier +0.025/stack | 12s, stacks = consumed Forceful stacks (max 10) |
| adamant_forceful_stagger (:1452) | explosion, power 750 | on reaching 10 and on dropping to 0; 5s ICD each |

### Keystone: Terminus Warrant

`adamant_terminus_warrant` (:1585): ranged hits add stacks to `adamant_terminus_warrant_melee` (:1799) (1 per target per shot, 3 on weakspot); melee hits add 1 stack to `adamant_terminus_warrant_ranged` (:1819). Both max 20. Swapping to the matching slot with stacks applies the stat buff; stack counters clear once their stat buff runs.

| Template | Stat | Value |
|----------|------|-------|
| adamant_terminus_warrant_melee_stat_buff (:1839) | melee_power_level +0.10, toughness_damage_taken_multiplier 0.80 (−20%) | 12s, ends on ranged wield |
| | (melee talent, not in tree) toughness_melee_replenish +1.0; shares 25% of own toughness gain to coherency | |
| adamant_terminus_warrant_ranged_stat_buff (:1907) | ranged_power_level +0.10, suppression_dealt +0.50, ranged cleave +0.50 | 12s, ends on melee wield |
| | (ranged talent, not in tree) reload_speed +0.20 | |
| adamant_terminus_warrant_ranged_attack_speed (:1946) | ranged_attack_speed +0.10 | 12s on ranged swap with ≥15 stacks (ranged talent, not in tree) |
| adamant_terminus_warrant_upgrade_stat_buff (:1744) | melee_attack_speed +0.10, ranged_attack_speed +0.10, crit_chance +0.10 | 12s on swap with 20 stacks (`_improved_combined`) |
| adamant_terminus_warrant_cdr_buff (:1762) | CDR 0.33s per s (~4s) | 12s on swap with 20 stacks |
| (support talent) | toughness to coherency (self incl.) | 1%/stack on swap (max 20%) |
| adamant_terminus_warrant_melee_stat_buff_improved (:1904) | + melee_rending +0.15, melee_attack_speed +0.10 | never applied (dead) |
| adamant_terminus_warrant_ranged_stat_buff_improved (:1944) | + finesse_modifier_bonus +0.25 | never applied (dead) |
| adamant_terminus_warrant_no_ammo_consumption (:1960) | keyword no_ammo_consumption | 5s; never applied (dead) |

### Passive Offense

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| adamant_damage_vs_suppressed (:2124) | damage_vs_suppressed | +0.25 | passive |
| adamant_monster_hunter (:3039) | damage_vs_ogryn_and_monsters | +0.20 | passive |
| adamant_increased_damage_to_high_health (:2349) | damage_vs_healthy | +0.15 | passive (talent text ≥75% HP) |
| adamant_increased_damage_vs_horde (:2357) | damage_vs_horde | +0.20 | passive; not in tree |
| adamant_crits_rend (:3483) | ranged_critical_strike_rending_multiplier | +0.20 | passive |
| adamant_melee_attacks_on_staggered_rend (:2625) | melee_rending_vs_staggered_multiplier | +0.15 | passive |
| adamant_ranged_damage_on_melee_stagger (:2078) | ranged_damage | +0.15 | 5s on melee/push stagger |
| adamant_damage_after_reloading (:2511) | ranged_damage | +0.15 | 5s on reload |
| adamant_cleave_after_push (:2526) | max_melee_hit_mass (cleave) | +0.75 | 5s on push hitting ≥1 |
| adamant_heavy_attacks_increase_damage (:2560) | damage | +0.15 | 5s on heavy sweep hitting ≥1 |
| adamant_elite_special_kills_offensive_boost (:2608) | damage +0.10, movement_speed +0.10 | | 4s on elite/special kill |
| adamant_perfect_block_damage_boost_buff (:3386) | damage +0.15, attack_speed +0.15 | | 8s on perfect block |
| adamant_dodge_grants_damage (:3547) | damage | +0.15 | 5s on successful dodge |
| adamant_stacking_damage_buff (:3606) | damage | +0.02/stack | 5s, max 5, +1 per hit (first target) |
| adamant_multiple_hits_attack_speed (:2653) | melee_attack_speed | +0.10 | 3s on 3rd melee target |
| adamant_stacking_weakspot_strength_buff (:3576) | weakspot_power_level | +0.02/stack | 10s, max 8 |
| adamant_crit_chance_on_kill_effect (:3466) | crit_chance | +0.02/stack | 10s, max 8, any kill |
| adamant_wield_speed_on_melee_kill_buff (:2593) | wield_speed | +0.05/stack | 8s, max 5; not in tree |
| adamant_increased_reload_speed_elite_kill (:3505) | reload_speed | +0.20 | elite/special kill, until next reload completes |
| adamant_first_melee_hit_increased_damage (:3067) | melee_damage +0.15, impact +0.30 | | first hit of each sweep |

### Passive Defense

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| adamant_armor (:2364) | toughness | +25 flat | passive |
| adamant_plasteel_plates (:2378) | toughness | +25 flat | passive |
| adamant_limit_dmg_taken_from_hits (:2338) | max_health_damage_taken_per_hit | 50 | passive |
| adamant_damage_reduction_after_elite_kill (:3292) | damage_taken_multiplier | 0.75 (−25%) | 5s on elite/special kill |
| adamant_staggers_reduce_damage_taken_buff (:3418) | damage_taken_multiplier | 0.97/stack | 8s, max 5; ogryn/monster stagger = 5 stacks; removed by a melee hit taken |
| adamant_hitting_multiple_gives_tdr (:2632) | toughness_damage_taken_multiplier | 0.80 (−20%) | 5s on 3rd target hit |
| adamant_movement_speed_on_block (:2106) | movement_speed | +0.15 | 3s; procs on own ranged hit despite the name |
| adamant_perfect_block_damage_boost (:3373) | block_cost_multiplier | 0.85 | passive |
| adamant_suppression_immunity (:2138) | keyword: suppression_immune | | passive; not in tree |
| adamant_rebreather (:2392) | corruption_taken ×0.80, toxic_gas_taken ×0.25 | | passive |
| adamant_dodge_improvement (:3158) | +1 consecutive dodge, dodge linger +0.25 | | passive |
| adamant_no_movement_penalty (:3188) | alternate_fire / weapon_action movespeed reduction ×0.50 | | while ranged wielded; not in tree |
| adamant_weapon_handling_buff (:2026) | spread −0.075, recoil −0.075 per stack | max 10, +1 per 0.1s ADS | ADS only, ends on shot; not in tree |
| adamant_uninterruptible_heavies (:3046) | keyword uninterruptible | | during windup; not in tree |

### Equipment / Misc

| Template | Stat | Value |
|----------|------|-------|
| adamant_mag_strips (:2371) | wield_speed | +0.25 (not in tree) |
| adamant_ammo_belt (:2385) | ammo_reserve_capacity | +0.25 |
| adamant_clip_size (:2131) | clip_size_modifier | +0.15 |
| adamant_grenade_radius_increase (:232) | explosion_radius_modifier_frag | +0.50 (not in tree) |
| adamant_grenade_damage_increase (:239) | frag_damage | +0.50 (not in tree) |
| adamant_disable_companion_buff (:2145) | damage +0.20, toughness_damage_taken_modifier −0.15, attack_speed +0.10, +1 max grenade | despawns dog |
| adamant_grenade_replenishment (:2175) | +1 blitz charge | every 45s (shock mine 90s) while missing charges |
| adamant_sprinting_sliding (:3008) | sprint_movement_speed | +0.05, 5s on slide end |
| adamant_sprinting_sliding_kills (:3026) | stamina | +5% per kill, 0.75s CD |
| adamant_verispex (:2404) | outlines specials | within 25m, local human only (not in tree) |

### Companion (Cyber-Mastiff)

| Template | Stat | Value |
|----------|------|-------|
| adamant_companion_damage_per_level (:50) | companion_damage_multiplier | lerp 1.0→2.0 by floor(level/5)/6 (2.0 at level 30) |
| adamant_companion_focus_melee (:3166) | companion_damage_vs_melee | +0.25 (not in tree) |
| adamant_companion_focus_ranged (:3173) | companion_damage_vs_ranged | +0.50 |
| adamant_companion_focus_elite (:3180) | companion_damage_vs_elites / _vs_special | +0.25 each |
| adamant_dog_damage_after_ability (:2544) | companion_damage_modifier | +0.50, 12s on combat ability |
| adamant_dog_attacks_electrocute (:3215) → dog_attacks_electrocute_electrocute_buff (:3244) | electrocute on pounce | 5s, tick every 0.3–0.8s at power 500; no damage to `interrupter`-tag breeds |
| adamant_dog_pounces_bleed_nearby (:2702) | bleed on dog_bleed hit | 6 stacks |
| adamant_dog_applies_brittleness (:2735) | rending_debuff on initial pounce | 6 stacks |
| adamant_pinning_dog_bonus_moving_towards_buff (:2928) | damage +0.10, movement_speed +0.10 | 5s on pounce |
| adamant_pinning_dog_elite_damage_buff (:2792) | damage_vs_elites / _vs_specials | +0.15, 8s on killing the pounced elite/special |
| adamant_pinning_dog_kills_buff_allies_buff (:2987) | toughness_damage_taken_multiplier 0.80 + 10% toughness over 5s | 5s to coherency on killing the pounced target |
| adamant_pinning_dog_permanent_stacks_buff (:2902) | companion_damage_modifier | +0.025/stack, max 30, permanent (not in tree) |
| adamant_pinning_dog_kills_cdr_buff (:2837) | CDR | 0.5s per s for 3s (not in tree) |

### Toughness Restoration

| Template | Value | Notes |
|----------|-------|-------|
| adamant_elite_special_kills_replenish_toughness (:2271) + adamant_toughness_on_elite_kill_effect (:2286) | 10% instant + 2.5%/s for 4s | on elite/special kill |
| adamant_close_kills_restore_toughness (:2306) | 5% | on close kill |
| adamant_staggers_replenish_toughness (:2320) | 7.5% | on melee stagger (first target) |
| adamant_shield_plates_buff (:2493) | 15% over 3s | on any block |
| adamant_shield_plates (:2467) | 10% instant | on perfect block, 1s ICD |
| adamant_stamina_spent_replenish_toughness (:3098) + _buff (:3140) | 10% over 3s | per 1 stamina point spent |
| adamant_toughness_regen_near_companion (:3314) | 5%/s | dog within 8m, off while disabled |
| adamant_restore_toughness_to_allies_on_combat_ability (:2680) | 20% | coherency on combat ability (not in tree) |

### Coherency Auras

| Template | Stat | Value |
|----------|------|-------|
| adamant_reload_speed_aura (:479) | reload_speed | +0.125 |
| adamant_companion_aura (:534) | toughness_damage_taken_modifier | −0.075; dog counts toward coherency (:599) |
| adamant_damage_vs_staggered_aura (:551) | damage_vs_staggered | +0.10 |

### Enemy Debuffs

| Template | Stat | Value |
|----------|------|-------|
| adamant_staggering_enemies_take_more_damage (:3665), via adamant_staggering_increases_damage_taken (:3622) | melee_damage_taken_modifier | +0.15, 5s on melee stagger / push on staggered |
| adamant_staggered_enemies_deal_less_damage_debuff (:3718), via adamant_staggered_enemies_deal_less_damage (:3675) | damage | −0.20, 5s, same triggers |
| adamant_melee_weakspot_hits_count_as_stagger_debuff (:1990), via adamant_melee_weakspot_hits_count_as_stagger (:1974) | keyword: count_as_staggered | 4s on melee weakspot hit |

---

## BROKER (Hive Scum)

Source: `scripts/settings/buff/archetype_buff_templates/broker_buff_templates.lua`, `scripts/settings/talent/talent_settings_broker.lua` (also `scripts/settings/buff/broker_buff_utils.lua` for the Stimm Field ally buff and needle-pistol close-kill helpers). `(ts:N)` = line in `talent_settings_broker.lua`; `(bu:N)` = line in `broker_buff_utils.lua`.

"Close range" = `DamageSettings.ranged_close` 12.5m. Close-kill procs (Focus, Vulture's Mark, reload speed, blitz charge) also count needle-pistol toxin deaths of tagged enemies within 12.5m (bu:116).

### Focus (Gunslinger Stance)

| Template | Stat | Value | Duration |
|----------|------|-------|----------|
| broker_focus_stance | sprint_movement_speed | +0.20 | 10s, CD 45s (:310) |
| | sprinting_cost_multiplier | 0 (free sprint) | |
| | fov_multiplier | 1.1 → 1.0 lerp | |
| | (sub_2) ranged_rending_multiplier | +0.15 | |
| | keywords: suppression_immune, count_as_dodge_vs_ranged | | |
| | (noclip talent) disable_minions_collision during sprint/dodge | | |
| broker_focus_stance_improved | clone of broker_focus_stance (Desperado improved ability) | | (:454) |
| broker_focus_sub_2_damage | ranged_damage | +0.03/stack | 3s, max 5 (=+15%), on close ranged kill (:456) |

On start: clip refilled to max and `free_ammunition_transfer` on (reloads cost no reserve) until Focus ends.
Kill extension (improved only, close ranged kill): +1s per kill; added time ÷5 for each full 20s elapsed (no hard cap).
sub_3 CDR on close ranged kill: 0.5s normal, 1s elite/special, max 5s per activation.
`reload_on_kill` = false: the 10% clip refill on kill is disabled.

### Punk Rage (Rampage)

| Template | Stat | Value | Duration |
|----------|------|-------|----------|
| broker_punk_rage_stance | melee_power_level_modifier | +0.35 | 10s, CD 30s (:550) |
| | melee_attack_speed | +0.20 | |
| | damage_taken_multiplier | 0.75 (−25%) | |
| | (sub_1) melee_heavy_rending_multiplier | +0.25 | |
| | (sub_2) max_hit_mass_attack/impact_modifier | +0.50 | |
| | keywords: stun_immune, slowdown_immune | | |
| broker_punk_rage_ramping_melee_power | melee_power_level_modifier | +0.025/stack | +1 stack/s after 1s, max 10 (=+25%); sub_2 only (:533) |
| broker_punk_rage_exhaustion | damage_taken ×1.25, stamina_regen ×0.25 | 7s | disabled (`use_exhaust` = false) (:738) |
| broker_punk_rage_improved_shout_debuff (enemy) | melee_attack_speed | −0.50 | 5s, 4.5m shout on start and end (sub_3) (:524) |

Duration extension: +0.3s per melee hit; added time ÷2 for each full 20s elapsed. sub_4: hits on elite/special/monster/captain add +1s, step 30s. (`rage_duration_max_upgrade` 40 and `rage_toughness_replenished` 0.1 are unused.)

### Stimm Field

| Template | Effect | Notes |
|----------|--------|-------|
| syringe_broker_buff_stimm_field (ally) | clone of syringe_broker_buff, no duration; corruption_taken_multiplier 0, heals 0.5 corruption/0.25s | built at load (bu:14) |
| broker_stimm_field_corruption_buff | corruption_taken ×0, 0.5 corruption/0.25s | defined but unreferenced (:777) |
| broker_ability_stimm_field_sub_3 | restores 100% combat ability when a stimm is picked up or a stimm charge returns | 0.5s poll (:3821) |
| Parameters | 20s life, 3m radius, 60s CD; 40 corruption total; sub_1: 5s life + 15s linger | (ts:170) |

### Keystones

**Vulture's Mark** (`vultures_mark`, :3378): stack on ranged elite/special kill (`broker_keystone_vultures_mark_on_kill`, :3351); max 3, 8s (12s improved), refresh on stack
| Stat | Per Stack |
|------|-----------|
| ranged_damage | +0.05 |
| ranged_critical_strike_chance | +0.05 |
| movement_speed | +0.05 |
| At max: 15% toughness to all coherent allies on ranged elite/special kill | |
| (sub) broker_keystone_vultures_mark_aoe_stagger: stagger explosion on ranged elite/special kill (:3423) | |
| (sub) broker_vultures_mark_dodge_on_ranged_crit_dodge_buff: count_as_dodge vs melee+ranged 1s on ranged crit (:3454) | |

**Chemical Dependency** (`broker_keystone_chemical_dependency_stack`, :3515): +1 stack per stimm use (`broker_keystone_chemical_dependency`, :3469); max 3, 90s (sub_3: max 4, 60s)
| Stat | Per Stack |
|------|-----------|
| combat_ability_resource_regen_modifier | +0.10 |
| (sub_1) critical_strike_chance | +0.05 |
| (sub_2) toughness_damage_taken_multiplier | ×0.95 |
| (sub_2) on stimm use: 50% toughness instant | |

**Adrenaline Junkie** (`broker_keystone_adrenaline_junkie`, :3621): melee hits build stacks (`_stack`, :3677: 2s each, 4s with sub_4, max 30); 30 stacks → Frenzy
| Frenzy buff (`_proc`, :3752) | Value | Duration |
|-------------|-------|----------|
| melee_damage | +0.25 | 10s (20s sub_3) |
| melee_attack_speed | +0.10 | |
| (sub_5) toughness | +5%/s while active | |
| (sub_7) crit chance +0.10, movement_speed +0.10 | also ramp +0.10/30 per stack while building | |
| (sub_8) toughness_damage_taken_multiplier ×0.90; +50% stamina on proc/refresh | | |
| Stack generation (melee only): +1/hit, +1 crit; sub_1: 0 normal, 3 weakspot; sub_2: grants only on kill, +4 (+10 more on elite) | | |

### Passives

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| broker_passive_close_ranged_damage | damage_near +0.25, damage_far +0.10 | | ranged wielded (:1030) |
| broker_passive_punk_grit | ranged_damage +0.10 | TDR ×0.90 | passive (:1780) |
| broker_passive_extended_mag | clip_size_modifier | +0.15 | passive (:1333) |
| broker_passive_finesse_damage | finesse_modifier_bonus | +0.15 | passive (:1601) |
| broker_passive_increased_weakspot_damage | weakspot_damage | +0.25 | passive (:1862) |
| broker_passive_close_ranged_finesse_damage | finesse_close_range_modifier | +0.25 | passive (:1552) |
| broker_passive_close_range_rending | close_range_rending_multiplier | +0.15 | passive (:1758) |
| broker_passive_reduce_swap_time | wield_speed +0.40 | spread −0.30, recoil −0.10 | spread/recoil hipfire or braced (:981) |
| broker_passive_improved_dodges | dodge_speed ×1.25, dodge_linger +0.15 | | passive (:1104) |
| broker_passive_longer_dodges | dodge_distance_modifier | +0.50 | passive (:1112) |
| broker_passive_dodge_melee_on_slide | count_as_dodge_vs_melee | | while sliding (:1119) |
| broker_passive_extra_consecutive_dodges | extra_consecutive_dodges | +1 | passive (:1326) |
| broker_passive_increased_dodges | extra_consecutive_dodges | +1 | base class passive (:1023) |
| broker_passive_increased_ranged_dodges | extra_consecutive_dodges | +1 | ranged wielded (:1004) |
| broker_passive_stamina_on_successful_dodge | stamina | +10% | per successful dodge (:1788) |
| broker_passive_ninja_grants_crit_chance | critical_strike_chance | +0.20 | 3s; dodge or perfect block (:1054) |
| broker_passive_parries_grant_crit_chance | critical_strike_chance | +0.20 | 2s; perfect block (:1071) |
| broker_passive_backstabs_grant_crit_chance | critical_strike_chance | +0.20 | 2s; backstab hit (:1087) |
| broker_passive_strength_vs_aggroed | power_level_modifier vs aggroed elites/monsters | +0.10 | passive (:1772) |
| broker_passive_damage_vs_elites_monsters | damage_vs_elites +0.15, damage_vs_monsters +0.15 | | passive (:2224) |
| broker_passive_damage_vs_heavy_staggered | damage_vs_staggered +0.10, damage_vs_medium_staggered +0.05 | =+0.15 vs medium+ | passive (:2258) |
| broker_passive_crit_to_damage | critical_strike_chance_to_damage_convert | 1.0 | converts all crit → damage (:1765) |
| broker_passive_crit_grants_damage | melee_damage | +0.005 per 1% crit | max 30 (=+15%) (:3155) |
| broker_passive_non_crits_increase_crit_stack | melee_critical_strike_chance | +0.05/stack | per non-crit melee hit, max 20, cleared on crit (:3272) |
| broker_passive_first_target_damage | first_target_melee_damage_modifier | +0.15 | passive (:974) |
| broker_passive_repeated_melee_hits_increases_damage | damage | +0.25 | from 2nd consecutive hit on same target (:932) |
| broker_ramping_backstabs_stat_buff | melee_power_level_modifier | +0.10/stack | per backstab, max 5; reset on non-backstab melee hit (:1632) |
| broker_passive_melee_damage_carry_over | melee_damage_bonus | 25% of overkill | 1s, on kill (:2884) |
| broker_heavy_attack_stat_buff | impact_modifier +1.0, melee_damage +0.80 | 1s | sprinting heavy attack dash (0.15s, move 2.0→0.8), re-armed by a hit (`broker_passive_heavy_attack_dash`, :1487) (:1542) |
| broker_passive_weakspot_on_x_hit | guaranteed_weakspot_on_hit | every 6th hit | (:1721) |
| broker_passive_reload_speed_on_close_kill_effect | reload_speed | +0.30 | 8s on close ranged kill (:1410) |
| broker_passive_reload_on_crit | clip refill | 15% of clip | ranged crit hit (:1340) |
| broker_passive_crit_kill_at_close_range_reload | clip refill | full clip | close ranged crit kill (:1426) |
| broker_passive_close_range_damage_on_dodge | damage_near | +0.15 | 3s proc on dodge (:1559) |
| broker_passive_close_range_damage_on_slide | damage_near | +0.15 | while sliding (:1573) |
| broker_passive_melee_cleave_on_melee_kill_buff | max_melee_hit_mass_attack_modifier | +0.10/stack | 5s, max 5 (:2243) |
| broker_passive_cleave_on_cleave_buff | max_hit_mass attack +0.50, impact +0.50 | | after a 3+ target melee hit, consumed next swing (:2287) |
| broker_passive_damage_on_reload_buff | ranged_damage | 0.02 + 0.02 per 10% clip spent | 7s after reload, ≈+0.22 at full clip (:2058) |
| broker_passive_stamina_grants_atk_speed | melee_attack_speed | +0.02 per whole stamina point | cap 30 steps (:1826) |
| broker_passive_increased_blitz_ammo | extra_max_amount_of_grenades | +1 | passive (:2302) |
| broker_passive_blitz_charge_on_kill | grenade charge | +1 per 20 close kills | only while below max charges (:1664) |
| broker_passive_increased_aura_size | coherency_radius_modifier | +0.75 | passive (:2309) |

### Defense / Toughness

| Template | Stat | Value | Notes |
|----------|------|-------|-------|
| broker_passive_restore_toughness_on_close_ranged_kill | toughness | 8% normal, 15% elite/special | close ranged kill (:1139) |
| broker_passive_restore_toughness_on_weakspot_kill | toughness | 4% / 8% (ws or crit) / 12% (both) | per melee hit, capped per swing (:1160) |
| broker_passive_stun_immunity_on_toughness_broken | stun_immune 6s; +50% toughness | | 10s CD (:1879) |
| broker_passive_push_on_damage_taken_stack | push angle +0.50, push_impact +0.50, push cost ×0 | max 3 | stack per melee hit taken, one consumed per push; values don't scale with stacks (:1915) |
| broker_passive_knockback_on_taking_melee_damage | knockback explosion + movement_speed +0.10 3s | | melee hit taken (not disablers), 8s CD (:3292) |
| broker_passive_reduced_toughness_damage_during_reload | toughness_damage_taken_modifier | −0.25 | while reloading + 4s (:1208) |
| broker_passive_sprinting_reduces_threat_buff | threat_weight_multiplier | ×0.875/stack | 1 stack per 1s sprint/slide, 3s, max 4, dodge refreshes (:1293) |
| broker_passive_improved_sprint_dodge | sprint_dodge_reduce_angle_threshold_rad | 15° | + sprint_dodge_in_overtime (:1316) |
| broker_passive_improved_dodges_at_full_stamina | dodge_cooldown_reset_modifier | −0.40 | stamina ≥75% (:1803) |
| broker_passive_big_sidesteps_during_reload | dodge_distance +2.0, dodge_speed +0.40, dodge CD −1.0 | | while reloading; no talent references it (:1869) |
| broker_passive_dr_damage_tradeoff_on_stamina | damage_taken ×1.0→0.80 with stamina | melee_damage 0→+0.20 as stamina empties | (:2186) |
| broker_passive_replenish_toughness_on_ranged_toughness_damage_regen | toughness_regen_percent | 10%/s for 3s (30%) | on ranged toughness damage; ends on toughness break (:1946) |

### Toxin

| Template | Effect | Value |
|----------|--------|-------|
| toxin_damage_debuff (enemy) | damage dealt | −0.15 while toxined (:2520) |
| toxin_damage_debuff_monster (enemy) | damage dealt, monsters/captains | −0.30 (:2539) |
| broker_passive_damage_after_toxined_enemies | damage | +0.05 per toxined enemy within 12.5m, max +0.15 (:2558) |
| broker_toughness_on_toxined_kill (enemy) | toughness to killing player | 5% on any kill within 12.5m (:2671) |
| broker_passive_replenish_toughness_while_toxined_enemies_in_proximity | toughness | 1%/s per toxined enemy within 15m, max 10 (:2732) |
| broker_increased_toxin_damage (enemy) | damage_taken_from_toxin | +0.10 (:2857) |
| broker_passive_toxin_infected_enemies_take_increased_damage_debuff (enemy) | damage_taken_modifier | +0.10 while toxined (:3237) |
| broker_toxin_stacks_stun (enemy) | electrocuted + shock damage every 0.3–0.8s | 3s at max toxin stacks, once per 3s per enemy (:2413) |
| broker_passive_melee_attacks_apply_toxin | neurotoxin_interval_buff3 | +1 stack on melee crit (:2955) |
| broker_passive_blitz_inflicts_toxin | neurotoxin_interval_buff3 | blitz explosion hit: flash 3, missile 6, tox grenade 10 stacks (:2977) |
| broker_passive_toxin_spread_on_kills | neurotoxin_interval_buff3 | melee elite kill: +2 stacks (cap 2) to ≤10 enemies in 4m (:3026) |
| broker_passive_ranged_apply_brittleness_stack (enemy) | rending_multiplier | +0.10/stack, max 2, 5s; ranged weakspot crit (:3111) |
| broker_passive_melee_apply_brittleness_stack (enemy) | rending_multiplier | +0.10/stack, max 2, 5s; melee weakspot crit (:3142) |

### Stimm Lab (per-tier stacking, active during syringe buff)

`syringe_broker_buff` (:4082): 15s base (+`syringe_duration`), keywords syringe/syringe_broker. Each `broker_stimm_*` talent adds its stats per tier; additive stats sum, multiplicative stats multiply (:4201). Allies in Stimm Field get the broker's tiers.

**Celerity track:**
| Tier | Stat | Per-Tier Value |
|------|------|----------------|
| 1–4, 5a | attack_speed | +0.04 (ts:499–545) |
| 1–2 | wield_speed | +0.25 |
| 2, 3 / 4 | stamina_cost_multiplier | ×0.85, ×0.85 / ×0.80 (=×0.578) |
| 5a | stun_immune, slowdown_immune (`broker_syringe_slow_and_stun_immune`, :4069) | |
| 5b | reload_speed +0.30, recoil_modifier −0.50 (ts:550) | |
| 5c | movement_speed +0.10, dodge_distance +0.10, dodge_speed ×1.1, dodge_cooldown_reset −0.10 (ts:558) | |

**Combat track:**
| Tier | Stat | Per-Tier Value |
|------|------|----------------|
| 1–3, 4a/4b/4c, 5a/5b/5c | power_level_modifier | +0.04 (ts:581–641) |
| 4a/5a | finesse_modifier_bonus | +0.10/+0.25 |
| 4b/5b | rending_multiplier | +0.05/+0.10 |
| 4c/5c | critical_strike_chance | +0.05/+0.10 |

**Durability track:**
| Tier | Stat | Per-Tier Value |
|------|------|----------------|
| 1–4 | toughness_replenish_modifier | +0.05 (ts:650–701) |
| 1–4 | damage_taken_multiplier | ×0.96 (−4%; ×0.849 at T4) |
| 1–4 | toughness on stimm (`broker_syringe_toughness_restore`, :3864) | +6.25% |
| 5a | toughness_replenish_modifier | +0.30 (ts:718) |
| 5b | toughness over time (`broker_syringe_toughness_over_time`, :4025) | +5%/s for stimm duration (ts:723) |

**Concentration track:**
| Tier | Stat | Per-Tier Value |
|------|------|----------------|
| 1–4 | combat_ability_resource_regen_modifier | +0.0625 (ts:733–748) |
| 5a | combat_ability_resource_regen_modifier | +0.25 (ts:753) |
| 5b | CD regen on melee kill (`broker_syringe_melee_cooldown_buff`, :3928) | +0.5625 for 1s (0.75 stat × 0.75 multiplier; tooltip says +75%) |
| 5c | CD regen on ranged kill (`broker_syringe_ranged_cooldown_buff`, :3961) | +0.5625 for 1s (same) |

### Coherency Auras

| Template | Stat | Value |
|----------|------|-------|
| broker_coherency_melee_damage | melee_damage | +0.10 (:855) |
| broker_coherency_critical_chance | critical_strike_chance | +0.05 (:893) |
| broker_aura_gunslinger | ammo pickups shared to coherent allies | 5% (:806); improved 10% (:850) |

### Misc Procs

| Template | Effect | Notes |
|----------|--------|-------|
| broker_passive_hollowtip_bullets | ranged_impact_modifier +1.0; 15% chance to force explosion-stagger 2.5s on ranged staggering hit | (:1455) |
| broker_passive_melee_crit_instakill | melee crit kills human-sized enemy if HP < crit damage dealt | not captains (:2131) |
| broker_passive_ammo_on_backstab | +1% ammo all slots | melee backstab kill or ranged crit, 5s CD (:1970) |
| broker_passive_low_ammo_regen | refill reserve to 20% | melee elite/special kill while reserve < 20% (:2923) |
| broker_passive_stimm_cd_on_kill | stimm CD −0.5s per kill, −1s toxined kill | not while stimm CD paused (:2316) |
| broker_passive_stimm_increased_duration | syringe_duration | +5s (:1992) |
| broker_passive_stimm_cleanse_on_kill_buff | −1% max HP corruption per kill during stimm | max 50% max HP per stimm (:2009) |

---

## CRYPTIC (Skitarii)

Source: `scripts/settings/buff/archetype_buff_templates/cryptic_buff_templates.lua`, `scripts/settings/talent/talent_settings_cryptic.lua`

Class DLC added in 1.12.0; the engine name is `cryptic`. "Power" (`loc_talent_cryptic_power_keyword`) is the combat-ability charge resource: one charge = 50 resource (`COMBAT_ABILITY_COOLDOWN = 1 / 0.02`), base regen 1/s = 2% of a charge per second, 3 base charges. Percentages of "charge" below are fractions of one charge. `Src` = definition line in `cryptic_buff_templates.lua` unless another file is named.

### Combat Ability: Voltaic Emitter / Discharge

Spends all current charges (1–3). Base version: electrocution radius 6/9/12 m by charges spent. Upgraded version (`cryptic_discharge`): radius 12 m electrocution, plus a weapon-malfunction blast (30 m) at ≥2 charges and the self-buff below at 3 charges.

| Template | Stat | Value | Duration | Src |
|----------|------|-------|----------|-----|
| cryptic_discharge_weapon_malfunction | malfunction on enemies hit by the ≥2-charge blast | 12s (talent text) | | :772 |
| cryptic_discharge_weapon_shock_effect | non-kill melee/ranged hits apply `cryptic_discharge_weapon_shock` (2s electrocution) | max 1 | 15s, 3-charge cast only | :801 |
| cryptic_discharge_attack_speed_increase | attack_speed | +0.05 + lerped 0–0.15 (lerp = charges/3) → +0.10/+0.15/+0.20 | 15s | :840 |
| cryptic_discharge_toughness | toughness | 25% × charges on cast (action) + 1% per enemy hit by the discharge | | :860 |
| (talent `cryptic_discharge_generates_arcs`) | arcs | 1 per charge spent, 12 m, max 5 | | settings only |

### Combat Ability: Precision Stance

Lasts while `slot_secondary` stays wielded and charge remains: −25% charge on activation, −10% charge/s (paused while reloading), −1% per shot. Kills during the stance do not refill charge.

| Template | Stat | Value | Duration | Src |
|----------|------|-------|----------|-----|
| cryptic_precision_stance_one_charge | spread_modifier | −0.90 | while active | :359 |
| | recoil_modifier | −0.60 | | |
| | keywords | cryptic_precision_stance, enable_auto_aim | | |
| | (talent) toughness | 10%/s | | |
| cryptic_precision_stance_two_charges / _three_charges | clones (3-charge refunds ammo spent) | dormant: ability tweak data sets only `buff_to_add = one_charge` | | :568, :570 |
| cryptic_precision_stance_suppression_immune | suppression_immune | | 1s; unreferenced | :572 |
| cryptic_precision_stance_fire_rate_increased_base | ranged_attack_speed | +0.15 | while active | :584 |
| cryptic_precision_stance_fire_rate_increased_delayed | ranged_attack_speed | +0.15 more (total +0.30) | after 4s in stance | :600 |
| cryptic_precision_stance_reload_speed_delayed | reload_speed | +0.25 | from stance start, lingers 5s after | :638 |
| cryptic_precision_stance_damage_on_elite_kill_stack | damage | +0.05/stack | 10s, max 5 (ranged elite kills) | :692 |
| cryptic_precision_stance_crit_cleave_base | ranged_crit_chance +0.15, ranged cleave +0.30 | | while active | :716 |
| cryptic_precision_stance_crit_cleave_increased | ranged_crit_chance +0.15, ranged cleave +0.30 more (totals 0.30 / 0.60) | | after 4s in stance | :733 |

### Combat Ability: Chordclaw

| Template | Stat | Value | Duration | Src |
|----------|------|-------|----------|-----|
| cryptic_chordclaw | melee_damage | +0.30 | 10s; exits when `slot_combat_ability` is unwielded | :875 |
| | melee_rending_multiplier | +0.50 (1 × multiplier 0.5) | | |
| | consumed_hit_mass_modifier | nil (setting missing, see Known Gaps) | | |
| | keywords | cryptic_chordclaw, stun_immune | | |
| cryptic_chordclaw_capacitance_restoration | charge | +25% over 5s | on claw kill | :939 |
| cryptic_chordclaw_consecutive_bonus | cryptic_chordclaw_damage | +0.20/stack | 5s, max 3 (per use) | :976 |

Talent text lists +75% damage resistance while wielding (`damage_taken_multipler_while_wielding` 0.25); no buff or stat reads it in 1.14.3.

### Charge ("Power") Economy

| Template | Stat | Value | Src |
|----------|------|-------|-----|
| cryptic_passive_cooldown_regen | combat_ability_resource_regen_modifier | 0 (marker; base 2%/s comes from the ability resource) | :2077 |
| cryptic_ability_recharge | charge per kill | +2%, +4% elite/special (+6.5% with `cryptic_dissector_power`); none in Precision Stance | :297 |
| cryptic_increased_passive_cooldown_regen | combat_ability_resource_regen_modifier | +0.50 (2%/s → 3%/s) | :2069 |
| cryptic_crits_grant_power | combat_ability_resource_regen_modifier | +0.625 for 4s on crit (= 5% charge) | :1982 |
| cryptic_weakspot_kills_grant_power | charge | +2% per weakspot kill | :2007 |
| cryptic_multi_hits_grant_power | charge | +1% on hitting a 3rd target (0.25s window) | :2028 |
| cryptic_stun_dr_power | charge | −7.5% per melee hit taken (see Passive Defense) | :2960 |
| cryptic_arc_grenades_capacitance_generation | charge | +4% per elite/special killed by arc grenade | :1295 |
| (talent `cryptic_force_field_capacitance_restore`) | charge | +2.5% per attack blocked by force field, max 75% | settings only |
| (talent `cryptic_servo_skull_improved_tagging`) | charge | −25% per skull tag | settings only |

### Blitz: Force Field / Arc Grenade

| Template | Stat | Value | Src |
|----------|------|-------|-----|
| cryptic_grenade_ability_force_field_active | keywords | suppression_immune, count_as_dodge_vs_ranged | :1244 |
| | duration | 8s (12s with `cryptic_force_field_duration_increase`) | |
| | (talent) max_health_damage_taken_per_hit | 50 | |
| cryptic_grenade_ability_force_field_extra_charges | extra_max_amount_of_grenades | +1 (no talent references it) | :1288 |
| cryptic_arc_grenades_weapon_malfunction | malfunction on arc grenade hits | 12s (talent text) | :1326 |
| cryptic_grenade_ability_arc_grenade_extra_arcs | arc_grenade_extra_arcs | +2 (base 4); talent also applies 8 rending stacks | :1352 |

### Keystone: Dissector

`cryptic_dissector` (:1359) starts at max stacks. −1 stack on damage or toughness damage taken (1s ICD); +2 stacks and 15% toughness per elite/special kill.

`cryptic_dissector_stack` (:1482): max 6 (8 with `cryptic_dissector_max_stacks`)
| Stat | Per Stack |
|------|-----------|
| damage | +0.025 |
| toughness_damage_taken_multiplier | 1 − 0.025 × stacks (0.85 at 6, 0.80 at 8) |
| (talent `cryptic_dissector_crit_attack_speed`) critical_strike_chance | +0.015 |
| (talent) melee_attack_speed | +0.015 |

`cryptic_dissector_ability_stacks`: combat ability use refills all stacks. `cryptic_dissector_power`: elite/special kills give +2.5% more charge.

### Keystone: Overload

`cryptic_overload_keystone` (:1614): stacks from kills by you or players in coherency: +1/kill, +2/elite or special; (talent `cryptic_overload_keystone_abilities`) +5 per combat-ability charge used. At 30 stacks it resets and triggers:

| Template | Stat | Value | Duration | Src |
|----------|------|-------|----------|-----|
| cryptic_overload_keystone_stack | counter | max 30 | | :1767 |
| cryptic_overload_keystone_allies_buff | damage +0.15, toughness_damage_taken ×0.85 | coherency allies (not companions) | 8s | :1791 |
| cryptic_overload_keystone_increase_damage_taken_debuff (enemy) | damage_taken_multiplier ×1.15, keyword electrocuted | 8 m explosion (talent `_bigger_explosion`) | 8s | :1803 |
| (talent `_toughness_stamina`) | toughness 20%, stamina 20% | coherency allies | instant | :1614 |
| cryptic_overload_keystone_triggered_counter | trigger counter | max 24 | permanent | :1780 |
| cryptic_overload_keystone_permanent_increase_damage | damage +0.15 | after 8 triggers | permanent | :1834 |
| cryptic_overload_keystone_permanent_reduce_toughness_damage_taken | toughness_damage_taken ×0.80 | after 16 triggers | permanent | :1843 |
| cryptic_overload_keystone_permanent_increase_cooldown_regen | combat ability regen + restored modifier +0.25 | after 24 triggers | permanent | :1852 |

### Keystone: Redline (loc `loc_talent_cryptic_power_generation`)

| Template | Stat | Value | Duration | Src |
|----------|------|-------|----------|-----|
| cryptic_redline | ability_extra_charges | +1 | passive | :1862 |
| | (talent `cryptic_redline_rending`) rending_multiplier | +0.15 at ≥3 stacks | | |
| cryptic_redline_stack | +1 stack per charge gained or spent | max 4 (5 with talent) | 12s, refreshes on add/remove | :1896 |
| | combat ability regen + restored modifier | +0.05/stack | | |
| | toughness_damage_taken_multiplier | 1 − 0.05 × stacks (0.80 at 4, 0.75 at 5) | | |
| cryptic_redline_strength_stack | power_level_modifier | +0.05/stack; stacks = charges held before use | 10s, max 5 | :1932, :1944 |
| cryptic_redline_extra_max_stacks | ability_extra_charges +1, redline max stacks +1 | | passive | :1961 |
| cryptic_redline_toughness | toughness | 25% over 5s | per charge gained or spent | :1968 |

### Passive Offense

| Template | Stat | Value | Notes | Src |
|----------|------|-------|-------|-----|
| cryptic_weakspot_damage | weakspot_damage | +0.25 | passive | :2231 |
| cryptic_elite_kills_damage_stack | damage | +0.05/stack | 15s, max 4 (ranged elite kills) | :2202, :2213 |
| cryptic_hybrid_melee_damage_buff | melee_damage | +0.03/stack | 8s, max 5 (ranged kills) | :2574, :2591 |
| cryptic_hybrid_ranged_damage_buff | ranged_damage | +0.03/stack | 8s, max 5 (melee kills) | :2610 |
| cryptic_afflicted_increased_damage | damage | +0.10 | 8s on hitting electrocuted/bleeding/burning/toxin/warpfire | :2686 |
| cryptic_stacking_melee_damage_buff | damage | +0.03/stack | 8s, max 5 (sweep that hits) | :2728, :2743 |
| cryptic_melee_attacks_give_melee_attack_speed_stack | melee_attack_speed | +0.025/stack | 3s, max 5 (sweep that hits) | :3164, :3177 |
| cryptic_stamina_increases_damage_effect | damage | +0.15 | 4s per 1 stamina spent | :2794, :2838 |
| cryptic_stacking_ranged_damage | ranged_damage | +0.10 per 1s not shooting | max +0.20; resets on shot | :2856 |
| cryptic_pushing_grants_cleave | max_melee_hit_mass_attack_modifier | +0.50 | 8s on push hit | :2432 |
| cryptic_cleave_while_above_stamina_threshold | max_melee_hit_mass_attack_modifier | +0.30 | toughness > 50% (code reads toughness, not stamina) | :2469 |
| cryptic_impact_while_below_stamina_threshold | melee_impact_modifier | +0.30 | toughness ≤ 50% | :2491 |
| cryptic_better_heavies | melee_heavy_damage | +0.15 | + uninterruptible, stun_immune during windup | :2935 |
| cryptic_ranged_vs_bfg | ranged_damage_vs_captains/monsters/ogryn | +0.25 each | passive | :3135 |
| cryptic_damage_on_ability | damage | +0.15 | 10s on combat ability | :3246 |
| cryptic_strength_on_charge_gain | power_level_modifier | +0.125 | 10s on charge gained | :3504 |
| cryptic_next_hit_all_damage_on_dodge_effect | melee_damage +0.15, ranged_damage +0.15 | | next attack after a successful dodge | :3742, :3754 |
| cryptic_push_stagger_stamina | push_impact_modifier | +0.75 | stamina ≥ 50% | :3282 |
| cryptic_melee_crits_electrocute_first | electrocutes first target of a melee crit | | `cryptic_electrocution_default` | :2450 |
| cryptic_electrocution_push | staggering push electrocutes | | 12s CD | :3437 |

### Charge-Scaled Passives

| Template | Stat | Value | Src |
|----------|------|-------|-----|
| cryptic_crit_chance_based_on_charge | critical_strike_chance | +0.06; +0.10 at 0 charges | :3144 |
| cryptic_damage_vs_electrocuted_scaling_on_charge | damage_vs_electrocuted | +0.10 + 0.05 × charges held | :3653 |
| cryptic_tdr_based_on_charge | toughness_damage_taken_multiplier | 1 − 0.10 − 0.025 × charges (0.825 at 3) | :3195 |
| cryptic_toughness_per_charge | toughness | 3%/s + 0.5%/s per charge held | :3216 |
| cryptic_toughness_replenishment_on_kill_bonus | toughness_melee_replenish | +0.25; +0.50 at 0 charges | :3484 |

### Passive Defense

| Template | Stat | Value | Notes | Src |
|----------|------|-------|-------|-----|
| cryptic_mobile_defense | damage_taken_multiplier | 0.75 (−25%) | sprinting with stamina, or sliding | :2336 |
| cryptic_stacking_tdr_buff | toughness_damage_taken_multiplier | 1 − 0.025 × stacks (0.85 at 6) | 5s, max 6 (first target hit) | :2382, :2395 |
| cryptic_ranged_kills_tdr_stack | toughness_damage_taken_multiplier | 1 − 0.04 × stacks (0.80 at 5) | 8s, max 5 (ranged kills) | :2163, :2174 |
| cryptic_crits_grant_tdr | toughness_damage_taken_multiplier | 0.85 | 3s on crit (+ toughness, see below) | :2144 |
| cryptic_dr_on_toughness_break | damage_taken_multiplier | 0.70 (−30%) | 5s, 15s CD | :3261 |
| cryptic_stun_dr_power | damage_taken_multiplier 0.85, stun_immune | | costs 7.5% charge per melee hit taken | :2960 |
| cryptic_revive_speed_and_dr | revive_speed_modifier +0.25; damage_taken ×0.75 while reviving/rescuing/un-netting/pulling up | | passive | :3014 |
| cryptic_stun_suppression_immune | stun_immune, suppression_immune | | 5s on weakspot kill | :2362 |
| cryptic_electrocution_defense | electrocutes enemies within 2.5 m of a melee attacker | | 15s CD | :2267 |
| cryptic_successful_dodge_stamina | stamina | +10% | per successful dodge | :2422 |
| cryptic_corruption_resistance_doom | corruption_taken_multiplier | 0.10 (−90%) | takes a corruption tick every 20s | :3031 |
| cryptic_assisted_allies_defense_buff | damage_taken ×0.75, stun_immune | | 6s on the ally you assisted | :3519, :3540 |

### Equipment / Misc

| Template | Stat | Value | Src |
|----------|------|-------|-----|
| cryptic_ammo_reserve | ammo_reserve_capacity | +0.25 | :2156 |
| cryptic_passive_ammo_replenishment | ammo | +1% every 15s | :2920 |
| cryptic_auto_reload | reload_speed +0.15; 5s after the last shot, moves 7.5% of clip from reserve every 1s | | :3588 |
| cryptic_no_braced_movement_penalty | alternate_fire_movement_speed_reduction_modifier +0.50, spread −0.45 | | :3238 |
| cryptic_specials_marking | outlines specials within 12.5 m (client only) | | :3409 |

### Companion (Servo-Skull)

| Template | Stat | Value | Duration | Src |
|----------|------|-------|----------|-----|
| cryptic_servo_skull_temporary_buff (on skull) | minion_shoot_cooldown_modifier ×0.50 (+100% fire rate), damage +0.25 | base order | 8s; 16s per charge | :1057 |
| cryptic_servo_skull_temporary_buff_player_dummy | HUD icon only | | 8s | :1132 |
| cryptic_servo_skull_permanent_buff (on skull) | same stats, permanent | `cryptic_servo_skull_improved` | permanent | :1139 |
| cryptic_servo_skull_order (on player) | skull hits apply `cryptic_servo_skull_debuff` + 1 `flamer_assault` burn stack | max 8 burn stacks | while order runs | :1148 |
| cryptic_servo_skull_tagging_buff (on skull) | minion_shoot_cooldown_modifier ×0.15 (+567% fire rate) | per tag (costs 25% charge) | 2s | :993 |
| cryptic_servo_skull_medicae_buff (on ally) | toughness_damage_taken_multiplier 0.25 (−75%), toughness 20%/s | inject-ally order | 5s | :1043 |
| servo_skull_inject_ally_invulnerable | keyword invulnerable | during the injection | | :1236 |
| servo_skull_extra_grenade | extra_max_amount_of_grenades | +2 (only with inject-ally rule) | passive | :1205 |

### Toughness Restoration

| Template | Value | Notes | Src |
|----------|-------|-------|-----|
| cryptic_dissector | 15% instant | elite/special kill | :1359 |
| cryptic_multi_hits_restore_toughness | 10% over 3s | hitting a 3rd target | :2084 |
| cryptic_weakspot_kills_restore_toughness | 5% instant | weakspot kill | :2130 |
| cryptic_crits_grant_tdr | 7.5% over 3s | on crit | :2144 |
| cryptic_elite_kills_toughness | 15% over 3s | elite kill | :2238 |
| cryptic_electrocution_toughness | 12% over 4s | on applying electrocution | :2629 |
| cryptic_toughness_on_damage_taken | 25% over 5s | on health damage taken; settings `cooldown = 10` is ignored (proc_buff reads `cooldown_duration`) | :3118 |
| cryptic_ranged_stacking_toughness_stack | 1%/s per stack | 8s, max 5 (ranged kills) | :3080, :3094 |
| cryptic_coherency_toughness_on_ability | 20% to coherency | on combat ability | :2554 |
| cryptic_shared_toughness | 25% of overflow (flat) to coherency allies | when you are at full toughness | :2761 |
| cryptic_ally_coherency_defenses_toughness | 25% to the ally | coherency ally takes health damage, 15s CD | :3705 |
| cryptic_ally_coherency_defenses_stamina | 25% stamina to the ally | coherency ally takes toughness damage, 15s CD | :3673 |

### Coherency Auras

| Template | Stat | Value | Src |
|----------|------|-------|-----|
| cryptic_coherency_regen_aura (base) | in_combat_toughness_coherency_regen_rate_multiplier | +0.25 | :251 |
| cryptic_coherency_regen_aura_improved | in_combat_toughness_coherency_regen_rate_multiplier | +0.50 | :269 |
| cryptic_coherency_regen_aura_improved_personal_boost | toughness | +25 flat (self) | :287 |
| cryptic_aura_weapon_improved | max_hit_mass_attack_modifier +0.15, rending_multiplier +0.075 | | :225 |
| cryptic_aura_weapon_improved_personal_boost | toughness | +25 flat (self) | :244 |
| cryptic_ammo_aura | toughness +25 flat (self); pushes the effect below to every human player | | :143 |
| cryptic_ammo_aura_effect | ammo_reserve_capacity | +0.15, does not stack; human players only (bots never get it), no coherency check | :197 |
| cryptic_coherency_empty | placeholder coherency slot for the ammo aura | | :134 |
| cryptic_disabled_allies_defense | damage_taken_multiplier | 0.75 for allies in coherency who need help | :3560 |

### Enemy Debuffs

| Template | Stat | Value | Src |
|----------|------|-------|-----|
| cryptic_electrocution_default | electrocuted, ticks every 0.3–0.8s | 3s | `weapon_buff_templates.lua:2661` |
| cryptic_discharge_shock | electrocuted (base Discharge) | 2s | `weapon_buff_templates.lua:2924` |
| cryptic_discharge_weapon_shock | electrocuted (3-charge self-buff hits) | 2s | `weapon_buff_templates.lua:2990` |
| cryptic_servo_skull_debuff | damage_taken_modifier | +0.15, 5s | :1194 |
| cryptic_overload_keystone_increase_damage_taken_debuff | damage_taken_multiplier | ×1.15, 8s | :1803 |
| cryptic_electrocution_applies_brittleness | applies 3 `rending_debuff` stacks whenever an electrocuted-keyword buff lands | | :2513 |

Dormant in 1.14.3: `talent_settings_cryptic.lua` still holds `monster_hunter`, `bionic_senses`, `surge`, `power_generation`, `power_generation_strength` and `cryptic_cycler` blocks (and `CrypticBuffUtils` monster-hunter hit tracking), but no buff template or talent uses them.

---

## DAUNTLESS (Sisters)

Source: `scripts/settings/buff/archetype_buff_templates/dauntless_buff_templates.lua`, `scripts/settings/talent/talent_settings_dauntless.lua`

Class DLC added in 1.14; the engine name is `dauntless`. `Src` = definition line in `dauntless_buff_templates.lua` unless another file is named. † = template exists but its talent has no node in `scripts/ui/views/talent_builder_view/layouts/dauntless_tree.lua` (dormant in 1.14.3); those are collected in the last table. `RANGE.CLOSE` = 12.5 m (`damage_settings.lua:18`).

### Faith (Ability Resource)

Both ability slots draw from one `combat_ability` pool. Costs per use; slot-agnostic (`talent_settings_dauntless.lua` lines).

| Item | Value | Src |
|------|-------|-----|
| Max faith / regen | 100 / 1 per s | talent_settings :15-16 |
| Prayer | 65 | :36 |
| Banner | 100 | :171 |
| Buff drone | 50 | :65 |
| Syringe | 75 | :155 |
| Holy grenade | 35 | :98 |
| Whip | 20 per lash | :107 |
| Double-tag taunt (`dauntless_passive_double_tag_taunt`) | 25 | :623 |

### Prayer ("Shield of Aversion")

Cast on self + every player within 12.5 m in the caster's front half; modifier buffs go to the same targets.

| Template | Stat | Value | Duration | Src |
|----------|------|-------|----------|-----|
| dauntless_prayer | damage_taken_multiplier | 0.25 (−75%) | 5s, recast refreshes | :259 |
| | keywords: unkillable, undisableable | | (frees pounced/grabbed/eaten allies) | |
| dauntless_empowering_prayer | movement_speed | +0.20 | 10s (5+5) | :355 |
| | keywords: stun_immune, suppression_immune | | 4 m explosion on apply/refresh | |
| dauntless_prayer_holy | non-kill melee/ranged hit → 2 holy stacks | | 10s (5+5) | :379 |
| dauntless_ability_prayer_bubble | +1% faith per hit received during prayer | | max 30% per prayer | :867 |

### Banner ("Icon of Purity")

Banner unit lives 30s, pulses every 1.2s to players in line of sight (no radius).

| Template | Stat | Value | Duration | Src |
|----------|------|-------|----------|-----|
| dauntless_banner_toughness_bonus | toughness_bonus_flat | +10/stack (max 10 = +100) | 1.4s, refreshed per pulse | :158 |
| dauntless_banner_buff | keyword: dauntless_banner (marker) | max 4 | | :141 |
| dauntless_ability_banner_faith_return(_effect) | combat_ability_resource_regen_modifier | +0.50 (owner) | 12s, any player taking damage while banner stands | :170, :194 |
| dauntless_ability_banner_vs_monsters_damage_taken_multiplier (enemy) | damage_taken_multiplier | ×1.15, ×1.30 within 10 m of banner | while banner stands | :223 |
| (banner_shout, `shout_target_templates.lua:135`) | 5 holy stacks + heavy stagger | radius 5 m | on placement | |

### Other Abilities

| Template | Stat | Value | Duration | Src |
|----------|------|-------|----------|-----|
| dauntless_ally_hit_by_whip (whip_allies) | attack_speed +0.05, stamina_regeneration_modifier +0.10 /stack | max 3 | 10s; + stun_immune, suppression_immune | :966 |
| dauntless_ability_holy_grenade_condemning | holy_grenade_condemning_damage +1.0, _impact +0.75 | vs resistant / disgustingly_resilient | passive | :1044 |
| dauntless_holy_grenade_corruption_cleanse | corruption healed | 25 over 20s | | :1052 |
| dauntless_ability_syringe_cleanse | corruption healed | 40 over 8s | | :929 |
| dauntless_buff_drone_player_buff | keyword: invulnerable | | 5s (no caller found in 1.14.3) | :911 |

Whip, drone and holy-grenade enemy effects are listed under Enemy Debuffs.

### Keystone: Sainted Reliquae (`spell_slinger`)

`dauntless_keystone_spell_slinger` (:1455): combat-slot ability → attack mode, grenade-slot ability → defense mode; mode buffs are coherency buffs (self + allies in coherency) and switch on the next ability from the other slot.

| Template | Stat | Value | Notes | Src |
|----------|------|-------|-------|-----|
| dauntless_keystone_spell_slinger_attack_mode | power_level_modifier | +0.10 | | :1797 |
| dauntless_keystone_spell_slinger_defense_mode | toughness_damage_taken_multiplier | 0.85 (−15%) | | :1800 |
| | stamina_regeneration_modifier | +0.20 | | |
| dauntless_keystone_spell_slinger_tranquility_mode | combat_ability_resource_regen_modifier | +0.15 | (tranquility_mode) repeat from same slot; disabled if empowered_modes taken | :1804 |
| *_empower_increase (per mode) | second copy of the mode stats | ×2 total | (empowered_modes) repeat from same slot, 10s | :1797-1804 |
| *_lingering_display_dummy | old mode stays active | 10s | (lingering_modes) | :1797-1804 |
| dauntless_keystone_spell_slinger_attack_mode_gives_damage_against_monsters | damage_vs_monsters, damage_vs_captains | +0.15 each | (improved_attack_mode), with attack mode | :1822 |
| dauntless_keystone_spell_slinger_defense_mode_gives_monster_damage_reduction | monster_ / captain_damage_taken_multiplier | 0.67 (−33%) each | same talent, with defense mode | :1834 |
| dauntless_keystone_spell_slinger_shout_delay_display | 5 m shout, heavy stagger, power 500 on mode switch | | (shout_on_trigger), 5s cooldown | :1807 |
| dauntless_keystone_spell_slinger_extra_ability_resource | combat_ability_max_resource | +50 | | :1846 |

### Keystone: God-Emperor's Beacon (`radiance`)

`dauntless_keystone_radiance` (:1881): staggering melee/ranged/push hit or block → +1 stack, max 25, all stacks drop 8s after the last gain. Spending ≥15 faith in one use at 25 stacks consumes 25 stacks and fires an 8 m push explosion.

| Template | Stat | Value | Notes | Src |
|----------|------|-------|-------|-----|
| dauntless_keystone_radiance_stack | damage_taken_multiplier | 1 − 0.01/stack (0.75 at 25) | stepped | :2076 |
| | combat_ability_resource_regen_modifier | +0.015/stack (+0.375) | | |
| | (radiance_damage_vs_burn_holy) damage_vs_burning | +0.005/stack | | |
| dauntless_keystone_radiance_boost_on_proc | impact_modifier +0.50, melee + ranged hit mass +0.50 | | 8s on trigger | :2106 |
| dauntless_keystone_radiance_attack_speed_on_proc_effect | attack_speed | +0.10 | 8s on trigger (radiance_attack_speed) | :2123 |
| dauntless_keystone_radiance_stacks_linger | damage_taken_multiplier 0.75, faith regen +0.375 | | 8s on trigger (radiance_linger) | :2141 |
| dauntless_keystone_radiance_damage_vs_burn_holy | damage_vs_burning | +0.10 base | passive (radiance_damage_vs_burn_holy) | :2159 |
| (radiance_holy) | holy stacks in 12.5 m on trigger | 1 + 1 per 10 faith spent | | :2037 |
| (radiance_burn) | 2 burn stacks in 12.5 m on trigger | explosion power ×2 | | :2010, :2036 |

### Keystone: Auto-Chastise

`dauntless_keystone_auto_chastise` (:2219): 25% of damage taken is paid from faith instead (0 while downed); faith regen ×0 while the ranged slot is wielded.

| Template | Stat | Value | Notes | Src |
|----------|------|-------|-------|-----|
| dauntless_keystone_auto_chastise_stack | melee_power_level_modifier | +0.01/stack | +1 stack per melee kill, 5s refresh, max 12 | :2327 |
| | movement_speed | +0.005/stack | | |
| | (abilities) ability cost | −1%/stack, both slots | | |
| | (faith_gen) combat_ability_resource_regen_modifier | +0.015/stack | | |
| | (damage_taken_faith) damage absorbed by faith | +0.01/stack | | |
| | (no_abilities) max stacks | 20 | if either slot holds no real ability | |
| dauntless_keystone_auto_chastise_rending_bonus | melee_rending_multiplier | +0.10 | at ≥8 stacks (auto_chastise_rending) | :2420 |
| (auto_chastise_toughness) | 5% toughness per kill | | at ≥8 stacks | :2272 |

### Faith Nodes

| Template | Stat | Value | Src |
|----------|------|-------|-----|
| dauntless_keystone_increased_ability_resource | combat_ability_max_resource | +50 | :2830 |
| dauntless_keystone_increased_ability_resource_regen_health_scaling | combat_ability_resource_regen_modifier | +0.25 at full HP → +0.75 at 0 HP (linear in missing HP) | :2897 |
| dauntless_passive_melee_kills_increase_ability_resource_restored_stack | combat_ability_resource_regen_modifier | +0.15/stack, max 3, 5s on melee kill | :4015 |
| dauntless_passive_elite_and_special_ranged_kills_increase_ability_resource_restored_stack | combat_ability_resource_regen_modifier | +0.50, 5s on ranged elite/special kill | :4296 |
| dauntless_passive_monster_faith | combat_ability_resource_regen_modifier | +0.35, 8s on elite/monster/captain hit | :5528 |
| dauntless_passive_unkillable_revive | +25 faith when an ally in coherency is assisted; ally unkillable 6s | | :6145, :6175 |

### Passive Offense

| Template | Stat | Value | Notes | Src |
|----------|------|-------|-------|-----|
| dauntless_passive_increased_melee_damage_on_first_target | first_target_melee / _heavy_melee_damage_modifier | +0.10 each | passive | :3249 |
| dauntless_passive_damage_vs_close_targets | close_range_melee_damage_modifier | +0.10 | passive | :3267 |
| | close_range_ranged_damage_modifier | +0.15 | | |
| dauntless_passive_increased_weakspot_damage | weakspot_damage | +0.25 | passive | :3486 |
| dauntless_passive_ranged_damage_on_elites_monsters_captains | ranged_damage_vs_elites / _monsters / _captains | +0.20 each | passive | :3661 |
| dauntless_passive_ranged_damage_for_current_health | ranged_damage | +0.02 per 10 HP, max +0.20 | 0 while downed | :3670 |
| dauntless_passive_ranged_faith_scaling (scaled by faith %) | ranged_damage | +0.15 at full faith | | :4870 |
| dauntless_passive_melee_faith_scaling (scaled by faith %) | damage | +0.15 at full faith | | :4897 |
| dauntless_passive_attack_speed_based_on_faith | attack_speed | +0.025 per 10 faith, max +0.125 | | :6073 |
| dauntless_passive_melee_hits_give_impact_stack | melee_impact_modifier +0.05, melee hit mass +0.10 /stack | | 5s, max 5, on melee hit | :3352 |
| dauntless_passive_damage_on_melee_multi_hit_stack | damage | +0.15 | 4s on 3+ melee targets | :3412 |
| dauntless_passive_melee_hits_dmg_stack | melee_damage | +0.03/stack | 8s, max 5, on melee hit | :4853 |
| dauntless_passive_heavy_attacks_increases_heavy_attacks_damage_stack | melee_heavy_power_level_modifier | +0.03/stack | 5s, max 4, on heavy hit | :4325 |
| dauntless_passive_rending_on_weakspot_hit_buff | melee_rending_multiplier | +0.04/stack | 4s, max 3, on melee weakspot hit | :3797 |
| dauntless_passive_strength_on_ability_used_buff | power_level_modifier | +0.10 | 10s on ability use | :3756 |
| dauntless_passive_aoe_push_and_attack_speed_on_resource_consumption_effect | attack_speed +0.10, movement_speed +0.05 | | 6s on spending ≥10 faith | :3189 |
| dauntless_passive_power_level_and_damage_reduction_on_corruption_heal_effect | power_level_modifier | +0.10 | 10s on corruption heal | :3060 |
| dauntless_passive_ranged_dmg_on_elite_kill | ranged_damage | +0.15 | 6s on ranged elite/special kill | :4803 |
| dauntless_passive_ally_ranged_on_ability_effect | damage +0.15, movement_speed +0.05 | | 10s, self + coherency on ability use (talent_settings reload_speed 0.15 is not applied) | :4949 |
| dauntless_passive_cleave_ranged_reload | ranged_max_hit_mass_attack_modifier | +0.25 | passive | :4618 |
| dauntless_passive_cleave_ranged_reload_stack | reload_speed | +0.05/stack | max 5, per shot hitting 2+, spent on reload | :4666 |
| dauntless_passive_increased_ammo_reserve | ammo_reserve_capacity | +0.25 | passive | :3429 |
| dauntless_passive_melee_kills_reload_ammo | 10% of clip from reserve | | on melee kill | :4156 |
| dauntless_passive_double_tag_taunt_stack | damage_taken_vs_taunted | −0.25 | double-tag taunt, 15s on target | :4469 |

### Passive Defense

| Template | Stat | Value | Notes | Src |
|----------|------|-------|-------|-----|
| dauntless_passive_reduced_damage_taken_based_on_current_ability_resource | damage_taken_multiplier | −0.02 per 10 faith (0.80 at 100) | | :3207 |
| dauntless_passive_melee_faith_scaling | damage_taken_multiplier | 0.85 at 0 faith → 1.0 at full | | :4897 |
| dauntless_passive_ranged_faith_scaling | toughness_damage_taken_multiplier | 0.85 at 0 faith → 1.0 at full | | :4870 |
| dauntless_passive_toughness_and_tdr (talent `toughness_boost`) | toughness_damage_taken_multiplier | 0.925 at 0 faith → 0.85 at full | lerped | :6192 |
| dauntless_passive_stun_immunity | keyword stun_immune; toughness_damage_taken_multiplier 0.90 | | passive | :5365 |
| dauntless_passive_suppression_immune | suppression_immune; toughness_damage_taken_multiplier 0.85 | | 8s on ranged damage taken | :4818 |
| dauntless_passive_ranged_specials_and_elite_kills_give_tdr_stack | toughness_damage_taken_multiplier | −0.01/stack, max 20 (0.80) | ranged elite/special kill; lost when downed | :4043 |
| dauntless_passive_weakspot_toughness | toughness_damage_taken_multiplier | 0.85 | 8s on weakspot kill | :5221 |
| dauntless_passive_power_level_and_damage_reduction_on_corruption_damage_effect | damage_taken_multiplier | 0.90 | 10s on corruption damage | :3077 |
| dauntless_passive_ranged_defense_while_sprinting | sprint_movement_speed +0.05; ranged_damage_taken_multiplier 0.80 | | DR while sprinting | :5625 |
| dauntless_passive_block_unblockables_with_ability_resource | block unblockable melee for 10 faith, block cost ×0.5 | | | :3018 |
| | max_health_damage_taken_per_hit | 75 | | |
| dauntless_passive_stacking_block_cost_reduction_effect | block_cost_multiplier | ×0.90/stack, 5 stacks (×0.59) | block spends a stack; refill 5s after last block | :5081 |
| dauntless_passive_windup_is_uninterruptible | uninterruptible + stun_immune during windup; windup move slow ×0 | | | :3463 |
| dauntless_passive_resist_death | ability costs ×0.85 (both slots); keyword resist_death | | lethal hit refills faith to 100% | :5375 |
| dauntless_passive_resist_death_effect | unkillable; faith −10/s | | ends at 0 faith → knocked down (dies if ≤1 wound) | :5427 |
| dauntless_passive_wound_bonus | extra_max_amount_of_wounds +1; damage_taken_multiplier 1 − 0.025 × max wounds | | | :5502 |
| dauntless_passive_coherency_radius_increase | coherency_radius_modifier +0.50, revive_speed_modifier +0.20 | | passive | :4967 |

### Toughness Restoration

| Template | Value | Notes | Src |
|----------|-------|-------|-----|
| dauntless_passive_toughness_on_hit | 4% on first target per sweep/shot, −1% per extra target | | :3287 |
| dauntless_passive_ranged_kills_restore_toughness_over_time | 15% over 3s | on ranged kill | :3275 |
| dauntless_passive_dodge_toughness | 10% over 3s; +1 consecutive dodge | on successful dodge | :5759 |
| dauntless_passive_spent_stamina_replenish_toughness_buff | 10% over 3s | per 1 stamina spent | :4541 |
| dauntless_passive_stacking_block_cost_reduction | 5% | per block (spends a stack) | :4975 |
| dauntless_passive_weakspot_toughness | 5% | on weakspot kill | :5221 |
| dauntless_passive_toughness_and_tdr | 15% over 5s | on spending ≥10 faith | :6192 |
| dauntless_passive_toughness_share | 1%/s per ally in coherency; allies get half | interval 1s | :4565 |
| dauntless_passive_toughness_sharing | toughness_replenish_modifier +0.15; 25% of own toughness gains sent flat to coherency | | :6109 |
| dauntless_passive_sanctification_toughness | 1.5% per holy/burning enemy within 12.5 m, max 7.5% | every 1s | :6014 |
| dauntless_passive_sanctification_toughness_damage_taken | 15% over 5s | on damage taken; attacker gets 3 holy | :5840 |
| dauntless_keystone_radiance_stamina_toughness_on_kill | self 5% + 10% stamina; coherency 2.5% + 5% stamina | on killing holy/burning enemy | :2166 |

### Coherency Auras

`dauntless_aura_base_02` is the archetype's base aura (no aura nodes in the tree). All aura talents also run `dauntless_aura_global_handler` (:1356), which gives every human player (bots excluded) `dauntless_aura_global_effect` (:1406): extra_max_amount_of_wounds +1.

| Template | Stat | Value | Src |
|----------|------|-------|-----|
| dauntless_aura_heal_recent_damage | heals 20% of health damage taken over 16s | coherency | :1180 |
| dauntless_passive_allies_get_toughness_replenishment_and_corruption_resistance_coherency | toughness_replenish_modifier +0.20; corruption_taken_multiplier 1 − 0.20 × stacks (max 4) | coherency talent | :4188 |
| dauntless_passive_sanctification_defense | toughness_damage_taken_multiplier −0.03 per burning/holy enemy within 12.5 m, max −0.15 | self | :5919 |
| dauntless_passive_sanctification_rending | rending_vs_burning_multiplier | +0.15 | :6004 |

### Enemy Debuffs

`holy` (`weapon_buff_templates.lua:3125`): max 20 stacks, one stack drops per 1s (20s at max), ticks every 1s at power = 2.5% of the target's current health (cap 200). Carries the `burning` keyword, so it counts as burning for Sanctification and other burning checks.

| Source | Effect | Value | Src |
|--------|--------|-------|-----|
| dauntless_prayer_holy | holy per non-kill hit | 2 | :379 |
| dauntless_passive_sanctification_melee_hits | holy per damaging melee hit on minions | 1, 2 on first target | :5785 |
| dauntless_passive_sanctification_toughness_damage_taken | holy on the minion that hit you | 3 | :5840 |
| dauntless_passive_ranged_holy_debuff_effect | 8s after spending ≥10 faith: ranged hits ≤12.5 m add holy | 1-4 per hit (4 at ≥25% clip per shot), cap 12 | :5640, :5654 |
| dauntless_passive_burn_on_melee_hit | burn per damaging non-kill melee hit | 1, cap 12 | :3436 |
| dauntless_in_holy_vapor (`weapon_buff_templates.lua:3206`) | holy in grenade cloud (15s, r 6 m) | 1 per 0.5s, cap 10 | |
| whip_holy_debuff / whip_focused_attacks / whip_brittleness† (talent_settings `abilities.whip_*`) | holy / bleed / rending per lash | 8 / 6 / 8 | `action_dauntless_whip.lua:107` |
| dauntless_whip_electrocution (`weapon_buff_templates.lua:3055`) | base whip electrocution | 2s | |
| dauntless_taunted (`weapon_buff_templates.lua:1300`) | double-tag taunt | 15s | |
| dauntless_ability_banner_vs_monsters_damage_taken_multiplier | monster/captain damage taken | ×1.15 / ×1.30 within 10 m | :223 |

### Dormant Templates (no tree node in 1.14.3)

| Template | Value | Src |
|----------|-------|-----|
| dauntless_ability_prayer_automatic† | lethal hit casts prayer instead (resist_death), 3 uses per account per mission | :656, :852 |
| dauntless_ability_prayer_healing† (+ _tracker) | prayer heals 100% of damage taken in the last 2s; revives if downed ≤2s ago | :643, :533 |
| dauntless_ability_whip_climbing_return_effect† | power_level_modifier +0.05/stack, max 3, 8s | :1028 |
| dauntless_aura† (aura_base) | every 3s heal ≤1 HP toward 50% of the healthiest Sister's HP | :1097 |
| dauntless_aura_corruption_benefits† (aura_base_03) | damage_taken_multiplier 1.0 → 0.70 by corruption % (5% steps) | :1311 |
| dauntless_keystone_inferno† | per burning enemy within 15 m (max 25): damage_taken −0.01, melee_impact +0.05; −1 stack/s | :2436 |
| dauntless_keystone_inferno_damage_against_burning_enemies† | damage_vs_burning +0.15 | :2613 |
| dauntless_keystone_inferno_immortal_flame† / dauntless_immortal_flame† | burning enemies kept at ≥2 burn stacks | :2530, :2577 |
| dauntless_keystone_magic_shield† | 25% damage taken paid by faith; +1 stack per 10s off ranged, −1/s on ranged, max 3 | :2624 |
| dauntless_keystone_magic_shield_stack† | power_level +0.10, movement_speed +0.025 /stack; (talent) rending +0.05/stack; (talent) stun+slow immune | :2762 |
| dauntless_keystone_magic_shield_ability_regen_speed_after_no_ability_usage† | faith regen +0.25 after 30s without ability use | :2785 |
| dauntless_keystone_magic_shield_increased_damage_absorbtion† | +0.25 damage paid by faith | :2823 |
| dauntless_keystone_increased_ability_resource_regen† | faith regen +0.50 | :2837 |
| dauntless_keystone_kills_restore_ability_resource† | +1 faith per kill, faith regen −0.90 | :2844 |
| dauntless_keystone_kills_increase_ability_resource_regeneration† | faith regen +0.50 for 0.5s after kill, ×0 otherwise | :2863 |
| dauntless_passive_increased_clip_size† | clip_size_modifier +0.15 | :2920 |
| dauntless_passive_damage_and_restore_ammo_on_ability_use† | ability use: full clip reload; coherency damage +0.15 10s | :2927, :2974 |
| dauntless_passive_power_level_and_tdr_on_movement_speed† | standing still: melee power +0.05, TDR −0.03 per stack, max 5 | :3097 |
| dauntless_passive_increased_reload_speed† | reload_speed +0.15 | :3242 |
| dauntless_passive_melee_damage_on_block† | block_cost ×0.5; melee_damage +0.075/stack, max 2, 4s | :3370, :3384 |
| dauntless_passive_toughness_replenished_while_no_damage_taken† | toughness_replenish +0.10 per 2s undamaged, max 3 | :3493 |
| dauntless_passive_increased_max_toughness† / dauntless_passive_toughness_boost† | toughness +25 | :3553, :5303 |
| dauntless_passive_increased_melee_cleave† | melee hit mass +0.40 | :3593 |
| dauntless_passive_increased_max_health† | max_health +50 | :3600 |
| dauntless_passive_increased_melee_attack_speed† | melee_attack_speed +0.10 | :3654 |
| dauntless_passive_kills_increase_finesse_damage_until_empty_mag_stack† | finesse +0.075/stack, max 5, until clip empty | :3865 |
| dauntless_passive_melee_hits_increase_attack_speed_and_power_stack† | attack_speed +0.02/stack, max 5; +0.10 power at 5 | :3908 |
| dauntless_passive_melee_hits_increase_damage_based_on_clip_stack† | damage +0.03/stack, max 5 × clip fraction, 8s | :3985 |
| dauntless_passive_increased_ranged_crit_chance† | ranged crit +0.10 | :4126 |
| dauntless_passive_strength_on_critical_hit_buff† | power_level +0.10/stack, max 2, 10s | :4221 |
| dauntless_passive_ammo_gives_ranged_damage† | ranged_damage +0.01 per 2 ammo, max +0.15 | :4238 |
| dauntless_passive_damage_reduction_on_hit_stack† | damage_taken −0.03/stack, max 5; crit +0.10 at 5 | :4354 |
| dauntless_passive_dr_on_elite_specialist_kill† | damage_taken_multiplier 0.90, 5s | :4738 |
| dauntless_passive_weapon_handling_improvements(_braced)† | ranged move-slow ×0.5; ADS recoil −0.15, sway +0.5 | :4753, :4774 |
| dauntless_passive_improved_revives† | revive_speed +0.25; revive frees all downed/netted allies within 12 m, +25 golden HP, unkillable 6s | :5106, :5166 |
| dauntless_passive_unkillable† | ally downed in coherency → self unkillable 5s; self downed → coherency unkillable 5s | :5240 |
| dauntless_passive_toughness_on_block† | 15% over 5s on block; +5% instant if ≤20% toughness | :5310 |
| dauntless_passive_dodge_attack_speed† | +1 consecutive dodge, attack_speed +0.075 | :5566 |
| dauntless_passive_hybrid_damage† | ranged kill → melee_damage +0.12 10s; melee kill → ranged_damage +0.12 10s | :5574 |
| dauntless_passive_ranged_defense† | ranged toughness / golden health damage taken ×0.75 | :5774 |
| dauntless_passive_double_tag_co_strikes_stack† / _oath_stack† | damage +0.02/stack max 15, 3s / faith regen +0.75, 8s | :4419, :4452 |
| dauntless_iconic_damage_vs_psyker | damage_vs_psyker +0.15 (no talent reference found) | :5750 |

---

## Shared / Cross-Class

### Rending Debuffs (applied to enemies by various talents)

Source: `scripts/settings/buff/weapon_buff_templates.lua`

| Template | Effect | Notes |
|----------|--------|-------|
| rending_debuff | rending_multiplier +0.025/stack | 5s, max 16 (=+0.40), refresh on stack (:384) |
| rending_debuff_medium | rending_multiplier +0.10/stack | 5s, max 2 (=+0.20); on melee crit (veteran) (:395) |

### Shared Archetype

| Template | Effect | Notes |
|----------|--------|-------|
| coherency_aura_lingers | coherency_stickiness_time_value 5; kw: no_coherency_stickiness_limit | `archetype_buff_templates/shared_archetype_buff_templates.lua:10` |

### Player Base Buff

| Template | Stat | Notes |
|----------|------|-------|
| player_buff_templates.lua | Base toughness regen (`coherency_toughness_regen` :198), coherency bonuses, stamina regen | 1447 lines — class-agnostic |
| weapon_buff_templates.lua | DoT status effects: bleed (:253), flamer_assault burn (:65), warp_fire / soulblaze (:119), rending debuffs | 3549 lines |
| common_buff_templates.lua | Stun movement slows, stun_immune_* durations, unkillable | 239 lines |

---

## Known Gaps in Decompiled Source

| Class | Missing Value | Reference |
|-------|--------------|-----------|
| Veteran | Ogryn-outlines Volley Fire damage | template grants nothing (`conditional_stat_buffs = {}`, `veteran_buff_templates.lua:339`); talent text says +0.25 (`veteran_talents.lua:383`) |
| Veteran | Sniper's Focus threat buff | never applied: `template_data.threat_bonus` never set (`veteran_buff_templates.lua:2694`) |
| Zealot | `talent_settings_2.coop_1.replenish_percentage` | nil; no talent grants `zealot_toughness_on_resist_death` (`zealot_buff_templates.lua:3540`, `:3614`) |
| Zealot | `zealot_melee_crits_reduce_damage_dealt.damage` | nil; setting key is `damage_multiplier = -0.1`; not in tree (`zealot_buff_templates.lua:2461`) |
| Psyker | `toughness_replenish_modifier`, `soul_threshold` in `psyker_2.defensive_2` | nil (`psyker_passive_souls_from_elite_kills` :165, `_psyker_passive_start` :114) |
| Psyker | `nearby_soublaze_defense.critical_min/max`; `soulblaze_range` | nil / undefined global; template has no talent ref (`psyker_nearby_soulblaze_reduced_damage` :3242, :3285) |
| Psyker | Improved Empowered Psyche `on_hit` proc 0.15 | no `on_hit` handler (`psyker_buff_templates.lua:2380-2381`) |
| Ogryn | `ogryn_drain_stamina_for_handling.critical_strike_chance` | nil at runtime (`ogryn_buff_templates.lua:3221`, `talent_settings_ogryn.lua:128`) |
| Adamant | `adamant_riot_pads`, `adamant_gutter_forged`, `adamant_dog_kills_replenish_toughness`, `adamant_wield_speed_aura`, `adamant_mark_enemies_passive`, `adamant_stance_dance_*` | talents/settings exist, no buff template; none in tree |
| Adamant | `damage_vs_healthy` 75% health threshold | talent text only |
| Broker | `broker_stimm_med_vitality.heal_amount` | never generated; `broker_syringe_health_restore` (`broker_buff_templates.lua:3983`) is unreferenced dead code |
| Cryptic | `cryptic_chordclaw` `consumed_hit_mass_modifier` | nil (`cryptic_buff_templates.lua:901`; `talent_settings_cryptic.lua:133-163`) |
| Cryptic | `cryptic_overload_keystone.num_stacks_to_add` | reads nil `overload.stacks_per_kill`; runtime uses `num_stacks_per_kill` = 1 (`cryptic_buff_templates.lua:1618`) |
| Cryptic | Chordclaw damage resistance while wielded (0.25) | talent format value only (`cryptic_talents.lua:484`) |
| Dauntless | `hordes_buff_dauntless_prayer_explodes_on_expire` radius/stacks | Hordes mode data (`dauntless_buff_templates.lua:318`; `player_explosion_templates.lua:360`) |
| Dauntless | `dauntless_buff_drone_player_buff` (invulnerable 5s) | no caller (`dauntless_buff_templates.lua:911`) |
| Dauntless | `..._allies_get_toughness_replenishment_and_corruption_resistance_coherency` stack source | assumed one stack per providing Sister (`dauntless_buff_templates.lua:4188-4207`) |

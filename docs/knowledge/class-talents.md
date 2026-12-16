# Class Talent Values — All 8 Classes (v1.14.3)

Source: decompiled Darktide 1.14.3 (`Darktide-Source-Code` commit `185d23f04`), paths under `scripts/`:
- `settings/talent/talent_settings_<arch>.lua` (`ts`)
- `settings/ability/archetype_talents/talents/<arch>_talents.lua`
- `settings/ability/player_abilities/abilities/<arch>_abilities.lua` (`abil`)
- `settings/buff/archetype_buff_templates/<arch>_buff_templates.lua` (`bt`)
- `ui/views/talent_builder_view/layouts/<arch>_tree.lua` (`tree`)

Only talents with a tree node are live. Templates without one are dormant and listed per class. Full buff values: `buff-templates.md`.

## Tree Structure

| Class | Version | Nodes | Points | Base Crit |
|-------|---------|-------|--------|-----------|
| Veteran | 35 | 77 | 30 | 10% |
| Zealot | 29 | 83 | 30 | 5% |
| Psyker | 26 | 82 | 30 | 10% |
| Ogryn | 25 | 87 | 30 | 2.5% |
| Adamant | 19 | 87 | 30 | 7.5% |
| Broker | 15 | 80 | 30 | 10% |
| Cryptic | 18 | 98 | 30 | 7.5% |
| Dauntless | 9 | 102 | 30 | 5% |

- Version and points come from `tree:7-11`.
- Nodes are the `widget_name` entries, start node included.
- Base crit is `base_critical_strike_chance` in `settings/archetype/archetypes/<arch>_archetype.lua:23-27`.
- Broker's Stimm Lab is a separate specialization tree: `broker_stimm_tree.lua`, v12, 30 nodes.

## VETERAN — Key Values

### Combat Abilities
| Ability | CD | Duration | Key Bonus |
|---------|-----|----------|-----------|
| Volley Fire (stance) | 30s | 6s (9s Big Game Hunter) | Base +15% ranged, +15% weakspot, +50% impact (bt:293). Outlines talent adds +10%/+10%/+50% (bt:313), 10%/s toughness, outlines elites/specials 50m. Stun/slowdown/suppression immune |
| Voice of Command (shout) | 40s | — | 9m stagger, +50% toughness; revive talent: cost ×0.50, radius −0.33 (bt:2490) |
| Infiltrate (stealth) | 40s | 8s (bt:1115) | +25% move speed. Exit: +30% damage for 8s (bt:1080), ×0.50 toughness damage taken for 10s (bt:1093), threat ×0.10 for 10s |

Volley Fire extras:
- Extra charge talent: +1 charge, cost ×0.33 (bt:355).
- The Ogryn-outlines damage template is empty (`conditional_stat_buffs = {}`, bt:339). The talent text claims +25%.
- Coherency: melee and ranged damage +10% for 8s (bt:535); outlines allies for 5s; +75 flat toughness for 10s (bt:2307).
- Elite-kill CDR: −6s, −10s improved.

### Blitz/Grenades
| Grenade | Max Charges | Notes |
|---------|-------------|-------|
| Frag | 3 | Improved: +25% damage, +25% radius (bt:1294). 6 bleed stacks on a non-kill hit (bt:1784) |
| Krak | 3 | Improved: +75% damage |
| Smoke | 3 | Improved: +100% fog duration |
| Replenishment | +1 per cycle | Default 75s; Frag 60s, Krak 90s, Smoke 60s (bt:1813). Aura: 5% chance on an elite/special kill by a coherency ally (bt:2061). Extra grenade +1 max (bt:1287) |

### Keystones
| Keystone | Key Stats |
|----------|-----------|
| Sniper's Focus | 5s; max 10 stacks (15 improved); +3 stacks per ranged weakspot kill. Per stack: +7.5% finesse, +1% reload, +4% toughness replenish. At 10: +15% rending (bt:2884). The threat buff never applies (bt:2694) |
| Weapon Switch | Ranged: +2% ranged attack speed and +2% reload per stack, max 10, 10s (bt:3065); +33% crit until the first shot. Melee: +15% attack speed, +10% dodge distance, dodge speed ×1.1, 10s (bt:3126). Swap: +20% toughness (3s CD per direction), clip refill ceil(missing × 0.33 × stacks/10) (bt:2896, :2972) |
| Focus Target (tag) | +1 stack per 1.5s, max 4 (6 improved), tag 25s. Enemy takes ×1.05 damage per stack (bt:3460). On target death: coherency +2.5% damage per stack for 10s (bt:3468), +5% toughness and +5% stamina per stack (bt:3287) |

### Key Passives
- Weakspot damage +30% (ts:111).
- Ranged damage +10% close → +25% far (bt:1365).
- ADS stamina-drain crit: +25% crit, spread −0.19, recoil −0.12, sway +0.40; costs 0.33 stamina/s (ts:178; bt:1430).
- Elite damage +15%; Big Game Hunter +20% vs Ogryn and monsters.
- Crit chance +10%; melee crit +10% with finesse +25%.
- Dodge crit: +5% per stack, 8s, max 5. High clip (≥80%): +10% ranged crit.
- Clip size +25% (bt:3486). Ammo reserve +25% (bt:1060); the unused `ts:114` says 0.4.
- Reload: +30% on the next reload after an elite kill; +25% with a non-empty clip.
- Wield speed +50%; sprint cost −20%; sprint damage +6.25% per stack, max 4.
- Kill-to-slot damage: +25% ranged after a melee kill, +25% melee after a ranged kill, 6s.
- Flanking +30%; rending +10%; suppression +75%; melee attack speed +10%; cleave +50%.
- Bleed on melee hit: 2 stacks. Crits apply the rending debuff.
- Toughness damage taken ×1.00 → ×0.67 over 0–3 allies in coherency (bt:2215).
- ×0.50 toughness damage taken above 75% toughness (bt:2660).
- Block broken: ×0.67 toughness damage taken for 5s. Toughness broken: block cost ×0.50 for 5s.
- Toughness broken: +12% speed for 5s, or stun/slowdown immunity + 50% stamina for 6s (20s CD).

### Coherency
- Damage aura +7.5% (bt:827). Movement aura +7.5% (bt:875).
- Ammo aura: elite/special kill gives coherency 0.25% ammo (0.5% improved), 5s CD (ts:106-107; bt:1522, :1577).
- Toughness share: 20% of own gained toughness.
- Survivalist: +1% ammo on an elite/special kill (ts:68; bt:3528).

## ZEALOT — Key Values

### Combat Abilities
| Ability | CD | Duration | Key Bonus |
|---------|-----|----------|-----------|
| Chastise the Wicked (dash) | 30s | 3s buff | 7m dash. The first melee hit gets +25% damage, +100% melee crit, +100% rending (bt:1227). +50% toughness |
| Chastise upgrades | 30s | 10s | +20% attack speed after the dash (bt:4125), or 2 charges (`zealot_targeted_dash_improved_double`) |
| Shroudfield (stealth) | 30s (abil:78) | 3s (5s with `zealot_increased_duration`, bt:4324) | +20% move speed, +100% crit and rending, +150% finesse/backstab/flanking. Exit: ×0.70 damage taken for 8s. +50% toughness on start (bt:439) |
| Bolstering Prayer (relic) | 60s (abil:57) | channel | Every 0.8s: team +20% toughness, self +50%. +15 flat toughness per stack, max 5 (=75), 10s (bt:132). Unkillable for 1.5s while channelling (bt:148) |

### Blitz/Grenades
| Grenade | Max Charges | Notes |
|---------|-------------|-------|
| Shock Grenade | 3 | Stun AoE; improved +50% radius (bt:513) |
| Flame Grenade | 3 | Fire liquid AoE |
| Throwing Knives | 12 (abil:121) | A melee kill refills 1; an elite/special melee kill gives +1 (bt:3897) |

### Keystones
| Keystone | Key Stats |
|----------|-----------|
| Martyrdom | Per missing segment (15% HP, max 5): +10% melee damage (bt:1331), +7.5% toughness damage reduction (bt:656), +5% toughness replenish (bt:682), +6% melee attack speed (bt:1710). The CDR node is not in the tree |
| Fanatic Rage | Max 25; +1 per kill within 25m and per crit; decays 8s after the last gain. At max: +15% crit for 8s (bt:920), +10% more improved. `_toughness_on_max`: 50% toughness, +2%/s, −25% toughness damage taken (bt:773). Shared: coherency +10% crit for 8s (bt:976) |
| Quickness (`zealot_quickness_passive`) | Max 20; +1 per 5m moved (×2 sprinting), +3 per dodge with talent. The next hit consumes the stacks into a 6s buff (10s improved). Per stack: +1% attack speed, +1% damage, +0.5% dodge distance. Momentum: +0.5% toughness/s per stack |

### Key Passives
- Until Death: unkillable 8s on a lethal hit, 120s CD (ts:336; bt:3467).
  - Leech node: 0.7% of melee damage ×3, up to 25% HP.
  - Ability node: unkillable for 4s after an ability or leaving stealth (bt:5142).
  - Golden toughness node: +5 per stack, max 8.
- Melee attack speed +10%, move speed +5% (bt:1379).
- Crits: 2 bleed stacks, +10% melee crit per stack, max 3, 3s.
- Bleeding enemies take +15% damage.
- Hit stacking: +4% per hit, max 5, 5s. Next sweep: +5% per enemy hit, max 5. After dodge: +5% per stack, max 3, 8s.
- Damage vs elites +15%. Close-range ranged +25%. Damage vs burning/electrocuted +15%.
- Dodge handling: spread −75%, recoil −50%, 3s. Finesse +50% for 3s after a dodge.
- Uninterruptible heavies. Sprint: +10% speed, −10% cost.
- Cooldown sources:
  - melee crit −1s/s for 3.25s
  - backstab/weakspot −0.75s/s for 2s
  - elite kill within 5s of the dash refunds 20%
  - damage taken, full rate at ≤25% HP
  - stealth first kill: 50% monster, 30% ogryn, 15% other
- Toughness sources:
  - heavy kill 10%
  - dodge 15% (0.5s CD)
  - in melee 2.5%/s +1%/s per extra enemy within 5m, cap 7.5%/s
  - while shooting 10%/s
- Defense:
  - crit gives ×0.60 toughness damage taken for 4s
  - dodge gives ×0.75 damage taken for 2.5s
  - ranged damage taken ×0.80
  - segment-breaking hit ×0.60
  - +2 wounds
  - heal 20% of damage taken over 4s
  - corruption taken down to ×0.5
- Not in the 1.14.3 tree: kill stacking +10%, heavy → +15% damage, post-push cleave, weakspot power stacking, crit rending +15%, Martyrdom CDR.

### Coherency
- Base aura: ×0.925 toughness damage taken (always ≥2 stacks via `toughness_min_stack_override`).
- Benediction (improved): ×0.85 (bt:3334).
- Loner: −15% stamina cost (bt:3402).
- Beacon of Purity: corruption heal 1.5/s (bt:1048).

## PSYKER — Key Values

### Combat Abilities
| Ability | CD | Duration | Key Bonus |
|---------|-----|----------|-----------|
| Venting Shriek (`psyker_discharge_shout`) | 30s (ts:164) | — | 500 PL, 30m; vents 10% peril (50% improved) |
| Telekine Shield (`psyker_force_field`) | 40s (ts:268) | 17.5s, 20 HP | Allies: ×0.50 toughness damage taken for 5s, 10% toughness |
| Telekine Dome (`psyker_force_field_dome`) | 60s | 25s, 20 HP | Same effects. Extra-charge talent: 2 charges at 45s (ts:383) |
| Scrier's Gaze (`psyker_overcharge_stance`) | 25s (abil:75) | until 100% peril | +10% damage, +1% per stack (max 30), +20% crit; 10s post-stance bonus |

### Blitz
| Blitz | Notes |
|-------|-------|
| Brain Burst (Smite) | Peril-driven, `max_charges = 0` (abil:100). Improved: ×1.5 damage (bt:528) |
| Chain Lightning | Same charge model (abil:111). Talent: +1 jump, +1 radius (ts:333-338) |
| Assail (throwing knives) | 10 charges, 3 per throw, regen 1/s (abil:122-125). Ability use restores 5 |

### Keystones
| Keystone | Key Stats |
|----------|-----------|
| Warp Siphon | 4 souls (6 improved), 25s. Damage +24% at max, lerped over souls/6. +7.5% ability restore per soul |
| Empowered Psionics | 10% chance (15% improved) (ts:310); max 1 charge (3 with talent). Chain lightning +2.0 damage, free smite |
| Disrupt Destiny (`psyker_new_mark_passive`) | 40m marks, 3 stacks per marked kill. Max 15 (25 improved), 5s (10s improved). Per stack: +1% damage, +2% crit damage, +2.5% weakspot damage (bt:767, :985) |

### Key Passives
- Glass cannon: toughness replenish ×0.7, warp charge ×0.6.
- Warp attacks: +20% rending at ≥75% peril.
- Kinetic Deflection: damage converts to peril; ×0.75 damage taken below 97% peril (bt:1730).
- Always-on ×0.9 damage taken plus 4s stun immunity on proc (bt:1790, :1822).
- Soulblaze nearby: ×0.67 toughness damage taken.
- Melee toughness: 2.5% instant + 15% over 3s.
- Crit toughness: 10% toughness + 5% move speed, 3 stacks, 4s.
- Smite on hit: 12s CD (bt:1988).

### Coherency
- Psykinetic's Aura: +10% damage vs elites.
- Seer's Presence: −7.5% ability cost (−10% improved). The stat is `combat_ability_resource_cost_per_use_modifier`.

## OGRYN — Key Values

### Combat Abilities
| Ability | CD | Duration | Key Bonus |
|---------|-----|----------|-----------|
| Bull Rush (`ogryn_charge`) | 25s | 5s after the lunge | 12m (24m Longer Charge), 2m radius, +25% move speed, +25% melee attack speed. While lunging: +50% heavy damage, ×0.75 damage taken |
| Bull Rush variants | 30s (Trample, Bleed, Toughness) | 10s | Trample: +2.5% damage per lunge hit, max 20 (bt:955). Bleed: 5 stacks (bt:894). Toughness: +10% per hit |
| Loyal Protector (`ogryn_taunt_shout`) | 50s | taunt 15s | Extra pulses at 3s and 6s, radius 12 (bt:401). Talent: taunted enemies take ×1.20 (bt:465). Toughness talent: 10% instant + 0.5%/s per enemy hit, max 20 stacks, 3.25s |
| Point-Blank Barrage (`ogryn_ranged_stance`) | 60s | 12s | +25% ranged attack speed, +65% reload speed (bt:1822). 50% ammo refund at the end |

### Blitz/Grenades
| Grenade | Charges | Notes |
|---------|---------|-------|
| Big Box of Hurt | 3, pickup only | Cluster: 2 bleed stacks; +3 bombs talent |
| Demolition Frag | 1, pickup only | 12 bleed stacks |
| Big Friendly Rock | 4, 45s per charge | +1 rock on a miss or weakspot hit, 5s CD |

### Keystones
| Keystone | Key Stats |
|----------|-----------|
| Heavy Hitter (`ogryn_passive_heavy_hitter`) | +1 per light hit, +2 per heavy, max 8, 7.5s. Per stack: +3% melee damage (+24% at 8). Modifiers per stack: TDR 1.25%, cleave 12.5%, stagger 7.5%, toughness melee replenish 15% (+120% at 8). At max: +10% attack speed (bt:323) |
| Feel No Pain (`ogryn_carapace_armor`) | Max 10, starts full. −1 per damaging hit (1s ICD), +1 per 2s. Per stack: +3% toughness replenish, ×0.97 toughness damage taken. Talent: explosion at ≤5 stacks + 50% toughness |
| Burst Limiter Override (`ogryn_leadbelcher_no_ammo_chance`) | 15% free-shot proc. Per kill: +2% ranged damage, +1.5% fire rate, +1.5% wield speed, max 10, 10s. Ally talent: coherency +15% ranged damage for 8s |

### Key Passives
- Tank (base): ×0.80 damage taken, ×0.75 toughness damage taken.
- Revive and assist speed +25%. Corruption taken ×0.60.
- Crit damage +75%. Far damage +15%. Weakspot melee power +10%.
- Block-all: perfect block gives +20% melee damage for 5s.
- Ranged damage immunity: ×0.80 ranged taken, 2.5s, 4s CD.
- Melee→ranged: +3% per stack, max 5, 10s. Ranged→melee: +15% melee damage, +7.5% attack speed, 6s.
- Pushes apply 4 brittleness stacks.
- Third stagger hit: +25% hit mass, +25% impact.
- Crit on kill: +2% per stack, max 8, 12s.
- Wield speed +35% (ts:135). Explosion radius +27.5% (bt:745).
- Heavy hit toughness 15%, light hit 5%. Below 50% HP: +100% toughness replenish.

### Coherency
- Gunlugger aura: +20% damage vs suppressed (+30% improved).
- Bonebreaker aura: +7.5% melee damage (+10% improved).
- Toughness regen aura +20%. Coherency radius +50%.

## ADAMANT (Arbites) — Key Values

### Combat Abilities
| Ability | CD | Duration | Key Bonus |
|---------|-----|----------|-----------|
| Shout | 60s | — | 6m, 12m forward (16m improved); improved +30% toughness |
| Charge | 20s | 6s after the charge | +25% damage, +50% impact (bt:108). +20% toughness and +15% stamina per unique elite/special/monster hit (bt:168). CDR 0.5s per hit, 1s per elite, cap 5s (bt:127). Counts as blocking |
| Stance | 50s | 10s (+2s linger) | +20% power, ×0.3 damage taken, +15% move speed (bt:692). Companion +75% damage (bt:807) |

### Blitz
- Nuncio-Aquila drone (item): 60s CD, 20s, 7.5m.
  - Base: +5% toughness/s (+7.5% improved).
  - Talent: ×0.70 toughness damage taken, +30% revive speed, +10% attack speed (bt:452).
  - Enemy debuffs: +15% damage taken (bt:462); talent −25% melee attack speed and damage (bt:470).
- Frag grenade: 3 charges (4 improved). Shock mine: 2 charges, 15s.
- Whistle: 50s CD, 2 charges, companion +50% damage, 8s.

### Keystones
| Keystone | Key Stats |
|----------|-----------|
| Execution Order | Marks an elite/special within 40m every 3s. A marked kill gives +15% toughness and, for 8s, +10% damage, +10% attack speed, +10% crit, +25% crit damage, +10% rending, companion +150% damage. Permastack: +1% vs monsters, max 30 (bt:1186) |
| Forceful | +1 stack per stagger or block, −1 per unblocked hit taken, max 10, 5s (bt:1271). Per stack: +5% impact, ×0.975 damage taken. At 10: +10% attack speed, +50% cleave (bt:1501). Talents: stun immunity (bt:1528), 750-power explosion (bt:1452), spend stacks for +2.5% power each (bt:1486) |
| Terminus Warrant | Two 20-stack counters: ranged hits fill the melee counter, melee hits fill the ranged counter (bt:1799, :1819). Swapping applies 12s: melee +10% power and ×0.80 toughness damage taken (bt:1839); ranged +10% power, +50% suppression, +50% cleave (bt:1907) |
| Lone Wolf (`disable_companion`) | No dog: +20% damage, +10% attack speed, ×0.85 toughness damage taken, +1 grenade. Refills 1 grenade per 45s or 1 mine per 90s (bt:2175) |

Not in the tree: Stance Dance, Exterminator, Bullet Rain, the Pinning Dog permastack and kills-CDR talents, `adamant_suppression_immunity`.

### Companion (Cyber-Mastiff)
- Damage scales ×1.0 → ×2.0 with level (bt:50).
- +50% damage for 12s after an ability (bt:2544).
- Pounce talents:
  - electrocute 5s at 500 PL (bt:3215)
  - 6 bleed stacks (bt:2702)
  - 6 brittleness stacks (bt:2735)
  - killing the pounced elite gives +15% vs elites for 8s (bt:2792)

### Key Passives
- Damage per hit capped at 50 HP (bt:2338).
- Perfect block: +15% damage, +15% attack speed for 8s; −15% block cost.
- Stagger DR: ×0.97 per stack, max 5, 8s.
- Flat toughness +25 (armor, bt:2364; plasteel plates, bt:2378).
- Monster hunter +20% (bt:3039).
- Stagger toughness 7.5% (ts:146-147).
- Elite kill: ×0.75 damage taken for 5s.
- Rebreather: ×0.80 corruption, ×0.25 toxic gas (bt:2392).
- Clip +15%. Ammo reserve +25%.

### Coherency
- Reload aura +12.5% (bt:479).
- Companion aura: ×0.925 toughness damage taken; the dog counts for coherency (bt:534).
- Damage vs staggered +10% (bt:551).

## BROKER (Hive Scum) — Key Values

### Combat Abilities
| Ability | CD | Duration | Key Bonus |
|---------|-----|----------|-----------|
| Desperado (focus) | 45s | 10s (max 20s) | +20% sprint speed, free sprint, ranged suppression immune, clip refill on start. Improved: +1s per kill |
| Frenzied Rampage (punk_rage) | 30s | 10s (max 20s, 30s with sub_4) | +35% melee power (ts:161), +20% melee attack speed, ×0.75 damage taken, stun/slowdown immune; +0.3s per melee hit |
| Stimm Supply (stimm_field) | 60s | 20s | 3m radius, 0.5 corruption heal per 0.25s tick |

Desperado details:
- `reload_on_kill = false` (ts:136): no clip refill on kill.
- `focus.reload_speed = 0.5` (ts:137) is read by no template.

Rampage details:
- sub_3: a 4.5m shout halves enemy melee attack speed for 5s.
- Rampage Exhaust is disabled: `use_exhaust = false` (ts:168; gate at bt:712). `broker_punk_rage_exhaustion` (bt:738) is never applied, so Rampage has no downside.

### Blitz/Grenades
| Blitz | Charges | Notes |
|-------|---------|-------|
| Flash Grenade | 3 (5 improved; the tree node is the improved one) | +1 charge per 20 close kills |
| Tox Grenade | 2 | 6 toxin stacks |
| Missile Launcher | 2 | |

### Keystones
| Keystone | Key Stats |
|----------|-----------|
| Vulture's Mark | Stacks on ranged elite/special kills, max 3, 8s (12s improved). Per stack: +5% ranged damage, +5% ranged crit, +5% move speed. At max: 15% toughness to coherency |
| Chemical Dependency | +1 per stimm use, max 3, 90s (sub_3: 4, 60s). +10% ability cooldown regen per stack. sub_1: +5% crit per stack. sub_2: ×0.95 toughness damage taken per stack, 50% toughness on use |
| Adrenaline Junkie | +1 stack per melee hit (+1 on crit), 2s decay, max 30. At 30, Frenzy: +25% melee damage, +10% attack speed, 10s (bt:3621). sub_2: kills only, +4 per kill (+10 more on elite). sub_7: +10% crit, +10% move speed |

### Key Passives
- Base crit 10%, tied for highest.
- Close ranged damage: +25% near, +10% far (bt:1030).
- Ninja crit: +20% crit for 3s on a dodge or perfect block (bt:1054).
- Dodge: speed ×1.25. Cooldown reset −40% at ≥75% stamina (ts:345). +50% distance node.
- Toughness on close kill: 8% (15% elite) (bt:1139).
- Toughness broken: 50% toughness + 6s stun immunity, 10s CD (bt:1879).
- Ramping backstabs: +10% melee power per stack, max 5.
- Extended mag: +15% clip.
- Toxin: +5% damage per toxined enemy within 12.5m, max +15%. Toxined enemies take +10% damage.
- Not in the tree: punk grit, reload on crit, push on damage taken.

### Stimm Lab System
`syringe_broker_buff` (bt:4082): 15s base. Tiers stack per track (ts:499-753).
- **Celerity**: +4% attack speed per tier; +25% wield speed; stamina cost ×0.85 → ×0.80. T5: stun immune / +30% reload / +10% move speed.
- **Combat**: +4% power per tier. T5: +25% finesse / +10% rending / +10% crit.
- **Durability**: per tier +5% toughness replenish, ×0.96 damage taken, +6.25% toughness. T5: +30% replenish / +5%/s toughness.
- **Concentration**: +6.25% cooldown regen per tier. T5a: +25%. T5b/c: +0.5625 regen for 1s on melee/ranged kill.

### Coherency
- Ruffian: +10% melee damage (bt:855).
- Anarchist: +5% crit (bt:893).
- Gunslinger (improved, the tree node): shares 10% of ammo pickups (bt:850).

## CRYPTIC (Skitarii) — Key Values

All combat abilities and the force field spend "Power" charges:
- One charge is 50 resource.
- Base regen is 2% of a charge per second, a 25s cooldown (ts:3-4).
- 3 base charges.
- Kills give +2% (+4% elite/special), except during Precision Stance.

### Combat Abilities
| Ability | Cost | Duration | Key Bonus |
|---------|-----|----------|-----------|
| Discharge (`cryptic_discharge_base` / `cryptic_discharge`) | all charges (1–3) | instant; 15s self-buff | Base: electrocute 6/9/12m by charges spent. Upgraded: 12m electrocute, 30m weapon malfunction at ≥2 charges. At 3 charges: +0.10/+0.15/+0.20 attack speed and shock on hit. Toughness 25% per charge + 1% per enemy |
| Precision Stance | −25% on start, −10%/s, −1% per shot | while ranged wielded and charge remains | Spread −0.90, recoil −0.60, auto-aim (bt:359). +15% ranged attack speed (+30% after 4s), +25% reload, +15% crit and +30% cleave (doubled after 4s). Only `_one_charge` is ever applied |
| Chordclaw | 1 charge | 10s (bt:875) | +30% melee damage, +50% rending, stun immune. Claw kill: +25% charge over 5s. Consecutive use: +20% per stack, max 3 |

### Blitz
| Blitz | Charges | Notes |
|-------|---------|-------|
| Force Field (`cryptic_force_field`) | 3, 75s | 8s (12s improved). Suppression immune, counts as a dodge vs ranged (bt:1244). Talent: +2.5% charge per blocked attack |
| Arc Grenade | 3, 75s | 4 arcs (+2 talent), 8 rending stacks. +4% charge per elite/special kill |
| Servo-skull orders (`cryptic_servo_skull_order*`) | — | Flamethrower order: skull +100% fire rate, +25% damage, 8s (bt:1057); hits burn and add +15% damage taken. Inject Ally: ×0.25 toughness damage taken + 20%/s toughness for 5s (bt:1043), invulnerable during the injection |

### Keystones
| Keystone | Key Stats |
|----------|-----------|
| Dissector | Starts full, max 6 (8 improved). −1 per hit taken (1s ICD); +2 and 15% toughness per elite/special kill; an ability refills it. Per stack: +2.5% damage, −2.5% toughness damage taken (bt:1482) |
| Overload | +1 per kill by you or coherency (+2 elite/special, +5 per charge with talent). At 30: allies +15% damage and ×0.85 toughness damage taken for 8s; an 8m debuff makes enemies take ×1.15. Permanent bonuses after 8/16/24 triggers (bt:1834-1852) |
| Redline | +1 charge. +1 stack per charge gained or spent, max 4 (5), 12s: +5% regen and −5% toughness damage taken per stack (bt:1896). +5% power per charge held at use, 10s (bt:1932) |

### Key Passives
- Charge-scaled stats:
  - crit +6%, or +10% at 0 charges (bt:3144)
  - vs electrocuted +10% +5% per charge (bt:3653)
  - toughness damage taken −10% −2.5% per charge (bt:3195)
  - toughness 3%/s +0.5%/s per charge (bt:3216)
- Weakspot damage +25%. A weakspot kill gives +2% charge and 5% toughness.
- Crit: +5% charge over 4s; ×0.85 toughness damage taken and 7.5% toughness for 3s.
- Mobile defense: ×0.75 damage taken while sprinting or sliding (bt:2336).
- Toughness break: ×0.70 damage taken for 5s, 15s CD (bt:3261).
- Ranged damage vs captains, monsters and ogryn +25% (bt:3135).
- `ts` still defines `monster_hunter`, `bionic_senses`, `surge`, `power_generation` and `cryptic_cycler`, but nothing uses them.

### Coherency
- Regen aura: in-combat coherency toughness regen +0.25 (+0.50 improved, +25 flat self toughness) (bt:251, :269).
- Weapon aura: +0.15 hit mass, +0.075 rending (bt:225).
- Ammo aura: +15% ammo reserve, human players only; bots never get it (bt:197).

## DAUNTLESS (Sisters) — Key Values

No cooldowns. Both ability slots spend faith from one `combat_ability` pool:
- 100 max, 1/s regen (ts:15-16).
- `usage_cost_type = "resource"` (abil:18-144).
- A tree `ability_choice` node puts its ability in either slot. An empty slot keeps a dummy pool talent.

### Abilities (either slot)
| Ability | Faith | Duration | Key Bonus |
|---------|-----|----------|-----------|
| Shield of Aversion (prayer) | 65 | 5s | Self + players within 12.5m in front: ×0.25 damage taken, unkillable, undisableable, frees disabled allies (bt:259) |
| Icon of Purity (banner) | 100 | 30s unit | Pulses every 1.2s to players in line of sight: +10 toughness per stack, max 10 (bt:158). Talents: 5m shout with 5 holy stacks; monsters take ×1.15 (×1.30 within 10m) |
| Buff Drone | 50 | 10s, pulse every 2s | Suppression; holy, rending and suppression talents |
| Syringe (`dauntless_syringe_ability`) | 75 | lunge 3–21m | 100 golden HP to an ally, 25 to self. Talents: group heal, cleanse 40 corruption over 8s |
| Holy Grenade | 35 | 15s cloud, 6m | +1 holy stack per 0.5s, cap 10 |
| Whip | 20 per lash | — | 2s shock. Talents: ally attack speed and stamina regen, 6 bleed, 8 holy |

### Keystones
| Keystone | Key Stats |
|----------|-----------|
| Sainted Reliquae (`spell_slinger`) | Combat-slot use → attack mode (+10% power); grenade-slot use → defense mode (×0.85 toughness damage taken, +20% stamina regen) (bt:1797-1800). Coherency buffs. Defense mode has no toughness regen. Talents: tranquility, empowered, lingering, shout on switch, +50 faith |
| God-Emperor's Beacon (`radiance`) | +1 per staggering hit or block, max 25, drops 8s after the last gain. Per stack: −1% damage taken, +1.5% faith regen (bt:2076). Spending ≥15 faith at 25 fires an 8m push explosion |
| Auto-Chastise | 25% of damage paid from faith. +1 per melee kill, max 12, 5s. Per stack: +1% melee power, +0.5% move speed, −1% ability cost. At ≥8: +10% melee rending, 5% toughness per kill (bt:2219-2420) |

### Key Passives
- Faith-scaled stats:
  - +15% damage at full faith; melee damage taken ×0.85 at 0 faith (bt:4897)
  - −2% damage taken per 10 faith (bt:3207)
  - +2.5% attack speed per 10 faith (bt:6073)
- `resist_death`: ability cost ×0.85; a lethal hit refills faith, then she stays unkillable while faith drains 10/s (bt:5375, :5427).
- Offense: first-target melee +10%; close range +10% melee / +15% ranged; weakspot +25%; ranged vs elites/monsters/captains +20%.
- `holy` debuff (`weapon_buff_templates.lua:3125`): max 20, ticks 2.5% of current HP per second (cap 200 power). It carries the `burning` keyword.
- Sanctification: holy on melee hits; −3% toughness damage per holy/burning enemy within 12.5m, max −15%.
- +1 wound node (bt:5502). Stun immunity, suppression immunity, unblockable blocks for 10 faith.

### Coherency
- No aura nodes. The base aura is `dauntless_aura_base_02`: heals 20% of recent health damage over 16s (bt:1180).
- Coherency radius +50%, revive speed +20% (bt:4967).
- `allies_get_toughness_replenishment_and_corruption_resistance`: +20% toughness replenish, −20% corruption per stack, max 4.
- `dauntless_aura_global_effect`: +1 wound for human players only.

## Cross-Class Combat Ability Summary

| Class | Ability | CD | Key Offensive | Key Defensive |
|-------|---------|-----|---------------|---------------|
| Veteran | Volley Fire (stance) | 30s | +15% ranged/weakspot (+25% with outlines), 6s / 9s | Stun/suppression immune |
| Veteran | Voice of Command (shout) | 40s | 9m stagger | +50% toughness, revive talent |
| Veteran | Infiltrate (stealth) | 40s | Exit: +30% damage 8s | Invisible 8s; exit ×0.50 TDR 10s, threat ×0.10 |
| Zealot | Chastise | 30s | +25% melee, +100% melee crit and rending on the first hit | +50% toughness |
| Zealot | Shroudfield | 30s | +100% crit and rending, +150% finesse/backstab | Invisible 3s (5s); exit ×0.70 damage taken 8s |
| Zealot | Bolstering Prayer | 60s | — | Team +20% toughness per 0.8s, +15 flat per stack (max 75) |
| Psyker | Venting Shriek | 30s | 500 PL AoE, 30m | Vents 10% (50%) peril |
| Psyker | Shield / Dome | 40s / 60s | — | ×0.50 TDR 5s, 10% team toughness |
| Psyker | Scrier's Gaze | 25s | +10% damage, +1% per stack, +20% crit | — |
| Ogryn | Taunt | 50s | Taunted take ×1.20 (talent) | Redirects aggro 15s |
| Ogryn | Bull Rush | 25s (30s variants) | +25% attack speed, +50% heavy while lunging | ×0.75 damage taken while lunging |
| Ogryn | PBB | 60s | +25% ranged attack speed, +65% reload, 12s | 50% ammo refund |
| Arbites | Shout | 60s | — | 6m (12m forward) stagger, +30% toughness improved |
| Arbites | Charge | 20s | +25% damage, +50% impact | +20% toughness per elite hit |
| Arbites | Stance | 50s | +20% power, companion +75% | ×0.3 damage taken |
| Hive Scum | Desperado | 45s | Free sprint, +20% sprint speed | Ranged suppression immune |
| Hive Scum | Rampage | 30s | +35% melee power, +20% attack speed | ×0.75 damage taken, no exhaust |
| Hive Scum | Stimm Supply | 60s | Allies get stimm buffs | Corruption heal |
| Skitarii | Discharge | 1–3 charges | 12m electrocute, attack speed | 25% toughness per charge |
| Skitarii | Precision Stance | charge drain | +30% ranged speed, +30% crit, −90% spread | 10%/s toughness talent |
| Skitarii | Chordclaw | 1 charge | +30% melee, +50% rending | Stun immune |
| Sisters | Prayer | 65 faith | Holy stacks (talent) | ×0.25 damage taken 5s, unkillable, 12.5m |
| Sisters | Banner | 100 faith | Monsters take ×1.15 / ×1.30 | +10 toughness per stack, max 10, 30s |
| Sisters | Syringe | 75 faith | — | 100 golden HP to an ally |

# Custom Bot Profiles

To keep your builds across mod updates, put `betterbots_profiles.json` in `%APPDATA%/Fatshark/Darktide/`,
restart Darktide and pick `Custom: <name>` for a bot slot. Type `/bb_profiles` in chat to see which
profiles loaded and why BetterBots skipped any. Tertium characters take priority, so leave that slot
empty in Tertium.

You can [export a build from hadrons-blessing](https://github.com/hummat/hadrons-blessing#maintainer-commands)
or write the JSON yourself. The [file format](../../scripts/mods/BetterBots/user_profiles.lua)
requires `"version": 1` and a `profiles` array. Give each profile a unique ID, class, melee and ranged
weapons and a talent list. Omit `curios` to keep the base build's curios.

The rest of this guide covers editing the built-in profiles in `scripts/mods/BetterBots/bot_profile_templates_<class>.lua`
(one file per archetype: `veteran`, `zealot`, `psyker`, `ogryn`, `adamant`, `broker`, `cryptic`, `dauntless`).

This is still source editing, so it is easy to break with a typo. A bad weapon path usually falls back to the vanilla
bot profile with a warning. A bad perk or blessing path costs only that perk or blessing, with a `dropped ... (not in
the item catalog)` warning. A bad talent key is worse: Darktide's profile parser can crash when a talent key does not
exist for that class. Copy exact strings from the generated reference instead of translating names yourself.

## Files

| File | Purpose |
| --- | --- |
| `scripts/mods/BetterBots/bot_profile_templates_<class>.lua` | The actual bot class templates used at runtime, one file per archetype. |
| `scripts/mods/BetterBots/bot_profile_templates.lua` | Item-id helpers, and the list that assembles the class files into `DEFAULT_PROFILE_TEMPLATES`. |
| `docs/bot/profile-authoring-reference.md` | Generated lookup tables for weapon paths, talent keys, perk paths, and blessing paths. |
| `scripts/profile-authoring-reference.py` | Regenerates the lookup tables from a local [`hadrons-blessing`](https://github.com/hummat/hadrons-blessing) checkout and an item catalog JSON exported by [`darktide-devkit`](https://github.com/hummat/darktide-devkit). |

Regenerate the reference after updating [`hadrons-blessing`](https://github.com/hummat/hadrons-blessing) or after a
Darktide patch. Start the game once first so it caches the current item catalog, then run:

```bash
make profile-authoring-reference
```

The Make target expects a `darktide-devkit` checkout next to this repo and exports the catalog from the default Steam
Proton prefix. For another install, export it yourself and pass the JSON:

```bash
python3 ../darktide-devkit/tools/item_catalog.py export --db <http_cache.db> --out <catalog.json>
python3 scripts/profile-authoring-reference.py --item-catalog <catalog.json>
```

## Built-In Profiles

Every built-in template follows a published [Games Lantern](https://darktide.gameslantern.com/) build from the ones
[`hadrons-blessing`](https://github.com/hummat/hadrons-blessing) collects in `data/builds/`. Each entry names its
source build and lists every talent the bot swaps out, in the comment above its `talents` table. Most swaps replace
talents that pay off on dodges, backstabs, weakspot hits or block timing, which bots rarely trigger.

The slot value `random`, every slot's default, picks a built-in template no other bot has that mission: first a class
with such a template, then one of those templates, each equally likely. Classes can repeat. Templates chosen
explicitly in other slots count as taken. Custom profiles are never picked. While outfit matching is on, the DLC
classes (Arbites, Hive Scum, Skitarius, Sister) join the draw only from player level 25, when bots wear their
templates' own cosmetics.

| Key | Ability, blitz, keystone | Weapons | Source build |
| --- | --- | --- | --- |
| `veteran` | Voice of Command, Focus Target, Shredder Frag | Power Sword, Plasma Gun | "Veteran: Squad Leader" by seventhcodex |
| `veteran_infiltrate` | Infiltrate, Krak Grenade, Weapons Specialist | Power Sword, Combat Shotgun | "havoc stealth" by metro |
| `veteran_executioner` | Executioner's Stance, Shredder Frag Grenade, Marksman's Focus | Devil's Claw Sword, Infantry Lasgun | "Veteran Sharpshooter in 2026" by Alexandria38, no swaps |
| `veteran_smoke` | Infiltrate, Smoke Grenade, Marksman's Focus | Combat Blade, Helbore Lasgun | "Expedition Smoke/Stealth Vet" by Dizzy, no swaps |
| `zealot` | Fury of the Faithful (Redoubled Zeal), Martyrdom, Stunstorm Grenade | Heavy Eviscerator, Bolt Pistol | "Holy Gains - Havoc 40" by charname |
| `zealot_chorus` | Chorus of Spiritual Fortitude, Blazing Piety, Blades of Faith | Relic Blade, Purgation Flamer | "SPICY'S META HAVOC 40 ZEALOT" by randomspicy |
| `zealot_shroudfield` | Shroudfield, Immolation Grenade, Martyrdom, Until Death | Thunder Hammer, Boltgun | "Go Go Gadget Daemonhost Impregnator" by Harelike abhuman |
| `psyker` | Scrier's Gaze (Warp Unbound), Empowered Psionics, Smite | Force Greatsword, Electrokinetic Staff | "[Newcomer friendly] Unlimited Power" by IVCrusader |
| `psyker_dome` | Telekine Dome, Warp Siphon, Brain Rupture | Force Sword, Inferno Staff | "Novice's Havoc 40 build: All-rounder" by krjpnovice |
| `psyker_shriek` | Venting Shriek, Warp Siphon, Brain Rupture | Force Greatsword, Electrokinetic Staff | "Electro Shriek! Big Damage!" by Mizumelon |
| `psyker_assail` | Venting Shriek, Warp Siphon, Assail | Duelling Sword, Voidstrike Force Staff | "Karen Mode Psyker Havoc 40" by ScottZi115, no swaps |
| `psyker_voidblast` | Telekine Shield, Warp Siphon, Brain Rupture | Blaze Force Sword, Voidblast Force Staff | "Meta Trauma/Voidblast Havoc 40" by casualfield, no swaps |
| `psyker_smite` | Scrier's Gaze, Empowered Psionics, Brain Rupture | Heavy Sword, Shredder Autopistol | "EP Brain Burst Gun Psyker" by dopeslinker, no swaps |
| `ogryn` | Loyal Protector, Heavy Hitter | Delver's Pickaxe, Ripper Gun | "BONKtide Havoc 40 by NRGaa" by Nrgaa, no swaps |
| `ogryn_gunlugger` | Point-Blank Barrage, Burst Limiter Override | Bully Club, Twin-Linked Heavy Stubber | "UNIVERSAL SCREEN MULCH - DotD" by Vittsul, no swaps |
| `ogryn_indomitable` | Indomitable, Heavy Hitter, Big Friendly Rock | Cleaver, Ripper Gun | "Speedy Stabby Rippy" by Negis, no swaps |
| `ogryn_carapace` | Loyal Protector, Feel No Pain, Frag Bomb | Battle Maul & Slab Shield, Grenadier Gauntlet | "Hamdol's Shield Ogryn for New Havoc 40" by Hamdolsun, no swaps |
| `adamant_charge` | Break the Line, Forceful, Lone Wolf (no Cyber-Mastiff), Voltaic Shock Mine | Arbites Shock Maul, Exterminator Shotgun | "Arby's OP Melee Meta Havoc-40" by B-To-The-Ryan |
| `adamant_stance` | Castigator's Stance, Execution Order, Whistle, Cyber-Mastiff | Arbites Shock Maul, Exterminator Shotgun | "BUSTED - Havoc 40" by charname |
| `adamant_nuncio` | Nuncio-Aquila, Execution Order, Unleashed Brutality, Voltaic Shock Mine, Cyber-Mastiff | Shock Maul and Suppression Shield, Subductor Shotpistol and Riot Shield | "[EXECUTION ORDER] Nuncio-Aquila Arbites" by fatherlyfigure, no swaps |
| `adamant_grenade` | Break the Line, Forceful, Lone Wolf (no Cyber-Mastiff), Arbites Grenade | Crusher, Bolt Pistol | "H40 - Crusher BTL + Forceful" by Arthiio0, no swaps |
| `broker_desperado` | Desperado, Chemical Dependency, Blinder | Assault Chainaxe, Double-Barrelled Shotgun | "Doom Slayer (Double Barrel Build) [Beyond the Hive Updated]" by jayalriik |
| `broker_adrenaline` | Rampage, Adrenaline Frenzy, Chem Grenade | Devil's Claw Sword, Needle Pistol | "Stim Melee" by merphistopheles |
| `broker_vulture` | Desperado, Vulture's Mark, Boom Bringer | Shivs, Dual Stub Pistols | "Crackhead John Wick build" by Sanloms |
| `cryptic_precision` | Precision Stance, Dissector, Force Field | Power Falchion, Plasma Gun | "The Sunfire Fusilier - Plasma Build" by Migstar117, no swaps |
| `cryptic_arc_grenade` | Voltaic Emitter, Arc Grenades, Flensing Protocols | Arc Maul, Galvanic Rifle | "Arc Maul" by ZDO |
| `cryptic_hack` | Chordclaw Strike, base servo-skull (hacks decoders), Redline | Devil's Claw Sword, Phosphor Blast Pistol | "Dual Claw Skitarius" by Effigy |
| `dauntless_syringe` | Syringe (combat slot), Banner (blitz slot), Sainted Reliquae | Mace of the Righteous, Stakethrower | "The Immortality Provider" by Randomkils666 |
| `dauntless_whip` | Whip (combat slot), Holy Grenade (blitz slot), Sainted Reliquae | Penitent Eviscerator, Stakethrower | "Sister Exactor" by jeficus, no swaps |
| `dauntless_drone` | Auto-Broadcaster (combat slot), Holy Grenade (blitz slot), Sainted Reliquae | Penitent Eviscerator, Stakethrower | "Unyielding Saint" by ShapeshifterOS |

The pre-v2.0 Hive Scum, Skitarii and Sisters Novitiate templates (`broker_rage`, `broker_stimm`, `cryptic_discharge`,
`cryptic_chordclaw`, `dauntless_banner`, `dauntless_prayer`) cite their Games Lantern sources the same way.
`cryptic_hack` takes no blitz node, so the bot keeps the base talent `cryptic_servo_skull_order`, the only servo-skull
talent that hacks decoding devices. No template carries the plain (unimproved) Nuncio drone.

`adamant_drone` (the old Nuncio-Aquila build; v2.0's `adamant_nuncio` is a separate key) is retired. A slot saved with
that value loads `adamant_stance` through `RETIRED_PROFILE_CHOICES` in `bot_profiles.lua`, but the mod settings menu
shows the saved value as "Unavailable" until you pick a profile again.

## Editing A Profile

1. Open the class file, e.g. `scripts/mods/BetterBots/bot_profile_templates_zealot.lua`.
2. Pick an entry (`T.<key> = {`). Entries are keyed by their slot dropdown value (`veteran`,
   `zealot`, `zealot_chorus`, `psyker`, `psyker_dome`, `psyker_shriek`, `ogryn`, `ogryn_gunlugger`, `adamant_charge`,
   `adamant_stance`, `broker_rage`, `broker_stimm`, `cryptic_discharge`, `cryptic_chordclaw`, `dauntless_banner`,
   `dauntless_prayer`, and the v2.0 keys in the table above); `archetype` names the class. A new entry also needs an
   line in the `DEFAULT_PROFILE_TEMPLATES` constructor in `bot_profile_templates.lua`, an option in
   `BetterBots_data.lua` and a label in `BetterBots_localization.lua`.
3. Change only one part at a time: weapons, weapon overrides, or talents.
4. Copy exact paths and keys from `docs/bot/profile-authoring-reference.md`.
5. If you are editing from a source checkout, run the local checks before launching. `make patch-check` fails when a
   talent is not in the class's current talent tree, is not connected to the start node, shares an exclusive group with
   another pick, or pushes the build past the tree's talent points. It also fails when the build's combat ability or
   blitz has no BetterBots rules, or when a loadout weapon is no longer one of the game's weapon templates. With the
   game installed, `make profile-item-check` checks every weapon, blessing, perk, curio and cosmetic path against the
   item catalog the game caches:

```bash
make test
make patch-check
make doc-check
make profile-item-check
```

Manual edits are local source edits. Updating the mod from Nexus or replacing the checkout can overwrite them.

## Weapon Example

Weapon paths go into the `loadout` table:

```lua
loadout = {
	slot_primary = "content/items/weapons/player/melee/powersword_p1_m2",
	slot_secondary = "content/items/weapons/player/ranged/plasmagun_p1_m1",
},
```

The left side is fixed: `slot_primary` is melee and `slot_secondary` is ranged. The right side must be a full item
path from the generated `Weapon loadout paths` table.

## Perk And Blessing Example

Perks and blessings live under `weapon_overrides`:

```lua
weapon_overrides = {
	slot_secondary = {
		traits = {
			_trait_override(_trait_id("plasmagun_p1", "crit_chance_scaled_on_heat")),
			_trait_override(_trait_id("plasmagun_p1", "reduced_overheat_on_critical_strike")),
		},
		perks = {
			_perk_override(_perk_id("ranged_common", "wield_increase_armored_damage")),
			_perk_override(_perk_id("ranged_common", "wield_increase_resistant_damage")),
		},
	},
},
```

The generated reference gives the expanded paths. The helpers above are just shorter forms:

| Helper | Expanded path |
| --- | --- |
| `_trait_id("plasmagun_p1", "crit_chance_scaled_on_heat")` | `content/items/traits/bespoke_plasmagun_p1/crit_chance_scaled_on_heat` |
| `_perk_id("ranged_common", "wield_increase_armored_damage")` | `content/items/perks/ranged_common/wield_increase_armored_damage` |

Blessing display names are not enough, and neither is the engine trait name. The same in-game blessing family can use
different item paths on different weapon families, and an item path can differ from its trait name (High Voltage on
the shield maul is `damage_bonus_vs_electrocuded`), so copy the row for the weapon family you are editing.

## Talent Example

Talents are a flat table of engine keys:

```lua
talents = {
	veteran_combat_ability_stagger_nearby_enemies = 1,
	veteran_krak_grenade = 1,
	veteran_aura_gain_ammo_on_elite_kill_improved = 1,
	veteran_improved_tag = 1,
	veteran_all_kills_replenish_toughness = 1,
},
```

Use keys from the matching class section only. Do not copy a zealot key into a veteran profile, and do not invent a
key from an in-game display name.

## Bot Progression

The settings under "Bot Progression" set how far the templates have progressed. By default the bots match your own
character; a fixed level starts them small whatever level you are.

| Setting | What changes |
| --- | --- |
| Bot level (`bot_level_mode`, Match my character) | Match my character gives the bot your level and trims its main talent tree to your talent points. Fixed uses the Fixed bot level slider (`bot_fixed_level`, 1 to 30) with one talent point per level. Max keeps the full level 30 build. Trimming drops off-path picks first, then ordinary talents before the combat ability, blitz and aura, starting with the picks farthest from the start of the tree. Every kept talent stays connected. The Stimm Lab tree keeps its picks. |
| Bot outfit (`bot_outfit_mode`, Follow bot level) | Follow bot level dresses bots up to level 10 in the class's starter outfit, from 11 to 24 in a low-rarity class outfit (Mid), and from 25 in the template's own cosmetics (Curated). The other options pick one of the three. The tier outfits are listed in `scripts/mods/BetterBots/outfit_tiers.lua`. With starter or mid outfits, random slots skip the DLC classes. |
| Bot gear (`bot_gear_mode`, Match my gear) | Match my gear gives each bot weapon the power of your weapon in the same slot, and cuts blessings and perks on each weapon and curio to the number and best rank you have there. If your slot is empty, the bot keeps the template's blessings and perks and the power goes by difficulty. By difficulty sets power 200 to 500 from Sedition to Damnation. Low, Medium, High and Max are power 200, 350, 450 and 500; Low also leaves one blessing and one perk per item at rank 2, and Medium lowers them to rank 3. |
| Adapt bot skill to player (`adapt_player_skill_mode`, off) | Changes reaction time and ability timing, and leaves the profile alone. See `docs/dev/architecture.md` (skill adaptation). It only scales the human-likeness timing profile, so it does nothing while that profile is off. |
| Track player skill (`enable_skill_tracking`, on) | Records a skill score for each real mission you play, whatever the skill mode, plus your aim, melee hit rate, dodges, blocks, toughness breaks and special clear time. `/bb_skill` (or the Skill dashboard keybind) shows it in game, and `/bb_skill_report` opens the full HTML report in your browser. It does not change the bots. |

Bot progression only applies to the BetterBots templates in `bot_profile_templates_*.lua`. A slot that keeps a Tertium or
other real character profile is left as it is. BetterBots reads your character once per mission, when the first bot
spawns, so a changed setting or a new loadout applies from the next mission. `make patch-check` validates the
templates as written; BetterBots derives the trimmed builds from them at runtime.

## Practical Limits

Human meta builds are not automatically good bot builds. Bots do not animation-cancel, aim, dodge, hold peril, or
use weapon specials like a human player. Prefer simple, durable picks: defensive auras, low-maintenance keystones,
weapons that work with vanilla bot ranged/melee behavior, and blessings that do not depend on precise human timing.

If a profile fails in-game, check `bb-log warnings` first. Profile resolution failures are logged there when
BetterBots can recover.

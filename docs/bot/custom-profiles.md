# Custom Bot Profiles

BetterBots does not have an in-game profile editor. The manual route is to edit
`scripts/mods/BetterBots/bot_profile_templates.lua`, reload the mod, and let the existing profile resolver do the
same checks it uses for the built-in bot templates.

This is still source editing, so it is easy to break with a typo. A bad weapon path usually falls back to the vanilla
bot profile with a warning. A bad perk or blessing path costs only that perk or blessing, with a `dropped ... (not in
the item catalog)` warning. A bad talent key is worse: Darktide's profile parser can crash when a talent key does not
exist for that class. Copy exact strings from the generated reference instead of translating names yourself.

## Files

| File | Purpose |
| --- | --- |
| `scripts/mods/BetterBots/bot_profile_templates.lua` | The actual bot class templates used at runtime. |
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
talents that pay off on dodges, backstabs or block timing, which bots rarely trigger.

| Key | Ability, blitz, keystone | Weapons | Source build |
| --- | --- | --- | --- |
| `veteran` | Voice of Command, Focus Target, Shredder Frag | Power Sword, Plasma Gun | "Veteran: Squad Leader" by seventhcodex |
| `zealot` | Fury of the Faithful (Redoubled Zeal), Martyrdom, Stunstorm Grenade | Heavy Eviscerator, Bolt Pistol | "Holy Gains - Havoc 40" by charname |
| `zealot_chorus` | Chorus of Spiritual Fortitude, Blazing Piety, Blades of Faith | Relic Blade, Purgation Flamer | "SPICY'S META HAVOC 40 ZEALOT" by randomspicy |
| `psyker` | Scrier's Gaze (Warp Unbound), Empowered Psionics, Smite | Force Greatsword, Electrokinetic Staff | "[Newcomer friendly] Unlimited Power" by IVCrusader |
| `psyker_dome` | Telekine Dome, Warp Siphon, Brain Rupture | Force Sword, Inferno Staff | "Novice's Havoc 40 build: All-rounder" by krjpnovice |
| `psyker_shriek` | Venting Shriek, Warp Siphon, Brain Rupture | Force Greatsword, Electrokinetic Staff | "Electro Shriek! Big Damage!" by Mizumelon |
| `ogryn` | Loyal Protector, Heavy Hitter | Delver's Pickaxe, Ripper Gun | "BONKtide Havoc 40 by NRGaa" by Nrgaa |
| `ogryn_gunlugger` | Point-Blank Barrage, Burst Limiter Override | Bully Club, Twin-Linked Heavy Stubber | "UNIVERSAL SCREEN MULCH - DotD" by Vittsul, no swaps |
| `adamant_charge` | Break the Line, Forceful, Lone Wolf (no Cyber-Mastiff), Voltaic Shock Mine | Arbites Shock Maul, Exterminator Shotgun | "Arby's OP Melee Meta Havoc-40" by B-To-The-Ryan |
| `adamant_stance` | Castigator's Stance, Execution Order, Whistle, Cyber-Mastiff | Arbites Shock Maul, Exterminator Shotgun | "BUSTED - Havoc 40" by charname |

The Hive Scum, Skitarii and Sisters Novitiate templates (`broker_rage`, `broker_stimm`, `cryptic_discharge`,
`cryptic_chordclaw`, `dauntless_banner`, `dauntless_prayer`) cite their Games Lantern sources the same way.

`adamant_drone` (Nuncio-Aquila) is retired. A slot saved with that value loads `adamant_stance` through
`RETIRED_PROFILE_CHOICES` in `bot_profiles.lua`, but the mod settings menu shows the saved value as "Unavailable" until
you pick a profile again.

## Editing A Profile

1. Open `scripts/mods/BetterBots/bot_profile_templates.lua`.
2. Pick an entry under `M.DEFAULT_PROFILE_TEMPLATES`. Entries are keyed by their slot dropdown value (`veteran`,
   `zealot`, `zealot_chorus`, `psyker`, `psyker_dome`, `psyker_shriek`, `ogryn`, `ogryn_gunlugger`, `adamant_charge`,
   `adamant_stance`, `broker_rage`, `broker_stimm`, `cryptic_discharge`, `cryptic_chordclaw`, `dauntless_banner`,
   `dauntless_prayer`); `archetype` names the class. A new entry also needs an option in `BetterBots_data.lua` and a
   label in `BetterBots_localization.lua`.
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

## Player Adaptation

The settings under "Player Adaptation" let the templates scale with your own character. Level, gear and outfit
matching are on by default; skill mode is off.

| Setting | What changes |
| --- | --- |
| Match player level (`enable_adapt_player_level`, on) | The bot takes your character level, and its main talent tree is trimmed to your talent points. Off-path picks go first, then ordinary talents before the combat ability, blitz and aura, starting with the picks farthest from the start of the tree. Every kept talent stays connected. The Stimm Lab tree keeps its picks. |
| Match player gear (`enable_adapt_player_gear`, on) | Each bot weapon takes the power of your weapon in the same slot. Blessings and perks on each weapon and curio are cut to the number you have in that slot and lowered to your best rank there. If your slot is empty, the bot keeps the template's blessings and perks and the weapon uses the Bot weapon quality setting. With this off, Bot weapon quality sets the power of every bot weapon. |
| Match player outfit tier (`enable_adapt_player_outfit`, on) | Below level 11 the bot wears the class's starter outfit, from 11 to 24 a low-rarity class outfit, and from 25 the template's own cosmetics. The tier outfits are listed in `scripts/mods/BetterBots/outfit_tiers.lua`. |
| Adapt bot skill to player (`adapt_player_skill_mode`, off) | Changes reaction time and ability timing, and leaves the profile alone. See `docs/dev/architecture.md` (skill adaptation). It only scales the human-likeness timing profile, so it does nothing while that profile is off. |
| Track player skill (`enable_skill_tracking`, on) | Records a skill score for each real mission you play, whatever the skill mode, plus your aim, melee hit rate, dodges, blocks, toughness breaks and special clear time. `/bb_skill` (or the Skill dashboard keybind) shows it in game, and `/bb_skill_report` opens the full HTML report in your browser. It does not change the bots. |

Adaptation only applies to the BetterBots templates in `bot_profile_templates.lua`. A slot that keeps a Tertium or
other real character profile is left as it is. BetterBots reads your character once per mission, when the first bot
spawns, so a changed setting or a new loadout applies from the next mission. `make patch-check` validates the
templates as written; BetterBots derives the trimmed builds from them at runtime.

## Practical Limits

Human meta builds are not automatically good bot builds. Bots do not animation-cancel, aim, dodge, hold peril, or
use weapon specials like a human player. Prefer simple, durable picks: defensive auras, low-maintenance keystones,
weapons that work with vanilla bot ranged/melee behavior, and blessings that do not depend on precise human timing.

If a profile fails in-game, check `bb-log warnings` first. Profile resolution failures are logged there when
BetterBots can recover.

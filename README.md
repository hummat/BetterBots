# BetterBots

[![CI](https://github.com/hummat/BetterBots/actions/workflows/ci.yml/badge.svg)](https://github.com/hummat/BetterBots/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Nexus Mods](https://img.shields.io/badge/Nexus-BetterBots-orange)](https://www.nexusmods.com/warhammer40kdarktide/mods/745)

[Darktide](https://store.steampowered.com/app/1361210/)'s [Solo Play](https://www.nexusmods.com/warhammer40kdarktide/mods/176) bots never use their combat abilities, grenades or blitzes, because the game's code for that is switched off. BetterBots decides when each bot should use them and triggers them, based on the bot's talents, health, toughness and peril, the enemies around it and how the rest of the team is doing. A Zealot with Chorus, for example, pulls out the relic when a monster gets close, even while it is busy fighting something else.

The bots also use weapon specials, untie teammates who respawn tied up and hand you a crate when you call for health or ammo. BetterBots comes with 36 builds across all eight classes, each based on a published Games Lantern build, and you can add your own.

All of this applies only to missions you host through Solo Play. Public matches run their bots on Fatshark's servers, where no mod on your PC can change them. Solo Play pays no rewards; [FullSolo](https://www.nexusmods.com/warhammer40kdarktide/mods/1835) is a separate mod that adds them.

## Get it running

You need:

- Darktide with the [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19) and the [Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8), with mods switched on
- [Solo Play](https://www.nexusmods.com/warhammer40kdarktide/mods/176)
- optionally [Tertium 5](https://www.nexusmods.com/warhammer40kdarktide/mods/183) (26.10.12 or newer), for a fourth bot or your own characters as bots

Download `BetterBots.zip` from the [latest release](https://github.com/hummat/BetterBots/releases/latest) or from [Nexus](https://www.nexusmods.com/warhammer40kdarktide/mods/745).

1. Extract it into Darktide's `mods` folder.
2. Add `BetterBots` to `mods/mod_load_order.txt`, below `dmf`.
3. Re-patch mods from the game folder: `toggle_darktide_mods.bat` on Windows, `tools/dtkit-patch --patch bundle` on Linux. The mod loader ships only the Windows `dtkit-patch.exe`, so take the Linux binary from the [dtkit-patch releases](https://github.com/ManShanko/dtkit-patch/releases).
4. Start a Solo Play mission and look for `BetterBots loaded` in chat.

Darktide switches mods off with every game update, so re-patch after each one. BetterBots' entry in the mod options picks each bot's build and turns each behavior on or off.

## More

- [Nexus page](https://www.nexusmods.com/warhammer40kdarktide/mods/745): what the bots do, the settings and the known limits.
- [Custom bot profiles](docs/bot/custom-profiles.md): how to add your own builds.
- [Development guide](docs/dev/development.md): how BetterBots works and how it is tested.

BetterBots is a fan project and not affiliated with Fatshark. Its code is under the [MIT license](LICENSE).

<div align="center">

# Rogue Helper

**A rotation helper for rogues on WoW Forever: one icon for the next ability, a gold border on its button.**
It shows and highlights. The press stays yours.

[![Latest release](https://img.shields.io/github/v/release/boudou/roguehelper)](https://github.com/boudou/roguehelper/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/boudou/roguehelper/total)](https://github.com/boudou/roguehelper/releases)
[![Game: WoW Forever 1.60](https://img.shields.io/badge/game-WoW%20Forever%201.60-informational)](#install)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
<br>
[![CI](https://github.com/boudou/roguehelper/actions/workflows/ci.yml/badge.svg)](https://github.com/boudou/roguehelper/actions/workflows/ci.yml)
[![Release build](https://github.com/boudou/roguehelper/actions/workflows/release.yml/badge.svg)](https://github.com/boudou/roguehelper/actions/workflows/release.yml)
[![Last commit](https://img.shields.io/github/last-commit/boudou/roguehelper)](https://github.com/boudou/roguehelper/commits/main)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

[Download](https://github.com/boudou/roguehelper/releases/latest) · [Quick start](https://github.com/boudou/roguehelper/wiki#quick-start) · [Wiki](https://github.com/boudou/roguehelper/wiki) · [Commands](https://github.com/boudou/roguehelper/wiki/Commands) · [Troubleshooting](https://github.com/boudou/roguehelper/wiki/Troubleshooting) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md)

</div>

Rogue Helper shows the next ability to press as one icon and puts a gold border on that
ability's action button. It does not press anything: the game does not let an addon cast
spells.

- **Follows your talents.** The priority list is built from the active talents, so it
  follows a spec switch. Made for Subtlety with Death Mark first; Combat,
  Assassination and plain Hemorrhage have rules too.
- **Knows the fight.** Combo points, energy, the target's health, your cooldowns, and
  the time left on Garrote, Rupture and Slice and Dice. It learns how long your targets
  live and stops asking for bleeds and Death Mark on one that dies before they pay.
- **Your cooldowns stay yours.** Every cooldown is a tick of its own on the Rotation tab.
- **Macros, bars and keys.** It writes the `RH ...` macros that fit your spells, and can
  fill your action bars and set your keys when you ask. Both can be put back.
- **Poisons and stones.** Four small buttons, two for each weapon: a click puts the
  chosen poison or sharpening stone from your bags on that weapon, and the mouseover
  names what is on it now.
- **A finder.** A small window with the names you look for (a click targets one if it is
  near) and the boxes in your bags: one click picks the lock, the next opens the box.
- **An aggro gauge.** A small bar on enemy nameplates: how close you can walk before a
  mob notices you and, in a group, how near your threat is to pulling it. Works with
  the game's nameplates and with MF Nameplates.
- **Three looks.** The game's own, a flat modern one, and one that matches EllesmereUI.

**Thank you, WoWSims.** The rotation rules follow the rogue priority list of
[WoWSims Forever](https://github.com/wowsims/forever), the open simulator for this game
([try it in the browser](https://www.wowsims.com/forever/rogue/dps/)). Its authors worked
out how every ability and talent behaves and wrote it down where everyone can read it.
The helper is checked against a fight of each of the simulator's rogue presets. Where the
helper is right, it is their work; where it is wrong, it is ours.

## Install

1. Download `RogueHelper-<version>.zip` from the
   [latest release](https://github.com/boudou/roguehelper/releases/latest).
2. Close the game and unpack the zip into the game's addon folder, so that this file
   exists: `World of Warcraft\_forever_\Interface\AddOns\RogueHelper\RogueHelper.toc`
3. Start the game, log in on a rogue and type `/rh` (or click the minimap button).

Then press "Create / update all" on the Macros tab, and fight: press the button with the
gold border. The [quick start](https://github.com/boudou/roguehelper/wiki#quick-start) has the five steps;
[Installation](https://github.com/boudou/roguehelper/wiki/Installation) covers updating and removing.

## The wiki has the rest

| Page | What is in it |
| --- | --- |
| [The Rotation](https://github.com/boudou/roguehelper/wiki/The-Rotation) | The priority list, every setting of it, the rules for a target that will die soon, what the game lets an addon read. |
| [Macros](https://github.com/boudou/roguehelper/wiki/Macros) | The `RH ...` macros and what a macro cannot do. |
| [Bars and Keys](https://github.com/boudou/roguehelper/wiki/Bars-and-Keys) | The proposed buttons and keys, and how to put the old ones back. |
| [Poisons and Stones](https://github.com/boudou/roguehelper/wiki/Poisons-and-Stones) | The weapon buttons: choosing, reading a button, the mouseover. |
| [Aggro Gauge](https://github.com/boudou/roguehelper/wiki/Aggro-Gauge) | The bar on enemy nameplates: what its colours and numbers mean, and what it cannot know. |
| [Display and Looks](https://github.com/boudou/roguehelper/wiki/Display-and-Looks) | The icon, the fight clock, the three looks. |
| [Two Talent Sets](https://github.com/boudou/roguehelper/wiki/Two-Talent-Sets) | What a spec switch keeps and what it changes. |
| [Commands](https://github.com/boudou/roguehelper/wiki/Commands) | Every `/rh` command. |
| [Troubleshooting](https://github.com/boudou/roguehelper/wiki/Troubleshooting) | The icon is gone, a macro says "differs", free buttons fill up after a spec switch. |
| [Status](https://github.com/boudou/roguehelper/wiki/Status) | What is checked offline, against the simulator and in game, and what is not. |

## What it does not do

- It never casts, never chooses a spell for a key, and never uses an item by itself.
- It never deletes a macro and never changes one that is not named `RH ...`.
- It changes action buttons and keys only when you press a button of the "Bars and keys"
  tab, and never in combat.

## Status

Version 0.7.0. Played on Subtlety with Death Mark, alone and in a party, and for a few
fights on Combat swords; the other builds have rules from the simulator and guides but
have not been played with it. Offline, 110 tests run against a model of the game, and
every simulator preset is replayed through the helper's list. The numbers are on the
wiki's [Status](https://github.com/boudou/roguehelper/wiki/Status) page; what is still to be seen in game is in
[docs/TESTING.md](docs/TESTING.md), and a report of what you saw is welcome.

## Working on it

```
cd tools
npm install      # once
npm run all      # syntax check and 110 tests, one to two minutes
npm run sims     # every simulator log in logs/ against the helper's list
```

Node.js 22 or newer; there is no Lua interpreter to install.

- [CONTRIBUTING.md](CONTRIBUTING.md): how to set up, what a pull request needs.
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md): the rules of the game client, what each
  file does, the conventions of the code.
- [docs/REFERENCES.md](docs/REFERENCES.md): the research behind the rotation rules, its
  sources, and what the game showed.
- [CHANGELOG.md](CHANGELOG.md): what changed in each version.

## License

[MIT](LICENSE).

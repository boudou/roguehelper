# Changelog

Notable changes to Rogue Helper. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.8.0] - 2026-12-23

There is a new file: **close the game and start it again**.

### Added

- The finder, a small window with a line for each thing you look for.
  - **Targets.** Add a name with `/rh target <name>`, with the "+" on the window (your current target) or on the new "Finder" tab, up to ten. A click on the line targets that name if it is near, puts the star over it, and the line says "found", "dead" or "not here". The line turns green by itself when the nameplate of one comes on screen.
  - **Boxes.** A locked box in your bags, or anything else there that opens, brings a line of its own. For a locked one the first click picks the lock and the next click opens it. The box lines are gone while a vendor, a bank, a mailbox, a trade or the auction house is open, because there a click on an item does something else.
  - A right click takes a line away; boxes hidden that way come back with "Show hidden boxes" on the tab. The window is gone while it has nothing to show. In a fight the target lines work, and boxes and changes to the list wait for its end.
- `/rh finder [on|off]`, `/rh target [name]`, `/rh target remove <name>`, `/rh target clear`. `/rh reset` keeps the names.
- `/rh status` and `/rprobe` say what the finder sees.

## [0.7.2] - 2026-12-09

Released as `v0.7.2`, the first release since 0.6.6: it holds 0.6.7 to 0.7.1 too, which
had no release of their own. Coming from 0.6.6 or older there is a new file: **close the
game and start it again**. From 0.7.0 or 0.7.1 a `/reload` is enough.

### Changed

- A weapon button no longer writes a red "none" when its part is not on the weapon. The picture loses its colour and a thin red bar lies along its top, where the time is when something is on. The mouseover still says in words what is missing.
- A button whose kind the bags do not hold shows that kind's picture in grey, not a question mark. The red 0 stays.

## [0.7.1] - 2026-12-09

`/reload` is enough.

### Added

- The aggro gauge stays in stealth. There the number is the much shorter distance at which a mob that looks your way notices you: about 7.5 yards for a mob of your level, a yard more or less for each level of difference, 0.6 yards less for each point in Master of Deception, 1 to 30. It is the old game's rule from memory, a guess for this game, and the gauge cannot tell where a mob looks: behind it you can go closer. The Aggro tab has a tick for it ("In stealth too", on at first) and a correction of its own ("In stealth they notice me").
- `/rh status` and the Aggro tab say why nameplates have no gauge: `No gauge: 3 x it is a player, 1 x it fights and you are alone: it is on you`.
- The weapon buttons in two rows: the tick "Stones under the poisons" on the Poisons tab puts each stone button under its weapon's poison button, not to the right. In a row stays the first choice, and the poison buttons do not move either way.
- `/rprobe` records what the gauge decides for the target, and why when it shows none.

### Changed

- An answer the game hides no longer takes the gauge away. A hidden level counts as your own and the number gets a "?"; a mob the game will not call an enemy but lets you attack counts as one; when the game hides whether a mob fights, the gauge shows the threat in a group and the distance otherwise.
- The number on the gauge is in whole yards.

## [0.7.0] - 2026-12-09

There is a new file: **close the game and start it again**, a `/reload` is not enough.

### Added

- An aggro gauge on the nameplates of enemies: one small bar with a number, beside the health bar. Before a mob fights, the number is the distance in yards at which it notices you, and the bar is green while you are surely farther away, yellow when you are close or it cannot be told, red when you are inside. In a group the bar fills with your threat once the mob fights, and the number is the percent: at 100 the mob turns to you. The idea is that of the [Aggro Gauge](https://www.curseforge.com/wow/addons/aggro-gauge) addon; this one is smaller and shares no code with it.
- It sits beside the health bar of MF Nameplates when that addon draws the nameplate, beside the game's own otherwise. It is a frame of its own and changes nothing of either.
- A new tab "Aggro" (`/rh aggro`): the gauge on or off, each of its two halves on or off, the number on or off, left or right of the health bar, and a correction in yards for when mobs notice you sooner or later than the number says. `/rh aggro on` and `/rh aggro off` switch it without the window. `/rh status` has a line for it.
- What the game does not tell, and what the gauge does about it: the distance at which a mob notices is the game's old rule (20 yards at your level, one more or less for each level of difference, 5 to 45), a guess for this game; the distance to a mob is known only in steps, from "is this spell or item in reach"; in stealth, on mobs that do not attack by themselves and on players there is no gauge; alone, a mob that fights has none.
- `/rprobe` records what the gauge reads about the target.

## [0.6.10] - 2026-12-09

`/reload` is enough.

### Changed

- `RH Riposte` is no longer marked "(experimental)" on the Macros tab: it was reported
  working in game. No macro is marked experimental now.

## [0.6.9] - 2026-12-09

`/reload` is enough.

### Added

- Four weapon buttons instead of two: each weapon has a second button for its stone, to the right of the two that were there. On this game a weapon carries a poison and a stone together, and one picture could show only one of them. The first button of a hand shows the poison (time, charges, how many you carry), the stone button the stone. The first two buttons stay where you put them.
- "Show sharpening stones" on the Poisons tab switches the two stone buttons on or off (on at first). The tab has a column "stone" for each hand: nothing, a sharpening stone or a weightstone.
- The mouseover of a weapon button names what is on the weapon: "On the weapon now: Instant Poison V, 29m left, 150 charges" and "On the weapon now: Sharpened +6, 29m left", and "No stone on the weapon now" or "No poison on the weapon now" when one you chose is missing.

### Changed

- What is on a weapon is read from the weapon's tooltip as well as from the game's call. The call tells one thing on a weapon, and with a poison and a stone on it that is the poison; the tooltip names both. Seen in a click log: a click applies, and Shift + click too.
- A red "none" on a button now means that the button's own part, the poison or the stone, is not on the weapon.
- The README is short: what the addon is, how to install it, and where to read on. The details are on the wiki, which has a new Status page.

## [0.6.8] - 2026-12-08

`/reload` is enough.

### Added

- A tick on the "Bars and keys" tab for the game's own setting that fills free buttons: "The game puts new spells on free buttons". Untick it and a switch to the other talents no longer puts their spells on the buttons you emptied. It is the game's setting (`AutoPushSpellToActionBar`), the same one `/console AutoPushSpellToActionBar 0` switches: the tick shows what the game says, and the addon changes it only at that click, never in combat and never by itself.

### Changed

- The line after a spec switch and `/rh status` point to that tick first, then to the command.
- The settings window is a little taller, to make room for the new line.

## [0.6.7] - 2026-12-08

`/reload` is enough.

### Added

- The addon says when the game itself fills free action buttons. The game puts a spell that becomes known on the first free button (its setting `AutoPushSpellToActionBar`, on by default), and a switch to the other talents makes their spells known again. After a spec switch a second line in chat counts those spells, names their action slots and gives the command that stops the game doing it: `/console AutoPushSpellToActionBar 0`. `/rh check` and `/rh status` tell whether the setting is on. The addon only tells: it does not change the setting and takes nothing off a button.

## [0.6.6] - 2026-12-08

Every build was checked against a fight of the WoWSims Forever simulator, one for each of its rogue presets. `/reload` is enough.

### Added

- "Premeditation ... also in a fight" on the Rotation tab, off until ticked: at 3 or fewer combo points, below Shank. The simulator casts it there; in the game it has not been tried.
- Hemorrhage at 5 combo points with 75 or more energy when the finisher is not ready, on every build that builds with Hemorrhage. Before, the helper said "wait" and the energy ran over.
- `npm run sims` in `tools/`: every simulator log in `logs/` is replayed through the helper's list, with the defaults and with every optional cooldown ticked. `node sim-replay.js <log> -v` shows one fight press by press.
- Seven simulator logs in `logs/`, one for each preset of the simulator's rogue page.
- A thank-you to the authors of WoWSims Forever on the README.

### Changed

- Slice and Dice on a Death Mark build is on when the talent Improved Slice and Dice is taken, and off without it, as in the simulator's list. It can be ticked or unticked on the Rotation tab either way.
- Preparation (still off until ticked): at 75 or less energy (was 85), when Shank is spent too, on a Death Mark build only with Rupture on the target, and a Vanish that is ready no longer holds it back.
- Combat spends from 3 combo points in a target's last seconds, like the other builds (was 2).
- The README shows the latest release, the download count and the state of the builds, and links to the wiki.

### Fixed

- The replay of a simulator log read the character from one fixed Combat build. It now takes the talents and weapons of the preset the log was made with, and no longer counts a cooldown that ends at the instant of a press as still running.

## [0.6.5] - 2026-12-08

The first version in this repository. Everything before it was built in December 2026 and is summed up under "Earlier versions".

### Added

- The settings window takes the look chosen on the Display tab: flat and dark in "Modern", with the EllesmereUI addon's font and accent colour in "Like EllesmereUI". "Classic" is the window as the game draws it.
- `/rh look`, `/rh look classic`, `/rh look modern` and `/rh look ellesmere` choose the look without the settings window.
- A fault while drawing a look is said once in chat, shown by `/rh status`, and leaves the window usable.

## Earlier versions

### 0.6.4

- The Modern and EllesmereUI looks are plainly different from Classic: a light or accent-coloured line inside a dark rim, bigger text, lines a whole number of screen pixels wide.
- The status line `look:` on the Display tab and in `/rh status`.

### 0.6.3

- A choice of look for the icon and the weapon buttons: Classic, Modern, Like EllesmereUI.
- The mouseover of a weapon button names what you carry that no click of that hand uses.
- The bags are counted on more occasions.

### 0.6.2

- A mouseover on each weapon button: the three clicks with their choice and count, then what is on the weapon. A red "!" when a click is set to something the bags lack.
- The probe logs every click on a weapon button.

### 0.6.1

- The icon and the weapon buttons start in the middle of the screen; `/rh middle` puts them back there.
- Each weapon button has a choice for a click, Shift + click and Ctrl + click, so a poison and a stone can go on one weapon.

### 0.6.0

- Two buttons, one for each weapon hand, that put the chosen poison or sharpening stone from the bags on that weapon at your click; the Poisons tab and `/rh poisons`.
- A switch for the rules by the time a target has left, and a fight clock under the icon.
- The Macros tab no longer says "differs" for a macro the game gave back with a line end after its last line.

### 0.5.2

- In a target's last seconds Shank comes before Eviscerate, as in the simulator.
- `tools/sim-replay.js` replays a log exported from the simulator through the helper's list.

### 0.5.1

- A timer for Garrote, Rupture, Expose Armor or the Ghostly Strike buff is dropped when the combo points show that the strike missed.
- A target that goes away in a fight counts as a kill, so fights in a party are learned.

### 0.5.0

- An old `RH ...` macro with the wanted text is renamed, not made again.
- One line in chat after a spec switch, `/rh check`, and the same line in the minimap tooltip.
- "Mine" on a line of the Bars and keys tab keeps what that button holds.
- The ticks of the Bars and keys tab are kept for each talent set; settings that mean the same on every build are stored once.

### 0.4.1

- A macro whose text depends on the talents carries the difference in its name (`RH Hemorrhage`, `RH Sinister`, `RH Garrote+`), so one spec no longer rewrites the other's macro.

### 0.4.0

- Rules for a target that will die soon: no bleeds and no Death Mark when they cannot pay, Eviscerate from fewer points. The length of a fight is learned per group size and kind of target; `/rh fights`.
- Blade Flurry and Adrenaline Rush are out of the rotation unless ticked.

### 0.3.0

- The "Bars and keys" tab: a proposal for action buttons and keys, applied at a press, with a record to put the old state back.

### 0.1.0 to 0.2.x

- One icon for the next ability and a gold border on its action button, from the active talents, combo points, energy and target health, also where the game hides those values in combat.
- The settings window with a minimap button, the macro writer, `/rprobe`.
- `RH Ghostly` as a cast sequence; Preparation as its own setting.

[Unreleased]: https://github.com/boudou/roguehelper/compare/v0.7.2...HEAD
[0.8.0]: https://github.com/boudou/roguehelper/compare/v0.7.2...main
[0.7.2]: https://github.com/boudou/roguehelper/compare/v0.6.6...v0.7.2
[0.7.1]: https://github.com/boudou/roguehelper/commit/2d3f22810eaad53f7288c535857f367b581b4c8a
[0.7.0]: https://github.com/boudou/roguehelper/commit/a605cbeb368724d944d64682d52f6faa523fc278
[0.6.10]: https://github.com/boudou/roguehelper/commit/03352cd5b3fd9604251b2d64e96c0c2725805620
[0.6.9]: https://github.com/boudou/roguehelper/commit/343fc3ca64e92936d27679e96f07f073ece6dba7
[0.6.8]: https://github.com/boudou/roguehelper/commit/b7574e193250d62542f14adfadd7c3ebcae06ebb
[0.6.7]: https://github.com/boudou/roguehelper/commit/aed32d5a1c55d6ee77c46d71610083396076dd4b
[0.6.6]: https://github.com/boudou/roguehelper/compare/v0.6.5...v0.6.6
[0.6.5]: https://github.com/boudou/roguehelper/releases/tag/v0.6.5

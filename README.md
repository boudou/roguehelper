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

[Download](https://github.com/boudou/roguehelper/releases/latest) · [Quick start](https://github.com/boudou/roguehelper/wiki#quick-start) · [Wiki](https://github.com/boudou/roguehelper/wiki) · [Commands](#commands) · [Troubleshooting](https://github.com/boudou/roguehelper/wiki/Troubleshooting) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md)

</div>

A rotation helper for rogues on **WoW Forever**. It shows the next ability to press and
puts a gold border on that ability's action button. It does not press anything: the game
does not let an addon cast spells.

- The rotation is built from your **active talents**, so it follows dual spec.
- The suggestion uses your combo points, energy, the target's health, your cooldowns, and
  the time left on Garrote, Rupture and Slice and Dice.
- It learns how long your targets live, and stops suggesting bleeds and Death Mark on a
  target that will die before they pay.
- A settings window (minimap button, or `/rh`) changes the rotation, writes macros, and can
  fill your action bars and set your keys when you ask it to.
- Two buttons, one for each weapon: a click puts the chosen poison or sharpening stone from
  your bags on that weapon.

Version 0.6.8. Made for Subtlety with Death Mark first. Combat swords has been played for a
few fights; Assassination, Combat daggers and plain Hemorrhage have rules too but have not
been played with it.

**Thank you, WoWSims.** The rotation rules follow the rogue priority list of
[WoWSims Forever](https://github.com/wowsims/forever), the open simulator for this game
([try it in the browser](https://www.wowsims.com/forever/rogue/dps/)). Its authors worked
out how every ability and talent behaves and wrote it down where everyone can read it.
The helper is checked against a fight of each of the simulator's rogue presets
(see [Status](#status)). Where the helper is right, it is their work; where it is wrong,
it is ours.

## Install

Download `RogueHelper-<version>.zip` from the
[latest release](https://github.com/boudou/roguehelper/releases/latest), close the game and
unpack the zip into the game's addon folder, so that `RogueHelper.toc` ends up here:

```
World of Warcraft\_forever_\Interface\AddOns\RogueHelper\RogueHelper.toc
```

Start the game, log in on a rogue and type `/rh`. The
[wiki](https://github.com/boudou/roguehelper/wiki) has a quick start, a page for each tab
of the settings and a page for when something does not work.

To work on the addon, let the game run the files of your clone through a junction instead
of a copy (Windows, in a command prompt started as administrator):

```
mklink /J "<game folder>\_forever_\Interface\AddOns\RogueHelper" "<this repository>\RogueHelper"
```

After a change to a `.lua` file type `/reload` in game. After a new file or a change to
the `.toc` file restart the game.

## Commands

| Command | What it does |
| --- | --- |
| `/rh` | Opens the settings (Rotation, Display, Macros, Bars and keys, Poisons). The minimap button does the same. |
| `/rh poisons` | Opens the Poisons tab. |
| `/rh macros` | Opens the Macros tab. |
| `/rh bars`, `/rh keys` | Opens the Bars and keys tab. |
| `/rh list` | Prints the current priority list to chat. |
| `/rh status` | Prints the build it found and what it can read. |
| `/rh check` | Prints the active build and what its macros, bars and keys lack, then whether the game's own setting that fills free buttons is on. |
| `/rh fights` | Prints how long your targets live, as far as it has learned. `/rh fights clear` forgets it. |
| `/rh lock`, `/rh unlock` | Fixes the icon in place, or lets you drag it. |
| `/rh middle` | Puts the icon and the two weapon buttons back in the middle of the screen, for when one is lost under another addon's frame. |
| `/rh look` | Says which look is drawn. `/rh look classic`, `/rh look modern` and `/rh look ellesmere` choose one without the settings window. |
| `/rh on`, `/rh off` | Shows or hides the helper. |
| `/rh reset` | Puts every setting back. Keeps the learned fight lengths and the record of your old bars. |
| `/rprobe` | Records what the game lets an addon read. See "Testing in game". |

## The Death Mark rotation it shows

First rule that fits wins. This is what `/rh list` prints with the default settings:

1. **Premeditation** - in stealth, at 3 or fewer combo points.
2. **Garrote** - from stealth.
3. **Garrote** - under the Ghostly Strike buff, when it is not on the target, under 5 points.
4. **Shank** - whenever ready at 80 or less energy, at 3 or fewer points.
5. **Eviscerate** - the target's last 7 seconds (under 28% health): at 3+ points.
6. **Death Mark** - whenever ready at 4+ points.
7. **Eviscerate** - instead of Rupture in the target's last 10 seconds (under 40% health):
   at 4+ points.
8. **Rupture** - when it is not on the target, at 4+ points.
9. **Ghostly Strike** - under 5 points, when Garrote has 4 seconds or less left.
10. **Hemorrhage** - under 5 points; saved up when Garrote is about to need Ghostly Strike.
11. A "wait" rule: hold energy when Ghostly Strike is next.
12. **Hemorrhage** - at 5 points with nothing else ready and 75 or more energy, so the
    energy does not run over.
13. A "wait" rule: wait for Death Mark at 5 points with nothing else ready.

With the talent Improved Slice and Dice there is one more rule, between 8 and 9:
**Slice and Dice** when it is not up, from 1 point. Without the talent it is off on this
build (the simulator does the same) and can be ticked.

Every number here is a setting on the Rotation tab. Three rules are off until you tick
them, because when to spend a cooldown is your call:
**Preparation** (when Ghostly Strike, Premeditation, Shank and the other cooldowns it
resets are all spent, Rupture is on the target, and energy is at 75 or less; it sits
between rules 4 and 5), **Vanish to Garrote again**, and **Premeditation also in a
fight** (at 3 or fewer points, between rules 5 and 6; the simulator does it, in the game
it has not been tried yet).

### A target that will die soon

Death Mark pays out 6 seconds after the cast and nothing if the target dies first. A
bleed needs about 10 seconds to beat an Eviscerate. So near the end of a fight the list
changes:

- **The last 10 seconds:** no Garrote out of stealth, no Ghostly Strike for it, no Rupture.
  Eviscerate takes Rupture's place. Death Mark is still cast: it has time to pay out.
- **The last 7 seconds:** no Death Mark. Eviscerate from 3 points.

The game hides the target's health from addons in combat and never says how long a target
will live. The helper can only ask "is the health under X percent", so it turns seconds
into percent: a target at full health is taken to last as long as targets of its kind
usually do. With a 25 second fight, 7 seconds is 28% and 10 seconds is 40%; those are the
percents in the list above.

- The length is learned from your kills, separately for alone, party and raid, and for
  normal, elite and boss targets. Until the first kill it is a guess (alone: 25, 60 and 120
  seconds). `/rh fights` shows the numbers, `/rh status` the one in use.
- In a party or raid, mobs die fast, so the percents go up. When a whole fight is shorter
  than 10 seconds the list says "always on this kind of target" and never asks for a bleed.
- A target that lives longer than expected pushes the percents down while you fight it.
- "Fight length" on the Rotation tab sets the length yourself (0 = learned). "No bleeds in
  the last" and "Finish in the last" are the 10 and the 7; 0 switches a rule off.
- It assumes the health falls evenly. A target your group had already hurt before your
  first attack counts as a short fight, so in a group the learned numbers lean short.

The same idea on the other builds: Combat stops Slice and Dice in the last 9 seconds and
spends from 3 points in the last 6; Assassination stops Slice and Dice in the last 14.

**The switch.** "Rules by the time the target has left" on the Rotation tab (a blue line:
it counts for every build) switches all of this on or off. Off, the list is the same from
the first second to the last and the rows about seconds are gone.

**The health before the fight.** The game does not give it. The target's health, its
maximum and the percent are hidden from addons also out of combat, as soon as the target
is alive. What is readable before the fight is the level, the kind
(normal, elite, boss) and whether you are in a group. So the percents are fixed when you
select the target, from how long targets of that kind lived so far, and the game itself
compares the hidden health with them.

**The fight clock.** "Fight clock under the icon" on the Display tab (off at first) shows
the addon's own numbers: `~13s` before the first attack (what it expects), then
`8 / 13s` (seconds fought / seconds expected).

**The look.** "Look" on the Display tab chooses how the icon, its texts, the two weapon
buttons and (since 0.6.5) the settings window itself are drawn:

- Classic (at first): the game's own fonts, no edge, and the settings window as the game
  draws it (stone panel, red buttons).
- Modern: a dark rim with a light line inside it around the pictures, and bigger text
  with an outline. The settings window is a flat dark panel with flat grey buttons and
  square check boxes; gold marks the open tab, the headings and the ticks.
- Like EllesmereUI: the modern look with the font and the outline chosen in the
  EllesmereUI addon, and its accent colour as the line inside the rim and on the fight
  clock. The settings window is the flat one in that addon's font, with its accent
  colour in place of the gold. They are asked again at every change of a setting. When
  that addon is not loaded it is the modern look, and the tab says so.

The lines are a whole number of screen pixels wide, so they stay sharp at any UI scale.
The status text at the bottom of the Display tab (and `/rh status`) has a line `look:`
with the font and the outline in use; it says so when the game refused the font.
The texts of the settings window keep the game's sizes and get no outline, so no line
of a tab grows longer. The gold border on the action buttons and the minimap button stay
as they are. If a look ever draws the window wrong, `/rh look classic` puts the game's
own back without the window; a fault is said once in chat and the window still opens.

### Blade Flurry and Adrenaline Rush

The helper does not ask for them: when to use them is your call (more than one target, a
burst). Tick "Blade Flurry" or "Adrenaline Rush" on the Rotation tab to have them in the
list. Their buttons are still in the Bars and keys proposal. Cold Blood before Eviscerate
has its own tick and is on. Every cooldown has a tick of its own: Blade Flurry,
Adrenaline Rush, Vanish, Preparation, Cold Blood, Premeditation.

## Macros

The Macros tab lists macros that fit your spells. "Create" writes one; "Pick up" puts it on
the cursor so you can drop it on a bar. Only macros named `RH ...` are ever written.

| Macro | What it does | State |
| --- | --- | --- |
| `RH Hemorrhage`, `RH Sinister`, `RH Backstab`, `RH Mutilate` | Starts auto-attack and casts the builder. One macro for each builder, named after it. | Plain |
| `RH Garrote`, `RH Cheap Shot`, `RH Ambush` | The opener; can cast Pick Pocket first. | Plain |
| `RH Garrote+`, `RH Cheap Shot+`, `RH Ambush+` | The same opener with Premeditation first (only with the talent and the option ticked). | Plain |
| `RH Ghostly Ctrl` | Ghostly Strike; hold Ctrl for Garrote. | Plain |
| `RH Ghostly` | Ghostly Strike on the first press, Garrote on the second. | Works in game |
| `RH Riposte` | Riposte when a parry allows it, otherwise the builder. | Experimental |
| `RH Cold Blood` | Cold Blood and Eviscerate in one press. | Plain |
| `RH Stealth`, `RH Vanish`, `RH Kick` | Small quality-of-life versions. | Plain |

The tab says "differs" when a macro in the game holds another text than the list wants.
Line ends and spaces at the end do not count: the game may give a text back with a line
end after the last line (fixed in 0.6.0; before, every macro could look different after a
login). If a macro still says "differs" without a reason, type `/rprobe` and `/reload`:
the probe writes down the exact place.

A macro cannot pick an ability by combo points, energy or cooldown. That is why the helper
shows the next ability and you press its button. "Ghostly Strike when ready, otherwise
Hemorrhage" on two `/cast` lines was tried in game and does nothing while Ghostly Strike is
on cooldown, so the addon no longer offers it.

### Two talent sets (dual spec)

The game keeps macros for the character, not for a talent set: both of your specs see the
same macros. Action bars are different, each talent set has its own. So:

- A macro whose text depends on the talents has its own name for each case
  (`RH Hemorrhage` for Subtlety, `RH Sinister` for Combat). Up to 0.4.0 both used one
  macro, `RH Builder`, and each spec rewrote it for the other.
- The Macros tab lists what the active talents use. A line under the list names the other
  `RH ...` macros in the game (for your other spec, or from an older version). They are
  left as they are.
- After a spec switch the addon says one line in chat, for example
  `Combat - Sinister Strike: 1 macro missing, 2 buttons differ - /rh bars`. It only tells;
  it changes nothing. In a fight the line waits for the end of the fight. The same line is
  in the tooltip of the minimap button (green when all is as proposed), and `/rh check`
  prints it.
- **Free buttons that fill up after a spec switch are the game's work, not the addon's.**
  The game puts every spell that becomes known on the first free button, and a spec
  switch makes the talents' spells known again. The addon says so in a second line
  (`the game, not this addon, put 4 spells on free buttons ...`). To stop the game doing
  it, untick "The game puts new spells on free buttons" at the bottom of the "Bars and
  keys" tab (`/rh bars`), or type `/console AutoPushSpellToActionBar 0`; both switch the
  same setting of the game. A spell learned at a trainer then no longer lands on a bar by
  itself: drag it from the spellbook. `/rh status` tells whether the setting is on.
- Press "Fill the bars" once on each spec: it creates the macros that are missing and puts
  them on that spec's bars. Nothing of the other spec changes.
- An old macro is renamed, not made again: when an `RH ...` macro that the active talents
  do not use holds exactly the text of a missing one (`RH Builder` with the Hemorrhage
  text, say), "Create", "Create / update all" and "Fill the bars" give it the new name. The
  game should keep a renamed macro on its button; that is not yet seen on this client. A
  macro with another text, or one not named `RH ...`, is never renamed.
- Rotation settings come in two kinds. The white lines of the Rotation tab belong to the
  build shown: a tick changed on Subtlety does not show on Combat. The blue lines are the
  same on every build and are stored once: Premeditation, Ghostly Strike for Garrote,
  Shank, Riposte, Expose Armor, Vanish, Preparation, Blade Flurry, Adrenaline Rush, Cold
  Blood, "Fight length" and "No bleeds in the last". "Defaults for this build" resets the
  white lines, "Shared defaults" the blue ones.
- The icon, the minimap button and the macro options are the same for both specs. The
  ticks of the Bars and keys tab belong to the talent set, as the bars do.
- The addon never deletes a macro. `RH Ghostly Hemo` is no longer used, and neither is an
  `RH Builder` whose text is not the active builder's: remove them yourself in the game's
  macro window (`/macro`) when you like.

## Bars and keys

The "Bars and keys" tab (`/rh bars`) proposes what goes on each action button and which key
presses it, from the spells your character knows. Each line also shows what is on that
button now and what that key does now.

- **Fill the bars** creates the `RH ...` macros the list needs and puts every ticked line
  on its button. **Set the keys** gives every ticked line its key and saves the bindings.
- Nothing changes until you press one of those two buttons, and never in combat.
- Untick a line to leave that button and its key alone. The ticks are kept for each talent
  set on its own.
- Tick **Mine** on a line to keep what that button holds now, for the active talents. It
  becomes the plan for the line ("yours: ..."): "Fill the bars" does not replace it, the
  key of the line still goes to it, and it is brought back if it leaves the button. The
  gold border follows it when it is a macro that casts the next ability. An empty button
  cannot be marked; untick the line instead.
- **Put the bars back** and **Put the keys back** restore what was there before the addon
  first changed it. The record is saved per character and per talent group, and
  `/rh reset` does not clear it.
- What a button held leaves the bar; no macro is deleted. A button holding something the
  addon could not put back (a mount, an equipment set) is left as it is.
- **The game puts new spells on free buttons** is a setting of the game itself, shown here
  so that you can find it. Ticked (the game's default), every spell that becomes known
  lands on the first free button, and a spec switch makes the talents' spells known
  again: buttons you emptied fill up. Untick it and they stay free. The addon changes
  that setting only when you click the tick.

The proposal for Subtlety with Death Mark. It keeps the places already in use: Hemorrhage,
Shank, Eviscerate and Death Mark on 1 to 4, Slice and Dice on Q, `RH Ghostly` on E.

| Key | Button | In combat | In stealth (the main bar swaps) |
| --- | --- | --- | --- |
| 1 | main 1 | `RH Hemorrhage` | `RH Garrote` |
| 2 | main 2 | Shank | Cheap Shot |
| 3 | main 3 | Eviscerate | Sap |
| 4 | main 4 | Death Mark | Premeditation |
| 5 | main 5 | Rupture | Pick Pocket |
| 6 | main 6 | Expose Armor | |
| Q | second 1 | Slice and Dice | same |
| E | second 2 | `RH Ghostly` | same |
| R | second 3 | `RH Kick` | same |
| F | second 4 | Gouge | same |
| Shift+Q | second 5 | Kidney Shot | same |
| Shift+E | second 6 | Garrote alone, for when `RH Ghostly` waits on its second step | same |
| Shift+F | second 7 | Blind | same |
| V | second 8 | `RH Vanish` | same |
| Shift+V | second 9 | Preparation | same |
| Z | second 10 | Feint | same |
| G | second 11 | Sprint | same |
| Shift+G | second 12 | Evasion | same |

"second" is the game's bottom left bar. On other builds the main bar goes on with Riposte,
Blade Flurry, Adrenaline Rush and Cold Blood, and the opener in stealth follows the
rotation. Ambush is only offered with a dagger in the main hand. An ability the character
does not know is left out, and its button and key stay untouched. The Stealth key is never
touched. R, F, V and G do something else in the game by default; the last column of the tab
shows what each key would stop doing.

## Poisons and sharpening stones

Two small buttons in the middle of the screen, just under the icon, the left for the main
hand, the right for the off hand. Both start in the middle because no other addon puts a
frame there; drag them where you want them.
A click puts the chosen thing on that weapon, the way the Easy Poisons
addon does it: the button uses the item and then the weapon. The click is yours; the addon
only prepares the button.

- The Poisons tab (`/rh poisons`) chooses for each hand: nothing, Instant, Deadly, Wound,
  Crippling, Mind-numbing or Anesthetic Poison, a sharpening stone or a weightstone. At
  first: Instant on the main hand, Deadly on the off hand.
- Each button has three clicks with a choice of its own: a plain click, Shift + click and
  Ctrl + click (three columns for each hand on the tab). On this game a weapon can carry a
  poison and a stone together: put the poison on the click and the stone on Ctrl, for
  example, or Instant on the click and Deadly on Shift. A click with nothing chosen does
  nothing. The picture on the button is of the plain click.
- The highest rank in your bags is taken. The tab shows what it found for each kind.
- On a button: the time left on the weapon (top; yellow under five minutes, a red "none"
  when nothing is on it), the charges (bottom left) and how many you carry (bottom right).
  A red "!" on the left means one of the three clicks is set to something the bags do
  not hold.
- Hold the mouse over a button to recall its settings: one line for each click (click,
  Shift + click, Ctrl + click) with what it is set to and how many you carry, in red when
  the bags hold none, then what is on the weapon now. A yellow line names what you
  carry that no click of that hand uses ("In the bags, on no click of this hand: Instant
  Poison (5)"): a poison you just made changes nothing on a button until a click is set
  to it on the Poisons tab.
- The bags are counted again when the game says they changed, and also each time you
  hold the mouse over a button or open the Poisons tab.
- "Replace what is on the weapon without asking" is on, as in Easy Poisons. The button then
  also presses "Yes" on the question that is open at that moment, whatever it asks.
  Untick it to answer the game's question yourself.
- Untick "Lock the buttons" to drag them by the strip above them. The size is on the tab.
- In combat the game does not let an addon change, move, show or hide such a button. A
  change made in a fight is done when the fight is over; the tab says so.
- A sharpening stone is for swords, daggers and axes, a weightstone for maces and fist
  weapons. The addon does not check that: the game refuses a wrong one.
- With both addons on there are two sets of buttons. Switch Easy Poisons off in the game's
  addon list if you want one.

Seen in game: the two buttons appear, they can be dragged and keep their place, the
choices of the three clicks are stored, and the count of what you carry is right. Not
recorded in a log yet: a click that applies, the time and the charges, the clicks with a
key held, and what the button shows when a poison and a stone are on one weapon (the
game tells an addon about one thing on a weapon). The probe writes down every click on a
weapon button (see "Testing in game"). The stones are found by their English name
("Sharpening Stone", "Weightstone") or by an item number.

## Testing in game

1. Log in on the rogue. Type `/rh status`. It should name your build.
2. Out of combat type `/rprobe`. Go into stealth and type `/rprobe` again.
3. Fight one mob for 20 seconds or more. The probe takes a sample by itself 3 seconds in.
   It also logs every action button you press in a fight or in stealth, and every cast,
   so the log shows what each macro press did.
4. Type `/reload`. Only then does the game write the results to disk.
5. The results are in
   `...\_forever_\WTF\Account\<account>\SavedVariables\RogueHelper.lua`.

Worth noting while you fight: is the icon right, does the gold border sit on the right
button, does any red error text appear.

What has not been seen in game yet is listed, version by version, in
[docs/TESTING.md](docs/TESTING.md).

## Working on it

```
cd tools
npm install      # once
npm run all      # syntax check and 89 tests, one to two minutes
npm run sims     # every simulator log in logs/ against the helper's list
```

There is no Lua interpreter to install: the checks run in Node.js (22 or newer).

- [CONTRIBUTING.md](CONTRIBUTING.md): how to set up, what a pull request needs.
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md): the rules of the game client, what each
  file does, the conventions of the code.
- [docs/REFERENCES.md](docs/REFERENCES.md): the research behind the rotation rules, its
  sources, and what the game showed.
- [docs/TESTING.md](docs/TESTING.md): what is still to be seen in game.
- [CHANGELOG.md](CHANGELOG.md): what changed in each version.
- [The wiki](https://github.com/boudou/roguehelper/wiki): the pages for players. Its
  rotation list, macro table and bars table are copies of the ones here; change both.

## Status

- **Checked offline:** every file parses, and 89 tests pass against a model of the game.
  They cover the rotation for six builds, hidden ("secret") values, the timers, the fight
  lengths, the borders, the macros, the settings window, filling and restoring bars and
  keys, and the poison buttons.
- **Seen in game** (December 2026, Subtlety with Death Mark, alone and in a party; a few
  fights on Combat swords):
  - The addon loads, and the game's answers match the design. Energy and target health
    are hidden from addons in combat, combo points are not, and buffs and debuffs cannot
    be read at all, so the bleed timers run from your casts.
  - In stealth the main bar swaps to its own set of buttons, and the gold border follows.
  - The `RH Ghostly` cast sequence: the first press casts Ghostly Strike, the next
    Garrote.
  - "Fill the bars" and "Set the keys" on both talent sets; each talent set has its own
    bars.
  - `RH Riposte` casts the builder when there is no Riposte to cast.
  - The game adds a line end after the last line of every macro; the Macros tab does not
    count that as a difference.
  - The weapon buttons appear, keep their place and their choices, and count the bags.
  - The settings window takes the Modern and EllesmereUI looks.
- **Checked against the simulator:** one fight of three minutes for each preset of the
  [WoWSims Forever](https://www.wowsims.com/forever/rogue/dps/) rogue page is in `logs/`.
  `npm run sims` in `tools/` gives every press of a log to the helper's list and counts
  where the first rule that fits is the same ability. The second column has every
  optional cooldown ticked (Blade Flurry, Adrenaline Rush, Vanish, Preparation,
  Premeditation in a fight):

  | Simulator preset | Helper's build | Defaults | Cooldowns ticked |
  | --- | --- | --- | --- |
  | Subtlety Death Mark (with Slice and Dice) | Subtlety - Death Mark | 107 of 114 | 110 of 114 |
  | Death Mark no Slice | Subtlety - Death Mark | 100 of 109 | 103 of 109 |
  | Hemo Seal Fate | Hemorrhage - Seal Fate | 112 of 119 | 113 of 119 |
  | Combat SS | Combat - Sinister Strike | 112 of 115 | 113 of 115 |
  | Combat Venom | Combat - Sinister Strike | 106 of 108 | 107 of 108 |
  | Combat BS | Combat - Daggers | 89 of 93 | 90 of 93 |
  | Asn Muti | Assassination - Mutilate | 99 of 104 | 99 of 104 |

  What is left is known and listed in [docs/REFERENCES.md](docs/REFERENCES.md),
  section 3: the cooldowns the helper leaves to you, the rules for a target's last
  seconds (the simulator has none for bleeds), and presses the simulator had queued
  before something changed.
- **Not seen in game yet:** see [docs/TESTING.md](docs/TESTING.md). In short: a logged
  click on a weapon button, the rename of an old macro, the two "Put ... back" buttons,
  Riposte itself from `RH Riposte`, and whether the icon changes at the right moment
  near the end of a fight.
- **Not played at all:** the Assassination, Combat dagger and plain Hemorrhage builds.
  Their rules come from the simulator and guides.

## License

[MIT](LICENSE).

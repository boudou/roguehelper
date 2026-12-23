# Still to try in game

The offline tests run against a model of the game. These are the things that model can
only guess at, grouped by the version that brought them. If you try one, an issue with
what you saw is welcome, also when it simply worked.

How to record what the game does: `/rprobe`, then `/reload`; the wiki's
[Troubleshooting](https://github.com/boudou/roguehelper/wiki/Troubleshooting#record-what-the-game-does)
page has the steps.

## 0.8.0

Nothing of the finder has been seen in game.

- After a full restart of the game: is there a tab "Finder" in `/rh`, do seven tabs fit
  in the row, and can a name be typed in the field in the three looks?
- `/rh target <name>` with somebody near: does a click on the line target them, does the
  star appear and stay on a second click, and does the line say "found"? With nobody of
  that name near: "not here"? Also in a fight?
- Does the line turn green when the nameplate comes on screen, also in a dungeon?
- A locked box in the bags: does a line with "unlock" come up, does one click pick the
  lock, does the line then say "open", and does the next click open it? A box that is not
  locked, a clam?
- Is something on the list that is no box, or is a box missing? `/rprobe` with it in the
  bags records what the finder sees.
- At a vendor and at the bank: are the box lines gone, and back afterwards?

## 0.7.2

Seen in game before this version: the weapon buttons in two rows. Not seen:

- A weapon with nothing on it: is its button grey with a thin red bar along the top,
  and is that readable at a glance in the three looks? With something on: in colour,
  with the time?
- A stone button with no stones in the bags: a grey picture of a stone and a red 0, or
  still a question mark (then the game knows none of the stone numbers in the list)?

## 0.7.1

Seen in game: the gauge runs, and `/rh status` says why plates have no gauge. Not seen:

- In stealth: does a hostile mob keep its gauge, with a much smaller number (about 7 or
  8 for a mob of your level, less with Master of Deception)? Walk at a mob from the
  front: at which distance does it turn to you? If it is not near the number, "In
  stealth they notice me" on the Aggro tab corrects it, and the number is worth an
  issue. From behind you should get closer than the number: the gauge cannot tell
  where a mob looks.
- Does the bar turn yellow and red in stealth at all? The steps the game can tell are
  5, 8, 10 and 15 yards, so the colour is coarse at these distances.
- The tick "In stealth too" off: are the gauges gone in stealth, and does `/rh status`
  say `you are in stealth, and the stealth part is off`?
- In a dungeon: does every mob that should have a gauge have one? If not, what does the
  line `No gauge:` in `/rh status` say? Is there a "?" behind a number (the game hid the
  mob's level)?
- The tick "Stones under the poisons" on the Poisons tab: do the two stone buttons go
  under the two poison buttons, did the poison buttons stay where they were, can both
  rows be dragged by the strip, and can the lower row not leave the screen? Does the
  Poisons tab still fit in the window with its one more line?

## 0.7.0

The aggro gauge. Seen in game: it runs. The rest is not seen.

- After a full restart of the game: is there a tab "Aggro" in `/rh`, and do all six tabs
  fit in the window?
- With enemy nameplates on: does a hostile mob that does not fight get a small bar with
  a number to the right of its health bar? Is it readable, and is it in nobody's way?
- With MF Nameplates: is the bar beside that addon's health bar? Without it: beside the
  game's? Do elites, bosses and a targeted mob (bigger plates) look right?
- Walk towards a mob of your level: does the bar go from green to yellow to red, and at
  about which distance does the mob notice you? If it is not near the number, the tick
  "Mobs notice me" on the tab corrects it, and the number is worth an issue.
- Is the bar grey on every mob? Then no "in reach" question was answered: `/rprobe` with
  a mob targeted records the line `range checks on target`.
- On a neutral mob and on a player: no gauge?
- In a group, on a mob that fights: does the bar fill with your threat and turn yellow
  and red as you near the tank? In a dungeon the game may hide the number: do the bar
  and its colour still follow?
- Many mobs on screen: does the game stay smooth?
- `/rh aggro off` and `/rh aggro on`, and the line `aggro gauge:` in `/rh status`.

## 0.6.9

Seen in a click log before this version: a click applies, a poison and a stone sit on
one weapon together, and the weapon's tooltip names both. New and not seen:

- Are there four weapon buttons, the two for the stones to the right of the two you had,
  and did the first two stay exactly where you had put them?
- Can all four be dragged by the strip above them, and can none of them leave the
  screen (drag them to the right edge)?
- With a poison and a stone on a weapon: does the first button show the poison's time
  and charges and the stone button the stone's time? Does each show that only its own
  part is missing (a red "none" up to 0.7.1; from 0.7.2 a grey picture with a red bar
  along its top)?
- Does the mouseover name both ("On the weapon now: Instant Poison V, 29m left, 150
  charges" and "On the weapon now: Sharpened +6, 29m left"), and say "No stone on the
  weapon now" when a stone is chosen and not on?
- Untick "Show sharpening stones" on the Poisons tab: do the two stone buttons go, and
  come back with the tick? In a fight the change should wait for the end of the fight.
- A stone button with a poison already on the weapon: does the game ask a question, and
  is the poison still on afterwards? And the other way round?
- In a fight, with something on the weapons: do the buttons still tell the time, or does
  the mouseover say "The game does not tell what is on the weapon now"?
- A weightstone on a mace or fist weapon: what does the weapon's tooltip call it? (The
  addon reads any line of the form `Name (30 min)`; the word itself is not known.)
- Four buttons in a row in the three looks: are the small texts readable?

## 0.6.8

- The "Bars and keys" tab: is the line "The game puts new spells on free buttons" at the
  bottom readable in all three looks, and does it show what the game has (unticked
  after `/console AutoPushSpellToActionBar 0`)?
- Tick it, switch talents: do free buttons fill? Untick it, drag the spells off, switch
  twice: do they stay free? Does `/rh status` follow each click?
- Does the tick keep its state after a relog (the game keeps the setting, not the addon)?
- Is the taller settings window still fully on screen at your UI scale?

## 0.6.7

- Switch to the other talents with a few free action buttons. Does a second line in chat
  say `the game, not this addon, put N spells on free buttons (action slots ...)`, and
  are those the buttons that filled?
- With `/console AutoPushSpellToActionBar 0` typed (seen in game: the buttons then stay
  free): does `/rh status` say the setting is off, also after a relog?
- If buttons still fill with the setting off: does the line end in "although its setting
  for that is off", or is there no second line at all (then the game does not announce
  what it places)?

## 0.6.6

The rules below come from the simulator's list and logs; none was seen in game
(`/reload` is enough).

1. "Premeditation ... also in a fight" on the Rotation tab. The game says Premeditation
   can be cast in a fight out of stealth; nobody has pressed it there yet. Tick it, fight,
   and press Premeditation when the icon shows it at 3 or fewer points. Does it cast and
   give its points? If not, untick it and please report it.
2. At 5 points with Death Mark (or Rupture) not ready and 75 or more energy the icon must
   show Hemorrhage, not "wait".
3. A Death Mark build with the talent Improved Slice and Dice: the list (`/rh list`) has
   Slice and Dice below Rupture. Without the talent it has none.
4. Preparation ticked: the icon shows it only when Ghostly Strike, Premeditation and Shank
   are on cooldown, Rupture is on the target and energy is at 75 or less.
5. Combat: in a target's last seconds Eviscerate comes from 3 points, not 2.

## 0.6.5

To try (`/reload` is enough):

1. `/rh`: the window title must say 0.6.5. With Modern or Like EllesmereUI ticked on the
   Display tab the whole window must be flat and dark: no stone panel, no red buttons,
   square check boxes, a coloured line under the open tab. Go through all five tabs. Is
   a text cut off, is a button or a tick missing, is a piece of the game's old frame
   still to be seen, does the close button (an "x" in a square) work?
2. Move the mouse over a button and click a tab: the text must stay in the new font.
3. Tick Classic: the window must look exactly as before, red buttons and all.
4. If the window is unreadable: `/rh look classic`.

## 0.6.3 and 0.6.4

To try (`/reload` is enough):

1. Display tab: the first status line must say version 0.6.4. Under "Look" tick Modern,
   then Like EllesmereUI. The weapon buttons and the icon (untick "Lock the icon" to see
   it without a target) must get a dark rim with a light line inside (Modern) or a line
   in EllesmereUI's accent colour, and bigger text. Read the status line `look:`. Is
   anything cut off, does a red error text appear? Tick Classic for the old look.
2. Make or buy a poison with the weapon buttons on screen. Does the count on a button that
   uses it follow at once? If no click uses it, the mouseover names it in yellow.

## 0.6.2

To try (`/reload` is enough):

1. Hold the mouse over each weapon button. Does it list the three clicks as you set them,
   with the missing one in red?
2. Out of combat click each weapon button once: a plain click, then Shift + click, then
   Ctrl + click if it has a choice. Wait five seconds after each click. (Seen on
   2026-12-09 for the plain click and Shift + click: both apply. Ctrl + click is still
   to try.)
3. Type `/rprobe`, then `/reload`. The saved file then holds one line for each click
   (`RogueProbeDB.weapons`): the choice, the item found, the text the button ran, how many
   you carried before and after, what the game said was on the weapons before and after,
   and the lines of the weapon's tooltip that speak of a coating.

## 0.6.0 and 0.6.1

To try. After 0.6.0 is running, `/reload` is enough for 0.6.1.

1. The icon and the two weapon buttons are in the middle of the screen. Untick their locks
   (Display tab, Poisons tab) and drag them where they belong.
2. With poisons in the bags, click each button: does the poison go on that weapon, and do
   the time and the count on the button follow? If a button shows a red 0 although you
   carry that poison: `/rprobe`, then `/reload`. (Seen on 2026-12-09: the poison goes on
   and the count drops by one.)
3. Click again while a poison is on: is it replaced without a question?
4. `/rh poisons`: tick a sharpening stone under "Ctrl" for a hand, then Ctrl + click its
   button with a poison already on. Are both on the weapon, and what does the button show?
   (Seen on 2026-12-09: both are on. The game's call then tells only the poison, which is
   why 0.6.9 reads the weapon's tooltip and gives the stone a button of its own.)
5. Open the Macros tab after a fresh login: it should no longer say "differs" for macros
   you did not change. If it does, `/rprobe`, then `/reload`.
6. Display tab: tick "Fight clock under the icon" and watch it in a fight.
7. Rotation tab: untick "Rules by the time the target has left" and read `/rh list`.
8. With a target selected out of combat type `/rprobe`, then `/reload`. The sample says
   whether the game hides that target's health.

## 0.4.0

To try (`/reload` is enough):

1. Kill a few mobs alone, then type `/rh fights`. Is every kill counted, and is the number
   close to how long the fights took?
2. Watch the icon near the end of a fight: Eviscerate, not Rupture or Death Mark.
3. `/rh list` shows the percents it uses for the target you have selected.

## 0.4.1

To try (`/reload` is enough), once on each spec:

1. Open the Macros tab. The builder macro has the name of its ability, and the line under
   the list names the macros of the other spec.
2. Open `/rh bars`. Button 1 shows the old macro as what it holds now. Press "Fill the
   bars".
3. Switch spec and do the same. Switch back: are the macros and the bars as you left them?

## 0.5.1

To see after a few fights in a group (`/reload` is enough):

1. `/rh status`. When a Garrote or a Rupture missed, a line counts the casts taken for a
   miss. After a miss the icon should ask for the bleed again instead of waiting for a
   timer to run out.
2. `/rh fights`. The kills in a party should now be counted (`party/elite`,
   `party/normal`).

## 0.5.0

To try (`/reload` is enough):

1. Switch spec. A second later one line in chat names the build and what it lacks. Does it
   come, once, and at a sensible moment?
2. If `RH Builder` still holds the Hemorrhage text: on Subtlety the Macros tab shows "old
   name" and a "Rename" button. Press it. Is the macro still on its button, under the name
   `RH Hemorrhage`?
3. On `/rh bars` tick "Mine" on a button that holds something of your own, then press
   "Fill the bars". It should stay.
4. On the Rotation tab change a blue line, switch spec, and look at the same line.
5. Hover the minimap button: the second line of the tooltip is the state of the setup.

## Bars and keys

"Fill the bars" and "Set the keys" have been used in game on both
talent sets. Still to see:

1. Are the abilities on the bars at the rank you have (look at Garrote, Eviscerate and
   Rupture)?
2. Press "Put the bars back". Are your old buttons back? The same with "Put the keys back".
3. Type `/rprobe`, then `/reload`.

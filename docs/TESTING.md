# Still to try in game

The offline tests run against a model of the game. These are the things that model can
only guess at, grouped by the version that brought them. If you try one, an issue with
what you saw is welcome, also when it simply worked.

How to record what the game does: see "Testing in game" in the README (`/rprobe`, then
`/reload`).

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
   Ctrl + click if it has a choice. Wait five seconds after each click.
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
   carry that poison: `/rprobe`, then `/reload`.
3. Click again while a poison is on: is it replaced without a question?
4. `/rh poisons`: tick a sharpening stone under "Ctrl" for a hand, then Ctrl + click its
   button with a poison already on. Are both on the weapon, and what does the button show?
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

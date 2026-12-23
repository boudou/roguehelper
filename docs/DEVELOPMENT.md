# Developing Rogue Helper

What a change to the addon must respect: the rules of the game client, what each file
does, and the conventions of the code. `docs/REFERENCES.md` has the research behind the
rotation rules and what the game showed; `docs/TESTING.md` has what is still to be seen
in game. "The owner" in these pages is the maintainer, who plays the addon.

## Layout

| Path | What it is |
| --- | --- |
| `RogueHelper/` | The addon. For development a junction in the game's `Interface\AddOns` folder points here, so the game runs these files directly (see `CONTRIBUTING.md`). |
| `tools/` | Offline checks: `check.js` (syntax, TOC, forbidden patterns), `mock.lua` (a model of the game), `tests.lua` (110 tests), `run-tests.js` (runs them in a Lua VM), `sim-replay.js` and `sim-replay.lua` (replay simulator logs through the helper's list; `npm run sims`). |
| `logs/` | Logs exported from the simulator's web page, one fight for each rogue preset (`sim-<preset>.csv`; `wowsims-log.csv` is an older Combat SS fight). Data to read. |
| `docs/REFERENCES.md` | Research notes and sources. |

Game folder (the default place): `C:\Program Files (x86)\World of Warcraft\_forever_`.
Saved results: `...\_forever_\WTF\Account\<account>\SavedVariables\RogueHelper.lua`
(variables `RogueHelperDB` and `RogueProbeDB`). The game writes it only on `/reload` or logout.

## Commands

Run from `tools/`:

```
npm run all          # check.js, then every test (one to two minutes)
npm run check        # syntax, TOC and forbidden patterns only
npm test -- borders  # only the tests whose name contains "borders"
npm test -- -v       # also show what the addon prints to chat
npm run sims         # every simulator log in ../logs against the helper's list
node sim-replay.js ../logs/sim-sub-death-mark.csv -v   # one log, press by press
```

No Lua interpreter is needed. `luaparse` checks Lua 5.1 syntax and `fengari`
(a Lua 5.3 VM in Node) runs the tests. Run `npm run all` after every change to the addon.

## Rules of the game client (do not break these)

WoW Forever is client 1.60.x (`## Interface: 16001`) with the Mainline 12.x interface code.

1. **Addons cannot cast or choose a spell.** The helper only shows and highlights.
2. **Secret values.** In combat the game may hand an addon a "secret" number or string
   (`issecretvalue(v)`). Comparing it, doing arithmetic on it, or branching on it is a Lua
   error. That includes `x or default`, `x ~= nil` and `type(x)` on a value that may be
   secret. Use `ns.IsSecret` / `ns.Plain` from `Core.lua`.
3. **How the display copes.** `Engine.lua` compiles the priority list ahead of time into
   layers over combo points 0..5 x energy bands x health bands. With plain values the band
   is picked in Lua; with secret values a Step curve (`C_CurveUtil`) turns the value into an
   alpha that goes straight to `SetAlpha` on nested frames. No Lua code reads the result.
4. **Macros.** They can only be created or changed out of combat. Name at most 16
   characters, body at most 255. The addon writes only macros named `RH ...`, never deletes
   a macro, and never touches the owner's own macros. Macros belong to the character, not
   to a talent group: both specs see the same macros, so one name must not stand for two
   texts.
5. **Bars and keys.** `Layout.lua` changes action buttons and key bindings only when the
   owner presses a button of the "Bars and keys" tab, only out of combat, and only for the
   ticked lines. Before a change it records what was there (`ns.db.undo`, per character
   and per talent group), so both can be put back. `/rh reset` keeps that record.
   The line in chat after a spec switch and the minimap tooltip only tell; they change
   nothing. The game itself fills free buttons with spells that become known (its
   setting `AutoPushSpellToActionBar`, event `SPELL_PUSHED_TO_ACTIONBAR`): the addon
   counts those and says so (`Layout.PushLine`, `Layout.PushStatus`, `Layout.AutoPush`).
   The Bars tab has a tick for that setting (`Layout.SetAutoPush`): it shows what the
   game says, changes the setting only at the player's click and out of combat, and
   believes only what the game answers afterwards. The addon never changes it by itself
   and never empties a button. The model: `M.cvars`, `M.cvarsLocked`, `M.Push`.
6. **The addon folder is live.** Leave every file syntactically valid. Changed Lua is picked
   up on `/reload`; a new file or a TOC change needs a full game restart.

## Files and load order

The TOC loads them in this order. Each file gets the shared table `ns`.

| File | Role |
| --- | --- |
| `Core.lua` | Messages (`ns.On`, `ns.Fire`), game events (`ns.OnEvent`), saved settings (`ns.db`), the spell table (`ns.spells`, `ns.Knows`, `ns.SpellName`, `ns.KeyOfSpellID`, `ns.KeyOfName`), equipped weapons, secret-value helpers. |
| `Talents.lua` | Reads the active talents (`C_Traits`) and names the build. |
| `Engine.lua` | Compiles a priority list into layers and evaluates them, with plain or secret inputs. |
| `Tracker.lua` | The fight state: combo points, energy, target health, cooldowns, and timers for Garrote, Rupture, Slice and Dice and the Ghostly Strike buff, started from `UNIT_SPELLCAST_SUCCEEDED` and dropped again when the combo points show that the strike missed (`WatchForMiss`). Also how long targets live (`Tracker.FightLength`, `Tracker.Watch`, `LeaveTarget`), learned into `ns.db.fights`. |
| `Rotations.lua` | Builds the priority list and the settings rows from the talents and the stored choices. All rotation rules live here. |
| `Display.lua` | The icon, the "wait" label, and the gold borders on action buttons (Blizzard bars, `EABButton`, `BT4Button`, `DominosActionButton`). Also `ns.MacroSpells`. |
| `Macros.lua` | The list of `RH ...` macros and the code that saves them, including the rename of an old macro with the same text (`Macros.OldName`). |
| `Layout.lua` | The proposal for action buttons and keys (`Layout.List`), the ticks and the "mine" marks per talent group, the code that applies it and puts the old state back, and the state of the setup in one line (`Layout.Summary`, `Layout.SetupLine`), said in chat after a spec switch. |
| `Poisons.lua` | Four secure buttons, two for each weapon hand: the first with three clicks, the second for the hand's stone. A click uses the chosen poison or stone from the bags on that weapon (`Poisons.KINDS`, `Poisons.WAYS`, `Poisons.STONE`, `Poisons.Best`, `Poisons.MacroText`, `Poisons.Coating`, `Poisons.OnWeapon` for what is on a weapon by name, `Poisons.Describe`, `Poisons.Tip` for the mouseover, `Poisons.Missing`). |
| `Aggro.lua` | The gauge on enemy nameplates: one bar and a number for each hostile mob (`Aggro.Radius`, `Aggro.StealthRadius`, `Aggro.Distance`, `Aggro.Zone`, `Aggro.Mode`, `Aggro.Anchor`, `Aggro.Status`). It does not need a rogue's spells to be known and touches no other file's frames. |
| `Finder.lua` | The finder window: a secure line for each target name and for each box in the bags (`Finder.Add`, `Finder.AddTarget`, `Finder.Remove`, `Finder.CleanName`, `Finder.TargetText`, `Finder.TargetState`, `Finder.Boxes`, `Finder.BoxText`, `Finder.Hide`, `Finder.Tip`, `Finder.Status`). |
| `Options.lua` | The settings window (Rotation, Display, Macros, Bars and keys, Poisons, Aggro, Finder tabs), the minimap button, `/rh`. |
| `Probe.lua` | `/rprobe`: records what the game really lets an addon read, into `RogueProbeDB`. |

Messages between the files: `START` (addon ready), `SPELLS`, `WEAPONS`, `TALENTS`,
`SETTINGS`, `MACROS` (something changed, rebuild), `LAYOUT` (a button or a key changed,
redraw the tab), `RENAMED` (a macro got a new name: old name, new name), `POISONS` (the bags or what is on a weapon changed, redraw the tab), `FIGHT` (the expected length of the fight with this target changed,
rebuild) and `POKE` (the fight state changed, redraw).

## Conventions

- Plain Lua 5.1, no libraries, no XML. Four spaces. Comments say why, in simple words.
- A new rotation setting needs three things in `Rotations.lua`: a default in `defaults`,
  the entry (`Add(spell, note, when)`) and a row (`Row({ kind = "toggle", ... }, spellKey)`).
  `Options.lua` draws the rows by itself.
- A rule that compares energy must also register its threshold (`EnergyAtMost(n)` /
  `EnergyAtLeast(n)`), or the secret-value path cannot see it.
- A rule about a target that will die soon names seconds and asks `Under(seconds)` in
  `Rotations.lua`. That turns the seconds into a health percent for the expected fight
  length and registers the threshold in `breaks.hp`. Health is hidden in combat, so a rule
  can only ask "under a percent fixed when the list is built". Every threshold is one more
  band to compile: do not register one that no rule uses.
- `/rh reset` keeps `ns.db.undo` and `ns.db.fights`: they are records, not settings.
- Settings are stored only when they differ from the default, in one of two places. A
  setting whose default is the same on every build and that means the same thing on each
  is in the `SHARED` list of `Rotations.lua` and lives in `ns.db.shared[setting]`
  (Premeditation, Ghostly Strike, Shank and its energy, Riposte, Expose Armor, Vanish,
  Preparation, Blade Flurry, Adrenaline Rush, Cold Blood, `fightSeconds`,
  `bleedSeconds`, `useTime`). Every other setting lives in `ns.db.settings[build][setting]`: the
  opener, the builder, the finisher points and `sliceSeconds` / `finishSeconds` /
  `finishPoints`, whose defaults depend on the build. A setting with a default that
  differs between builds must not go into `SHARED`. A value an older version stored with
  a build moves to the shared place the first time that build is built. The Rotation tab
  draws shared rows in blue (`row.shared`).
- The Bars tab keeps its marks per talent group, like the undo record:
  `ns.db.layout.skip[group][line]` (unticked) and `ns.db.layout.mine[group][line]` (what
  the player keeps on that button: `{ kind, id, name }`). A "mine" line counts as "same"
  while the button holds it and is put back by "Fill the bars" when it does not. "kept"
  is another word: a button holding something the addon cannot put back.
- A rename is allowed only for an `RH ...` macro that the active list does not use
  (`Macros.Others()`), whose text is the wanted text, and only when the
  wanted name does not exist yet. `Macros.Save` reads the result back, fires `RENAMED`,
  and makes a new macro when the rename did not take. `Layout.lua` follows the new name
  in the "mine" marks and in the undo record.
- Two macro texts are the same when `Macros.Clean` makes them equal: line ends of any
  kind, and spaces or line ends after the last line, do not count. `Macros.Status` and
  `Macros.OldName` compare that way; `Macros.Difference` names the first byte that
  differs, for the probe. The model of the game adds a line end to every text after
  `M.MacrosFromFile()` (a login), as the game does (seen in the saved file of 2026-12-08).
- `useTime` (shared, on by default) switches every rule that asks `Under(seconds)`. Off,
  no health threshold is registered and the rows about seconds are not drawn.
- The look of the things on screen is `ns.db.look`, one of `ns.LOOKS` (`classic`, the
  default, `modern`, `ellesmere`), chosen on the Display tab. `ns.Look()` (`Core.lua`)
  turns it into `{ key, font, flags, edge, line, accent }`; `ns.StyleText(text, look,
  template, size)` and `ns.StyleEdge(frame, look, lines)` apply it. The edge is two rings
  of four textures: a black rim one line wide and inside it `look.line` (light grey, or
  EllesmereUI's accent), `lines` wide (2 on the icon). One line is `ns.Pixel(frame)`:
  one unit made a whole number of screen pixels (`768 / screen height / effective
  scale` is one pixel). The looks must stay far apart: the first form (0.6.3: one black
  line, the game's text sizes) could not be told from classic on the owner's screen.
  `ns.LookLine()` is the status line `look: ...` (Display tab, `/rh status`); it names
  the font and says when the game refused it (`ns.lookFont`).
  They are called from
  `ApplyIconSettings` (`Display.lua`) and `Dress()` (`Poisons.lua`) on every `SETTINGS`,
  touch only font strings and textures of plain frames, and may run in combat. A new
  text or picture on screen must be dressed there too. From the EllesmereUI addon
  (`_G.EllesmereUI`, read as data in version 10.0.8) only `GetFontPath()`,
  `GetFontOutlineFlag()` and `ELLESMERE_GREEN.r/g/b` are used, the calls through
  `ns.Call`; an empty outline flag keeps `OUTLINE`. `SetFont` is tried with those flags,
  then with `OUTLINE`, then the game's font object is put back; only a plain `false` or
  an error counts as refused. The gold border and the minimap button keep their look.
  The model: `SetFont` (false for `M.badFonts[path]`, or for a `SLUG` flag with
  `M.noSlug`), `SetFontObject`, `SetTextColor`, `STANDARD_TEXT_FONT`, `M.screen` and
  `M.uiScale` behind `GetPhysicalScreenSize` and `GetEffectiveScale`; a test sets
  `EllesmereUI` in the `before` function of `Start`.
- The settings window takes the look too (0.6.5, `Options.lua`). In classic `Dress()`
  does nothing at all, unless the window had another look and must get the game's back.
  In the other looks the pictures of the game's templates are made invisible with
  `SetAlpha(0)` (`Theirs` notes each with its alpha before the addon adds its own;
  `NoteTemplate` does it for the window right after `CreateFrame`; the close button and
  the ticks of the check boxes stay) and flat ones lie in their place: `Plate(widget,
  size)` (a rim, a fill one pixel inside, a glow in the `HIGHLIGHT` layer), a panel, a
  title strip, a line under the tabs, `ns.StyleEdge` around the window. Every text,
  button and check box is made by `Label`, `Button` or `Check`, which keep them in
  `labels`, `buttons`, `checks` and dress a new one at once (`DressNew`): **make window
  widgets only with those three.** Texts get `ns.StyleText(..., true)`: the look's font,
  no outline, the game's size for that font (`SIZES`, so no line grows), and
  `ns.lookFont` is left alone; their colour follows the game font's name (`Normal` is
  the accent, `Disable` grey). A button's text takes the font object of its state again
  at every state change, so buttons get three font objects of the addon
  (`RogueHelperFontPlain`, `...On`, `...Off`, `CreateFont`) and their own are kept in
  `button.rhFonts` for the way back. The accent is EllesmereUI's colour or gold. The
  open tab: `DressTabs()` (a lighter plate, the accent on the text, a line under it).
  `SafeDress()` wraps it all in `pcall`: a fault is said once in chat, kept in
  `Options.lookError` (`/rh status` shows it), no new widget gets the look after it, and
  the window still opens; `/rh look classic` is the way back without the window. The
  model: a template brings pictures marked `_theirs` (`UIPanelButtonTemplate`,
  `UICheckButtonTemplate`, `BasicFrameTemplateWithInset` with `NineSlice`, `Inset`,
  `CloseButton`), `GetRegions`, `GetChildren`, `GetObjectType`, `GetAlpha`, the font
  objects of a button, `CreateFont`, `GetJustifyH/V`, `SetVertexColor`, `SetDesaturated`.
  What the model assumes about those templates is from memory, not seen on this client.
- The bags are looked into (`Scan` in `Poisons.lua`) on `BAG_UPDATE_DELAYED`,
  `BAG_UPDATE` and `GET_ITEM_INFO_RECEIVED` (one look 0.2 seconds after the last of
  them), and by `Poisons.Rescan()` at a mouseover of a weapon button and when the
  Poisons tab is drawn. `Rescan` does not fire `POISONS`: the tab calls it while drawing.
  `Poisons.Tip` has a yellow line for kinds carried that no click of that hand uses.
- The poison buttons (`Poisons.lua`) are secure frames. Their attributes, size, place and
  shown state are set only out of combat, in `Arrange()`; in combat it sets `dirty` and
  `PLAYER_REGEN_ENABLED` does the work. `Paint()` (icon, time, counts) touches only plain
  frames and may run in combat. The choices are in `ns.db.poisons` (`main`, `off`,
  `shown`, `locked`, `size`, `confirm`, the place).
  A button has three clicks (`Poisons.WAYS`: click, Shift, Ctrl), each with a choice:
  `main` / `mainShift` / `mainCtrl`, `off` / `offShift` / `offCtrl`, as the attributes
  `macrotext1`, `shift-macrotext1`, `ctrl-macrotext1`. `Poisons.Choice`, `Choose` and
  `MacroText` take the way as a last argument (left out: the plain click). On this game a
  weapon can carry a poison and a stone together (the owner's word), hence a choice for
  each click. The addon never uses an item itself:
  the button's macro text does, at the owner's click.
  The mouseover of a button is `Poisons.Tip(hand)`: a list of `{ text, colour }`, one line
  for each click with its choice (red when `found` has no such item), then what is on the
  weapon. `Poisons.Missing(hand)` lists the clicks whose choice the bags lack; `Paint()`
  shows a red "!" for them. A new way to say something about a hand goes into `Tip`.
  A part that is surely not on the weapon has no word on the button (0.7.2): the
  picture is grey and a little darker (`DIM`) and the texture `bare`, a red bar, lies
  along its top; `Dress()` places it inside the look's edge. "Not known" shows
  neither. A kind the bags lack gets the picture of the best item of the kind that
  the game knows (`KindIcon`), in grey. A button's parts are `button.face`.
- Each hand has two buttons (0.6.9). The first has the three clicks. The second is the
  stone button (`RogueHelperStoneMain`, `RogueHelperStoneOff`): one choice, the way
  `Poisons.STONE`, stored as `mainStone` / `offStone` (a stone kind or `none`; `Choose`
  refuses a poison and `Choice` does not believe one from the saved file), the same text
  for every click. `ns.db.poisons.stones` (on at first, the tick "Show sharpening stones"
  on the Poisons tab) shows or hides the stone pair; hidden, its macro text is empty.
  The holder keeps the width of the first pair and the stone pair is anchored to its
  right, outside it (`PAIR_GAP`), so the first two buttons do not move when the stone
  pair comes or goes; the drag strip and `SetClampRectInsets` reach over all four.
  With `ns.db.poisons.stack` (off at first, the tick "Stones under the poisons") each
  stone button sits under its hand's first button (`GAP` lower) and the clamp reaches
  down, not right. A new
  button is made by `Make(hand, stone)` in `CreateButtons` and lands in `faces`, which
  `Dress()` walks.
- What is on a weapon: `Poisons.OnWeapon(hand)` is the one source for the buttons, the
  mouseover and `Describe`. It gives `{ poison, stone }`, each a table `{ name, seconds,
  charges }`, `false` (surely not on) or nil (not known), and nil for the whole when the
  game tells nothing. A kind has a `part`, `poison` or `stone`, and a button shows its
  own part: the first button the poison (or the stone, when its plain click is a
  stone), the stone button the stone. It joins two sources, because neither is enough
  (seen in the click log of 2026-12-09, `docs/REFERENCES.md`, section 5):
  `GetWeaponEnchantInfo` tells one thing on a hand, the poison when a stone is on too,
  with the time to the second and the charges (above 0: a poison; 0: a stone); the
  weapon's tooltip names both, in whole minutes (`ReadTooltip`: a line `<name> (<n>
  <unit>)`, with `(<n> ...)` after it for charges; "poison" in the name makes it the
  poison). A plain `false` from the call wins over the tooltip. `Poisons.Coating` is
  the bare call.
- `Probe.lua` listens to the weapon buttons (`HookScript` on `PreClick` and `PostClick`,
  nothing is changed): the values before a click are read in `PreClick`, because
  `PostClick` runs after the game's work, and one line goes into `RogueProbeDB.weapons`
  five seconds later (30 lines kept). The buttons are registered for down and up, so both
  scripts run twice for a click; the log takes the down press.
- The model of the game for them: `M.Give(itemID, count, name, level)` puts items in the
  bags (`M.bagsHidden` makes the slots tell nothing, `C_Item.GetItemCount` still counts),
  `M.Press(button, modifier, mouse)` does what the game would do with a secure button's macro text
  for that click (`"shift"`, `"ctrl"`, `"alt"` or nil; `"RightButton"` or nil)
  (`"applied"`, `"asked"`, `"nothing"`, `"hidden"`, `"no weapon"`, `"no item"`),
  `M.coats[16]` / `M.coats[17]` is the poison on a weapon and `M.stones[16]` /
  `M.stones[17]` the stone (an item with "poison" in its name is a poison; a poison has
  60 charges, a stone 0), `GetWeaponEnchantInfo` tells the poison, or the stone when
  there is no poison, `M.secret.coats` hides it all,
  `M.Press` runs the button's `PreClick` and `PostClick` around that work and holds the
  key (`M.held`, read by `IsShiftKeyDown` and the like), `C_TooltipInfo.GetInventoryItem`
  gives a weapon's tooltip with the game's lines `Sharpened +<item level> (<n> min)`
  and `<item> (<n> min) (<charges> |4Charge:Charges;)` ("Weighted" for a weightstone is
  a guess), `M.Press` answers `"asked"` only when the same part is on the weapon already
  and the text has no line for "Yes" (whether the game asks before a stone joins a
  poison is not known), frames have `HookScript`, and
  a size, place, show, hide or attribute change on a secure frame or its holder in combat
  is an error, as in the game.
- The aggro gauge (`Aggro.lua`, 0.7.0) is one frame of the addon on each nameplate,
  kept in a table by plate: **nothing is written onto a nameplate or onto another
  addon's frame**, and fields of foreign frames are read with `rawget` in `pcall`
  (`Field`). The plates come from `NAME_PLATE_UNIT_ADDED` / `REMOVED` and one look at
  `nameplate1..40` at the start; every 0.2 seconds each plate on screen is looked at
  again (`Update`). `Aggro.Mode(unit)` decides: `"pull"` with the yards, the zone and
  whether a level was missing (a hostile mob that does not fight, reaction 1 to 3),
  `"threat"` (a mob that fights, in a group), or nil with the reason in words.
  `Update` keeps that reason for each plate; `Aggro.Why()` counts them for the status
  line (`No gauge: 2 x it is a player`) and `Aggro.ReasonFor(unit)` gives one. A new
  way to show nothing needs a reason. Every answer of the game goes through `ns.Call`
  or `Ask`, so a secret one counts as "not known". A hidden answer alone does not
  take the gauge away: a hidden level counts as the player's (the number gets "?"), a
  hidden reaction with `UnitCanAttack` true counts as an enemy, and when "does it
  fight" is hidden the threat is shown in a group and the distance otherwise.
  - Before the pull: `Aggro.Radius(mob level, player level, correction)` is the game's
    old rule, 20 yards plus the difference in levels, 5 to 45, a skull as ten levels
    above. It is a guess for this game; `ns.db.aggro.yards` corrects it.
    In stealth (`IsStealthed`) the radius is `Aggro.StealthRadius(mob level, player
    level, correction, points in Master of Deception)`: 7.5 yards plus the difference
    in levels, 0.6 less for each point, 1 to 30, with `ns.db.aggro.stealthYards` as
    its correction and `ns.db.aggro.stealth` as its tick (off: no gauge in stealth).
    It is the old game's rule from memory, for a mob that faces the player; an addon
    cannot tell where a mob looks. The number on the gauge is rounded to whole yards.
    `Aggro.Distance(unit)` gives two bounds from "is it in reach" questions (`SPELLS`
    and `ITEMS` in the file: a spell's reach from `GetSpellInfo(...).maxRange`, an
    item's from the spell `GetItemSpell` names, else the number in the list; an item
    the game does not know answers nothing and is skipped; answers that cannot both be
    true give "not known"). `Aggro.Zone(low, high, radius)` is `far`, `close`,
    `inside` or `unknown`: green, yellow, red, grey. The item numbers are from memory
    of the lists range checks have used in other versions of the game.
  - Threat: the third answer of `UnitDetailedThreatSituation("player", unit)`. Plain:
    green under 60, yellow under 90, red from there. Secret: three status bars on top
    of each other get the value with `SetValue`, and the yellow and the red one get
    their alpha from two step curves (`StepFrom`), as the icon does; the number goes
    through `SetFormattedText`. No Lua code reads the value. A bar that refuses the
    hidden value means no threat gauge (`Aggro.threat` says so), not a fault.
  - The place: `Aggro.Anchor(plate)` each time, because MF Nameplates makes its frame
    after the plate appears: its `plate.MFFrame.health` when both are on screen
    (`IsVisible`, not `IsShown`: that addon moves the game's frame under a hidden
    one), else the game's `plate.UnitFrame.healthBar`, else the plate.
  - `Safe()` runs every piece of work in `pcall`. A fault sets `Aggro.fault`, hides
    every gauge, is said once in chat and stops the gauge until the next `/reload`;
    `/rh status` and the tab show it.
  - The settings are `ns.db.aggro` (`enabled`, `pull`, `stealth`, `threat`, `number`,
    `side`, `yards`, `stealthYards`), not per build. The gauge is on at first.
  - The model: `M.AddPlate(unit, fields)` and `M.RemovePlate(unit)` (`M.plates[unit]`:
    `frame`, `level`, `reaction`, `attackable`, `dead`, `combat`, `isPlayer`,
    `distance`, `threat`), `M.playerLevel`, `M.reach[spell name]` and
    `M.itemReach[item]` for the "in reach" answers (`M.rangeHidden`: none is given),
    `M.itemSpells[item]`, `M.secret.threat` (and `M.secret.attackable`, `fighting`,
    `level`, `reaction` for the questions about a nameplate's unit), `M.stealthed`,
    `M.barsRejectSecrets`, `StatusBar` values and
    `SetFormattedText` that take a secret, `IsVisible`, `IsForbidden` (`_forbidden`).
    A mock widget refuses an unknown name that starts with a capital, which is how the
    tests hold the `rawget` rule.
- The finder (`Finder.lua`, 0.8.0) is rows of secure buttons with a macro text, made at
  the start and set only out of combat, like the weapon buttons: `Arrange()` gives rows
  their entry and text, `Paint()` only writes words and colours. It acts on nothing by
  itself; the player's click does.
  - A name goes into a macro text, so `Finder.CleanName` takes out line ends, brackets,
    semicolons and the like. Never put a name into a text without it.
  - A box is named by bag and slot, because the game has no other way to tell two of a
    kind apart. After a box is opened its loot may lie in that slot, so a row loses its
    text (`Disarm`) at the click and as soon as its slot holds another item, and gets a
    new one at the next look into the bags. The text has `[nocombat]`.
  - Box rows have no button while a window is open in which a click on an item would
    sell, store, send or trade it (`busy`).
  - What a click found is read from the target's name a moment later. A name the game
    hides says nothing about nameplates; after a click a living target counts as found.
  - `ns.db.finder.targets` holds the names. `/rh reset` keeps them.
  - The model: `M.near` (`{ name, dead }` for everyone `/targetexact` can find),
    `M.target.name`, `M.plates[unit].name`, `M.secret.name`, `M.GiveBox(itemID, name,
    locked)`, and `M.Press` understands `/targetexact`, `/cast [nocombat] Pick Lock`
    and `/use [nocombat] <bag> <slot>`.
- The icon, the weapon buttons and the finder start at `ns.MIDDLE` (`Core.lua`): the middle of the
  screen, the icon 60 above it, the buttons 20 under it, because other addons' frames sat
  where they started before. Both "back to the middle" buttons, `/rh middle` and
  `/rh reset` go there. `ns.db.placed` is the number of the last one-time move of stored
  places (`PLACED` in `Core.lua`); raise it only when the owner asks for another move.
- `check.js` rejects `DeleteMacro(` and `COMBAT_LOG_EVENT` in addon code.
- The model of the game moves the combo points on `M.Cast` as the game does (a builder
  adds, a finisher takes all). `M.miss = true` makes the strikes miss: the cast event
  comes, the points stay. A test that needs other points sets `M.combo` after the cast.
- When a rule or a macro changes, update the matching test in `tools/tests.lua`. The test
  `rotation: the Death Mark build` holds the expected priority list as one string.
- The bars proposal is `Layout.List()`. The test `layout: the proposal for the Death Mark
  build` holds it as one string.
- A macro has `experimental` (why it is not confirmed in game) and `note` (a catch worth
  knowing). The Macros tab marks only the first.
- A macro has an `id`: what it is for, the same on every build (`builder`, `garrote`,
  `ghostly`, `kick` ...). `Layout.lua` asks for macros by id, tests should too.
- A macro whose text depends on the talents carries the difference in its name. The
  builder macro is named after its ability (`RH Hemorrhage`, `RH Sinister`; a name over 16
  characters keeps the first word), an opener with the Premeditation line ends in `+`
  (`RH Garrote+`). `Macros.Others()` names the `RH ...` macros in the game that the
  active build does not use; the Macros tab shows them and nothing touches them.
  Known exception: `RH Riposte` holds the builder under one name. It clashes only between
  two Riposte builds with different builders, and the owner has it on a bar by hand.

## Where the rotation rules come from (check here to update the helper)

The simulator [wowsims/forever](https://github.com/wowsims/forever), branch `master`:

- `ui/specs/rogue/dps/apls/default.apl.json` - the rotation as one priority list for every
  rogue build (named conditions first, then the actions; spells by number).
- `ui/specs/rogue/dps/presets.ts` - the preset builds and rotation options.
- `sim/rogue/*.go` - how each ability and talent works (`death_mark.go`, `garrote.go`,
  `rupture.go`, `talents_subtlety.go` ...).
- `sim/rogue/spell_data_auto_gen.go` and `sim/core/spelldata/spells_auto_gen.go` - spell
  numbers; search the second for `{ID: <number>, Name`.
- `docs/evidence/EV-*.md` - why the simulator does something.

Raw files: `https://raw.githubusercontent.com/wowsims/forever/master/<path>`. Download
into a folder of its own, read, compare with `Rotations.lua` and the test `rotation: the
Death Mark build`. The full table, the steps and the guide pages are in
`docs/REFERENCES.md`, section 3.

### Checking the helper against the simulator's logs

`npm run sims` in `tools/` replays every `.csv` in `logs/` through the helper's list and
prints, for each log, at how many presses the first rule that fits is the ability the
simulator pressed, and the pairs that differ. It prints two tables: the defaults, and
every optional cooldown ticked (`COOLDOWNS_ON` in `sim-replay.js`). One log:
`node sim-replay.js <log> [--preset name] ["{ settings as a Lua table }"] [-v]`.

- The character of a replay is the simulator's preset: `PRESETS` in `sim-replay.js` holds
  the saved talents of `ui/specs/rogue/dps/presets.ts` (one digit for each talent, in
  the order of `TREES` in `Talents.lua`) and the kind of weapon in each hand. The file
  name of a log says which preset it is (`sim-asn-muti.csv`, `sim-combat-bs.csv`, ...).
  A new preset of the simulator needs a line there.
- The simulator has no web API. Its page runs the simulator in the browser and nothing
  of it runs here: a log is exported by hand and only read. To get a fresh one, open
  <https://www.wowsims.com/forever/rogue/dps/>, pick the preset on the Rotation tab (and
  its talents under "Saved Talents" on the Talents tab), go to Results, press "Sim 1
  Iteration", then "Export Log" and "Download", and save the file over the one in
  `logs/`.
- The replay asks the helper 0.02 seconds after the simulator's own time of a press
  (`LOOK` in `sim-replay.lua`), so a cooldown that ends at that instant is over for
  both. The simulator queues presses: a few of its presses follow a decision made
  before a point or a timer changed, and show as differences that are none.
- A rule may differ from the simulator on purpose. Then it is listed in
  `docs/REFERENCES.md`, section 3, with the reason. Every cooldown stays a switch of
  its own on the Rotation tab; no rule may bring one into the list unasked.

# References

Research behind Rogue Helper: what was found, where, and how sure it is.
Last updated 2026-12-06.

"Confirmed" below means seen in the game by the owner. Everything else comes from
documentation or guides. Section 6 has what the in-game probe showed.

## 1. The game client

| Fact | Source | State |
| --- | --- | --- |
| WoW Forever is client 1.60.x, TOC `## Interface: 16001`, folder `_forever_`. | The installed game | Confirmed |
| The interface code is the Mainline 12.x one: "secret values", `C_Spell`, `C_Traits`, `C_CurveUtil`. | [Patch 12.0.0 API changes][api12] | From documentation |
| Addons cannot cast, target, or choose a spell in combat. | [Patch 12.0.0 API changes][api12] | From documentation |
| A secret value cannot be compared, added to, or tested; it can be passed to widget calls such as `SetAlpha`, and through curves. | [Patch 12.0.0 API changes][api12] | From documentation |
| `UNIT_SPELLCAST_SUCCEEDED` gives a plain spell ID for the player's own casts. | [Patch 12.0.0 API changes][api12] | Confirmed |
| The combat log is not available to addons. | [Patch 12.0.0 API changes][api12] | From documentation |

### Calls the addon uses

- Combo points: `GetComboPoints("player", "target")`.
- Energy and health through curves: `UnitPowerPercent(unit, type, usePredicted, curve)`,
  `UnitHealthPercent(unit, usePredicted, curve)`, `curve:Evaluate(x)`.
- Curves: `C_CurveUtil.CreateCurve()`, `curve:SetType(Enum.LuaCurveType.Step)`,
  `curve:AddPoint(x, y)`.
- Cooldowns: `C_Spell.GetSpellCooldown(id)` (fields `isActive`, `isOnGCD`),
  `C_Spell.IsSpellUsable(id)`.
- Talents: `C_Traits`.
- Action buttons: `GetActionInfo(slot)`, with `C_ActionBar.GetActionInfo` as a fallback.
- Macros: `CreateMacro(name, icon, body, perCharacter)`, `EditMacro(index, name, icon,
  body)` (a nil icon keeps the icon; a new name renames the macro), `GetNumMacros`,
  `GetMacroIndexByName`, `GetMacroInfo(index)`, `PickupMacro`. Limits: 120 shared, 30 per character, name 16
  characters, body 255.
- Filling action buttons: `GetCursorInfo()`, `C_Spell.PickupSpell(id)`, `PickupMacro(name)`,
  `PlaceAction(slot)`, `PickupAction(slot)`, `ClearCursor()`. Out of combat only.
- Key bindings: `GetBindingAction(key)`, `SetBinding(key, command)`,
  `GetBindingName(command)`, `SaveBindings(GetCurrentBindingSet())`. Out of combat only.

### A disagreement, settled

The two reference repositories in section 5 describe curves as
`C_CurveUtil.CreateCurve(keyValues)`. The addon uses `CreateCurve()` followed by `SetType`
and `AddPoint`, and the probe showed that this form works on Forever (section 6).

## 2. Game numbers

| Thing | Value |
| --- | --- |
| Combo points | 5 |
| Energy | 100, plus 10 with Vigor |
| Global cooldown | 1.0 second |
| Garrote | 18 seconds, plus 9 with Blood Splatter |
| Rupture | 6 + 2 per point seconds, plus 6 with Blood Splatter |
| Slice and Dice | (6 + 3 per point) seconds, times 1 + 0.15 per rank of Improved Slice and Dice |
| Death Mark | 10 second cooldown; pays out once, 6 seconds after the cast, and nothing if the target dies first |
| Ghostly Strike | 20 second cooldown; its buff lasts 7 seconds |
| Shank | 10 second cooldown (`CooldownMs: 10000` in the simulator's spell data); in the simulator's log, with Flash of Steel: every 8 seconds, costs 5 energy, gives 40. No combo point without Boot Knife. |
| Preparation | 10 minute cooldown |

Sources: the [WoWSims Forever][wowsims] simulator and [Shank on the wiki][shank]. The numbers were
collected during the first research pass; check a number against the simulator before
relying on it for a new rule. One was wrong and is corrected above: Blood Splatter has one
rank on Forever (spell 1329256) and adds 9 seconds to Garrote and 6 to Rupture, not 3 and
2 per rank.

## 3. Rotation rules

The priority lists follow the action lists of the [WoWSims Forever][wowsims] simulator,
checked against the guides below.

### Where to check the simulator's rotation (to update the helper)

Repository [wowsims/forever][wowsims], branch `master` (checked 2026-12-06; it had a push
that same day, so it moves). A file is at
`https://raw.githubusercontent.com/wowsims/forever/master/<path>`.

| What | Path in the repository |
| --- | --- |
| The rotation, as one priority list for every rogue build. Named conditions come first (for example "Fight About to End"), the actions after them. | `ui/specs/rogue/dps/apls/default.apl.json` |
| The preset builds: talents and rotation options | `ui/specs/rogue/dps/presets.ts` |
| The gear sets, one per build (backstab, hemo, muti, sinister) | `ui/specs/rogue/dps/gear_sets/*.gear.json` |
| The talent tree | `ui/sim/talents/trees/rogue.json` |
| How each ability works | `sim/rogue/*.go`: `death_mark.go`, `garrote.go`, `rupture.go`, `eviscerate.go`, `slice_and_dice.go`, `shank.go`, `ambush.go`, `backstab.go`, `sinister_strike.go`, `expose_armor.go`, `vanish.go`, `stealth.go`, `rogue.go` |
| What each talent does | `sim/rogue/talents_subtlety.go`, `talents_assassination.go`, `talents_combat.go` |
| Spell numbers (durations, costs, cooldowns) | `sim/rogue/spell_data_auto_gen.go`; every spell of the game is in `sim/core/spelldata/spells_auto_gen.go` (5 MB: search it for `{ID: <number>, Name`) |
| Why the simulator does something | `docs/evidence/EV-*.md`, for example `EV-0192-death-mark-stores-physical-damage.md` |

How to bring the helper up to date:

1. Download `default.apl.json` into a folder of its own. It is data to read, never to run.
2. The list names spells by number. Known ones: 11290 Garrote, 14278 Ghostly Strike, 11275
   Rupture, 1329256 Blood Splatter. Look up any other in `spells_auto_gen.go`.
3. Compare the conditions and their order with `RogueHelper/Rotations.lua` and with the
   expected list in the test `rotation: the Death Mark build`.
4. Change the rule, its test and the numbers in section 2, then run `npm run all`.
5. Run `npm run sims` and compare the counts with the table under "Every preset of the
   simulator, replayed" below. For fresh logs see `docs/DEVELOPMENT.md`, "Checking the
   helper against the simulator's logs".

The guides worth a second look when the game is patched: the three sixtysim rotation pages
([Subtlety][sixty-sub], [Combat][sixty-combat], [Assassination][sixty-assa]),
[Method][method-sub-rot], [Conquest Capped][conquest], [Timesaver][timesaver] and
[wowtbc.gg][wowtbc]. Pages that could not be read by a program: wowrogue.gg (a JavaScript
shell), the Wowhead guide and Mobalytics (refused), Icy Veins (search snippets only).

### Subtlety with Death Mark

- Open from stealth with Premeditation, then Garrote.
  ([Method rotation][method-sub-rot])
- Ghostly Strike makes the next Ambush or Garrote within 7 seconds usable without stealth.
  The guides use it to put Garrote back. ([Rankedboost Subtlety macros][rb-sub],
  [Method rotation][method-sub-rot])
- "Reapply Garrote with Ghostly Strike, and Vanish when Ghostly Strike misses."
  ([Method rotation][method-sub-rot])
- Icy Veins says to use Ghostly Strike on cooldown and follow it with Garrote, and that
  Garrote gives 2 points with Initiative. The page refused automated reading, so this
  comes from a search snippet only. ([Icy Veins][icy-sub])
- Preparation: Method uses it in the opener (Vanish, Garrote, Preparation, Death Mark).
  Rankedboost says to keep it for emergencies. The addon leaves it off by default.
  ([Method rotation][method-sub-rot], [Rankedboost Subtlety macros][rb-sub])
- Another walk-through of the rotation: [Conquest Capped][conquest].

### Other builds

Combat (swords and daggers), Mutilate, and Hemorrhage with Seal Fate have priority lists
from the same simulator. They pass the offline tests and have not been played in game.
The simulator casts Blade Flurry and Adrenaline Rush when ready; the addon leaves both out
unless they are ticked on the Rotation tab: the owner asked for that on 2026-12-06.
Combat macros and interface notes: [Method Combat][method-combat].

### A log from the simulator, replayed (2026-12-07)

The owner exported a fight from the simulator's web page: `logs/wowsims-log.csv`. It is one
target for 3:04, Combat with swords and Sinister Strike, Vigor (110 energy), Cold Blood,
Improved Slice and Dice, Flash of Steel, Blade Flurry and Adrenaline Rush. It is not the
Death Mark build. `node sim-replay.js ../logs/wowsims-log.csv` in `tools/` gives every cast
of the log to the helper's list, with the log's combo points, energy and time left, and
prints the casts where the first rule that fits is another ability.

- **The casts:** Sinister Strike 71, Shank 23, Eviscerate 12, Slice and Dice 7, Blade
  Flurry 2, and one each of Garrote, Vanish, Adrenaline Rush and Cold Blood. Thistle Tea
  once and a potion twice: the helper does not show items.
- **The opening:** Blade Flurry 3 seconds before the pull; Sinister Strike; Vanish at one
  second and Garrote; Shank; Slice and Dice at 2 points; Adrenaline Rush; four Sinister
  Strikes; Cold Blood and Eviscerate at 5 points, nine seconds in.
- **After that:** Shank whenever it is ready (every 8 seconds, at 10 to 60 energy);
  Eviscerate at 5 points; Slice and Dice only after it has run out, with the points that
  are there (1 to 5). No points are held for it: Eviscerate was cast with 0.8 seconds of
  Slice and Dice left. Garrote is not put back. Blade Flurry again as soon as it is ready.
- **The end:** Slice and Dice ran out 3.7 seconds before the end and was not cast again;
  then Sinister Strike to 3 points, Shank, Eviscerate at 3.
- **Result of the replay:** of 118 casts the helper shows the same ability at 115 with
  Blade Flurry, Adrenaline Rush and Vanish ticked, and at 114 with the defaults.
- **Fixed in 0.5.2:** the "last seconds" Eviscerate stood above Shank, so at 3 points and
  10 energy the helper asked for an Eviscerate that could not be paid. It is below Shank
  now, as in the simulator's list.
- **Differs, not changed:**
  - With Vanish ticked the helper asks for Vanish at once; the simulator waits one second
    (a condition on the fight time) because it opens out of stealth. In game the owner
    opens from stealth with Garrote.
  - Adrenaline Rush came at 90 energy. The list on `master` asks for 50 or less, with
    Slice and Dice up. Not explained: the page may run another version of the list.
  - At 2 points with 4.7 seconds left the helper says Eviscerate (`finishPoints` 2 on
    Combat, from the sixtysim guide); the simulator builds to 3. One global cooldown;
    the number is a setting on the Rotation tab. (Since 0.6.6 the default is 3 on
    every build.)
- **Read from the log:**
  - Shank gives no combo point here (`shank.go`: the points come from Boot Knife, by
    chance per rank) and Garrote gives 1. The owner's 2 and 2 in game come with the
    Subtlety talents.
  - Ruthlessness (talent 14156) gave one point back 14 times after a finisher. That is
    most likely the "one point is often back at once" of the party log in section 6.
  - A dodged Eviscerate keeps the points; the simulator cast it again.

### Every preset of the simulator, replayed (2026-12-08)

One fight of three minutes for each preset of the simulator's rogue page
(<https://www.wowsims.com/forever/rogue/dps/>, "Sim 1 Iteration", "Export Log") is in
`logs/`. `npm run sims` replays them all. The page has six rotation presets and two more
sets of saved talents for Death Mark; the saved talents are in `PRESETS` in
`tools/sim-replay.js`. Every preset but "Death Mark no Slice" has three points in
Improved Slice and Dice.

**The simulator's list in short** (`default.apl.json`; the number is the place in the
list, the first that fits wins). Its options: start out of stealth, Garrote as the
opener, Vanish for damage on, Expose Armor off, Backstab off (the Combat BS preset turns
it on). "About to end" is 6 seconds or less. Before the pull: Blade Flurry at 3 seconds,
Premeditation at 2.

| # | Ability | When |
| --- | --- | --- |
| 3 | Garrote | Under 5 points, not on the target (it needs stealth or the Ghostly Strike buff). |
| 4 | Vanish | Garrote not on the target, energy for it, under 5 points, one second into the fight; or Ghostly Strike missed. |
| 5 | Preparation | Ghostly Strike, Premeditation, Cold Blood and Blade Flurry each spent or not talented, Shank spent, 75 or less energy, and with Death Mark: Rupture on the target. Vanish is not asked. |
| 8 | The other cooldowns (Blade Flurry, potions ...) | Slice and Dice up, or Death Mark on the target. |
| 10 | Shank | 80 or less energy; with Boot Knife also 3 or fewer points. |
| 11 | Adrenaline Rush | 50 or less energy, Slice and Dice up. |
| 18 | Premeditation | 3 or fewer points. No word about stealth. |
| 19 | Death Mark | 4 or more points. |
| 20 | Rupture | Blood Splatter or Hemorrhage talented, not on the target, 4 or more points (3 without Death Mark), not about to end, not with Flawless Execution. |
| 21 | Slice and Dice | Not up, 1 or more points, not about to end, **and Improved Slice and Dice talented**. |
| 22 | Cold Blood | 5 points and energy for Eviscerate. |
| 23 | Eviscerate | 5 points (4 with Backstab on; 3 with Mutilate, or when about to end; any with Cold Blood up); not on a Death Mark build without Flawless Execution; with Serrated Blades only while Rupture has 3 seconds or more. |
| 24 | Ghostly Strike | Under 5 points, Garrote has 4 seconds or less. |
| 25 | Hemorrhage | With Backstab on: to keep its debuff up. |
| 27 | Mutilate | Under 5 points. |
| 28 | Hemorrhage | (Under 5 points, or 75 or more energy) and (Garrote has 6 seconds or more, or no Ghostly Strike, or 75 or more energy). |
| 29 | Sinister Strike | Under 5 points, when there is neither Mutilate nor Hemorrhage. |

**The result.** At how many presses of the fight the helper's first fitting rule is the
ability the simulator pressed. "Ticked" has Blade Flurry, Adrenaline Rush, Vanish,
Preparation and Premeditation in a fight switched on.

| Log | Simulator preset | Helper's build | Before 0.6.6 | Defaults | Ticked |
| --- | --- | --- | --- | --- | --- |
| `sim-sub-death-mark.csv` | Subtlety Death Mark (with Slice) | `subDeathMark` | 98 of 114 | 107 | 110 |
| `sim-sub-death-mark-no-slice.csv` | Death Mark no Slice | `subDeathMark` | 96 of 109 | 100 | 103 |
| `sim-hemo-seal-fate.csv` | Hemo Seal Fate | `hemoSealFate` | 111 of 119 | 112 | 113 |
| `sim-combat-ss.csv` | Combat SS | `combatSwords` | 112 of 115 | 112 | 113 |
| `sim-combat-venom.csv` | Combat Venom | `combatSwords` | 105 of 108 | 106 | 107 |
| `sim-combat-bs.csv` | Combat BS | `combatDaggers` | 88 of 93 | 89 | 90 |
| `sim-asn-muti.csv` | Asn Muti | `mutilate` | 99 of 104 | 99 | 99 |
| `wowsims-log.csv` | Combat SS (the log of 2026-12-07) | `combatSwords` | 114 of 118 | 115 | 116 |

**Changed in 0.6.6 after these replays:**

- Slice and Dice on a Death Mark build follows the talent Improved Slice and Dice
  (rule 21). The simulator never casts it without the talent, on any build; the helper
  keeps it on by default on the other builds, as before (every preset of the simulator
  for them has the talent).
- Hemorrhage at 5 points with 75 or more energy when no finisher is ready (rule 28).
- Premeditation in a fight (rule 18) as a switch, off by default: the game reports it
  usable there (section 6), nobody has cast it there yet.
- Preparation by rule 5: 75 energy, Shank in its list, Vanish out of it, Rupture on the
  target for Death Mark. It stays off by default.
- The last-seconds Eviscerate from 3 points on Combat too (rule 23).

**Differs on purpose, not changed:**

- **Cooldowns are the player's.** Blade Flurry, Adrenaline Rush, Vanish and Preparation
  are off until ticked, Premeditation in a fight too. Each is one or two presses of a
  fight. With Vanish ticked the helper asks for it at once, the simulator one second
  into a fight it opens out of stealth: one press in every log.
- **Adrenaline Rush** came at 80 to 90 energy right after the first Slice and Dice in
  the Combat logs. Rule 11 says 50 or less; the press most likely comes from rule 8,
  which casts every cooldown without a rule of its own. The helper keeps 50 or less.
- **The last seconds.** The simulator has one rule for the end of a fight: Eviscerate
  from 3 points in the last 6 seconds, not on a Death Mark build. It still casts Garrote
  and Rupture within the last 13 seconds, and Death Mark 2 seconds before the end. The helper
  stops the bleeds 10 seconds before the end and spends with Eviscerate in the last 7,
  on Death Mark too (the reasons are in the next part). That is 2 to 5 presses of the
  Hemorrhage and Death Mark logs.
- **The opener with a dagger.** With a dagger in the main hand the helper's choice
  "auto" opens with Ambush; the simulator's option is Garrote (Ambush is its other
  option). One press in the Mutilate and Combat BS logs; the opener is a setting.
- **Energy for the next ability.** The helper shows what comes next also when the energy
  for it is not there yet; the simulator presses a cheaper builder then (one Hemorrhage
  at 3 points in the last seconds of the Hemo Seal Fate log).
- **Backstab with Hemorrhage kept up** (rule 25) has no rule in the helper: it builds
  with one of the two.

**Not differences:** the simulator queues its presses. Three times in the Mutilate log
it pressed Eviscerate in the moment Slice and Dice had just run out (its own rule 21
stands above), and three times in the Hemorrhage and Death Mark logs it pressed
Hemorrhage with Garrote at 5.8 to 6.0 seconds, the edge of rule 28, where the helper
says "wait" for Ghostly Strike.

**Builds without a preset.** Plain Hemorrhage (`subHemorrhage`), `assassination` and
`subtlety` without their key talent, and `leveling` have no preset to replay. They are
built by the same code from the same rules, so Shank, Rupture, Ghostly Strike, the
Eviscerate points and the new Hemorrhage rule are the ones checked above.

**Read from the simulator's code:** Slice and Dice lasts (6 + 3 x points) x (1 + 0.15 x
rank of the talent), as in `Tracker.lua`. Garrote needs stealth or the Ghostly Strike
buff. Preparation makes ready again: Cold Blood, Premeditation, Vanish, Ghostly Strike,
Blade Flurry, Adrenaline Rush, Riposte and Shank. Premeditation has no stealth
condition there.

### A target that will die soon (health and the length of the fight)

What the sources say:

- The simulator's list has a condition "Fight About to End": 6 seconds or less remain. Then
  it casts no Rupture and no Slice and Dice, and Eviscerate from 3 points.
  ([default.apl.json][sim-apl])
- Death Mark deals what it stored once, 6 seconds after the cast. If the target dies
  before that, it deals nothing: in the simulator's own note 9 of 72 marks were lost that
  way. Garrote and Rupture count double towards it. ([death_mark.go][sim-dm], [EV-0192][sim-ev])
- Combat: Slice and Dice only with 9 or more seconds left; Eviscerate from 2 points in the
  last 6 seconds. ([sixtysim Combat][sixty-combat])
- Assassination: no new Slice and Dice in the last 14 seconds.
  ([sixtysim Assassination][sixty-assa])
- Rupture only on a target that lives 10 seconds or more. ([Mobalytics][mobalytics], from a
  search snippet only)
- On mobs that die fast: Eviscerate, not Garrote and Rupture. ([Conquest Capped][conquest])
- Own estimate, not from a source: Rupture beats Eviscerate only when the target lives
  another 10 to 13 seconds, and Ghostly Strike with Garrote out of stealth pays back after
  6 to 9 seconds.

What the addon does with it (settings on the Rotation tab; `bleedSeconds` and
`fightSeconds` are shared by every build since 0.5.0, the others belong to the build
because their defaults do):

| Setting | Default | In the target's last N seconds |
| --- | --- | --- |
| `finishSeconds` | 7 with Death Mark (6 until it pays out, 1 global cooldown), 6 otherwise | No Death Mark. Eviscerate from `finishPoints` (3; Combat 2). |
| `bleedSeconds` | 10 | No Garrote out of stealth, no Ghostly Strike or Vanish for it, no Rupture, no Expose Armor. On a build that otherwise never casts Eviscerate, Eviscerate takes Rupture's place. The opener from stealth is not touched. |
| `sliceSeconds` | 6; Combat 9; Assassination 14 | No new Slice and Dice. |
| `fightSeconds` | 0 (learned) | The length of a whole fight, when the player wants to set it. |

0 switches a rule off. The game hides the target's health in combat and gives no "time to
die", so the addon works with health bands whose thresholds are fixed when the list is
built (section 1). A target at full health is taken to last L seconds, and "N seconds
left" becomes "health under N / L percent", rounded. If that is 100% or more the rule
always applies (the list says "always on this kind of target"); under 1% it never does.

L is, in this order: `fightSeconds` when it is not 0; the average learned for this group
and kind of target; a first guess:

| Seconds | normal | elite | boss |
| --- | --- | --- | --- |
| alone | 25 | 60 | 120 |
| party | 12 | 30 | 90 |
| raid | 8 | 30 | 180 |

"boss" is classification `worldboss` or level -1; `elite` and `rareelite` are "elite", so
a dungeon boss starts as an elite. The guesses are guesses, not from a source.

Learning (`Tracker.lua`): a clock starts at the player's first attack on a target and
stops when that target is seen dead (looked at on every refresh and when combat ends). A
fight with another player is not counted. The
time, held between 3 and 900 seconds, moves the average: the first kill counts for a half,
the second for a third, from the fourth on for a fifth. The averages are in
`RogueHelperDB.fights`, are kept by `/rh reset`, shown by `/rh fights` and emptied by
`/rh fights clear`. A target that has already lived longer than L raises L for itself in
steps of a quarter, so the thresholds shrink during a long fight. When L changes,
`Tracker.lua` sends `FIGHT` and the display builds the list again.

Limits:

- It assumes the health falls evenly over the fight.
- The clock runs from the player's own first attack. A target that others had already
  hurt looks short-lived, so the lengths learned in a group lean short. `fightSeconds`
  is the way out.
- When the health cannot be read at all (hidden, and the game has no curves) the rules
  see full health and never fire, except an "always".
- Not yet seen in game: whether the kill is noticed every time, and how good the numbers are.

Since 0.6.0 the whole set of rules has a switch, `useTime` ("Rules by the time the target
has left", shared by every build, on by default). Off, `Under(seconds)` is never true, no
threshold is registered and no health band is compiled. The owner asked to evaluate the
percent from the mob's health before the fight: the game does not give it (health, its
maximum and the percent are hidden out of combat too, section 6), so the thresholds stay
fixed from the learned fight length when the target is selected. Not done: correcting the
length by the target's level against the player's. The fight clock under the icon
(`ns.db.icon.clock`, `Display.Clock`, `Tracker.FightAge`) shows the two numbers the
addon does have: seconds fought and seconds expected.

## 4. Macros

### What the sources say

| Finding | Source | State |
| --- | --- | --- |
| A macro cannot choose by combo points, energy or cooldown. | [Macro how-to][wiki-macro] | Game rule |
| "Even if a spell fails to cast, if it would trigger the GCD, it prevents subsequent /casts in the macro from running." | [Macro how-to][wiki-macro] | From documentation |
| Players report both outcomes for a first line that is on cooldown. | [Wowhead forum][wowhead-fall], [Blizzard forum][bliz-heroic] | Tested in game: the second line does not run (section 6) |
| Ghostly Strike and Garrote on two `/cast` lines did not work. | The owner, in game | Confirmed, cause unknown |
| Riposte is reported to be off the global cooldown, so `Riposte` then the builder works. | Macro collections below (which page said it was not noted) | Reported |
| `/castsequence` can wait forever on a step that cannot be cast. | Blizzard forum posts found in the macro research (the exact thread was not noted) | Reported |
| `[mod:shift]` clashes with other Shift uses on Forever; guides use `[mod:ctrl]`. | [Blizzard forum, mod:shift][bliz-shift], [Rankedboost rogue macros][rb-rogue] | Reported |
| No guide publishes a one-button Ghostly Strike plus Garrote macro. | All macro pages below | Searched |
| Method links Garrote under two spell IDs, 11290 and 462730. | [Method Subtlety macros][method-sub-mac] | Unexplained |

Macro collections read: [foreverwow.com][m1], [wowclassicforever.info][m2],
[classicwowforever.com][m3], [Rankedboost rogue][rb-rogue],
[Rankedboost Subtlety][rb-sub], [Kami Labs][kami], [Method Subtlety][method-sub-mac],
[Method Combat][method-combat], [Skill Capped][skillcapped],
[Blizzard macro thread][bliz-macros].

### What the addon writes, and what to test

| Macro | Body | To test |
| --- | --- | --- |
| `RH Ghostly` | `/castsequence reset=target/combat/8 Ghostly Strike, Garrote` | Works: the fourth test, two fights (section 6). Still to see: does it recover after a miss? |
| `RH Ghostly Ctrl` | `/cast [mod:ctrl] Garrote; Ghostly Strike` | Should simply work. |
| `RH Ghostly Hemo` (removed) | `/cast Ghostly Strike` then `/cast Hemorrhage` | Tested: with Ghostly Strike on cooldown Hemorrhage never fired. Removed from the addon. |
| `RH Riposte` | `/cast Riposte` then `/cast <builder>` | Works: the builder fires when Riposte is not available (section 6, the spec switch), and the macro was reported working in game on 2026-12-09. No Riposte cast from it is in a log yet. |
| `RH Hemorrhage`, `RH Sinister`, `RH Backstab`, `RH Mutilate` | `/startattack` then `/cast <builder>` | One for each builder since 0.4.1. Before that one macro, `RH Builder`, held whichever builder the active spec had. |
| `RH Garrote+`, `RH Cheap Shot+`, `RH Ambush+` | the opener with `/cast [stealth] Premeditation` first | A name of its own since 0.4.1, because only a build with the talent has that line. |

Macros belong to the character and both talent sets share them (section 6). So a macro
whose text depends on the talents has the difference in its name, and the addon lists the
`RH ...` macros it does not use on the active build without changing them.

### Gnome Sequencer (GSE)

GSE presses the next line of a fixed list each time you press its button. It does not look
at combo points, energy or the target, so it cannot follow a priority list. It is not
installed. Rogue sequences for Forever are collected on [WoW Lazy Macros][lazy].
([GSE releases][gse], [GSE on CurseForge][gse-cf])

## 5. Addon development references

Two public Claude Code add-ons about writing WoW addons. Both describe Retail Midnight
(12.0), not Forever. They were read as reference and are **not installed**.

| Repository | Kind | Install |
| --- | --- | --- |
| [DennysOliveira/wow-addon-dev][ref-a] | Plugin | `/plugin marketplace add DennysOliveira/wow-addon-dev` then `/plugin install wow-addon-dev@wow-addon-dev` |
| [TheMizeGuy/wow-addon-dev][ref-b] | Agent Skill | `git clone https://github.com/TheMizeGuy/wow-addon-dev.git "$env:USERPROFILE\.claude\skills\wow-addon-dev"` |

Taken from them: the `C_ActionBar.GetActionInfo` fallback, setting an event handler before
registering events, the "exists:" readings in the probe, and the TOC checks.
Still to check in game: border frames anchored to protected action buttons in combat.

### Poisons and stones (0.6.0): how the Easy Poisons addon does it

Read on 2026-12-08 from the owner's copy of the Easy Poisons addon in the game's addon
folder (data to read, not run). What Rogue Helper took from it:

- A button made from `SecureActionButtonTemplate` with the attributes `type` and `type1`
  = `"macro"` and `macrotext` / `macrotext1` = `/use item:<number>`, then `/use 16` (main
  hand) or `/use 17` (off hand). The click is the player's.
- A third line `/click StaticPopup1Button1` presses "Yes" when the game asks before it
  replaces what is on the weapon. Easy Poisons has this on by default (`autoReplace`), and
  so has Rogue Helper (`ns.db.poisons.confirm`). It presses whatever question is open.
- Attributes, size, place, shown or hidden: only out of combat, redone on
  `PLAYER_REGEN_ENABLED`. A frame that holds a secure button is protected too.
- What is on the weapons: the global `GetWeaponEnchantInfo()` gives, for the main hand and
  then the off hand, has / milliseconds left / charges / enchant number.
- The bags: `C_Container.GetContainerNumSlots(bag)` and `GetContainerItemInfo(bag, slot)`
  (a table with `itemID`, `stackCount`, `iconFileID`, `hyperlink`), bags 0 to 4.

Item numbers in `Poisons.lua`, best first. The poisons are as Easy Poisons lists them;
the stones are from memory and **not checked** on this game version, so an item is also
known by its English name, and the higher item level wins.

| Kind | Words in the name | Item numbers |
| --- | --- | --- |
| Instant Poison | instant poison | 21927, 8928, 8927, 8926, 6950, 6949, 6947 |
| Deadly Poison | deadly poison | 22054, 22053, 20844, 8985, 8984, 2893, 2892 |
| Wound Poison | wound poison | 22055, 10922, 10921, 10920, 10918 |
| Crippling Poison | crippling poison | 3776, 3775 |
| Mind-numbing Poison | numbing poison | 9186, 6951, 5237 |
| Anesthetic Poison | anesthetic poison | 43237, 21835 |
| Sharpening stone | sharpening stone | 23529, 23528, 18262, 12404, 7964, 2871, 2863, 2862, 23122 (Consecrated: the last choice) |
| Weightstone | weightstone | 28421, 28420, 12643, 7965, 3241, 3240, 3239 |

Added in 0.6.1, after the owner's first look (2026-12-08):

- **Clicks with a key held.** Easy Poisons gives a button one text for each held key:
  `macrotext1` (click), `shift-macrotext1`, `ctrl-macrotext1`, `alt-macrotext1`,
  `ctrl-shift-macrotext1`, `alt-shift-macrotext1`, with `type` and `type1` = `"macro"`,
  and an empty text for a click that does nothing. Rogue Helper has three
  (`Poisons.WAYS`: click, Shift, Ctrl), stored as `main` / `mainShift` / `mainCtrl` and
  `off` / `offShift` / `offCtrl`. A secure button looks for `shift-macrotext1`, then the
  names with a star, then the plain `macrotext`: a click the addon gives no text (Alt,
  the right button) does what the plain click does.
- **A poison and a stone on one weapon.** The owner says WoW Forever allows it. That is
  why each click has a choice of its own. Not known: what `GetWeaponEnchantInfo` gives
  then (it has room for one thing on a hand), and whether the game asks before the second
  goes on. Easy Poisons reads the weapon's tooltip besides (`C_TooltipInfo
  .GetInventoryItem("player", slot)`, lines with the poison's name, the time and
  "N Charges"); Rogue Helper does not yet.
- **Counting what is carried.** Easy Poisons walks the bags and, when that finds nothing,
  asks `C_Item.GetItemCount(item)` for each known item, best first. Rogue Helper does the
  same since 0.6.1, because both buttons showed a red 0 in the owner's first screenshot.
  Whether the bags held Instant and Deadly Poison then is not known.
- **The place.** The icon began 160 pixels and the buttons 230 pixels under the middle of
  the screen, both under frames of other addons on the owner's screen. Now `ns.MIDDLE`
  (`Core.lua`): the icon 60 above the middle, the buttons 20 under it. `ns.db.placed`
  notes that a stored place was moved there once; `/rh middle` does it again.

Added in 0.6.2, after the saved file of 2026-12-08, 17:58:

- **What Easy Poisons does besides `GetWeaponEnchantInfo`.** On this game it does not
  trust that call alone. It reads the weapon's tooltip
  (`C_TooltipInfo.GetInventoryItem("player", slot)`, the `leftText` and `rightText` of
  each line, `TooltipUtil.SurfaceArgs`), takes the time from the tooltip when the call
  gives none, and says "has something on" when the tooltip names a poison. A comment in
  it says `C_Item.GetWeaponEnchantInfo` exists on Forever and does not give the charges
  of a poison, and its code allows for a table as the answer. It also sets
  `*macrotext1`, and counts with `C_Item.GetItemCount(item, false, false)`.
- **What the saved file showed.** In combat `GetWeaponEnchantInfo` gave `false | nil |
  nil | nil | false | nil | nil | nil`: plain, and nothing on either weapon. The cast log
  of 33 minutes held no poison or stone cast. The buttons showed a red "none" and 8
  stones. So it is not known whether a click applies, or whether a stone that is on shows
  in that call.
- **The probe's answer to that.** `Probe.lua` hooks `PreClick` and `PostClick` of the two
  buttons (listening only). `PreClick` notes the hand, the mouse button, the keys held,
  the choice, the item found, the macro text, the count carried and
  `GetWeaponEnchantInfo`; five seconds after `PostClick` one line with the count and the
  weapons "before -> after" and the tooltip lines about a coating goes into
  `RogueProbeDB.weapons` (30 lines). `PostClick` alone is too late for "before": the
  game has done its work by then. `/rprobe` also writes `weapon tooltip, main hand` and
  `weapon tooltip, off hand`: how many lines, how many hidden, and the lines that hold
  "(N word)", "harge" or "oison".
- **The mouseover.** `Poisons.Tip(hand)`: one line for each click with its choice and the
  count carried, red when the bags hold none, then what is on the weapon. A red "!" on
  the button when `Poisons.Missing(hand)` is not empty. The owner had Deadly Poison on
  the off hand's Shift click and no poison in the bags, and nothing showed it.

Seen in game on 2026-12-08: the two buttons appear, can be dragged and keep their place
and their choices, and count the stones (item 2863 or the English name). The red 0 of the
first screenshot was true: no poisons in the bags. To check next: does a click put the
thing on, do the clicks with a key held work, and what the game says is on the weapon
afterwards (the click log above).

Added in 0.6.9, after the click log of 2026-12-09 (25 clicks out of combat, a plain click
set to Instant Poison and Shift + click to a sharpening stone on both hands):

- **A click applies.** The count carried drops by one and `GetWeaponEnchantInfo` turns
  true for that hand. Shift + click works the same way.
- **What `GetWeaponEnchantInfo` gives** for a hand: has, milliseconds left, charges,
  enchant number.

  | On the weapon | has | milliseconds | charges | enchant |
  | --- | --- | --- | --- | --- |
  | nothing | `false` | `nil` | `nil` | `nil` |
  | Instant Poison (item 8927) | `true` | about 1798000 | 150 | 624 |
  | sharpening stone (item 7964) | `true` | about 1798000 | 0 | 483 |
  | the poison, then the stone | `true` | the poison's | 150 | 624 |

  So the call tells one thing on a hand, and with both on it is the poison. The log has
  the stone going on after the poison; the other order is not in it. Charges above 0
  mean a poison, 0 a stone.
- **The weapon's tooltip names both**, the stone first: `Sharpened +6 (30 min)` and
  `Instant Poison V (30 min) (150 |4Charge:Charges;)`. The time is in whole minutes.
  The word for a weightstone is not known.
- **What the addon does with that** (`Poisons.OnWeapon`): the names, and the stone under
  a poison, come from the tooltip; the time to the second and the charges come from the
  call, for the part it tells. A plain `false` from the call means nothing is on,
  whatever the tooltip says. Each hand has a second button for its stone, and a button
  shows its own part.
- **Clicks that did nothing.** Some clicks made one to four seconds after another
  changed nothing. Most likely the cast of the one before was still running; that is an
  inference, the log does not say why.
- Still not known: whether the game asks before a stone joins a poison (the buttons
  pressed "Yes" by themselves in that log), what the call tells when the stone went on
  first, and whether the tooltip of a weapon can be read in combat with something on it.

Added in 0.6.3 and 0.6.4, for the "Look" of the Display tab. Read as data from the
EllesmereUI suite in the owner's addon folder (version 10.0.8):

- **Font.** `EllesmereUI.GetFontPath(addonKey)` gives the path of the chosen font (no
  key: the font for everything, "Expressway" at first).
  `EllesmereUI.GetFontOutlineFlag(addonKey)` gives `"OUTLINE, SLUG"`,
  `"THICKOUTLINE, SLUG"` or `""` (none, or a shadow). That addon tests a font file with
  `pcall(probe.SetFont, probe, path, 12, "")` and counts everything but `false` as
  loaded; a file can fail on a fresh game start and load later. `ns.StyleText` follows
  the same test.
- **Colour.** `EllesmereUI.ELLESMERE_GREEN` is a table with `r`, `g`, `b`: the accent.
- **Its action buttons.** A black border, "thin", and the icon cropped by 5.5 percent at
  first (`EllesmereUIActionBars.lua`, the defaults). So a copy of its buttons is a black
  line of one pixel, which next to the helper's own cropped icon is no change to the eye
  (the owner's report on 0.6.3). The helper's looks add a second, coloured line for that
  reason; it is not what that addon draws.
- **Pixels.** That addon sets the UI scale to `768 / screen height`, where one unit is
  one screen pixel. One pixel in a frame's units is `768 / screen height / effective
  scale` (`GetPhysicalScreenSize`, `GetEffectiveScale`); `ns.Pixel` uses that.
- The helper calls only `GetFontPath()` and `GetFontOutlineFlag()`, through `ns.Call`,
  and reads the three numbers of the colour. It changes nothing in that addon.

Added in 0.6.5, for the settings window in the looks. None of this was read from this
client's files (the game's interface code is not on disk as text): it is how the
Mainline interface code is remembered, and the code is written not to depend on it.

- `UIPanelButtonTemplate`: three pictures (`Left`, `Middle`, `Right`), a highlight
  picture, and the font objects `GameFontNormal`, `GameFontHighlight`,
  `GameFontDisable` for the states of its text. Its scripts swap the pictures' files on
  a press; they are not known to touch alpha. A button applies the font object of its
  state again when the state changes, which is why a font set on the text itself would
  not last.
- `UICheckButtonTemplate`: normal, pushed, highlight, checked and disabled-checked
  pictures (`GetCheckedTexture`, `GetDisabledCheckedTexture`).
- `BasicFrameTemplateWithInset`: pictures on the frame, the child frames `NineSlice`
  and `Inset` (older clients: border pictures on the frame itself), and `CloseButton`.
- Other addons that reskin the game's frames make template pictures invisible with
  `SetAlpha(0)` or take the texture away. The helper uses alpha only, so that the
  classic look can put every picture back.
- The helper asks the frame what it holds (`GetRegions`, `GetChildren`,
  `GetObjectType`) and so needs none of the part names above.

### The aggro gauge (0.7.0): what it rests on

Nothing of this was seen in the game by the helper yet; `/rprobe` records the answers
for the target (`docs/TESTING.md`, 0.7.0).

- **The idea** is that of the addon [Aggro Gauge][aggro-gauge]: a gauge on enemy
  nameplates that tells how close one can get, and the threat once the mob fights. Only
  its public description was read. Its licence reserves all rights; the helper's gauge
  is written from scratch and shares nothing with it.
- **The distance at which a mob notices.** The game does not tell it. The rule of the
  first version of the game, as its players measured it: about 20 yards for a mob of
  the player's level, a yard more for each level the mob is above and a yard less for
  each level below, never under 5 and never over 45. Whether WoW Forever keeps that
  rule is not known.
- **The same in stealth (0.7.1).** The game does not tell it. The old game's rule, from
  memory of what players and the server projects that rebuilt that game wrote down:
  a mob notices a stealthed player in front of it at about 10.5 yards less one yard
  for each 100 points of the stealth skill (the highest rank of Stealth at level 60:
  about 7.5 yards), a yard more for each level the mob is above the player and a yard
  less for each level below, less with the talent Master of Deception (taken as 0.6
  yards for each point here), never over about 30. A mob does not notice a stealthed
  player behind it at all, and an addon cannot ask where a mob looks, so the number
  is for the mob's front. No source was read for 0.7.1 and nothing was measured:
  every number is a guess with a correction on the Aggro tab. Not in the rule as the
  helper has it: lower ranks of Stealth, items and talents that add to the stealth
  skill other than Master of Deception, and mobs that see through stealth.
- **The distance to a mob.** The game does not tell it either. It answers "is this
  spell in reach of that unit" (`C_Spell.IsSpellInRange`) and the same for an item
  (`C_Item.IsItemInRange`), also for an item that is not in the bags. Range checks in
  other versions of the game have long used a list of such items, one for each
  distance. The numbers in `Aggro.lua` are from memory of those lists; an item this
  game does not know answers nothing and is left out, and the reach the game itself
  names for the item's spell goes before the number in the list.
- **Threat.** `UnitDetailedThreatSituation("player", unit)` answers tanking, a status,
  the percent of what pulls the mob (100: it turns), the raw percent and a value; all
  of them may be secret in a fight.
- **Nameplates.** `C_NamePlate.GetNamePlateForUnit(unit)`, the unit names
  `nameplate1`.., the events `NAME_PLATE_UNIT_ADDED` and `NAME_PLATE_UNIT_REMOVED`.
- **MF Nameplates** (read as data on 2026-12-09 from a copy in the game's addon folder,
  version 1.4.5; it has no licence file, so nothing of it was copied). What the gauge
  relies on: that addon keeps its frame on the plate under the name `MFFrame`, its
  health bar as `.health` of that frame, and moves the game's own frame under a hidden
  one. It also showed that a secret threat percent can be given to a status bar and to
  a formatted text. If a later version renames those two fields, the gauge falls back
  to the plate itself and still shows.

## 6. What the game showed

Probe samples taken on 2026-12-06 (game 1.60.1, build 71309): three in combat, one in
stealth, one out of combat, and the cast logs of the tests. The table is about combat;
the other two samples follow it.

| Question | Answer in combat |
| --- | --- |
| Combo points | Plain. `GetComboPoints` and `UnitPower` agreed in both samples. After a target change they can differ (see below). |
| Energy | Secret: the value and the percent. The maximum (100) is plain. |
| Target health | Secret: value, maximum and percent. |
| Target GUID, level, classification | Plain alone. In a party the GUID was secret (sample of 2026-12-07, a fight against elites). |
| `IsInGroup`, `IsInRaid` | Plain (the same sample: `true`, `false`). |
| Auras | Not readable. By index: "Auras cannot be accessed when secret while tainted". By name: `nil`. |
| Curve API | `CreateCurve()` + `SetType(Step)` + `AddPoint` works. A secret value through a curve stays secret, and can go to `SetAlpha`. |
| Cooldown table | `startTime` and `duration` are secret. `isActive`, `isEnabled` and `isOnGCD` are plain. |
| `isOnGCD` | `true` while only the global cooldown runs, `false` on a real cooldown (Ghostly Strike), missing on Premeditation and Vanish. Shank: missing in the first sample, `true` in the second, so Shank is on the global cooldown. |
| `C_Spell.IsSpellUsable` | Plain. Garrote was reported usable one second after Ghostly Strike, and not usable without the buff and out of stealth. Ambush, Cheap Shot and Backstab were reported not usable. |
| Premeditation | Reported usable in combat out of stealth, and not held by the global cooldown. |
| Own casts | `UNIT_SPELLCAST_SUCCEEDED` gives a plain spell ID. Seen: Shank 1329549, Hemorrhage 16511, Eviscerate 11299, Ghostly Strike 14278, Stealth 1786, Death Mark 1325756, Rupture 11274, Sap 11297, Garrote 11290 (the same ID from stealth and out of stealth under the Ghostly Strike buff). |
| Action buttons | `.action` is readable on `ActionButton1` and `EABButton1`. `GetActionInfo` exists as a global; `C_ActionBar.GetActionInfo` does not exist. A macro slot returns `"macro", <spell ID>, "spell"`, and `C_ActionBar.GetActionText` gives the macro name. |
| Macro limits | 120 shared, 30 per character. |
| `C_Secrets` | Exists, with `ShouldAurasBeSecret`, `ShouldCooldownsBeSecret` and `ShouldUnitStatsBeSecret` all true in combat. |

What this means for the addon: the design holds. Energy and health go through curves,
combo points are read directly, and the bleed timers must come from casts.

A retracted guess: after the first sample Shank looked like an ability off the global
cooldown (no `isOnGCD` in its cooldown table). The second sample shows `isOnGCD = true` for
Shank. It is on the global cooldown, so there is no "Shank, then builder" macro.

Ghostly Strike, then Garrote, out of stealth, works in game: the second test's cast log has
Ghostly Strike at 20:03:38 and Garrote (11290) at 20:03:40. The log of that test did not
record which button was pressed, so it does not say whether the `RH Ghostly` cast sequence
made those two casts. In the same test Ghostly Strike at 20:03:08 was followed by
Hemorrhage one and two seconds later. The third test shows that this cannot have been
`RH Ghostly Hemo` (see below), so those were separate buttons.

Combo points after a target change: one reading in combat gave `UnitPower = 3` and
`GetComboPoints = 0` with a target present; another gave 1 and 1. With no target
`UnitPower` kept its value and `GetComboPoints` gave 0. The likely meaning: the points sit
on the mob they were built on, `GetComboPoints("player", "target")` answers for the current
target, and `UnitPower` answers for the last one. The addon uses `GetComboPoints`. Not proven.

Since the second test the probe also logs each action button press in a fight or in stealth
(slot, what the slot holds, the macro name) and the combo points before and after every
press and cast, written as `UnitPower/GetComboPoints`.

### Out of combat and in stealth

| Question | Answer |
| --- | --- |
| Energy, target health | Still secret, although `C_Secrets.ShouldUnitStatsBeSecret` is false. |
| Cooldown table | Plain (`duration = 0`, `startTime = 0` when ready). |
| Auras | Readable: the player's first buff came back as a table. |
| `IsSpellUsable` in stealth | Garrote, Cheap Shot and Premeditation usable. Ambush and Backstab not (no dagger in the main hand, most likely). |
| `IsSpellUsable` out of stealth | Garrote and Cheap Shot not usable. |
| Main bar in stealth | It swaps: bonus bar offset 1, `ActionButton1.action` and `EABButton1.action` are 73 instead of 1. |

### The third test: button presses

- `RH Ghostly Hemo` (`/cast Ghostly Strike`, `/cast Hemorrhage`) was pressed about 35 times
  in 9 seconds after Ghostly Strike had been cast. Nothing was cast and the combo points
  did not move, while the game reported Hemorrhage usable. The next cast was Ghostly Strike
  again, 20 seconds after the first. So a second `/cast` line does not run when the first
  ability is on cooldown. The macro was removed.
- Those presses filled the log, so the `RH Ghostly` cast sequence test of the same session
  was lost. The log now counts repeated presses on one line.
- Combo points after a target change, five readings with a target present: a new mob gives
  `GetComboPoints = 0` while `UnitPower` still shows the old count; switching back gives the
  old count from both. With no target `UnitPower` keeps its number and `GetComboPoints` is 0.
  So `GetComboPoints("player", "target")` is the right reading for the current target.
- After Eviscerate `UnitPower` is 0 at the cast event while `GetComboPoints` still shows the
  old count; 0.4 seconds later both are 0.

### The fourth test: the cast sequence

Only `RH Ghostly` (`/castsequence reset=target/combat/8 Ghostly Strike, Garrote`) was used
for the pair, in two fights.

- First fight: a press of slot 62 at 20:34:19 cast Ghostly Strike; Garrote (11290) was cast
  at 20:34:21. Second fight: a press at 20:36:16 cast Ghostly Strike and the press at
  20:36:17 cast Garrote. So the cast sequence works.
- Between the two casts `GetActionInfo` on that slot gave spell 11290 instead of 14278: the
  game reports the step the macro is on. The gold border for Garrote therefore lands on the
  macro's button without extra code.
- Combo points from the log: Shank gave 2 (0 to 2, 2 to 4, 3 to 5), Garrote gave 2 (0 to 2
  from stealth, 3 to 5 and 1 to 3 in combat), Death Mark spent them (4 to 0, 5 to 0).
- The buttons in use: slot 1 Hemorrhage, 2 Shank, 3 Eviscerate, 4 Death Mark, 61 Slice and
  Dice (key Q), 62 `RH Ghostly` (key E), 73 `RH Garrote` (key 1 in stealth).

### Bars and keys: what the tab relies on

| Bar | Action slots | Key commands | State |
| --- | --- | --- | --- |
| Main bar, page 1 | 1-12 | `ACTIONBUTTON1`-`12` | Confirmed (`ActionButton1.action = 1`, presses logged as slots 1 to 4) |
| Main bar in stealth | 73-84 | the same buttons and keys | Confirmed (`ActionButton1.action = 73` in stealth) |
| Bottom left bar | 61-72 | `MULTIACTIONBAR1BUTTON1`-`12` | Confirmed (`MultiBarBottomLeftButton1.action = 61`; Q and E run buttons 1 and 2 and were logged as slots 61 and 62) |

The calls that change buttons and keys (section 1) were found in use in addons installed on
this client, read as data. One of them replaces a spell on a button with its highest rank
by `C_Spell.PickupSpell(id)`, `PlaceAction(slot)`, `ClearCursor()`, so the ID that is picked
up decides the rank. The addon asks `C_Spell.GetSpellInfo(name)` for the ID; which rank
that gives is written down by `/rprobe` ("Garrote asked by name has spell ID"; rank 1 is
703, the rank the owner casts is 11290). `PickupItem` is used by no installed addon, so an
item on a button is only replaced when `C_Item.PickupItem` or `PickupItem` exists.

The probe also records whether each of these functions exists, the binding set in use, the
active talent group, and what the proposed keys run.

### After a spec switch (saved files of 2026-12-07)

The owner reported that changing spec lost the macros and the configuration. What the
saved files showed:

- Nothing was deleted. Every `RH ...` macro was still in the character's macro file, and
  the settings were intact (`subDeathMark` with Premeditation off, `combatSwords` with
  all defaults, the macro options, the fight record of four kills).
- Macros are stored for the character: one list, the same on both talent groups.
- Action bars are stored for each talent group: the addon's two undo records (group 1,
  Combat; group 2, Subtlety) hold different buttons.
- Key bindings are shared: Q, E, R, F, V, G, Z and their Shift forms run the bottom left
  buttons on both.
- "Fill the bars" and "Set the keys" had been pressed on both talent groups; the records of
  what was there before exist. "Put ... back" has not been seen.
- The one `RH Builder` macro held `/cast Hemorrhage`, which Combat cannot cast. That is
  the overwriting: one name, a different text for each spec. Fixed in 0.4.1.
- Combat cast log, about three minutes: `RH Riposte` sat on main button 1 and was pressed
  47 logged times; Sinister Strike (11294) was cast 30 times and Riposte never. So the
  second `/cast` line runs when Riposte is merely not usable. Also seen: Eviscerate 11300,
  Slice and Dice 6774, Blade Flurry 13877, Shank 1329549.

### The party fights of 2026-12-07 (cast log, 13:21 to 13:22)

Two fights against elites of level 51, 21 and 44 seconds, played on 0.4.1.

- **A miss still fires the cast event.** `RH Garrote` from stealth after Premeditation:
  `cast spellID=11290 (Garrote) ... points 2/2 -> 2/2`; a Garrote that hits gives 2.
  Rupture: `cast spellID=11274 (Rupture) ... points 4/4 -> 4/4`, and Death Mark one
  second later spent the 4 points. In both cases the helper had started a bleed timer.
- **What the combo points do around a cast.** The log line reads them at the event and
  0.4 seconds later, as `UnitPower/GetComboPoints`. A builder that hit: `2/2 -> 3/3`. A
  finisher that hit: `0/5 -> 1/1` or `0/5 -> 0/0` (`UnitPower` is already down at the
  event, one point often comes straight back). A miss: no change.
- **What 0.5.1 does with it.** Half a second after a cast of Garrote, Ghostly Strike,
  Rupture or Expose Armor, the timer that cast started is dropped when the combo points
  have not changed since 0.3 seconds before the cast. No verdict at 5 points for a
  builder, at 1 point for a finisher, after a target change, or with hidden combo points.
- **Kills were not counted.** The game took the target away the moment a mob died, so
  `UnitIsDeadOrGhost("target")` was seen once in five fights. With the GUID hidden, the
  old target cannot be asked about. 0.5.1: a fight whose target goes away with no new
  target is a kill; a fight whose target is replaced is a kill when the combat ends within
  2 seconds and nothing else was attacked. A switch in the middle of a pull is not counted.
- **Not explained by the log:** 10 presses of Eviscerate in 10 seconds at 5 points with
  nothing cast. Ghostly Strike was pressed at 4 points and landed at 5; Garrote did not
  follow (the helper asks for Garrote only under 5 points).

### What 0.5.0 does about spec switches (not yet seen in game)

- **Rename.** `EditMacro` with a new name renames a macro in place. In the Mainline
  client an action button points at the macro's place in the list, not at its name, so a
  renamed macro should stay on its button. That is the belief the rename rests on; it has
  not been seen on this client. The addon reads the name back after the call and makes a
  new macro when the rename did not take, and "Fill the bars" places the macro when the
  button did not follow.
- **The line after a switch.** The active talent group is read with
  `C_SpecializationInfo.GetActiveSpecGroup` (the call the undo record already uses). A
  change of that number is what counts as a switch; `ACTIVE_TALENT_GROUP_CHANGED` is
  only one of the signals that make the addon look.
- **Ticks and "mine" per talent group.** They follow the bars, which the saved files
  showed to be per talent group. A list of ticks from 0.4.1 is copied to both groups.
- **Shared settings.** A setting is shared only when its default is the same on every
  build. Blade Flurry and Adrenaline Rush are in that list (off everywhere).

### Still open

1. Settled: a missed cast fires `UNIT_SPELLCAST_SUCCEEDED` (the party fights above).
   Open: the miss check of 0.5.1 in game, and whether a Garrote that misses uses up the
   Ghostly Strike buff.
2. May a border be anchored to a protected action button in combat? No error was reported.
3. Settled: Garrote out of stealth is cast as spell 11290. Spell 462730 was never seen.
4. Settled: the `RH Ghostly` cast sequence works (`RH Ghostly Hemo` does not), and the
   builder line of `RH Riposte` works; the whole macro was reported working in game on
   2026-12-09 (a report, no cast log of it). Open: does the sequence recover after a miss?
5. Settled: the readings out of combat and in stealth are in the table above.
6. Settled: `GetComboPoints` follows the current target.
7. Settled: the main action bar swaps in stealth.
8. The "Bars and keys" tab in game: filling the bars and setting the keys worked, and each
   talent group has its own bars. Open: does a placed spell get the rank the character
   has, and does putting back restore everything?
9. Fight lengths in game. Settled: `IsInGroup` and `IsInRaid` are readable in combat, and
   in a party not every kill was counted (one in five). Open: does 0.5.1 count them, and
   do the thresholds feel right?
10. 0.5.0: does a renamed macro stay on its action button, and does the line in chat come
    once, about a second after a spec switch?

11. The weapon buttons. Settled on 2026-12-08: they appear, keep place and choices, the
    first red 0 was true (no poisons carried), `GetWeaponEnchantInfo` is plain in combat
    with nothing on the weapons, and `C_Secrets.ShouldUnitHealthMaxBeSecret("target")` is
    true in combat. Settled on 2026-12-09 by a click log (section 5, "Added in 0.6.9"):
    a click and a Shift + click apply, `GetWeaponEnchantInfo` reports a poison or a
    stone that is alone, only the poison when both are on, and the tooltip names both.
    Open: Ctrl + click, the four buttons of 0.6.9 in game, the tooltip in combat, the
    word for a weightstone, the other stone item numbers; the same question about
    health out of combat.
13. The looks (Classic, Modern, Like EllesmereUI). Seen on 2026-12-08 with 0.6.3: the
    choice is stored, and one black line of one pixel with another font on size 10 texts
    cannot be told from classic. A screenshot on 0.6.4 showed the settings window in
    the game's own style; 0.6.5 gives the window the look too, and the owner said "it
    works now" (no detail: the points under "Added in 0.6.5" in section 5 held well
    enough that nothing was reported, none was checked one by one). Open with 0.6.4: whether `SetFont` takes the other
    addon's font path and its `OUTLINE, SLUG` flag (the status line `look:` says), and
    how the two-tone edge and the size 12 texts look on the weapon buttons.
12. Settled on 2026-12-08: why the Macros tab said "differs". Every `RH ...` macro had one
    byte more than was written, a line end (byte 10) after the last line. The comparison
    has ignored that since 0.6.0.

## Sources

- [Patch 12.0.0 API changes - Warcraft Wiki][api12]
- [Making a macro - Warcraft Wiki][wiki-macro]
- [Shank - Warcraft Wiki][shank]
- [WoWSims Forever][wowsims]
- [WoWSims Forever: the rogue priority list][sim-apl]
- [WoWSims Forever: Death Mark][sim-dm]
- [WoWSims Forever: evidence note on Death Mark][sim-ev]
- [sixtysim: Subtlety rotation][sixty-sub]
- [sixtysim: Combat rotation][sixty-combat]
- [sixtysim: Assassination rotation][sixty-assa]
- [Timesaver: Subtlety rotation][timesaver]
- [wowtbc.gg: Subtlety guide][wowtbc]
- [Mobalytics: Subtlety guide][mobalytics]
- [Icy Veins: Combat rotation][icy-combat]
- [Method: Subtlety rotation and playstyle][method-sub-rot]
- [Method: Subtlety interface, addons and macros][method-sub-mac]
- [Method: Combat interface, addons and macros][method-combat]
- [Icy Veins: Subtlety rotation][icy-sub]
- [Conquest Capped: Subtlety rotation][conquest]
- [Rankedboost: rogue macros][rb-rogue]
- [Rankedboost: Subtlety macros][rb-sub]
- [Skill Capped: Subtlety macros][skillcapped]
- [Kami Labs: rogue macros][kami]
- [foreverwow.com: rogue macros][m1]
- [wowclassicforever.info: rogue macros][m2]
- [classicwowforever.com: rogue macros][m3]
- [Blizzard forum: every rogue macro for WoW Forever][bliz-macros]
- [Blizzard forum: macroing Shank][bliz-shank]
- [Blizzard forum: mod:shift macros not working][bliz-shift]
- [Blizzard forum: macro using Heroic Strike][bliz-heroic]
- [Wowhead forum: cast one spell then another][wowhead-fall]
- [GSE releases][gse]
- [GSE on CurseForge][gse-cf]
- [WoW Lazy Macros: rogue, Forever][lazy]
- [DennysOliveira/wow-addon-dev][ref-a]
- [TheMizeGuy/wow-addon-dev][ref-b]

[api12]: https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes
[wiki-macro]: https://warcraft.wiki.gg/wiki/HOWTO:_Make_a_Macro
[shank]: https://warcraft.wiki.gg/wiki/Shank
[wowsims]: https://github.com/wowsims/forever
[sim-apl]: https://github.com/wowsims/forever/blob/master/ui/specs/rogue/dps/apls/default.apl.json
[sim-dm]: https://github.com/wowsims/forever/blob/master/sim/rogue/death_mark.go
[sim-ev]: https://github.com/wowsims/forever/blob/master/docs/evidence/EV-0192-death-mark-stores-physical-damage.md
[sixty-sub]: https://sixtysim.com/guides/rogue/subtlety/rotation/
[sixty-combat]: https://sixtysim.com/guides/rogue/combat/rotation/
[sixty-assa]: https://sixtysim.com/guides/rogue/assassination/rotation/
[timesaver]: https://timesaver.gg/guides/wow-forever/rogue/subtlety/rotation
[wowtbc]: https://wowtbc.gg/warcraftforever/class-guides/subtlety-rogue/
[mobalytics]: https://mobalytics.gg/wow-forever/classes/subtlety-rogue-guide
[icy-combat]: https://www.icy-veins.com/wow-forever/combat-rogue-melee-dps-pve-rotation-cooldowns-abilities
[method-sub-rot]: https://www.method.gg/wow-forever/class-guides/subtlety-rogue/rotation-and-playstyle
[method-sub-mac]: https://www.method.gg/wow-forever/class-guides/subtlety-rogue/interface-addons-and-macros
[method-combat]: https://www.method.gg/wow-forever/class-guides/combat-rogue/interface-addons-and-macros
[icy-sub]: https://www.icy-veins.com/wow-forever/subtlety-rogue-melee-dps-pve-rotation-cooldowns-abilities
[conquest]: https://conquestcapped.com/guides/wow-forever/wow-forever-subtlety-rogue-rotation/
[rb-rogue]: https://rankedboost.com/world-of-warcraft/forever/macros/rogue/
[rb-sub]: https://rankedboost.com/world-of-warcraft/forever/macros/rogue/subtlety/
[skillcapped]: https://www.skill-capped.com/wowarticles/forever/guides/subtlety-rogue-pvp-guide/macros/
[kami]: https://kami-labs.fr/en/macros-wow-forever/?classe=rogue
[m1]: https://foreverwow.com/macros/rogue/
[m2]: https://wowclassicforever.info/macros/rogue/
[m3]: https://classicwowforever.com/macros/rogue/
[bliz-macros]: https://us.forums.blizzard.com/en/wow/t/every-rogue-macro-you-will-ever-need-for-wow-forever/2416163
[bliz-shank]: https://us.forums.blizzard.com/en/wow/t/macroing-shank/2423024
[bliz-shift]: https://us.forums.blizzard.com/en/wow/t/forever-modshift-macros-not-working/2405876
[bliz-heroic]: https://us.forums.blizzard.com/en/wow/t/macro-using-heroic-strike/2277639
[wowhead-fall]: https://classic.wowhead.com/forums&topic=181910/cast-one-spell-then-another-until-a-condition-is-met
[gse]: https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/releases
[gse-cf]: https://www.curseforge.com/wow/addons/gse-gnome-sequencer-enhanced-advanced-macros
[lazy]: https://wowlazymacros.com/c/rogue/rogue-forever/372
[aggro-gauge]: https://www.curseforge.com/wow/addons/aggro-gauge

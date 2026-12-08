# Security policy

Please report vulnerabilities privately through GitHub's
[private vulnerability reporting](https://github.com/boudou/roguehelper/security/advisories/new)
rather than a public issue. Include steps to reproduce and the affected version.

Rogue Helper runs inside the game and has no network access. Reports about these areas
are especially welcome:

- **Macros**: any way the addon writes, renames or removes a macro that is not named
  `RH ...`, or changes one in combat.
- **Bars and keys**: any change to an action button or a key binding that did not come
  from a press on the "Bars and keys" tab, or that "Put the bars back" and "Put the keys
  back" cannot undo.
- **The weapon buttons**: any way a click uses an item other than the one chosen for it.
- **Saved variables**: anything written to `RogueHelperDB` or `RogueProbeDB` that names
  another player.

A saved variables file holds your account folder name in its path and may hold unit
identifiers. Remove them before you attach one to an issue.

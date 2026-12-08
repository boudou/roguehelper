// Replays a log of the WoWSims Forever simulator through the helper's priority list and
// prints where the two differ.
//   node sim-replay.js --all                  every log in ../logs, as a table (npm run sims)
//   node sim-replay.js <log> [-v]             one log: the list and the casts that differ
//   node sim-replay.js <log> --preset combatSS "{ useVanish = true }" [-v]
// A log is data: it is only read. Nothing of the simulator runs here.
// The character (talents, weapons) comes from the simulator's preset, found by the log's
// file name or given with --preset. docs/REFERENCES.md, section 3, says how to get a log.
const fs = require('fs'), path = require('path');
const tools = __dirname;
const { lua, lauxlib, lualib, to_luastring } = require(path.join(tools, 'node_modules', 'fengari'));

// The simulator's saved talents (ui/specs/rogue/dps/presets.ts): one digit for each talent,
// in the order of its talent tree, which is the order of TREES in Talents.lua. The weapons
// are what the helper has to know of the preset's gear: a dagger or not, in each hand.
const PRESETS = {
  asnMuti: { file: /asn-muti/, title: 'Asn Muti', talents: '00530311231251031-32030302020103-001', main: 'dagger', off: 'dagger' },
  combatSS: { file: /combat-ss|wowsims-log/, title: 'Combat SS', talents: '00530320201-3200132202012321551', main: 'sword', off: 'sword' },
  combatBS: { file: /combat-bs/, title: 'Combat BS', talents: '005303002-3203030202012321351-005', main: 'dagger', off: 'sword' },
  combatVenom: { file: /combat-venom/, title: 'Combat Venom', talents: '00530320241001-320013220201232115', main: 'sword', off: 'sword' },
  deathMarkNoSlice: { file: /death-mark-no-slice/, title: 'Death Mark no Slice', talents: '005320011-320003-025210231321101151', main: 'sword', off: 'sword' },
  deathMark: { file: /death-mark/, title: 'Death Mark with Slice', talents: '00530301-320003-025210231321101151', main: 'sword', off: 'sword' },
  hemoSealFate: { file: /hemo-seal-fate/, title: 'Hemo Seal Fate', talents: '0053031121135102-02-0052030313210001', main: 'sword', off: 'sword' },
};

// What the simulator presses, by the spell number of its log (the highest ranks).
const NAME = {
  11294: 'Sinister Strike', 11281: 'Backstab', 16511: 'Hemorrhage', 1241584: 'Mutilate', 1329549: 'Shank',
  14278: 'Ghostly Strike', 11300: 'Eviscerate', 6774: 'Slice and Dice', 11275: 'Rupture', 11198: 'Expose Armor',
  1325758: 'Death Mark', 11290: 'Garrote', 11269: 'Ambush', 14183: 'Premeditation', 14185: 'Preparation',
  14177: 'Cold Blood', 13877: 'Blade Flurry', 13750: 'Adrenaline Rush', 1857: 'Vanish',
};
// A talent that gives a spell.
const TALENT_SPELLS = {
  hemorrhage: 'Hemorrhage', ghostlyStrike: 'Ghostly Strike', premeditation: 'Premeditation', preparation: 'Preparation',
  deathMark: 'Death Mark', mutilate: 'Mutilate', coldBlood: 'Cold Blood', bladeFlurry: 'Blade Flurry',
  adrenalineRush: 'Adrenaline Rush', riposte: 'Riposte',
};
const STEALTH = '1787', GHOSTLY_BUFF = '1329326';
// The cooldowns the helper leaves to the player: the table of --all has a column with them ticked.
const COOLDOWNS_ON = '{ useBladeFlurry = true, useAdrenalineRush = true, useVanish = true, usePreparation = true, premeditationInCombat = true }';

const addonDir = path.resolve(tools, '..', 'RogueHelper');
const q = (s) => JSON.stringify(s);
const slash = (p) => p.split(path.sep).join('/');

// The talent trees of Talents.lua: [[ [key, definition ID], ... ], ... ].
function readTrees() {
  const trees = [];
  let inside = false;
  for (const line of fs.readFileSync(path.join(addonDir, 'Talents.lua'), 'utf8').split(/\r?\n/)) {
    if (/^local TREES = \{/.test(line)) { inside = true; continue; }
    if (!inside) continue;
    if (/^\}/.test(line)) break;
    if (/^\s*\{ -- /.test(line)) trees.push([]);
    for (const m of line.matchAll(/\{ "(\w+)", (\d+) \}/g)) trees[trees.length - 1].push([m[1], +m[2]]);
  }
  return trees;
}

function character(preset) {
  const trees = readTrees(), ranks = {}, ids = [];
  preset.talents.split('-').forEach((digits, t) => {
    [...digits].forEach((digit, i) => {
      if (!trees[t] || !trees[t][i]) throw new Error('Talents.lua has no talent ' + (i + 1) + ' in tree ' + (t + 1));
      if (+digit > 0) { ranks[trees[t][i][0]] = +digit; ids.push(`[${trees[t][i][1]}] = ${digit}`); }
    });
  });
  const spells = Object.keys(TALENT_SPELLS).filter((key) => ranks[key]).map((key) => TALENT_SPELLS[key]);
  return { ids, spells, flash: ranks.flashOfSteel || 0 };
}

// The presses of the log, each with what the helper could see just before it.
function readLog(file) {
  let energy = 0, combo = 0, end = 0, maxEnergy = 100, stealth = false, ghostly = false;
  const casts = [], points = [];
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    const m = /^(-?)(\d+):(\d+):(\d+);\[Player \(#1\)\] (.*)$/.exec(line);
    if (!m) continue;
    const t = (m[1] ? -1 : 1) * (+m[2] * 60 + +m[3] + +m[4] / 1000), rest = m[5];
    if (t > end) end = t;
    let g;
    if ((g = /(?:Gained|Spent) [\d.]+ energy from .*\(([\d.]+) --> ([\d.]+)\) of ([\d.]+) total/.exec(rest))) {
      energy = +g[2]; maxEnergy = +g[3];
    } else if ((g = /(?:Gained|Spent) [\d.]+ combo points from .*\(([\d.]+) --> ([\d.]+)\)/.exec(rest))) {
      combo = +g[2]; points.push([t, combo]);
    } else if ((g = /^Aura (gained|faded): \{SpellID: (\d+)\}/.exec(rest))) {
      if (g[2] === STEALTH) stealth = g[1] === 'gained';
      if (g[2] === GHOSTLY_BUFF) ghostly = g[1] === 'gained';
    } else if ((g = /^Casting \{SpellID: (\d+)(, Tag: \d+)?\} \(Cost = ([\d.]+), Cast Time = \w+, GCD = (\d)/.exec(rest)) && NAME[g[1]]) {
      // A finisher carries its points as a Tag. A tagged cast that costs nothing and is off the
      // global cooldown is one hand of Mutilate, not a press.
      if (g[2] && +g[3] === 0 && g[4] === '0') continue;
      casts.push({ t, name: NAME[g[1]], cp: combo, energy: Math.floor(energy), gcd: g[4] !== '0', stealth, ghostly, at: points.length });
    }
  }
  // The points a moment after the press: what the game would show the addon's miss check.
  for (const c of casts) {
    c.after = c.cp;
    for (let i = c.at; i < points.length && points[i][0] <= c.t + 0.45; i++) c.after = points[i][1];
  }
  return { casts, end, maxEnergy };
}

function presetFor(file, name) {
  if (name) {
    if (!PRESETS[name]) throw new Error('no preset ' + name + '; there are ' + Object.keys(PRESETS).join(', '));
    return PRESETS[name];
  }
  const base = path.basename(file);
  const key = Object.keys(PRESETS).find((k) => PRESETS[k].file.test(base));
  if (!key) throw new Error(base + ': the file name tells no preset; give --preset ' + Object.keys(PRESETS).join(' | '));
  return PRESETS[key];
}

// One replay. Returns { build, same, total, pairs: [[count, "sim -> helper"], ...] }.
function replay(file, options) {
  const preset = presetFor(file, options.preset), who = character(preset), log = readLog(file);
  const toc = fs.readFileSync(path.join(addonDir, 'RogueHelper.toc'), 'utf8');
  const files = toc.split(/\r?\n/).map((l) => l.trim()).filter((l) => /\.lua$/i.test(l));
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const setup = `ADDON_DIR = ${q(slash(addonDir) + '/')}
ADDON_FILES = { ${files.map(q).join(', ')} }
TEST_FILTER, TEST_VERBOSE = "", false
VERBOSE, QUIET = ${!!options.verbose}, ${!!options.quiet}
FIGHT, MAX_ENERGY = ${log.end}, ${log.maxEnergy}
PRESET = ${q(preset.title)}
TALENTS = { ${who.ids.join(', ')} }
SPELLS = { ${who.spells.map(q).join(', ')} }
MAIN, OFF, FLASH = ${q(preset.main)}, ${q(preset.off)}, ${who.flash}
SETTINGS = ${options.settings || '{ }'}
CASTS = { ${log.casts.map((c) => `{ t = ${c.t}, name = ${q(c.name)}, cp = ${c.cp}, energy = ${c.energy}, after = ${c.after}, gcd = ${c.gcd}, stealth = ${c.stealth}, ghostly = ${c.ghostly} }`).join(',\n')} }`;
  const run = (what, status) => {
    if (status !== lua.LUA_OK) throw new Error(what + ': ' + lua.lua_tojsstring(L, -1));
  };
  run('setup', lauxlib.luaL_dostring(L, to_luastring(setup)));
  for (const script of [path.join(tools, 'mock.lua'), path.join(tools, 'sim-replay.lua')]) {
    run(script, lauxlib.luaL_loadfile(L, to_luastring(slash(script))));
    run(script, lua.lua_pcall(L, 0, 0, 0));
  }
  const text = (name) => { lua.lua_getglobal(L, to_luastring(name)); return lua.lua_tojsstring(L, -1) || ''; };
  const number = (name) => { lua.lua_getglobal(L, to_luastring(name)); return lua.lua_tonumber(L, -1); };
  return {
    preset: preset.title, build: text('RESULT_BUILD'), same: number('RESULT_SAME'), total: number('RESULT_TOTAL'),
    pairs: text('RESULT_PAIRS').split('\n').filter(Boolean),
  };
}

function main() {
  const args = process.argv.slice(2);
  const options = { verbose: args.includes('-v') };
  const at = args.indexOf('--preset');
  if (at >= 0) options.preset = args[at + 1];
  options.settings = args.find((a) => /^\{/.test(a));
  if (args.includes('--all')) {
    const dir = path.resolve(tools, '..', 'logs');
    const logs = fs.readdirSync(dir).filter((f) => /\.csv$/i.test(f)).sort();
    let failed = false;
    for (const set of [['the defaults', null], ['Blade Flurry, Adrenaline Rush, Vanish, Preparation and Premeditation in a fight ticked', COOLDOWNS_ON]]) {
      console.log('\nWith ' + set[0] + ':\n');
      for (const f of logs) {
        try {
          const r = replay(path.join(dir, f), { quiet: true, settings: set[1] });
          console.log(`${f.padEnd(34)} ${r.preset.padEnd(22)} ${r.build.padEnd(14)} same at ${String(r.same).padStart(3)} of ${String(r.total).padStart(3)}`);
          for (const p of r.pairs) console.log('      ' + p);
        } catch (e) { failed = true; console.log(f.padEnd(34) + ' ' + e.message); }
      }
    }
    process.exit(failed ? 2 : 0);
  }
  const file = args.find((a) => /\.csv$/i.test(a));
  if (!file) { console.error('usage: node sim-replay.js --all | <log.csv> [--preset name] ["{ settings }"] [-v]'); process.exit(2); }
  try { replay(file, options); } catch (e) { console.error(e.message); process.exit(2); }
}
main();

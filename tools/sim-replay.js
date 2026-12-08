// Replays a wowsims log through the helper's priority list and prints where the two differ.
//   node sim-replay.js <simulator log> ["<settings as a Lua table>"] [-v]
//   node sim-replay.js ../logs/wowsims-log.csv "{ useBladeFlurry = true, useAdrenalineRush = true, useVanish = true }"
// The log is data: it is only read. The character (talents, spells, cooldowns) is set up in
// sim-replay.lua, for the Combat Sinister Strike fight of the first log.
const fs = require('fs'), path = require('path');
const tools = __dirname;
const { lua, lauxlib, lualib, to_luastring } = require(path.join(tools, 'node_modules', 'fengari'));
const IDS = new Set(['11294', '11290', '1857', '1329549', '6774', '13750', '14177', '11300', '13877']);
let energy = 0, combo = 0, end = 0;
const casts = [];
for (const line of fs.readFileSync(process.argv[2], 'utf8').split(/\r?\n/)) {
  const m = /^(-?)(\d+):(\d+):(\d+);\[Player \(#1\)\] (.*)$/.exec(line);
  if (!m) continue;
  const t = (m[1] ? -1 : 1) * (+m[2] * 60 + +m[3] + +m[4] / 1000), rest = m[5];
  if (t > end) end = t;
  let g;
  if ((g = /(?:Gained|Spent) [\d.]+ energy from .*\(([\d.]+) --> ([\d.]+)\)/.exec(rest))) energy = +g[2];
  else if ((g = /(?:Gained|Spent) [\d.]+ combo points from .*\(([\d.]+) --> ([\d.]+)\)/.exec(rest))) combo = +g[2];
  else if ((g = /^Casting \{SpellID: (\d+)[,}]/.exec(rest)) && IDS.has(g[1]) && t >= 0)
    casts.push(`{ t = ${t}, id = ${g[1]}, cp = ${combo}, energy = ${Math.floor(energy)} }`);
}
const addonDir = path.resolve(tools, '..', 'RogueHelper');
const toc = fs.readFileSync(path.join(addonDir, 'RogueHelper.toc'), 'utf8');
const files = toc.split(/\r?\n/).map((l) => l.trim()).filter((l) => /\.lua$/i.test(l));
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const q = (s) => JSON.stringify(s);
const setup = `ADDON_DIR = ${q(addonDir.split(path.sep).join("/") + "/")}
ADDON_FILES = { ${files.map(q).join(', ')} }
TEST_FILTER, TEST_VERBOSE = "", false
VERBOSE = ${process.argv.includes('-v')}
FIGHT = ${end}
SETTINGS = ${process.argv[3] && process.argv[3] !== '-v' ? process.argv[3] : '{ }'}
CASTS = { ${casts.join(',\n')} }`;
function run(what, status) { if (status !== lua.LUA_OK) { console.error(what + ': ' + lua.lua_tojsstring(L, -1)); process.exit(2); } }
run('setup', lauxlib.luaL_dostring(L, to_luastring(setup)));
for (const file of [path.join(tools, 'mock.lua'), path.join(tools, 'sim-replay.lua')]) {
  run(file, lauxlib.luaL_loadfile(L, to_luastring(file.split(path.sep).join("/"))));
  run(file, lua.lua_pcall(L, 0, 0, 0));
}

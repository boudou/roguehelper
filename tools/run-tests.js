// Runs the addon outside the game: a Lua VM (fengari), a model of the game
// (mock.lua) and the tests (tests.lua).
//
//   npm test                 every test
//   npm test -- borders      only the tests whose name contains "borders"
//   npm test -- -v           also show what the addon prints to chat

const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');

const addonDir = path.resolve(__dirname, '..', 'RogueHelper');
const toc = fs.readFileSync(path.join(addonDir, 'RogueHelper.toc'), 'utf8');
const files = toc.split(/\r?\n/).map((line) => line.trim()).filter((line) => /\.lua$/i.test(line));

const args = process.argv.slice(2);
const verbose = args.includes('-v');
const filter = args.find((arg) => !arg.startsWith('-')) || '';

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);

function fail(what) {
  console.error(`${what}: ${lua.lua_tojsstring(L, -1)}`);
  process.exit(2);
}

function luaString(text) {
  return '"' + text.replace(/\\/g, '\\\\').replace(/"/g, '\\"') + '"';
}

const setup = [
  `ADDON_DIR = ${luaString(addonDir.replace(/\\/g, '/') + '/')}`,
  `ADDON_FILES = { ${files.map(luaString).join(', ')} }`,
  `TEST_FILTER = ${luaString(filter)}`,
  `TEST_VERBOSE = ${verbose}`,
].join('\n');
if (lauxlib.luaL_dostring(L, to_luastring(setup)) !== lua.LUA_OK) fail('setup');

for (const file of ['mock.lua', 'tests.lua']) {
  const full = path.join(__dirname, file).replace(/\\/g, '/');
  if (lauxlib.luaL_loadfile(L, to_luastring(full)) !== lua.LUA_OK) fail(file);
  if (lua.lua_pcall(L, 0, 0, 0) !== lua.LUA_OK) fail(file);
}

lua.lua_getglobal(L, to_luastring('TEST_FAILURES'));
const failures = lua.lua_tointeger(L, -1);
process.exit(failures === 0 ? 0 : 1);

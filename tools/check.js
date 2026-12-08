// Static checks for the addon: the TOC file and the syntax of every Lua file.
// Run with: npm run check   (in this folder)

const fs = require('fs');
const path = require('path');
const luaparse = require('luaparse');

const addonDir = path.resolve(__dirname, '..', 'RogueHelper');
const addonName = path.basename(addonDir);
const problems = [];

function problem(text) {
  problems.push(text);
}

// --- TOC -------------------------------------------------------------------
const tocPath = path.join(addonDir, addonName + '.toc');
let listed = [];
if (!fs.existsSync(tocPath)) {
  problem(`the TOC file must be named ${addonName}.toc (same as the folder)`);
} else {
  const fields = {};
  for (const raw of fs.readFileSync(tocPath, 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    const field = /^##\s*([^:]+?)\s*:\s*(.*)$/.exec(line);
    if (field) fields[field[1]] = field[2];
    else if (line !== '' && !line.startsWith('#')) listed.push(line);
  }

  if (!fields.Title) problem('TOC: "## Title" is missing');
  if (!fields.Interface) {
    problem('TOC: "## Interface" is missing');
  } else {
    for (const part of fields.Interface.split(',')) {
      if (!/^\d{5,6}$/.test(part.trim())) problem(`TOC: Interface "${part.trim()}" is not a 5 or 6 digit number`);
    }
  }
  for (const key of ['SavedVariables', 'SavedVariablesPerCharacter']) {
    if (!fields[key]) continue;
    for (const name of fields[key].split(',')) {
      if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(name.trim())) problem(`TOC: ${key} "${name.trim()}" is not a Lua name`);
    }
  }
  for (const file of listed) {
    if (!fs.existsSync(path.join(addonDir, file))) problem(`TOC: lists "${file}", which does not exist`);
  }
  if (new Set(listed).size !== listed.length) problem('TOC: a file is listed twice');
}

// --- Lua files ---------------------------------------------------------------
const luaFiles = fs.readdirSync(addonDir).filter((file) => file.toLowerCase().endsWith('.lua'));
for (const file of luaFiles) {
  if (!listed.includes(file)) problem(`${file} is not listed in the TOC, so the game never loads it`);
  const source = fs.readFileSync(path.join(addonDir, file), 'utf8');
  try {
    luaparse.parse(source, { luaVersion: '5.1' });
  } catch (error) {
    problem(`${file}: ${error.message}`);
  }
  // Things this addon must never contain.
  source.split(/\r?\n/).forEach((line, index) => {
    const code = line.replace(/--.*$/, '');
    if (/\bDeleteMacro\s*\(/.test(code)) problem(`${file}:${index + 1}: DeleteMacro - the addon never deletes macros`);
    if (/\bCOMBAT_LOG_EVENT/.test(code)) problem(`${file}:${index + 1}: the combat log is not available to addons`);
  });
}

if (problems.length > 0) {
  console.log(`check: ${problems.length} problem(s)`);
  for (const text of problems) console.log('  - ' + text);
  process.exit(1);
}
console.log(`check: ok - ${luaFiles.length} Lua files parse as Lua 5.1 and the TOC is valid`);

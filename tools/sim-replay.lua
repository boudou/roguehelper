-- Replays the simulator's casts through the helper's priority list (run by sim-replay.js, on mock.lua).
-- At each cast of the log the model of the game gets the log's combo points, energy and time left,
-- and the first rule that fits is compared with what the simulator cast.
-- The character below is the one of logs/wowsims-log.csv: Combat with swords, Vigor (110 energy),
-- Cold Blood, Improved Slice and Dice, Flash of Steel (Shank every 8 seconds). For a log of another
-- build change the talents, the spells, NAME and COOLDOWN here and the spell numbers in sim-replay.js.
-- mock.lua keeps what print gets, so this file writes for itself.
local M = Mock
local function print(text) io.write(tostring(text), string.char(10)) end
M.Reset()
M.Learn("Sinister Strike", "Backstab", "Eviscerate", "Slice and Dice", "Rupture", "Expose Armor", "Kidney Shot",
    "Garrote", "Cheap Shot", "Ambush", "Vanish", "Stealth", "Pick Pocket", "Kick", "Gouge", "Blind", "Sap",
    "Feint", "Evasion", "Sprint", "Shank", "Blade Flurry", "Adrenaline Rush", "Cold Blood")
M.talents = { [135250] = 1, [135245] = 1, [135269] = 3, [135258] = 1, [135254] = 1, [135267] = 5, [135252] = 2, [135270] = 5, [135260] = 3 }
M.weapons[16], M.weapons[17] = "sword", "sword"
M.maxEnergy = 110
local ns = M.LoadAddon()
for key, value in pairs(SETTINGS) do ns.Rotations.Set(key, value) end
ns.Rotations.Set("fightSeconds", FIGHT)
local rotation = ns.Rotations.Build()
print("build: " .. rotation.key .. ", builder " .. rotation.builder)
for i, line in ipairs(ns.Rotations.Describe(rotation)) do print((line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
print("")

local NAME = { [11294] = "Sinister Strike", [11290] = "Garrote", [1857] = "Vanish", [1329549] = "Shank",
    [6774] = "Slice and Dice", [13750] = "Adrenaline Rush", [14177] = "Cold Blood", [11300] = "Eviscerate",
    [13877] = "Blade Flurry" }
local COOLDOWN = { Shank = 7.95, Vanish = 300, ["Adrenaline Rush"] = 300, ["Cold Blood"] = 180, ["Blade Flurry"] = 120 }

local function Expected()
    local list = ns.Rotations.Build()
    local state = ns.Tracker.NewState()
    state.cp, state.energy, state.hp = M.combo, M.energy, M.target.health * 100 / M.target.healthMax
    for i = 1, #list.entries do
        local entry = list.entries[i]
        if not entry.when or entry.when(state) then return entry end
    end
end

local function Do(name)
    M.Cast(name, COOLDOWN[name])
    if name == "Vanish" then M.stealthed = true; M.Fire("UPDATE_STEALTH") end
    if name == "Garrote" then M.stealthed = false; M.Fire("UPDATE_STEALTH") end
end

Do("Blade Flurry")
M.Advance(3)
local start = M.time
M.inCombat = true
M.Fire("PLAYER_REGEN_DISABLED")
local same, other = 0, 0
for i = 1, #CASTS do
    local c = CASTS[i]
    local name = NAME[c.id]
    local wait = start + c.t - M.time
    if wait > 0.002 then M.Advance(wait, 0.01) end
    M.combo, M.energy = c.cp, c.energy
    M.target.health = math.max(1, (FIGHT - c.t) / FIGHT * 1000)
    M.Fire("UNIT_POWER_UPDATE", "player", "ENERGY")
    M.Advance(0.001, 0.001)
    local entry = Expected()
    local shown = ns.SpellName(entry.spell) or entry.spell
    local agree = shown == name
    if agree then same = same + 1 else other = other + 1 end
    if not agree or VERBOSE then
        print(string.format("%6.1f  cp %d  energy %3d  sim: %-16s helper: %s%s%s", c.t, c.cp, c.energy, name, shown,
            entry.wait and " (wait)" or "", agree and "" or "   <-- differs"))
    end
    Do(name)
end
print(string.format("\n%d casts: the helper shows the same ability at %d, another at %d", #CASTS, same, other))
if ns.Tracker.lastError or ns.Display.lastError then print("ERROR " .. tostring(ns.Tracker.lastError or ns.Display.lastError)) end
print("misses counted by the tracker: " .. ns.Tracker.misses)

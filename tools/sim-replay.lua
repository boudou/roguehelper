-- Replays the simulator's presses through the helper's priority list (run by sim-replay.js, on mock.lua).
-- Before each press of the log the model of the game gets what the log had at that moment: combo
-- points, energy, time left, stealth, the Ghostly Strike buff. The first rule of the helper's list
-- that fits is compared with what the simulator pressed, then the press is made.
-- The character comes from sim-replay.js: the talents of the simulator's preset, the spells those
-- talents give, the weapons, the energy bar of the log.
-- mock.lua keeps what print gets, so this file writes for itself.
local M = Mock
local function print(text) io.write(tostring(text), string.char(10)) end
local function say(text) if not QUIET then print(text) end end

M.Reset()
M.Learn("Sinister Strike", "Backstab", "Eviscerate", "Slice and Dice", "Rupture", "Expose Armor", "Kidney Shot",
    "Garrote", "Cheap Shot", "Ambush", "Vanish", "Stealth", "Pick Pocket", "Kick", "Gouge", "Blind", "Sap",
    "Feint", "Evasion", "Sprint", "Shank")
for i = 1, #SPELLS do M.Learn(SPELLS[i]) end
M.talents = TALENTS
M.weapons[16], M.weapons[17] = MAIN, OFF
M.maxEnergy = MAX_ENERGY
local ns = M.LoadAddon()
ns.Rotations.Build()
for key, value in pairs(SETTINGS) do ns.Rotations.Set(key, value) end
ns.Rotations.Set("fightSeconds", FIGHT)
local rotation = ns.Rotations.Build()
RESULT_BUILD = rotation.key
say("simulator preset: " .. PRESET .. "   helper build: " .. rotation.key .. ", builder " .. rotation.builder)
for i, line in ipairs(ns.Rotations.Describe(rotation)) do say((line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
say("")

-- Cooldowns as the logs show them: Shank every 10 seconds, every 8 with five points in Flash of Steel.
local COOLDOWN = { Shank = 10 - 0.4 * FLASH, ["Death Mark"] = 10, ["Ghostly Strike"] = 20, Premeditation = 120,
    Preparation = 600, Vanish = 300, ["Adrenaline Rush"] = 300, ["Cold Blood"] = 180, ["Blade Flurry"] = 120 }
-- What Preparation makes ready again in the simulator (sim/rogue/talents_subtlety.go).
local PREPARED = { "Cold Blood", "Premeditation", "Vanish", "Ghostly Strike", "Blade Flurry", "Adrenaline Rush",
    "Riposte", "Shank" }

local function Expected()
    local list = ns.Rotations.Build()
    local state = ns.Tracker.NewState()
    state.cp, state.energy, state.hp = M.combo, M.energy, M.target.health * 100 / M.target.healthMax
    for i = 1, #list.entries do
        local entry = list.entries[i]
        if not entry.when or entry.when(state) then return entry end
    end
end

-- What the log had before the press.
local function Before(c)
    if M.stealthed ~= c.stealth then M.stealthed = c.stealth; M.Fire("UPDATE_STEALTH") end
    M.ghostlyBuff = c.ghostly
    M.combo, M.energy = c.cp, c.energy
    M.Fire("UNIT_POWER_UPDATE", "player", "ENERGY")
end

-- The helper is asked a moment after the simulator's own time of a press, and the press is then
-- made at that own time. A cooldown or a bleed that ends at the very instant of a press (Death
-- Mark every 10 seconds, Garrote after 27) is over for the simulator, so it must be over here.
local LOOK = 0.02

local function Do(c)
    local gcd = M.gcd
    M.time = M.time - LOOK
    M.Cast(c.name, COOLDOWN[c.name])
    M.time = M.time + LOOK
    -- The model starts the global cooldown at every cast; the log says which spells are off it.
    if not c.gcd then M.gcd = gcd end
    if c.name == "Preparation" then
        for i = 1, #PREPARED do M.cooldowns[PREPARED[i]] = nil end
    end
    -- The points as the simulator had them a moment later: a strike that missed leaves them alone,
    -- and the addon's miss check sees that.
    M.combo = c.after
    M.Fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
end

local start = M.time + 10
local first = 1
while CASTS[first] and CASTS[first].t < 0 do
    local c = CASTS[first]
    local wait = start + c.t - M.time
    if wait > 0.002 then M.Advance(wait, 0.05) end
    Before(c)
    M.Advance(LOOK, 0.01)
    say(string.format("%6.1f  before the fight the simulator casts %s%s", c.t, c.name, c.stealth and " (in stealth)" or " (out of stealth)"))
    Do(c)
    first = first + 1
end
if start - M.time > 0.002 then M.Advance(start - M.time, 0.05) end
M.inCombat = true
M.Fire("PLAYER_REGEN_DISABLED")

local same, total, pairs_, order = 0, 0, {}, {}
for i = first, #CASTS do
    local c = CASTS[i]
    local wait = start + c.t - M.time
    if wait > 0.002 then M.Advance(wait, 0.01) end
    Before(c)
    M.target.health = math.max(1, (FIGHT - c.t) / FIGHT * 1000)
    -- Two presses at one instant (Cold Blood and the finisher): the second is already past its time.
    wait = start + c.t + LOOK - M.time
    M.Advance(wait > 0.002 and wait or 0.001, 0.001)
    local entry = Expected()
    local shown = ns.SpellName(entry.spell) or entry.spell
    local agree = shown == c.name
    total = total + 1
    if agree then
        same = same + 1
    else
        local pair = c.name .. " -> " .. shown .. (entry.wait and " (wait)" or "")
        if not pairs_[pair] then pairs_[pair] = 0; order[#order + 1] = pair end
        pairs_[pair] = pairs_[pair] + 1
    end
    if not agree or VERBOSE then
        say(string.format("%6.1f  cp %d  energy %3d  sim: %-16s helper: %s%s%s", c.t, c.cp, c.energy, c.name, shown,
            entry.wait and " (wait)" or "", agree and "" or "   <-- differs"))
    end
    Do(c)
end

table.sort(order, function(a, b) if pairs_[a] ~= pairs_[b] then return pairs_[a] > pairs_[b] end return a < b end)
local lines = {}
for i = 1, #order do lines[i] = string.format("%3d x  %s", pairs_[order[i]], order[i]) end
RESULT_SAME, RESULT_TOTAL, RESULT_PAIRS = same, total, table.concat(lines, string.char(10))
say(string.format("\n%d presses in the fight: the helper shows the same ability at %d, another at %d", total, same, total - same))
if #lines > 0 then
    say("the simulator's press -> what the helper showed:")
    for i = 1, #lines do say("  " .. lines[i]) end
end
local fault = ns.Tracker.lastError or ns.Display.lastError
if fault then
    RESULT_PAIRS = RESULT_PAIRS .. string.char(10) .. "ERROR " .. tostring(fault)
    print("ERROR " .. tostring(fault))
end
say("misses counted by the tracker: " .. ns.Tracker.misses)

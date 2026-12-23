-- Tests for RogueHelper, run outside the game on top of mock.lua.
-- Every test starts from a fresh game (Mock.Reset) and loads the addon the way
-- the game does. See docs/TESTING.md for what these tests cannot prove.

local M = Mock
local tests = {}

local function test(name, fn) tests[#tests + 1] = { name = name, fn = fn } end

local function eq(actual, expected, what)
    if actual ~= expected then
        error((what or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function ok(condition, what)
    if not condition then error(what or "condition is false", 2) end
end

local function near(actual, expected, what)
    if type(actual) ~= "number" or math.abs(actual - expected) > 0.15 then
        error((what or "value") .. ": expected about " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

---------------------------------------------------------------------------
-- Building a character
---------------------------------------------------------------------------
local TALENT = {
    vigor = 135250, bloodSplatter = 135248, improvedSliceAndDice = 135269, sealFate = 135240,
    mutilate = 135239, coldBlood = 135245, malice = 135252, puncturingWounds = 135249,
    riposte = 135265, flawlessExecution = 138268, bladeFlurry = 135258, adrenalineRush = 135254,
    precision = 135267, opportunity = 135290, premeditation = 135273, serratedBlades = 135282,
    ghostlyStrike = 135284, preparation = 135276, hemorrhage = 135278, bootKnife = 135280,
    deathMark = 142618, masterOfDeception = 135291,
}

local function Talents(ranks)
    M.talents = {}
    for key, rank in pairs(ranks) do
        assert(TALENT[key], "tests: unknown talent " .. key)
        M.talents[TALENT[key]] = rank
    end
end

local BASE_SPELLS = {
    "Sinister Strike", "Backstab", "Eviscerate", "Slice and Dice", "Rupture", "Expose Armor", "Kidney Shot",
    "Garrote", "Cheap Shot", "Ambush", "Vanish", "Stealth", "Pick Pocket", "Kick", "Gouge", "Blind", "Sap",
    "Feint", "Evasion", "Sprint", "Shank",
}

-- A fresh game with a rogue of the given build; the addon is not loaded yet.
local BUILDS = {
    deathMark = function()
        Talents({ malice = 5, opportunity = 5, premeditation = 1, serratedBlades = 3, ghostlyStrike = 1,
            preparation = 1, hemorrhage = 1, bootKnife = 2, deathMark = 1 })
        M.Learn("Hemorrhage", "Ghostly Strike", "Premeditation", "Preparation", "Death Mark")
        M.weapons[16], M.weapons[17] = "sword", "dagger"
    end,
    combatSwords = function()
        Talents({ malice = 2, precision = 5, riposte = 1, bladeFlurry = 1, adrenalineRush = 1, improvedSliceAndDice = 3 })
        M.Learn("Riposte", "Blade Flurry", "Adrenaline Rush")
        M.weapons[16], M.weapons[17] = "sword", "sword"
    end,
    combatDaggers = function()
        Talents({ malice = 5, precision = 5, puncturingWounds = 3, bladeFlurry = 1, adrenalineRush = 1 })
        M.Learn("Blade Flurry", "Adrenaline Rush")
        M.weapons[16], M.weapons[17] = "dagger", "dagger"
    end,
    mutilate = function()
        Talents({ malice = 5, vigor = 1, coldBlood = 1, sealFate = 5, mutilate = 1, bloodSplatter = 1, opportunity = 5 })
        M.Learn("Mutilate", "Cold Blood")
        M.weapons[16], M.weapons[17] = "dagger", "dagger"
        M.maxEnergy = 110
    end,
    hemoSealFate = function()
        Talents({ malice = 5, coldBlood = 1, sealFate = 5, opportunity = 5, ghostlyStrike = 1, hemorrhage = 1 })
        M.Learn("Hemorrhage", "Ghostly Strike", "Cold Blood")
        M.weapons[16], M.weapons[17] = "sword", "sword"
    end,
    leveling = function()
        M.talentsReadable = false
        M.weapons[16] = "sword"
    end,
}

local function Start(build, before)
    M.Reset()
    M.echo = TEST_VERBOSE
    M.Learn(table.unpack(BASE_SPELLS))
    BUILDS[build or "deathMark"]()
    if before then before() end
    return M.LoadAddon()
end

---------------------------------------------------------------------------
-- Looking at the screen
---------------------------------------------------------------------------
local function IsGold(region)
    local c = region._color
    return c ~= nil and c[1] == 1 and c[2] == 0.82 and c[3] == 0.1
end

-- The icon layers that are visible right now.
local function VisibleIcons()
    local found = {}
    if not RogueHelperIcon then return found end
    local textures = M.Regions(RogueHelperIcon, function(r) return r._kind == "Texture" and r._texture ~= nil end)
    for i = 1, #textures do
        if M.EffectiveAlpha(textures[i]) > 0 then found[#found + 1] = textures[i] end
    end
    return found
end

local function LabelOf(texture)
    local regions = texture._parent._regions
    for i = 1, #regions do
        if regions[i]._kind == "FontString" then return regions[i]._text end
    end
end

local function HasBorder(button)
    local edges = M.Regions(button, IsGold)
    for i = 1, #edges do
        if M.EffectiveAlpha(edges[i]) > 0 then return true end
    end
    return false
end

-- One refresh of the display, with almost no time passing.
local function Tick()
    M.Fire("UNIT_POWER_UPDATE", "player", "ENERGY")
    M.Advance(0.001, 0.001)
end

local function Cast(name, cooldown, spellID)
    M.Cast(name, cooldown, spellID)
    M.Advance(1.1)
end

-- What the priority list says for the live values, worked out the slow, plain way.
local function Expected(ns)
    local rotation = ns.Rotations.Build()
    local state = ns.Tracker.NewState()
    state.cp, state.energy, state.hp = M.combo, M.energy, M.target.health * 100 / M.target.healthMax
    for i = 1, #rotation.entries do
        local entry = rotation.entries[i]
        if not entry.when or entry.when(state) then return entry end
    end
end

local function NoErrors(ns)
    for i = 1, #M.printed do
        -- The probe's own summary line counts readings and "errors"; it is checked in the probe tests.
        local line = M.printed[i]
        if string.find(string.lower(line), "error", 1, true) and not string.find(line, "Rogue Probe", 1, true) then
            error("printed: " .. line, 2)
        end
    end
    if ns then
        eq(ns.Display.lastError, nil, "Display.lastError")
        eq(ns.Tracker.lastError, nil, "Tracker.lastError")
    end
end

-- The display shows exactly the expected entry; `buttons` = { [button] = keys }.
local function CheckDisplay(ns, context, buttons)
    local entry = Expected(ns)
    local visible = VisibleIcons()
    if #visible ~= 1 then
        error(context .. ": " .. #visible .. " icon layers visible, expected 1 (" .. entry.spell .. ")", 2)
    end
    local icon = visible[1]
    if icon._texture ~= ns.SpellIcon(entry.spell) or (LabelOf(icon) == "wait") ~= (entry.wait == true) then
        local shown = ns.KeyOfSpellID(icon._texture) or tostring(icon._texture)
        error(context .. ": shows " .. shown .. (LabelOf(icon) == "wait" and " (wait)" or "")
            .. ", expected " .. entry.spell .. (entry.wait and " (wait)" or ""), 2)
    end
    for button, keys in pairs(buttons or {}) do
        local want = ns.db.highlight and keys[entry.spell] == true and not entry.wait
        if HasBorder(button) ~= want then
            error(context .. ": border on " .. button._name .. " is " .. tostring(HasBorder(button))
                .. ", expected " .. tostring(want) .. " (next is " .. entry.spell .. ")", 2)
        end
    end
    return entry
end

local ENERGIES = { 0, 35, 74, 75, 80, 81, 85, 86, 100 }

local function Sweep(ns, context, buttons)
    -- Health out of 1000: low, full, and just under and on every threshold of this rotation.
    local healths = { 100, 1000 }
    local breaks = ns.Rotations.Build().breaks.hp
    for i = 1, #breaks do
        healths[#healths + 1] = breaks[i] * 10 - 1
        healths[#healths + 1] = breaks[i] * 10
    end
    for cp = 0, 5 do
        for _, energy in ipairs(ENERGIES) do
            for _, health in ipairs(healths) do
                M.combo, M.energy, M.target.health = cp, math.min(energy, M.maxEnergy), health
                Tick()
                CheckDisplay(ns, context .. " [cp " .. cp .. ", energy " .. energy .. ", hp " .. health / 10 .. "%]", buttons)
            end
        end
    end
end

local function Fight()
    M.inCombat = true
    M.Fire("PLAYER_REGEN_DISABLED")
end

local SCENARIOS = {
    { "out of combat", function() end },
    { "in stealth", function() M.stealthed = true; M.Fire("UPDATE_STEALTH") end },
    { "in stealth, Premeditation used", function()
        M.stealthed = true
        M.Fire("UPDATE_STEALTH")
        Cast("Premeditation", 120)
    end },
    { "fight, Garrote fresh", function() Fight(); Cast("Garrote") end },
    { "fight, Garrote about to drop", function() Fight(); M.Cast("Garrote"); M.Advance(13) end },
    { "fight, Ghostly Strike buff up", function()
        Fight()
        M.ghostlyBuff = true
        Cast("Ghostly Strike", 20)
    end },
    { "fight, everything on cooldown", function()
        Fight()
        Cast("Premeditation", 120)
        Cast("Garrote")
        M.combo = 4
        Tick()
        Cast("Death Mark", 10)
        Cast("Rupture")
        Cast("Shank", 10)
        Cast("Ghostly Strike", 20)
        if M.known["Blade Flurry"] then Cast("Blade Flurry", 120) end
        if M.known["Cold Blood"] then Cast("Cold Blood", 180) end
    end },
    { "fight with a boss", function()
        Fight()
        M.target.classification, M.target.level = "worldboss", -1
        Cast("Garrote")
    end },
}

local function SweepAll(build, before, after)
    for i = 1, #SCENARIOS do
        local ns = Start(build, before)
        SCENARIOS[i][2]()
        Sweep(ns, SCENARIOS[i][1])
        NoErrors(ns)
        if after then after(ns) end
    end
end

local function HideEverything()
    M.secret = { combo = true, energy = true, health = true, guid = true, usable = true }
end

local function Chat(pattern)
    for i = 1, #M.printed do
        if string.find(M.printed[i], pattern, 1, true) then return M.printed[i] end
    end
end

---------------------------------------------------------------------------
-- Engine
---------------------------------------------------------------------------
test("engine: layers equal a plain run of the priority list", function()
    local ns = Start()
    local Engine = ns.Engine
    local live = {}
    local TOP = 110
    local axes = {
        Engine.CountAxis("cp", 5, function(band) return true, Engine.Plain(band, live.cp, true) end),
        Engine.RangeAxis("energy", { 79.5, 40.5, 40.5, 0, 500 }, TOP,
            function(band) return true, Engine.Plain(band, live.energy / TOP) end),
        Engine.RangeAxis("hp", { 20, 35 }, 100, function(band) return true, Engine.Plain(band, live.hp / 100) end),
    }
    eq(#axes[2].samples, 3, "energy pieces (double, zero and too-high breaks dropped)")
    local entries = {
        { spell = "a", when = function(s) return s.cp >= 5 and s.hp < 20 end },
        { spell = "b", when = function(s) return s.energy <= 40 and s.cp < 2 end },
        { spell = "c", when = function(s) return s.cp >= 3 and s.energy >= 80 end },
        { spell = "d", when = function(s) return s.hp >= 35 and (s.cp == 1 or s.cp == 4) end },
        { spell = "e", when = function(s) return s.cp == 0 end },
        { spell = "f" },
    }
    local layers = Engine.Compile(entries, {}, axes)
    ok(#layers >= 6 and #layers <= 40, "unexpected number of layers: " .. #layers)

    local energies = { 0, 1, 39, 40, 41, 60, 79, 80, 81, 109, 110 }
    local healths = { 0, 1, 19, 19.99, 20, 21, 34, 35, 36, 99, 100 }
    for cp = 0, 5 do
        for _, energy in ipairs(energies) do
            for _, hp in ipairs(healths) do
                live.cp, live.energy, live.hp = cp, energy, hp
                local want
                for i = 1, #entries do
                    if not entries[i].when or entries[i].when(live) then want = entries[i]; break end
                end
                Engine.Read(layers, axes)
                local visible
                for i = 1, #layers do
                    local alpha = 1
                    for a = 1, #axes do alpha = alpha * layers[i].alphas[a] end
                    if alpha == 1 then
                        ok(not visible, "two layers visible at cp " .. cp .. " energy " .. energy .. " hp " .. hp)
                        visible = layers[i]
                    else
                        eq(alpha, 0, "alpha")
                    end
                end
                ok(visible, "no layer visible at cp " .. cp .. " energy " .. energy .. " hp " .. hp)
                eq(visible.entry.spell, want.spell, "winner at cp " .. cp .. " energy " .. energy .. " hp " .. hp)
            end
        end
    end

    -- The game's curves give the same answers as the plain evaluation.
    local checked = 0
    for i = 1, #layers do
        for a = 1, #axes do
            local band = layers[i].bands[a]
            if band then
                ok(band.curve, "band has no curve")
                for x = 0, 1, 0.01 do
                    eq(band.curve:Evaluate(x), Engine.Plain(band, x), "curve at " .. x)
                    checked = checked + 1
                end
                if a == 1 then
                    ok(band.rawCurve, "combo band has no raw curve")
                    for cp = 0, 5 do eq(band.rawCurve:Evaluate(cp), Engine.Plain(band, cp, true), "raw curve at " .. cp) end
                end
            end
        end
    end
    ok(checked > 0, "no band was checked")
end)

test("engine: a list without conditions is one layer without bands", function()
    local ns = Start()
    local axes = { ns.Engine.CountAxis("cp", 5, function() return true, 1 end) }
    local layers = ns.Engine.Compile({ { spell = "x" } }, {}, axes)
    eq(#layers, 1, "layers")
    eq(layers[1].bands[1], nil, "band")
    ns.Engine.Read(layers, axes)
    eq(layers[1].alphas[1], 1, "alpha")
end)

test("engine: an axis that cannot be read is flagged and gives alpha 0", function()
    local ns = Start()
    local axes = { ns.Engine.CountAxis("cp", 5, function() return false end) }
    local layers = ns.Engine.Compile({ { spell = "x", when = function(s) return s.cp > 2 end }, { spell = "y" } }, {}, axes)
    ns.Engine.Read(layers, axes)
    eq(axes[1].failed, true, "failed")
    eq(layers[1].alphas[1], 0, "alpha")
end)

test("engine: curve check", function()
    local ns = Start()
    eq(ns.Engine.curveCheck, "ok", "with curves")
    ns = Start(nil, function() C_CurveUtil = nil end)
    eq(ns.Engine.curveCheck, "this game version has no curves", "without curves")
end)

---------------------------------------------------------------------------
-- Start-up
---------------------------------------------------------------------------
test("start: loads for a rogue without errors", function()
    local ns = Start()
    ok(Chat("loaded. /rh opens the settings"), "no 'loaded' line in chat")
    ok(RogueHelperIcon, "no icon frame")
    ok(RogueHelperMinimapButton, "no minimap button")
    eq(type(SlashCmdList.ROGUEHELPER), "function", "/rh")
    eq(type(SlashCmdList.ROGUEPROBE), "function", "/rprobe")
    eq(type(RogueHelper_OnAddonCompartmentClick), "function", "addon menu click")
    eq(ns.db, RogueHelperDB, "settings table")
    eq(ns.Talents.Summary(), "5/0/15", "talent summary")
    NoErrors(ns)
end)

test("start: another class gets nothing but a message", function()
    M.Reset()
    M.class = "MAGE"
    local ns = M.LoadAddon()
    eq(RogueHelperIcon, nil, "icon")
    eq(RogueHelperMinimapButton, nil, "minimap button")
    SlashCmdList.ROGUEHELPER("")
    ok(Chat("this character is not a rogue."), "no message")
    eq(RogueHelperOptions, nil, "window")
    RogueHelper_OnAddonCompartmentClick(nil, "LeftButton")
    RogueHelper_OnAddonCompartmentClick(nil, "RightButton")
    eq(RogueHelperOptions, nil, "window after the addon menu click")
    NoErrors(ns)
end)

test("start: settings of version 0.1 are carried over", function()
    local ns = Start(nil, function()
        RogueHelperDB = { size = 40, point = "TOP", relPoint = "TOP", x = 1, y = 2, builder = "backstab", rules = {} }
    end)
    eq(ns.db.icon.size, 40, "icon size")
    eq(ns.db.icon.point, "CENTER", "an old place goes to the middle once")
    eq(ns.db.icon.locked, true, "default filled in")
    eq(ns.db.size, nil, "old key")
    eq(ns.db.builder, nil, "old key")
    eq(ns.db.highlight, true, "highlight")
    NoErrors(ns)
end)

test("start: a client in another language", function()
    local ns = Start(nil, function() M.locale = "deDE" end)
    M.combo = 2
    Tick()
    CheckDisplay(ns, "deDE")
    NoErrors(ns)
end)

---------------------------------------------------------------------------
-- Rotations
---------------------------------------------------------------------------
local function Spells(rotation)
    local names = {}
    for i = 1, #rotation.entries do
        names[i] = rotation.entries[i].spell .. (rotation.entries[i].wait and "*" or "")
    end
    return table.concat(names, " ")
end

test("rotation: the Death Mark build", function()
    local ns = Start()
    local rotation = ns.Rotations.Build()
    eq(rotation.key, "subDeathMark", "build")
    eq(rotation.title, "Subtlety - Death Mark", "title")
    eq(rotation.builder, "hemorrhage", "builder")
    eq(rotation.opener, "garrote", "opener")
    eq(Spells(rotation), "premeditation garrote garrote shank eviscerate deathMark eviscerate rupture "
        .. "ghostlyStrike hemorrhage ghostlyStrike* hemorrhage deathMark*", "priority list")
    eq(rotation.values.useEviscerate, false, "Eviscerate off by default")
    eq(rotation.values.useSliceAndDice, false, "Slice and Dice off by default")
    eq(rotation.values.useRupture, true, "Rupture on by default")
    eq(rotation.values.rupturePoints, 4, "Rupture points")
    table.sort(rotation.breaks.energy)
    eq(table.concat(rotation.breaks.energy, " "), "74.5 80.5", "energy thresholds")
    eq(rotation.values.usePreparation, false, "Preparation off by default")
    -- Alone against a normal mob a fight is taken as 25 seconds: 7 seconds are 28%, 10 seconds 40%.
    eq(rotation.fightLength, 25, "fight length")
    table.sort(rotation.breaks.hp)
    eq(table.concat(rotation.breaks.hp, " "), "28 40", "health thresholds")
    for i, line in ipairs(ns.Rotations.Describe(rotation)) do
        ok(string.find(line, "^" .. i .. "%. |cff"), "line " .. i .. " of the description: " .. line)
    end
end)

test("rotation: what the Death Mark build shows, checked by hand", function()
    local ns = Start()
    local function Shows(spell, wait, context)
        Tick()
        local entry = CheckDisplay(ns, context)
        eq(entry.spell, spell, context)
        eq(entry.wait == true, wait == true, context .. " (wait)")
    end
    M.combo, M.energy = 0, 100
    Shows("ghostlyStrike", false, "out of stealth, nothing on the target")

    M.stealthed = true
    M.Fire("UPDATE_STEALTH")
    Shows("premeditation", false, "in stealth")
    Cast("Premeditation", 120)
    M.combo = 2
    Shows("garrote", false, "in stealth after Premeditation")

    M.stealthed = false
    M.Fire("UPDATE_STEALTH")
    Fight()
    Cast("Garrote")
    M.combo, M.energy = 3, 60
    Shows("shank", false, "Shank at 60 energy and 3 points")
    M.combo = 4
    Shows("deathMark", false, "Death Mark at 4 points (Shank needs 3 or fewer with Boot Knife)")
    Cast("Death Mark", 10)
    M.combo = 4
    Shows("rupture", false, "Rupture while Death Mark is on cooldown")
    Cast("Rupture")
    M.combo = 2
    Shows("shank", false, "Shank again")
    Cast("Shank", 10)
    M.combo = 2
    Shows("hemorrhage", false, "builder")
    M.combo = 5
    Shows("deathMark", true, "5 points, Death Mark on cooldown, Rupture up: wait")
    M.energy = 75
    Shows("hemorrhage", false, "the same with 75 energy: Hemorrhage, or the energy runs over")
    M.energy = 60
    M.combo, M.target.health = 3, 100
    Shows("eviscerate", false, "a target with a few seconds left, at 3 points")
    M.target.classification = "worldboss"
    Shows("hemorrhage", false, "a boss at 10% health still has more than 10 seconds")
    NoErrors(ns)
end)

test("rotation: energy is saved for Ghostly Strike when Garrote is about to drop", function()
    local ns = Start()
    Fight()
    M.Cast("Garrote")
    M.Advance(8)
    M.Cast("Shank", 10)
    M.Advance(5)
    near(ns.Tracker.Remaining("garrote"), 5, "Garrote left")
    M.combo, M.energy = 2, 60
    Tick()
    local entry = CheckDisplay(ns, "hold")
    eq(entry.spell, "ghostlyStrike", "hold")
    eq(entry.wait, true, "hold is a wait")
    M.energy = 80
    Tick()
    eq(CheckDisplay(ns, "enough energy").spell, "hemorrhage", "enough energy")
    M.Advance(1.5)
    M.energy = 60
    Tick()
    entry = CheckDisplay(ns, "Garrote under 4 seconds")
    eq(entry.spell, "ghostlyStrike", "Ghostly Strike")
    eq(entry.wait, nil, "now to be pressed")
    M.ghostlyBuff = true
    Cast("Ghostly Strike", 20)
    Tick()
    eq(CheckDisplay(ns, "under the buff").spell, "hemorrhage", "Garrote still up: builder")
    M.Advance(3)
    Tick()
    eq(CheckDisplay(ns, "Garrote gone, buff up").spell, "garrote", "Garrote under the buff")
    NoErrors(ns)
end)

test("rotation: a target that will die soon", function()
    local ns = Start()
    local function Shows(spell, context)
        Tick()
        eq(CheckDisplay(ns, context).spell, spell, context)
    end
    local function Thresholds()
        local list = ns.Rotations.Build().breaks.hp
        table.sort(list)
        return table.concat(list, " ")
    end
    -- Alone against a normal mob: 25 seconds, so 10 seconds is 40% health and 7 seconds 28%.
    M.combo, M.energy = 0, 100
    Shows("ghostlyStrike", "a fresh target: Ghostly Strike for Garrote")
    M.target.health = 390
    Shows("hemorrhage", "under 10 seconds: no Ghostly Strike for a Garrote that cannot pay")
    M.target.health = 1000
    Fight()
    Cast("Garrote")
    M.combo = 4
    Shows("deathMark", "full health, 4 points")
    M.target.health = 390
    Shows("deathMark", "under 10 seconds: Death Mark still pays out")
    Cast("Death Mark", 10)
    M.combo = 4
    Shows("eviscerate", "under 10 seconds, Death Mark on cooldown: Eviscerate instead of Rupture")
    M.target.health = 410
    Shows("rupture", "more than 10 seconds: Rupture")
    M.target.health = 270
    M.cooldowns["Death Mark"] = nil
    Shows("eviscerate", "the last 7 seconds: no Death Mark although it is ready")
    M.combo = 3
    Shows("eviscerate", "the last 7 seconds, from 3 points")
    -- As in the simulator's log: Shank comes first, it gives the energy for the Eviscerate.
    M.energy = 60
    Shows("shank", "the last 7 seconds at 3 points and 60 energy: Shank first")
    Cast("Shank", 10)
    M.combo, M.energy = 5, 95
    Shows("eviscerate", "the last 7 seconds, after Shank")
    M.combo = 2
    Shows("hemorrhage", "the last 7 seconds at 2 points")

    -- In a party the same mob is taken as 12 seconds: 58% and 83%.
    M.group = "party"
    eq(Thresholds(), "58 83", "party thresholds")
    M.combo, M.target.health = 3, 570
    Shows("eviscerate", "party, 57% health")
    M.target.health = 590
    Shows("hemorrhage", "party, 59% health")
    -- In a raid 8 seconds: never time for a bleed, and the last 7 seconds start at 88%.
    M.group = "raid"
    eq(Thresholds(), "88", "raid thresholds")
    M.combo, M.target.health = 4, 1000
    M.cooldowns["Death Mark"] = { M.time, 10 }
    Shows("eviscerate", "raid, full health: Rupture never pays")
    ok(string.find(table.concat(ns.Rotations.Describe(ns.Rotations.current), " "),
        "instead of Rupture in the target's last 10 seconds (always on this kind of target)", 1, true), "the list says so")
    M.target.classification = "elite"
    eq(Thresholds(), "23 33", "raid elite: 30 seconds")
    Shows("rupture", "raid elite, full health")
    M.target.classification, M.target.level = "worldboss", -1
    eq(Thresholds(), "4 6", "raid boss: 180 seconds")

    -- The player's own number wins over everything learned or guessed.
    ns.Rotations.Set("fightSeconds", 100)
    eq(Thresholds(), "7 10", "own fight length")
    ns.Rotations.Set("fightSeconds", 0)
    -- 0 seconds switches a rule off.
    M.group, M.target.classification, M.target.level = nil, "normal", 60
    ns.Rotations.Set("bleedSeconds", 0)
    eq(Thresholds(), "28", "bleed rule off")
    ok(not string.find(Spells(ns.Rotations.current), "eviscerate rupture", 1, true), "no Eviscerate in place of Rupture")
    ns.Rotations.Set("finishSeconds", 0)
    eq(Thresholds(), "", "both rules off")
    ok(not string.find(Spells(ns.Rotations.current), "eviscerate", 1, true), "no Eviscerate at all")
    M.combo, M.target.health = 4, 50
    M.cooldowns["Death Mark"] = nil
    Shows("deathMark", "rules off: Death Mark at 5% health")
    NoErrors(ns)

    -- The same with everything hidden: the health goes through a curve.
    ns = Start(nil, HideEverything)
    Fight()
    Cast("Garrote")
    M.combo, M.energy, M.target.health = 3, 100, 270
    Shows("eviscerate", "hidden values, the last 7 seconds")
    M.combo, M.target.health = 4, 390
    Shows("deathMark", "hidden values, under 10 seconds")
    Cast("Death Mark", 10)
    M.combo = 4
    Shows("eviscerate", "hidden values, under 10 seconds, Death Mark on cooldown")
    M.target.health = 410
    Shows("rupture", "hidden values, more than 10 seconds")
    NoErrors(ns)

    -- Combat spends from 3 points in the last 6 seconds, like every build, and stops Slice and
    -- Dice in the last 9.
    ns = Start("combatSwords")
    local rotation = ns.Rotations.Build()
    eq(rotation.values.finishPoints, 3, "combat: points")
    eq(Thresholds(), "24 36", "combat: 6 and 9 seconds of 25")
    Fight()
    Cast("Sinister Strike")
    M.combo, M.energy, M.target.health = 2, 100, 350
    Shows("sinisterStrike", "combat, under 9 seconds: no new Slice and Dice")
    M.target.health = 370
    Shows("sliceAndDice", "combat, more than 9 seconds")
    M.target.health = 230
    Shows("sinisterStrike", "combat, the last 6 seconds at 2 points: one more point")
    M.combo = 3
    Shows("eviscerate", "combat, the last 6 seconds at 3 points")
    eq(Start("mutilate").Rotations.Build().values.sliceSeconds, 14, "assassination: Slice and Dice needs 14 seconds")
    NoErrors(ns)
end)

test("tracker: learns how long targets live", function()
    local ns = Start()
    local T = ns.Tracker
    local function Thresholds()
        local list = ns.Rotations.Build().breaks.hp
        table.sort(list)
        return table.concat(list, " ")
    end
    eq(T.FightLength(), 25, "the guess, alone against a normal mob")
    M.target.classification = "elite"
    eq(T.FightLength(), 60, "the guess for an elite")
    M.group, M.target.level = "party", -1
    eq(T.FightLength(), 90, "the guess for a boss in a party")
    M.group, M.target.classification, M.target.level = nil, "normal", 60
    SlashCmdList.ROGUEHELPER("status")
    ok(Chat("fight length for solo/normal: 25 seconds (a guess, no kill counted yet)"), "status line")

    -- Stealth with a target selected does not start the clock; the first attack does.
    M.Cast("Stealth")
    M.Advance(40)
    eq(T.FightLength(), 25, "no attack yet")
    Fight()
    M.Cast("Hemorrhage")
    M.Advance(15)
    eq(T.FightLength(), 25, "still alive")
    eq(ns.db.fights["solo/normal"], nil, "nothing learned from a living target")
    -- The kill that ends the combat is counted.
    M.target.dead, M.inCombat = true, false
    M.Fire("PLAYER_REGEN_ENABLED")
    near(ns.db.fights["solo/normal"].seconds, 20, "the first kill counts for half: (25 + 15) / 2")
    eq(ns.db.fights["solo/normal"].count, 1, "kills counted")

    -- The next target of that kind is expected to last 20 seconds: 7 seconds are 35%, 10 seconds 50%.
    M.target.dead, M.target.guid = false, "Creature-0-0-0-0-1-B"
    M.Fire("PLAYER_TARGET_CHANGED")
    Tick()
    near(T.FightLength(), 20, "learned length")
    eq(Thresholds(), "35 50", "thresholds follow")
    table.sort(ns.Rotations.current.breaks.hp)
    eq(table.concat(ns.Rotations.current.breaks.hp, " "), "35 50", "the display was told")

    -- A target that outlives the number raises it for itself, in steps of a quarter.
    Fight()
    M.Cast("Hemorrhage")
    M.Advance(22)
    near(T.FightLength(), 25, "22 seconds in: 20 x 1.25")
    M.Advance(10)
    near(T.FightLength(), 39.06, "32 seconds in: 20 x 1.25 x 1.25 x 1.25")
    eq(Thresholds(), "18 26", "thresholds shrink as the fight goes on")
    M.combo, M.energy, M.target.health = 4, 100, 270
    Tick()
    eq(CheckDisplay(ns, "long fight, 27% health").spell, "deathMark", "27% is more than 10 seconds now")
    SlashCmdList.ROGUEHELPER("status")
    ok(Chat("raised to 39 because this target has lived longer"), "status says so")
    -- It dies in combat, with another mob still fighting.
    M.target.dead = true
    Tick()
    near(ns.db.fights["solo/normal"].seconds, 20 + (32 - 20) / 3, "the second kill counts for a third")
    eq(ns.db.fights["solo/normal"].count, 2, "two kills")

    -- A fight with another player is not counted.
    M.target.dead, M.target.guid, M.target.isPlayer = false, "Player-1-0000000A", true
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Cast("Hemorrhage")
    M.Advance(60)
    M.target.dead = true
    Tick()
    eq(ns.db.fights["solo/normal"].count, 2, "a player's death is not a kill")
    M.target.isPlayer = nil

    -- A target that is still alive when the combat ends teaches nothing.
    M.target.dead, M.target.guid = false, "Creature-0-0-0-0-1-C"
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Cast("Hemorrhage")
    M.Advance(5)
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    eq(ns.db.fights["solo/normal"].count, 2, "it got away")
    near(T.FightLength(), 24, "and its clock is gone")

    -- /rh fights shows it, /rh reset keeps it, /rh fights clear forgets it.
    SlashCmdList.ROGUEHELPER("fights")
    ok(Chat("solo/normal: 24 seconds, 2 kill(s)"), "/rh fights")
    SlashCmdList.ROGUEHELPER("reset")
    eq(ns.db.fights["solo/normal"].count, 2, "kept by /rh reset")
    SlashCmdList.ROGUEHELPER("fights clear")
    eq(next(ns.db.fights), nil, "forgotten")
    eq(T.FightLength(), 25, "back to the guess")
    SlashCmdList.ROGUEHELPER("fights")
    ok(Chat("nothing learned yet"), "/rh fights with nothing learned")
    NoErrors(ns)

    -- With the target's GUID hidden the clock belongs to "the target" and stops at a target change.
    ns = Start(nil, HideEverything)
    Fight()
    M.Cast("Hemorrhage")
    M.Advance(10)
    M.target.dead = true
    Tick()
    near(ns.db.fights["solo/normal"].seconds, 17.5, "learned with a hidden GUID")
    M.target.dead = false
    M.Cast("Hemorrhage")
    M.Advance(30)
    M.Fire("PLAYER_TARGET_CHANGED")
    near(ns.Tracker.FightLength(), 17.5, "a new target starts fresh")
    NoErrors(ns)
end)

test("rotation: the other builds", function()
    local ns = Start("combatSwords")
    local rotation = ns.Rotations.Build()
    eq(rotation.key, "combatSwords", "build")
    eq(rotation.builder, "sinisterStrike", "builder")
    eq(rotation.opener, "garrote", "opener (no dagger for Ambush)")
    eq(rotation.values.useSliceAndDice, true, "Slice and Dice")
    -- Blade Flurry and Adrenaline Rush are the player's call: not in the list until ticked.
    eq(Spells(rotation), "garrote shank eviscerate sliceAndDice eviscerate riposte "
        .. "sinisterStrike eviscerate*", "combat swords list")
    eq(rotation.values.useBladeFlurry, false, "Blade Flurry is off")
    eq(rotation.values.useAdrenalineRush, false, "Adrenaline Rush is off")
    local keys = {}
    for i = 1, #rotation.rows do keys[rotation.rows[i].key] = true end
    ok(keys.useBladeFlurry and keys.useAdrenalineRush, "both have a row on the Rotation tab")
    ok(not keys.useColdBlood, "no Cold Blood row without Cold Blood")
    Fight()
    Cast("Sinister Strike")
    Cast("Shank", 10)
    M.combo, M.energy = 2, 40
    Tick()
    eq(CheckDisplay(ns, "combat, cooldowns off").spell, "sliceAndDice", "not Blade Flurry although it is ready")
    ns.Rotations.Set("useBladeFlurry", true)
    ns.Rotations.Set("useAdrenalineRush", true)
    eq(Spells(ns.Rotations.Build()), "garrote bladeFlurry shank eviscerate adrenalineRush sliceAndDice eviscerate "
        .. "riposte sinisterStrike eviscerate*", "combat swords list with both ticked")
    Tick()
    eq(CheckDisplay(ns, "Blade Flurry ticked").spell, "bladeFlurry", "Blade Flurry when ticked")
    Cast("Blade Flurry", 120)
    Cast("Slice and Dice")
    M.combo, M.energy = 1, 40
    Tick()
    eq(CheckDisplay(ns, "Adrenaline Rush ticked").spell, "adrenalineRush", "Adrenaline Rush at low energy")
    NoErrors(ns)

    ns = Start("combatDaggers")
    rotation = ns.Rotations.Build()
    eq(rotation.key, "combatDaggers", "build")
    eq(rotation.builder, "backstab", "builder")
    eq(rotation.opener, "ambush", "opener")
    eq(rotation.values.evisceratePoints, 4, "Eviscerate points with Backstab")

    ns = Start("mutilate")
    rotation = ns.Rotations.Build()
    eq(rotation.key, "mutilate", "build")
    eq(rotation.builder, "mutilate", "builder")
    eq(rotation.values.evisceratePoints, 3, "Eviscerate points with Mutilate")
    eq(rotation.values.useRupture, true, "Rupture with Blood Splatter")
    eq(ns.Tracker.MaxEnergy(), 110, "energy with Vigor")

    ns = Start("hemoSealFate")
    rotation = ns.Rotations.Build()
    eq(rotation.key, "hemoSealFate", "build")
    eq(rotation.builder, "hemorrhage", "builder")

    ns = Start("leveling")
    rotation = ns.Rotations.Build()
    eq(rotation.key, "leveling", "build")
    eq(rotation.builder, "sinisterStrike", "builder")
    eq(ns.Talents.Summary(), nil, "talents unreadable")
    NoErrors(ns)
end)

-- Rules read from the simulator's list and its logs (docs/REFERENCES.md, section 3).
test("rotation: what the simulator's presets do", function()
    local ns = Start()
    local function Shows(spell, wait, context)
        Tick()
        local entry = CheckDisplay(ns, context)
        eq(entry.spell, spell, context)
        eq(entry.wait == true, wait == true, context .. " (wait)")
    end
    local function HasRow(key)
        local rows = ns.Rotations.Build().rows
        for i = 1, #rows do
            if rows[i].key == key then return true end
        end
        return false
    end

    -- Slice and Dice on a Death Mark build goes with its talent.
    eq(ns.Rotations.Build().values.useSliceAndDice, false, "Death Mark without Improved Slice and Dice")
    ns = Start("deathMark", function()
        Talents({ malice = 5, opportunity = 5, premeditation = 1, serratedBlades = 3, ghostlyStrike = 1,
            preparation = 1, hemorrhage = 1, bootKnife = 2, deathMark = 1, improvedSliceAndDice = 3 })
    end)
    local rotation = ns.Rotations.Build()
    eq(rotation.key, "subDeathMark", "still the Death Mark build")
    eq(rotation.values.useSliceAndDice, true, "Death Mark with Improved Slice and Dice")
    ok(string.find(Spells(rotation), " rupture sliceAndDice ghostlyStrike ", 1, true),
        "below Rupture, as in the simulator's list: " .. Spells(rotation))
    Fight()
    Cast("Garrote")
    Cast("Shank", 10)
    M.combo, M.energy = 2, 60
    Shows("sliceAndDice", false, "Slice and Dice at 2 points when it is not up")
    M.combo = 4
    Shows("deathMark", false, "Death Mark comes first at 4 points")
    M.combo = 2
    Cast("Slice and Dice")
    M.combo = 2
    Shows("hemorrhage", false, "Slice and Dice is up: builder")
    ns.Rotations.Set("useSliceAndDice", false)
    ok(not string.find(Spells(ns.Rotations.Build()), "sliceAndDice", 1, true), "and it can be unticked")
    NoErrors(ns)

    -- Premeditation in a fight: only with a switch of its own, off until ticked.
    ns = Start()
    eq(ns.Rotations.Build().values.premeditationInCombat, false, "off by default")
    ok(HasRow("premeditationInCombat"), "a line on the Rotation tab")
    Fight()
    Cast("Garrote")
    M.combo, M.energy = 2, 100
    Shows("hemorrhage", false, "in a fight, the switch off: no Premeditation although the game calls it usable")
    ns.Rotations.Set("premeditationInCombat", true)
    eq(ns.db.shared.premeditationInCombat, true, "stored once for every build")
    Shows("premeditation", false, "in a fight, the switch on")
    ok(string.find(Spells(ns.Rotations.Build()), " shank eviscerate premeditation deathMark ", 1, true),
        "below Shank, above the finishers: " .. Spells(ns.Rotations.Build()))
    M.combo = 4
    Shows("deathMark", false, "not above 3 points")
    M.combo = 2
    Cast("Premeditation", 120)
    M.combo = 2
    Shows("hemorrhage", false, "on cooldown")
    ns.Rotations.Set("usePremeditation", false)
    ok(not string.find(Spells(ns.Rotations.Build()), "premeditation", 1, true), "Premeditation off: no rule at all")
    ok(not HasRow("premeditationInCombat"), "and no line for the fight")
    NoErrors(ns)

    -- Preparation: when Ghostly Strike, Premeditation and Shank are spent, Rupture is on the
    -- target and energy is at 75 or less. A Vanish that is ready does not hold it back.
    ns = Start()
    ns.Rotations.Set("usePreparation", true)
    ns.Rotations.Set("useVanish", true)
    M.stealthed = true
    M.Fire("UPDATE_STEALTH")
    Cast("Premeditation", 120)
    Cast("Garrote")
    M.stealthed = false
    M.Fire("UPDATE_STEALTH")
    Fight()
    M.combo = 4
    Tick()
    Cast("Death Mark", 10)
    Cast("Ghostly Strike", 20)
    M.combo, M.energy = 2, 60
    Shows("shank", false, "Shank is ready: it comes before Preparation")
    Cast("Shank", 10)
    M.combo, M.energy = 2, 60
    Shows("hemorrhage", false, "no Rupture on the target yet: no Preparation")
    M.combo = 4
    Shows("rupture", false, "Rupture")
    Cast("Rupture")
    M.combo, M.energy = 2, 76
    Shows("hemorrhage", false, "76 energy: too much for Preparation")
    M.energy = 75
    Shows("preparation", false, "everything spent, Rupture up, 75 energy, Vanish still ready")
    NoErrors(ns)

    -- At 5 points with the finisher not ready, Hemorrhage from 75 energy.
    ns = Start("hemoSealFate")
    ok(string.find(Spells(ns.Rotations.Build()), " ghostlyStrike* hemorrhage rupture*", 1, true),
        "Hemorrhage before the wait: " .. Spells(ns.Rotations.Build()))
    ns = Start("combatSwords")
    ok(string.find(Spells(ns.Rotations.Build()), " sinisterStrike eviscerate*", 1, true), "only with Hemorrhage")
end)

test("rotation: a setting is kept per build and only when it differs from the default", function()
    local ns = Start()
    ns.Rotations.Build()
    ns.Rotations.Set("deathMarkPoints", 5)
    eq(ns.db.settings.subDeathMark.deathMarkPoints, 5, "stored")
    eq(ns.Rotations.Build().values.deathMarkPoints, 5, "used")
    ns.Rotations.Set("deathMarkPoints", 4)
    eq(ns.db.settings.subDeathMark.deathMarkPoints, nil, "default is not stored")
    ns.Rotations.Set("builder", "sinisterStrike")
    eq(ns.Rotations.Build().builder, "sinisterStrike", "chosen builder")
    ns.Rotations.Set("useEviscerate", true)
    local _, times = string.gsub(Spells(ns.Rotations.Build()), "eviscerate", "")
    eq(times, 2, "Eviscerate lines (dying target + finisher)")
    ns.Rotations.ResetBuild()
    eq(ns.Rotations.Build().builder, "hemorrhage", "back to auto")

    -- Preparation is its own switch, apart from the other cooldowns.
    ok(not string.find(Spells(ns.Rotations.Build()), "preparation", 1, true), "Preparation is off by default")
    ns.Rotations.Set("usePreparation", true)
    ok(string.find(Spells(ns.Rotations.Build()), " preparation shank ", 1, true), "Preparation added, before Shank")
    local energyBreaks = " " .. table.concat(ns.Rotations.Build().breaks.energy, " ") .. " "
    ok(string.find(energyBreaks, " 75.5 ", 1, true), "its energy threshold, got" .. energyBreaks)
    -- Preparation means the same on every build: it is stored once, not with the build.
    eq(ns.db.shared.usePreparation, true, "stored in the shared place")
    eq(ns.db.settings.subDeathMark.usePreparation, nil, "and not with the build")
    ns.Rotations.ResetBuild()
    ok(string.find(Spells(ns.Rotations.Build()), " preparation shank ", 1, true), "the build's defaults leave it")
    ns.Rotations.ResetShared()
    ok(not string.find(Spells(ns.Rotations.Build()), "preparation", 1, true), "Preparation off again")
    -- A stored value of the wrong type is ignored.
    ns.db.settings.subDeathMark.rupturePoints = "many"
    eq(ns.Rotations.Build().values.rupturePoints, 4, "bad value ignored")
end)

test("rotation: follows a dual-spec switch", function()
    local ns = Start()
    ns.Rotations.Build()
    ns.Rotations.Set("deathMarkPoints", 5)
    M.combo = 2
    Tick()
    CheckDisplay(ns, "first spec")
    eq(ns.Rotations.current.key, "subDeathMark", "first spec")

    -- The other spec: combat, and Death Mark is no longer in the spellbook.
    Talents({ malice = 5, precision = 5, riposte = 1, bladeFlurry = 1, adrenalineRush = 1 })
    for _, name in ipairs({ "Death Mark", "Hemorrhage", "Ghostly Strike", "Premeditation", "Preparation" }) do
        M.known[name] = nil
    end
    M.Learn("Riposte", "Blade Flurry", "Adrenaline Rush")
    M.Fire("ACTIVE_TALENT_GROUP_CHANGED")
    M.Fire("SPELLS_CHANGED")
    M.Advance(1)
    Tick()
    local entry = CheckDisplay(ns, "second spec")
    eq(ns.Rotations.current.key, "combatSwords", "second spec")
    eq(entry.spell, "sliceAndDice", "second spec at 2 points")
    eq(ns.Talents.Summary(), "5/8/0", "talent summary")

    BUILDS.deathMark()
    M.Fire("ACTIVE_TALENT_GROUP_CHANGED")
    M.Fire("SPELLS_CHANGED")
    M.Advance(1)
    Tick()
    CheckDisplay(ns, "back on the first spec")
    eq(ns.Rotations.current.key, "subDeathMark", "first spec again")
    eq(ns.Rotations.current.values.deathMarkPoints, 5, "its setting is still there")
    NoErrors(ns)
end)

---------------------------------------------------------------------------
-- Tracker
---------------------------------------------------------------------------
test("tracker: buffs and debuffs are timed from the casts", function()
    local ns = Start("mutilate", function() M.auraMode = "silent" end)
    local T = ns.Tracker
    -- Blood Splatter: Garrote 18 + 9 seconds, Rupture 6 + 2 per point + 6.
    eq(T.Duration("garrote"), 27, "Garrote with Blood Splatter")
    eq(T.Duration("rupture", 4), 20, "Rupture at 4 points")
    eq(T.Duration("rupture", 5), 22, "Rupture at 5 points")
    M.combo = 2
    Tick()
    M.Cast("Garrote", nil, 11290) -- a higher rank, and two combo points
    near(T.Remaining("garrote"), 27, "Garrote")
    M.Cast("Rupture", nil, 11275)
    near(T.Remaining("rupture"), 20, "Rupture")
    M.Advance(19.5)
    ok(T.NewState():Up("rupture"), "Rupture still up")
    ok(not T.NewState():Left("rupture", 3), "Rupture has less than 3 seconds")
    M.Advance(1)
    ok(not T.NewState():Up("rupture"), "Rupture ran out")
    ok(T.NewState():Up("garrote"), "Garrote still up")
    eq(T.auraSource, "cast timers", "aura source")

    ns = Start("combatSwords", function() M.auraMode = "silent" end)
    T = ns.Tracker
    eq(T.Duration("garrote"), 18, "Garrote without Blood Splatter")
    eq(T.Duration("rupture", 5), 16, "Rupture at 5 points without Blood Splatter")
    M.combo = 2
    Tick()
    M.Cast("Slice and Dice")
    near(T.Remaining("sliceAndDice"), (6 + 3 * 2) * 1.45, "Slice and Dice at 2 points with 3 ranks")
    NoErrors(ns)
end)

test("tracker: a finisher whose points are already gone when the cast arrives", function()
    local ns = Start(nil, function() M.auraMode = "silent" end)
    M.combo = 5
    Tick()
    M.combo = 0
    Tick()
    M.Cast("Rupture")
    near(ns.Tracker.Remaining("rupture"), 16, "Rupture at 5 points")

    -- Hidden combo points: the setting's point count is used.
    ns = Start(nil, function() M.auraMode = "silent"; M.secret.combo = true end)
    M.combo = 5
    Tick()
    M.Cast("Rupture")
    near(ns.Tracker.Remaining("rupture"), 14, "Rupture at the setting's 4 points")
    NoErrors(ns)
end)

test("tracker: a strike that misses does not leave a timer behind", function()
    local ns = Start(nil, function() M.auraMode = "silent" end)
    local T = ns.Tracker
    Fight()
    -- As logged in game: Garrote cast at 2 points, the cast event came, the points stayed at 2.
    M.combo = 2
    Tick()
    M.Advance(1)
    M.miss = true
    M.Cast("Garrote")
    near(T.Remaining("garrote"), 18, "the timer starts with the cast")
    M.Advance(0.6)
    eq(T.Remaining("garrote"), 0, "no points gained: the Garrote missed")
    eq(T.misses, 1, "counted")
    SlashCmdList.ROGUEHELPER("status")
    ok(Chat("casts taken for a miss (no change in combo points): 1, the last one Garrote"), "status says so")
    -- A hit gives two points and the timer stays.
    M.miss = false
    M.Cast("Garrote")
    M.Advance(0.6)
    near(T.Remaining("garrote"), 17.4, "a Garrote that hit")
    eq(M.combo, 4, "two points from the hit")

    -- Rupture at 4 points that leaves the 4 points in place.
    M.miss = true
    M.Cast("Rupture")
    near(T.Remaining("rupture"), 14, "the timer starts with the cast")
    M.Advance(0.6)
    eq(T.Remaining("rupture"), 0, "the points were not spent: the Rupture missed")
    M.miss = false
    M.Cast("Rupture")
    M.Advance(0.6)
    near(T.Remaining("rupture"), 13.4, "a Rupture that hit")
    -- The order the game also uses: the points are gone before the cast event.
    M.combo = 5
    Tick()
    M.combo = 0
    Tick()
    M.miss = true
    M.Cast("Rupture")
    M.Advance(0.6)
    near(T.Remaining("rupture"), 15.4, "points that went just before the event are a hit")
    eq(T.misses, 2, "two misses so far")

    -- Ghostly Strike that misses gives no buff.
    M.combo = 1
    Tick()
    M.Advance(1)
    M.Cast("Ghostly Strike", 20)
    M.Advance(0.6)
    eq(T.Remaining("ghostly"), 0, "no buff from a miss")
    eq(T.misses, 3, "three")

    -- Where a hit would look the same, nothing is concluded.
    M.combo = 5
    Tick()
    M.Advance(20)
    M.Cast("Garrote")
    M.Advance(0.6)
    near(T.Remaining("garrote"), 17.4, "at 5 points a Garrote cannot show its points")
    M.combo = 1
    Tick()
    M.Advance(20)
    M.Cast("Rupture")
    M.Advance(0.6)
    near(T.Remaining("rupture"), 7.4, "at 1 point a talent may give the point straight back")
    -- A target change in between: the points now belong to another mob.
    M.combo = 2
    Tick()
    M.Advance(30)
    M.Cast("Garrote")
    M.target.guid = "Creature-0-0-0-0-2-B"
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Advance(0.6)
    M.target.guid = "Creature-0-0-0-0-1-A"
    M.Fire("PLAYER_TARGET_CHANGED")
    near(T.Remaining("garrote"), 17.4, "no verdict after a target change")
    eq(T.misses, 3, "still three")
    NoErrors(ns)

    -- Hidden combo points: there is nothing to read, the timer stays.
    ns = Start(nil, function() M.auraMode = "silent"; M.secret.combo = true end)
    Fight()
    M.combo = 2
    Tick()
    M.miss = true
    M.Cast("Garrote")
    M.Advance(0.6)
    near(ns.Tracker.Remaining("garrote"), 17.4, "hidden points: no verdict")
    eq(ns.Tracker.misses, 0, "none counted")
    NoErrors(ns)
end)

test("tracker: a kill that takes the target away is counted", function()
    -- As in the party of 2026-12-07: the target's GUID is hidden and the game
    -- drops the target the moment the mob dies.
    local ns = Start(nil, function() M.secret.guid = true end)
    local T = ns.Tracker
    M.group, M.target.classification = "party", "elite"
    eq(T.FightLength(), 30, "the guess for an elite in a party")
    Fight()
    M.Cast("Hemorrhage")
    M.Advance(20)
    M.target.exists = false
    M.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.fights["party/elite"].count, 1, "no target any more: the kill")
    near(ns.db.fights["party/elite"].seconds, 25, "(30 + 20) / 2")

    -- Turning to another mob in the middle of the pull is not a kill.
    M.target.exists = true
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Cast("Hemorrhage")
    M.Advance(10)
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Cast("Hemorrhage")
    M.Advance(10)
    eq(ns.db.fights["party/elite"].count, 1, "a switch followed by an attack")
    -- The last mob dies, the game picks another target, the combat ends a moment later.
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Advance(1)
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    eq(ns.db.fights["party/elite"].count, 2, "the end of the combat right after a target change")
    near(ns.db.fights["party/elite"].seconds, 20, "10 seconds, up to the target change: 25 - 15 / 3")

    -- A target change long before the combat ends says nothing.
    Fight()
    M.Cast("Hemorrhage")
    M.Advance(8)
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Advance(5)
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    eq(ns.db.fights["party/elite"].count, 2, "not counted")
    NoErrors(ns)

    -- The same with a GUID that can be read.
    ns = Start()
    Fight()
    M.Cast("Hemorrhage")
    M.Advance(15)
    M.target.exists = false
    M.Fire("PLAYER_TARGET_CHANGED")
    eq(ns.db.fights["solo/normal"].count, 1, "counted with a plain GUID too")
    near(ns.db.fights["solo/normal"].seconds, 20, "(25 + 15) / 2")
    -- A dead target that stays selected is counted once, not again when it is let go.
    M.target.exists, M.target.guid = true, "Creature-0-0-0-0-1-B"
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Cast("Hemorrhage")
    M.Advance(20)
    M.target.dead = true
    Tick()
    eq(ns.db.fights["solo/normal"].count, 2, "seen dead")
    M.target.exists = false
    M.Fire("PLAYER_TARGET_CHANGED")
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    eq(ns.db.fights["solo/normal"].count, 2, "once")
    NoErrors(ns)
end)

test("tracker: Ghostly Strike's buff is spent by Garrote", function()
    local ns = Start(nil, function() M.auraMode = "silent" end)
    M.Cast("Ghostly Strike", 20)
    near(ns.Tracker.Remaining("ghostly"), 7, "buff")
    M.Cast("Garrote")
    eq(ns.Tracker.Remaining("ghostly"), 0, "buff after Garrote")
    near(ns.Tracker.Remaining("garrote"), 18, "Garrote")
end)

test("tracker: the game's own aura data wins when it is shown", function()
    local ns = Start()
    local T = ns.Tracker
    M.auras.target["Garrote"] = { expirationTime = M.time + 5 }
    Tick()
    near(T.Remaining("garrote"), 5, "from the game")
    eq(T.auraSource, "the game's own aura data", "aura source")
    M.auras.target["Garrote"] = nil
    Tick()
    eq(T.Remaining("garrote"), 0, "gone once the game stops showing it")
    -- Right after a cast the aura may not be listed yet: the timer stays.
    M.Cast("Garrote")
    Tick()
    near(T.Remaining("garrote"), 18, "kept right after the cast")
    M.Advance(1)
    Tick()
    eq(T.Remaining("garrote"), 0, "a resisted Garrote is noticed")
    -- An aura without an end time.
    M.auras.player["Slice and Dice"] = { expirationTime = 0 }
    Tick()
    ok(T.Remaining("sliceAndDice") > 600, "no end time")

    ns = Start(nil, function() M.auraMode = "secret" end)
    Tick()
    eq(ns.Tracker.auraSource, "cast timers (the game hides auras here)", "hidden auras")
    NoErrors(ns)
end)

test("tracker: debuffs belong to their target", function()
    local ns = Start(nil, function() M.auraMode = "silent" end)
    local T = ns.Tracker
    M.Cast("Garrote")
    ok(T.NewState():Up("garrote"), "on the first target")
    M.target.guid = "Creature-0-0-0-0-2-B"
    M.Fire("PLAYER_TARGET_CHANGED")
    ok(not T.NewState():Up("garrote"), "not on the second target")
    M.target.guid = "Creature-0-0-0-0-1-A"
    M.Fire("PLAYER_TARGET_CHANGED")
    ok(T.NewState():Up("garrote"), "still on the first target")

    -- Hidden GUIDs: timers cannot be told apart, so a target change drops them.
    ns = Start(nil, function() M.auraMode = "silent"; M.secret.guid = true end)
    T = ns.Tracker
    M.Cast("Garrote")
    ok(T.NewState():Up("garrote"), "up")
    M.Fire("PLAYER_TARGET_CHANGED")
    ok(not T.NewState():Up("garrote"), "dropped on a target change")
end)

test("tracker: cooldowns, whatever the game shows of them", function()
    for _, mode in ipairs({ "full", "secretTimes", "noFlags", "hidden" }) do
        local ns = Start(nil, function() M.cooldownFields = mode end)
        local T = ns.Tracker
        ok(T.NewState():Ready("deathMark"), mode .. ": ready at the start")
        M.Cast("Hemorrhage")
        M.Advance(0.3)
        ok(T.NewState():Ready("deathMark"), mode .. ": the global cooldown does not count")
        M.Cast("Death Mark", 10)
        M.Advance(0.3)
        ok(not T.NewState():Ready("deathMark"), mode .. ": on cooldown right after the cast")
        M.Advance(8)
        ok(not T.NewState():Ready("deathMark"), mode .. ": still on cooldown after 8 seconds")
        M.Advance(2)
        ok(T.NewState():Ready("deathMark"), mode .. ": ready after 10 seconds")
        ok(not T.NewState():Ready("mutilate"), mode .. ": an unknown spell is never ready")
    end
end)

test("tracker: 'can be cast' and procs", function()
    local ns = Start("combatSwords")
    local T = ns.Tracker
    ok(not T.NewState():Proc("riposte"), "no Riposte without a parry")
    M.riposteProc = true
    ok(T.NewState():Proc("riposte"), "Riposte after a parry")
    M.energy = 0
    ok(T.NewState():Proc("riposte"), "Riposte lit up but no energy still counts")
    M.secret.usable = true
    ok(not T.NewState():Proc("riposte"), "hidden answer: a proc is not assumed")
    ok(T.NewState():Can("garrote"), "hidden answer: 'can' is assumed")
    local usable = T.Usable("riposte")
    eq(usable, nil, "Usable with a hidden answer")
end)

test("tracker: a state notices when an answer changes", function()
    local ns = Start()
    local state = ns.Tracker.NewState()
    eq(state:Stealthed(), false, "not stealthed")
    eq(state:Ready("deathMark"), true, "ready")
    ok(not ns.Tracker.Changed(state), "nothing changed")
    M.stealthed = true
    ok(ns.Tracker.Changed(state), "stealth changed")
    eq(state:Stealthed(), false, "the state keeps its answers")
end)

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------
test("display: every situation, values readable", function()
    SweepAll("deathMark")
end)

test("display: every situation, everything hidden by the game", function()
    SweepAll("deathMark", HideEverything, function(ns)
        eq(ns.Tracker.comboMethod, "hidden; read through a curve on GetComboPoints", "combo method")
    end)
end)

test("display: hidden values and curves that refuse a hidden input", function()
    SweepAll("deathMark", function()
        HideEverything()
        M.evaluateRejectsSecrets = true
        M.cooldownFields = "secretTimes"
    end, function(ns)
        eq(ns.Tracker.comboMethod, "hidden; read through UnitPowerPercent (can lag after a target swap)", "combo method")
    end)
end)

test("display: values readable, no curves in the game", function()
    SweepAll("deathMark", function() C_CurveUtil = nil end)
end)

test("display: every situation with Preparation and Vanish switched on", function()
    local function before()
        RogueHelperDB = { settings = { subDeathMark = { usePreparation = true, useVanish = true } } }
    end
    SweepAll("deathMark", before, function(ns)
        eq(ns.Rotations.current.values.usePreparation, true, "Preparation on")
    end)
end)

test("display: the other builds", function()
    SweepAll("combatSwords")
    SweepAll("mutilate", HideEverything)
    SweepAll("hemoSealFate")
    SweepAll("leveling", HideEverything)
end)

test("display: hidden values and no curves - the value is left out, nothing breaks", function()
    local ns = Start(nil, function()
        HideEverything()
        C_CurveUtil = nil
    end)
    for _ = 1, 5 do
        M.combo = 4
        Tick()
    end
    eq(#VisibleIcons(), 1, "visible icon layers")
    ok(ns.Tracker.disabled.cp and ns.Tracker.disabled.energy and ns.Tracker.disabled.hp, "all three left out")
    local status = table.concat(ns.Display.Status(), "\n")
    ok(string.find(status, "could not read 'cp'", 1, true), "status names the missing value")
    ok(string.find(status, "this game version has no curves", 1, true), "status names the curves")
    -- Leaving combat tries again; here the values are readable out of combat.
    M.secret = {}
    M.Fire("PLAYER_REGEN_ENABLED")
    Tick()
    Tick()
    CheckDisplay(ns, "after combat")
    eq(next(ns.Tracker.disabled), nil, "nothing left out")
    NoErrors(ns)
end)

test("display: combo points follow the target, not UnitPower", function()
    local ns = Start()
    M.combo, M.comboUnitPower = 0, 5
    Tick()
    local entry = CheckDisplay(ns, "new target with 0 points")
    ok(not entry.wait, "not waiting at 0 points")
    eq(ns.Tracker.comboMethod, "plain number from GetComboPoints", "combo method")
end)

test("display: hidden without a target, a dead target, or when disabled", function()
    local ns = Start()
    Tick()
    eq(#VisibleIcons(), 1, "with a target")
    M.target.exists = false
    M.Fire("PLAYER_TARGET_CHANGED")
    Tick()
    eq(#VisibleIcons(), 0, "no target")
    eq(RogueHelperIcon:IsShown(), false, "icon frame")
    M.target.exists, M.target.dead = true, true
    Tick()
    eq(#VisibleIcons(), 0, "dead target")
    M.target.dead, M.target.attackable = false, false
    Tick()
    eq(#VisibleIcons(), 0, "friendly target")
    M.target.attackable = true
    Tick()
    eq(#VisibleIcons(), 1, "target again")
    CheckDisplay(ns, "target again")

    SlashCmdList.ROGUEHELPER("off")
    Tick()
    eq(#VisibleIcons(), 0, "/rh off")
    SlashCmdList.ROGUEHELPER("on")
    Tick()
    eq(#VisibleIcons(), 1, "/rh on")

    ns.db.icon.combatOnly = true
    ns.Fire("SETTINGS")
    Tick()
    eq(#VisibleIcons(), 0, "only in combat: out of combat")
    M.stealthed = true
    Tick()
    eq(#VisibleIcons(), 1, "only in combat: in stealth")
    M.stealthed, M.inCombat = false, true
    Tick()
    eq(#VisibleIcons(), 1, "only in combat: in combat")

    ns.db.icon.shown = false
    ns.Fire("SETTINGS")
    Tick()
    eq(#VisibleIcons(), 0, "icon switched off")
    NoErrors(ns)
end)

test("display: unlocking shows something to drag, and the position is saved", function()
    local ns = Start()
    M.target.exists = false
    SlashCmdList.ROGUEHELPER("unlock")
    Tick()
    eq(RogueHelperIcon:IsShown(), true, "icon frame shown while unlocked")
    eq(RogueHelperIcon.placeholder:IsShown(), true, "placeholder")
    RogueHelperIcon:GetScript("OnDragStart")(RogueHelperIcon)
    RogueHelperIcon:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 30, -40)
    RogueHelperIcon:GetScript("OnDragStop")(RogueHelperIcon)
    eq(ns.db.icon.point, "TOPLEFT", "saved point")
    eq(ns.db.icon.x, 30, "saved x")
    SlashCmdList.ROGUEHELPER("lock")
    Tick()
    eq(RogueHelperIcon.placeholder:IsShown(), false, "placeholder after locking")
    eq(RogueHelperIcon:IsShown(), false, "icon frame hidden without a target")
    ns.Display.ResetPosition()
    eq(ns.db.icon.point, "CENTER", "position reset")
    NoErrors(ns)
end)

local function Bars()
    M.actions[1] = { "spell", M.SpellID("Hemorrhage") }
    M.actions[2] = { "spell", 11300 } -- Eviscerate, a higher rank
    M.actions[3] = { "macro", "mine" }
    M.actions[61] = { "spell", M.SpellID("Garrote") }
    M.actions[62] = { "macro", "RH Hemorrhage" }
    M.actions[5] = { "spell", M.SpellID("Shank") }
    M.actions[6] = { "spell", M.SpellID("Ghostly Strike") }
    table.insert(M.macros, { name = "mine", icon = "x", body = "#showtooltip\n/cast Death Mark\n/cast Rupture", perCharacter = false })
    local bartender = CreateFrame("Button", "BT4Button7", UIParent)
    bartender._attributes.action = 61
    local empty = M.ActionButton("ActionButton9", 9)
    return {
        [M.ActionButton("ActionButton1", 1)] = { hemorrhage = true },
        [M.ActionButton("ActionButton2", 2)] = { eviscerate = true },
        [M.ActionButton("MultiBarBottomLeftButton3", 3)] = { deathMark = true, rupture = true },
        [bartender] = { garrote = true },
        [M.ActionButton("ActionButton5", 5)] = { shank = true },
        [M.ActionButton("EABButton6", 6)] = { ghostlyStrike = true },
        [empty] = {},
    }, M.ActionButton("MultiBarRightButton2", 62)
end

test("borders: the gold border is on the buttons that cast the next ability", function()
    for _, hidden in ipairs({ false, true }) do
        local ns = Start(nil, hidden and HideEverything or nil)
        local buttons, macroButton = Bars()
        M.Fire("ACTIONBAR_SLOT_CHANGED", 1)
        M.Advance(0.5)
        ok(string.find(table.concat(ns.Display.Status(), "\n"), "action buttons matched: 6", 1, true), "six buttons matched")
        Sweep(ns, "borders out of combat", buttons)
        Fight()
        Cast("Garrote")
        Sweep(ns, "borders in a fight", buttons)

        -- A macro the addon writes is picked up as soon as it exists.
        eq(HasBorder(macroButton), false, "no macro yet")
        local builder
        for _, macro in ipairs(ns.Macros.List()) do
            if macro.id == "builder" then builder = macro end
        end
        M.inCombat = false
        M.Fire("PLAYER_REGEN_ENABLED")
        ok(ns.Macros.Save(builder), "macro saved")
        M.Advance(0.5)
        buttons[macroButton] = { hemorrhage = true }
        M.inCombat = true
        Sweep(ns, "borders with the builder macro", buttons)

        ns.db.highlight = false
        ns.Fire("SETTINGS")
        Sweep(ns, "borders switched off", buttons)
        NoErrors(ns)
    end
end)

test("borders: a client that only has C_ActionBar.GetActionInfo", function()
    local saved = GetActionInfo
    local passed, problem = pcall(function()
        local ns = Start()
        C_ActionBar.GetActionInfo, GetActionInfo = saved, nil
        local buttons = Bars()
        M.Fire("ACTIONBAR_SLOT_CHANGED", 1)
        M.Advance(0.5)
        M.combo, M.energy = 1, 100
        Fight()
        Cast("Garrote")
        Tick()
        local entry = CheckDisplay(ns, "namespaced GetActionInfo", buttons)
        eq(entry.spell, "hemorrhage", "next ability")
        NoErrors(ns)
    end)
    GetActionInfo, C_ActionBar.GetActionInfo = saved, nil
    if not passed then error(problem, 0) end
end)

---------------------------------------------------------------------------
-- Macros
---------------------------------------------------------------------------
test("macros: which spells a macro can cast", function()
    local ns = Start("combatSwords")
    local function Keys(body)
        local keys = {}
        for key in pairs(ns.MacroSpells(body)) do keys[#keys + 1] = key end
        table.sort(keys)
        return table.concat(keys, " ")
    end
    eq(Keys("#showtooltip\n/cast [stealth] Premeditation\n/cast Garrote"), "garrote premeditation", "two lines")
    eq(Keys("/cast [mod:alt] Kick; [stealth] Cheap Shot; Sinister Strike"), "cheapShot kick sinisterStrike", "clauses")
    eq(Keys("/castsequence reset=target/5 Hemorrhage, Hemorrhage, Eviscerate"), "eviscerate hemorrhage", "sequence")
    eq(Keys("/cast Eviscerate(Rank 8)"), "eviscerate", "rank")
    eq(Keys("/cast !Stealth"), "stealth", "toggle mark")
    eq(Keys("/use 13\r\n/CAST   rupture  "), "rupture", "letter case and spaces")
    eq(Keys("/cast [@mouseover,harm,nodead][] Kick"), "kick", "two condition blocks")
    eq(Keys("/startattack\n/say Garrote\n#showtooltip Rupture"), "", "other commands")
    eq(Keys(""), "", "empty")
end)

local function MacroByName(ns, name)
    for _, macro in ipairs(ns.Macros.List()) do
        if macro.name == name then return macro end
    end
end

test("macros: the list fits the game's limits for every build", function()
    for build in pairs(BUILDS) do
        local ns = Start(build, function() M.Learn("Riposte", "Cold Blood") end)
        ns.db.macros.premeditation, ns.db.macros.pickPocket = true, true
        M.Learn("Premeditation", "Ghostly Strike")
        M.Fire("SPELLS_CHANGED")
        M.Advance(1)
        local list = ns.Macros.List()
        ok(#list >= 8, build .. ": only " .. #list .. " macros")
        local seen, ids = {}, {}
        for _, macro in ipairs(list) do
            ok(type(macro.id) == "string" and not ids[macro.id], macro.name .. ": no id of its own")
            ids[macro.id] = true
            ok(string.sub(macro.name, 1, 3) == "RH ", macro.name .. ": name does not start with RH")
            ok(#macro.name <= 16, macro.name .. ": name too long")
            ok(#macro.body <= 255, macro.name .. ": body too long")
            ok(not seen[macro.name], macro.name .. ": listed twice")
            seen[macro.name] = true
            if macro.name ~= "RH Ghostly" then -- the one two-step pair
                ok(not string.find(macro.body, "/castsequence", 1, true), macro.name .. ": castsequence")
            end
            ok(not string.find(macro.body, "/run", 1, true), macro.name .. ": /run")
            ok(not string.find(macro.body, "/script", 1, true), macro.name .. ": /script")
            ok(type(macro.about) == "string" and #macro.about > 0, macro.name .. ": no description")
        end
        ok(ids.builder and seen["RH Riposte"] and seen["RH Ghostly"] and seen["RH Cold Blood"]
            and seen["RH Garrote+"] and seen["RH Kick"], build .. ": a macro is missing")
        ok(not MacroByName(ns, "RH Riposte").experimental, build .. ": the Riposte macro worked in game")
        -- One name for two texts is what made one talent set overwrite the other's macro.
        ok(not seen["RH Builder"] and not seen["RH Garrote"], build .. ": a name shared between talent sets")
    end
end)

test("macros: the bodies", function()
    local ns = Start()
    eq(MacroByName(ns, "RH Hemorrhage").body, "#showtooltip Hemorrhage\n/startattack\n/cast Hemorrhage", "builder")
    eq(MacroByName(ns, "RH Hemorrhage").id, "builder", "what it is for")
    eq(MacroByName(ns, "RH Builder"), nil, "no macro shared by every build")
    eq(MacroByName(ns, "RH Garrote").body, "#showtooltip Garrote\n/cast [stealth] Pick Pocket\n/cast Garrote", "opener")
    eq(MacroByName(ns, "RH Ghostly").body,
        "#showtooltip\n/startattack\n/castsequence reset=target/combat/8 Ghostly Strike, Garrote", "ghostly")
    ok(not MacroByName(ns, "RH Ghostly").experimental, "the sequence macro worked in game")
    ok(string.find(MacroByName(ns, "RH Ghostly").note, "8 seconds", 1, true), "its catch is still told")
    eq(MacroByName(ns, "RH Ghostly Ctrl").body,
        "#showtooltip\n/startattack\n/cast [mod:ctrl] Garrote; Ghostly Strike", "ghostly with Ctrl")
    ok(not MacroByName(ns, "RH Ghostly Ctrl").experimental, "the Ctrl macro uses nothing doubtful")
    eq(MacroByName(ns, "RH Ghostly Hemo"), nil, "the two-line macro did not work in game and is gone")
    for _, name in ipairs({ "RH Ghostly", "RH Ghostly Ctrl" }) do
        local keys = ns.MacroSpells(MacroByName(ns, name).body)
        ok(keys.ghostlyStrike and keys.garrote, name .. ": the gold border finds both spells")
    end
    eq(MacroByName(ns, "RH Riposte"), nil, "no Riposte macro without Riposte")
    ns.db.macros.premeditation, ns.db.macros.pickPocket = true, false
    eq(MacroByName(ns, "RH Garrote+").body, "#showtooltip Garrote\n/cast [stealth] Premeditation\n/cast Garrote",
        "opener with Premeditation")
    eq(MacroByName(ns, "RH Garrote+").id, "garrote", "still the Garrote opener")
    eq(MacroByName(ns, "RH Garrote"), nil, "with Premeditation it has a name of its own")
    eq(MacroByName(ns, "RH Vanish").body, "#showtooltip Vanish\n/stopattack\n/cast Vanish", "vanish")
end)

test("macros: create, update, pick up - and leave the player's own macros alone", function()
    local ns = Start()
    table.insert(M.macros, { name = "ripo", icon = "x", body = "/cast Riposte", perCharacter = false })
    table.insert(M.macros, { name = "RHx", icon = "x", body = "/dance", perCharacter = true })
    table.insert(M.macros, { name = "RH Kick", icon = "x", body = "/cast Kick", perCharacter = true })
    local Macros = ns.Macros
    local garrote = MacroByName(ns, "RH Garrote")
    eq(Macros.Status(garrote), "missing", "status before")
    Macros.Pickup(garrote)
    eq(M.cursor, nil, "nothing to pick up yet")
    ok(Macros.Save(garrote), "created")
    eq(Macros.Status(garrote), "current", "status after")
    local stored = M.macros[GetMacroIndexByName("RH Garrote")]
    eq(stored.perCharacter, true, "a character macro")
    eq(stored.icon, "INV_MISC_QUESTIONMARK", "icon follows #showtooltip")
    Macros.Pickup(garrote)
    eq(M.cursor[1] .. " " .. M.cursor[2], "macro RH Garrote", "on the cursor")

    ns.db.macros.pickPocket = false
    garrote = MacroByName(ns, "RH Garrote")
    eq(Macros.Status(garrote), "changed", "status after a setting change")
    ok(Macros.Save(garrote), "updated")
    eq(GetMacroBody("RH Garrote"), "#showtooltip Garrote\n/cast Garrote", "new body")

    eq(Macros.Status(MacroByName(ns, "RH Kick")), "changed", "an older RH macro differs")
    local count = #Macros.List()
    eq(Macros.SaveAll(), count - 1, "macros written (Garrote was current)")
    eq(Macros.SaveAll(), 0, "nothing left to write")
    eq(#M.macros, count + 2, "macros in the game")
    eq(GetMacroBody("ripo"), "/cast Riposte", "own macro untouched")
    eq(GetMacroBody("RHx"), "/dance", "own macro with a similar name untouched")
    eq(Macros.Save({ name = "ripo", body = "/cast Evasion" }), false, "refuses another name")
    eq(GetMacroBody("ripo"), "/cast Riposte", "own macro still untouched")
    eq(Macros.Delete, nil, "there is no delete")
    NoErrors(ns)
end)

test("macros: nothing is written in combat", function()
    local ns = Start()
    M.inCombat = true
    local garrote = MacroByName(ns, "RH Garrote")
    eq(ns.Macros.Save(garrote), false, "save")
    eq(ns.Macros.SaveAll(), 0, "save all")
    ns.Macros.Pickup(garrote)
    eq(#M.macros, 0, "macros in the game")
    ok(Chat("macros cannot be changed in combat."), "message")
end)

test("macros: slots", function()
    local ns = Start()
    for i = 1, 30 do table.insert(M.macros, { name = "c" .. i, icon = "x", body = "", perCharacter = true }) end
    local freeCharacter, freeAccount = ns.Macros.FreeSlots()
    eq(freeCharacter, 0, "free character slots")
    eq(freeAccount, 120, "free shared slots")
    ok(ns.Macros.Save(MacroByName(ns, "RH Kick")), "saved to a shared slot")
    eq(M.macros[GetMacroIndexByName("RH Kick")].perCharacter, false, "shared")
    for i = 1, 119 do table.insert(M.macros, { name = "a" .. i, icon = "x", body = "", perCharacter = false }) end
    eq(ns.Macros.Save(MacroByName(ns, "RH Stealth")), false, "no slot left")
    ok(Chat("no free macro slot"), "message")
    ok(ns.Macros.Save(MacroByName(ns, "RH Kick")), "an existing macro can still be updated")
    NoErrors(ns)
end)

---------------------------------------------------------------------------
-- Options window, minimap button, slash commands
---------------------------------------------------------------------------
local function Shown(widget)
    while widget do
        if not widget._shown then return false end
        widget = widget._parent
    end
    return true
end

local function Widgets(kind)
    local found = {}
    for _, widget in ipairs(M.Descendants(RogueHelperOptions)) do
        if Shown(widget) and (not kind or widget._kind == kind) then found[#found + 1] = widget end
    end
    return found
end

local function ButtonNamed(text)
    for _, widget in ipairs(Widgets("Button")) do
        if widget._text == text then return widget end
    end
    error("no visible button '" .. text .. "'", 2)
end

local function TextShown(pattern)
    local labels = M.Regions(RogueHelperOptions, function(r) return r._kind == "FontString" and type(r._text) == "string" end)
    for i = 1, #labels do
        if Shown(labels[i]) and string.find(labels[i]._text, pattern, 1, true) then return labels[i]._text end
    end
end

test("options: /rh opens and closes the window", function()
    local ns = Start()
    eq(RogueHelperOptions, nil, "window before the first /rh")
    SlashCmdList.ROGUEHELPER("")
    eq(RogueHelperOptions:IsShown(), true, "open")
    eq(UISpecialFrames[1], "RogueHelperOptions", "Escape closes it")
    ok(TextShown("build: |cffffffffSubtlety - Death Mark"), "rotation tab header")
    ok(TextShown("1. |cffffd200Premeditation|r"), "priority list")
    SlashCmdList.ROGUEHELPER("")
    eq(RogueHelperOptions:IsShown(), false, "closed")
    SlashCmdList.ROGUEHELPER("macros")
    eq(RogueHelperOptions:IsShown(), true, "/rh macros")
    ok(TextShown("Free macro slots: 30 for this character, 120 shared."), "macros tab")
    NoErrors(ns)
end)

test("options: the rotation tab changes the rotation", function()
    local ns = Start()
    SlashCmdList.ROGUEHELPER("")
    local rotation = ns.Rotations.current
    -- Every row: toggles first, then the steppers.
    local toggles = Widgets("CheckButton")
    ok(#toggles >= 8, "only " .. #toggles .. " toggles")
    local before = rotation.values.useDeathMark
    local row
    for _, widget in ipairs(M.Descendants(RogueHelperOptions)) do
        if widget.def and widget.def.key == "useDeathMark" then row = widget end
    end
    ok(row, "no Death Mark row")
    row.check:Click()
    eq(ns.Rotations.current.values.useDeathMark, not before, "toggle")
    ok(not string.find(Spells(ns.Rotations.current), "deathMark", 1, true), "Death Mark left the list")
    row.check:Click()
    eq(ns.Rotations.current.values.useDeathMark, before, "toggle back")
    row.stepper.plus:Click()
    eq(ns.Rotations.current.values.deathMarkPoints, 5, "plus")
    eq(row.stepper.value._text, "5", "shown value")
    row.stepper.plus:Click()
    eq(ns.Rotations.current.values.deathMarkPoints, 5, "stops at the maximum")
    row.stepper.minus:Click()
    row.stepper.minus:Click()
    eq(ns.Rotations.current.values.deathMarkPoints, 3, "minus")

    local builderRow
    for _, widget in ipairs(M.Descendants(RogueHelperOptions)) do
        if widget.def and widget.def.key == "builder" then builderRow = widget end
    end
    eq(builderRow.choice._text, "Auto: Hemorrhage", "builder choice")
    builderRow.choice:Click()
    eq(ns.Rotations.current.builder, "hemorrhage", "first choice")
    eq(builderRow.choice._text, "Hemorrhage", "builder choice text")
    builderRow.choice:Click()
    eq(ns.Rotations.current.builder, "backstab", "second choice")

    ButtonNamed("Defaults for this build"):Click()
    eq(ns.Rotations.current.values.deathMarkPoints, 4, "defaults")
    eq(ns.Rotations.current.builder, "hemorrhage", "default builder")
    Tick()
    CheckDisplay(ns, "after the settings changes")
    NoErrors(ns)
end)

test("options: the display tab", function()
    local ns = Start()
    SlashCmdList.ROGUEHELPER("")
    ButtonNamed("Display"):Click()
    ok(TextShown("game curves: ok"), "status text")
    local checks = Widgets("CheckButton")
    eq(#checks, 10, "check boxes: seven lines and the three looks")
    eq(checks[1]:GetChecked(), true, "enabled is ticked")
    checks[1]:Click()
    eq(ns.db.enabled, false, "disabled")
    Tick()
    eq(#VisibleIcons(), 0, "nothing shown while disabled")
    checks[1]:Click()
    checks[7]:Click()
    eq(ns.db.minimap.shown, false, "minimap setting")
    eq(RogueHelperMinimapButton:IsShown(), false, "minimap button hidden")
    checks[7]:Click()
    eq(RogueHelperMinimapButton:IsShown(), true, "minimap button back")
    checks[6]:Click()
    eq(ns.db.highlight, false, "border setting")
    eq(checks[5]:GetChecked(), false, "the fight clock is off at first")
    checks[5]:Click()
    eq(ns.db.icon.clock, true, "clock setting")
    ButtonNamed("+"):Click()
    eq(ns.db.icon.size, 60, "icon size")
    ns.db.icon.x = 99
    ButtonNamed("Icon back to the middle"):Click()
    eq(ns.db.icon.x, 0, "icon position")
    ButtonNamed("Reset all settings"):Click()
    eq(ns.db.icon.size, 56, "size after reset")
    eq(ns.db.highlight, true, "border after reset")
    eq(ns.db.icon.clock, false, "clock after reset")
    eq(ns.db, RogueHelperDB, "still the saved table")
    Tick()
    CheckDisplay(ns, "after reset")
    NoErrors(ns)
end)

-- The texts and edges of the icon and the weapon buttons, for the tests of the look.
local function LookParts()
    local function Texts(root)
        return M.Regions(root, function(r) return r._kind == "FontString" end)
    end
    local function Edges(root)
        return M.Regions(root, function(r)
            return r._kind == "Texture" and r._shown and r._color and r._color[1] == 0 and r._color[4] == 1
        end)
    end
    -- The coloured line inside the dark rim: every shown texture with this green part.
    local function Lines(root, green)
        return M.Regions(root, function(r)
            return r._kind == "Texture" and r._shown and r._color and r._color[2] == green and r._color[1] ~= 0
        end)
    end
    return {
        iconTexts = Texts(RogueHelperIcon), iconEdges = Edges(RogueHelperIcon),
        weaponTexts = Texts(RogueHelperPoisons), weaponEdges = Edges(RogueHelperPoisons),
        Lines = function(green) return #Lines(RogueHelperPoisons, green), #Lines(RogueHelperIcon, green) end,
    }
end

test("display: the look - classic, modern and like EllesmereUI", function()
    local ns = Start(nil, function()
        -- The part of the other addon that the look reads.
        EllesmereUI = {
            GetFontPath = function() return "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf" end,
            GetFontOutlineFlag = function() return "OUTLINE, SLUG" end,
            ELLESMERE_GREEN = { r = 0.05, g = 0.82, b = 0.62 },
        }
    end)
    Fight()
    Tick()
    eq(ns.db.look, "classic", "the look at first")
    local parts = LookParts()
    ok(#parts.iconTexts > 2 and #parts.weaponTexts >= 9, "texts found")
    eq(#parts.iconEdges + #parts.weaponEdges, 0, "classic: no edge")
    for _, text in ipairs(parts.weaponTexts) do eq(text._font, nil, "classic: the game's font") end
    eq(ns.LookLine(), "look: Classic", "the status line")

    -- Modern, from the Display tab.
    SlashCmdList.ROGUEHELPER("")
    ButtonNamed("Display"):Click()
    local checks = Widgets("CheckButton")
    eq(checks[8]:GetChecked(), true, "Classic is ticked")
    checks[9]:Click()
    eq(ns.db.look, "modern", "Modern chosen")
    eq(Widgets("CheckButton")[9]:GetChecked(), true, "Modern is ticked")
    eq(Widgets("CheckButton")[8]:GetChecked(), false, "Classic is not")
    Tick()
    parts = LookParts()
    eq(#parts.weaponEdges, 16, "modern: four edges around each of the four weapon buttons")
    ok(#parts.iconEdges >= 4, "modern: an edge around the icon's picture")
    for _, text in ipairs(parts.weaponTexts) do
        eq(text._font and text._font[1], "Fonts\\FRIZQT__.TTF", "modern: the standard font")
        eq(text._font[3], "OUTLINE", "modern: with an outline")
    end
    for _, text in ipairs(parts.iconTexts) do ok(text._font, "modern: every text of the icon") end
    -- Far from classic: a light line inside the dark rim, and bigger text.
    local onWeapons, onIcon = parts.Lines(0.85)
    eq(onWeapons, 16, "modern: a light line inside each weapon button's rim")
    ok(onIcon >= 4, "modern: and inside the icon's")
    ok(parts.weaponTexts[1]._font[2] >= 11, "modern: bigger text than the game's small font")
    eq(ns.LookLine(), "look: Modern - font FRIZQT__.TTF, OUTLINE", "the status line")
    ok(TextShown("look: Modern - font FRIZQT__.TTF, OUTLINE"), "and the tab shows it")

    -- A line is a whole number of screen pixels and at least one unit wide.
    eq(ns.Pixel(RogueHelperIcon), 768 / 1080, "1080 lines, scale 1: one pixel")
    M.screen, M.uiScale = { 2560, 1440 }, 768 / 1440
    eq(ns.Pixel(RogueHelperIcon), 1, "a pixel-perfect scale: one unit is one pixel")
    M.screen, M.uiScale = { 3840, 2160 }, 1
    eq(ns.Pixel(RogueHelperIcon), 3 * 768 / 2160, "a big screen: three pixels make about one unit")
    M.screen = { 0, 0 }
    eq(ns.Pixel(RogueHelperIcon), 1, "a screen size the game does not tell")
    M.screen, M.uiScale = { 1920, 1080 }, 1

    -- Like EllesmereUI: its font, its outline, its colour on the clock.
    checks[10]:Click()
    eq(ns.db.look, "ellesmere", "the third look chosen")
    eq(ns.Look().key, "ellesmere", "the other addon is there")
    Tick()
    parts = LookParts()
    for _, text in ipairs(parts.weaponTexts) do
        ok(string.find(text._font[1], "Expressway", 1, true), "its font")
        eq(text._font[3], "OUTLINE, SLUG", "its outline")
    end
    local coloured = 0
    for _, text in ipairs(parts.iconTexts) do
        if text._textColor and text._textColor[2] == 0.82 then coloured = coloured + 1 end
    end
    eq(coloured, 1, "the fight clock has the accent colour")
    eq((parts.Lines(0.82)), 16, "the line inside the rim has the accent colour")
    eq((parts.Lines(0.85)), 0, "and no light line is left")
    eq(ns.LookLine(), "look: Like EllesmereUI - font Expressway.ttf, OUTLINE, SLUG", "the status line")
    eq(#parts.weaponEdges, 16, "the edges stay")

    -- A game that does not take that outline flag: a plain outline. A font file
    -- the game cannot load: the game's own font object.
    M.noSlug = true
    ns.Fire("SETTINGS")
    eq(LookParts().weaponTexts[1]._font[3], "OUTLINE", "a plain outline when the flag is refused")
    ok(string.find(ns.LookLine(), "the game refused that outline", 1, true), "and the status line says so")
    M.badFonts["Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf"] = true
    ns.Fire("SETTINGS")
    for _, text in ipairs(LookParts().weaponTexts) do ok(text._template, "the game's font when the file is refused") end
    ok(string.find(ns.LookLine(), "the game refused the font", 1, true), "and the status line says so")
    M.noSlug, M.badFonts = false, {}

    -- The other addon gone (switched off): the same setting is the modern look.
    EllesmereUI = nil
    ns.Fire("SETTINGS")
    eq(ns.Look().key, "modern", "without the other addon")
    eq(LookParts().weaponTexts[1]._font[1], "Fonts\\FRIZQT__.TTF", "the standard font again")
    eq(ns.LookLine(), "look: Like EllesmereUI - that addon is not loaded: drawn as Modern - font FRIZQT__.TTF, OUTLINE", "the status line")
    ok(TextShown("Like EllesmereUI |cff999999(not loaded: as Modern)|r"), "the tab says so")

    -- Back to classic: fonts and edges as before.
    Widgets("CheckButton")[8]:Click()
    parts = LookParts()
    eq(#parts.iconEdges + #parts.weaponEdges, 0, "classic again: no edge")
    for _, text in ipairs(parts.weaponTexts) do eq(text._font, nil, "classic again: the game's font") end

    -- All of this happened in a fight: the look touches no secure frame.
    eq(InCombatLockdown(), true, "still in the fight")
    ns.db.look = "modern"
    ns.Fire("SETTINGS")
    eq(#LookParts().weaponEdges, 16, "changed in a fight")
    ButtonNamed("Reset all settings"):Click()
    eq(ns.db.look, "classic", "the look after a reset")
    NoErrors(ns)
end)

test("options: the settings window takes the look", function()
    local EXPRESSWAY = "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf"
    local ns = Start(nil, function()
        EllesmereUI = {
            GetFontPath = function() return EXPRESSWAY end,
            GetFontOutlineFlag = function() return "OUTLINE, SLUG" end,
            ELLESMERE_GREEN = { r = 0.02, g = 0.82, b = 0.62 },
        }
    end)
    local window
    -- The pictures of the game's templates below the window (the model marks
    -- them): how many are invisible, how many are not, how many are ticks.
    local function Pictures()
        local gone, there, ticks = 0, 0, 0
        for _, region in ipairs(M.Regions(window, function(r) return r._theirs ~= nil end)) do
            if region._alpha == 0 then gone = gone + 1 else there = there + 1 end
            if region._theirs == "checked" or region._theirs == "disabled checked" then ticks = ticks + 1 end
        end
        return gone, there, ticks
    end
    local function Texts()
        return M.Regions(window, function(r) return r._kind == "FontString" end)
    end
    local function All(kind)
        local found = {}
        for _, widget in ipairs(M.Descendants(window)) do
            if widget._kind == kind and widget ~= window.CloseButton then found[#found + 1] = widget end
        end
        return found
    end
    -- The addon's own pictures right on the window that are shown, with this red part.
    local function OnWindow(red)
        local count = 0
        for _, region in ipairs(window._regions) do
            if region._kind == "Texture" and not region._theirs and region._shown and region._color
                and (red == nil or region._color[1] == red) then
                count = count + 1
            end
        end
        return count
    end
    local function Title()
        for _, text in ipairs(Texts()) do
            if text._text == "Rogue Helper " .. ns.VERSION then return text end
        end
    end
    -- Every button and check box, on every tab, has the flat look (or none has).
    local function Flat(wanted, what)
        for _, kind in ipairs({ "Button", "CheckButton" }) do
            for _, widget in ipairs(All(kind)) do
                local has = widget.rhPlate ~= nil and widget.rhPlate.fill._shown and widget.rhPlate.rim._shown
                eq(has or false, wanted, what .. ": the plate of a " .. kind .. " '" .. tostring(widget._text) .. "'")
            end
        end
    end

    -- Classic: the game's window, and the addon has added nothing to it.
    SlashCmdList.ROGUEHELPER("")
    window = RogueHelperOptions
    local gone, there, ticks = Pictures()
    ok(there > 40 and ticks >= 16, "the game's pictures were found: " .. there .. ", ticks " .. ticks)
    eq(gone, 0, "classic: every picture of the game is there")
    eq(OnWindow(), 0, "classic: nothing of the addon on the window")
    Flat(false, "classic")
    eq(ButtonNamed("Display")._fonts.normal, "GameFontNormal", "classic: the game's font on a button")
    for _, text in ipairs(Texts()) do eq(text._font, nil, "classic: the game's font on every text") end
    eq(RogueHelperFontPlain, nil, "classic: no font object is made")
    eq(Title()._justifyH, "CENTER", "the title is in the middle")

    -- Modern, by the slash command.
    SlashCmdList.ROGUEHELPER("look modern")
    eq(ns.db.look, "modern", "/rh look modern")
    ok(Chat("look: Modern - font FRIZQT__.TTF, OUTLINE"), "the command says what is drawn")
    gone, there, ticks = Pictures()
    eq(there, ticks, "modern: of the game's pictures only the ticks are left")
    ok(gone > 40, "modern: the others are invisible")
    eq(window.NineSlice._alpha, 0, "modern: the game's frame around the window")
    eq(window.Inset._alpha, 0, "modern: and the one inside")
    eq(window.CloseButton._alpha, 1, "the close button stays")
    ok(window.CloseButton.rhPlate.fill._shown and window.CloseButton.rhText._shown, "as a flat square with an x")
    ok(window.rhBack._shown and window.rhBack._color[1] < 0.1, "modern: a flat dark panel")
    eq(OnWindow(0), 4, "modern: a dark rim around the window")
    eq(OnWindow(0.85), 4, "modern: and a light line inside it")
    Flat(true, "modern")
    eq(RogueHelperFontPlain._font[1], "Fonts\\FRIZQT__.TTF", "modern: the standard font on the buttons")
    eq(RogueHelperFontPlain._font[3], "", "with no outline: the panel is flat and dark")
    eq(RogueHelperFontOn._textColor[1], 1, "modern: gold is the accent")
    eq(RogueHelperFontOff._textColor[1], 0.5, "a button that is switched off is grey")
    for _, button in ipairs(All("Button")) do
        eq(button._fonts.highlight, RogueHelperFontOn, "the text under the mouse")
        eq(button._fonts.disabled, RogueHelperFontOff, "the text when switched off")
    end
    for _, box in ipairs(All("CheckButton")) do
        eq(box._tick._alpha, 1, "the tick stays")
        eq(box._tick._vertex[1], 1, "in the accent")
        eq(box._tick._grey, true, "on a grey picture")
    end
    local sizes = {}
    for _, text in ipairs(Texts()) do
        ok(text._font and text._font[3] == "", "modern: every text has the look's font, no outline")
        ok(text._textColor, "and a colour")
        sizes[text._template] = text._font[2]
        if text._template == "GameFontNormal" then eq(text._textColor[2], 0.82, "a heading is gold") end
        if text._template == "GameFontDisableSmall" then eq(text._textColor[1], 0.5, "a hint is grey") end
    end
    eq(sizes.GameFontNormal, 12, "the game's size of a heading")
    eq(sizes.GameFontHighlightSmall, 10, "and of a small text: the lines keep their length")
    eq(Title()._justifyH, "CENTER", "the title stays in the middle")
    eq(TextShown("White lines belong") and true, true, "the rotation tab is still drawn")
    eq(ns.LookLine(), "look: Modern - font FRIZQT__.TTF, OUTLINE", "the icon's status line is not disturbed")

    -- The open tab: a line in the accent under it and the accent on its text.
    local rotation, display = ButtonNamed("Rotation"), ButtonNamed("Display")
    eq(rotation.rhMark._shown, true, "the open tab is marked")
    eq(rotation._fonts.normal, RogueHelperFontOn, "and written in the accent")
    eq(display.rhMark._shown, false, "another tab is not")
    eq(display._fonts.normal, RogueHelperFontPlain, "and is written plain")
    display:Click()
    eq(display.rhMark._shown, true, "the mark follows the tab")
    eq(rotation.rhMark._shown, false, "and leaves the old one")
    eq(rotation._fonts.normal, RogueHelperFontPlain, "whose text is plain again")
    -- Rows that are made only when a tab is first drawn get the look too.
    for _, name in ipairs({ "Macros", "Bars and keys", "Poisons", "Rotation" }) do
        ButtonNamed(name):Click()
        Flat(true, "the tab " .. name)
        for _, text in ipairs(Texts()) do ok(text._font, "the tab " .. name .. ": a text without the look") end
        gone, there, ticks = Pictures()
        eq(there, ticks, "the tab " .. name .. ": only ticks are left of the game's pictures")
    end

    -- Like EllesmereUI: its font and its colour.
    SlashCmdList.ROGUEHELPER("look ellesmere")
    eq(RogueHelperFontPlain._font[1], EXPRESSWAY, "the other addon's font on the buttons")
    eq(RogueHelperFontOn._textColor[1], 0.02, "its colour as the accent")
    eq(OnWindow(0.02), 4, "the line inside the window's rim has it")
    eq(OnWindow(0.85), 0, "and no light line is left")
    eq(ButtonNamed("Rotation").rhMark._color[1], 0.02, "the mark of the open tab has it")
    eq(All("CheckButton")[1]._tick._vertex[1], 0.02, "the ticks have it")
    for _, text in ipairs(Texts()) do
        eq(text._font[1], EXPRESSWAY, "the other addon's font on every text")
        eq(text._font[3], "", "with no outline")
    end
    -- A font file the game cannot load: the game's own font, the colours stay.
    M.badFonts[EXPRESSWAY] = true
    ns.Fire("SETTINGS")
    for _, text in ipairs(Texts()) do
        eq(text._font, nil, "a refused font: the game's own")
        ok(text._textColor, "with the look's colour")
    end
    eq(RogueHelperFontPlain._font, nil, "and on the buttons")
    eq(ns.Options.lookError, nil, "that is no fault")
    Flat(true, "a refused font")
    M.badFonts = {}

    -- Classic again: everything of the game is back, everything of the addon is gone.
    SlashCmdList.ROGUEHELPER("look classic")
    gone, there = Pictures()
    eq(gone, 0, "classic again: every picture of the game is back")
    eq(window.NineSlice._alpha, 1, "classic again: the game's frame")
    eq(OnWindow(), 0, "classic again: nothing of the addon on the window")
    eq(window.CloseButton.rhText._shown, false, "classic again: the game's close button")
    Flat(false, "classic again")
    for _, button in ipairs(All("Button")) do
        eq(button._fonts.normal, "GameFontNormal", "classic again: the game's fonts on a button")
        eq(button._fonts.highlight, "GameFontHighlight", "under the mouse")
        eq(button._fonts.disabled, "GameFontDisable", "switched off")
        ok(not (button.rhMark and button.rhMark._shown), "no mark on a tab")
    end
    for _, box in ipairs(All("CheckButton")) do
        eq(box._tick._vertex[1] + box._tick._vertex[2] + box._tick._vertex[3], 3, "the tick has its own colour")
        eq(box._tick._grey, false, "and its own picture")
    end
    for _, text in ipairs(Texts()) do
        eq(text._font, nil, "classic again: the game's font")
        eq(text._textColor, nil, "and the game's colour")
    end
    eq(Title()._justifyH, "CENTER", "the title is still in the middle")
    eq(TextShown("White lines belong") and true, true, "and the tab is drawn")
    NoErrors(ns)

    -- A fault in the look must not keep the window shut: the owner needs it to
    -- choose another one.
    ns = Start()
    ns.db.look = "modern"
    local keep = CreateFont
    CreateFont = function() error("no font objects here") end
    local fine, problem = pcall(function()
        SlashCmdList.ROGUEHELPER("")
        window = RogueHelperOptions
        eq(window:IsShown(), true, "a fault: the window opens")
        ok(string.find(ns.Options.lookError, "no font objects here", 1, true), "a fault: it is kept")
        ok(Chat("the look of the settings window could not be drawn"), "a fault: and said")
        ButtonNamed("Display"):Click()
        ButtonNamed("Poisons"):Click()
        ok(TextShown("A weapon can carry a poison and a stone"), "a fault: the tabs still work")
        local lines = 0
        for i = 1, #M.printed do
            if string.find(M.printed[i], "could not be drawn", 1, true) then lines = lines + 1 end
        end
        eq(lines, 1, "a fault: said once")
        SlashCmdList.ROGUEHELPER("look classic")
        eq(ns.Options.lookError, nil, "a fault: classic is the way back")
        eq((Pictures()), 0, "a fault: and the game's pictures are all there")
        Flat(false, "after a fault")
    end)
    CreateFont = keep
    if not fine then error(problem, 0) end
    -- With the fault gone the look is drawn.
    SlashCmdList.ROGUEHELPER("look modern")
    eq(ns.Options.lookError, nil, "the fault is gone")
    Flat(true, "after the fault")
end)

test("options: the macros tab", function()
    local ns = Start()
    SlashCmdList.ROGUEHELPER("macros")
    local count = #ns.Macros.List()
    ok(TextShown("not created"), "status before")
    ButtonNamed("Create / update all"):Click()
    eq(#M.macros, count, "macros created")
    ok(not TextShown("not created"), "status after")
    ok(TextShown("Free macro slots: " .. (30 - count) .. " for this character"), "slot count")
    -- A setting changes the opener macros: they now differ and can be updated.
    local checks = Widgets("CheckButton")
    eq(#checks, 2, "check boxes")
    checks[1]:Click()
    eq(ns.db.macros.pickPocket, false, "Pick Pocket setting")
    ok(TextShown("differs"), "openers differ")
    ButtonNamed("Update"):Click()
    local row
    for _, widget in ipairs(Widgets("Frame")) do
        if widget.macro and widget.macro.name == "RH Garrote" then row = widget end
    end
    ok(row, "no Garrote row")
    row.pickup:Click()
    eq(M.cursor[2], "RH Garrote", "picked up")
    row:GetScript("OnEnter")(row)
    eq(GameTooltip._lines[#GameTooltip._lines], row.macro.body, "tooltip shows the macro")
    row:GetScript("OnLeave")(row)
    NoErrors(ns)
end)

test("options: every button and check box can be pressed", function()
    for _, hidden in ipairs({ false, true }) do
        local ns = Start(nil, hidden and HideEverything or nil)
        SlashCmdList.ROGUEHELPER("")
        for _, tab in ipairs({ "Rotation", "Display", "Macros", "Bars and keys", "Poisons", "Aggro" }) do
            ButtonNamed(tab):Click()
            local pressed = 0
            for _, widget in ipairs(Widgets()) do
                if Shown(widget) and widget._scripts.OnClick and widget._text ~= "Rotation"
                    and widget._text ~= "Display" and widget._text ~= "Macros"
                    and widget._text ~= "Bars and keys" and widget._text ~= "Poisons"
                    and widget._text ~= "Aggro" then
                    widget:Click()
                    pressed = pressed + 1
                end
                if widget._scripts.OnEnter then
                    widget._scripts.OnEnter(widget)
                    widget._scripts.OnLeave(widget)
                end
            end
            ok(pressed >= 5, tab .. ": only " .. pressed .. " widgets pressed")
            Tick()
        end
        M.Advance(1)
        NoErrors(ns)
    end
end)

test("options: minimap button and the game's addon menu", function()
    local ns = Start()
    local button = RogueHelperMinimapButton
    button:Click("LeftButton")
    eq(RogueHelperOptions:IsShown(), true, "left click opens")
    button:Click("LeftButton")
    eq(RogueHelperOptions:IsShown(), false, "left click closes")
    button:Click("RightButton")
    eq(ns.db.icon.locked, false, "right click unlocks")
    button:Click("RightButton")
    eq(ns.db.icon.locked, true, "right click locks")
    button:GetScript("OnEnter")(button)
    eq(GameTooltip._lines[1], "Rogue Helper", "tooltip")
    -- The second line: the build and what its setup lacks.
    eq(GameTooltip._lines[2], "Subtlety - Death Mark: 5 macros missing, 23 buttons differ, 9 keys differ - /rh bars",
        "tooltip: the setup")
    button:GetScript("OnLeave")(button)
    ns.Layout.ApplyBars()
    ns.Layout.ApplyKeys()
    button:GetScript("OnEnter")(button)
    eq(GameTooltip._lines[2], "Subtlety - Death Mark: macros, bars and keys are as proposed.", "tooltip: complete")
    button:GetScript("OnLeave")(button)
    button:GetScript("OnDragStart")(button)
    M.Advance(0.1)
    button:GetScript("OnDragStop")(button)
    near(ns.db.minimap.angle, -135, "angle after dragging to the lower left")
    eq(button:GetScript("OnUpdate"), nil, "dragging stopped")
    RogueHelper_OnAddonCompartmentClick(nil, "LeftButton")
    eq(RogueHelperOptions:IsShown(), true, "addon menu opens")
    RogueHelper_OnAddonCompartmentEnter(nil, button)
    RogueHelper_OnAddonCompartmentLeave()
    NoErrors(ns)
end)

test("options: the other /rh commands", function()
    local ns = Start()
    Tick()
    SlashCmdList.ROGUEHELPER("status")
    ok(Chat("build: Subtlety - Death Mark - builder Hemorrhage, opener Garrote"), "status: build")
    ok(Chat("talents: 5/0/15"), "status: talents")
    ok(Chat("combo points: plain number from GetComboPoints"), "status: combo points")
    ok(Chat("game curves: ok"), "status: curves")
    SlashCmdList.ROGUEHELPER("list")
    ok(Chat("1. |cffffd200Premeditation|r - in stealth, at 3 or fewer combo points"), "list")
    SlashCmdList.ROGUEHELPER("  STATUS  ")
    ns.db.icon.size = 80
    SlashCmdList.ROGUEHELPER("reset")
    eq(ns.db.icon.size, 56, "reset")
    SlashCmdList.ROGUEHELPER("what")
    ok(Chat("/rh - settings  |  /rh macros"), "help line")
    SlashCmdList.ROGUEHELPER(nil)
    eq(RogueHelperOptions:IsShown(), true, "no text opens the window")
    NoErrors(ns)
end)

---------------------------------------------------------------------------
-- Bars and keys
---------------------------------------------------------------------------
local function LayoutText(ns)
    local parts = {}
    for _, row in ipairs(ns.Layout.List()) do
        parts[#parts + 1] = row.key .. "=" .. row.slot .. " " .. (row.macro and row.macro.name or row.spell)
    end
    return table.concat(parts, "; ")
end

local function LayoutRow(ns, id)
    for _, row in ipairs(ns.Layout.List()) do
        if row.id == id then return row end
    end
    error("no layout line " .. id, 2)
end

local function Held(slot)
    local action = M.actions[slot]
    return action and (action[1] .. " " .. tostring(action[2])) or "empty"
end

test("layout: the proposal for the Death Mark build", function()
    local ns = Start()
    eq(LayoutText(ns), table.concat({
        "1=1 RH Hemorrhage", "2=2 shank", "3=3 eviscerate", "4=4 deathMark", "5=5 rupture", "6=6 exposeArmor",
        "1=73 RH Garrote", "2=74 cheapShot", "3=75 sap", "4=76 premeditation", "5=77 pickPocket",
        "Q=61 sliceAndDice", "E=62 RH Ghostly", "R=63 RH Kick", "F=64 gouge", "SHIFT-Q=65 kidneyShot",
        "SHIFT-E=66 garrote", "SHIFT-F=67 blind", "V=68 RH Vanish", "SHIFT-V=69 preparation", "Z=70 feint",
        "G=71 sprint", "SHIFT-G=72 evasion",
    }, "; "), "the list")
    local row = LayoutRow(ns, "second2")
    eq(row.command, "MULTIACTIONBAR1BUTTON2", "command of the second bar")
    eq(LayoutRow(ns, "stealth1").command, "ACTIONBUTTON1", "the stealth bar uses the main bar's keys")
    eq(ns.Layout.KeyText("SHIFT-Q"), "Shift+Q", "key text")
    eq(ns.Layout.Where(row), "second 2", "where")
    eq(ns.Layout.Wanted(row), "RH Ghostly (new macro)", "wanted, macro missing")
    eq(ns.Layout.Wanted(LayoutRow(ns, "main2")), "Shank", "wanted, a spell")
    NoErrors(ns)
end)

test("layout: every build gets a list the game can hold", function()
    for build in pairs(BUILDS) do
        local ns = Start(build)
        local macros, slots, ids, keys = {}, {}, {}, {}
        for _, macro in ipairs(ns.Macros.List()) do macros[macro.name] = true end
        local list = ns.Layout.List()
        ok(#list >= 10, build .. ": only " .. #list .. " lines")
        ok(#list <= 24, build .. ": " .. #list .. " lines, the Bars tab has room for 24 above the game's setting")
        for _, row in ipairs(list) do
            ok(not ids[row.id] and not slots[row.slot], build .. ": " .. row.id .. " listed twice")
            ids[row.id], slots[row.slot] = true, true
            ok(ns.Knows(row.spell), build .. ": " .. row.spell .. " is not known")
            ok(not row.macro or macros[row.macro.name], build .. ": " .. row.id .. " names a macro that is not offered")
            ok(row.slot >= 1 and row.slot <= 84 and (row.slot <= 12 or row.slot >= 61), build .. ": slot " .. row.slot)
            -- A key runs one command: two lines may share a key only when they share the command.
            ok(keys[row.key] == nil or keys[row.key] == row.command, build .. ": key " .. row.key .. " used twice")
            keys[row.key] = row.command
            ok(row.key ~= "`" and row.command ~= "SHAPESHIFTBUTTON1", build .. ": the Stealth key is not touched")
        end
        ok(ids.main1 and ids.second1, build .. ": first lines missing")
    end
    -- Ambush is only offered with a dagger in the main hand.
    local ns = Start("combatDaggers")
    ok(string.find(LayoutText(ns), "1=73 RH Ambush", 1, true), "daggers: Ambush opens")
    ns = Start("combatSwords")
    ok(not string.find(string.lower(LayoutText(ns)), "ambush", 1, true), "swords: no ambush")
    ok(string.find(LayoutText(ns), "riposte", 1, true), "swords: riposte")
end)

-- The other talent set of a dual spec, in the same game: macros and bars stay.
local SUB_ONLY = { "Death Mark", "Hemorrhage", "Ghostly Strike", "Premeditation", "Preparation" }
local COMBAT_ONLY = { "Riposte", "Blade Flurry", "Adrenaline Rush" }
local function SwitchTo(build)
    for _, name in ipairs(build == "deathMark" and COMBAT_ONLY or SUB_ONLY) do M.known[name] = nil end
    BUILDS[build]()
    M.SwitchGroup(3 - M.talentGroup) -- the other talent group, with its own bars
    M.Fire("ACTIVE_TALENT_GROUP_CHANGED")
    M.Fire("SPELLS_CHANGED")
    M.Fire("PLAYER_EQUIPMENT_CHANGED")
    M.Advance(1)
end

local function MacroByID(ns, id)
    for _, macro in ipairs(ns.Macros.List()) do
        if macro.id == id then return macro end
    end
end

test("macros: a dual-spec switch does not overwrite the other talents' macros", function()
    local ns = Start()
    local Macros = ns.Macros
    local function AllCurrent(what)
        for _, macro in ipairs(Macros.List()) do
            eq(Macros.Status(macro), "current", what .. ": " .. macro.name)
        end
    end
    eq(MacroByID(ns, "builder").name, "RH Hemorrhage", "subtlety: the builder macro")
    ns.Rotations.Set("deathMarkPoints", 5)
    Macros.SaveAll()
    local hemorrhage, ghostly = GetMacroBody("RH Hemorrhage"), GetMacroBody("RH Ghostly")
    eq(#Macros.Others(), 0, "no other RH macro yet")

    SwitchTo("combatSwords")
    eq(ns.Rotations.current.key, "combatSwords", "the other spec")
    eq(MacroByID(ns, "builder").name, "RH Sinister", "combat: a builder macro of its own")
    ns.Rotations.Set("useBladeFlurry", true)
    eq(Macros.Status(MacroByID(ns, "builder")), "missing", "combat: not there yet")
    eq(table.concat(Macros.Others(), ", "), "RH Ghostly, RH Ghostly Ctrl, RH Hemorrhage", "the first spec's macros are named")
    eq(LayoutRow(ns, "main1").macro.name, "RH Sinister", "combat: the bars ask for it")
    Macros.SaveAll()
    eq(GetMacroBody("RH Sinister"), "#showtooltip Sinister Strike\n/startattack\n/cast Sinister Strike", "combat: builder")
    eq(GetMacroBody("RH Hemorrhage"), hemorrhage, "the Hemorrhage macro is as it was")
    eq(GetMacroBody("RH Ghostly"), ghostly, "the Ghostly Strike macro is as it was")
    AllCurrent("combat")

    SwitchTo("deathMark")
    eq(ns.Rotations.current.key, "subDeathMark", "back")
    -- The rotation settings are kept for each talent set.
    eq(ns.Rotations.current.values.deathMarkPoints, 5, "subtlety: its setting is still there")
    eq(ns.db.shared.useBladeFlurry, true, "a setting every build shares is stored once")
    eq(ns.Rotations.current.values.useBladeFlurry, true, "and this build follows it")
    eq(LayoutRow(ns, "main1").macro.name, "RH Hemorrhage", "subtlety: the bars ask for its own")
    AllCurrent("back on subtlety")
    eq(Macros.SaveAll(), 0, "nothing to write again")
    eq(table.concat(Macros.Others(), ", "), "RH Riposte, RH Sinister", "the second spec's macros are named")

    -- The Premeditation line exists only where the talent does.
    ns.db.macros.premeditation = true
    eq(MacroByID(ns, "garrote").name, "RH Garrote+", "subtlety: opener with Premeditation")
    Macros.SaveAll()
    local opener = GetMacroBody("RH Garrote+")
    ok(string.find(opener, "Premeditation", 1, true), "it has the line")
    SwitchTo("combatSwords")
    eq(MacroByID(ns, "garrote").name, "RH Garrote", "combat: the plain opener")
    eq(ns.Rotations.current.values.useBladeFlurry, true, "combat: its setting is still there")
    eq(Macros.SaveAll(), 0, "combat writes nothing")
    eq(GetMacroBody("RH Garrote+"), opener, "the Premeditation opener is as it was")

    -- A macro of an older version is named too, and stays.
    table.insert(M.macros, { name = "RH Builder", icon = "x", body = "/cast Hemorrhage", perCharacter = true })
    ok(string.find(table.concat(Macros.Others(), ", "), "RH Builder", 1, true), "an old macro is named")
    Macros.SaveAll()
    eq(GetMacroBody("RH Builder"), "/cast Hemorrhage", "and left as it is")
    NoErrors(ns)
end)

test("rotation: a shared setting is stored once and every build follows it", function()
    local ns = Start(nil, function()
        -- A saved file of 0.4.1: every setting with its build.
        RogueHelperDB = { settings = {
            subDeathMark = { usePremeditation = false, deathMarkPoints = 5 },
            combatSwords = { usePremeditation = true, useColdBlood = false },
        } }
    end)
    local R = ns.Rotations
    R.Build()
    eq(ns.db.shared.usePremeditation, false, "moved to the shared place")
    eq(ns.db.settings.subDeathMark.usePremeditation, nil, "and out of the build")
    eq(ns.db.settings.subDeathMark.deathMarkPoints, 5, "a setting of the build stays with it")
    ok(R.IsShared("useColdBlood") and not R.IsShared("deathMarkPoints"), "which is which")
    for _, row in ipairs(R.Build().rows) do
        eq(row.shared, R.IsShared(row.key), "the row says so: " .. row.key)
    end
    R.Set("bleedSeconds", 12)
    R.Set("rupturePoints", 5)
    eq(ns.db.shared.bleedSeconds, 12, "a shared setting is stored once")
    eq(ns.db.settings.subDeathMark.rupturePoints, 5, "a build setting with the build")

    SwitchTo("combatSwords")
    local values = R.Build().values
    eq(values.bleedSeconds, 12, "combat follows the shared setting")
    eq(values.usePremeditation, false, "the value moved first wins")
    eq(ns.db.settings.combatSwords.usePremeditation, nil, "the older copy is gone")
    eq(values.useColdBlood, false, "a shared value only this build had is taken over")
    eq(values.rupturePoints, 3, "combat keeps its own default")
    R.ResetBuild()
    eq(R.Build().values.bleedSeconds, 12, "the build's defaults leave the shared settings")
    R.ResetShared()
    eq(R.Build().values.bleedSeconds, 10, "the shared defaults")
    eq(next(ns.db.shared), nil, "nothing stored")

    SwitchTo("deathMark")
    eq(R.Build().values.deathMarkPoints, 5, "subtlety: its own settings are still there")
    eq(R.Build().values.rupturePoints, 5, "all of them")
    R.Set("useVanish", true)
    SlashCmdList.ROGUEHELPER("reset")
    eq(ns.db.shared.useVanish, nil, "/rh reset clears the shared settings too")
    NoErrors(ns)
end)

test("options: the rotation tab marks the shared lines", function()
    local ns = Start()
    SlashCmdList.ROGUEHELPER("")
    ok(TextShown("Blue lines|r are the same on every build."), "the hint")
    local shared, own
    for _, widget in ipairs(M.Descendants(RogueHelperOptions)) do
        if widget.def and widget.def.key == "useShank" then shared = widget end
        if widget.def and widget.def.key == "useDeathMark" then own = widget end
    end
    eq(shared.label._text, "|cff8fc8ffShank up to|r", "a shared line is blue")
    eq(own.label._text, "Death Mark from", "a line of the build is not")
    shared.stepper.plus:Click()
    eq(ns.db.shared.shankEnergy, 85, "stored for every build")
    own.stepper.plus:Click()
    eq(ns.db.settings.subDeathMark.deathMarkPoints, 5, "stored for this build")
    ButtonNamed("Defaults for this build"):Click()
    eq(ns.Rotations.current.values.deathMarkPoints, 4, "the build's defaults")
    eq(ns.Rotations.current.values.shankEnergy, 85, "leave the shared line")
    ButtonNamed("Shared defaults"):Click()
    eq(ns.Rotations.current.values.shankEnergy, 80, "the shared defaults")
    NoErrors(ns)
end)

test("macros: an old macro with the same text is renamed and stays on its button", function()
    local ns = Start()
    local Macros, Layout = ns.Macros, ns.Layout
    local builder = MacroByID(ns, "builder")
    eq(builder.name, "RH Hemorrhage", "the builder macro")
    -- What 0.4.0 left behind: the builder under its old name, on main button 1.
    CreateMacro("RH Builder", "x", builder.body, true)
    M.actions[1] = { "macro", "RH Builder" }
    -- The player's own macro with the same text is not the addon's to rename.
    CreateMacro("My Hemo", "x", builder.body, true)
    eq(Macros.OldName(builder), "RH Builder", "the old macro is found")
    eq(Layout.Proposed(LayoutRow(ns, "main1")), "RH Hemorrhage (rename)", "the bars tab says so")
    local count = #M.macros
    ok(Macros.Save(builder), "saved")
    eq(#M.macros, count, "no new macro")
    eq(GetMacroIndexByName("RH Builder"), 0, "the old name is gone")
    eq(GetMacroBody("RH Hemorrhage"), builder.body, "the text under the new name")
    ok(GetMacroIndexByName("My Hemo") > 0, "the player's macro is as it was")
    eq(Held(1), "macro RH Hemorrhage", "the button followed")
    ok(Chat("renamed the macro \"RH Builder\" to \"RH Hemorrhage\""), "said so")
    eq(Macros.OldName(builder), nil, "nothing left to rename")
    eq(Layout.SlotStatus(LayoutRow(ns, "main1")), "same", "the button is as proposed")

    -- "Create / update all" and the Macros tab do the same.
    ns = Start()
    Macros, builder = ns.Macros, MacroByID(ns, "builder")
    CreateMacro("RH Builder", "x", builder.body, true)
    SlashCmdList.ROGUEHELPER("macros")
    ok(TextShown("old name"), "the tab marks the line")
    ok(ButtonNamed("Rename"), "and offers to rename")
    ButtonNamed("Create / update all"):Click()
    eq(#M.macros, #Macros.List(), "one macro for each line, none twice")
    ok(Chat("renamed, not made new: RH Builder is now RH Hemorrhage."), "the rename is told")
    eq(#Macros.Others(), 0, "no old macro left")

    -- With a full macro list a rename still works: it needs no free slot.
    ns = Start()
    Macros, Layout, builder = ns.Macros, ns.Layout, MacroByID(ns, "builder")
    CreateMacro("RH Builder", "x", builder.body, true)
    for i = 2, 30 do CreateMacro("Mine " .. i, "x", "/dance", true) end
    for i = 1, 120 do CreateMacro("Ours " .. i, "x", "/dance", false) end
    ok(Macros.Save(builder), "renamed with no free slot")
    eq(GetMacroBody("RH Hemorrhage"), builder.body, "under the new name")
    NoErrors(ns)
end)

test("layout: filling the bars renames an old macro and the records follow", function()
    local ns = Start()
    local Layout = ns.Layout
    local builder = MacroByID(ns, "builder")
    CreateMacro("RH Builder", "x", builder.body, true)
    M.actions[1] = { "macro", "RH Builder" }
    eq(Layout.ApplyBars(), 22, "23 lines; the first button followed the rename by itself")
    eq(Held(1), "macro RH Hemorrhage", "the renamed macro is on its button")
    ok(Chat("Renamed, not made new: RH Builder is now RH Hemorrhage."), "said so")
    Layout.UndoBars()
    eq(Held(1), "macro RH Hemorrhage", "that button was never changed, so it is not put back")

    -- A game that did not keep the renamed macro on the button: it is placed.
    ns = Start()
    Layout, builder = ns.Layout, MacroByID(ns, "builder")
    CreateMacro("RH Builder", "x", builder.body, true)
    M.actions[1] = { "macro", "RH Builder" }
    M.renameDropsButtons = true
    eq(Layout.ApplyBars(), 23, "every line placed")
    eq(Held(1), "macro RH Hemorrhage", "the button holds the renamed macro")

    -- The record of what a button held, and a line marked "mine", follow the new name.
    ns = Start()
    Layout, builder = ns.Layout, MacroByID(ns, "builder")
    CreateMacro("RH Builder", "x", builder.body, true)
    M.actions[2], M.actions[3] = { "macro", "RH Builder" }, { "macro", "RH Builder" }
    Layout.SetSkipped(LayoutRow(ns, "main1"), true)
    ok(Layout.SetMine(LayoutRow(ns, "main3"), true), "main 3 marked mine")
    Layout.ApplyBars()
    eq(Held(2), "spell " .. M.SpellID("Shank"), "main 2 filled")
    ns.Macros.SaveAll()
    eq(Layout.Mine(LayoutRow(ns, "main3")).name, "RH Hemorrhage", "the mark follows the rename")
    eq(Layout.SlotStatus(LayoutRow(ns, "main3")), "same", "and still holds")
    Layout.UndoBars()
    eq(Held(2), "macro RH Hemorrhage", "the old button comes back under the new name")
    NoErrors(ns)
end)

test("layout: a line marked mine keeps the player's own button", function()
    local ns = Start("combatSwords")
    local Layout = ns.Layout
    -- The owner's own macro on main button 1, where the proposal wants "RH Sinister".
    CreateMacro("My Riposte", "x", "/cast Riposte\n/cast Sinister Strike", true)
    M.actions[1] = { "macro", "My Riposte" }
    local row = LayoutRow(ns, "main1")
    eq(Layout.SlotStatus(row), "differs", "before: the proposal would replace it")
    ok(not Layout.SetMine(LayoutRow(ns, "main2"), true), "an empty button cannot be marked")
    ok(Chat("is empty: nothing to keep"), "said why")
    local missing = Layout.Summary().missing
    ok(Layout.SetMine(row, true), "marked")
    eq(Layout.Mine(row).name, "My Riposte", "the mark holds what the button held")
    eq(Layout.Wanted(row), "yours: macro My Riposte", "it is the plan now")
    eq(Layout.Proposed(row), "RH Sinister (new macro)", "the proposal is still known")
    eq(Layout.SlotStatus(row), "same", "nothing to change")
    eq(Layout.Summary().missing, missing - 1, "its proposed macro is not counted as missing")
    eq(Layout.ApplyBars(), #Layout.List() - 1, "every other line is filled")
    eq(Held(1), "macro My Riposte", "kept")
    eq(GetMacroIndexByName("RH Sinister"), 0, "the macro nobody asked for is not made")

    -- The key of the line still goes to the button.
    M.bindings["1"] = "REPLY"
    Layout.ApplyKeys()
    eq(M.bindings["1"], "ACTIONBUTTON1", "the key is set")

    -- It left the button: "Fill the bars" brings it back.
    M.actions[1] = { "spell", M.SpellID("Sprint") }
    eq(Layout.SlotStatus(row), "differs", "gone")
    eq(Layout.ApplyBars(), 1, "one button")
    eq(Held(1), "macro My Riposte", "back")

    -- The mark belongs to the talent group, as the bars do.
    SwitchTo("deathMark")
    eq(Layout.Mine(LayoutRow(ns, "main1")), nil, "the other talents have their own marks")
    eq(Layout.Wanted(LayoutRow(ns, "main1")), "RH Hemorrhage (new macro)", "and their own proposal")
    SwitchTo("combatSwords")
    eq(Layout.Mine(LayoutRow(ns, "main1")).name, "My Riposte", "still marked here")
    ok(Layout.SetMine(LayoutRow(ns, "main1"), false), "unmarked")
    eq(Layout.Wanted(LayoutRow(ns, "main1")), "RH Sinister (new macro)", "the proposal again")
    NoErrors(ns)
end)

test("layout: the ticks belong to the talent group", function()
    local ns = Start(nil, function()
        -- A saved file of 0.4.1: one list of ticks for both groups.
        RogueHelperDB = { layout = { skip = { main2 = true } } }
    end)
    local Layout = ns.Layout
    ok(Layout.Skipped(LayoutRow(ns, "main2")), "the old tick is kept")
    eq(ns.db.layout.skip.main2, nil, "moved")
    eq(ns.db.layout.skip[2].main2, true, "the other group starts with it too")
    Layout.SetSkipped(LayoutRow(ns, "main3"), true)
    SwitchTo("combatSwords")
    ok(Layout.Skipped(LayoutRow(ns, "main2")), "combat: the old tick")
    ok(not Layout.Skipped(LayoutRow(ns, "main3")), "combat: a tick made for the other talents is not here")
    Layout.SetSkipped(LayoutRow(ns, "main2"), false)
    SwitchTo("deathMark")
    ok(Layout.Skipped(LayoutRow(ns, "main2")) and Layout.Skipped(LayoutRow(ns, "main3")), "subtlety: its ticks are as they were")
    NoErrors(ns)
end)

local function Printed(pattern)
    local count = 0
    for i = 1, #M.printed do
        if string.find(M.printed[i], pattern, 1, true) then count = count + 1 end
    end
    return count
end

test("layout: one line in chat after a switch to the other talents", function()
    local ns = Start()
    local Layout = ns.Layout
    Layout.ApplyBars()
    Layout.ApplyKeys()
    M.Advance(3)
    eq(Printed("Subtlety - Death Mark:"), 0, "no line without a switch")
    M.Fire("ACTIVE_TALENT_GROUP_CHANGED")
    M.Advance(3)
    eq(Printed("Subtlety - Death Mark:"), 0, "nor when the group is the same")

    local macros = #M.macros
    SwitchTo("combatSwords")
    M.Advance(3)
    eq(Printed("Combat - Sinister Strike: 1 macro missing, 21 buttons differ - /rh bars"), 1, "combat: what it lacks")
    eq(#M.macros, macros, "the line changed no macro")
    eq(next(M.actions), nil, "and no button")
    Layout.ApplyBars()
    M.Advance(3)
    eq(Printed("Combat - Sinister Strike:"), 1, "one line for one switch")

    -- In a fight the line waits.
    M.inCombat = true
    SwitchTo("deathMark")
    M.Advance(3)
    eq(Printed("Subtlety - Death Mark:"), 0, "not in combat")
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    M.Advance(3)
    eq(Printed("Subtlety - Death Mark: macros, bars and keys are as proposed."), 1, "after the fight")

    -- A macro text that differs is named, with the tab that fixes it.
    ns.db.macros.pickPocket = false
    SlashCmdList.ROGUEHELPER("check")
    eq(Printed("Subtlety - Death Mark: 1 macro with another text - /rh macros"), 1, "/rh check")
    NoErrors(ns)
end)

test("layout: spells the game puts on free buttons are named as the game's work", function()
    local ns = Start()
    local Layout = ns.Layout
    eq(Layout.AutoPush(), true, "the game's setting is on at first")
    eq(Layout.PushLine(), nil, "nothing to say before the game placed anything")
    ok(string.find(Layout.PushStatus(), "is on", 1, true), "status: on")
    ok(string.find(Layout.PushStatus(), "/console AutoPushSpellToActionBar 0", 1, true), "status: how to stop it")

    -- A switch of talents: the game puts two talent spells on free buttons.
    SwitchTo("combatSwords")
    local first, second = M.Push("Riposte"), M.Push("Blade Flurry")
    eq(first, 1, "the first free button")
    eq(second, 2, "then the next")
    M.Advance(3)
    eq(Printed("the game, not this addon, put 2 spells on free buttons (action slots 1, 2). To stop that, untick \"The game puts new spells on free buttons\" on the Bars and keys tab (/rh bars), or type /console AutoPushSpellToActionBar 0"), 1,
        "said once after the switch")
    eq(M.actions[1][2], M.SpellID("Riposte"), "the addon took nothing off")
    eq(Layout.PushLine(), nil, "and not said twice")
    ok(string.find(Layout.PushStatus(), "2 spells put on buttons by the game since login", 1, true), "status keeps the count")

    -- The setting off: nothing is placed, and the line is not said.
    M.cvars.AutoPushSpellToActionBar = "0"
    eq(Layout.AutoPush(), false, "off")
    SwitchTo("deathMark")
    eq(M.Push("Hemorrhage"), nil, "the game places nothing")
    M.Advance(3)
    eq(Printed("the game, not this addon"), 1, "no second line")
    ok(string.find(Layout.PushStatus(), "is off", 1, true), "status: off")
    SlashCmdList.ROGUEHELPER("check")
    eq(Printed("the game's setting \"new spells go on free buttons\" is off"), 1, "/rh check tells the setting")

    -- A game that still places with the setting off is named as that.
    M.Fire("SPELL_PUSHED_TO_ACTIONBAR", M.SpellID("Hemorrhage"), 7, 1)
    ok(string.find(Layout.PushLine(), "although its setting for that is off", 1, true), "placed with the setting off")

    -- A game that does not know the setting.
    M.cvars.AutoPushSpellToActionBar = nil
    eq(Layout.AutoPush(), nil, "not readable")
    ok(string.find(Layout.PushStatus(), "could not be read", 1, true), "status says so")
    NoErrors(ns)
end)

test("layout: fill the bars, then put them back", function()
    local ns = Start()
    local Layout = ns.Layout
    CreateMacro("hh", "x", "/cast Hemorrhage", true)       -- the owner's own macro
    M.ranks["Garrote"] = 11290
    M.actions[1] = { "spell", 17348 }                      -- a higher rank of Hemorrhage
    M.actions[2] = { "spell", M.SpellID("Shank") }         -- already as proposed
    M.actions[3] = { "item", 5512 }                        -- can be put back
    M.actions[4] = { "companion", 7 }                      -- cannot be put back: stays
    M.actions[61] = { "macro", "hh" }
    eq(Layout.SlotStatus(LayoutRow(ns, "main1")), "differs", "plain spell where a macro is meant")
    eq(Layout.SlotStatus(LayoutRow(ns, "main2")), "same", "same spell")
    eq(Layout.SlotStatus(LayoutRow(ns, "main3")), "differs", "an item")
    eq(Layout.SlotStatus(LayoutRow(ns, "main4")), "kept", "something else")
    eq(Layout.Describe(Layout.Read(61)), "macro hh", "describe a macro")
    eq(Layout.Describe(Layout.Read(1)), "Hemorrhage", "describe a spell")
    eq(Layout.Describe(Layout.Read(5)), "empty", "describe an empty button")
    eq(Layout.Describe(Layout.Read(4)), "something else", "describe the rest")
    eq((Layout.Pending()), 21, "buttons to fill")
    ok(not Layout.CanUndoBars(), "nothing to undo yet")

    eq(Layout.ApplyBars(), 21, "filled")
    ok(Chat("21 buttons filled."), "said so")
    ok(Chat("1 button left alone"), "said what stayed")
    eq(Held(1), "macro RH Hemorrhage", "slot 1")
    eq(Held(2), "spell " .. M.SpellID("Shank"), "slot 2 untouched")
    eq(Held(3), "spell " .. M.SpellID("Eviscerate"), "slot 3")
    eq(Held(4), "companion 7", "slot 4 untouched")
    eq(Held(61), "spell " .. M.SpellID("Slice and Dice"), "slot 61")
    eq(Held(62), "macro RH Ghostly", "slot 62")
    eq(Held(66), "spell 11290", "the rank the character has")
    eq(Held(73), "macro RH Garrote", "stealth bar")
    eq(M.cursor, nil, "nothing left on the cursor")
    eq(#M.macros, 6, "five macros created")
    eq(GetMacroBody("hh"), "/cast Hemorrhage", "the owner's macro is as it was")
    eq((Layout.Pending()), 0, "nothing left to fill")
    eq(Layout.Wanted(LayoutRow(ns, "second2")), "RH Ghostly", "wanted, macro exists")
    eq(Layout.ApplyBars(), 0, "a second press changes nothing")

    -- The oldest record wins: a later fill does not overwrite what was there first.
    M.actions[1] = { "spell", M.SpellID("Sprint") }
    eq(Layout.ApplyBars(), 1, "one button again")
    ok(Layout.CanUndoBars(), "can undo")
    eq(Layout.UndoBars(), 21, "put back")
    ok(Chat("21 buttons put back."), "said so")
    eq(Held(1), "spell 17348", "slot 1 back")
    eq(Held(3), "item 5512", "slot 3 back")
    eq(Held(4), "companion 7", "slot 4 still untouched")
    eq(Held(61), "macro hh", "slot 61 back")
    eq(Held(62), "empty", "slot 62 empty again")
    eq(Held(73), "empty", "slot 73 empty again")
    eq(M.cursor, nil, "cursor empty")
    eq(#M.macros, 6, "no macro is ever deleted")
    ok(not Layout.CanUndoBars(), "nothing left to undo")
    eq(Layout.UndoBars(), 0, "a second undo does nothing")
    ok(Chat("no buttons to put back"), "and says so")
    NoErrors(ns)
end)

test("layout: unticked lines, refused buttons, combat and a full macro list", function()
    local ns = Start()
    local Layout = ns.Layout
    Layout.SetSkipped(LayoutRow(ns, "main2"), true)
    ok(Layout.Skipped(LayoutRow(ns, "main2")), "skipped")
    M.refuseSlots[5] = true
    eq(Layout.ApplyBars(), 21, "23 lines, one unticked, one refused")
    eq(Held(2), "empty", "the unticked line stays")
    eq(Held(5), "empty", "the refused button")
    ok(Chat("The game did not take: Rupture."), "the refusal is told")
    eq(M.cursor, nil, "cursor empty after a refusal")
    Layout.SetSkipped(LayoutRow(ns, "main2"), false)
    eq(ns.db.layout.skip[1].main2, nil, "ticked again")

    -- What the player holds on the mouse is theirs.
    M.cursor = { "item", 1 }
    eq(Layout.ApplyBars(), 0, "cursor in use")
    ok(Chat("put down what is on the mouse cursor first."), "said so")
    eq(M.cursor[2], 1, "still on the cursor")
    eq(Layout.UndoBars(), 0, "undo refuses too")
    M.cursor = nil

    M.inCombat = true
    eq(Layout.ApplyBars(), 0, "bars in combat")
    eq(Layout.UndoBars(), 0, "undo in combat")
    eq(Layout.ApplyKeys(), 0, "keys in combat")
    eq(Layout.UndoKeys(), 0, "keys back in combat")
    ok(Chat("action bars cannot be changed in combat."), "bars message")
    ok(Chat("key bindings cannot be changed in combat."), "keys message")
    eq(Held(2), "empty", "nothing changed in combat")
    M.inCombat = false

    -- A game without the function: say so, change nothing.
    local place, bind = PlaceAction, SetBinding
    PlaceAction, SetBinding = nil, nil
    local ok1, bars = pcall(Layout.ApplyBars)
    local ok2, keys = pcall(Layout.ApplyKeys)
    local barsProblem, keysProblem = Layout.BarsProblem(), Layout.KeysProblem()
    PlaceAction, SetBinding = place, bind
    ok(ok1 and ok2, "no error without the functions")
    eq(bars, 0, "no bars without PlaceAction")
    eq(keys, 0, "no keys without SetBinding")
    ok(string.find(barsProblem, "PlaceAction", 1, true), "names the missing function")
    ok(string.find(keysProblem, "SetBinding", 1, true), "names the missing function")
    eq(Layout.BarsProblem(), nil, "fine again")

    -- No room for a macro: the plain ability goes on the button, and that is told once.
    ns = Start()
    Layout = ns.Layout
    for i = 1, 30 do CreateMacro("c" .. i, "x", "/cast Kick", true) end
    for i = 1, 120 do CreateMacro("a" .. i, "x", "/cast Kick", false) end
    M.printed = {}
    eq(Layout.ApplyBars(), 23, "all lines")
    eq(#M.macros, 150, "no macro created")
    eq(Held(1), "spell " .. M.SpellID("Hemorrhage"), "the plain builder")
    eq(Held(62), "spell " .. M.SpellID("Ghostly Strike"), "plain Ghostly Strike")
    ok(Chat("5 buttons got the plain ability: no free macro slot"), "told once")
    eq((Layout.Pending()), 0, "and that counts as done")
    NoErrors(ns)
end)

test("layout: set the keys, then put them back", function()
    local ns = Start()
    local Layout = ns.Layout
    local _, pending = Layout.Pending()
    eq(pending, 9, "keys to set")
    eq(Layout.KeyStatus(LayoutRow(ns, "second1")), "same", "Q is right already")
    eq(Layout.CommandText(Layout.KeyNow(LayoutRow(ns, "second3"))), "Reply to whisper", "what R does now")
    eq(Layout.CommandText(Layout.KeyNow(LayoutRow(ns, "second5"))), "nothing", "an unused key")
    ok(not Layout.CanUndoKeys(), "nothing to undo yet")

    Layout.SetSkipped(LayoutRow(ns, "second4"), true)   -- F keeps its job
    M.refuseKeys.G = true
    eq(Layout.ApplyKeys(), 7, "set")
    ok(Chat("7 keys set. The game did not take: G."), "said so")
    eq(M.bindings.R, "MULTIACTIONBAR1BUTTON3", "R")
    eq(M.bindings["SHIFT-Q"], "MULTIACTIONBAR1BUTTON5", "Shift+Q")
    eq(M.bindings.V, "MULTIACTIONBAR1BUTTON8", "V")
    eq(M.bindings.F, "ASSISTTARGET", "the unticked key")
    eq(M.bindings.G, nil, "the refused key")
    eq(M.bindings["1"], "ACTIONBUTTON1", "a key that was right")
    eq(M.savedBindings, 1, "bindings saved once")
    eq(Layout.ApplyKeys(), 0, "a second press changes nothing")
    eq(M.savedBindings, 1, "and saves nothing")

    ok(Layout.CanUndoKeys(), "can undo")
    eq(Layout.UndoKeys(), 7, "put back")
    eq(M.bindings.R, "REPLY", "R back")
    eq(M.bindings.V, "NAMEPLATES", "V back")
    eq(M.bindings["SHIFT-Q"], nil, "Shift+Q does nothing again")
    eq(M.savedBindings, 2, "saved again")
    ok(not Layout.CanUndoKeys(), "nothing left to undo")
    eq(Layout.UndoKeys(), 0, "a second undo does nothing")
    NoErrors(ns)
end)

test("layout: the record of old bars and keys survives /rh reset", function()
    local ns = Start()
    M.actions[1] = { "spell", M.SpellID("Sprint") }
    ns.Layout.ApplyBars()
    ns.Layout.ApplyKeys()
    ns.Layout.SetSkipped(LayoutRow(ns, "main2"), true)
    SlashCmdList.ROGUEHELPER("reset")
    ok(not ns.Layout.Skipped(LayoutRow(ns, "main2")), "the ticks are settings: reset")
    ok(ns.Layout.CanUndoBars() and ns.Layout.CanUndoKeys(), "the record is kept")
    ns.Layout.UndoBars()
    eq(Held(1), "spell " .. M.SpellID("Sprint"), "and still works")
    NoErrors(ns)
end)

test("layout: hidden values change nothing wrongly", function()
    local ns = Start(nil, HideEverything)
    M.inCombat = false
    local bars = ns.Layout.Pending()
    ok(bars >= 0, "counting works")
    ns.Layout.ApplyBars()
    ns.Layout.ApplyKeys()
    ns.Layout.UndoBars()
    ns.Layout.UndoKeys()
    NoErrors(ns)
end)

test("options: the tick for the game's setting that fills free buttons", function()
    local ns = Start()
    local Layout = ns.Layout
    SwitchTo("combatSwords")
    M.Advance(3)
    eq(M.cvars.AutoPushSpellToActionBar, "1", "the addon leaves the game's setting alone by itself")
    SlashCmdList.ROGUEHELPER("bars")
    local function Tick()
        for _, widget in ipairs(Widgets("CheckButton")) do
            if widget.setting == "AutoPushSpellToActionBar" then return widget end
        end
        error("no tick for the game's setting", 2)
    end
    ok(TextShown("The game puts new spells on free buttons"), "the line")
    eq(Tick():GetChecked(), true, "ticked: the game's setting is on")
    ok(Tick():IsEnabled(), "can be clicked")

    Tick():Click()
    eq(M.cvars.AutoPushSpellToActionBar, "0", "unticked: the game's setting is off")
    eq(Tick():GetChecked(), false, "and the tick shows it")
    ok(TextShown("now off"), "the line says so")
    eq(M.Push("Riposte"), nil, "the game places nothing any more")
    ok(string.find(Layout.PushStatus(), "is off", 1, true), "/rh status agrees")
    Tick():Click()
    eq(M.cvars.AutoPushSpellToActionBar, "1", "ticked again")
    eq(Tick():GetChecked(), true, "shown")

    -- The tick follows the game when the setting is changed with /console.
    M.cvars.AutoPushSpellToActionBar = "0"
    ns.Fire("LAYOUT")
    M.Advance(1)
    eq(Tick():GetChecked(), false, "follows the game")
    M.cvars.AutoPushSpellToActionBar = "1"
    ns.Fire("LAYOUT")
    M.Advance(1)
    eq(Tick():GetChecked(), true, "and back")

    -- A game that does not take the change: the tick shows what the game says.
    M.cvarsLocked = true
    Tick():Click()
    eq(M.cvars.AutoPushSpellToActionBar, "1", "not changed")
    eq(Tick():GetChecked(), true, "the tick is back")
    eq(Printed("the game did not take the change. Type /console AutoPushSpellToActionBar 0"), 1, "said, with the command")
    M.cvarsLocked = false

    -- Not in a fight.
    M.inCombat = true
    M.Fire("PLAYER_REGEN_DISABLED")
    local done, why = Layout.SetAutoPush(false)
    eq(done, false, "refused in combat")
    ok(string.find(why, "in combat", 1, true), "with the reason")
    eq(M.cvars.AutoPushSpellToActionBar, "1", "untouched in combat")
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")

    -- A game that does not know the setting: nothing to click.
    M.cvars.AutoPushSpellToActionBar = nil
    ns.Fire("LAYOUT")
    M.Advance(1)
    ok(not Tick():IsEnabled(), "greyed when the game does not tell")
    ok(TextShown("the game does not tell this setting"), "and said")
    NoErrors(ns)
end)

test("options: the bars and keys tab", function()
    local ns = Start()
    SlashCmdList.ROGUEHELPER("bars")
    eq(RogueHelperOptions:IsShown(), true, "/rh bars opens the window")
    ok(TextShown("The key does now"), "column titles")
    ok(TextShown("RH Ghostly (new macro)"), "a proposed macro")
    ok(TextShown("Reply to whisper"), "what a key does now")
    ok(TextShown("23 button(s) and 9 key(s) differ"), "status line")
    eq(#Widgets("CheckButton"), 47, "a tick and a \"mine\" tick per line, and the game's setting")
    ok(TextShown("Mine"), "the column of the mine ticks")
    ok(not ButtonNamed("Put the bars back"):IsEnabled(), "nothing to put back yet")

    local row
    for _, widget in ipairs(Widgets("Frame")) do
        if widget.item and widget.item.id == "second2" then row = widget end
    end
    ok(row, "no line for the second bar's button 2")
    row:GetScript("OnEnter")(row)
    eq(GameTooltip._lines[1], "E - RH Ghostly (new macro)", "tooltip title")
    eq(GameTooltip._lines[2], "Action slot 62, key command MULTIACTIONBAR1BUTTON2", "tooltip slot")
    eq(GameTooltip._lines[3], row.item.macro.body, "tooltip macro")
    row:GetScript("OnLeave")(row)

    -- Unticking a line takes it out of both counts.
    row.check:Click()
    eq(ns.db.layout.skip[1].second2, true, "unticked, for this talent group")
    ok(ButtonNamed("Fill the bars (22)"), "one button fewer")
    row.check:Click()

    ButtonNamed("Fill the bars (23)"):Click()
    eq(Held(62), "macro RH Ghostly", "filled")
    ok(not ButtonNamed("Fill the bars (0)"):IsEnabled(), "nothing left to fill")
    ok(TextShown("as proposed"), "lines now match")
    ButtonNamed("Set the keys (9)"):Click()
    eq(M.bindings.R, "MULTIACTIONBAR1BUTTON3", "keys set")
    ok(TextShown("Your bars and keys already match every ticked line."), "all done")

    -- "Mine": what the button holds becomes the plan for the line.
    M.actions[62] = { "spell", M.SpellID("Sprint") }
    ns.Options.Refresh()
    ok(ButtonNamed("Fill the bars (1)"), "the button differs")
    row.mine:Click()
    eq(ns.db.layout.mine[1].second2.id, M.SpellID("Sprint"), "marked, for this talent group")
    ok(TextShown("yours: Sprint"), "shown as the plan")
    ok(not ButtonNamed("Fill the bars (0)"):IsEnabled(), "and nothing to fill")
    row:GetScript("OnEnter")(row)
    eq(GameTooltip._lines[3], "Marked \"mine\". The proposal was RH Ghostly.", "tooltip names the proposal")
    row:GetScript("OnLeave")(row)
    row.mine:Click()
    eq(ns.db.layout.mine[1].second2, nil, "unmarked")
    ButtonNamed("Fill the bars (1)"):Click()
    eq(Held(62), "macro RH Ghostly", "the proposal again")

    -- A change made by hand shows up by itself.
    M.actions[1] = nil
    M.Fire("ACTIONBAR_SLOT_CHANGED", 1)
    M.Advance(0.5)
    ok(ButtonNamed("Fill the bars (1)"), "the window noticed")

    ButtonNamed("Put the bars back"):Click()
    eq(Held(62), "empty", "bars back")
    ButtonNamed("Put the keys back"):Click()
    eq(M.bindings.R, "REPLY", "keys back")
    ok(not ButtonNamed("Put the keys back"):IsEnabled(), "nothing left to put back")

    M.inCombat = true
    ns.Options.Refresh()
    ok(TextShown("In combat: bars and keys can only be changed after the fight."), "combat note")
    M.inCombat = false
    SlashCmdList.ROGUEHELPER("keys")
    eq(RogueHelperOptions:IsShown(), true, "/rh keys keeps it open")
    NoErrors(ns)
end)

---------------------------------------------------------------------------
-- Probe
---------------------------------------------------------------------------
local function SampleText(label)
    local sample = RogueProbeDB.samples and RogueProbeDB.samples[label]
    ok(sample, "no sample '" .. label .. "'")
    return table.concat(sample, "\n")
end

test("probe: /rprobe writes down what it can read", function()
    local ns = Start()
    M.ActionButton("ActionButton1", 1)
    M.actions[1] = { "spell", M.SpellID("Hemorrhage") }
    SlashCmdList.ROGUEPROBE("")
    local text = SampleText("out of combat")
    ok(not string.find(text, "ERROR", 1, true), "an ERROR in the sample:\n" .. text)
    ok(not string.find(text, "SECRET", 1, true), "a SECRET in a game that hides nothing")
    ok(string.find(text, "combo GetComboPoints = 0", 1, true), "combo points")
    ok(string.find(text, "talents = 5/0/15", 1, true), "talents")
    ok(string.find(text, "step curve at 0.75 (expect 1) = 1", 1, true), "curve")
    ok(string.find(text, "ActionButton1 holds (GetActionInfo) = spell", 1, true), "action button")
    ok(string.find(text, "exists: canaccessvalue = missing", 1, true), "existence list")
    ok(string.find(text, "exists: PlaceAction = function", 1, true), "what the bars need")
    ok(string.find(text, "key Q runs = MULTIACTIONBAR1BUTTON1", 1, true), "what a key runs")
    ok(string.find(text, "Garrote asked by name has spell ID = 703", 1, true), "the rank a name gives")
    ok(string.find(text, "C_Secrets.ShouldUnitHealthMaxBeSecret(target) = ", 1, true), "is the target's health hidden")
    ok(string.find(text, "GetWeaponEnchantInfo = ", 1, true), "what is on the weapons")
    ok(string.find(text, "Mutilate", 1, true) == nil, "only the probe's own spell list")
    ok(Chat("Type /reload to write the results to disk."), "chat summary")
    eq(RogueProbeDB.format, 2, "format")

    M.stealthed = true
    SlashCmdList.ROGUEPROBE("")
    SampleText("in stealth")
    NoErrors(ns)
end)

test("probe: samples a fight by itself, with hidden values", function()
    local ns = Start(nil, HideEverything)
    M.combo = 3
    M.inCombat = true
    M.Fire("PLAYER_REGEN_DISABLED")
    M.Cast("Hemorrhage")
    M.riposteProc = true
    M.Fire("SPELL_UPDATE_USABLE")
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Advance(3.5)
    local text = SampleText("in combat")
    ok(string.find(text, "combo GetComboPoints = SECRET", 1, true), "hidden combo points")
    ok(string.find(text, "target GUID = SECRET", 1, true), "hidden GUID")
    ok(string.find(text, "curve Evaluate(GetComboPoints) (1 from 3 points) = SECRET", 1, true), "curve on a hidden value")
    ok(not string.find(text, "ERROR", 1, true), "an ERROR in the sample:\n" .. text)
    eq(RogueProbeDB.sampleError, nil, "sample error")
    eq(#RogueProbeDB.casts, 1, "casts logged")
    ok(string.find(RogueProbeDB.casts[1], "(Hemorrhage)", 1, true), "cast line: " .. RogueProbeDB.casts[1])
    ok(string.find(RogueProbeDB.casts[1], "points SECRET/SECRET -> SECRET/SECRET", 1, true),
        "points in the cast line: " .. RogueProbeDB.casts[1])
    eq(#RogueProbeDB.swaps, 1, "target changes logged")
    ok(string.find(RogueProbeDB.swaps[1], "attackable=", 1, true), "swap line: " .. RogueProbeDB.swaps[1])
    ok(Chat("hidden from addons"), "chat summary")
    NoErrors(ns)
end)

test("probe: the cast log shows which button was pressed and the combo points", function()
    local ns = Start()
    M.actions[1] = { "macro", "RH Ghostly" }
    UseAction(1)
    M.Advance(0.5)
    eq(#RogueProbeDB.casts, 0, "nothing is logged outside a fight")
    M.inCombat = true
    M.combo = 2
    UseAction(1)
    M.Cast("Ghostly Strike", 20)
    M.Advance(0.5)
    eq(#RogueProbeDB.casts, 2, "a press and a cast")
    local log = table.concat(RogueProbeDB.casts, " || ")
    ok(string.find(log, "pressed slot 1 (macro", 1, true), "press line: " .. log)
    ok(string.find(log, "text RH Ghostly, points 2/2 -> 3/3", 1, true), "points of the press: " .. log)
    ok(string.find(log, "(Ghostly Strike), castGUID plain string, points 2/2 -> 3/3", 1, true), "cast line: " .. log)
    -- The same press with no effect, many times: one line with a count.
    for _ = 1, 5 do
        UseAction(1)
        M.Advance(0.5)
    end
    eq(#RogueProbeDB.casts, 3, "five presses that change nothing make one line")
    ok(string.find(RogueProbeDB.casts[3], "points 3/3 -> 3/3 (5 times, the last at ", 1, true),
        "counted line: " .. RogueProbeDB.casts[3])
    -- A hidden slot number is left alone.
    M.secret.combo = true
    UseAction(M.Secret and M.Secret(1) or 1)
    M.Advance(0.5)
    NoErrors(ns)
end)

test("probe: works for another class too", function()
    M.Reset()
    M.class = "MAGE"
    M.LoadAddon()
    SlashCmdList.ROGUEPROBE("")
    SampleText("out of combat")
end)

---------------------------------------------------------------------------
-- 0.6.0: the rules by time as a switch, the fight clock, poisons and stones,
-- and a macro text the game gives back with another end
---------------------------------------------------------------------------
test("rotation: the rules by time can be switched off", function()
    local ns = Start()
    local function Keys()
        local keys = {}
        for _, row in ipairs(ns.Rotations.current.rows) do keys[row.key or "?"] = true end
        return keys
    end
    local function LowWithDeathMarkUsed()
        Fight()
        Cast("Garrote")
        M.combo = 4
        Tick()
        Cast("Death Mark", 10)
        M.combo, M.energy, M.target.health = 4, 100, 390
        Tick()
        return CheckDisplay(ns, "under 10 seconds, Death Mark on cooldown").spell
    end
    ok(#ns.Rotations.Build().breaks.hp > 0, "health thresholds while the rules are on")
    ok(Keys().finishSeconds and Keys().bleedSeconds and Keys().fightSeconds, "the rows about seconds")
    eq(LowWithDeathMarkUsed(), "eviscerate", "rules on: Eviscerate in the last seconds")

    ns.Rotations.Set("useTime", false)
    eq(ns.db.shared.useTime, false, "stored once, for every build")
    eq(#ns.Rotations.Build().breaks.hp, 0, "no health band is compiled")
    local keys = Keys()
    ok(keys.useTime and keys.fightSeconds, "the switch and the fight length stay")
    ok(not keys.finishSeconds and not keys.finishPoints and not keys.bleedSeconds and not keys.sliceSeconds,
        "the rows about the last seconds are gone")
    Tick()
    eq(CheckDisplay(ns, "rules off, same moment").spell, "rupture", "rules off: Rupture as on a fresh target")
    Sweep(ns, "rules by time off")

    ns.Rotations.Set("useTime", true)
    eq(ns.db.shared.useTime, nil, "the default is not stored")
    ok(#ns.Rotations.Build().breaks.hp > 0, "thresholds are back")
    NoErrors(ns)
end)

test("display: the fight clock under the icon", function()
    local ns = Start()
    Tick()
    eq(RogueHelperIcon.clock._text, "", "off at first")
    ns.db.icon.clock = true
    ns.Fire("SETTINGS")
    Tick()
    eq(RogueHelperIcon.clock._text, "~25s", "before the first attack: what is expected")
    eq(ns.Tracker.FightAge(), nil, "no fight yet")
    Fight()
    M.Cast("Hemorrhage")
    M.Advance(15.5)
    Tick()
    eq(RogueHelperIcon.clock._text, "15 / 25s", "seconds fought / seconds expected")
    ns.Rotations.Set("fightSeconds", 100)
    Tick()
    eq(RogueHelperIcon.clock._text, "15 / 100s", "the player's own number")
    ns.db.icon.clock = false
    ns.Fire("SETTINGS")
    Tick()
    eq(RogueHelperIcon.clock._text, "", "off again")
    NoErrors(ns)
end)

local function PoisonTexts()
    local texts = {}
    local labels = M.Regions(RogueHelperPoisons, function(r) return r._kind == "FontString" and type(r._text) == "string" end)
    for i = 1, #labels do texts[labels[i]._text] = true end
    return texts
end

local function GivePoisons()
    M.Give(6947, 5, "Instant Poison", 20)
    M.Give(8928, 3, "Instant Poison VI", 60)
    M.Give(8926, 20, "Instant Poison IV", 44)
    M.Give(2892, 4, "Deadly Poison", 30)
end

test("poisons: the best rank in the bags goes on the button of its hand", function()
    local ns = Start(nil, GivePoisons)
    local P = ns.Poisons
    local main, off = P.HANDS[1], P.HANDS[2]
    eq(P.Best("instant").id, 8928, "the highest rank")
    eq(P.Best("instant").count, 3, "how many")
    eq(P.Best("wound"), nil, "none in the bags")
    eq(P.MacroText(main), "/use item:8928\n/use 16\n/click StaticPopup1Button1", "main hand")
    eq(P.MacroText(off), "/use item:2892\n/use 17\n/click StaticPopup1Button1", "off hand")
    eq(RogueHelperPoisonMain._attributes.type, "macro", "a macro button")
    eq(RogueHelperPoisonMain._attributes.macrotext, P.MacroText(main), "the text is on the button")
    eq(RogueHelperPoisonOff._attributes.macrotext1, P.MacroText(off), "also for the left mouse button")
    eq(M.EffectiveShown(RogueHelperPoisonMain), true, "shown")
    eq(P.Coating(main), false, "nothing on the weapon")
    -- No word for it: the picture is grey and has a red bar along its top.
    local face = RogueHelperPoisonMain.face
    eq(face.bare._shown, true, "the button shows it with a red bar")
    eq(tostring(face.icon._grey) .. " " .. face.icon._vertex[1], "true 0.7", "and a grey, darker picture")
    eq(face.bare._color[1] .. " " .. face.bare._point[1], "0.95 TOPRIGHT", "red, along the top")
    ok(not PoisonTexts()["|cffff4040none|r"], "the word is gone")
    -- A stone the bags do not hold: the picture of the best stone the game knows, not a question mark.
    eq(RogueHelperStoneMain.face.icon._texture, 130000 + 23529, "the stone button has a stone's picture")
    eq(RogueHelperStoneMain.face.icon._grey, true, "in grey")

    -- The click is the player's. The model does what the game would do with the text.
    eq(M.Press(RogueHelperPoisonMain), "applied", "a click")
    M.Advance(0.5)
    eq(P.Best("instant").count, 2, "one used")
    local coated, seconds, charges = P.Coating(main)
    eq(coated, true, "on the weapon")
    near(seconds, 1799.5, "seconds left")
    eq(charges, 60, "charges")
    local texts = PoisonTexts()
    ok(texts["29m"] and texts["60"] and texts["2"], "time, charges and count on the button")
    eq(table.concat(P.Describe(main), " "),
        "A click puts Instant Poison VI on the weapon (2 in the bags). "
        .. "Stone button: no Sharpening stone (edged weapons) in the bags. "
        .. "On the weapon now: Instant Poison VI, 29m left, 60 charges. No stone on the weapon now.", "in words")
    -- The time runs down by itself.
    M.Advance(1500)
    ok(PoisonTexts()["|cffffd2004m|r"], "under five minutes in yellow")

    -- Two stacks count together; a rank or a stone the list does not have is known by its name.
    M.Give(8928, 4, "Instant Poison VI", 60)
    M.Advance(0.5)
    eq(P.Best("instant").count, 6, "two stacks")
    M.Give(99001, 2, "Instant Poison VII", 70)
    M.Give(12404, 7, "Dense Sharpening Stone", 45)
    M.Give(23122, 9, "Consecrated Sharpening Stone", 60)
    M.Give(99002, 1, "Elemental Sharpening Stone", 60)
    M.Advance(0.5)
    eq(P.Best("instant").id, 99001, "a new rank, by name and item level")
    eq(P.Best("sharpening").id, 99002, "a stone by name; the Consecrated one is the last choice")
    P.Choose(off, "sharpening")
    eq(RogueHelperPoisonOff._attributes.macrotext, "/use item:99002\n/use 17\n/click StaticPopup1Button1", "a stone on the off hand")
    eq(M.Press(RogueHelperPoisonOff), "applied", "a click")
    M.Advance(0.5)
    eq(P.Best("sharpening").id, 12404, "the next best stone")

    -- Nothing chosen, nothing in the bags, no weapon: the button does nothing.
    P.Choose(off, "none")
    eq(P.MacroText(off), "", "nothing chosen")
    eq(M.Press(RogueHelperPoisonOff), "nothing", "a click does nothing")
    P.Choose(off, "wound")
    eq(P.MacroText(off), "", "none in the bags")
    eq(P.Describe(off)[1], "No Wound Poison in the bags.", "in words")
    P.Choose(off, "deadly")
    M.weapons[17] = nil
    M.Fire("UNIT_INVENTORY_CHANGED", "player")
    M.Advance(0.5)
    eq(P.MacroText(off), "", "no weapon")
    eq(RogueHelperPoisonOff._attributes.macrotext, "", "the button follows")
    eq(P.Describe(off)[1], "No weapon in this hand.", "in words")
    NoErrors(ns)
end)

test("poisons: asking first, hiding, moving and resetting", function()
    local ns = Start(nil, GivePoisons)
    local P = ns.Poisons
    local main = P.HANDS[1]
    eq(ns.db.poisons.main .. " " .. ns.db.poisons.off, "instant deadly", "the first choice")
    eq(M.Press(RogueHelperPoisonMain), "applied", "the first poison")
    M.Advance(0.5)
    eq(M.Press(RogueHelperPoisonMain), "applied", "replaced without a question")
    M.Advance(0.5)
    eq(M.popup, false, "no question left open")

    ns.db.poisons.confirm = false
    ns.Fire("SETTINGS")
    eq(P.MacroText(main), "/use item:8928\n/use 16", "no line that answers the question")
    eq(M.Press(RogueHelperPoisonMain), "asked", "the game asks")
    eq(P.Best("instant").count, 1, "nothing used")

    ns.db.poisons.shown = false
    ns.Fire("SETTINGS")
    eq(RogueHelperPoisons:IsShown(), false, "hidden")
    eq(RogueHelperPoisonMain._attributes.macrotext, "", "and empty")
    eq(M.Press(RogueHelperPoisonMain), "hidden", "a hidden button cannot be clicked")
    ns.db.poisons.shown = true
    ns.db.poisons.x, ns.db.poisons.size = 300, 40
    ns.Fire("SETTINGS")
    eq(RogueHelperPoisons:IsShown(), true, "shown again")
    eq(RogueHelperPoisonMain._size[1], 40, "size")
    P.ResetPosition()
    eq(ns.db.poisons.x, 0, "back to the middle")

    -- /rh reset gives the first choices back and the buttons follow.
    P.Choose(main, "wound")
    SlashCmdList.ROGUEHELPER("reset")
    M.Advance(0.5)
    eq(ns.db.poisons.main, "instant", "after /rh reset")
    eq(RogueHelperPoisonMain._attributes.macrotext, "/use item:8928\n/use 16\n/click StaticPopup1Button1", "the button after /rh reset")
    NoErrors(ns)
end)

test("poisons: nothing about the buttons changes in a fight", function()
    local ns = Start(nil, GivePoisons)
    local P = ns.Poisons
    local main = P.HANDS[1]
    local before = RogueHelperPoisonMain._attributes.macrotext
    Fight()
    P.Choose(main, "deadly")
    ns.db.poisons.shown, ns.db.poisons.size = false, 48
    ns.Fire("SETTINGS")
    M.Give(22054, 1, "Deadly Poison V", 60)
    M.Fire("UNIT_INVENTORY_CHANGED", "player")
    M.Advance(2)
    eq(RogueHelperPoisonMain._attributes.macrotext, before, "the text waits")
    eq(RogueHelperPoisons:IsShown(), true, "still shown")
    eq(P.Waiting(), true, "the change waits for the end of the fight")
    eq(P.Best("deadly").id, 22054, "the bags are read all the same")
    SlashCmdList.ROGUEHELPER("poisons")
    ok(TextShown("In combat: the buttons follow these settings after the fight."), "the tab says so")
    NoErrors(ns)

    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    M.Advance(0.5)
    eq(P.Waiting(), false, "done after the fight")
    eq(RogueHelperPoisons:IsShown(), false, "hidden now")
    ns.db.poisons.shown = true
    ns.Fire("SETTINGS")
    eq(RogueHelperPoisonMain._attributes.macrotext, "/use item:22054\n/use 16\n/click StaticPopup1Button1", "the new choice")
    eq(RogueHelperPoisonMain._size[1], 48, "the new size")
    NoErrors(ns)

    -- A /reload in the middle of a fight: the buttons come when it is over.
    ns = Start(nil, function()
        GivePoisons()
        M.inCombat = true
    end)
    eq(RogueHelperPoisons, nil, "no secure frame is made in combat")
    eq(ns.Poisons.MacroText(ns.Poisons.HANDS[1]), "", "nothing read yet")
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    M.Advance(0.5)
    eq(RogueHelperPoisonMain._attributes.macrotext, "/use item:8928\n/use 16\n/click StaticPopup1Button1", "made after the fight")
    NoErrors(ns)
end)

test("poisons: hidden values about the weapons cause no error", function()
    local ns = Start(nil, function()
        HideEverything()
        M.secret.coats = true
        GivePoisons()
    end)
    local P = ns.Poisons
    eq(M.Press(RogueHelperPoisonMain), "applied", "a click")
    M.Advance(3)
    eq(P.Coating(P.HANDS[1]), nil, "the game does not tell")
    eq(P.OnWeapon(P.HANDS[1]), nil, "nor does the tooltip")
    local words = P.Describe(P.HANDS[1])
    eq(words[#words], "The game does not tell what is on the weapon now.", "in words")
    ok(not PoisonTexts()["29m"], "no time is shown")
    eq(RogueHelperPoisonMain.face.bare._shown, false, "and no red bar: it is not known")
    eq(RogueHelperPoisonMain.face.icon._grey, false, "the picture keeps its colour")
    Fight()
    M.Advance(3)
    SlashCmdList.ROGUEPROBE("")
    ok(string.find(SampleText("in combat"), "GetWeaponEnchantInfo = ", 1, true), "the probe writes the weapons down")
    ok(string.find(SampleText("in combat"), "poisons in the bags = instant=8928 x 2, deadly=2892 x 4", 1, true), "and the bags")
    ok(string.find(SampleText("in combat"), "poison clicks = main click=instant, main shift=none", 1, true), "and the clicks")
    ok(string.find(SampleText("in combat"), "weapon tooltip, main hand = 3 lines, 2 hidden, about a coating: none", 1, true),
        "hidden tooltip lines are counted, not read")
    NoErrors(ns)
end)

test("probe: a click on a weapon button is written down", function()
    local ns = Start(nil, GivePoisons)
    local P = ns.Poisons
    M.Advance(3)
    eq(M.Press(RogueHelperPoisonMain), "applied", "a click")
    M.Advance(6)
    local line = RogueProbeDB.weapons[1]
    ok(line, "no line for the click")
    ok(string.find(line, "main hand, LeftButton, keys none, choice instant, item 8928, text [/use item:8928 ; /use 16", 1, true),
        "what the click was set to: " .. line)
    ok(string.find(line, "carried 3 -> 2", 1, true), "the count before and after: " .. line)
    ok(string.find(line, "weapons false | 0 | 0 | nil | false | 0 | 0 | nil -> true | ", 1, true), "the weapons before and after: " .. line)
    ok(string.find(line, "tooltip after: 3 lines, 0 hidden, about a coating: Instant Poison VI (30 min) (60 |4Charge:Charges;)", 1, true),
        "the tooltip line about the poison: " .. line)

    P.Choose(P.HANDS[2], "deadly", "shift")
    P.Choose(P.HANDS[2], "none")
    M.Advance(1)
    eq(M.Press(RogueHelperPoisonOff, "shift"), "applied", "Shift + click")
    M.Advance(6)
    eq(M.Press(RogueHelperPoisonOff), "nothing", "a click with no choice")
    M.Advance(6)
    eq(#RogueProbeDB.weapons, 3, "one line for each click")
    ok(string.find(RogueProbeDB.weapons[2], "off hand, LeftButton, keys shift, choice deadly, item 2892", 1, true),
        "the key held: " .. RogueProbeDB.weapons[2])
    ok(string.find(RogueProbeDB.weapons[3], "keys none, choice none, item none found, text []", 1, true),
        "a click that does nothing is a line too: " .. RogueProbeDB.weapons[3])

    SlashCmdList.ROGUEPROBE("")
    ok(string.find(SampleText("out of combat"), "weapon tooltip, off hand = 3 lines, 0 hidden, about a coating: Deadly Poison (", 1, true),
        "the sample has the tooltip lines")
    ok(string.find(SampleText("out of combat"), "off ctrl=none, main stone=sharpening, off stone=sharpening, stone buttons shown", 1, true),
        "and the stone buttons")

    -- A stone button is listened to as well.
    M.Give(2863, 8, "Coarse Sharpening Stone", 15)
    M.Advance(1)
    eq(M.Press(RogueHelperStoneMain, "shift"), "applied", "a click on the stone button")
    M.Advance(6)
    local stone = RogueProbeDB.weapons[4]
    ok(stone and string.find(stone, "main hand stone, LeftButton, keys shift, choice sharpening, item 2863", 1, true),
        "the stone button's click: " .. tostring(stone))
    ok(string.find(stone, "about a coating: Sharpened +15 (30 min) ; Instant Poison VI (", 1, true), "both lines of the tooltip: " .. stone)
    NoErrors(ns)
end)

test("options: the poisons tab", function()
    local ns = Start(nil, GivePoisons)
    SlashCmdList.ROGUEHELPER("poisons")
    eq(RogueHelperOptions:IsShown(), true, "/rh poisons opens the window")
    ok(TextShown("3 x Instant Poison VI"), "what the bags hold")
    ok(TextShown("Main hand:|r A click puts Instant Poison VI on the weapon (3 in the bags). "
        .. "Stone button: no Sharpening stone (edged weapons) in the bags. Nothing is on the weapon now."),
        "the hands in words")
    local checks = Widgets("CheckButton")
    -- Five settings. Then for each kind and each hand a box for the click, for
    -- Shift and for Ctrl, and a box for the hand's stone button on the lines
    -- "Nothing" and the two stones.
    eq(#checks, 5 + 6 * #ns.Poisons.KINDS + 2 * 3, "check boxes")
    local function Setting(key)
        for i = 1, #checks do
            if checks[i].key == key then return checks[i] end
        end
        error("no setting " .. key)
    end
    local function Pick(hand, way, kind)
        for i = 1, #checks do
            local check = checks[i]
            if check.kind and check.hand.key == hand and check.way.key == way and check.kind.key == kind then return check end
        end
        return nil
    end
    eq(Pick("main", "click", "instant"):GetChecked(), true, "Instant Poison is ticked for the main hand")
    eq(Pick("off", "click", "deadly"):GetChecked(), true, "Deadly Poison is ticked for the off hand")
    eq(Pick("off", "shift", "none"):GetChecked(), true, "nothing on Shift for the off hand")
    Pick("main", "click", "wound"):Click()
    eq(ns.db.poisons.main, "wound", "Wound Poison for the main hand")
    eq(Pick("main", "click", "instant"):GetChecked(), false, "one choice for a hand")
    eq(Pick("main", "click", "wound"):GetChecked(), true, "the new choice is ticked")
    Pick("off", "click", "instant"):Click()
    eq(ns.db.poisons.off, "instant", "Instant Poison for the off hand")
    Pick("off", "shift", "deadly"):Click()
    eq(ns.db.poisons.offShift, "deadly", "Deadly Poison for the off hand with Shift")
    eq(Pick("off", "shift", "none"):GetChecked(), false, "one choice for a click")
    eq(Pick("off", "click", "instant"):GetChecked(), true, "the plain click keeps its choice")
    ok(TextShown("Shift + click: Deadly Poison (4 in the bags)."), "said in words")
    eq(M.Press(RogueHelperPoisonOff, "shift"), "applied", "a click with Shift")
    M.Advance(0.5)
    eq(M.coats[17].item, 2892, "Deadly Poison is on the off hand")
    M.coats[17] = nil
    M.Fire("UNIT_INVENTORY_CHANGED", "player")
    M.Advance(0.5)
    eq(RogueHelperPoisonOff._attributes.macrotext, "/use item:8928\n/use 17\n/click StaticPopup1Button1", "the button follows")

    -- The stone buttons: a stone or nothing, and a tick that shows or hides them.
    eq(Pick("main", "stone", "sharpening"):GetChecked(), true, "the sharpening stone at first")
    eq(Pick("main", "stone", "instant"), nil, "no box for a poison on a stone button")
    Pick("off", "stone", "weight"):Click()
    eq(ns.db.poisons.offStone, "weight", "a weightstone for the off hand")
    eq(Pick("off", "stone", "sharpening"):GetChecked(), false, "one choice for a stone button")
    Pick("off", "stone", "none"):Click()
    eq(ns.db.poisons.offStone, "none", "or nothing")
    eq(M.EffectiveShown(RogueHelperStoneOff), true, "the stone buttons are shown")
    Setting("stones"):Click()
    eq(ns.db.poisons.stones, false, "the tick is stored")
    eq(M.EffectiveShown(RogueHelperStoneOff), false, "two buttons again")
    eq(M.EffectiveShown(RogueHelperPoisonOff), true, "the first two stay")
    -- The tick for two rows.
    eq(Setting("stack"):GetChecked(), false, "in a row at first")
    Setting("stack"):Click()
    eq(ns.db.poisons.stack, true, "the tick is stored")
    Setting("stack"):Click()
    eq(ns.db.poisons.stack, false, "and taken off again")
    ok(not TextShown("Stone button:"), "the words follow")
    Setting("stones"):Click()
    eq(M.EffectiveShown(RogueHelperStoneOff), true, "and four")

    Setting("confirm"):Click()
    eq(ns.db.poisons.confirm, false, "asking first")
    Setting("shown"):Click()
    eq(RogueHelperPoisons:IsShown(), false, "the buttons are hidden")
    Setting("shown"):Click()
    Setting("locked"):Click()
    eq(ns.db.poisons.locked, false, "unlocked")
    ButtonNamed("+"):Click()
    eq(ns.db.poisons.size, 36, "size")
    ns.db.poisons.x = 77
    ButtonNamed("Buttons back to the middle"):Click()
    eq(ns.db.poisons.x, 0, "position")
    -- A click on a button shows on the open tab.
    eq(M.Press(RogueHelperPoisonOff), "applied", "a click")
    M.Advance(0.5)
    ok(TextShown("2 x Instant Poison VI"), "the count follows")
    ok(TextShown("On the weapon now: Instant Poison VI, 29m left, 60 charges."), "the weapon follows, by name")
    NoErrors(ns)
end)

test("poisons: the mouseover lists every click and what the bags lack", function()
    -- As the owner had it: stones in the bags, no poison, Deadly on Shift for the off hand.
    local ns = Start(nil, function() M.Give(2863, 8, "Coarse Sharpening Stone", 15) end)
    local P = ns.Poisons
    for _, hand in ipairs(P.HANDS) do P.Choose(hand, "sharpening") end
    P.Choose(P.HANDS[2], "deadly", "shift")
    M.Advance(1)
    local function Hover(button)
        button:GetScript("OnEnter")(button)
        return table.concat(GameTooltip._lines, "\n")
    end
    eq(Hover(RogueHelperPoisonOff), table.concat({
        "Rogue Helper: off hand",
        "Click: Coarse Sharpening Stone (8 in the bags)",
        "Shift + click: Deadly Poison - none in the bags",
        "Ctrl + click: nothing",
        "On the weapon now: nothing",
        "/rh poisons changes the choices.",
    }, "\n"), "the off hand")
    eq(Hover(RogueHelperPoisonMain), table.concat({
        "Rogue Helper: main hand",
        "Click: Coarse Sharpening Stone (8 in the bags)",
        "Shift + click: nothing",
        "Ctrl + click: nothing",
        "On the weapon now: nothing",
        "/rh poisons changes the choices.",
    }, "\n"), "the main hand")
    eq(#P.Missing(P.HANDS[1]), 0, "the main hand lacks nothing")
    eq(P.Missing(P.HANDS[2])[1].kind.key, "deadly", "the off hand lacks the poison of its Shift click")
    ok(PoisonTexts()["|cffff4040!|r"], "a red mark on the button")

    M.Give(2892, 2, "Deadly Poison", 30)
    M.Advance(1)
    ok(not PoisonTexts()["|cffff4040!|r"], "the mark goes when the poison is in the bags")

    -- Poisons made a moment ago and on no click: the mouseover says so. The
    -- look into the bags is made at the mouseover, with no event from the game.
    M.bags[0][3] = { id = 6947, count = 5 }
    M.items[6947] = { name = "Instant Poison", level = 20 }
    ok(string.find(Hover(RogueHelperPoisonMain), "In the bags, on no click of this hand: Deadly Poison (2), Instant Poison (5)", 1, true)
        or string.find(Hover(RogueHelperPoisonMain), "In the bags, on no click of this hand: Instant Poison (5), Deadly Poison (2)", 1, true),
        "what is carried and not used: " .. Hover(RogueHelperPoisonMain))
    ok(string.find(Hover(RogueHelperPoisonOff), "In the bags, on no click of this hand: Instant Poison (5)", 1, true), "the off hand uses the Deadly")

    -- A game that sends only the event for one bag: the count on the buttons follows.
    ok(PoisonTexts()["8"], "eight stones shown")
    M.bags[0][1].count = 7
    M.Fire("BAG_UPDATE", 0)
    M.Advance(1)
    ok(PoisonTexts()["7"] and not PoisonTexts()["8"], "the count after BAG_UPDATE alone")
    eq(M.Press(RogueHelperPoisonOff, "shift"), "applied", "Shift + click")
    M.Advance(2)
    local text = Hover(RogueHelperPoisonOff)
    ok(string.find(text, "Shift + click: Deadly Poison (1 in the bags)", 1, true), "the count follows: " .. text)
    ok(string.find(text, "On the weapon now: Deadly Poison, 29m left, 60 charges\nNo stone on the weapon now", 1, true),
        "what is on the weapon, and what is not: " .. text)
    M.weapons[17] = nil
    ok(string.find(Hover(RogueHelperPoisonOff), "No weapon in this hand.", 1, true), "no weapon")
    NoErrors(ns)
end)

test("poisons: a click with Shift or Ctrl held has a choice of its own", function()
    local ns = Start(nil, function()
        GivePoisons()
        M.Give(12404, 7, "Dense Sharpening Stone", 45)
    end)
    local P = ns.Poisons
    local main, off = P.HANDS[1], P.HANDS[2]
    local YES = "\n/click StaticPopup1Button1"
    eq(P.Choice(off, "shift") .. " " .. P.Choice(main, "ctrl"), "none none", "nothing at first")
    eq(RogueHelperPoisonOff._attributes["shift-macrotext1"], "", "an empty text for Shift")
    eq(M.Press(RogueHelperPoisonOff, "shift"), "nothing", "Shift + click does nothing yet")

    -- Instant on a click, Deadly with Shift, the stone with Ctrl: a poison and a stone on one weapon.
    P.Choose(off, "instant")
    P.Choose(off, "deadly", "shift")
    P.Choose(off, "sharpening", "ctrl")
    eq(ns.db.poisons.off .. " " .. ns.db.poisons.offShift .. " " .. ns.db.poisons.offCtrl, "instant deadly sharpening", "stored")
    eq(ns.db.poisons.main .. " " .. ns.db.poisons.mainShift, "instant none", "the other hand is left alone")
    eq(RogueHelperPoisonOff._attributes.macrotext1, "/use item:8928\n/use 17" .. YES, "the click")
    eq(RogueHelperPoisonOff._attributes["shift-macrotext1"], "/use item:2892\n/use 17" .. YES, "with Shift")
    eq(RogueHelperPoisonOff._attributes["ctrl-macrotext1"], "/use item:12404\n/use 17" .. YES, "with Ctrl")
    eq(P.MacroText(off, "shift"), "/use item:2892\n/use 17" .. YES, "the same text from the module")
    eq(M.Press(RogueHelperPoisonOff), "applied", "a click")
    eq(M.coats[17].item, 8928, "Instant Poison")
    eq(M.Press(RogueHelperPoisonOff, "shift"), "applied", "Shift + click")
    eq(M.coats[17].item, 2892, "Deadly Poison")
    eq(M.Press(RogueHelperPoisonOff, "ctrl"), "applied", "Ctrl + click")
    eq(M.stones[17].item, 12404, "the stone")
    eq(M.coats[17].item, 2892, "the poison stays under it")
    -- A click the addon gives no text of its own does what the plain click does.
    eq(M.Press(RogueHelperPoisonOff, "alt"), "applied", "Alt + click")
    eq(M.coats[17].item, 8928, "Instant Poison again")
    M.Advance(0.5)
    eq(table.concat(P.Describe(off), " "),
        "A click puts Instant Poison VI on the weapon (1 in the bags). Shift + click: Deadly Poison (3 in the bags). "
        .. "Ctrl + click: Dense Sharpening Stone (6 in the bags). Stone button: Dense Sharpening Stone (6 in the bags). "
        .. "On the weapon now: Instant Poison VI, 29m left, 60 charges. On the weapon now: Sharpened +45, 30m left.", "in words")

    -- With nothing on the plain click the picture is of the first click that has a choice.
    P.Choose(off, "none")
    eq(M.Press(RogueHelperPoisonOff), "nothing", "the plain click does nothing now")
    eq(M.Press(RogueHelperPoisonOff, "alt"), "nothing", "and neither does Alt + click")
    ok(PoisonTexts()["3"], "the count of the Deadly Poison is on the button")
    P.Choose(off, "wound", "shift")
    eq(RogueHelperPoisonOff._attributes["shift-macrotext1"], "", "none in the bags: an empty text")
    eq(P.Describe(off)[2], "Shift + click: no Wound Poison in the bags.", "in words")
    P.Choose(off, "wound", "right")
    eq(ns.db.poisons.offRight, nil, "a click the addon does not know is not stored")

    -- In a fight nothing on the button changes; after it the new choice is there.
    Fight()
    P.Choose(off, "deadly", "shift")
    eq(RogueHelperPoisonOff._attributes["shift-macrotext1"], "", "the text waits")
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    M.Advance(0.5)
    eq(RogueHelperPoisonOff._attributes["shift-macrotext1"], "/use item:2892\n/use 17" .. YES, "after the fight")

    SlashCmdList.ROGUEHELPER("reset")
    M.Advance(0.5)
    eq(ns.db.poisons.offShift .. " " .. ns.db.poisons.offCtrl, "none none", "after /rh reset")
    eq(RogueHelperPoisonOff._attributes["shift-macrotext1"], "", "the button after /rh reset")
    NoErrors(ns)
end)

test("poisons: a stone button for each hand, and what is on the weapon by name", function()
    local ns = Start(nil, function()
        GivePoisons()
        M.Give(7964, 8, "Solid Sharpening Stone", 6)
    end)
    local P = ns.Poisons
    local main, off = P.HANDS[1], P.HANDS[2]
    local YES = "\n/click StaticPopup1Button1"
    local function Hover(button)
        button:GetScript("OnEnter")(button)
        return table.concat(GameTooltip._lines, "\n")
    end
    -- The texts on the picture of a button: the picture lies at the button's place.
    local function Texts(button)
        local texts = {}
        local labels = M.Regions(RogueHelperPoisons, function(r)
            local at = r._parent and r._parent._point
            return r._kind == "FontString" and type(r._text) == "string" and r._text ~= ""
                and at and at[1] == "TOPLEFT" and at[4] == button._point[4]
        end)
        for i = 1, #labels do texts[#texts + 1] = labels[i]._text end
        table.sort(texts)
        return table.concat(texts, " ")
    end

    -- Four buttons: the stone pair sits to the right of the first two, which
    -- stay where they were.
    eq(P.Choice(main, "stone") .. " " .. P.Choice(off, "stone"), "sharpening sharpening", "the first choice")
    eq(M.EffectiveShown(RogueHelperStoneMain) and M.EffectiveShown(RogueHelperStoneOff), true, "both stone buttons are shown")
    eq(RogueHelperStoneMain._attributes.type, "macro", "a macro button")
    eq(RogueHelperStoneMain._attributes.macrotext, "/use item:7964\n/use 16" .. YES, "the stone for the main hand")
    eq(RogueHelperStoneOff._attributes.macrotext1, "/use item:7964\n/use 17" .. YES, "and for the off hand")
    eq(RogueHelperStoneMain._attributes["shift-macrotext1"], nil, "no text of its own for a key held")
    eq(RogueHelperPoisons._size[1], 2 * 32 + 4, "the holder is as wide as the first two")
    eq(RogueHelperPoisonMain._point[4] .. " " .. RogueHelperPoisonOff._point[4], "0 36", "the first two")
    eq(RogueHelperStoneMain._point[4] .. " " .. RogueHelperStoneOff._point[4], "78 114", "the stone pair after a gap")
    eq(RogueHelperStoneMain._point[5] .. " " .. RogueHelperStoneOff._point[5], "0 0", "in the same row")
    eq(table.concat(RogueHelperPoisons._clamp, " "), "0 78 0 0", "the edge of the screen holds all four")

    -- Stones under the poisons: two rows, each stone under the poison of its weapon.
    eq(ns.db.poisons.stack, false, "in a row at first")
    ns.db.poisons.stack = true
    ns.Fire("SETTINGS")
    eq(RogueHelperPoisonMain._point[4] .. " " .. RogueHelperPoisonOff._point[4], "0 36", "the first two did not move")
    eq(RogueHelperPoisonMain._point[5] .. " " .. RogueHelperPoisonOff._point[5], "0 0", "nor down")
    eq(RogueHelperStoneMain._point[4] .. " " .. RogueHelperStoneOff._point[4], "0 36", "each stone under its weapon's poison")
    eq(RogueHelperStoneMain._point[5] .. " " .. RogueHelperStoneOff._point[5], "-36 -36", "one row down")
    eq(RogueHelperPoisons._size[1] .. " " .. RogueHelperPoisons._size[2], "68 32", "the holder keeps its size")
    eq(table.concat(RogueHelperPoisons._clamp, " "), "0 0 0 -36", "the edge of the screen holds both rows")
    eq(RogueHelperStoneMain._attributes.macrotext, "/use item:7964\n/use 16" .. YES, "the same click")
    -- In a fight the change waits, like every other one to a secure button.
    Fight()
    ns.db.poisons.stack = false
    ns.Fire("SETTINGS")
    eq(RogueHelperStoneMain._point[5], -36, "still under in the fight")
    eq(P.Waiting(), true, "the change waits")
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    M.Advance(0.5)
    eq(RogueHelperStoneMain._point[4] .. " " .. RogueHelperStoneMain._point[5], "78 0", "beside again after the fight")
    eq(table.concat(RogueHelperPoisons._clamp, " "), "0 78 0 0", "and the edge follows")

    -- A poison, then the stone: the game's call tells only the poison, the
    -- weapon's tooltip names both.
    eq(M.Press(RogueHelperPoisonMain), "applied", "the poison")
    eq(M.Press(RogueHelperStoneMain), "applied", "the stone")
    M.Advance(2)
    local coated, _, charges = P.Coating(main)
    eq(tostring(coated) .. " " .. charges, "true 60", "the call tells the poison alone")
    local on = P.OnWeapon(main)
    eq(on.poison.name .. " / " .. on.stone.name, "Instant Poison VI / Sharpened +6", "the names")
    near(on.poison.seconds, 1798, "the poison's time to the second")
    eq(on.poison.charges .. " " .. on.stone.charges, "60 0", "charges")
    eq(on.stone.seconds, 1800, "the stone's time from the tooltip, in whole minutes")
    eq(Hover(RogueHelperPoisonMain), table.concat({
        "Rogue Helper: main hand",
        "Click: Instant Poison VI (2 in the bags)",
        "Shift + click: nothing",
        "Ctrl + click: nothing",
        "In the bags, on no click of this hand: Deadly Poison (4)",
        "On the weapon now: Instant Poison VI, 29m left, 60 charges",
        "On the weapon now: Sharpened +6, 30m left",
        "/rh poisons changes the choices.",
    }, "\n"), "the mouseover of the first button")
    eq(Hover(RogueHelperStoneMain), table.concat({
        "Rogue Helper: main hand, stone",
        "Click: Solid Sharpening Stone (7 in the bags)",
        "On the weapon now: Instant Poison VI, 29m left, 60 charges",
        "On the weapon now: Sharpened +6, 30m left",
        "/rh poisons changes the choices.",
    }, "\n"), "the mouseover of the stone button")
    -- Each picture tells about its own part.
    eq(Texts(RogueHelperPoisonMain), "2 29m 60", "the poison button: count, time, charges")
    eq(Texts(RogueHelperStoneMain), "30m 7", "the stone button: time and count")
    eq(Texts(RogueHelperStoneOff), "7", "no stone on the off hand: the count alone")
    eq(RogueHelperStoneOff.face.bare._shown, true, "and the red bar")
    eq(tostring(RogueHelperStoneMain.face.bare._shown) .. " " .. tostring(RogueHelperStoneMain.face.icon._grey)
        .. " " .. RogueHelperStoneMain.face.icon._vertex[1], "false false 1", "a stone that is on: in colour, no bar")

    -- Only a stone: the call tells it, with no charges.
    eq(M.Press(RogueHelperStoneOff, "ctrl"), "applied", "any click on a stone button is the same")
    M.Advance(2)
    coated, _, charges = P.Coating(off)
    eq(tostring(coated) .. " " .. charges, "true 0", "a stone has no charges")
    on = P.OnWeapon(off)
    eq(tostring(on.poison) .. " / " .. on.stone.name, "false / Sharpened +6", "a stone and no poison")
    near(on.stone.seconds, 1798, "the stone's time to the second now")
    ok(string.find(Hover(RogueHelperPoisonOff), "On the weapon now: Sharpened +6, 29m left\nNo poison on the weapon now", 1, true),
        "the mouseover says which part is missing: " .. Hover(RogueHelperPoisonOff))
    eq(Texts(RogueHelperPoisonOff), "4", "the poison button of that hand has no time")
    eq(RogueHelperPoisonOff.face.bare._shown, true, "and the red bar")
    eq(RogueHelperStoneOff.face.bare._shown, false, "the stone button beside it lost its bar")

    -- A weapon whose tooltip cannot be read: the call alone still tells.
    local tooltip = C_TooltipInfo.GetInventoryItem
    C_TooltipInfo.GetInventoryItem = function() error("no tooltip") end
    on = P.OnWeapon(main)
    eq(on.poison.charges, 60, "the poison from the call")
    eq(on.stone, nil, "about the stone nothing is known")
    ok(string.find(Hover(RogueHelperPoisonMain), "On the weapon now: a poison, 29m left, 60 charges", 1, true), "said without a name")
    C_TooltipInfo.GetInventoryItem = tooltip

    -- The stone button takes a stone or nothing.
    P.Choose(main, "instant", "stone")
    eq(ns.db.poisons.mainStone, "sharpening", "a poison is not taken")
    ns.db.poisons.mainStone = "deadly"
    eq(P.Choice(main, "stone"), "none", "nor believed from the saved file")
    P.Choose(main, "weight", "stone")
    eq(RogueHelperStoneMain._attributes.macrotext, "", "no weightstone in the bags: an empty text")
    eq(Texts(RogueHelperStoneMain), "30m |cffff40400|r", "a red 0, and the stone that is on")
    P.Choose(main, "none", "stone")
    eq(M.Press(RogueHelperStoneMain), "nothing", "nothing chosen")
    P.Choose(main, "sharpening", "stone")

    -- Without the stone buttons: two buttons, as before.
    ns.db.poisons.stones = false
    ns.Fire("SETTINGS")
    eq(M.EffectiveShown(RogueHelperStoneMain) or M.EffectiveShown(RogueHelperStoneOff), false, "hidden")
    eq(RogueHelperStoneMain._attributes.macrotext, "", "and empty")
    eq(M.Press(RogueHelperStoneMain), "hidden", "a hidden button cannot be clicked")
    eq(RogueHelperPoisonMain._point[4] .. " " .. RogueHelperPoisonOff._point[4], "0 36", "the first two did not move")
    ok(not string.find(table.concat(P.Describe(main), " "), "Stone button", 1, true), "not in the words either")
    ok(string.find(Hover(RogueHelperPoisonMain), "In the bags, on no click of this hand: Deadly Poison (4), Solid Sharpening Stone (6)", 1, true)
        or string.find(Hover(RogueHelperPoisonMain), "Solid Sharpening Stone (6), Deadly Poison (4)", 1, true),
        "the stones are on no click now: " .. Hover(RogueHelperPoisonMain))

    -- In a fight the tick waits like every other change to a secure button.
    Fight()
    ns.db.poisons.stones = true
    ns.Fire("SETTINGS")
    eq(M.EffectiveShown(RogueHelperStoneMain), false, "still hidden in the fight")
    eq(P.Waiting(), true, "the change waits")
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    M.Advance(0.5)
    eq(M.EffectiveShown(RogueHelperStoneMain), true, "shown after the fight")
    eq(RogueHelperStoneMain._attributes.macrotext, "/use item:7964\n/use 16" .. YES, "with its text")

    -- A saved file of an older version has no word about stones: it gets the first choices.
    ns = Start(nil, function()
        GivePoisons()
        RogueHelperDB = { poisons = { main = "wound", mainShift = "sharpening", size = 36 } }
    end)
    eq(ns.db.poisons.main .. " " .. ns.db.poisons.mainShift, "wound sharpening", "what was stored is kept")
    eq(tostring(ns.db.poisons.stones) .. " " .. ns.db.poisons.mainStone .. " " .. ns.db.poisons.offStone,
        "true sharpening sharpening", "the new settings")
    eq(RogueHelperStoneMain._point[4], 2 * 36 + 4 + 10, "placed by the stored size")
    NoErrors(ns)
end)

test("poisons: bags that tell nothing slot by slot are counted another way", function()
    local ns = Start(nil, function()
        GivePoisons()
        M.bagsHidden = true
    end)
    local P = ns.Poisons
    eq(P.Best("instant").id, 8928, "the best rank the list knows")
    eq(P.Best("instant").count, 3, "how many")
    eq(P.Best("deadly").id, 2892, "the other kind")
    eq(P.Best("wound"), nil, "none carried")
    eq(P.MacroText(P.HANDS[1]), "/use item:8928\n/use 16\n/click StaticPopup1Button1", "the text for the main hand")
    eq(M.Press(RogueHelperPoisonMain), "applied", "a click")
    M.Advance(0.5)
    eq(P.Best("instant").count, 2, "one used")
    NoErrors(ns)
end)

test("start: the icon and the weapon buttons begin in the middle of the screen", function()
    local ns = Start()
    eq(ns.db.icon.point .. " " .. ns.db.icon.x .. " " .. ns.db.icon.y, "CENTER 0 60", "the icon on a first start")
    eq(ns.db.poisons.point .. " " .. ns.db.poisons.x .. " " .. ns.db.poisons.y, "CENTER 0 -20", "the buttons on a first start")
    NoErrors(ns)

    -- Places an older version stored go to the middle once; everything else is kept.
    ns = Start(nil, function()
        RogueHelperDB = {
            icon = { point = "CENTER", relPoint = "CENTER", x = 3.5, y = -114.5, size = 32 },
            poisons = { point = "CENTER", relPoint = "CENTER", x = 0, y = -230, main = "wound" },
        }
    end)
    eq(ns.db.icon.x .. " " .. ns.db.icon.y, "0 60", "the icon is moved")
    eq(ns.db.icon.size, 32, "its size is kept")
    eq(ns.db.poisons.x .. " " .. ns.db.poisons.y, "0 -20", "the buttons are moved")
    eq(ns.db.poisons.main, "wound", "the choice is kept")
    eq(ns.db.placed, 1, "noted")
    NoErrors(ns)

    -- A place chosen after that stays over a restart.
    ns = Start(nil, function()
        RogueHelperDB = {
            placed = 1,
            icon = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -40 },
            poisons = { point = "BOTTOM", relPoint = "BOTTOM", x = -200, y = 90 },
        }
    end)
    eq(ns.db.icon.point .. " " .. ns.db.icon.x, "TOPLEFT 30", "the icon stays")
    eq(ns.db.poisons.point .. " " .. ns.db.poisons.y, "BOTTOM 90", "the buttons stay")

    -- /rh middle brings both back, for an icon lost under another addon's frame.
    SlashCmdList.ROGUEHELPER("middle")
    eq(ns.db.icon.point .. " " .. ns.db.icon.x .. " " .. ns.db.icon.y, "CENTER 0 60", "the icon after /rh middle")
    eq(ns.db.poisons.point .. " " .. ns.db.poisons.x .. " " .. ns.db.poisons.y, "CENTER 0 -20", "the buttons after /rh middle")
    ok(Chat("in the middle of the screen"), "said in chat")
    ns.db.icon.x, ns.db.poisons.x = 50, 60
    SlashCmdList.ROGUEHELPER("reset")
    eq(ns.db.icon.x .. " " .. ns.db.poisons.x .. " " .. tostring(ns.db.placed), "0 0 1", "after /rh reset")
    NoErrors(ns)
end)

test("macros: a text the game gives back with another end is not a difference", function()
    local ns = Start()
    local Macros = ns.Macros
    local count = #Macros.List()
    eq(Macros.SaveAll(), count, "all written")
    eq(Macros.Difference(MacroByName(ns, "RH Kick")), nil, "the same, byte for byte")
    -- After a login the game gives every text back with a line end after the last line.
    M.MacrosFromFile()
    ok(GetMacroBody("RH Kick") ~= MacroByName(ns, "RH Kick").body, "the model adds the line end")
    for _, macro in ipairs(Macros.List()) do
        eq(Macros.Status(macro), "current", macro.name .. " after a login")
    end
    eq(Macros.SaveAll(), 0, "nothing to write")
    SlashCmdList.ROGUEHELPER("macros")
    ok(not TextShown("differs"), "the tab does not say differs")
    local kick = MacroByName(ns, "RH Kick")
    local difference = Macros.Difference(kick)
    ok(string.find(difference, "has " .. (#kick.body + 1) .. " bytes, wanted " .. #kick.body, 1, true), difference)
    ok(string.find(difference, "has 10, wanted the end (counts as the same)", 1, true), difference)
    SlashCmdList.ROGUEPROBE("")
    ok(string.find(SampleText("out of combat"), "macro RH Kick = has ", 1, true), "the probe writes the difference down")

    -- Other line ends and spaces at the end of a line are the same text too.
    local stored = M.macros[GetMacroIndexByName("RH Kick")]
    stored.fromFile = nil
    stored.body = string.gsub(kick.body, "\n", " \r\n") .. "\r\n\r\n"
    eq(Macros.Status(kick), "current", "other line ends")
    -- A real difference still counts.
    stored.body = kick.body .. "\n/cast Gouge"
    eq(Macros.Status(kick), "changed", "one line more")
    ok(string.find(Macros.Difference(kick), "(counts as different)", 1, true), "said so")
    stored.body = string.gsub(kick.body, "Kick", "kick")
    eq(Macros.Status(kick), "changed", "another letter")

    -- The rename of an old macro follows the same rule.
    local builder = MacroByName(ns, "RH Hemorrhage")
    local old = M.macros[GetMacroIndexByName("RH Hemorrhage")]
    old.name, old.fromFile = "RH Builder", true
    eq(Macros.OldName(builder), "RH Builder", "the old macro holds the same text")
    NoErrors(ns)
end)

---------------------------------------------------------------------------
-- The aggro gauge on nameplates
---------------------------------------------------------------------------
local function BarColour(gauge)
    local c = gauge.base._barColor
    for name, colour in pairs(gauge._owner.COLORS) do
        if colour[1] == c[1] and colour[2] == c[2] and colour[3] == c[3] then return name end
    end
    return "?"
end

-- The gauge of a nameplate after the next look at the plates: nil when it is
-- not on screen, else the frame, with what a player sees in .colour and .label.
local function Gauge(ns, unit)
    M.Advance(0.3)
    local gauge = ns.Aggro.GaugeOf(unit)
    if not gauge or not M.EffectiveShown(gauge) then return nil end
    gauge._owner = ns.Aggro
    gauge.colour = BarColour(gauge)
    -- With a hidden threat the colour is whichever bar the game's curves made visible.
    if gauge.hot._alpha > 0 then gauge.colour = "inside" elseif gauge.warm._alpha > 0 then gauge.colour = "close" end
    gauge.label = gauge.text._text
    return gauge
end

test("aggro: the distance at which a mob notices", function()
    local ns = Start()
    local Radius = ns.Aggro.Radius
    eq(Radius(60, 60, 0), 20, "the same level")
    eq(Radius(63, 60, 0), 23, "three levels above")
    eq(Radius(52, 60, 0), 12, "eight levels below")
    eq(Radius(20, 60, 0), 5, "never under 5 yards")
    eq(Radius(-1, 60, 0), 30, "a skull counts as ten levels above")
    eq(Radius(60, 60, 4), 24, "the player's correction")
    eq(Radius(60, 60, 90), 45, "never over 45 yards")
    eq(Radius(nil, 60, 0), nil, "no level, no distance")
    -- In stealth: far shorter, and Master of Deception takes more off.
    local Hidden = ns.Aggro.StealthRadius
    eq(Hidden(60, 60, 0, 0), 7.5, "in stealth, the same level")
    eq(Hidden(63, 60, 0, 0), 10.5, "three levels above")
    eq(Hidden(60, 60, 0, 5), 4.5, "five points in Master of Deception")
    eq(Hidden(60, 60, 2, 5), 6.5, "the player's correction for stealth")
    eq(Hidden(50, 60, 0, 5), 1, "never under 1 yard")
    eq(Hidden(-1, 60, 0, 0), 17.5, "a skull")
    eq(Hidden(60, 60, 90, 0), 30, "never over 30 yards")
    eq(Hidden(60, nil, 0, 0), nil, "no level, no distance")
    eq(ns.Aggro.Zone(20, 30, 20), "far", "surely outside")
    eq(ns.Aggro.Zone(15, 20, 20), "inside", "surely inside")
    eq(ns.Aggro.Zone(20, 30, 23), "close", "cannot be told")
    eq(ns.Aggro.Zone(35, nil, 40), "close", "beyond every check and the distance is bigger still")
    eq(ns.Aggro.Zone(nil, nil, 20), "unknown", "no check answered")
end)

test("aggro: a gauge on a mob's nameplate before the pull", function()
    local ns = Start()
    eq(ns.db.aggro.enabled, true, "on at first")
    local plate = M.AddPlate("nameplate1", { level = 63, distance = 40 })
    local gauge = Gauge(ns, "nameplate1")
    ok(gauge, "a gauge on the plate")
    eq(gauge._parent, plate.frame, "it belongs to the plate")
    eq(gauge.label, "23", "the yards at which a mob three levels above notices")
    eq(gauge.colour, "far", "40 yards away: green")
    eq(gauge.base._value, 100, "the bar is full")
    plate.distance = 26
    eq(Gauge(ns, "nameplate1").colour, "close", "between 20 and 30 yards, and it notices at 23: yellow")
    plate.distance = 18
    eq(Gauge(ns, "nameplate1").colour, "inside", "inside 20 yards: red")
    M.rangeHidden = true
    eq(Gauge(ns, "nameplate1").colour, "unknown", "the game tells no distance: grey")
    M.rangeHidden = false

    -- In stealth a mob notices by another rule: the gauge stays, with that number.
    M.stealthed = true
    plate.distance = 40
    local hidden = Gauge(ns, "nameplate1")
    eq(hidden.label .. " " .. hidden.colour, "11 far", "in stealth: 7.5 yards and three levels, in whole yards")
    plate.distance = 3
    eq(Gauge(ns, "nameplate1").colour, "inside", "3 yards in front of it: red")
    ns.db.aggro.stealthYards = -2
    eq(Gauge(ns, "nameplate1").label, "9", "the correction for stealth")
    ns.db.aggro.stealthYards = 0
    ns.db.aggro.stealth = false
    eq(Gauge(ns, "nameplate1"), nil, "the stealth part unticked: no gauge in stealth")
    ns.db.aggro.stealth = true
    M.stealthed = false
    plate.distance = 18
    eq(Gauge(ns, "nameplate1").label, "23", "back out of stealth, the long distance again")

    -- What gets no gauge.
    plate.reaction = 4
    eq(Gauge(ns, "nameplate1"), nil, "a mob that does not attack by itself")
    plate.reaction = 2
    plate.isPlayer = true
    eq(Gauge(ns, "nameplate1"), nil, "a player")
    plate.isPlayer = false
    plate.attackable = false
    eq(Gauge(ns, "nameplate1"), nil, "one that cannot be attacked")
    plate.attackable = true
    plate.dead = true
    eq(Gauge(ns, "nameplate1"), nil, "a dead one")
    plate.dead = false
    plate.combat = true
    eq(Gauge(ns, "nameplate1"), nil, "alone, a mob that fights")
    plate.combat = false
    ok(Gauge(ns, "nameplate1"), "and back")

    -- Every plate has its own gauge, and it goes with the plate.
    M.AddPlate("nameplate2", { level = 58, distance = 12 })
    local second = Gauge(ns, "nameplate2")
    eq(second.label, "18", "two levels below")
    eq(second.colour, "inside", "12 yards")
    local shown, plates = ns.Aggro.Count()
    eq(shown .. "/" .. plates, "2/2", "counted")
    M.RemovePlate("nameplate1")
    eq(Gauge(ns, "nameplate1"), nil, "the plate left the screen")
    eq(M.EffectiveShown(gauge), false, "its gauge is hidden")
    ok(Gauge(ns, "nameplate2"), "the other stays")
    NoErrors(ns)
end)

test("aggro: plates that were on screen before the addon started", function()
    local ns = Start(nil, function()
        M.AddPlate("nameplate3", { distance = 8 })
    end)
    local gauge = Gauge(ns, "nameplate3")
    ok(gauge, "found at the start")
    eq(gauge.label .. " " .. gauge.colour, "20 inside", "what it shows")
    NoErrors(ns)
end)

test("aggro: the distance comes from what the game answers about reach", function()
    local ns = Start(nil, function()
        -- The game says that item 10645 casts Blind: it reaches 10 yards, not the 20 of the list.
        M.itemSpells[10645] = 2094
        M.itemReach[10645] = 10
    end)
    local plate = M.AddPlate("nameplate1", { distance = 12 })
    local low, high = ns.Aggro.Distance("nameplate1")
    eq(low .. "-" .. high, "10-15", "between the two nearest answers")
    plate.distance = 3
    low, high = ns.Aggro.Distance("nameplate1")
    eq(low .. "-" .. high, "0-5", "in reach of a strike")
    plate.distance = 60
    low, high = ns.Aggro.Distance("nameplate1")
    eq(low .. "-" .. tostring(high), "35-nil", "beyond every check")
    -- Throw answers only with a thrown weapon; without it the 30 yards come from an item.
    M.reach.Throw = nil
    plate.distance = 28
    low, high = ns.Aggro.Distance("nameplate1")
    eq(low .. "-" .. high, "15-30", "without Throw")
    -- Answers that cannot both be true are not believed.
    M.itemReach[18904] = 8
    eq(ns.Aggro.Distance("nameplate1"), nil, "one says farther than 35 yards, another within 30")
    ok(string.find(ns.Aggro.Answers("nameplate1"), "35=false", 1, true), "the answers for the probe")
    NoErrors(ns)
end)

test("aggro: the threat on a mob that fights, in a group", function()
    local ns = Start()
    M.group = "party"
    local plate = M.AddPlate("nameplate1", { combat = true, threat = 40, distance = 5 })
    local gauge = Gauge(ns, "nameplate1")
    ok(gauge, "a gauge on a mob that fights")
    eq(gauge.label .. " " .. gauge.colour, "40% far", "40 percent: green")
    eq(gauge.base._value, 40, "the bar fills with the threat")
    plate.threat = 72.4
    gauge = Gauge(ns, "nameplate1")
    eq(gauge.label .. " " .. gauge.colour, "72% close", "from 60 percent: yellow")
    plate.threat = 95
    eq(Gauge(ns, "nameplate1").colour, "inside", "from 90 percent: red")
    plate.threat = 130
    gauge = Gauge(ns, "nameplate1")
    eq(gauge.label, "130%", "the game's number as it is")
    eq(gauge.base._value, 100, "the bar is full at 100")
    plate.threat = nil
    eq(Gauge(ns, "nameplate1"), nil, "a mob that does not have the player on its list")

    -- A hidden threat: the bar and the number take it as it is, the colour comes from the game's curves.
    M.secret.threat = true
    plate.threat = 30
    gauge = Gauge(ns, "nameplate1")
    eq(gauge.label .. " " .. gauge.colour, "30% far", "hidden, 30 percent")
    eq(gauge.base._valueSecret, true, "the bar got the hidden value")
    eq(gauge.text._textSecret, true, "the text too")
    plate.threat = 70
    eq(Gauge(ns, "nameplate1").colour, "close", "hidden, 70 percent")
    plate.threat = 96
    gauge = Gauge(ns, "nameplate1")
    eq(gauge.label .. " " .. gauge.colour, "96% inside", "hidden, 96 percent")
    eq(gauge.hot._valueSecret, true, "every bar holds the same value")
    -- A game whose curves refuse a hidden value: the bar still fills, in grey.
    M.evaluateRejectsSecrets = true
    gauge = Gauge(ns, "nameplate1")
    eq(gauge.colour, "unknown", "no colour is claimed")
    eq(gauge.base._value, 96, "the bar still fills")
    M.evaluateRejectsSecrets = false
    -- A game whose bars refuse a hidden value: no threat gauge, and no fault.
    M.barsRejectSecrets = true
    eq(Gauge(ns, "nameplate1"), nil, "no gauge for a threat the bar cannot take")
    eq(ns.Aggro.fault, nil, "the gauge is not switched off for it")
    ok(string.find(ns.Aggro.Status(), "threat refused", 1, true), "the status line says so")
    M.barsRejectSecrets = false
    M.secret.threat = false

    -- Back to plain values the first bar carries the colour again.
    plate.threat = 10
    eq(Gauge(ns, "nameplate1").colour, "far", "plain again")
    -- The mob stops fighting: the distance again.
    plate.combat, plate.threat, plate.distance = false, nil, 40
    gauge = Gauge(ns, "nameplate1")
    eq(gauge.label .. " " .. gauge.colour, "20 far", "before the pull again")
    eq(gauge.base._value, 100, "a full bar")
    NoErrors(ns)
end)

test("aggro: the status line says why a plate has no gauge", function()
    local ns = Start()
    local A = ns.Aggro
    local function Why()
        M.Advance(0.3)
        return A.Why()
    end
    eq(Why(), nil, "no plate, nothing to explain")
    local plate = M.AddPlate("nameplate1", { level = 60, distance = 40 })
    M.AddPlate("nameplate2", { level = 60, distance = 40 })
    M.AddPlate("nameplate3", { level = 60, distance = 40, isPlayer = true })
    eq(Why(), "1 x it is a player", "two gauges and a player")
    eq(A.ReasonFor("nameplate1"), nil, "no reason for a plate with a gauge")
    M.stealthed = true
    eq(Why(), "1 x it is a player", "in stealth the gauges stay")
    ns.db.aggro.stealth = false
    local stealth = "you are in stealth, and the stealth part is off"
    eq(Why(), "2 x " .. stealth .. ", 1 x it is a player", "the most common reason first")
    ok(string.find(A.Status(), "on 0 of 3 nameplates", 1, true), A.Status())
    ok(string.find(A.Status(), ". No gauge: 2 x " .. stealth .. ", 1 x it is a player", 1, true), A.Status())
    -- The line is true the moment it is asked for, not 0.2 seconds later.
    M.stealthed = false
    ok(string.find(A.Status(), "on 2 of 3 nameplates", 1, true), A.Status())
    ns.db.aggro.stealth = true
    M.RemovePlate("nameplate2")
    M.RemovePlate("nameplate3")

    plate.reaction = 4
    eq(Why(), "1 x it does not attack by itself", "a neutral mob")
    plate.reaction = 2
    plate.attackable = false
    eq(Why(), "1 x it cannot be attacked", "not attackable")
    plate.attackable = true
    plate.dead = true
    eq(Why(), "1 x it is dead", "dead")
    plate.dead = false
    plate.combat = true
    eq(Why(), "1 x it fights and you are alone: it is on you", "alone")
    M.group = "party"
    eq(Why(), "1 x it fights and you have no threat on it", "in a group, not on its list")
    ns.db.aggro.threat = false
    eq(Why(), "1 x it fights, and the threat part is off", "the threat part unticked")
    ns.db.aggro.threat = true
    plate.combat = false
    ns.db.aggro.pull = false
    eq(Why(), "1 x it does not fight, and the part before the pull is off", "the pull part unticked")
    ns.db.aggro.pull = true
    M.secret.threat, M.barsRejectSecrets = true, true
    plate.combat, plate.threat = true, 50
    eq(Why(), "1 x the game's bars refuse the hidden threat", "a bar that takes no hidden value")
    M.secret.threat, M.barsRejectSecrets = false, false
    eq(Why(), nil, "and with a gauge again there is nothing to say")
    NoErrors(ns)
end)

test("aggro: answers the game hides do not take the gauge away", function()
    local ns = Start()
    local A = ns.Aggro
    local plate = M.AddPlate("nameplate1", { level = 63, distance = 40 })
    eq(Gauge(ns, "nameplate1").label, "23", "everything told")

    -- The level: the yards of a mob of the player's level, marked as a guess.
    M.secret.level = true
    local gauge = Gauge(ns, "nameplate1")
    eq(gauge.label .. " " .. gauge.colour, "20? far", "a hidden level")
    M.secret.level = false

    -- How it stands to the player: a mob that can be attacked counts as an enemy.
    M.secret.reaction = true
    eq(Gauge(ns, "nameplate1").label, "23", "a hidden reaction")
    -- Whether it can be attacked: the reaction decides.
    M.secret.reaction, M.secret.attackable = false, true
    eq(Gauge(ns, "nameplate1").label, "23", "hidden whether it can be attacked, and hostile")
    plate.reaction = 5
    eq(Gauge(ns, "nameplate1"), nil, "a friend")
    eq(A.ReasonFor("nameplate1"), "it is not an enemy", "said so")
    plate.reaction = 2
    -- Neither is told: no gauge, and the status line names the game.
    M.secret.reaction = true
    eq(Gauge(ns, "nameplate1"), nil, "nothing says that it is an enemy")
    eq(A.ReasonFor("nameplate1"), "the game hides whether it is an enemy", "the reason")
    ok(string.find(A.Status(), "No gauge: 1 x the game hides whether it is an enemy", 1, true), A.Status())
    M.secret.reaction, M.secret.attackable = false, false

    -- Whether it fights. Alone: the distance, as for a mob that does not fight.
    M.secret.fighting = true
    plate.combat = true
    eq(Gauge(ns, "nameplate1").label, "23", "alone, hidden whether it fights")
    -- In a group: the threat when the game tells one, the distance otherwise.
    M.group = "party"
    eq(Gauge(ns, "nameplate1").label, "23", "in a group, no threat told")
    plate.threat = 45
    gauge = Gauge(ns, "nameplate1")
    eq(gauge.label .. " " .. gauge.colour, "45% far", "in a group, a threat told")
    eq(gauge.mode, "threat", "the threat half")
    plate.threat = nil
    eq(Gauge(ns, "nameplate1").mode, "pull", "and back to the distance")
    -- With no distance to show (the pull part unticked) only a threat brings the gauge.
    ns.db.aggro.pull = false
    eq(Gauge(ns, "nameplate1"), nil, "no threat told and no distance wanted")
    eq(A.ReasonFor("nameplate1"), "it fights and you have no threat on it", "the reason is the threat's")
    plate.threat = 80
    eq(Gauge(ns, "nameplate1").label, "80%", "a threat told")
    ns.db.aggro.pull = true
    M.secret.fighting = false
    eq(A.fault, nil, "no fault in all of this")
    NoErrors(ns)
end)

test("aggro: beside the health bar of MF Nameplates, of the game, or on the plate", function()
    local ns = Start()
    local plate = M.AddPlate("nameplate1").frame
    local gauge = Gauge(ns, "nameplate1")
    eq(gauge._point[2], plate, "no health bar known: the plate itself")
    eq(gauge._point[1] .. " " .. gauge._point[3], "LEFT RIGHT", "to the right")

    -- The game's own nameplate.
    plate.UnitFrame = CreateFrame("Frame", nil, plate)
    plate.UnitFrame.healthBar = CreateFrame("StatusBar", nil, plate.UnitFrame)
    eq(Gauge(ns, "nameplate1")._point[2], plate.UnitFrame.healthBar, "the game's health bar")
    ok(string.find(ns.Aggro.Status(), "the game's nameplates", 1, true), ns.Aggro.Status())

    -- MF Nameplates makes its frame a moment later and parks the game's under a hidden one.
    local parked = CreateFrame("Frame")
    parked:Hide()
    plate.UnitFrame:SetParent(parked)
    plate.MFFrame = CreateFrame("Frame", nil, plate)
    plate.MFFrame.health = CreateFrame("StatusBar", nil, plate.MFFrame)
    gauge = Gauge(ns, "nameplate1")
    eq(gauge._point[2], plate.MFFrame.health, "the health bar of MF Nameplates")
    eq(gauge._parent, plate, "the gauge is still a frame of its own on the plate")
    eq(plate.MFFrame.health._children[1], nil, "nothing was put into the other addon's frames")
    ok(string.find(ns.Aggro.Status(), "MF Nameplates", 1, true), ns.Aggro.Status())

    -- The other side.
    ns.db.aggro.side = "left"
    ns.Fire("SETTINGS")
    gauge = Gauge(ns, "nameplate1")
    eq(gauge._point[1] .. " " .. gauge._point[3], "RIGHT LEFT", "to the left")
    eq(gauge._point[2], plate.MFFrame.health, "of the same bar")

    -- That addon hides its frame for this mob: back to the plate.
    plate.MFFrame:Hide()
    eq(Gauge(ns, "nameplate1")._point[2], plate, "neither bar is on screen")
    -- A frame an addon may not touch is left alone.
    plate.MFFrame:Show()
    plate.MFFrame.health._forbidden = true
    eq(Gauge(ns, "nameplate1")._point[2], plate, "a forbidden bar")
    NoErrors(ns)
end)

test("aggro: the settings, the tab and /rh aggro", function()
    local ns = Start()
    local plate = M.AddPlate("nameplate1", { distance = 40 })
    ok(Gauge(ns, "nameplate1"), "on at first")
    SlashCmdList.ROGUEHELPER("aggro off")
    eq(ns.db.aggro.enabled, false, "/rh aggro off")
    eq(Gauge(ns, "nameplate1"), nil, "no gauge")
    ok(Chat("aggro gauge: off"), "said in chat")
    SlashCmdList.ROGUEHELPER("aggro on")
    ok(Gauge(ns, "nameplate1"), "/rh aggro on")
    ok(Chat("aggro gauge: on 1 of 1 nameplates"), "said in chat")
    SlashCmdList.ROGUEHELPER("status")
    ok(Chat("aggro gauge: on 1 of 1 nameplates"), "/rh status")

    SlashCmdList.ROGUEHELPER("aggro")
    eq(RogueHelperOptions:IsShown(), true, "/rh aggro opens the window")
    ok(TextShown("A small bar with a number on the nameplates of enemies"), "the Aggro tab")
    ok(TextShown("aggro gauge: on 1 of 1 nameplates"), "the state on the tab")
    local checks = Widgets("CheckButton")
    eq(#checks, 7, "five ticks and two sides")
    local function Setting(key)
        for i = 1, #checks do
            if checks[i].key == key then return checks[i] end
        end
        error("no setting " .. key)
    end
    for _, key in ipairs({ "enabled", "pull", "stealth", "threat", "number" }) do
        eq(Setting(key):GetChecked(), true, key .. " is ticked")
    end
    -- In stealth: its own number, its own tick.
    M.stealthed = true
    eq(Gauge(ns, "nameplate1").label, "8", "in stealth: 7.5 yards at the same level")
    Setting("stealth"):Click()
    eq(ns.db.aggro.stealth, false, "the stealth part unticked")
    eq(Gauge(ns, "nameplate1"), nil, "no gauge in stealth")
    Setting("stealth"):Click()
    ok(Gauge(ns, "nameplate1"), "and back")
    M.stealthed = false
    Setting("number"):Click()
    eq(ns.db.aggro.number, false, "the number unticked")
    eq(Gauge(ns, "nameplate1").label, "", "a bar with no number")
    Setting("number"):Click()
    eq(Gauge(ns, "nameplate1").label, "20", "and back")

    -- The correction moves every number.
    ButtonNamed("+"):Click()
    ButtonNamed("+"):Click()
    eq(ns.db.aggro.yards, 2, "two yards more")
    eq(Gauge(ns, "nameplate1").label, "22", "the number follows")
    ButtonNamed("-"):Click()
    eq(Gauge(ns, "nameplate1").label, "21", "one back")

    -- The side.
    for i = 1, #checks do
        if checks[i].choice and checks[i].choice.key == "left" then checks[i]:Click() end
    end
    eq(ns.db.aggro.side, "left", "left of the health bar")
    eq(Gauge(ns, "nameplate1")._point[1], "RIGHT", "the gauge moved")

    -- Each half has its own tick.
    Setting("pull"):Click()
    eq(Gauge(ns, "nameplate1"), nil, "nothing before the pull")
    M.group = "party"
    plate.combat, plate.threat = true, 50
    eq(Gauge(ns, "nameplate1").label, "50%", "the threat is still shown")
    Setting("threat"):Click()
    eq(Gauge(ns, "nameplate1"), nil, "nor the threat")
    Setting("threat"):Click()
    Setting("enabled"):Click()
    eq(Gauge(ns, "nameplate1"), nil, "the whole gauge off")

    -- /rh reset brings the first choices back; the whole addon off hides the gauge too.
    SlashCmdList.ROGUEHELPER("reset")
    eq(ns.db.aggro.yards .. " " .. ns.db.aggro.side, "0 right", "after /rh reset")
    eq(tostring(ns.db.aggro.stealth) .. " " .. ns.db.aggro.stealthYards, "true 0", "the stealth part too")
    ok(Gauge(ns, "nameplate1"), "on again")
    ns.db.enabled = false
    ns.Fire("SETTINGS")
    eq(Gauge(ns, "nameplate1"), nil, "the addon is switched off")
    NoErrors(ns)
end)

test("aggro: a fault switches the gauge off and nothing else", function()
    local ns = Start()
    M.AddPlate("nameplate1")
    ok(Gauge(ns, "nameplate1"), "a gauge")
    -- A plate of a kind the addon did not expect.
    local odd = CreateFrame("Frame", nil, UIParent)
    odd.GetFrameLevel = function() error("no level on this plate") end
    M.AddPlate("nameplate2", { frame = odd })
    M.Advance(1)
    ok(string.find(ns.Aggro.fault, "no level on this plate", 1, true), "the fault is kept")
    eq(Printed("the aggro gauge met a fault and is off until the next /reload"), 1, "said once")
    eq(M.EffectiveShown(ns.Aggro.GaugeOf("nameplate1")), false, "every gauge is hidden")
    ok(string.find(ns.Aggro.Status(), "off after a fault", 1, true), "the status says so")
    M.AddPlate("nameplate3")
    M.Advance(1)
    eq(ns.Aggro.GaugeOf("nameplate3"), nil, "no more work on plates")
    eq(Printed("the aggro gauge met a fault"), 1, "still said once")
    -- The rest of the addon goes on.
    Tick()
    ok(#VisibleIcons() > 0, "the icon still shows an ability")
    SlashCmdList.ROGUEHELPER("aggro")
    ok(TextShown("off after a fault"), "the tab opens and tells")
    eq(ns.Display.lastError, nil, "no fault of the display")
end)

test("aggro: a game with no nameplates for addons", function()
    local keep = C_NamePlate
    C_NamePlate = nil
    local ns = Start()
    C_NamePlate = keep
    M.AddPlate("nameplate1")
    M.Advance(1)
    eq(ns.Aggro.GaugeOf("nameplate1"), nil, "nothing is drawn")
    ok(string.find(ns.Aggro.Status(), "tells addons nothing about nameplates", 1, true), ns.Aggro.Status())
    NoErrors(ns)
end)

---------------------------------------------------------------------------
-- The finder: targets to look for, boxes to open
---------------------------------------------------------------------------
local function FinderLine(pattern)
    for i = 1, 14 do
        local button = _G["RogueHelperFinder" .. i]
        local row = button and button.row
        if row and row.entry and M.EffectiveShown(button) and string.find(row.name:GetText() or "", pattern, 1, true) then
            return row, row.state:GetText()
        end
    end
end
local function WithPickLock() M.Learn("Pick Lock") end

test("finder: the window is gone while it has nothing to show", function()
    local ns = Start("deathMark", WithPickLock)
    ok(not M.EffectiveShown(RogueHelperFinder), "nothing to show")
    SlashCmdList.ROGUEHELPER("target Old Bones")
    ok(M.EffectiveShown(RogueHelperFinder), "a name brings it")
    ok(FinderLine("Old Bones"), "the line keeps the letters of the name")
    SlashCmdList.ROGUEHELPER("target remove old bones")
    ok(not M.EffectiveShown(RogueHelperFinder), "gone again")
    NoErrors(ns)
end)

test("finder: a click targets the name and the line tells whether it is there", function()
    local ns = Start("deathMark", WithPickLock)
    ns.Finder.Add("Old Bones")
    local row, word = FinderLine("Old Bones")
    eq(word, "", "nothing known yet")
    eq(row.button._attributes.macrotext1, "/cleartarget\n/targetexact Old Bones\n/tm !1", "the macro")
    eq(M.Press(row.button), "nobody", "not near")
    M.Advance(0.6)
    eq(select(2, FinderLine("Old Bones")), "not here", "the answer")
    M.Advance(12)
    eq(select(2, FinderLine("Old Bones")), "", "the answer grows old")
    M.near = { { name = "Old Bones" } }
    M.inCombat = true
    eq(M.Press(row.button), "targeted", "also in a fight")
    M.Advance(0.6)
    eq(select(2, FinderLine("Old Bones")), "found", "found")
    M.inCombat = false
    M.near[1].dead = true
    M.Press(row.button)
    M.Advance(0.6)
    eq(select(2, FinderLine("Old Bones")), "dead", "a dead one")
    ns.db.finder.mark = false
    ns.Fire("SETTINGS")
    eq(row.button._attributes.macrotext1, "/cleartarget\n/targetexact Old Bones", "without the mark")
    NoErrors(ns)
end)

test("finder: a nameplate turns the line green, a hidden name says nothing", function()
    local ns = Start("deathMark", WithPickLock)
    ns.Finder.Add("Old Bones")
    M.AddPlate("nameplate3", { name = "Old Bones" })
    eq(select(2, FinderLine("Old Bones")), "here", "on screen")
    M.RemovePlate("nameplate3")
    M.Advance(5)
    local _, word = FinderLine("Old Bones")
    ok(string.find(word, "^seen %ds ago$"), word)
    M.Advance(130)
    M.secret.name = true
    M.AddPlate("nameplate4", { name = "Old Bones" })
    eq(select(2, FinderLine("Old Bones")), "", "hidden: not known")
    M.near = { { name = "Old Bones" } }
    M.Press(FinderLine("Old Bones").button)
    M.Advance(0.6)
    eq(select(2, FinderLine("Old Bones")), "found", "the click answers even then")
    NoErrors(ns)
end)

test("finder: a name cannot add a line or a condition to the macro", function()
    local ns = Start("deathMark", WithPickLock)
    eq(ns.Finder.Add("  Old\n/say [combat] x; Bones "), "Old say combat x Bones", "cleaned")
    eq(ns.Finder.Add(" \n"), nil, "nothing left")
    eq(ns.Finder.Add("OLD SAY COMBAT X BONES"), nil, "the same name twice")
    for i = 2, ns.Finder.MAX_TARGETS do ok(ns.Finder.Add("Mob " .. i), "room for " .. i) end
    local name, problem = ns.Finder.Add("One more")
    eq(name, nil, "full")
    ok(string.find(problem, "full", 1, true), problem)
    NoErrors(ns)
end)

test("finder: a locked box is unlocked, then opened, with a click each", function()
    local ns = Start("deathMark", WithPickLock)
    M.GiveBox(4632, "Small Box", true)
    M.Advance(1)
    local row, word = FinderLine("Small Box")
    eq(word, "unlock", "locked")
    eq(row.button._attributes.macrotext1, "/cast [nocombat] Pick Lock\n/use [nocombat] 0 1", "the macro")
    eq(M.Press(row.button), "unlocked", "first click")
    M.Advance(1.5)
    row, word = FinderLine("Small Box")
    eq(word, "open", "now to open")
    eq(M.Press(row.button), "opened", "second click")
    M.Advance(1)
    ok(not M.EffectiveShown(RogueHelperFinder), "nothing left, window gone")
    NoErrors(ns)
end)

test("finder: a quick second click never uses what fell into the slot", function()
    local ns = Start("deathMark", WithPickLock)
    M.GiveBox(5523, "A Clam", false)
    M.Advance(1)
    local row = FinderLine("A Clam")
    eq(M.Press(row.button), "opened", "opened")
    M.Give(2459, 1, "Some Potion")
    eq(M.bags[0][1].id, 2459, "the loot lies in the same slot")
    eq(M.Press(row.button), "nothing", "the second click does nothing")
    eq(M.bags[0][1].id, 2459, "the potion is still there")
    -- The same without a click on the line: the box is moved by hand.
    M.GiveBox(5523, "A Clam", false)
    M.Advance(1)
    row = FinderLine("A Clam")
    M.bags[0][5], M.bags[0][2] = M.bags[0][2], M.bags[0][1]
    M.Fire("BAG_UPDATE")
    eq(M.Press(row.button), "nothing", "the slot holds something else")
    M.Advance(1)
    eq(M.Press(row.button), "opened", "the next look finds the box in its new slot")
    NoErrors(ns)
end)

test("finder: which boxes are shown", function()
    local ns = Start("deathMark")
    M.GiveBox(4632, "Small Box", true)
    M.Advance(1)
    ok(not FinderLine("Small Box"), "no Pick Lock, no line")
    M.Learn("Pick Lock")
    M.Fire("SPELLS_CHANGED")
    M.Advance(2)
    ok(FinderLine("Small Box"), "with Pick Lock")
    M.GiveBox(5523, "A Clam", false)
    M.GiveBox(5523, "A Clam", false)
    M.Advance(1)
    ok(FinderLine("A Clam x2"), "two of a kind on one line")
    -- At a vendor a click on a bag item would sell it.
    M.Fire("MERCHANT_SHOW")
    ok(not FinderLine("A Clam"), "no boxes at a vendor")
    M.Fire("MERCHANT_CLOSED")
    ok(FinderLine("A Clam"), "back afterwards")
    M.Press(FinderLine("A Clam").button, nil, "RightButton")
    ok(not FinderLine("A Clam"), "right click hides it")
    ns.Finder.ShowHidden()
    ok(FinderLine("A Clam"), "and it can come back")
    ns.db.finder.boxes = false
    ns.Fire("SETTINGS")
    ok(not FinderLine("Small Box"), "the tick for boxes")
    NoErrors(ns)
end)

test("finder: a fight puts changes off", function()
    local ns = Start("deathMark", WithPickLock)
    ns.Finder.Add("Old Bones")
    M.inCombat = true
    M.Fire("PLAYER_REGEN_DISABLED")
    M.GiveBox(4632, "Small Box", true)
    M.Advance(1)
    ok(not FinderLine("Small Box"), "not in the fight")
    M.Press(FinderLine("Old Bones").button, nil, "RightButton")
    eq(select(2, FinderLine("Old Bones")), "removed", "said, but the line stays")
    ok(string.find(ns.Finder.Status(), "waits for the end", 1, true), ns.Finder.Status())
    M.inCombat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    ok(not FinderLine("Old Bones"), "gone after the fight")
    ok(FinderLine("Small Box"), "and the box is there")
    NoErrors(ns)
end)

test("finder: the tab, and the list outlives a reset", function()
    local ns = Start("deathMark", WithPickLock)
    for _, look in ipairs({ "classic", "modern", "ellesmere" }) do
        ns.db.look = look
        ns.Fire("SETTINGS")
        SlashCmdList.ROGUEHELPER("finder")
        ok(TextShown("No names yet"), "the tab opens in the look " .. look)
    end
    M.target.name = "Old Bones"
    ButtonNamed("Add my target"):GetScript("OnClick")()
    ok(TextShown("Old Bones is on the list"), "the tab says so")
    eq(#ns.db.finder.targets, 1, "stored")
    ns.ResetSettings()
    eq(ns.db.finder.targets[1], "Old Bones", "a reset keeps the names")
    local remove = ButtonNamed("Remove")
    remove:GetScript("OnClick")(remove)
    eq(#ns.db.finder.targets, 0, "Remove")
    SlashCmdList.ROGUEHELPER("finder off")
    ok(string.find(ns.Finder.Status(), "off", 1, true), "off")
    NoErrors(ns)
end)

---------------------------------------------------------------------------
-- Run
---------------------------------------------------------------------------
local passed, failed = 0, 0
local started = os.clock()
for i = 1, #tests do
    local t = tests[i]
    if TEST_FILTER == "" or string.find(t.name, TEST_FILTER, 1, true) then
        local good, problem = xpcall(t.fn, debug.traceback)
        if good then
            passed = passed + 1
            io.write("  ok    ", t.name, "\n")
        else
            failed = failed + 1
            io.write("  FAIL  ", t.name, "\n")
            io.write("        ", (string.gsub(tostring(problem), "\n", "\n        ")), "\n")
        end
    end
end
io.write(string.format("tests: %d passed, %d failed (%.1f s)\n", passed, failed, os.clock() - started))
TEST_FAILURES = failed

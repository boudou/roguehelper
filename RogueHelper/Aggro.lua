-- A small gauge on enemy nameplates: one bar with a number.
--
--   Before the pull   the number is the distance in yards at which the mob will
--                     notice the player; the bar is green while the player is
--                     surely farther away, yellow when that cannot be told or
--                     it is close, red when the player is surely inside.
--   In a group        once the mob fights, the bar fills with the player's
--                     threat and the number is the percent: 100 pulls the mob.
--
-- What the game does not tell, and how the gauge copes:
--   - The distance at which a mob notices: the old rule of the game is used
--     (20 yards at the same level, one yard more or less for each level of
--     difference, 5 to 45), with a correction in the settings. A guess here.
--   - The distance to a mob: only "is this spell or item in reach" is answered.
--     So the distance is known in steps (5, 10, 15, 20 ... yards), and the bar
--     has three colours, not a needle.
--   - In stealth a mob notices by another rule, and only what is in front of
--     it: the old rule again (about 7.5 yards at the same level, one yard more
--     or less for each level, less with Master of Deception), with a correction
--     of its own. Where the mob looks is not told: the number is for its front.
--   - Threat may be hidden (a secret value): the bar and the number take it as
--     it is, and the colour comes from a step curve of the game.
--
-- It works with or without the MF Nameplates addon: the gauge is a frame of its
-- own on the plate, beside that addon's health bar when it shows one, beside
-- the game's own otherwise. Nothing is written onto another addon's frames.
--
-- Every piece of work runs in pcall: a fault switches the gauge off until the
-- next /reload, says so once, and leaves the rest of the addon alone.

local _, ns = ...

local Aggro = {}
ns.Aggro = Aggro

local WIDTH, HEIGHT = 28, 4     -- the bar
local TEXT_SIZE = 9
local GAP = 3                   -- between the health bar and the gauge
local TICK = 0.2                -- seconds between two looks at the plates
local MAX_PLATES = 40

-- The game's old rule for the distance at which a mob notices a player.
local BASE, NEAREST, FARTHEST = 20, 5, 45
-- A mob whose level is a skull counts as this many levels above the player.
local SKULL = 10
-- The same for a player in stealth: the yards at the same level with the
-- highest rank of Stealth, the bounds, and what one point in Master of
-- Deception takes off. From memory of the old game's rule; a guess here.
local STEALTH_BASE, STEALTH_NEAREST, STEALTH_FARTHEST = 7.5, 1, 30
local STEALTH_TALENT = 0.6

-- Threat in percent of what pulls the mob: yellow from WARM on, red from HOT on.
local WARM, HOT = 60, 90

local COLORS = {
    far = { 0.25, 0.85, 0.30 },
    close = { 1.00, 0.82, 0.10 },
    inside = { 1.00, 0.20, 0.15 },
    unknown = { 0.60, 0.60, 0.60 },
}
Aggro.COLORS = COLORS

Aggro.SIDES = {
    { key = "right", label = "Right of the health bar" },
    { key = "left", label = "Left of the health bar" },
}

---------------------------------------------------------------------------
-- The distance at which a mob notices
---------------------------------------------------------------------------
-- In yards, from the two levels and the player's correction. A skull level is -1.
function Aggro.Radius(mobLevel, playerLevel, correction)
    if type(mobLevel) ~= "number" or type(playerLevel) ~= "number" then return nil end
    if mobLevel < 0 then mobLevel = playerLevel + SKULL end
    local yards = BASE + (mobLevel - playerLevel) + (tonumber(correction) or 0)
    return math.max(NEAREST, math.min(FARTHEST, yards))
end

-- The same for a player in stealth, for a mob that looks the player's way.
-- deception: the points in Master of Deception.
function Aggro.StealthRadius(mobLevel, playerLevel, correction, deception)
    if type(mobLevel) ~= "number" or type(playerLevel) ~= "number" then return nil end
    if mobLevel < 0 then mobLevel = playerLevel + SKULL end
    local yards = STEALTH_BASE + (mobLevel - playerLevel) - STEALTH_TALENT * (tonumber(deception) or 0)
        + (tonumber(correction) or 0)
    return math.max(STEALTH_NEAREST, math.min(STEALTH_FARTHEST, yards))
end

---------------------------------------------------------------------------
-- The distance to a mob, in steps
---------------------------------------------------------------------------
-- Spells of a rogue that reach an enemy, with the reach to assume when the game
-- does not tell it. Throw answers only with a thrown weapon in the ranged slot.
local SPELLS = {
    { id = 1752, yards = 5 },   -- Sinister Strike
    { id = 2094, yards = 10 },  -- Blind
    { id = 2764, yards = 30 },  -- Throw
}
-- Items whose use reaches an enemy. They need not be in the bags: the game
-- answers for any item it knows, and one it does not know is skipped. The
-- numbers and the yards are the ones range checks have long used in other
-- versions of the game; they are from memory and none was seen in this game,
-- so the reach the game tells for the item's spell goes first.
local ITEMS = {
    { id = 34368, yards = 8 }, { id = 33278, yards = 8 }, { id = 32321, yards = 10 },
    { id = 33069, yards = 15 }, { id = 10645, yards = 20 }, { id = 24268, yards = 25 },
    { id = 835, yards = 30 }, { id = 7734, yards = 30 }, { id = 18904, yards = 35 },
    { id = 28767, yards = 40 }, { id = 23836, yards = 45 },
}

local checks        -- { { ask = function(unit) -> true / false / nil, yards = n }, ... }
local checksAt = 0  -- when the list was made

-- The reach of a spell as the game tells it, or nil.
local function SpellReach(spell)
    local info = ns.Call(C_Spell and C_Spell.GetSpellInfo, spell)
    local yards = type(info) == "table" and ns.Plain(info.maxRange)
    if type(yards) == "number" and yards > 0 then return yards end
end

local function BuildChecks()
    checks, checksAt = {}, GetTime()
    local spellInRange = C_Spell and C_Spell.IsSpellInRange
    for _, spell in ipairs(SPELLS) do
        -- Asked by name the game takes the rank the character has.
        local name = ns.Call(C_Spell and C_Spell.GetSpellName, spell.id)
        local what = type(name) == "string" and name or spell.id
        checks[#checks + 1] = {
            yards = SpellReach(what) or SpellReach(spell.id) or spell.yards,
            ask = function(unit) return ns.Call(spellInRange, what, unit) end,
        }
    end
    local itemInRange = C_Item and C_Item.IsItemInRange
    for _, item in ipairs(ITEMS) do
        -- An item the game has not loaded yet answers nothing: ask for it.
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, item.id) end
        local spellID
        if C_Item and C_Item.GetItemSpell then
            local ok, _, id = pcall(C_Item.GetItemSpell, item.id)
            spellID = ok and ns.Plain(id) or nil
        end
        checks[#checks + 1] = {
            yards = spellID and SpellReach(spellID) or item.yards,
            ask = function(unit) return ns.Call(itemInRange, item.id, unit) end,
        }
    end
end

-- How far the unit is: farther than `low` yards and at most `high` yards away
-- (high is nil beyond every check). Nil when no check answered, or when the
-- answers do not agree with each other.
function Aggro.Distance(unit)
    -- Made again now and then: an item's data may have arrived since.
    if not checks or GetTime() - checksAt > 60 then BuildChecks() end
    local low, high, answered = 0, nil, false
    for i = 1, #checks do
        local answer = checks[i].ask(unit)
        local yards = checks[i].yards
        if answer == true then
            answered = true
            if not high or yards < high then high = yards end
        elseif answer == false then
            answered = true
            if yards > low then low = yards end
        end
    end
    if not answered or (high and low >= high) then return nil end
    return low, high
end

-- "far": surely outside the radius. "inside": surely within it. "close":
-- neither is sure. "unknown": the distance could not be told at all.
function Aggro.Zone(low, high, radius)
    if not low then return "unknown" end
    if low >= radius then return "far" end
    if high and high <= radius then return "inside" end
    return "close"
end

---------------------------------------------------------------------------
-- What a plate shows
---------------------------------------------------------------------------
-- An answer of the game, plain. With none, the second result says how it is
-- missing: the game "hides" it (a secret value) or "does not tell" it.
local function Ask(fn, ...)
    if type(fn) ~= "function" then return nil, "does not tell" end
    local ok, result = pcall(fn, ...)
    if ok and ns.IsSecret(result) then return nil, "hides" end
    if not ok then return nil, "does not tell" end
    return result, "does not tell"
end

-- The half before the pull for a unit: "pull", the yards, the zone, and true
-- when the yards are a rough guess. Or nil and why there is no gauge.
local function Pull(unit, db, reaction)
    if not db.pull then return nil, "it does not fight, and the part before the pull is off" end
    local hidden = ns.Call(IsStealthed) == true
    if hidden and not db.stealth then return nil, "you are in stealth, and the stealth part is off" end
    if type(reaction) == "number" and reaction > 3 then return nil, "it does not attack by itself" end
    -- A level the game does not tell counts as the player's own: the yards are
    -- the base then, and the number gets a "?".
    local theirs, mine = ns.Call(UnitLevel, unit), ns.Call(UnitLevel, "player")
    local rough = type(theirs) ~= "number" or type(mine) ~= "number"
    if type(theirs) ~= "number" then theirs = type(mine) == "number" and mine or 0 end
    if type(mine) ~= "number" then mine = theirs < 0 and 0 or theirs end
    local radius
    if hidden then
        radius = Aggro.StealthRadius(theirs, mine, db.stealthYards, ns.Talent and ns.Talent("masterOfDeception"))
    else
        radius = Aggro.Radius(theirs, mine, db.yards)
    end
    local low, high = Aggro.Distance(unit)
    return "pull", radius, Aggro.Zone(low, high, radius), rough
end

-- What the gauge of a unit shows: "pull", the yards, the zone and whether the
-- yards are rough; or "threat", followed by the same three when the pull half
-- is to be shown should the game tell no threat; or nil and the reason, in
-- words for the status line.
--
-- An answer the game hides is not taken as "no": in a dungeon it may hide what
-- it tells in the open world, and a gauge that is a little wrong is worth more
-- there than none. Only "is this an enemy at all" must be known.
function Aggro.Mode(unit)
    local db = ns.db and ns.db.aggro
    if not (db and db.enabled and ns.db.enabled) then return nil, "the gauge is off" end
    if ns.Call(UnitIsDeadOrGhost, "player") == true then return nil, "you are dead" end
    if ns.Call(UnitIsPlayer, unit) == true then return nil, "it is a player" end
    if ns.Call(UnitIsDeadOrGhost, unit) == true then return nil, "it is dead" end
    local can, how = Ask(UnitCanAttack, "player", unit)
    if can == false then return nil, "it cannot be attacked" end
    local reaction = ns.Call(UnitReaction, unit, "player")
    if can ~= true and type(reaction) ~= "number" then
        return nil, "the game " .. how .. " whether it is an enemy"
    end
    if can ~= true and reaction > 3 then return nil, "it is not an enemy" end

    local fighting = ns.Call(UnitAffectingCombat, unit)
    if fighting == false then return Pull(unit, db, reaction) end
    local grouped, howGrouped = Ask(IsInGroup)
    if fighting == true then
        if not db.threat then return nil, "it fights, and the threat part is off" end
        if grouped == true then return "threat" end
        if grouped == false then return nil, "it fights and you are alone: it is on you" end
        return nil, "it fights, and the game " .. howGrouped .. " whether you are in a group"
    end
    -- Whether it fights is not told: the threat when the game tells one, the
    -- distance otherwise.
    local mode, radius, zone, rough = Pull(unit, db, reaction)
    if db.threat and grouped ~= false then
        if mode then return "threat", radius, zone, rough end
        return "threat"
    end
    return mode, radius, zone, rough
end

---------------------------------------------------------------------------
-- The frames
---------------------------------------------------------------------------
local gauges = {}   -- [plate] = gauge, kept for as long as the game keeps the plate
local active = {}   -- [unit] = plate, for the plates on screen
local warmCurve, hotCurve, curvesMade

-- A step curve of the game: 0 below `from`, 1 from there on. Nil without curves.
local function StepFrom(from)
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType) then return nil end
    local ok, curve = pcall(function()
        local c = C_CurveUtil.CreateCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, 0)
        c:AddPoint(from, 1)
        return c
    end)
    return ok and curve or nil
end

local function Bar(gauge, color)
    local bar = CreateFrame("StatusBar", nil, gauge)
    bar:SetPoint("BOTTOMLEFT", gauge, "BOTTOMLEFT", 0, 0)
    bar:SetSize(WIDTH, HEIGHT)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(color[1], color[2], color[3])
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(100)
    return bar
end

local function NewGauge(plate)
    local gauge = CreateFrame("Frame", nil, plate)
    gauge:SetSize(WIDTH, HEIGHT + TEXT_SIZE + 1)
    gauge:SetFrameLevel((plate:GetFrameLevel() or 1) + 20)
    gauge.back = gauge:CreateTexture(nil, "BACKGROUND")
    gauge.back:SetColorTexture(0, 0, 0, 0.7)
    gauge.back:SetPoint("BOTTOMLEFT", gauge, "BOTTOMLEFT", -1, -1)
    gauge.back:SetSize(WIDTH + 2, HEIGHT + 2)
    -- Three bars on top of each other with the same value. The first carries the
    -- colour when the values are plain. With a hidden threat the two above it are
    -- made visible by the game's curves: no Lua code learns the value.
    gauge.base = Bar(gauge, COLORS.far)
    gauge.warm = Bar(gauge, COLORS.close)
    gauge.hot = Bar(gauge, COLORS.inside)
    gauge.warm:SetFrameLevel(gauge.base:GetFrameLevel() + 1)
    gauge.hot:SetFrameLevel(gauge.base:GetFrameLevel() + 2)
    -- The number stands above the bars, on the gauge itself: the bars above the
    -- first one are often invisible, and what they hold would be too.
    gauge.text = gauge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    gauge.text:SetPoint("BOTTOM", gauge, "BOTTOM", 0, HEIGHT + 1)
    -- The look's font when the game takes it, with an outline: it stands on the world.
    local font = ns.Look().font or STANDARD_TEXT_FONT
    if type(font) == "string" then pcall(gauge.text.SetFont, gauge.text, font, TEXT_SIZE, "OUTLINE") end
    gauge:Hide()
    return gauge
end

-- A frame of another addon or of the game that may be touched and is on screen.
local function OnScreen(frame)
    if type(frame) ~= "table" then return false end
    local ok, visible = pcall(function()
        return not frame:IsForbidden() and frame:IsVisible()
    end)
    return ok and ns.Plain(visible) == true
end

-- What another addon or the game keeps on a frame under a name. Read without
-- the frame's own lookup: only what was really put there counts.
local function Field(frame, name)
    if type(frame) ~= "table" then return nil end
    local ok, value = pcall(rawget, frame, name)
    return ok and value or nil
end

-- The health bar the gauge sits beside, and whose it is. MF Nameplates keeps its
-- frame on the plate as MFFrame, with the bar as .health, and moves the game's
-- own frame under a hidden one: so "on screen" is asked, not "shown".
function Aggro.Anchor(plate)
    local theirs = Field(plate, "MFFrame")
    local bar = Field(theirs, "health")
    if OnScreen(theirs) and OnScreen(bar) then return bar, "MF Nameplates" end
    local own = Field(plate, "UnitFrame")
    if OnScreen(own) then
        bar = Field(own, "healthBar") or Field(Field(own, "HealthBarsContainer"), "healthBar")
        if OnScreen(bar) then return bar, "the game's nameplates" end
    end
    return plate, "the plate itself"
end

local function Place(gauge, plate)
    local anchor, whose = Aggro.Anchor(plate)
    local side = ns.db.aggro.side == "left" and "left" or "right"
    if gauge.anchor == anchor and gauge.side == side then return end
    gauge.anchor, gauge.side, Aggro.beside = anchor, side, whose
    gauge:ClearAllPoints()
    if side == "left" then
        gauge:SetPoint("RIGHT", anchor, "LEFT", -GAP, 0)
    else
        gauge:SetPoint("LEFT", anchor, "RIGHT", GAP, 0)
    end
end

local function Colour(gauge, color)
    gauge.base:SetStatusBarColor(color[1], color[2], color[3])
    gauge.warm:SetAlpha(0)
    gauge.hot:SetAlpha(0)
end

local function Fill(gauge, value)
    gauge.base:SetValue(value)
    gauge.warm:SetValue(value)
    gauge.hot:SetValue(value)
end

local function ShowPull(gauge, radius, zone, rough)
    Fill(gauge, 100)
    Colour(gauge, COLORS[zone] or COLORS.unknown)
    -- Whole yards: the stealth rule gives halves.
    gauge.text:SetText(ns.db.aggro.number and (math.floor(radius + 0.5) .. (rough and "?" or "")) or "")
end

-- The player's threat on the unit. False and the reason when the game tells none.
local function ShowThreat(gauge, unit)
    if type(UnitDetailedThreatSituation) ~= "function" then return false, "this game has no call for threat" end
    local ok, _, _, percent = pcall(UnitDetailedThreatSituation, "player", unit)
    if not ok then return false, "the game refuses the question about threat" end
    if ns.IsSecret(percent) then
        if not curvesMade then
            curvesMade, warmCurve, hotCurve = true, StepFrom(WARM), StepFrom(HOT)
        end
        -- A game that takes no hidden value on a bar: no threat gauge, and the
        -- half before the pull goes on.
        if not pcall(Fill, gauge, percent) then
            Aggro.threat = "refused by the game's bars"
            return false, "the game's bars refuse the hidden threat"
        end
        local okWarm, warm = pcall(function() return warmCurve:Evaluate(percent) end)
        local okHot, hot = pcall(function() return hotCurve:Evaluate(percent) end)
        if okWarm and okHot then
            gauge.base:SetStatusBarColor(COLORS.far[1], COLORS.far[2], COLORS.far[3])
            gauge.warm:SetAlpha(warm)
            gauge.hot:SetAlpha(hot)
        else
            -- No curve: the bar still fills, in a colour that claims nothing.
            Colour(gauge, COLORS.unknown)
        end
        local shown = ns.db.aggro.number
            and pcall(gauge.text.SetFormattedText, gauge.text, "%.0f%%", percent)
        if not shown then gauge.text:SetText("") end
        Aggro.threat = "hidden"
        return true
    end
    if type(percent) ~= "number" then return false, "it fights and you have no threat on it" end
    Fill(gauge, math.max(0, math.min(100, percent)))
    Colour(gauge, percent >= HOT and COLORS.inside or percent >= WARM and COLORS.close or COLORS.far)
    gauge.text:SetText(ns.db.aggro.number and (math.floor(percent + 0.5) .. "%") or "")
    Aggro.threat = "plain"
    return true
end

local reasons = {}  -- [unit] = why its plate has no gauge, in words; nil while it has one

local function Update(unit, plate)
    local gauge = gauges[plate]
    local mode, radius, zone, rough = Aggro.Mode(unit)
    if not mode then
        -- The second answer is the reason here.
        reasons[unit] = radius or "not known"
        if gauge then gauge:Hide() end
        return
    end
    if not gauge then
        gauge = NewGauge(plate)
        gauges[plate] = gauge
    end
    if mode == "threat" then
        local shown, why = ShowThreat(gauge, unit)
        if not shown then
            -- With yards given, the half before the pull stands in.
            if not radius then
                reasons[unit] = why or "the game tells no threat"
                gauge:Hide()
                return
            end
            mode = "pull"
        end
    end
    if mode == "pull" then ShowPull(gauge, radius, zone, rough) end
    Place(gauge, plate)
    gauge.mode = mode
    reasons[unit] = nil
    gauge:Show()
end

local function HideAll()
    for _, gauge in pairs(gauges) do gauge:Hide() end
end

-- Runs a piece of work. A fault switches the gauge off for this session.
local function Safe(fn, ...)
    if Aggro.fault then return end
    local ok, problem = pcall(fn, ...)
    if ok then return end
    Aggro.fault = type(ns.Plain(problem)) == "string" and problem or "a fault with no text"
    pcall(HideAll)
    ns.Say("the aggro gauge met a fault and is off until the next /reload: " .. Aggro.fault)
end

local function PlateOf(unit)
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or type(plate) ~= "table" then return nil end
    local allowed, forbidden = pcall(plate.IsForbidden, plate)
    if not allowed or forbidden then return nil end
    return plate
end

local function Added(unit)
    if type(ns.Plain(unit)) ~= "string" then return end
    local plate = PlateOf(unit)
    active[unit] = plate
    if plate then Update(unit, plate) end
end

local function Removed(unit)
    if type(ns.Plain(unit)) ~= "string" then return end
    local plate = active[unit]
    active[unit], reasons[unit] = nil, nil
    if plate and gauges[plate] then gauges[plate]:Hide() end
end

local function UpdateAll()
    for unit, plate in pairs(active) do Update(unit, plate) end
end

-- The plates that were on screen before the addon listened.
local function FindPlates()
    for i = 1, MAX_PLATES do
        local unit = "nameplate" .. i
        if not active[unit] and ns.Call(UnitExists, unit) == true then
            active[unit] = PlateOf(unit)
        end
    end
end

-- A change of the settings: every gauge is placed and painted again.
function Aggro.Refresh()
    if Aggro.fault then return end
    Safe(function()
        for _, gauge in pairs(gauges) do gauge.anchor = nil end
        UpdateAll()
    end)
end

-- The gauge of a unit's nameplate, if one was made (for the tests and the probe).
function Aggro.GaugeOf(unit)
    return active[unit] and gauges[active[unit]] or nil
end

function Aggro.Count()
    local shown, plates = 0, 0
    for _, plate in pairs(active) do
        plates = plates + 1
        if gauges[plate] and gauges[plate]:IsShown() then shown = shown + 1 end
    end
    return shown, plates
end

-- One line for /rh status and the Aggro tab.
function Aggro.Status()
    local db = ns.db.aggro
    if Aggro.fault then return "aggro gauge: off after a fault - " .. Aggro.fault end
    if not db.enabled then return "aggro gauge: off" end
    if not Aggro.listening then return "aggro gauge: this game tells addons nothing about nameplates" end
    -- The plates are looked at now: the line is often read right after a change.
    if next(active) then Safe(UpdateAll) end
    if Aggro.fault then return "aggro gauge: off after a fault - " .. Aggro.fault end
    local shown, plates = Aggro.Count()
    local line = "aggro gauge: on " .. shown .. " of " .. plates .. " nameplates"
    if Aggro.beside then line = line .. ", beside the health bar of " .. Aggro.beside end
    if Aggro.threat then line = line .. ", threat " .. Aggro.threat end
    if plates == 0 then line = line .. " (the game must show enemy nameplates)" end
    local why = Aggro.Why()
    if why then line = line .. ". No gauge: " .. why end
    return line
end

-- Why the plates on screen that have no gauge have none, as the last look at
-- them found it: "3 x you are in stealth, 1 x it is a player". Nil when every
-- plate has a gauge.
function Aggro.Why()
    local counts, order = {}, {}
    for unit, plate in pairs(active) do
        if not (gauges[plate] and gauges[plate]:IsShown()) then
            local reason = reasons[unit] or "not looked at yet"
            if not counts[reason] then
                counts[reason] = 0
                order[#order + 1] = reason
            end
            counts[reason] = counts[reason] + 1
        end
    end
    if #order == 0 then return nil end
    table.sort(order, function(a, b)
        if counts[a] ~= counts[b] then return counts[a] > counts[b] end
        return a < b
    end)
    for i = 1, #order do order[i] = counts[order[i]] .. " x " .. order[i] end
    return table.concat(order, ", ")
end

-- Why one unit's plate has no gauge, for the probe. Nil while it has one.
function Aggro.ReasonFor(unit)
    return reasons[unit]
end

-- For the probe: what each check answers for a unit, as text.
function Aggro.Answers(unit)
    if not checks then BuildChecks() end
    local parts = {}
    for i = 1, #checks do
        local answer = checks[i].ask(unit)
        if answer ~= nil then parts[#parts + 1] = checks[i].yards .. "=" .. tostring(answer) end
    end
    return #parts > 0 and table.concat(parts, ", ") or "no check answered"
end

ns.On("START", function()
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    Aggro.listening = ns.OnEvent("NAME_PLATE_UNIT_ADDED", function(_, unit) Safe(Added, unit) end)
    if not Aggro.listening then return end
    ns.OnEvent("NAME_PLATE_UNIT_REMOVED", function(_, unit) Safe(Removed, unit) end)
    Safe(FindPlates)

    local ticker = CreateFrame("Frame")
    local waited = 0
    ticker:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if waited < TICK then return end
        waited = 0
        if next(active) then Safe(UpdateAll) end
    end)
    ns.On("SETTINGS", Aggro.Refresh)
end)

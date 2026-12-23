-- Core: shared plumbing for the other files - messages between files, game
-- events, saved settings, the rogue spell list and the equipped weapons.

local ADDON, ns = ...

ns.ADDON = ADDON
ns.VERSION = "0.8.0"
ns.UNKNOWN_ICON = 134400 -- the red question mark; a macro with it takes its icon from #showtooltip

-- The game hides some combat values from addons ("secret" values). A secret may
-- be stored and passed to certain widget calls, never compared or printed.
local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end
ns.IsSecret = IsSecret

-- v when it is a plain value, nil when it is missing or secret.
function ns.Plain(v)
    if v == nil or IsSecret(v) then return nil end
    return v
end

-- Calls fn and returns its first result when the call works and the result is
-- plain. A missing function, an error or a secret result all give nil.
function ns.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, result = pcall(fn, ...)
    if ok then return ns.Plain(result) end
end

---------------------------------------------------------------------------
-- The look of the things on screen (Display tab)
---------------------------------------------------------------------------
-- classic: the game's own fonts and no edge. modern: a dark rim with a light
-- line inside it, and bigger text with an outline. ellesmere: the modern form
-- with the font of the EllesmereUI addon and its accent colour as the line,
-- asked for each time, so a change made there is followed. Without that addon
-- it is the modern look.
-- A first form (a single dark line and the game's text size) could not be
-- told from the classic look on the owner's screen: keep the looks far apart.
ns.LOOKS = {
    { key = "classic", label = "Classic" },
    { key = "modern", label = "Modern" },
    { key = "ellesmere", label = "Like EllesmereUI" },
}

-- The other addon's table, or nil when it is not loaded.
function ns.Ellesmere()
    local other = _G.EllesmereUI
    return type(other) == "table" and other or nil
end

-- What the chosen look means now: { key, font, flags, edge = { r, g, b, a },
-- line = { r, g, b, a }, accent = { r, g, b } }. The classic look has only
-- the key.
function ns.Look()
    local key = ns.db and ns.db.look
    if key ~= "modern" and key ~= "ellesmere" then return { key = "classic" } end
    local look = {
        key = "modern", font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", flags = "OUTLINE",
        edge = { 0, 0, 0, 1 }, line = { 0.85, 0.85, 0.85, 1 },
    }
    local other = key == "ellesmere" and ns.Ellesmere()
    if other then
        look.key = "ellesmere"
        local font, flags = ns.Call(other.GetFontPath), ns.Call(other.GetFontOutlineFlag)
        if type(font) == "string" and font ~= "" then look.font = font end
        -- That addon may be set to no outline. A number on a picture needs one.
        if type(flags) == "string" and flags ~= "" then look.flags = flags end
        local accent = other.ELLESMERE_GREEN
        if type(accent) == "table" and type(accent.r) == "number" and type(accent.g) == "number"
            and type(accent.b) == "number" then
            look.accent = { accent.r, accent.g, accent.b }
            look.line = { accent.r, accent.g, accent.b, 1 }
        end
    end
    return look
end

-- Gives a text the look: the game's font object in the classic look, else the
-- look's font at this size. A font the game does not take falls back, first
-- to a plain outline, then to the game's font object.
--
-- `plain` is for a text of the settings window: the look's font with no outline
-- (it stands on a flat dark panel), and ns.lookFont keeps what the icon got.
function ns.StyleText(text, look, template, size, plain)
    -- SetFont answers false for a file or a flag it does not take. Some clients
    -- answer nothing at all: only a plain false (or an error) counts as refused.
    local function Took(flags)
        local fine, answer = pcall(text.SetFont, text, look.font, size, flags)
        return fine and answer ~= false
    end
    if plain then
        if not (look.font and Took("")) then text:SetFontObject(_G[template] or template) end
        return
    end
    -- ns.lookFont says what the last text got, for the status lines: a font that
    -- is refused must not pass for the look that was asked for.
    if not look.font then
        ns.lookFont = nil
    elseif Took(look.flags) then
        ns.lookFont = "asked"
        return
    elseif Took("OUTLINE") then
        ns.lookFont = "outline"
        return
    else
        ns.lookFont = "game"
    end
    text:SetFontObject(_G[template] or template)
end

-- One line about the look for the status lines: what is chosen and what the
-- game really took.
function ns.LookLine()
    local look = ns.Look()
    local label = "Classic"
    for _, choice in ipairs(ns.LOOKS) do
        if choice.key == (ns.db and ns.db.look) then label = choice.label end
    end
    if not look.font then return "look: " .. label end
    local line = "look: " .. label
    if ns.db.look == "ellesmere" and look.key ~= "ellesmere" then
        line = line .. " - that addon is not loaded: drawn as Modern"
    end
    line = line .. " - font " .. (string.match(look.font, "[^\\/]+$") or look.font) .. ", " .. look.flags
    if ns.lookFont == "outline" then
        line = line .. " (the game refused that outline: a plain one is used)"
    elseif ns.lookFont == "game" then
        line = line .. " (the game refused the font: its own is used)"
    end
    return line
end

-- How wide one line of an edge is, in the units of this frame: one unit, made
-- a whole number of screen pixels. A line of 0.7 pixels is drawn as nothing or
-- as a blur. With EllesmereUI's pixel-perfect scale one unit is one pixel.
function ns.Pixel(frame)
    local fine, _, height = pcall(GetPhysicalScreenSize)
    local fineScale, scale = pcall(function() return frame:GetEffectiveScale() end)
    height, scale = fine and ns.Plain(height), fineScale and ns.Plain(scale)
    if type(height) ~= "number" or type(scale) ~= "number" or height <= 0 or scale <= 0 then return 1 end
    local pixel = 768 / height / scale
    return math.max(1, math.floor(1 / pixel + 0.5)) * pixel
end

-- The four sides of a ring: the two points of a side, where each sits (as a
-- multiple of the ring's distance from the frame's rim), and what is set.
local SIDES = {
    { "TOPLEFT", "TOPRIGHT", 1, -1, -1, -1, "height" },
    { "BOTTOMLEFT", "BOTTOMRIGHT", 1, 1, -1, 1, "height" },
    { "TOPLEFT", "BOTTOMLEFT", 1, -1, 1, 1, "width" },
    { "TOPRIGHT", "BOTTOMRIGHT", -1, -1, -1, 1, "width" },
}

local function Ring(frame, ring, level, inset, width, colour)
    for i, side in ipairs(SIDES) do
        local edge = ring[i]
        if not edge then
            edge = frame:CreateTexture(nil, "OVERLAY", nil, level)
            ring[i] = edge
        end
        -- Placed again each time: the size of a pixel follows the UI scale.
        edge:ClearAllPoints()
        edge:SetPoint(side[1], frame, side[1], side[3] * inset, side[4] * inset)
        edge:SetPoint(side[2], frame, side[2], side[5] * inset, side[6] * inset)
        if side[7] == "height" then edge:SetHeight(width) else edge:SetWidth(width) end
        edge:SetColorTexture(colour[1], colour[2], colour[3], colour[4])
        edge:Show()
    end
end

-- The edge of the look around a frame, or none: a dark line at the rim and a
-- line in the look's colour inside it, `lines` wide (1 when left out). The
-- textures are made once and belong to the frame, so they fade with it.
function ns.StyleEdge(frame, look, lines)
    local rings = frame.rhEdges
    if not look.edge then
        if rings then
            for _, ring in ipairs(rings) do
                for i = 1, #ring do ring[i]:Hide() end
            end
        end
        return
    end
    if not rings then
        rings = { {}, {} }
        frame.rhEdges = rings
    end
    local pixel = ns.Pixel(frame)
    Ring(frame, rings[1], 6, 0, pixel, look.edge)
    Ring(frame, rings[2], 7, pixel, (lines or 1) * pixel, look.line)
end

function ns.Say(text)
    print("|cffffd200Rogue Helper:|r " .. text)
end

---------------------------------------------------------------------------
-- Messages between the addon's own files
---------------------------------------------------------------------------
local listeners = {}

function ns.On(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

function ns.Fire(message, ...)
    local list = listeners[message]
    if not list then return end
    for i = 1, #list do list[i](...) end
end

---------------------------------------------------------------------------
-- Game events
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

-- Returns false when this game version does not have the event.
function ns.OnEvent(event, fn)
    if not eventHandlers[event] then
        if not pcall(eventFrame.RegisterEvent, eventFrame, event) then return false end
        eventHandlers[event] = {}
    end
    table.insert(eventHandlers[event], fn)
    return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then return end
    for i = 1, #list do list[i](event, ...) end
end)

-- Runs fn once, `delay` seconds after the last call with the same key. Events
-- that arrive in bursts (talents, spells, bars) are handled once.
local pending = {}
function ns.Soon(key, delay, fn)
    pending[key] = (pending[key] or 0) + 1
    local ticket = pending[key]
    C_Timer.After(delay, function()
        if pending[key] == ticket then fn() end
    end)
end

---------------------------------------------------------------------------
-- Saved settings
---------------------------------------------------------------------------
-- Where the icon and the weapon buttons start, from the middle of the screen: the
-- one place no other addon's frame sits by default. The player drags them from there.
ns.MIDDLE = { icon = { 0, 60 }, poisons = { 0, -20 }, finder = { 0, -80 } }
-- Goes up when the stored places are to be put back to the middle once.
local PLACED = 1

local DEFAULTS = {
    enabled = true,
    placed = PLACED,
    settings = {},       -- [build key][setting key] = value the player chose; absent = the build's default
    shared = {},         -- [setting key] = value for the settings that are the same on every build (Rotations.lua)
    highlight = true,    -- gold border on the action button of the next ability
    look = "classic",    -- how the icon and the weapon buttons are drawn (ns.LOOKS)
    macros = { pickPocket = true, premeditation = false }, -- extra lines in the opener macros
    icon = {
        shown = true, locked = true, size = 56, combatOnly = false,
        clock = false,   -- the seconds of the fight and its expected length, under the icon
        point = "CENTER", relPoint = "CENTER", x = ns.MIDDLE.icon[1], y = ns.MIDDLE.icon[2],
    },
    -- The weapon buttons (Poisons.lua): what each hand gets, and where they sit.
    -- main / off: a plain click. mainShift, mainCtrl ...: the click with that key held.
    -- stones: a second button for each hand, for its stone; mainStone, offStone: which.
    -- confirm: also press "Yes" when the game asks before replacing what is on the weapon.
    poisons = {
        shown = true, locked = true, size = 32, confirm = true,
        main = "instant", off = "deadly",
        mainShift = "none", offShift = "none", mainCtrl = "none", offCtrl = "none",
        stones = true, mainStone = "sharpening", offStone = "sharpening",
        stack = false,   -- the stone pair under the poison pair, not beside it
        point = "CENTER", relPoint = "CENTER", x = ns.MIDDLE.poisons[1], y = ns.MIDDLE.poisons[2],
    },
    minimap = { shown = true, angle = 200 },
    -- The gauge on enemy nameplates (Aggro.lua). pull: before a mob fights, the
    -- distance at which it notices the player. threat: in a group, the player's
    -- threat on a mob that fights. number: the yards or the percent above the bar.
    -- yards: the player's correction of that distance. side: of the health bar.
    -- stealth: the gauge stays in stealth, with the shorter distance of a mob
    -- that looks the player's way; stealthYards corrects that one.
    aggro = {
        enabled = true, pull = true, threat = true, number = true, side = "right", yards = 0,
        stealth = true, stealthYards = 0,
    },
    -- The window with the targets to look for and the boxes to open (Finder.lua).
    -- targets: the names, in the order they were added. names, boxes: which lines are
    -- shown. mark: a click also puts the star over the target. hidden[item ID] = true:
    -- a box the player does not want to see there.
    finder = {
        shown = true, locked = false, size = 22, names = true, boxes = true, mark = true,
        targets = {}, hidden = {},
        point = "TOP", relPoint = "CENTER", x = ns.MIDDLE.finder[1], y = ns.MIDDLE.finder[2],
    },
    -- The "Bars and keys" tab, per talent group: skip[group][line] = true when the
    -- player unticked the line, mine[group][line] = what the player keeps on that button.
    layout = { skip = {}, mine = {} },
    undo = {},              -- what buttons held and keys did before the addon changed them (Layout.lua)
    fights = {},            -- ["solo/normal"] = { seconds, count }: how long targets lived (Tracker.lua)
}

local function Fill(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then target[key] = {} end
            Fill(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
end

local function LoadSettings()
    if type(RogueHelperDB) ~= "table" then RogueHelperDB = {} end
    local db = RogueHelperDB
    -- Version 0.1 kept the icon's place at the top level: carry it over.
    if db.icon == nil and db.size ~= nil then
        db.icon = { size = db.size, point = db.point, relPoint = db.relPoint, x = db.x, y = db.y }
    end
    db.size, db.point, db.relPoint, db.x, db.y = nil, nil, nil, nil, nil
    db.builder, db.finisher, db.opener, db.rules, db.rotation = nil, nil, nil, nil, nil
    -- Once: the places stored by an older version go to the middle of the screen. The
    -- owner asked for it (2026-12-08): the old places were under other addons' frames.
    if db.placed ~= PLACED then
        for key, place in pairs(ns.MIDDLE) do
            if type(db[key]) == "table" then
                db[key].point, db[key].relPoint, db[key].x, db[key].y = "CENTER", "CENTER", place[1], place[2]
            end
        end
        db.placed = PLACED
    end
    Fill(db, DEFAULTS)
    ns.db = db
end

function ns.ResetSettings()
    -- "undo" is not a setting: it is the only record of the player's old bars and keys.
    -- "fights" is not one either: it is what the addon has seen (/rh fights clear empties it).
    -- The names to look for were typed in by the player: they stay too.
    local targets = RogueHelperDB.finder and RogueHelperDB.finder.targets
    for key in pairs(RogueHelperDB) do
        if key ~= "undo" and key ~= "fights" then RogueHelperDB[key] = nil end
    end
    Fill(RogueHelperDB, DEFAULTS)
    if targets then RogueHelperDB.finder.targets = targets end
    ns.Fire("SETTINGS")
end

---------------------------------------------------------------------------
-- Spells
---------------------------------------------------------------------------
-- key = { first-rank spell ID, English name }. The ID gives the name in the
-- game's language; every rank of a spell shares that name.
local SPELL_DATA = {
    pickLock = { 1804, "Pick Lock" },
    sinisterStrike = { 1752, "Sinister Strike" },
    backstab       = { 53, "Backstab" },
    hemorrhage     = { 16511, "Hemorrhage" },
    mutilate       = { 1241582, "Mutilate" },
    shank          = { 1329283, "Shank" },
    ghostlyStrike  = { 14278, "Ghostly Strike" },
    riposte        = { 14251, "Riposte" },
    eviscerate     = { 2098, "Eviscerate" },
    sliceAndDice   = { 5171, "Slice and Dice" },
    rupture        = { 1943, "Rupture" },
    exposeArmor    = { 8647, "Expose Armor" },
    kidneyShot     = { 408, "Kidney Shot" },
    deathMark      = { 1325756, "Death Mark" },
    garrote        = { 703, "Garrote" },
    cheapShot      = { 1833, "Cheap Shot" },
    ambush         = { 8676, "Ambush" },
    premeditation  = { 14183, "Premeditation" },
    preparation    = { 14185, "Preparation" },
    coldBlood      = { 14177, "Cold Blood" },
    bladeFlurry    = { 13877, "Blade Flurry" },
    adrenalineRush = { 13750, "Adrenaline Rush" },
    vanish         = { 1856, "Vanish" },
    stealth        = { 1784, "Stealth" },
    pickPocket     = { 921, "Pick Pocket" },
    kick           = { 1766, "Kick" },
    gouge          = { 1776, "Gouge" },
    blind          = { 2094, "Blind" },
    sap            = { 6770, "Sap" },
    feint          = { 1966, "Feint" },
    evasion        = { 5277, "Evasion" },
    sprint         = { 2983, "Sprint" },
}

ns.spells = {}      -- [key] = { key, id, english, name, known, icon }
local keyByName = {} -- [lower-case name] = key

local function SpellApi(name)
    return C_Spell and C_Spell[name]
end

local englishClient = GetLocale and (GetLocale() == "enUS" or GetLocale() == "enGB")

local function RefreshSpells()
    for name in pairs(keyByName) do keyByName[name] = nil end
    for key, data in pairs(SPELL_DATA) do
        local spell = ns.spells[key] or { key = key, id = data[1], english = data[2] }
        ns.spells[key] = spell
        -- On an English client the English name is the game's name; elsewhere ask the game.
        spell.name = (not englishClient and ns.Call(SpellApi("GetSpellName"), spell.id)) or spell.english
        -- Looking a spell up by name only works for spells in the spellbook.
        local known = ns.Call(SpellApi("GetSpellInfo"), spell.name) ~= nil
        if not known and IsPlayerSpell then known = ns.Call(IsPlayerSpell, spell.id) == true end
        spell.known = known
        spell.icon = ns.Call(SpellApi("GetSpellTexture"), spell.name)
            or ns.Call(SpellApi("GetSpellTexture"), spell.id)
            or ns.UNKNOWN_ICON
        keyByName[string.lower(spell.name)] = key
    end
end

function ns.Knows(key)
    local spell = ns.spells[key]
    return spell ~= nil and spell.known == true
end

function ns.SpellName(key)
    local spell = ns.spells[key]
    return spell and spell.name or key
end

function ns.SpellIcon(key)
    local spell = ns.spells[key]
    return spell and spell.icon or ns.UNKNOWN_ICON
end

-- The key of one of our spells from its name, in any letter case.
function ns.KeyOfName(name)
    if type(name) ~= "string" then return nil end
    return keyByName[string.lower(name)]
end

-- The key of one of our spells from the ID of any of its ranks.
function ns.KeyOfSpellID(spellID)
    if ns.Plain(spellID) == nil then return nil end
    return ns.KeyOfName(ns.Call(SpellApi("GetSpellName"), spellID))
end

---------------------------------------------------------------------------
-- Weapons
---------------------------------------------------------------------------
local MAIN_HAND_SLOT, OFF_HAND_SLOT = 16, 17
local WEAPON_CLASS, DAGGER_SUBCLASS = 2, 15

ns.weapons = { mainDagger = false, offDagger = false }

local function IsDagger(slot)
    local itemID = ns.Call(GetInventoryItemID, "player", slot)
    if not itemID then return false end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not instant then return false end
    local ok, _, _, _, _, _, classID, subclassID = pcall(instant, itemID)
    return ok and classID == WEAPON_CLASS and subclassID == DAGGER_SUBCLASS
end

local function RefreshWeapons()
    ns.weapons.mainDagger = IsDagger(MAIN_HAND_SLOT)
    ns.weapons.offDagger = IsDagger(OFF_HAND_SLOT)
end

---------------------------------------------------------------------------
-- Start-up
---------------------------------------------------------------------------
ns.OnEvent("PLAYER_LOGIN", function()
    local _, class = UnitClass("player")
    ns.isRogue = class == "ROGUE"
    LoadSettings()
    if not ns.isRogue then return end

    RefreshSpells()
    RefreshWeapons()

    local function SpellsChanged()
        ns.Soon("spells", 0.3, function()
            RefreshSpells()
            ns.Fire("SPELLS")
        end)
    end
    ns.OnEvent("SPELLS_CHANGED", SpellsChanged)
    ns.OnEvent("PLAYER_ENTERING_WORLD", SpellsChanged)
    ns.OnEvent("PLAYER_LEVEL_UP", SpellsChanged)

    ns.OnEvent("PLAYER_EQUIPMENT_CHANGED", function()
        ns.Soon("weapons", 0.1, function()
            RefreshWeapons()
            ns.Fire("WEAPONS")
        end)
    end)

    ns.Fire("START")
end)

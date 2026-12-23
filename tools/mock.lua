-- A small model of the parts of the WoW Forever client that RogueHelper uses,
-- so the addon's logic can run outside the game (see run-tests.js).
--
-- It models:  secret values, frames/textures/font strings (strict: an unknown
-- method is an error), events, OnUpdate and C_Timer, spells, cooldowns, auras,
-- energy / combo points / target health (plain or secret), Step curves,
-- talents (C_Traits), weapons, action slots, the mouse cursor, macros and key
-- bindings.
--
-- It is a model, not the game. What it cannot catch is listed in docs/TESTING.md.

Mock = {}
local M = Mock

-- Lua 5.1 names the addon may use (the tests run on Lua 5.3).
unpack = unpack or table.unpack
tinsert = table.insert
date = os.date
local realPrint = print

---------------------------------------------------------------------------
-- Secret values
---------------------------------------------------------------------------
-- The real client raises an error when Lua compares, calculates with, indexes
-- or prints a secret. Here: arithmetic, ordering, concatenation, indexing and
-- tostring raise. (`secret == plain` and `if secret then` cannot be caught in
-- plain Lua - keep that in mind when reading addon code.)
local secretValues = setmetatable({}, { __mode = "k" })
local SecretMT = {}
local function Refuse(what)
    return function() error("attempt to " .. what .. " a secret value", 2) end
end
for _, name in ipairs({ "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__idiv" }) do
    SecretMT[name] = Refuse("perform arithmetic on")
end
SecretMT.__lt, SecretMT.__le, SecretMT.__eq = Refuse("compare"), Refuse("compare"), Refuse("compare")
SecretMT.__concat = Refuse("concatenate")
SecretMT.__index, SecretMT.__newindex = Refuse("index"), Refuse("index")
SecretMT.__call, SecretMT.__len = Refuse("call"), Refuse("take the length of")
SecretMT.__tostring = Refuse("convert to text")

function M.Secret(value)
    local box = setmetatable({}, SecretMT)
    secretValues[box] = { value }
    return box
end

function issecretvalue(v)
    return type(v) == "table" and secretValues[v] ~= nil
end

function M.Unwrap(v)
    if issecretvalue(v) then return secretValues[v][1] end
    return v
end

local function MaybeSecret(kind, value)
    if M.secret[kind] then return M.Secret(value) end
    return value
end

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------
local methods = {}

local function NewWidget(kind, name, parent)
    local widget = {
        _kind = kind, _name = name, _shown = true, _alpha = 1, _level = 1,
        _scripts = {}, _children = {}, _regions = {}, _attributes = {}, _enabled = true,
        _fonts = {},
    }
    setmetatable(widget, { __index = function(_, key)
        local method = methods[key]
        if method then return method end
        if type(key) == "string" and string.match(key, "^%u") then
            error("mock widget (" .. kind .. ") has no method '" .. key .. "'", 2)
        end
        return nil
    end })
    if parent then
        widget._parent = parent
        table.insert(parent._children, widget)
    end
    return widget
end

local function Noop() end
for _, name in ipairs({
    "SetAllPoints", "SetSize", "SetWidth", "SetHeight", "ClearAllPoints", "EnableMouse", "SetFrameStrata",
    "SetMovable", "SetClampedToScreen", "RegisterForDrag", "StartMoving", "StopMovingOrSizing",
    "RegisterForClicks", "SetHighlightTexture", "LockHighlight", "UnlockHighlight", "SetTexCoord",
    "SetSpacing", "SetWordWrap", "SetAutoFocus", "SetTextInsets", "SetMaxLetters", "ClearFocus",
}) do
    methods[name] = Noop
end

function methods:SetScript(name, fn)
    assert(fn == nil or type(fn) == "function", "SetScript needs a function or nil")
    self._scripts[name] = fn
end
function methods:GetScript(name) return self._scripts[name] end
-- A listener after the frame's own script, as the game runs it.
function methods:HookScript(name, fn)
    assert(type(fn) == "function", "HookScript needs a function")
    local old = self._scripts[name]
    self._scripts[name] = function(...)
        if old then old(...) end
        fn(...)
    end
end
function methods:RegisterEvent(event)
    M.events[event] = M.events[event] or {}
    M.events[event][self] = true
end
function methods:RegisterUnitEvent(event, unit)
    M.events[event] = M.events[event] or {}
    M.events[event][self] = unit
end
-- A secure frame, or the frame that holds one: the game lets an addon change
-- nothing about its place, size, attributes or being shown during a fight.
local function Protected(widget)
    if type(widget._template) == "string" and string.find(widget._template, "Secure", 1, true) then return true end
    for i = 1, #widget._children do
        local template = widget._children[i]._template
        if type(template) == "string" and string.find(template, "Secure", 1, true) then return true end
    end
    return false
end
local function Guard(widget, what)
    if M.inCombat and Protected(widget) then
        error(what .. " on a protected frame in combat (" .. tostring(widget._name) .. ")", 3)
    end
end
for _, name in ipairs({ "SetSize", "SetWidth", "SetHeight", "ClearAllPoints", "EnableMouse", "StartMoving" }) do
    methods[name] = function(self) Guard(self, name) end
end
-- The size as it was last set, for the tests to read (GetWidth stays as it was).
function methods:SetSize(width, height)
    Guard(self, "SetSize")
    self._size = { width, height }
end
function methods:SetAttribute(name, value)
    assert(type(name) == "string", "SetAttribute needs a name")
    Guard(self, "SetAttribute")
    self._attributes[name] = value
end
function methods:Show() Guard(self, "Show") self._shown = true end
function methods:Hide() Guard(self, "Hide") self._shown = false end
function methods:IsShown() return self._shown end
function methods:SetAlpha(alpha)
    local value = M.Unwrap(alpha)
    assert(type(value) == "number", "SetAlpha needs a number (plain or secret), got " .. type(value))
    self._alpha = value
end
function methods:SetParent(parent)
    local old = self._parent
    if old then
        for i = #old._children, 1, -1 do
            if old._children[i] == self then table.remove(old._children, i) end
        end
    end
    self._parent = parent
    if parent then table.insert(parent._children, self) end
end
function methods:SetFrameLevel(level)
    assert(type(level) == "number", "SetFrameLevel needs a number")
    self._level = level
end
function methods:GetFrameLevel() return self._level end
function methods:SetPoint(...) Guard(self, "SetPoint") self._point = { ... } end
-- Left, right, top, bottom, added to the frame's edges for "stay on the screen".
function methods:SetClampRectInsets(...) self._clamp = { ... } end
function methods:GetPoint()
    local p = self._point or { "CENTER", UIParent, "CENTER", 0, 0 }
    return p[1], p[2], p[3], p[4], p[5]
end
function methods:GetWidth() return self._width or 100 end
function methods:GetCenter() return 500, 500 end
function methods:GetEffectiveScale() return M.uiScale end
function methods:CreateTexture(_, layer)
    local region = NewWidget("Texture")
    region._parent = self
    region._layer = layer
    table.insert(self._regions, region)
    return region
end
function methods:CreateFontString(_, _, template)
    local region = NewWidget("FontString")
    region._parent = self
    region._template = template
    table.insert(self._regions, region)
    return region
end
-- A font the game cannot load is refused: SetFont answers false and the text
-- keeps what it had (M.badFonts[path] = true models such a file).
function methods:SetFont(path, size, flags)
    assert(type(path) == "string" and type(size) == "number", "SetFont needs a path and a size")
    if M.badFonts[path] or (flags and string.find(flags, "SLUG", 1, true) and M.noSlug) then return false end
    self._font = { path, size, flags }
    return true
end
function methods:SetFontObject(font)
    assert(font ~= nil, "SetFontObject needs a font")
    self._template, self._font, self._textColor = font, nil, nil
end
function methods:SetTextColor(r, g, b)
    assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetTextColor needs numbers")
    self._textColor = { r, g, b }
end
function methods:SetTexture(texture) self._texture = texture end
-- What a frame holds, for code that walks over it.
function methods:GetRegions() return unpack(self._regions) end
function methods:GetChildren() return unpack(self._children) end
function methods:GetObjectType() return self._kind end
function methods:GetAlpha() return self._alpha end
function methods:SetJustifyH(way) self._justifyH = way end
function methods:SetJustifyV(way) self._justifyV = way end
function methods:GetJustifyH() return self._justifyH or "CENTER" end
function methods:GetJustifyV() return self._justifyV or "MIDDLE" end
function methods:SetDesaturated(on) self._grey = on and true or false end
function methods:SetVertexColor(r, g, b)
    assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetVertexColor needs numbers")
    self._vertex = { r, g, b }
end
-- The font objects of a button's text, one for each state.
function methods:SetNormalFontObject(font) assert(font ~= nil, "a font object is needed") self._fonts.normal = font end
function methods:SetHighlightFontObject(font) assert(font ~= nil, "a font object is needed") self._fonts.highlight = font end
function methods:SetDisabledFontObject(font) assert(font ~= nil, "a font object is needed") self._fonts.disabled = font end
function methods:GetNormalFontObject() return self._fonts.normal end
function methods:GetHighlightFontObject() return self._fonts.highlight end
function methods:GetDisabledFontObject() return self._fonts.disabled end
function methods:GetCheckedTexture() return self._tick end
function methods:GetDisabledCheckedTexture() return self._tickOff end
function methods:SetColorTexture(r, g, b, a)
    assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetColorTexture needs numbers")
    self._color = { r, g, b, a }
end
-- A status bar takes a hidden value as it is; so does a text through a format.
function methods:SetStatusBarTexture(texture) self._barTexture = texture end
function methods:SetStatusBarColor(r, g, b, a)
    assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetStatusBarColor needs numbers")
    self._barColor = { r, g, b, a }
end
function methods:SetMinMaxValues(low, high)
    assert(type(low) == "number" and type(high) == "number", "SetMinMaxValues needs numbers")
    self._min, self._max = low, high
end
function methods:SetValue(value)
    assert(type(M.Unwrap(value)) == "number", "SetValue needs a number")
    assert(not (M.barsRejectSecrets and issecretvalue(value)), "SetValue takes no secret value here")
    self._value, self._valueSecret = M.Unwrap(value), issecretvalue(value)
end
function methods:GetValue() return self._valueSecret and M.Secret(self._value) or self._value end
function methods:SetFormattedText(format, ...)
    local values = { ... }
    self._textSecret = false
    for i = 1, select("#", ...) do
        if issecretvalue(values[i]) then self._textSecret = true end
        values[i] = M.Unwrap(values[i])
    end
    self._text = string.format(format, unpack(values, 1, select("#", ...)))
end
function methods:IsVisible() return M.EffectiveShown(self) end
function methods:IsForbidden() return self._forbidden == true end
function methods:SetText(text)
    assert(text == nil or type(text) == "string" or type(text) == "number", "SetText needs text, got " .. type(text))
    self._text, self._textSecret = text, false
end
function methods:GetText() return self._text end
function methods:SetChecked(checked) self._checked = checked and true or false end
function methods:GetChecked() return self._checked or false end
function methods:Enable() self._enabled = true end
function methods:Disable() self._enabled = false end
function methods:IsEnabled() return self._enabled end
function methods:GetAttribute(name) return self._attributes[name] end
-- A tooltip starts empty each time it is given an owner, as in the game.
function methods:SetOwner() self._lines = {} end
function methods:AddLine(text)
    assert(type(text) == "string", "AddLine needs text")
    self._lines = self._lines or {}
    table.insert(self._lines, text)
end
-- What a mouse click does.
function methods:Click(button)
    if not self._enabled then return end
    if self._kind == "CheckButton" then self._checked = not self._checked end
    local onClick = self._scripts.OnClick
    if onClick then onClick(self, button or "LeftButton") end
end

-- The pictures and parts a template of the game brings along (`_theirs`), as
-- far as the addon's looks deal with them. They are not in M.frames.
local function Template(frame, template)
    local function Picture(key)
        local region = frame:CreateTexture(nil, "BACKGROUND")
        region._theirs = key
        return region
    end
    if template == "UIPanelButtonTemplate" then
        frame.Left, frame.Middle, frame.Right = Picture("Left"), Picture("Middle"), Picture("Right")
        Picture("highlight")
        frame._fonts = { normal = "GameFontNormal", highlight = "GameFontHighlight", disabled = "GameFontDisable" }
    elseif template == "UICheckButtonTemplate" then
        Picture("normal")
        Picture("pushed")
        Picture("highlight")
        frame._tick, frame._tickOff = Picture("checked"), Picture("disabled checked")
    elseif template == "BasicFrameTemplateWithInset" then
        frame.Bg = Picture("Bg")
        frame.NineSlice = NewWidget("Frame", nil, frame)
        frame.Inset = NewWidget("Frame", nil, frame)
        frame.CloseButton = NewWidget("Button", nil, frame)
        frame.CloseButton._theirs = "close"
        local cross = frame.CloseButton:CreateTexture(nil, "ARTWORK")
        cross._theirs = "cross"
    end
end

-- A font object: it has a font, a size and a colour, and texts can follow it.
function CreateFont(name)
    assert(type(name) == "string" and _G[name] == nil, "CreateFont needs a new name")
    local font = NewWidget("Font", name)
    _G[name] = font
    M.named[name] = true
    return font
end

function CreateFrame(kind, name, parent, template)
    assert(type(kind) == "string", "CreateFrame needs a frame type")
    local frame = NewWidget(kind, name, parent)
    frame._template = template
    Template(frame, template)
    table.insert(M.frames, frame)
    if name then
        _G[name] = frame
        M.named[name] = true
    end
    return frame
end

-- Shown, and so is every ancestor: the product of the alphas on the way up; else 0.
function M.EffectiveShown(widget)
    while widget do
        if not widget._shown then return false end
        widget = widget._parent
    end
    return true
end

function M.EffectiveAlpha(widget)
    local alpha = 1
    while widget do
        if not widget._shown then return 0 end
        alpha = alpha * widget._alpha
        widget = widget._parent
    end
    return alpha
end

-- Every texture / font string below `root` that passes `wanted`.
function M.Regions(root, wanted, found)
    found = found or {}
    for _, region in ipairs(root._regions) do
        if wanted(region) then found[#found + 1] = region end
    end
    for _, child in ipairs(root._children) do M.Regions(child, wanted, found) end
    return found
end

-- Every frame below `root` (not root itself).
function M.Descendants(root, found)
    found = found or {}
    for _, child in ipairs(root._children) do
        found[#found + 1] = child
        M.Descendants(child, found)
    end
    return found
end

---------------------------------------------------------------------------
-- Events and time
---------------------------------------------------------------------------
function M.Fire(event, ...)
    local registered = M.events[event]
    if not registered then return end
    local list = {}
    for frame, unit in pairs(registered) do list[#list + 1] = { frame, unit } end
    for i = 1, #list do
        local frame, unit = list[i][1], list[i][2]
        local onEvent = frame._scripts.OnEvent
        if onEvent and (unit == true or unit == (...)) then onEvent(frame, event, ...) end
    end
end

-- Lets `seconds` pass in steps, running timers and OnUpdate scripts.
function M.Advance(seconds, step)
    step = step or 0.05
    local stop = M.time + seconds - 1e-9
    while M.time < stop do
        M.time = M.time + step
        local due = {}
        for i = #M.timers, 1, -1 do
            if M.timers[i].at <= M.time then due[#due + 1] = table.remove(M.timers, i) end
        end
        table.sort(due, function(a, b) return a.at < b.at end)
        for i = 1, #due do due[i].fn() end
        for i = 1, #M.frames do
            local onUpdate = M.frames[i]._scripts.OnUpdate
            if onUpdate then onUpdate(M.frames[i], step) end
        end
    end
end

function GetTime() return M.time end
C_Timer = { After = function(delay, fn) table.insert(M.timers, { at = M.time + delay, fn = fn }) end }

function print(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    M.printed[#M.printed + 1] = table.concat(parts, " ")
    if M.echo then realPrint(...) end
end

---------------------------------------------------------------------------
-- Spells
---------------------------------------------------------------------------
-- name = { first-rank spell ID, energy cost }. Costs are only used to answer
-- "not enough energy"; they are round figures, not a source of truth.
local SPELLS = {
    ["Sinister Strike"] = { 1752, 45 }, ["Backstab"] = { 53, 60 }, ["Hemorrhage"] = { 16511, 35 },
    ["Pick Lock"] = { 1804, 0 }, ["Mutilate"] = { 1241582, 40 }, ["Shank"] = { 1329283, 5 }, ["Ghostly Strike"] = { 14278, 40 },
    ["Riposte"] = { 14251, 10 }, ["Eviscerate"] = { 2098, 35 }, ["Slice and Dice"] = { 5171, 25 },
    ["Rupture"] = { 1943, 25 }, ["Expose Armor"] = { 8647, 25 }, ["Kidney Shot"] = { 408, 25 },
    ["Death Mark"] = { 1325756, 25 }, ["Garrote"] = { 703, 50 }, ["Cheap Shot"] = { 1833, 60 },
    ["Ambush"] = { 8676, 60 }, ["Premeditation"] = { 14183, 0 }, ["Preparation"] = { 14185, 0 },
    ["Cold Blood"] = { 14177, 0 }, ["Blade Flurry"] = { 13877, 25 }, ["Adrenaline Rush"] = { 13750, 0 },
    ["Vanish"] = { 1856, 0 }, ["Stealth"] = { 1784, 0 }, ["Pick Pocket"] = { 921, 0 }, ["Kick"] = { 1766, 25 },
    ["Gouge"] = { 1776, 45 }, ["Blind"] = { 2094, 30 }, ["Sap"] = { 6770, 65 }, ["Feint"] = { 1966, 20 },
    ["Evasion"] = { 5277, 0 }, ["Sprint"] = { 2983, 0 }, ["Throw"] = { 2764, 0 },
}
-- Higher ranks share the name of the first rank.
local OTHER_RANKS = { [11290] = "Garrote", [11300] = "Eviscerate", [11275] = "Rupture", [17348] = "Hemorrhage" }
local nameByID = {}
for name, data in pairs(SPELLS) do nameByID[data[1]] = name end
for id, name in pairs(OTHER_RANKS) do nameByID[id] = name end
M.SPELLS = SPELLS

local function SpellNameOf(spell)
    if type(spell) == "number" then return nameByID[spell] end
    if type(spell) == "string" then
        for name in pairs(SPELLS) do
            if string.lower(name) == string.lower(spell) then return name end
        end
    end
end

function M.SpellID(name) return SPELLS[name][1] end

function M.Learn(...)
    for i = 1, select("#", ...) do
        local name = select(i, ...)
        assert(SPELLS[name], "mock has no spell " .. tostring(name))
        M.known[name] = true
    end
end

-- Whether the game would let the spell be cast, energy aside.
local function RequirementsMet(name)
    local forced = M.usable[name]
    if forced ~= nil then return forced end
    if name == "Cheap Shot" or name == "Ambush" then return M.stealthed end
    -- The game calls Premeditation usable in a fight out of stealth too (probe of 2026-12-06).
    if name == "Premeditation" then return M.stealthed or M.inCombat end
    if name == "Garrote" then return M.stealthed or M.ghostlyBuff end
    if name == "Riposte" then return M.riposteProc end
    return true
end

C_Spell = {
    GetSpellName = function(spell) return SpellNameOf(spell) end,
    GetSpellInfo = function(spell)
        local name = SpellNameOf(spell)
        if not name then return nil end
        if type(spell) == "string" and not M.known[name] then return nil end
        -- Asked by name, the game answers with the rank the character has.
        local id = type(spell) == "string" and M.ranks[name] or SPELLS[name][1]
        -- The game gives a strike of melee reach a range of 0.
        local reach = M.reach[name] or 0
        return { name = name, spellID = id, iconID = SPELLS[name][1], minRange = 0, maxRange = reach > 5 and reach or 0 }
    end,
    -- The icon of a spell is its first-rank ID here, so tests can tell icons apart.
    GetSpellTexture = function(spell)
        local name = SpellNameOf(spell)
        return name and SPELLS[name][1] or nil
    end,
    GetSpellCooldown = function(spell)
        local name = SpellNameOf(spell)
        if not name then return nil end
        local now, cooldown, gcd = M.time, M.cooldowns[name], M.gcd
        local active, onGCD, start, duration = false, false, 0, 0
        if cooldown and cooldown[1] + cooldown[2] > now then
            active, start, duration = true, cooldown[1], cooldown[2]
        elseif gcd and gcd[1] + gcd[2] > now then
            active, onGCD, start, duration = true, true, gcd[1], gcd[2]
        end
        local mode = M.cooldownFields
        if mode == "full" then
            return { startTime = start, duration = duration, isEnabled = true, modRate = 1, isActive = active, isOnGCD = onGCD }
        elseif mode == "secretTimes" then
            return { startTime = M.Secret(start), duration = M.Secret(duration), isEnabled = true, modRate = 1,
                isActive = active, isOnGCD = onGCD }
        elseif mode == "noFlags" then
            return { startTime = start, duration = duration, isEnabled = true, modRate = 1 }
        else -- "hidden": nothing an addon can use
            return { startTime = M.Secret(start), duration = M.Secret(duration), isEnabled = true, modRate = 1 }
        end
    end,
    IsSpellUsable = function(spell)
        local name = SpellNameOf(spell)
        if not name or not M.known[name] then return false, false end
        if M.secret.usable then return M.Secret(true), M.Secret(false) end
        if not RequirementsMet(name) then return false, false end
        if M.energy < SPELLS[name][2] then return false, true end
        return true, false
    end,
    -- For a nameplate: by the distance of its mob and the reach of the spell; a
    -- spell with no reach here (M.reach) tells nothing, as the game does for a
    -- spell the character cannot use. For any other unit: in reach.
    IsSpellInRange = function(spell, unit)
        local plate = M.plates[unit]
        if not plate then return true end
        local reach = M.reach[SpellNameOf(spell) or ""]
        if not reach or M.rangeHidden then return nil end
        return plate.distance <= reach
    end,
    -- Puts a spell of the spellbook on the mouse cursor.
    PickupSpell = function(spell)
        local name = SpellNameOf(spell)
        if not name or not M.known[name] then return end
        M.cursor = { "spell", type(spell) == "number" and spell or M.ranks[name] or SPELLS[name][1] }
    end,
}

function IsPlayerSpell(id)
    local name = nameByID[id]
    return name ~= nil and M.known[name] == true
end

-- What a hit does to the combo points, as the cast log of the game shows it:
-- the points a builder gives, and the finishers, which take them all.
local GAINS = {
    ["Sinister Strike"] = 1, ["Backstab"] = 1, ["Hemorrhage"] = 1, ["Mutilate"] = 2, ["Ghostly Strike"] = 1,
    ["Gouge"] = 1, ["Ambush"] = 1, ["Shank"] = 2, ["Garrote"] = 2, ["Cheap Shot"] = 2, ["Premeditation"] = 2,
}
local FINISHERS = {
    ["Eviscerate"] = true, ["Rupture"] = true, ["Slice and Dice"] = true, ["Expose Armor"] = true,
    ["Kidney Shot"] = true, ["Death Mark"] = true,
}

-- The player casts a spell: the cast event, the global cooldown and, when
-- given, the spell's own cooldown. The combo points move right after the
-- event, as in the game. With M.miss set the strike misses: the event still
-- comes, the points stay.
function M.Cast(name, cooldown, spellID)
    assert(SPELLS[name], "mock has no spell " .. tostring(name))
    M.gcd = { M.time, 1.0 }
    if cooldown then M.cooldowns[name] = { M.time, cooldown } end
    M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-" .. SPELLS[name][1], spellID or SPELLS[name][1])
    if M.miss then return end
    if FINISHERS[name] then
        M.combo = 0
    elseif GAINS[name] then
        M.combo = math.min(5, M.combo + GAINS[name])
    end
end

---------------------------------------------------------------------------
-- Units
---------------------------------------------------------------------------
Enum = { PowerType = { Energy = 3, ComboPoints = 4 }, LuaCurveType = { Step = 1, Linear = 0 } }
CurveConstants = { ScaleTo100 = {} }

function GetLocale() return M.locale end
function GetBuildInfo() return "1.60.1", "99999", "Dec 1 2026", 16001 end
function UnitClass() return "Rogue", M.class end
function UnitExists(unit)
    return unit == "player" or (unit == "target" and M.target.exists) or M.plates[unit] ~= nil
end
-- M.target.name, M.plates[unit].name; M.secret.name hides them all.
function UnitName(unit)
    if M.plates[unit] then return MaybeSecret("name", M.plates[unit].name) end
    if unit == "target" and M.target.exists then return MaybeSecret("name", M.target.name) end
    return nil
end
LOCKED = "Locked"
function UnitCanAttack(_, unit)
    if M.plates[unit] then return MaybeSecret("attackable", M.plates[unit].attackable) end
    return unit == "target" and M.target.exists and M.target.attackable
end
function UnitIsDeadOrGhost(unit)
    if M.plates[unit] then return M.plates[unit].dead end
    return unit == "target" and M.target.dead
end
function UnitGUID(unit)
    if unit == "player" then return "Player-1-00000001" end
    if unit ~= "target" or not M.target.exists then return nil end
    return MaybeSecret("guid", M.target.guid)
end
function UnitAffectingCombat(unit)
    if M.plates[unit] then return MaybeSecret("fighting", M.plates[unit].combat) end
    return M.inCombat
end
function InCombatLockdown() return M.inCombat end
function IsStealthed() return M.stealthed end
function UnitClassification() return M.target.classification end
function UnitIsPlayer(unit)
    if M.plates[unit] then return M.plates[unit].isPlayer end
    return unit == "player" or (unit == "target" and M.target.isPlayer == true)
end
function IsInGroup() return M.group ~= nil end
function IsInRaid() return M.group == "raid" end
function UnitLevel(unit)
    if unit == "player" then return M.playerLevel end
    if M.plates[unit] then return MaybeSecret("level", M.plates[unit].level) end
    return M.target.level
end
-- 1 to 3: a mob that attacks. 4: one that does not by itself. 5 and more: a friend.
function UnitReaction(unit)
    if M.plates[unit] then return MaybeSecret("reaction", M.plates[unit].reaction) end
    if unit == "target" and M.target.exists then return 2 end
end
-- tanking, status, percent of what pulls the mob, raw percent, threat value.
-- Nothing for a mob that does not have the player on its list.
function UnitDetailedThreatSituation(_, unit)
    local plate = M.plates[unit]
    local threat = plate and plate.threat
    if not threat then return nil end
    local function Out(value) return M.secret.threat and M.Secret(value) or value end
    return Out(threat >= 100), Out(threat >= 100 and 3 or 1), Out(threat), Out(threat), Out(threat * 10)
end
function UnitThreatSituation(_, unit)
    local plate = M.plates[unit]
    local threat = plate and plate.threat
    if not threat then return nil end
    return M.secret.threat and M.Secret(1) or 1
end

-- Nameplates. M.plates[unit] = { frame, level, reaction, attackable, dead, combat,
-- isPlayer, distance (yards from the player), threat (percent, or nil) }.
C_NamePlate = {
    GetNamePlateForUnit = function(unit) return M.plates[unit] and M.plates[unit].frame or nil end,
    GetNamePlates = function()
        local list = {}
        for _, plate in pairs(M.plates) do list[#list + 1] = plate.frame end
        return list
    end,
}
-- A mob's nameplate comes on screen: a hostile mob of the player's level that
-- stands 40 yards away and does not fight, unless `fields` says otherwise.
function M.AddPlate(unit, fields)
    local plate = {
        frame = CreateFrame("Frame", nil, UIParent),
        level = M.playerLevel, reaction = 2, attackable = true, dead = false, combat = false,
        isPlayer = false, distance = 40,
    }
    for key, value in pairs(fields or {}) do plate[key] = value end
    M.plates[unit] = plate
    M.Fire("NAME_PLATE_UNIT_ADDED", unit)
    return plate
end
function M.RemovePlate(unit)
    M.Fire("NAME_PLATE_UNIT_REMOVED", unit)
    M.plates[unit] = nil
end

function UnitPower(_, powerType)
    if powerType == 3 then return MaybeSecret("energy", M.energy) end
    -- UnitPower keeps the previous target's combo points for a moment after a swap.
    return MaybeSecret("combo", M.comboUnitPower or M.combo)
end
function UnitPowerMax(_, powerType)
    return powerType == 3 and M.maxEnergy or 5
end
function GetComboPoints() return MaybeSecret("combo", M.combo) end
function UnitHealth() return MaybeSecret("health", M.target.health) end
function UnitHealthMax() return MaybeSecret("health", M.target.healthMax) end

-- A fraction 0..1 run through a curve, the way the game does it.
local function Through(curve, fraction, kind)
    local value
    if curve == nil then
        value = fraction
    elseif curve == CurveConstants.ScaleTo100 then
        value = fraction * 100
    else
        value = curve:Evaluate(fraction)
    end
    return MaybeSecret(kind, value)
end
function UnitPowerPercent(_, powerType, _, curve)
    if powerType == 3 then return Through(curve, M.energy / M.maxEnergy, "energy") end
    return Through(curve, (M.comboUnitPower or M.combo) / 5, "combo")
end
function UnitHealthPercent(_, _, curve)
    return Through(curve, M.target.health / M.target.healthMax, "health")
end

-- Step curves: the value of the last point at or before x.
local Curve = {}
Curve.__index = Curve
function Curve:SetType(curveType) self.type = curveType end
function Curve:AddPoint(x, y)
    assert(type(x) == "number" and type(y) == "number", "AddPoint needs two numbers")
    table.insert(self.points, { x, y })
    table.sort(self.points, function(a, b) return a[1] < b[1] end)
end
function Curve:Evaluate(x)
    local secret = issecretvalue(x)
    if secret and M.evaluateRejectsSecrets then error("Evaluate: secret values are not allowed", 2) end
    local plain = M.Unwrap(x)
    assert(type(plain) == "number", "Evaluate needs a number")
    local value = self.points[1] and self.points[1][2] or 0
    for i = 1, #self.points do
        if self.points[i][1] <= plain then value = self.points[i][2] end
    end
    return secret and M.Secret(value) or value
end
M.CurveUtil = { CreateCurve = function() return setmetatable({ points = {} }, Curve) end }

C_Secrets = {
    ShouldAurasBeSecret = function() return M.auraMode == "secret" end,
    ShouldUnitHealthMaxBeSecret = function(unit)
        assert(type(unit) == "string", "ShouldUnitHealthMaxBeSecret needs a unit")
        return M.secret.health == true
    end,
}

-- Auras: M.auras[unit][spell name] = { expirationTime = ... }.
--   auraMode "shown"   the game answers
--            "secret"  the game says auras are hidden and returns nothing
--            "silent"  the game returns nothing and does not say why
C_UnitAuras = {
    GetAuraDataBySpellName = function(unit, name)
        if M.auraMode ~= "shown" then return nil end
        local data = M.auras[unit] and M.auras[unit][name]
        if data and data.expirationTime > 0 and data.expirationTime <= M.time then return nil end
        return data
    end,
    GetAuraDataByIndex = function() return nil end,
}

---------------------------------------------------------------------------
-- Talents (the traits system), weapons
---------------------------------------------------------------------------
-- M.talents[definition ID] = rank. One tree, one node per talent.
C_ClassTalents = { GetActiveConfigID = function() return M.talentsReadable and 1 or nil end }
-- Settings of the game (M.cvars). The game gives them as strings.
-- M.cvarsLocked: the game does not take a change.
function GetCVar(name) return M.cvars[name] end
function SetCVar(name, value)
    if M.cvarsLocked then return false end
    M.cvars[name] = tostring(value)
    return true
end
C_CVar = { GetCVar = GetCVar, SetCVar = SetCVar }
-- What the game does with a spell that becomes known while its setting is on:
-- it goes on the first free button and the game says so. Returns the slot.
function M.Push(spell)
    if M.cvars.AutoPushSpellToActionBar == "0" then return nil end
    for slot = 1, 120 do
        if not M.actions[slot] then
            M.actions[slot] = { "spell", M.SpellID(spell) }
            M.Fire("SPELL_PUSHED_TO_ACTIONBAR", M.SpellID(spell), slot, math.floor((slot - 1) / 12) + 1)
            M.Fire("ACTIONBAR_SLOT_CHANGED", slot)
            return slot
        end
    end
end
C_SpecializationInfo = {
    GetActiveSpecGroup = function() return M.talentGroup end,
    GetCombatConfigIDForSpecGroup = function() return M.talentsReadable and 1 or nil end,
}
C_Traits = {
    GetConfigInfo = function() return M.talentsReadable and { treeIDs = { 1 } } or nil end,
    GetTreeNodes = function()
        local nodes = {}
        for definitionID in pairs(M.talents) do nodes[#nodes + 1] = definitionID end
        table.sort(nodes)
        return nodes
    end,
    GetNodeInfo = function(_, nodeID) return { ranksPurchased = M.talents[nodeID] or 0, entryIDs = { nodeID } } end,
    GetEntryInfo = function(_, entryID) return { definitionID = entryID } end,
}

-- M.weapons[16 or 17] = "dagger" / "sword" / nil
local ITEMS = { dagger = 15, sword = 7, mace = 4, fist = 13 }
function GetInventoryItemID(_, slot)
    local kind = M.weapons[slot]
    return kind and ITEMS[kind] + 1000 or nil
end
C_Item = {
    GetItemInfoInstant = function(itemID)
        return itemID, "Weapon", "?", "INVTYPE_WEAPON", 1, 2, itemID - 1000
    end,
    GetItemNameByID = function(itemID) return M.items[itemID] and M.items[itemID].name or ("item " .. itemID) end,
    PickupItem = function(itemID) M.cursor = { "item", itemID } end,
    -- name, link, quality, item level ...
    GetItemInfo = function(itemID)
        local item = M.items[itemID]
        if not item then return nil end
        return item.name, "|cffffffff|Hitem:" .. itemID .. "|h[" .. item.name .. "]|h|r", 1, item.level
    end,
    GetItemIconByID = function(itemID) return 130000 + itemID end,
    -- An item whose use reaches M.itemReach[item] yards; any other item tells nothing.
    IsItemInRange = function(itemID, unit)
        local plate, reach = M.plates[unit], M.itemReach[itemID]
        if not plate or not reach or M.rangeHidden then return nil end
        return plate.distance <= reach
    end,
    -- The spell an item casts: its name and number (M.itemSpells[item] = spell ID).
    GetItemSpell = function(itemID)
        local spellID = M.itemSpells[itemID]
        if spellID then return SpellNameOf(spellID), spellID end
    end,
    RequestLoadItemDataByID = function() end,
    -- How many of an item the player carries, all stacks together.
    GetItemCount = function(itemID)
        local count = 0
        for bag = 0, 4 do
            for _, stack in pairs(M.bags[bag] or {}) do
                if stack.id == itemID then count = count + stack.count end
            end
        end
        return count
    end,
}

-- Bags: M.bags[bag 0..4][slot] = { id = item ID, count = n }; every bag has 16 slots.
-- M.items[item ID] = { name, level }: what the game knows about an item.
C_Container = {
    GetContainerNumSlots = function(bag) return (bag >= 0 and bag <= 4) and 16 or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local stack = M.bags[bag] and M.bags[bag][slot]
        -- M.bagsHidden: a client whose bag slots tell an addon nothing.
        if not stack or M.bagsHidden then return nil end
        local item = M.items[stack.id]
        return {
            itemID = stack.id, stackCount = stack.count, iconFileID = 130000 + stack.id,
            hasLoot = stack.lootable == true,
            hyperlink = item and ("|cffffffff|Hitem:" .. stack.id .. "|h[" .. item.name .. "]|h|r") or nil,
        }
    end,
}

-- Puts `count` of an item into the first free bag slot and tells the addon.
function M.Give(itemID, count, name, level)
    if name then M.items[itemID] = { name = name, level = level or 1 } end
    for bag = 0, 4 do
        M.bags[bag] = M.bags[bag] or {}
        for slot = 1, 16 do
            if not M.bags[bag][slot] then
                M.bags[bag][slot] = { id = itemID, count = count }
                M.Fire("BAG_UPDATE_DELAYED")
                return
            end
        end
    end
    error("the bags are full")
end

-- A box: M.bags[bag][slot] with lootable = true, and locked = true until the lock is picked.
function M.GiveBox(itemID, name, locked)
    M.Give(itemID, 1, name)
    for bag = 0, 4 do
        for slot = 1, 16 do
            local stack = M.bags[bag] and M.bags[bag][slot]
            if stack and stack.id == itemID and stack.lootable == nil then
                stack.lootable, stack.locked = true, locked == true
                M.Fire("BAG_UPDATE_DELAYED")
                return bag, slot
            end
        end
    end
end

local function TakeOne(itemID)
    for bag = 0, 4 do
        for slot = 1, 16 do
            local stack = M.bags[bag] and M.bags[bag][slot]
            if stack and stack.id == itemID then
                stack.count = stack.count - 1
                if stack.count == 0 then M.bags[bag][slot] = nil end
                return true
            end
        end
    end
    return false
end

-- What sits on the weapons. A weapon carries a poison and a stone together on
-- this game: M.coats[16 or 17] = { item = item ID, expires = time, charges = n }
-- is the poison, M.stones[16 or 17] the stone (no charges). M.secret.coats
-- hides both. The game's own call tells one thing for a weapon: the poison
-- when both are on (click log of 2026-12-09).
local function Coat(list, slot)
    local coat = list[slot]
    if coat and coat.expires <= M.time then list[slot], coat = nil, nil end
    return coat
end
-- An item is a poison when its name says so, else a stone.
local function IsPoison(itemID)
    local item = M.items[itemID]
    return item ~= nil and string.find(string.lower(item.name), "poison", 1, true) ~= nil
end
function GetWeaponEnchantInfo()
    local values = {}
    for i, slot in ipairs({ 16, 17 }) do
        local stone = Coat(M.stones, slot)
        local coat = Coat(M.coats, slot) or stone
        local first = (i - 1) * 4
        values[first + 1] = coat ~= nil
        values[first + 2] = coat and math.floor((coat.expires - M.time) * 1000) or 0
        values[first + 3] = coat and coat.charges or 0
        values[first + 4] = coat and coat.item or nil
    end
    if M.secret.coats then
        for i = 1, 8 do values[i] = M.Secret(values[i] or 0) end
    end
    return values[1], values[2], values[3], values[4], values[5], values[6], values[7], values[8]
end

-- The player clicks a secure button: the game runs its macro text. Only the
-- lines the weapon buttons write are understood: /use item:<ID>, /use <slot>
-- and /click StaticPopup1Button1. Returns what happened, in a word.
-- `modifier` is the key held ("shift", "ctrl", "alt" or nil), `mouse` the mouse
-- button ("RightButton" or nil for the left one). A secure button looks for
-- "shift-macrotext1", then the forms with a star, then the plain "macrotext".
local function Modified(button, prefix, name, suffix)
    local names = { prefix .. name .. suffix, "*" .. name .. suffix, prefix .. name .. "*", "*" .. name .. "*", name }
    for i = 1, #names do
        local value = button._attributes[names[i]]
        if value ~= nil then return value end
    end
    return nil
end
-- The key held while M.Press runs, for the hooks that ask.
function IsShiftKeyDown() return M.held == "shift" end
function IsControlKeyDown() return M.held == "ctrl" end
function IsAltKeyDown() return M.held == "alt" end

-- What the tooltip of a worn weapon tells: its own lines, then a line for the
-- stone and a line for the poison, worded as the game does (click log of
-- 2026-12-09): "Sharpened +6 (30 min)" and "Instant Poison V (30 min)
-- (150 |4Charge:Charges;)". "Weighted" for a weightstone is a guess.
-- M.secret.coats hides the texts.
C_TooltipInfo = {
    GetBagItem = function(bag, slot)
        local stack = M.bags[bag] and M.bags[bag][slot]
        if not stack then return nil end
        local lines = { { leftText = M.items[stack.id] and M.items[stack.id].name or "?" } }
        if stack.locked then lines[2] = { leftText = "Locked" } end
        return { lines = lines }
    end,
    GetInventoryItem = function(_, slot)
        if not M.weapons[slot] then return nil end
        local lines = { { leftText = "A weapon" }, { leftText = "Speed 1.80" } }
        local function Left(coat)
            return " (" .. math.ceil((coat.expires - M.time) / 60) .. " min)"
        end
        local stone, coat = Coat(M.stones, slot), Coat(M.coats, slot)
        if stone then
            local item = M.items[stone.item]
            local word = (item and string.find(item.name, "eightstone", 1, true)) and "Weighted" or "Sharpened"
            lines[#lines + 1] = { leftText = word .. " +" .. (item and item.level or 1) .. Left(stone) }
        end
        if coat then
            lines[#lines + 1] = { leftText = M.items[coat.item].name .. Left(coat) .. " (" .. coat.charges .. " |4Charge:Charges;)" }
        end
        if M.secret.coats then
            for i = 1, #lines do lines[i].leftText = M.Secret(lines[i].leftText) end
        end
        return { lines = lines }
    end,
}

local Act
function M.Press(button, modifier, mouse)
    assert(type(button._template) == "string" and string.find(button._template, "SecureActionButton", 1, true),
        "M.Press needs a secure action button")
    if not M.EffectiveShown(button) then return "hidden" end
    -- The listeners run before and after the game's own work, with the key held.
    M.held = modifier
    local before, after = button._scripts.PreClick, button._scripts.PostClick
    if before then before(button, mouse or "LeftButton", false) end
    local result = Act(button, modifier, mouse)
    if after then after(button, mouse or "LeftButton", false) end
    M.held = nil
    return result
end
Act = function(button, modifier, mouse)
    local prefix, suffix = modifier and (modifier .. "-") or "", mouse == "RightButton" and "2" or "1"
    if Modified(button, prefix, "type", suffix) ~= "macro" then return "nothing" end
    local text = Modified(button, prefix, "macrotext", suffix) or ""
    -- The lines of the finder: one with that name near the player gets targeted ...
    local name = string.match(text, "/targetexact ([^\n]+)")
    if name then
        M.target.exists = false
        for _, mob in ipairs(M.near) do
            if string.lower(mob.name) == string.lower(name) then
                M.target.exists, M.target.name, M.target.dead = true, mob.name, mob.dead == true
            end
        end
        M.Fire("PLAYER_TARGET_CHANGED")
        return M.target.exists and "targeted" or "nobody"
    end
    -- ... and a bag slot is used: a lock picked, a box opened, another item used up.
    local bag, place = string.match(text, "/use %[nocombat%] (%d+) (%d+)")
    if bag then
        if M.inCombat then return "in combat" end
        bag, place = tonumber(bag), tonumber(place)
        local stack = M.bags[bag] and M.bags[bag][place]
        if not stack then return "empty slot" end
        if string.find(text, "/cast [nocombat] Pick Lock\n", 1, true) then
            if not stack.locked then return "not locked" end
            stack.locked = false
            M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 1804)
            return "unlocked"
        end
        if stack.locked then return "locked" end
        M.bags[bag][place] = nil
        M.Fire("BAG_UPDATE")
        return stack.lootable and "opened" or "used something else"
    end
    local itemID = tonumber(string.match(text, "/use item:(%d+)"))
    local slot = tonumber(string.match(text, "/use (%d+)%s*\n") or string.match(text, "/use (%d+)%s*$"))
    if not itemID or not slot then return "nothing" end
    if not M.weapons[slot] then return "no weapon" end
    -- The game asks before it replaces what is on the weapon. That it asks
    -- only about the same thing (a poison for a poison) is a guess.
    local list = IsPoison(itemID) and M.coats or M.stones
    if Coat(list, slot) and not string.find(text, "/click StaticPopup1Button1", 1, true) then
        M.popup = true
        return "asked"
    end
    if not TakeOne(itemID) then return "no item" end
    list[slot] = { item = itemID, expires = M.time + 1800, charges = list == M.coats and 60 or 0 }
    M.Fire("BAG_UPDATE_DELAYED")
    M.Fire("UNIT_INVENTORY_CHANGED", "player")
    return "applied"
end

---------------------------------------------------------------------------
-- Action slots and macros
---------------------------------------------------------------------------
-- M.actions[slot] = { "spell", spellID }, { "macro", macro name }, { "item", itemID }
-- or any other { kind, number }. M.cursor has the same shape, or is nil.
-- M.macros = list of { name, icon, body, perCharacter }; a macro's index is
-- its place in the list (the real client numbers character macros from 121).
Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }

function GetMacroIndexByName(name)
    for i = 1, #M.macros do
        if M.macros[i].name == name then return i end
    end
    return 0
end
local function MacroOf(indexOrName)
    if type(indexOrName) == "number" then return M.macros[indexOrName] end
    return M.macros[GetMacroIndexByName(indexOrName)]
end
function GetMacroBody(indexOrName)
    local macro = MacroOf(indexOrName)
    if not macro then return nil end
    -- A text the game read from its own file comes back with a line end after
    -- the last line (M.MacrosFromFile, a guess at what the owner saw).
    return macro.fromFile and (macro.body .. "\n") or macro.body
end
-- A logout and a login: the game reads the macros from its file again.
function M.MacrosFromFile()
    for i = 1, #M.macros do M.macros[i].fromFile = true end
end
function GetMacroInfo(indexOrName)
    local macro = MacroOf(indexOrName)
    if macro then return macro.name, macro.icon, macro.body end
end
function GetMacroSpell() return nil end
function GetNumMacros()
    local account, character = 0, 0
    for i = 1, #M.macros do
        if M.macros[i].perCharacter then character = character + 1 else account = account + 1 end
    end
    return account, character
end
function CreateMacro(name, icon, body, perCharacter)
    if M.inCombat then error("CreateMacro: not in combat") end
    assert(type(name) == "string" and #name > 0 and #name <= 16, "macro name must be 1..16 characters")
    assert(type(body) == "string" and #body <= 255, "macro body must be at most 255 characters")
    local account, character = GetNumMacros()
    if perCharacter then
        assert(character < Constants.MacroConsts.MAX_CHARACTER_MACROS, "no free character macro slot")
    else
        assert(account < Constants.MacroConsts.MAX_ACCOUNT_MACROS, "no free account macro slot")
    end
    table.insert(M.macros, { name = name, icon = icon, body = body, perCharacter = perCharacter and true or false })
    M.Fire("UPDATE_MACROS")
    return #M.macros
end
function EditMacro(indexOrName, name, icon, body)
    if M.inCombat then error("EditMacro: not in combat") end
    local macro = assert(MacroOf(indexOrName), "no such macro")
    assert(body == nil or (type(body) == "string" and #body <= 255), "macro body must be at most 255 characters")
    local old = macro.name
    macro.name, macro.icon, macro.body = name or macro.name, icon or macro.icon, body or macro.body
    if body then macro.fromFile = nil end
    -- The game keeps a renamed macro on its buttons, on the bars of every talent group.
    if macro.name ~= old and not M.renameDropsButtons then
        local function Follow(actions)
            for _, action in pairs(actions) do
                if action[1] == "macro" and action[2] == old then action[2] = macro.name end
            end
        end
        Follow(M.actions)
        for _, actions in pairs(M.groupActions) do Follow(actions) end
    end
    M.Fire("UPDATE_MACROS")
end

-- The other talent group of a dual spec: it has its own action bars.
function M.SwitchGroup(group)
    if group == M.talentGroup then return end
    M.groupActions[M.talentGroup] = M.actions
    M.actions = M.groupActions[group] or {}
    M.groupActions[group] = nil
    M.talentGroup = group
end
function PickupMacro(indexOrName)
    local macro = assert(MacroOf(indexOrName), "no such macro")
    M.cursor = { "macro", macro.name }
end

function GetActionInfo(slot)
    local action = M.actions[slot]
    if not action then return nil end
    if action[1] == "spell" then return "spell", action[2], "spell" end
    if action[1] == "macro" then return "macro", GetMacroIndexByName(action[2]), nil end
    return action[1], action[2], nil
end

-- The mouse cursor. Dropping it on a button swaps the two, as in the game;
-- the game allows none of this in combat.
function GetCursorInfo()
    if not M.cursor then return nil end
    return M.cursor[1], M.cursor[2]
end
function ClearCursor() M.cursor = nil end
function PlaceAction(slot)
    if M.inCombat then error("PlaceAction: not in combat") end
    assert(type(slot) == "number", "PlaceAction needs a slot")
    if M.refuseSlots[slot] then return end
    M.actions[slot], M.cursor = M.cursor, M.actions[slot]
    M.Fire("ACTIONBAR_SLOT_CHANGED", slot)
end
PickupAction = PlaceAction

---------------------------------------------------------------------------
-- Key bindings
---------------------------------------------------------------------------
-- M.bindings[key] = command. One key runs one command.
function GetBindingAction(key) return M.bindings[key] or "" end
function GetBindingKey(command)
    for key, bound in pairs(M.bindings) do
        if bound == command then return key end
    end
end
function GetBindingName(command) return command == "REPLY" and "Reply to whisper" or command end
function SetBinding(key, command)
    if M.inCombat then error("SetBinding: not in combat") end
    assert(type(key) == "string", "SetBinding needs a key")
    if M.refuseKeys[key] then return false end
    M.bindings[key] = command
    M.Fire("UPDATE_BINDINGS")
    return true
end
function GetCurrentBindingSet() return 2 end
function SaveBindings(set)
    assert(set == 1 or set == 2, "SaveBindings needs the binding set")
    M.savedBindings = M.savedBindings + 1
end
C_ActionBar = {
    GetActionText = function(slot)
        local action = M.actions[slot]
        return action and action[1] == "macro" and action[2] or nil
    end,
}
-- Pressing an action button ends up here in the game. Addons may listen with
-- hooksecurefunc, which runs their function after the game's own.
function hooksecurefunc(name, hook)
    local original = assert(_G[name], "hooksecurefunc: no global function " .. tostring(name))
    _G[name] = function(...)
        original(...)
        hook(...)
    end
end
function GetActionBarPage() return 1 end
function GetBonusBarOffset() return 0 end
function GetCursorPosition() return 400, 400 end
function GetPhysicalScreenSize() return M.screen[1], M.screen[2] end

-- An action button of the default bars holding `slot`.
function M.ActionButton(name, slot)
    local button = CreateFrame("Button", name, UIParent)
    button.action = slot
    return button
end

---------------------------------------------------------------------------
-- A fresh game
---------------------------------------------------------------------------
function M.Reset()
    for name in pairs(M.named or {}) do _G[name] = nil end
    M.named, M.frames, M.events, M.timers, M.printed = {}, {}, {}, {}, {}
    UseAction = function() end -- fresh, without the hooks of an addon loaded earlier
    M.time = 1000
    M.class, M.locale = "ROGUE", "enUS"
    M.inCombat, M.stealthed, M.ghostlyBuff, M.riposteProc = false, false, false, false
    M.combo, M.comboUnitPower = 0, nil
    M.miss = false                   -- true: strikes miss (the cast event comes, the combo points stay)
    M.group = nil                    -- nil (alone) / "party" / "raid"
    M.playerLevel = 60
    M.near = {}                      -- { name, dead } of everyone /targetexact can find
    M.plates = {}                    -- the nameplates on screen, see M.AddPlate
    -- Yards a spell or an item reaches, for "is it in reach" on a nameplate.
    M.reach = { ["Sinister Strike"] = 5, ["Blind"] = 10, ["Throw"] = 30 }
    M.itemReach = { [33069] = 15, [10645] = 20, [835] = 30, [18904] = 35 }
    M.itemSpells = {}
    M.barsRejectSecrets = false      -- true: a status bar takes no secret value
    M.rangeHidden = false            -- true: no "in reach" question is answered
    M.energy, M.maxEnergy = 100, 100
    M.target = {
        exists = true, attackable = true, dead = false, guid = "Creature-0-0-0-0-1-A",
        health = 1000, healthMax = 1000, classification = "normal", level = 60,
    }
    M.secret = {}                    -- combo / energy / health / guid / usable = true to hide it
                                     -- attackable / reaction / level / fighting: the same for a nameplate's unit
    M.evaluateRejectsSecrets = false -- curve:Evaluate refuses a secret argument
    M.known, M.cooldowns, M.gcd, M.usable = {}, {}, nil, {}
    M.cooldownFields = "full"        -- full / secretTimes / noFlags / hidden
    M.auras, M.auraMode = { player = {}, target = {} }, "shown"
    M.talents, M.talentsReadable = {}, true
    M.weapons = {}
    M.bags, M.items, M.coats, M.stones, M.popup, M.bagsHidden = {}, {}, {}, {}, false, false
    -- Fonts: files the game refuses, and a game that does not know the "SLUG" flag.
    M.badFonts, M.noSlug = {}, false
    -- The screen in pixels and the scale of the UI: one unit is 768 / height / scale pixels.
    M.screen, M.uiScale = { 1920, 1080 }, 1
    STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    EllesmereUI = nil -- another addon's table; a test that wants it sets it before Start
    M.actions, M.macros, M.cursor = {}, {}, nil
    M.talentGroup, M.groupActions = 1, {} -- the active talent group and the bars of the other one
    M.cvars = { AutoPushSpellToActionBar = "1" } -- the game's own settings, as strings
    M.cvarsLocked = false
    M.renameDropsButtons = false          -- true: a renamed macro is not followed by its buttons
    M.ranks = {}                     -- [spell name] = ID of the rank the character has
    M.refuseSlots, M.refuseKeys = {}, {} -- [slot] / [key] = true: the game ignores the change
    M.savedBindings = 0
    -- Near the game's defaults, with the three keys the owner had moved already.
    M.bindings = {
        Q = "MULTIACTIONBAR1BUTTON1", E = "MULTIACTIONBAR1BUTTON2", Z = "MULTIACTIONBAR1BUTTON10",
        R = "REPLY", V = "NAMEPLATES", F = "ASSISTTARGET",
    }
    for i, key in ipairs({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }) do
        M.bindings[key] = "ACTIONBUTTON" .. i
    end
    RogueHelperDB, RogueProbeDB = nil, nil
    SlashCmdList, UISpecialFrames = {}, {}
    C_CurveUtil = M.CurveUtil
    UIParent = CreateFrame("Frame", "UIParent")
    Minimap = CreateFrame("Frame", "Minimap", UIParent)
    Minimap._width = 140
    GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
end

-- Loads the addon's files in TOC order, the way the game does, and logs in.
-- Returns the addon's private table.
function M.LoadAddon()
    local ns = {}
    for i = 1, #ADDON_FILES do
        local chunk, problem = loadfile(ADDON_DIR .. ADDON_FILES[i])
        if not chunk then error(problem, 0) end
        chunk("RogueHelper", ns)
    end
    M.Fire("PLAYER_LOGIN")
    M.Fire("PLAYER_ENTERING_WORLD")
    M.Advance(1)
    return ns
end

M.Reset()

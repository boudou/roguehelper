-- Display: the movable "next ability" icon and the gold border on the action
-- buttons that cast it.
--
-- Every layer the Engine produces gets a chain of three nested frames. Each
-- frame of the chain takes one hidden value's result as its alpha, the game
-- multiplies them, and so exactly one layer is visible: the next ability.
-- This file never learns which one.

local _, ns = ...
local Engine, Tracker, Rotations = ns.Engine, ns.Tracker, ns.Rotations

local Display = {}
ns.Display = Display

local TICK = 0.1          -- seconds between refreshes
local BORDER_WIDTH = 3
local CHAIN_DEPTH = 3     -- combo points, energy, target health
local WHITE = { 1, 1, 1 }

local icon                -- the movable frame
local iconChains = {}     -- one per layer
local borderChains = {}   -- one per (action button, layer)
local buttons = {}        -- { button = frame, keys = { [spell key] = true } }
local rotation, layers, axes, state
local needBuild, needCompile, needScan = true, true, true
local compiledMaxEnergy
local poked = true

---------------------------------------------------------------------------
-- Frame chains
---------------------------------------------------------------------------
local function NewChain()
    local outer = CreateFrame("Frame")
    local middle = CreateFrame("Frame", nil, outer)
    middle:SetAllPoints(outer)
    local inner = CreateFrame("Frame", nil, middle)
    inner:SetAllPoints(outer)
    return { outer, middle, inner }
end

local function SetAlphas(chain, layer)
    for depth = 1, CHAIN_DEPTH do
        if depth <= #axes then
            chain[depth]:SetAlpha(layer.alphas[depth]) -- may be a hidden value: passed on untouched
        else
            chain[depth]:SetAlpha(1)
        end
    end
end

local function NewIconChain()
    local chain = NewChain()
    chain[1]:SetParent(icon)
    chain[1]:SetAllPoints(icon)
    -- Above the "drag me" placeholder.
    for depth = 1, CHAIN_DEPTH do chain[depth]:SetFrameLevel(icon:GetFrameLevel() + 1 + depth) end
    local inner = chain[3]
    chain.texture = inner:CreateTexture(nil, "ARTWORK")
    chain.texture:SetAllPoints(inner)
    chain.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    chain.label = inner:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    chain.label:SetPoint("BOTTOM", inner, "BOTTOM", 0, 3)
    return chain
end

-- The look of one layer of the icon (ns.Look): the edge is on the innermost
-- frame, so it shows and fades with that layer's picture.
local function DressChain(chain, look)
    ns.StyleEdge(chain[3], look, 2)
    ns.StyleText(chain.label, look, "GameFontNormalSmall", 13)
end

local function NewBorderChain()
    local chain = NewChain()
    local inner = chain[3]
    local function Edge(point1, point2, width, height)
        local edge = inner:CreateTexture(nil, "OVERLAY")
        edge:SetColorTexture(1, 0.82, 0.1, 1)
        edge:SetPoint(point1, inner, point1, 0, 0)
        edge:SetPoint(point2, inner, point2, 0, 0)
        if width then edge:SetWidth(width) end
        if height then edge:SetHeight(height) end
    end
    Edge("TOPLEFT", "TOPRIGHT", nil, BORDER_WIDTH)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, BORDER_WIDTH)
    Edge("TOPLEFT", "BOTTOMLEFT", BORDER_WIDTH, nil)
    Edge("TOPRIGHT", "BOTTOMRIGHT", BORDER_WIDTH, nil)
    return chain
end

---------------------------------------------------------------------------
-- The icon
---------------------------------------------------------------------------
local function ApplyIconSettings()
    local settings = ns.db.icon
    icon:SetSize(settings.size, settings.size)
    icon:ClearAllPoints()
    icon:SetPoint(settings.point, UIParent, settings.relPoint, settings.x, settings.y)
    icon:EnableMouse(not settings.locked)
    if settings.locked then icon.placeholder:Hide() else icon.placeholder:Show() end

    local look = ns.Look()
    for i = 1, #iconChains do DressChain(iconChains[i], look) end
    ns.StyleEdge(icon.placeholder, look, 2)
    ns.StyleText(icon.placeholder.text, look, "GameFontNormalSmall", 12)
    ns.StyleText(icon.clock, look, "GameFontHighlightSmall", 13)
    -- The clock takes the other addon's accent colour; the classic font object
    -- brings its own colour back.
    -- Always set: a font object given back does not surely bring its colour.
    local colour = look.accent or WHITE
    icon.clock:SetTextColor(colour[1], colour[2], colour[3])
end

local function CreateIcon()
    icon = CreateFrame("Frame", "RogueHelperIcon", UIParent)
    icon:SetFrameStrata("MEDIUM")
    icon:SetMovable(true)
    icon:SetClampedToScreen(true)
    icon:RegisterForDrag("LeftButton")
    icon:SetScript("OnDragStart", icon.StartMoving)
    icon:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        local settings = ns.db.icon
        settings.point, settings.relPoint, settings.x, settings.y = point, relPoint, x, y
    end)

    -- Shown while the icon is unlocked, so there is something to drag.
    local placeholder = CreateFrame("Frame", nil, icon)
    placeholder:SetAllPoints(icon)
    local fill = placeholder:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(placeholder)
    fill:SetColorTexture(0, 0, 0, 0.6)
    local text = placeholder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("CENTER")
    text:SetText("Rogue\nHelper\n(drag)")
    placeholder.text = text
    icon.placeholder = placeholder

    -- The fight clock, under the icon so that no layer covers it.
    icon.clock = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    icon.clock:SetPoint("TOP", icon, "BOTTOM", 0, -2)
end

---------------------------------------------------------------------------
-- Action buttons
---------------------------------------------------------------------------
-- { name prefix, how many }. Blizzard's bars, then the bars of common bar addons.
local BARS = {
    { "ActionButton", 12 }, { "MultiBarBottomLeftButton", 12 }, { "MultiBarBottomRightButton", 12 },
    { "MultiBarRightButton", 12 }, { "MultiBarLeftButton", 12 }, { "MultiBar5Button", 12 },
    { "MultiBar6Button", 12 }, { "MultiBar7Button", 12 },
    { "EABButton", 180 }, { "BT4Button", 180 }, { "DominosActionButton", 180 },
}

local function Trim(text)
    return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

-- Every spell of ours that a macro can cast: all /cast, /use and
-- /castsequence lines, so a macro that tries two abilities counts for both.
function ns.MacroSpells(body, keys)
    keys = keys or {}
    for line in string.gmatch(body, "[^\r\n]+") do
        local command, rest = string.match(line, "^%s*/(%a+)%s+(.+)$")
        command = command and string.lower(command)
        if command == "cast" or command == "use" or command == "castsequence" then
            for clause in string.gmatch(rest, "[^;]+") do
                clause = string.gsub(clause, "%b[]", "")      -- [conditions]
                clause = string.gsub(clause, "reset=%S+", "") -- /castsequence reset=...
                for name in string.gmatch(clause, "[^,]+") do
                    name = string.gsub(name, "%(.-%)", "")    -- (Rank 3)
                    name = Trim(string.gsub(name, "^%s*!", ""))
                    local key = ns.KeyOfName(name)
                    if key then keys[key] = true end
                end
            end
        end
    end
    return keys
end

-- The spells the action in a bar slot can cast, or nil.
local function KeysOfSlot(slot)
    -- Newer clients may only have the function inside C_ActionBar.
    local getInfo = GetActionInfo or (C_ActionBar and C_ActionBar.GetActionInfo)
    if not getInfo then return nil end
    local ok, kind, id, subType = pcall(getInfo, slot)
    if not ok or ns.IsSecret(kind) then return nil end
    if kind == "spell" then
        local key = ns.KeyOfSpellID(id)
        return key and { [key] = true } or nil
    elseif kind == "macro" then
        local keys = {}
        local getText = (C_ActionBar and C_ActionBar.GetActionText) or GetActionText
        local name = ns.Call(getText, slot)
        local body = name and ns.Call(GetMacroBody, name)
        if type(body) == "string" then ns.MacroSpells(body, keys) end
        -- The spell the macro would cast right now, as the game sees it.
        local spellID = id
        if ns.Plain(subType) ~= "spell" then spellID = ns.Call(GetMacroSpell, id) end
        local key = ns.KeyOfSpellID(spellID)
        if key then keys[key] = true end
        return next(keys) and keys or nil
    end
    return nil
end

local function SlotOf(button)
    local slot = ns.Plain(button.action)
    if type(slot) ~= "number" or slot == 0 then
        slot = button.GetAttribute and ns.Call(button.GetAttribute, button, "action")
    end
    if type(slot) == "number" and slot > 0 then return slot end
end

local function ScanButtons()
    for i = #buttons, 1, -1 do buttons[i] = nil end
    for b = 1, #BARS do
        local prefix, count = BARS[b][1], BARS[b][2]
        for i = 1, count do
            local button = _G[prefix .. i]
            if type(button) == "table" and button.GetFrameLevel then
                local slot = SlotOf(button)
                local keys = slot and KeysOfSlot(slot)
                if keys then buttons[#buttons + 1] = { button = button, keys = keys } end
            end
        end
    end
end

local function AttachBorder(chain, button)
    if chain.button ~= button then
        chain.button = button
        chain[1]:SetParent(button)
        chain[1]:ClearAllPoints()
        chain[1]:SetAllPoints(button)
        local level = button:GetFrameLevel() + 10
        for depth = 1, CHAIN_DEPTH do chain[depth]:SetFrameLevel(level + depth) end
    end
    chain[1]:Show()
end

-- One border per (button, layer) where the button casts the layer's spell.
local function AssignBorders()
    local used = 0
    if ns.db.highlight and layers then
        for i = 1, #layers do
            local layer = layers[i]
            if not layer.entry.wait then
                for b = 1, #buttons do
                    if buttons[b].keys[layer.entry.spell] then
                        used = used + 1
                        local chain = borderChains[used]
                        if not chain then
                            chain = NewBorderChain()
                            borderChains[used] = chain
                        end
                        AttachBorder(chain, buttons[b].button)
                        chain.layer = layer
                    end
                end
            end
        end
    end
    for i = used + 1, #borderChains do
        borderChains[i].layer = nil
        borderChains[i][1]:Hide()
    end
end

local function AssignIcons()
    local count = layers and #layers or 0
    for i = 1, count do
        local chain = iconChains[i]
        if not chain then
            chain = NewIconChain()
            DressChain(chain, ns.Look())
            iconChains[i] = chain
        end
        chain.layer = layers[i]
        chain.look = nil
        chain.texture:SetTexture(ns.SpellIcon(layers[i].entry.spell))
        chain[1]:Show()
    end
    for i = count + 1, #iconChains do
        iconChains[i].layer = nil
        iconChains[i][1]:Hide()
    end
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
local function Compile()
    if needBuild or not rotation then
        rotation = Rotations.Build()
        needBuild = false
    end
    state = Tracker.NewState()
    axes = Tracker.Axes(rotation.breaks)
    compiledMaxEnergy = Tracker.MaxEnergy()
    layers = Engine.Compile(rotation.entries, state, axes)
    needCompile = false
    AssignIcons()
    AssignBorders()
end

-- How the icon of a layer looks: greyed for "wait", blue when energy is short.
local function Look(chain)
    local entry = chain.layer.entry
    local look = "normal"
    if entry.wait then
        look = "wait"
    else
        local _, noPower = Tracker.Usable(entry.spell)
        if noPower then look = "energy" end
    end
    if look == chain.look then return end
    chain.look = look
    local texture = chain.texture
    if look == "wait" then
        texture:SetDesaturated(true)
        texture:SetVertexColor(0.6, 0.6, 0.6)
        chain.label:SetText("wait")
    elseif look == "energy" then
        texture:SetDesaturated(false)
        texture:SetVertexColor(0.45, 0.45, 1)
        chain.label:SetText("")
    else
        texture:SetDesaturated(false)
        texture:SetVertexColor(1, 1, 1)
        chain.label:SetText("")
    end
end

local function HideLayers()
    for i = 1, #iconChains do iconChains[i][1]:Hide() end
    for i = 1, #borderChains do borderChains[i][1]:Hide() end
end

local function Refresh()
    local db = ns.db
    local unlocked = not db.icon.locked
    -- Before anything else: this notices a kill, and a dead target ends the refresh below.
    Tracker.Watch()
    local active = db.enabled and Tracker.TargetValid()
    if active and db.icon.combatOnly then
        active = Tracker.InCombat() or Tracker.Stealthed()
    end
    if not active then
        HideLayers()
        if unlocked and db.enabled and db.icon.shown then icon:Show() else icon:Hide() end
        icon.clock:SetText("")
        Display.active = false
        return
    end

    Tracker.Update()
    if needScan then
        ScanButtons()
        needScan = false
        needCompile = true
    end
    if needBuild or needCompile or not layers or Tracker.Changed(state)
        or Tracker.MaxEnergy() ~= compiledMaxEnergy then
        Compile()
    elseif not Display.active then
        -- Coming back from hidden: the chains were hidden, show them again.
        AssignIcons()
        AssignBorders()
    end
    Display.active = true

    Engine.Read(layers, axes)
    for a = 1, #axes do
        if axes[a].failed then
            Tracker.Disable(axes[a].name)
            needCompile = true
        end
    end

    if db.icon.shown then
        icon:Show()
        icon.clock:SetText(db.icon.clock and Display.Clock() or "")
        for i = 1, #layers do
            local chain = iconChains[i]
            SetAlphas(chain, chain.layer)
            Look(chain)
        end
    else
        icon:Hide()
    end
    for i = 1, #borderChains do
        local chain = borderChains[i]
        if chain.layer then SetAlphas(chain, chain.layer) end
    end
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------
-- Applies the icon settings and works everything out again.
function Display.Update()
    if not icon then return end
    ApplyIconSettings()
    needBuild, poked = true, true
end

function Display.ResetPosition()
    local settings = ns.db.icon
    settings.point, settings.relPoint, settings.x, settings.y = "CENTER", "CENTER", ns.MIDDLE.icon[1], ns.MIDDLE.icon[2]
    Display.Update()
end

-- The fight clock in words. Before the first attack: how long this kind of
-- target is expected to live. After it: the seconds fought and that number.
-- Both are the addon's own numbers; the game hides the target's health.
function Display.Clock()
    local values = rotation and rotation.values
    local length = Tracker.FightLength(values and values.fightSeconds)
    local expected = math.floor(length + 0.5)
    local age = Tracker.FightAge()
    if not age then return "~" .. expected .. "s" end
    return math.floor(age) .. " / " .. expected .. "s"
end

-- Lines about how long targets live: the one in use now, then (unless
-- `short`) everything learned so far.
function Display.Fights(short)
    local lines = {}
    local values = rotation and rotation.values
    local length, name, base, count = Tracker.FightLength(values and values.fightSeconds)
    local source = (count == nil and "your setting")
        or (count == 0 and "a guess, no kill counted yet")
        or ("learned from " .. count .. " kill(s)")
    local text = "fight length for " .. name .. ": " .. math.floor(base + 0.5) .. " seconds (" .. source .. ")"
    if length > base then
        text = text .. ", raised to " .. math.floor(length + 0.5) .. " because this target has lived longer"
    end
    lines[1] = text
    if short then return lines end
    local names = {}
    local learned = type(ns.db.fights) == "table" and ns.db.fights or {}
    for name, record in pairs(learned) do
        -- Only what Tracker.lua wrote: the saved file can be edited by hand.
        if type(name) == "string" and type(record) == "table" and type(record.seconds) == "number" then
            names[#names + 1] = name
        end
    end
    table.sort(names)
    for i = 1, #names do
        local record = learned[names[i]]
        lines[#lines + 1] = names[i] .. ": " .. math.floor(record.seconds + 0.5) .. " seconds, "
            .. tostring(record.count) .. " kill(s)"
    end
    if #names == 0 then lines[#lines + 1] = "nothing learned yet: kill something with a target selected." end
    return lines
end

-- Lines for /rh status.
function Display.Status()
    local lines = {}
    local function add(text) lines[#lines + 1] = text end
    add("version " .. ns.VERSION .. ", " .. (ns.db.enabled and "enabled" or "disabled"))
    add("talents: " .. (ns.Talents.Summary() or "could not be read"))
    if rotation then
        add("build: " .. rotation.title .. " - builder " .. ns.SpellName(rotation.builder)
            .. ", opener " .. (rotation.opener and ns.SpellName(rotation.opener) or "none"))
    end
    add("combo points: " .. Tracker.comboMethod)
    for _, name in ipairs({ "cp", "energy", "hp" }) do
        if Tracker.disabled[name] then add("could not read '" .. name .. "': left out of the rotation for now") end
    end
    add("buffs and debuffs from: " .. Tracker.auraSource)
    if Tracker.misses > 0 then
        add("casts taken for a miss (no change in combo points): " .. Tracker.misses
            .. ", the last one " .. (ns.SpellName(Tracker.lastMiss) or Tracker.lastMiss))
    end
    for _, line in ipairs(Display.Fights(true)) do add(line) end
    add(ns.LookLine())
    add("game curves: " .. Engine.curveCheck)
    add("layers: " .. (layers and #layers or 0) .. ", action buttons matched: " .. #buttons)
    if ns.Layout and ns.Layout.PushStatus then add(ns.Layout.PushStatus()) end
    if ns.Aggro then add(ns.Aggro.Status()) end
    if ns.Finder then add(ns.Finder.Status()) end
    if Display.lastError then add("last display error: " .. Display.lastError) end
    if Tracker.lastError then add("last tracker error: " .. Tracker.lastError) end
    return lines
end

ns.On("START", function()
    CreateIcon()
    ApplyIconSettings()
    Engine.CheckCurves()

    local function Rebuild() needBuild, poked = true, true end
    ns.On("TALENTS", Rebuild)
    ns.On("FIGHT", Rebuild) -- the health thresholds depend on how long this target should live
    ns.On("WEAPONS", Rebuild)
    ns.On("SETTINGS", function()
        ApplyIconSettings()
        Rebuild()
    end)
    ns.On("SPELLS", function()
        needScan = true
        Rebuild()
    end)
    ns.On("POKE", function(recompile)
        if recompile then needCompile = true end
        poked = true
    end)

    local function Rescan()
        ns.Soon("scan", 0.2, function() needScan, poked = true, true end)
    end
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED",
        "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "UPDATE_STEALTH", "UPDATE_MACROS",
    }) do
        ns.OnEvent(event, Rescan)
    end
    ns.OnEvent("UPDATE_MACROS", function() ns.Fire("MACROS") end)

    local driver = CreateFrame("Frame")
    local waited = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if not poked and waited < TICK then return end
        waited, poked = 0, false
        local ok, problem = pcall(Refresh)
        if not ok then
            HideLayers()
            needCompile = true
            problem = tostring(problem)
            if Display.lastError ~= problem then
                Display.lastError = problem
                ns.Say("display error (also in /rh status): " .. problem)
            end
        end
    end)
end)

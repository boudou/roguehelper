-- Options: the settings window (/rh), the minimap button and the entry in the
-- game's addon menu. Seven tabs: Rotation, Display, Macros, Bars and keys, Poisons, Aggro,
-- Finder.

local _, ns = ...
local Rotations, Macros, Display, Layout = ns.Rotations, ns.Macros, ns.Display, ns.Layout
local Poisons = ns.Poisons
local Aggro = ns.Aggro
local Finder = ns.Finder

local Options = {}
ns.Options = Options

local WIDTH, HEIGHT = 700, 648
local LEFT, TOP = 20, -66       -- where a tab's content starts
local ROW_HEIGHT = 26
local MINIMAP_ICON = "Interface\\Icons\\Ability_Rogue_Eviscerate"

local frame
local panels = {}   -- [tab key] = { frame, refresh }
local tabOrder = { "rotation", "display", "macros" }
local tabTitles = {
    rotation = "Rotation", display = "Display", macros = "Macros", layout = "Bars and keys", poisons = "Poisons",
    aggro = "Aggro", finder = "Finder",
}
-- Layout.lua, Poisons.lua, Aggro.lua and Finder.lua are newer files: after a /reload without
-- a game restart they are not loaded yet, and the window must still open.
if Layout then tabOrder[#tabOrder + 1] = "layout" end
if Poisons then tabOrder[#tabOrder + 1] = "poisons" end
if Aggro then tabOrder[#tabOrder + 1] = "aggro" end
if Finder then tabOrder[#tabOrder + 1] = "finder" end
local tabButtons = {}
local currentTab = "rotation"

---------------------------------------------------------------------------
-- The look of the window: its texts, buttons and check boxes
---------------------------------------------------------------------------
-- In the classic look the window is the game's own (its panel, its red
-- buttons, its fonts) and nothing here touches it. In another look the
-- pictures that the game's templates drew are made invisible (alpha 0, so the
-- classic look can have them back) and flat ones of the addon lie in their
-- place. The window and all its widgets are plain frames: this may run in
-- combat.
local PANEL = { 0.05, 0.05, 0.06, 0.97 }    -- the window
local BAR = { 0.10, 0.10, 0.12, 1 }         -- the strip behind the title
local FILL = { 0.15, 0.15, 0.17, 1 }        -- a button
local FILL_ON = { 0.25, 0.25, 0.28, 1 }     -- the tab that is open
local RIM = { 0.34, 0.34, 0.37, 1 }         -- the line around a button
local GLOW = { 1, 1, 1, 0.08 }              -- over a button under the mouse
local TEXT = { 0.92, 0.92, 0.92 }
local FAINT = { 0.5, 0.5, 0.5 }
local GOLD = { 1, 0.82, 0 }                 -- the accent of the modern look
-- The game's sizes of the fonts the window uses; every other one is small.
local SIZES = { GameFontNormalLarge = 16, GameFontNormal = 12, GameFontHighlight = 12, GameFontDisable = 12 }

local skin              -- { look, accent } of the look in use; nil in the classic look
local dressed = false   -- the window has another look than classic now
local labels, buttons, checks = {}, {}, {}  -- every text, button and check box of the window
local fonts             -- the font objects of the buttons' texts, made once

local function Colour(texture, colour)
    texture:SetColorTexture(colour[1], colour[2], colour[3], colour[4] or 1)
    texture:Show()
end

-- The pictures a template gave a widget, each with the alpha it had. Asked
-- once, before the addon adds its own. `keep` names pictures to leave alone.
local function Theirs(widget, keep)
    if widget.rhTheirs then return end
    local list = {}
    for _, region in ipairs({ widget:GetRegions() }) do
        if region:GetObjectType() == "Texture" and not (keep and keep[region]) then
            list[#list + 1] = { region, region:GetAlpha() }
        end
    end
    widget.rhTheirs = list
end

local function ShowTheirs(widget, shown)
    for _, entry in ipairs(widget.rhTheirs or {}) do
        entry[1]:SetAlpha(shown and entry[2] or 0)
    end
end

-- A flat plate under a widget: a rim and, one screen pixel inside it, the
-- fill. With a size it is a square in the middle (a check box, the close
-- button), else it covers the widget.
local function Plate(widget, size)
    local plate = widget.rhPlate
    if not plate then
        plate = {
            rim = widget:CreateTexture(nil, "BACKGROUND", nil, 0),
            fill = widget:CreateTexture(nil, "BACKGROUND", nil, 1),
            glow = widget:CreateTexture(nil, "HIGHLIGHT"),  -- that layer shows under the mouse only
        }
        widget.rhPlate = plate
    end
    local pixel = ns.Pixel(widget)
    for _, part in pairs(plate) do part:ClearAllPoints() end
    if size then
        plate.rim:SetSize(size, size)
        plate.rim:SetPoint("CENTER", widget, "CENTER", 0, 0)
        plate.fill:SetSize(size - 2 * pixel, size - 2 * pixel)
        plate.fill:SetPoint("CENTER", widget, "CENTER", 0, 0)
        plate.glow:SetSize(size, size)
        plate.glow:SetPoint("CENTER", widget, "CENTER", 0, 0)
    else
        plate.rim:SetAllPoints(widget)
        plate.fill:SetPoint("TOPLEFT", widget, "TOPLEFT", pixel, -pixel)
        plate.fill:SetPoint("BOTTOMRIGHT", widget, "BOTTOMRIGHT", -pixel, pixel)
        plate.glow:SetAllPoints(widget)
    end
    Colour(plate.rim, RIM)
    Colour(plate.fill, FILL)
    Colour(plate.glow, GLOW)
    return plate
end

local function HidePlate(widget)
    for _, part in pairs(widget.rhPlate) do part:Hide() end
end

-- A text of the window: the look's font at the game's size for that text, in
-- the colour its game font has (gold becomes the look's accent).
local function DressLabel(entry)
    local text, template = entry[1], entry[2]
    -- A font object brings its own alignment: keep the one the text has.
    local across, down = text:GetJustifyH(), text:GetJustifyV()
    if skin then
        ns.StyleText(text, skin.look, template, SIZES[template] or 10, true)
        local colour = string.find(template, "Disable", 1, true) and FAINT
            or string.find(template, "Normal", 1, true) and skin.accent or TEXT
        text:SetTextColor(colour[1], colour[2], colour[3])
    else
        text:SetFontObject(_G[template] or template)
    end
    if across then text:SetJustifyH(across) end
    if down then text:SetJustifyV(down) end
end

-- A button takes the font object of its state again whenever that state
-- changes (the mouse comes over it, it is switched off), so a font set on its
-- text would not last. The looks have three font objects of their own.
local function ButtonFonts()
    if not fonts then
        fonts = {
            plain = CreateFont("RogueHelperFontPlain"),
            on = CreateFont("RogueHelperFontOn"),
            off = CreateFont("RogueHelperFontOff"),
        }
    end
    local colours = { plain = TEXT, on = skin.accent, off = FAINT }
    local templates = { plain = "GameFontHighlight", on = "GameFontNormal", off = "GameFontDisable" }
    for key, font in pairs(fonts) do
        ns.StyleText(font, skin.look, templates[key], 12, true)
        font:SetTextColor(colours[key][1], colours[key][2], colours[key][3])
    end
end

local function DressButton(button)
    if not skin then
        if not button.rhPlate then return end
        ShowTheirs(button, true)
        HidePlate(button)
        local was = button.rhFonts
        local normal, highlight, disabled = was.normal or _G.GameFontNormal,
            was.highlight or _G.GameFontHighlight, was.disabled or _G.GameFontDisable
        if normal then button:SetNormalFontObject(normal) end
        if highlight then button:SetHighlightFontObject(highlight) end
        if disabled then button:SetDisabledFontObject(disabled) end
        return
    end
    if not button.rhPlate then
        Theirs(button)
        button.rhFonts = {
            normal = button:GetNormalFontObject(), highlight = button:GetHighlightFontObject(),
            disabled = button:GetDisabledFontObject(),
        }
    end
    ShowTheirs(button, false)
    Plate(button)
    button:SetNormalFontObject(fonts.plain)
    button:SetHighlightFontObject(fonts.on)
    button:SetDisabledFontObject(fonts.off)
end

-- A check box: a flat square, and the game's own tick in the look's accent.
local function DressCheck(check)
    local tick = check:GetCheckedTexture()
    if not skin then
        if not check.rhPlate then return end
        ShowTheirs(check, true)
        HidePlate(check)
        if tick then
            tick:SetDesaturated(false)
            tick:SetVertexColor(1, 1, 1)
        end
        return
    end
    if not check.rhPlate then
        local keep, off = {}, check:GetDisabledCheckedTexture()
        if tick then keep[tick] = true end
        if off then keep[off] = true end
        Theirs(check, keep)
    end
    ShowTheirs(check, false)
    Plate(check, 16)
    if tick then
        tick:SetDesaturated(true)
        tick:SetVertexColor(skin.accent[1], skin.accent[2], skin.accent[3])
    end
end

-- A widget made while another look than classic is on gets it at once. A
-- fault in the look must not stop the window from being drawn.
local function DressNew(how, widget)
    if skin then pcall(how, widget) end
end

---------------------------------------------------------------------------
-- Small widgets
---------------------------------------------------------------------------
local function Label(parent, font, text)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    if text then label:SetText(text) end
    labels[#labels + 1] = { label, font or "GameFontHighlight" }
    DressNew(DressLabel, labels[#labels])
    return label
end

local function Button(parent, text, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    buttons[#buttons + 1] = button
    DressNew(DressButton, button)
    return button
end

local function Check(parent, onClick)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetScript("OnClick", function(self)
        onClick(self:GetChecked() and true or false)
    end)
    checks[#checks + 1] = check
    DressNew(DressCheck, check)
    return check
end

local function Tip(widget, title, text)
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title)
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- [-] 4 points [+]
local function Stepper(parent)
    local stepper = CreateFrame("Frame", nil, parent)
    stepper:SetSize(150, 22)
    stepper.minus = Button(stepper, "-", 22, function() stepper:Step(-1) end)
    stepper.minus:SetPoint("LEFT", stepper, "LEFT", 0, 0)
    stepper.value = Label(stepper, "GameFontHighlight")
    stepper.value:SetPoint("LEFT", stepper.minus, "RIGHT", 4, 0)
    stepper.value:SetWidth(34)
    stepper.value:SetJustifyH("CENTER")
    stepper.value:SetJustifyV("MIDDLE")
    stepper.plus = Button(stepper, "+", 22, function() stepper:Step(1) end)
    stepper.plus:SetPoint("LEFT", stepper.value, "RIGHT", 4, 0)
    stepper.suffix = Label(stepper, "GameFontHighlightSmall")
    stepper.suffix:SetPoint("LEFT", stepper.plus, "RIGHT", 5, 0)
    stepper.suffix:SetJustifyV("MIDDLE")

    function stepper:Step(direction)
        local value = self.current + direction * self.step
        if value < self.min then value = self.min end
        if value > self.max then value = self.max end
        if value ~= self.current then self.onChange(value) end
    end

    function stepper:Set(value, min, max, step, suffix, onChange)
        self.current, self.min, self.max, self.step, self.onChange = value, min, max, step, onChange
        self.value:SetText(tostring(value))
        self.suffix:SetText(suffix or "")
    end
    return stepper
end

-- A check box with its text; returns the check box.
local function CheckLine(parent, x, y, text, onClick)
    local check = Check(parent, onClick)
    check:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local label = Label(parent, "GameFontHighlight", text)
    label:SetPoint("LEFT", check, "RIGHT", 4, 0)
    return check
end

---------------------------------------------------------------------------
-- Rotation tab
---------------------------------------------------------------------------
-- The colour of a setting that every build shares.
local SHARED_COLOR = "|cff8fc8ff"

local function CreateRotationPanel(panel)
    local header = Label(panel, "GameFontNormal")
    header:SetPoint("TOPLEFT", LEFT, TOP)

    local hint = Label(panel, "GameFontDisableSmall",
        "White lines belong to the build shown above. " .. SHARED_COLOR .. "Blue lines|r are the same on every build.")
    hint:SetPoint("TOPLEFT", LEFT, TOP - 18)

    local rows = {}
    local function NewRow(i)
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(330, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", LEFT, TOP - 40 - (i - 1) * ROW_HEIGHT)
        row.check = Check(row, function(on) Rotations.Set(row.def.key, on) end)
        row.check:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.label = Label(row, "GameFontHighlight")
        row.label:SetJustifyV("MIDDLE")
        row.stepper = Stepper(row)
        row.stepper:SetPoint("LEFT", row, "LEFT", 178, 0)
        row.choice = Button(row, "", 160, function()
            local def = row.def
            local nextIndex = (row.choiceIndex % #def.choices) + 1
            Rotations.Set(def.key, def.choices[nextIndex].value)
        end)
        row.choice:SetPoint("LEFT", row, "LEFT", 168, 0)
        rows[i] = row
        return row
    end

    local function FillRow(row, def, rotation)
        local values = rotation.values
        row.def = def
        row.label:SetText(def.shared and (SHARED_COLOR .. def.label .. "|r") or def.label)
        row.label:ClearAllPoints()
        row.check:Hide()
        row.stepper:Hide()
        row.choice:Hide()
        if def.kind == "choice" then
            row.label:SetPoint("LEFT", row, "LEFT", 4, 0)
            row.choiceIndex = 1
            for i = 1, #def.choices do
                if def.choices[i].value == values[def.key] then row.choiceIndex = i end
            end
            row.choice:SetText(def.choices[row.choiceIndex].text)
            row.choice:Show()
        elseif def.kind == "toggle" then
            row.label:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
            row.check:SetChecked(values[def.key])
            row.check:Show()
            local number = def.number
            if number then
                row.stepper:Set(values[number.key], number.min, number.max, number.step, number.suffix,
                    function(value) Rotations.Set(number.key, value) end)
                row.stepper:Show()
            end
        else
            row.label:SetPoint("LEFT", row, "LEFT", 4, 0)
            row.stepper:Set(values[def.key], def.min, def.max, def.step, def.suffix,
                function(value) Rotations.Set(def.key, value) end)
            row.stepper:Show()
        end
        row:Show()
    end

    local priorityTitle = Label(panel, "GameFontNormal", "Priority - the first line that applies is shown")
    priorityTitle:SetPoint("TOPLEFT", 370, TOP)
    local priority = Label(panel, "GameFontHighlightSmall")
    priority:SetPoint("TOPLEFT", 370, TOP - 22)
    priority:SetWidth(WIDTH - 370 - 24)
    priority:SetSpacing(3)

    local reset = Button(panel, "Defaults for this build", 170, function() Rotations.ResetBuild() end)
    reset:SetPoint("BOTTOMLEFT", LEFT, 16)
    Tip(reset, "Defaults for this build", "The white lines go back to what the addon proposes for these talents. "
        .. "Your other builds and the blue lines stay.")
    local resetShared = Button(panel, "Shared defaults", 130, function() Rotations.ResetShared() end)
    resetShared:SetPoint("LEFT", reset, "RIGHT", 8, 0)
    Tip(resetShared, "Shared defaults", "The blue lines go back to their defaults, on every build.")

    return function()
        local rotation = Rotations.Build()
        header:SetText("Talents " .. (ns.Talents.Summary() or "could not be read")
            .. "   -   build: |cffffffff" .. rotation.title .. "|r")
        for i = 1, #rotation.rows do
            FillRow(rows[i] or NewRow(i), rotation.rows[i], rotation)
        end
        for i = #rotation.rows + 1, #rows do rows[i]:Hide() end
        priority:SetText(table.concat(Rotations.Describe(rotation), "\n"))
    end
end

---------------------------------------------------------------------------
-- Display tab
---------------------------------------------------------------------------
local function CreateDisplayPanel(panel)
    local db = ns.db
    local function Changed() ns.Fire("SETTINGS") end

    local y = TOP
    local function Line(text, get, set)
        local check = CheckLine(panel, LEFT, y, text, function(on)
            set(on)
            Changed()
        end)
        check.get = get
        y = y - ROW_HEIGHT
        return check
    end

    local checks = {
        Line("Rogue Helper enabled", function() return db.enabled end, function(on) db.enabled = on end),
        Line("Show the next-ability icon", function() return db.icon.shown end, function(on) db.icon.shown = on end),
        Line("Lock the icon (untick to drag it)", function() return db.icon.locked end, function(on) db.icon.locked = on end),
        Line("Only in combat or stealth", function() return db.icon.combatOnly end, function(on) db.icon.combatOnly = on end),
        Line("Fight clock under the icon: seconds fought / seconds expected", function() return db.icon.clock end, function(on) db.icon.clock = on end),
        Line("Gold border on the action button of the next ability", function() return db.highlight end, function(on) db.highlight = on end),
        Line("Minimap button", function() return db.minimap.shown end, function(on) db.minimap.shown = on end),
    }

    local sizeLabel = Label(panel, "GameFontHighlight", "Icon size")
    sizeLabel:SetPoint("TOPLEFT", LEFT + 4, y - 6)
    local size = Stepper(panel)
    size:SetPoint("LEFT", sizeLabel, "RIGHT", 16, 0)
    y = y - ROW_HEIGHT - 6

    -- How the icon and the weapon buttons are drawn: one of ns.LOOKS.
    local lookLabel = Label(panel, "GameFontHighlight", "Look")
    lookLabel:SetPoint("TOPLEFT", LEFT + 4, y - 6)
    local looks = {}
    local x = LEFT + 60
    for _, choice in ipairs(ns.LOOKS) do
        local check = Check(panel, function()
            db.look = choice.key
            Changed()
        end)
        check:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
        check.text = Label(panel, "GameFontHighlight", choice.label)
        check.text:SetPoint("LEFT", check, "RIGHT", 4, 0)
        check.choice = choice
        looks[#looks + 1] = check
        x = x + (choice.key == "ellesmere" and 0 or 120)
    end
    Tip(looks[1], "Classic", "The game's own fonts, no edge around the pictures, and this window as the game draws it.")
    Tip(looks[2], "Modern", "A thin dark edge around the icon and the weapon buttons, text with an outline, and this window flat and dark.")
    Tip(looks[3], "Like EllesmereUI", "The modern look with the font and the accent colour chosen in the EllesmereUI addon. Without that addon it is the modern look.")
    y = y - ROW_HEIGHT - 12

    local resetPosition = Button(panel, "Icon back to the middle", 180, function() Display.ResetPosition() end)
    resetPosition:SetPoint("TOPLEFT", LEFT, y)
    local resetAll = Button(panel, "Reset all settings", 150, function()
        ns.ResetSettings()
        ns.Say("all settings are back to their defaults.")
    end)
    resetAll:SetPoint("LEFT", resetPosition, "RIGHT", 10, 0)
    y = y - 40

    local statusTitle = Label(panel, "GameFontNormal", "Status (what the game lets the addon read)")
    statusTitle:SetPoint("TOPLEFT", LEFT, y)
    local status = Label(panel, "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", LEFT, y - 20)
    status:SetWidth(WIDTH - 2 * LEFT)
    status:SetSpacing(3)

    return function()
        db = ns.db
        for i = 1, #checks do checks[i]:SetChecked(checks[i].get()) end
        size:Set(db.icon.size, 24, 128, 4, "pixels", function(value)
            db.icon.size = value
            Changed()
        end)
        for i = 1, #looks do
            local choice = looks[i].choice
            looks[i]:SetChecked((db.look or "classic") == choice.key)
            local missing = choice.key == "ellesmere" and not ns.Ellesmere()
            looks[i].text:SetText(choice.label .. (missing and " |cff999999(not loaded: as Modern)|r" or ""))
        end
        status:SetText(table.concat(Display.Status(), "\n"))
    end
end

---------------------------------------------------------------------------
-- Aggro tab
---------------------------------------------------------------------------
local function CreateAggroPanel(panel)
    local function Changed() ns.Fire("SETTINGS") end

    local intro = Label(panel, "GameFontHighlightSmall",
        "A small bar with a number on the nameplates of enemies. Before a mob fights, the number is the distance "
        .. "in yards at which it notices you: green while you are surely farther away, yellow when you are close "
        .. "or it cannot be told, red when you are inside. In a group the bar fills with your threat once the mob "
        .. "fights; at 100% it turns to you. The game tells an addon neither the distance at which a mob notices "
        .. "nor how far away it is: the first is the game's old rule (20 yards at your level, one more or less "
        .. "for each level), the second is known only in steps. In stealth the number is the much shorter "
        .. "distance at which a mob that looks your way notices you.")
    intro:SetPoint("TOPLEFT", LEFT, TOP)
    intro:SetWidth(WIDTH - 2 * LEFT)
    intro:SetSpacing(2)

    local y = TOP - 98
    local checks = {}
    local function Line(text, key)
        local check = CheckLine(panel, LEFT, y, text, function(on)
            ns.db.aggro[key] = on
            Changed()
        end)
        check.key = key
        checks[#checks + 1] = check
        y = y - ROW_HEIGHT
    end
    Line("Show the gauge on enemy nameplates", "enabled")
    Line("Before the pull: the distance at which the mob notices you", "pull")
    Line("In stealth too: the distance at which a mob that looks your way notices you", "stealth")
    Line("In a group: your threat on a mob that fights", "threat")
    Line("Show the number (yards, or percent of threat)", "number")

    local sideLabel = Label(panel, "GameFontHighlight", "Place")
    sideLabel:SetPoint("TOPLEFT", LEFT + 4, y - 6)
    local sides = {}
    for i, choice in ipairs(Aggro.SIDES) do
        local check = Check(panel, function()
            ns.db.aggro.side = choice.key
            Changed()
        end)
        check:SetPoint("TOPLEFT", panel, "TOPLEFT", LEFT + 60 + (i - 1) * 220, y)
        local label = Label(panel, "GameFontHighlight", choice.label)
        label:SetPoint("LEFT", check, "RIGHT", 4, 0)
        check.choice = choice
        sides[#sides + 1] = check
    end
    y = y - ROW_HEIGHT - 6

    local yardsLabel = Label(panel, "GameFontHighlight", "Mobs notice me")
    yardsLabel:SetPoint("TOPLEFT", LEFT + 4, y - 6)
    local yards = Stepper(panel)
    yards:SetPoint("LEFT", yardsLabel, "RIGHT", 16, 0)
    Tip(yards, "A correction", "Add yards when mobs notice you from farther away than the number says, take "
        .. "yards off when you can walk closer. It moves every number by that much.")
    y = y - ROW_HEIGHT - 6

    local stealthLabel = Label(panel, "GameFontHighlight", "In stealth they notice me")
    stealthLabel:SetPoint("TOPLEFT", LEFT + 4, y - 6)
    local stealthYards = Stepper(panel)
    stealthYards:SetPoint("LEFT", stealthLabel, "RIGHT", 16, 0)
    Tip(stealthYards, "A correction for stealth", "The same for the number shown in stealth: add yards when a "
        .. "mob in front of you sees you from farther away than the number says, take yards off when you can "
        .. "walk closer.")
    y = y - ROW_HEIGHT - 14

    local status = Label(panel, "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", LEFT, y)
    status:SetWidth(WIDTH - 2 * LEFT)

    local function Refresh()
        local db = ns.db.aggro
        for i = 1, #checks do checks[i]:SetChecked(db[checks[i].key] and true or false) end
        for i = 1, #sides do sides[i]:SetChecked((db.side == "left" and "left" or "right") == sides[i].choice.key) end
        yards:Set(db.yards, -10, 10, 1, "yards sooner or later (0: the game's old rule)", function(value)
            ns.db.aggro.yards = value
            Changed()
            Refresh()
        end)
        stealthYards:Set(db.stealthYards, -5, 5, 1, "yards sooner or later (0: the game's old rule)", function(value)
            ns.db.aggro.stealthYards = value
            Changed()
            Refresh()
        end)
        status:SetText(Aggro.Status() .. "\nWorks with the game's own nameplates and with MF Nameplates. "
            .. "Also: /rh aggro on, /rh aggro off.")
    end
    return Refresh
end

---------------------------------------------------------------------------
-- Finder tab
---------------------------------------------------------------------------
-- A field to type in, made of plain parts so that it looks the same in every look.
local function Field(parent, width, onEnter)
    local field = CreateFrame("EditBox", nil, parent)
    field:SetSize(width, 22)
    field:SetAutoFocus(false)
    field:SetFontObject("GameFontHighlight")
    field:SetTextInsets(6, 6, 0, 0)
    field:SetMaxLetters(60)
    local rim = field:CreateTexture(nil, "BACKGROUND")
    rim:SetAllPoints(field)
    rim:SetColorTexture(0.45, 0.45, 0.45, 1)
    local fill = field:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", field, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.05, 0.05, 0.05, 1)
    field:SetScript("OnEnterPressed", onEnter)
    field:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return field
end

local function CreateFinderPanel(panel)
    local function Changed() ns.Fire("SETTINGS") end

    local intro = Label(panel, "GameFontHighlightSmall",
        "A small window with a line for each thing you look for. Click a target's line: it is targeted if it is "
        .. "near, and the line says so. The line turns green by itself when its nameplate comes on screen. Boxes "
        .. "and other things to open come up when they are in your bags: one click picks the lock, the next opens "
        .. "it. Right click takes a line away. The window is gone while it has nothing to show; drag it by its title.")
    intro:SetPoint("TOPLEFT", LEFT, TOP)
    intro:SetWidth(WIDTH - 2 * LEFT)
    intro:SetSpacing(2)

    local y = TOP - 62
    local ticks = {}
    for _, line in ipairs({
        { "Show the finder window", "shown" },
        { "Targets from the list below", "names" },
        { "Boxes in my bags (to unlock, to open)", "boxes" },
        { "A click also puts the star mark over the target", "mark" },
        { "Lock the window in its place", "locked" },
    }) do
        local check = CheckLine(panel, LEFT, y, line[1], function(on)
            ns.db.finder[line[2]] = on
            Changed()
        end)
        check.key = line[2]
        ticks[#ticks + 1] = check
        y = y - ROW_HEIGHT
    end

    local sizeLabel = Label(panel, "GameFontHighlight", "Height of a line")
    sizeLabel:SetPoint("TOPLEFT", LEFT + 4, y - 6)
    local size = Stepper(panel)
    size:SetPoint("LEFT", sizeLabel, "RIGHT", 16, 0)
    local middle = Button(panel, "Back to the middle", 150, function() Finder.ResetPosition() end)
    middle:SetPoint("TOPLEFT", LEFT + 330, y)
    local hidden = Button(panel, "Show hidden boxes", 150, function() Finder.ShowHidden() end)
    hidden:SetPoint("LEFT", middle, "RIGHT", 8, 0)
    Tip(hidden, "Show hidden boxes", "Brings back the items you took off the window with a right click.")
    y = y - ROW_HEIGHT - 14

    local message = Label(panel, "GameFontNormalSmall")
    local field
    local function Told(name, problem)
        message:SetText(name and (name .. " is on the list.") or (problem .. "."))
        if name then field:SetText("") end
    end
    local function AddTyped()
        Told(Finder.Add(field:GetText()))
        field:ClearFocus()
    end
    local nameLabel = Label(panel, "GameFontHighlight", "Name")
    nameLabel:SetPoint("TOPLEFT", LEFT + 4, y - 5)
    field = Field(panel, 240, AddTyped)
    field:SetPoint("TOPLEFT", LEFT + 60, y)
    local add = Button(panel, "Add", 70, AddTyped)
    add:SetPoint("LEFT", field, "RIGHT", 8, 0)
    local addTarget = Button(panel, "Add my target", 130, function() Told(Finder.AddTarget()) end)
    addTarget:SetPoint("LEFT", add, "RIGHT", 8, 0)
    y = y - ROW_HEIGHT
    message:SetPoint("TOPLEFT", LEFT + 60, y - 2)
    y = y - 22

    local lines = {}
    for i = 1, Finder.MAX_TARGETS do
        local remove = Button(panel, "Remove", 80, function(self) Finder.Remove(self.target) end)
        remove:SetPoint("TOPLEFT", LEFT, y)
        local name = Label(panel, "GameFontHighlight")
        name:SetPoint("LEFT", remove, "RIGHT", 10, 0)
        lines[i] = { remove = remove, name = name }
        y = y - 24
    end

    local status = Label(panel, "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", LEFT, y - 6)
    status:SetWidth(WIDTH - 2 * LEFT)

    local function Refresh()
        local db = ns.db.finder
        for i = 1, #ticks do ticks[i]:SetChecked(db[ticks[i].key] and true or false) end
        size:Set(db.size, 18, 36, 2, "", function(value)
            ns.db.finder.size = value
            Changed()
            Refresh()
        end)
        if Finder.HiddenCount() > 0 then hidden:Show() else hidden:Hide() end
        for i, line in ipairs(lines) do
            local name = db.targets[i]
            line.remove.target = name
            line.name:SetText(name or (i == 1 and "No names yet: type one above, letter for letter as the game shows it." or ""))
            if name then line.remove:Show() else line.remove:Hide() end
        end
        status:SetText(Finder.Status() .. "\nAlso: /rh target <name>, /rh target remove <name>, /rh finder on, /rh finder off.")
    end
    return Refresh
end

---------------------------------------------------------------------------
-- Macros tab
---------------------------------------------------------------------------
local STATUS_TEXT = {
    missing = "|cff999999not created|r",
    current = "|cff40ff40up to date|r",
    changed = "|cffffd200differs|r",
}

local function CreateMacrosPanel(panel)
    local refresh

    local intro = Label(panel, "GameFontHighlightSmall",
        "Macros written for the spells this character knows. Only macros named \"RH ...\" are created or changed; "
        .. "your own macros are never touched. Point at a line to read the macro. "
        .. "A macro cannot pick an ability by combo points or energy - that part stays with the icon and the gold border.")
    intro:SetPoint("TOPLEFT", LEFT, TOP)
    intro:SetWidth(WIDTH - 2 * LEFT)
    intro:SetSpacing(2)

    local pickPocket = CheckLine(panel, LEFT, TOP - 46, "Pick Pocket before the opener", function(on)
        ns.db.macros.pickPocket = on
        refresh()
    end)
    local premeditation = CheckLine(panel, LEFT + 300, TOP - 46, "Premeditation before the opener", function(on)
        ns.db.macros.premeditation = on
        refresh()
    end)

    local rows = {}
    local function NewRow(i)
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(WIDTH - 2 * LEFT, ROW_HEIGHT + 4)
        row:SetPoint("TOPLEFT", LEFT, TOP - 78 - (i - 1) * (ROW_HEIGHT + 4))
        row:EnableMouse(true)
        row.name = Label(row, "GameFontNormal")
        row.name:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.name:SetWidth(112)
        row.about = Label(row, "GameFontHighlightSmall")
        row.about:SetPoint("LEFT", row, "LEFT", 120, 0)
        row.about:SetWidth(290)
        row.status = Label(row, "GameFontHighlightSmall")
        row.status:SetPoint("LEFT", row, "LEFT", 416, 0)
        row.status:SetWidth(74)
        row.save = Button(row, "Create", 76, function()
            Macros.Save(row.macro)
            refresh()
        end)
        row.save:SetPoint("LEFT", row, "LEFT", 494, 0)
        row.pickup = Button(row, "Pick up", 76, function() Macros.Pickup(row.macro) end)
        row.pickup:SetPoint("LEFT", row.save, "RIGHT", 6, 0)
        row:SetScript("OnEnter", function(self)
            local macro = self.macro
            if not macro then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:AddLine(macro.name)
            GameTooltip:AddLine(macro.body, 1, 1, 1)
            if self.oldName then
                GameTooltip:AddLine("\"" .. self.oldName .. "\" holds this text already. Rename gives it the new name; "
                    .. "the game keeps it on its button.", 0.56, 0.78, 1, true)
            end
            if macro.experimental then GameTooltip:AddLine(macro.experimental, 1, 0.5, 0.2, true) end
            if macro.note then GameTooltip:AddLine(macro.note, 1, 0.82, 0, true) end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = row
        return row
    end

    -- Macros of the other talent set are not in the list: say that they are still there.
    local others = Label(panel, "GameFontDisableSmall")
    others:SetPoint("BOTTOMLEFT", LEFT, 46)
    others:SetWidth(WIDTH - 2 * LEFT)
    local slots = Label(panel, "GameFontHighlightSmall")
    slots:SetPoint("BOTTOMLEFT", LEFT + 190, 21)
    local saveAll = Button(panel, "Create / update all", 170, function()
        Macros.SaveAll()
        refresh()
    end)
    saveAll:SetPoint("BOTTOMLEFT", LEFT, 16)
    Tip(saveAll, "Create / update all", "Writes every macro of this list that is missing or differs. An old \"RH ...\" macro "
        .. "with the same text is renamed, not made a second time. \"Pick up\" then puts one on the mouse to drop on a bar.")

    refresh = function()
        pickPocket:SetChecked(ns.db.macros.pickPocket)
        premeditation:SetChecked(ns.db.macros.premeditation)
        local list = Macros.List()
        for i = 1, #list do
            local row = rows[i] or NewRow(i)
            local macro = list[i]
            local status = Macros.Status(macro)
            row.macro = macro
            row.name:SetText(macro.name)
            row.about:SetText(macro.about .. (macro.experimental and " |cffff8040(experimental)|r" or ""))
            -- An old macro with this text under another name: offer to rename it.
            row.oldName = status == "missing" and Macros.OldName(macro) or nil
            row.status:SetText(row.oldName and "|cff8fc8ffold name|r" or STATUS_TEXT[status])
            row.save:SetText((row.oldName and "Rename") or (status == "missing" and "Create") or "Update")
            if status == "current" then row.save:Disable() else row.save:Enable() end
            if status == "missing" then row.pickup:Disable() else row.pickup:Enable() end
            row:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        local names = Macros.Others()
        others:SetText(#names == 0 and "" or ("Also in the game, for your other talents or from an older version: "
            .. table.concat(names, ", ") .. ". They are left as they are."))
        local freeCharacter, freeAccount = Macros.FreeSlots()
        slots:SetText("Free macro slots: " .. freeCharacter .. " for this character, " .. freeAccount .. " shared.")
    end
    return refresh
end

---------------------------------------------------------------------------
-- Bars and keys tab
---------------------------------------------------------------------------
local SAME = "|cff40ff40as proposed|r"
local LAYOUT_ROW = 18
-- Where each column starts: tick, key, button, proposed, on the button now, the key now.
local COLUMNS = { 0, 22, 84, 190, 346, 506 }
-- The "mine" tick sits between the button and the proposal.
local MINE_X = 166

local function CreateLayoutPanel(panel)
    local refresh

    local intro = Label(panel, "GameFontHighlightSmall",
        "A proposal for your bars and keys, from the spells this character knows. Nothing changes until you press a "
        .. "button at the bottom, and never in combat. Untick a line to leave that button and its key alone; tick \"Mine\" to keep "
        .. "what is on the button and still get the key. The ticks belong to the active talents. "
        .. "\"second\" is the game's bottom left bar; in stealth the main bar shows its own buttons.")
    intro:SetPoint("TOPLEFT", LEFT, TOP)
    intro:SetWidth(WIDTH - 2 * LEFT)
    intro:SetSpacing(2)

    local titles = { "", "Key", "Button", "Proposed", "On the button now", "The key does now" }
    for i = 2, #titles do
        local title = Label(panel, "GameFontNormalSmall", titles[i])
        title:SetPoint("TOPLEFT", LEFT + COLUMNS[i], TOP - 44)
    end
    local mineTitle = Label(panel, "GameFontNormalSmall", "Mine")
    mineTitle:SetPoint("TOPLEFT", LEFT + MINE_X - 4, TOP - 44)

    local rows = {}
    local function NewRow(i)
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(WIDTH - 2 * LEFT, LAYOUT_ROW)
        row:SetPoint("TOPLEFT", LEFT, TOP - 60 - (i - 1) * LAYOUT_ROW)
        row:EnableMouse(true)
        row.check = Check(row, function(on)
            Layout.SetSkipped(row.item, not on)
            refresh()
        end)
        row.check:SetSize(LAYOUT_ROW, LAYOUT_ROW)
        row.check:SetPoint("LEFT", row, "LEFT", COLUMNS[1], 0)
        row.mine = Check(row, function(on)
            Layout.SetMine(row.item, on)
            refresh()
        end)
        row.mine:SetSize(LAYOUT_ROW, LAYOUT_ROW)
        row.mine:SetPoint("LEFT", row, "LEFT", MINE_X, 0)
        Tip(row.mine, "Mine", "Tick to keep what this button holds now, for the talents active now. The addon takes it "
            .. "as the plan for the line: it is not replaced, the key of the line still goes to it, and "
            .. "\"Fill the bars\" brings it back if it leaves the button.")
        row.cells = {}
        for column = 2, #COLUMNS do
            local cell = Label(row, "GameFontHighlightSmall")
            cell:SetPoint("LEFT", row, "LEFT", COLUMNS[column], 0)
            cell:SetWidth((COLUMNS[column + 1] or (WIDTH - 2 * LEFT)) - COLUMNS[column] - 6)
            cell:SetHeight(LAYOUT_ROW - 4)
            cell:SetJustifyV("MIDDLE")
            row.cells[column] = cell
        end
        row.cells[3]:SetWidth(MINE_X - COLUMNS[3] - 4)
        row:SetScript("OnEnter", function(self)
            local item = self.item
            if not item then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:AddLine(Layout.KeyText(item.key) .. " - " .. Layout.Wanted(item))
            GameTooltip:AddLine("Action slot " .. item.slot .. ", key command " .. item.command, 1, 1, 1)
            if Layout.Mine(item) then
                GameTooltip:AddLine("Marked \"mine\". The proposal was " .. Layout.Proposed(item) .. ".", 0.56, 0.78, 1, true)
            elseif item.macro then
                GameTooltip:AddLine(item.macro.body, 0.8, 0.8, 0.8)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = row
        return row
    end

    local status = Label(panel, "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", LEFT, 46)
    status:SetWidth(WIDTH - 2 * LEFT)

    local function After(action)
        return function()
            action()
            refresh()
        end
    end
    local fill = Button(panel, "", 170, After(Layout.ApplyBars))
    fill:SetPoint("BOTTOMLEFT", LEFT, 16)
    Tip(fill, "Fill the bars", "Creates the \"RH ...\" macros the list needs and puts every ticked line on its button. "
        .. "What a button held leaves the bar; nothing is deleted, and \"Put the bars back\" restores it.")
    local keys = Button(panel, "", 140, After(Layout.ApplyKeys))
    keys:SetPoint("LEFT", fill, "RIGHT", 8, 0)
    Tip(keys, "Set the keys", "Gives every ticked line its key and saves the key bindings. "
        .. "A key that did something else stops doing it; the last column shows what.")
    local undoBars = Button(panel, "Put the bars back", 150, After(Layout.UndoBars))
    undoBars:SetPoint("LEFT", keys, "RIGHT", 8, 0)
    Tip(undoBars, "Put the bars back", "Every button the addon filled gets back what it held before, for the talents active now.")
    local undoKeys = Button(panel, "Put the keys back", 150, After(Layout.UndoKeys))
    undoKeys:SetPoint("LEFT", undoBars, "RIGHT", 8, 0)
    Tip(undoKeys, "Put the keys back", "Every key the addon set does again what it did before.")

    local function Able(button, able)
        if able then button:Enable() else button:Disable() end
    end

    -- The game's own setting that fills free buttons, here so that people find it.
    -- It is the game's, not a choice of the addon: the tick shows what the game says.
    local push = Check(panel, function(on)
        local done, why = Layout.SetAutoPush(on)
        if not done then ns.Say(why) end
        refresh()
    end)
    push.setting = "AutoPushSpellToActionBar"
    push:SetSize(LAYOUT_ROW + 2, LAYOUT_ROW + 2)
    push:SetPoint("BOTTOMLEFT", LEFT - 2, 70)
    local pushLabel = Label(panel, "GameFontHighlightSmall")
    pushLabel:SetPoint("LEFT", push, "RIGHT", 4, 0)
    Tip(push, Layout.PUSH_LABEL, "A setting of the game itself (AutoPushSpellToActionBar), kept by the game, not by this addon. "
        .. "Ticked, the game puts every spell that becomes known on the first free button, and a switch to your other "
        .. "talents makes their spells known again: buttons you emptied fill up. Unticked, they stay free; a spell "
        .. "learned at a trainer then has to be dragged from the spellbook. The addon changes it only at this tick.")

    refresh = function()
        local auto = Layout.AutoPush()
        push:SetChecked(auto == true)
        Able(push, auto ~= nil and not InCombatLockdown())
        pushLabel:SetText(Layout.PUSH_LABEL .. (auto == nil and " |cff808080(the game does not tell this setting)|r"
            or auto and " |cff808080(the game's own setting: untick it and a switch of talents no longer fills them)|r"
            or " |cff808080(the game's own setting, now off: a switch of talents leaves free buttons free)|r"))

        local list = Layout.List()
        for i = 1, #list do
            local row = rows[i] or NewRow(i)
            local item = list[i]
            local content = Layout.Read(item.slot)
            local slotStatus = Layout.SlotStatus(item, content)
            local skipped = Layout.Skipped(item)
            row.item = item
            row.check:SetChecked(not skipped)
            row.mine:SetChecked(Layout.Mine(item) ~= nil)
            row.cells[2]:SetText(Layout.KeyText(item.key))
            row.cells[3]:SetText(Layout.Where(item))
            row.cells[4]:SetText(Layout.Wanted(item))
            row.cells[5]:SetText(slotStatus == "same" and SAME
                or Layout.Describe(content) .. (slotStatus == "kept" and " (stays)" or ""))
            row.cells[6]:SetText(Layout.KeyStatus(item) == "same" and SAME or Layout.CommandText(Layout.KeyNow(item)))
            row:SetAlpha(skipped and 0.45 or 1)
            row:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end

        local barCount, keyCount = Layout.Pending()
        local barsProblem, keysProblem = Layout.BarsProblem(), Layout.KeysProblem()
        fill:SetText("Fill the bars (" .. barCount .. ")")
        keys:SetText("Set the keys (" .. keyCount .. ")")
        Able(fill, barCount > 0 and not barsProblem)
        Able(keys, keyCount > 0 and not keysProblem)
        Able(undoBars, Layout.CanUndoBars())
        Able(undoKeys, Layout.CanUndoKeys())
        if barsProblem or keysProblem then
            status:SetText("|cffff8040" .. (barsProblem or keysProblem) .. "|r")
        elseif InCombatLockdown() then
            status:SetText("|cffff8040In combat: bars and keys can only be changed after the fight.|r")
        elseif barCount == 0 and keyCount == 0 then
            status:SetText("Your bars and keys already match every ticked line.")
        else
            status:SetText(barCount .. " button(s) and " .. keyCount .. " key(s) differ from the ticked lines. "
                .. "Point at a line to see its action slot and macro.")
        end
    end
    return refresh
end

---------------------------------------------------------------------------
-- Poisons tab
---------------------------------------------------------------------------
local function CreatePoisonsPanel(panel)
    local function Changed() ns.Fire("SETTINGS") end

    local y = TOP
    local checks = {}
    local function Line(text, key, tipTitle, tipText)
        local check = CheckLine(panel, LEFT, y, text, function(on)
            ns.db.poisons[key] = on
            Changed()
        end)
        check.key = key
        if tipTitle then Tip(check, tipTitle, tipText) end
        checks[#checks + 1] = check
        y = y - ROW_HEIGHT
    end
    Line("Show the weapon buttons (a click puts the poison or stone on that weapon)", "shown")
    Line("Show sharpening stones: a second button for each weapon, for its stone", "stones", "Four buttons",
        "A weapon can carry a poison and a stone together. With this ticked each weapon has a button for its "
        .. "poison and one for its stone, each with its own time left. Unticked, there are two buttons.")
    Line("Stones under the poisons: two rows of two, not four in a row", "stack", "Two rows",
        "The two stone buttons sit under the two poison buttons, each under the one of its weapon. "
        .. "Unticked, they sit to the right of them. The poison buttons stay where they are either way.")
    Line("Lock the buttons (untick to drag them by the strip above them)", "locked")
    Line("Replace what is on the weapon without asking", "confirm", "Without asking",
        "The game asks before it replaces a poison or a stone. With this ticked the button also presses "
        .. "Yes on the question that is open at that moment, whatever it asks.")

    local sizeLabel = Label(panel, "GameFontHighlight", "Button size")
    sizeLabel:SetPoint("TOPLEFT", LEFT + 4, y - 6)
    local size = Stepper(panel)
    size:SetPoint("LEFT", sizeLabel, "RIGHT", 16, 0)
    local resetPosition = Button(panel, "Buttons back to the middle", 190, function() Poisons.ResetPosition() end)
    resetPosition:SetPoint("TOPLEFT", LEFT + 330, y - 2)
    y = y - ROW_HEIGHT - 14

    -- A column for each hand and each way to click its button, and one for
    -- its stone button.
    local HAND_X, STEP, BAGS_X = { 234, 358 }, 30, 484
    local SHORT = { click = "click", shift = "Shift", ctrl = "Ctrl", stone = "stone" }
    local COLUMNS = { Poisons.WAYS[1], Poisons.WAYS[2], Poisons.WAYS[3], Poisons.STONE }
    local function Title(text, x, down)
        local title = Label(panel, "GameFontNormalSmall", text)
        title:SetPoint("TOPLEFT", x, y - (down or 0))
        return title
    end
    Title("What goes on the weapon", LEFT + 4, 14)
    Title("Best in your bags", BAGS_X, 14)
    for h, hand in ipairs(Poisons.HANDS) do
        Title(hand.label, HAND_X[h])
        for w, way in ipairs(COLUMNS) do
            local title = Title("|cffffffff" .. SHORT[way.key] .. "|r", HAND_X[h] + (w - 1) * STEP - 3, 14)
            title:SetWidth(STEP + (way == Poisons.STONE and 6 or 0))
        end
    end
    y = y - 32

    -- One line for each kind; the check boxes work like radio buttons down
    -- their column.
    local rows = {}
    for i, kind in ipairs(Poisons.KINDS) do
        local row = { kind = kind, picks = {} }
        local label = Label(panel, "GameFontHighlight", kind.label)
        label:SetPoint("TOPLEFT", LEFT + 4, y - 5)
        for h, hand in ipairs(Poisons.HANDS) do
            for w, way in ipairs(COLUMNS) do
                -- The stone button takes a stone or nothing: no box for a poison.
                if way ~= Poisons.STONE or kind.key == "none" or kind.part == "stone" then
                    local pick = Check(panel, function() Poisons.Choose(hand, kind.key, way.key) end)
                    pick:SetPoint("TOPLEFT", HAND_X[h] + (w - 1) * STEP, y)
                    Tip(pick, hand.label .. ", " .. string.lower(way.label), kind.key == "none"
                        and "This click does nothing." or ("This click puts " .. kind.label .. " on the weapon."))
                    pick.hand, pick.way, pick.kind = hand, way, kind
                    row.picks[#row.picks + 1] = pick
                end
            end
        end
        row.bags = Label(panel, "GameFontHighlightSmall")
        row.bags:SetPoint("TOPLEFT", BAGS_X, y - 6)
        row.bags:SetWidth(WIDTH - BAGS_X - LEFT)
        rows[i] = row
        y = y - 24
    end
    y = y - 12

    local status = Label(panel, "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", LEFT, y)
    status:SetWidth(WIDTH - 2 * LEFT)
    status:SetSpacing(3)

    return function()
        local db = ns.db.poisons
        -- The tab is being looked at: count the bags now, whatever the events said.
        Poisons.Rescan()
        for i = 1, #checks do checks[i]:SetChecked(db[checks[i].key]) end
        size:Set(db.size, 20, 64, 4, "pixels", function(value)
            db.size = value
            Changed()
        end)
        for i = 1, #rows do
            local row = rows[i]
            for _, pick in ipairs(row.picks) do
                pick:SetChecked(Poisons.Choice(pick.hand, pick.way.key) == row.kind.key)
            end
            local item = Poisons.Best(row.kind.key)
            if row.kind.key == "none" then
                row.bags:SetText("")
            elseif item then
                row.bags:SetText(item.count .. " x " .. item.name)
            else
                row.bags:SetText("|cff999999none|r")
            end
        end
        local lines = {}
        for _, hand in ipairs(Poisons.HANDS) do
            lines[#lines + 1] = "|cffffd200" .. hand.label .. ":|r " .. table.concat(Poisons.Describe(hand), " ")
        end
        if Poisons.Waiting() then
            lines[#lines + 1] = "|cffff8040In combat: the buttons follow these settings after the fight.|r"
        end
        lines[#lines + 1] = "A weapon can carry a poison and a stone: the stone has a button of its own, or give it "
            .. "a click with Shift or Ctrl held. The highest rank in the bags is taken. A picture shows the time left "
            .. "on the weapon (top), the charges (bottom left) and how many you carry (bottom right)."
        status:SetText(table.concat(lines, "\n"))
    end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- The close button of the game's template: a flat square with an "x".
local function DressClose(close)
    if type(close) ~= "table" then return end
    if not skin then
        if not close.rhPlate then return end
        ShowTheirs(close, true)
        HidePlate(close)
        if close.rhText then close.rhText:Hide() end
        return
    end
    Theirs(close)
    ShowTheirs(close, false)
    Plate(close, 18)
    if not close.rhText then
        close.rhText = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        close.rhText:SetPoint("CENTER", close, "CENTER", 0, 0)
        close.rhText:SetText("x")
        labels[#labels + 1] = { close.rhText, "GameFontHighlight" }
    end
    close.rhText:Show()
end

-- The window itself: a flat dark panel with the look's edge, a strip behind
-- the title and a line under the tabs.
local function DressWindow(look)
    if skin then
        if not frame.rhBack then
            frame.rhBack = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
            frame.rhBack:SetAllPoints(frame)
            frame.rhBar = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
            frame.rhBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            frame.rhBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
            frame.rhBar:SetHeight(24)
            frame.rhRule = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        end
        frame.rhRule:ClearAllPoints()
        frame.rhRule:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -56)
        frame.rhRule:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -56)
        frame.rhRule:SetHeight(ns.Pixel(frame))
        Colour(frame.rhBack, PANEL)
        Colour(frame.rhBar, BAR)
        Colour(frame.rhRule, RIM)
    elseif frame.rhBack then
        frame.rhBack:Hide()
        frame.rhBar:Hide()
        frame.rhRule:Hide()
    end
    ShowTheirs(frame, not skin)
    for _, entry in ipairs(frame.rhFrames or {}) do
        entry[1]:SetAlpha(skin and 0 or entry[2])
    end
    ns.StyleEdge(frame, look, 1)
    DressClose(frame.CloseButton)
end

-- Which tab is open: the game's look says it with a locked highlight, the
-- other looks with a lighter plate, the accent on the text and a line under it.
local function DressTabs()
    for _, key in ipairs(tabOrder) do
        local tab = tabButtons[key]
        local open = key == currentTab
        if not tab then
            -- not made yet
        elseif skin and tab.rhPlate then
            if not tab.rhMark then
                tab.rhMark = tab:CreateTexture(nil, "ARTWORK")
            end
            local pixel = ns.Pixel(tab)
            tab.rhMark:ClearAllPoints()
            tab.rhMark:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", pixel, pixel)
            tab.rhMark:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -pixel, pixel)
            tab.rhMark:SetHeight(2 * pixel)
            Colour(tab.rhMark, skin.accent)
            if not open then tab.rhMark:Hide() end
            Colour(tab.rhPlate.fill, open and FILL_ON or FILL)
            tab:SetNormalFontObject(open and fonts.on or fonts.plain)
        elseif tab.rhMark then
            tab.rhMark:Hide()
        end
    end
end

-- Gives the whole window the chosen look. In the classic look it does nothing
-- at all, unless the window had another look and must get the game's back.
local function Dress()
    if not frame then return end
    local look = ns.Look()
    skin = look.font and { look = look, accent = look.accent or GOLD } or nil
    if not (skin or dressed) then return end
    -- Said first: a look that fails half way must still be undone by classic.
    dressed = true
    if skin then ButtonFonts() end
    DressWindow(look)
    for _, entry in ipairs(labels) do DressLabel(entry) end
    for _, button in ipairs(buttons) do DressButton(button) end
    for _, check in ipairs(checks) do DressCheck(check) end
    DressTabs()
    dressed = skin ~= nil
end

-- A fault in the look must not keep the window shut: the owner needs it to
-- choose another look. It is said once in chat, and /rh look is the way back.
local saidError
local function SafeDress()
    local fine, problem = pcall(Dress)
    -- After a fault no new widget gets the look: a half dressed one is worse.
    if not fine then skin = nil end
    Options.lookError = not fine and tostring(problem) or nil
    if Options.lookError and Options.lookError ~= saidError then
        saidError = Options.lookError
        ns.Say("the look of the settings window could not be drawn: " .. saidError
            .. "  -  /rh look classic puts the game's own look back.")
    end
end

local function ShowTab(key)
    currentTab = key
    for _, name in ipairs(tabOrder) do
        if name == key then
            panels[name].frame:Show()
            tabButtons[name]:LockHighlight()
        else
            panels[name].frame:Hide()
            tabButtons[name]:UnlockHighlight()
        end
    end
    pcall(DressTabs)
    panels[key].refresh()
end

-- What the game's template put into the window, noted before the addon adds
-- its own things: the other looks make these invisible. A button among them
-- is the close button, which stays.
local function NoteTemplate()
    local theirs = {}
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:GetObjectType() ~= "Button" then theirs[#theirs + 1] = { child, child:GetAlpha() } end
    end
    frame.rhFrames = theirs
    Theirs(frame)
end

local function CreateWindow()
    frame = CreateFrame("Frame", "RogueHelperOptions", UIParent, "BasicFrameTemplateWithInset")
    pcall(NoteTemplate)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetFrameStrata("HIGH")
    frame:Hide()
    tinsert(UISpecialFrames, "RogueHelperOptions") -- Escape closes it

    local title = Label(frame, "GameFontHighlight")
    title:SetJustifyH("CENTER")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Rogue Helper " .. ns.VERSION)

    local creators = {
        rotation = CreateRotationPanel, display = CreateDisplayPanel,
        macros = CreateMacrosPanel, layout = CreateLayoutPanel, poisons = CreatePoisonsPanel,
        aggro = CreateAggroPanel, finder = CreateFinderPanel,
    }
    for i, key in ipairs(tabOrder) do
        local panel = CreateFrame("Frame", nil, frame)
        panel:SetAllPoints(frame)
        panel:Hide()
        panels[key] = { frame = panel, refresh = creators[key](panel) }
        local tab = Button(frame, tabTitles[key], 94, function() ShowTab(key) end)
        tab:SetPoint("TOPLEFT", 15 + (i - 1) * 96, -32)
        tabButtons[key] = tab
    end
end

function Options.Refresh()
    if frame and frame:IsShown() then panels[currentTab].refresh() end
end

function Options.Open(tab)
    if not ns.isRogue then
        ns.Say("this character is not a rogue.")
        return
    end
    if not frame then CreateWindow() end
    frame:Show()
    SafeDress()
    ShowTab(tab or currentTab)
end

function Options.Toggle()
    if frame and frame:IsShown() then frame:Hide() else Options.Open() end
end

---------------------------------------------------------------------------
-- Minimap button and the game's addon menu
---------------------------------------------------------------------------
local minimapButton

local function Tooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:AddLine("Rogue Helper")
    -- The active build and whether its macros, bars and keys are complete.
    if ns.isRogue and Layout then
        local text, complete = Layout.SetupLine()
        if complete then
            GameTooltip:AddLine(text, 0.25, 1, 0.25, true)
        else
            GameTooltip:AddLine(text, 1, 0.6, 0.2, true)
        end
    end
    GameTooltip:AddLine("|cffffd100Left-click|r for settings, macros, bars and keys", 1, 1, 1)
    GameTooltip:AddLine("|cffffd100Right-click|r to lock or unlock the icon", 1, 1, 1)
    if owner == minimapButton then GameTooltip:AddLine("|cffffd100Drag|r to move this button", 1, 1, 1) end
    GameTooltip:Show()
end

local function SetLocked(locked)
    if not ns.isRogue then return end
    ns.db.icon.locked = locked
    ns.Fire("SETTINGS")
    ns.Say(locked and "icon locked." or "icon unlocked: drag it, then lock it again (/rh lock).")
end

local function OnClick(button)
    if button == "RightButton" then
        if ns.isRogue then SetLocked(not ns.db.icon.locked) end
    else
        Options.Toggle()
    end
end

local function PlaceMinimapButton()
    local angle = math.rad(ns.db.minimap.angle or 200)
    local radius = (Minimap:GetWidth() / 2) + 5
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function CreateMinimapButton()
    local button = CreateFrame("Button", "RogueHelperMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER", button, "TOPLEFT", 16.8, -16.3) -- the middle of the border's ring
    icon:SetTexture(MINIMAP_ICON)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetScript("OnClick", function(_, mouseButton) OnClick(mouseButton) end)
    button:SetScript("OnEnter", Tooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local centerX, centerY = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            local cursorX, cursorY = GetCursorPosition()
            local atan2 = math.atan2 or math.atan
            ns.db.minimap.angle = math.deg(atan2(cursorY / scale - centerY, cursorX / scale - centerX))
            PlaceMinimapButton()
        end)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    minimapButton = button
end

function Options.UpdateMinimap()
    if not Minimap then return end
    if ns.db.minimap.shown then
        if not minimapButton then CreateMinimapButton() end
        PlaceMinimapButton()
        minimapButton:Show()
    elseif minimapButton then
        minimapButton:Hide()
    end
end

-- The TOC's AddonCompartmentFunc lines point at these.
function RogueHelper_OnAddonCompartmentClick(_, button) OnClick(button) end
function RogueHelper_OnAddonCompartmentEnter(_, menuButton) Tooltip(menuButton) end
function RogueHelper_OnAddonCompartmentLeave() GameTooltip:Hide() end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
SLASH_ROGUEHELPER1 = "/rh"
SLASH_ROGUEHELPER2 = "/roguehelper"
SlashCmdList.ROGUEHELPER = function(text)
    if not ns.isRogue then
        ns.Say("this character is not a rogue.")
        return
    end
    local command = string.lower(string.match(text or "", "^%s*(%S*)") or "")
    if command == "" or command == "options" or command == "config" then
        Options.Toggle()
    elseif command == "macros" then
        Options.Open("macros")
    elseif (command == "bars" or command == "keys") and Layout then
        Options.Open("layout")
    elseif (command == "poisons" or command == "poison" or command == "stones") and Poisons then
        Options.Open("poisons")
    elseif command == "aggro" and Aggro then
        -- /rh aggro on and /rh aggro off switch the gauge without the window.
        local wanted = string.lower(string.match(text, "^%s*%S+%s+(%S+)") or "")
        if wanted == "on" or wanted == "off" then
            ns.db.aggro.enabled = wanted == "on"
            ns.Fire("SETTINGS")
            ns.Say(Aggro.Status())
        else
            Options.Open("aggro")
        end
    elseif command == "finder" and Finder then
        local wanted = string.lower(string.match(text, "^%s*%S+%s+(%S+)") or "")
        if wanted == "on" or wanted == "off" then
            ns.db.finder.shown = wanted == "on"
            ns.Fire("SETTINGS")
            ns.Say(Finder.Status())
        else
            Options.Open("finder")
        end
    elseif command == "target" and Finder then
        -- The name keeps its letters: "/rh target Hogger", "/rh target remove Hogger".
        local rest = string.match(text, "^%s*%S+%s+(.-)%s*$") or ""
        local removed = string.match(rest, "^[Rr][Ee][Mm][Oo][Vv][Ee]%s+(.+)$")
        if removed then
            local name = Finder.Remove(removed)
            ns.Say(name and (name .. " is off the list of targets.") or (removed .. " is not on the list of targets."))
        elseif string.lower(rest) == "clear" then
            Finder.Clear()
            ns.Say("the list of targets is empty.")
        else
            local name, problem
            if rest == "" then name, problem = Finder.AddTarget() else name, problem = Finder.Add(rest) end
            ns.Say(name and (name .. " is on the list of targets.")
                or (problem .. ". /rh target <name>, /rh target remove <name>, /rh target clear."))
        end
    elseif command == "lock" or command == "unlock" then
        SetLocked(command == "lock")
    elseif command == "middle" or command == "center" then
        -- For an icon that sits under another addon's frame and cannot be found.
        Display.ResetPosition()
        if Poisons then Poisons.ResetPosition() end
        if Finder then Finder.ResetPosition() end
        ns.Say("the icon, the weapon buttons and the finder are in the middle of the screen. Untick their locks to drag them.")
    elseif command == "look" then
        -- Also the way back when a look draws something wrong and the Display tab
        -- cannot be reached.
        local wanted = string.lower(string.match(text, "^%s*%S+%s+(%S+)") or "")
        for _, choice in ipairs(ns.LOOKS) do
            if choice.key == wanted and ns.db.look ~= wanted then
                ns.db.look = wanted
                ns.Fire("SETTINGS")
            end
        end
        ns.Say(ns.LookLine() .. "  (/rh look classic, /rh look modern, /rh look ellesmere)")
    elseif command == "on" or command == "off" then
        ns.db.enabled = command == "on"
        ns.Fire("SETTINGS")
        ns.Say(ns.db.enabled and "enabled." or "disabled.")
    elseif command == "check" and Layout then
        ns.Say((Layout.SetupLine()))
        ns.Say(Layout.PushLine(true) or Layout.PushStatus())
    elseif command == "status" then
        for _, line in ipairs(Display.Status()) do ns.Say(line) end
        if Options.lookError then ns.Say("last fault in the look of the settings window: " .. Options.lookError) end
    elseif command == "list" then
        for _, line in ipairs(Rotations.Describe(Rotations.Build())) do print("  " .. line) end
    elseif command == "fights" then
        if string.find(string.lower(text), "clear", 1, true) then
            ns.Tracker.ClearFights()
            ns.Say("forgot how long targets live; it starts again from the guesses.")
        else
            for _, line in ipairs(Display.Fights()) do ns.Say(line) end
        end
    elseif command == "reset" then
        ns.ResetSettings()
        ns.Say("all settings are back to their defaults.")
    else
        ns.Say("/rh - settings  |  /rh macros  |  /rh bars  |  /rh poisons  |  /rh aggro  |  /rh finder  |  /rh target <name>  |  /rh check  |  /rh lock  |  /rh unlock  |  /rh middle  |  /rh look  |  /rh on  |  /rh off  |  /rh status  |  /rh list  |  /rh fights  |  /rh fights clear  |  /rh reset")
    end
end

ns.On("START", function()
    Options.UpdateMinimap()
    ns.On("SETTINGS", function()
        Options.UpdateMinimap()
        SafeDress()
        Options.Refresh()
    end)
    for _, message in ipairs({ "TALENTS", "SPELLS", "WEAPONS", "MACROS", "LAYOUT", "FIGHT", "POISONS" }) do
        ns.On(message, Options.Refresh)
    end
    ns.Say("loaded. /rh opens the settings (or click the minimap button).")
end)

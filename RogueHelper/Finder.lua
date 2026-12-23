-- A small window with one line for each thing the player looks for:
--
--   Targets: names the player put on a list. A click targets the one with that
--   name when it is near, and the line says whether it was there. The line also
--   turns green by itself when such a nameplate comes on screen.
--   Boxes: what the bags hold that can be opened. A click picks the lock of a
--   locked one, a click on an unlocked one opens it. No need to open the bags.
--
-- The window comes when there is something to show and goes when there is not.
-- The addon targets, unlocks and opens nothing by itself: each line is a secure
-- button with a macro text, and the player's click runs it.
--
-- The game protects such buttons: what is on them, where they are and whether
-- they are shown changes only out of combat (Arrange). Texts and colours may
-- change in a fight (Paint).

local _, ns = ...

local Finder = {}
ns.Finder = Finder

Finder.MAX_TARGETS = 10
Finder.MAX_BOXES = 4       -- lines for boxes; more kinds come up as these are opened

local WIDTH = 210
local HEADER = 16          -- the strip with the title, to drag
local GAP = 2
local FRESH = 120          -- for so many seconds a line says "seen 12s ago"
local ANSWER = 10          -- for so many seconds a line keeps the answer to a click
local MARK = 1             -- the star
local MISC = 15            -- the game's number for the item class "Miscellaneous"

local COLOURS = {
    green = { 0.3, 0.9, 0.3 }, yellow = { 1, 0.82, 0.1 }, red = { 1, 0.3, 0.3 },
    grey = { 0.6, 0.6, 0.6 }, white = { 1, 1, 1 },
}

local holder, header, ticker
local rows = {}            -- every line that was made, targets and boxes alike
local dirty = false        -- a change waits for the end of the fight
local boxes = {}           -- what Scan found: { id, name, count, icon, bag, slot, locked }
local plates = {}          -- [unit] = lower-case name of the nameplate's owner
local seen = {}            -- [lower-case name] = time it was last seen
local answers = {}         -- [lower-case name] = { word = "found" / "dead" / "missing", time }
local busy = {}            -- [window name] = true while a click on a bag item means something else

---------------------------------------------------------------------------
-- The list of targets
---------------------------------------------------------------------------
-- A name as it is stored: no spaces around it, nothing that would end the line
-- of the macro or be read as a macro condition. nil when nothing is left.
function Finder.CleanName(name)
    name = ns.Plain(name)
    if type(name) ~= "string" then return nil end
    name = string.gsub(name, "[%c%[%];|/]", " ")
    name = string.gsub(name, "%s+", " ")
    name = string.match(name, "^ ?(.-) ?$")
    if name == "" or #name > 60 then return nil end
    return name
end

function Finder.Find(name)
    name = Finder.CleanName(name)
    if not name then return nil end
    for i, other in ipairs(ns.db.finder.targets) do
        if string.lower(other) == string.lower(name) then return i, other end
    end
    return nil
end

-- Puts a name on the list. Returns the name, or nil and why not.
function Finder.Add(name)
    name = Finder.CleanName(name)
    if not name then return nil, "that is no name" end
    if Finder.Find(name) then return nil, name .. " is on the list already" end
    local list = ns.db.finder.targets
    if #list >= Finder.MAX_TARGETS then
        return nil, "the list is full (" .. Finder.MAX_TARGETS .. " names)"
    end
    list[#list + 1] = name
    ns.Fire("SETTINGS")
    return name
end

-- The name of what the player has targeted goes on the list.
function Finder.AddTarget()
    if not ns.Call(UnitExists, "target") then return nil, "you have no target" end
    local name = ns.Call(UnitName, "target")
    if not name then return nil, "the game hides the name of your target; try again out of combat" end
    return Finder.Add(name)
end

function Finder.Remove(name)
    local place, stored = Finder.Find(name)
    if not place then return nil end
    table.remove(ns.db.finder.targets, place)
    ns.Fire("SETTINGS")
    return stored
end

function Finder.Clear()
    ns.db.finder.targets = {}
    ns.Fire("SETTINGS")
end

function Finder.TargetText(name)
    local text = "/cleartarget\n/targetexact " .. name
    -- "!" : set the mark, do not take it off again at the second click.
    if ns.db.finder.mark then text = text .. "\n/tm !" .. MARK end
    return text
end

---------------------------------------------------------------------------
-- Who is there
---------------------------------------------------------------------------
-- A name the game hides counts as not known: nothing is said about it.
local function Notice(unit)
    local name = ns.Call(UnitName, unit)
    if type(name) ~= "string" then return nil end
    name = string.lower(name)
    seen[name] = GetTime()
    return name
end

-- What the line of a target says: a word and a colour.
function Finder.TargetState(name)
    local key, now = string.lower(name), GetTime()
    local answer = answers[key]
    if answer and now - answer.time > ANSWER then answer = nil end
    if answer and answer.word == "dead" then return "dead", "grey" end
    for _, other in pairs(plates) do
        if other == key then return "here", "green" end
    end
    if answer and answer.word == "found" then return "found", "green" end
    if answer then return "not here", "red" end
    local last = seen[key]
    if last and now - last < FRESH then
        return "seen " .. math.floor(now - last) .. "s ago", "yellow"
    end
    return "", "grey"
end

-- After a click: the macro cleared the target first, so whatever is targeted
-- now is the one with the name, also when the game hides what it is called.
local function ReadAnswer(name)
    local key = string.lower(name)
    local word = "missing"
    if ns.Call(UnitExists, "target") then
        local now = ns.Call(UnitName, "target")
        if type(now) ~= "string" or string.lower(now) == key then
            word = ns.Call(UnitIsDeadOrGhost, "target") and "dead" or "found"
            seen[key] = GetTime()
        end
    end
    answers[key] = { word = word, time = GetTime() }
end

---------------------------------------------------------------------------
-- The boxes in the bags
---------------------------------------------------------------------------
local function Container(name)
    return (C_Container and C_Container[name]) or _G[name]
end

local function ItemApi(name)
    return (C_Item and C_Item[name]) or _G[name]
end

local function ItemClass(id)
    local get = ItemApi("GetItemInfoInstant")
    if type(get) ~= "function" then return nil end
    local ok, _, _, _, _, _, class = pcall(get, id)
    return ok and ns.Plain(class) or nil
end

-- true: the tooltip of that slot has the game's own line "Locked". false: it
-- has not. nil: the tooltip cannot be read.
local function IsLocked(bag, slot)
    local data = ns.Call(C_TooltipInfo and C_TooltipInfo.GetBagItem, bag, slot)
    if type(data) ~= "table" then return nil end
    local lines = ns.Plain(data.lines)
    if type(lines) ~= "table" then return nil end
    local word = LOCKED or "Locked"
    for i = 2, #lines do
        local line = ns.Plain(lines[i])
        if type(line) == "table" and ns.Plain(line.leftText) == word then return true end
    end
    return false
end

-- Looks through the bags. One line for each kind of item, locked and unlocked
-- ones apart. The locked ones come only when the player can pick locks.
local function Scan()
    local slotsOf, infoOf = Container("GetContainerNumSlots"), Container("GetContainerItemInfo")
    local list, byKey = {}, {}
    if ns.db.finder.boxes and type(slotsOf) == "function" and type(infoOf) == "function" then
        for bag = 0, 4 do
            for slot = 1, ns.Call(slotsOf, bag) or 0 do
                local info = ns.Call(infoOf, bag, slot)
                local id = type(info) == "table" and ns.Plain(info.itemID) or nil
                if type(id) == "number" and not ns.db.finder.hidden[id] then
                    local lootable = ns.Plain(info.hasLoot) == true
                    -- A tooltip for every slot would be much work for each change
                    -- of the bags: only what can be a box is asked about.
                    if lootable or ItemClass(id) == MISC then
                        local locked = IsLocked(bag, slot) == true
                        if (locked and ns.Knows("pickLock")) or (lootable and not locked) then
                            local key = id .. (locked and "locked" or "open")
                            local count = ns.Plain(info.stackCount)
                            count = type(count) == "number" and count or 1
                            local box = byKey[key]
                            if box then
                                box.count = box.count + count
                            else
                                local link = ns.Plain(info.hyperlink)
                                box = {
                                    id = id, bag = bag, slot = slot, locked = locked, count = count,
                                    name = type(link) == "string" and string.match(link, "%[(.-)%]")
                                        or ns.Call(ItemApi("GetItemNameByID"), id) or ("item " .. id),
                                    icon = ns.Plain(info.iconFileID) or ns.Call(ItemApi("GetItemIconByID"), id)
                                        or ns.UNKNOWN_ICON,
                                }
                                byKey[key] = box
                                list[#list + 1] = box
                            end
                        end
                    end
                end
            end
        end
    end
    -- The open ones first: they need one click only.
    local ordered = {}
    for _, wanted in ipairs({ false, true }) do
        for _, box in ipairs(list) do
            if box.locked == wanted then ordered[#ordered + 1] = box end
        end
    end
    boxes = ordered
end

function Finder.Boxes() return boxes end

-- A slot can hold another item by the time of the click when the bags changed
-- in a fight, where this text cannot follow. So the text works out of combat only.
function Finder.BoxText(box)
    local use = "/use [nocombat] " .. box.bag .. " " .. box.slot
    if box.locked then return "/cast [nocombat] " .. ns.SpellName("pickLock") .. "\n" .. use end
    return use
end

-- At a vendor, the bank, a mailbox, a trade or the auction house a click on a bag
-- item sells it or moves it. No box may have a button there.
local function Busy()
    return next(busy) ~= nil
end

-- Takes an item off the lines for good (until ShowHidden).
function Finder.Hide(id)
    ns.db.finder.hidden[id] = true
    ns.Fire("SETTINGS")
end

function Finder.ShowHidden()
    ns.db.finder.hidden = {}
    ns.Fire("SETTINGS")
end

function Finder.HiddenCount()
    local count = 0
    for _ in pairs(ns.db.finder.hidden) do count = count + 1 end
    return count
end

---------------------------------------------------------------------------
-- The lines
---------------------------------------------------------------------------
-- What should be on the lines now.
local function Wanted()
    local db, list = ns.db.finder, {}
    if db.names then
        for i = 1, math.min(#db.targets, Finder.MAX_TARGETS) do
            local name = db.targets[i]
            list[#list + 1] = { kind = "target", name = name, text = Finder.TargetText(name) }
        end
    end
    if db.boxes and not Busy() then
        for i = 1, math.min(#boxes, Finder.MAX_BOXES) do
            list[#list + 1] = { kind = "box", name = boxes[i].name, box = boxes[i], text = Finder.BoxText(boxes[i]) }
        end
    end
    return list
end

local function BoxState(box)
    if InCombatLockdown() then return "after the fight", "grey" end
    if box.locked then return "unlock", "yellow" end
    return "open", "green"
end

-- Texts and colours of plain frames: this may run in a fight.
local function Paint()
    for _, row in ipairs(rows) do
        local entry = row.entry
        if entry then
            local word, colour
            if entry.kind == "box" then
                word, colour = BoxState(entry.box)
                row.icon:SetTexture(entry.box.icon)
                row.name:SetText(entry.name .. (entry.box.count > 1 and (" x" .. entry.box.count) or ""))
            else
                word, colour = Finder.TargetState(entry.name)
                -- Taken off the list in a fight: the line can only go afterwards.
                if not Finder.Find(entry.name) then word, colour = "removed", "grey" end
                row.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. MARK)
                row.name:SetText(entry.name)
            end
            colour = COLOURS[colour]
            row.state:SetText(word)
            row.state:SetTextColor(colour[1], colour[2], colour[3])
            row.bar:SetColorTexture(colour[1], colour[2], colour[3], word == "" and 0.3 or 0.95)
        end
    end
end

-- Everything the game protects. In combat it is put off until the fight is over.
local function Arrange()
    if not holder then return end
    if InCombatLockdown() then
        dirty = true
        return
    end
    dirty = false
    local db = ns.db.finder
    local list = Wanted()
    local size = db.size
    holder:SetSize(WIDTH, HEADER + #list * (size + GAP))
    holder:ClearAllPoints()
    holder:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
    for i, row in ipairs(rows) do
        local entry = list[i]
        row.entry = entry
        if entry then
            local y = -(HEADER + GAP + (i - 1) * (size + GAP))
            row.visual:SetSize(WIDTH, size)
            row.visual:ClearAllPoints()
            row.visual:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, y)
            row.icon:SetSize(size - 4, size - 4)
            row.button:SetSize(WIDTH, size)
            row.button:ClearAllPoints()
            row.button:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, y)
            if row.text ~= entry.text then
                -- The left button only: the right one takes the line away (Clicked).
                row.button:SetAttribute("type1", "macro")
                row.button:SetAttribute("macrotext1", entry.text)
                row.text = entry.text
            end
            row.visual:Show()
            row.button:Show()
        else
            row.visual:Hide()
            row.button:Hide()
        end
    end
    if db.shown and #list > 0 then holder:Show() else holder:Hide() end
end

-- A box is named by its slot, and a moment after it was opened its loot may lie in
-- that slot: a second quick click would drink or wear it. So a line loses its text
-- at once when it was clicked or its slot changed; the next look gives it a new one.
local function Disarm(row)
    if InCombatLockdown() or row.text == "" then return end
    row.button:SetAttribute("macrotext1", "")
    row.text = ""
end

local function DisarmMoved()
    for _, row in ipairs(rows) do
        local box = row.entry and row.entry.box
        if box then
            local info = ns.Call(Container("GetContainerItemInfo"), box.bag, box.slot)
            if type(info) ~= "table" or ns.Plain(info.itemID) ~= box.id then Disarm(row) end
        end
    end
end

-- Runs after the game's own work, for the press and for the release of the mouse
-- button. The release is the later one: by then the macro has run either way.
local function Clicked(self, mouse, down)
    local entry = self.row.entry
    if down or not entry then return end
    if mouse == "RightButton" then
        GameTooltip:Hide()
        if entry.kind == "target" then
            if Finder.Remove(entry.name) then ns.Say(entry.name .. " is off the list of targets.") end
        else
            Finder.Hide(entry.box.id)
            ns.Say(entry.name .. " will not be shown again. The Finder tab of /rh can bring it back.")
        end
    elseif mouse == "LeftButton" and entry.kind == "target" then
        ns.Soon("finder answer", 0.2, function()
            ReadAnswer(entry.name)
            Paint()
        end)
    elseif mouse == "LeftButton" then
        Disarm(self.row)
        ns.Soon("finder", 0.5, Finder.Rescan)
    end
end

-- The mouseover of a line: { text, colour } for each line of it.
function Finder.Tip(entry)
    local tip = {}
    local function add(text, colour) tip[#tip + 1] = { text = text, colour = colour or "white" } end
    add(entry.name, "yellow")
    if entry.kind == "target" then
        local word, colour = Finder.TargetState(entry.name)
        if word ~= "" then add(word, colour) end
        add("Click: target it. The line then says whether it is near.")
        add("Right click: take it off the list.", "grey")
    else
        if entry.box.locked then
            add("Click: pick the lock. The line then turns to \"open\".")
        else
            add("Click: open it.")
        end
        add("Out of combat only.", "grey")
        add("Right click: never show this item here.", "grey")
    end
    return tip
end

local function Tooltip(self)
    local entry = self.row.entry
    if not entry then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    for _, line in ipairs(Finder.Tip(entry)) do
        local colour = COLOURS[line.colour]
        GameTooltip:AddLine(line.text, colour[1], colour[2], colour[3], true)
    end
    GameTooltip:Show()
end

local function MakeRow(number)
    -- The picture is on a frame of its own, under the secure button.
    local visual = CreateFrame("Frame", nil, holder)
    local back = visual:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(visual)
    back:SetColorTexture(0, 0, 0, 0.65)
    local bar = visual:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT", visual, "TOPLEFT", 2, -2)
    bar:SetPoint("BOTTOMLEFT", visual, "BOTTOMLEFT", 2, 2)
    bar:SetWidth(3)
    local icon = visual:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("LEFT", visual, "LEFT", 7, 0)
    local state = visual:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    state:SetPoint("RIGHT", visual, "RIGHT", -5, 0)
    state:SetJustifyH("RIGHT")
    local name = visual:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    name:SetPoint("RIGHT", state, "LEFT", -4, 0)
    name:SetJustifyH("LEFT")
    -- One line: a long name is cut, the mouseover has it in full.
    if name.SetWordWrap then name:SetWordWrap(false) end

    local button = CreateFrame("Button", "RogueHelperFinder" .. number, holder, "SecureActionButtonTemplate")
    button:SetFrameLevel(visual:GetFrameLevel() + 2)
    -- Key down or key up, whichever the game is set to act on.
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetScript("PostClick", Clicked)
    button:SetScript("OnEnter", Tooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:Hide()
    visual:Hide()

    local row = { visual = visual, bar = bar, icon = icon, name = name, state = state, button = button }
    button.row = row
    rows[number] = row
end

local function CreateWindow()
    holder = CreateFrame("Frame", "RogueHelperFinder", UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)

    header = CreateFrame("Frame", nil, holder)
    header:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    header:SetHeight(HEADER)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if not ns.db.finder.locked and not InCombatLockdown() then holder:StartMoving() end
    end)
    header:SetScript("OnDragStop", function()
        holder:StopMovingOrSizing()
        -- By its top left corner, so that it grows downwards and the first lines
        -- stay where they are when a box comes or goes.
        local left, top = ns.Call(holder.GetLeft, holder), ns.Call(holder.GetTop, holder)
        local db = ns.db.finder
        if left and top then db.point, db.relPoint, db.x, db.y = "TOPLEFT", "BOTTOMLEFT", left, top end
        Finder.Update()
    end)
    local back = header:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(header)
    back:SetColorTexture(0, 0, 0, 0.8)
    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("LEFT", header, "LEFT", 5, 0)
    title:SetText("Finder")
    header.title = title

    -- "+": what the player has targeted goes on the list.
    local plus = CreateFrame("Button", nil, header)
    plus:SetSize(HEADER, HEADER)
    plus:SetPoint("RIGHT", header, "RIGHT", -2, 0)
    local sign = plus:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sign:SetPoint("CENTER")
    sign:SetText("+")
    plus:SetScript("OnClick", function()
        local name, problem = Finder.AddTarget()
        ns.Say(name and (name .. " is on the list of targets.") or (problem .. "."))
    end)
    plus:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Put my target on the list")
        GameTooltip:AddLine("By name: /rh target <name>, or the Finder tab of /rh.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    plus:SetScript("OnLeave", function() GameTooltip:Hide() end)
    header.plus, header.sign = plus, sign

    for i = 1, Finder.MAX_TARGETS + Finder.MAX_BOXES do MakeRow(i) end

    -- "seen 12s ago" and the answer to a click grow old by themselves.
    ticker = CreateFrame("Frame", nil, UIParent)
    local waited = 0
    ticker:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if waited < 0.5 then return end
        waited = 0
        if holder:IsShown() then Paint() end
    end)
end

local function Dress()
    local look = ns.Look()
    for _, row in ipairs(rows) do
        ns.StyleEdge(row.visual, look)
        ns.StyleText(row.name, look, "GameFontHighlightSmall", 12)
        ns.StyleText(row.state, look, "GameFontHighlightSmall", 12)
    end
    ns.StyleText(header.title, look, "GameFontNormalSmall", 12)
    ns.StyleText(header.sign, look, "GameFontNormalSmall", 12)
end

---------------------------------------------------------------------------
-- For the settings window and /rh status
---------------------------------------------------------------------------
function Finder.Update()
    if not holder then return end
    Arrange()
    Dress()
    Paint()
end

function Finder.Rescan()
    if not holder then return end
    Scan()
    Finder.Update()
end

function Finder.ResetPosition()
    local db = ns.db.finder
    db.point, db.relPoint, db.x, db.y = "TOP", "CENTER", ns.MIDDLE.finder[1], ns.MIDDLE.finder[2]
    ns.Fire("SETTINGS")
end

function Finder.Status()
    local db = ns.db.finder
    if not db.shown then return "finder: off" end
    local toOpen, toUnlock = 0, 0
    for _, box in ipairs(boxes) do
        if box.locked then toUnlock = toUnlock + box.count else toOpen = toOpen + box.count end
    end
    local text = "finder: " .. #db.targets .. " target(s) on the list" .. (db.names and "" or " (not shown)")
    if not db.boxes then
        text = text .. ", boxes not shown"
    else
        text = text .. ", " .. toOpen .. " to open, " .. toUnlock .. " to unlock"
        if not ns.Knows("pickLock") then text = text .. " (Pick Lock is not known)" end
        if Finder.HiddenCount() > 0 then text = text .. ", " .. Finder.HiddenCount() .. " item(s) hidden by you" end
        if Busy() then text = text .. "; boxes wait while " .. next(busy) .. " is open" end
    end
    if dirty then text = text .. "; a change waits for the end of the fight" end
    return text
end

---------------------------------------------------------------------------
-- Start-up
---------------------------------------------------------------------------
ns.On("START", function()
    -- The buttons are made out of combat. After a /reload in a fight they come
    -- when the fight is over.
    local function Begin()
        if holder or InCombatLockdown() then return end
        CreateWindow()
        for i = 1, 40 do
            local unit = "nameplate" .. i
            if ns.Call(UnitExists, unit) then plates[unit] = Notice(unit) end
        end
        Finder.Rescan()
    end
    Begin()

    local function Look()
        DisarmMoved()
        ns.Soon("finder", 0.3, Finder.Rescan)
    end
    ns.OnEvent("BAG_UPDATE_DELAYED", Look)
    ns.OnEvent("BAG_UPDATE", Look)
    ns.OnEvent("GET_ITEM_INFO_RECEIVED", Look)
    ns.OnEvent("ITEM_UNLOCKED", Look)
    ns.OnEvent("LOOT_CLOSED", Look)
    -- A picked lock changes the box in its slot; no bag event may tell of it.
    ns.OnEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
        if ns.Plain(unit) == "player" and ns.KeyOfSpellID(spellID) == "pickLock" then
            Look()
            C_Timer.After(1, Finder.Rescan)
        end
    end)

    for opened, closed in pairs({
        MERCHANT_SHOW = "MERCHANT_CLOSED", BANKFRAME_OPENED = "BANKFRAME_CLOSED", MAIL_SHOW = "MAIL_CLOSED",
        TRADE_SHOW = "TRADE_CLOSED", AUCTION_HOUSE_SHOW = "AUCTION_HOUSE_CLOSED",
    }) do
        local what = ({
            MERCHANT_SHOW = "a vendor", BANKFRAME_OPENED = "the bank", MAIL_SHOW = "the mailbox",
            TRADE_SHOW = "a trade", AUCTION_HOUSE_SHOW = "the auction house",
        })[opened]
        -- Without the second event the boxes would never come back.
        if ns.OnEvent(closed, function()
            busy[what] = nil
            Finder.Update()
        end) then
            ns.OnEvent(opened, function()
                busy[what] = true
                Finder.Update()
            end)
        end
    end

    ns.OnEvent("NAME_PLATE_UNIT_ADDED", function(_, unit)
        unit = ns.Plain(unit)
        if not unit then return end
        plates[unit] = Notice(unit)
        if holder then Paint() end
    end)
    ns.OnEvent("NAME_PLATE_UNIT_REMOVED", function(_, unit)
        unit = ns.Plain(unit)
        if not unit then return end
        if plates[unit] then seen[plates[unit]] = GetTime() end
        plates[unit] = nil
        if holder then Paint() end
    end)
    ns.OnEvent("UPDATE_MOUSEOVER_UNIT", function()
        if Notice("mouseover") and holder then Paint() end
    end)
    ns.OnEvent("PLAYER_TARGET_CHANGED", function()
        if Notice("target") and holder then Paint() end
    end)
    ns.OnEvent("PLAYER_REGEN_DISABLED", function() if holder then Paint() end end)
    ns.OnEvent("PLAYER_REGEN_ENABLED", function()
        if holder then Finder.Rescan() else Begin() end
    end)
    ns.On("SPELLS", Finder.Rescan)
    ns.On("SETTINGS", Finder.Rescan)
end)

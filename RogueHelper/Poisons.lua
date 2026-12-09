-- Poisons: two buttons for each weapon hand, one for its poison and one for
-- its stone (this game lets a weapon carry both). A click puts the chosen
-- item from the bags on that weapon. The click is the player's: the button
-- runs a small macro text (/use the item, /use the weapon slot), the way the
-- Easy Poisons addon does it. The addon only prepares that text.
--
-- The buttons are "secure": the game lets nobody change, show, hide or move
-- them in combat. Every such change waits for the end of the fight (`dirty`).

local _, ns = ...

local Poisons = {}
ns.Poisons = Poisons

local GAP = 4          -- between the two buttons of a pair
local PAIR_GAP = 10    -- between the poison pair and the stone pair
local HANDLE = 12      -- the strip to drag, shown while unlocked
local WARN_SECONDS = 300

Poisons.HANDS = {
    { key = "main", slot = 16, label = "Main hand" },
    { key = "off", slot = 17, label = "Off hand" },
}

-- The clicks a button knows. Each has a choice of its own, so one weapon can
-- get a poison on a click and a stone with a key held (this game lets a weapon
-- carry both). `store` is added to the hand's key in ns.db.poisons, `prefix`
-- is how a secure button names the held key in its attributes.
Poisons.WAYS = {
    { key = "click", label = "Click", store = "", prefix = "" },
    { key = "shift", label = "Shift + click", store = "Shift", prefix = "shift-" },
    { key = "ctrl", label = "Ctrl + click", store = "Ctrl", prefix = "ctrl-" },
}
local wayByKey = {}
for _, way in ipairs(Poisons.WAYS) do wayByKey[way.key] = way end

-- The second button of a hand, for its stone. Every click on it does the same,
-- so it has one choice, stored like a way to click: mainStone, offStone.
Poisons.STONE = { key = "stone", label = "Stone button", store = "Stone" }
wayByKey.stone = Poisons.STONE

-- What a hand can get. `part` says which of the two things a weapon carries it
-- is: its poison or its stone. `words` is what the item's English name contains.
-- `ids` are item numbers, best first: the poisons as the Easy Poisons addon
-- lists them, the stones from memory (not checked on this game version). An
-- item is known by its number or by its name, so a stone or a rank that is
-- missing here is still found on an English client.
Poisons.KINDS = {
    { key = "none", label = "Nothing" },
    { key = "instant", part = "poison", label = "Instant Poison", words = "instant poison",
        ids = { 21927, 8928, 8927, 8926, 6950, 6949, 6947 } },
    { key = "deadly", part = "poison", label = "Deadly Poison", words = "deadly poison",
        ids = { 22054, 22053, 20844, 8985, 8984, 2893, 2892 } },
    { key = "wound", part = "poison", label = "Wound Poison", words = "wound poison",
        ids = { 22055, 10922, 10921, 10920, 10918 } },
    { key = "crippling", part = "poison", label = "Crippling Poison", words = "crippling poison", ids = { 3776, 3775 } },
    { key = "mindNumbing", part = "poison", label = "Mind-numbing Poison", words = "numbing poison", ids = { 9186, 6951, 5237 } },
    { key = "anesthetic", part = "poison", label = "Anesthetic Poison", words = "anesthetic poison", ids = { 43237, 21835 } },
    { key = "sharpening", part = "stone", label = "Sharpening stone (edged weapons)", words = "sharpening stone",
        ids = { 23529, 23528, 18262, 12404, 7964, 2871, 2863, 2862, 23122 } },
    { key = "weight", part = "stone", label = "Weightstone (blunt weapons)", words = "weightstone",
        ids = { 28421, 28420, 12643, 7965, 3241, 3240, 3239 } },
}

local kindByKey, kindOfID, placeOfID = {}, {}, {}
for _, kind in ipairs(Poisons.KINDS) do
    kindByKey[kind.key] = kind
    for place, id in ipairs(kind.ids or {}) do
        kindOfID[id] = kind.key
        placeOfID[id] = #kind.ids - place + 1 -- higher is better
    end
end

local holder, handle, ticker
local hands = {}       -- [hand key] = the first button of the hand: { hand, button, visual, icon, time, count, charges, missing, texts }
local stones = {}      -- [hand key] = its stone button, the same parts and stone = true
local faces = {}       -- all four, in the order they are made
local found = {}       -- [kind key] = the best item of that kind in the bags: { id, name, count, icon, score }
local dirty = false    -- something is to be done to the secure buttons after the fight

---------------------------------------------------------------------------
-- The bags
---------------------------------------------------------------------------
local function Container(name)
    return (C_Container and C_Container[name]) or _G[name]
end

local function ItemApi(name)
    return (C_Item and C_Item[name]) or _G[name]
end

-- The item level as the game tells it: the higher rank has the higher level.
local function ItemLevel(id)
    local getInfo = ItemApi("GetItemInfo")
    if type(getInfo) ~= "function" then return 0 end
    local ok, _, _, _, level = pcall(getInfo, id)
    level = ok and ns.Plain(level) or nil
    return type(level) == "number" and level or 0
end

local function KindOf(id, name)
    if kindOfID[id] then return kindOfID[id] end
    if type(name) ~= "string" then return nil end
    local lower = string.lower(name)
    for _, kind in ipairs(Poisons.KINDS) do
        if kind.words and string.find(lower, kind.words, 1, true) then return kind.key end
    end
    return nil
end

-- Looks through the bags and keeps the best item of every kind. Returns true
-- when that changed anything.
local function Scan()
    local slotsOf, infoOf = Container("GetContainerNumSlots"), Container("GetContainerItemInfo")
    local items = {} -- [item ID] = { id, name, count, icon }
    if type(slotsOf) == "function" and type(infoOf) == "function" then
        for bag = 0, 4 do
            for slot = 1, ns.Call(slotsOf, bag) or 0 do
                local info = ns.Call(infoOf, bag, slot)
                if type(info) ~= "table" then info = {} end
                local id = ns.Plain(info.itemID) or ns.Call(Container("GetContainerItemID"), bag, slot)
                if type(id) == "number" then
                    local item = items[id]
                    if not item then
                        local link = ns.Plain(info.hyperlink)
                        local name = type(link) == "string" and string.match(link, "%[(.-)%]") or nil
                        name = name or ns.Call(ItemApi("GetItemNameByID"), id)
                        item = { id = id, name = name, count = 0, icon = ns.Plain(info.iconFileID) }
                        items[id] = item
                    end
                    local count = ns.Plain(info.stackCount)
                    item.count = item.count + (type(count) == "number" and count or 1)
                end
            end
        end
    end

    local best = {}
    for id, item in pairs(items) do
        local kind = KindOf(id, item.name)
        if kind then
            item.name = item.name or kindByKey[kind].label
            item.icon = item.icon or ns.Call(ItemApi("GetItemIconByID"), id) or ns.UNKNOWN_ICON
            item.score = ItemLevel(id) * 100 + (placeOfID[id] or 0)
            -- A Consecrated stone only works against undead: the last choice.
            if string.find(string.lower(item.name), "consecrated", 1, true) then item.score = item.score - 100000 end
            local now = best[kind]
            if not now or item.score > now.score or (item.score == now.score and id > now.id) then
                best[kind] = item
            end
        end
    end

    -- A kind the walk through the bags did not show: ask the game how many of
    -- each known item the player carries, best rank first. Easy Poisons has
    -- this second way too, so the first one must have failed somewhere.
    local countOf = ItemApi("GetItemCount")
    for _, kind in ipairs(Poisons.KINDS) do
        if kind.ids and not best[kind.key] then
            for _, id in ipairs(kind.ids) do
                local count = ns.Call(countOf, id)
                if type(count) == "number" and count > 0 then
                    best[kind.key] = {
                        id = id, count = count, score = 0,
                        name = ns.Call(ItemApi("GetItemNameByID"), id) or kind.label,
                        icon = ns.Call(ItemApi("GetItemIconByID"), id) or ns.UNKNOWN_ICON,
                    }
                    break
                end
            end
        end
    end

    local changed = false
    for _, kind in ipairs(Poisons.KINDS) do
        local old, new = found[kind.key], best[kind.key]
        if (old and old.id) ~= (new and new.id) or (old and old.count) ~= (new and new.count) then changed = true end
    end
    found = best
    return changed
end

-- The best item of a kind in the bags: { id, name, count, icon }, or nil.
function Poisons.Best(kind)
    return found[kind]
end

---------------------------------------------------------------------------
-- The weapons
---------------------------------------------------------------------------
-- What the game's own call says sits on a weapon. Returns nil when the game
-- does not tell, else true or false, the seconds left and the charges.
-- The global function, not C_Item's: that one does not give the charges here.
-- It tells one thing for a weapon. With a poison and a stone on it that was
-- the poison (click log of 2026-12-09), so Poisons.OnWeapon reads the tooltip too.
function Poisons.Coating(hand)
    if type(GetWeaponEnchantInfo) ~= "function" then return nil end
    local results = { pcall(GetWeaponEnchantInfo) }
    if not results[1] then return nil end
    local first = (hand.slot == 16) and 2 or 6
    local has = results[first]
    if ns.IsSecret(has) then return nil end
    if not has then return false end
    local milliseconds, charges = ns.Plain(results[first + 1]), ns.Plain(results[first + 2])
    local seconds = type(milliseconds) == "number" and milliseconds / 1000 or nil
    return true, seconds, type(charges) == "number" and charges or 0
end

local function HasWeapon(hand)
    return ns.Call(GetInventoryItemID, "player", hand.slot) ~= nil
end

-- "30" and "min" as seconds. nil for a word this list does not know.
local UNITS = { { "sec", 1 }, { "min", 60 }, { "h", 3600 }, { "d", 86400 } }
local function Seconds(number, unit)
    unit = string.lower(unit)
    for _, known in ipairs(UNITS) do
        if string.find(unit, known[1], 1, true) == 1 then return number * known[2] end
    end
    return nil
end

-- The lines of a worn weapon's tooltip about what is on it. The game writes
-- them like this (click log of 2026-12-09):
--     Sharpened +6 (30 min)
--     Instant Poison V (30 min) (150 |4Charge:Charges;)
-- Returns { poison = { name, seconds, charges }, stone = { name, seconds, charges } },
-- each only when its line is there, or nil when the tooltip cannot be read in
-- full (then it cannot say "nothing" either). A line without the word poison
-- counts as the stone: whatever else the game lets sit on a weapon for a time.
local function ReadTooltip(hand)
    local get = C_TooltipInfo and C_TooltipInfo.GetInventoryItem
    if type(get) ~= "function" then return nil end
    local ok, data = pcall(get, "player", hand.slot)
    if not ok or ns.IsSecret(data) or type(data) ~= "table" then return nil end
    local lines = data.lines
    if ns.IsSecret(lines) or type(lines) ~= "table" then return nil end
    local coats = {}
    -- The first line is the weapon's name.
    for i = 2, #lines do
        local line = lines[i]
        if ns.IsSecret(line) or type(line) ~= "table" then return nil end
        local text = line.leftText
        if ns.IsSecret(text) then return nil end
        if type(text) == "string" then
            local name, number, unit, rest = string.match(text, "^(.-) %((%d+) (%a+)%)(.*)$")
            if name and name ~= "" and (rest == "" or string.find(rest, "^ %(")) then
                local part = string.find(string.lower(name), "poison", 1, true) and "poison" or "stone"
                if not coats[part] then
                    coats[part] = {
                        name = name, seconds = Seconds(tonumber(number), unit),
                        charges = tonumber(string.match(rest, "%((%d+) ")) or 0,
                    }
                end
            end
        end
    end
    return coats
end

-- Everything on a weapon now: { poison = ..., stone = ... }. Each is a table
-- { name, seconds, charges } (name and seconds may be missing), false when that
-- part is surely not on the weapon, or nil when the game does not tell.
-- Returns nil when the game tells nothing at all.
function Poisons.OnWeapon(hand)
    local coats = ReadTooltip(hand)
    local has, seconds, charges = Poisons.Coating(hand)
    if not coats and has == nil then return nil end
    local on = {}
    if has == false then
        -- The call's plain "nothing" was right whenever the two were compared,
        -- and it guards against a tooltip line that only looks like a coating.
        on.poison, on.stone = false, false
    elseif coats then
        on.poison, on.stone = coats.poison or false, coats.stone or false
    end
    if has then
        -- The call knows the time to the second, the tooltip to the minute.
        -- Charges mark a poison: a stone had none.
        local part = (charges > 0) and "poison" or "stone"
        local other = (part == "poison") and "stone" or "poison"
        if not on[part] and on[other] then part = other end
        local coat = on[part] or { charges = 0 }
        coat.seconds = seconds or coat.seconds
        if charges > 0 then coat.charges = charges end
        on[part] = coat
    end
    return on
end

-- The kind the player chose for a hand and a way to click ("click" when the
-- way is left out, else "shift" or "ctrl"), or for its stone button ("stone").
function Poisons.Choice(hand, way)
    way = wayByKey[way or "click"]
    local key = way and ns.db.poisons[hand.key .. way.store]
    local kind = kindByKey[key]
    if not kind or (way == Poisons.STONE and kind.part ~= "stone") then return "none" end
    return key
end

function Poisons.Choose(hand, kind, way)
    way = wayByKey[way or "click"]
    if not way or not kindByKey[kind] then return end
    -- The stone button takes a stone or nothing.
    if way == Poisons.STONE and kind ~= "none" and kindByKey[kind].part ~= "stone" then return end
    ns.db.poisons[hand.key .. way.store] = kind
    ns.Fire("SETTINGS")
end

-- What a click on the hand's button does, as macro text ("stone" for its
-- stone button). "" when there is nothing to put on: no weapon, nothing
-- chosen, none in the bags, or a button that is not shown.
function Poisons.MacroText(hand, way)
    local db = ns.db.poisons
    local item = found[Poisons.Choice(hand, way)]
    if not db.shown or not item or not HasWeapon(hand) then return "" end
    if way == "stone" and not db.stones then return "" end
    local text = "/use item:" .. item.id .. "\n/use " .. hand.slot
    -- The game asks before it replaces what is on the weapon. This line presses
    -- "Yes" on that question, as Easy Poisons does.
    if db.confirm then text = text .. "\n/click StaticPopup1Button1" end
    return text
end

---------------------------------------------------------------------------
-- The buttons
---------------------------------------------------------------------------
local function Minutes(seconds)
    if seconds >= 3600 then return string.format("%.0fh", seconds / 3600) end
    if seconds >= 60 then return string.format("%dm", math.floor(seconds / 60)) end
    return string.format("%ds", math.floor(seconds))
end

-- The parts nobody protects: icon, time left, how many in the bags. This runs
-- in combat too. `on` is Poisons.OnWeapon of the button's hand.
-- The picture of a kind the bags do not hold: that of the best item of the
-- kind that the game knows. Only an answer is kept.
local kindIcons = {}
local function KindIcon(kind)
    if kindIcons[kind] then return kindIcons[kind] end
    for _, id in ipairs(kindByKey[kind].ids or {}) do
        local icon = ns.Call(ItemApi("GetItemIconByID"), id)
        if (type(icon) == "number" or type(icon) == "string") and icon ~= ns.UNKNOWN_ICON then
            kindIcons[kind] = icon
            return icon
        end
    end
    return ns.UNKNOWN_ICON
end

-- A picture that is not in colour is also a little darker.
local DIM = 0.7

local function PaintOne(parts, on)
    local hand = parts.hand
    local kind = "none"
    if parts.stone then
        kind = Poisons.Choice(hand, "stone")
    else
        -- The picture is of the plain click, or of the first click that has a choice.
        for _, way in ipairs(Poisons.WAYS) do
            if kind == "none" then kind = Poisons.Choice(hand, way.key) end
        end
    end
    local item = found[kind]
    local grey = true
    if kind == "none" then
        parts.icon:SetTexture(ns.UNKNOWN_ICON)
        parts.count:SetText("")
    elseif item then
        parts.icon:SetTexture(item.icon)
        parts.count:SetText(tostring(item.count))
        grey = false
    else
        parts.icon:SetTexture(KindIcon(kind))
        parts.count:SetText("|cffff40400|r")
    end

    parts.missing:SetText((not parts.stone and #Poisons.Missing(hand) > 0) and "|cffff4040!|r" or "")

    -- Each button tells about its own part of what the weapon carries: the
    -- stone button about the stone, the first button about what it pictures.
    local part = parts.stone and "stone" or kindByKey[kind].part or "poison"
    local coat = nil
    if on and HasWeapon(hand) then coat = on[part] end
    -- Surely not on the weapon: no word, the picture loses its colour and a
    -- red bar lies along its top, where the time would be.
    local bare = coat == false and kind ~= "none"
    if bare then parts.bare:Show() else parts.bare:Hide() end
    grey = grey or bare
    parts.icon:SetDesaturated(grey)
    parts.icon:SetVertexColor(grey and DIM or 1, grey and DIM or 1, grey and DIM or 1)
    if not coat then
        parts.time:SetText("")
        parts.charges:SetText("")
    else
        local text = coat.seconds and Minutes(coat.seconds) or ""
        if coat.seconds and coat.seconds < WARN_SECONDS then text = "|cffffd200" .. text .. "|r" end
        parts.time:SetText(text)
        parts.charges:SetText(coat.charges > 0 and tostring(coat.charges) or "")
    end
end

local function Paint()
    if not holder then return end
    for _, hand in ipairs(Poisons.HANDS) do
        local on = Poisons.OnWeapon(hand)
        PaintOne(hands[hand.key], on)
        if ns.db.poisons.stones then PaintOne(stones[hand.key], on) end
    end
end

-- One button at its place, with its macro texts. x to the right and y up from
-- the holder's top left corner. Out of combat only.
local function Place(parts, x, y, size, shown)
    parts.visual:SetSize(size, size)
    parts.visual:ClearAllPoints()
    parts.visual:SetPoint("TOPLEFT", holder, "TOPLEFT", x, y)
    parts.button:SetSize(size, size)
    parts.button:ClearAllPoints()
    parts.button:SetPoint("TOPLEFT", holder, "TOPLEFT", x, y)
    -- "shift-macrotext1" is the text for a left click with Shift held, as
    -- Easy Poisons names it. A click this list does not know (Alt, the
    -- right button, any key on a stone button) falls back to the plain
    -- "macrotext": the plain click. An empty text does nothing, so
    -- "Nothing" on Shift stays nothing.
    for _, way in ipairs(parts.stone and { Poisons.STONE } or Poisons.WAYS) do
        local text = Poisons.MacroText(parts.hand, way.key)
        if text ~= parts.texts[way.key] then
            if way.key == "click" or way.key == "stone" then
                parts.button:SetAttribute("type", "macro")
                parts.button:SetAttribute("type1", "macro")
                parts.button:SetAttribute("macrotext", text)
            end
            parts.button:SetAttribute((way.prefix or "") .. "macrotext1", text)
            parts.texts[way.key] = text
        end
    end
    if shown then
        parts.visual:Show()
        parts.button:Show()
    else
        parts.visual:Hide()
        parts.button:Hide()
    end
end

-- Everything the game protects: the macro text, the place, the size, shown
-- or not. In combat it is put off until the fight is over.
local function Arrange()
    if not holder then return end
    if InCombatLockdown() then
        dirty = true
        return
    end
    dirty = false
    local db = ns.db.poisons
    local size = db.size
    local pair = 2 * size + GAP
    -- The holder is as big as the poison pair and the stone pair sits outside
    -- it, to its right or (the tick "stones under the poisons") under it: the
    -- first two buttons stay where the player put them when the other two
    -- come, go or change sides. The edge that keeps the holder on the screen
    -- reaches over all four, and the strip to drag over what is under it.
    local under = db.stones and db.stack
    local reach = db.stones and not under and (PAIR_GAP + pair) or 0
    local drop = under and (GAP + size) or 0
    holder:SetSize(pair, size)
    holder:ClearAllPoints()
    holder:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
    -- Left, right, top, bottom: a positive number is to the right or up.
    if holder.SetClampRectInsets then pcall(holder.SetClampRectInsets, holder, 0, reach, 0, -drop) end
    holder:EnableMouse(not db.locked)
    handle:ClearAllPoints()
    handle:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", 0, 0)
    handle:SetPoint("BOTTOMRIGHT", holder, "TOPRIGHT", reach, 0)
    if db.locked then handle:Hide() else handle:Show() end
    for i, hand in ipairs(Poisons.HANDS) do
        local x = (i - 1) * (size + GAP)
        Place(hands[hand.key], x, 0, size, true)
        if db.stack then
            Place(stones[hand.key], x, -(size + GAP), size, db.stones)
        else
            Place(stones[hand.key], pair + PAIR_GAP + x, 0, size, db.stones)
        end
    end
    if db.shown then holder:Show() else holder:Hide() end
end

local TIP_COLOURS = {
    white = { 1, 1, 1 }, red = { 1, 0.25, 0.25 }, grey = { 0.6, 0.6, 0.6 }, green = { 0.4, 1, 0.4 },
    yellow = { 1, 0.82, 0.1 },
}
local function Tooltip(self)
    local hand = self.hand
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Rogue Helper: " .. string.lower(hand.label) .. (self.stone and ", stone" or ""))
    pcall(Poisons.Rescan)
    -- The title shows even when the rest fails, and then says why.
    local ok, lines = pcall(Poisons.Tip, hand, self.stone)
    if not ok then lines = { { text = "Could not read the settings: " .. tostring(lines), colour = "red" } } end
    for i = 1, #lines do
        local colour = TIP_COLOURS[lines[i].colour] or TIP_COLOURS.white
        GameTooltip:AddLine(lines[i].text, colour[1], colour[2], colour[3], true)
    end
    GameTooltip:Show()
end

local function CreateButtons()
    holder = CreateFrame("Frame", "RogueHelperPoisons", UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:RegisterForDrag("LeftButton")
    holder:SetScript("OnDragStart", function(self)
        if not InCombatLockdown() then self:StartMoving() end
    end)
    holder:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        local db = ns.db.poisons
        db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
    end)

    -- The buttons take the mouse themselves, so the strip above them is what
    -- the player drags. It is a plain frame: it may come and go in combat.
    handle = CreateFrame("Frame", nil, holder)
    handle:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", 0, 0)
    handle:SetPoint("BOTTOMRIGHT", holder, "TOPRIGHT", 0, 0)
    handle:SetHeight(HANDLE)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function() holder:GetScript("OnDragStart")(holder) end)
    handle:SetScript("OnDragStop", function() holder:GetScript("OnDragStop")(holder) end)
    local fill = handle:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(handle)
    fill:SetColorTexture(0, 0, 0, 0.7)
    local text = handle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("CENTER")
    text:SetText("drag")
    handle.text = text

    local function Make(hand, stone)
        -- The picture is on a frame of its own: the secure button below may
        -- paint its own textures over anything put on it.
        local visual = CreateFrame("Frame", nil, holder)
        local icon = visual:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(visual)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local time = visual:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        time:SetPoint("TOP", visual, "TOP", 0, -2)
        local count = visual:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        count:SetPoint("BOTTOMRIGHT", visual, "BOTTOMRIGHT", -2, 2)
        local charges = visual:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        charges:SetPoint("BOTTOMLEFT", visual, "BOTTOMLEFT", 2, 2)
        -- A red mark when a click is set to something the bags do not hold.
        local missing = visual:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        missing:SetPoint("LEFT", visual, "LEFT", 2, 0)
        -- The red bar of a weapon with nothing on it. Dress() gives it its place.
        local bare = visual:CreateTexture(nil, "ARTWORK", nil, 1)
        bare:SetColorTexture(0.95, 0.2, 0.2, 0.95)
        bare:Hide()

        local name = "RogueHelper" .. (stone and "Stone" or "Poison") .. (hand.key == "main" and "Main" or "Off")
        local button = CreateFrame("Button", name, holder, "SecureActionButtonTemplate")
        button:SetFrameLevel(visual:GetFrameLevel() + 2)
        -- Key down or key up, whichever the game is set to act on.
        button:RegisterForClicks("AnyDown", "AnyUp")
        button.hand, button.stone = hand, stone
        button:SetScript("OnEnter", Tooltip)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)

        local parts = {
            hand = hand, stone = stone,
            button = button, visual = visual, icon = icon, time = time, count = count, charges = charges,
            missing = missing, bare = bare,
            texts = {}, -- [way key] = the macro text now on the button
        }
        faces[#faces + 1] = parts
        button.face = parts
        return parts
    end
    for _, hand in ipairs(Poisons.HANDS) do hands[hand.key] = Make(hand, false) end
    for _, hand in ipairs(Poisons.HANDS) do stones[hand.key] = Make(hand, true) end

    -- The time on the weapons runs down by itself.
    ticker = CreateFrame("Frame", nil, UIParent)
    local waited = 0
    ticker:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if waited < 1 then return end
        waited = 0
        if ns.db.poisons.shown then pcall(Paint) end
    end)
end

---------------------------------------------------------------------------
-- For the settings window and /rh status
---------------------------------------------------------------------------
-- One thing on a weapon in words: "Instant Poison V, 29m left, 150 charges".
local function CoatText(coat, part)
    local text = coat.name or ("a " .. part)
    if coat.seconds then text = text .. ", " .. Minutes(coat.seconds) .. " left" end
    if coat.charges > 0 then text = text .. ", " .. coat.charges .. " charges" end
    return text
end

local PARTS = { "poison", "stone" }

-- Does a click of this hand ask for a poison (or a stone)? Only then is a
-- weapon without one worth a red line.
local function Wants(hand, part)
    for _, way in ipairs(Poisons.WAYS) do
        if kindByKey[Poisons.Choice(hand, way.key)].part == part then return true end
    end
    return part == "stone" and ns.db.poisons.stones and Poisons.Choice(hand, "stone") ~= "none"
end

-- What is on the weapon of a hand, exactly: a list of { text, colour }, one
-- line for the poison and one for the stone, by the names the game gives them.
local function WeaponLines(hand)
    local lines = {}
    local on = Poisons.OnWeapon(hand)
    if on == nil then
        lines[1] = { text = "The game does not tell what is on the weapon now.", colour = "grey" }
        return lines
    end
    for _, part in ipairs(PARTS) do
        local coat = on[part]
        if coat then
            local low = coat.seconds and coat.seconds < WARN_SECONDS
            lines[#lines + 1] = { text = "On the weapon now: " .. CoatText(coat, part), colour = low and "yellow" or "green" }
        end
    end
    if #lines == 0 and on.poison == false and on.stone == false then
        lines[1] = { text = "On the weapon now: nothing", colour = "red" }
        return lines
    end
    for _, part in ipairs(PARTS) do
        if on[part] == false and Wants(hand, part) then
            lines[#lines + 1] = { text = "No " .. part .. " on the weapon now", colour = "red" }
        end
    end
    return lines
end

-- A choice with what the bags hold of it: "Instant Poison V (20 in the bags)".
-- The second result is false when the bags hold none.
local function ChoiceText(kind)
    local item = found[kind]
    if item then return item.name .. " (" .. item.count .. " in the bags)", true end
    return kindByKey[kind].label, false
end

-- One hand in words: what the buttons will put on, and what is on now.
function Poisons.Describe(hand)
    local lines = {}
    local kind = Poisons.Choice(hand)
    local item = found[kind]
    if not HasWeapon(hand) then
        lines[1] = "No weapon in this hand."
        return lines
    end
    if kind == "none" then
        lines[1] = "Nothing chosen for this hand (/rh poisons)."
    elseif item then
        lines[1] = "A click puts " .. item.name .. " on the weapon (" .. item.count .. " in the bags)."
    else
        lines[1] = "No " .. kindByKey[kind].label .. " in the bags."
    end
    -- The clicks with a key held and the stone button, when they have a choice.
    local others = {}
    for i = 2, #Poisons.WAYS do others[#others + 1] = Poisons.WAYS[i] end
    if ns.db.poisons.stones then others[#others + 1] = Poisons.STONE end
    for _, way in ipairs(others) do
        local other = Poisons.Choice(hand, way.key)
        if other ~= "none" then
            local text, carried = ChoiceText(other)
            lines[#lines + 1] = way.label .. ": " .. (carried and (text .. ".") or ("no " .. text .. " in the bags."))
        end
    end
    local now = WeaponLines(hand)
    for i = 1, #now do
        local text = now[i].text
        if text == "On the weapon now: nothing" then text = "Nothing is on the weapon now" end
        if string.sub(text, -1) ~= "." then text = text .. "." end
        lines[#lines + 1] = text
    end
    return lines
end

-- What the clicks of a hand are set to and do not find in the bags: a list
-- of { way, kind }, empty when nothing is missing.
function Poisons.Missing(hand)
    local missing = {}
    for _, way in ipairs(Poisons.WAYS) do
        local kind = Poisons.Choice(hand, way.key)
        if kind ~= "none" and not found[kind] then
            missing[#missing + 1] = { way = way, kind = kindByKey[kind] }
        end
    end
    return missing
end

-- The mouseover of a weapon button (`stone`: of the hand's stone button):
-- every click with its choice, so the player can recall the settings, what is
-- missing in red, and what is on the weapon by name, poison and stone.
-- A list of { text, colour } with the colours white, red, grey, green and yellow.
function Poisons.Tip(hand, stone)
    local lines = {}
    if not HasWeapon(hand) then
        lines[#lines + 1] = { text = "No weapon in this hand.", colour = "red" }
    end
    local ways = stone and { { key = "stone", label = "Click" } } or Poisons.WAYS
    for _, way in ipairs(ways) do
        local kind = Poisons.Choice(hand, way.key)
        if kind == "none" then
            lines[#lines + 1] = { text = way.label .. ": nothing", colour = "grey" }
        else
            local text, carried = ChoiceText(kind)
            lines[#lines + 1] = { text = way.label .. ": " .. text .. (carried and "" or " - none in the bags"),
                colour = carried and "white" or "red" }
        end
    end
    -- What the bags hold and no click of this hand uses: a poison just made
    -- changes nothing on the button until a click is set to it.
    if not stone then
        local unused = {}
        for _, kind in ipairs(Poisons.KINDS) do
            local item = found[kind.key]
            local used = ns.db.poisons.stones and Poisons.Choice(hand, "stone") == kind.key
            for _, way in ipairs(Poisons.WAYS) do
                if Poisons.Choice(hand, way.key) == kind.key then used = true end
            end
            if item and not used then unused[#unused + 1] = item.name .. " (" .. item.count .. ")" end
        end
        if #unused > 0 then
            lines[#lines + 1] = { text = "In the bags, on no click of this hand: " .. table.concat(unused, ", "), colour = "yellow" }
        end
    end
    if HasWeapon(hand) then
        local now = WeaponLines(hand)
        for i = 1, #now do lines[#lines + 1] = now[i] end
    end
    lines[#lines + 1] = { text = "/rh poisons changes the choices.", colour = "grey" }
    return lines
end

-- True while a change to the buttons waits for the end of the fight.
function Poisons.Waiting() return dirty end

function Poisons.ResetPosition()
    local db = ns.db.poisons
    db.point, db.relPoint, db.x, db.y = "CENTER", "CENTER", ns.MIDDLE.poisons[1], ns.MIDDLE.poisons[2]
    ns.Fire("SETTINGS")
end

-- The look of the buttons (ns.Look). Only textures and texts of plain frames:
-- it may run in combat.
local function Dress()
    local look = ns.Look()
    for _, parts in ipairs(faces) do
        ns.StyleEdge(parts.visual, look)
        ns.StyleText(parts.time, look, "GameFontHighlightSmall", 12)
        ns.StyleText(parts.count, look, "GameFontHighlightSmall", 12)
        ns.StyleText(parts.charges, look, "GameFontNormalSmall", 12)
        ns.StyleText(parts.missing, look, "GameFontNormalLarge", 18)
        -- The red bar: inside the two lines of a look's edge, three screen pixels high.
        local pixel = ns.Pixel(parts.visual)
        parts.bare:ClearAllPoints()
        parts.bare:SetPoint("TOPLEFT", parts.visual, "TOPLEFT", 2 * pixel, -2 * pixel)
        parts.bare:SetPoint("TOPRIGHT", parts.visual, "TOPRIGHT", -2 * pixel, -2 * pixel)
        parts.bare:SetHeight(3 * pixel)
    end
    ns.StyleText(handle.text, look, "GameFontNormalSmall", 11)
end

function Poisons.Update()
    if not holder then return end
    Arrange()
    Dress()
    Paint()
end

-- Looks into the bags again, now. The game's bag events are the usual way;
-- this is for the moments the player looks (the mouse over a button, the
-- Poisons tab), so that a missed event cannot leave an old count standing.
-- Returns true when the bags hold something else than before.
function Poisons.Rescan()
    if not holder then return false end
    local changed = Scan()
    if changed then Poisons.Update() end
    return changed
end

---------------------------------------------------------------------------
-- Start-up
---------------------------------------------------------------------------
ns.On("START", function()
    -- The frames are made out of combat. After a /reload in a fight they come
    -- when the fight is over.
    local function Begin()
        if holder or InCombatLockdown() then return end
        Scan()
        CreateButtons()
        Poisons.Update()
        ns.Fire("POISONS")
    end
    Begin()

    local function BagsChanged()
        ns.Soon("poisons", 0.2, function()
            if not holder then return end
            local changed = Scan()
            Poisons.Update()
            if changed then ns.Fire("POISONS") end
        end)
    end
    -- Both events: the first comes once after a change, the second for each bag.
    -- A made or bought item must not wait for a /reload; the short wait in
    -- BagsChanged makes one look of however many events come.
    ns.OnEvent("BAG_UPDATE_DELAYED", BagsChanged)
    ns.OnEvent("BAG_UPDATE", BagsChanged)
    -- An item the game did not know by name yet (just made, just logged in).
    ns.OnEvent("GET_ITEM_INFO_RECEIVED", BagsChanged)
    -- A poison went on or ran out, or another weapon is in the hand.
    ns.OnEvent("UNIT_INVENTORY_CHANGED", function(_, unit)
        if ns.Plain(unit) ~= "player" then return end
        ns.Soon("coating", 0.2, function()
            Poisons.Update()
            ns.Fire("POISONS")
        end)
    end)
    ns.OnEvent("PLAYER_REGEN_ENABLED", function()
        if not holder then
            Begin()
        elseif dirty then
            Poisons.Update()
            ns.Fire("POISONS")
        end
    end)
    ns.On("WEAPONS", Poisons.Update)
    ns.On("SETTINGS", Poisons.Update)
end)

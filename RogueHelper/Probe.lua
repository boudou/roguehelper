-- Probe: finds out what an addon can read on WoW Forever. It does not change
-- anything; it only looks and writes down what it sees.
--
--   /rprobe   takes a sample now (out of combat, in stealth or in combat)
--
-- A sample is also taken 3 seconds into every fight. Each reading is saved as
-- a plain value, SECRET (the game hides it from addons), nil, or ERROR.
-- Everything lands in RogueProbeDB, which the game writes to disk on /reload
-- or logout:  WTF\Account\<account>\SavedVariables\RogueHelper.lua
--
-- This file works on its own: it uses nothing from the rest of the addon
-- except, when present, the talent summary.

local _, ns = ...

RogueProbeDB = RogueProbeDB or {}

local SPELLS = {
    "Sinister Strike", "Backstab", "Hemorrhage", "Shank", "Ghostly Strike", "Riposte",
    "Eviscerate", "Slice and Dice", "Rupture", "Death Mark", "Garrote", "Cheap Shot",
    "Ambush", "Premeditation", "Preparation", "Cold Blood", "Vanish", "Kick",
}
-- { label, unit, spell name, filter }
local AURAS = {
    { "buff Slice and Dice", "player", "Slice and Dice", "HELPFUL" },
    { "buff Ghostly Strike", "player", "Ghostly Strike", "HELPFUL" },
    { "my Garrote on target", "target", "Garrote", "HARMFUL|PLAYER" },
    { "my Rupture on target", "target", "Rupture", "HARMFUL|PLAYER" },
    { "my Death Mark on target", "target", "Death Mark", "HARMFUL|PLAYER" },
    { "Hemorrhage on target", "target", "Hemorrhage", "HARMFUL" },
}
-- Abilities that only become castable now and then; the probe notes whether
-- the game ever reported them castable outside stealth during a fight.
local WATCHED = { "Riposte", "Garrote", "Premeditation" }
local BUTTONS = { "ActionButton1", "MultiBarBottomLeftButton1", "EABButton1", "BT4Button1", "DominosActionButton1" }
local MAX_CASTS, MAX_SWAPS, MAX_WEAPONS = 120, 12, 30

local function IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

-- Turns any value into plain text without ever comparing or printing a secret.
local function Describe(v)
    if IsSecret(v) then return "SECRET" end
    if v == nil then return "nil" end
    if type(v) ~= "table" then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    local parts = {}
    for i = 1, #keys do
        local field = v[keys[i]]
        if IsSecret(field) or type(field) ~= "table" then
            parts[#parts + 1] = keys[i] .. "=" .. Describe(field)
        end
    end
    return "{ " .. table.concat(parts, ", ") .. " }"
end

-- "plain", "SECRET" or "nil": for values whose content is nobody's business (GUIDs).
local function Kind(v)
    if IsSecret(v) then return "SECRET" end
    if v == nil then return "nil" end
    return "plain " .. type(v)
end

-- Calls fn and describes what it returns (up to four values).
local function Read(fn, ...)
    if not fn then return "function missing" end
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok then return "ERROR: " .. Describe(a) end
    local text = Describe(a)
    if b ~= nil or c ~= nil or d ~= nil then
        text = text .. " | " .. Describe(b) .. " | " .. Describe(c) .. " | " .. Describe(d)
    end
    return text
end

-- A Step curve through the given { x, y } points, or nil and the reason.
local function StepCurve(points)
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType) then
        return nil, "this game version has no curves"
    end
    local ok, curve = pcall(function()
        local c = C_CurveUtil.CreateCurve()
        c:SetType(Enum.LuaCurveType.Step)
        for i = 1, #points do c:AddPoint(points[i][1], points[i][2]) end
        return c
    end)
    if ok then return curve end
    return nil, "ERROR: " .. Describe(curve)
end

local function Stamp()
    return date and date("%Y-%m-%d %H:%M:%S") or "?"
end

local function Push(list, limit, text)
    list[#list + 1] = text
    while #list > limit do table.remove(list, 1) end
end

-- Combo points as both functions report them: "on the player / on the target".
local function Points()
    local combo = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
    return Read(UnitPower, "player", combo) .. "/" .. Read(GetComboPoints, "player", "target")
end

-- Writes a line to the cast log a moment later, with the combo points before
-- and after: the game updates them shortly after the cast or the key press.
-- The same line again and again (a key pressed many times with no effect)
-- becomes one line with a count, or it would push everything else out.
local repeated = { what = nil, first = nil, count = 0 }
local function LogLater(text)
    local stamp, before = Stamp(), Points()
    C_Timer.After(0.4, function()
        local db = RogueProbeDB
        if type(db) ~= "table" or type(db.casts) ~= "table" then return end
        local what = text .. ", points " .. before .. " -> " .. Points()
        if what == repeated.what and #db.casts > 0 then
            repeated.count = repeated.count + 1
            db.casts[#db.casts] = repeated.first .. " (" .. repeated.count .. " times, the last at " .. stamp .. ")"
        else
            repeated.what, repeated.first, repeated.count = what, stamp .. " " .. what, 1
            Push(db.casts, MAX_CASTS, repeated.first)
        end
    end)
end

-- What GetWeaponEnchantInfo gives: for each hand has / milliseconds / charges / ID.
local function WeaponsNow()
    if not GetWeaponEnchantInfo then return "function missing" end
    local results = { pcall(GetWeaponEnchantInfo) }
    local parts = {}
    for i = 2, 9 do parts[#parts + 1] = Describe(results[i]) end
    return (results[1] and "" or "ERROR: ") .. table.concat(parts, " | ")
end

-- The lines of a worn weapon's tooltip that tell about a poison or a stone on
-- it: a time in brackets, charges, the word poison. The weapon's own first
-- line is left out. The Easy Poisons addon reads the weapon this way too.
local function CoatingLines(slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return "function missing" end
    local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
    if not ok then return "ERROR: " .. Describe(data) end
    if IsSecret(data) then return "SECRET" end
    if type(data) ~= "table" then return "no tooltip" end
    local lines = data.lines
    if IsSecret(lines) then return "SECRET lines" end
    if type(lines) ~= "table" then return "no lines" end
    local kept, hidden = {}, 0
    for i = 2, #lines do
        local line = lines[i]
        local text = nil
        if not IsSecret(line) and type(line) == "table" then text = line.leftText end
        if IsSecret(text) then
            hidden = hidden + 1
        elseif type(text) == "string" and (string.find(text, "%(%d+ %a+%)") or string.find(text, "harge", 1, true)
            or string.find(text, "oison", 1, true)) then
            kept[#kept + 1] = text
        end
    end
    return #lines .. " lines, " .. hidden .. " hidden, about a coating: "
        .. (#kept > 0 and table.concat(kept, " ; ") or "none")
end

-- A click on one of the weapon buttons (Poisons.lua): what the click was
-- set to, and what the bags and the weapons said before and five seconds
-- after (putting a poison on takes three). A count that went down means the
-- click used the item, whatever the game tells about the weapon.
-- The button hears the key go down and come up, and the game acts on one of
-- them. What was there before is read ahead of the first, the line is
-- written after the second: one line for a click.
local pending = {}
local function WeaponPress(button, mouse, down)
    local P = ns.Poisons
    if not P or not button.hand then return end
    if pending[button] and not down then return end
    local hand = button.hand
    local keys = {}
    if IsShiftKeyDown and IsShiftKeyDown() then keys[#keys + 1] = "shift" end
    if IsControlKeyDown and IsControlKeyDown() then keys[#keys + 1] = "ctrl" end
    if IsAltKeyDown and IsAltKeyDown() then keys[#keys + 1] = "alt" end
    local way = (#keys == 1 and keys[1] ~= "alt") and keys[1] or "click"
    -- A stone button does the same at every click.
    if button.stone then way = "stone" end
    local kind = P.Choice(hand, way)
    local item = P.Best(kind)
    local countOf = (C_Item and C_Item.GetItemCount) or GetItemCount
    local function Carried()
        return item and Read(countOf, item.id) or "-"
    end
    local text = string.gsub(P.MacroText(hand, way), "\n", " ; ")
    local line = Stamp() .. " " .. hand.key .. " hand" .. (button.stone and " stone" or "") .. ", " .. tostring(mouse)
        .. ", keys " .. (#keys > 0 and table.concat(keys, "+") or "none")
        .. ", choice " .. kind .. ", item " .. (item and tostring(item.id) or "none found")
        .. ", text [" .. text .. "], in combat " .. tostring(InCombatLockdown() and true or false)
    pending[button] = { line = line, carried = Carried(), weapons = WeaponsNow(), Carried = Carried }
end
local function WeaponClick(button, _, down)
    local db, before = RogueProbeDB, pending[button]
    if down or not before or type(db) ~= "table" then return end
    pending[button] = nil
    db.weapons = db.weapons or {}
    C_Timer.After(5, function()
        Push(db.weapons, MAX_WEAPONS, before.line .. ", carried " .. before.carried .. " -> " .. before.Carried()
            .. ", weapons " .. before.weapons .. " -> " .. WeaponsNow()
            .. ", tooltip after: " .. CoatingLines(button.hand.slot))
    end)
end

-- Listens on the weapon buttons once they exist. A listener changes nothing.
local watched = {}
local function WatchWeaponButtons()
    for _, name in ipairs({ "RogueHelperPoisonMain", "RogueHelperPoisonOff", "RogueHelperStoneMain", "RogueHelperStoneOff" }) do
        local button = _G[name]
        if button and not watched[name] and button.HookScript then
            watched[name] = true
            pcall(button.HookScript, button, "PreClick", function(self, mouse, down)
                pcall(WeaponPress, self, mouse, down)
            end)
            pcall(button.HookScript, button, "PostClick", function(self, mouse, down)
                pcall(WeaponClick, self, mouse, down)
            end)
        end
    end
end

-- Which action button was pressed, so the log shows what a macro did with a
-- press. Only in a fight or in stealth, or the log fills up with everything else.
local function Pressed(slot)
    if IsSecret(slot) or type(slot) ~= "number" then return end
    local okStealth, stealthed = pcall(IsStealthed)
    local hidden = okStealth and not IsSecret(stealthed) and stealthed
    if not InCombatLockdown() and not hidden then return end
    local what = Read(GetActionInfo, slot)
    local text = Read(C_ActionBar and C_ActionBar.GetActionText, slot)
    LogLater("pressed slot " .. slot .. " (" .. what .. "), text " .. text)
end

local function Sample(label, quiet)
    local power = (Enum and Enum.PowerType) or {}
    local energy, combo = power.Energy or 3, power.ComboPoints or 4
    local auras = C_UnitAuras or {}
    local spell = C_Spell or {}
    local scaleTo100 = CurveConstants and CurveConstants.ScaleTo100
    local lines = { "sampled " .. Stamp() }
    local function add(name, text) lines[#lines + 1] = name .. " = " .. text end

    -- The game and the character
    add("game version", Read(GetBuildInfo))
    add("talents", (ns and ns.Talents and ns.Talents.Summary and Describe(ns.Talents.Summary())) or "not read")
    local specInfo = C_SpecializationInfo or {}
    add("active talent group", Read(specInfo.GetActiveSpecGroup))
    add("stealthed", Read(IsStealthed))
    add("player in combat", Read(UnitAffectingCombat, "player"))

    -- What the game says it hides
    if C_Secrets then
        local names = {}
        for name, fn in pairs(C_Secrets) do
            if type(fn) == "function" and string.sub(name, 1, 6) == "Should" then names[#names + 1] = name end
        end
        table.sort(names)
        for i = 1, #names do
            -- A question about a unit needs the unit: without one it is a usage error.
            if string.find(names[i], "Unit", 1, true) then
                add("C_Secrets." .. names[i] .. "(target)", Read(C_Secrets[names[i]], "target"))
            else
                add("C_Secrets." .. names[i], Read(C_Secrets[names[i]]))
            end
        end
    else
        add("C_Secrets", "missing")
    end

    -- Energy and combo points
    add("energy UnitPower", Read(UnitPower, "player", energy))
    add("energy max", Read(UnitPowerMax, "player", energy))
    add("energy percent", Read(UnitPowerPercent, "player", energy, true, scaleTo100))
    add("combo UnitPower", Read(UnitPower, "player", combo))
    add("combo max", Read(UnitPowerMax, "player", combo))
    add("combo percent", Read(UnitPowerPercent, "player", combo, true, scaleTo100))
    add("combo GetComboPoints", Read(GetComboPoints, "player", "target"))

    -- Curves: the way the addon reads a hidden number. A SECRET result is a
    -- success here (the game did the work); an ERROR is not.
    local half, whyNot = StepCurve({ { 0, 0 }, { 0.5, 1 } })
    if half then
        add("step curve at 0.25 (expect 0)", Read(half.Evaluate, half, 0.25))
        add("step curve at 0.5 (expect 1)", Read(half.Evaluate, half, 0.5))
        add("step curve at 0.75 (expect 1)", Read(half.Evaluate, half, 0.75))
        add("energy through curve (1 from half)", Read(UnitPowerPercent, "player", energy, true, half))
        add("combo through curve (1 from 3 points)", Read(UnitPowerPercent, "player", combo, true, half))
        add("target health through curve (1 from half)", Read(UnitHealthPercent, "target", true, half))
        local counted = StepCurve({ { 0, 0 }, { 2.5, 1 } })
        local ok, points = pcall(GetComboPoints, "player", "target")
        if counted and ok then
            add("curve Evaluate(GetComboPoints) (1 from 3 points)", Read(counted.Evaluate, counted, points))
        end
    else
        add("step curve", whyNot)
    end

    -- The target
    add("target exists", Read(UnitExists, "target"))
    add("target attackable", Read(UnitCanAttack, "player", "target"))
    add("target health", Read(UnitHealth, "target"))
    add("target health max", Read(UnitHealthMax, "target"))
    add("target health percent", Read(UnitHealthPercent, "target", true, scaleTo100))
    -- What the weapon buttons read (Poisons.lua): for each hand has / milliseconds / charges / ID.
    add("GetWeaponEnchantInfo", WeaponsNow())
    add("weapon tooltip, main hand", CoatingLines(16))
    add("weapon tooltip, off hand", CoatingLines(17))
    WatchWeaponButtons()
    -- What the weapon buttons found in the bags, as item number x count, and what each click is set to.
    if ns.Poisons then
        local carried, clicks = {}, {}
        for _, kind in ipairs(ns.Poisons.KINDS) do
            local item = ns.Poisons.Best(kind.key)
            if item then carried[#carried + 1] = kind.key .. "=" .. tostring(item.id) .. " x " .. tostring(item.count) end
        end
        add("poisons in the bags", #carried > 0 and table.concat(carried, ", ") or "none found")
        for _, hand in ipairs(ns.Poisons.HANDS) do
            for _, way in ipairs(ns.Poisons.WAYS) do
                clicks[#clicks + 1] = hand.key .. " " .. way.key .. "=" .. ns.Poisons.Choice(hand, way.key)
            end
        end
        for _, hand in ipairs(ns.Poisons.HANDS) do
            clicks[#clicks + 1] = hand.key .. " stone=" .. ns.Poisons.Choice(hand, "stone")
        end
        clicks[#clicks + 1] = "stone buttons " .. (ns.db.poisons.stones and "shown" or "not shown")
            .. (ns.db.poisons.stack and ", under the poisons" or ", beside the poisons")
        add("poison clicks", table.concat(clicks, ", "))
    end
    local okGuid, guid = pcall(UnitGUID, "target")
    add("target GUID", okGuid and Kind(guid) or "ERROR")
    add("target classification", Read(UnitClassification, "target"))
    add("target level", Read(UnitLevel, "target"))
    -- For the aggro gauge: what it reads about a mob, here the target.
    add("player level", Read(UnitLevel, "player"))
    add("target reaction", Read(UnitReaction, "target", "player"))
    add("target in combat", Read(UnitAffectingCombat, "target"))
    add("threat on target (tanking | status | percent | raw)", Read(UnitDetailedThreatSituation, "player", "target"))
    add("threat situation", Read(UnitThreatSituation, "player", "target"))
    if ns.Aggro then
        local okAggro, problem = pcall(function()
            add("range checks on target (yards=answer)", ns.Aggro.Answers("target"))
            local low, high = ns.Aggro.Distance("target")
            add("distance to target", low and (low .. " to " .. tostring(high or "beyond every check")) or "not known")
            local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("target")
            if type(plate) == "table" then
                local _, whose = ns.Aggro.Anchor(plate)
                add("target nameplate", "there, gauge beside the health bar of " .. tostring(whose))
            else
                add("target nameplate", "none")
            end
            -- What the gauge would show for the target, or why nothing.
            local mode, detail = ns.Aggro.Mode("target")
            add("aggro gauge for the target", mode and (mode .. (detail and (", notices at " .. tostring(detail) .. " yards") or ""))
                or ("none: " .. tostring(detail)))
            add("aggro gauge", ns.Aggro.Status())
        end)
        if not okAggro then add("aggro gauge", "ERROR: " .. Describe(problem)) end
    end
    -- For the finder: is a name readable, which boxes were found, what the lines do.
    if ns.Finder then
        local okFinder, problem = pcall(function()
            add("finder", ns.Finder.Status())
            add("the game's word for a locked box", LOCKED)
            for _, box in ipairs(ns.Finder.Boxes()) do
                add("box in bag " .. box.bag .. " slot " .. box.slot,
                    "item " .. box.id .. (box.locked and ", locked" or ", to open"))
            end
        end)
        if not okFinder then add("finder", "ERROR: " .. Describe(problem)) end
    end
    -- For the fight-length rules: the group, the death of the target, what was learned.
    add("IsInGroup", Read(IsInGroup))
    add("IsInRaid", Read(IsInRaid))
    add("target dead or ghost", Read(UnitIsDeadOrGhost, "target"))
    local okFights, fightLines = pcall(function() return ns.isRogue and ns.Display.Fights() end)
    if okFights and type(fightLines) == "table" then
        for i, line in ipairs(fightLines) do add("fights " .. i, line) end
    end

    -- Buffs and debuffs
    for i = 1, #AURAS do
        local aura = AURAS[i]
        add(aura[1], Read(auras.GetAuraDataBySpellName, aura[2], aura[3], aura[4]))
    end
    add("player buff #1", Read(auras.GetAuraDataByIndex, "player", 1, "HELPFUL"))
    add("my debuff #1 on target", Read(auras.GetAuraDataByIndex, "target", 1, "HARMFUL|PLAYER"))

    -- Spells
    for i = 1, #SPELLS do
        local name = SPELLS[i]
        local known = spell.GetSpellInfo and spell.GetSpellInfo(name)
        if known then
            add(name .. " cooldown", Read(spell.GetSpellCooldown, name))
            add(name .. " cooldown object", Read(spell.GetSpellCooldownDuration, name))
            add(name .. " usable | no energy", Read(spell.IsSpellUsable, name))
            add(name .. " in range", Read(spell.IsSpellInRange, name, "target"))
        else
            add(name, "not known by this character")
        end
    end

    -- Action bars
    add("action bar page", Read(GetActionBarPage))
    add("bonus bar offset", Read(GetBonusBarOffset))
    for i = 1, #BUTTONS do
        local name = BUTTONS[i]
        local button = _G[name]
        if type(button) == "table" then
            add(name .. ".action", Describe(button.action))
            add(name .. " attribute action", Read(button.GetAttribute, button, "action"))
            local slot = button.action
            if not IsSecret(slot) and type(slot) == "number" then
                add(name .. " holds (GetActionInfo)", Read(GetActionInfo, slot))
                add(name .. " holds (C_ActionBar.GetActionInfo)", Read(C_ActionBar and C_ActionBar.GetActionInfo, slot))
                add(name .. " text", Read(C_ActionBar and C_ActionBar.GetActionText, slot))
            end
        else
            add(name, "no such button")
        end
    end

    -- Which of the functions that other sources mention exist on this client
    local function Has(name, value) add("exists: " .. name, value ~= nil and type(value) or "missing") end
    Has("issecretvalue", issecretvalue)
    Has("canaccessvalue", canaccessvalue)
    Has("scrubsecretvalues", scrubsecretvalues)
    Has("GetActionInfo", GetActionInfo)
    Has("UseAction", UseAction)
    Has("hooksecurefunc", hooksecurefunc)
    Has("C_ActionBar.GetActionInfo", C_ActionBar and C_ActionBar.GetActionInfo)
    Has("C_RestrictedActions", C_RestrictedActions)
    Has("C_Secrets.IsAuraVisible", C_Secrets and C_Secrets.IsAuraVisible)
    Has("C_Secrets.IsCooldownVisible", C_Secrets and C_Secrets.IsCooldownVisible)
    Has("C_CurveUtil.CreateCurve", C_CurveUtil and C_CurveUtil.CreateCurve)
    Has("Enum.LuaCurveType", Enum and Enum.LuaCurveType)
    Has("UnitPowerPercent", UnitPowerPercent)
    Has("UnitHealthPercent", UnitHealthPercent)
    Has("C_Spell.GetSpellCooldownDuration", spell.GetSpellCooldownDuration)

    -- What the "Bars and keys" tab needs (Layout.lua)
    Has("PlaceAction", PlaceAction)
    Has("PickupAction", PickupAction)
    Has("ClearCursor", ClearCursor)
    Has("GetCursorInfo", GetCursorInfo)
    Has("PickupMacro", PickupMacro)
    Has("C_Spell.PickupSpell", spell.PickupSpell)
    Has("C_Item.PickupItem", C_Item and C_Item.PickupItem)
    Has("PickupItem", PickupItem)
    Has("SetBinding", SetBinding)
    Has("GetBindingAction", GetBindingAction)
    Has("GetBindingName", GetBindingName)
    Has("SaveBindings", SaveBindings)
    Has("GetCurrentBindingSet", GetCurrentBindingSet)
    add("binding set in use (1 account, 2 character)", Read(GetCurrentBindingSet))
    add("active talent group", Read(C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup))
    -- Asked by name, which rank does the game answer with? 703 is Garrote rank 1.
    add("Garrote asked by name has spell ID", Read(function()
        local info = spell.GetSpellInfo(spell.GetSpellName(703))
        return info and info.spellID
    end))
    for _, key in ipairs({ "1", "Q", "E", "R", "F", "V", "G", "Z", "SHIFT-Q", "SHIFT-E", "SHIFT-F", "SHIFT-V", "SHIFT-G" }) do
        add("key " .. key .. " runs", Read(GetBindingAction, key))
    end

    -- Macros
    local consts = Constants and Constants.MacroConsts
    add("macro limits", consts and Describe(consts) or "Constants.MacroConsts missing")
    add("macros used (shared | character)", Read(GetNumMacros))
    -- Why the Macros tab says "differs": the exact place, byte by byte.
    if ns.Macros and ns.Macros.Difference then
        local ok, list = pcall(ns.Macros.List)
        for _, macro in ipairs(ok and list or {}) do
            add("macro " .. macro.name, ns.Macros.Difference(macro) or "same, byte for byte")
        end
    end

    RogueProbeDB.samples = RogueProbeDB.samples or {}
    RogueProbeDB.samples[label] = lines

    if not quiet then
        local hidden, errors = {}, 0
        for i = 1, #lines do
            if string.find(lines[i], "= SECRET", 1, true) then
                hidden[#hidden + 1] = (string.match(lines[i], "^(.-) = "))
            end
            if string.find(lines[i], "ERROR", 1, true) then errors = errors + 1 end
        end
        print("|cff33ff99Rogue Probe|r sample \"" .. label .. "\": " .. #lines .. " readings, "
            .. #hidden .. " hidden from addons, " .. errors .. " errors.")
        if #hidden > 0 then print("  hidden: " .. table.concat(hidden, ", ")) end
        print("  Type /reload to write the results to disk.")
    end
end

local function Situation()
    if InCombatLockdown() then return "in combat" end
    local ok, stealthed = pcall(IsStealthed)
    if ok and not IsSecret(stealthed) and stealthed then return "in stealth" end
    return "out of combat"
end

local frame = CreateFrame("Frame")
local announced = false
-- The handler is set before the events are registered, so none is missed.
frame:SetScript("OnEvent", function(_, event, ...)
    if type(RogueProbeDB) ~= "table" then RogueProbeDB = {} end
    local db = RogueProbeDB
    if event == "PLAYER_LOGIN" then
        -- Results of version 0.1 were stored differently: start clean.
        if db.format ~= 2 then
            for key in pairs(db) do db[key] = nil end
            db.format = 2
        end
        db.samples, db.casts, db.swaps, db.seen = db.samples or {}, db.casts or {}, db.swaps or {}, db.seen or {}
        db.weapons = db.weapons or {}
        -- The weapon buttons are made when the addon starts, a moment from now.
        C_Timer.After(2, WatchWeaponButtons)

    elseif event == "PLAYER_REGEN_DISABLED" then
        C_Timer.After(3, function()
            if not InCombatLockdown() then return end
            local ok, problem = pcall(Sample, "in combat", announced)
            if not ok then RogueProbeDB.sampleError = Describe(problem) end
            announced = true
        end)

    elseif event == "PLAYER_TARGET_CHANGED" then
        -- Combo points belong to the target: which function follows a swap?
        if not InCombatLockdown() or not db.swaps then return end
        C_Timer.After(0.2, function()
            local combo = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
            Push(db.swaps, MAX_SWAPS, Stamp() .. " after a target change: UnitPower=" .. Read(UnitPower, "player", combo)
                .. ", GetComboPoints=" .. Read(GetComboPoints, "player", "target")
                .. ", target exists=" .. Read(UnitExists, "target")
                .. ", attackable=" .. Read(UnitCanAttack, "player", "target")
                .. ", dead=" .. Read(UnitIsDeadOrGhost, "target"))
        end)

    elseif event == "SPELL_UPDATE_USABLE" then
        if not InCombatLockdown() or not db.seen then return end
        local isUsable = C_Spell and C_Spell.IsSpellUsable
        local okStealth, stealthed = pcall(IsStealthed)
        if not isUsable or not okStealth or IsSecret(stealthed) or stealthed then return end
        for i = 1, #WATCHED do
            local name = WATCHED[i]
            if not db.seen[name] then
                local ok, usable = pcall(isUsable, name)
                if ok and not IsSecret(usable) and usable == true then
                    db.seen[name] = "reported castable in combat outside stealth, " .. Stamp()
                end
            end
        end

    elseif db.casts then -- UNIT_SPELLCAST_SUCCEEDED
        local _, castGUID, spellID = ...
        local name = "?"
        if not IsSecret(spellID) and C_Spell and C_Spell.GetSpellName then
            local ok, found = pcall(C_Spell.GetSpellName, spellID)
            if ok and not IsSecret(found) and found then name = found end
        end
        LogLater("cast spellID=" .. Describe(spellID) .. " (" .. name .. "), castGUID " .. Kind(castGUID))
    end
end)

-- A hook that only listens: it runs after the game's own code and changes nothing.
if type(hooksecurefunc) == "function" and type(UseAction) == "function" then
    pcall(hooksecurefunc, "UseAction", function(slot)
        pcall(Pressed, slot)
    end)
end
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_TARGET_CHANGED")
frame:RegisterEvent("SPELL_UPDATE_USABLE")
frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

SLASH_ROGUEPROBE1 = "/rprobe"
SlashCmdList.ROGUEPROBE = function()
    local ok, problem = pcall(Sample, Situation(), false)
    if not ok then print("|cff33ff99Rogue Probe|r failed: " .. Describe(problem)) end
end

-- Macros: writes the macros that go well with the rotation, from the spells
-- the character knows.
--
-- Rules it keeps to:
--   * it only creates or changes macros whose name starts with "RH " - macros
--     you made yourself are never touched;
--   * nothing happens in combat (the game does not allow macro changes there);
--   * no /run or /console lines.
--
-- A macro cannot choose between abilities by combo points, energy or
-- cooldowns - the game does not allow that. What the game does allow:
--   * two /cast lines, when the first ability is "off the global cooldown"
--     (Cold Blood, Premeditation, Pick Pocket, Riposte);
--   * a choice by a held key or by stealth: /cast [mod:ctrl] A; B
--   * a fixed order, one ability per press: /castsequence A, B
-- Two normal abilities on two /cast lines do not work: a normal ability that
-- cannot be cast still stops the macro. Tested in game twice: "Ghostly Strike,
-- then Garrote" never cast Garrote, and "Ghostly Strike, then Hemorrhage" cast
-- nothing at all while Ghostly Strike was on cooldown (some 35 presses).
-- A /castsequence waits on a step that cannot be cast, so it is only used for
-- the two-step Ghostly Strike -> Garrote pair. That one works: seen in game in
-- two fights, Ghostly Strike on the first press and Garrote on the next.
--
-- Macros belong to the character, not to a talent set: with dual spec both sets
-- see the same macros. So a macro whose text depends on the talents carries the
-- difference in its name ("RH Hemorrhage" and "RH Sinister", not one "RH
-- Builder"). One name with two texts meant that each set overwrote the other's
-- macro, and the button of the other set cast the wrong thing or nothing.

local _, ns = ...

local Macros = {}
ns.Macros = Macros

local PREFIX = "RH "
local ICON = "INV_MISC_QUESTIONMARK" -- with this icon the macro shows the icon of its #showtooltip spell
local MAX_BODY = 255
local MAX_NAME = 16

local function Limits()
    local consts = Constants and Constants.MacroConsts
    return (consts and consts.MAX_ACCOUNT_MACROS) or MAX_ACCOUNT_MACROS or 120,
        (consts and consts.MAX_CHARACTER_MACROS) or MAX_CHARACTER_MACROS or 30
end

-- The name of an ability inside a macro name. It stays English in every game
-- language, so the macro is found again. Too long a name keeps its first word.
local function Short(key)
    local english = ns.spells[key].english
    if #(PREFIX .. english) > MAX_NAME then english = string.match(english, "^%S+") or english end
    return english
end

-- The macros that make sense for this character right now.
-- Each: { id, name, about, body, experimental, note }. "id" says what the macro
-- is for ("builder", "garrote" ...) and is the same on every build; the name may
-- differ. "experimental" says why a macro is not confirmed in game; "note" is a
-- catch worth knowing.
function Macros.List()
    local K, N = ns.Knows, ns.SpellName
    local options = ns.db.macros
    local rotation = ns.Rotations.current or ns.Rotations.Build()
    local builder = rotation.builder
    local list = {}

    local function Add(id, name, about, lines, experimental, note)
        local body = table.concat(lines, "\n")
        if #body <= MAX_BODY and #(PREFIX .. name) <= MAX_NAME then
            list[#list + 1] = {
                id = id, name = PREFIX .. name, about = about, body = body,
                experimental = experimental, note = note,
            }
        end
    end

    -- Named after its ability: each talent set keeps its own.
    Add("builder", Short(builder), N(builder) .. ", and starts auto-attack", {
        "#showtooltip " .. N(builder),
        "/startattack",
        "/cast " .. N(builder),
    })

    if K("riposte") then
        Add("riposte", "Riposte", "Riposte when a parry made it available, otherwise " .. N(builder), {
            "#showtooltip " .. N(builder),
            "/startattack",
            "/cast " .. N("riposte"),
            "/cast " .. N(builder),
        })
        -- Not marked experimental since 0.6.10: it works in game, both lines.
        -- Riposte is off the global cooldown, so the builder line still runs.
    end

    if K("ghostlyStrike") and K("garrote") then
        Add("ghostly", "Ghostly", "Ghostly Strike on the first press, Garrote on the second", {
            "#showtooltip",
            "/startattack",
            "/castsequence reset=target/combat/8 " .. N("ghostlyStrike") .. ", " .. N("garrote"),
        }, nil, "If Ghostly Strike misses, the button waits on Garrote: leave it alone for 8 seconds or change target.")
        Add("ghostlyCtrl", "Ghostly Ctrl", "Ghostly Strike; hold Ctrl for Garrote", {
            "#showtooltip",
            "/startattack",
            "/cast [mod:ctrl] " .. N("garrote") .. "; " .. N("ghostlyStrike"),
        })
    end

    for _, opener in ipairs({ "garrote", "cheapShot", "ambush" }) do
        if K(opener) then
            local lines = { "#showtooltip " .. N(opener) }
            local about = N(opener) .. " from stealth"
            local name = Short(opener)
            if options.premeditation and K("premeditation") then
                lines[#lines + 1] = "/cast [stealth] " .. N("premeditation")
                about = "Premeditation, then " .. about
                -- Only a talent set with Premeditation gets this line: its own name.
                name = name .. "+"
            end
            if options.pickPocket and K("pickPocket") then
                lines[#lines + 1] = "/cast [stealth] " .. N("pickPocket")
                about = about .. ", picking the pocket first"
            end
            lines[#lines + 1] = "/cast " .. N(opener)
            Add(opener, name, about, lines)
        end
    end

    if K("coldBlood") and K("eviscerate") then
        Add("coldBlood", "Cold Blood", "Cold Blood and Eviscerate in one press", {
            "#showtooltip " .. N("eviscerate"),
            "/cast " .. N("coldBlood"),
            "/cast " .. N("eviscerate"),
        })
    end

    if K("stealth") then
        Add("stealth", "Stealth", "Stealth that a second press does not cancel", {
            "#showtooltip " .. N("stealth"),
            "/cast [nostealth] " .. N("stealth"),
        })
    end

    if K("vanish") then
        Add("vanish", "Vanish", "stops auto-attack first, so the attack does not break stealth", {
            "#showtooltip " .. N("vanish"),
            "/stopattack",
            "/cast " .. N("vanish"),
        })
    end

    if K("kick") then
        Add("kick", "Kick", "kicks the enemy under the mouse, otherwise the target", {
            "#showtooltip " .. N("kick"),
            "/cast [@mouseover,harm,nodead][] " .. N("kick"),
        })
    end

    return list
end

-- The text of a macro as it counts. The game may give a text back with other
-- line ends, or with spaces or a line end after the last line, than it was
-- given: the same macro then looked different after every login.
function Macros.Clean(text)
    if type(text) ~= "string" then return nil end
    text = string.gsub(text, "\r\n?", "\n")
    text = string.gsub(text, "[ \t]+\n", "\n")
    text = string.gsub(text, "%s+$", "")
    return text
end

-- Does the macro at this index hold this text?
local function Holds(index, body)
    local now = Macros.Clean(ns.Call(GetMacroBody, index))
    return now ~= nil and now == Macros.Clean(body)
end

-- "missing", "current" (exists with this text) or "changed".
function Macros.Status(macro)
    local index = ns.Call(GetMacroIndexByName, macro.name) or 0
    if index == 0 then return "missing" end
    if Holds(index, macro.body) then return "current" end
    return "changed"
end

-- Where the text in the game differs from the wanted text, in words, for the
-- probe: nil when the two are the same byte for byte.
function Macros.Difference(macro)
    local index = ns.Call(GetMacroIndexByName, macro.name) or 0
    if index == 0 then return "missing" end
    local now = ns.Call(GetMacroBody, index)
    if type(now) ~= "string" then return "the game does not give the text" end
    if now == macro.body then return nil end
    local at = 1
    while at <= #now and at <= #macro.body and string.byte(now, at) == string.byte(macro.body, at) do at = at + 1 end
    local function Codes(text)
        local codes = {}
        for i = at, math.min(#text, at + 5) do codes[#codes + 1] = string.byte(text, i) end
        return #codes > 0 and table.concat(codes, " ") or "the end"
    end
    return "has " .. #now .. " bytes, wanted " .. #macro.body .. "; first difference at byte " .. at
        .. ": has " .. Codes(now) .. ", wanted " .. Codes(macro.body)
        .. (Holds(index, macro.body) and " (counts as the same)" or " (counts as different)")
end

-- The names of the "RH ..." macros in the game that are not in the list right
-- now: made for the other talent set, or by an older version. They stay.
function Macros.Others()
    local listed, names = {}, {}
    for _, macro in ipairs(Macros.List()) do listed[macro.name] = true end
    local maxAccount, maxCharacter = Limits()
    -- The game numbers shared macros from 1 and character macros after them.
    for index = 1, maxAccount + maxCharacter do
        local name = ns.Call(GetMacroInfo, index)
        if type(name) == "string" and string.sub(name, 1, #PREFIX) == PREFIX and not listed[name] then
            listed[name] = true
            names[#names + 1] = name
        end
    end
    table.sort(names)
    return names
end

-- An "RH ..." macro that the list does not use and that holds exactly the text
-- of this one, while this one does not exist yet: its name, or nil. That is a
-- macro an older version wrote under another name ("RH Builder"). Renaming it
-- needs no free slot, and the game keeps a renamed macro on its button.
function Macros.OldName(macro)
    if (ns.Call(GetMacroIndexByName, macro.name) or 0) > 0 then return nil end
    local others = Macros.Others()
    for i = 1, #others do
        local index = ns.Call(GetMacroIndexByName, others[i]) or 0
        if index > 0 and Holds(index, macro.body) then return others[i] end
    end
    return nil
end

-- Free slots: character macros, account macros.
function Macros.FreeSlots()
    local maxAccount, maxCharacter = Limits()
    local ok, account, character = pcall(GetNumMacros)
    if not ok or type(account) ~= "number" or type(character) ~= "number" then return 0, 0 end
    return maxCharacter - character, maxAccount - account
end

local function Blocked()
    if InCombatLockdown() then
        ns.Say("macros cannot be changed in combat.")
        return true
    end
    return false
end

-- Creates the macro, or rewrites it when it already exists, or renames an old
-- "RH ..." macro with the same text. Returns true when done, and the old name
-- after a rename.
function Macros.Save(macro, quiet)
    if Blocked() then return false end
    if string.sub(macro.name, 1, #PREFIX) ~= PREFIX then return false end
    local index = ns.Call(GetMacroIndexByName, macro.name) or 0
    if index > 0 then
        EditMacro(index, nil, nil, macro.body)
        if not quiet then ns.Say("updated the macro \"" .. macro.name .. "\".") end
        return true
    end
    local old = Macros.OldName(macro)
    local oldIndex = old and ns.Call(GetMacroIndexByName, old) or 0
    if oldIndex > 0 then
        pcall(EditMacro, oldIndex, macro.name, nil, macro.body)
        -- Read back: when the game did not take the new name, make a new macro.
        if (ns.Call(GetMacroIndexByName, macro.name) or 0) > 0 then
            ns.Fire("RENAMED", old, macro.name)
            if not quiet then
                ns.Say("renamed the macro \"" .. old .. "\" to \"" .. macro.name .. "\". It stays on its button.")
            end
            return true, old
        end
    end
    local freeCharacter, freeAccount = Macros.FreeSlots()
    if freeCharacter <= 0 and freeAccount <= 0 then
        ns.Say("no free macro slot for \"" .. macro.name .. "\". Delete a macro you do not use (/macro) and try again.")
        return false
    end
    local ok, problem = pcall(CreateMacro, macro.name, ICON, macro.body, freeCharacter > 0)
    if not ok then
        ns.Say("the game refused to create \"" .. macro.name .. "\": " .. tostring(problem))
        return false
    end
    if not quiet then
        ns.Say("created the macro \"" .. macro.name .. "\". Drag it to a bar with the Pick up button or from /macro.")
    end
    return true
end

-- Creates or updates every macro of the list. Returns how many were written.
function Macros.SaveAll()
    if Blocked() then return 0 end
    local written, renamed = 0, {}
    for _, macro in ipairs(Macros.List()) do
        if Macros.Status(macro) ~= "current" then
            local done, old = Macros.Save(macro, true)
            if done then written = written + 1 end
            if old then renamed[#renamed + 1] = old .. " is now " .. macro.name end
        end
    end
    ns.Say(written .. " macro(s) written. Open the Macros tab (/rh) to put them on a bar.")
    if #renamed > 0 then ns.Say("renamed, not made new: " .. table.concat(renamed, ", ") .. ".") end
    return written
end

-- Puts the macro on the mouse cursor, ready to drop on an action bar.
function Macros.Pickup(macro)
    if Blocked() then return end
    if Macros.Status(macro) == "missing" then
        ns.Say("create \"" .. macro.name .. "\" first.")
        return
    end
    PickupMacro(macro.name)
end

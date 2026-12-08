-- Layout: proposes which ability goes on which action button and which key
-- presses it, and writes that when the player asks for it.
--
-- Rules it keeps to:
--   * nothing changes until the player presses a button of the "Bars and
--     keys" tab, and nothing changes in combat (the game does not allow it);
--   * only the buttons and keys of the list are written, and only the lines
--     the player left ticked;
--   * what a button held and what a key did is stored first, so both can be
--     put back;
--   * a button holding something the addon could not put back stays as it is;
--   * a line marked "mine" keeps what the player had on that button: that is
--     the plan for it then, and the key of the line still goes to it;
--   * the ticks belong to the talent group, as the bars do;
--   * after every change the game is asked again: only what it shows counts.
--
-- The action slots, as seen in game (docs/REFERENCES.md, section 6):
--   main bar, page 1     slots 1-12    commands ACTIONBUTTON1-12
--   main bar in stealth  slots 73-84   the same buttons and keys
--   bottom left bar      slots 61-72   commands MULTIACTIONBAR1BUTTON1-12

local _, ns = ...

local Layout = {}
ns.Layout = Layout

local MAIN_KEYS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }
local SECOND_KEYS = { "Q", "E", "R", "F", "SHIFT-Q", "SHIFT-E", "SHIFT-F", "V", "SHIFT-V", "Z", "G", "SHIFT-G" }

local BARS = {
    main    = { title = "main", offset = 0, command = "ACTIONBUTTON", keys = MAIN_KEYS },
    stealth = { title = "in stealth", offset = 72, command = "ACTIONBUTTON", keys = MAIN_KEYS },
    second  = { title = "second", offset = 60, command = "MULTIACTIONBAR1BUTTON", keys = SECOND_KEYS },
}

---------------------------------------------------------------------------
-- The proposal
---------------------------------------------------------------------------
-- Each line: { id, bar, index, slot, key, command, spell, macro }.
-- `macro` is one of the addon's own macros (Macros.List) or nil; `spell` is
-- what the button casts, and what goes there when the macro cannot be made.
-- A macro is asked for by what it is for ("builder"): its name differs per build.
function Layout.List()
    local K = ns.Knows
    local rotation = ns.Rotations.current or ns.Rotations.Build()
    local macros = {}
    for _, macro in ipairs(ns.Macros.List()) do macros[macro.id] = macro end
    local rows = {}

    local function Add(barKey, index, spell, macroID)
        local bar = BARS[barKey]
        if not spell or not K(spell) or index > #bar.keys then return end
        rows[#rows + 1] = {
            id = barKey .. index, bar = barKey, index = index, slot = bar.offset + index,
            key = bar.keys[index], command = bar.command .. index,
            spell = spell, macro = macroID and macros[macroID] or nil,
        }
    end

    -- One after the other, with no gap for an ability the character lacks.
    local function Pack(barKey, list)
        local index = 0
        for i = 1, #list do
            local spell = list[i][1]
            if spell and K(spell) then
                index = index + 1
                Add(barKey, index, spell, list[i][2])
            end
        end
    end

    -- Keys 1, 2, 3...: what the rotation asks for most, the builder first.
    Pack("main", {
        { rotation.builder, "builder" }, { "shank" }, { "eviscerate" }, { "deathMark" }, { "rupture" },
        { "riposte" }, { "bladeFlurry" }, { "adrenalineRush" }, { "coldBlood" }, { "exposeArmor" },
    })

    -- In stealth the main bar shows other buttons: the opener first.
    if K("stealth") then
        local opener = rotation.opener
        local list = {}
        if opener then list[1] = { opener, opener } end
        for _, other in ipairs({ "garrote", "cheapShot", "ambush" }) do
            -- Ambush needs a dagger in the main hand.
            if other ~= opener and (other ~= "ambush" or ns.weapons.mainDagger) then
                list[#list + 1] = { other }
            end
        end
        list[#list + 1] = { "sap" }
        list[#list + 1] = { "premeditation" }
        list[#list + 1] = { "pickPocket" }
        Pack("stealth", list)
    end

    -- The second bar keeps fixed places, so a key means the same on every build.
    local pair = K("ghostlyStrike") and K("garrote")
    Add("second", 1, "sliceAndDice")
    Add("second", 2, "ghostlyStrike", pair and "ghostly" or nil)
    Add("second", 3, "kick", "kick")
    Add("second", 4, "gouge")
    Add("second", 5, "kidneyShot")
    -- Garrote alone, for when the two-step macro waits on its second step.
    if pair then Add("second", 6, "garrote") end
    Add("second", 7, "blind")
    Add("second", 8, "vanish", "vanish")
    Add("second", 9, "preparation")
    Add("second", 10, "feint")
    Add("second", 11, "sprint")
    Add("second", 12, "evasion")

    return rows
end

-- Bars are kept per talent group, because each group has its own bars.
local function Group()
    local spec = C_SpecializationInfo
    return ns.Call(spec and spec.GetActiveSpecGroup) or ns.Call(GetActiveTalentGroup) or 1
end

-- The player's marks on the lines of the tab, for the active talent group:
-- ns.db.layout[name][group][line].
local function Marks(name)
    local layout = ns.db.layout
    if type(layout[name]) ~= "table" then layout[name] = {} end
    local all = layout[name]
    -- Before 0.5.0 the ticks were one list for both groups ([line] = true).
    -- Both groups start with them.
    local old
    for line, value in pairs(all) do
        if value == true then
            old = old or {}
            old[#old + 1] = line
        end
    end
    if old then
        for group = 1, 2 do
            if type(all[group]) ~= "table" then all[group] = {} end
            for i = 1, #old do all[group][old[i]] = true end
        end
        for i = 1, #old do all[old[i]] = nil end
    end
    local group = Group()
    if type(all[group]) ~= "table" then all[group] = {} end
    return all[group]
end

-- A line the player unticked is left alone by every button of the tab.
function Layout.Skipped(row)
    return Marks("skip")[row.id] == true
end

function Layout.SetSkipped(row, skipped)
    Marks("skip")[row.id] = skipped and true or nil
end

-- What the player keeps on the button of this line in place of the proposal
-- (a reading, as Layout.Read gives it), or nil.
function Layout.Mine(row)
    local content = Marks("mine")[row.id]
    if type(content) == "table" and type(content.kind) == "string" then return content end
end

---------------------------------------------------------------------------
-- Words for the tab
---------------------------------------------------------------------------
function Layout.KeyText(key)
    return (string.gsub(key, "SHIFT%-", "Shift+"))
end

function Layout.Where(row)
    return BARS[row.bar].title .. " " .. row.index
end

-- What the addon proposes for the line.
function Layout.Proposed(row)
    if not row.macro then return ns.SpellName(row.spell) end
    if ns.Macros.Status(row.macro) == "missing" then
        -- An old macro with the same text gets the new name: no new macro needed.
        return row.macro.name .. (ns.Macros.OldName(row.macro) and " (rename)" or " (new macro)")
    end
    return row.macro.name
end

-- The plan for the line: the player's own choice when the line is marked "mine".
function Layout.Wanted(row)
    local mine = Layout.Mine(row)
    if mine then return "yours: " .. Layout.Describe(mine) end
    return Layout.Proposed(row)
end

function Layout.CommandText(command)
    if command == nil then return "cannot be read" end
    if command == "" then return "nothing" end
    return ns.Call(GetBindingName, command) or command
end

---------------------------------------------------------------------------
-- Reading a button
---------------------------------------------------------------------------
local function PickupItemFunction()
    return (C_Item and C_Item.PickupItem) or PickupItem
end

-- { kind = "empty" | "spell" | "macro" | "item" | "other" | "unknown", id, name }
function Layout.Read(slot)
    local ok, kind, id = pcall(GetActionInfo, slot)
    if not ok or ns.IsSecret(kind) or ns.IsSecret(id) then return { kind = "unknown" } end
    if kind == nil then return { kind = "empty" } end
    if kind == "spell" and type(id) == "number" then return { kind = "spell", id = id } end
    if kind == "item" and type(id) == "number" then return { kind = "item", id = id } end
    if kind == "macro" then
        -- The number the game gives for a macro button is the spell the macro
        -- would cast, not the macro. Its name is the button's text.
        local name = ns.Call((C_ActionBar and C_ActionBar.GetActionText) or GetActionText, slot)
        if type(name) == "string" and name ~= "" then return { kind = "macro", name = name } end
    end
    return { kind = "other" }
end

local function SpellNameOfID(id)
    return ns.Call(C_Spell and C_Spell.GetSpellName, id)
end

function Layout.Describe(content)
    if content.kind == "empty" then return "empty" end
    if content.kind == "spell" then return SpellNameOfID(content.id) or ("spell " .. content.id) end
    if content.kind == "macro" then return "macro " .. content.name end
    if content.kind == "item" then
        return ns.Call(C_Item and C_Item.GetItemNameByID, content.id) or "an item"
    end
    if content.kind == "unknown" then return "cannot be read" end
    return "something else"
end

-- Two readings of a button that mean the same thing. Two ranks of a spell count as one.
local function Same(a, b)
    if a.kind ~= b.kind then return false end
    if a.kind == "spell" then
        if a.id == b.id then return true end
        local name = SpellNameOfID(a.id)
        return name ~= nil and name == SpellNameOfID(b.id)
    end
    if a.kind == "macro" then return a.name == b.name end
    if a.kind == "item" then return a.id == b.id end
    return a.kind == "empty"
end

local function CanPutBack(content)
    local kind = content.kind
    if kind == "empty" or kind == "spell" or kind == "macro" then return true end
    return kind == "item" and PickupItemFunction() ~= nil
end

-- A missing macro can be made: there is a free slot, or an old macro to rename.
local function CanMake(macro)
    local freeCharacter, freeAccount = ns.Macros.FreeSlots()
    return freeCharacter > 0 or freeAccount > 0 or ns.Macros.OldName(macro) ~= nil
end

local function HoldsWanted(row, content)
    local mine = Layout.Mine(row)
    if mine then return Same(content, mine) end
    if content.kind == "macro" then
        return row.macro ~= nil and content.name == row.macro.name
    end
    return content.kind == "spell" and ns.KeyOfSpellID(content.id) == row.spell
end

-- "same": the button holds it already. "differs": filling the bars changes it.
-- "kept": it holds something the addon could not put back, so it stays.
function Layout.SlotStatus(row, content)
    content = content or Layout.Read(row.slot)
    if HoldsWanted(row, content) then
        if Layout.Mine(row) or content.kind == "macro" or not row.macro then return "same" end
        -- The plain spell where a macro was meant is as good as it gets when
        -- the macro does not exist and there is no room to create it.
        if ns.Macros.Status(row.macro) == "missing" and not CanMake(row.macro) then return "same" end
        return "differs"
    end
    if not CanPutBack(content) then return "kept" end
    return "differs"
end

-- "Mine" on: what the button holds now becomes the plan for this line, for
-- these talents. Off: the proposal again. Nothing on the bars changes here.
-- Returns false, with the reason in chat, when the button cannot be taken.
function Layout.SetMine(row, on)
    local marks = Marks("mine")
    if not on then
        marks[row.id] = nil
        return true
    end
    local content = Layout.Read(row.slot)
    if content.kind == "empty" then
        ns.Say("the button " .. Layout.Where(row) .. " is empty: nothing to keep. Untick the line to leave it empty.")
        return false
    end
    if not CanPutBack(content) then
        ns.Say("the button " .. Layout.Where(row) .. " holds " .. Layout.Describe(content)
            .. ", which the addon could not put back. It is left alone anyway.")
        return false
    end
    marks[row.id] = { kind = content.kind, id = content.id, name = content.name }
    return true
end

---------------------------------------------------------------------------
-- Reading a key
---------------------------------------------------------------------------
-- The command the key runs now: "" for none, nil when the game does not say.
function Layout.KeyNow(row)
    local command = ns.Call(GetBindingAction, row.key)
    if type(command) == "string" then return command end
end

function Layout.KeyStatus(row)
    return Layout.KeyNow(row) == row.command and "same" or "differs"
end

---------------------------------------------------------------------------
-- What was there before
---------------------------------------------------------------------------
-- Returns: the buttons of this talent group [slot] = reading, the keys [key] = command.
local function Backup()
    local db = ns.db
    if type(db.undo) ~= "table" then db.undo = {} end
    local who = ns.Call(UnitGUID, "player") or "player"
    if type(db.undo[who]) ~= "table" then db.undo[who] = {} end
    local mine = db.undo[who]
    if type(mine.bars) ~= "table" then mine.bars = {} end
    if type(mine.keys) ~= "table" then mine.keys = {} end
    local group = Group()
    if type(mine.bars[group]) ~= "table" then mine.bars[group] = {} end
    return mine.bars[group], mine.keys
end

function Layout.CanUndoBars()
    return next((Backup())) ~= nil
end

function Layout.CanUndoKeys()
    local _, keys = Backup()
    return next(keys) ~= nil
end

---------------------------------------------------------------------------
-- What the game must offer
---------------------------------------------------------------------------
local function FirstMissing(list)
    for i = 1, #list, 2 do
        if type(list[i + 1]) ~= "function" then
            return "this game version has no " .. list[i] .. ": the addon cannot do this here."
        end
    end
end

-- nil when the bars can be filled, otherwise the reason in words.
function Layout.BarsProblem()
    return FirstMissing({
        "GetActionInfo", GetActionInfo, "GetCursorInfo", GetCursorInfo, "ClearCursor", ClearCursor,
        "PlaceAction", PlaceAction, "PickupAction", PickupAction, "PickupMacro", PickupMacro,
        "C_Spell.PickupSpell", C_Spell and C_Spell.PickupSpell,
    })
end

function Layout.KeysProblem()
    return FirstMissing({
        "GetBindingAction", GetBindingAction, "SetBinding", SetBinding,
        "SaveBindings", SaveBindings, "GetCurrentBindingSet", GetCurrentBindingSet,
    })
end

-- How many buttons and how many keys the two "apply" buttons would change.
function Layout.Pending()
    local bars, keys, seen = 0, 0, {}
    for _, row in ipairs(Layout.List()) do
        if not Layout.Skipped(row) then
            if Layout.SlotStatus(row) == "differs" then bars = bars + 1 end
            if not seen[row.key] then
                seen[row.key] = true
                if Layout.KeyNow(row) ~= nil and Layout.KeyStatus(row) == "differs" then keys = keys + 1 end
            end
        end
    end
    return bars, keys
end

local function Plural(count, word)
    return count .. " " .. word .. (count == 1 and "" or "s")
end

-- How the setup of the active talents stands against the proposal:
-- { missing, changed, bars, keys }. "missing": macros that ticked lines ask
-- for and that do not exist. "changed": macros of the list whose text is not
-- what the addon would write. "bars" and "keys": as Layout.Pending.
function Layout.Summary()
    local missing, changed, seen = 0, 0, {}
    for _, row in ipairs(Layout.List()) do
        local macro = row.macro
        if macro and not seen[macro.name] and not Layout.Skipped(row) and not Layout.Mine(row) then
            seen[macro.name] = true
            if ns.Macros.Status(macro) == "missing" then missing = missing + 1 end
        end
    end
    for _, macro in ipairs(ns.Macros.List()) do
        if ns.Macros.Status(macro) == "changed" then changed = changed + 1 end
    end
    local bars, keys = Layout.Pending()
    return { missing = missing, changed = changed, bars = bars, keys = keys }
end

-- The summary in words, or nil when everything is as proposed.
function Layout.SummaryText(summary)
    local parts = {}
    if summary.missing > 0 then parts[#parts + 1] = Plural(summary.missing, "macro") .. " missing" end
    if summary.changed > 0 then parts[#parts + 1] = Plural(summary.changed, "macro") .. " with another text" end
    if summary.bars > 0 then
        parts[#parts + 1] = Plural(summary.bars, "button") .. (summary.bars == 1 and " differs" or " differ")
    end
    if summary.keys > 0 then
        parts[#parts + 1] = Plural(summary.keys, "key") .. (summary.keys == 1 and " differs" or " differ")
    end
    if #parts > 0 then return table.concat(parts, ", ") end
end

-- One line for the chat and the minimap tooltip: the build and how its setup
-- stands. Returns the text and whether everything is as proposed.
function Layout.SetupLine()
    local rotation = ns.Rotations.Build()
    local summary = Layout.Summary()
    local text = Layout.SummaryText(summary)
    if not text then return rotation.title .. ": macros, bars and keys are as proposed.", true end
    local where = (summary.missing + summary.bars + summary.keys > 0) and "/rh bars" or "/rh macros"
    return rotation.title .. ": " .. text .. " - " .. where, false
end

---------------------------------------------------------------------------
-- What the game itself puts on buttons
---------------------------------------------------------------------------
-- The game puts a spell that becomes known on the first free button (its
-- setting AutoPushSpellToActionBar, on by default), and a switch to the other
-- talents makes their spells known again: empty buttons fill up. That is not
-- this addon's work, so it says so. The setting changes only when the player
-- ticks or unticks its line on the Bars tab (Layout.SetAutoPush), never by
-- itself, and the addon never takes a spell off a button.
local PUSH = "AutoPushSpellToActionBar"
Layout.PUSH_LABEL = "The game puts new spells on free buttons"
local STOP = "untick \"" .. Layout.PUSH_LABEL .. "\" on the Bars and keys tab (/rh bars), or type /console " .. PUSH .. " 0"
local push = { total = 0, fresh = 0, slots = {} }

-- true: the setting is on, false: off, nil: the game does not say.
function Layout.AutoPush()
    local value = ns.Call(C_CVar and C_CVar.GetCVar, PUSH)
    if value == nil then value = ns.Call(GetCVar, PUSH) end
    if value == nil then return nil end
    return tostring(value) ~= "0"
end

-- The player's tick on the Bars tab: switches the game's own setting. Returns
-- true when the game then says what was asked, else false and why not.
function Layout.SetAutoPush(on)
    on = on and true or false
    if InCombatLockdown() then return false, "in combat: the game's setting can only be changed after the fight." end
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if type(set) ~= "function" then return false, "this game gives an addon no way to change that setting." end
    pcall(set, PUSH, on and "1" or "0")
    ns.Fire("LAYOUT")
    -- Believe only what the game says afterwards.
    if Layout.AutoPush() ~= on then
        return false, "the game did not take the change. Type /console " .. PUSH .. (on and " 1" or " 0")
    end
    return true
end

-- The game said it put a spell on a button (SPELL_PUSHED_TO_ACTIONBAR).
local function Pushed(_, _, slot)
    push.total, push.fresh = push.total + 1, push.fresh + 1
    slot = ns.Plain(slot)
    if type(slot) == "number" and #push.slots < 24 then push.slots[#push.slots + 1] = slot end
end

local function PushedSlots()
    if #push.slots == 0 then return "" end
    table.sort(push.slots)
    return " (action slot" .. (#push.slots == 1 and " " or "s ") .. table.concat(push.slots, ", ") .. ")"
end

-- One line about the spells the game put on buttons since the last such line,
-- or nil when there were none. `keep` leaves the count for the next call.
function Layout.PushLine(keep)
    if push.fresh == 0 then return nil end
    local text = "the game, not this addon, put " .. Plural(push.fresh, "spell") .. " on free buttons" .. PushedSlots()
    local on = Layout.AutoPush()
    if on == false then
        text = text .. ", although its setting for that is off."
    else
        text = text .. ". To stop that, " .. STOP
    end
    if not keep then push.fresh, push.slots = 0, {} end
    return text
end

-- The state of the game's setting, for /rh check and /rh status.
function Layout.PushStatus()
    local on = Layout.AutoPush()
    local text
    if on == nil then
        text = "the game's setting \"new spells go on free buttons\" could not be read"
    elseif on then
        text = "the game's setting \"new spells go on free buttons\" is on: a switch of talents fills free buttons. To stop that, " .. STOP
    else
        text = "the game's setting \"new spells go on free buttons\" is off"
    end
    if push.total > 0 then text = text .. " (" .. Plural(push.total, "spell") .. " put on buttons by the game since login)" end
    return text
end

---------------------------------------------------------------------------
-- Writing buttons
---------------------------------------------------------------------------
local function Blocked(what)
    if InCombatLockdown() then
        ns.Say(what .. " cannot be changed in combat.")
        return true
    end
    return false
end

local function CursorEmpty()
    local ok, kind = pcall(GetCursorInfo)
    return ok and not ns.IsSecret(kind) and kind == nil
end

-- Refuses when the player holds something on the mouse: it is theirs.
local function CursorBusy()
    if CursorEmpty() then return false end
    ns.Say("put down what is on the mouse cursor first.")
    return true
end

-- Puts what is on the cursor into the slot. What the slot held comes back on
-- the cursor and is let go: it leaves the bar, nothing is deleted.
local function Drop(slot)
    if CursorEmpty() then return false end
    PlaceAction(slot)
    ClearCursor()
    return true
end

-- Asked by name, the game answers with the rank the character has.
local function PickupSpellOf(key)
    local name = ns.SpellName(key)
    local info = ns.Call(C_Spell.GetSpellInfo, name)
    local id = type(info) == "table" and ns.Plain(info.spellID) or nil
    if type(id) == "number" then
        pcall(C_Spell.PickupSpell, id)
        if not CursorEmpty() then return true end
    end
    pcall(C_Spell.PickupSpell, name)
    return not CursorEmpty()
end

-- Makes the slot hold what a stored reading says.
local function PutBack(slot, content)
    ClearCursor()
    if content.kind == "empty" then
        PickupAction(slot)
    elseif content.kind == "spell" then
        pcall(C_Spell.PickupSpell, content.id)
        Drop(slot)
    elseif content.kind == "macro" then
        pcall(PickupMacro, content.name)
        Drop(slot)
    elseif content.kind == "item" then
        pcall(PickupItemFunction(), content.id)
        Drop(slot)
    end
    ClearCursor()
end

-- Creates the macros the list needs and puts every ticked line on its button.
-- Returns how many buttons changed.
function Layout.ApplyBars()
    if Blocked("action bars") then return 0 end
    local problem = Layout.BarsProblem()
    if problem then
        ns.Say(problem)
        return 0
    end
    if CursorBusy() then return 0 end

    local backup = Backup()
    local done, kept, plain, failed, renamed = 0, 0, 0, {}, {}
    for _, row in ipairs(Layout.List()) do
        local before = Layout.Read(row.slot)
        local status = Layout.Skipped(row) and "skipped" or Layout.SlotStatus(row, before)
        local mine = Layout.Mine(row)
        if status == "differs" and row.macro and not mine
            and ns.Macros.Status(row.macro) == "missing" and CanMake(row.macro) then
            local _, old = ns.Macros.Save(row.macro, true)
            if old then
                renamed[#renamed + 1] = old .. " is now " .. row.macro.name
                -- The game keeps a renamed macro on its button: look again.
                before = Layout.Read(row.slot)
                status = Layout.SlotStatus(row, before)
            end
        end
        if status == "kept" then
            kept = kept + 1
        elseif status == "differs" then
            -- The record is written before the button changes, so a change can
            -- always be undone, whatever the game shows afterwards.
            if mine then
                -- The player's own choice left the button: it goes back there.
                if backup[row.slot] == nil then backup[row.slot] = before end
                PutBack(row.slot, mine)
            else
                local picked = false
                if row.macro and ns.Macros.Status(row.macro) ~= "missing" then
                    pcall(PickupMacro, row.macro.name)
                    picked = not CursorEmpty()
                end
                if not picked then picked = PickupSpellOf(row.spell) end
                if picked and backup[row.slot] == nil then backup[row.slot] = before end
                if picked then Drop(row.slot) end
            end
            local after = Layout.Read(row.slot)
            if HoldsWanted(row, after) and not Same(after, before) then
                done = done + 1
                if not mine and row.macro and after.kind == "spell" then plain = plain + 1 end
            else
                failed[#failed + 1] = Layout.Wanted(row)
            end
        end
    end
    ClearCursor()

    local text = Plural(done, "button") .. " filled."
    if #renamed > 0 then text = text .. " Renamed, not made new: " .. table.concat(renamed, ", ") .. "." end
    if #failed > 0 then text = text .. " The game did not take: " .. table.concat(failed, ", ") .. "." end
    if plain > 0 then
        text = text .. " " .. Plural(plain, "button") .. " got the plain ability: no free macro slot (/macro)."
    end
    if kept > 0 then
        text = text .. " " .. Plural(kept, "button") .. " left alone (holding something the addon could not put back)."
    end
    if done > 0 then text = text .. " \"Put the bars back\" undoes it." end
    ns.Say(text)
    ns.Fire("LAYOUT")
    return done
end

-- Puts back what the buttons held before the addon first filled them.
function Layout.UndoBars()
    if Blocked("action bars") then return 0 end
    local problem = Layout.BarsProblem()
    if problem then
        ns.Say(problem)
        return 0
    end
    if CursorBusy() then return 0 end

    local backup = Backup()
    local slots = {}
    for slot in pairs(backup) do slots[#slots + 1] = slot end
    table.sort(slots)
    if #slots == 0 then
        ns.Say("no buttons to put back for these talents.")
        return 0
    end
    local done, failed = 0, {}
    for _, slot in ipairs(slots) do
        local content = backup[slot]
        PutBack(slot, content)
        if Same(Layout.Read(slot), content) then
            done = done + 1
        else
            failed[#failed + 1] = "slot " .. slot .. " (" .. Layout.Describe(content) .. ")"
        end
        backup[slot] = nil
    end
    local text = Plural(done, "button") .. " put back."
    if #failed > 0 then
        text = text .. " Not possible for " .. table.concat(failed, ", ") .. ": does it still exist?"
    end
    ns.Say(text)
    ns.Fire("LAYOUT")
    return done
end

---------------------------------------------------------------------------
-- Writing keys
---------------------------------------------------------------------------
local function SaveKeys()
    local set = ns.Call(GetCurrentBindingSet)
    if type(set) == "number" then pcall(SaveBindings, set) end
end

-- Gives every ticked line its key. Returns how many keys changed.
function Layout.ApplyKeys()
    if Blocked("key bindings") then return 0 end
    local problem = Layout.KeysProblem()
    if problem then
        ns.Say(problem)
        return 0
    end

    local _, backup = Backup()
    local done, failed, seen = 0, {}, {}
    for _, row in ipairs(Layout.List()) do
        if not Layout.Skipped(row) and not seen[row.key] then
            seen[row.key] = true
            local before = Layout.KeyNow(row)
            if before ~= nil and before ~= row.command then
                pcall(SetBinding, row.key, row.command)
                if Layout.KeyNow(row) == row.command then
                    if backup[row.key] == nil then backup[row.key] = before end
                    done = done + 1
                else
                    failed[#failed + 1] = Layout.KeyText(row.key)
                end
            end
        end
    end
    if done > 0 then SaveKeys() end

    local text = Plural(done, "key") .. " set."
    if #failed > 0 then text = text .. " The game did not take: " .. table.concat(failed, ", ") .. "." end
    if done > 0 then text = text .. " \"Put the keys back\" undoes it." end
    ns.Say(text)
    ns.Fire("LAYOUT")
    return done
end

-- Gives every changed key the command it had before.
function Layout.UndoKeys()
    if Blocked("key bindings") then return 0 end
    local problem = Layout.KeysProblem()
    if problem then
        ns.Say(problem)
        return 0
    end

    local _, backup = Backup()
    local keys = {}
    for key in pairs(backup) do keys[#keys + 1] = key end
    table.sort(keys)
    if #keys == 0 then
        ns.Say("no keys to put back.")
        return 0
    end
    local done, failed = 0, {}
    for _, key in ipairs(keys) do
        local command = backup[key]
        -- No command means the key did nothing before.
        pcall(SetBinding, key, command ~= "" and command or nil)
        if ns.Call(GetBindingAction, key) == command then
            done = done + 1
        else
            failed[#failed + 1] = Layout.KeyText(key)
        end
        backup[key] = nil
    end
    SaveKeys()
    local text = Plural(done, "key") .. " put back."
    if #failed > 0 then text = text .. " Not possible for " .. table.concat(failed, ", ") .. "." end
    ns.Say(text)
    ns.Fire("LAYOUT")
    return done
end

-- A macro got a new name (Macros.Save): the records that name it follow, so
-- "Put the bars back" and a line marked "mine" still find it.
ns.On("RENAMED", function(old, new)
    local function Follow(lists)
        if type(lists) ~= "table" then return end
        for _, list in pairs(lists) do
            if type(list) == "table" then
                for _, content in pairs(list) do
                    if type(content) == "table" and content.kind == "macro" and content.name == old then
                        content.name = new
                    end
                end
            end
        end
    end
    Follow(ns.db.layout.mine)
    local who = ns.Call(UnitGUID, "player") or "player"
    local record = type(ns.db.undo) == "table" and ns.db.undo[who]
    if type(record) == "table" then Follow(record.bars) end
end)

ns.On("START", function()
    -- Bars and keys can change behind the addon's back: tell the window.
    local function Changed()
        ns.Soon("layout", 0.2, function() ns.Fire("LAYOUT") end)
    end
    ns.OnEvent("ACTIONBAR_SLOT_CHANGED", Changed)
    ns.OnEvent("UPDATE_BINDINGS", Changed)

    -- After a switch to the other talent group: one line in chat about what
    -- that group's macros, bars and keys lack. It tells and changes nothing.
    -- The game swaps talents, spells and bars one after the other, so the line
    -- waits until a second has passed with no further change.
    local lastGroup, waiting = Group(), false
    local Tell
    local function Later() ns.Soon("setupLine", 1, Tell) end
    function Tell()
        if not waiting then return end
        -- In combat the line waits for the end of the fight.
        if InCombatLockdown() then return end
        waiting = false
        ns.Say((Layout.SetupLine()))
        -- The spells the game put on free buttons during the switch.
        local pushed = Layout.PushLine()
        if pushed then ns.Say(pushed) end
    end
    local function Look()
        local group = Group()
        if group ~= lastGroup then
            lastGroup, waiting = group, true
        end
        if waiting then Later() end
    end
    ns.OnEvent("SPELL_PUSHED_TO_ACTIONBAR", Pushed)
    ns.OnEvent("ACTIVE_TALENT_GROUP_CHANGED", Look)
    ns.OnEvent("PLAYER_REGEN_ENABLED", Look)
    ns.On("TALENTS", Look)
    ns.On("SPELLS", Look)
    ns.On("MACROS", Look)
    ns.On("LAYOUT", Look)
end)

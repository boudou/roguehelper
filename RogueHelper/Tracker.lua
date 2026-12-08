-- Tracker: everything the rotation asks about the fight.
--
-- Two kinds of information:
--   * hidden numbers (combo points, energy, target health): read through the
--     "axis" functions at the bottom, which never look at the number itself;
--   * plain facts (stealth, cooldowns, my buffs and debuffs): answered as
--     true/false through the State object. Every answer is remembered, so the
--     display can ask "did any answer change?" and only then work out the
--     layers again.
-- It also learns how long targets live (Tracker.FightLength), which is how the
-- rotation gets from the hidden health to "seconds left".
--
-- Buffs and debuffs are timed from the player's own casts, because the game
-- may refuse to show auras to addons in combat. When the game does show an
-- aura, its real end time replaces the estimate.

local _, ns = ...
local Engine = ns.Engine

local Tracker = {
    disabled = {},                 -- [axis name] = true when the value could not be read
    comboMethod = "not read yet",  -- how combo points are being read (for /rh status)
    auraSource = "cast timers",
    misses = 0,                    -- casts taken for a miss since the login (for /rh status)
    lastMiss = nil,                -- the spell key of the last one
}
ns.Tracker = Tracker

local POWER = (Enum and Enum.PowerType) or {}
local ENERGY = POWER.Energy or 3
local COMBO = POWER.ComboPoints or 4
local MAX_COMBO = 5

---------------------------------------------------------------------------
-- Target
---------------------------------------------------------------------------
local targetKey = "?"
local targetChanges = 0 -- counts the target changes, so a later check can tell "still the same target"

-- Debuff timers are kept per target. When the game hides the target's GUID all
-- targets share the key "?" and the timers are dropped on every target change.
local function RefreshTarget()
    targetKey = ns.Call(UnitGUID, "target") or "?"
end

function Tracker.TargetValid()
    return ns.Call(UnitExists, "target") and ns.Call(UnitCanAttack, "player", "target")
        and not ns.Call(UnitIsDeadOrGhost, "target") and true or false
end

function Tracker.Stealthed()
    return ns.Call(IsStealthed) and true or false
end

function Tracker.InCombat()
    return ns.Call(UnitAffectingCombat, "player") and true or false
end

---------------------------------------------------------------------------
-- Buffs and debuffs
---------------------------------------------------------------------------
local AURAS = {
    garrote      = { unit = "target", spell = "garrote",       filter = "HARMFUL|PLAYER" },
    rupture      = { unit = "target", spell = "rupture",       filter = "HARMFUL|PLAYER" },
    deathMark    = { unit = "target", spell = "deathMark",     filter = "HARMFUL|PLAYER" },
    hemorrhage   = { unit = "target", spell = "hemorrhage",    filter = "HARMFUL" },
    exposeArmor  = { unit = "target", spell = "exposeArmor",   filter = "HARMFUL" },
    sliceAndDice = { unit = "player", spell = "sliceAndDice",  filter = "HELPFUL" },
    ghostly      = { unit = "player", spell = "ghostlyStrike", filter = "HELPFUL" },
}
Tracker.AURAS = AURAS

local playerTimers = {}  -- [aura] = { expires, castAt }
local targetTimers = {}  -- [target key] = { [aura] = { expires, castAt } }
local trusted = {}       -- [aura .. combat flag] = true once the game showed that aura

local function Timers(aura, create)
    if AURAS[aura].unit == "player" then return playerTimers end
    local timers = targetTimers[targetKey]
    if not timers and create then
        timers = {}
        targetTimers[targetKey] = timers
    end
    return timers
end

-- Seconds the aura still has, 0 when it is not up.
local function Remaining(aura)
    local timers = Timers(aura)
    local timer = timers and timers[aura]
    if not timer then return 0 end
    local left = timer.expires - GetTime()
    if left <= 0 then
        timers[aura] = nil
        return 0
    end
    return left
end
Tracker.Remaining = Remaining

local function StartTimer(aura, seconds, fromCast)
    local now = GetTime()
    Timers(aura, true)[aura] = { expires = now + seconds, castAt = fromCast and now or nil }
end

local function ClearTimer(aura)
    local timers = Timers(aura)
    if timers then timers[aura] = nil end
end

-- How long a buff or debuff lasts when cast now with `points` combo points.
local function Duration(aura, points)
    local T = ns.Talent
    -- Blood Splatter (one rank on WoW Forever): Garrote 9 seconds longer, Rupture 6.
    local splatter = T("bloodSplatter") > 0
    if aura == "garrote" then return 18 + (splatter and 9 or 0) end
    if aura == "rupture" then return 6 + 2 * points + (splatter and 6 or 0) end
    if aura == "sliceAndDice" then return (6 + 3 * points) * (1 + 0.15 * T("improvedSliceAndDice")) end
    if aura == "hemorrhage" then return 15 end
    if aura == "deathMark" then return 6 end
    if aura == "exposeArmor" then return 30 end
    if aura == "ghostly" then return 7 end
    return 0
end
Tracker.Duration = Duration

-- Asks the game for one aura. Returns "up", end time / "none" / nil (hidden).
local function ReadAura(get, unit, name, filter)
    local data = get(unit, name, filter)
    if ns.IsSecret(data) then return nil end
    if data == nil then return "none" end
    if type(data) ~= "table" then return nil end
    local expires = data.expirationTime
    if ns.IsSecret(expires) or type(expires) ~= "number" then return nil end
    return "up", expires
end

local function ReadRealAuras(inCombat, targetValid)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if not get then return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and ns.Call(C_Secrets.ShouldAurasBeSecret) == true then
        Tracker.auraSource = "cast timers (the game hides auras here)"
        return
    end
    local now = GetTime()
    local flag = inCombat and "+" or "-"
    for aura, def in pairs(AURAS) do
        if ns.Knows(def.spell) and (def.unit == "player" or targetValid) then
            local ok, status, expires = pcall(ReadAura, get, def.unit, ns.SpellName(def.spell), def.filter)
            if ok and status == "up" then
                -- An end time of 0 means "no end": treat it as lasting an hour.
                Timers(aura, true)[aura] = { expires = expires > 0 and expires or now + 3600 }
                trusted[aura .. flag] = true
                Tracker.auraSource = "the game's own aura data"
            elseif ok and status == "none" and trusted[aura .. flag] then
                -- Absence only counts once the game has shown this very aura in
                -- this situation, and not in the moment right after the cast.
                local timers = Timers(aura)
                local timer = timers and timers[aura]
                if timer and not (timer.castAt and now - timer.castAt < 0.7) then
                    timers[aura] = nil
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Combo points as a plain number (only for sizing Rupture / Slice and Dice)
---------------------------------------------------------------------------
local combo = { now = 0, before = 0, changedAt = 0, plain = false }

local function UpdateCombo()
    local ok, n = pcall(GetComboPoints, "player", "target")
    if ok and not ns.IsSecret(n) and type(n) == "number" then
        if n ~= combo.now then
            combo.before, combo.now, combo.changedAt = combo.now, n, GetTime()
        end
        combo.plain = true
    else
        combo.plain = false
    end
end

-- The combo points a finisher that was just cast has used. The cast event can
-- arrive after the points are already gone, hence the look back.
local function PointsSpent(fallback)
    if combo.plain then
        if combo.now > 0 then return combo.now end
        if combo.before > 0 and GetTime() - combo.changedAt < 1.5 then return combo.before end
    end
    return fallback
end

-- A strike that misses still sends the cast event. Seen in game (2026-12-07): a
-- Garrote that gave no combo points and a Rupture that left all four in place,
-- each followed by a timer for a bleed that was not there. The combo points
-- stay readable in combat and tell the two apart: a builder that hits adds
-- points, a finisher that hits takes them. So a moment after the cast, the
-- timer it started is dropped again when the points have not moved.
local STRIKES = { -- [spell key] = { the timer it starts, what a hit does to the points }
    garrote = { "garrote", "gain" },
    ghostlyStrike = { "ghostly", "gain" },
    rupture = { "rupture", "spend" },
    exposeArmor = { "exposeArmor", "spend" },
}
local MISS_DELAY = 0.5 -- the points follow the cast within 0.4 seconds in every logged hit
local MISS_SLACK = 0.3 -- the points may also move just before the cast event arrives

local function WatchForMiss(key)
    local strike = STRIKES[key]
    if not strike then return end
    local aura, how = strike[1], strike[2]
    local timers = Timers(aura)
    local timer = timers and timers[aura]
    if not timer then return end
    local castAt, changes = GetTime(), targetChanges
    C_Timer.After(MISS_DELAY, function()
        -- Only the timer of this very cast, and only on the target it went to.
        if timers[aura] ~= timer or changes ~= targetChanges then return end
        UpdateCombo()
        if not combo.plain or combo.changedAt >= castAt - MISS_SLACK then return end
        -- No verdict where a hit would look the same: a builder at full points,
        -- and a finisher at one point (a talent can hand one point straight back).
        if how == "gain" and combo.now >= MAX_COMBO then return end
        if how == "spend" and combo.now < 2 then return end
        timers[aura] = nil
        Tracker.misses, Tracker.lastMiss = Tracker.misses + 1, key
        ns.Fire("POKE")
    end)
end

local function SettingValue(key, fallback)
    local current = ns.Rotations and ns.Rotations.current
    local value = current and current.values[key]
    return type(value) == "number" and value or fallback
end

---------------------------------------------------------------------------
-- How long a target lives
---------------------------------------------------------------------------
-- The target's health is hidden in combat, so nobody can work out "seconds
-- until it dies" during the fight. What the addon can do: remember how long
-- targets of this kind lasted before (from the first attack to the death), and
-- let the rotation turn "it has N seconds left" into a health percent.
--
-- Seconds before anything was learned. These are guesses, not measurements.
local FIGHT_DEFAULT = {
    solo  = { normal = 25, elite = 60, boss = 120 },
    party = { normal = 12, elite = 30, boss = 90 },
    raid  = { normal = 8,  elite = 30, boss = 180 },
}
-- Casts that start the clock on a target.
local ATTACKS = {
    sinisterStrike = true, backstab = true, hemorrhage = true, mutilate = true, shank = true,
    ghostlyStrike = true, riposte = true, eviscerate = true, rupture = true, exposeArmor = true,
    kidneyShot = true, deathMark = true, garrote = true, cheapShot = true, ambush = true,
    kick = true, gouge = true,
}

local fights = {}  -- [target key] = { at = time of the first attack, name = "solo/normal" }
local lastLength   -- the length the rotation was last told about
local engaged      -- the key of the target the last attack went to
local leaving      -- { fight, key, at }: the fight the player just turned away from, to another target
local LEAVE_GRACE = 2 -- seconds between turning away and the end of the combat that still make it a kill

local function TargetKind()
    local class = ns.Call(UnitClassification, "target")
    if class == "worldboss" or ns.Call(UnitLevel, "target") == -1 then return "boss" end
    if class == "elite" or class == "rareelite" then return "elite" end
    return "normal"
end

local function GroupKind()
    if ns.Call(IsInRaid) then return "raid" end
    if ns.Call(IsInGroup) then return "party" end
    return "solo"
end

-- The name the lengths are kept under, and the guess for it.
local function FightName()
    local group, kind = GroupKind(), TargetKind()
    return group .. "/" .. kind, FIGHT_DEFAULT[group][kind]
end

local function Learned()
    local db = ns.db
    if type(db.fights) ~= "table" then db.fights = {} end
    return db.fights
end

local function StartFight(key)
    if fights[targetKey] or not ATTACKS[key] or not Tracker.TargetValid() then return end
    -- A duel or a fight with another player says nothing about how long mobs live.
    if ns.Call(UnitIsPlayer, "target") then return end
    fights[targetKey] = { at = GetTime(), name = (FightName()) }
end

-- The target died: its fight becomes part of the average for its kind. The
-- first kills count for a lot, later ones for a fifth each.
local function EndFight(fight, at)
    local seconds = (at or GetTime()) - fight.at
    if seconds < 3 then seconds = 3 elseif seconds > 900 then seconds = 900 end
    local group, kind = string.match(fight.name, "^(%a+)/(%a+)$")
    local learned = Learned()
    local record = learned[fight.name]
    if type(record) ~= "table" or type(record.seconds) ~= "number" or type(record.count) ~= "number" then
        record = { seconds = FIGHT_DEFAULT[group][kind], count = 0 }
        learned[fight.name] = record
    end
    local weight = 1 / (record.count + 2)
    if weight < 0.2 then weight = 0.2 end
    record.seconds = record.seconds + (seconds - record.seconds) * weight
    record.count = record.count + 1
end

-- How long a fight with the current target is expected to last, in seconds.
-- manual > 0: the player's own number. Otherwise the learned average, or the
-- guess. A target that has already lived longer than that proves the number
-- too small, so it grows with the fight (in steps, to keep rebuilds rare).
-- Also returns the name, the number before the growth, and the kills counted.
function Tracker.FightLength(manual)
    local name, base = FightName()
    local count = 0
    if type(manual) == "number" and manual > 0 then
        base, count = manual, nil
    else
        local record = Learned()[name]
        if type(record) == "table" and type(record.seconds) == "number" and record.seconds > 0 then
            base, count = record.seconds, record.count
        end
    end
    local length = base
    local fight = fights[targetKey]
    if fight then
        local age = GetTime() - fight.at
        while length < age do length = length * 1.25 end
    end
    return length, name, base, count
end

-- The seconds since the first attack on the current target, or nil before it.
function Tracker.FightAge()
    local fight = fights[targetKey]
    return fight and (GetTime() - fight.at) or nil
end

function Tracker.ClearFights()
    ns.db.fights = {}
    fights, engaged, leaving = {}, nil, nil
end

-- The target changed while a fight with the old one was running. Normally a
-- dead target stays selected and Tracker.Watch sees it. In a group the game
-- took the target away the moment the mob died (seen 2026-12-07: five fights,
-- one kill counted), and with the GUID hidden there, nobody can ask about the
-- old target afterwards. So:
--   * no target at all now: that was the kill;
--   * another target: remembered for a moment. It was the kill when the combat
--     ends right after and nothing else was attacked (the last mob of a pull).
-- Turning to another mob in the middle of a pull is not counted.
local function LeaveTarget()
    local key = engaged
    engaged = nil
    local fight = key and fights[key]
    if not fight then return end
    if key ~= "?" and ns.Call(UnitGUID, "target") == key then
        engaged = key -- the same target again
        return
    end
    if ns.Call(UnitIsDeadOrGhost, "player") == true then return end
    if ns.Call(UnitExists, "target") then
        leaving = { fight = fight, key = key, at = GetTime() }
    else
        fights[key] = nil
        EndFight(fight)
    end
end

-- Called by the display on every refresh, also when there is nothing to show
-- (a dead target is exactly what this waits for).
function Tracker.Watch()
    RefreshTarget()
    local fight = fights[targetKey]
    if fight and ns.Call(UnitIsDeadOrGhost, "target") == true then
        fights[targetKey] = nil
        EndFight(fight)
    end
    local length = Tracker.FightLength(SettingValue("fightSeconds", 0))
    if length ~= lastLength then
        lastLength = length
        ns.Fire("FIGHT")
    end
end

---------------------------------------------------------------------------
-- The player's own casts
---------------------------------------------------------------------------
local lastCast = {} -- [spell key] = time

local function OnCast(_, unit, _, spellID)
    if ns.Plain(unit) ~= "player" then return end
    local key = ns.KeyOfSpellID(spellID)
    if not key then return end
    lastCast[key] = GetTime()
    RefreshTarget()
    UpdateCombo()
    StartFight(key)
    if ATTACKS[key] and fights[targetKey] then
        engaged, leaving = targetKey, nil
    end
    if key == "garrote" then
        StartTimer("garrote", Duration("garrote"), true)
        ClearTimer("ghostly")
    elseif key == "ambush" then
        ClearTimer("ghostly")
    elseif key == "rupture" then
        StartTimer("rupture", Duration("rupture", PointsSpent(SettingValue("rupturePoints", 4))), true)
    elseif key == "sliceAndDice" then
        StartTimer("sliceAndDice", Duration("sliceAndDice", PointsSpent(SettingValue("sliceAndDicePoints", 1))), true)
    elseif key == "hemorrhage" then
        StartTimer("hemorrhage", Duration("hemorrhage"), true)
    elseif key == "deathMark" then
        StartTimer("deathMark", Duration("deathMark"), true)
    elseif key == "exposeArmor" then
        StartTimer("exposeArmor", Duration("exposeArmor"), true)
    elseif key == "ghostlyStrike" then
        StartTimer("ghostly", Duration("ghostly"), true)
    end
    WatchForMiss(key)
    ns.Fire("POKE")
end

---------------------------------------------------------------------------
-- Cooldowns and "can I cast this"
---------------------------------------------------------------------------
-- Only used when the game does not say whether a cooldown is running.
-- Death Mark, Ghostly Strike and Shank are WoW Forever values; the rest are
-- the original game's and may differ.
local COOLDOWN_GUESS = {
    deathMark = 10, ghostlyStrike = 20, shank = 10, riposte = 6, premeditation = 120,
    preparation = 600, coldBlood = 180, bladeFlurry = 120, adrenalineRush = 300, vanish = 300,
}

local function OnCooldown(key)
    local get = C_Spell and C_Spell.GetSpellCooldown
    if get then
        local ok, info = pcall(get, ns.SpellName(key))
        if ok and not ns.IsSecret(info) and type(info) == "table" then
            local active = ns.Plain(info.isActive)
            if active ~= nil then
                -- The one-second global cooldown after every ability does not count.
                return active == true and ns.Plain(info.isOnGCD) ~= true
            end
            local start, duration = ns.Plain(info.startTime), ns.Plain(info.duration)
            if type(start) == "number" and type(duration) == "number" then
                return duration > 1.5 and start + duration > GetTime()
            end
        end
    end
    local cast, guess = lastCast[key], COOLDOWN_GUESS[key]
    return cast ~= nil and guess ~= nil and GetTime() - cast < guess
end

-- usable, noPower as plain true/false; nil when the game gives no answer.
-- "usable or noPower" = every requirement except energy is met.
function Tracker.Usable(key)
    local isUsable = C_Spell and C_Spell.IsSpellUsable
    if not isUsable then return nil end
    local ok, usable, noPower = pcall(isUsable, ns.SpellName(key))
    if not ok or ns.IsSecret(usable) or ns.IsSecret(noPower) then return nil end
    return usable == true, noPower == true
end

---------------------------------------------------------------------------
-- Plain facts
---------------------------------------------------------------------------
local FACTS = {
    up = function(aura) return Remaining(aura) > 0 end,
    left = function(aura, seconds) return Remaining(aura) > seconds end,
    ready = function(key) return ns.Knows(key) and not OnCooldown(key) end,
    -- Requirements other than energy are met; "yes" when the game gives no answer.
    can = function(key)
        local usable, noPower = Tracker.Usable(key)
        if usable == nil then return true end
        return usable or noPower
    end,
    -- The same, but "no" when the game gives no answer (for abilities that only
    -- light up now and then, like Riposte).
    proc = function(key)
        local usable, noPower = Tracker.Usable(key)
        return usable == true or noPower == true
    end,
    stealth = function() return Tracker.Stealthed() end,
    combat = function() return Tracker.InCombat() end,
}

local function Evaluate(kind, a, b)
    local ok, answer = pcall(FACTS[kind], a, b)
    if not ok then
        Tracker.lastError = kind .. ": " .. tostring(answer)
        return false
    end
    return answer and true or false
end

local State = {}
State.__index = State

function State:Fact(kind, a, b)
    local key = kind .. ":" .. tostring(a) .. ":" .. tostring(b)
    local record = self.asked[key]
    if record then return record.answer end
    local answer = Evaluate(kind, a, b)
    self.asked[key] = { kind = kind, a = a, b = b, answer = answer }
    return answer
end

function State:Up(aura) return self:Fact("up", aura) end
function State:Left(aura, seconds) return self:Fact("left", aura, seconds) end
function State:Ready(key) return self:Fact("ready", key) end
function State:Can(key) return self:Fact("can", key) end
function State:Proc(key) return self:Fact("proc", key) end
function State:Stealthed() return self:Fact("stealth") end
function State:InCombat() return self:Fact("combat") end

-- A fresh state. The hidden fields get the values used when their axis is off.
function Tracker.NewState()
    return setmetatable({ asked = {}, cp = 0, energy = 60, hp = 100 }, State)
end

-- True when any answer the state has given would be different now.
function Tracker.Changed(state)
    for _, record in pairs(state.asked) do
        if Evaluate(record.kind, record.a, record.b) ~= record.answer then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Hidden numbers
---------------------------------------------------------------------------
function Tracker.MaxEnergy()
    local max = ns.Call(UnitPowerMax, "player", ENERGY)
    if type(max) == "number" and max > 0 then return max end
    return 100 + 10 * ns.Talent("vigor")
end

local comboCurveWorks -- nil = not tried, true / false after the first try

local function ReadCombo(band)
    -- Combo points belong to the target on WoW Forever: GetComboPoints is right
    -- after a target swap, UnitPower still shows the previous target's count.
    local ok, n = pcall(GetComboPoints, "player", "target")
    if ok then
        if ns.IsSecret(n) then
            if band.rawCurve and comboCurveWorks ~= false then
                local evaluated, alpha = pcall(band.rawCurve.Evaluate, band.rawCurve, n)
                comboCurveWorks = evaluated
                if evaluated then
                    Tracker.comboMethod = "hidden; read through a curve on GetComboPoints"
                    return true, alpha
                end
            end
        elseif type(n) == "number" then
            Tracker.comboMethod = "plain number from GetComboPoints"
            return true, Engine.Plain(band, n, true)
        end
    end
    if band.curve and UnitPowerPercent then
        local read, alpha = pcall(UnitPowerPercent, "player", COMBO, true, band.curve)
        if read and (ns.IsSecret(alpha) or type(alpha) == "number") then
            Tracker.comboMethod = "hidden; read through UnitPowerPercent (can lag after a target swap)"
            return true, alpha
        end
    end
    local plain = ns.Call(UnitPower, "player", COMBO)
    if type(plain) == "number" then
        Tracker.comboMethod = "plain number from UnitPower"
        return true, Engine.Plain(band, plain, true)
    end
    Tracker.comboMethod = "could not be read"
    return false
end

local function ReadEnergy(band)
    local energy = ns.Call(UnitPower, "player", ENERGY)
    local max = ns.Call(UnitPowerMax, "player", ENERGY)
    if type(energy) == "number" and type(max) == "number" and max > 0 then
        return true, Engine.Plain(band, energy / max)
    end
    if band.curve and UnitPowerPercent then
        local ok, alpha = pcall(UnitPowerPercent, "player", ENERGY, true, band.curve)
        if ok and (ns.IsSecret(alpha) or type(alpha) == "number") then return true, alpha end
    end
    return false
end

local function ReadHealth(band)
    local health = ns.Call(UnitHealth, "target")
    local max = ns.Call(UnitHealthMax, "target")
    if type(health) == "number" and type(max) == "number" and max > 0 then
        return true, Engine.Plain(band, health / max)
    end
    if band.curve and UnitHealthPercent then
        local ok, alpha = pcall(UnitHealthPercent, "target", true, band.curve)
        if ok and (ns.IsSecret(alpha) or type(alpha) == "number") then return true, alpha end
    end
    return false
end

-- The axes for a rotation: combo points always, energy and health only when
-- the rotation names thresholds for them. breaks = { energy = {...}, hp = {...} }.
function Tracker.Axes(breaks)
    local axes = {}
    if not Tracker.disabled.cp then
        axes[#axes + 1] = Engine.CountAxis("cp", MAX_COMBO, ReadCombo)
    end
    if #breaks.energy > 0 and not Tracker.disabled.energy then
        axes[#axes + 1] = Engine.RangeAxis("energy", breaks.energy, Tracker.MaxEnergy(), ReadEnergy)
    end
    if #breaks.hp > 0 and not Tracker.disabled.hp then
        axes[#axes + 1] = Engine.RangeAxis("hp", breaks.hp, 100, ReadHealth)
    end
    return axes
end

-- A value that cannot be read is left out until the situation changes; the
-- rotation then works with the fixed value NewState gives it.
function Tracker.Disable(name)
    Tracker.disabled[name] = true
end

local function ResetDisabled()
    for name in pairs(Tracker.disabled) do Tracker.disabled[name] = nil end
    comboCurveWorks = nil
    ns.Fire("POKE", true)
end

---------------------------------------------------------------------------
-- Upkeep
---------------------------------------------------------------------------
-- Called by the display before every refresh.
function Tracker.Update()
    RefreshTarget()
    UpdateCombo()
    ReadRealAuras(Tracker.InCombat(), Tracker.TargetValid())
end

ns.On("START", function()
    ns.OnEvent("UNIT_SPELLCAST_SUCCEEDED", OnCast)
    ns.OnEvent("PLAYER_TARGET_CHANGED", function()
        targetChanges = targetChanges + 1
        LeaveTarget()
        targetTimers["?"] = nil
        fights["?"] = nil
        local now = GetTime()
        for key, timers in pairs(targetTimers) do
            local live = false
            for aura, timer in pairs(timers) do
                if timer.expires > now then live = true else timers[aura] = nil end
            end
            if not live then targetTimers[key] = nil end
        end
        RefreshTarget()
        ns.Fire("POKE")
    end)
    -- What the game hides differs in and out of combat: try everything again.
    ns.OnEvent("PLAYER_REGEN_DISABLED", ResetDisabled)
    ns.OnEvent("PLAYER_REGEN_ENABLED", function()
        -- The last kill ends the combat: count it before the records go. A
        -- target that is still alive got away; there is nothing to learn from it.
        Tracker.Watch()
        -- Also the kill that took the target away just before (see LeaveTarget).
        if leaving and GetTime() - leaving.at <= LEAVE_GRACE
            and (leaving.key == "?" or fights[leaving.key] == leaving.fight) then
            EndFight(leaving.fight, leaving.at)
        end
        fights, engaged, leaving = {}, nil, nil
        ResetDisabled()
    end)
    ns.OnEvent("PLAYER_ENTERING_WORLD", ResetDisabled)
    ns.OnEvent("UNIT_POWER_UPDATE", function(_, unit)
        if ns.Plain(unit) == "player" then ns.Fire("POKE") end
    end)
    ns.OnEvent("COMBO_TARGET_CHANGED", function() ns.Fire("POKE") end)
    ns.OnEvent("UPDATE_STEALTH", function() ns.Fire("POKE") end)
end)

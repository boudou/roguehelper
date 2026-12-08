-- Rotations: builds the priority list from what the character has right now -
-- active talents (so it follows a dual-spec switch), known spells, equipped
-- weapons - and from the player's settings for that build.
--
-- The order follows the WoWSims Forever rogue rotation (first rule that
-- applies wins); see docs/REFERENCES.md for where every rule comes from.
--
-- An entry is { spell = key, note = text, when = function(s) -> bool, wait = bool }.
-- `s` is the Tracker state: s.cp, s.energy, s.hp are numbers, the methods
-- (s:Up, s:Left, s:Ready, s:Can, s:Proc, s:Stealthed, s:InCombat) answer plain
-- questions. `wait = true` shows the icon greyed out: nothing to press yet,
-- this is what comes next.
--
-- Rules about a target that will die soon are written in seconds ("Death Mark
-- needs 7 more seconds"). The health is hidden in combat, so the seconds become
-- a health percent when the list is built: percent = seconds / expected length
-- of the fight (Tracker.FightLength). The list is built again when that length
-- changes.

local _, ns = ...

local Rotations = {}
ns.Rotations = Rotations

-- The build, named after the talents that decide how it is played.
local function BuildKey()
    local T = ns.Talent
    if T("deathMark") > 0 or ns.Knows("deathMark") then return "subDeathMark", "Subtlety - Death Mark" end
    if T("hemorrhage") > 0 and T("sealFate") > 0 then return "hemoSealFate", "Hemorrhage - Seal Fate" end
    if T("hemorrhage") > 0 then return "subHemorrhage", "Subtlety - Hemorrhage" end
    if T("mutilate") > 0 then return "mutilate", "Assassination - Mutilate" end
    local main = ns.Talents.MainTree()
    if main == 2 then
        if ns.weapons.mainDagger then return "combatDaggers", "Combat - Daggers" end
        return "combatSwords", "Combat - Sinister Strike"
    end
    if main == 1 then return "assassination", "Assassination" end
    if main == 3 then return "subtlety", "Subtlety" end
    return "leveling", "No talents read - basic rotation"
end

-- Builds played with Slice and Dice up all the time.
local COMBAT = { combatSwords = true, combatDaggers = true }
local ASSASSINATION = { mutilate = true, assassination = true }

local function AutoBuilder()
    local T, K, W = ns.Talent, ns.Knows, ns.weapons
    if K("mutilate") and W.mainDagger and W.offDagger then return "mutilate" end
    if K("hemorrhage") then return "hemorrhage" end
    -- Backstab needs a dagger and a place behind the target: only when talented for it.
    if K("backstab") and W.mainDagger and (T("puncturingWounds") > 0 or T("opportunity") > 0) then
        return "backstab"
    end
    return "sinisterStrike"
end

local function AutoOpener(deathMarkBuild)
    local K, W = ns.Knows, ns.weapons
    if K("ambush") and W.mainDagger and not deathMarkBuild then return "ambush" end
    if K("garrote") then return "garrote" end
    if K("cheapShot") then return "cheapShot" end
    return nil
end

-- Settings that mean the same on every build and have the same default on
-- every build: stored once (ns.db.shared), so the other spec follows. The
-- rest belongs to the build: its default depends on the talents, or the choice
-- only makes sense there (a builder, the points for a finisher).
local SHARED = {
    usePremeditation = true, premeditationInCombat = true,
    useGhostlyStrike = true, useShank = true, shankEnergy = true,
    useRiposte = true, useExposeArmor = true, useVanish = true, usePreparation = true,
    useBladeFlurry = true, useAdrenalineRush = true, useColdBlood = true,
    fightSeconds = true, bleedSeconds = true, useTime = true,
}

function Rotations.IsShared(name) return SHARED[name] == true end

local BUILDERS = { "mutilate", "hemorrhage", "backstab", "sinisterStrike" }
local OPENERS = { "garrote", "ambush", "cheapShot" }

-- "auto" plus every known spell of the list, as choices for the settings window.
local function Choices(list, auto)
    local choices = { { value = "auto", text = "Auto: " .. (auto and ns.SpellName(auto) or "none") } }
    for i = 1, #list do
        if ns.Knows(list[i]) then
            choices[#choices + 1] = { value = list[i], text = ns.SpellName(list[i]) }
        end
    end
    return choices
end

function Rotations.Build()
    local T, K = ns.Talent, ns.Knows
    local key, title = BuildKey()
    if type(ns.db.settings[key]) ~= "table" then ns.db.settings[key] = {} end
    local stored = ns.db.settings[key]
    if type(ns.db.shared) ~= "table" then ns.db.shared = {} end
    local shared = ns.db.shared
    -- Before 0.5.0 every setting was stored with the build. A shared one found
    -- there moves to the shared place, unless a value is there already.
    for name in pairs(SHARED) do
        if stored[name] ~= nil then
            if shared[name] == nil then shared[name] = stored[name] end
            stored[name] = nil
        end
    end

    local deathMarkBuild = T("deathMark") > 0 or K("deathMark")
    local flawless = T("flawlessExecution") > 0

    local autoBuilder, autoOpener = AutoBuilder(), AutoOpener(deathMarkBuild)
    local builder = (stored.builder ~= "auto" and K(stored.builder)) and stored.builder or autoBuilder
    local opener = (stored.opener ~= "auto" and K(stored.opener)) and stored.opener or autoOpener

    local defaults = {
        opener = "auto", builder = "auto",
        usePremeditation = true,
        -- The simulator casts it in a fight too, and the game calls it usable there.
        -- Nobody has seen it cast out of stealth in the game yet: off until ticked.
        premeditationInCombat = false,
        useDeathMark = true, deathMarkPoints = 4,
        -- Rupture pays off with Blood Splatter or Hemorrhage, unless Eviscerate is talented up.
        useRupture = (T("bloodSplatter") > 0 or T("hemorrhage") > 0) and not flawless,
        rupturePoints = deathMarkBuild and 4 or 3,
        -- A Death Mark build has better things to do with its points, unless Improved
        -- Slice and Dice is talented: the simulator's list asks for that talent.
        useSliceAndDice = not deathMarkBuild or T("improvedSliceAndDice") > 0, sliceAndDicePoints = 1,
        useEviscerate = not deathMarkBuild or flawless,
        evisceratePoints = (builder == "mutilate" and 3) or (builder == "backstab" and 4) or 5,
        -- Vanish and Preparation have long cooldowns that many players keep for emergencies.
        useExposeArmor = false, useVanish = false, usePreparation = false,
        -- Blade Flurry and Adrenaline Rush are the player's call (more targets, a
        -- burst window), so the helper does not ask for them unless told to.
        useBladeFlurry = false, useAdrenalineRush = false, useColdBlood = true,
        useShank = true, shankEnergy = 80,
        useGhostlyStrike = true, useRiposte = true,
        -- A target that will die soon. 0 seconds switches a rule off, useTime all of them.
        useTime = true,
        fightSeconds = 0, -- 0 = the length learned for this kind of target
        -- Death Mark pays out 6 seconds after the cast and not at all on a dead target.
        finishSeconds = deathMarkBuild and 7 or 6,
        -- The simulator spends from 3 points in the last seconds, on every build.
        finishPoints = 3,
        bleedSeconds = 10,
        sliceSeconds = (COMBAT[key] and 9) or (ASSASSINATION[key] and 14) or 6,
    }
    local v = {}
    for name, default in pairs(defaults) do
        local value
        if SHARED[name] then value = shared[name] else value = stored[name] end
        if value == nil or type(value) ~= type(default) then value = default end
        v[name] = value
    end

    local entries = {}
    local breaks = { energy = {}, hp = {} }
    local function Add(spell, note, when, wait)
        if K(spell) then
            entries[#entries + 1] = { spell = spell, note = note, when = when, wait = wait }
        end
    end
    -- "energy <= n" is cut just above n, "energy >= n" just below it.
    local function EnergyAtMost(n) breaks.energy[#breaks.energy + 1] = n + 0.5 end
    local function EnergyAtLeast(n) breaks.energy[#breaks.energy + 1] = n - 0.5 end

    -- "The target has less than `seconds` left", as a rule and as words for the
    -- list. A target at full health is expected to last `length` seconds, so
    -- the question becomes "is its health under seconds / length percent".
    local length = ns.Tracker.FightLength(v.fightSeconds)
    local function Under(seconds)
        if not v.useTime then
            return function() return false end, "the rules by time are off"
        end
        local percent = math.floor(100 * seconds / length + 0.5)
        if seconds <= 0 or percent < 1 then
            return function() return false end, "never on this kind of target"
        end
        if percent >= 100 then
            -- The whole fight is shorter than that.
            return function() return true end, "always on this kind of target"
        end
        local known = false
        for i = 1, #breaks.hp do known = known or breaks.hp[i] == percent end
        if not known then breaks.hp[#breaks.hp + 1] = percent end
        return function(s) return s.hp < percent end, "under " .. percent .. "% health"
    end
    -- Last seconds: no Death Mark, spend the points. No time for a bleed to pay: no bleeds.
    local Last, lastWords = Under(v.finishSeconds)

    local useGarrote = K("garrote")
    local useGhostly = v.useGhostlyStrike and K("ghostlyStrike") and useGarrote
    -- Only a build with a bleed rule gets the bleed threshold: every threshold
    -- is one more health band for the display to prepare.
    local anyBleed = useGhostly or (v.useVanish and useGarrote) or (v.useRupture and K("rupture"))
        or (v.useExposeArmor and K("exposeArmor"))
    local NoBleeds, bleedWords = Under(anyBleed and v.bleedSeconds or 0)

    if v.usePremeditation then
        -- Asking for stealth here as well: the game's "can be cast" answer may be hidden,
        -- and it says yes in a fight (the rule for that is further down, with a switch).
        Add("premeditation", "in stealth, at 3 or fewer combo points", function(s)
            return s.cp <= 3 and s:Stealthed() and s:Ready("premeditation") and s:Can("premeditation")
        end)
    end

    if opener then
        Add(opener, "from stealth", function(s) return s:Stealthed() end)
    end

    if v.useExposeArmor then
        Add("exposeArmor", "at 5 points when it is not on the target", function(s)
            return s.cp >= 5 and not NoBleeds(s) and not s:Up("exposeArmor")
        end)
    end

    -- Out of stealth Garrote can only be cast under the Ghostly Strike buff.
    if useGhostly then
        Add("garrote", "under the Ghostly Strike buff, when it is not on the target, under 5 points", function(s)
            return s.cp < 5 and not NoBleeds(s) and not s:Up("garrote") and (s:Stealthed() or s:Up("ghostly"))
        end)
    end

    if v.useVanish and useGarrote then
        Add("vanish", "to cast Garrote again when it has dropped", function(s)
            return s.cp < 5 and s:InCombat() and not NoBleeds(s) and not s:Up("garrote")
                and not s:Up("ghostly") and s:Ready("vanish")
        end)
    end

    if v.usePreparation then
        -- Preparation once the cooldowns it brings back are all spent, as in the
        -- simulator's list: Ghostly Strike, Premeditation, Cold Blood, Blade Flurry and
        -- Shank. Not Vanish: it is asked for only when Garrote has dropped, which may
        -- not happen for minutes.
        local resets = {}
        if useGhostly then resets[#resets + 1] = "ghostlyStrike" end
        if v.usePremeditation and K("premeditation") then resets[#resets + 1] = "premeditation" end
        -- Only cooldowns the helper itself asks for: one the player keeps for
        -- later would hold Preparation back for ever.
        if v.useColdBlood and K("coldBlood") then resets[#resets + 1] = "coldBlood" end
        if v.useBladeFlurry and K("bladeFlurry") then resets[#resets + 1] = "bladeFlurry" end
        if v.useShank and K("shank") then resets[#resets + 1] = "shank" end
        -- On a Death Mark build the simulator waits for Rupture to be on the target.
        local needsRupture = deathMarkBuild and v.useRupture and K("rupture")
        if #resets > 0 and K("preparation") then
            EnergyAtMost(75)
            Add("preparation", "when its cooldowns are all spent, at 75 or less energy"
                .. (needsRupture and ", with Rupture on the target" or ""), function(s)
                if s.energy > 75 or not s:InCombat() or not s:Ready("preparation") then return false end
                if needsRupture and not s:Up("rupture") then return false end
                for i = 1, #resets do
                    if s:Ready(resets[i]) then return false end
                end
                return true
            end)
        end
    end

    if v.useBladeFlurry then
        Add("bladeFlurry", "in combat, whenever ready", function(s)
            return s:InCombat() and s:Ready("bladeFlurry")
        end)
    end

    if v.useShank and K("shank") then
        local shankEnergy = v.shankEnergy
        local bootKnife = T("bootKnife") > 0
        EnergyAtMost(shankEnergy)
        Add("shank", "whenever ready at " .. shankEnergy .. " or less energy"
            .. (bootKnife and ", at 3 or fewer points" or ""), function(s)
            return s.energy <= shankEnergy and (not bootKnife or s.cp <= 3) and s:Ready("shank")
        end)
    end

    -- Below Shank, as in the simulator's list: Shank costs 5 energy and gives 40
    -- back, so it pays for the Eviscerate that follows even in the last seconds.
    if v.useTime and v.finishSeconds > 0 then
        Add("eviscerate", "the target's last " .. v.finishSeconds .. " seconds (" .. lastWords .. "): at "
            .. v.finishPoints .. "+ points", function(s) return Last(s) and s.cp >= v.finishPoints end)
    end

    if v.useAdrenalineRush and K("adrenalineRush") then
        local needsSlice = v.useSliceAndDice and K("sliceAndDice")
        EnergyAtMost(50)
        Add("adrenalineRush", "at 50 or less energy" .. (needsSlice and ", with Slice and Dice up" or ""), function(s)
            return s.energy <= 50 and s:InCombat() and s:Ready("adrenalineRush")
                and (not needsSlice or s:Up("sliceAndDice"))
        end)
    end

    if v.usePremeditation and v.premeditationInCombat then
        -- The simulator casts it in a fight too, below Shank and above the finishers.
        Add("premeditation", "in a fight, at 3 or fewer combo points", function(s)
            return s.cp <= 3 and s:InCombat() and s:Ready("premeditation") and s:Can("premeditation")
        end)
    end

    if v.useDeathMark then
        Add("deathMark", "whenever ready at " .. v.deathMarkPoints .. "+ points", function(s)
            return s.cp >= v.deathMarkPoints and not Last(s) and s:Ready("deathMark")
        end)
    end

    if v.useRupture and K("rupture") then
        -- A build that otherwise never casts Eviscerate: the points Rupture would
        -- have taken go into Eviscerate when Rupture has no time left to tick.
        if v.useTime and not v.useEviscerate and v.bleedSeconds > 0 then
            Add("eviscerate", "instead of Rupture in the target's last " .. v.bleedSeconds .. " seconds ("
                .. bleedWords .. "): at " .. v.rupturePoints .. "+ points",
                function(s) return NoBleeds(s) and s.cp >= v.rupturePoints end)
        end
        Add("rupture", "when it is not on the target, at " .. v.rupturePoints .. "+ points", function(s)
            return s.cp >= v.rupturePoints and not NoBleeds(s) and not s:Up("rupture")
        end)
    end

    if v.useSliceAndDice then
        local TooShort = Under(v.sliceSeconds)
        Add("sliceAndDice", "when it has run out, at " .. v.sliceAndDicePoints .. "+ points", function(s)
            return s.cp >= v.sliceAndDicePoints and not TooShort(s) and not s:Up("sliceAndDice")
        end)
    end

    if v.useEviscerate and K("eviscerate") then
        local points = v.evisceratePoints
        -- With Serrated Blades, Eviscerate waits for a Rupture that will outlast it.
        local needsRupture = T("serratedBlades") > 0 and v.useRupture and K("rupture")
        local function Eviscerate(s)
            return s.cp >= points and (not needsRupture or NoBleeds(s) or s:Left("rupture", 3))
        end
        if v.useColdBlood then
            Add("coldBlood", "right before Eviscerate", function(s)
                return Eviscerate(s) and s:Ready("coldBlood")
            end)
        end
        Add("eviscerate", "at " .. points .. "+ points"
            .. (needsRupture and ", with more than 3 seconds of Rupture left" or ""), Eviscerate)
    end

    if useGhostly then
        Add("ghostlyStrike", "under 5 points, when Garrote has 4 seconds or less left", function(s)
            return s.cp < 5 and not NoBleeds(s) and not s:Left("garrote", 4) and not s:Up("ghostly")
                and s:Ready("ghostlyStrike")
        end)
    end

    if v.useRiposte then
        Add("riposte", "whenever a parry has made it available", function(s)
            return s:Proc("riposte") and s:Ready("riposte")
        end)
    end

    -- Hemorrhage is held back just before Ghostly Strike so the energy is there
    -- for Ghostly Strike and the Garrote that follows it.
    local hold = builder == "hemorrhage" and useGhostly
    -- With Hemorrhage 75 energy is also where waiting at 5 points ends (below).
    local spill = builder == "hemorrhage" and K("hemorrhage")
    if hold or spill then EnergyAtLeast(75) end
    local function Hold(s)
        return hold and s.energy < 75 and not NoBleeds(s) and s:Left("garrote", 4) and not s:Left("garrote", 6)
    end
    Add(builder, "under 5 points" .. (hold and "; saved up when Garrote is about to need Ghostly Strike" or ""),
        function(s) return s.cp < 5 and not Hold(s) end)
    if hold then
        Add("ghostlyStrike", "save energy: Ghostly Strike is next", function(s) return s.cp < 5 end, true)
    end

    -- Nothing to press at full combo points: show the finisher that is coming.
    local nextFinisher = (v.useDeathMark and K("deathMark") and "deathMark")
        or (v.useRupture and K("rupture") and "rupture")
        or (K("eviscerate") and "eviscerate")
    if nextFinisher then
        -- Every rule above takes a state under 5 points, so this is 5 points with the
        -- finisher not ready. The simulator presses Hemorrhage then, from 75 energy:
        -- the point is lost, the energy would be lost too.
        if spill then
            Add("hemorrhage", "at 5 points with nothing ready and 75 or more energy: energy must not run over",
                function(s) return s.energy >= 75 end)
        end
        Add(nextFinisher, "at 5 points with nothing ready: wait for it", nil, true)
    else
        Add(builder, "otherwise", nil, true)
    end

    -- What the settings window offers for this build.
    local rows = {}
    local function Row(row, spell)
        row.shared = SHARED[row.key] == true
        if not spell or K(spell) then rows[#rows + 1] = row end
    end
    local function Points(name) return { key = name, min = 1, max = 5, step = 1, suffix = "points" } end
    Row({ kind = "choice", key = "opener", label = "Stealth opener", choices = Choices(OPENERS, autoOpener) }, autoOpener)
    Row({ kind = "choice", key = "builder", label = "Combo point builder", choices = Choices(BUILDERS, autoBuilder) })
    Row({ kind = "toggle", key = "usePremeditation", label = "Premeditation" }, "premeditation")
    if v.usePremeditation then
        Row({ kind = "toggle", key = "premeditationInCombat", label = "... also in a fight (untested)" }, "premeditation")
    end
    Row({ kind = "toggle", key = "useDeathMark", label = "Death Mark from", number = Points("deathMarkPoints") }, "deathMark")
    Row({ kind = "toggle", key = "useRupture", label = "Rupture from", number = Points("rupturePoints") }, "rupture")
    Row({ kind = "toggle", key = "useSliceAndDice", label = "Slice and Dice from", number = Points("sliceAndDicePoints") }, "sliceAndDice")
    Row({ kind = "toggle", key = "useEviscerate", label = "Eviscerate from", number = Points("evisceratePoints") }, "eviscerate")
    Row({ kind = "toggle", key = "useGhostlyStrike", label = "Ghostly Strike for Garrote" }, "ghostlyStrike")
    Row({ kind = "toggle", key = "useShank", label = "Shank up to",
        number = { key = "shankEnergy", min = 20, max = 120, step = 5, suffix = "energy" } }, "shank")
    Row({ kind = "toggle", key = "useRiposte", label = "Riposte" }, "riposte")
    Row({ kind = "toggle", key = "useExposeArmor", label = "Expose Armor" }, "exposeArmor")
    Row({ kind = "toggle", key = "useVanish", label = "Vanish to Garrote again" }, "vanish")
    Row({ kind = "toggle", key = "usePreparation", label = "Preparation when its cooldowns are spent" }, "preparation")
    Row({ kind = "toggle", key = "useBladeFlurry", label = "Blade Flurry" }, "bladeFlurry")
    Row({ kind = "toggle", key = "useAdrenalineRush", label = "Adrenaline Rush" }, "adrenalineRush")
    Row({ kind = "toggle", key = "useColdBlood", label = "Cold Blood before Eviscerate" }, "coldBlood")
    -- A target that will die soon.
    local function Seconds(name, label, max, step)
        return { kind = "number", key = name, label = label, min = 0, max = max, step = step or 1, suffix = "seconds" }
    end
    -- The switch for all of it. Off: the list no longer asks how long the
    -- target has left, and the lines below have nothing to say.
    Row({ kind = "toggle", key = "useTime", label = "Rules by the time the target has left" })
    Row(Seconds("fightSeconds", "Fight length (0 = learned)", 600, 5))
    if v.useTime then
        if anyBleed then Row(Seconds("bleedSeconds", "No bleeds in the last", 30)) end
        if v.useSliceAndDice then Row(Seconds("sliceSeconds", "No Slice and Dice in last", 30), "sliceAndDice") end
        Row(Seconds("finishSeconds", "Finish in the last", 20), "eviscerate")
        Row({ kind = "number", key = "finishPoints", label = "... Eviscerate from", min = 1, max = 5, step = 1, suffix = "points" }, "eviscerate")
    end

    local rotation = {
        key = key, title = title, entries = entries, breaks = breaks, fightLength = length,
        values = v, defaults = defaults, rows = rows, builder = builder, opener = opener,
    }
    Rotations.current = rotation
    return rotation
end

-- Changes one setting: for every build when it is a shared one, otherwise for
-- the active build.
function Rotations.Set(name, value)
    local current = Rotations.current
    if not current then return end
    local stored
    if SHARED[name] then
        if type(ns.db.shared) ~= "table" then ns.db.shared = {} end
        stored = ns.db.shared
    else
        if type(ns.db.settings[current.key]) ~= "table" then ns.db.settings[current.key] = {} end
        stored = ns.db.settings[current.key]
    end
    -- A value equal to the default is not stored, so it keeps following the default.
    if value == current.defaults[name] then stored[name] = nil else stored[name] = value end
    ns.Fire("SETTINGS")
end

-- Back to the defaults for the active build. The shared settings stay.
function Rotations.ResetBuild()
    local current = Rotations.current
    if not current then return end
    ns.db.settings[current.key] = nil
    ns.Fire("SETTINGS")
end

-- Back to the defaults for the settings every build shares.
function Rotations.ResetShared()
    ns.db.shared = {}
    ns.Fire("SETTINGS")
end

-- The priority list as numbered lines of text.
function Rotations.Describe(rotation)
    local lines = {}
    for i = 1, #rotation.entries do
        local entry = rotation.entries[i]
        lines[#lines + 1] = i .. ". " .. (entry.wait and "|cff999999" or "|cffffd200")
            .. ns.SpellName(entry.spell) .. "|r - " .. entry.note
    end
    return lines
end

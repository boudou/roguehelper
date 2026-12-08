-- Talents: reads the talents that are active right now, and reads them again
-- whenever they change (a point spent, a reset, a dual-spec switch).
--
-- WoW Forever stores talents in the "traits" system. Every talent has a fixed
-- definition ID; the lists below give them in the same order as the talent
-- trees of the WoWSims Forever simulator (wowsims/forever, rogue.json).

local _, ns = ...

local Talents = {
    rank = {},              -- [talent key] = points spent in it (missing = 0)
    points = { 0, 0, 0 },   -- points per tree: Assassination, Combat, Subtlety
    readable = false,       -- false when the game gave no talent data
}
ns.Talents = Talents

Talents.TREE_NAMES = { "Assassination", "Combat", "Subtlety" }

local TREES = {
    { -- Assassination
        { "improvedGouge", 135272 }, { "remorselessAttacks", 135253 }, { "malice", 135252 },
        { "ruthlessness", 135251 }, { "improvedExposeArmor", 135247 }, { "improvedSliceAndDice", 135269 },
        { "vigor", 135250 }, { "bloodSplatter", 135248 }, { "lethality", 135246 },
        { "vilePoisons", 135244 }, { "coldBlood", 135245 }, { "improvedPoisons", 135243 },
        { "relentlessStrikes", 145964 }, { "venom", 135242 }, { "improvedKidneyShot", 135241 },
        { "sealFate", 135240 }, { "mutilate", 135239 },
    },
    { -- Combat
        { "coupDeGrace", 135238 }, { "efficientStrikes", 135271 }, { "lightningReflexes", 145370 },
        { "puncturingWounds", 135249 }, { "deflection", 135268 }, { "precision", 135267 },
        { "improvedSprint", 135262 }, { "endurance", 135266 }, { "riposte", 135265 },
        { "composure", 135289 }, { "improvedKick", 135263 }, { "flawlessExecution", 138268 },
        { "weaponExpertise", 135256 }, { "aggression", 135260 }, { "dualWieldSpecialization", 145965 },
        { "bladeFlurry", 135258 }, { "hackAndSlash", 135257 }, { "flashOfSteel", 135270 },
        { "adrenalineRush", 135254 },
    },
    { -- Subtlety
        { "setup", 135281 }, { "masterOfDeception", 135291 }, { "opportunity", 135290 },
        { "dirtyDeeds", 135275 }, { "camouflage", 135286 }, { "improvedAmbush", 135279 },
        { "dirtyTricks", 135287 }, { "initiative", 135285 }, { "premeditation", 135273 },
        { "serratedBlades", 135282 }, { "elusiveness", 135283 }, { "ghostlyStrike", 135284 },
        { "quickGetaway", 142619 }, { "heightenedSenses", 135277 }, { "preparation", 135276 },
        { "hemorrhage", 135278 }, { "bootKnife", 135280 }, { "deathMark", 142618 },
    },
}

local talentByDefinition = {} -- [definition ID] = { key, tree index }
for treeIndex = 1, #TREES do
    for i = 1, #TREES[treeIndex] do
        local talent = TREES[treeIndex][i]
        talentByDefinition[talent[2]] = { key = talent[1], tree = treeIndex }
    end
end

-- The active talent set. With dual spec this is the set of the active group.
local function ActiveConfigID()
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local id = ns.Call(C_ClassTalents.GetActiveConfigID)
        if id then return id end
    end
    local spec = C_SpecializationInfo
    if spec and spec.GetActiveSpecGroup and spec.GetCombatConfigIDForSpecGroup then
        local group = ns.Call(spec.GetActiveSpecGroup)
        return group and ns.Call(spec.GetCombatConfigIDForSpecGroup, group)
    end
end

-- Returns rank table and points per tree, or nil when nothing could be read.
local function Read()
    if not (C_Traits and C_Traits.GetConfigInfo) then return nil end
    local configID = ActiveConfigID()
    local config = configID and ns.Call(C_Traits.GetConfigInfo, configID)
    if type(config) ~= "table" or type(config.treeIDs) ~= "table" then return nil end

    local rank, points, nodesSeen = {}, { 0, 0, 0 }, 0
    for _, treeID in ipairs(config.treeIDs) do
        local nodeIDs = ns.Call(C_Traits.GetTreeNodes, treeID) or {}
        for _, nodeID in ipairs(nodeIDs) do
            local node = ns.Call(C_Traits.GetNodeInfo, configID, nodeID)
            if type(node) == "table" then
                nodesSeen = nodesSeen + 1
                local entryID = (node.activeEntry and node.activeEntry.entryID)
                    or (node.entryIDs and node.entryIDs[1])
                local entry = entryID and ns.Call(C_Traits.GetEntryInfo, configID, entryID)
                local definitionID = type(entry) == "table" and ns.Plain(entry.definitionID) or nil
                local spent = ns.Plain(node.ranksPurchased) or ns.Plain(node.activeRank)
                    or ns.Plain(node.currentRank) or 0
                local talent = definitionID and talentByDefinition[definitionID]
                if talent and spent > 0 then
                    rank[talent.key] = spent
                    points[talent.tree] = points[talent.tree] + spent
                end
            end
        end
    end
    if nodesSeen == 0 then return nil end
    return rank, points
end

local function Signature(rank)
    local parts = {}
    for key, spent in pairs(rank) do parts[#parts + 1] = key .. spent end
    table.sort(parts)
    return table.concat(parts, ",")
end

-- Reads the talents again. Returns true when they differ from the last read.
function Talents.Refresh()
    local ok, rank, points = pcall(Read)
    local before = Talents.signature
    if ok and rank then
        Talents.rank, Talents.points, Talents.readable = rank, points, true
        Talents.signature = Signature(rank)
    else
        Talents.rank, Talents.points, Talents.readable = {}, { 0, 0, 0 }, false
        Talents.signature = "unreadable"
    end
    return Talents.signature ~= before
end

-- Points spent in a talent (0 when not taken).
function ns.Talent(key)
    return Talents.rank[key] or 0
end

-- The tree with the most points (1..3), or nil with no points spent.
function Talents.MainTree()
    local best, most = nil, 0
    for tree = 1, 3 do
        if Talents.points[tree] > most then best, most = tree, Talents.points[tree] end
    end
    return best
end

-- "12/8/31", or nil when the talents could not be read.
function Talents.Summary()
    if not Talents.readable then return nil end
    return Talents.points[1] .. "/" .. Talents.points[2] .. "/" .. Talents.points[3]
end

ns.On("START", function()
    Talents.Refresh()
    local function Changed()
        -- Several of these events fire together; read once, a moment later.
        ns.Soon("talents", 0.4, function()
            if Talents.Refresh() then ns.Fire("TALENTS") end
        end)
    end
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE",
        "CHARACTER_POINTS_CHANGED", "PLAYER_LEVEL_UP", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED",
        "ACTIVE_TALENT_GROUP_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED", "TRAIT_NODE_CHANGED",
    }) do
        ns.OnEvent(event, Changed)
    end
end)

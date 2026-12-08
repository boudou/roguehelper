-- Engine: turns a priority list into something the game can draw without the
-- addon ever looking at a hidden ("secret") value.
--
-- WoW Forever may hide combo points, energy and target health from addons in
-- combat: Lua may hold those numbers but may not compare them. The game will,
-- however, run such a number through a curve and hand the result to SetAlpha.
--
-- So the priority list is not run against the live numbers at all. It is run
-- ahead of time, in plain Lua, once for every combination of "combo points
-- 0..5", "energy band" and "health band" (the bands come from the thresholds
-- the rotation names). That gives, for every spell, the exact set of
-- combinations in which it is the next ability. Each such set becomes a layer
-- with one band per hidden value: 1 inside the set, 0 outside. The display
-- nests one frame per hidden value and gives each the band's result as its
-- alpha; alphas multiply, so a layer is visible exactly when its spell is the
-- next ability.
--
-- A band is evaluated in plain Lua when the live number is readable and by the
-- game (through a Step curve) when it is secret.

local _, ns = ...

local Engine = { curveCheck = "not run" }
ns.Engine = Engine

---------------------------------------------------------------------------
-- Bands
---------------------------------------------------------------------------
-- band = {
--   starts     where each piece begins, as the 0..1 fraction the game reports
--   rawStarts  the same in the value's own unit (combo points only), or nil
--   on         [piece index] = true when the piece belongs to the band
--   curve      game curve over `starts`, or nil when the game has no curves
--   rawCurve   game curve over `rawStarts`, or nil
-- }

local function GameCurve(starts, on)
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType) then return nil end
    local ok, curve = pcall(function()
        local c = C_CurveUtil.CreateCurve()
        c:SetType(Enum.LuaCurveType.Step)
        local last
        for i = 1, #starts do
            local value = on[i] and 1 or 0
            if value ~= last then
                c:AddPoint(starts[i], value)
                last = value
            end
        end
        return c
    end)
    return ok and curve or nil
end

-- The band's value (1 or 0) for a plain number. raw = x is in the value's own unit.
function Engine.Plain(band, x, raw)
    local starts = raw and band.rawStarts or band.starts
    local value = 0
    for i = 1, #starts do
        if x < starts[i] then break end
        value = band.on[i] and 1 or 0
    end
    return value
end

local bandCache = {}

-- The band of `axis` that covers the chosen pieces; nil when it covers all of them.
local function Band(axis, chosen)
    local parts, all = {}, true
    for i = 1, #axis.starts do
        if not chosen[i] then all = false end
        parts[i] = axis.starts[i] .. (chosen[i] and "+" or "-")
    end
    if all then return nil end
    local key = axis.name .. " " .. table.concat(parts, " ")
    local band = bandCache[key]
    if not band then
        local on = {}
        for i = 1, #axis.starts do on[i] = chosen[i] and true or false end
        band = {
            starts = axis.starts, rawStarts = axis.rawStarts, on = on,
            curve = GameCurve(axis.starts, on),
            rawCurve = axis.rawStarts and GameCurve(axis.rawStarts, on) or nil,
        }
        bandCache[key] = band
    end
    return band
end

-- Checks once, with plain numbers, that the game's Step curves behave the way
-- Engine.Plain does. The result is shown by /rh status.
function Engine.CheckCurves()
    local starts, on = { 0, 0.5 }, { false, true }
    local curve = GameCurve(starts, on)
    if not curve then
        Engine.curveCheck = "this game version has no curves"
        return
    end
    local ok, low, high = pcall(function() return curve:Evaluate(0.25), curve:Evaluate(0.75) end)
    if not ok then
        Engine.curveCheck = "curves exist, Evaluate could not be called"
    elseif ns.Plain(low) == 0 and ns.Plain(high) == 1 then
        Engine.curveCheck = "ok"
    else
        Engine.curveCheck = "curves give unexpected results"
    end
end

---------------------------------------------------------------------------
-- Axes
---------------------------------------------------------------------------
-- An axis is one hidden value cut into pieces.
--   name     the field the rotation reads (state.cp, state.energy, state.hp)
--   starts   where each piece begins (0..1 fraction)
--   samples  one plain value per piece, handed to the rotation ahead of time
--   read     function(band) -> true, alpha   or   false when it cannot be read

-- Whole numbers 0..max (combo points).
function Engine.CountAxis(name, max, read)
    local starts, rawStarts, samples = {}, {}, {}
    for count = 0, max do
        starts[#starts + 1] = count == 0 and 0 or (count - 0.5) / max
        rawStarts[#rawStarts + 1] = count == 0 and 0 or count - 0.5
        samples[#samples + 1] = count
    end
    return { name = name, starts = starts, rawStarts = rawStarts, samples = samples, read = read }
end

-- A range 0..top cut at the given breaks (energy, health percent).
function Engine.RangeAxis(name, breaks, top, read)
    local sorted = {}
    for i = 1, #breaks do
        if breaks[i] > 0 and breaks[i] < top then sorted[#sorted + 1] = breaks[i] end
    end
    table.sort(sorted)
    local starts, samples = { 0 }, {}
    local low = 0
    for i = 1, #sorted do
        if sorted[i] > low then
            samples[#samples + 1] = (low + sorted[i]) / 2
            starts[#starts + 1] = sorted[i] / top
            low = sorted[i]
        end
    end
    samples[#samples + 1] = (low + top) / 2
    return { name = name, starts = starts, samples = samples, read = read }
end

---------------------------------------------------------------------------
-- Compiling a priority list into layers
---------------------------------------------------------------------------
local function SetKey(chosen, count)
    local parts = {}
    for i = 1, count do parts[i] = chosen[i] and "1" or "0" end
    return table.concat(parts)
end

-- The first entry of the priority list that applies in this state.
local function Winner(entries, state)
    for i = 1, #entries do
        local entry = entries[i]
        if not entry.when or entry.when(state) then return entry end
    end
end

-- Runs the priority list for every combination of pieces and returns the
-- layers: { entry = <winning entry>, bands = { [axis index] = band or nil } }.
-- `state` answers the plain questions (stealth, tracked buffs ...); the hidden
-- fields are filled in here with each piece's sample value.
function Engine.Compile(entries, state, axes)
    -- One item per combination: the winner and, per axis, the single piece.
    local items = {}
    local index = {}
    local function Visit(depth)
        if depth > #axes then
            local entry = Winner(entries, state)
            if entry then
                local sets = {}
                for a = 1, #axes do sets[a] = { [index[a]] = true } end
                items[#items + 1] = { entry = entry, sets = sets }
            end
            return
        end
        local axis = axes[depth]
        for piece = 1, #axis.samples do
            index[depth] = piece
            state[axis.name] = axis.samples[piece]
            Visit(depth + 1)
        end
    end
    Visit(1)

    -- Merge along one axis at a time: items with the same winner that agree
    -- on every other axis become one item covering several pieces of this one.
    for a = 1, #axes do
        local merged, byKey = {}, {}
        for i = 1, #items do
            local item = items[i]
            local parts = { tostring(item.entry) }
            for other = 1, #axes do
                if other ~= a then
                    parts[#parts + 1] = SetKey(item.sets[other], #axes[other].samples)
                end
            end
            local key = table.concat(parts, "/")
            local target = byKey[key]
            if target then
                for piece in pairs(item.sets[a]) do target.sets[a][piece] = true end
            else
                byKey[key] = item
                merged[#merged + 1] = item
            end
        end
        items = merged
    end

    local layers = {}
    for i = 1, #items do
        local item = items[i]
        local bands = {}
        for a = 1, #axes do
            bands[a] = Band(axes[a], item.sets[a])
        end
        layers[i] = { entry = item.entry, bands = bands, alphas = {} }
    end
    return layers
end

-- Evaluates every band the layers use against the live values and stores the
-- results (which may be secret) in layer.alphas[axis index], ready for
-- SetAlpha. Never inspects a result. An axis that could not be read gets
-- axis.failed = true and alpha 0.
local results, done = {}, {}
function Engine.Read(layers, axes)
    for band in pairs(done) do
        done[band] = nil
        results[band] = nil
    end
    for a = 1, #axes do axes[a].failed = nil end
    for i = 1, #layers do
        local layer = layers[i]
        for a = 1, #axes do
            local band = layer.bands[a]
            if not band then
                layer.alphas[a] = 1
            else
                if not done[band] then
                    local ok, alpha = axes[a].read(band)
                    if ok then
                        results[band] = alpha
                    else
                        results[band] = 0
                        axes[a].failed = true
                    end
                    done[band] = true
                end
                layer.alphas[a] = results[band]
            end
        end
    end
end

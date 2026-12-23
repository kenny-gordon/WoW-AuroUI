-- AuroBars' armor damage figure: Blizzard's DurabilityFrame, the small armored
-- figure that shows while gear is damaged or broken. Blizzard puts it at the
-- screen's right edge, on top of AuroBars' columns. AuroBars anchors it to a
-- holder below the columns instead, and the layout editor moves it. When it
-- shows, its colors and its tooltip stay Blizzard's.
--
-- As with the loot rolls (LootRolls.lua), only the anchor changes: the parent
-- and fields stay Blizzard's, because writing those would taint its layout code.
local addonName, bars = ...
local engine = AuroEngine
local unpack = unpack or table.unpack

-- The figure at its widest, with a weapon on one side and a shield on the other.
local WIDTH, HEIGHT = 92, 75
local GAP = 6

local holder = CreateFrame("Frame", "AuroBarsDurability", UIParent)
holder:SetSize(WIDTH, HEIGHT)
holder:SetClampedToScreen(true)
holder:Hide()

local placing, anchoring, watched = false, false, nil
local native -- Blizzard's own anchor, for when this is turned off

local function figure()
    local frame = _G.DurabilityFrame
    if type(frame) ~= "table" or type(frame.SetPoint) ~= "function" then return nil end
    if frame.IsForbidden and frame:IsForbidden() then return nil end
    return frame
end

-- Edit Mode wraps SetPoint and ClearAllPoints with its own bookkeeping; the
-- originals leave that alone.
local function setAnchor(frame, ...)
    if InCombatLockdown() and frame.IsProtected and frame:IsProtected() then return end
    local clear, set = frame.ClearAllPointsBase or frame.ClearAllPoints, frame.SetPointBase or frame.SetPoint
    anchoring = true
    clear(frame)
    set(frame, ...)
    anchoring = false
end

local function remember(frame)
    local point, relative, relPoint, x, y = frame:GetPoint(1)
    if point and relative ~= holder then native = { point, relative or UIParent, relPoint, x, y } end
end

-- Blizzard anchors the figure again whenever gear or the frames around it change.
-- Edit Mode's wrapper calls SetPointBase, and Blizzard also calls that directly
-- after a loading screen, so it is the one to watch.
local function watch(frame)
    if watched == frame then return end
    watched = frame
    remember(frame)
    hooksecurefunc(frame, frame.SetPointBase and "SetPointBase" or "SetPoint", function()
        if anchoring then return end
        remember(frame)
        if placing then setAnchor(frame, "CENTER", holder, "CENTER", 0, 0) end
    end)
end

-- Edit Mode's size setting scales the figure.
local function size()
    local frame = figure()
    local scale = frame and frame:GetScale() or 1
    return WIDTH * scale, HEIGHT * scale
end

-- Below the right-edge columns when there is room above the bottom corner,
-- else beside them, above the first loot roll.
local function default()
    local db = bars.db
    local width, height = size()
    local x, bottom = -4, nil
    for _, key in ipairs({ "4", "5" }) do
        local barWidth, barHeight = bars:Footprint(key)
        if bars:IsShownBar(key) and barWidth > 0 and not bars:Config(key).moved then
            local edge = bars:ActiveDefault(key).y - barHeight / 2
            bottom = math.min(bottom or edge, edge)
            x = x - barWidth - db.barSpacing
        end
    end
    local floor = bars:CornerTop() + engine.Layout:GetInset("BOTTOM") - UIParent:GetHeight() / 2
    local _, _, rollBottom, rollHeight = bars:LootSpot()
    -- Wider than the columns, it reaches over the first roll, which starts a gap left
    -- of them: stay above that too.
    if -4 - width < x - GAP then floor = floor + rollHeight + GAP end
    if bottom and bottom - GAP - height >= floor then
        return "RIGHT", -4, bottom - GAP - height / 2
    end
    return "BOTTOMRIGHT", x, rollBottom + rollHeight + GAP
end

bars:RegisterExtra("durability", {
    label = "Armor damage",
    frame = holder,
    config = function() return bars.db.durability end,
    size = size,
    shown = function() return bars.db.durability.enabled and figure() ~= nil end,
    default = default,
    apply = function(own)
        placing = own and true or false
        holder:SetShown(placing)
        local frame = figure()
        if not frame then return end
        if placing then
            holder:SetSize(size())
            if holder:GetNumPoints() == 0 then engine.Layout:Place(holder, bars.db.durability.position) end
            watch(frame)
            setAnchor(frame, "CENTER", holder, "CENTER", 0, 0)
        elseif native and select(2, frame:GetPoint(1)) == holder then
            setAnchor(frame, unpack(native))
        end
    end,
})

-- /auro report: a figure on screen sits in AuroBars' spot.
function bars:DurabilitySelfTest(add)
    local frame = figure()
    if not (placing and frame and frame:IsShown()) then return end
    local _, relative = frame:GetPoint(1)
    if relative ~= holder then add("warn", "The armor damage figure was moved back by Blizzard or another addon.") end
end

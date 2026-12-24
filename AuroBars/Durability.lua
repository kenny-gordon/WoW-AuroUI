-- AuroBars' armor damage figure and vehicle seats: Blizzard's DurabilityFrame,
-- the small armored figure that shows while gear is damaged or broken, and
-- VehicleSeatIndicator, the picture of a vehicle's seats. Blizzard puts both
-- at the screen's right edge, on top of AuroBars' columns. AuroBars anchors
-- each to a holder clear of the columns instead, and the layout editor moves
-- it. When they show, their looks and their tooltips stay Blizzard's.
--
-- As with the loot rolls (LootRolls.lua), only the anchor changes: the parent
-- and fields stay Blizzard's, because writing those would taint its layout code.
local addonName, bars = ...
local engine = AuroEngine
local unpack = unpack or table.unpack

-- The figure at its widest, with a weapon on one side and a shield on the other.
local WIDTH, HEIGHT = 92, 75
local SEATS = 128
local GAP = 6
-- The top right corner's height that the minimap takes.
local MINIMAP = 240

-- Puts one of Blizzard's frames on a holder of AuroBars' own.
-- spec: key (its settings), global, holder, label, width, height, default,
-- warning (for /auro report).
local adopted = {}
local function adopt(spec)
    local holder = CreateFrame("Frame", spec.holder, UIParent)
    holder:SetSize(spec.width, spec.height)
    holder:SetClampedToScreen(true)
    holder:Hide()

    local placing, anchoring, watched = false, false, nil
    local native -- Blizzard's own anchor, for when this is turned off

    local function blizzard()
        local frame = _G[spec.global]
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

    -- Blizzard anchors it again whenever the frames around it change.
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

    -- Edit Mode's size setting scales it.
    local function size()
        local frame = blizzard()
        local scale = frame and frame:GetScale() or 1
        return spec.width * scale, spec.height * scale
    end

    bars:RegisterExtra(spec.key, {
        label = spec.label,
        frame = holder,
        config = function() return bars.db[spec.key] end,
        size = size,
        shown = function() return bars.db[spec.key].enabled and blizzard() ~= nil end,
        default = function() return spec.default(size()) end,
        apply = function(own)
            placing = own and true or false
            holder:SetShown(placing)
            local frame = blizzard()
            if not frame then return end
            if placing then
                holder:SetSize(size())
                if holder:GetNumPoints() == 0 then engine.Layout:Place(holder, bars.db[spec.key].position) end
                watch(frame)
                setAnchor(frame, "CENTER", holder, "CENTER", 0, 0)
            elseif native and select(2, frame:GetPoint(1)) == holder then
                setAnchor(frame, unpack(native))
            end
        end,
    })
    adopted[#adopted + 1] = function(add)
        local frame = blizzard()
        if not (placing and frame and frame:IsShown()) then return end
        local _, relative = frame:GetPoint(1)
        if relative ~= holder then add("warn", spec.warning) end
    end
end

-- The right-edge columns' top in screen units (nil without any), and the free
-- spot beside them above the first loot roll, and the loot rolls' top when all
-- four show.
local function columns()
    local db, layout = bars.db, engine.Layout
    local x, top = -4, nil
    for _, key in ipairs({ "4", "5" }) do
        local barWidth, barHeight = bars:Footprint(key)
        if bars:IsShownBar(key) and barWidth > 0 and not bars:Config(key).moved then
            local _, y = layout:CentreOf(bars:ActiveDefault(key), barWidth, barHeight)
            top = math.max(top or -math.huge, y + barHeight / 2)
            x = x - barWidth - db.barSpacing
        end
    end
    local _, _, rollBottom, rollHeight, stackHeight = bars:LootSpot()
    return top, x, rollBottom + rollHeight + GAP, rollBottom + stackHeight
end

-- On top of the right-edge columns when that stays below the minimap, else
-- beside them. The third result says which.
local function figureSpot(_, height)
    local layout = engine.Layout
    local top, x, y = columns()
    local half = UIParent:GetHeight() / 2
    if top and top + GAP + height <= half - MINIMAP - layout:GetInset("TOP") then
        return "BOTTOMRIGHT", -4, top + GAP + half - layout:GetInset("BOTTOM"), true
    end
    return "BOTTOMRIGHT", x, y, false
end

adopt({ key = "durability", global = "DurabilityFrame", holder = "AuroBarsDurability", label = "Armor damage",
    width = WIDTH, height = HEIGHT,
    default = function(width, height)
        local point, x, y = figureSpot(width, height)
        return point, x, y
    end,
    warning = "The armor damage figure was moved back by Blizzard or another addon." })

-- Beside the columns, above every loot roll or as high as the minimap lets it,
-- and above the armor figure when that stands there too.
adopt({ key = "seats", global = "VehicleSeatIndicator", holder = "AuroBarsVehicleSeats", label = "Vehicle seats",
    width = SEATS, height = SEATS,
    default = function(_, seatsHeight)
        local layout = engine.Layout
        local _, x, y, rolls = columns()
        local room = UIParent:GetHeight() - MINIMAP - layout:GetInset("TOP") - layout:GetInset("BOTTOM") - seatsHeight
        y = math.max(y, math.min(rolls, room))
        local figure = bars.extras.durability
        if bars:IsShownBar("durability") and not figure.config().moved then
            local width, height = figure.size()
            local _, _, bottom, above = figureSpot(width, height)
            if not above then y = math.max(y, bottom + height + GAP) end
        end
        return "BOTTOMRIGHT", x, y
    end,
    warning = "The vehicle seats were moved back by Blizzard or another addon." })

-- /auro report: what is on screen sits in AuroBars' spot.
function bars:DurabilitySelfTest(add)
    for _, test in ipairs(adopted) do test(add) end
end

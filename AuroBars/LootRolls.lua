-- AuroBars' loot rolls (BAR-19): Blizzard's need, greed and pass windows.
-- Blizzard stacks them just above its own action bars, which is on top of
-- AuroBars' bars. AuroBars anchors their container to a holder instead, to the
-- right of the target frame, and the layout editor moves it. The windows, their
-- buttons and the stacking (upwards) stay Blizzard's, and so do the loot
-- messages Blizzard stacks on top of them.
--
-- The container is not a protected frame, so this works in combat too, when
-- many rolls start. Only its anchor changes: its parent and fields stay
-- Blizzard's, because writing those would taint Blizzard's layout code.
local addonName, bars = ...
local engine = AuroEngine

-- One roll window with its border. Blizzard gives each a slot 100 high and
-- centres it there, so the container starts below the holder by half the rest.
local WIDTH, HEIGHT, SLOT = 286, 76, 100
local MOST = 4 -- Blizzard's roll windows, stacked upwards
local GAP = 6
-- The outer edge of the target frame from the screen's middle, with its iron
-- edge, elite horns and raid marker; and the height that clears the frames above
-- the target, for screens too narrow to fit a roll beside it.
local TARGET_EDGE, ABOVE_FRAMES = 560, 360

local holder = CreateFrame("Frame", "AuroBarsLootRolls", UIParent)
holder:SetSize(WIDTH, HEIGHT)
holder:SetClampedToScreen(true)
holder:Hide()

local placing, anchoring, watched = false, false, nil

local function container()
    local frame = _G.GroupLootContainer
    if type(frame) ~= "table" or type(frame.SetPoint) ~= "function" then return nil end
    if frame.IsForbidden and frame:IsForbidden() then return nil end
    return frame
end

local function anchor(frame)
    if anchoring or not placing then return end
    if InCombatLockdown() and frame.IsProtected and frame:IsProtected() then return end
    anchoring = true
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOM", holder, "BOTTOM", 0, (HEIGHT - SLOT) / 2)
    anchoring = false
end

-- Blizzard anchors the container again whenever a roll starts or ends.
local function watch(frame)
    if watched == frame then return end
    watched = frame
    hooksecurefunc(frame, "SetPoint", anchor)
end

-- The lowest free height in the bottom right corner: the bars' bottom edge, or
-- above the micro menu and bags while those hold the corner.
function bars:CornerTop()
    local y = self.db.bottomOffset
    if engine.Layout:IsBlizzard() then return y end
    for _, key in ipairs({ "bags", "micro" }) do
        local extra = self.extras[key]
        if extra and self:IsShownBar(key) and not extra.config().moved then
            local _, height = extra.size()
            local _, _, bottom = extra.default()
            y = math.max(y, bottom + height + GAP)
        end
    end
    return y
end

-- Left of the right-edge columns, level with the bars' bottom edge, or above
-- the micro menu and bags while those hold the corner.
local function default()
    local db = bars.db
    local x = -4
    for _, key in ipairs({ "4", "5" }) do
        local width = bars:Footprint(key)
        if bars:IsShownBar(key) and width > 0 and not bars:Config(key).moved then x = x - width - db.barSpacing end
    end
    x = x - GAP
    local y = bars:CornerTop()
    if UIParent:GetWidth() / 2 + x - WIDTH < TARGET_EDGE then y = math.max(y, ABOVE_FRAMES) end
    return "BOTTOMRIGHT", x, y
end

-- The first roll's default spot and its height (Durability.lua stays clear of it).
function bars:LootSpot()
    local point, x, y = default()
    return point, x, y, HEIGHT, MOST * SLOT
end

bars:RegisterExtra("loot", {
    label = "Loot rolls",
    frame = holder,
    config = function() return bars.db.loot end,
    size = function() return WIDTH, HEIGHT end,
    shown = function() return bars.db.loot.enabled and container() ~= nil end,
    default = default,
    apply = function(own)
        placing = own and true or false
        holder:SetShown(placing)
        -- Turned off: Blizzard places the next roll itself.
        if not placing then return end
        if holder:GetNumPoints() == 0 then engine.Layout:Place(holder, bars.db.loot.position) end
        local frame = container()
        watch(frame)
        if frame:IsShown() then anchor(frame) end
    end,
})

-- /auro report: a roll on screen sits in AuroBars' spot.
function bars:LootSelfTest(add)
    local frame = container()
    if not (placing and frame and frame:IsShown()) then return end
    local _, relative = frame:GetPoint(1)
    if relative ~= holder then add("warn", "Loot rolls were moved back by Blizzard or another addon.") end
end

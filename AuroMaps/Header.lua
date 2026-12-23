-- AuroMaps header: the zone text, coordinates, difficulty badge and corner
-- icons sit on a thin dark strip above or below the map (headerStrip,
-- headerSide), so map pins from other addons never cover them; off, they sit
-- inside the map's edges. The icons can
-- also stay hidden until the pointer is over the map or the strip
-- (buttonsOnHover).
local _, maps = ...
local engine = AuroEngine
local Skin = engine.Skin
local Try = maps.Try

-- In the map's own units: an icon with its inset above and below, and a
-- second line for the coordinates when they are on.
local COORDS_LINE = 12
local function stripHeight()
    local height = maps.ICON_SIZE + 2 * maps.ICON_INSET
    if maps.active and maps.db and maps.db.coords then height = height + COORDS_LINE end
    return height
end

-- What the zone text and icons are placed on: the strip, or the map itself.
function maps.HeaderAnchor()
    if maps.stripShown and maps.header then return maps.header end
    return maps.Map()
end

-- How far the strip reaches past the map, in the map's units (0 without it).
function maps:StripHeight()
    return self.stripShown and stripHeight() or 0
end

-- The strip's height above and below the map, for the mover.
function maps:StripExtent()
    local height = self:StripHeight()
    if self.stripSide == "top" then return height, 0 end
    return 0, height
end

-- Layout ----------------------------------------------------------------------------------------

-- The zone text stays centered and clear of the icons on both sides. The frame
-- itself ends there, not only its text: the secure button that opens the world
-- map covers the whole frame (Opener.lua) and would take the icons' clicks.
function maps:PlaceZone()
    local zone = self.zone
    if not zone then return end
    local anchor = maps.HeaderAnchor()
    local size, inset, gap = maps.ICON_SIZE, maps.ICON_INSET, maps.ICON_GAP
    local left = self.shortcutsRight or inset
    local right = inset
    local compartment = rawget(_G, "AddonCompartmentFrame")
    if self.compartmentSkinned and type(compartment) == "table" and compartment:IsShown() then
        right = right + size + gap
    end
    if self.toggle and self.toggle:IsShown() then right = right + size + gap end
    local side = math.max(4, left, right)
    zone:ClearAllPoints()
    local y = self.stripShown and -2 or -3
    zone:SetPoint("TOPLEFT", anchor, "TOPLEFT", side, y)
    zone:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -side, y)
    zone.text:ClearAllPoints()
    zone.text:SetPoint("LEFT", zone, "LEFT", 0, 0)
    zone.text:SetPoint("RIGHT", zone, "RIGHT", 0, 0)
    -- An icon came or went while the pointer was on the zone text.
    if engine.Opener:Covers(zone) then engine.Opener:Follow() end
    if self.difficulty then
        self.difficulty:ClearAllPoints()
        self.difficulty:SetPoint("TOPLEFT", anchor, "TOPLEFT", inset, -inset)
    end
    -- Coordinates: the strip's second line, or inside the map's bottom edge.
    local coords = self.coords
    if coords then
        coords:ClearAllPoints()
        if self.stripShown then
            coords:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 1)
            coords:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 1)
            coords:SetHeight(COORDS_LINE + 2)
        else
            coords:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 3)
            coords:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 3)
            coords:SetHeight(18)
        end
    end
end

-- Buttons on mouseover --------------------------------------------------------------------------

local function hoverButtons()
    local list = {}
    for _, button in pairs(maps.shortcuts or {}) do list[#list + 1] = button end
    if maps.toggle then list[#list + 1] = maps.toggle end
    local compartment = rawget(_G, "AddonCompartmentFrame")
    if maps.compartmentSkinned and type(compartment) == "table" then list[#list + 1] = compartment end
    return list
end

local function pointerNear()
    local map, header = maps.Map(), maps.header
    local over = select(2, Try(map, "IsMouseOver")) == true
    if not over and maps.stripShown and header then over = header:IsMouseOver() == true end
    if not over and maps.drawer and maps.drawer:IsShown() then over = true end
    return over
end

function maps:ApplyHover()
    local hide = self.active and self.db and self.db.buttonsOnHover and not self.hovering or false
    for _, button in ipairs(hoverButtons()) do Try(button, "SetAlpha", hide and 0 or 1) end
end

-- The pointer arrived over the map, the strip or an icon: show the icons.
function maps:WakeHover()
    if not (self.active and self.db and self.db.buttonsOnHover) or self.hovering then return end
    self.hovering = true
    self:ApplyHover()
end

-- The pointer left one of them (or the drawer closed): once it is over none
-- of them, hide the icons again.
function maps:LeaveHover()
    if not self.hovering then return end
    self.handle:Debounce("hover", function()
        if not maps.hovering or pointerNear() then return end
        maps.hovering = nil
        maps:ApplyHover()
    end, 0.3)
end

-- Apply -----------------------------------------------------------------------------------------

local function setupHeader()
    local map = maps.Map()
    local header = CreateFrame("Frame", nil, map)
    maps.handle:SetAppearanceOwner(header)
    -- Under the zone text (map + 4) and the icons (map + 5).
    header:SetFrameLevel(maps.Number(map, "GetFrameLevel", 1) + 3)
    Skin:Flat(header, "window", "border")
    header:EnableMouse(true)
    header:SetScript("OnEnter", function() maps:WakeHover() end)
    header:SetScript("OnLeave", function() maps:LeaveHover() end)
    header:Hide()
    return header
end

function maps:ApplyHeader(db)
    local map = maps.Map()
    local strip = self.active and db.headerStrip and map ~= nil or false
    if strip and not self.header then self.header = setupHeader() end
    if self.active and map then
        maps.HookScript(map, "OnEnter", "hoverEnter", function() maps:WakeHover() end)
        maps.HookScript(map, "OnLeave", "hoverLeave", function() maps:LeaveHover() end)
    end
    local side = db.headerSide == "bottom" and "bottom" or "top"
    local height = strip and stripHeight() or 0
    local changed = (self.stripShown == true) ~= strip or self.stripSide ~= side or self.stripHeight ~= height
    self.stripShown, self.stripSide, self.stripHeight = strip, side, height
    if self.header then
        local header = self.header
        if strip then
            -- Shares the map border's line.
            local px = (self.border and self.border:IsShown()) and engine.Pixel:Px(1, map) or 0
            header:ClearAllPoints()
            if side == "top" then
                header:SetPoint("BOTTOMLEFT", map, "TOPLEFT", -px, 0)
                header:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", px, 0)
            else
                header:SetPoint("TOPLEFT", map, "BOTTOMLEFT", -px, 0)
                header:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", px, 0)
            end
            header:SetHeight(engine.Pixel:Snap(height, header))
        end
        header:SetShown(strip)
    end
    if not (self.active and db.buttonsOnHover) then self.hovering = nil end
    -- The mover covers the map and the strip.
    if changed then self:QueuePosition() end
end

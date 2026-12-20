-- AuroMaps info: the zone text (colored by PvP status; it opens the world
-- map, as Blizzard's zone button does), coordinates, the instance difficulty
-- badge and ping names. Forever has no difficulty frame of its own, so the
-- badge is the only one.
local _, maps = ...
local engine = AuroEngine
local UI, Skin, Media = engine.UI, engine.Skin, engine.Media
local Try = maps.Try

local ZONE_COLORS = {
    sanctuary = { 0.41, 0.8, 0.94 }, friendly = { 0.1, 1, 0.1 }, hostile = { 1, 0.1, 0.1 },
    contested = { 1, 0.7, 0 }, combat = { 1, 0.1, 0.1 }, arena = { 1, 0.1, 0.1 },
}
local ZONE_DEFAULT = { 1, 0.82, 0 }
local PVP_LABELS = {
    sanctuary = "Sanctuary", friendly = "Friendly territory", hostile = "Hostile territory",
    contested = "Contested territory", combat = "Combat zone", arena = "Free-for-all PvP",
}
maps.ZONE_COLORS = ZONE_COLORS

local function pvpType()
    local zonePvP = type(C_PvP) == "table" and C_PvP.GetZonePVPInfo
    if type(zonePvP) ~= "function" then return nil end
    local ok, kind = pcall(zonePvP)
    return ok and engine.SafeString(kind, nil) or nil
end

function maps.ZoneColor()
    return ZONE_COLORS[pvpType()] or ZONE_DEFAULT
end

local function tooltipOwner(frame)
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
end
maps.TooltipOwner = tooltipOwner

local function label(point, y, kind)
    local map = maps.Map()
    local frame = CreateFrame(kind or "Frame", nil, map)
    maps.handle:SetAppearanceOwner(frame)
    frame:SetHeight(18)
    -- Under the corner icons and badge (map + 5): the zone text spans the
    -- top edge and would take their clicks.
    frame:SetFrameLevel(maps.Number(map, "GetFrameLevel", 1) + 4)
    frame:SetPoint(point .. "LEFT", map, point .. "LEFT", 0, y)
    frame:SetPoint(point .. "RIGHT", map, point .. "RIGHT", 0, y)
    frame.text = UI.Text(frame, "", 12)
    frame.text:SetPoint("LEFT", frame, "LEFT", 4, 0)
    frame.text:SetPoint("RIGHT", frame, "RIGHT", -4, 0)
    frame.text:SetJustifyH("CENTER")
    frame.text:SetWordWrap(false)
    frame:Hide()
    return frame
end

-- Zone text -------------------------------------------------------------------------------------

function maps.WorldMapOpener()
    if type(ToggleWorldMap) == "function" then return ToggleWorldMap end
end

function maps:UpdateZone()
    local zone = self.zone
    if not zone then return end
    local show = self.active and self.db.zoneText or false
    zone:SetShown(show)
    if not show then return end
    local text = type(GetMinimapZoneText) == "function" and GetMinimapZoneText() or ""
    local color = maps.ZoneColor()
    zone.text:SetText(engine.SafeString(text, ""))
    zone.text:SetTextColor(color[1], color[2], color[3], 1)
end

local function setupZone()
    local zone = label("TOP", -3, "Button")
    zone:RegisterForClicks("LeftButtonUp")
    zone:SetScript("OnClick", function()
        local open = maps.WorldMapOpener()
        if open then pcall(open) end
    end)
    zone:SetScript("OnEnter", function(self)
        tooltipOwner(self)
        local name = type(GetZoneText) == "function" and engine.SafeString(GetZoneText(), "") or ""
        local sub = type(GetSubZoneText) == "function" and engine.SafeString(GetSubZoneText(), "") or ""
        GameTooltip:AddLine(name ~= "" and name or engine.SafeString(self.text:GetText(), ""), 1, 1, 1)
        if sub ~= "" and sub ~= name then GameTooltip:AddLine(sub, 0.9, 0.9, 0.9) end
        local pvp = pvpType()
        local color = ZONE_COLORS[pvp]
        if PVP_LABELS[pvp] and color then GameTooltip:AddLine(PVP_LABELS[pvp], color[1], color[2], color[3]) end
        local muted = Skin:GetColors(maps.name).muted
        GameTooltip:AddLine("Click: open the world map", muted[1], muted[2], muted[3])
        GameTooltip:Show()
    end)
    zone:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
    return zone
end

-- Coordinates -----------------------------------------------------------------------------------
-- Polled twice a second, only while the map is on screen.

function maps.PlayerCoords()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    mapID = ok and engine.SafeNumber(mapID) or nil
    if not mapID then return end
    local okPosition, position = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not okPosition or type(position) ~= "table" or type(position.GetXY) ~= "function" then return end
    local x, y = position:GetXY()
    x, y = engine.SafeNumber(x), engine.SafeNumber(y)
    if not x or not y or (x == 0 and y == 0) then return end
    return x * 100, y * 100
end

local COORD_FORMATS = { [0] = "%.0f, %.0f", [1] = "%.1f, %.1f", [2] = "%.2f, %.2f" }
maps.COORD_FORMATS = COORD_FORMATS

function maps:CoordsText()
    local x, y = maps.PlayerCoords()
    if not x then return "" end
    return string.format(COORD_FORMATS[self.db.coordsPrecision] or COORD_FORMATS[1], x, y)
end

function maps:UpdateCoords()
    local coords = self.coords
    if not coords then return false end
    local show = self.active and self.db.coords or false
    coords:SetShown(show)
    if not show then return false end
    local map = maps.Map()
    if map and type(map.IsVisible) == "function" and not map:IsVisible() then return false end
    local text = self:CoordsText()
    if text ~= self.coordsText then
        self.coordsText = text
        coords.text:SetText(text)
    end
    return true
end

-- The ticker sleeps while the map is hidden; the map's OnShow wakes it.
function maps:ScheduleCoords()
    if not self:UpdateCoords() then return self.handle:StopTicker("coords") end
    self.handle:Ticker("coords", 0.5, function() return maps:UpdateCoords() end)
end

-- Instance difficulty ---------------------------------------------------------------------------

local DIFFICULTY_COLORS = { normal = { 1, 1, 1 }, heroic = { 1, 0.5, 0.1 }, mythic = { 0.75, 0.4, 1 } }

-- "5", "40", "10H", "25M" inside instances; nil outside.
function maps.DifficultyInfo()
    if type(GetInstanceInfo) ~= "function" then return nil end
    local ok, _, instanceType, difficultyID, difficultyName, maxPlayers, _, _, _, groupSize = pcall(GetInstanceInfo)
    instanceType = ok and engine.SafeString(instanceType, nil) or nil
    if instanceType ~= "party" and instanceType ~= "raid" and instanceType ~= "scenario" then return nil end
    local size = engine.SafeNumber(groupSize, 0)
    if size <= 0 then size = engine.SafeNumber(maxPlayers, 0) end
    local kind = "normal"
    local id = engine.SafeNumber(difficultyID)
    if id and type(GetDifficultyInfo) == "function" then
        local okInfo, _, _, isHeroic, _, displayHeroic, displayMythic = pcall(GetDifficultyInfo, id)
        if okInfo then
            if displayMythic == true then kind = "mythic"
            elseif displayHeroic == true or isHeroic == true then kind = "heroic" end
        end
    end
    local suffix = kind == "mythic" and "M" or kind == "heroic" and "H" or ""
    local text = size > 0 and (tostring(size) .. suffix) or (suffix ~= "" and suffix or "*")
    return text, kind, engine.SafeString(difficultyName, nil)
end

local function sizeBadge(badge)
    local width = engine.SafeNumber(badge.text:GetStringWidth(), 12)
    badge:SetWidth(engine.Pixel:Snap(math.max(18, width + 8), badge))
end

function maps:UpdateDifficulty()
    local badge = self.difficulty
    if not badge then return end
    local text, kind, name
    if self.active and self.db.difficulty then text, kind, name = maps.DifficultyInfo() end
    if not text then
        badge:Hide()
    else
        local color = DIFFICULTY_COLORS[kind]
        badge.text:SetText(text)
        badge.text:SetTextColor(color[1], color[2], color[3], 1)
        badge.name = name
        sizeBadge(badge)
        badge:Show()
    end
    if self.PlaceShortcuts then self:PlaceShortcuts() end
end

local function setupDifficulty()
    local map = maps.Map()
    local badge = CreateFrame("Frame", nil, map)
    maps.handle:SetAppearanceOwner(badge)
    badge:SetSize(24, 16)
    badge:SetPoint("TOPLEFT", map, "TOPLEFT", 3, -3)
    badge:SetFrameLevel(maps.Number(map, "GetFrameLevel", 1) + 5)
    Skin:Flat(badge, "window", "border")
    badge.text = UI.Text(badge, "", "small")
    Media:SetNumberFont(badge.text, Media.type.small, "")
    badge.text:SetPoint("CENTER")
    badge:EnableMouse(true)
    badge:SetScript("OnEnter", function(self)
        if not self.name then return end
        tooltipOwner(self)
        GameTooltip:AddLine(self.name, 1, 1, 1)
        GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
    badge:Hide()
    return badge
end

-- Ping names ------------------------------------------------------------------------------------

local function classColor(unit)
    local ok, _, class = pcall(UnitClass, unit)
    class = ok and engine.SafeString(class, nil) or nil
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if type(color) == "table" and type(color.r) == "number" then return color.r, color.g, color.b end
    return 1, 1, 1
end

local function pingLabel()
    if maps.ping then return maps.ping end
    local map = maps.Map()
    local frame = CreateFrame("Frame", nil, map)
    maps.handle:SetAppearanceOwner(frame)
    frame:SetSize(140, 18)
    frame:SetPoint("TOP", map, "TOP", 0, -22)
    frame:SetFrameLevel(maps.Number(map, "GetFrameLevel", 1) + 6)
    Skin:Flat(frame, "window", "border")
    frame.text = UI.Text(frame, "", 11)
    frame.text:SetPoint("CENTER")
    frame:Hide()
    maps.ping = frame
    return frame
end

-- The name of whoever pinged, in their class color, for three seconds.
function maps:OnPing(unit)
    if not (self.active and self.db.pings) or type(unit) ~= "string" then return end
    if type(UnitIsUnit) == "function" then
        local own = UnitIsUnit(unit, "player")
        if engine.IsSecret(own) or own then return end
    end
    local name = UnitName(unit)
    if type(name) ~= "string" or engine.IsSecret(name) then return end
    local frame = pingLabel()
    frame.text:SetText(name)
    frame.text:SetTextColor(classColor(unit))
    local mapWidth = maps.Number(maps.Map(), "GetWidth", 140)
    local width = engine.SafeNumber(frame.text:GetStringWidth(), 60) + 16
    frame:SetWidth(engine.Pixel:Snap(math.min(math.max(60, mapWidth - 48), math.max(60, width)), frame))
    frame:Show()
    self.handle:Debounce("ping", function() frame:Hide() end, 3)
end

-- Setup and apply -------------------------------------------------------------------------------

function maps:SetupInfo()
    if self.zone or not maps.Map() then return end
    self.zone = setupZone()
    self.coords = label("BOTTOM", 3)
    self.difficulty = setupDifficulty()
    maps.HookScript(maps.Map(), "OnShow", "coords", function() maps:ScheduleCoords() end)
end

function maps:ApplyInfo(db)
    local on = self.active
    if on then self:SetupInfo() end
    if on and db.zoneText then
        self.handle:HideBlizzard("minimapZone")
    else
        self.handle:RestoreBlizzard("minimapZone")
    end
    -- Forever draws its own coordinates; they make way for AuroMaps' line.
    if on and db.coords then
        self.handle:HideBlizzard("minimapCoords")
    else
        self.handle:RestoreBlizzard("minimapCoords")
    end
    if self.zone then
        -- As Blizzard's zone text: no outline, the soft shadow (user, 2026-12-19).
        Media:SetFont(self.zone.text, db.zoneSize)
        Media:SetNumberFont(self.coords.text, math.max(8, db.zoneSize - 1), "OUTLINE")
    end
    self.coordsText = nil
    self:UpdateZone()
    self:ScheduleCoords()
    self:UpdateDifficulty()
    if self.ping and not (on and db.pings) then self.ping:Hide() end
end

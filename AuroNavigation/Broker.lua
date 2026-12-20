-- AuroNavigation's data broker feeds, under TomTom's names so broker bars
-- (Titan Panel, ChocolateBar and others) that show TomTom's show these:
-- TomTom_Coords (your coordinates) and TomTom_CrazyArrow (the arrow as an
-- icon, with the distance). Made only while AuroNavigation answers to TomTom.
local addonName, nav = ...
local engine = AuroEngine
local Geo = nav.Geo

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local STEPS, CELLS = 64, 8
local feeds = {}
nav.feeds = feeds

-- The sheet cell for a turn (radians, counter-clockwise): left, right, top,
-- bottom texture coordinates.
function nav.ArrowCell(turn)
    local index = math.floor((turn % (2 * math.pi)) / (2 * math.pi) * STEPS + 0.5) % STEPS
    local column, row = index % CELLS, math.floor(index / CELLS)
    return { column / CELLS, (column + 1) / CELLS, row / CELLS, (row + 1) / CELLS }, index
end

local function coordsText()
    local _, x, y = Geo.PlayerMap()
    if not x then return "--" end
    return string.format("%.1f, %.1f", x * 100, y * 100)
end

local function openSettings()
    engine:SelectOptionsPage(addonName)
    engine:ToggleOptions(true)
end

local function build(broker)
    feeds.coords = broker:NewDataObject("TomTom_Coords", {
        type = "data source",
        label = "Coordinates",
        icon = "Interface\\Icons\\INV_Misc_Map_01",
        text = "--",
        OnClick = function(_, button)
            if button == "RightButton" then return openSettings() end
            if type(ToggleWorldMap) == "function" then ToggleWorldMap() end
        end,
        OnTooltipShow = function(tooltip)
            local m = Geo.PlayerMap()
            tooltip:AddLine(m and nav:MapName(m) or "Coordinates")
            tooltip:AddLine(coordsText(), 1, 1, 1)
            tooltip:AddLine("Click: the world map. Right-click: settings.", 0.6, 0.6, 0.6)
        end,
    })
    feeds.arrow = broker:NewDataObject("TomTom_CrazyArrow", {
        type = "data source",
        label = "Navigation",
        icon = MEDIA .. "ArrowSheet",
        iconCoords = { 0, 1 / CELLS, 0, 1 / CELLS },
        text = "",
        OnClick = function(_, button)
            if button == "RightButton" then return openSettings() end
            nav.TomTom:SetClosestWaypoint(true)
        end,
        OnTooltipShow = function(tooltip)
            local state = nav:FeedState()
            if state.mode == "none" then
                tooltip:AddLine("No waypoint")
            else
                tooltip:AddLine(state.title)
                if state.distance then tooltip:AddLine(state.distance, 1, 1, 1) end
            end
            tooltip:AddLine("Click: point to the closest. Right-click: settings.", 0.6, 0.6, 0.6)
        end,
    })
end

-- The arrow's waypoint, title and distance, and the turn toward it (straight,
-- not along a route).
function nav:FeedState()
    local uid = self.arrow
    if not uid or not self:IsValid(uid) then return { mode = "none" } end
    local title = uid.arrowTitle or uid.title or "Waypoint"
    local distance, direction = self:Distance(uid)
    if not distance then return { mode = "far", title = title } end
    local text = Geo.FormatDistance(distance, self.db.metric)
    if distance <= (uid.arrivaldistance or self.db.arrivalDistance) then
        return { mode = "arrived", title = title, distance = text }
    end
    return { mode = "point", title = title, distance = text, turn = Geo.Turn(direction, Geo.Facing()) }
end

-- Makes the feeds once, when the TomTom name is ours and none exist yet.
function nav:BuildFeeds()
    if feeds.built or not self.ownsTomTom then return end
    local broker = LibStub and LibStub("LibDataBroker-1.1", true)
    if not broker or broker:GetDataObjectByName("TomTom_Coords") or broker:GetDataObjectByName("TomTom_CrazyArrow") then
        return
    end
    feeds.built = true
    build(broker)
end

local function set(object, key, value)
    if object and object[key] ~= value then object[key] = value end
end

-- Keeps the feeds current; blank while AuroNavigation is off.
function nav:UpdateFeeds()
    if not feeds.built then return end
    if not self.active then
        set(feeds.coords, "text", "")
        set(feeds.arrow, "text", "")
        return
    end
    set(feeds.coords, "text", coordsText())
    local state = self:FeedState()
    local cell
    if state.mode == "point" and state.turn then
        cell = nav.ArrowCell(state.turn)
        set(feeds.arrow, "icon", MEDIA .. "ArrowSheet")
    elseif state.mode == "arrived" then
        set(feeds.arrow, "icon", MEDIA .. "Pin")
    else
        set(feeds.arrow, "icon", MEDIA .. "Dot")
    end
    local coords = feeds.arrow.iconCoords
    local wanted = cell or { 0, 1, 0, 1 }
    if not coords or coords[1] ~= wanted[1] or coords[3] ~= wanted[3] or coords[2] ~= wanted[2] then
        feeds.arrow.iconCoords = wanted
    end
    set(feeds.arrow, "text", state.distance or state.title or "")
end

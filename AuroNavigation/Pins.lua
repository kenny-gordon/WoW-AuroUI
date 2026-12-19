-- AuroNavigation's pins and route line (Decision 5): AuroNavigation's own
-- frames over the world map's canvas and on the minimap, placed while they
-- show. Nothing is written on Blizzard's frames and no data provider is
-- added. The line is the route's nodes rounded with Chaikin cutting and, on
-- the minimap, clipped to its round or square edge.
-- Docs/Reviews/M19-AuroNavigation.md.
local addonName, nav = ...
local engine = AuroEngine
local Skin = engine.Skin
local Geo = nav.Geo
local SafeNumber = engine.SafeNumber

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local PIN, MINI_PIN = 22, 16
local LINE_WIDTH, MINI_LINE = 3, 2.5
local TICK = 0.1
-- Minimap diameter in yards by zoom, outdoors and indoors.
local OUTDOOR = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 }
local INDOOR = { [0] = 300, 240, 180, 120, 80, 50 }
nav.MINIMAP_YARDS = { outdoor = OUTDOOR, indoor = INDOOR }

local world, mini

-- Pins ------------------------------------------------------------------------------------------

local function pinScripts(pin, kind)
    pin:SetScript("OnEnter", function(self)
        local uid = self.uid
        local callbacks = uid and type(uid.callbacks) == "table" and uid.callbacks[kind]
        local show = callbacks and callbacks.tooltip_show
        if type(show) ~= "function" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(show, "tooltip_show", GameTooltip, uid, (nav:Distance(uid)))
    end)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pin:SetScript("OnClick", function(self, button)
        local uid = self.uid
        local callbacks = uid and type(uid.callbacks) == "table" and uid.callbacks[kind]
        local click = callbacks and callbacks.onclick
        if type(click) == "function" then pcall(click, "onclick", uid, self, button) end
    end)
end

local function acquirePin(layer, kind, index)
    local pin = layer.pins[index]
    if not pin then
        pin = CreateFrame("Button", nil, layer)
        pin.icon = pin:CreateTexture(nil, "OVERLAY")
        pin.icon:SetAllPoints()
        pin.icon:SetTexture(MEDIA .. "Pin")
        pinScripts(pin, kind)
        layer.pins[index] = pin
    end
    return pin
end

local function hideFrom(list, first)
    for i = first, #list do list[i]:Hide() end
end

-- Lines ------------------------------------------------------------------------------------------

local function acquireLine(layer, index)
    local line = layer.lines[index]
    if not line then
        line = layer:CreateLine(nil, "ARTWORK")
        line:SetTexture(MEDIA .. "Line")
        Skin:Vertex(line, "accent", 0.85)
        layer.lines[index] = line
    end
    return line
end

-- Draws points ({x, y} offsets from the layer's TOPLEFT, y down) as lines.
local function drawLine(layer, points, width, clip)
    local count = 0
    points = Geo.Chaikin(points, 2)
    for i = 1, #points - 1 do
        local a, b = points[i], points[i + 1]
        local x1, y1, x2, y2 = a[1], a[2], b[1], b[2]
        if clip then x1, y1, x2, y2 = clip(x1, y1, x2, y2) end
        if x1 and (x1 ~= x2 or y1 ~= y2) then
            count = count + 1
            local line = acquireLine(layer, count)
            line:SetThickness(width)
            line:SetStartPoint(layer.anchorPoint, layer, x1, -y1)
            line:SetEndPoint(layer.anchorPoint, layer, x2, -y2)
            line:Show()
        end
    end
    hideFrom(layer.lines, count + 1)
end

-- The route's points, with the player first and the waypoint last, as world
-- positions on the player's instance.
local function routeWorld()
    local uid = nav.arrow
    if not uid or not nav.db.routeLine then return nil end
    local instance, wx, wy = Geo.PlayerWorld()
    if not instance then return nil end
    local list = { { wx, wy } }
    local route = nav.route
    if route and not route.failed then
        for _, point in ipairs(route.points) do
            local pointInstance, px, py = Geo.World(point.mapID, point.x, point.y)
            if pointInstance ~= instance then break end
            list[#list + 1] = { px, py }
        end
    else
        return nil
    end
    local toInstance, tx, ty = Geo.World(uid[1], uid[2], uid[3])
    if toInstance == instance then list[#list + 1] = { tx, ty } end
    if #list < 2 then return nil end
    return list, instance
end

-- World map ------------------------------------------------------------------------------------

local function worldCanvas()
    local map = rawget(_G, "WorldMapFrame")
    if not map or not map:IsShown() or type(map.GetCanvas) ~= "function" then return nil end
    local ok, canvas = pcall(map.GetCanvas, map)
    if not ok or not canvas then return nil end
    local okID, mapID = pcall(map.GetMapID, map)
    local okScale, scale = pcall(map.GetCanvasScale, map)
    return map, canvas, okID and SafeNumber(mapID) or nil, okScale and SafeNumber(scale, 1) or 1
end

-- OpenMap's stitched map (Decision 9): its public OpenMapAPI while the
-- stitched map shows, else nil. Nothing of OpenMap's is changed.
local function stitchedMap()
    local api = rawget(_G, "OpenMapAPI")
    if type(api) ~= "table" or type(api.IsStitched) ~= "function" or type(api.WorldFromMap) ~= "function"
        or type(api.MapFromWorld) ~= "function" then
        return nil
    end
    local ok, stitched = pcall(api.IsStitched)
    if ok and stitched == true then return api end
end
nav.StitchedMap = stitchedMap

-- Past this, a position on the stitched map is taken for nonsense.
local STITCHED_REACH = 50

-- Map m's x, y on the canvas showing mapID: 0-1 across its rectangle, and
-- past it on the stitched map; or nil.
local function onCanvas(stitched, mapID, m, x, y)
    if m == mapID then return x, y end
    if stitched then
        local ok, u, v = pcall(stitched.WorldFromMap, m, x, y)
        u, v = ok and SafeNumber(u) or nil, ok and SafeNumber(v) or nil
        if u and v then
            local okMap, cx, cy = pcall(stitched.MapFromWorld, mapID, u, v)
            cx, cy = okMap and SafeNumber(cx) or nil, okMap and SafeNumber(cy) or nil
            if cx and cy and math.abs(cx) <= STITCHED_REACH and math.abs(cy) <= STITCHED_REACH then return cx, cy end
        end
    end
    local instance, wx, wy = Geo.World(m, x, y)
    if instance then return Geo.MapPosition(instance, wx, wy, mapID) end
end
nav.OnCanvas = onCanvas

local function visible(stitched, x, y)
    if not x or not y then return false end
    if stitched then return true end
    return x >= 0 and x <= 1 and y >= 0 and y <= 1
end

-- The route's line on the canvas showing mapID: the player, the route's
-- points and the waypoint, up to the first that is not on it.
local function routeCanvas(stitched, mapID)
    local uid = nav.arrow
    local route = nav.route
    if not uid or not nav.db.routeLine or not route or route.failed then return nil end
    local list = {}
    local playerMap, px, py = Geo.PlayerMap()
    local x, y
    if px then x, y = onCanvas(stitched, mapID, playerMap, px, py) end
    if not x then
        local instance, wx, wy = Geo.PlayerWorld()
        if instance then x, y = Geo.MapPosition(instance, wx, wy, mapID) end
    end
    if not x then return nil end
    list[1] = { x, y }
    local complete = true
    for _, point in ipairs(route.points) do
        x, y = onCanvas(stitched, mapID, point.mapID, point.x, point.y)
        if not x then complete = false break end
        list[#list + 1] = { x, y }
    end
    if complete then
        x, y = onCanvas(stitched, mapID, uid[1], uid[2], uid[3])
        if x then list[#list + 1] = { x, y } end
    end
    if #list < 2 then return nil end
    return list
end

local function worldLevel(canvas, stitched)
    local level = (canvas:GetFrameLevel() or 0) + 100
    if stitched and type(stitched.ArtTopLevel) == "function" then
        local ok, top = pcall(stitched.ArtTopLevel)
        top = ok and SafeNumber(top) or nil
        if top and top + 1 > level then level = top + 1 end
    end
    return math.min(level, 9000)
end

local function placeWorld()
    local map, canvas, mapID, scale = worldCanvas()
    if not map or not mapID or not nav.active then
        if world then world:Hide() end
        return
    end
    local stitched = stitchedMap()
    if world:GetParent() ~= canvas then world:SetParent(canvas) end
    world:ClearAllPoints()
    world:SetAllPoints(canvas)
    local level = worldLevel(canvas, stitched)
    if world:GetFrameLevel() ~= level then world:SetFrameLevel(level) end
    world:Show()
    local width, height = SafeNumber(canvas:GetWidth(), 0), SafeNumber(canvas:GetHeight(), 0)
    local count = 0
    if nav.db.worldPins then
        for _, uid in ipairs(nav.order) do
            local x, y = onCanvas(stitched, mapID, uid[1], uid[2], uid[3])
            if uid.world ~= false and visible(stitched, x, y) then
                count = count + 1
                local pin = acquirePin(world, "world", count)
                pin.uid = uid
                pin:SetSize(PIN / scale, PIN / scale)
                pin:ClearAllPoints()
                pin:SetPoint("BOTTOM", world, "TOPLEFT", x * width, -y * height)
                Skin:Vertex(pin.icon, uid == nav.arrow and "accent" or "text")
                pin:Show()
            end
        end
    end
    hideFrom(world.pins, count + 1)
    local onMap = {}
    for _, point in ipairs(routeCanvas(stitched, mapID) or {}) do
        onMap[#onMap + 1] = { point[1] * width, point[2] * height }
    end
    if #onMap >= 2 then drawLine(world, onMap, LINE_WIDTH / scale) else hideFrom(world.lines, 1) end
end

-- Minimap --------------------------------------------------------------------------------------

local function minimapYards()
    local minimap = rawget(_G, "Minimap")
    local ok, zoom = pcall(minimap.GetZoom, minimap)
    zoom = ok and SafeNumber(zoom, 0) or 0
    local outdoor = tonumber(GetCVar and GetCVar("minimapZoom") or nil)
    local inside = tonumber(GetCVar and GetCVar("minimapInsideZoom") or nil)
    local indoors
    if outdoor and inside and outdoor ~= inside then indoors = zoom == inside
    else indoors = IsIndoors and IsIndoors() and true or false end
    return (indoors and INDOOR or OUTDOOR)[zoom] or OUTDOOR[0]
end
nav.MinimapYards = minimapYards

-- A world position as minimap pixels from the centre (x right, y down).
local function toMinimap(instance, wx, wy, tx, ty, perYard, facing)
    local distance, direction = Geo.Vector(instance, wx, wy, instance, tx, ty)
    if not distance then return nil end
    local turn = direction - (facing or 0)
    return -math.sin(turn) * distance * perYard, -math.cos(turn) * distance * perYard
end
nav.ToMinimap = toMinimap

local function placeMinimap()
    local minimap = rawget(_G, "Minimap")
    if not minimap or not minimap:IsShown() or not nav.active then
        if mini then mini:Hide() end
        return
    end
    mini:Show()
    local instance, wx, wy = Geo.PlayerWorld()
    local radius = SafeNumber(minimap:GetWidth(), 140) / 2
    local perYard = radius / (minimapYards() / 2)
    local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
    local facing = rotate and Geo.Facing() or 0
    local shape = rawget(_G, "GetMinimapShape")
    local square = type(shape) == "function" and shape() == "SQUARE"
    local count = 0
    if instance and nav.db.minimapPins then
        for _, uid in ipairs(nav.order) do
            local toInstance, tx, ty = Geo.World(uid[1], uid[2], uid[3])
            if uid.minimap ~= false and toInstance == instance then
                local x, y = toMinimap(instance, wx, wy, tx, ty, perYard, facing)
                local edge
                x, y, edge = Geo.ToEdge(x, y, radius - MINI_PIN / 2, square)
                count = count + 1
                local pin = acquirePin(mini, "minimap", count)
                pin.uid = uid
                pin:SetSize(MINI_PIN, MINI_PIN)
                pin:ClearAllPoints()
                if edge then
                    pin.icon:SetTexture(MEDIA .. "Dot")
                    pin:SetSize(MINI_PIN * 0.6, MINI_PIN * 0.6)
                    pin:SetPoint("CENTER", mini, "CENTER", x, -y)
                else
                    pin.icon:SetTexture(MEDIA .. "Pin")
                    pin:SetPoint("BOTTOM", mini, "CENTER", x, -y)
                end
                Skin:Vertex(pin.icon, uid == nav.arrow and "accent" or "text")
                pin:Show()
            end
        end
    end
    hideFrom(mini.pins, count + 1)
    local points = routeWorld()
    if points and nav.db.minimapLine then
        local offsets = {}
        for i, point in ipairs(points) do
            local x, y = toMinimap(instance, wx, wy, point[1], point[2], perYard, facing)
            offsets[i] = { x, y }
        end
        local r = radius - 2
        drawLine(mini, offsets, MINI_LINE, function(x1, y1, x2, y2)
            if square then return Geo.ClipSquare(x1, y1, x2, y2, r) end
            return Geo.ClipCircle(x1, y1, x2, y2, r)
        end)
    else
        hideFrom(mini.lines, 1)
    end
end

-- Building and refreshing -------------------------------------------------------------------

local function layer(parent, anchorPoint)
    local frame = CreateFrame("Frame", nil, parent)
    frame.pins, frame.lines, frame.anchorPoint = {}, {}, anchorPoint
    frame.elapsed = 0
    return frame
end

function nav:BuildPins()
    if not world then
        world = layer(UIParent, "TOPLEFT")
        world:Hide()
        world:SetScript("OnUpdate", function(self, elapsed)
            self.elapsed = self.elapsed + elapsed
            if self.elapsed < TICK then return end
            self.elapsed = 0
            placeWorld()
        end)
        self.worldLayer = world
    end
    local minimap = rawget(_G, "Minimap")
    if not mini and minimap then
        mini = layer(minimap, "CENTER")
        mini:SetAllPoints(minimap)
        mini:SetFrameLevel((minimap:GetFrameLevel() or 0) + 5)
        mini:SetScript("OnUpdate", function(self, elapsed)
            self.elapsed = self.elapsed + elapsed
            if self.elapsed < TICK then return end
            self.elapsed = 0
            placeMinimap()
        end)
        self.miniLayer = mini
    end
end

-- The world map's layer follows the map: shown with it, parked otherwise.
function nav:WatchWorldMap()
    if not world then return end
    local map = rawget(_G, "WorldMapFrame")
    if map and map:IsShown() and self.active then placeWorld() end
end

function nav:RefreshPins()
    if not self.active then
        if world then world:Hide() end
        if mini then mini:Hide() end
        return
    end
    if mini then placeMinimap() end
    if world then
        local map = rawget(_G, "WorldMapFrame")
        if map and map:IsShown() then placeWorld() end
    end
end

-- The world map's layer is parented to the canvas only while the map shows;
-- this polls the map from AuroNavigation's own updater.
function nav:TickWorldMap()
    local map = rawget(_G, "WorldMapFrame")
    local shown = map and map:IsShown() and self.active
    if shown and world and not world:IsShown() then placeWorld()
    elseif not shown and world and world:IsShown() then
        world:Hide()
        world:SetParent(UIParent)
    end
end

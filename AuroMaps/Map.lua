-- AuroMaps map: the square mask (kept after Blizzard resets it), quest area
-- shading and the square quest area ring, HybridMinimap, GetMinimapShape, the 1px border, a custom size,
-- the compass art, auto zoom-out, and the position on a layout mover.
--
-- Rules: Blizzard's frames get their own API
-- calls only, never fields; everything changed is recorded and given back
-- when AuroMaps turns off. Hooks are installed once and do nothing while
-- AuroMaps is off.
local _, maps = ...
local engine = AuroEngine
local unpack = unpack or table.unpack

local SQUARE_MASK = "Interface\\Buttons\\WHITE8X8"
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local SIZE = { 100, 300 }
maps.SIZE = SIZE

-- Helpers ---------------------------------------------------------------------------------------

-- Calls object:method(...) when it exists; returns ok and the results.
function maps.Try(object, method, ...)
    if type(object) ~= "table" or type(object[method]) ~= "function" then return false end
    return pcall(object[method], object, ...)
end
local Try = maps.Try

function maps.Number(object, method, fallback)
    local ok, value = Try(object, method)
    return ok and engine.SafeNumber(value, fallback) or fallback
end

-- Blizzard frames by global name or dotted path (the Cleaner's resolver).
function maps.Resolve(path) return engine.Cleaner.Resolve(path) end

function maps.Map()
    local map = rawget(_G, "Minimap")
    if type(map) == "table" and type(map.GetParent) == "function" then return map end
end

function maps.Cluster()
    local cluster = rawget(_G, "MinimapCluster")
    if type(cluster) == "table" and type(cluster.GetParent) == "function" then return cluster end
end

-- Hooks a method once per frame and key; the hook runs only while AuroMaps is on.
local hooked = {}
function maps.Hook(frame, method, key, fn)
    if type(frame) ~= "table" or type(frame[method]) ~= "function" then return end
    hooked[key] = hooked[key] or setmetatable({}, { __mode = "k" })
    if hooked[key][frame] then return end
    hooked[key][frame] = true
    hooksecurefunc(frame, method, function(...) if maps.active then fn(...) end end)
end

function maps.HookScript(frame, script, key, fn)
    if type(frame) ~= "table" or type(frame.HookScript) ~= "function" then return end
    hooked[key] = hooked[key] or setmetatable({}, { __mode = "k" })
    if hooked[key][frame] then return end
    hooked[key][frame] = true
    frame:HookScript(script, function(...) if maps.active then fn(...) end end)
end

-- The minimap only redraws its mask and size on a zoom change; auto zoom-out
-- ignores these nudges.
function maps:RefreshRender()
    local map = maps.Map()
    local ok, zoom = Try(map, "GetZoom")
    zoom = ok and engine.SafeNumber(zoom) or nil
    if not zoom then return end
    self.refreshing = true
    Try(map, "SetZoom", zoom > 0 and zoom - 1 or zoom + 1)
    Try(map, "SetZoom", zoom)
    self.refreshing = nil
end

-- Shape -----------------------------------------------------------------------------------------

local native = { rings = {}, alphas = {} }
maps.native = native
local function squareShape() return "SQUARE" end
maps.SquareShape = squareShape

local RINGS = { "ArchBlobRingScalar", "ArchBlobRingAlpha", "QuestBlobRingScalar", "QuestBlobRingAlpha",
    "TaskBlobRingScalar", "TaskBlobRingAlpha" }
local AREAS = { "QuestBlobInsideAlpha", "QuestBlobOutsideAlpha", "TaskBlobInsideAlpha", "TaskBlobOutsideAlpha" }

local function setBlob(name, value)
    maps.settingBlob = true
    Try(maps.Map(), "Set" .. name, value)
    maps.settingBlob = nil
end

-- Zeroes the named blob values or gives them back. The client has setters for
-- these but no getters, so what comes back is full strength (1), or the value
-- Blizzard last set while they were zeroed. A reload gives the client's own.
local function applyBlobs(names, zero)
    for _, name in ipairs(names) do
        if zero then
            if native.rings[name] == nil then native.rings[name] = 1 end
            setBlob(name, 0)
        elseif native.rings[name] ~= nil then
            setBlob(name, native.rings[name])
            native.rings[name] = nil
        end
    end
end

-- Rings are round, so they go with the square shape; the areas follow their setting.
function maps:ApplyBlobs(db)
    local map = maps.Map()
    applyBlobs(RINGS, self.squared == true)
    applyBlobs(AREAS, self.active and db.questAreas == false or false)
    for _, name in ipairs(RINGS) do
        -- Blizzard sets these again on some map changes.
        maps.Hook(map, "Set" .. name, "blob" .. name, function(_, value)
            if maps.settingBlob or native.rings[name] == nil then return end
            value = engine.SafeNumber(value)
            if value and value ~= 0 then
                native.rings[name] = value
                setBlob(name, 0)
            end
        end)
    end
end

local function setMask(texture)
    maps.settingMask = true
    Try(maps.Map(), "SetMaskTexture", texture)
    maps.settingMask = nil
end

-- HybridMinimap (indoor maps) draws through its own round mask.
function maps:ApplyHybrid()
    local hybrid = rawget(_G, "HybridMinimap")
    local mask = type(hybrid) == "table" and rawget(hybrid, "CircleMask")
    if type(mask) ~= "table" then return end
    local square = self.squared == true
    if square and native.hybridMask == nil then
        local ok, texture = Try(mask, "GetTexture")
        native.hybridMask = ok and texture or false
    end
    if not square and native.hybridMask == nil then return end
    local canvas = rawget(hybrid, "MapCanvas")
    Try(canvas, "SetUseMaskTexture", false)
    Try(mask, "SetTexture", square and SQUARE_MASK or native.hybridMask or ROUND_MASK)
    Try(canvas, "SetUseMaskTexture", true)
    if not square then native.hybridMask = nil end
end

-- LibDBIcon reads GetMinimapShape only when it places a button: re-place them all.
function maps:RefreshButtonShape()
    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if type(lib) == "table" and type(lib.SetButtonRadius) == "function" then
        pcall(lib.SetButtonRadius, lib, type(lib.radius) == "number" and lib.radius or 5)
    end
end

-- GetMinimapShape is the standard global minimap button libraries read. It is
-- AuroMaps' only while square; another addon's later definition is left alone.
local function applyShapeGlobal(square)
    if square then
        if not maps.ownsShape then
            native.shape = rawget(_G, "GetMinimapShape")
            maps.ownsShape = true
        end
        _G.GetMinimapShape = squareShape
    elseif maps.ownsShape then
        if rawget(_G, "GetMinimapShape") == squareShape then _G.GetMinimapShape = native.shape end
        native.shape, maps.ownsShape = nil, nil
    end
end

-- The round compass ring and its underlay (shown while rotating).
local ART = { "MinimapCompassTexture", "MinimapCompassTextureUnderlay" }

local function applyArt(hide)
    for _, name in ipairs(ART) do
        local texture = rawget(_G, name)
        if type(texture) == "table" then
            if hide then
                if native.alphas[name] == nil then native.alphas[name] = maps.Number(texture, "GetAlpha", 1) end
                Try(texture, "SetAlpha", 0)
            elseif native.alphas[name] ~= nil then
                Try(texture, "SetAlpha", native.alphas[name])
                native.alphas[name] = nil
            end
        end
    end
end

function maps:ApplyShape(db)
    local map = maps.Map()
    if not map then return end
    local square = self.active and db.square or false
    local changed = (self.squared == true) ~= square
    self.squared = square
    if square then
        setMask(SQUARE_MASK)
    elseif changed then
        -- Blizzard's own reset puts its current mask back; else the recorded one.
        local cluster = maps.Cluster()
        if not (cluster and Try(cluster, "UpdateMinimapConfig")) then setMask(native.mask or ROUND_MASK) end
    end
    self:ApplyBlobs(db)
    self:ApplyHybrid()
    applyShapeGlobal(square)
    applyArt(self.active and db.hideArt or false)
    if changed then
        self:RefreshButtonShape()
        self:RefreshRender()
    end
end

-- Size ------------------------------------------------------------------------------------------

-- The saved size is in the map's own units, on whole pixels.
function maps:ApplySize(db)
    local map = maps.Map()
    if not map then return end
    local size = self.active and db.customSize and db.size or nil
    local changed = false
    if size then
        if not native.size then
            native.size = { maps.Number(map, "GetWidth", 198), maps.Number(map, "GetHeight", 198) }
        end
        local snapped = engine.Pixel:Snap(size, map)
        local width, height = maps.Number(map, "GetWidth", 0), maps.Number(map, "GetHeight", 0)
        if math.abs(width - snapped) > 0.01 or math.abs(height - snapped) > 0.01 then
            self.sizing = true
            Try(map, "SetSize", snapped, snapped)
            self.sizing = nil
            changed = true
        end
    elseif native.size then
        self.sizing = true
        Try(map, "SetSize", native.size[1], native.size[2])
        self.sizing = nil
        native.size, changed = nil, true
    end
    if changed then self:RefreshRender() end
end

-- Border ----------------------------------------------------------------------------------------

-- Edges only: a fill on a child of the map would cover the map.
function maps:ApplyBorder(db)
    local map = maps.Map()
    if not map then return end
    local show = self.active and self.squared and db.border or false
    if not self.border and not show then return end
    if not self.border then
        local border = CreateFrame("Frame", nil, map)
        self.handle:SetAppearanceOwner(border)
        engine.Skin:Flat(border, "window", "border")
        engine.Skin:SetFillAlpha(border, 0)
        self.border = border
    end
    local border = self.border
    local px = engine.Pixel:Px(1, map)
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", map, "TOPLEFT", -px, px)
    border:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", px, -px)
    border:SetShown(show)
end

-- Quest area ring -------------------------------------------------------------------------------

-- Blizzard's ring around the map while you stand in a quest's area is round
-- and can't be reshaped, so the square map draws its own: a pale band just
-- inside the edge, under the pins.
local RING_WIDTH, RING_ALPHA = 5, 0.35

local function call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not engine.IsSecret(value) then return value end
end

-- Whether the player stands in the area of any quest in the log.
function maps.InQuestArea()
    local log = C_QuestLog
    if type(log) ~= "table" or type(C_Minimap) ~= "table" then return false end
    for index = 1, engine.SafeNumber(call(log.GetNumQuestLogEntries), 0) do
        local info = call(C_QuestLog.GetInfo, index)
        local id = type(info) == "table" and engine.CanAccessTable(info) and not info.isHeader
            and engine.SafeNumber(info.questID)
        if id and call(C_Minimap.IsInsideQuestBlob, id) == true then return true end
    end
    return false
end

function maps:ApplyQuestRing(db)
    local map = maps.Map()
    if not map then return end
    local show = self.active and self.squared and db.questRing and maps.InQuestArea() or false
    local ring = self.questRing
    if not ring and not show then return end
    if not ring then
        ring = CreateFrame("Frame", nil, map)
        self.handle:SetAppearanceOwner(ring)
        ring:SetAllPoints(map)
        ring.edges = {}
        for index = 1, 4 do
            ring.edges[index] = engine.Skin:Texture(ring:CreateTexture(nil, "ARTWORK"), "text", RING_ALPHA)
        end
        local top, bottom, left, right = unpack(ring.edges)
        top:SetPoint("TOPLEFT")
        top:SetPoint("TOPRIGHT")
        bottom:SetPoint("BOTTOMLEFT")
        bottom:SetPoint("BOTTOMRIGHT")
        -- The sides stop at the top and bottom bands: overlaps would show brighter.
        left:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
        left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT")
        right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT")
        right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
        self.questRing = ring
    end
    local width = engine.Pixel:Px(RING_WIDTH, map)
    ring.edges[1]:SetHeight(width)
    ring.edges[2]:SetHeight(width)
    ring.edges[3]:SetWidth(width)
    ring.edges[4]:SetWidth(width)
    ring:SetShown(show)
end

-- Quest events come in bursts: look once they settle.
function maps:QueueQuestRing()
    self.handle:Coalesce("questRing", function() maps:ApplyQuestRing(maps.db) end, 0.2)
end

-- Auto zoom-out ---------------------------------------------------------------------------------

function maps:ScheduleZoomOut()
    if self.refreshing or not (self.active and self.db) then return end
    local delay = self.db.autoZoom or 0
    local ok, zoom = Try(maps.Map(), "GetZoom")
    zoom = ok and engine.SafeNumber(zoom) or nil
    if delay <= 0 or not zoom or zoom == 0 then return end
    self.handle:Debounce("zoomOut", function()
        if maps.active and maps.db.autoZoom > 0 then Try(maps.Map(), "SetZoom", 0) end
    end, delay)
end

-- Position --------------------------------------------------------------------------------------
-- AuroMaps places MinimapCluster so the *map* lands on the mover. The cluster
-- sizes itself from its shown children, so the offset between the cluster
-- and the map is measured again whenever either changes size.

maps.DEFAULT_POSITION = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -4, y = -4 }

local function horizontal(point) return point:find("LEFT") and -1 or point:find("RIGHT") and 1 or 0 end
local function vertical(point) return point:find("BOTTOM") and -1 or point:find("TOP") and 1 or 0 end

-- The point's screen position on frame, in UIParent units.
-- above, below: extra height on top of and under the frame, in its own units
-- (the header strip).
local function corner(frame, point, above, below)
    local ok, left, bottom, width, height = Try(frame, "GetRect")
    left, bottom = ok and engine.SafeNumber(left), ok and engine.SafeNumber(bottom)
    width, height = ok and engine.SafeNumber(width), ok and engine.SafeNumber(height)
    if not (left and bottom and width and height) then return end
    bottom = bottom - (below or 0)
    height = height + (above or 0) + (below or 0)
    local ratio = maps.Number(frame, "GetEffectiveScale", 1) / maps.Number(UIParent, "GetEffectiveScale", 1)
    return (left + (horizontal(point) + 1) / 2 * width) * ratio,
        (bottom + (vertical(point) + 1) / 2 * height) * ratio
end

-- The map's size with its header strip, in UIParent units (the mover's size).
function maps:MapSize()
    local map = maps.Map()
    local ratio = maps.Number(map, "GetEffectiveScale", 1) / maps.Number(UIParent, "GetEffectiveScale", 1)
    return maps.Number(map, "GetWidth", 198) * ratio, (maps.Number(map, "GetHeight", 198) + self:StripHeight()) * ratio
end

function maps:IsPlacing()
    return self.active and self.db and self.db.managePosition and maps.Cluster() ~= nil or false
end

-- The cluster's {point, relPoint, x, y} that puts the map (and its header
-- strip) on db.position.
function maps:ClusterPosition()
    local cluster, map = maps.Cluster(), maps.Map()
    local position = self.db.position
    local point = position.point or "CENTER"
    local relPoint = position.relPoint or point
    local x, y = position.x, position.y
    local cx, cy = corner(cluster, point)
    local mx, my = corner(map, point, self:StripExtent())
    -- Native placement moves the cluster by a panel's inset, as the layout
    -- editor moves every frame anchored to that edge.
    if cx and mx then x, y = x + cx - mx, y + cy - my end
    local ratio = maps.Number(cluster, "GetEffectiveScale", 1) / maps.Number(UIParent, "GetEffectiveScale", 1)
    if ratio <= 0 then ratio = 1 end
    return { point = point, relPoint = relPoint, x = x / ratio, y = y / ratio }
end

-- Clamping uses the cluster's invisible margins; it is off while AuroMaps
-- places the cluster and back in Edit Mode and when AuroMaps lets go.
local function setClamped(cluster, unclamp)
    if unclamp then
        if native.clamped == nil then
            local ok, clamped = Try(cluster, "IsClampedToScreen")
            native.clamped = ok and clamped == true
        end
        Try(cluster, "SetClampedToScreen", false)
    elseif native.clamped ~= nil then
        Try(cluster, "SetClampedToScreen", native.clamped)
        native.clamped = nil
    end
end

function maps:ApplyPosition()
    local cluster = maps.Cluster()
    if not cluster then return end
    if not self:IsPlacing() then
        if self.placed then
            self.handle:ReleaseNative(cluster)
            self.placed = nil
        end
        engine:WhenSafe("AuroMaps:clamp", function() setClamped(cluster, false) end)
        return
    end
    maps.HookScript(cluster, "OnSizeChanged", "clusterSize", function() maps:QueuePosition() end)
    local ok, failure = self.handle:PlaceNative(cluster, self:ClusterPosition())
    if ok then
        self.placed = true
    elseif failure and failure ~= self.placeFailure then
        self.placeFailure = failure
        print("AuroMaps: " .. failure)
    end
    local editing = engine.EditMode and engine.EditMode:IsActive()
    engine:WhenSafe("AuroMaps:clamp", function() setClamped(cluster, maps:IsPlacing() and not editing) end)
end

-- Several size changes in one frame place the cluster once.
function maps:QueuePosition()
    self.handle:Coalesce("position", function()
        if maps.active then
            maps:ApplyPosition()
            maps:PublishEdge()
            -- Not a child of the map, so it does not scale with it.
            maps:ApplyEye(maps.db.queueCorner)
        end
    end, 0)
end

-- minimapLeft: the map's left edge, in UIParent units from the screen's left
-- edge, for frames that keep their distance from the map (buff boxes).
function maps:PublishEdge()
    local left
    if self.active then
        local map = maps.Map()
        local ok, value = Try(map, "GetLeft")
        value = ok and engine.SafeNumber(value) or nil
        if value then
            left = value * maps.Number(map, "GetEffectiveScale", 1) / maps.Number(UIParent, "GetEffectiveScale", 1)
            left = math.floor(left * 10 + 0.5) / 10
        end
    end
    self.handle:Publish("minimapLeft", left)
end

-- Setup -----------------------------------------------------------------------------------------

function maps:InstallMapHooks()
    local map, cluster = maps.Map(), maps.Cluster()
    -- Also while AuroMaps leaves the map's place alone: the group finder eye follows its scale.
    maps.Hook(cluster, "SetEditModeScale", "editScale", function() maps:QueuePosition() end)
    -- A mask Blizzard sets (rotate on or off) is the one to give back.
    if map and type(map.SetMaskTexture) == "function" and not self.maskHooked then
        self.maskHooked = true
        hooksecurefunc(map, "SetMaskTexture", function(_, texture)
            if not maps.settingMask then native.mask = texture end
        end)
    end
    -- "Rotate minimap" resets the mask, compass art and container size.
    maps.Hook(cluster, "UpdateMinimapConfig", "config", function()
        if maps.squared then setMask(SQUARE_MASK) end
        applyArt(maps.db.hideArt)
        maps:ApplySize(maps.db)
        maps:RefreshRender()
        maps:QueuePosition()
    end)
    maps.HookScript(map, "OnSizeChanged", "mapSize", function()
        if maps.sizing then return end
        maps.handle:Coalesce("size", function()
            if maps.active then
                maps:ApplySize(maps.db)
                maps:ApplyBorder(maps.db)
                maps:ApplyQuestRing(maps.db)
                maps:AlignOtherButtons()
            end
        end, 0)
        maps:QueuePosition()
    end)
    maps.Hook(map, "SetZoom", "zoom", function() maps:ScheduleZoomOut() end)
end

function maps:ApplyMap(db)
    if self.active then self:InstallMapHooks() end
    self:ApplyShape(db)
    self:ApplySize(db)
    self:ApplyBorder(db)
    self:ApplyQuestRing(db)
    if self.active and db.hideZoom then
        self.handle:HideBlizzard("minimapZoom")
    else
        self.handle:RestoreBlizzard("minimapZoom")
    end
end

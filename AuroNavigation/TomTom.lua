-- AuroNavigation's TomTom interface (Decision 1): while AuroNavigation is on
-- and TomTom is not loaded, the global TomTom is this table, so addons that
-- set TomTom waypoints (Questie and the rest) work with TomTom removed. Only
-- TomTom's public names, arguments and table shapes are reproduced; none of
-- its code.
local _, nav = ...
local engine = AuroEngine
local Geo = nav.Geo
local SafeNumber = engine.SafeNumber

local TomTom = { version = "AuroNavigation", waypoints = nav.waypoints }
nav.TomTom = TomTom

-- The values addons read from TomTom's profile, kept in step with ours.
local profile = {
    arrow = {}, persistence = {}, minimap = {}, worldmap = {}, general = {}, poi = {}, block = {}, feeds = {},
    comm = {},
}
TomTom.profile = profile
TomTom.db = { profile = profile }

function nav:SyncProfile()
    local db = self.db
    profile.arrow.arrival = db.arrivalDistance
    profile.arrow.enable = db.showArrow
    profile.arrow.autoqueue = db.autoArrow
    profile.arrow.setclosest = db.nextClosest
    profile.arrow.enablePing = db.arrivalSound
    profile.persistence.cleardistance = db.clearDistance
    profile.persistence.savewaypoints = db.persistent
    profile.minimap.enable = db.minimapPins
    profile.worldmap.enable = db.worldPins
    profile.general.announce = db.announce
    profile.general.corpse_arrow = db.corpseArrow
    profile.worldmap.clickcreate = db.worldClick
    profile.comm.enable = db.shareReceive
    profile.feeds.coords = true
    profile.feeds.arrow = true
end

-- Waypoints ------------------------------------------------------------------------------------

-- AddWaypoint(m, x, y, opts) with x and y 0-1; also the old AddWaypoint(x,
-- y, desc, ...) with 0-100 in the current zone.
function TomTom:AddWaypoint(m, x, y, opts, ...)
    if type(y) == "string" or (y == nil and SafeNumber(m) and SafeNumber(x) and (m > 1 or x > 1)
        and opts == nil) then
        return TomTom:AddWaypointToCurrentZone(m, x, y)
    end
    if opts ~= nil and type(opts) ~= "table" then
        -- AddWaypoint(m, x, y, desc, persistent, minimap, world, silent): an
        -- in-between form some addons used.
        local persistent, minimap, world, silent = ...
        opts = { title = opts, persistent = persistent, minimap = minimap, world = world, silent = silent }
    end
    return nav:Add(m, x, y, opts)
end

function TomTom:AddMFWaypoint(m, _, x, y, opts)
    return nav:Add(m, x, y, opts)
end

function TomTom:AddWaypointToCurrentZone(x, y, desc)
    local m = Geo.PlayerMap()
    x, y = SafeNumber(x), SafeNumber(y)
    if not m or not x or not y then return nil end
    return nav:Add(m, x / 100, y / 100, { title = desc })
end

-- Old continents by their index in the client's old continent list.
local CONTINENTS = { 1414, 1415, 1945, 113 }

-- The zone for the old AddZWaypoint: a zone name, a map ID, or the old
-- continent and zone indexes (zones of a continent in name order).
local function zoneFor(c, z)
    if type(z) == "string" then
        local found = nav.Commands.FindZone(z)
        return found
    end
    z, c = SafeNumber(z), SafeNumber(c)
    if not z then return nil end
    local continent = c and CONTINENTS[c]
    if continent and C_Map and type(C_Map.GetMapChildrenInfo) == "function" then
        local ok, children = pcall(C_Map.GetMapChildrenInfo, continent, Enum and Enum.UIMapType
            and Enum.UIMapType.Zone)
        if ok and type(children) == "table" then
            local zones = {}
            for _, info in ipairs(children) do
                if type(info) == "table" and SafeNumber(info.mapID) and engine.SafeString(info.name) then
                    zones[#zones + 1] = info
                end
            end
            table.sort(zones, function(a, b) return a.name < b.name end)
            if zones[z] then return zones[z].mapID end
        end
    end
    if not c and nav:MapName(z) then return z end
    return nil
end

-- AddZWaypoint(c, z, x, y, desc, persistent, minimap, world, callbacks,
-- silent, crazy) with x and y 0-100: an old form some addons still use.
function TomTom:AddZWaypoint(c, z, x, y, desc, persistent, minimap, world, callbacks, silent, crazy)
    local m = zoneFor(c, z)
    x, y = SafeNumber(x), SafeNumber(y)
    if not m or not x or not y then return nil end
    return nav:Add(m, x / 100, y / 100, { title = desc, persistent = persistent, minimap = minimap, world = world,
        callbacks = callbacks, silent = silent, crazy = crazy })
end

function TomTom:SetCustomWaypoint(m, x, y, opts, ...)
    if type(opts) == "table" then
        opts.persistent = false
        return nav:Add(m, x, y, opts)
    end
    -- SetCustomWaypoint(m, x, y, callbacks, minimap, world, silent)
    local minimap, world, silent = ...
    return nav:Add(m, x, y, { callbacks = opts, minimap = minimap, world = world, silent = silent,
        persistent = false })
end

function TomTom:SetCustomMFWaypoint(m, _, x, y, opts)
    opts = type(opts) == "table" and opts or {}
    opts.persistent = false
    return nav:Add(m, x, y, opts)
end

function TomTom:RemoveWaypoint(uid) return nav:Remove(uid) end
function TomTom:ClearWaypoint(uid) return nav:Remove(uid) end
function TomTom:ClearAllWaypoints() return nav:ClearAll() end
function TomTom:IsValidWaypoint(uid) return nav:IsValid(uid) end
function TomTom:WaypointExists(m, x, y, desc) return nav:Exists(m, x, y, desc) end
function TomTom:WaypointMFExists(m, _, x, y, desc) return nav:Exists(m, x, y, desc) end
function TomTom:UIDIsSaved(uid) return nav:IsValid(uid) and uid.persistent == true end

function TomTom:SetWaypoint(uid, callbacks, minimap, world)
    if not nav:IsValid(uid) then return end
    if type(callbacks) == "table" then uid.callbacks = callbacks end
    if minimap ~= nil then uid.minimap = minimap end
    if world ~= nil then uid.world = world end
    nav:Changed()
end

function TomTom:HideWaypoint(uid, minimap, world)
    if not nav:IsValid(uid) then return end
    if minimap or minimap == nil then uid.minimap = false end
    if world or world == nil then uid.world = false end
    nav:Changed()
end

function TomTom:ShowWaypoint(uid)
    if not nav:IsValid(uid) then return end
    uid.minimap, uid.world = true, true
    nav:Changed()
end

function TomTom:DefaultCallbacks(opts) return nav:DefaultCallbacks(opts) end

function TomTom:GetKey(uid) return nav:Key(uid) end
function TomTom:GetKeyArgs(m, x, y, title) return nav:KeyArgs(m, x, y, title) end

-- Sends uid to "PARTY", "RAID", "INSTANCE_CHAT" or "GUILD" in TomTom's
-- format (and "BATTLEGROUND", TomTom's old name for the instance group).
function TomTom:SendWaypoint(uid, channel)
    if channel == "BATTLEGROUND" then channel = "INSTANCE_CHAT" end
    return nav:SendWaypoint(uid, channel)
end

-- Positions and distances ------------------------------------------------------------------------

function TomTom:GetCurrentPlayerPosition()
    local m, x, y = Geo.PlayerMap()
    if not x then return nil end
    return m, x, y
end

function TomTom:GetCurrentCoords()
    local _, x, y = Geo.PlayerMap()
    return x, y
end

-- Continent, zone and world map for a map: the continent's map ID and this map.
function TomTom:GetCZWFromMapID(m)
    local map = C_Map
    local zone, continent, worldMap = m, nil, nil
    if map and map.GetMapInfo then
        local id = m
        for _ = 1, 10 do
            local ok, info = pcall(map.GetMapInfo, id)
            if not ok or type(info) ~= "table" then break end
            local mapType = Enum and Enum.UIMapType
            if mapType and info.mapType == mapType.Continent then continent = info.mapID end
            if mapType and info.mapType == mapType.World then worldMap = info.mapID end
            if not info.parentMapID or info.parentMapID == 0 then break end
            id = info.parentMapID
        end
    end
    return continent, zone, worldMap
end

function TomTom:GetDistanceToWaypoint(uid)
    local distance = nav:Distance(uid)
    return distance
end

-- The direction to uid, in radians counter-clockwise from north (as
-- GetPlayerFacing), so direction - facing turns an arrow.
function TomTom:GetDirectionToWaypoint(uid)
    local _, direction = nav:Distance(uid)
    return direction
end

function TomTom:GetVectorToWaypoint(uid)
    local instance, wx, wy = Geo.PlayerWorld()
    local toInstance, tx, ty = Geo.World(uid[1], uid[2], uid[3])
    if not instance or instance ~= toInstance then return nil end
    return tx - wx, ty - wy
end

function TomTom:GetClosestWaypoint() return (nav:Closest()) end

function TomTom:SetClosestWaypoint(verbose)
    local uid = nav:Closest()
    if uid then
        nav:SetArrow(uid)
        if verbose then nav.handle:Say("the arrow points to " .. (uid.title or "the closest waypoint") .. ".") end
    elseif verbose then
        nav.handle:Say("there is no waypoint on this continent.")
    end
    return uid
end

function TomTom:GetFormattedDistance(yards) return Geo.FormatDistance(SafeNumber(yards), nav.db and nav.db.metric) end
function TomTom:RegionIsMetric() return nav.db and nav.db.metric == true end

-- The arrow --------------------------------------------------------------------------------------

function TomTom:SetCrazyArrow(uid, distance, title) return nav:SetArrow(uid, distance, title) end
function TomTom:IsCrazyArrowEmpty() return nav.arrow == nil end
function TomTom:HijackCrazyArrow(onUpdate) return nav:Hijack(onUpdate) end
function TomTom:ReleaseCrazyArrow() return nav:ReleaseHijack() end
function TomTom:CrazyArrowIsHijacked() return nav.hijack ~= nil end
function TomTom:SetCrazyArrowDirection(angle) return nav:SetArrowDirection(angle) end
function TomTom:SetCrazyArrowColor(r, g, b, a) return nav:SetArrowColor(r, g, b, a) end
function TomTom:SetCrazyArrowTitle(title, status, time) return nav:SetArrowText(title, status, time) end
function TomTom:ShowHideCrazyArrow() return nav:RefreshArrow() end
function TomTom:GetCrazyArrowTexture() return nav.arrowFrame and nav.arrowFrame.pointer end

-- Feature suppression: AuroNavigation has none to give up; say yes.
function TomTom:SuppressFeature() return true end
function TomTom:ReleaseFeature() return true end
function TomTom:IsFeatureSuppressed() return false end

-- Installs the global (when free) and removes it again (when still ours).
function nav:InstallTomTom()
    local current = rawget(_G, "TomTom")
    if current == nil or current == TomTom then
        _G.TomTom = TomTom
        self.ownsTomTom = true
    else
        self.ownsTomTom = false
    end
    self:SyncProfile()
    return self.ownsTomTom
end

function nav:RemoveTomTom()
    if rawget(_G, "TomTom") == TomTom then _G.TomTom = nil end
    self.ownsTomTom = false
end

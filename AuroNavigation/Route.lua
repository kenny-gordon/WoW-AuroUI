-- AuroNavigation's route (Decision 3): FarstriderLib, when it is installed,
-- is a black box that returns the way to a waypoint: steps with a place and
-- a travel hint ("Use your Hearthstone (to Rog'mar)"), and the nodes along
-- the way, which the route line draws. FarstriderLib is GPL and a separate
-- addon; AuroNavigation only calls it. This file is the only one that knows
-- its shapes, and reads them defensively.
local _, nav = ...
local engine = AuroEngine
local Geo = nav.Geo
local SafeNumber, SafeString = engine.SafeNumber, engine.SafeString

local Route = {}
nav.Route = Route
Route.REACH = 12          -- yards from a step that count as reaching it
Route.EVERY = 2           -- seconds between routes while moving
Route.STRAY = 60          -- yards moved before a new route is worth asking for

local function api()
    local lib = rawget(_G, "FarstriderLib_API")
    if type(lib) == "table" and type(lib.FindTrailTo) == "function" then return lib end
    lib = rawget(_G, "FarstriderLib")
    if type(lib) == "table" and type(lib.FindTrailTo) == "function" then return lib end
end
Route.Library = api

function Route.Available()
    return api() ~= nil
end

-- A location as mapID, x, y (0-1) on a UI map, or nil.
function Route.Location(location)
    if type(location) ~= "table" then return nil end
    local mapID = SafeNumber(location.mapId or location.mapID or location.uiMapID or location.map or location[1])
    local position = type(location.pos) == "table" and location.pos or location
    local x = SafeNumber(position.x or position[1])
    local y = SafeNumber(position.y or position[2])
    if position == location and location[1] == mapID and location[2] then
        x, y = SafeNumber(location[2]), SafeNumber(location[3])
    end
    if not mapID or not x or not y then return nil end
    if location.isUI == false then
        -- World coordinates on an instance: put them on the best UI map.
        local map = C_Map
        if not map or type(map.GetMapPosFromWorldPos) ~= "function" or type(CreateVector2D) ~= "function" then
            return nil
        end
        local ok, uiMapID, position2 = pcall(map.GetMapPosFromWorldPos, Geo.MapInstance(mapID),
            CreateVector2D(x, y))
        if not ok or not SafeNumber(uiMapID) or not position2 then return nil end
        local okXY, mx, my = pcall(position2.GetXY, position2)
        if not okXY then return nil end
        return uiMapID, SafeNumber(mx), SafeNumber(my)
    end
    if x > 1 or y > 1 then x, y = x / 100, y / 100 end
    return mapID, x, y
end

local function text(step)
    for _, field in ipairs({ "loca", "text", "title", "description", "name" }) do
        local value = SafeString(step[field])
        if value and value ~= "" then return value end
    end
end

-- The route to uid: { steps = { {mapID, x, y, text, check} }, points =
-- { {mapID, x, y} } }, or nil and a reason.
function Route.Find(uid)
    local lib = api()
    if not lib then return nil, "FarstriderLib is not installed." end
    local ok, optimized, path = pcall(lib.FindTrailTo, uid[1], uid[2], uid[3], 0)
    if not ok then return nil, tostring(optimized) end
    if type(optimized) ~= "table" then return nil, "No route was found." end
    local route = { steps = {}, points = {} }
    for _, step in ipairs(optimized) do
        if type(step) == "table" then
            local mapID, x, y = Route.Location(step.loc or step.location or step.completionLoc)
            route.steps[#route.steps + 1] = { mapID = mapID, x = x, y = y, text = text(step),
                check = step.checkDistance ~= false }
        end
    end
    for _, node in ipairs(type(path) == "table" and path or {}) do
        if type(node) == "table" then
            local mapID, x, y = Route.Location(node.loc or node.location or node)
            if mapID then route.points[#route.points + 1] = { mapID = mapID, x = x, y = y } end
        end
    end
    if #route.steps == 0 then return nil, "No route was found." end
    return route
end

-- The step to show: the first one not reached yet.
function Route.Current(route)
    if not route then return nil end
    while route.steps[route.index or 1] do
        local step = route.steps[route.index or 1]
        local last = (route.index or 1) == #route.steps
        if last or not step.check or not step.mapID then return step end
        local distance = Geo.ToMapPosition(step.mapID, step.x, step.y)
        if not distance or distance > Route.REACH then return step end
        route.index = (route.index or 1) + 1
    end
end

-- Asks for a new route when the target changed, the zone changed, time
-- passed while moving away, or the library rebuilt; a reached step only
-- moves on to the next one. Failures fall back to the
-- straight arrow and are logged once.
function nav:UpdateRoute(now)
    local uid = self.arrow
    if not uid or not self.db.routes or not Route.Available() then
        self.route = nil
        return
    end
    local route = self.route
    local instance, wx, wy = Geo.PlayerWorld()
    local moved = route and instance and route.wx and route.instance == instance
        and math.sqrt((wx - route.wx) ^ 2 + (wy - route.wy) ^ 2) or math.huge
    local due = not route or route.uid ~= uid or self.rebuilt
        or (now - (route.time or 0) >= Route.EVERY and moved >= Route.STRAY)
    if not due then return end
    self.rebuilt = nil
    local found, problem = Route.Find(uid)
    if not found then
        if not self.routeWarned then
            self.routeWarned = true
            self.handle:Log("warn", "route.failed", "No route: " .. tostring(problem) .. " The arrow points straight.")
        end
        self.route = { uid = uid, time = now, instance = instance, wx = wx, wy = wy, failed = true, steps = {}, points = {} }
        return
    end
    found.uid, found.time, found.instance, found.wx, found.wy = uid, now, instance, wx, wy
    self.route = found
    if self.RefreshPins then self:RefreshPins() end
end

function Route.Watch()
    local lib = api()
    if Route.watching or not lib or type(lib.RegisterRebuildCallback) ~= "function" then return end
    Route.watching = true
    pcall(lib.RegisterRebuildCallback, function() nav.rebuilt = true end)
end

-- The two optional addons routes need, and what the client says about each.
-- AuroUI cannot tell which site an addon was downloaded from. The most it can
-- read is the addon's own TOC: some name their CurseForge project there
-- (X-Curse-Project-ID), and that is shown when present.
Route.ADDONS = {
    { name = "FarstriderLib", title = "FarstriderLib" },
    { name = "FarstriderLibData", title = "FarstriderLib Data" },
}
Route.SITE = "CurseForge"

-- C_AddOns calls, each protected: a missing one only means "cannot say".
local function call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function metadata(addon, field)
    local ok, value = call(C_AddOns and C_AddOns.GetAddOnMetadata, addon, field)
    value = ok and SafeString(value)
    if value and value ~= "" and not value:find("^@.*@$") then return value end
end

-- What the client says about one addon: { name, title, installed, enabled,
-- loaded, onDemand, reason, version, curseID }. installed and enabled are nil
-- when this client cannot say.
function Route.AddonStatus(entry)
    local name = entry.name
    local status = { name = name, title = entry.title or name }
    -- IsAddOnLoaded: loaded or loading, then loaded (older clients: one value).
    local okLoaded, loadedOrLoading, loaded = call(C_AddOns and C_AddOns.IsAddOnLoaded, name)
    if loaded == nil then loaded = loadedOrLoading end
    status.loaded = okLoaded and loaded == true
    local okExists, exists = call(C_AddOns and C_AddOns.DoesAddOnExist, name)
    local okInfo, _, _, _, _, reason = call(C_AddOns and C_AddOns.GetAddOnInfo, name)
    reason = okInfo and SafeString(reason) or nil
    if status.loaded then
        status.installed = true
    elseif okExists and type(exists) == "boolean" then
        status.installed = exists
    elseif okInfo then
        status.installed = reason ~= "MISSING"
    end
    if status.loaded then
        status.enabled = true
    elseif status.installed then
        local character = type(UnitName) == "function" and SafeString(UnitName("player")) or nil
        local okState, state = call(C_AddOns and C_AddOns.GetAddOnEnableState, name, character)
        state = okState and SafeNumber(state) or nil
        if state then
            status.enabled = state > 0
        elseif reason == "DISABLED" then
            status.enabled = false
        end
        local okDemand, onDemand = call(C_AddOns and C_AddOns.IsAddOnLoadOnDemand, name)
        status.onDemand = (okDemand and onDemand == true) or reason == "DEMAND_LOADED"
        if reason ~= "MISSING" and reason ~= "DISABLED" and reason ~= "DEMAND_LOADED" then status.reason = reason end
    end
    if status.installed then
        status.version = metadata(name, "Version")
        status.curseID = metadata(name, "X-Curse-Project-ID")
    end
    return status
end

local function reasonText(reason)
    local label = SafeString(rawget(_G, "ADDON_" .. reason))
    return (label and label ~= "") and label or reason:lower():gsub("_", " ")
end

-- One plain line for an addon, and its level for the report.
function Route.AddonLine(status)
    local name = status.title .. (status.version and (" " .. status.version) or "")
    local text, level
    if status.installed == false then
        return "warn", status.title .. " is not installed."
    elseif status.installed == nil then
        return "warn", status.title .. ": this client cannot say whether it is installed."
    elseif status.loaded then
        text, level = name .. ": installed, turned on and loaded.", "pass"
    elseif status.enabled == false then
        text, level = name .. ": installed but turned off on the AddOns screen.", "warn"
    elseif status.reason then
        text, level = name .. ": installed and turned on, but not loaded (" .. reasonText(status.reason) .. ").", "warn"
    elseif status.onDemand then
        text, level = name .. ": installed and turned on; it loads when FarstriderLib needs it.", "pass"
    else
        text, level = name .. ": installed" .. (status.enabled and " and turned on" or "") .. ", not loaded yet.",
            "warn"
    end
    if status.curseID then
        text = text .. " Its TOC names CurseForge project " .. status.curseID .. "."
    end
    return level, text
end

-- The routes check: one line per addon, then what it adds up to. Calls
-- add(level, text) for each line.
function Route.Report(add)
    local missing = false
    for _, entry in ipairs(Route.ADDONS) do
        local status = Route.AddonStatus(entry)
        local level, text = Route.AddonLine(status)
        add(level, text)
        if not status.installed or status.enabled == false then missing = true end
    end
    if missing then
        add("warn", "Routes need both FarstriderLib and FarstriderLib Data installed and turned on; both are free on "
            .. Route.SITE .. ". With them the arrow follows roads, flight paths, boats and your hearthstone. "
            .. "Without them it points straight.")
    elseif Route.Available() then
        add("pass", "Routes are ready: the arrow follows the way there.")
    else
        add("warn", "FarstriderLib is there but did not offer routes; this version may not match what "
            .. "AuroNavigation expects. The arrow points straight.")
    end
end

-- The same check as text for the settings page.
function Route.StatusText()
    local lines = {}
    Route.Report(function(_, text) lines[#lines + 1] = text end)
    lines[#lines + 1] = "AuroUI can't tell which site an addon came from; it shows the CurseForge project an "
        .. "addon's TOC names, if any."
    return table.concat(lines, "\n")
end

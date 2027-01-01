-- M19: AuroNavigation. The TomTom table (adding as Questie does, keys,
-- duplicates, legacy forms, removing, the closest, callbacks for distance
-- and clicks, the arrow's controls and taking it over); distances,
-- directions and the arrow's states; routes through a stand-in
-- FarstriderLib (the travel hint, a step elsewhere, failure falling back,
-- rebuilding); the route line and pins on the minimap and the world map;
-- Chaikin rounding and clipping; /way, /cway and /wayback; saving and
-- restoring; repair; sharing in TomTom's format; the corpse arrow; the quest
-- arrow; Ctrl+right-click on the world map; AddZWaypoint; the broker feeds;
-- and turning it off.
-- Usage: lua dev/tests/navigation.lua
local client = dofile("dev/tests/support/client.lua")

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
local state = { combat = false, errors = {}, output = {}, timers = {}, now = 1000, facing = 0, sounds = 0,
    player = { 1429, 0.5, 0.5 }, cvars = { minimapZoom = "0", minimapInsideZoom = "2", rotateMinimap = "0" } }
env.print = function(message) state.output[#state.output + 1] = tostring(message) end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return state.now end
env.time = function() return math.floor(state.now) end
local function timer(fn, delay)
    local t = { fn = fn, at = state.now + delay }
    function t:Cancel() self.cancelled = true end
    state.timers[#state.timers + 1] = t
    return t
end
env.C_Timer = {
    After = function(delay, fn) timer(fn, delay) end,
    NewTimer = function(delay, fn) return timer(fn, delay) end,
    NewTicker = function(delay, fn) local t = timer(fn, delay); t.ticker = true; return t end,
}
local function runTimers()
    for _ = 1, 50 do
        local due = {}
        for _, t in ipairs(state.timers) do
            if not t.cancelled and not t.ticker and t.at <= state.now then due[#due + 1] = t end
        end
        if #due == 0 then return end
        for _, t in ipairs(due) do t.cancelled = true; t.fn() end
    end
end

-- The world: three maps. Elwynn (1429) and Stormwind (1453) share instance 0;
-- Durotar (1411) is instance 1. wx grows north, wy west, in yards.
local MAPS = {
    [1429] = { instance = 0, name = "Elwynn Forest", type = 3, north = 1000, west = 1000, size = 2000 },
    [1453] = { instance = 0, name = "Stormwind City", type = 3, north = 1500, west = 1200, size = 500 },
    [1411] = { instance = 1, name = "Durotar", type = 3, north = 800, west = 600, size = 1600 },
    [1415] = { instance = 0, name = "Eastern Kingdoms", type = 2, north = 9000, west = 9000, size = 18000 },
    [1455] = { instance = 0, name = "Ironforge", type = 3, north = 3000, west = 3000, size = 300 },
}
local function vector(x, y)
    return { x = x, y = y, GetXY = function(self) return self.x, self.y end }
end
env.CreateVector2D = vector
env.Enum = { UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3 } }
env.C_Map = {
    GetMapChildrenInfo = function(mapID)
        local list = {}
        for id, map in pairs(MAPS) do
            if map.type == 3 and map.instance == (MAPS[mapID] or {}).instance then
                list[#list + 1] = { mapID = id, name = map.name, mapType = map.type }
            end
        end
        return list
    end,
    GetBestMapForUnit = function() return state.player[1] end,
    GetPlayerMapPosition = function(mapID)
        if mapID ~= state.player[1] then return nil end
        return vector(state.player[2], state.player[3])
    end,
    GetWorldPosFromMapPos = function(mapID, position)
        local map = MAPS[mapID]
        if not map then return nil end
        return map.instance, vector(map.north - position.y * map.size, map.west - position.x * map.size)
    end,
    GetMapPosFromWorldPos = function(instance, position, mapID)
        if not mapID then -- the smallest zone holding the point, as the client picks
            for _, id in ipairs({ 1455, 1453, 1429, 1411 }) do
                local zone = MAPS[id]
                local zx, zy = (zone.west - position.y) / zone.size, (zone.north - position.x) / zone.size
                if zone.instance == instance and zx >= 0 and zx <= 1 and zy >= 0 and zy <= 1 then mapID = id break end
            end
        end
        local map = MAPS[mapID]
        if not map or map.instance ~= instance then return nil end
        return mapID, vector((map.west - position.y) / map.size, (map.north - position.x) / map.size)
    end,
    GetMapInfo = function(mapID)
        local map = MAPS[mapID]
        if not map then return nil end
        return { mapID = mapID, name = map.name, mapType = map.type, parentMapID = map.type == 3 and 1415 or 0 }
    end,
}
env.GetPlayerFacing = function() return state.facing end
env.GetCVar = function(name) return state.cvars[name] end
env.IsIndoors = function() return false end
env.UnitOnTaxi = function() return false end
env.PlaySound = function() state.sounds = state.sounds + 1 end
env.SOUNDKIT = { MAP_PING = 3175 }
-- Installed addons by folder: { enabled, loaded, onDemand, reason, meta }.
state.addons = {}
env.UnitName = function() return "Ken" end
env.ADDON_INTERFACE_VERSION = "Out of date"
env.C_AddOns = {
    IsAddOnLoaded = function(name)
        local addon = state.addons[name]
        local loaded = addon ~= nil and addon.loaded == true
        return loaded, loaded
    end,
    DoesAddOnExist = function(name) return state.addons[name] ~= nil end,
    GetAddOnInfo = function(name)
        local addon = state.addons[name]
        if not addon then return name, nil, nil, false, "MISSING" end
        local reason = addon.reason or (not addon.enabled and "DISABLED") or (not addon.loaded and addon.onDemand
            and "DEMAND_LOADED") or nil
        return name, name, "", reason == nil or reason == "DEMAND_LOADED", reason
    end,
    GetAddOnEnableState = function(name, character)
        assert(character == "Ken", "asks for this character")
        local addon = state.addons[name]
        return (addon and addon.enabled) and 2 or 0
    end,
    IsAddOnLoadOnDemand = function(name) return (state.addons[name] or {}).onDemand == true end,
    GetAddOnMetadata = function(name, field) return ((state.addons[name] or {}).meta or {})[field] end,
}
-- Addon messages, groups, death and the Ctrl key, for sharing, the corpse
-- arrow and world map clicks.
state.sent, state.prefixes, state.ghost, state.ctrl = {}, {}, false, false
env.C_ChatInfo = {
    RegisterAddonMessagePrefix = function(prefix) state.prefixes[prefix] = true; return true end,
    SendAddonMessage = function(prefix, text, channel, target)
        state.sent[#state.sent + 1] = { prefix = prefix, text = text, channel = channel, target = target }
        return 0
    end,
}
env.UnitName = function() return "Tester" end
env.Ambiguate = function(name) return (name:gsub("%-.*$", "")) end
env.IsInGroup = function() return state.group == "party" or state.group == "raid" end
env.IsInRaid = function() return state.group == "raid" end
env.IsInGuild = function() return state.guild == true end
env.IsControlKeyDown = function() return state.ctrl end
env.UnitIsGhost = function() return state.ghost end
env.C_DeathInfo = { GetCorpseMapPosition = function(mapID)
    local corpse = state.corpse
    if corpse and corpse[1] == mapID then return { x = corpse[2], y = corpse[3] } end
end }

-- Blizzard's menus: ModifyMenu by tag, for "Navigate to" in unit menus.
state.menus = {}
env.Menu = { ModifyMenu = function(tag, fn) state.menus[tag] = fn end }

local created = client.install(env)
env.Minimap = client.widget("Frame", "Minimap", env.UIParent)
env.Minimap.width, env.Minimap.height = 140, 140
function env.Minimap:GetZoom() return 0 end
-- The world map: a canvas 1000 x 700 at scale 1.
local canvas = client.widget("Frame", nil, env.UIParent)
canvas.width, canvas.height = 1000, 700
env.WorldMapFrame = client.widget("Frame", "WorldMapFrame", env.UIParent)
env.WorldMapFrame.hidden = true
state.shownMap = 1429
function env.WorldMapFrame:GetCanvas() return canvas end
function env.WorldMapFrame:GetMapID() return state.shownMap end
function env.WorldMapFrame:GetCanvasScale() return 1 end
function env.WorldMapFrame:AddCanvasClickHandler(handler) state.mapClick = handler end
local tip = env.GameTooltip
function tip:SetOwner() state.tooltip = {} end
function tip:SetText(text) state.tooltip[#state.tooltip + 1] = tostring(text) end
function tip:AddLine(text) state.tooltip[#state.tooltip + 1] = tostring(text) end
local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
local icon = { objects = {} }
function icon:Register(name) self.objects[name] = client.widget("Button", nil, env.Minimap) end
function icon:IsRegistered(name) return self.objects[name] ~= nil end
function icon:GetMinimapButton(name) return self.objects[name] end
function icon:Show() end
function icon:Hide() end
env.LibStub = setmetatable({}, { __call = function(_, name, silent)
    if name == "LibDBIcon-1.0" then return icon end
    return realLibStub(name, silent)
end, __index = realLibStub })

-- AuroEngine and AuroNavigation ------------------------------------------------------------------

local function load(path, addon, namespace)
    local chunk
    if setfenv then
        chunk = assert(loadfile(path))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(path, "t", env))
    end
    chunk(addon, namespace)
end
local engine, nav = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine
for _, file in ipairs({ "Geometry", "Waypoints", "Route", "Arrow", "Pins", "TomTom", "Corpse", "Quest", "Follow", "MapClick",
    "Sharing", "Broker", "Commands", "Core" }) do
    load("AuroNavigation/" .. file .. ".lua", "AuroNavigation", nav)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
runTimers()
local function hasOutput(fragment)
    for _, line in ipairs(state.output) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end
local function tick(seconds)
    seconds = seconds or 0.3
    state.now = state.now + seconds
    nav.updater.scripts.OnUpdate(nav.updater, seconds)
    if nav.miniLayer then nav.miniLayer.elapsed = 1; nav.miniLayer.scripts.OnUpdate(nav.miniLayer, 0) end
    local world = nav.worldLayer
    if world and world:IsShown() then world.elapsed = 1; world.scripts.OnUpdate(world, 0) end
    runTimers()
end
local function at(x, y, mapID) state.player = { mapID or 1429, x, y } end
local function near(a, b, slack) return a and b and math.abs(a - b) <= (slack or 0.01) end
local Geo, Route, Commands = nav.Geo, nav.Route, nav.Commands
local arrow = env.AuroNavigationArrow

-- Off by default; on, it answers TomTom -----------------------------------------------------

assert(engine.modules.AuroNavigation and engine.modules.AuroNavigation.status == "ready", "registered")
assert(not engine:IsModuleEnabled("AuroNavigation") and env.TomTom == nil, "off by default: no TomTom name")
env.SlashCmdList.AUROENGINE("nav enable")
assert(engine:IsModuleEnabled("AuroNavigation"), "on")
local TomTom = env.TomTom
assert(TomTom == nav.TomTom and nav.ownsTomTom, "the TomTom global is AuroNavigation's")
assert(env.TomTomCrazyArrow == arrow, "TomTom's arrow name")
assert(env.SLASH_AUROUI_NAV_WAY1 == "/way" and env.SLASH_AUROUI_NAV_WAY2 == "/tway", "/way and /tway")
assert(env.SLASH_AUROUI_NAV_CWAY1 == "/cway" and env.SLASH_AUROUI_NAV_WAYBACK1 == "/wayback", "/cway and /wayback")
assert(env.SLASH_AUROUI_ANAV1 == "/anav", "the shortcut")
assert(engine.Layout:GetEntry("AuroNavigation:arrow"), "the arrow moves with the layout editor")
local selfTest = dofile("dev/tests/support/selftest.lua")
local report = selfTest(engine, "AuroNavigation")
assert(report:find("pass Addons that use TomTom", 1, true) and report:find("warn FarstriderLib is not installed.", 1, true)
    and report:find("warn FarstriderLib Data is not installed.", 1, true)
    and report:find("warn Routes need both FarstriderLib and FarstriderLib Data installed and turned on; both are "
        .. "free on CurseForge.", 1, true), "the module check")

-- FarstriderLib and FarstriderLib Data: installed, turned on, loaded, version ---------------------

local function routeLines()
    local lines = {}
    Route.Report(function(level, text) lines[#lines + 1] = level .. " " .. text end)
    return lines
end
state.addons.FarstriderLib = { enabled = false, meta = { Version = "1.4.2", ["X-Curse-Project-ID"] = "1198986" } }
local lines = routeLines()
assert(lines[1] == "warn FarstriderLib 1.4.2: installed but turned off on the AddOns screen. "
    .. "Its TOC names CurseForge project 1198986.", lines[1])
assert(lines[2] == "warn FarstriderLib Data is not installed." and lines[3]:find("^warn Routes need both"), "missing data")
state.addons.FarstriderLib = { enabled = true, loaded = true, meta = { Version = "1.4.2" } }
state.addons.FarstriderLibData = { enabled = true, onDemand = true, meta = { Version = "@project-version@" } }
lines = routeLines()
assert(lines[1] == "pass FarstriderLib 1.4.2: installed, turned on and loaded.", lines[1])
assert(lines[2] == "pass FarstriderLib Data: installed and turned on; it loads when FarstriderLib needs it.",
    "load on demand, and an unpackaged version is left out: " .. lines[2])
assert(lines[3] == "warn FarstriderLib is there but did not offer routes; this version may not match what "
    .. "AuroNavigation expects. The arrow points straight.", "loaded without the route call: " .. lines[3])
state.addons.FarstriderLibData = { enabled = true, reason = "INTERFACE_VERSION" }
lines = routeLines()
assert(lines[2] == "warn FarstriderLib Data: installed and turned on, but not loaded (Out of date).", lines[2])
state.addons.FarstriderLibData = { enabled = true, loaded = true, meta = { Version = "2026.12" } }
env.FarstriderLib_API = { FindTrailTo = function() end }
lines = routeLines()
assert(lines[2] == "pass FarstriderLib Data 2026.12: installed, turned on and loaded."
    and lines[3] == "pass Routes are ready: the arrow follows the way there.", "ready")
local note = Route.StatusText()
assert(note:find("FarstriderLib 1.4.2: installed, turned on and loaded.", 1, true)
    and note:find("AuroUI can't tell which site an addon came from", 1, true), "the settings note")
report = selfTest(engine, "AuroNavigation")
assert(report:find("pass Routes are ready", 1, true), "the module check shows it too")
-- A client without these calls: it says so rather than guessing.
local addOns = env.C_AddOns
env.C_AddOns = { IsAddOnLoaded = addOns.IsAddOnLoaded }
state.addons = {}
lines = routeLines()
assert(lines[1] == "warn FarstriderLib: this client cannot say whether it is installed.", lines[1])
env.C_AddOns, env.FarstriderLib_API = addOns, nil
assert(engine.modules.AuroNavigation.options.conflicts[1] == "TomTom", "pauses for TomTom itself")
tick()
assert(arrow:IsShown() == false, "no waypoint, no arrow")

-- Adding as Questie does ------------------------------------------------------------------------

state.output = {}
local uid = TomTom:AddWaypoint(1429, 0.5, 0.4, { title = "Kobold Camp", crazy = true, from = "Questie" })
assert(uid and uid[1] == 1429 and uid[2] == 0.5 and uid[3] == 0.4 and uid.title == "Kobold Camp" and uid.from == "Questie",
    "a uid as TomTom's")
assert(TomTom.waypoints[1429][TomTom:GetKey(uid)] == uid and TomTom:IsValidWaypoint(uid), "kept by map and key")
assert(TomTom:GetKeyArgs(1429, 0.5, 0.4, "Kobold Camp") == TomTom:GetKey(uid), "keys")
assert(TomTom:WaypointExists(1429, 0.5, 0.4, "Kobold Camp") and not TomTom:WaypointExists(1429, 0.5, 0.4, "x"), "exists")
assert(TomTom:AddWaypoint(1429, 0.5, 0.4, { title = "Kobold Camp" }) == uid, "a duplicate returns the first")
assert(#nav.order == 1 and nav.arrow == uid and not TomTom:IsCrazyArrowEmpty(), "the arrow points at it")
assert(hasOutput("waypoint added (Kobold Camp - 50.00, 40.00) in Elwynn Forest"), "said in chat")
assert(not TomTom:AddWaypoint(1429, 1.5, 0.2) and not TomTom:AddWaypoint(nil, 0.1, 0.1), "bad positions are refused")

-- Distance, direction and the arrow ---------------------------------------------------------------

assert(near(TomTom:GetDistanceToWaypoint(uid), 200) and near(TomTom:GetDirectionToWaypoint(uid), 0), "200 yd north")
assert(TomTom:GetFormattedDistance(200) == "200 yd" and Geo.FormatDistance(2000, true) == "1.8 km", "distance text")
local dx, dy = TomTom:GetVectorToWaypoint(uid)
assert(near(dx, 200) and near(dy, 0), "the vector")
tick()
assert(arrow:IsShown() and arrow.state.mode == "point" and near(arrow.pointer.rotation, 0), "the arrow points ahead")
assert(arrow.distance.text == "200 yd" and arrow.title.text == "Kobold Camp", "with the distance and title")
state.facing = math.pi / 2
tick()
assert(near(arrow.pointer.rotation, 3 * math.pi / 2), "facing west, it points right")
state.facing = math.pi
tick()
assert(arrow.pointer.vertexColor and arrow.state.mode == "point", "behind: still pointing")
state.facing = 0
-- Walking in: the arrival pin, then the waypoint goes.
at(0.5, 0.45)
tick()
tick()
assert(arrow.state.time ~= nil, "time to arrive once moving")
at(0.5, 0.4065)
tick()
assert(TomTom:IsValidWaypoint(uid) and arrow.state.mode == "arrived" and arrow.pin.hidden == false, "arrived: a pin")
at(0.5, 0.403)
tick()
assert(not TomTom:IsValidWaypoint(uid) and #nav.order == 0 and nav.arrow == nil, "walked in: removed")
tick()
assert(not arrow:IsShown(), "and the arrow goes")
-- Set where you stand: it stays.
local here = TomTom:AddWaypoint(1429, 0.5, 0.403, { title = "Here" })
tick()
tick()
assert(TomTom:IsValidWaypoint(here), "a waypoint set where you stand stays")
TomTom:RemoveWaypoint(here)
at(0.5, 0.5)

-- Callbacks ------------------------------------------------------------------------------------

local calls = {}
local custom = TomTom:SetCustomWaypoint(1429, 0.4, 0.5, { title = "Custom", callbacks = {
    distance = { [50] = function(event, which, range, distance, last)
        calls[#calls + 1] = { event = event, uid = which, range = range, distance = distance, last = last }
    end },
    world = { onclick = function(_, which, _, button) calls.click = { which, button } end,
        tooltip_show = function(_, tooltip, which) tooltip:SetText("custom " .. which.title) end },
} })
assert(custom and not custom.persistent and custom.callbacks.distance[50], "custom waypoints are not saved")
tick()
at(0.42, 0.5)
tick()
assert(#calls == 1 and calls[1].range == 50 and near(calls[1].distance, 40) and near(calls[1].last, 200),
    "a distance callback on entering its range")
tick()
assert(#calls == 1, "once")
at(0.5, 0.5)
tick()
at(0.42, 0.5)
tick()
assert(#calls == 2, "again after leaving")
-- The world map pin calls its callbacks.
env.WorldMapFrame:Show()
tick()
local layer = nav.worldLayer
assert(layer:IsShown() and layer.parent == canvas, "the pins ride on the map's canvas")
local pin = layer.pins[1]
assert(pin and pin:IsShown() and pin.uid == custom, "a world map pin")
local point = pin.points[1]
assert(point[1] == "BOTTOM" and near(point[4], 400) and near(point[5], -350), "placed on the canvas")
pin.scripts.OnClick(pin, "LeftButton")
assert(calls.click and calls.click[1] == custom and calls.click[2] == "LeftButton", "clicks reach the callback")
pin.scripts.OnEnter(pin)
assert(state.tooltip[1] == "custom Custom", "tooltips too")
state.shownMap = 1453
tick()
assert(not layer.pins[1]:IsShown(), "a pin off the shown map hides")
state.shownMap = 1429
env.WorldMapFrame:Hide()
tick()
assert(not layer:IsShown(), "the layer goes with the map")
TomTom:ClearAllWaypoints()
assert(#nav.order == 0 and next(TomTom.waypoints) == nil, "clear all")
at(0.5, 0.5)

-- Legacy forms, the closest, another continent --------------------------------------------------

local old = TomTom:AddWaypoint(45, 30, "Old style")
assert(old and old[1] == 1429 and near(old[2], 0.45) and near(old[3], 0.30), "AddWaypoint(x, y, desc)")
local mf = TomTom:AddMFWaypoint(1429, 0, 0.1, 0.1, { title = "MF" })
assert(mf and mf[2] == 0.1, "AddMFWaypoint")
local zone = TomTom:AddWaypointToCurrentZone(60, 60, "Zone")
assert(zone and near(zone[2], 0.6), "AddWaypointToCurrentZone")
local far = TomTom:AddWaypoint(1411, 0.5, 0.5, { title = "Orgrimmar gate", crazy = false })
assert(TomTom:GetDistanceToWaypoint(far) == nil, "another continent has no distance")
assert(TomTom:GetClosestWaypoint() == zone, "the closest")
TomTom:SetCrazyArrow(far, 10, "Far away")
tick()
assert(arrow.state.mode == "far" and arrow.title.text == "Far away", "the arrow says it is elsewhere")
state.output = {}
TomTom:SetClosestWaypoint(true)
assert(nav.arrow == zone and hasOutput("the arrow points to Zone"), "SetClosestWaypoint")
TomTom:RemoveWaypoint(zone)
assert(nav.arrow == TomTom:GetClosestWaypoint(), "then the closest takes the arrow")
local m, x, y = TomTom:GetCurrentPlayerPosition()
assert(m == 1429 and x == 0.5 and y == 0.5, "the player's position")
local continent = TomTom:GetCZWFromMapID(1429)
assert(continent == 1415, "the continent")
TomTom:HideWaypoint(mf)
assert(mf.minimap == false and mf.world == false, "hide")
TomTom:ShowWaypoint(mf)
assert(mf.minimap and mf.world, "show")
assert(TomTom:SuppressFeature("x", "arrow") and TomTom:ReleaseFeature("x", "arrow"), "feature calls answer")

-- Taking the arrow over ---------------------------------------------------------------------------

local hijacked = 0
assert(TomTom:HijackCrazyArrow(function(frame) hijacked = hijacked + 1; assert(frame == arrow) end), "hijack")
TomTom:SetCrazyArrowDirection(1)
TomTom:SetCrazyArrowColor(1, 0, 0)
TomTom:SetCrazyArrowTitle("Theirs", "12 yd", "0:10")
tick()
assert(hijacked == 1 and TomTom:CrazyArrowIsHijacked() and arrow.pointer.rotation == 1
    and arrow.title.text == "Theirs" and arrow.distance.text == "12 yd", "the hijacker drives it")
TomTom:ReleaseCrazyArrow()
tick()
assert(hijacked == 1 and not TomTom:CrazyArrowIsHijacked() and arrow.state.mode ~= nil, "released")
TomTom:ClearAllWaypoints()

-- Routes through a stand-in FarstriderLib ---------------------------------------------------------

local trail = { calls = 0 }
env.FarstriderLib_API = {
    FindTrailTo = function(mapID, tx, ty)
        trail.calls = trail.calls + 1
        if trail.fail then error("no graph") end
        if trail.hearth then
            return { { loca = "Use your Hearthstone (to Rog'mar)", loc = { mapId = 1411, pos = { x = 0.5, y = 0.5 } },
                checkDistance = true },
                { loca = "Arrive", loc = { mapId = mapID, pos = { x = tx, y = ty } }, checkDistance = false } }, {}
        end
        return {
            { loca = "Take the road west", loc = { mapId = 1429, pos = { x = 0.4, y = 0.5 } }, checkDistance = true },
            { loca = "Arrive", loc = { mapId = mapID, pos = { x = tx, y = ty } }, checkDistance = false },
        }, { { loc = { mapId = 1429, pos = { x = 0.45, y = 0.5 } } }, { loc = { mapId = 1429, pos = { x = 0.4, y = 0.5 } } },
            { loc = { mapId = 1429, pos = { x = 0.4, y = 0.3 } } } }
    end,
    RegisterRebuildCallback = function(fn) trail.rebuild = fn end,
}
assert(Route.Available(), "FarstriderLib seen")
Route.Watch()
assert(type(trail.rebuild) == "function", "rebuilds are watched")
local target = TomTom:AddWaypoint(1429, 0.4, 0.3, { title = "Goldshire" })
tick()
assert(trail.calls == 1 and nav.route and #nav.route.steps == 2 and #nav.route.points == 3, "a route")
assert(arrow.state.mode == "point" and arrow.state.hint == "Take the road west" and arrow.hint.text == "Take the road west",
    "the travel hint")
-- The step is due west: a quarter turn left.
assert(near(arrow.state.turn, math.pi / 2), "points at the step, not the waypoint")
tick()
assert(trail.calls == 1, "not asked again while standing still")
-- The route line on the minimap and the world map.
local mini = nav.miniLayer
local drawn = 0
for _, line in ipairs(mini.lines) do if line:IsShown() then drawn = drawn + 1 end end
assert(drawn >= 3, "a rounded line on the minimap")
for _, line in ipairs(mini.lines) do
    if line:IsShown() then
        assert(math.abs(line.startPoint[3]) <= 70 and math.abs(line.endPoint[4]) <= 70, "clipped to the minimap")
    end
end
env.WorldMapFrame:Show()
tick()
drawn = 0
for _, line in ipairs(nav.worldLayer.lines) do if line:IsShown() then drawn = drawn + 1 end end
assert(drawn >= 3, "and on the world map")
env.WorldMapFrame:Hide()
-- Reaching the step moves on to the waypoint.
at(0.401, 0.5)
tick()
tick()
assert(trail.calls == 1 and nav.route.index == 2, "a reached step moves on without asking again")
assert(near(arrow.state.turn, 0), "then points north to the waypoint")
-- A step on another continent: the hint without a direction.
trail.hearth = true
trail.rebuild()
tick()
assert(arrow.state.mode == "step" and arrow.state.hint == "Use your Hearthstone (to Rog'mar)", "a hearthstone step")
-- A failure falls back to the straight arrow, logged once.
trail.hearth, trail.fail = nil, true
trail.rebuild()
tick()
assert(nav.route.failed and arrow.state.mode == "point" and arrow.state.hint == nil, "failure: straight again")
trail.rebuild()
tick()
assert(nav.routeWarned, "logged once")
trail.fail = nil
engine:SetOption("AuroNavigation", "routes", false)
tick()
assert(nav.route == nil, "routes off")
engine:SetOption("AuroNavigation", "routes", true)
TomTom:RemoveWaypoint(target)
env.FarstriderLib_API = nil
at(0.5, 0.5)

-- OpenMap's stitched map, through a stand-in OpenMapAPI (Decision 9) ------------------------------

-- The stitched world: Elwynn and Durotar side by side in OpenMap's u, v.
local RECTS = { [1429] = { 0.40, 0.60, 0.10 }, [1411] = { 0.70, 0.50, 0.08 } }
local stitchedOn = false
env.OpenMapAPI = {
    IsStitched = function() return stitchedOn end,
    WorldFromMap = function(m, x, y)
        local r = RECTS[m]
        if r then return r[1] + x * r[3], r[2] + y * r[3] end
    end,
    MapFromWorld = function(m, u, v)
        local r = RECTS[m]
        if r then return (u - r[1]) / r[3], (v - r[2]) / r[3] end
    end,
    ArtTopLevel = function() return 600 end,
}
local function shownPins()
    local list = {}
    for _, p in ipairs(nav.worldLayer.pins) do if p:IsShown() then list[#list + 1] = p end end
    return list
end
local function lineReach()
    local most, count = 0, 0
    for _, line in ipairs(nav.worldLayer.lines) do
        if line:IsShown() then
            count = count + 1
            most = math.max(most, line.startPoint[3], line.endPoint[3])
        end
    end
    return count, most
end
local orgrimmar = TomTom:AddWaypoint(1411, 0.5, 0.5, { title = "Orgrimmar", crazy = false })
env.WorldMapFrame:Show()
state.shownMap = 1429
nav:RefreshPins()
assert(#shownPins() == 0, "Blizzard's map: a pin on another continent is not on Elwynn's")
stitchedOn = true
nav:RefreshPins()
local pins = shownPins()
assert(#pins == 1 and pins[1].uid == orgrimmar, "OpenMap's stitched map: it is")
assert(near(pins[1].points[1][4], 3400) and near(pins[1].points[1][5], 420), "where OpenMap draws Durotar")
assert(nav.worldLayer:GetFrameLevel() == 601, "above OpenMap's art")
-- The route line across continents on the stitched map; on Blizzard's only
-- as far as the shown continent goes.
nav:SetArrow(orgrimmar)
nav.route = { uid = orgrimmar, steps = { { mapID = 1411, x = 0.5, y = 0.5, text = "Take the boat" } },
    points = { { mapID = 1429, x = 0.5, y = 0.45 }, { mapID = 1411, x = 0.4, y = 0.4 } } }
nav:RefreshPins()
local count, most = lineReach()
assert(count > 0 and most > 1000, "the line reaches Durotar on the stitched map")
stitchedOn = false
nav:RefreshPins()
count, most = lineReach()
assert(count > 0 and most <= 1000, "and stops at Elwynn's edge on Blizzard's")
assert(nav.worldLayer:GetFrameLevel() == canvas:GetFrameLevel() + 100, "back to its own level")
-- A broken OpenMapAPI is Blizzard's map.
env.OpenMapAPI = { IsStitched = function() error("broken") end, WorldFromMap = print, MapFromWorld = print }
nav:RefreshPins()
assert(#shownPins() == 0, "a failing OpenMapAPI changes nothing")
env.OpenMapAPI = nil
nav.route = nil
TomTom:RemoveWaypoint(orgrimmar)
env.WorldMapFrame:Hide()
tick()

-- Geometry ------------------------------------------------------------------------------------

local rounded = Geo.Chaikin({ { 0, 0 }, { 10, 0 }, { 10, 10 } }, 1)
assert(#rounded == 4 and rounded[1][1] == 0 and rounded[4][2] == 10 and near(rounded[2][1], 7.5) and near(rounded[3][2], 2.5),
    "Chaikin cuts the corner and keeps the ends")
assert(#Geo.Chaikin({ { 0, 0 }, { 1, 1 } }, 2) == 2, "a straight line stays")
local a1, b1, a2, b2 = Geo.ClipSquare(-20, 0, 20, 0, 10)
assert(a1 == -10 and a2 == 10 and b1 == 0 and b2 == 0, "square clipping")
assert(Geo.ClipSquare(20, 20, 30, 30, 10) == nil, "outside the square")
a1, b1, a2 = Geo.ClipCircle(-20, 0, 20, 0, 10)
assert(near(a1, -10) and near(a2, 10), "circle clipping")
assert(Geo.ClipCircle(20, 20, 30, 30, 10) == nil, "outside the circle")
local ex, ey, edge = Geo.ToEdge(30, 40, 10)
assert(near(ex, 6) and near(ey, 8) and edge, "a far pin sits on the edge")
assert(Geo.FormatTime(65) == "1:05" and Geo.FormatTime(7200) == nil, "time text")
-- The minimap pin: 200 yd north is 60 px up at zoom 0 (466 yd across, 70 px radius).
local north = TomTom:AddWaypoint(1429, 0.5, 0.45, { title = "North" })
tick()
local miniPin = mini.pins[1]
assert(miniPin:IsShown() and near(miniPin.points[1][5], 100 * 70 / (466.667 / 2), 0.1), "a minimap pin, scaled")
state.cvars.rotateMinimap = "1"
state.facing = math.pi / 2
tick()
assert(near(miniPin.points[1][4], 100 * 70 / (466.667 / 2), 0.1), "a rotating minimap turns it")
state.cvars.rotateMinimap, state.facing = "0", 0
-- UnitPosition's instance can differ from the map's for the same place (as
-- on Forever): the player's position comes from the map, so the arrow points.
local north0, west0 = env.C_Map.GetWorldPosFromMapPos(1429, vector(state.player[2], state.player[3]))
local px, py = west0:GetXY()
env.UnitPosition = function() return px, py, 0, 870 end
tick()
assert(near(nav:Distance(north), 100, 0.1) and arrow.state.mode == "point", "UnitPosition's instance is not trusted")
assert(Geo.mapInstanceOf[870] == 0, "the two ids are learned")
-- Where the map gives no position (instances), UnitPosition stands in with
-- its id translated: as learned, else as the player's map gives it.
local realPosition = env.C_Map.GetPlayerMapPosition
env.C_Map.GetPlayerMapPosition = function() return nil end
assert(near(nav:Distance(north), 100, 0.1), "UnitPosition with the learned id")
Geo.mapInstanceOf[870] = nil
assert(near(nav:Distance(north), 100, 0.1), "UnitPosition with the player's map's id")
-- No position at all: the arrow says so, not "another continent".
env.UnitPosition = nil
tick()
assert(arrow.state.mode == "far" and arrow.state.hint == "Your position is not known here", "position unknown")
env.C_Map.GetPlayerMapPosition = realPosition
local durotar = TomTom:AddWaypoint(1411, 0.5, 0.5, { title = "Durotar" })
tick()
assert(arrow.state.hint == "On another continent; no straight line to point", "another continent")
TomTom:RemoveWaypoint(durotar)
nav:SetArrow(north)
-- Route steps in world coordinates use UnitPosition's ids too.
Geo.mapInstanceOf[870] = 0
local stepMap, stepX, stepY = Route.Location({ mapId = 870, isUI = false, pos = { x = -100, y = 0 } })
assert(stepMap == 1429 and near(stepX, 0.5) and near(stepY, 0.55), "a world step on the map")
Geo.mapInstanceOf[870] = nil
-- A copy saved before a reload removes it, as with TomTom (Questie's toggle).
assert(TomTom:RemoveWaypoint({ 1429, 0.5, 0.45, title = "North" }) and not nav:IsValid(north), "removed by key")

-- /way, /cway and /wayback --------------------------------------------------------------------------

local mapID, wx, wy, title = Commands.Parse("45.5 30")
assert(mapID == 1429 and near(wx, 0.455) and near(wy, 0.3) and title == nil, "x y on this map")
mapID, wx, wy, title = Commands.Parse("Stormwind City 50 60 The Bank")
assert(mapID == 1453 and near(wx, 0.5) and title == "The Bank", "a zone by name, with a title")
mapID = Commands.Parse("storm 10 10")
assert(mapID == 1453, "the start of a name")
mapID, wx, wy, title = Commands.Parse("#1411 10,5 20,5 Orc")
assert(mapID == 1411 and near(wx, 0.105) and near(wy, 0.205) and title == "Orc", "#mapID and decimal commas")
mapID, wx, wy = Commands.Parse("12.3, 45.6")
assert(near(wx, 0.123) and near(wy, 0.456), "comma between numbers")
mapID, wx = Commands.Parse("12.3,45.6")
assert(near(wx, 0.123), "comma without a space")
local failed, problem = Commands.Parse("Nowhere 10 10")
assert(not failed and problem:find("No zone", 1, true), "unknown zones")
failed, problem = Commands.Parse("150 10")
assert(not failed and problem:find("0 to 100", 1, true), "range")
failed, problem = Commands.Parse("hello")
assert(not failed and problem:find("coordinates", 1, true), "no numbers")
state.output = {}
env.SlashCmdList.AUROUI_NAV_WAY("Stormwind City 50 60 The Bank")
local bank = nav.order[#nav.order]
assert(bank and bank[1] == 1453 and bank.title == "The Bank" and bank.from == "/way", "/way adds")
env.SlashCmdList.AUROUI_NAV_WAY("Ironforge 50 50")
state.output = {}
env.SlashCmdList.AUROUI_NAV_WAY("list")
assert(hasOutput("1. The Bank - Stormwind City 50.0, 60.0") and hasOutput("2. Waypoint - Ironforge"), "/way list")
env.SlashCmdList.AUROUI_NAV_WAY("reset Ironforge")
assert(#nav.order == 1, "/way reset zone")
env.SlashCmdList.AUROUI_NAV_WAYBACK("")
local back = nav.order[#nav.order]
assert(back.title == "Wayback" and back[2] == 0.5, "/wayback")
env.SlashCmdList.AUROUI_NAV_CWAY("")
assert(nav.arrow == back, "/cway")
state.output = {}
env.SlashCmdList.AUROUI_NAV_WAY("")
assert(hasOutput("/way [zone] x y [title]"), "usage")
env.SlashCmdList.AUROENGINE("nav reset all")
assert(#nav.order == 0, "/auro nav reset all")

-- Saving and restoring ----------------------------------------------------------------------------

TomTom:AddWaypoint(1429, 0.2, 0.2, { title = "Saved", silent = true })
TomTom:AddWaypoint(1429, 0.3, 0.3, { title = "Not saved", persistent = false, silent = true })
assert(#nav.saved.waypoints == 1 and nav.saved.waypoints[1].title == "Saved", "persistent waypoints saved")
nav.saved.waypoints[2] = "junk"
nav.order, nav.restored, nav.arrow = {}, false, nil
for key in pairs(nav.waypoints) do nav.waypoints[key] = nil end
state.output = {}
nav:Restore()
assert(#nav.order == 1 and nav.order[1].title == "Saved" and not hasOutput("waypoint added"), "restored quietly")
assert(nav.arrow == nav.order[1], "and pointed at")

-- Repair -------------------------------------------------------------------------------------------

local saved = { showArrow = "yes", arrivalDistance = 500, arrowScale = 1, arrowPosition = 4 }
local fixed = nav:Repair(saved)
local repaired = {}
for _, key in ipairs(fixed) do repaired[key] = true end
assert(repaired.showArrow and repaired.arrivalDistance and repaired.arrowPosition and not repaired.arrowScale
    and saved.showArrow == true and saved.arrivalDistance == 15
    and type(saved.arrowPosition) == "table", "repair")
assert(saved.arrowPosition.y == -4, "the arrow's place: the very top")
-- An arrow left at the old default moves up, clear of the zone text; a moved one stays.
local old = { arrowPosition = { point = "TOP", relPoint = "TOP", x = 0, y = -150 } }
nav:Repair(old)
assert(old.arrowPosition.y == -4, "the old default moves to the top")
local moved = { arrowPosition = { point = "TOP", relPoint = "TOP", x = 40, y = -150 } }
nav:Repair(moved)
assert(moved.arrowPosition.y == -150, "a moved arrow stays")

-- Sharing waypoints in TomTom's format ---------------------------------------------------------

local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local throttle = env.LibStub("AuroThrottle-1.0")
assert(state.prefixes.TOMTOM3, "TomTom's prefix is registered")
TomTom:ClearAllWaypoints()
at(0.5, 0.5)
local camp = TomTom:AddWaypoint(1429, 0.5, 0.4, { title = "Kobold Camp" })
assert(nav:ShareText(camp) == "1429:0.500000:0.400000:Kobold Camp", "TomTom's layout: " .. nav:ShareText(camp))
local pm, px, py, ptitle = nav:ParseShare(nav:ShareText(camp))
assert(pm == 1429 and near(px, 0.5, 1e-6) and near(py, 0.4, 1e-6) and ptitle == "Kobold Camp", "reads back")
assert(nav:ParseShare("1429:0.5:0.4:") and select(4, nav:ParseShare("1429:0.5:0.4:")) == nil, "no title")
assert(select(4, nav:ParseShare("1429:0.5:0.4:Inn: upstairs")) == "Inn: upstairs", "a colon in the title")
assert(not nav:ParseShare("1429:2:0.4:x") and not nav:ParseShare("hello") and not nav:ParseShare(nil), "nonsense")
local long = TomTom:AddWaypoint(1429, 0.1, 0.9, { title = string.rep("\195\169", 200), crazy = false })
local longText = nav:ShareText(long)
assert(#longText <= 255 and not longText:find("[\192-\255]$"), "kept to one message, whole characters")
state.group, state.guild = nil, false
assert(#nav:ShareChannels() == 0, "alone: nowhere to send")
state.group, state.guild = "party", true
local channels = nav:ShareChannels()
assert(channels[1][1] == "PARTY" and channels[2][1] == "GUILD", "party and guild")
state.group = "raid"
assert(nav:ShareChannels()[1][1] == "RAID", "a raid")
state.sent = {}
assert(nav:SendWaypoint(camp, "RAID"), "queued")
throttle:_Tick()
assert(#state.sent == 1 and state.sent[1].prefix == "TOMTOM3" and state.sent[1].channel == "RAID"
    and state.sent[1].text == "1429:0.500000:0.400000:Kobold Camp", "sent as TomTom sends")
assert(TomTom:SendWaypoint(camp, "BATTLEGROUND"), "TomTom's call")
throttle:_Tick()
assert(state.sent[2] and state.sent[2].channel == "INSTANCE_CHAT", "the instance group")
assert(not nav:SendWaypoint(camp, "SAY") and not nav:SendWaypoint({}, "PARTY"), "only group channels and real waypoints")
-- Receiving: a TomTom user's message, with and without a title.
state.output = {}
fire("CHAT_MSG_ADDON", "TOMTOM3", "1411:0.250000:0.750000:", "PARTY", "Friend-Realm")
local got = TomTom:GetClosestWaypoint() and nil
for _, uid in ipairs(nav.order) do if uid[1] == 1411 then got = uid end end
assert(got and near(got[2], 0.25, 1e-6) and got.title == "Waypoint from Friend" and got.from == "Friend",
    "a shared waypoint, named for its sender")
assert(hasOutput("Friend sent a waypoint"), "said in chat")
assert(nav.arrow == got, "it takes the arrow, as any new waypoint")
local count = #nav.order
fire("CHAT_MSG_ADDON", "TOMTOM3", "1411:0.250000:0.750000:", "PARTY", "Friend-Realm")
assert(#nav.order == count, "the same one twice is one")
fire("CHAT_MSG_ADDON", "TOMTOM3", "1429:0.1:0.1:Mine", "PARTY", "Tester")
fire("CHAT_MSG_ADDON", "TOMTOM3", "1429:0.1:0.1:Say", "SAY", "Friend")
fire("CHAT_MSG_ADDON", "OTHER", "1429:0.1:0.1:Other", "PARTY", "Friend")
fire("CHAT_MSG_ADDON", "TOMTOM3", "garbage", "PARTY", "Friend")
assert(#nav.order == count, "not our own, not other channels or prefixes, not nonsense")
nav.db.shareReceive = false
fire("CHAT_MSG_ADDON", "TOMTOM3", "1429:0.2:0.2:Off", "GUILD", "Friend")
assert(#nav.order == count, "turned off: none accepted")
nav.db.shareReceive = true
fire("CHAT_MSG_ADDON", "TOMTOM3", "1429:0.2:0.2:Inn: upstairs", "GUILD", "Friend")
assert(#nav.order == count + 1 and nav.order[#nav.order].title == "Inn: upstairs", "guild, with a title")
state.group, state.guild = nil, false

-- The corpse arrow ------------------------------------------------------------------------------

TomTom:ClearAllWaypoints()
local before = TomTom:AddWaypoint(1429, 0.6, 0.6, { title = "Before" })
assert(nav.arrow == before, "an arrow before dying")
fire("PLAYER_DEAD")
assert(nav.corpse == nil, "dead but not released: nothing yet")
state.ghost, state.corpse = true, { 1411, 0.4, 0.4 }
fire("PLAYER_ALIVE")
assert(nav.corpse == nil and nav.arrow == before, "the corpse is on another map: nothing yet")
state.corpse = { 1429, 0.5, 0.45 }
tick()
assert(nav.corpse == nil, "tried again only after a while")
tick(2)
local corpse = nav.corpse
assert(corpse and corpse[1] == 1429 and corpse.title == "Your corpse" and not corpse.persistent and nav.arrow == corpse,
    "a ghost: the arrow points to the corpse")
at(0.5, 0.4505)
tick()
tick()
assert(TomTom:IsValidWaypoint(corpse), "walking onto it does not remove it")
state.ghost = false
fire("PLAYER_UNGHOST")
assert(nav.corpse == nil and not TomTom:IsValidWaypoint(corpse) and nav.arrow == before, "alive: gone, the arrow is back")
-- Removed by hand, it stays removed; turned off, there is none.
state.ghost = true
fire("PLAYER_ALIVE")
assert(nav.corpse and TomTom:IsValidWaypoint(nav.corpse), "again")
TomTom:RemoveWaypoint(nav.corpse)
tick(3)
assert(nav.corpse and not TomTom:IsValidWaypoint(nav.corpse), "removed by hand: not put back")
state.ghost = false
fire("PLAYER_UNGHOST")
nav.db.corpseArrow = false
state.ghost = true
fire("PLAYER_ALIVE")
assert(nav.corpse == nil, "the setting turns it off")
state.ghost, state.corpse = false, nil
nav.db.corpseArrow = true
at(0.5, 0.5)

-- The quest arrow -------------------------------------------------------------------------------

-- Blizzard's quest tracker: the focused (super-tracked) quest, the tracked
-- quests, their markers on a map and the next step on the way.
local quests = { watched = {}, onMap = {}, nextFor = {}, nextText = {}, titles = {} }
env.C_SuperTrack = { GetSuperTrackedQuestID = function() return quests.focus or 0 end }
env.C_QuestLog = {
    GetNumQuestWatches = function() return #quests.watched end,
    GetQuestIDForQuestWatchIndex = function(i) return quests.watched[i] end,
    GetTitleForQuestID = function(questID) return quests.titles[questID] end,
    GetQuestsOnMap = function(mapID)
        local list = {}
        for questID, p in pairs(quests.onMap) do
            if p[1] == mapID then list[#list + 1] = { questID = questID, x = p[2], y = p[3] } end
        end
        return list
    end,
    GetNextWaypointForMap = function(questID, mapID)
        local p = quests.nextFor[questID]
        if p and p[1] == mapID then return p[2], p[3] end
    end,
    GetNextWaypointText = function(questID) return quests.nextText[questID] end,
    GetNextWaypoint = function() return nil end,
}
quests.titles = { [101] = "Kobold Camp", [102] = "Bandits", [103] = "Far Away" }
TomTom:ClearAllWaypoints()
at(0.5, 0.5)
quests.watched = { 101, 102 }
quests.onMap = { [101] = { 1429, 0.5, 0.2 }, [102] = { 1429, 0.5, 0.45 } }
fire("QUEST_WATCH_LIST_CHANGED")
tick()
local quest = nav.quest
assert(quest and quest.title == "Bandits" and quest.from == "Quest tracking" and near(quest[3], 0.45, 1e-6)
    and nav.arrow == quest, "nothing focused: the closest tracked quest takes the free arrow")
assert(not quest.persistent and not quest.world and not quest.minimap, "not saved; Blizzard draws its own markers")
quests.focus = 101
fire("SUPER_TRACKING_CHANGED")
tick()
assert(nav.quest.title == "Kobold Camp" and nav.arrow == nav.quest and #nav.order == 1, "the focused quest")
local mine = TomTom:AddWaypoint(1429, 0.7, 0.7, { title = "Mine" })
assert(nav.arrow == mine, "a waypoint of your own takes the arrow")
quests.onMap[101] = { 1429, 0.52, 0.2 }
fire("QUEST_POI_UPDATE")
tick()
assert(near(nav.quest[2], 0.52, 1e-6) and nav.arrow == mine and #nav.order == 2, "the marker moves; yours keeps it")
quests.focus = 102
fire("SUPER_TRACKING_CHANGED")
tick()
assert(nav.quest.title == "Bandits" and nav.arrow == nav.quest and #nav.order == 2, "focusing another quest takes it")
quests.onMap[102] = { 1429, 0.5, 0.46 }
tick(3)
assert(near(nav.quest[3], 0.46, 1e-6) and nav.arrow == nav.quest and #nav.order == 2, "moved: it keeps the arrow")
-- In another zone: Blizzard's next step on your map, with its words.
quests.watched, quests.focus = { 101, 102, 103 }, 103
quests.nextFor[103], quests.nextText[103] = { 1429, 0.9, 0.5 }, "Take the road east"
fire("SUPER_TRACKING_CHANGED")
tick()
assert(nav.quest.title == "Far Away" and near(nav.quest[2], 0.9, 1e-6) and nav.arrow == nav.quest
    and nav.quest.arrowTitle == "Far Away: Take the road east", "a step on the way")
-- Walking onto it does not remove it; removed by hand, it stays removed.
at(0.9, 0.5)
tick()
tick()
assert(TomTom:IsValidWaypoint(nav.quest), "arriving keeps it")
TomTom:RemoveWaypoint(nav.quest)
tick(3)
assert(nav.quest == nil and nav.questDismissed == 103, "removed by hand: not put back")
quests.focus = 101
fire("SUPER_TRACKING_CHANGED")
tick()
assert(nav.quest and nav.quest.title == "Kobold Camp", "another quest brings it back")
-- A ghost: the corpse keeps the arrow.
TomTom:RemoveWaypoint(mine)
nav:SetArrow(nil)
state.ghost, state.corpse = true, { 1429, 0.3, 0.3 }
fire("PLAYER_ALIVE")
quests.focus = 102
fire("SUPER_TRACKING_CHANGED")
tick()
assert(nav.corpse and nav.arrow == nav.corpse and nav.quest.title == "Bandits", "the corpse keeps the arrow")
state.ghost, state.corpse = false, nil
fire("PLAYER_UNGHOST")
-- Off, or nothing tracked: no quest waypoint.
nav.db.questArrow = false
tick()
assert(nav.quest == nil and #nav.order == 0, "the setting turns it off")
nav.db.questArrow = true
quests.watched, quests.focus = {}, nil
fire("QUEST_WATCH_LIST_CHANGED")
tick()
assert(nav.quest == nil, "nothing tracked: nothing")
env.C_SuperTrack, env.C_QuestLog = nil, nil
at(0.5, 0.5)

-- Following a group member ----------------------------------------------------------------------

-- Two party members: their GUIDs, names and map positions (nil: hidden).
local members = {
    party1 = { guid = "Player-1-A", name = "Alys-Realm", at = { 1429, 0.5, 0.4 } },
    party2 = { guid = "Player-1-B", name = "Bram", at = nil },
}
local realBest, realPosition, realUnitName = env.C_Map.GetBestMapForUnit, env.C_Map.GetPlayerMapPosition, env.UnitName
env.UnitExists = function(unit) return members[unit] ~= nil or unit == "player" or (unit == "target" and state.target ~= nil) end
env.UnitIsUnit = function(a, b) return a == b end
env.UnitGUID = function(unit)
    if unit == "target" then unit = state.target end
    return members[unit] and members[unit].guid or (unit == "player" and "Player-1-ME") or nil
end
env.UnitName = function(unit)
    if unit == "target" then unit = state.target end
    return members[unit] and members[unit].name or "Tester"
end
env.C_Map.GetBestMapForUnit = function(unit)
    if unit == "player" then return realBest(unit) end
    local p = members[unit] and members[unit].at
    return p and p[1] or nil
end
env.C_Map.GetPlayerMapPosition = function(mapID, unit)
    if not unit or unit == "player" then return realPosition(mapID) end
    local p = members[unit] and members[unit].at
    if p and p[1] == mapID then return vector(p[2], p[3]) end
end
TomTom:ClearAllWaypoints()
at(0.5, 0.5)
local mine = TomTom:AddWaypoint(1429, 0.7, 0.7, { title = "Mine" })
state.output = {}
env.SlashCmdList.AUROENGINE("nav alys")
assert(hasOutput("use /auro nav"), "alone: no one to follow")
state.group = "party"
assert(state.menus.MENU_UNIT_PARTY and state.menus.MENU_UNIT_RAID_PLAYER, "Navigate to in the party and raid menus")
local function menuFor(unit, name)
    local entries = {}
    local root = { CreateDivider = function() end,
        CreateButton = function(_, text, fn) entries[#entries + 1] = { text = text, fn = fn } end }
    state.menus.MENU_UNIT_PARTY(nil, root, { unit = unit, name = name })
    return entries
end
assert(#menuFor("player") == 0 and #menuFor("target") == 0, "not for you, nor for someone outside the group")
local entries = menuFor("party1")
assert(#entries == 1 and entries[1].text == "Navigate to", "a group member: Navigate to")
entries[1].fn()
local follow = nav.follow
assert(follow and follow.name == "Alys" and follow.uid and nav.arrow == follow.uid, "the arrow follows them")
assert(follow.uid.title == "Alys" and not follow.uid.persistent and not follow.uid.world and not follow.uid.minimap,
    "named after them, not saved, no pins (the map shows group members)")
state.facing = 0
local s1 = nav:ArrowState(state.now)
assert(s1.mode == "point" and s1.distance == "200 yd" and s1.title == "Alys", "pointing at them")
assert(menuFor("party1")[1].text == "Stop navigating", "the menu offers to stop")
members.party1.at = { 1429, 0.5, 0.45 }
tick()
assert(near(follow.uid[3], 0.45, 1e-6) and nav.arrow == follow.uid and #nav.order == 2
    and TomTom:IsValidWaypoint(follow.uid), "they move: the waypoint moves with them, keeping the arrow")
assert(nav:ArrowState(state.now).distance == "100 yd", "the distance follows")
at(0.5, 0.45)
tick()
tick()
assert(TomTom:IsValidWaypoint(follow.uid), "reaching them keeps it")
at(0.5, 0.5)
-- Hidden (a dungeon): it stays where they were last seen, and says so.
members.party1.at = nil
tick()
assert(nav.follow and near(follow.uid[3], 0.45, 1e-6) and nav:ArrowState(state.now).title == "Alys (last seen here)",
    "hidden: last seen")
members.party1.at = { 1429, 0.5, 0.42 }
tick()
assert(near(follow.uid[3], 0.42, 1e-6) and nav:ArrowState(state.now).title == "Alys", "seen again")
-- Leaving the group stops it, and the arrow goes back.
local followed = follow.uid
members.party1 = nil
fire("GROUP_ROSTER_UPDATE")
assert(nav.follow == nil and not TomTom:IsValidWaypoint(followed) and nav.arrow == mine, "left: stopped, arrow back")
assert(hasOutput("left your group"), "and it says so")
members.party1 = { guid = "Player-1-A", name = "Alys-Realm", at = { 1429, 0.5, 0.4 } }
-- /auro nav <name>, hidden at first: it starts once they show.
state.output = {}
env.SlashCmdList.AUROENGINE("nav br")
assert(nav.follow and nav.follow.name == "Bram" and nav.follow.uid == nil and hasOutput("once the game shows"),
    "by the start of a name; hidden: waits")
members.party2.at = { 1429, 0.6, 0.5 }
tick()
assert(nav.follow.uid and nav.arrow == nav.follow.uid and near(nav.follow.uid[2], 0.6, 1e-6), "shows: it points")
env.SlashCmdList.AUROENGINE("nav stop")
assert(nav.follow == nil and nav.arrow == mine and #nav.order == 1, "/auro nav stop")
state.output = {}
env.SlashCmdList.AUROENGINE("nav zed")
assert(nav.follow == nil and hasOutput("no one in your group"), "an unknown name says so")
-- The key binding: your target; again, stop.
state.target = nil
state.output = {}
env.AuroNavigation_FollowTarget()
assert(nav.follow == nil and hasOutput("target a member of your group"), "no target")
state.target = "party1"
env.AuroNavigation_FollowTarget()
assert(nav.follow and nav.follow.name == "Alys" and nav.arrow == nav.follow.uid, "the binding follows your target")
env.AuroNavigation_FollowTarget()
assert(nav.follow == nil and nav.arrow == mine, "pressed again: stops")
-- Removed by hand: following ends.
env.SlashCmdList.AUROENGINE("nav target")
TomTom:RemoveWaypoint(nav.follow.uid)
tick()
assert(nav.follow == nil, "removed by hand: stopped")
-- The setting hides the menu entry; turning off stops following.
nav.db.followMenu = false
assert(#menuFor("party1") == 0, "the setting hides Navigate to")
nav.db.followMenu = true
assert(env.BINDING_NAME_AURONAVIGATION_FOLLOW_TARGET and env.BINDING_HEADER_AURONAVIGATION, "binding names")
env.C_Map.GetBestMapForUnit, env.C_Map.GetPlayerMapPosition, env.UnitName = realBest, realPosition, realUnitName
env.UnitGUID, env.UnitExists, env.UnitIsUnit = nil, nil, nil
state.group, state.target = nil, nil
TomTom:ClearAllWaypoints()

-- Ctrl+right-click on the world map -------------------------------------------------------------

assert(type(state.mapClick) == "function", "a click handler on the world map")
TomTom:ClearAllWaypoints()
local mapCanvas = { GetMapID = function() return 1453 end }
assert(not state.mapClick(mapCanvas, "RightButton", 0.2, 0.3), "without Ctrl: the map zooms out as usual")
state.ctrl = true
assert(not state.mapClick(mapCanvas, "LeftButton", 0.2, 0.3), "Ctrl+left-click is left alone")
assert(state.mapClick(mapCanvas, "RightButton", 0.2, 0.3) == true, "Ctrl+right-click is taken")
local dropped = nav.order[1]
assert(dropped and dropped[1] == 1453 and near(dropped[2], 0.2) and near(dropped[3], 0.3), "a waypoint at the cursor")
assert(not state.mapClick(mapCanvas, "RightButton", 1.2, 0.3), "off the map: nothing")
nav.db.worldClick = false
assert(not state.mapClick(mapCanvas, "RightButton", 0.4, 0.4), "the setting turns it off")
nav.db.worldClick = true
env.OpenMapAPI = { IsStitched = function() return true end, WorldFromMap = print, MapFromWorld = print }
assert(not state.mapClick(mapCanvas, "RightButton", 0.4, 0.4), "OpenMap's stitched map keeps its own clicks")
env.OpenMapAPI = nil
state.ctrl = false

-- AddZWaypoint ---------------------------------------------------------------------------------

TomTom:ClearAllWaypoints()
local byName = TomTom:AddZWaypoint(nil, "Durotar", 45, 30, "By name")
assert(byName and byName[1] == 1411 and near(byName[2], 0.45) and byName.title == "By name", "by zone name")
local byIndex = TomTom:AddZWaypoint(2, 3, 10, 20, "By index", false, true, true, nil, true, false)
assert(byIndex and byIndex[1] == 1453 and not byIndex.persistent and not byIndex.crazy,
    "by continent and zone index (Stormwind is the third zone, by name)")
local byID = TomTom:AddZWaypoint(nil, 1429, 50, 50)
assert(byID and byID[1] == 1429, "by map ID")
assert(not TomTom:AddZWaypoint(nil, "Nowhere", 1, 1) and not TomTom:AddZWaypoint(2, 99, 1, 1), "unknown zones")
nav:SyncProfile()
assert(TomTom.db.profile.general.corpse_arrow == true and TomTom.db.profile.worldmap.clickcreate == true
    and TomTom.db.profile.comm.enable == true, "TomTom's profile names follow the settings")

-- Broker feeds -------------------------------------------------------------------------------------

TomTom:ClearAllWaypoints()
local broker = env.LibStub("LibDataBroker-1.1")
local coordsFeed, arrowFeed = broker:GetDataObjectByName("TomTom_Coords"), broker:GetDataObjectByName("TomTom_CrazyArrow")
assert(coordsFeed and arrowFeed and coordsFeed.type == "data source", "TomTom's two feeds")
at(0.5, 0.5)
tick()
assert(coordsFeed.text == "50.0, 50.0", "coordinates: " .. tostring(coordsFeed.text))
assert(arrowFeed.text == "", "no waypoint: no text")
TomTom:AddWaypoint(1429, 0.5, 0.4, { title = "North" })
state.facing = 0
tick()
assert(arrowFeed.text == "200 yd" and arrowFeed.icon:find("ArrowSheet", 1, true), "the distance and the arrow")
assert(arrowFeed.iconCoords[1] == 0 and arrowFeed.iconCoords[3] == 0, "pointing ahead: the first cell")
state.facing = math.pi / 2
tick()
local cell, index = nav.ArrowCell(3 * math.pi / 2)
assert(index == 48 and arrowFeed.iconCoords[3] == cell[3] and cell[3] == 6 / 8, "facing west: turned right")
assert(select(2, nav.ArrowCell(math.pi / 2)) == 16 and select(2, nav.ArrowCell(2 * math.pi - 0.01)) == 0, "cells")
state.facing = 0
local tipLines = {}
local fakeTip = { AddLine = function(_, text) tipLines[#tipLines + 1] = text end }
arrowFeed.OnTooltipShow(fakeTip)
assert(tipLines[1] == "North" and tipLines[2] == "200 yd", "the feed's tooltip")
TomTom:ClearAllWaypoints()
tick()
assert(arrowFeed.text == "" and arrowFeed.icon:find("Dot", 1, true), "cleared")

-- A click opens the settings, never Blizzard's world map.
local opened, openOptions, mapCalls = 0, engine.ToggleOptions, 0
engine.ToggleOptions = function() opened = opened + 1 end
env.ToggleWorldMap = function() mapCalls = mapCalls + 1 end
coordsFeed.OnClick(nil, "LeftButton")
coordsFeed.OnClick(nil, "RightButton")
assert(opened == 2 and mapCalls == 0, "the coordinates feed opens the settings")
engine.ToggleOptions, env.ToggleWorldMap = openOptions, nil

-- Battlegrounds: the arrow hides, taken over or not, and keeps its waypoint -------------------------

local kept = TomTom:AddWaypoint(1429, 0.5, 0.4, { title = "Kept" })
tick()
assert(arrow:IsShown(), "shown in the open world")
env.IsInInstance = function() return true, "pvp" end
tick()
assert(not arrow:IsShown() and nav.arrow == kept, "hidden in a battleground, its waypoint kept")
nav:Changed()
assert(not arrow:IsShown(), "a waypoint change does not bring it back")
local taken = 0
TomTom:HijackCrazyArrow(function() taken = taken + 1 end)
tick()
assert(not arrow:IsShown() and taken == 0, "hidden while another addon has it")
TomTom:ReleaseCrazyArrow()
assert(not arrow:IsShown(), "released: still hidden")
local followed, whyNot = nav:FollowUnit("party1")
assert(not followed and whyNot:find("battlegrounds", 1, true), "following says why it can't")
env.IsInInstance = function() return true, "party" end
tick()
assert(arrow:IsShown(), "a dungeon keeps the arrow")
env.IsInInstance = function() return false, "none" end
tick()
assert(arrow:IsShown() and nav.arrow == kept, "back on the same waypoint after leaving")
TomTom:ClearAllWaypoints()
tick()

-- Turning it off ------------------------------------------------------------------------------------

env.SlashCmdList.AUROENGINE("nav disable")
assert(not nav.active and env.TomTom == nil and not arrow:IsShown(), "off: the TomTom name is free and the arrow goes")
assert(coordsFeed.text == "" and arrowFeed.text == "", "the feeds go blank")
state.ctrl = true
assert(not state.mapClick(mapCanvas, "RightButton", 0.4, 0.4), "no map clicks while off")
state.ctrl = false
state.output = {}
env.SlashCmdList.AUROUI_NAV_WAY("10 10")
assert(hasOutput("turn AuroNavigation on first"), "/way waits for it")
tick()
assert(not nav.miniLayer:IsShown(), "no pins while off")
env.SlashCmdList.AUROENGINE("nav enable")
assert(nav.active and env.TomTom == TomTom, "on again")
-- Someone else's TomTom is left alone.
env.SlashCmdList.AUROENGINE("nav disable")
local other = {}
env.TomTom = other
env.SlashCmdList.AUROENGINE("nav enable")
assert(env.TomTom == other and not nav.ownsTomTom, "another TomTom keeps the name")
env.SlashCmdList.AUROENGINE("nav disable")
assert(env.TomTom == other, "and keeps it when off")
assert(#state.errors == 0, "no errors: " .. tostring(state.errors[1]))

print("AuroNavigation: TomTom calls, arrow, routes, pins and lines, geometry, /way, saving, repair, sharing, "
    .. "the corpse arrow, the quest arrow, following, map clicks, AddZWaypoint, broker feeds and turning off passed")

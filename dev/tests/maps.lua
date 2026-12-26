-- M9: AuroMaps on Forever's minimap, as Blizzard builds it (Gethe/wow-ui-source,
-- branch forever). The square mask kept after "Rotate minimap" resets it,
-- quest rings, GetMinimapShape, compass art, size, the cluster placed by the
-- visible map, clamping, Edit Mode, minimapLeft, faded and parked parts, the
-- tracking and calendar shortcuts and clicks, mail, the clock, the addon
-- compartment, the drawer (collect, flatten, yield, live restore), the header
-- strip, buttons on mouseover, repair,
-- profiles, and everything given back when AuroMaps turns off.
--
-- Every Blizzard frame and every other addon's button is guarded: a field
-- AuroMaps writes onto one fails the test.
-- Usage: lua dev/tests/maps.lua
local client = dofile("dev/tests/support/client.lua")
local unpack = table.unpack or unpack

local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.IsLoggedIn = function() return false end
env.GetUnitName = function() return "Test Character" end
local state = { combat = false, errors = {}, output = {}, writes = {}, timers = {}, menus = {}, calendar = 0,
    worldMap = 0, loaded = {}, refreshed = {}, radius = 0, cvars = { rotateMinimap = false } }
env.print = function(message) state.output[#state.output + 1] = message end
env.InCombatLockdown = function() return state.combat end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.GetTime = function() return 0 end
-- Timers run when the test says so; cancelled ones never.
local function timer(fn)
    local t = { fn = fn }
    function t:Cancel() self.cancelled = true end
    state.timers[#state.timers + 1] = t
    return t
end
env.C_Timer = {
    After = function(_, fn) timer(fn) end,
    NewTimer = function(_, fn) return timer(fn) end,
    NewTicker = function(_, fn) return timer(fn) end,
}
local function runTimers()
    for _ = 1, 10 do
        local due = state.timers
        if #due == 0 then return end
        state.timers = {}
        for _, t in ipairs(due) do
            if not t.cancelled then t.fn() end
        end
    end
end
env.hooksecurefunc = function(object, method, hook)
    if type(object) == "string" then object, method, hook = env, object, method end
    local original = object[method]
    rawset(object, method, function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end)
end
state.quests, state.inside = {}, {}
env.C_QuestLog = {
    GetNumQuestLogEntries = function() return #state.quests end,
    GetInfo = function(index) return state.quests[index] end,
}
env.C_Minimap = { IsInsideQuestBlob = function(id) return state.inside[id] == true end }
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitName = function(unit) return unit == "party1" and "Pal" or "Me" end
env.UnitIsUnit = function(a, b) return a == b end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
env.C_AddOns = { IsAddOnLoaded = function(name) return state.loaded[name] == true end }
env.GetCVarBool = function(name) return state.cvars[name] end
env.SetCVar = function(name, value) state.cvars[name] = value == "1" end
env.GetMinimapZoneText = function() return "Goldshire" end
env.GetZoneText = function() return "Elwynn Forest" end
env.GetSubZoneText = function() return "Goldshire" end
env.C_PvP = { GetZonePVPInfo = function() return state.pvp end }
env.GetInstanceInfo = function()
    if not state.instance then return "Elwynn Forest", "none", 0, "", 0, 0, false, 0, 0 end
    return "Deadmines", "party", 2, "Heroic", 5, 0, false, 36, 5
end
env.GetDifficultyInfo = function() return "Heroic", "party", true, false, true, false end
env.C_Map = {
    GetBestMapForUnit = function() return state.mapID end,
    GetPlayerMapPosition = function() return { GetXY = function() return 0.4531, 0.6208 end } end,
}
env.ToggleCalendar = function() error("AuroMaps called ToggleCalendar itself") end
env.ToggleWorldMap = function() error("AuroMaps called ToggleWorldMap itself") end
env.MenuUtil = { CreateContextMenu = function(owner, generator)
    local root = {}
    generator(owner, root)
    state.menus[#state.menus + 1] = { owner = owner, root = root }
end }

local created = client.install(env)
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.GetAlpha = function(self) return self.alpha or 1 end
client.methods.EnableMouse = function(self, on) self.mouse = on and true or false end
client.methods.IsMouseEnabled = function(self) return self.mouse ~= false end
client.methods.SetWordWrap = function() end
client.methods.SetFrameStrata = function(self, strata) if not self.fixedStrata then self.strata = strata end end
client.methods.GetFrameStrata = function(self) return self.strata or "MEDIUM" end
client.methods.SetFixedFrameStrata = function(self, fixed) self.fixedStrata = fixed end
client.methods.IsFrameStrataFixed = function(self) return self.fixedStrata == true end
client.methods.SetFixedFrameLevel = function(self, fixed) self.fixedLevel = fixed end
client.methods.IsFrameLevelFixed = function(self) return self.fixedLevel == true end
client.methods.RegisterForDrag = function(self, ...) self.drag = select("#", ...) > 0 and { ... } or nil end
client.methods.GetRect = function(self) if self.rect then return unpack(self.rect) end end
client.methods.GetLeft = function(self) return self.rect and self.rect[1] or 100 end
-- Frame levels follow the real rule loosely: fixed levels ignore SetFrameLevel.
client.methods.SetFrameLevel = function(self, level) if not self.fixedLevel then self.level = level end end
-- Children, for Minimap:GetChildren().
local children = {}
local setParent = client.methods.SetParent
client.methods.SetParent = function(self, parent)
    setParent(self, parent)
    for _, list in pairs(children) do
        for i = #list, 1, -1 do if list[i] == self then table.remove(list, i) end end
    end
    if parent then
        children[parent] = children[parent] or {}
        table.insert(children[parent], self)
    end
end
client.methods.GetChildren = function(self) return unpack(children[self] or {}) end

-- Fields the mock widget keeps; anything else written is AuroMaps writing
-- onto a frame it does not own.
local mockFields = { rotation = true, thickness = true, startPoint = true, endPoint = true, parent = true, hidden = true, points = true, point = true, events = true, scripts = true,
    width = true, height = true, scale = true, alpha = true, level = true, text = true, mouse = true,
    mask = true, zoom = true, clamped = true, strata = true, fixedStrata = true, fixedLevel = true, drag = true,
    texture = true, allPoints = true, blobs = true, rect = true, font = true, textColor = true }
local function guarded(name, parent, kind, path)
    local frame = client.widget(kind or "Frame", name, parent)
    local base = getmetatable(frame)
    setmetatable(frame, { __index = base.__index, __newindex = function(t, key, value)
        if not mockFields[key] then state.writes[#state.writes + 1] = (name or path or "?") .. "." .. tostring(key) end
        rawset(t, key, value)
    end })
    if parent then
        children[parent] = children[parent] or {}
        table.insert(children[parent], frame)
    end
    if name then env[name] = frame end
    return frame
end
local function noWrites(where)
    assert(#state.writes == 0, where .. ": AuroMaps wrote to a frame it does not own: "
        .. table.concat(state.writes, ", "))
end

-- Forever's minimap ------------------------------------------------------------------------------

local UIParent = env.UIParent
local cluster = guarded("MinimapCluster", UIParent)
cluster:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)
cluster.rect = { 1690, 800, 230, 280 }
rawset(cluster, "SetPointBase", function(self, ...) client.methods.SetPoint(self, ...) end)
rawset(cluster, "ClearAllPointsBase", function(self) client.methods.ClearAllPoints(self) end)
rawset(cluster, "IsClampedToScreen", function(self) return self.clamped ~= false end)
rawset(cluster, "SetClampedToScreen", function(self, value) self.clamped = value end)
local container = guarded(nil, cluster, "Frame", "MinimapContainer")
rawset(cluster, "MinimapContainer", container)
local Minimap = guarded("Minimap", container)
Minimap.width, Minimap.height = 198, 198
Minimap.rect = { 1706, 830, 198, 198 }
Minimap.mask = "ui-hud-minimap-frame-generic-mask"
Minimap.zoom = 0
local apiFile = assert(io.open("dev/client-api.txt", "rb"))
local clientAPI = apiFile:read("*a")
apiFile:close()
Minimap.blobs = { QuestBlobRingScalar = 1, QuestBlobRingAlpha = 0.6, TaskBlobRingScalar = 1, ArchBlobRingScalar = 1,
    QuestBlobInsideAlpha = 0.3, QuestBlobOutsideAlpha = 0.6 }
rawset(Minimap, "SetMaskTexture", function(self, texture) self.mask = texture end)
rawset(Minimap, "GetZoom", function(self) return self.zoom end)
rawset(Minimap, "SetZoom", function(self, zoom) self.zoom = zoom end)
for _, name in ipairs({ "ArchBlobRingScalar", "ArchBlobRingAlpha", "QuestBlobRingScalar", "QuestBlobRingAlpha",
    "TaskBlobRingScalar", "TaskBlobRingAlpha", "QuestBlobInsideAlpha", "QuestBlobOutsideAlpha",
    "TaskBlobInsideAlpha", "TaskBlobOutsideAlpha" }) do
    -- Forever can set these but not read them back.
    assert(clientAPI:find("%f[%w]Set" .. name .. "%f[%W]"), "Set" .. name .. " is not on Forever")
    assert(not clientAPI:find("%f[%w]Get" .. name .. "%f[%W]"), "Get" .. name .. " is on Forever: let AuroMaps read it")
    rawset(Minimap, "Get" .. name, function() error("Get" .. name .. " is not on Forever") end)
    rawset(Minimap, "Set" .. name, function(self, value) self.blobs[name] = value end)
end
for _, key in ipairs({ "ZoomIn", "ZoomOut", "ZoomHitArea" }) do
    rawset(Minimap, key, guarded(nil, Minimap, "Button", "Minimap." .. key))
end
local compass = guarded("MinimapCompassTexture", cluster, "Texture")
local underlay = guarded("MinimapCompassTextureUnderlay", cluster, "Texture")
underlay.alpha = 0.5
local zone = guarded(nil, cluster, "Button", "ZoneTextButton")
rawset(cluster, "ZoneTextButton", zone)
local tracking = guarded(nil, cluster, "Frame", "Tracking")
rawset(cluster, "Tracking", tracking)
local trackingButton = guarded(nil, tracking, "DropdownButton", "Tracking.Button")
rawset(tracking, "Button", trackingButton)
rawset(trackingButton, "menuGenerator", function(dropdown, root) root.tracking, root.dropdown = true, dropdown end)
local indicator = guarded(nil, cluster, "Frame", "IndicatorFrame")
rawset(cluster, "IndicatorFrame", indicator)
local mail = guarded(nil, indicator, "Frame", "MailFrame")
rawset(indicator, "MailFrame", mail)
mail:SetPoint("LEFT", indicator, "LEFT", 0, 0)
rawset(indicator, "Layout", function() mail:SetPoint("LEFT", indicator, "LEFT", 0, 0) end)
-- The group finder eye: not the map's child, at Blizzard's 45.
local eye = guarded("QueueStatusButton", UIParent, "Button")
eye:SetSize(45, 45)
-- Edit Mode wraps its setters with bookkeeping that AuroMaps must not run.
local eyeWrapped = 0
for _, method in ipairs({ "SetPoint", "ClearAllPoints", "SetScale" }) do
    rawset(eye, method .. "Base", client.methods[method])
    rawset(eye, method, function(self, ...)
        eyeWrapped = eyeWrapped + 1
        self[method .. "Base"](self, ...)
    end)
end
eye:SetPoint("CENTER", Minimap, "BOTTOMLEFT", 30, 30)
local coords = guarded(nil, container, "Frame", "PlayerCoords")
rawset(container, "PlayerCoords", coords)
local diel = guarded(nil, container, "Frame", "DielFrame")
rawset(cluster, "DielFrame", diel)
local calendar = guarded("GameTimeFrame", cluster, "Button")
-- Only a secure click may run Blizzard's window code (AuroEngine/Opener.lua).
rawset(calendar, "Click", function() assert(state.secure); state.calendar = state.calendar + 1 end)
local clock = guarded("TimeManagerClockButton", cluster, "Button")
local compartment = guarded("AddonCompartmentFrame", cluster, "DropdownButton")
rawset(compartment, "registeredAddons", { {}, {} })
rawset(compartment, "menuGenerator", function(_, root) root.addons = true end)
rawset(compartment, "UpdateDisplay", function() end)
compartment.width, compartment.height, compartment.level = 20, 20, 3
compartment:SetPoint("TOPRIGHT", cluster, "TOPRIGHT", -10, -40)
-- Its round art and count text; textures AuroMaps draws join its regions.
local compartmentRegions = {}
local compartmentArt = guarded(nil, compartment, "Texture", "AddonCompartmentFrame.art")
compartmentRegions[1] = compartmentArt
rawset(compartment, "GetRegions", function() return unpack(compartmentRegions) end)
rawset(compartment, "CreateTexture", function(self)
    local texture = client.widget("Texture", nil, self)
    compartmentRegions[#compartmentRegions + 1] = texture
    return texture
end)
local compartmentText = guarded(nil, compartment, "FontString", "AddonCompartmentFrame.Text")
compartmentText:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
compartmentText:SetTextColor(1, 0.82, 0)
compartmentText:SetPoint("CENTER", compartment, "CENTER", 0, 1)
rawset(compartmentText, "GetTextColor", function(self) return unpack(self.textColor) end)
rawset(compartment, "Text", compartmentText)
-- "Rotate minimap" (a CVar callback) resets the mask and the compass.
rawset(cluster, "UpdateMinimapConfig", function()
    Minimap:SetMaskTexture("ui-hud-minimap-frame-generic-mask")
    compass:SetAlpha(1)
end)
rawset(cluster, "SetEditModeScale", function(_, scale) container:SetScale(scale) end)

-- LibDBIcon and other addons' buttons ------------------------------------------------------------

local libCallbacks = {}
local lib = {
    objects = {}, radius = 5,
    RegisterCallback = function(owner, event, fn) libCallbacks[event] = { owner = owner, fn = fn } end,
    SetButtonRadius = function(_, radius) state.radius = state.radius + 1; return radius end,
    IsRegistered = function(self, name) return self.objects[name] ~= nil end,
    Refresh = function(self, name)
        state.refreshed[#state.refreshed + 1] = name
        local button = self.objects[name]
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER", -80, 40)
    end,
}
-- The launcher is AuroEngine's own button (it may set fields on it); others are guarded.
local function iconButton(name, own)
    local button = own and client.widget("Button", "LibDBIcon10_" .. name, Minimap)
        or guarded("LibDBIcon10_" .. name, Minimap, "Button")
    if own then
        children[Minimap] = children[Minimap] or {}
        table.insert(children[Minimap], button)
        env[button.name] = button
    end
    button.width, button.height = 31, 31
    button:SetPoint("CENTER", Minimap, "CENTER", -80, 40)
    button.strata, button.level, button.fixedStrata, button.fixedLevel = "MEDIUM", 8, true, true
    button.drag = { "LeftButton" }
    rawset(button, "border", guarded(nil, button, "Texture", name .. ".border"))
    rawset(button, "background", guarded(nil, button, "Texture", name .. ".background"))
    local icon = guarded(nil, button, "Texture", name .. ".icon")
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    rawset(button, "icon", icon)
    local fade = guarded(nil, button, "AnimationGroup", name .. ".fadeOut")
    rawset(fade, "Play", function() button:SetAlpha(0.2) end)
    rawset(fade, "Stop", function() end)
    rawset(button, "fadeOut", fade)
    lib.objects[name] = button
    return button
end
lib.Register = function(_, name) iconButton(name, true) end
lib.GetMinimapButton = function(self, name) return self.objects[name] end
local bagButton = iconButton("Bags")
local otherButton = guarded("SomeAddonMinimapButton", Minimap, "Button")
otherButton.width, otherButton.height = 24, 24
otherButton:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -6, 6)
local pin = guarded("GatherMatePin1", Minimap, "Button")
pin.width, pin.height = 16, 16

local realLibStub = dofile("dev/tests/support/libs.lua")(env).LibStub
env.LibStub = setmetatable({}, { __call = function(_, name, silent)
    if name == "LibDBIcon-1.0" then return lib end
    return realLibStub(name, silent)
end, __index = realLibStub })

-- AuroEngine and AuroMaps ------------------------------------------------------------------------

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
local engine, maps = {}, {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    load("AuroEngine/" .. file .. ".lua", "AuroEngine", engine)
end
env.AuroEngine = env.AuroEngine or engine
for _, file in ipairs({ "Map", "Info", "Extras", "Compartment", "Buttons", "Header", "Core" }) do
    load("AuroMaps/" .. file .. ".lua", "AuroMaps", maps)
end
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
runTimers()
local Layout, Cleaner = engine.Layout, engine.Cleaner
local function fire(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function set(key, value)
    local ok, failure = engine:SetOption("AuroMaps", key, value)
    assert(ok, failure)
    runTimers()
end
local function near(a, b) return math.abs(a - b) < 0.01 end
local function faded(frame) return frame.alpha == 0 and frame.mouse == false and not frame.hidden end
local function parked(frame) return frame.parent == Cleaner.hiddenParent end
local function findCreated(test) return client.find(created, test) end
local function mailPoint() return mail.points[1] end

-- Off: Blizzard's minimap untouched --------------------------------------------------------------

assert(#state.errors == 0, state.errors[1])
assert(env.AuroMaps == maps and maps.db, "AuroMaps is set up")
assert(not engine:IsModuleEnabled("AuroMaps"), "off until turned on")
assert(Minimap.mask == "ui-hud-minimap-frame-generic-mask" and env.GetMinimapShape == nil)
assert(cluster.points[1][1] == "TOPRIGHT" and cluster.points[1][4] == 0)
noWrites("off")

-- On ----------------------------------------------------------------------------------------------

assert(engine:SetModuleEnabled("AuroMaps", true))
runTimers()
assert(#state.errors == 0, state.errors[1])
assert(maps.active)
local selfTest = dofile("dev/tests/support/selftest.lua")
assert(selfTest(engine, "AuroMaps"):find("^pass The minimap is %d+ by %d+%.$"), selfTest(engine, "AuroMaps"))
-- Square, and libraries are told.
assert(Minimap.mask == "Interface\\Buttons\\WHITE8X8", "square mask")
assert(env.GetMinimapShape() == "SQUARE")
assert(state.radius == 1, "LibDBIcon re-places its buttons for the new shape")
-- Round rings go; quest areas stay (their setting is on).
for _, kind in ipairs({ "Quest", "Task", "Arch" }) do
    assert(Minimap.blobs[kind .. "BlobRingScalar"] == 0 and Minimap.blobs[kind .. "BlobRingAlpha"] == 0,
        kind .. " ring hidden on a square map")
end
assert(Minimap.blobs.QuestBlobInsideAlpha == 0.3, "quest areas are shaded by default")
-- Blizzard sets a ring again: zero it, remember the new value.
Minimap:SetQuestBlobRingScalar(0.8)
assert(Minimap.blobs.QuestBlobRingScalar == 0 and maps.native.rings.QuestBlobRingScalar == 0.8)
-- The square ring shows while the player stands in a quest's area.
assert(not maps.questRing, "no ring outside quest areas")
state.quests = { { isHeader = true, questID = 0 }, { questID = 11 }, { questID = 12 } }
state.inside[12] = true
fire("PLAYER_INSIDE_QUEST_BLOB_STATE_CHANGED", 12, true)
runTimers()
assert(maps.questRing and not maps.questRing.hidden and maps.questRing.parent == Minimap, "in a quest area")
set("questRing", false)
assert(maps.questRing.hidden, "ring setting off")
set("questRing", true)
assert(not maps.questRing.hidden)
set("square", false)
assert(maps.questRing.hidden, "the round map has Blizzard's ring")
set("square", true)
assert(not maps.questRing.hidden)
-- The quest leaves the log without the area event.
state.quests[3] = nil
fire("QUEST_LOG_UPDATE")
runTimers()
assert(maps.questRing.hidden, "quest gone, ring gone")
state.quests[3], state.inside[12] = { questID = 12 }, nil
fire("PLAYER_INSIDE_QUEST_BLOB_STATE_CHANGED", 12, false)
runTimers()
assert(maps.questRing.hidden, "left the area")
state.inside[12] = true
fire("PLAYER_ENTERING_WORLD")
runTimers()
assert(not maps.questRing.hidden, "logged in inside an area")
Minimap:SetQuestBlobRingScalar(0.8)
-- Compass art and the border.
assert(compass.alpha == 0 and underlay.alpha == 0, "compass art is alpha 0")
assert(maps.border and not maps.border.hidden, "the 1px border")
-- Zoom buttons park (the wheel zooms natively); the zone button, tracking
-- and calendar fade so the cluster keeps its size.
assert(parked(Minimap.ZoomIn) and parked(Minimap.ZoomOut) and parked(Minimap.ZoomHitArea))
assert(faded(zone) and zone.parent == cluster, "zone button faded in place")
assert(faded(tracking) and faded(calendar))
-- Blizzard's own addon compartment moves into the map's top-right corner,
-- flat: its click is Blizzard's, so it opens the real addon menu.
assert(not faded(compartment) and compartment.parent == Minimap and compartment.width == 16)
assert(compartment.points[1][1] == "TOPRIGHT" and compartment.points[1][2] == maps.header
    and compartment.points[1][4] == -3 and compartment.points[1][5] == -3)
assert(compartmentArt.alpha == 0 and #compartmentRegions > 1, "round art gives way to the flat fill")
assert(compartment.level > maps.zone.level, "above the zone text, so its clicks arrive")
assert(compartmentText.textColor[2] == 1 and compartmentText.points[1][1] == "CENTER"
    and compartmentText.points[1][5] == 0)
assert(not faded(clock) and clock.alpha ~= 0, "Automatic keeps the clock while AuroPanel shows no time")
assert(parked(diel), "day/night badge parked")
assert(parked(coords), "Blizzard's coordinates make way for the strip's own (on by default)")
-- Our zone text, shortcuts and drawer toggle sit above the zone text.
assert(maps.zone and not maps.zone.hidden and maps.zone.text.text == "Goldshire")
assert(not maps.shortcuts.tracking.hidden and not maps.shortcuts.calendar.hidden)
assert(maps.shortcuts.calendar.points[1][4] == 3 + 16 + 2, "calendar sits right of tracking")
assert(maps.shortcuts.tracking.level > maps.zone.level and maps.toggle.level > maps.zone.level)
-- Other addons' buttons left on the map move out to the square's edge.
local edge = otherButton.points[1]
assert(#otherButton.points == 1 and edge[1] == "CENTER" and edge[2] == Minimap, "squared onto the edge")
assert(near(math.max(math.abs(edge[4]), math.abs(edge[5])), Minimap.width / 2 + 5), "on the edge, not in the corner")
assert(edge[4] < 0 and edge[5] > 0, "still in its corner")
assert(pin.points[1] == nil, "map pins are left alone")
noWrites("on")

-- Position: the visible map lands on the mover ---------------------------------------------------

-- Cluster top-right (1920, 1080), map top-right (1904, 1028): the cluster
-- goes 16 right and 52 up of the map's spot. The header strip (22, and 12
-- more for the coordinates line) sits above the map, so the strip's top
-- lands on the mover's.
local STRIP = 22 + 12
local p = cluster.points[1]
assert(p[1] == "TOPRIGHT" and p[2] == UIParent and p[3] == "TOPRIGHT", "placed on UIParent's corner")
assert(near(p[4], -4 + 16) and near(p[5], -4 + 52 - STRIP), "cluster offset by the map's place in it: "
    .. tostring(p[4]) .. ", " .. tostring(p[5]))
assert(cluster.clamped == false, "clamping is off while AuroMaps places the cluster")
assert(Layout:GetShared("minimapLeft") == 1706, "the map's left edge is published")
-- The cluster grows (Blizzard lays out its children): placed again.
cluster.rect = { 1680, 800, 240, 280 }
client.fire(cluster, "OnSizeChanged")
runTimers()
assert(near(cluster.points[1][4], -4 + 16), "same map spot after the cluster resizes")
-- Scaled cluster: its rect and offsets are in its own scale.
cluster.scale, cluster.rect = 2, { 840, 400, 120, 140 }
maps:ApplyPosition()
runTimers()
assert(near(cluster.points[1][4], (-4 + 16) / 2) and near(cluster.points[1][5], (-4 + 52 - STRIP) / 2))
cluster.scale, cluster.rect = 1, { 1680, 800, 240, 280 }
maps:ApplyPosition()
runTimers()
-- A top panel's inset moves the map down with every frame on that edge; the mover follows.
Layout:SetInset("Panel", "TOP", 22)
runTimers()
assert(near(cluster.points[1][5], -4 + 52 - STRIP - 22), "the map clears the panel")
local cx, cy = Layout:CentreOf(maps.db.position, 198, 198 + STRIP)
assert(near(cy, UIParent:GetHeight() / 2 - 4 - 22 - (198 + STRIP) / 2), "the mover moves with it")
Layout:SetInset("Panel", "TOP", nil)
runTimers()
-- The mover.
local entry = Layout:GetEntry("AuroMaps:map")
assert(entry, "the minimap is on the layout editor")
local w, h = entry.spec.size()
assert(w == 198 and h == 198 + STRIP and entry.spec.isActive(), "the mover covers the map and its strip")
maps.db.position.x = -100
entry.spec.apply()
runTimers()
assert(near(cluster.points[1][4], -100 + 16), "a drag places the map")
assert(Layout:Reset("AuroMaps"))
runTimers()
assert(maps.db.position.x == -4 and near(cluster.points[1][4], -4 + 16), "reset")
-- Blizzard Classic and Modern: the same top right corner as Aurochs.
for _, name in ipairs({ "classic", "modern" }) do
    assert(Layout:ApplyLayout(name))
    runTimers()
    assert(maps.db.position.x == -4 and maps.db.position.y == -4 and near(cluster.points[1][4], -4 + 16))
end
assert(Layout:ApplyLayout("aurochs"))
runTimers()
assert(maps.db.position.x == -4 and maps.db.position.y == -4 and near(cluster.points[1][4], -4 + 16))
-- Edit Mode: Blizzard's position and clamping come back while it is open.
engine.EditMode:Set(true)
runTimers()
assert(cluster.points[1][4] == 0 and cluster.clamped == true, "Edit Mode gets Blizzard's cluster")
engine.EditMode:Set(false)
runTimers()
assert(near(cluster.points[1][4], -4 + 16) and cluster.clamped == false, "placed again after Edit Mode")
-- Positioning handed back to Blizzard.
set("managePosition", false)
assert(cluster.points[1][4] == 0 and cluster.clamped == true and not entry.spec.isActive())
set("managePosition", true)
assert(near(cluster.points[1][4], -4 + 16))
noWrites("position")

-- Rotate, size and zoom --------------------------------------------------------------------------

cluster:UpdateMinimapConfig()
runTimers()
assert(Minimap.mask == "Interface\\Buttons\\WHITE8X8" and compass.alpha == 0, "square again after rotating")
set("customSize", true)
assert(math.abs(Minimap.width - 180) < 1, "custom size, on whole pixels")
Minimap:SetSize(198, 198)
client.fire(Minimap, "OnSizeChanged")
runTimers()
assert(math.abs(Minimap.width - 180) < 1, "custom size kept when the client resets it")
set("size", 220)
assert(math.abs(Minimap.width - 220) < 1)
set("customSize", false)
assert(Minimap.width == 198, "Edit Mode's size back")
Minimap:SetZoom(3)
local zoomTimer = state.timers[#state.timers]
assert(zoomTimer and Minimap.zoom == 3, "auto zoom-out waits")
runTimers()
assert(Minimap.zoom == 0, "zoomed out")
set("square", false)
assert(Minimap.mask == "ui-hud-minimap-frame-generic-mask", "Blizzard's mask back through its own reset")
assert(env.GetMinimapShape == nil and Minimap.blobs.QuestBlobRingScalar == 0.8, "round: rings back")
assert(maps.border.hidden, "no square border on a round map")
set("square", true)
assert(Minimap.mask == "Interface\\Buttons\\WHITE8X8" and env.GetMinimapShape() == "SQUARE")
set("questAreas", false)
assert(Minimap.blobs.QuestBlobInsideAlpha == 0 and Minimap.blobs.QuestBlobOutsideAlpha == 0)
set("questAreas", true)
assert(Minimap.blobs.QuestBlobInsideAlpha == 1 and Minimap.blobs.QuestBlobOutsideAlpha == 1, "areas back")
set("hideZoom", false)
assert(Minimap.ZoomIn.parent == Minimap, "zoom buttons back")
set("hideZoom", true)
noWrites("map")

-- Text --------------------------------------------------------------------------------------------

state.pvp = "hostile"
fire("ZONE_CHANGED")
assert(maps.zone.text.textColor[1] == 1 and maps.zone.text.textColor[2] == 0.1, "hostile zones are red")
rawset(zone, "Click", function() assert(state.secure); state.worldMap = state.worldMap + 1 end)
-- The secure button slides under the pointer and is clicked.
local function secureClick(region)
    rawset(region, "GetRect", function() return 100, 200, 80, 20 end)
    region.strata = "LOW" -- the minimap's layer in the game
    client.fire(region, "OnEnter")
    local opener = env.AuroEngineOpener
    assert(opener and not opener.hidden, "the secure button lies over it")
    -- A layer up: a click raises the minimap over its own layer whatever the levels say.
    assert(opener.strata == "MEDIUM", "the raised minimap would cover the secure button")
    client.fire(region, "OnLeave")
    state.secure = true
    opener:GetAttribute("*clickbutton1"):Click("LeftButton")
    state.secure = false
    client.fire(opener, "PostClick")
    client.fire(opener, "OnLeave")
    assert(opener.hidden)
end
secureClick(maps.zone)
assert(state.worldMap == 1, "the zone text opens the world map")
client.fire(maps.zone, "OnClick", "LeftButton")
assert(state.worldMap == 1, "never from AuroMaps' own code")
assert(maps.db.coords and parked(coords), "Blizzard's coordinates make way")
state.mapID = 37
maps:UpdateCoords()
assert(maps.coords.text.text == "45.3, 62.1")
set("coordsPrecision", 0)
assert(maps.coords.text.text == "45, 62")
state.mapID = nil
maps:UpdateCoords()
assert(maps.coords.text.text == "", "no position, no coordinates")
set("coords", false)
assert(parked(coords) and maps.coords.hidden, "the strip keeps Blizzard's away: they would sit on it")
set("headerStrip", false)
assert(not parked(coords), "Blizzard's coordinates back without the strip")
set("headerStrip", true)
-- The strip without the coordinates line.
STRIP = 22
state.instance = true
fire("PLAYER_DIFFICULTY_CHANGED")
assert(not maps.difficulty.hidden and maps.difficulty.text.text == "5H", "difficulty badge")
assert(maps.shortcuts.tracking.points[1][4] > 3, "shortcuts step right of the badge")
state.instance = nil
fire("ZONE_CHANGED_NEW_AREA")
maps:UpdateDifficulty()
assert(maps.difficulty.hidden and maps.shortcuts.tracking.points[1][4] == 3)
set("zoneText", false)
assert(not faded(zone) and zone.alpha == 1 and zone.mouse == true and maps.zone.hidden)
set("zoneText", true)
noWrites("text")

-- Clicks, shortcuts, mail, clock ------------------------------------------------------------------

client.fire(Minimap, "OnMouseUp", "RightButton")
assert(#state.menus == 1 and state.menus[1].root.tracking, "right click: Blizzard's tracking menu")
assert(state.menus[1].root.dropdown == trackingButton, "built by the tracking button's own generator")
client.fire(Minimap, "OnMouseUp", "MiddleButton")
assert(state.calendar == 0 and state.output[#state.output]:find("calendar icon", 1, true),
    "middle click: only says where the calendar is")
state.combat = true
client.fire(Minimap, "OnMouseUp", "RightButton")
state.combat = false
assert(#state.menus == 1, "no menus in combat")
client.fire(maps.shortcuts.tracking, "OnClick", "LeftButton")
assert(#state.menus == 2 and state.menus[2].owner == maps.shortcuts.tracking, "the tracking icon")
secureClick(maps.shortcuts.calendar)
assert(state.calendar == 1, "the calendar icon")
set("flatTracking", false)
assert(not faded(tracking) and maps.shortcuts.tracking.hidden, "Blizzard's tracking button back")
set("flatTracking", true)
-- Mail in the corner, kept there when its row lays out again.
assert(mailPoint()[1] == "BOTTOMRIGHT" and mailPoint()[2] == Minimap, "mail in the corner")
indicator:Layout()
assert(mailPoint()[1] == "BOTTOMRIGHT" and mailPoint()[2] == Minimap, "kept after Blizzard's layout")
set("flatMail", false)
assert(mailPoint()[1] == "LEFT" and mailPoint()[2] == indicator, "mail back in its row")
set("flatMail", true)
-- The group finder eye: icon-sized in the other corner, there again after Blizzard's pass.
local function eyeInCorner()
    local p = eye.points[1]
    return #eye.points == 1 and p[1] == "BOTTOMLEFT" and p[2] == Minimap and math.abs(eye.scale * 45 - 26) < 0.01
end
assert(eyeInCorner() and eyeWrapped == 1, "the eye in its corner, past Edit Mode's bookkeeping")
eye:ClearAllPoints()
eye:SetPoint("CENTER", Minimap, "BOTTOMLEFT", 40, 40)
eye:SetScale(0.8)
assert(eyeInCorner() and eyeWrapped == 4, "kept after Blizzard's pass")
-- Edit Mode scales the map: the eye, which is not on it, follows.
local mapScale = Minimap.GetEffectiveScale
set("managePosition", false) -- also while Edit Mode places the map
rawset(Minimap, "GetEffectiveScale", function() return 1.5 end)
cluster:SetEditModeScale(container:GetScale())
runTimers()
assert(math.abs(eye.scale * 45 - 39) < 0.01, "the eye at the map's new scale")
rawset(Minimap, "GetEffectiveScale", mapScale)
set("managePosition", true)
cluster:SetEditModeScale(container:GetScale())
runTimers()
assert(eyeInCorner())
set("queueCorner", false)
assert(#eye.points == 1 and eye.points[1][1] == "CENTER" and eye.points[1][4] == 40 and eye.scale == 0.8,
    "the eye back where Blizzard last put it")
set("queueCorner", true)
-- The clock follows AuroPanel's time.
Layout:Publish("Panel", "panelClock", true)
runTimers()
assert(faded(clock), "Automatic: AuroPanel shows the time")
Layout:Publish("Panel", "panelClock", nil)
runTimers()
assert(not faded(clock))
set("clockMode", "hide")
assert(faded(clock))
set("clockMode", "auto")
set("hideDiel", false)
assert(diel.parent == container, "day/night badge back")
set("hideDiel", true)
noWrites("extras")

-- Compartment -------------------------------------------------------------------------------------

-- The cluster lays its children out again (Edit Mode, resizes): back to the corner.
compartment:SetPoint("TOPRIGHT", cluster, "TOPRIGHT", -10, -40)
assert(#compartment.points == 1 and compartment.points[1][2] == maps.header and compartment.points[1][4] == -3)
-- Late entries: Blizzard redraws the button; its art stays hidden.
compartmentArt:SetAlpha(1)
compartment:UpdateDisplay()
assert(compartmentArt.alpha == 0)
-- Hover: the flat look lights up and the tooltip counts the entries.
client.fire(compartment, "OnEnter")
assert(env.GameTooltip:IsShown())
client.fire(compartment, "OnLeave")
set("addonButton", "hide")
assert(faded(compartment) and compartment.parent == cluster, "hidden: faded where Blizzard keeps it")
assert(compartment.points[1][2] == cluster and compartment.width == 20 and compartmentArt.alpha == 1)
assert(maps.toggle.points[1][4] == -3, "the toggle takes the corner")
set("addonButton", "panel")
assert(compartment.parent == Minimap and not faded(compartment),
    "stays on the map until AuroPanel shows the addon menu")
assert(Layout:GetShared("minimapAddons") == "panel")
Layout:Publish("Panel", "panelAddons", true)
runTimers()
assert(faded(compartment) and compartment.parent == cluster, "AuroPanel's addon menu takes over")
Layout:Publish("Panel", "panelAddons", nil)
runTimers()
assert(compartment.parent == Minimap and not faded(compartment))
set("addonButton", "show")
assert(Layout:GetShared("minimapAddons") == nil)
noWrites("compartment")

-- The drawer --------------------------------------------------------------------------------------

local drawer = maps.drawer
assert(drawer and bagButton.parent == drawer, "LibDBIcon buttons are collected")
assert(otherButton.parent == Minimap and pin.parent == Minimap, "other addons' buttons stay (opt-in)")
assert(bagButton.border.alpha == 0 and bagButton.background.alpha == 0, "flat: LibDBIcon's ring goes")
assert(bagButton.width == 26 and bagButton.strata == "DIALOG" and bagButton.drag == nil)
assert(not maps.toggle.hidden and maps.shownButtons == 2)
-- AuroUI's own launcher keeps its ring on the map but takes the drawer's flat look.
local launcher = lib.objects.AuroUI
assert(launcher and launcher.keepShape and launcher.parent == drawer and launcher.width == 26)
-- Toggle sits beside the compartment button.
assert(maps.toggle.points[1][4] == -(3 + 16 + 2))
-- LibDBIcon's mouseover fade does not reach collected buttons.
bagButton.fadeOut:Play()
assert(bagButton.alpha == 1, "collected buttons stay visible")
bagButton:SetAlpha(0)
assert(bagButton.alpha == 1, "show-on-mouseover's alpha 0 does not empty a drawer cell")
-- New buttons join through the library's callback.
local newButton = iconButton("Meter")
libCallbacks.LibDBIcon_IconCreated.fn("LibDBIcon_IconCreated", newButton, "Meter")
runTimers()
assert(newButton.parent == drawer and maps.shownButtons == 3)
-- Libraries re-anchoring a collected button put it back in the grid.
bagButton:SetPoint("CENTER", Minimap, "CENTER", 10, 10)
assert(bagButton.points[1][2] == drawer, "kept in the drawer")
client.fire(maps.toggle, "OnClick", "LeftButton")
assert(not drawer.hidden)
client.fire(maps.toggle, "OnClick", "LeftButton")
assert(drawer.hidden)
-- Other addons' buttons, opt-in; map pins never.
set("collectOther", true)
assert(otherButton.parent == drawer and pin.parent == Minimap, "other buttons collected, pins not")
set("collectOther", false)
assert(otherButton.parent == Minimap and otherButton.width == 24, "given back live")
assert(otherButton.points[1][1] == "CENTER" and #otherButton.points == 1, "and squared onto the edge again")
-- Alignment off: the addon's own point comes back.
set("alignOther", false)
assert(#otherButton.points == 1 and otherButton.points[1][1] == "TOPLEFT" and otherButton.points[1][4] == -6)
set("alignOther", true)
assert(otherButton.points[1][1] == "CENTER")
-- The addon moves its button: the new point is kept and projected.
otherButton:ClearAllPoints()
otherButton:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", 6, -6)
edge = otherButton.points[1]
assert(edge[1] == "CENTER" and edge[4] > 0 and edge[5] < 0, "re-projected in its new corner")
assert(maps.aligned[otherButton].original[1] == "BOTTOMRIGHT")
-- A second anchor from the addon: the projection lets go, its anchors stay.
otherButton:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 0, 0)
assert(#otherButton.points == 2 and otherButton.points[1][1] ~= "CENTER" and otherButton.points[2][1] ~= "CENTER")
otherButton:ClearAllPoints()
otherButton:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -6, 6)
assert(otherButton.points[1][1] == "CENTER")
-- Square off: buttons go back to the round map's points.
set("square", false)
assert(otherButton.points[1][1] == "TOPLEFT" and otherButton.points[1][5] == 6)
set("square", true)
assert(otherButton.points[1][1] == "CENTER")
-- Flat off: the ring and size come back.
set("flatButtons", false)
assert(bagButton.border.alpha == 1 and bagButton.width == 31)
set("flatButtons", true)
-- A collector is loaded: AuroMaps lets go.
state.loaded.HidingBar = true
fire("ADDON_LOADED", "HidingBar")
runTimers()
assert(bagButton.parent == Minimap and maps.toggle.hidden, "yields to HidingBar")
assert(bagButton.fixedStrata == true and bagButton.strata == "MEDIUM" and bagButton.level == 8)
assert(bagButton.drag and bagButton.drag[1] == "LeftButton", "LibDBIcon dragging back")
local refreshed = {}
for _, name in ipairs(state.refreshed) do refreshed[name] = true end
assert(refreshed.Bags and refreshed.Meter and refreshed.AuroUI, "LibDBIcon re-places its buttons")
assert(bagButton.points[1][1] == "CENTER" and bagButton.points[1][2] == Minimap and bagButton.width == 31)
state.loaded.HidingBar = nil
fire("ADDON_LOADED", "Other")
runTimers()
assert(bagButton.parent == drawer, "collected again")
-- Collecting waits for combat.
local late = iconButton("Late")
state.combat = true
assert(maps:CollectButtons() == 0 and late.parent == Minimap)
state.combat = false
engine:RunSafeWork()
assert(late.parent == drawer, "collected after combat")
noWrites("drawer")

-- Header strip and buttons on mouseover ----------------------------------------------------------

-- On by default: a strip above the map holds the zone text and every corner icon.
local header = maps.header
assert(header and not header.hidden and header.parent == Minimap, "the header strip")
assert(header.points[1][1] == "BOTTOMLEFT" and header.points[1][2] == Minimap and header.points[1][3] == "TOPLEFT")
assert(math.abs(header.height - STRIP) < 0.1 and maps:StripHeight() == STRIP, "a whole-pixel strip")
assert(maps.zone.points[1][2] == header and maps.shortcuts.tracking.points[1][2] == header
    and maps.toggle.points[1][2] == header and maps.difficulty.points[1][2] == header)
-- The zone text keeps clear of the icons: two on the left, two on the right.
-- The frame ends there too: the secure button over it would take the icons' clicks.
assert(maps.zone.points[1][4] == 3 + 2 * (16 + 2) and maps.zone.points[2][4] == -(3 + 2 * (16 + 2)),
    "the zone text's frame lies over the icons")
assert(maps.zone.text.points[1][4] == 0 and maps.zone.text.points[2][4] == 0)
-- Off: everything goes back inside the map's top edge and the mover shrinks.
set("headerStrip", false)
runTimers()
assert(header.hidden and maps:StripHeight() == 0)
assert(maps.zone.points[1][2] == Minimap and maps.zone.points[1][5] == -3)
assert(maps.shortcuts.tracking.points[1][2] == Minimap and compartment.points[1][2] == Minimap
    and maps.toggle.points[1][2] == Minimap)
assert(near(cluster.points[1][5], -4 + 52), "the map takes the strip's place")
assert(select(2, entry.spec.size()) == 198)
set("headerStrip", true)
runTimers()
assert(not header.hidden and compartment.points[1][2] == header and near(cluster.points[1][5], -4 + 52 - STRIP))
-- Below the map: the strip and everything on it move under the map; the map keeps the mover's top.
set("headerSide", "bottom")
runTimers()
assert(header.points[1][1] == "TOPLEFT" and header.points[1][2] == Minimap and header.points[1][3] == "BOTTOMLEFT")
assert(compartment.points[1][2] == header and maps.zone.points[1][2] == header)
assert(near(cluster.points[1][5], -4 + 52), "the map's top on the mover's top, the strip under it")
assert(select(2, entry.spec.size()) == 198 + STRIP)
-- Coordinates join the strip as a second line, and the strip grows for them.
set("coords", true)
runTimers()
assert(maps.coords.points[1][1] == "BOTTOMLEFT" and maps.coords.points[1][2] == header, "coordinates on the strip")
assert(math.abs(header.height - (STRIP + 12)) < 0.2 and select(2, entry.spec.size()) == 198 + STRIP + 12)
set("headerSide", "top")
runTimers()
assert(maps.coords.points[1][2] == header and near(cluster.points[1][5], -4 + 52 - STRIP - 12))
set("headerStrip", false)
runTimers()
assert(maps.coords.points[1][2] == Minimap and maps.coords.points[1][5] == 3, "inside the map's bottom edge")
set("headerStrip", true)
set("coords", false)
runTimers()
assert(near(cluster.points[1][5], -4 + 52 - STRIP))
-- Buttons on mouseover: the icons hide until the pointer is over the map or the strip.
drawer:Hide()
set("buttonsOnHover", true)
local icons = { maps.shortcuts.tracking, maps.shortcuts.calendar, maps.toggle, compartment }
for _, icon in ipairs(icons) do assert(icon.alpha == 0 and not icon.hidden, "hidden until mouseover") end
assert(not maps.zone.hidden and maps.zone.alpha ~= 0, "the zone text stays")
rawset(Minimap, "mouseOver", true)
client.fire(Minimap, "OnEnter")
for _, icon in ipairs(icons) do assert(icon.alpha == 1, "shown on mouseover") end
runTimers()
assert(maps.shortcuts.tracking.alpha == 1, "still over the map")
-- An open drawer keeps them while the pointer is away; closing it hides them.
drawer:Show()
rawset(Minimap, "mouseOver", false)
client.fire(Minimap, "OnLeave")
runTimers()
assert(maps.toggle.alpha == 1, "the drawer is open")
rawset(Minimap, "mouseOver", true)
client.fire(Minimap, "OnEnter")
drawer:Hide()
-- From the map onto the strip: still shown.
rawset(Minimap, "mouseOver", false)
client.fire(Minimap, "OnLeave")
header.mouseOver = true
client.fire(header, "OnEnter")
runTimers()
assert(maps.shortcuts.tracking.alpha == 1, "over the strip")
header.mouseOver = false
client.fire(header, "OnLeave")
runTimers()
for _, icon in ipairs(icons) do assert(icon.alpha == 0, "hidden again once the pointer leaves") end
-- Pointing at a hidden icon shows them all.
client.fire(maps.shortcuts.calendar, "OnEnter")
client.fire(maps.shortcuts.calendar, "OnLeave")
runTimers()
assert(compartment.alpha == 1, "the secure button over the icon keeps them shown")
client.fire(env.AuroEngineOpener, "OnLeave")
runTimers()
assert(compartment.alpha == 0)
-- The addon menu button handed back to Blizzard comes back fully visible.
set("addonButton", "hide")
set("addonButton", "show")
set("buttonsOnHover", false)
for _, icon in ipairs(icons) do assert(icon.alpha == 1, "always shown") end
noWrites("header")

-- Commands, repair and profiles -------------------------------------------------------------------

maps.db.size, maps.db.clockMode, maps.db.position = 9999, "sometimes", { x = "left" }
local fixed = maps:Repair(maps.db)
assert(#fixed == 3 and maps.db.size == 180 and maps.db.clockMode == "auto" and maps.db.position.x == -4)
assert(engine:CreateProfile("Maps"))
runTimers()
assert(not maps.active and Minimap.mask == "ui-hud-minimap-frame-generic-mask", "off in a new profile")
assert(engine:SetProfile("Default"))
runTimers()
assert(maps.active and Minimap.mask == "Interface\\Buttons\\WHITE8X8", "on again")
assert(engine:DeleteProfile("Maps"))
noWrites("profiles")

-- Off: everything given back ----------------------------------------------------------------------

-- Another addon defines GetMinimapShape after AuroMaps: it is left alone.
local function theirs() return "ROUND" end
assert(engine:SetModuleEnabled("AuroMaps", false))
runTimers()
assert(not maps.active)
assert(Minimap.mask == "ui-hud-minimap-frame-generic-mask", "Blizzard's mask")
assert(env.GetMinimapShape == nil, "GetMinimapShape removed")
assert(compass.alpha == 1 and underlay.alpha == 0.5, "compass art alphas back")
assert(Minimap.blobs.QuestBlobRingScalar == 1 and Minimap.blobs.ArchBlobRingScalar == 1, "rings back")
assert(Minimap.ZoomIn.parent == Minimap and diel.parent == container)
for _, frame in ipairs({ zone, tracking, calendar, clock, compartment }) do
    assert(frame.alpha == 1 and frame.mouse == true and not frame.hidden, "faded frames back")
end
-- The compartment back in the cluster, as Blizzard built it.
assert(compartment.parent == cluster and compartment.width == 20 and compartment.level == 3)
assert(#compartment.points == 1 and compartment.points[1][2] == cluster and compartment.points[1][5] == -40)
assert(compartmentArt.alpha == 1 and compartmentText.textColor[2] == 0.82 and compartmentText.points[1][5] == 1)
assert(compartmentText.font[1] == "Fonts\\FRIZQT__.TTF" and compartmentText.font[2] == 12)
compartment:SetPoint("TOPRIGHT", cluster, "TOPRIGHT", -10, -40)
assert(compartment.points[1][2] == cluster, "Blizzard's layout is left alone")
-- Other addons' buttons back at their own points.
assert(#otherButton.points == 1 and otherButton.points[1][1] == "TOPLEFT" and otherButton.points[1][4] == -6)
assert(cluster.points[1][4] == 0 and cluster.points[1][5] == 0, "the cluster at Blizzard's position")
assert(cluster.clamped == true, "clamping back")
assert(Layout:GetShared("minimapLeft") == nil)
assert(mailPoint()[2] == indicator, "mail back")
assert(eye.points[1][1] == "CENTER" and eye.scale == 0.8, "the eye back")
assert(bagButton.parent == Minimap and late.parent == Minimap and newButton.parent == Minimap, "buttons back")
assert(maps.questRing.hidden, "the ring goes with AuroMaps")
assert(maps.zone.hidden and maps.border.hidden and maps.toggle.hidden)
noWrites("off")
assert(engine:SetModuleEnabled("AuroMaps", true))
runTimers()
env.GetMinimapShape = theirs
assert(engine:SetModuleEnabled("AuroMaps", false))
runTimers()
assert(env.GetMinimapShape == theirs, "another addon's GetMinimapShape is kept")
env.GetMinimapShape = nil
-- In combat the secure module waits.
state.combat = true
local ok, waiting = engine:SetModuleEnabled("AuroMaps", true)
assert(ok and waiting == "combat" and not maps.active)
state.combat = false
engine:RunSafeWork()
fire("PLAYER_REGEN_ENABLED")
runTimers()
assert(maps.active and Minimap.mask == "Interface\\Buttons\\WHITE8X8")
assert(#state.errors == 0, state.errors[1])
noWrites("end")
print("AuroUI: AuroMaps square map, position, text, clicks, compartment, drawer and restore passed")

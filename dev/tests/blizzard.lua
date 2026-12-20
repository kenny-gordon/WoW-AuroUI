-- M4a: the Cleaner (hiding and restoring Blizzard frames), native frame
-- placement and the Edit Mode hand-off. Every Blizzard frame here is guarded:
-- any field the engine writes onto one fails the test, because writing to
-- Blizzard frames taints Edit Mode and the buff frames.
local unpack = table.unpack or unpack
local client = dofile("dev/tests/support/client.lua")
local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.GetUnitName = function() return "Test Character" end
env.IsLoggedIn = function() return false end
env.UnitClass = function() return "Mage", "MAGE" end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
local state = { output = {}, errors = {}, timers = {}, combat = false, writes = {}, fired = {} }
env.InCombatLockdown = function() return state.combat end
env.C_Timer = { After = function(_, fn) state.timers[#state.timers + 1] = fn end }
env.print = function(message) state.output[#state.output + 1] = message end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
-- hooksecurefunc is the client's own, allowed way to hook a frame method.
env.hooksecurefunc = function(object, method, hook)
    local original = object[method]
    rawset(object, method, function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end)
end
-- Blizzard's Edit Mode: EventRegistry callbacks and the manager frame.
local callbacks = {}
env.EventRegistry = { RegisterCallback = function(_, event, fn) callbacks[event] = fn end }

local created = client.install(env)
-- Alpha and mouse, for the Cleaner's fade.
client.methods.SetAlpha = function(self, value) self.alpha = value end
client.methods.GetAlpha = function(self) return self.alpha or 1 end
client.methods.EnableMouse = function(self, on) self.mouse = on and true or false end
client.methods.IsMouseEnabled = function(self) return self.mouse ~= false end
env.LibStub = dofile("dev/tests/support/libs.lua")(env).LibStub

-- Fields the mock widget itself keeps; anything else written is engine code
-- writing onto a Blizzard frame.
local mockFields = { rotation = true, thickness = true, startPoint = true, endPoint = true, parent = true, hidden = true, points = true, point = true, events = true, scripts = true,
    width = true, height = true, scale = true, alpha = true, level = true, text = true, mouse = true }
local function blizzard(name, parent, kind)
    local frame = client.widget(kind or "Frame", name, parent or env.UIParent)
    local base = getmetatable(frame)
    setmetatable(frame, { __index = base.__index, __newindex = function(t, key, value)
        if not mockFields[key] then state.writes[#state.writes + 1] = (name or "?") .. "." .. tostring(key) end
        rawset(t, key, value)
    end })
    if name then env[name] = frame end
    return frame
end
-- Edit Mode system frames have Base anchoring methods (used after loading screens).
local function systemFrame(name)
    local frame = blizzard(name)
    rawset(frame, "SetPointBase", function(self, ...) client.methods.SetPoint(self, ...) end)
    rawset(frame, "ClearAllPointsBase", function(self) client.methods.ClearAllPoints(self) end)
    return frame
end

local PlayerFrame = blizzard("PlayerFrame")
PlayerFrame:RegisterUnitEvent("UNIT_HEALTH", "player")
local TargetFrame = blizzard("TargetFrame")
local TargetFrameToT = blizzard("TargetFrameToT", TargetFrame)
local BuffFrame = blizzard("BuffFrame")
BuffFrame:RegisterUnitEvent("UNIT_AURA", "player", "vehicle")
BuffFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
BuffFrame:RegisterEvent("SOME_OTHER_EVENT")
local DebuffFrame = blizzard("DebuffFrame")
local MainActionBar = blizzard("MainActionBar")
MainActionBar:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
local MinimapCluster = systemFrame("MinimapCluster")
MinimapCluster:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, 0)
local manager = blizzard("EditModeManagerFrame")
manager:Hide()

local engine = {}
for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
    local path = "AuroEngine/" .. file .. ".lua"
    local chunk
    if setfenv then
        chunk = assert(loadfile(path))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(path, "t", env))
    end
    chunk("AuroEngine", engine)
end
-- The welcome's login timer is tested in engine.lua; it would count here.
engine.Welcome.ShowIfNew = function() end
local Cleaner, Layout, EditMode = engine.Cleaner, engine.Layout, engine.EditMode
local hiddenParent = Cleaner.hiddenParent

local function runTimers()
    while #state.timers > 0 do
        local due = state.timers
        state.timers = {}
        for _, fn in ipairs(due) do fn() end
    end
end
local function broadcast(event, ...)
    for _, frame in ipairs(created) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function endCombat()
    state.combat = false
    engine:RunSafeWork()
end
local function noWrites(where)
    assert(#state.writes == 0, where .. ": engine wrote to a Blizzard frame: " .. table.concat(state.writes, ", "))
end
engine:On("EditModeChanged", function(active) state.fired[#state.fired + 1] = active end)

-- A consumer module, as AuroFrames or AuroMaps will be.
local Mock = engine:RegisterModule("Mock", {
    setup = function() end,
    onEnable = function() end,
    onDisable = function() end,
})
local Other = engine:RegisterModule("Other", { setup = function() end, onEnable = function() end,
    onDisable = function() end })
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
broadcast("PLAYER_LOGIN")
assert(Mock.status == "ready" and Mock.active and #state.errors == 0, state.errors[1])

-- Groups --------------------------------------------------------------------
assert(not pcall(Cleaner.Hide, Cleaner, "Mock", "PlayerFrame"), "raw frame names are refused")
assert(not pcall(Cleaner.Hide, Cleaner, "", "player"), "an owner is required")
for group, info in pairs(Cleaner.groups) do
    assert(info.strategy == "park" or info.strategy == "silence" or info.strategy == "fade", group .. " has a strategy")
    assert(info.strategy ~= "silence" or #info.events > 0, group .. " lists the events it silences")
end

-- Park: reparented, events untouched, put back on restore.
local found = Mock:HideBlizzard("player")
assert(#found == 1 and found[1] == "PlayerFrame")
assert(PlayerFrame:GetParent() == hiddenParent and not PlayerFrame:IsVisible())
assert(PlayerFrame:IsEventRegistered("UNIT_HEALTH"), "unit frames keep their events")
assert(Cleaner:IsHidden("PlayerFrame") and Cleaner:GetNativeParent(PlayerFrame) == env.UIParent)
Mock:RestoreBlizzard("player")
assert(PlayerFrame:GetParent() == env.UIParent and not Cleaner:IsHidden("PlayerFrame"))
assert(PlayerFrame:IsEventRegistered("UNIT_HEALTH"))
noWrites("park")

-- Bars park too: their events stay, so a restored bar still updates.
Mock:HideBlizzard("bars")
assert(MainActionBar:GetParent() == hiddenParent and MainActionBar:IsEventRegistered("ACTIONBAR_PAGE_CHANGED"))
Mock:RestoreBlizzard("bars")
assert(MainActionBar:GetParent() == env.UIParent and MainActionBar:IsEventRegistered("ACTIONBAR_PAGE_CHANGED"))

-- Two owners: hidden until both let go.
Mock:HideBlizzard("target")
Other:HideBlizzard("target")
Mock:RestoreBlizzard("target")
assert(TargetFrame:GetParent() == hiddenParent, "another module still replaces the target frame")
Other:RestoreBlizzard("target")
assert(TargetFrame:GetParent() == env.UIParent)

-- Target of target stays visible when only the target frame is hidden.
Mock:HideBlizzard("target")
assert(TargetFrameToT:GetParent() == env.UIParent and TargetFrameToT:IsVisible())
Mock:HideBlizzard("targettarget")
assert(TargetFrameToT:GetParent() == hiddenParent)
Mock:RestoreBlizzard("targettarget")
assert(TargetFrameToT:GetParent() == env.UIParent, "lifted again while the target frame is hidden")
Mock:RestoreBlizzard("target")
assert(TargetFrame:GetParent() == env.UIParent and TargetFrameToT:GetParent() == TargetFrame)
noWrites("children")

-- Silence: only the listed events go, with their units, and exactly those return.
Mock:HideBlizzard("buffs")
assert(BuffFrame:GetParent() == hiddenParent and DebuffFrame:GetParent() == hiddenParent)
assert(not BuffFrame:IsEventRegistered("UNIT_AURA") and not BuffFrame:IsEventRegistered("PLAYER_ENTERING_WORLD"))
assert(BuffFrame:IsEventRegistered("SOME_OTHER_EVENT"), "events off the list are left alone")
Mock:RestoreBlizzard("buffs")
local registered, unit = BuffFrame:IsEventRegistered("UNIT_AURA")
assert(registered and unit == "player", "unit events come back for their unit")
assert(BuffFrame:IsEventRegistered("PLAYER_ENTERING_WORLD"))
assert(not BuffFrame:IsEventRegistered("PLAYER_IN_COMBAT_CHANGED"), "events it never had are not added")
assert(not DebuffFrame:IsEventRegistered("UNIT_AURA"))
-- Hiding twice does not record the silenced state as the original.
Mock:HideBlizzard("buffs")
Other:HideBlizzard("buffs")
Mock:RestoreBlizzard("buffs")
Other:RestoreBlizzard("buffs")
assert(BuffFrame:IsEventRegistered("UNIT_AURA") and BuffFrame:GetParent() == env.UIParent)
noWrites("silence")

-- Combat: nothing moves until it ends; the last request wins.
state.combat = true
Mock:HideBlizzard("player")
assert(PlayerFrame:GetParent() == env.UIParent)
Mock:RestoreBlizzard("player")
Mock:HideBlizzard("player")
endCombat()
assert(PlayerFrame:GetParent() == hiddenParent)
state.combat = true
Mock:RestoreBlizzard("player")
endCombat()
assert(PlayerFrame:GetParent() == env.UIParent)

-- Load-on-demand frames are hidden when their Blizzard addon loads.
local found = Mock:HideBlizzard("raid")
assert(#found == 0)
local raid = blizzard("CompactRaidFrameContainer")
broadcast("ADDON_LOADED", "Blizzard_CompactRaidFrames")
assert(raid:GetParent() == hiddenParent)
Mock:RestoreBlizzard("raid")
assert(raid:GetParent() == env.UIParent)

-- A forbidden frame is left alone.
local forbidden = blizzard("PetFrame")
rawset(forbidden, "IsForbidden", function() return true end)
Mock:HideBlizzard("pet")
assert(forbidden:GetParent() == env.UIParent and #state.errors == 0)
Mock:RestoreBlizzard("pet")

-- Dotted paths: Blizzard's parentKey children of the minimap cluster (M9).
for name in pairs(Cleaner.never) do
    for group, info in pairs(Cleaner.groups) do
        for _, listed in ipairs(info.names) do assert(listed ~= name, group .. " never hides " .. name) end
    end
end
assert(#Mock:HideBlizzard("minimapCoords") == 0, "no cluster part yet")
local path = "MinimapCluster.MinimapContainer.PlayerCoords"
assert(Cleaner.Resolve(path) == nil)
env.MinimapContainer = blizzard(nil)
assert(Cleaner.Resolve(path) == nil, "a missing field is not read as a global")
env.MinimapContainer = nil
local container = blizzard(nil, MinimapCluster)
rawset(MinimapCluster, "MinimapContainer", container)
assert(Cleaner.Resolve(path) == nil and Cleaner.Resolve(path .. ".Nested") == nil)
local coords = blizzard(nil, container)
rawset(container, "PlayerCoords", coords)
assert(Cleaner.Resolve(path) == coords)
broadcast("ADDON_LOADED", "Blizzard_Minimap")
assert(coords:GetParent() == hiddenParent and Cleaner:IsHidden(path))
-- The client keeps showing and hiding a parked part; restore gives back its last word.
coords:Hide()
Mock:RestoreBlizzard("minimapCoords")
assert(coords:GetParent() == container and not coords:IsShown(), "hidden by the client while parked")
Mock:HideBlizzard("minimapCoords")
coords:Show()
Mock:RestoreBlizzard("minimapCoords")
assert(coords:GetParent() == container and coords:IsShown(), "shown by the client while parked")
noWrites("paths")

-- Fade: the cluster's own children stay where they are, shown, so the cluster
-- keeps its size; only their alpha and mouse change, and both come back.
assert(Cleaner.groups.minimapZone.strategy == "fade" and Cleaner.groups.minimapCoords.strategy == "park")
local zone = blizzard(nil, MinimapCluster)
rawset(MinimapCluster, "ZoneTextButton", zone)
zone:SetAlpha(0.8)
Mock:HideBlizzard("minimapZone")
assert(zone:GetParent() == MinimapCluster and zone:IsShown(), "a faded part is not parked or hidden")
assert(zone:GetAlpha() == 0 and not zone:IsMouseEnabled() and Cleaner:IsHidden("MinimapCluster.ZoneTextButton"))
Other:HideBlizzard("minimapZone")
Mock:RestoreBlizzard("minimapZone")
assert(zone:GetAlpha() == 0, "faded while another owner wants it")
zone:Hide()
Other:RestoreBlizzard("minimapZone")
assert(zone:GetAlpha() == 0.8 and zone:IsMouseEnabled() and not zone:IsShown(), "alpha, mouse and shown state")
zone:Show()
-- A part that took no mouse keeps taking none.
zone:EnableMouse(false)
Mock:HideBlizzard("minimapZone")
Mock:RestoreBlizzard("minimapZone")
assert(not zone:IsMouseEnabled())
zone:EnableMouse(true)
-- In combat a fade waits like a park.
state.combat = true
Mock:HideBlizzard("minimapZone")
assert(zone:GetAlpha() == 0.8)
endCombat()
assert(zone:GetAlpha() == 0)
Cleaner:ReleaseOwner("Mock")
assert(zone:GetAlpha() == 0.8 and zone:IsMouseEnabled(), "a module turning off gives it back")
noWrites("fade")

-- The probe report.
local rows = Cleaner:Describe()
local byGroup = {}
for _, row in ipairs(rows) do byGroup[row.group] = row end
assert(byGroup.buffs.strategy == "silence" and byGroup.player.strategy == "park")
assert(byGroup.boss.frames[1].exists == false and byGroup.player.frames[1].where == "native")
assert(byGroup.minimapZone.strategy == "fade" and byGroup.minimapZone.frames[1].exists
    and byGroup.minimapZone.frames[1].where == "native" and byGroup.minimapTracking.frames[1].exists == false)
noWrites("cleaner")

-- Native placement -------------------------------------------------------------
local position = Layout:CaptureNativePosition(MinimapCluster)
assert(position.point == "TOPRIGHT" and position.relPoint == "TOPRIGHT" and position.x == 0)
assert(not Layout:PlaceNative("Mock", MinimapCluster, { point = "TOPRIGHT" }), "x and y are required")
assert(Mock:PlaceNative(MinimapCluster, { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -10, y = -30 }))
local point, relative, relativePoint, x, y = MinimapCluster:GetPoint()
assert(point == "TOPRIGHT" and relative == env.UIParent and relativePoint == "TOPRIGHT" and x == -10 and y == -30)
assert(MinimapCluster:GetNumPoints() == 1 and Layout:GetNativeOwner(MinimapCluster) == "Mock")
local refused, reason = Other:PlaceNative(MinimapCluster, { point = "CENTER", x = 0, y = 0 })
assert(not refused and reason:find("already placed by Mock", 1, true))
assert(#state.timers == 0, "the engine's own anchoring is not mistaken for Blizzard's")

-- After a loading screen Blizzard re-anchors through the Base methods.
MinimapCluster:ClearAllPointsBase()
MinimapCluster:SetPointBase("TOPRIGHT", env.UIParent, "TOPRIGHT", -4, -4)
runTimers()
point, relative, relativePoint, x, y = MinimapCluster:GetPoint()
assert(x == -10 and y == -30, "placed again after Blizzard moved it")
-- In combat a protected frame waits.
state.combat = true
MinimapCluster:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", -2, -2)
runTimers()
assert(select(4, MinimapCluster:GetPoint()) == -2)
endCombat()
assert(select(4, MinimapCluster:GetPoint()) == -10)
-- Release puts it where Blizzard last wanted it.
assert(Mock:ReleaseNative(MinimapCluster))
point, relative, relativePoint, x, y = MinimapCluster:GetPoint()
assert(point == "TOPRIGHT" and x == -2 and y == -2 and not Layout:GetNativeOwner(MinimapCluster))
assert(not Mock:ReleaseNative(MinimapCluster))
noWrites("native")

-- A frame on another anchor is captured from its screen edges.
local chat = systemFrame("ChatFrame1")
chat:SetPoint("BOTTOMLEFT", TargetFrame, "TOPLEFT", 4, 4)
rawset(chat, "left", 40); rawset(chat, "top", 300)
position = Layout:CaptureNativePosition(chat)
assert(position.point == "TOPLEFT" and position.relPoint == "BOTTOMLEFT" and position.x == 40 and position.y == 300)
assert(not Layout:CaptureNativePosition({}), "not a frame")

-- Edit Mode hand-off -----------------------------------------------------------
assert(callbacks["EditMode.Enter"] and callbacks["EditMode.Exit"], "Edit Mode callbacks registered at login")
Mock:HideBlizzard("player")
Mock:HideBlizzard("buffs")
Mock:PlaceNative(MinimapCluster, { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -10, y = -30 })
assert(Layout:SetUnlocked(true))
callbacks["EditMode.Enter"]()
assert(EditMode:IsActive() and state.fired[#state.fired] == true)
assert(not Layout:IsUnlocked(), "movers lock")
assert(not Layout:SetUnlocked(true), "movers stay locked while Edit Mode is open")
assert(PlayerFrame:GetParent() == env.UIParent, "unit frames show for Edit Mode")
assert(BuffFrame:GetParent() == hiddenParent, "other groups stay hidden")
assert(select(4, MinimapCluster:GetPoint()) == -2, "placed frames go back to Blizzard's spot")
-- Edit Mode moves the frame, then closes; positions return one frame later.
MinimapCluster:ClearAllPoints()
MinimapCluster:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", -50, -60)
callbacks["EditMode.Exit"]()
assert(EditMode:IsActive(), "waits for Blizzard's exit handlers")
runTimers()
assert(not EditMode:IsActive() and state.fired[#state.fired] == false)
assert(PlayerFrame:GetParent() == hiddenParent and select(4, MinimapCluster:GetPoint()) == -10)
Mock:ReleaseNative(MinimapCluster)
assert(select(4, MinimapCluster:GetPoint()) == -50, "Edit Mode's position is the new native one")
-- A quick close and reopen does not drop out of Edit Mode.
callbacks["EditMode.Enter"]()
callbacks["EditMode.Exit"]()
callbacks["EditMode.Enter"]()
runTimers()
assert(EditMode:IsActive())
callbacks["EditMode.Exit"]()
runTimers()
assert(not EditMode:IsActive())
noWrites("edit mode")

-- Turning the module off gives everything back --------------------------------
Mock:PlaceNative(MinimapCluster, { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -10, y = -30 })
assert(engine:SetModuleEnabled("Mock", false))
assert(PlayerFrame:GetParent() == env.UIParent and BuffFrame:GetParent() == env.UIParent)
assert(BuffFrame:IsEventRegistered("UNIT_AURA"))
assert(select(4, MinimapCluster:GetPoint()) == -50 and not Layout:GetNativeOwner(MinimapCluster))
assert(Other:PlaceNative(MinimapCluster, { point = "CENTER", x = 0, y = 0 }), "free for another module")
noWrites("module off")
-- /auro blizzard: by-hand checks, separate from modules' requests.
local function said(text)
    for _, line in ipairs(state.output) do if line:find(text, 1, true) then return true end end
end
env.SlashCmdList.AUROENGINE("blizzard")
assert(said("buffs [silence]: BuffFrame, DebuffFrame") and said("boss [park]: none on this client"))
env.SlashCmdList.AUROENGINE("blizzard hide all")
assert(PlayerFrame:GetParent() == hiddenParent and MainActionBar:GetParent() == hiddenParent)
assert(said("hid bags, bars, boss"))
env.SlashCmdList.AUROENGINE("blizzard")
assert(said("player [park]: PlayerFrame (hidden); hidden by /auro blizzard"))
env.SlashCmdList.AUROENGINE("blizzard restore all")
assert(PlayerFrame:GetParent() == env.UIParent and MainActionBar:GetParent() == env.UIParent)
assert(BuffFrame:IsEventRegistered("UNIT_AURA") and TargetFrameToT:GetParent() == TargetFrame)
env.SlashCmdList.AUROENGINE("blizzard hide nonsense")
assert(said("use /auro blizzard hide <group|all>"))
noWrites("command")
assert(#state.errors == 0, state.errors[1])

print("AuroEngine: Cleaner, native frames and Edit Mode hand-off passed")

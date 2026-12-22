-- M4b: capabilities, shared layout values, the bottom stack, screen-edge
-- insets, the click-frame registry, remembered window positions, /auro cpu
-- and /auro probe, each alone and through mock consumer modules.
local unpack = table.unpack or unpack
local client = dofile("dev/tests/support/client.lua")
local env = setmetatable({}, { __index = _G })
env._G = env
env.SlashCmdList = {}
env.GetUnitName = function() return "Test Character" end
env.IsLoggedIn = function() return false end
env.UnitClass = function() return "Mage", "MAGE" end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
local SECRET = setmetatable({}, { __tostring = function() return "SECRET VALUE" end })
env.issecretvalue = function(value) return value == SECRET end
local state = { output = {}, errors = {}, timers = {}, combat = false, now = 100, events = {} }
env.InCombatLockdown = function() return state.combat end
env.GetTime = function() return state.now end
env.time = function() return 1765000000 end
env.C_Timer = { After = function(_, fn) state.timers[#state.timers + 1] = fn end }
env.print = function(message) state.output[#state.output + 1] = message end
env.geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
env.hooksecurefunc = function(object, method, hook)
    local original = object[method]
    rawset(object, method, function(...)
        local result = { original(...) }
        hook(...)
        return unpack(result)
    end)
end
env.GetBuildInfo = function() return "1.16.1", "60001", "Mar 1 2026", 16001 end
-- Unit values: the target's health is restricted.
env.UnitExists = function(unit) return unit == "player" or unit == "target" end
env.UnitHealth = function(unit) if unit == "target" then return SECRET end return 5000 end
env.UnitHealthMax = function() return 5000 end
env.UnitPower = function() return 100 end
env.GetNumSpecGroups = function() return 2 end
env.C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end }
-- Addon memory and CPU.
local memory = { AuroEngine = 900, Planner = 120, Builder = 300 }
local cpu = { AuroEngine = 40, Planner = 75, Builder = 10 }
local cvars = { scriptProfile = "0" }
env.C_AddOns = { IsAddOnLoaded = function(name) return memory[name] ~= nil end }
env.GetCVar = function(name) return cvars[name] end
env.UpdateAddOnMemoryUsage = function() state.memoryUpdated = true end
env.UpdateAddOnCPUUsage = function() state.cpuUpdated = true end
env.GetAddOnMemoryUsage = function(name) return memory[name] end
env.GetAddOnCPUUsage = function(name) return cpu[name] end
env.ResetCPUUsage = function() state.cpuReset = true end

local created = client.install(env, { onCreate = function(frame, _, _, _, template)
    -- One template this client does not have.
    if template == "SecureGroupHeaderTemplate" then error("unknown template") end
end })
env.LibStub = dofile("dev/tests/support/libs.lua")(env).LibStub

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
local Layout, ClickFrames, UI = engine.Layout, engine.ClickFrames, engine.UI

local function runTimers()
    while #state.timers > 0 do
        local due = state.timers
        state.timers = {}
        for _, fn in ipairs(due) do fn() end
    end
end
local function said(text)
    for _, line in ipairs(state.output) do if line:find(text, 1, true) then return true end end
end
local function listen(event)
    engine:On(event, function(...) state.events[#state.events + 1] = { event, ... } end)
end
local function lastEvent() return state.events[#state.events] or {} end
for _, event in ipairs({ "CapabilityChanged", "LayoutShared", "BottomStackChanged", "InsetsChanged",
    "ClickFrameRegistered", "ClickFrameUnregistered" }) do listen(event) end

-- Validation of provides.
assert(not pcall(engine.RegisterModule, engine, "Bad", { setup = function() end, provides = { raidFrames = 0 } }))
assert(not pcall(engine.RegisterModule, engine, "Bad", { setup = function() end, provides = { "raidFrames" } }))
assert(not pcall(engine.RegisterModule, engine, "Bad", { setup = function() end, provides = true }))

-- Consumers: two that can build raid frames, one that cannot.
local function module(name, provides, enabled)
    return engine:RegisterModule(name, { setup = function() end, onEnable = function() end,
        onDisable = function() end, provides = provides, enabledByDefault = enabled })
end
local Builder = module("Builder", { raidFrames = 100, partyFrames = 100 })
local Planner = module("Planner", { raidFrames = 100 })
local Grid = module("Grid", { raidFrames = 50 }, false)
local Panel = module("Panel")
engine.events.scripts.OnEvent(engine.events, "ADDON_LOADED", "AuroEngine")
engine.events.scripts.OnEvent(engine.events, "PLAYER_LOGIN")
assert(Builder.active and Planner.active and not Grid.active and Panel.active and #state.errors == 0, state.errors[1])

-- Capabilities ----------------------------------------------------------------
assert(engine:GetProvider("raidFrames") == Builder, "equal weights: first name alphabetically")
assert(engine:OwnsCapability("Builder", "partyFrames") and Builder:OwnsCapability("raidFrames"))
assert(not Planner:OwnsCapability("raidFrames") and engine:GetProvider("nothing") == nil)
local capabilities = engine:GetCapabilities()
assert(#capabilities == 2 and capabilities[1] == "partyFrames" and capabilities[2] == "raidFrames")
-- Turning the owner off hands raid frames to the next provider, live.
state.events = {}
assert(engine:SetModuleEnabled("Builder", false))
assert(engine:GetProvider("raidFrames") == Planner and engine:GetProvider("partyFrames") == nil)
local changes = {}
for _, event in ipairs(state.events) do
    if event[1] == "CapabilityChanged" then changes[event[2]] = { event[3], event[4] } end
end
assert(changes.raidFrames[1] == "Planner" and changes.raidFrames[2] == "Builder")
assert(changes.partyFrames[1] == nil and changes.partyFrames[2] == "Builder")
-- A turned-off module never owns, even with the highest weight.
assert(engine:SetModuleEnabled("Planner", false))
assert(engine:GetProvider("raidFrames") == nil)
assert(engine:SetModuleEnabled("Grid", true) and engine:GetProvider("raidFrames") == Grid)
assert(engine:SetModuleEnabled("Builder", true) and engine:GetProvider("raidFrames") == Builder)
state.events = {}
assert(engine:SetModuleEnabled("Planner", true))
assert(engine:GetProvider("raidFrames") == Builder)
for _, event in ipairs(state.events) do assert(event[1] ~= "CapabilityChanged", "no change, no event") end

-- Shared values -----------------------------------------------------------------
assert(not pcall(Layout.Publish, Layout, "Panel", "not a name!", true))
assert(Panel:Publish("panelEdge", "TOP"))
assert(Layout:GetShared("panelEdge") == "TOP" and Layout:GetPublisher("panelEdge") == "Panel")
assert(lastEvent()[1] == "LayoutShared" and lastEvent()[2] == "panelEdge" and lastEvent()[3] == "TOP")
local refused, reason = Builder:Publish("panelEdge", "BOTTOM")
assert(not refused and reason:find("already published by Panel", 1, true) and Layout:GetShared("panelEdge") == "TOP")
local count = #state.events
assert(Panel:Publish("panelEdge", "TOP") and #state.events == count, "the same value fires nothing")
assert(Panel:Publish("panelEdge", nil) and Layout:GetShared("panelEdge") == nil)
assert(Builder:Publish("panelEdge", "BOTTOM"), "a cleared name is free")
assert(Builder:Publish("panelEdge", nil))

-- Bottom stack.
Builder:SetBottomStack(120)
assert(Layout:GetBottomStack() == 120 and lastEvent()[1] == "BottomStackChanged" and lastEvent()[2] == 120)
Planner:SetBottomStack(90)
assert(Layout:GetBottomStack() == 120)
count = #state.events
Planner:SetBottomStack(100)
assert(#state.events == count, "the highest did not change")
Builder:SetBottomStack(0)
assert(Layout:GetBottomStack() == 100 and lastEvent()[2] == 100)

-- Insets and native frames ----------------------------------------------------
local cluster = client.widget("Frame", "MinimapCluster", env.UIParent)
cluster:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, 0)
local buffs = client.widget("Frame", "BuffFrame", env.UIParent)
buffs:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", -200, -10)
local tracker = client.widget("Frame", "Tracker", env.UIParent)
tracker:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 20, 40)
assert(not pcall(Layout.SetInset, Layout, "Panel", "LEFT", 10))
Builder:PlaceNative(cluster, { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -10, y = -10 })
Panel:FollowInsets(buffs)
assert(select(5, buffs:GetPoint()) == -10, "no inset yet")
Panel:SetInset("TOP", 24)
assert(Layout:GetInset("TOP") == 24 and Layout:GetInset("BOTTOM") == 0)
assert(lastEvent()[1] == "InsetsChanged" and lastEvent()[2] == "TOP" and lastEvent()[3] == 24)
assert(select(5, cluster:GetPoint()) == -34, "a placed frame on the top edge moves down")
assert(select(5, buffs:GetPoint()) == -34, "a following frame moves down")
-- Blizzard re-anchors a following frame: its new spot is shifted too.
buffs:ClearAllPoints()
buffs:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", -220, -12)
runTimers()
assert(select(4, buffs:GetPoint()) == -220 and select(5, buffs:GetPoint()) == -36)
-- Bottom insets move bottom anchors up; frames nobody asked about stay.
Planner:SetInset("BOTTOM", 30)
Planner:PlaceNative(tracker, { point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = 20, y = 40 })
assert(select(5, tracker:GetPoint()) == 70)
-- The largest request per edge wins.
Builder:SetInset("TOP", 16)
assert(Layout:GetInset("TOP") == 24)
Panel:SetInset("TOP", nil)
assert(Layout:GetInset("TOP") == 16 and select(5, cluster:GetPoint()) == -26)
-- Edit Mode shows Blizzard's own spot.
engine.EditMode:Set(true)
assert(select(5, buffs:GetPoint()) == -12 and select(5, cluster:GetPoint()) == 0)
engine.EditMode:Set(false)
runTimers()
assert(select(5, buffs:GetPoint()) == -28 and select(5, cluster:GetPoint()) == -26)
-- Stopping gives the frame back at Blizzard's position.
assert(Panel:StopFollowingInsets(buffs) and select(5, buffs:GetPoint()) == -12)
assert(not Panel:StopFollowingInsets(buffs))

-- Turning a module off clears its values, insets and frames.
Panel:Publish("panelClock", true)
Panel:SetInset("TOP", 40)
Panel:FollowInsets(buffs)
assert(select(5, buffs:GetPoint()) == -52)
assert(engine:SetModuleEnabled("Panel", false))
assert(Layout:GetShared("panelClock") == nil and Layout:GetPublisher("panelClock") == nil)
assert(Layout:GetInset("TOP") == 16 and select(5, buffs:GetPoint()) == -12)
assert(engine:SetModuleEnabled("Planner", false))
assert(Layout:GetInset("BOTTOM") == 0 and Layout:GetBottomStack() == nil and select(5, tracker:GetPoint()) == 40)

-- Click frames ------------------------------------------------------------------
local button = client.widget("Button", "AuroFramesPlayer")
local plain = { GetName = function() return "Plain" end }
assert(not ClickFrames:Register("Builder", plain), "needs secure attributes")
assert(not pcall(ClickFrames.Register, ClickFrames, "", button))
assert(Builder:RegisterClickFrame(button) and ClickFrames:IsRegistered(button))
assert(lastEvent()[1] == "ClickFrameRegistered" and lastEvent()[2] == button and lastEvent()[3] == "Builder")
assert(Builder:RegisterClickFrame(button), "registering twice is fine")
local taken, why = Grid:RegisterClickFrame(button)
assert(not taken and why:find("already registered by Builder", 1, true))
assert(not Grid:UnregisterClickFrame(button), "only the owner unregisters")
local seen = 0
ClickFrames:Each(function(frame, owner)
    seen = seen + 1
    assert(frame == button and owner == "Builder")
    ClickFrames:Unregister("Builder", frame)
end)
assert(seen == 1 and not ClickFrames:IsRegistered(button) and lastEvent()[1] == "ClickFrameUnregistered")
Builder:RegisterClickFrame(button)
local forbidden = client.widget("Button")
rawset(forbidden, "IsForbidden", function() return true end)
assert(not Builder:RegisterClickFrame(forbidden))
assert(engine:SetModuleEnabled("Builder", false) and ClickFrames:Count() == 0, "a module off takes its frames")
-- Frames are held weakly.
Grid:RegisterClickFrame(client.widget("Button"))
assert(ClickFrames:Count() == 1)
state.events = {} -- the event log holds the frame too
collectgarbage()
collectgarbage()
assert(ClickFrames:Count() == 0, "a dropped frame is not kept alive")

-- Window positions --------------------------------------------------------------
local window = UI.Window("AuroTestWindow", 300, 200, "Test")
local saved = {}
UI.RememberPosition(window, saved)
assert(window:GetPoint() == "CENTER" and select(4, window:GetPoint()) == nil)
window.scale = 1
window.centerX, window.centerY = 1060, 600
env.UIParent.centerX, env.UIParent.centerY = 960, 540
window.scripts.OnDragStop(window)
assert(saved.x == 100 and saved.y == 60)
local point, relative, relativePoint, x, y = window:GetPoint()
assert(point == "CENTER" and relative == env.UIParent and x == 100 and y == 60)
-- A scaled window keeps its own units.
window.scale = 2
window.centerX, window.centerY = 530, 300
window.scripts.OnDragStop(window)
assert(saved.x == 50 and saved.y == 30)
-- A profile switch hands it another table.
local other = { x = -5, y = 7 }
UI.RememberPosition(window, other)
window:Hide()
window:Show()
assert(select(4, window:GetPoint()) == -5 and select(5, window:GetPoint()) == 7)
assert(not pcall(UI.RememberPosition, window, nil))

-- /auro cpu ---------------------------------------------------------------------
engine:SetModuleEnabled("Builder", true)
engine:SetModuleEnabled("Planner", true)
state.output = {}
env.SlashCmdList.AUROENGINE("cpu")
assert(state.memoryUpdated and not state.cpuUpdated)
assert(said("AuroEngine: 900 KB") and said("Builder: 300 KB") and said("Planner: 120 KB"))
assert(not said("Grid:"), "modules whose addon is not loaded are left out")
assert(said("total 1320 KB. CPU needs /console scriptProfile 1"))
-- Heaviest memory first without the profiler.
local rows = select(2, engine.Performance:Report())
assert(rows[1].name == "AuroEngine" and rows[2].name == "Builder")
state.output = {}
env.SlashCmdList.AUROENGINE("cpu reset")
assert(said("CPU profiling is off") and not state.cpuReset)
cvars.scriptProfile = "1"
env.SlashCmdList.AUROENGINE("cpu reset")
assert(state.cpuReset and said("CPU counters reset"))
state.now = 160
state.output = {}
env.SlashCmdList.AUROENGINE("cpu")
assert(said("performance over the last 60 s") and said("Planner: 120 KB, 75 ms CPU"))
assert(said("total 1320 KB, 125 ms CPU"))
rows = select(2, engine.Performance:Report())
assert(rows[1].name == "Planner", "heaviest CPU first")

-- /auro probe -------------------------------------------------------------------
state.output = {}
-- A saved log, as in game (this harness does not start the log).
local wasPersistent = engine.Log.persistent
engine.Log.persistent, env.AuroEngineLog = true, { entries = {} }
env.SlashCmdList.AUROENGINE("probe")
local share = env.AuroEngineShare
assert(share and share:IsShown() and share.title:GetText() == "AuroUI probe")
assert(share.text == share.lines.edit and share.box:IsShown() and not share.line:IsShown(), "lines get the large box")
local report = table.concat(share.lines.parts)
local function reported(text) return report:find(text, 1, true) ~= nil end
assert(reported("Client 1.16.1 build 60001, interface 16001"))
assert(reported("[yes] hooksecurefunc") and reported("[ no] C_DamageMeter"))
assert(reported("[yes] SecureActionButtonTemplate") and reported("[ no] SecureGroupHeaderTemplate"))
assert(reported("[ no] Secure snippets run (SecureHandlerExecute)"), "no snippet runner in the test client")
assert(reported("target: UnitHealth restricted"), "restricted values are named, not shown")
assert(not reported("SECRET VALUE"))
assert(reported("player: UnitHealth 5000"))
assert(reported("Talent groups: 2, active: 1") and reported("AuroUI uses: talent:1"))
assert(reported("buffs [silence]: no BuffFrame, no DebuffFrame") and reported("player [park]: no PlayerFrame"))
assert(reported("capability raidFrames: Builder") and reported("Grid: ready, on"))
assert(reported("== Click casting ==") and reported("ClickCastHeader: none"), "the click casting area (M8)")
assert(reported("== Minimap ==") and reported("[ no] MinimapCluster.ZoneTextButton"), "the minimap area (M9)")
assert(said("probe done"))
assert(engine.ace.global.probe == nil, "the probe is not kept in the settings")
assert(engine.Log.persistent and (env.AuroEngineLog.probe and env.AuroEngineLog.probe.text == report),
    "the last probe is kept with the saved log")
engine.Log.persistent, env.AuroEngineLog = wasPersistent, nil
-- In combat the templates are skipped (creating frames could be blocked).
state.combat = true
local lines = engine.Probe:Build()
state.combat = false
assert(table.concat(lines, "\n"):find("Skipped in combat", 1, true))
-- HoTs and DoTs: your own casts are noted, others' are not, and a
-- restricted target name is named, not shown.
local text = table.concat(lines, "\n")
assert(text:find("== HoTs and DoTs ==", 1, true) and text:find("No casts noted yet", 1, true))
local watcher = engine.Probe.castWatcher
local onEvent = watcher:GetScript("OnEvent")
onEvent(watcher, "UNIT_SPELLCAST_SENT", "party1", "Someone", "cast-0", 774)
onEvent(watcher, "UNIT_SPELLCAST_SENT", "player", SECRET, "cast-1", 774)
onEvent(watcher, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 774)
assert(#engine.Probe.casts == 2, "only your own casts")
text = table.concat(engine.Probe:HotLines(), "\n")
assert(text:find("SENT spell 774, target restricted", 1, true) and text:find("SUCCEEDED spell 774", 1, true))
assert(text:find("Spell 774 ", 1, true) and not text:find("SECRET VALUE", 1, true))
assert(#state.errors == 0, state.errors[1])

print("AuroEngine: capabilities, shared values, insets, click frames, window positions, cpu and probe passed")

-- AuroEngine M2b platform: diagnostics log, protected calls, the module event
-- and timer service, enable/disable lifecycle, declarative settings, version
-- check and the matching commands.
local loadLibs = dofile("dev/tests/support/libs.lua")

local function start(options)
    options = options or {}
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.AuroEngineDB = options.saved
    env.AuroEngineLog = options.log
    env.SlashCmdList = {}
    local state = { combat = false, output = {}, errors = {}, frames = {}, timers = {}, now = 0,
        meta = options.meta or {}, unknown = { NOT_AN_EVENT = true } }

    local function newFrame()
        local frame = { events = {} }
        function frame:RegisterEvent(event)
            if state.unknown[event] then error("Attempt to register unknown event " .. event) end
            self.events[event] = true
        end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:SetScript(_, handler) self.handler = handler end
        function frame:Hide() end
        state.frames[#state.frames + 1] = frame
        return frame
    end
    env.CreateFrame = newFrame

    -- Timers that run only when the test advances the clock.
    local function addTimer(delay, fn, interval)
        local timer = { at = state.now + delay, fn = fn, interval = interval }
        function timer:Cancel() self.cancelled = true end
        function timer:IsCancelled() return self.cancelled == true end
        state.timers[#state.timers + 1] = timer
        return timer
    end
    env.C_Timer = {
        After = function(delay, fn) addTimer(delay, fn) end,
        NewTimer = function(delay, fn) return addTimer(delay, fn) end,
        NewTicker = function(delay, fn) return addTimer(delay, fn, delay) end,
    }
    function state.advance(seconds)
        local target = state.now + seconds
        while true do
            local nextTimer
            for _, timer in ipairs(state.timers) do
                if not timer.cancelled and timer.at <= target and (not nextTimer or timer.at < nextTimer.at) then
                    nextTimer = timer
                end
            end
            if not nextTimer then break end
            state.now = nextTimer.at
            if nextTimer.interval then
                nextTimer.at = nextTimer.at + nextTimer.interval
            else
                nextTimer.cancelled = true
            end
            nextTimer.fn(nextTimer)
        end
        state.now = target
    end

    env.print = function(message) state.output[#state.output + 1] = message end
    state.handler = function(err) state.errors[#state.errors + 1] = err end
    env.geterrorhandler = function() return state.handler end
    env.seterrorhandler = function(handler) state.handler = handler end
    env.InCombatLockdown = function() return state.combat end
    env.IsLoggedIn = function() return false end
    env.C_AddOns = {
        IsAddOnLoaded = function() return false end,
        GetAddOnMetadata = function(addon, field)
            if field == "Version" then return state.meta[addon] end
        end,
    }
    env.GetNumSpecGroups = function() return nil end
    env.C_SpecializationInfo = { GetActiveSpecGroup = function() return nil end }
    env.debugstack = function() return "stack line" end
    env.date = function() return "2026-01-01 00:00:00" end
    local libs = loadLibs(env, { name = "Test Character" })
    env.LibStub = libs.LibStub

    local engine = {}
    for _, file in ipairs(dofile("dev/tests/support/engine-files.lua")) do
        local chunk
        if setfenv then
            chunk = assert(loadfile("AuroEngine/" .. file .. ".lua"))
            setfenv(chunk, env)
        else
            chunk = assert(loadfile("AuroEngine/" .. file .. ".lua", "t", env))
        end
        chunk("AuroEngine", engine)
    end
    state.logout = libs.logout
    -- These frames are bare event frames, too plain for windows: the welcome
    -- is tested in engine.lua.
    engine.Welcome.ShowIfNew = function() end
    -- Every frame registered for an event receives it, as in the client.
    function state.fire(event, ...)
        for _, frame in ipairs(state.frames) do
            if frame.events[event] and frame.handler then frame.handler(frame, event, ...) end
        end
    end
    function state.login()
        state.fire("ADDON_LOADED", "AuroEngine")
        state.fire("PLAYER_LOGIN")
    end
    function state.last() return state.output[#state.output] or "" end
    function state.said(text)
        for _, line in ipairs(state.output) do
            if line:find(text, 1, true) then return true end
        end
        return false
    end
    return env, engine, state
end

-- Diagnostics log ----------------------------------------------------------------
local env, engine, state = start()
local Log = engine.Log
assert(not Log.ready)
Log:Warn("AuroEarly", "early", "Written before the log loaded.")
state.login()
assert(Log.ready and Log.persistent and env.AuroEngineLog.session == 1 and env.AuroEngineLog.schema == 1)
assert(Log.capture == "error handler" and state.handler == Log.handler)
local early
for _, entry in ipairs(Log.entries) do
    if entry.module == "AuroEarly" then early = entry end
end
assert(early and early.level == "warn" and early.session == 1)

-- Repeats are counted, not duplicated; debug entries need debug mode.
local before = #Log.entries
Log:Error("AuroTest", "boom", "Same failure.")
Log:Error("AuroTest", "boom", "Same failure.")
assert(#Log.entries == before + 1 and Log.entries[#Log.entries].count == 2)
assert(Log:Debug("AuroTest", "noise", "hidden") == false)
Log.debug = true
assert(Log:Debug("AuroTest", "noise", "shown"))
Log.debug = nil
assert(not pcall(Log.Write, Log, "fatal", "AuroTest", "x", "y"))

-- Long text is cut, colour codes removed, and non-text is marked.
Log:Warn("AuroTest", "long", "|cffff0000red|r " .. string.rep("x", 2000))
local long = Log.entries[#Log.entries]
assert(#long.message == 768 and long.message:sub(1, 4) == "red ")
Log:Warn("AuroTest", "table", {})
assert(Log.entries[#Log.entries].message == "[unavailable]")

-- Errors from Auro files reaching the client handler are captured once.
state.handler("Interface/AddOns/AuroFrames/Core.lua:10: attempt to index nil")
local captured = Log.entries[#Log.entries]
assert(captured.module == "AuroFrames" and captured.event == "lua.error" and captured.stack == "stack line")
assert(state.errors[#state.errors]:find("attempt to index nil", 1, true))
local count = #Log.entries
-- Another addon's gets one line that names it, without its stack.
state.handler("Interface/AddOns/OtherAddon/Core.lua:1: not ours")
local other = Log.entries[#Log.entries]
assert(#Log.entries == count + 1 and other.module == "Other" and other.level == "warn" and other.stack == ""
    and other.message == "OtherAddon: Interface/AddOns/OtherAddon/Core.lua:1: not ours")
state.handler("Interface/AddOns/OtherAddon/Core.lua:1: not ours")
assert(#Log.entries == count + 1 and Log.entries[#Log.entries].count == 2, "a repeat is counted")
for i = 1, 9 do state.handler("Interface/AddOns/LoopAddon/Core.lua:1: loop " .. i) end
assert(#Log.entries == count + 1 + Log.maxPerOther, "one addon cannot fill the log")
assert(Log:Report("Other"):find("OtherAddon: ", 1, true) and not Log:Report("Other"):find("AuroFrames", 1, true))

-- Protect reports once (log and client handler) and lets the caller continue.
local errorsBefore = #state.errors
assert(engine:Protect("AuroTest", "work", function() error("protected failure", 0) end) == false)
assert(#state.errors == errorsBefore + 1 and state.errors[#state.errors] == "protected failure")
local protected = Log.entries[#Log.entries]
assert(protected.module == "AuroTest" and protected.event == "work" and protected.count == 1)
local ok, a, b = engine:Protect("AuroTest", "work", function(x, y) return x + 1, y end, 1, nil)
assert(ok == true and a == 2 and b == nil)

-- The report filters by level and module, newest first.
local errorsOnly = Log:Report("error")
assert(errorsOnly:find("protected failure", 1, true) and not errorsOnly:find("Written before", 1, true))
assert(Log:Report("AuroEarly"):find("Written before", 1, true))
assert(Log:Report():find("Nothing is uploaded", 1, true))
assert(Log:Count("error") >= 3)

-- Routine entries are pruned before warnings and errors.
Log.maxEntries = 6
for i = 1, 10 do Log:Action("AuroTest", "routine", "step " .. i) end
assert(#Log.entries == 6)
local errorsKept = 0
for _, entry in ipairs(Log.entries) do
    if entry.level == "error" then errorsKept = errorsKept + 1 end
end
assert(errorsKept >= 3)
for _, entry in ipairs(Log.entries) do assert(entry.module ~= "Other", "other addons' go before AuroUI's own") end
Log.maxEntries = 500

-- Every module's start shares one entry a session.
local starts, listed = 0, nil
Log:Started("AuroOne", true)
Log:Started("AuroTwo", false)
for _, entry in ipairs(Log.entries) do
    if entry.event == "modules.started" then starts, listed = starts + 1, entry.message end
end
assert(starts == 1 and listed:find("AuroOne, AuroTwo (off).", 1, true), listed)

-- One in Blizzard's code or a secure snippet names no addon and is kept as a
-- warning; one another addon had a part in goes under Other. At most 20 a session.
count = #Log.entries
state.handler("Invalid frame handle")
local clientError = Log.entries[#Log.entries]
assert(#Log.entries == count + 1 and clientError.module == "Client" and clientError.level == "warn"
    and clientError.message == "Invalid frame handle" and clientError.context)
state.handler("Interface/AddOns/Blizzard_ActionBar/StatusTrackingManager.lua:228: attempt to call a nil value")
assert(#Log.entries == count + 2)
local plainStack = env.debugstack
env.debugstack = function() return "[Interface/AddOns/OtherAddon/Hooks.lua]:4: in function 'x'" end
state.handler("Interface/AddOns/Blizzard_ActionBar/Other.lua:1: set off by OtherAddon")
env.debugstack = plainStack
other = table.remove(Log.entries)
assert(#Log.entries == count + 2 and other.module == "Other" and other.message:find("^OtherAddon: "), "another addon's stack")
state.handler("Interface/AddOns/Blizzard_UnitPopupShared/Mixins.lua:2: secret number (execution tainted by 'OtherAddon')")
other = table.remove(Log.entries)
assert(#Log.entries == count + 2 and other.module == "Other" and other.message:find("^OtherAddon: "), "another addon's taint")
-- The client can hide the stack: the error is kept, the stack is not read.
local isSecret, hidden = engine.IsSecret, "[Interface/AddOns/OtherAddon/Hidden.lua]:1: in function 'x'"
engine.IsSecret = function(value) return value == hidden or isSecret(value) end
env.debugstack = function() return hidden end
state.handler("hidden stack")
env.debugstack, engine.IsSecret = plainStack, isSecret
assert(#Log.entries == count + 3 and Log.entries[#Log.entries].message == "hidden stack"
    and Log.entries[#Log.entries].stack == "[restricted]")
-- A failure while recording is noted, and the next error is still captured.
local captureClient = Log.CaptureClient
Log.CaptureClient = function() error("cannot record", 0) end
state.handler("lost error")
Log.CaptureClient = captureClient
assert(Log.entries[#Log.entries].event == "log.failed" and Log.entries[#Log.entries].message == "cannot record")
table.remove(Log.entries)
state.handler("after a failure")
assert(#Log.entries == count + 4 and Log.entries[#Log.entries].message == "after a failure", "capture goes on")
for i = 1, 30 do state.handler("snippet error " .. i) end
assert(#Log.entries == count + 20, "at most 20 client errors a session")
state.handler("Invalid frame handle")
assert(#Log.entries == count + 20 and Log.entries[#Log.entries].count == 2, "a known one is still counted")

-- /auro bug: the player's words, what was going on, and a screenshot. The
-- words stay out of the self-check that says the command ran.
local screenshots = 0
env.Screenshot = function() screenshots = screenshots + 1 end
env.SlashCmdList.AUROENGINE("bug  Trade chat is empty |cffff0000now|r ")
local note = Log.entries[#Log.entries]
for _, entry in ipairs(Log.entries) do if entry.event == "bug.note" then note = entry end end
assert(note.module == "Player" and note.message == "#1 Trade chat is empty now" and note.context, note.message)
assert(screenshots == 0 and state.said("noted, with a screenshot"))
state.advance(1)
assert(screenshots == 1)
for key in pairs(engine.Checks:Store()) do assert(not key:lower():find("trade", 1, true), key) end
env.SlashCmdList.AUROENGINE("bug")
assert(screenshots == 1 and state.last():find("use /auro bug", 1, true))
env.Screenshot = nil
env.SlashCmdList.AUROENGINE("bug again")
assert(state.last():find("noted. It is saved", 1, true), state.last())

-- Blocked actions are logged and reported once per action.
state.fire("ADDON_ACTION_BLOCKED", "AuroFrames", "UnitFrame:Show()")
state.fire("ADDON_ACTION_BLOCKED", "AuroFrames", "UnitFrame:Show()")
state.fire("ADDON_ACTION_BLOCKED", "OtherAddon", "Thing()")
local blockedPrints = 0
for _, line in ipairs(state.output) do
    if line:find("blocked an action", 1, true) then blockedPrints = blockedPrints + 1 end
end
assert(blockedPrints == 1 and Log.entries[#Log.entries - 1].count == 2)
other = Log.entries[#Log.entries]
assert(other.module == "Other" and other.event == "taint.blocked" and other.message:find("OtherAddon: Thing() was blocked", 1, true),
    "another addon's blocked action is named, not printed")

-- The log survives a reload and starts a new session.
state.fire("PLAYER_LOGOUT")
local savedLog = env.AuroEngineLog
local env2, engine2 = start({ log = savedLog })
local _, _, state2 = env2, engine2, nil
env2, engine2, state2 = start({ log = savedLog })
state2.login()
assert(engine2.Log.persistent and engine2.Log.session == 2 and env2.AuroEngineLog == savedLog)
assert(engine2.Log:Report():find("protected failure", 1, true))

-- A damaged log is left alone; this session is kept in memory.
local damaged = { schema = 1, session = 3, entries = { { level = "error" } } }
env2, engine2, state2 = start({ log = damaged })
state2.login()
assert(not engine2.Log.persistent and engine2.Log.storageError and env2.AuroEngineLog == damaged)
assert(#damaged.entries == 1 and state2.said("diagnostics log could not be read"))
env2, engine2, state2 = start({ log = "broken" })
state2.login()
assert(not engine2.Log.persistent and env2.AuroEngineLog == "broken")

-- BugGrabber is observed, never replaced.
env2, engine2, state2 = start()
local grabbed
env2.BugGrabber = { RegisterCallback = function(owner, name, fn) grabbed = { owner = owner, name = name, fn = fn } end }
state2.login()
assert(engine2.Log.capture == "BugGrabber" and grabbed.name == "BugGrabber_BugGrabbed")
assert(state2.handler ~= engine2.Log.handler)
grabbed.fn(nil, { message = "Interface/AddOns/AuroBars/Core.lua:3: grabbed", stack = "bug stack" })
local bug = engine2.Log.entries[#engine2.Log.entries]
assert(bug.module == "AuroBars" and bug.stack == "bug stack")

-- Problems carry what was happening and the steps before them -------------------
env2, engine2, state2 = start({ log = { schema = 1, session = 4, entries = {}, client = "1.0 / 1" } })
env2.GetBuildInfo = function() return "1.1", "2", "", 16001 end
state2.login()
Log = engine2.Log
local function lastEvent(event)
    for i = #Log.entries, 1, -1 do
        if Log.entries[i].event == event then return Log.entries[i] end
    end
end
-- A new client build is recorded once, as the first suspect.
assert(lastEvent("client.changed").message:find("from 1.0 / 1 to 1.1 / 2", 1, true))
assert(env2.AuroEngineLog.client == "1.1 / 2")
engine2:Fire("SkinChanged")
engine2:Fire("ProfileChanged", "Test Character - Realm")
Log:Note("AuroBars", "paged to 2")
Log:Note("AuroBars", "paged to 2")
Log:Error("AuroBars", "paging", "Bar page failed.")
local failed = Log.entries[#Log.entries]
assert(failed.context:find("out of combat", 1, true) and failed.context:find("on: ", 1, true))
assert(failed.trail:find("AuroEngine: SkinChanged", 1, true) and failed.trail:find("AuroBars: paged to 2", 1, true))
assert(not failed.trail:find("Test Character", 1, true))
local _, repeats = failed.trail:gsub("paged to 2", "")
assert(repeats == 1)
Log:Warn("AuroBars", "slow", "Took long.")
assert(Log.entries[#Log.entries].context ~= nil and Log.entries[#Log.entries].trail == nil)
local report = Log:Report("error")
assert(report:find("\nWhile: [^\n]*out of combat") and report:find("Steps before it:", 1, true))
-- The trail keeps only the latest steps.
for i = 1, 30 do Log:Note("AuroTest", "step " .. i) end
assert(#Log.trail == Log.maxTrail and Log.trail[#Log.trail]:find("step 30", 1, true))

-- Facts that stay true are written once.
assert(Log:Once("warn", "AuroMaps", "api.missing", "C_Map.Gone is missing.") == true)
assert(Log:Once("warn", "AuroMaps", "api.missing", "C_Map.Gone is missing.") == false)

-- Errors name the addon by path, prefix or taint.
assert(Log:Source("Interface/AddOns/AuroChat/Dock.lua:4: x") == "AuroChat")
assert(Log:Source("AuroPlates: bad plate") == "AuroPlates")
assert(Log:Source("Action was blocked; tainted by 'AuroFrames'") == "AuroFrames")
assert(Log:Source("Interface/AddOns/Other/x.lua:1: y") == nil and Log:Source({}) == nil)

-- A module stuck in new failures cannot push everything else out.
Log.maxPerModule = 3
for i = 1, 6 do Log:Warn("AuroFlood", "loop", "failure " .. i) end
local flood, kept = 0, 0
for _, entry in ipairs(Log.entries) do
    if entry.module == "AuroFlood" then
        if entry.event == "log.flood" then flood = flood + 1 else kept = kept + 1 end
    end
end
assert(kept == 3 and flood == 1)
assert(Log:Warn("AuroFlood", "loop", "failure 7") == false)
Log.maxPerModule = 40

-- A failing engine listener is logged under its addon; the others still run.
local heard = false
engine2:On("TestEvent", function() error("Interface/AddOns/AuroTips/Tip.lua:9: listener broke", 0) end)
engine2:On("TestEvent", function(value) heard = value end)
engine2:Fire("TestEvent", 7)
assert(heard == 7)
local broken = lastEvent("on:TestEvent")
assert(broken and broken.module == "AuroTips" and broken.level == "error")

-- Detailed logging is saved with the log.
assert(engine2.Log:SetDebug(true) == true and env2.AuroEngineLog.debug == true)
assert(Log:Debug("AuroTest", "detail", "kept"))
assert(engine2.Log:SetDebug(false) == false and env2.AuroEngineLog.debug == nil)

-- A saved entry with a damaged extra field makes the log unreadable.
local copy = {}
for key, value in pairs(failed) do copy[key] = value end
copy.context = 5
env2, engine2, state2 = start({ log = { schema = 1, session = 5, entries = { copy } } })
state2.login()
assert(not engine2.Log.persistent)
copy.context = string.rep("x", 300)
env2, engine2, state2 = start({ log = { schema = 1, session = 5, entries = { copy } } })
state2.login()
assert(not engine2.Log.persistent)
copy.context = "fine"
env2, engine2, state2 = start({ log = { schema = 1, session = 5, entries = { copy } } })
state2.login()
assert(engine2.Log.persistent)

-- The bug report: module checks (with each module's selfTest), missing APIs
-- and events, and this session's problems.
env2, engine2, state2 = start()
state2.login()
env2.C_Present = { Works = function() end }
engine2.UsedAPIs = { AuroTest = { "C_Present.Works", "C_Absent.Gone" } }
engine2:RegisterModule("AuroChecked", {
    setup = function() end, onDisable = function() end,
    selfTest = function(add) add("pass", "bars built"); add("warn", "no page driver") end,
})
local checkedHandle = engine2:RegisterModule("AuroBroken", {
    setup = function() end, onDisable = function() end, selfTest = function() error("self-test broke", 0) end,
})
checkedHandle:RegisterEvent("NOT_AN_EVENT", function() end)
engine2:RegisterModule("AuroOff", { setup = function() end, onDisable = function() end, enabledByDefault = false })
assert(not pcall(engine2.RegisterModule, engine2, "AuroBad", { setup = function() end, selfTest = true }))
-- A development build opens no channel at login; open it as a release would.
assert(table.concat((engine2.Diagnostics:CheckModules()), "\n"):find("No version answers: this build has no release number", 1, true))
engine2:AskVersions()
local lines, warnings, failures = engine2.Diagnostics:CheckModules()
local checks = table.concat(lines, "\n")
assert(checks:find("[ ok ] AuroChecked: bars built", 1, true) and checks:find("[warn] AuroChecked: no page driver", 1, true))
assert(checks:find("[FAIL] AuroBroken: its self-test failed", 1, true))
assert(checks:find("[ ok ] AuroOff: AuroOff is turned off.", 1, true))
-- The engine's own checks come first: versions and the message channel (this
-- test client cannot register addon message prefixes, so the channel fails).
assert(checks:find("[ ok ] AuroEngine: 4 addon(s) match AuroEngine unknown.", 1, true))
assert(checks:find("[FAIL] AuroEngine: AuroUI's message channel did not open (Addon message prefix registration failed.)",
    1, true))
assert(warnings == 1 and failures == 2)
local missing = engine2.Diagnostics:MissingAPIs()
assert(#missing == 1 and missing[1].addon == "AuroTest" and missing[1].api == "C_Absent.Gone")
local text = engine2.Diagnostics:BuildReport()
assert(text:find("== Modules ==", 1, true) and text:find("AuroTest: C_Absent.Gone", 1, true))
assert(text:find("AuroBroken: NOT_AN_EVENT", 1, true) and text:find("self-test broke", 1, true))
assert(text:find("Now: ", 1, true) and text:find("on: Checked Broken", 1, true))
local shown
engine2.UI.ShowShare = function(_, options) shown = options end
env2.SlashCmdList.AUROENGINE("report")
assert(shown and shown.title == "AuroUI bug report" and shown.text:find("== Problems this session ==", 1, true))

-- The list of client APIs the probe checks matches the code.
local usage = assert(loadfile("dev/tools/api-usage.lua"))("module")
assert(usage.current() == usage.build(), "AuroEngine/ProbeAPIs.lua is out of date; run dev/tools/api-usage.lua write")

-- Events and timers ----------------------------------------------------------------
env, engine, state = start()
local calls = {}
local function record(name) return function(...) calls[#calls + 1] = { name = name, ... } end end
local probe, other
probe = engine:RegisterModule("AuroProbe", {
    defaults = { size = 10 },
    setup = function() calls[#calls + 1] = { name = "setup" } end,
    onEnable = function()
        calls[#calls + 1] = { name = "enable" }
        probe:RegisterEvent("PLAYER_TARGET_CHANGED", function() error("probe handler failed", 0) end)
        probe:RegisterUnitEvent("UNIT_HEALTH", { "player", "target" }, record("health"))
    end,
    onDisable = function() calls[#calls + 1] = { name = "disable" } end,
    onProfile = function() end,
})
other = engine:RegisterModule("AuroOther", {
    setup = function() end,
    onEnable = function() other:RegisterEvent("PLAYER_TARGET_CHANGED", record("other target")) end,
    onDisable = function() end,
    onProfile = function() end,
})
local fired = {}
engine:On("ModuleEnabled", function(name) fired[#fired + 1] = "on:" .. name end)
engine:On("ModuleDisabled", function(name) fired[#fired + 1] = "off:" .. name end)
state.login()
assert(calls[1].name == "setup" and calls[2].name == "enable" and probe.active and probe:IsEnabled())
assert(table.concat(fired, ",") == "on:AuroProbe,on:AuroOther")
assert(engine:CountEventHandlers("PLAYER_TARGET_CHANGED") == 2)

-- One failing handler does not stop the others; the failure names its module.
local errorsBefore2 = #state.errors
state.fire("PLAYER_TARGET_CHANGED")
assert(calls[#calls].name == "other target" and #state.errors == errorsBefore2 + 1)
assert(engine.Log.entries[#engine.Log.entries].module == "AuroProbe")
assert(engine.Log.entries[#engine.Log.entries].event == "PLAYER_TARGET_CHANGED")

-- Unit events only reach the listed units, and the event name comes first.
local count2 = #calls
state.fire("UNIT_HEALTH", "focus")
assert(#calls == count2)
state.fire("UNIT_HEALTH", "target")
assert(calls[#calls].name == "health" and calls[#calls][1] == "UNIT_HEALTH" and calls[#calls][2] == "target")

-- Unknown events are refused without an error; bad arguments are errors.
assert(probe:RegisterEvent("NOT_AN_EVENT", function() end) == false)
assert(engine.missingEvents.AuroProbe.NOT_AN_EVENT == true)
assert(engine:CountEventHandlers("NOT_AN_EVENT") == 0)
assert(not pcall(probe.RegisterEvent, probe, "", function() end))
assert(not pcall(probe.RegisterEvent, probe, "PLAYER_LOGOUT", "no"))
assert(not pcall(probe.RegisterUnitEvent, probe, "UNIT_POWER_UPDATE", { 4 }, function() end))

-- Re-registering replaces the handler; unregistering removes only this module's.
probe:RegisterEvent("PLAYER_TARGET_CHANGED", record("probe target"))
assert(engine:CountEventHandlers("PLAYER_TARGET_CHANGED") == 2)
state.fire("PLAYER_TARGET_CHANGED")
assert(calls[#calls - 1].name == "other target" and calls[#calls].name == "probe target")
other:UnregisterEvent("PLAYER_TARGET_CHANGED")
assert(engine:CountEventHandlers("PLAYER_TARGET_CHANGED") == 1)

-- A one-shot timer.
local afterRan = 0
probe:After(2, function() afterRan = afterRan + 1 end)
state.advance(1)
assert(afterRan == 0)
state.advance(1)
assert(afterRan == 1)
state.advance(5)
assert(afterRan == 1)

-- A ticker that sleeps when it returns false and wakes when called again.
local ticks = 0
local function tick()
    ticks = ticks + 1
    if ticks % 3 == 0 then return false end
end
probe:Ticker("poll", 1, tick)
assert(probe:IsTicking("poll"))
state.advance(5)
assert(ticks == 3 and not probe:IsTicking("poll"))
probe:Ticker("poll", 1, tick)
probe:Ticker("poll", 1, tick)
state.advance(1)
assert(ticks == 4 and probe:IsTicking("poll"))
probe:StopTicker("poll")
state.advance(5)
assert(ticks == 4 and not probe:IsTicking("poll"))

-- A ticker that errors stops instead of reporting every second.
local errorsBefore3 = #state.errors
probe:Ticker("bad", 1, function() error("tick failed", 0) end)
state.advance(5)
assert(#state.errors == errorsBefore3 + 1 and not probe:IsTicking("bad"))

-- Coalesce collapses a burst into one run with the latest function.
local coalesced = {}
probe:Coalesce("refresh", function() coalesced[#coalesced + 1] = "first" end, 0.1)
probe:Coalesce("refresh", function() coalesced[#coalesced + 1] = "second" end, 0.1)
probe:Coalesce("refresh", function() coalesced[#coalesced + 1] = "third" end, 0.1)
state.advance(0.2)
assert(#coalesced == 1 and coalesced[1] == "third")
probe:Coalesce("refresh", function() coalesced[#coalesced + 1] = "again" end)
state.advance(0)
assert(#coalesced == 2 and coalesced[2] == "again")

-- Debounce waits until the calls stop.
local debounced = {}
probe:Debounce("save", function() debounced[#debounced + 1] = "one" end, 1)
state.advance(0.6)
probe:Debounce("save", function() debounced[#debounced + 1] = "two" end, 1)
state.advance(0.6)
assert(#debounced == 0)
state.advance(0.5)
assert(#debounced == 1 and debounced[1] == "two")
assert(not pcall(probe.Debounce, probe, "save", function() end))

-- Module-owned safe work runs after combat.
state.combat = true
local safeRan = 0
assert(probe:WhenSafe("work", function() safeRan = safeRan + 1 end) == false)
state.combat = false
state.fire("PLAYER_REGEN_ENABLED")
assert(safeRan == 1)

-- Turning a module off removes everything it registered.
probe:After(1, function() afterRan = afterRan + 100 end)
probe:Ticker("poll", 1, tick)
probe:Coalesce("refresh", function() coalesced[#coalesced + 1] = "late" end, 1)
probe:Debounce("save", function() debounced[#debounced + 1] = "late" end, 1)
state.combat = true
probe:WhenSafe("work", function() safeRan = safeRan + 100 end)
state.combat = false
local ticksBefore = ticks
assert(engine:SetModuleEnabled("AuroProbe", false))
assert(not probe.active and not probe:IsEnabled() and calls[#calls].name == "disable")
assert(fired[#fired] == "off:AuroProbe" and probe.owned == nil)
assert(engine:CountEventHandlers("PLAYER_TARGET_CHANGED") == 0 and engine:CountEventHandlers("UNIT_HEALTH") == 0)
state.advance(10)
state.fire("PLAYER_REGEN_ENABLED")
assert(afterRan == 1 and ticks == ticksBefore and #coalesced == 2 and safeRan == 1 and #debounced == 1)
assert(engine.settings.modules.AuroProbe == false)

-- And back on.
assert(engine:SetModuleEnabled("AuroProbe", true))
assert(probe.active and calls[#calls].name == "enable" and fired[#fired] == "on:AuroProbe")
assert(engine:CountEventHandlers("UNIT_HEALTH") == 1)
assert(engine:SetModuleEnabled("AuroProbe", true))
assert(fired[#fired] == "on:AuroProbe" and #fired == 4)

-- Lifecycle ------------------------------------------------------------------------
env, engine, state = start()
local secureCalls = {}
local secure = engine:RegisterModule("AuroSecure", {
    secure = true,
    enabledByDefault = false,
    setup = function() secureCalls[#secureCalls + 1] = "setup" end,
    onEnable = function() secureCalls[#secureCalls + 1] = "enable" end,
    onDisable = function() secureCalls[#secureCalls + 1] = "disable" end,
    onProfile = function() end,
})
local sticky = engine:RegisterModule("AuroSticky", {
    setup = function() end,
    onEnable = function() end,
    onProfile = function() end,
})
local hooked = engine:RegisterModule("AuroHooked", {
    reloadToDisable = true,
    setup = function() end,
    onEnable = function() end,
    onDisable = function() error("must not run") end,
    onProfile = function() end,
})
local broken = engine:RegisterModule("AuroBroken", {
    setup = function() end,
    onEnable = function() error("enable failed", 0) end,
    onDisable = function() end,
    onProfile = function() end,
})
state.login()
assert(secure.status == "ready" and not secure.active and table.concat(secureCalls, ",") == "setup")
assert(sticky.active and hooked.active and not broken.active)
assert(state.errors[#state.errors] == "enable failed")
assert(not engine:IsModuleEnabled("AuroSecure") and engine:IsModuleEnabled("AuroSticky"))
assert(not engine:IsModuleEnabled("Nobody"))

-- Secure modules turn on and off out of combat only.
state.combat = true
local okEnable, enableState = engine:SetModuleEnabled("AuroSecure", true)
assert(okEnable and enableState == "combat" and not secure.active)
state.combat = false
state.fire("PLAYER_REGEN_ENABLED")
assert(secure.active and secureCalls[#secureCalls] == "enable")
-- Changing your mind during combat leaves it as it was.
state.combat = true
engine:SetModuleEnabled("AuroSecure", false)
engine:SetModuleEnabled("AuroSecure", true)
state.combat = false
state.fire("PLAYER_REGEN_ENABLED")
assert(secure.active and secureCalls[#secureCalls] == "enable" and #secureCalls == 2)

-- Without onDisable (or with reloadToDisable) a module turns off after /reload.
local okSticky, stickyState = engine:SetModuleEnabled("AuroSticky", false)
assert(okSticky and stickyState == "reload" and sticky.active and sticky.reloadNeeded)
assert(state.last():find("after /reload", 1, true))
env.SlashCmdList.AUROENGINE("modules")
assert(state.said("AuroSticky - on, reload to finish"))
assert(select(2, engine:SetModuleEnabled("AuroHooked", false)) == "reload" and hooked.active)
-- Turning it back on before the reload clears the notice.
engine:SetModuleEnabled("AuroSticky", true)
assert(not sticky.reloadNeeded)

-- A failed onEnable leaves the module off and can be retried.
assert(engine:SetModuleEnabled("AuroBroken", true) == nil)
assert(not broken.active and broken.owned == nil)

-- On/off is saved per profile and follows a profile switch.
assert(engine:CreateProfile("Second", true))
assert(engine.profileName == "Second" and secure.active)
assert(engine:SetModuleEnabled("AuroSecure", false))
assert(not secure.active)
assert(engine:SetProfile("Default"))
assert(secure.active)
local okNo, noModule = engine:SetModuleEnabled("Nobody", true)
assert(not okNo and noModule:find("No module", 1, true))

-- Commands.
state.output = {}
env.SlashCmdList.AUROENGINE("disable auroSecure")
assert(state.last() == "AuroUI: AuroSecure is off." and not secure.active)
env.SlashCmdList.AUROENGINE("enable AuroSecure")
assert(state.last() == "AuroUI: AuroSecure is on." and secure.active)
state.combat = true
env.SlashCmdList.AUROENGINE("disable AuroSecure")
assert(state.last():find("off after combat", 1, true))
state.combat = false
state.fire("PLAYER_REGEN_ENABLED")
assert(not secure.active)
env.SlashCmdList.AUROENGINE("enable")
assert(state.last():find("/auro enable <module>", 1, true))
env.SlashCmdList.AUROENGINE("modules")
assert(state.said("AuroSecure - off") and state.said("AuroBroken - off"))
-- The module handle: its own enable command, messages and reports.
secure:SetEnabled(true)
assert(state.last() == "AuroUI: AuroSecure is on." and secure.active)
secure:Say("hello")
assert(state.last() == "AuroSecure: hello")
assert(secure:Report(nil, "it broke") == nil and state.last() == "AuroSecure: it broke")
assert(secure:Report(true, "unused") == true and state.last() == "AuroSecure: it broke")
local saidBefore = #state.output
sticky:SetEnabled(false)
assert(#state.output == saidBefore + 1 and state.last():find("after /reload", 1, true))
sticky:SetEnabled(true)

-- Declarative settings ------------------------------------------------------------
env, engine, state = start()
local applied = {}
local function applyLog(value, db) applied[#applied + 1] = { value = value, db = db } end
local optionsModule = engine:RegisterModule("AuroOptions", {
    defaults = { show = true, units = { player = { width = 200 } }, mode = "a", scale = 1, flag = false, kept = false },
    settings = {
        { type = "header", label = "General" },
        { type = "toggle", key = "show", label = "Show", apply = applyLog },
        { type = "range", key = "units.player.width", label = "Width", min = 150, max = 400, step = 5,
          apply = applyLog, safe = true },
        { type = "select", key = "mode", label = "Mode", apply = applyLog,
          choices = { { value = "a", label = "A" }, { value = "b", label = "B" } } },
        { type = "header", label = "Advanced" },
        { type = "range", key = "scale", label = "Scale", min = 0.5, max = 2, step = 0.05, reload = true },
        { type = "toggle", key = "flag", label = "Flag", disabled = function() return state.lockFlag end,
          disabledReason = "Locked." },
        { type = "toggle", key = "kept", label = "Kept", whenOff = true },
    },
    setup = function() end,
    onProfile = function() end,
})
local changes = {}
engine:On("OptionChanged", function(name, key, value) changes[#changes + 1] = name .. ":" .. key .. "=" .. tostring(value) end)
state.login()
local settings = optionsModule.options.settings
assert(settings[2].keyBound and type(settings[2].get) == "function" and settings[2].get() == true)
assert(engine:GetOption("AuroOptions", "units.player.width") == 200)
assert(engine:GetOption("AuroOptions", "units.nobody.width") == nil)

assert(engine:SetOption("AuroOptions", "show", false))
assert(optionsModule.store.profile.show == false and applied[1].value == false)
assert(applied[1].db == optionsModule.store.profile and changes[1] == "AuroOptions:show=false")
-- An unchanged value does nothing.
assert(engine:SetOption("AuroOptions", "show", false) and #applied == 1 and #changes == 1)

-- Values are checked against the setting.
local function refused(key, value, text)
    local ok, failure = engine:SetOption("AuroOptions", key, value)
    assert(not ok and failure:find(text, 1, true), tostring(failure))
end
refused("show", "yes", "on or off")
refused("units.player.width", 100, "between 150 and 400")
refused("units.player.width", "wide", "must be a number")
refused("units.player.width", 0 / 0, "must be a number")
refused("mode", "c", "not a choice")
refused("missing", 1, "has no setting")
assert(not engine:SetOption("Nobody", "show", true))

-- Ranges snap to their step; safe settings wait for combat to end.
assert(engine:SetOption("AuroOptions", "units.player.width", 252))
assert(optionsModule.store.profile.units.player.width == 250 and applied[2].value == 250)
assert(engine:SetOption("AuroOptions", "scale", 1.33) and engine:GetOption("AuroOptions", "scale") == 1.35)
state.combat = true
assert(engine:SetOption("AuroOptions", "units.player.width", 300))
assert(optionsModule.store.profile.units.player.width == 300 and #applied == 2)
assert(engine:SetOption("AuroOptions", "units.player.width", 305))
state.combat = false
state.fire("PLAYER_REGEN_ENABLED")
assert(#applied == 3 and applied[3].value == 305)

-- Reload settings save and ask for /reload; disabled settings refuse.
local okReload, reloadState = engine:SetOption("AuroOptions", "scale", 1.5)
assert(okReload and reloadState == "reload" and optionsModule.reloadNeeded and state.last():find("/reload", 1, true))
state.lockFlag = true
refused("flag", true, "not available")
state.lockFlag = false
assert(engine:SetOption("AuroOptions", "flag", true))
-- While the module is off its settings refuse, except those marked whenOff.
engine:SetModuleEnabled("AuroOptions", false)
refused("flag", false, "Turn on AuroOptions first.")
assert(engine:SetOption("AuroOptions", "kept", true))
engine:SetModuleEnabled("AuroOptions", true)
assert(engine:SetOption("AuroOptions", "flag", true))

-- The settings window's set goes through the same checks.
settings[4].set("b")
assert(engine:GetOption("AuroOptions", "mode") == "b")
settings[4].set("z")
assert(engine:GetOption("AuroOptions", "mode") == "b" and state.last():find("not a choice", 1, true))

-- A failing apply is reported; the value is still saved.
local errorsBefore4 = #state.errors
local failing = engine:RegisterModule("AuroFailingApply", {
    defaults = { on = false },
    settings = { { type = "toggle", key = "on", label = "On", apply = function() error("apply failed", 0) end } },
    setup = function() end,
    onProfile = function() end,
})
assert(failing.status == "ready")
assert(engine:SetOption("AuroFailingApply", "on", true))
assert(engine:GetOption("AuroFailingApply", "on") == true and state.errors[errorsBefore4 + 1] == "apply failed")

-- Reset a section to its defaults.
assert(engine:ResetSettingsSection("AuroOptions", "General") == 3)
assert(engine:GetOption("AuroOptions", "show") == true and engine:GetOption("AuroOptions", "mode") == "a")
assert(engine:GetOption("AuroOptions", "units.player.width") == 200 and engine:GetOption("AuroOptions", "flag") == true)
assert(engine:ResetSettingsSection("AuroOptions", "Advanced") == 3)
assert(engine:GetOption("AuroOptions", "flag") == false and engine:GetOption("AuroOptions", "scale") == 1)
assert(engine:GetOption("AuroOptions", "kept") == false)

-- Keyed settings are validated at registration.
for _, bad in ipairs({
    { { type = "toggle", key = "a..b", label = "Bad" } },
    { { type = "toggle", key = "a b", label = "Bad" } },
    { { type = "toggle", key = "a", label = "Bad", get = function() end, set = function() end } },
    { { type = "toggle", key = "a", label = "Bad", apply = 1 } },
    { { type = "toggle", key = "a", label = "Bad", safe = "yes" } },
    { { type = "toggle", key = "a", label = "Bad", advanced = 1 } },
    { { type = "toggle", key = "a", label = "Bad", disabled = "no" } },
    { { type = "toggle", label = "Bad" } },
}) do
    assert(not pcall(engine.RegisterModule, engine, "AuroInvalid", { settings = bad, setup = function() end }))
end

-- Versions ---------------------------------------------------------------------------
env, engine, state = start({ meta = { AuroEngine = "1.2.0", AuroSame = "1.2.0", AuroOld = "1.1.0" } })
engine:RegisterModule("AuroSame", { setup = function() end, onProfile = function() end })
engine:RegisterModule("AuroOld", { setup = function() end, onProfile = function() end })
state.login()
assert(engine.version == "1.2.0")
assert(state.said("do not match AuroEngine 1.2.0: AuroOld 1.1.0"))
local versionWarnings = 0
for _, entry in ipairs(engine.Log.entries) do
    if entry.event == "version.mismatch" then versionWarnings = versionWarnings + 1 end
end
assert(versionWarnings == 1)
state.output = {}
env.SlashCmdList.AUROENGINE("version")
assert(state.output[1] == "AuroUI: AuroEngine 1.2.0" and state.output[2] == "AuroUI: AuroSame 1.2.0")
assert(state.output[3] == "AuroUI: AuroOld 1.1.0 (does not match AuroEngine)")
assert(#engine:CheckVersions() == 1)

-- ENG-105: a newer release seen in a reply is shown once; /auro version notice toggles it.
state.output = {}
assert(not engine:OnPeerVersion({ release = "1.1.0", comparison = -1 }))
assert(engine:OnPeerVersion({ release = "1.3.0", comparison = 1 }))
assert(state.said("a newer AuroUI (1.3.0) is out; you have 1.2.0"))
assert(not engine:OnPeerVersion({ release = "1.4.0", comparison = 1 }), "once per session")
engine.versionNoticed = nil
env.SlashCmdList.AUROENGINE("version notice")
assert(engine.ace.global.versionNotice == false and state.last():find("notice off", 1, true))
assert(not engine:OnPeerVersion({ release = "1.3.0", comparison = 1 }))
env.SlashCmdList.AUROENGINE("version notice")
assert(engine.ace.global.versionNotice == nil and engine:VersionNoticeOn())

env, engine, state = start({ meta = { AuroEngine = "1.2.0", AuroSame = "1.2.0" } })
engine:RegisterModule("AuroSame", { setup = function() end, onProfile = function() end })
state.login()
assert(not state.said("do not match"))

-- The release-build flag: only a plain x.y.z version asks its guild and group.
local asked = {}
assert(engine:IsReleaseBuild())
env, engine, state = start({ meta = { AuroEngine = "0.1.0-dev", AuroSame = "0.1.0-dev" } })
engine:RegisterModule("AuroSame", { setup = function() end, onProfile = function() end })
engine.AskVersions = function(_, route) asked[#asked + 1] = route or "open"; return true end
state.login()
assert(not engine:IsReleaseBuild() and #asked == 0 and not state.said("do not match"))
engine.version = "unknown"
assert(not engine:IsReleaseBuild())
engine.version = "0.1.0"
env.IsInGuild = function() return false end
env.IsInGroup = function() return true end
env.IsInRaid = function() return false end
engine:StartVersionNotice()
assert(engine:IsReleaseBuild() and asked[1] == "open")
-- In a group, the delayed ask uses GROUP, so AuroComm picks the channel.
state.advance(120)
assert(type(asked[2]) == "table" and asked[2].channel == "GROUP" and asked[3] == nil)

-- Log commands --------------------------------------------------------------------------
local shown = {}
engine.ShowLogs = function(_, filter) shown[#shown + 1] = filter or "all" end
env.SlashCmdList.AUROENGINE("logs")
env.SlashCmdList.AUROENGINE("logs errors")
env.SlashCmdList.AUROENGINE("logs warnings")
env.SlashCmdList.AUROENGINE("logs aurosame")
assert(table.concat(shown, ",") == "all,error,warn,AuroSame")
env.SlashCmdList.AUROENGINE("logs nonsense")
assert(#shown == 4 and state.last():find("/auro logs errors", 1, true))
env.SlashCmdList.AUROENGINE("help")
assert(state.said("/auro logs"))

print("AuroEngine: diagnostics, events, timers, lifecycle, settings, versions and commands passed")
